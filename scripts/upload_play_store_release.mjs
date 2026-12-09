#!/usr/bin/env node
// Automated Google Play Store AAB Uploader for Wonder Junction (Android Publisher API v3).
// Adapted from alive-ng-app's Play Store release script.
// Usage: node scripts/upload_play_store_release.mjs [internal|alpha|beta|production] [--check]

import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

if (fs.existsSync('.env')) {
  for (const raw of fs.readFileSync('.env', 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq > 0) {
      const k = line.slice(0, eq).trim();
      const v = line.slice(eq + 1).trim();
      if (!process.env[k]) process.env[k] = v;
    }
  }
}

const PACKAGE_NAME = process.env.ANDROID_PACKAGE_NAME || 'com.alive.wonderjunction';
const TRACK = (process.argv[2] && !process.argv[2].startsWith('--'))
  ? process.argv[2]
  : (process.env.PLAY_STORE_TRACK || 'production');
const CHECK_ONLY = process.argv.includes('--check');
const UPDATE_LISTING_ONLY = process.argv.includes('--update-listing');
const UPLOAD_ASSETS_ONLY = process.argv.includes('--upload-assets');
const AAB_PATH = path.resolve(
  process.env.ANDROID_AAB_PATH || 'build/app/outputs/bundle/release/app-release.aab',
);

function getVersionName() {
  try {
    const content = fs.readFileSync('pubspec.yaml', 'utf8');
    const match = content.match(/^version:\s*([^\s+]+)/m);
    return match ? match[1] : '1.0.0';
  } catch {
    return '1.0.0';
  }
}

function loadServiceAccount() {
  if (process.env.PLAY_STORE_SERVICE_ACCOUNT_JSON) {
    return JSON.parse(process.env.PLAY_STORE_SERVICE_ACCOUNT_JSON);
  }
  const candidates = [
    process.env.PLAY_STORE_SERVICE_ACCOUNT_PATH,
    'android/play-store-service-account.json',
    '../alive-ng-app/android/play-store-service-account.json',
  ].filter(Boolean);
  for (const candidate of candidates) {
    const resolved = path.resolve(candidate);
    if (fs.existsSync(resolved)) {
      return JSON.parse(fs.readFileSync(resolved, 'utf8'));
    }
  }
  throw new Error(
    'Play Store service account JSON not found. Place it at android/play-store-service-account.json or set PLAY_STORE_SERVICE_ACCOUNT_PATH.',
  );
}

async function getAccessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  const header = Buffer.from(JSON.stringify({ alg: 'RS256', typ: 'JWT' })).toString('base64url');
  const claim = Buffer.from(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/androidpublisher',
      aud: sa.token_uri || 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  ).toString('base64url');

  const signer = crypto.createSign('RSA-SHA256');
  signer.update(`${header}.${claim}`);
  const signature = signer.sign(sa.private_key, 'base64url');

  const res = await fetch(sa.token_uri || 'https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${header}.${claim}.${signature}`,
    }),
  });
  if (!res.ok) {
    throw new Error(`OAuth token request failed: ${res.status} ${await res.text()}`);
  }
  return (await res.json()).access_token;
}

async function main() {
    if (!CHECK_ONLY && !UPDATE_LISTING_ONLY && !UPLOAD_ASSETS_ONLY && !fs.existsSync(AAB_PATH)) {
      throw new Error(`AAB not found at ${AAB_PATH}. Run "node scripts/build_release.mjs appbundle" first.`);
    }

    const sa = loadServiceAccount();
    console.log(`Authenticating with Google Play API as ${sa.client_email}...`);
    const token = await getAccessToken(sa);
    const baseUrl = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE_NAME}`;
    const uploadUrl = `https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/${PACKAGE_NAME}`;

    const editRes = await fetch(`${baseUrl}/edits`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({}),
    });
    if (!editRes.ok) {
      throw new Error(`Failed to create Play edit for ${PACKAGE_NAME}: ${editRes.status} ${await editRes.text()}`);
    }
    const { id: editId } = await editRes.json();
    console.log(`Edit opened: ${editId}`);

    if (UPDATE_LISTING_ONLY) {
      const detailsRes = await fetch(`${baseUrl}/edits/${editId}/details`, {
        method: 'PUT',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          defaultLanguage: 'en-US',
          contactEmail: 'app@alivenigeria.org',
          contactWebsite: 'https://alivenigeria.org',
        }),
      });
      if (!detailsRes.ok) {
        throw new Error(`Failed updating app details: ${detailsRes.status} ${await detailsRes.text()}`);
      }

      const listingPayload = {
        language: 'en-US',
        title: 'Wonder Junction',
        shortDescription:
          'Where everyday struggles meet wisdom. Calm puzzles to pause & find your way.',
        fullDescription:
          `Wonder Junction is a calm, thoughtful puzzle game designed by ALIVE-NG — puzzles that bring peace today and deeper understanding over time.\n\n` +
          `THREE CALM PUZZLE MODES\n` +
          `• Path Matching: Connect thoughts, habits, and steps along a peaceful route\n` +
          `• Word Assembly: Rebuild meaningful reflections one word at a time\n` +
          `• Everyday Choice Scenarios: Respond with patience, honesty, and care across real-life situations\n\n` +
          `PROGRESSIVE STATION JOURNEY\n` +
          `• Begin with the 6-scene First Journey to shape puzzle topics around what matters most to you\n` +
          `• Play 20 handcrafted levels in Arrivals and unlock new station lines — Crossroads, Lantern Line, Bridge Line, and Home Station — as you reflect and grow\n` +
          `• No countdown pressure, no harsh timers, and no shaming screens — skip a puzzle or ask for a gentle hint anytime\n\n` +
          `DAILY RHYTHM & ACCESSIBILITY\n` +
          `• Check in with short daily puzzles and build gentle streaks protected by grace days\n` +
          `• Expand optional "Think about it" prompts and "Tell me more" notes at your own pace\n` +
          `• Toggle Quiet Mode (sound-free play) and Reduce Motion in Settings\n` +
          `• Plays smoothly offline with no ads\n\n` +
          `PRIVACY & CONTROL FIRST\n` +
          `• Your progress stays on your device by default\n` +
          `• Optional "Save Your Journey" cloud sync when you choose\n` +
          `• Optional team connection or project support — nothing is ever shared without your explicit consent, and you can delete your data in one tap\n\n` +
          `Designed by ALIVE-NG`,
      };

      const putListing = await fetch(`${baseUrl}/edits/${editId}/listings/en-US`, {
        method: 'PUT',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(listingPayload),
      });
      if (!putListing.ok) {
        throw new Error(`Failed updating listing: ${putListing.status} ${await putListing.text()}`);
      }

      const commitRes = await fetch(`${baseUrl}/edits/${editId}:commit`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
      });
      if (!commitRes.ok) {
        throw new Error(`Failed committing listing edit: ${commitRes.status} ${await commitRes.text()}`);
      }
      console.log('Store listing & contact details updated and committed on Google Play!');
      return;
    }

    if (UPLOAD_ASSETS_ONLY) {
      const assetsDir = path.resolve('store_assets');
      const uploadImage = async (imageType, filePath) => {
        const buf = fs.readFileSync(filePath);
        const res = await fetch(
          `${uploadUrl}/edits/${editId}/listings/en-US/${imageType}?uploadType=media`,
          {
            method: 'POST',
            headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'image/png' },
            body: buf,
          },
        );
        if (!res.ok) {
          throw new Error(`Upload ${imageType} (${path.basename(filePath)}) failed: ${res.status} ${await res.text()}`);
        }
        console.log(`Uploaded ${imageType}: ${path.basename(filePath)}`);
      };

      // Replace existing phone screenshots with genuine in-app captures
      const delPhone = await fetch(
        `${baseUrl}/edits/${editId}/listings/en-US/phoneScreenshots`,
        { method: 'DELETE', headers: { Authorization: `Bearer ${token}` } },
      );
      if (!delPhone.ok && delPhone.status !== 404) {
        console.warn(`Clear phoneScreenshots notice: ${delPhone.status}`);
      }

      const phoneFiles = fs
        .readdirSync(assetsDir)
        .filter((f) => /^\d+_.*\.png$/i.test(f))
        .sort();
      for (const f of phoneFiles) {
        await uploadImage('phoneScreenshots', path.join(assetsDir, f));
      }

      const featurePath = path.join(assetsDir, 'feature_graphic_1024x500.png');
      if (fs.existsSync(featurePath)) {
        await fetch(`${baseUrl}/edits/${editId}/listings/en-US/featureGraphic`, {
          method: 'DELETE',
          headers: { Authorization: `Bearer ${token}` },
        });
        await uploadImage('featureGraphic', featurePath);
      }

      const iconPath = path.join(assetsDir, 'app_icon_512.png');
      if (fs.existsSync(iconPath)) {
        await fetch(`${baseUrl}/edits/${editId}/listings/en-US/icon`, {
          method: 'DELETE',
          headers: { Authorization: `Bearer ${token}` },
        });
        await uploadImage('icon', iconPath);
      }

      const commitRes = await fetch(`${baseUrl}/edits/${editId}:commit`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
      });
      if (!commitRes.ok) {
        throw new Error(`Commit assets failed: ${commitRes.status} ${await commitRes.text()}`);
      }
      console.log(`Committed ${phoneFiles.length} in-app phone screenshots, feature graphic & icon to Google Play!`);
      return;
    }

    if (CHECK_ONLY) {
      const tracksRes = await fetch(`${baseUrl}/edits/${editId}/tracks`, {
        headers: { Authorization: `Bearer ${token}` },
      });
      console.log('Tracks:', tracksRes.ok ? await tracksRes.text() : tracksRes.status);
      await fetch(`${baseUrl}/edits/${editId}`, {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${token}` },
      });
      return;
    }

    const aabBuffer = fs.readFileSync(AAB_PATH);
    console.log(`Uploading ${AAB_PATH} (${(aabBuffer.length / 1024 / 1024).toFixed(2)} MB)...`);
    const bundleRes = await fetch(`${uploadUrl}/edits/${editId}/bundles?uploadType=media`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/octet-stream' },
      body: aabBuffer,
    });
    if (!bundleRes.ok) {
      throw new Error(`Bundle upload failed: ${bundleRes.status} ${await bundleRes.text()}`);
    }
    const { versionCode } = await bundleRes.json();
    const versionName = getVersionName();
    const tracks = TRACK.split(',').map((t) => t.trim()).filter(Boolean);

    for (const targetTrack of tracks) {
      const trackRes = await fetch(`${baseUrl}/edits/${editId}/tracks/${targetTrack}`, {
        method: 'PUT',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          track: targetTrack,
          releases: [
            {
              name: `${versionCode} (${versionName})`,
              versionCodes: [String(versionCode)],
              status: 'completed',
              releaseNotes: [
                {
                  language: 'en-US',
                  text:
                    `Wonder Junction v${versionName}:\n` +
                    `• Seamless Keep Walking flow, one-tap Continue, and an animated Guide gliding along your Junction path.\n` +
                    `• 2 new puzzle mechanics: Lighten the Load (Arrivals) & Stepping Stones 4x4 grid (Crossroads–Bridge).\n` +
                    `• Private "Open the Door" prayer moment with welcoming Scripture promises & lane-tailored journeys.`,
                },
              ],
            },
          ],
        }),
      });
      if (!trackRes.ok) {
        throw new Error(`Track update '${targetTrack}' failed: ${trackRes.status} ${await trackRes.text()}`);
      }
    }

    const commitRes = await fetch(`${baseUrl}/edits/${editId}:commit`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
    });
    if (!commitRes.ok) {
      throw new Error(`Commit edit failed: ${commitRes.status} ${await commitRes.text()}`);
    }
    console.log(`Published versionCode ${versionCode} (${versionName}) to [${tracks.join(', ')}] track(s).`);

    // Automatically publish latest production release metadata to Appwrite so
    // older installs see a calm "Update on Google Play" banner automatically.
    if (tracks.includes('production')) {
      const endpoint = (process.env.APPWRITE_ENDPOINT || 'https://api.alivenigeria.org/v1').replace(/\/v1\/?$/, '') + '/v1';
      const projectId = (process.env.WONDER_APPWRITE_PROJECT_ID || '').trim();
      const apiKey = (process.env.APPWRITE_API_KEY || process.env['APPWRITE-API-KEY'] || '').trim();
      const databaseId = (process.env.WONDER_APPWRITE_DATABASE_ID || 'wonder_junction_db').trim();
      if (projectId && apiKey) {
        const metaPayload = {
          latestVersion: versionName,
          latestBuild: Number(versionCode),
          playStoreUrl: `https://play.google.com/store/apps/details?id=${PACKAGE_NAME}`,
          releaseNotes: `Wonder Junction v${versionName} is now available on Google Play with fresh puzzles and improvements.`,
          updatedAt: new Date().toISOString(),
        };
        const headers = {
          'X-Appwrite-Project': projectId,
          'X-Appwrite-Key': apiKey,
          'Content-Type': 'application/json',
        };
        const rowUrl = `${endpoint}/tablesdb/${encodeURIComponent(databaseId)}/tables/app_meta/rows/latest_release`;
        let syncRes = await fetch(rowUrl, {
          method: 'PATCH',
          headers,
          body: JSON.stringify({ data: metaPayload }),
        });
        if (!syncRes.ok && syncRes.status === 404) {
          syncRes = await fetch(`${endpoint}/tablesdb/${encodeURIComponent(databaseId)}/tables/app_meta/rows`, {
            method: 'POST',
            headers,
            body: JSON.stringify({
              rowId: 'latest_release',
              data: metaPayload,
              permissions: ['read("any")'],
            }),
          });
        }
        if (syncRes.ok) {
          console.log(`Synced latest_release (${versionName}+${versionCode}) to Appwrite app_meta.`);
        } else {
          console.warn(`Appwrite app_meta sync notice (${syncRes.status}): ${await syncRes.text()}`);
        }
      }
    }
  }

  main().catch((err) => {
    console.error('Play Store Upload Error:', err.message);
    process.exit(1);
  });
