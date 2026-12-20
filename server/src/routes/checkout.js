const express = require('express');
const router = express.Router();
const crypto = require('crypto');
const { db } = require('../db');
const { stripe, stripeKey, simulatorEnabled, PUBLIC_URL } = require('../config');
const { fulfillCheckoutOrder } = require('../services/orders');
// Public Stripe & Platform Configuration
router.get('/api/config', (req, res) => {
  // If user has a publishable key in env or placeholder
  const publishableKey = process.env.STRIPE_PUBLISHABLE_KEY || '';
  res.json({
    publishableKey,
    hasLiveStripe: !!(stripeKey && stripeKey.startsWith('sk_')),
    currency: 'usd'
  });
});

// Create Stripe Checkout Session
router.post('/api/checkout/create-session', async (req, res) => {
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
      console.warn('⚠️ Stripe API call failed, checkout creation failed:', err.message);
      return res.status(502).json({ error: 'Checkout is temporarily unavailable.' });
    }
  }

  // Fallback: Simulator mode for testing without needing Stripe API key right away
  if (!simulatorEnabled) return res.status(503).json({ error: 'Checkout is unavailable.' });
  const mockSessionId = 'mock_sess_' + crypto.randomBytes(8).toString('hex');
  res.json({
    checkoutUrl: `${PUBLIC_URL}/checkout/simulate.html?plan=${plan}&email=${encodeURIComponent(email || '')}&machine=${encodeURIComponent(machine || '')}&session_id=${mockSessionId}`,
    mode: 'test_simulator',
    message: 'Using interactive Test Payment Gateway.'
  });
});

// Create Direct PaymentIntent for Embedded Stripe Elements Component
router.post('/api/checkout/create-payment-intent', async (req, res) => {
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
  if (!simulatorEnabled) return res.status(503).json({ error: 'Checkout is unavailable.' });
  const mockSecret = 'pi_mock_' + crypto.randomBytes(12).toString('hex') + '_secret_' + crypto.randomBytes(12).toString('hex');
  res.json({ clientSecret: mockSecret, paymentIntentId: 'pi_sim_' + Date.now(), mode: 'simulator' });
});

// Confirm and Fulfill direct element payment
// Fulfill simulated test checkout
router.post('/api/checkout/simulate-fulfillment', (req, res) => {
  if (!simulatorEnabled) return res.sendStatus(404);
  const { planType, email, name, sessionId } = req.body;
  if (typeof email !== 'string' || !email.includes('@')) {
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
router.get('/api/checkout/order-status', (req, res) => {
  const sessionId = req.query.session_id;
  if (typeof sessionId !== 'string' || !sessionId) {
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

module.exports = router;
