const { ADMIN_API_KEY } = require('../config');
const { safeEqual } = require('../services/passwords');
const superAdminSessions = new Map();
const adminSessionLifetime = 7 * 24 * 60 * 60 * 1000;
// Middleware to enforce Super Admin role
function requireAdminAuth(req, res, next) {
  const authHeader = req.headers['authorization'] || '';
  const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

  // Direct backend API key match (for server-to-server or automation)
  if (ADMIN_API_KEY && safeEqual(token, ADMIN_API_KEY)) {
    req.adminUser = { username: 'root_api_key', role: 'SUPER_ADMIN' };
    return next();
  }

  // Super Admin session token match
  if (token && superAdminSessions.has(token)) {
    const session = superAdminSessions.get(token);
    if (Date.now() - session.createdAt >= adminSessionLifetime) {
      superAdminSessions.delete(token);
      return res.sendStatus(401);
    }
    req.adminUser = session;
    return next();
  }

  return res.status(401).json({ error: 'Unauthorized: Super Admin access required. Please log in.' });
}

module.exports = { requireAdminAuth, superAdminSessions };
