#!/usr/bin/env node
// Release builder for Wonder Junction.
// Reads ONLY public client-safe values from .env into a temporary JSON file passed
// via --dart-define-from-file (never embedding private API/Resend/secret keys)
// and builds with Dart symbol obfuscation.
// Usage: node scripts/build_release.mjs [appbundle|apk|web]

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const target = (process.argv[2] || 'appbundle').toLowerCase();
if (!['appbundle', 'apk', 'web'].includes(target)) {
  console.error('Usage: node scripts/build_release.mjs [appbundle|apk|web]');
  process.exit(1);
}

const env = {};
const envPath = path.resolve(process.cwd(), '.env');
if (fs.existsSync(envPath)) {
  for (const raw of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq > 0) {
      env[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
    }
  }
}

// Explicit allowlist of public client configuration ONLY (never embed server keys!).
const testMode = String(env.PAYSTACK_TEST_MODE || 'false').toLowerCase() === 'true';
const paystackPublicKey = testMode
  ? (env.PAYSTACK_TEST_PUBLIC_KEY || '')
  : (env.PAYSTACK_LIVE_PUBLIC_KEY || '');

// Parse pubspec.yaml version (e.g. 1.0.4+5) so the in-app update checker always
// knows the exact bundled versionName & buildNumber without manual edits.
let appVersionName = '1.0.4';
let appBuildNumber = '5';
try {
  const pub = fs.readFileSync(path.resolve(process.cwd(), 'pubspec.yaml'), 'utf8');
  const m = pub.match(/^version:\s*([^\s+]+)\+(\d+)/m);
  if (m) {
    appVersionName = m[1];
    appBuildNumber = m[2];
  }
} catch {}

const publicDefines = {
  WONDER_APP_VERSION: appVersionName,
  WONDER_APP_BUILD: appBuildNumber,
  WONDER_APPWRITE_ENDPOINT: env.WONDER_APPWRITE_ENDPOINT || env.APPWRITE_ENDPOINT,
  WONDER_APPWRITE_PROJECT_ID: env.WONDER_APPWRITE_PROJECT_ID,
  WONDER_APPWRITE_DATABASE_ID: env.WONDER_APPWRITE_DATABASE_ID,
  KEEPERS_OF_KINGDOM_URL: env.KEEPERS_OF_KINGDOM_URL,
  WONDER_DONATION_URL: env.WONDER_DONATION_URL,
  PAYSTACK_CALLBACK_URL: env.PAYSTACK_CALLBACK_URL,
  SENDER_EMAIL: env.SENDER_EMAIL,
  RECEIPT_SENDER_EMAIL: env.RECEIPT_SENDER_EMAIL,
  REPLY_TO_EMAIL: env.REPLY_TO_EMAIL,
};

const filtered = Object.fromEntries(
  Object.entries(publicDefines)
    .filter(([, v]) => v !== undefined && String(v).trim() !== '')
    .map(([k, v]) => [k, String(v).trim()]),
);

const tempFile = path.join(os.tmpdir(), `wj-public-defines-${process.pid}.json`);
fs.writeFileSync(tempFile, JSON.stringify(filtered, null, 2), 'utf8');

try {
  const args = ['build', target, '--release', `--dart-define-from-file=${tempFile}`];
  if (target !== 'web') {
    args.push('--obfuscate', '--split-debug-info=build/symbols');
  }

  console.log(`Building Flutter ${target} release with ${Object.keys(filtered).length} public client variables...`);
  const res = spawnSync(process.platform === 'win32' ? 'flutter.bat' : 'flutter', args, {
    stdio: 'inherit',
    shell: process.platform === 'win32',
  });
  process.exit(res.status ?? 1);
} finally {
  try { fs.unlinkSync(tempFile); } catch {}
}
