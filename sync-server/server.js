'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');

const PORT = Number(process.env.PORT || 18550);
const DATA_DIR = process.env.DATA_DIR || path.join(__dirname, 'data');

fs.mkdirSync(DATA_DIR, { recursive: true });

function statePathForToken(tokenHash) {
  const safe = String(tokenHash || '').replace(/[^a-f0-9]/gi, '').slice(0, 64);
  if (safe.length < 16) return null;
  return path.join(DATA_DIR, `${safe}.json`);
}

function mergeByTimestamp(localArr = [], remoteArr = []) {
  const map = new Map();
  for (const item of localArr) {
    if (item && item.id) map.set(item.id, item);
  }
  for (const item of remoteArr) {
    if (!item || !item.id) continue;
    const prev = map.get(item.id);
    if (!prev || Number(item.updatedAt || 0) > Number(prev.updatedAt || 0)) {
      map.set(item.id, item);
    }
  }
  return [...map.values()];
}

function mergePayloads(local = {}, remote = {}) {
  const mergedFlags = { ...(local.shoppingCheckFlags || {}) };
  for (const [k, v] of Object.entries(remote.shoppingCheckFlags || {})) {
    const prev = mergedFlags[k];
    if (!prev || Number(v?.updatedAt || 0) > Number(prev?.updatedAt || 0)) {
      mergedFlags[k] = v;
    }
  }
  return {
    schemaVersion: Math.max(Number(local.schemaVersion || 1), Number(remote.schemaVersion || 1)),
    products: mergeByTimestamp(local.products, remote.products),
    recipes: mergeByTimestamp(local.recipes, remote.recipes),
    members: mergeByTimestamp(local.members, remote.members),
    votes: mergeByTimestamp(local.votes, remote.votes),
    mealSlots: mergeByTimestamp(local.mealSlots, remote.mealSlots),
    shoppingManualItems: mergeByTimestamp(local.shoppingManualItems, remote.shoppingManualItems),
    shoppingCheckFlags: mergedFlags,
    weightLog: mergeByTimestamp(local.weightLog, remote.weightLog),
    updatedAt: Math.max(Number(local.updatedAt || 0), Number(remote.updatedAt || 0)),
  };
}

const server = http.createServer((req, res) => {
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  if (req.method === 'GET' && req.url === '/api/health') {
    res.statusCode = 200;
    return res.end(JSON.stringify({ ok: true, app: 'chto-pozhrat-sync-server' }));
  }

  if (req.method === 'POST' && req.url === '/api/sync/merge') {
    const token = req.headers['x-family-token'];
    const filePath = statePathForToken(token);
    if (!filePath) {
      res.statusCode = 401;
      return res.end(JSON.stringify({ ok: false, error: 'Missing valid X-Family-Token' }));
    }

    let body = '';
    req.setEncoding('utf8');
    req.on('data', (chunk) => {
      body += chunk;
      if (body.length > 10 * 1024 * 1024) req.destroy();
    });
    req.on('end', () => {
      try {
        const incoming = JSON.parse(body || '{}');
        const current = fs.existsSync(filePath)
          ? JSON.parse(fs.readFileSync(filePath, 'utf8'))
          : {};
        const merged = mergePayloads(current, incoming);
        fs.writeFileSync(filePath, JSON.stringify(merged), 'utf8');
        res.statusCode = 200;
        res.end(JSON.stringify(merged));
      } catch (e) {
        res.statusCode = 400;
        res.end(JSON.stringify({ ok: false, error: e.message }));
      }
    });
    return;
  }

  res.statusCode = 404;
  res.end(JSON.stringify({ ok: false, error: 'Not found' }));
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`[chto-pozhrat-sync] listening on 0.0.0.0:${PORT}, data=${DATA_DIR}`);
});
