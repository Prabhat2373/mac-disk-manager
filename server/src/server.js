require('dotenv').config({ path: require('path').join(__dirname, '..', '.env') });
const { PORT, PUBLIC_URL } = require('./config');
const app = require('./app');
if (require.main === module) app.listen(PORT, () => console.log(`Otence Arc server listening at ${PUBLIC_URL}/admin/`));
module.exports = app;
