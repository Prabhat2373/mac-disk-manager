const crypto = require('crypto');
const { db, generateLicenseKey } = require('../db');
const { sendLicenseEmail } = require('../mailer');
// Helper: Fulfill order & issue license
function fulfillCheckoutOrder({ email, name, planType, amountCents, stripeSessionId, stripePaymentIntent, stripeCustomerId }) {
  if (!email) return null;
  const cleanEmail = email.trim().toLowerCase();
  const cleanPlan = planType === 'proFamily' ? 'proFamily' : 'proSingle';
  const planName = cleanPlan === 'proFamily' ? 'Pro Family / Multi-Mac (3 Macs)' : 'Pro (Lifetime Single Mac)';
  const maxDevices = cleanPlan === 'proFamily' ? 3 : 1;

  const issued = db.transaction(() => {
    const existing = stripeSessionId && db.prepare(
      'SELECT id FROM licenses WHERE stripe_session_id = ?'
    ).get(stripeSessionId);
    if (existing) return null;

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
      `Issued ${cleanPlan} license for ${cleanEmail} (Stripe: ${stripeSessionId || 'Direct'})`
    );



    return { customer, licenseKey, licenseId };
  }).immediate();
  if (!issued) return null;
  const { customer, licenseKey, licenseId } = issued;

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


module.exports = { fulfillCheckoutOrder };
