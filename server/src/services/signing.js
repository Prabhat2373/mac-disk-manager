const crypto = require('crypto');
const { signingKey } = require('../config');
function issueEntitlement(license, fingerprint) {
  const payload = Buffer.from(JSON.stringify({
    version: 1, licenseKey: license.license_key, plan: license.plan_type,
    machineFingerprint: fingerprint, expiresAt: Math.floor(Date.now() / 1000) + 7 * 86400
  }));
  return { payload: payload.toString('base64'), signature: crypto.sign(null, payload, signingKey).toString('base64') };
}
module.exports = { issueEntitlement };
