require('dotenv').config();
const express = require('express');
const cors = require('cors');
const path = require('path');
const crypto = require('crypto');
const Stripe = require('stripe');
const { db, generateLicenseKey, validateKeySignature, hashPassword } = require('./db');
const { sendLicenseEmail } = require('./mailer');

const app = express();
const PORT = process.env.PORT || 4000;
const ADMIN_API_KEY = process.env.ADMIN_API_KEY || 'disksweep_admin_secret_key_2026';
const PUBLIC_URL = process.env.PUBLIC_URL || `http://localhost:${PORT}`;

// In-memory active Super Admin login sessions (token -> { username, createdAt })
const superAdminSessions = new Map();

// Initialize Stripe with user's key if provided
const stripeKey = process.env.STRIPE_SECRET_KEY && process.env.STRIPE_SECRET_KEY.startsWith('sk_')
  ? process.env.STRIPE_SECRET_KEY
  : null;
const stripe = stripeKey ? new Stripe(stripeKey) : null;

// Raw body for Stripe Webhook verification
app.post('/api/webhooks/stripe', express.raw({ type: 'application/json' }), (req, res) => {
  const sig = req.headers['stripe-signature'];
  const webhookSecret = process.env.STRIPE_WEBHOOK_SECRET;

  let event;
  if (stripe && webhookSecret && webhookSecret.startsWith('whsec_')) {
    try {
      event = stripe.webhooks.constructEvent(req.body, sig, webhookSecret);
    } catch (err) {
      console.error(`⚠️ Webhook signature verification failed:`, err.message);
      return res.status(400).send(`Webhook Error: ${err.message}`);
    }
  } else {
    try {
      event = JSON.parse(req.body.toString());
    } catch (e) {
      return res.status(400).send('Invalid JSON');
    }
  }

  // Handle successful checkout
  if (event.type === 'checkout.session.completed') {
    const session = event.data.object;
    fulfillCheckoutOrder({
      email: session.customer_details?.email || session.customer_email,
      name: session.customer_details?.name,
      planType: session.metadata?.plan_type || 'proSingle',
      amountCents: session.amount_total || 999,
      stripeSessionId: session.id,
      stripePaymentIntent: session.payment_intent,
      stripeCustomerId: session.customer
    });
  }

  res.json({ received: true });
});

// Standard JSON parsing for other routes
app.use(cors());
app.use(express.json());
app.use(express.static(path.join(__dirname, '..', 'public')));

// Helper: Fulfill order & issue license
function fulfillCheckoutOrder({ email, name, planType, amountCents, stripeSessionId, stripePaymentIntent, stripeCustomerId }) {
  if (!email) return null;
  const cleanEmail = email.trim().toLowerCase();
  const cleanPlan = planType === 'proFamily' ? 'proFamily' : 'proSingle';
  const planName = cleanPlan === 'proFamily' ? 'Pro Family / Multi-Mac (3 Macs)' : 'Pro (Lifetime Single Mac)';
  const maxDevices = cleanPlan === 'proFamily' ? 3 : 1;

  // 1. Upsert Customer
  let customer = db.prepare('SELECT * FROM customers WHERE email = ?').get(cleanEmail);
  if (!customer) {
    const custId = 'cust_' + crypto.randomUUID().replace(/-/g, '').substring(0, 12);
    db.prepare(`
      INSERT INTO customers (id, email, name, stripe_customer_id, total_spent_cents)
      VALUES (?, ?, ?, ?, ?)
    `).run(custId, cleanEmail, name || 'Customer', stripeCustomerId || null, amountCents || 0);
    customer = { id: custId, email: cleanEmail, name: name || 'Customer' };
  } else {
    db.prepare(`
      UPDATE customers 
      SET total_spent_cents = total_spent_cents + ?,
          stripe_customer_id = COALESCE(?, stripe_customer_id)
      WHERE id = ?
    `).run(amountCents || 0, stripeCustomerId || null, customer.id);
  }

  // 2. Generate cryptographically signed license key
  const licenseKey = generateLicenseKey(cleanPlan);
  const licenseId = 'lic_' + crypto.randomUUID().replace(/-/g, '').substring(0, 12);

  db.prepare(`
    INSERT INTO licenses (id, customer_id, license_key, plan_type, plan_name, max_devices, status, stripe_session_id, stripe_payment_intent)
    VALUES (?, ?, ?, ?, ?, ?, 'active', ?, ?)
  `).run(licenseId, customer.id, licenseKey, cleanPlan, planName, maxDevices, stripeSessionId || null, stripePaymentIntent || null);

  // 3. Log Audit
  db.prepare(`
    INSERT INTO audit_logs (id, action, target_type, target_id, details)
    VALUES (?, 'LICENSE_CREATED', 'LICENSE', ?, ?)
  `).run(
    crypto.randomUUID(),
    licenseId,
    `Issued ${cleanPlan} key ${licenseKey} for ${cleanEmail} (Stripe: ${stripeSessionId || 'Direct'})`
  );

  console.log(`✅ [License Issued] ${cleanPlan} -> ${cleanEmail}: ${licenseKey}`);

  // 4. Send Email with License Key & Invoice
  sendLicenseEmail({
    email: cleanEmail,
    name: name || customer.name,
    licenseKey,
    planName,
    planType: cleanPlan,
    maxDevices,
    amountCents: amountCents || (cleanPlan === 'proFamily' ? 1999 : 999),
    invoiceId: 'INV-' + licenseId.substring(4)
  }).catch(err => {
    console.error('Failed to dispatch license email:', err.message);
  });

  return { licenseId, licenseKey, planType: cleanPlan, email: cleanEmail };
}

// Public Stripe & Platform Configuration
app.get('/api/config', (req, res) => {
  // If user has a publishable key in env or placeholder
  const publishableKey = process.env.STRIPE_PUBLISHABLE_KEY || 'pk_test_51RnYpASA2IafiaZPuj1Jbpsd0sF6RekZOZRWBo7qYV2xhgT4JD87sfrPqGUuzsodfpUbfciCgqJtSGbkAa93JZoQ00tIx0nyx1';
  res.json({
    publishableKey,
    hasLiveStripe: !!(stripeKey && stripeKey.startsWith('sk_')),
    currency: 'usd'
  });
});

// Create Stripe Checkout Session
app.post('/api/checkout/create-session', async (req, res) => {
  const { planType, email, machine } = req.body;
  const plan = planType === 'proFamily' ? 'proFamily' : 'proSingle';
  const amountCents = plan === 'proFamily' ? 1999 : 999;
  const planTitle = plan === 'proFamily' ? 'Otence Arc Pro Family (3 Macs)' : 'Otence Arc Pro (Single Mac)';

  // If live/test Stripe key is configured, try creating actual Stripe Checkout session
  if (stripe) {
    try {
      const session = await stripe.checkout.sessions.create({
        payment_method_types: ['card'],
        mode: 'payment',
        customer_email: email || undefined,
        line_items: [
          {
            price_data: {
              currency: 'usd',
              product_data: {
                name: planTitle,
                description: `Lifetime license for ${plan === 'proFamily' ? '3 Macs' : '1 Mac'}. Includes all pro cleaner features & updates.`,
              },
              unit_amount: amountCents,
            },
            quantity: 1,
          },
        ],
        metadata: {
          plan_type: plan,
          machine_fingerprint: machine || '',
        },
        success_url: `${PUBLIC_URL}/checkout/success.html?session_id={CHECKOUT_SESSION_ID}`,
        cancel_url: `${PUBLIC_URL}/#pricing`,
      });

      return res.json({ checkoutUrl: session.url, mode: 'stripe' });
    } catch (err) {
      console.warn('⚠️ Stripe API call failed, falling back to Interactive Test Checkout Simulator:', err.message);
      // Fallback to simulator below instead of throwing 500 error!
    }
  }

  // Fallback: Simulator mode for testing without needing Stripe API key right away
  const mockSessionId = 'mock_sess_' + crypto.randomBytes(8).toString('hex');
  res.json({
    checkoutUrl: `${PUBLIC_URL}/checkout/simulate.html?plan=${plan}&email=${encodeURIComponent(email || '')}&machine=${encodeURIComponent(machine || '')}&session_id=${mockSessionId}`,
    mode: 'test_simulator',
    message: 'Using interactive Test Payment Gateway.'
  });
});

// Create Direct PaymentIntent for Embedded Stripe Elements Component
app.post('/api/checkout/create-payment-intent', async (req, res) => {
  const { planType, email, name, machine } = req.body;
  const plan = planType === 'proFamily' ? 'proFamily' : 'proSingle';
  const amountCents = plan === 'proFamily' ? 1999 : 999;

  if (stripe) {
    try {
      const paymentIntent = await stripe.paymentIntents.create({
        amount: amountCents,
        currency: 'usd',
        receipt_email: email || undefined,
        metadata: {
          plan_type: plan,
          customer_name: name || '',
          machine_fingerprint: machine || ''
        },
        automatic_payment_methods: { enabled: true }
      });
      return res.json({ clientSecret: paymentIntent.client_secret, paymentIntentId: paymentIntent.id, mode: 'stripe' });
    } catch (err) {
      console.warn('PaymentIntent creation failed on Stripe:', err.message);
    }
  }

  // Fallback for testing
  const mockSecret = 'pi_mock_' + crypto.randomBytes(12).toString('hex') + '_secret_' + crypto.randomBytes(12).toString('hex');
  res.json({ clientSecret: mockSecret, paymentIntentId: 'pi_sim_' + Date.now(), mode: 'simulator' });
});

// Confirm and Fulfill direct element payment
app.post('/api/checkout/confirm-intent', (req, res) => {
  const { paymentIntentId, email, name, planType } = req.body;
  if (!email || !email.includes('@')) {
    return res.status(400).json({ error: 'Valid email is required.' });
  }

  const result = fulfillCheckoutOrder({
    email,
    name: name || 'Valued Customer',
    planType: planType || 'proSingle',
    amountCents: planType === 'proFamily' ? 1999 : 999,
    stripeSessionId: 'intent_' + Date.now(),
    stripePaymentIntent: paymentIntentId || ('pi_' + Date.now())
  });

  res.json({ success: true, license: result });
});

// Fulfill simulated test checkout
app.post('/api/checkout/simulate-fulfillment', (req, res) => {
  const { planType, email, name, sessionId } = req.body;
  if (!email || !email.includes('@')) {
    return res.status(400).json({ error: 'Valid email is required.' });
  }

  const result = fulfillCheckoutOrder({
    email,
    name: name || 'Valued Customer',
    planType: planType || 'proSingle',
    amountCents: planType === 'proFamily' ? 1999 : 999,
    stripeSessionId: sessionId || 'sim_' + Date.now(),
    stripePaymentIntent: 'pi_test_' + Date.now()
  });

  res.json({ success: true, license: result });
});

// Look up order status by session_id
app.get('/api/checkout/order-status', (req, res) => {
  const sessionId = req.query.session_id;
  if (!sessionId) {
    return res.status(400).json({ error: 'session_id required' });
  }

  const license = db.prepare(`
    SELECT l.license_key, l.plan_type, l.plan_name, l.status, l.created_at, c.email, c.name
    FROM licenses l
    JOIN customers c ON l.customer_id = c.id
    WHERE l.stripe_session_id = ?
  `).get(sessionId);

  if (!license) {
    return res.status(404).json({ error: 'Order not found or still processing.' });
  }

  res.json({ order: license });
});

// -------------------------------------------------------------
// CLIENT MAC APP LICENSING API
// -------------------------------------------------------------

// 1. Activate License on Mac
app.post('/api/v1/license/activate', (req, res) => {
  const { license_key, machine_fingerprint, computer_name, email, os_version, app_version } = req.body;

  if (!license_key || !machine_fingerprint) {
    return res.status(400).json({ success: false, message: 'Missing license_key or machine_fingerprint' });
  }

  const cleanKey = license_key.trim().toUpperCase();
  const cleanFingerprint = machine_fingerprint.trim();

  // Validate cryptographic signature
  const sigResult = validateKeySignature(cleanKey);
  if (!sigResult.valid) {
    return res.status(400).json({ success: false, message: sigResult.error });
  }

  // Look up in database
  let license = db.prepare(`
    SELECT l.*, c.email as customer_email
    FROM licenses l
    JOIN customers c ON l.customer_id = c.id
    WHERE l.license_key = ?
  `).get(cleanKey);

  // If this was an offline valid key not yet in database (e.g. Master demo or seed key), provision it automatically
  if (!license) {
    const custEmail = (email && email.includes('@')) ? email.trim().toLowerCase() : 'offline-activated@disksweep.app';
    const autoFulfill = fulfillCheckoutOrder({
      email: custEmail,
      planType: sigResult.planType,
      amountCents: sigResult.planType === 'proFamily' ? 1999 : 999,
      stripeSessionId: 'offline_seed_' + Date.now()
    });
    license = db.prepare('SELECT * FROM licenses WHERE license_key = ?').get(cleanKey);
  }

  if (license.status === 'revoked') {
    return res.status(403).json({ success: false, message: 'This license key has been revoked by administration.' });
  }
  if (license.status === 'refunded') {
    return res.status(403).json({ success: false, message: 'This license has been refunded and is no longer valid.' });
  }

  // Check active devices for this license
  const activeDevices = db.prepare(`
    SELECT * FROM device_activations
    WHERE license_id = ? AND is_active = 1
  `).all(license.id);

  const existingDevice = activeDevices.find(d => d.machine_fingerprint === cleanFingerprint);

  if (!existingDevice && activeDevices.length >= license.max_devices) {
    const reason = license.max_devices === 1
      ? `License is already active on another Mac (${activeDevices[0].computer_name || activeDevices[0].machine_fingerprint}). Deactivate it from your other Mac, or upgrade to the 3-Mac Family plan.`
      : `All ${license.max_devices} Mac slots are occupied for this Family License. Deactivate an old Mac to activate this machine.`;
    return res.status(403).json({ success: false, message: reason, currentActiveCount: activeDevices.length, maxDevices: license.max_devices });
  }

  // Upsert device activation
  const activationId = 'act_' + crypto.randomUUID().replace(/-/g, '').substring(0, 12);
  const ip = req.headers['x-forwarded-for'] || req.socket.remoteAddress;

  db.prepare(`
    INSERT INTO device_activations (id, license_id, machine_fingerprint, computer_name, os_version, app_version, ip_address, is_active, last_heartbeat_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, 1, CURRENT_TIMESTAMP)
    ON CONFLICT(license_id, machine_fingerprint) DO UPDATE SET
      is_active = 1,
      computer_name = COALESCE(?, computer_name),
      os_version = COALESCE(?, os_version),
      app_version = COALESCE(?, app_version),
      ip_address = COALESCE(?, ip_address),
      last_heartbeat_at = CURRENT_TIMESTAMP,
      deactivated_at = NULL
  `).run(
    activationId, license.id, cleanFingerprint, computer_name || 'Mac', os_version || null, app_version || null, ip,
    computer_name || 'Mac', os_version || null, app_version || null, ip
  );

  res.json({
    success: true,
    message: `Successfully activated ${license.plan_name} on this Mac!`,
    plan: license.plan_type,
    planName: license.plan_name,
    maxDevices: license.max_devices,
    activeDeviceSlots: activeDevices.length + (existingDevice ? 0 : 1)
  });
});

// 2. Deactivate Mac slot
app.post('/api/v1/license/deactivate', (req, res) => {
  const { license_key, machine_fingerprint } = req.body;
  if (!license_key || !machine_fingerprint) {
    return res.status(400).json({ success: false, message: 'Missing license_key or machine_fingerprint' });
  }

  const cleanKey = license_key.trim().toUpperCase();
  const cleanFingerprint = machine_fingerprint.trim();

  const license = db.prepare('SELECT id FROM licenses WHERE license_key = ?').get(cleanKey);
  if (!license) {
    return res.status(404).json({ success: false, message: 'License key not found.' });
  }

  db.prepare(`
    UPDATE device_activations
    SET is_active = 0, deactivated_at = CURRENT_TIMESTAMP
    WHERE license_id = ? AND machine_fingerprint = ?
  `).run(license.id, cleanFingerprint);

  res.json({ success: true, message: 'Machine slot deactivated successfully. You can now use your license on another Mac.' });
});

// 3. Heartbeat / Verify Status
app.post('/api/v1/license/verify', (req, res) => {
  const { license_key, machine_fingerprint } = req.body;
  if (!license_key) {
    return res.status(400).json({ valid: false, message: 'Missing license_key' });
  }

  const cleanKey = license_key.trim().toUpperCase();
  const license = db.prepare('SELECT * FROM licenses WHERE license_key = ?').get(cleanKey);

  if (!license) {
    // Check if offline valid signature
    const sig = validateKeySignature(cleanKey);
    return res.json({ valid: sig.valid, status: sig.valid ? 'active' : 'invalid', plan: sig.planType });
  }

  if (license.status !== 'active') {
    return res.json({ valid: false, status: license.status, message: `License status is ${license.status}` });
  }

  if (machine_fingerprint) {
    db.prepare(`
      UPDATE device_activations
      SET last_heartbeat_at = CURRENT_TIMESTAMP
      WHERE license_id = ? AND machine_fingerprint = ?
    `).run(license.id, machine_fingerprint.trim());
  }

  res.json({
    valid: true,
    status: 'active',
    plan: license.plan_type,
    planName: license.plan_name,
    maxDevices: license.max_devices
  });
});

// -------------------------------------------------------------
// SAAS ADMIN DASHBOARD AUTHENTICATION & API (PROTECTED)
// -------------------------------------------------------------

// Super Admin Login
app.post('/api/admin/login', (req, res) => {
  const { username, password } = req.body;
  if (!username || !password) {
    return res.status(400).json({ error: 'Username and password are required.' });
  }

  const passHash = hashPassword(password);
  const admin = db.prepare('SELECT * FROM super_admins WHERE (username = ? OR email = ?) AND password_hash = ?').get(username.trim(), username.trim(), passHash);

  if (!admin) {
    return res.status(401).json({ error: 'Invalid super admin username or password.' });
  }

  // Generate secure session token (valid for 7 days)
  const sessionToken = 'adm_sess_' + crypto.randomBytes(32).toString('hex');
  superAdminSessions.set(sessionToken, {
    adminId: admin.id,
    username: admin.username,
    email: admin.email,
    createdAt: Date.now()
  });

  // Update last login
  db.prepare('UPDATE super_admins SET last_login = CURRENT_TIMESTAMP WHERE id = ?').run(admin.id);

  res.json({
    success: true,
    token: sessionToken,
    user: {
      id: admin.id,
      username: admin.username,
      email: admin.email,
      role: 'SUPER_ADMIN'
    }
  });
});

// Super Admin Logout
app.post('/api/admin/logout', (req, res) => {
  const authHeader = req.headers['authorization'] || '';
  const token = authHeader.replace('Bearer ', '').trim();
  if (token) {
    superAdminSessions.delete(token);
  }
  res.json({ success: true, message: 'Logged out successfully.' });
});

// Middleware to enforce Super Admin role
function requireAdminAuth(req, res, next) {
  const authHeader = req.headers['authorization'] || '';
  const token = authHeader.replace('Bearer ', '').trim();
  const queryKey = req.query.admin_key;

  // Direct backend API key match (for server-to-server or automation)
  if (token === ADMIN_API_KEY || queryKey === ADMIN_API_KEY) {
    req.adminUser = { username: 'root_api_key', role: 'SUPER_ADMIN' };
    return next();
  }

  // Super Admin session token match
  if (token && superAdminSessions.has(token)) {
    req.adminUser = superAdminSessions.get(token);
    return next();
  }

  return res.status(401).json({ error: 'Unauthorized: Super Admin access required. Please log in.' });
}

// Stats & Overview
app.get('/api/admin/metrics', requireAdminAuth, (req, res) => {
  const totalCustomers = db.prepare('SELECT COUNT(*) as count FROM customers').get().count;
  const totalLicenses = db.prepare('SELECT COUNT(*) as count FROM licenses').get().count;
  const activeLicenses = db.prepare("SELECT COUNT(*) as count FROM licenses WHERE status = 'active'").get().count;
  const revokedLicenses = db.prepare("SELECT COUNT(*) as count FROM licenses WHERE status = 'revoked'").get().count;
  const totalRevenueCents = db.prepare('SELECT SUM(total_spent_cents) as total FROM customers').get().total || 0;
  const activeDevices = db.prepare('SELECT COUNT(*) as count FROM device_activations WHERE is_active = 1').get().count;

  res.json({
    metrics: {
      totalRevenue: (totalRevenueCents / 100).toFixed(2),
      totalCustomers,
      totalLicenses,
      activeLicenses,
      revokedLicenses,
      activeDevices
    }
  });
});

// List all customers with their licenses
app.get('/api/admin/customers', requireAdminAuth, (req, res) => {
  const search = req.query.search ? `%${req.query.search.trim().toLowerCase()}%` : null;
  let query = `
    SELECT c.*, 
      (SELECT COUNT(*) FROM licenses WHERE customer_id = c.id) as license_count
    FROM customers c
  `;
  const params = [];
  if (search) {
    query += ` WHERE LOWER(c.email) LIKE ? OR LOWER(c.name) LIKE ?`;
    params.push(search, search);
  }
  query += ` ORDER BY c.created_at DESC LIMIT 100`;

  const customers = db.prepare(query).all(...params);
  res.json({ customers });
});

// List all licenses with device count & customer details
app.get('/api/admin/licenses', requireAdminAuth, (req, res) => {
  const search = req.query.search ? `%${req.query.search.trim().toUpperCase()}%` : null;
  let query = `
    SELECT 
      l.*,
      c.email as customer_email,
      c.name as customer_name,
      (SELECT COUNT(*) FROM device_activations WHERE license_id = l.id AND is_active = 1) as active_devices_count
    FROM licenses l
    JOIN customers c ON l.customer_id = c.id
  `;
  const params = [];
  if (search) {
    query += ` WHERE UPPER(l.license_key) LIKE ? OR UPPER(c.email) LIKE ?`;
    params.push(search, search);
  }
  query += ` ORDER BY l.created_at DESC LIMIT 100`;

  const licenses = db.prepare(query).all(...params);
  res.json({ licenses });
});

// Get detailed license view (including connected devices)
app.get('/api/admin/licenses/:id', requireAdminAuth, (req, res) => {
  const license = db.prepare(`
    SELECT l.*, c.email as customer_email, c.name as customer_name
    FROM licenses l
    JOIN customers c ON l.customer_id = c.id
    WHERE l.id = ?
  `).get(req.params.id);

  if (!license) return res.status(404).json({ error: 'License not found' });

  const devices = db.prepare(`
    SELECT * FROM device_activations WHERE license_id = ? ORDER BY activated_at DESC
  `).all(req.params.id);

  res.json({ license, devices });
});

// Revoke a License
app.post('/api/admin/licenses/:id/revoke', requireAdminAuth, (req, res) => {
  const { reason } = req.body;
  const license = db.prepare('SELECT * FROM licenses WHERE id = ?').get(req.params.id);
  if (!license) return res.status(404).json({ error: 'License not found' });

  db.prepare(`
    UPDATE licenses 
    SET status = 'revoked', revoked_at = CURRENT_TIMESTAMP, notes = ?
    WHERE id = ?
  `).run(reason || 'Revoked by admin', req.params.id);

  // Deactivate all machines
  db.prepare(`
    UPDATE device_activations 
    SET is_active = 0, deactivated_at = CURRENT_TIMESTAMP
    WHERE license_id = ?
  `).run(req.params.id);

  db.prepare(`
    INSERT INTO audit_logs (id, action, target_type, target_id, details, performed_by)
    VALUES (?, 'LICENSE_REVOKED', 'LICENSE', ?, ?, 'admin')
  `).run(crypto.randomUUID(), req.params.id, reason || 'Revoked via Admin Dashboard');

  res.json({ success: true, message: `License ${license.license_key} has been revoked.` });
});

// Reactivate a License
app.post('/api/admin/licenses/:id/reactivate', requireAdminAuth, (req, res) => {
  const license = db.prepare('SELECT * FROM licenses WHERE id = ?').get(req.params.id);
  if (!license) return res.status(404).json({ error: 'License not found' });

  db.prepare(`
    UPDATE licenses 
    SET status = 'active', revoked_at = NULL, notes = NULL
    WHERE id = ?
  `).run(req.params.id);

  db.prepare(`
    INSERT INTO audit_logs (id, action, target_type, target_id, details, performed_by)
    VALUES (?, 'LICENSE_REACTIVATED', 'LICENSE', ?, 'Reactivated via Admin Dashboard', 'admin')
  `).run(crypto.randomUUID(), req.params.id);

  res.json({ success: true, message: `License ${license.license_key} reactivated.` });
});

// Generate and issue manual license for a customer
app.post('/api/admin/licenses/create-manual', requireAdminAuth, (req, res) => {
  const { email, name, planType, notes } = req.body;
  if (!email || !email.includes('@')) {
    return res.status(400).json({ error: 'Valid customer email is required.' });
  }

  const result = fulfillCheckoutOrder({
    email,
    name: name || 'Direct License Customer',
    planType: planType || 'proSingle',
    amountCents: planType === 'proFamily' ? 1999 : 999,
    stripeSessionId: 'manual_grant_' + Date.now()
  });

  if (notes) {
    db.prepare('UPDATE licenses SET notes = ? WHERE id = ?').run(notes, result.licenseId);
  }

  res.json({ success: true, license: result });
});

// Revoke a single active device slot for a user
app.post('/api/admin/devices/:id/revoke', requireAdminAuth, (req, res) => {
  db.prepare(`
    UPDATE device_activations
    SET is_active = 0, deactivated_at = CURRENT_TIMESTAMP
    WHERE id = ?
  `).run(req.params.id);

  res.json({ success: true, message: 'Device slot freed up successfully.' });
});

// Start Server
app.listen(PORT, () => {
  console.log(`
  🚀 ========================================================
     Otence Arc SaaS Platform Server Running on Port ${PORT}
     Website & Checkout:  ${PUBLIC_URL}
     Admin Dashboard:     ${PUBLIC_URL}/admin/
     Admin Key:           ${ADMIN_API_KEY}
  ========================================================
  `);
});
