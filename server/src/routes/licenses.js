const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const { db } = require('../db');
const validString = value => typeof value === 'string' && value.trim().length > 0 && value.length <= 512;
const { issueEntitlement } = require('../services/signing');
// 1. Activate License on Mac
router.post('/api/v1/license/activate', (req, res) => {
  const { license_key, machine_fingerprint, computer_name, email, os_version, app_version } = req.body;

  if (!validString(license_key) || !validString(machine_fingerprint)) {
    return res.status(400).json({ success: false, message: 'Missing license_key or machine_fingerprint' });
  }

  const cleanKey = license_key.trim().toUpperCase();
  const cleanFingerprint = machine_fingerprint.trim();

  return db.transaction(() => {
  // Look up in database
  const license = db.prepare(`
    SELECT l.*, c.email as customer_email
    FROM licenses l
    JOIN customers c ON l.customer_id = c.id
    WHERE l.license_key = ?
  `).get(cleanKey);

  if (!license) {
    return res.status(404).json({ success: false, message: 'License key not found.' });
  }

  if (license.status === 'revoked') {
    return res.status(403).json({ success: false, message: 'This license key has been revoked by administration.' });
  }
  if (license.status === 'refunded') {
    return res.status(403).json({ success: false, message: 'This license has been refunded and is no longer valid.' });
  }

  if (license.status !== 'active') return res.status(403).json({ success: false, message: 'License is not active.' });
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
  const ip = req.ip;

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
    activeDeviceSlots: activeDevices.length + (existingDevice ? 0 : 1),
    entitlement: issueEntitlement(license, cleanFingerprint)
  });
  }).immediate();
});

// 2. Deactivate Mac slot
router.post('/api/v1/license/deactivate', (req, res) => {
  const { license_key, machine_fingerprint } = req.body;
  if (!validString(license_key) || !validString(machine_fingerprint)) {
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
router.post('/api/v1/license/verify', (req, res) => {
  const { license_key, machine_fingerprint } = req.body;
  if (!validString(license_key) || !validString(machine_fingerprint)) {
    return res.status(400).json({ valid: false, message: 'Missing license_key' });
  }

  const cleanKey = license_key.trim().toUpperCase();
  const license = db.prepare('SELECT * FROM licenses WHERE license_key = ?').get(cleanKey);

  if (!license) {
    return res.json({ valid: false, status: 'invalid' });
  }

  if (license.status !== 'active') {
    return res.json({ valid: false, status: license.status, message: `License status is ${license.status}` });
  }

  if (!db.prepare('SELECT 1 FROM device_activations WHERE license_id = ? AND machine_fingerprint = ? AND is_active = 1').get(license.id, machine_fingerprint.trim())) {
    return res.json({ valid: false, status: 'inactive_device' });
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
    maxDevices: license.max_devices,
    entitlement: issueEntitlement(license, machine_fingerprint.trim())
  });
});

module.exports = router;
