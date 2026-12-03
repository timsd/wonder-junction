#!/usr/bin/env node
// Idempotent Appwrite provisioner (TablesDB + Functions + Deploy) for Wonder Junction.
// Reads credentials from .env without ever printing secret values.
// Usage: node scripts/setup_appwrite.mjs

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

function parseEnvFile(filePath) {
  const out = {};
  if (!fs.existsSync(filePath)) return out;
  for (const raw of fs.readFileSync(filePath, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq > 0) {
      out[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
    }
  }
  return out;
}

const root = process.cwd();
const env = parseEnvFile(path.join(root, '.env'));
const config = JSON.parse(fs.readFileSync(path.join(root, 'appwrite.config.json'), 'utf8'));

const endpoint = (env.APPWRITE_ENDPOINT || config.endpoint || 'https://api.alivenigeria.org/v1').replace(/\/v1\/?$/, '') + '/v1';
const projectId = (env.WONDER_APPWRITE_PROJECT_ID || config.projectId || '').trim();
const apiKey = (env.APPWRITE_API_KEY || env['APPWRITE-API-KEY'] || '').trim();
const databaseId = (env.WONDER_APPWRITE_DATABASE_ID || 'wonder_junction_db').trim();

if (!projectId || projectId === 'SET_WONDER_JUNCTION_PROJECT_ID') {
  console.log('WONDER_APPWRITE_PROJECT_ID is empty in .env. Add it and re-run `node scripts/setup_appwrite.mjs`.');
  process.exit(0);
}
if (!apiKey) {
  console.error('Missing APPWRITE_API_KEY / APPWRITE-API-KEY in .env.');
  process.exit(1);
}

const baseHeaders = {
  'X-Appwrite-Project': projectId,
  'X-Appwrite-Key': apiKey,
};

async function api(method, apiPath, body) {
  const res = await fetch(`${endpoint}${apiPath}`, {
    method,
    headers: {
      ...baseHeaders,
      ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let json = null;
  try { json = JSON.parse(text); } catch {}
  return { ok: res.ok, status: res.status, json, text };
}

async function ensureDatabase() {
  const getRes = await api('GET', `/tablesdb/${databaseId}`);
  if (getRes.ok) {
    console.log(`TablesDB database exists: ${databaseId}`);
    return;
  }
  const createRes = await api('POST', '/tablesdb', {
    databaseId,
    name: 'Wonder Junction DB',
    enabled: true,
  });
  if (!createRes.ok && createRes.status !== 409) {
    throw new Error(`Failed creating database (${createRes.status}): ${createRes.text}`);
  }
  console.log(`TablesDB database ready: ${databaseId}`);
}

async function ensureTable(tableDef) {
  const tableId = tableDef.$id;
  const getRes = await api('GET', `/tablesdb/${databaseId}/tables/${tableId}`);
  let existingCols = new Set();

  if (!getRes.ok) {
    const cr = await api('POST', `/tablesdb/${databaseId}/tables`, {
      tableId,
      name: tableDef.name,
      permissions: tableDef.$permissions || ['create("users")'],
      rowSecurity: Boolean(tableDef.documentSecurity ?? true),
      enabled: true,
    });
    if (!cr.ok && cr.status !== 409) {
      throw new Error(`Table ${tableId} error (${cr.status}): ${cr.text}`);
    }
    console.log(`Table created: ${tableId}`);
  } else {
    for (const c of getRes.json?.columns || []) existingCols.add(c.key);
    console.log(`Table exists: ${tableId} (${existingCols.size} columns)`);
  }

  for (const attr of tableDef.attributes || []) {
    if (existingCols.has(attr.key)) continue;
    let attrPath = '';
    const payload = {
      key: attr.key,
      required: Boolean(attr.required),
    };
    if (attr.type === 'integer') {
      attrPath = `/tablesdb/${databaseId}/tables/${tableId}/columns/integer`;
    } else {
      attrPath = `/tablesdb/${databaseId}/tables/${tableId}/columns/string`;
      payload.size = attr.size || 255;
    }
    const ar = await api('POST', attrPath, payload);
    if (!ar.ok && ar.status !== 409) {
      console.warn(`  Column ${tableId}.${attr.key} warning (${ar.status}): ${ar.text}`);
    } else {
      console.log(`  + Column ${tableId}.${attr.key} (${attr.type})`);
    }
  }
}

async function ensureFollowupFunction(fn) {
  const fnId = fn.$id;
  const getRes = await api('GET', `/functions/${fnId}`);
  if (!getRes.ok) {
    const cr = await api('POST', '/functions', {
      functionId: fnId,
      name: fn.name,
      runtime: fn.runtime || 'node-20.0',
      execute: fn.execute || ['users'],
      events: fn.events || [],
      schedule: fn.schedule || '',
      timeout: fn.timeout || 30,
      enabled: true,
      logging: true,
      entrypoint: fn.entrypoint || 'src/main.js',
      commands: fn.commands || 'npm install',
      scopes: fn.scopes || [],
    });
    if (!cr.ok && cr.status !== 409) {
      throw new Error(`Function ${fnId} error (${cr.status}): ${cr.text}`);
    }
    console.log(`Function created: ${fnId}`);
  } else {
    console.log(`Function exists: ${fnId}`);
  }

  const desiredVars = {
    APPWRITE_ENDPOINT: endpoint,
    APPWRITE_DATABASE_ID: databaseId,
    FOLLOWUP_COLLECTION_ID: 'followup_requests',
    ALIVE_FOLLOWUP_TEAM_EMAIL: env.ALIVE_FOLLOWUP_TEAM_EMAIL || 'app@alivenigeria.org',
    SENDER_EMAIL: env.SENDER_EMAIL || 'Wonder App <wj-msg@app.alivenigeria.org>',
    RECEIPT_SENDER_EMAIL: env.RECEIPT_SENDER_EMAIL || 'Wonder App <wj-receipts@app.alivenigeria.org>',
    REPLY_TO_EMAIL: env.REPLY_TO_EMAIL || 'app@alivenigeria.org',
    RESEND_API_KEY: env.RESEND_API_KEY || '',
    FOLLOWUP_PUSH_TOPICS: env.FOLLOWUP_PUSH_TOPICS || 'admins,directors',
    ALIVE_MAIN_PROJECT_ID: env.ALIVE_MAIN_PROJECT_ID || '',
    ALIVE_MAIN_DATABASE_ID: env.ALIVE_MAIN_DATABASE_ID || '',
    ALIVE_MAIN_API_KEY: env.ALIVE_MAIN_API_KEY || '',
  };

  const listVars = await api('GET', `/functions/${fnId}/variables`);
  const existingByKey = new Map();
  if (listVars.ok && listVars.json?.variables) {
    for (const v of listVars.json.variables) existingByKey.set(v.key, v.$id);
  }

  for (const [key, value] of Object.entries(desiredVars)) {
    if (!value) continue;
    const existingId = existingByKey.get(key);
    if (existingId) {
      await api('PUT', `/functions/${fnId}/variables/${existingId}`, { key, value });
    } else {
      await api('POST', `/functions/${fnId}/variables`, { key, value });
    }
  }
  console.log(`Synced non-empty environment variables onto function ${fnId}.`);

  // Package and upload deployment archive
  const fnDir = path.resolve(root, fn.path || 'appwrite_functions/followupAlert');
  const tgzPath = path.join(os.tmpdir(), `${fnId}-${Date.now()}.tar.gz`);
  try {
    execFileSync('tar', ['-czf', tgzPath, '-C', fnDir, 'src', 'package.json'], {
      stdio: 'pipe',
    });
    const tarBytes = fs.readFileSync(tgzPath);
    const form = new FormData();
    form.append('code', new Blob([tarBytes], { type: 'application/gzip' }), 'code.tar.gz');
    form.append('activate', 'true');
    form.append('entrypoint', fn.entrypoint || 'src/main.js');
    form.append('commands', fn.commands || 'npm install');

    const depRes = await fetch(`${endpoint}/functions/${fnId}/deployments`, {
      method: 'POST',
      headers: baseHeaders,
      body: form,
    });
    if (!depRes.ok) {
      console.warn(`Deployment upload notice (${depRes.status}): ${await depRes.text()}`);
    } else {
      const dep = await depRes.json();
      console.log(`Function deployment uploaded: id=${dep.$id} status=${dep.status}`);
    }
  } finally {
    try { fs.unlinkSync(tgzPath); } catch {}
  }
}

await ensureDatabase();
for (const col of config.collections || []) {
  await ensureTable(col);
}
for (const fn of config.functions || []) {
  await ensureFollowupFunction(fn);
}
console.log('Wonder Junction Appwrite TablesDB & function setup complete.');
