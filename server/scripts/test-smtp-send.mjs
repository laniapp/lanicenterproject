import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env'), override: true });
const { sendTransactionalEmail } = await import('../src/services/mailService.ts');
const r = await sendTransactionalEmail({
  to: process.argv[2] || 'lanicenter1@gmail.com',
  subject: 'Lani SMTP smarthost test',
  html: '<p>Self-hosted lani-mail → Gmail :587 relay OK</p>',
  text: 'Self-hosted lani-mail → Gmail :587 relay OK',
});
console.log('send result', r);
