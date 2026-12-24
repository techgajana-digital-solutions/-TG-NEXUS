import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const SA_PATH = path.resolve('serviceAccountKey.json');
const TARGET_PROJECT_ID = 'tg-nexus-f11dd';
const ADMIN_EMAIL = '36seran@gmail.com';

if (!fs.existsSync(SA_PATH)) {
  console.error('ERROR: serviceAccountKey.json not found in project root.');
  process.exit(1);
}

const sa = JSON.parse(fs.readFileSync(SA_PATH, 'utf8'));
if (
  sa.type !== 'service_account' ||
  sa.project_id !== TARGET_PROJECT_ID ||
  !sa.client_email ||
  !sa.private_key
) {
  console.error(
    `ERROR: Invalid serviceAccountKey.json or project_id mismatch (got ${sa.project_id}).`,
  );
  process.exit(1);
}

function base64url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

async function getAccessToken() {
  const now = Math.floor(Date.now() / 1000);
  const header = base64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const payload = base64url(
    JSON.stringify({
      iss: sa.client_email,
      scope:
        'https://www.googleapis.com/auth/cloud-platform https://www.googleapis.com/auth/identitytoolkit',
      aud: sa.token_uri,
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${payload}`;
  const sign = crypto.createSign('RSA-SHA256');
  sign.update(unsigned);
  const signature = sign
    .sign(sa.private_key, 'base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

  const res = await fetch(sa.token_uri, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${signature}`,
    }),
  });
  const data = await res.json();
  if (!res.ok) {
    throw new Error(`OAuth token error: ${JSON.stringify(data)}`);
  }
  return data.access_token;
}

async function lookupAuthUser(token) {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${TARGET_PROJECT_ID}/accounts:lookup`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ email: [ADMIN_EMAIL] }),
    },
  );
  const data = await res.json();
  if (!res.ok) {
    throw new Error(`Auth lookup failed: ${JSON.stringify(data)}`);
  }
  if (!data.users || data.users.length === 0) {
    console.error(
      `ERROR: ${ADMIN_EMAIL} does NOT exist in Firebase Authentication.`,
    );
    process.exit(1);
  }
  return data.users[0];
}

async function ensureCustomClaims(token, authUser) {
  let currentClaims = {};
  if (authUser.customAttributes) {
    try {
      currentClaims = JSON.parse(authUser.customAttributes);
    } catch {}
  }
  if (currentClaims.role === 'admin' && currentClaims.status === 'active') {
    console.log('Auth custom claims already verified: role=admin, status=active');
    return;
  }

  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${TARGET_PROJECT_ID}/accounts:update`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        localId: authUser.localId,
        customAttributes: JSON.stringify({ role: 'admin', status: 'active' }),
      }),
    },
  );
  const data = await res.json();
  if (!res.ok) {
    throw new Error(`Custom claims update failed: ${JSON.stringify(data)}`);
  }
  console.log('Auth custom claims updated: role=admin, status=active');
}

async function verifyAndSyncFirestoreUser(token, uid) {
  const docUrl = `https://firestore.googleapis.com/v1/projects/${TARGET_PROJECT_ID}/databases/(default)/documents/users/${uid}`;
  const getRes = await fetch(docUrl, {
    headers: { Authorization: `Bearer ${token}` },
  });

  const nowIso = new Date().toISOString();
  let existingFields = null;
  if (getRes.status === 200) {
    const existingDoc = await getRes.json();
    existingFields = existingDoc.fields || {};
  } else if (getRes.status !== 404) {
    const errText = await getRes.text();
    throw new Error(`Firestore read failed (${getRes.status}): ${errText}`);
  }

  const desired = {
    uid: { stringValue: uid },
    name: { stringValue: 'Admin' },
    email: { stringValue: ADMIN_EMAIL },
    role: { stringValue: 'admin' },
    status: { stringValue: 'active' },
    passwordSetupStatus: { stringValue: 'completed' },
    createdAt: existingFields?.createdAt?.timestampValue
      ? existingFields.createdAt
      : { timestampValue: nowIso },
    updatedAt: { timestampValue: nowIso },
  };

  if (!existingFields) {
    const createRes = await fetch(docUrl, {
      method: 'PATCH',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ fields: desired }),
    });
    if (!createRes.ok) {
      throw new Error(`Firestore create failed: ${await createRes.text()}`);
    }
    console.log(`Firestore document users/${uid} CREATED.`);
  } else {
    const updates = {};
    const updateMasks = [];
    for (const [key, val] of Object.entries(desired)) {
      if (key === 'updatedAt') continue;
      const cur = existingFields[key];
      const changed =
        !cur ||
        (val.stringValue !== undefined && cur.stringValue !== val.stringValue) ||
        (val.timestampValue !== undefined &&
          cur.timestampValue !== val.timestampValue);
      if (changed) {
        updates[key] = val;
        updateMasks.push(key);
      }
    }

    if (updateMasks.length > 0) {
      updates.updatedAt = desired.updatedAt;
      updateMasks.push('updatedAt');
      const maskQuery = updateMasks
        .map((m) => `updateMask.fieldPaths=${encodeURIComponent(m)}`)
        .join('&');
      const patchRes = await fetch(`${docUrl}?${maskQuery}`, {
        method: 'PATCH',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ fields: updates }),
      });
      if (!patchRes.ok) {
        throw new Error(`Firestore update failed: ${await patchRes.text()}`);
      }
      console.log(
        `Firestore document users/${uid} UPDATED fields: ${updateMasks.join(', ')}`,
      );
    } else {
      console.log(
        `Firestore document users/${uid} already matches all required fields.`,
      );
    }
  }

  // Re-read to confirm persisted state
  const verifyRes = await fetch(docUrl, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!verifyRes.ok) {
    throw new Error(`Firestore verification read failed: ${await verifyRes.text()}`);
  }
  const verifiedDoc = await verifyRes.json();
  const f = verifiedDoc.fields || {};
  console.log('VERIFIED FIRESTORE ADMIN DOC:', JSON.stringify({
    uid: f.uid?.stringValue,
    name: f.name?.stringValue,
    email: f.email?.stringValue,
    role: f.role?.stringValue,
    status: f.status?.stringValue,
    passwordSetupStatus: f.passwordSetupStatus?.stringValue,
    createdAt: f.createdAt?.timestampValue,
    updatedAt: f.updatedAt?.timestampValue,
  }));
}

const token = await getAccessToken();
const authUser = await lookupAuthUser(token);
console.log(`VERIFIED AUTH USER: uid=${authUser.localId}, email=${authUser.email}`);
await ensureCustomClaims(token, authUser);
await verifyAndSyncFirestoreUser(token, authUser.localId);
