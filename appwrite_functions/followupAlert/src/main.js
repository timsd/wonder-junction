// Wonder Junction follow-up alert function (Appwrite Node 20).
// Validates that consentAt is recorded, alerts the ALIVE-NG follow-up team via Resend
// (within the 10-minute SLA), and dispatches high-priority Appwrite Push
// notifications to Admin and AMTC Director accounts.

import crypto from 'node:crypto';

const OPTION_LABELS = {
  baptism: 'Baptism request',
  talk_first: 'Talk with someone first',
  questions: 'I have questions',
  not_yet: 'Not yet, keep walking with me',
};

const TARGET_ROLE_LABELS = new Set([
  'admin',
  'super_admin',
  'director',
  'director_amtc',
  'amtc_director',
]);

// In-container cooldown map to prevent repeated spam pushes per user/IP.
const PRAYER_PUSH_COOLDOWN_MS = 12 * 60 * 60 * 1000; // 12 hours
const recentPrayerPushes = new Map();

function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function uniqueId() {
  return crypto.randomBytes(10).toString('hex');
}

async function discoverAdminAndAmtcUsers({ baseUrl, projectId, apiKey, databaseId, log }) {
  const userIds = new Set();
  const headers = {
    'X-Appwrite-Project': projectId,
    'X-Appwrite-Key': apiKey,
  };

  try {
    const usersRes = await fetch(`${baseUrl}/v1/users`, { headers });
    if (usersRes.ok) {
      const payload = await usersRes.json();
      for (const user of payload.users || []) {
        const labels = Array.isArray(user.labels) ? user.labels : [];
        if (labels.some((l) => TARGET_ROLE_LABELS.has(String(l).toLowerCase()))) {
          if (user.$id) userIds.add(String(user.$id));
        }
      }
    }
  } catch (e) {
    log(`Admin user label lookup notice: ${e.message}`);
  }

  if (databaseId) {
    try {
      const q1 = encodeURIComponent(JSON.stringify({ method: 'equal', attribute: 'office_id', values: ['director_amtc'] }));
      const q2 = encodeURIComponent(JSON.stringify({ method: 'equal', attribute: 'is_current', values: [true] }));
      const offRes = await fetch(
        `${baseUrl}/v1/databases/${encodeURIComponent(databaseId)}/collections/org_office_holders/documents?queries[]=${q1}&queries[]=${q2}`,
        { headers: { ...headers, 'X-Appwrite-Response-Format': '1.8.0' } },
      );
      if (offRes.ok) {
        const offJson = await offRes.json();
        for (const doc of offJson.documents || []) {
          if (doc.user_id) userIds.add(String(doc.user_id));
        }
      }
    } catch (e) {
      log(`AMTC office lookup notice: ${e.message}`);
    }
  }

  return Array.from(userIds);
}

async function sendAdminPush({
  pushBaseUrl,
  pushProjectId,
  pushApiKey,
  pushDatabaseId,
  requestId,
  doc,
  optionLabel,
  log,
}) {
  if (!pushBaseUrl || !pushProjectId || !pushApiKey) {
    return { pushSent: false, reason: 'Push project credentials missing' };
  }

  const configuredTopics = String(process.env.FOLLOWUP_PUSH_TOPICS || 'admins,directors')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  const users = await discoverAdminAndAmtcUsers({
    baseUrl: pushBaseUrl,
    projectId: pushProjectId,
    apiKey: pushApiKey,
    databaseId: pushDatabaseId,
    log,
  });

  const loc = [doc.city, doc.country].filter(Boolean).join(', ') || 'Unknown location';
  const person = doc.firstName ? String(doc.firstName).trim() : 'A Wonder Junction player';

  const res = await fetch(`${pushBaseUrl}/v1/messaging/messages/push`, {
    method: 'POST',
    headers: {
      'X-Appwrite-Project': pushProjectId,
      'X-Appwrite-Key': pushApiKey,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      messageId: uniqueId(),
      title: `10-min Follow-up: ${optionLabel}`,
      body: `${person} (${loc}) requested ${doc.preferredContact || 'contact'}. Please respond within 10 minutes.`,
      topics: configuredTopics,
      users,
      targets: [],
      data: {
        type: 'wonder_followup',
        requestId: String(requestId),
        option: String(doc.option || 'talk_first'),
        slaMinutes: '10',
      },
      icon: 'ic_notification',
      color: '#0F9A07',
      sound: 'default',
      priority: 'high',
      draft: false,
    }),
  });

  if (!res.ok) {
    const errText = await res.text();
    return { pushSent: false, reason: `HTTP ${res.status}: ${errText}` };
  }

  const msg = await res.json();
  return {
    pushSent: true,
    pushMessageId: msg.$id,
    topics: configuredTopics,
    userCount: users.length,
  };
}

export default async ({ req, res, log, error }) => {
  try {
    const body = typeof req.body === 'string' && req.body.trim()
      ? JSON.parse(req.body)
      : (req.body || {});
    const endpoint = process.env.APPWRITE_FUNCTION_API_ENDPOINT || process.env.APPWRITE_ENDPOINT;
    const projectId = process.env.APPWRITE_FUNCTION_PROJECT_ID || process.env.APPWRITE_PROJECT_ID;
    const apiKey = req.headers['x-appwrite-key'] || process.env.APPWRITE_API_KEY;

    // Anonymous celebration push to AMTC Directors & Admins when someone prays
    // "Open the Door" to follow Jesus (zero PII transmitted, rate-limited per user).
    if (body.type === 'open_the_door_prayer') {
      const callerKey = String(
        req.headers['x-appwrite-user-id'] ||
        req.headers['x-forwarded-for'] ||
        'anon',
      ).trim();
      const nowMs = Date.now();
      const lastSent = recentPrayerPushes.get(callerKey) || 0;
      if (nowMs - lastSent < PRAYER_PUSH_COOLDOWN_MS) {
        log(`Rate-limited duplicate open_the_door_prayer push for caller.`);
        return res.json({ ok: true, pushSent: false, rateLimited: true });
      }
      recentPrayerPushes.set(callerKey, nowMs);
      if (recentPrayerPushes.size > 500) {
        const oldestKey = recentPrayerPushes.keys().next().value;
        recentPrayerPushes.delete(oldestKey);
      }

      const pushEndpoint = (process.env.ALIVE_MAIN_ENDPOINT || endpoint || '').replace(/\/v1\/?$/, '');
      const pushProjectId = process.env.ALIVE_MAIN_PROJECT_ID || projectId;
      const pushApiKey = process.env.ALIVE_MAIN_API_KEY || apiKey;
      const pushDatabaseId = process.env.ALIVE_MAIN_DATABASE_ID || '';

      if (!pushEndpoint || !pushProjectId || !pushApiKey) {
        return res.json({ ok: false, error: 'Push project credentials missing' }, 500);
      }

      const configuredTopics = String(process.env.FOLLOWUP_PUSH_TOPICS || 'admins,directors')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean);
      const users = await discoverAdminAndAmtcUsers({
        baseUrl: pushEndpoint,
        projectId: pushProjectId,
        apiKey: pushApiKey,
        databaseId: pushDatabaseId,
        log,
      });

      const pushRes = await fetch(`${pushEndpoint}/v1/messaging/messages/push`, {
        method: 'POST',
        headers: {
          'X-Appwrite-Project': pushProjectId,
          'X-Appwrite-Key': pushApiKey,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          messageId: uniqueId(),
          title: 'Praise God! Someone opened the door to Jesus',
          body: 'A Wonder Junction player just prayed the Open the Door prayer to follow Jesus. Pause and lift them up in prayer right now.',
          topics: configuredTopics,
          users,
          targets: [],
          data: {
            type: 'open_the_door_prayer',
            app: 'wonder_junction',
          },
          icon: 'ic_notification',
          color: '#0F9A07',
          sound: 'default',
          priority: 'high',
          draft: false,
        }),
      });

      if (!pushRes.ok) {
        const errText = await pushRes.text();
        error(`Open-the-door push failed: ${pushRes.status} ${errText}`);
        return res.json({ ok: false, error: errText }, 502);
      }

      const msg = await pushRes.json();
      log(`Open-the-door AMTC push sent: ${msg.$id} (users=${users.length})`);
      return res.json({ ok: true, pushSent: true, pushMessageId: msg.$id, userCount: users.length });
    }

    const requestId = String(body.requestId || '').trim();
    if (!requestId) {
      return res.json({ ok: false, error: 'Missing requestId' }, 400);
    }

    const databaseId = process.env.APPWRITE_DATABASE_ID || 'wonder_junction_db';
    const collectionId = process.env.FOLLOWUP_COLLECTION_ID || 'followup_requests';

    if (!endpoint || !projectId || !apiKey) {
      return res.json({ ok: false, error: 'Missing Appwrite environment config' }, 500);
    }

    const base = endpoint.replace(/\/v1\/?$/, '');
    const appwriteHeaders = {
      'X-Appwrite-Project': projectId,
      'X-Appwrite-Key': apiKey,
      'X-Appwrite-Response-Format': '1.8.0',
    };
    let docRes = await fetch(
      `${base}/v1/tablesdb/${encodeURIComponent(databaseId)}/tables/${encodeURIComponent(collectionId)}/rows/${encodeURIComponent(requestId)}`,
      { headers: appwriteHeaders },
    );
    if (!docRes.ok && docRes.status === 404) {
      docRes = await fetch(
        `${base}/v1/databases/${encodeURIComponent(databaseId)}/collections/${encodeURIComponent(collectionId)}/documents/${encodeURIComponent(requestId)}`,
        { headers: appwriteHeaders },
      );
    }
    if (!docRes.ok) {
      return res.json({ ok: false, error: 'Follow-up request not found' }, 404);
    }

    const doc = await docRes.json();
    if (!doc.consentAt || doc.status === 'withdrawn') {
      log(`Skipping alert for ${requestId}: missing consent or withdrawn`);
      return res.json({ ok: true, skipped: true });
    }

    const optionLabel = OPTION_LABELS[doc.option] || 'Follow-up request';

    // 1. Send urgent email alert via Resend.
    const resendKey = process.env.RESEND_API_KEY;
    const teamEmail = process.env.ALIVE_FOLLOWUP_TEAM_EMAIL || 'app@alivenigeria.org';
    const sender = process.env.SENDER_EMAIL || 'Wonder App <wj-msg@app.alivenigeria.org>';
    const replyTo = process.env.REPLY_TO_EMAIL || 'app@alivenigeria.org';

    let emailSent = false;
    if (resendKey) {
      const html = `
        <div style="font-family: sans-serif; color: #0B3D12;">
          <h2>Wonder Junction · Urgent Follow-up Request (10-min SLA)</h2>
          <p><strong>Choice:</strong> ${escapeHtml(optionLabel)}</p>
          <p><strong>First name:</strong> ${escapeHtml(doc.firstName || 'Not provided')}</p>
          <p><strong>Email:</strong> ${escapeHtml(doc.email || '—')}</p>
          <p><strong>Phone / WhatsApp:</strong> ${escapeHtml(doc.phone || '—')}</p>
          <p><strong>Preferred contact:</strong> ${escapeHtml(doc.preferredContact)}</p>
          <p><strong>Location:</strong> ${escapeHtml([doc.city, doc.country].filter(Boolean).join(', '))}</p>
          <p><strong>Language:</strong> ${escapeHtml(doc.language)}</p>
          <p><strong>Question / reason note:</strong> ${escapeHtml(doc.note || '—')}</p>
          <p style="font-size: 12px; color: #2F6B36;">
            Consent v${escapeHtml(doc.consentTextVersion)} recorded at ${escapeHtml(doc.consentAt)}.
            <strong>Target response time: within 10 minutes.</strong>
          </p>
        </div>
      `;

      const mailRes = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${resendKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: sender,
          to: [teamEmail],
          reply_to: replyTo,
          subject: `[10-min SLA · Wonder Junction] ${optionLabel} (${doc.country || 'Unknown'})`,
          html,
        }),
      });

      if (!mailRes.ok) {
        const txt = await mailRes.text();
        error(`Resend failed: ${txt}`);
      } else {
        emailSent = true;
      }
    } else {
      log('RESEND_API_KEY not configured; email alert skipped.');
    }

    // 2. Send immediate Appwrite Push notification to Admins + AMTC Directors.
    const pushEndpoint = (process.env.ALIVE_MAIN_ENDPOINT || endpoint).replace(/\/v1\/?$/, '');
    const pushProjectId = process.env.ALIVE_MAIN_PROJECT_ID || projectId;
    const pushApiKey = process.env.ALIVE_MAIN_API_KEY || apiKey;
    const pushDatabaseId = process.env.ALIVE_MAIN_DATABASE_ID || '';

    const pushResult = await sendAdminPush({
      pushBaseUrl: pushEndpoint,
      pushProjectId,
      pushApiKey,
      pushDatabaseId,
      requestId,
      doc,
      optionLabel,
      log,
    });

    if (!pushResult.pushSent) {
      log(`Push dispatch notice: ${pushResult.reason}`);
    }

    return res.json({
      ok: emailSent || pushResult.pushSent,
      emailSent,
      ...pushResult,
    });
  } catch (e) {
    error(`followupAlert failed: ${e.message}`);
    return res.json({ ok: false, error: 'Internal alert error' }, 500);
  }
};
