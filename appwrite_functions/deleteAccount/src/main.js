/**
 * Permanently deletes the caller's Wonder Junction Appwrite Auth account
 * (synced email/password OR anonymous), revokes all active sessions, and
 * purges their `player_profiles` and `followup_requests` PII rows.
 */
export default async ({ req, res, log, error }) => {
  const callerId = String(req.headers?.['x-appwrite-user-id'] || '').trim();
  if (!callerId) {
    return res.json({ ok: false, error: 'Authentication required.' }, 401);
  }

  const endpoint = String(
    process.env.APPWRITE_FUNCTION_API_ENDPOINT ||
      process.env.APPWRITE_ENDPOINT ||
      'https://api.alivenigeria.org/v1',
  ).replace(/\/+$/, '');
  const project = String(
    process.env.APPWRITE_FUNCTION_PROJECT_ID ||
      process.env.APPWRITE_PROJECT_ID ||
      '6b104efb0033b98989e2',
  ).trim();
  const apiKey = String(
    process.env.APPWRITE_FUNCTION_API_KEY ||
      process.env.APPWRITE_API_KEY ||
      req.headers?.['x-appwrite-key'] ||
      '',
  ).trim();
  const dbId = String(process.env.APPWRITE_DATABASE_ID || 'wonder_junction_db').trim();

  if (!apiKey || !endpoint || !project) {
    error('Wonder Junction deleteAccount missing Appwrite credentials.');
    return res.json({ ok: false, error: 'Account deletion service is not configured.' }, 500);
  }

  const headers = {
    'X-Appwrite-Project': project,
    'X-Appwrite-Key': apiKey,
    'Content-Type': 'application/json',
  };

  // 1. Delete player_profiles row
  await fetch(
    `${endpoint}/tablesdb/${dbId}/tables/player_profiles/rows/${encodeURIComponent(callerId)}`,
    { method: 'DELETE', headers },
  ).catch(() => null);

  // 2. Delete all followup_requests rows for this user (zero PII retained)
  for (let round = 0; round < 10; round++) {
    const q = encodeURIComponent(
      JSON.stringify({ method: 'equal', attribute: 'userId', values: [callerId] }),
    );
    const l = encodeURIComponent(JSON.stringify({ method: 'limit', values: [100] }));
    const listRes = await fetch(
      `${endpoint}/tablesdb/${dbId}/tables/followup_requests/rows?queries[]=${q}&queries[]=${l}`,
      { headers },
    ).catch(() => null);
    if (!listRes || !listRes.ok) break;
    const data = await listRes.json().catch(() => ({}));
    const rows = data.rows || data.documents || [];
    if (!rows.length) break;
    for (const row of rows) {
      if (!row?.$id) continue;
      await fetch(
        `${endpoint}/tablesdb/${dbId}/tables/followup_requests/rows/${encodeURIComponent(row.$id)}`,
        { method: 'DELETE', headers },
      ).catch(() => null);
    }
    if (rows.length < 100) break;
  }

  // 3. Revoke ALL sessions across all devices
  await fetch(
    `${endpoint}/users/${encodeURIComponent(callerId)}/sessions`,
    { method: 'DELETE', headers },
  ).catch(() => null);

  // 4. Permanently delete the Appwrite Auth account
  const delRes = await fetch(
    `${endpoint}/users/${encodeURIComponent(callerId)}`,
    { method: 'DELETE', headers },
  );

  if (delRes.ok || delRes.status === 404) {
    log(`Deleted Wonder Junction account ${callerId}`);
    return res.json({ ok: true, deleted: true, userId: callerId });
  }

  const errBody = await delRes.text().catch(() => '');
  error(`Wonder Junction delete account failed (${delRes.status}): ${errBody}`);
  return res.json({ ok: false, error: 'Failed to delete account.' }, 502);
};
