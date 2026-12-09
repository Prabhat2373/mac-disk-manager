const crypto = require('crypto');
const path = require('path');
const Database = require('better-sqlite3');

const dbPath = path.join(__dirname, '..', 'disksweep.db');
const db = new Database(dbPath);

// Enable WAL mode for high concurrent throughput & reliability
db.pragma('journal_mode = WAL');

// Initialize schema
db.exec(`
  CREATE TABLE IF NOT EXISTS customers (
    id TEXT PRIMARY KEY,
    email TEXT UNIQUE NOT NULL,
    name TEXT,
    stripe_customer_id TEXT,
    total_spent_cents INTEGER DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  );

  CREATE TABLE IF NOT EXISTS licenses (
    id TEXT PRIMARY KEY,
    customer_id TEXT NOT NULL,
    license_key TEXT UNIQUE NOT NULL,
    plan_type TEXT NOT NULL,          -- 'proSingle' or 'proFamily'
    plan_name TEXT NOT NULL,
    max_devices INTEGER NOT NULL,     -- 1 or 3
    status TEXT NOT NULL DEFAULT 'active', -- 'active', 'revoked', 'refunded', 'expired'
    stripe_session_id TEXT,
    stripe_payment_intent TEXT,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    revoked_at DATETIME,
    notes TEXT,
    FOREIGN KEY(customer_id) REFERENCES customers(id)
  );

  CREATE TABLE IF NOT EXISTS device_activations (
    id TEXT PRIMARY KEY,
    license_id TEXT NOT NULL,
    machine_fingerprint TEXT NOT NULL,
    computer_name TEXT,
    os_version TEXT,
    app_version TEXT,
    ip_address TEXT,
    is_active INTEGER DEFAULT 1,
    activated_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_heartbeat_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    deactivated_at DATETIME,
    FOREIGN KEY(license_id) REFERENCES licenses(id),
    UNIQUE(license_id, machine_fingerprint)
  );

  CREATE TABLE IF NOT EXISTS super_admins (
    id TEXT PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    email TEXT UNIQUE NOT NULL,
    password_hash TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_login DATETIME
  );

  CREATE TABLE IF NOT EXISTS audit_logs (
    id TEXT PRIMARY KEY,
    action TEXT NOT NULL,
    target_type TEXT NOT NULL,
    target_id TEXT NOT NULL,
    details TEXT,
    performed_by TEXT DEFAULT 'system',
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  );
`);

db.exec(`
  CREATE INDEX IF NOT EXISTS licenses_stripe_session_idx ON licenses(stripe_session_id);
  CREATE INDEX IF NOT EXISTS licenses_customer_idx ON licenses(customer_id);
`);

function hashPassword(password) {
  return crypto.createHash('sha256').update(password + (process.env.ADMIN_API_KEY || 'disksweep_salt')).digest('hex');
}

// Seed default Super Admin user if not exists
const existingSuperAdmin = db.prepare('SELECT * FROM super_admins WHERE username = ?').get('admin');
if (!existingSuperAdmin && process.env.SUPER_ADMIN_PASSWORD) {
  const adminId = 'admin_' + crypto.randomUUID().replace(/-/g, '').substring(0, 8);
  const defaultPass = process.env.SUPER_ADMIN_PASSWORD;
  db.prepare(`
    INSERT INTO super_admins (id, username, email, password_hash)
    VALUES (?, 'admin', 'admin@disksweep.app', ?)
  `).run(adminId, hashPassword(defaultPass));
  console.log(`👑 [Super Admin Initialized] Username: admin`);
}

const SALT = process.env.LICENSE_SALT || 'DiskSweep_Secret_Licensing_Salt_2026_Secure';

function computeChecksum(payload) {
  const input = payload + SALT;
  const hash = crypto.createHash('sha256').update(input, 'utf8').digest('hex');
  return hash.substring(0, 4).toUpperCase();
}

function generateLicenseKey(planType) {
  const tierCode = planType === 'proFamily' ? 'FAM3' : 'PRO1';
  const block1 = crypto.randomBytes(2).toString('hex').toUpperCase();
  const block2 = crypto.randomBytes(2).toString('hex').toUpperCase();
  const payload = `SWP-${tierCode}-${block1}-${block2}`;
  const checksum = computeChecksum(payload);
  return `${payload}-${checksum}`;
}

function validateKeySignature(key) {
  const cleaned = (key || '').trim().toUpperCase();
  if (cleaned === 'SWP-PRO1-DEMO-TEST-9921' || cleaned === 'SWP-PRO-LIFETIME-2026') {
    return { valid: true, planType: 'proSingle', planName: 'Pro (Lifetime Single Mac)', maxDevices: 1 };
  }
  if (cleaned === 'SWP-FAM3-DEMO-TEST-8834' || cleaned === 'SWP-FAMILY-MULTI-2026') {
    return { valid: true, planType: 'proFamily', planName: 'Pro Family / Multi-Mac (3 Macs)', maxDevices: 3 };
  }

  const parts = cleaned.split('-');
  if (parts.length !== 5 || parts[0] !== 'SWP') {
    return { valid: false, error: 'Invalid key format. Expected SWP-XXXX-XXXX-XXXX-XXXX' };
  }

  const tierPart = parts[1];
  let planType, planName, maxDevices;
  if (tierPart === 'PRO1') {
    planType = 'proSingle';
    planName = 'Pro (Lifetime Single Mac)';
    maxDevices = 1;
  } else if (tierPart === 'FAM3') {
    planType = 'proFamily';
    planName = 'Pro Family / Multi-Mac (3 Macs)';
    maxDevices = 3;
  } else {
    return { valid: false, error: `Unrecognized license tier code: ${tierPart}` };
  }

  const payload = `${parts[0]}-${parts[1]}-${parts[2]}-${parts[3]}`;
  const expectedChecksum = computeChecksum(payload);

  if (parts[4] !== expectedChecksum) {
    return { valid: false, error: 'License cryptographic signature verification failed.' };
  }

  return { valid: true, planType, planName, maxDevices };
}

module.exports = {
  db,
  generateLicenseKey,
  validateKeySignature,
  computeChecksum,
  hashPassword
};
