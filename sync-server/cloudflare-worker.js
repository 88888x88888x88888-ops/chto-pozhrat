const MAX_BODY_BYTES = 4 * 1024 * 1024;
const MAX_PHOTO_RAW_BYTES = 1024 * 1024;
const ALLOWED_IMAGE_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);

const CORS_HEADERS = {
  'Content-Type': 'application/json; charset=utf-8',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-Family-Token',
  'Access-Control-Expose-Headers': 'X-Sync-Written',
};

function jsonResponse(payload, status = 200, extraHeaders = {}) {
  return new Response(typeof payload === 'string' ? payload : JSON.stringify(payload), {
    status,
    headers: { ...CORS_HEADERS, ...extraHeaders },
  });
}

function validateToken(request) {
  const rawToken = (request.headers.get('x-family-token') || '').trim().toLowerCase();
  return /^[a-f0-9]{32,64}$/.test(rawToken) ? rawToken : null;
}

function base64ToBytes(b64) {
  const clean = String(b64 || '').replace(/\s+/g, '');
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return { clean, bytes };
}

async function sha256Hex32(bytes) {
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('')
    .slice(0, 32);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    if (request.method === 'GET' && url.pathname === '/api/health') {
      return jsonResponse({
        ok: true,
        app: 'chto-pozhrat-cf-sync',
        storage: 'd1',
        version: '1.3.2',
        photos: true,
      });
    }

    if (request.method === 'POST' && url.pathname === '/api/photos/exists') {
      const rawToken = validateToken(request);
      if (!rawToken) {
        return jsonResponse({ ok: false, error: 'Invalid X-Family-Token' }, 401);
      }

      let body;
      try {
        body = await request.json();
      } catch {
        return jsonResponse({ ok: false, error: 'Invalid JSON payload' }, 400);
      }

      const rawIds = Array.isArray(body?.ids) ? body.ids : [];
      const ids = [];
      const seen = new Set();
      for (const id of rawIds) {
        const clean = String(id || '').trim().toLowerCase();
        if (/^[a-f0-9]{32}$/.test(clean) && !seen.has(clean)) {
          seen.add(clean);
          ids.push(clean);
          if (ids.length >= 100) break;
        }
      }

      if (ids.length === 0) {
        return jsonResponse({ ok: true, existing: [] });
      }

      const placeholders = ids.map(() => '?').join(', ');
      const res = await env.FAMILY_SYNC_DB.prepare(
        `SELECT photo_id FROM family_photos WHERE photo_id IN (${placeholders})`
      )
        .bind(...ids)
        .all();

      const existing = (res?.results || []).map((r) => r.photo_id);
      return jsonResponse({ ok: true, existing });
    }

    if (request.method === 'POST' && url.pathname === '/api/photos') {
      const rawToken = validateToken(request);
      if (!rawToken) {
        return jsonResponse({ ok: false, error: 'Invalid X-Family-Token' }, 401);
      }

      const contentLength = Number(request.headers.get('content-length') || 0);
      if (contentLength > MAX_BODY_BYTES) {
        return jsonResponse({ ok: false, error: 'Payload too large' }, 413);
      }

      let body;
      try {
        body = await request.json();
      } catch {
        return jsonResponse({ ok: false, error: 'Invalid JSON payload' }, 400);
      }

      const contentType = String(body?.contentType || '').trim().toLowerCase();
      if (!ALLOWED_IMAGE_MIMES.has(contentType)) {
        return jsonResponse({ ok: false, error: 'Unsupported image contentType' }, 400);
      }

      let decoded;
      try {
        decoded = base64ToBytes(body?.dataBase64);
      } catch {
        return jsonResponse({ ok: false, error: 'Invalid base64 image data' }, 400);
      }

      if (decoded.bytes.length === 0 || decoded.bytes.length > MAX_PHOTO_RAW_BYTES) {
        return jsonResponse({ ok: false, error: 'Photo exceeds 1 MB limit or is empty' }, 413);
      }

      const photoId = await sha256Hex32(decoded.bytes);
      await env.FAMILY_SYNC_DB.prepare(
        'INSERT OR IGNORE INTO family_photos (photo_id, content_type, data_b64, size_bytes, created_at) ' +
          'VALUES (?, ?, ?, ?, ?)'
      )
        .bind(photoId, contentType, decoded.clean, decoded.bytes.length, Date.now())
        .run();

      return jsonResponse({
        ok: true,
        photoId,
        url: `${url.origin}/api/photos/${photoId}`,
      });
    }

    const photoMatch =
      request.method === 'GET' ? /^\/api\/photos\/([a-f0-9]{32})$/.exec(url.pathname) : null;
    if (photoMatch) {
      const photoId = photoMatch[1].toLowerCase();
      const row = await env.FAMILY_SYNC_DB.prepare(
        'SELECT content_type, data_b64 FROM family_photos WHERE photo_id = ?'
      )
        .bind(photoId)
        .first();

      if (!row?.data_b64) {
        return jsonResponse({ ok: false, error: 'Photo not found' }, 404);
      }

      const { bytes } = base64ToBytes(row.data_b64);
      return new Response(bytes, {
        status: 200,
        headers: {
          'Content-Type': row.content_type || 'image/jpeg',
          'Cache-Control': 'public, max-age=31536000, immutable',
          'Access-Control-Allow-Origin': '*',
        },
      });
    }

    if (request.method === 'POST' && url.pathname === '/api/sync/merge') {
      const rawToken = validateToken(request);
      if (!rawToken) {
        return jsonResponse({ ok: false, error: 'Invalid X-Family-Token' }, 401);
      }

      const contentLength = Number(request.headers.get('content-length') || 0);
      if (contentLength > MAX_BODY_BYTES) {
        return jsonResponse({ ok: false, error: 'Payload too large (max 4 MB)' }, 413);
      }

      const rawBody = await request.text();
      const byteLength = new TextEncoder().encode(rawBody).length;
      if (byteLength > MAX_BODY_BYTES) {
        return jsonResponse({ ok: false, error: 'Payload too large (max 4 MB)' }, 413);
      }

      let incoming;
      try {
        incoming = rawBody ? JSON.parse(rawBody) : {};
      } catch {
        return jsonResponse({ ok: false, error: 'Invalid JSON payload' }, 400);
      }
      if (!incoming || typeof incoming !== 'object' || Array.isArray(incoming)) {
        return jsonResponse({ ok: false, error: 'Payload must be a JSON object' }, 400);
      }

      const row = await env.FAMILY_SYNC_DB.prepare(
        'SELECT payload FROM family_sync WHERE token = ?'
      )
        .bind(rawToken)
        .first();

      const rawCurrent = row?.payload || '';
      const current = rawCurrent ? JSON.parse(rawCurrent) : {};
      const merged = mergePayloads(current, incoming);
      const mergedJson = JSON.stringify(merged);

      const written = mergedJson !== rawCurrent;
      if (written) {
        await env.FAMILY_SYNC_DB.prepare(
          'INSERT INTO family_sync (token, payload, updated_at, modified_at) VALUES (?, ?, ?, ?) ' +
            'ON CONFLICT(token) DO UPDATE SET payload = excluded.payload, updated_at = excluded.updated_at, modified_at = excluded.modified_at'
        )
          .bind(rawToken, mergedJson, Number(merged.updatedAt || 0), Date.now())
          .run();
      }

      return jsonResponse(mergedJson, 200, { 'X-Sync-Written': written ? '1' : '0' });
    }

    return jsonResponse({ ok: false, error: 'Not found' }, 404);
  },
};

function mergeByTs(a = [], b = []) {
  const m = new Map();
  for (const x of Array.isArray(a) ? a : []) {
    if (x && typeof x === 'object' && x.id) m.set(x.id, x);
  }
  for (const x of Array.isArray(b) ? b : []) {
    if (!x || typeof x !== 'object' || !x.id) continue;
    const p = m.get(x.id);
    if (!p || Number(x.updatedAt || 0) > Number(p.updatedAt || 0)) {
      m.set(x.id, x);
    }
  }
  return [...m.values()];
}

function mergePayloads(local = {}, remote = {}) {
  const flags = { ...(local.shoppingCheckFlags || {}) };
  for (const [k, v] of Object.entries(remote.shoppingCheckFlags || {})) {
    const p = flags[k];
    if (!p || Number(v?.updatedAt || 0) > Number(p?.updatedAt || 0)) {
      flags[k] = v;
    }
  }

  const supporterUnlocked = Boolean(local.supporterUnlocked || remote.supporterUnlocked);
  const localSupTs = Number(local.supporterUpdatedAt || 0);
  const remoteSupTs = Number(remote.supporterUpdatedAt || 0);
  const useRemoteSupporter = remoteSupTs > localSupTs;
  const supporterKind = supporterUnlocked
    ? useRemoteSupporter
      ? String(remote.supporterKind || '')
      : String(local.supporterKind || remote.supporterKind || '')
    : '';
  const supporterUpdatedAt = Math.max(localSupTs, remoteSupTs);

  const localHoliday = local.holidayPlan && typeof local.holidayPlan === 'object' ? local.holidayPlan : {};
  const remoteHoliday = remote.holidayPlan && typeof remote.holidayPlan === 'object' ? remote.holidayPlan : {};
  const holidayPlan =
    Number(remoteHoliday.updatedAt || 0) > Number(localHoliday.updatedAt || 0)
      ? remoteHoliday
      : Object.keys(localHoliday).length > 0
        ? localHoliday
        : remoteHoliday;

  const localGuestTs = Number(local.extraGuestUpdatedAt || 0);
  const remoteGuestTs = Number(remote.extraGuestUpdatedAt || 0);
  const useRemoteGuest = remoteGuestTs > localGuestTs;
  const extraGuestServings = useRemoteGuest
    ? Number(remote.extraGuestServings || 0)
    : Number(local.extraGuestServings || 0);
  const extraGuestUpdatedAt = Math.max(localGuestTs, remoteGuestTs);

  return {
    schemaVersion: Math.max(Number(local.schemaVersion || 2), Number(remote.schemaVersion || 2)),
    supporterUnlocked,
    supporterKind,
    supporterUpdatedAt,
    holidayPlan,
    extraGuestServings,
    extraGuestUpdatedAt,
    products: mergeByTs(local.products, remote.products),
    recipes: mergeByTs(local.recipes, remote.recipes),
    members: mergeByTs(local.members, remote.members),
    votes: mergeByTs(local.votes, remote.votes),
    mealSlots: mergeByTs(local.mealSlots, remote.mealSlots),
    shoppingManualItems: mergeByTs(local.shoppingManualItems, remote.shoppingManualItems),
    shoppingCheckFlags: flags,
    weightLog: mergeByTs(local.weightLog, remote.weightLog),
    updatedAt: Math.max(Number(local.updatedAt || 0), Number(remote.updatedAt || 0)),
  };
}
