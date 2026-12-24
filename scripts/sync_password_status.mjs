import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const SA_PATH = path.resolve('serviceAccountKey.json');
const sa = JSON.parse(fs.readFileSync(SA_PATH, 'utf8'));
const projectId = sa.project_id;

const b64 = (s) =>
  Buffer.from(s)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

async function getAccessToken() {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.${b64(
    JSON.stringify({
      iss: sa.client_email,
      scope:
        'https://www.googleapis.com/auth/cloud-platform https://www.googleapis.com/auth/identitytoolkit',
      aud: sa.token_uri,
      iat: now,
      exp: now + 3600,
    }),
  )}`;
  const sig = crypto
    .createSign('RSA-SHA256')
    .update(unsigned)
    .sign(sa.private_key, 'base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

  const res = await fetch(sa.token_uri, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${sig}`,
    }),
  });
  const data = await res.json();
  return data.access_token;
}

const token = await getAccessToken();

// 1. Fetch all Firestore users with passwordSetupStatus == 'pending'
const listRes = await fetch(
  `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/users`,
  { headers: { Authorization: `Bearer ${token}` } },
);
const listData = await listRes.json();
const docs = listData.documents || [];

for (const doc of docs) {
  const f = doc.fields || {};
  const status = f.passwordSetupStatus?.stringValue;
  const uid = f.uid?.stringValue;
  const email = f.email?.stringValue;
  const updatedIso = f.updatedAt?.timestampValue;

  if (status !== 'pending' || !uid || !updatedIso) continue;

  const authRes = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${projectId}/accounts:lookup`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ localId: [uid] }),
    },
  );
  const authData = await authRes.json();
  const authUser = authData.users?.[0];
  if (!authUser?.passwordUpdatedAt) continue;

  const sentAtMs = Date.parse(updatedIso);
  const pwdUpdatedMs = Number(authUser.passwordUpdatedAt);

  if (pwdUpdatedMs > sentAtMs) {
    const nowIso = new Date().toISOString();
    await fetch(
      `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/users/${uid}?updateMask.fieldPaths=passwordSetupStatus&updateMask.fieldPaths=updatedAt`,
      {
        method: 'PATCH',
        headers: {
          Authorization: `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          fields: {
            passwordSetupStatus: { stringValue: 'completed' },
            updatedAt: { timestampValue: nowIso },
          },
        }),
      },
    );
    console.log(`Synced ${email} (${uid}) -> completed`);
  }
}
