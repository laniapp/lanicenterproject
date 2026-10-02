/**
 * Mail stack health snapshot (no secrets printed).
 * Usage: npx tsx scripts/mail-healthcheck.mjs
 */
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';
import { execSync } from 'child_process';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(root, '.env'), override: true });

const sh = (cmd) => {
  try {
    return execSync(cmd, { encoding: 'utf8' }).trim();
  } catch (e) {
    return `ERR: ${(e.stderr || e.message || '').toString().slice(0, 200)}`;
  }
};

const { providerStatus, mailFromAddress, supportEmail } = await import(
  '../src/services/mailService.ts'
);
const st = providerStatus();

const report = {
  from: mailFromAddress(),
  support: supportEmail(),
  providers: st.providers.map((p) => ({
    id: p.id,
    remainingToday: p.remainingToday,
    exhausted: p.exhausted,
  })),
  mailboxes: sh('docker exec lani-mail setup email list 2>/dev/null | head -20'),
  containers: sh(
    'docker compose -f deploy/mail/docker-compose.yml ps --format "{{.Name}} {{.Status}}" 2>/dev/null'
  ),
  webmailHttp: sh('curl -s -o /dev/null -w "%{http_code}" https://mail.lanicenter.com/'),
  dmarc: sh('dig +short TXT _dmarc.lanicenter.com @1.1.1.1'),
  identities: sh(
    `docker exec lani-webmail cat /var/lib/snappymail/_data_/_default_/storage/lanicenter.com/contact/identities 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print([ (k,v.get('Email')) for k,v in d.items()])"`
  ),
  adminLeftovers: sh(
    'docker exec lani-mail sh -c \'grep -R "admin@lanicenter.com" /var/mail --include="dovecot-acl" --include=".dovecot-shared-mailboxes" 2>/dev/null || echo none\''
  ),
};

console.log(JSON.stringify(report, null, 2));

const dmarc = String(report.dmarc || '');
if (!dmarc.includes('p=quarantine') && !dmarc.includes('p=reject')) {
  console.error('\nNOTE: DMARC still p=none (or missing quarantine) — update in Cloudflare DNS UI.');
}
if (String(report.adminLeftovers).trim() !== 'none') {
  console.error('\nNOTE: admin@ leftovers still present in mail data.');
  process.exitCode = 1;
}
