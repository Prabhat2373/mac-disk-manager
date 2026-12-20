const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const { db } = require('../db');
const { hashPassword, verifyPassword } = require('../services/passwords');
const { fulfillCheckoutOrder } = require('../services/orders');
const { requireAdminAuth, superAdminSessions } = require('../middleware/adminAuth');
const { rateLimit } = require('../middleware/rateLimit');
// Super Admin Login
router.post('/api/admin/login', rateLimit(5, 60_000), async (req, res, next) => {
  try {
  const { username, password } = req.body;
  if (typeof username !== 'string' || !username || typeof password !== 'string' || !password) {
    return res.status(400).json({ error: 'Username and password are required.' });
  }

  if (password.length > 1024) return res.sendStatus(400);
  const admin = db.prepare('SELECT * FROM super_admins WHERE username = ? OR email = ?').get(username.trim(), username.trim());

  if (!admin || !(await verifyPassword(password, admin.password_hash))) {
    return res.status(401).json({ error: 'Invalid super admin username or password.' });
  }

  if (!admin.password_hash.startsWith('scrypt$')) {
    db.prepare('UPDATE super_admins SET password_hash = ? WHERE id = ? AND password_hash = ?').run(hashPassword(password), admin.id, admin.password_hash);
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
  } catch (err) { next(err); }
});

// Super Admin Logout
router.post('/api/admin/logout', (req, res) => {
  const authHeader = req.headers['authorization'] || '';
  const token = authHeader.replace('Bearer ', '').trim();
  if (token) {
    superAdminSessions.delete(token);
  }
  res.json({ success: true, message: 'Logged out successfully.' });
});

// Stats & Overview
router.get('/api/admin/metrics', requireAdminAuth, (req, res) => {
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
router.get('/api/admin/customers', requireAdminAuth, (req, res) => {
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
router.get('/api/admin/licenses', requireAdminAuth, (req, res) => {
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
router.get('/api/admin/licenses/:id', requireAdminAuth, (req, res) => {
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
router.post('/api/admin/licenses/:id/revoke', requireAdminAuth, (req, res) => {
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
router.post('/api/admin/licenses/:id/reactivate', requireAdminAuth, (req, res) => {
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
router.post('/api/admin/licenses/create-manual', requireAdminAuth, (req, res) => {
  const { email, name, planType, notes } = req.body;
  if (typeof email !== 'string' || !email.includes('@')) {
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
router.post('/api/admin/devices/:id/revoke', requireAdminAuth, (req, res) => {
  db.prepare(`
    UPDATE device_activations
    SET is_active = 0, deactivated_at = CURRENT_TIMESTAMP
    WHERE id = ?
  `).run(req.params.id);

  res.json({ success: true, message: 'Device slot freed up successfully.' });
});

module.exports = router;
