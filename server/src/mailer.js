const nodemailer = require('nodemailer');

// Configure SMTP transport if provided in environment, or use Ethereal/Console logger
let transporter = null;

if (process.env.SMTP_HOST && process.env.SMTP_USER) {
  transporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: parseInt(process.env.SMTP_PORT || '587', 10),
    secure: process.env.SMTP_SECURE === 'true',
    auth: {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS
    }
  });
}

/**
 * Sends a professionally styled HTML invoice and license key activation email to the customer.
 */
async function sendLicenseEmail({ email, name, licenseKey, planName, planType, maxDevices, amountCents, invoiceId, dateStr }) {
  const formattedAmount = (amountCents / 100).toFixed(2);
  const formattedDate = dateStr || new Date().toLocaleDateString('en-US', {
    year: 'numeric',
    month: 'long',
    day: 'numeric'
  });
  const invNumber = invoiceId || ('INV-' + Date.now().toString().slice(-6));

  const htmlContent = `
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', Arial, sans-serif; background-color: #f5f5f7; margin: 0; padding: 40px 20px; color: #1d1d1f; }
    .card { max-width: 580px; margin: 0 auto; background: #ffffff; border-radius: 18px; box-shadow: 0 10px 40px rgba(0,0,0,0.06); overflow: hidden; border: 1px solid #e5e5ea; }
    .header { background: #0c0d10; padding: 36px 32px; text-align: center; color: #ffffff; }
    .logo-badge { display: inline-block; width: 44px; height: 44px; background: linear-gradient(135deg, #0071e3, #42a5f5); border-radius: 12px; margin-bottom: 14px; line-height: 44px; font-size: 22px; color: #fff; }
    .content { padding: 36px 32px; }
    .license-container { background: #f0f7ff; border: 2px dashed #0071e3; border-radius: 14px; padding: 22px; text-align: center; margin: 28px 0; }
    .license-label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.08em; color: #0071e3; font-weight: 700; margin-bottom: 8px; }
    .license-key { font-family: 'SF Mono', Menlo, Consolas, monospace; font-size: 22px; font-weight: 800; color: #0071e3; letter-spacing: 0.05em; }
    .invoice-table { width: 100%; border-collapse: collapse; margin-top: 24px; }
    .invoice-table th { text-align: left; font-size: 12px; text-transform: uppercase; color: #86868b; padding-bottom: 10px; border-bottom: 1px solid #e5e5ea; }
    .invoice-table td { padding: 14px 0; border-bottom: 1px solid #f2f2f7; font-size: 14px; }
    .total-row td { font-weight: 700; font-size: 16px; border-bottom: none; padding-top: 18px; }
    .btn { display: inline-block; background: #0071e3; color: #ffffff; text-decoration: none; padding: 14px 28px; border-radius: 10px; font-weight: 600; font-size: 15px; margin-top: 20px; }
    .footer { background: #fafafa; padding: 24px 32px; text-align: center; font-size: 12px; color: #86868b; border-top: 1px solid #e5e5ea; }
    .steps { background: #fafafc; border-radius: 10px; padding: 18px 20px; font-size: 13px; line-height: 1.6; color: #424245; }
    .steps ol { margin: 6px 0 0 18px; padding: 0; }
  </style>
</head>
<body>
  <div class="card">
    <div class="header">
      <div class="logo-badge">⚡</div>
      <h1 style="margin: 0; font-size: 24px; font-weight: 700;">Thank You for Purchasing Otence Arc</h1>
      <p style="margin: 8px 0 0; color: #a1a1a6; font-size: 14px;">Your order and lifetime license are confirmed</p>
    </div>

    <div class="content">
      <p style="font-size: 15px; margin-top: 0;">Hi <strong>${name || 'Valued Customer'}</strong>,</p>
      <p style="font-size: 14px; color: #515154; line-height: 1.5;">
        Thank you for purchasing <strong>Otence Arc</strong>! Below is your official license key and tax receipt. Your license has no monthly subscriptions and gives you lifetime access and updates.
      </p>

      <div class="license-container">
        <div class="license-label">Your Personal License Key</div>
        <div class="license-key">${licenseKey}</div>
        <div style="font-size: 12px; color: #515154; margin-top: 6px;">Valid for up to <strong>${maxDevices} Mac(s)</strong> simultaneously</div>
      </div>

      <div class="steps">
        <strong>How to activate on your Mac:</strong>
        <ol>
          <li>Open <strong>Otence Arc</strong> on your Mac.</li>
          <li>Click <strong>Licensing & About</strong> in the sidebar.</li>
          <li>Click <strong>"Enter License Key..."</strong>, paste your key above, and click <strong>Activate</strong>.</li>
        </ol>
      </div>

      <h3 style="margin: 32px 0 10px; font-size: 15px; font-weight: 700;">Tax Invoice & Payment Receipt</h3>
      <table class="invoice-table">
        <thead>
          <tr>
            <th>Description</th>
            <th style="text-align: right;">Amount (USD)</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>
              <strong>${planName}</strong><br>
              <span style="font-size: 12px; color: #86868b;">Lifetime license for ${maxDevices} Mac(s) • Invoice #${invNumber}</span>
            </td>
            <td style="text-align: right; font-weight: 600;">$${formattedAmount}</td>
          </tr>
          <tr class="total-row">
            <td>Total Paid (via Stripe)</td>
            <td style="text-align: right; color: #0071e3;">$${formattedAmount}</td>
          </tr>
        </tbody>
      </table>
    </div>

    <div class="footer">
      <p style="margin: 0 0 6px;">Otence Arc Inc. • Native macOS Performance, Rescue & Space Analyzer</p>
      <p style="margin: 0;">Need assistance? Contact our team at <a href="mailto:support@otence.com" style="color: #0071e3; text-decoration: none;">support@otence.com</a></p>
    </div>
  </div>
</body>
</html>
  `;

  if (transporter) {
    try {
      const info = await transporter.sendMail({
        from: process.env.SMTP_FROM || '"Otence Arc Billing" <billing@otence.com>',
        to: email,
        subject: `Your Otence Arc Pro License Key & Invoice (${invNumber})`,
        html: htmlContent
      });
      console.log(`📧 [Email Dispatched] License sent to ${email} (Message ID: ${info.messageId})`);
      return { success: true, messageId: info.messageId };
    } catch (err) {
      console.error(`⚠️ Failed to send SMTP email to ${email}:`, err.message);
      return { success: false, error: err.message };
    }
  } else {
    // Development / Simulator mode: Log the dispatched email
    console.log(`
  📧 =========================================================================
     [AUTOMATED LICENSE & INVOICE EMAIL DISPATCHED]
     To:       ${email} (${name || 'Customer'})
     Subject:  Your Otence Arc Pro License Key & Invoice (${invNumber})
     Plan:     ${planName} ($${formattedAmount} USD)
     Seats:    ${maxDevices} Mac(s)
     Key:      ${licenseKey}
     Invoice:  #${invNumber} (${formattedDate})
  =========================================================================
    `);
    return { success: true, simulated: true };
  }
}

module.exports = {
  sendLicenseEmail
};
