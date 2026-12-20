const crypto = require('crypto');
const { promisify } = require('util');
const scrypt = promisify(crypto.scrypt);
const options = { N: 32768, r: 8, p: 3, maxmem: 64 * 1024 * 1024 };
function safeEqual(a, b) {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}
function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  return `scrypt$${salt}$${crypto.scryptSync(password, salt, 64, options).toString('hex')}`;
}
async function verifyPassword(password, stored) {
  if (/^scrypt\$[a-f0-9]{32}\$[a-f0-9]{128}$/.test(stored)) {
    const [, salt, digest] = stored.split('$');
    return safeEqual((await scrypt(password, salt, 64, options)).toString('hex'), digest);
  }
  // Explicit migration-only salt; never authenticate using a default fallback.
  const legacySalt = process.env.LEGACY_ADMIN_PASSWORD_SALT || process.env.ADMIN_API_KEY;
  if (!legacySalt || !/^[a-f0-9]{64}$/.test(stored)) return false;
  return safeEqual(crypto.createHash('sha256').update(password + legacySalt).digest('hex'), stored);
}
module.exports = { hashPassword, verifyPassword, safeEqual };
