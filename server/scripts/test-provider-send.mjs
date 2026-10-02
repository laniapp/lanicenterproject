import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env'), override: true });
const provider = String(process.argv[2] || 'auto').toLowerCase();
const to = process.argv[3] || 'rand.bahadinpsn@gmail.com';
if (provider && provider !== 'auto') process.env.MAIL_PROVIDER = provider;
const { sendTransactionalEmail, mailFromAddress } = await import('../src/services/mailService.ts');
const r = await sendTransactionalEmail({
  to,
  subject: `[Lani DELIVER] ${provider} ${new Date().toISOString()}`,
  html: `<p>Delivery test via <b>${provider}</b>.</p>`,
  text: `Delivery test via ${provider}.`,
});
console.log('send result', r);
