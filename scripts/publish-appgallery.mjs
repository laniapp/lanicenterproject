#!/usr/bin/env node
/**
 * Upload release APKs to Huawei AppGallery Connect (Publishing API).
 *
 * Prerequisites:
 *  1. Huawei Developer account + verified AppGallery Connect team
 *  2. Create three Android (APK) apps with package names matching listings.json
 *  3. Paste SHA-256 from secrets/appgallery-assets/FINGERPRINTS.md into each app
 *  4. Create Connect API client → copy client_id + client_secret into
 *     secrets/appgallery-assets/credentials.env (from credentials.example.env)
 *  5. Set AGC_APP_ID_* for each app
 *
 * Usage:
 *   node scripts/publish-appgallery.mjs              # all three
 *   node scripts/publish-appgallery.mjs buyer
 *   node scripts/publish-appgallery.mjs supplier admin
 *   node scripts/publish-appgallery.mjs --dry-run
 *
 * Does NOT submit for review unless --submit is passed.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..');
const ASSETS = path.join(ROOT, 'secrets', 'appgallery-assets');
const CRED_PATH = path.join(ASSETS, 'credentials.env');
const LISTINGS = JSON.parse(fs.readFileSync(path.join(ASSETS, 'listings.json'), 'utf8'));

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const submit = args.includes('--submit');
const wanted = args.filter((a) => !a.startsWith('--'));
const apps = wanted.length ? wanted : ['buyer', 'supplier', 'admin'];

function loadEnvFile(p) {
  if (!fs.existsSync(p)) return {};
  const out = {};
  for (const line of fs.readFileSync(p, 'utf8').split(/\r?\n/)) {
    const t = line.trim();
    if (!t || t.startsWith('#')) continue;
    const i = t.indexOf('=');
    if (i < 0) continue;
    out[t.slice(0, i).trim()] = t.slice(i + 1).trim();
  }
  return out;
}

const env = { ...loadEnvFile(CRED_PATH), ...process.env };
const CLIENT_ID = env.AGC_CLIENT_ID || '';
const CLIENT_SECRET = env.AGC_CLIENT_SECRET || '';
const API_BASE = (env.AGC_API_BASE || 'https://connect-api.cloud.huawei.com').replace(/\/$/, '');

const APP_IDS = {
  buyer: env.AGC_APP_ID_BUYER || '',
  supplier: env.AGC_APP_ID_SUPPLIER || '',
  admin: env.AGC_APP_ID_ADMIN || '',
};

function die(msg) {
  console.error(msg);
  process.exit(1);
}

async function getToken() {
  const res = await fetch(`${API_BASE}/api/oauth2/v1/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      grant_type: 'client_credentials',
      client_id: CLIENT_ID,
      client_secret: CLIENT_SECRET,
    }),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok || !body.access_token) {
    die(`Token failed HTTP ${res.status}: ${JSON.stringify(body)}`);
  }
  return body.access_token;
}

async function obtainUploadUrl(token, appId, fileName, contentLength) {
  const url = new URL(`${API_BASE}/api/publish/v2/upload-url`);
  url.searchParams.set('appId', appId);
  url.searchParams.set('fileName', fileName);
  url.searchParams.set('contentLength', String(contentLength));
  // 5 = APK in many AGC docs; keep suffix-based if API rejects
  url.searchParams.set('suffix', path.extname(fileName).replace('.', '') || 'apk');

  const res = await fetch(url, {
    headers: {
      Authorization: `Bearer ${token}`,
      client_id: CLIENT_ID,
    },
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) die(`upload-url failed HTTP ${res.status}: ${JSON.stringify(body)}`);
  return body;
}

async function uploadBinary(uploadUrl, authCode, filePath) {
  const buf = fs.readFileSync(filePath);
  const form = new FormData();
  form.append('authCode', authCode);
  form.append('fileCount', '1');
  form.append('parseType', '1');
  form.append('file', new Blob([buf]), path.basename(filePath));

  const res = await fetch(uploadUrl, { method: 'POST', body: form });
  const text = await res.text();
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    body = { raw: text };
  }
  if (!res.ok) die(`file upload failed HTTP ${res.status}: ${text.slice(0, 500)}`);
  return body;
}

async function updateAppFileInfo(token, appId, fileInfoList) {
  const url = new URL(`${API_BASE}/api/publish/v2/app-file-info`);
  url.searchParams.set('appId', appId);
  const res = await fetch(url, {
    method: 'PUT',
    headers: {
      Authorization: `Bearer ${token}`,
      client_id: CLIENT_ID,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      fileType: 5, // software package
      files: fileInfoList,
    }),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) die(`app-file-info failed HTTP ${res.status}: ${JSON.stringify(body)}`);
  return body;
}

async function submitRelease(token, appId) {
  const url = new URL(`${API_BASE}/api/publish/v2/app-submit`);
  url.searchParams.set('appId', appId);
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      client_id: CLIENT_ID,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({}),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) die(`submit failed HTTP ${res.status}: ${JSON.stringify(body)}`);
  return body;
}

async function publishOne(key, token) {
  const meta = LISTINGS.apps[key];
  if (!meta) die(`Unknown app key: ${key}`);
  const appId = APP_IDS[key];
  const apk = path.join(ROOT, meta.apkPath);
  if (!appId) die(`Missing AGC_APP_ID_${key.toUpperCase()} in credentials.env`);
  if (!fs.existsSync(apk)) die(`Missing APK: ${apk}`);

  const st = fs.statSync(apk);
  console.log(`\n==> ${key} appId=${appId}`);
  console.log(`    package=${meta.packageName} apk=${apk} (${Math.round(st.size / 1e6)} MB)`);

  if (dryRun) {
    console.log('    dry-run: skip upload');
    return;
  }

  const urlBody = await obtainUploadUrl(token, appId, path.basename(apk), st.size);
  const uploadUrl = urlBody.uploadUrl || urlBody.url;
  const authCode = urlBody.authCode || urlBody.authorizationCode;
  if (!uploadUrl || !authCode) die(`Unexpected upload-url payload: ${JSON.stringify(urlBody)}`);

  console.log('    uploading…');
  const up = await uploadBinary(uploadUrl, authCode, apk);
  const fileInfo =
    up?.result?.UploadFileRsp?.fileInfoList ||
    up?.fileInfoList ||
    up?.result?.fileInfoList;
  if (!fileInfo?.length) {
    console.log('    upload response:', JSON.stringify(up).slice(0, 800));
    die('No fileInfoList in upload response — check AGC API docs / authCode window (5 min)');
  }

  console.log('    binding package to app…');
  const bind = await updateAppFileInfo(
    token,
    appId,
    fileInfo.map((f) => ({
      fileName: f.fileName || path.basename(apk),
      fileDestUrl: f.fileDestUlr || f.fileDestUrl || f.url,
      size: f.size || String(st.size),
    })),
  );
  console.log('    bound:', JSON.stringify(bind).slice(0, 300));

  if (submit) {
    console.log('    submitting for review…');
    const sub = await submitRelease(token, appId);
    console.log('    submit:', JSON.stringify(sub).slice(0, 300));
  } else {
    console.log('    package uploaded (no --submit). Finish listing + submit in AGC console.');
  }
}

async function main() {
  console.log('AppGallery publisher');
  console.log(`apps=${apps.join(',')} dryRun=${dryRun} submit=${submit}`);

  if (dryRun) {
    for (const key of apps) {
      const meta = LISTINGS.apps[key];
      const apk = path.join(ROOT, meta.apkPath);
      const ok = fs.existsSync(apk);
      const sz = ok ? fs.statSync(apk).size : 0;
      console.log(
        `  ${key}: package=${meta.packageName} apk=${ok ? 'OK' : 'MISSING'} ${ok ? `(${Math.round(sz / 1e6)} MB)` : ''} appId=${APP_IDS[key] || '(unset)'}`,
      );
    }
    console.log('dry-run ok (no API calls)');
    return;
  }

  if (!CLIENT_ID || !CLIENT_SECRET) {
    die(
      [
        'Missing AGC_CLIENT_ID / AGC_CLIENT_SECRET.',
        `Copy ${path.join(ASSETS, 'credentials.example.env')} → credentials.env and fill values.`,
        'Create API client: AppGallery Connect → Users and permissions → Connect API.',
      ].join('\n'),
    );
  }

  const token = await getToken();
  console.log('token ok');
  for (const key of apps) await publishOne(key, token);
  console.log('\nDone.');
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
