const MAX_BODY_BYTES = 4 * 1024 * 1024;

const CORS_HEADERS = {
  'Content-Type': 'application/json; charset=utf-8',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-Family-Token',
};

function jsonResponse(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: CORS_HEADERS,
  });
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
        version: '1.3.0',
      });
    }

    if (request.method === 'POST' && url.pathname === '/api/sync/merge') {
      const rawToken = (request.headers.get('x-family-token') || '').trim().toLowerCase();
      if (!/^[a-f0-9]{32,64}$/.test(rawToken)) {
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

      const rawCurrent = await env.FAMILY_SYNC_KV.get(rawToken);
      const current = rawCurrent ? JSON.parse(rawCurrent) : {};
      const merged = mergePayloads(current, incoming);
      await env.FAMILY_SYNC_KV.put(rawToken, JSON.stringify(merged));
      return jsonResponse(merged, 200);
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
