// Per-process limit; deploy behind a trusted proxy with an external limiter for multi-instance use.
function rateLimit(max, windowMs) {
  const clients = new Map();
  let nextSweep = 0;
  return (req, res, next) => {
    const now = Date.now();
    if (now >= nextSweep) {
      for (const [key, entry] of clients) if (entry.until <= now) clients.delete(key);
      nextSweep = now + windowMs;
    }
    const key = req.ip;
    let entry = clients.get(key);
    if (!entry || entry.until <= now) {
      if (clients.size >= 10000) return res.sendStatus(429);
      clients.set(key, entry = { count: 0, until: now + windowMs });
    }
    if (++entry.count > max) return res.status(429).json({ error: 'Too many requests. Try again later.' });
    next();
  };
}
module.exports = { rateLimit };
