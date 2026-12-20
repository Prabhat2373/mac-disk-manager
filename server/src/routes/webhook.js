const express = require('express');
const router = express.Router();
const { stripe } = require('../config');
const { fulfillCheckoutOrder } = require('../services/orders');
// Raw body for Stripe Webhook verification
router.post('/api/webhooks/stripe', express.raw({ type: 'application/json' }), (req, res) => {
  const sig = req.headers['stripe-signature'];
  const webhookSecret = process.env.STRIPE_WEBHOOK_SECRET;

  if (!stripe || !webhookSecret || !sig) {
    return res.status(400).send('Stripe webhook verification unavailable.');
  }

  let event;
  try {
    event = stripe.webhooks.constructEvent(req.body, sig, webhookSecret);
  } catch {
    return res.status(400).send('Invalid Stripe webhook signature.');
  }

  // Handle successful checkout
  if (['checkout.session.completed', 'checkout.session.async_payment_succeeded'].includes(event.type)
      && event.data.object.payment_status === 'paid') {
    const session = event.data.object;
    fulfillCheckoutOrder({
      email: session.customer_details?.email || session.customer_email,
      name: session.customer_details?.name,
      planType: session.metadata?.plan_type || 'proSingle',
      amountCents: session.amount_total || 999,
      stripeSessionId: session.id,
      stripePaymentIntent: session.payment_intent,
      stripeCustomerId: session.customer
    });
  }

  res.json({ received: true });
});

module.exports = router;
