export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const headers = { 'Content-Type': 'application/json; charset=utf-8' };

    if (request.method === 'GET' && url.pathname === '/api/health') {
      return new Response(JSON.stringify({ ok: true, app: 'chto-pozhrat-cf-sync' }), { headers });
    }

    if (request.method === 'POST' && url.pathname === '/api/sync/merge') {
      const token = (request.headers.get('x-family-token') || '').replace(/[^a-f0-9]/gi, '').slice(0, 64);
      if (token.length < 16) {
        return new Response(JSON.stringify({ ok: false, error: 'Invalid X-Family-Token' }), { status: 401, headers });
      }
      const incoming = await request.json().catch(() => ({}));
      const rawCurrent = await env.FAMILY_SYNC_KV.get(token);
      const current = rawCurrent ? JSON.parse(rawCurrent) : {};
      const merged = mergePayloads(current, incoming);
      await env.FAMILY_SYNC_KV.put(token, JSON.stringify(merged));
      return new Response(JSON.stringify(merged), { headers });
    }

    return new Response(JSON.stringify({ ok: false, error: 'Not found' }), { status: 404, headers });
  },
};

function mergeByTs(a = [], b = []) {
  const m = new Map();
  for (const x of a) if (x?.id) m.set(x.id, x);
  for (const x of b) {
    if (!x?.id) continue;
    const p = m.get(x.id);
    if (!p || Number(x.updatedAt || 0) > Number(p.updatedAt || 0)) m.set(x.id, x);
  }
  return [...m.values()];
}

function mergePayloads(local = {}, remote = {}) {
  const flags = { ...(local.shoppingCheckFlags || {}) };
  for (const [k, v] of Object.entries(remote.shoppingCheckFlags || {})) {
    const p = flags[k];
    if (!p || Number(v?.updatedAt || 0) > Number(p?.updatedAt || 0)) flags[k] = v;
  }
  return {
    schemaVersion: Math.max(Number(local.schemaVersion || 1), Number(remote.schemaVersion || 1)),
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
