const express = require('express');
const path = require('path');
const { rateLimit } = require('./middleware/rateLimit');
const app = express();
app.disable('x-powered-by');
app.use(require('./routes/webhook')); // Stripe needs the original request bytes.
app.use(express.json({ limit: '32kb' }));
app.use('/api/v1/license', rateLimit(60, 60_000));
app.use(require('./routes/licenses'));
app.use(require('./routes/admin'));
app.use(require('./routes/checkout'));
const publicDir = path.join(__dirname, '..', 'public');
app.get(['/', '/index.html'], (req, res) => res.redirect('/admin/'));
app.use('/admin', express.static(path.join(publicDir, 'admin')));
app.use('/assets', express.static(path.join(publicDir, 'assets')));
app.use('/checkout', express.static(path.join(publicDir, 'checkout')));
app.use((err, req, res, next) => {
  if (res.headersSent) return next(err);
  console.error('Request failed:', err.name, err.code || '');
  res.status(err.status || 500).json({ error: err.status === 400 ? 'Invalid request.' : 'Request failed.' });
});
module.exports = app;
