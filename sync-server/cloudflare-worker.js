import { DurableObject } from 'cloudflare:workers';

const MAX_BODY_BYTES = 4 * 1024 * 1024;
const MAX_BOOK_BODY_BYTES = 3.5 * 1024 * 1024;
const MAX_PHOTO_RAW_BYTES = 1024 * 1024;
const ALLOWED_IMAGE_MIMES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const BOOK_CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

const CORS_HEADERS = {
  'Content-Type': 'application/json; charset=utf-8',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-Family-Token, X-Book-Token, X-Book-Edit-Token',
  'Access-Control-Expose-Headers': 'X-Sync-Written',
};

function jsonResponse(payload, status = 200, extraHeaders = {}) {
  return new Response(typeof payload === 'string' ? payload : JSON.stringify(payload), {
    status,
    headers: { ...CORS_HEADERS, ...extraHeaders },
  });
}

function htmlResponse(html, status = 200) {
  return new Response(html, {
    status,
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'public, max-age=120',
    },
  });
}

function escapeHtml(raw) {
  return String(raw || '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function validateHexToken(raw) {
  const clean = String(raw || '').trim().toLowerCase();
  return /^[a-f0-9]{32,64}$/.test(clean) ? clean : null;
}

function validateToken(request) {
  return validateHexToken(request.headers.get('x-family-token'));
}

function validatePhotoToken(request) {
  return (
    validateHexToken(request.headers.get('x-family-token')) ||
    validateHexToken(request.headers.get('x-book-token'))
  );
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

async function sha256Hex(input) {
  const data = typeof input === 'string' ? new TextEncoder().encode(input) : input;
  const digest = await crypto.subtle.digest('SHA-256', data);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function sha256Hex32(bytes) {
  return (await sha256Hex(bytes)).slice(0, 32);
}

function randomHex32() {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function generateBookCode() {
  const rnd = new Uint8Array(4);
  crypto.getRandomValues(rnd);
  let suffix = '';
  for (let i = 0; i < 4; i++) {
    suffix += BOOK_CODE_ALPHABET[rnd[i] % BOOK_CODE_ALPHABET.length];
  }
  return `BOOK-${suffix}`;
}

let booksSchemaReady = false;
async function ensureBooksTable(env) {
  if (booksSchemaReady) return;
  await env.FAMILY_SYNC_DB.prepare(
    'CREATE TABLE IF NOT EXISTS shared_cookbooks (' +
      'code TEXT PRIMARY KEY, ' +
      'edit_token_hash TEXT NOT NULL, ' +
      'title TEXT NOT NULL, ' +
      'author_name TEXT NOT NULL DEFAULT "", ' +
      'description TEXT NOT NULL DEFAULT "", ' +
      'tags_json TEXT NOT NULL DEFAULT "[]", ' +
      'recipe_count INTEGER NOT NULL DEFAULT 0, ' +
      'photo_count INTEGER NOT NULL DEFAULT 0, ' +
      'cover_photo_url TEXT NOT NULL DEFAULT "", ' +
      'is_public INTEGER NOT NULL DEFAULT 0, ' +
      'downloads INTEGER NOT NULL DEFAULT 0, ' +
      'payload_json TEXT NOT NULL, ' +
      'created_at INTEGER NOT NULL, ' +
      'updated_at INTEGER NOT NULL' +
      ')'
  ).run();
  await env.FAMILY_SYNC_DB.prepare(
    'CREATE INDEX IF NOT EXISTS idx_shared_cookbooks_public ' +
      'ON shared_cookbooks (is_public, downloads DESC, updated_at DESC)'
  ).run();
  booksSchemaReady = true;
}

export class FamilySignalHub extends DurableObject {
  async fetch(request) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname.endsWith('/ws')) {
      const pair = new WebSocketPair();
      const client = pair[0];
      const server = pair[1];
      this.ctx.acceptWebSocket(server);
      return new Response(null, { status: 101, webSocket: client });
    }

    if (request.method === 'POST' && url.pathname.endsWith('/broadcast')) {
      const msg = await request.text();
      for (const ws of this.ctx.getWebSockets()) {
        try {
          ws.send(msg);
        } catch {}
      }
      return new Response(JSON.stringify({ ok: true, clients: this.ctx.getWebSockets().length }), {
        headers: { 'Content-Type': 'application/json; charset=utf-8' },
      });
    }

    return new Response('Not found', { status: 404 });
  }

  webSocketMessage(ws, message) {
    if (typeof message !== 'string') return;
    if (message === 'ping') {
      try {
        ws.send('pong');
      } catch {}
      return;
    }
    try {
      const parsed = JSON.parse(message);
      if (parsed && parsed.type === 'shopping_check') {
        const frame = JSON.stringify(parsed);
        for (const peer of this.ctx.getWebSockets()) {
          if (peer === ws) continue;
          try {
            peer.send(frame);
          } catch {}
        }
      }
    } catch {}
  }

  webSocketClose() {}
  webSocketError() {}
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
        version: '1.5.0',
        photos: true,
        books: true,
        shoppingPush: Boolean(env.FAMILY_SIGNAL_HUB),
      });
    }

    // ─── Instant Shopping Push Signals (WebSocket + Atomic Check Update) ───
    if (request.method === 'GET' && url.pathname === '/api/shopping/ws') {
      const token = validateHexToken(url.searchParams.get('token'));
      if (!token) {
        return jsonResponse({ ok: false, error: 'Invalid token' }, 401);
      }
      if (!env.FAMILY_SIGNAL_HUB) {
        return jsonResponse({ ok: false, error: 'Shopping push hub not configured' }, 501);
      }
      const id = env.FAMILY_SIGNAL_HUB.idFromName(token);
      const stub = env.FAMILY_SIGNAL_HUB.get(id);
      return stub.fetch(request);
    }

    if (request.method === 'POST' && url.pathname === '/api/shopping/check') {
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

      const itemKey = String(body?.itemKey || body?.id || '').trim();
      if (!itemKey || itemKey.length > 200) {
        return jsonResponse({ ok: false, error: 'Missing itemKey' }, 400);
      }
      const checked = Boolean(body?.checked);
      const checkedBy = String(body?.checkedBy || '').trim().slice(0, 80);
      const updatedAt = Number(body?.updatedAt || Date.now());
      const incomingFlag = {
        id: itemKey,
        checked,
        checkedBy,
        updatedAt,
      };

      const row = await env.FAMILY_SYNC_DB.prepare(
        'SELECT payload FROM family_sync WHERE token = ?'
      )
        .bind(rawToken)
        .first();

      const current = row?.payload ? JSON.parse(row.payload) : { schemaVersion: 2 };
      const flags = { ...(current.shoppingCheckFlags || {}) };
      const prev = flags[itemKey];
      const finalFlag = prev && Number(prev.updatedAt || 0) > updatedAt ? prev : incomingFlag;
      flags[itemKey] = finalFlag;

      const nextUpdatedAt = Math.max(Number(current.updatedAt || 0), Number(finalFlag.updatedAt || 0));
      const nextState = {
        ...current,
        shoppingCheckFlags: flags,
        updatedAt: nextUpdatedAt,
      };

      await env.FAMILY_SYNC_DB.prepare(
        'INSERT INTO family_sync (token, payload, updated_at, modified_at) VALUES (?, ?, ?, ?) ' +
          'ON CONFLICT(token) DO UPDATE SET payload = excluded.payload, updated_at = excluded.updated_at, modified_at = excluded.modified_at'
      )
        .bind(rawToken, JSON.stringify(nextState), nextUpdatedAt, Date.now())
        .run();

      let pushed = false;
      if (env.FAMILY_SIGNAL_HUB) {
        try {
          const hubId = env.FAMILY_SIGNAL_HUB.idFromName(rawToken);
          const stub = env.FAMILY_SIGNAL_HUB.get(hubId);
          await stub.fetch('https://hub/broadcast', {
            method: 'POST',
            body: JSON.stringify({
              type: 'shopping_check',
              itemKey: finalFlag.id,
              checked: finalFlag.checked,
              checkedBy: finalFlag.checkedBy || '',
              updatedAt: finalFlag.updatedAt || Date.now(),
            }),
          });
          pushed = true;
        } catch {}
      }

      return jsonResponse({ ok: true, flag: finalFlag, pushed });
    }

    // ─── Photos (shared across Family Sync and Published Books) ───
    if (request.method === 'POST' && url.pathname === '/api/photos/exists') {
      const rawToken = validatePhotoToken(request);
      if (!rawToken) {
        return jsonResponse({ ok: false, error: 'Invalid photo auth token' }, 401);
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
      const rawToken = validatePhotoToken(request);
      if (!rawToken) {
        return jsonResponse({ ok: false, error: 'Invalid photo auth token' }, 401);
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

    // ─── Shared Cookbooks & Public Catalog ───
    if (request.method === 'POST' && url.pathname === '/api/books/publish') {
      await ensureBooksTable(env);

      const contentLength = Number(request.headers.get('content-length') || 0);
      if (contentLength > MAX_BOOK_BODY_BYTES) {
        return jsonResponse({ ok: false, error: 'Cookbook payload too large (max 3.5 MB)' }, 413);
      }

      const rawBody = await request.text();
      if (new TextEncoder().encode(rawBody).length > MAX_BOOK_BODY_BYTES) {
        return jsonResponse({ ok: false, error: 'Cookbook payload too large (max 3.5 MB)' }, 413);
      }

      let body;
      try {
        body = JSON.parse(rawBody || '{}');
      } catch {
        return jsonResponse({ ok: false, error: 'Invalid JSON payload' }, 400);
      }

      const pack = body?.pack;
      if (!pack || typeof pack !== 'object' || !Array.isArray(pack.recipes) || pack.recipes.length === 0) {
        return jsonResponse({ ok: false, error: 'Cookbook must contain at least 1 recipe' }, 400);
      }

      const title = String(body?.title || pack.bookTitle || 'Семейная книга рецептов')
        .trim()
        .slice(0, 120);
      const authorName = String(body?.authorName || pack.authorName || '')
        .trim()
        .slice(0, 80);
      const description = String(body?.description || '').trim().slice(0, 400);
      const isPublic = body?.isPublic ? 1 : 0;

      const recipes = pack.recipes;
      const recipeCount = recipes.length;
      let photoCount = 0;
      let coverPhotoUrl = '';
      const tagSet = new Set();
      for (const r of recipes) {
        if (!r || typeof r !== 'object') continue;
        const img = String(r.imagePath || '').trim();
        if (img.startsWith('https://') || img.startsWith('http://') || img.startsWith('data:image/')) {
          photoCount++;
          if (!coverPhotoUrl && img.startsWith('https://')) {
            coverPhotoUrl = img;
          }
        }
        if (Array.isArray(r.tags)) {
          for (const t of r.tags) {
            const cleanTag = String(t || '').trim();
            if (cleanTag && tagSet.size < 6) tagSet.add(cleanTag);
          }
        }
      }

      const normalizedPack = {
        ...pack,
        type: 'chto_pozhrat_cookbook',
        bookTitle: title,
        authorName,
      };
      const payloadJson = JSON.stringify(normalizedPack);
      const tagsJson = JSON.stringify([...tagSet]);
      const now = Date.now();

      const requestedCode = String(body?.code || '').trim().toUpperCase();
      const suppliedEditToken = String(body?.editToken || '').trim();

      if (requestedCode) {
        const existing = await env.FAMILY_SYNC_DB.prepare(
          'SELECT code, edit_token_hash FROM shared_cookbooks WHERE code = ?'
        )
          .bind(requestedCode)
          .first();
        if (!existing) {
          return jsonResponse({ ok: false, error: 'Book code not found for update' }, 404);
        }
        const suppliedHash = suppliedEditToken ? await sha256Hex(suppliedEditToken) : '';
        if (!suppliedHash || suppliedHash !== existing.edit_token_hash) {
          return jsonResponse({ ok: false, error: 'Invalid editToken for book update' }, 403);
        }

        await env.FAMILY_SYNC_DB.prepare(
          'UPDATE shared_cookbooks SET title = ?, author_name = ?, description = ?, ' +
            'tags_json = ?, recipe_count = ?, photo_count = ?, cover_photo_url = ?, ' +
            'is_public = ?, payload_json = ?, updated_at = ? WHERE code = ?'
        )
          .bind(
            title,
            authorName,
            description,
            tagsJson,
            recipeCount,
            photoCount,
            coverPhotoUrl,
            isPublic,
            payloadJson,
            now,
            requestedCode
          )
          .run();

        return jsonResponse({
          ok: true,
          code: requestedCode,
          editToken: suppliedEditToken,
          shareUrl: `${url.origin}/book/${requestedCode}`,
          isPublic: Boolean(isPublic),
          recipeCount,
          photoCount,
          updatedAt: now,
        });
      }

      let code = '';
      for (let attempt = 0; attempt < 8; attempt++) {
        const candidate = generateBookCode();
        const clash = await env.FAMILY_SYNC_DB.prepare(
          'SELECT code FROM shared_cookbooks WHERE code = ?'
        )
          .bind(candidate)
          .first();
        if (!clash) {
          code = candidate;
          break;
        }
      }
      if (!code) {
        return jsonResponse({ ok: false, error: 'Failed to allocate unique book code' }, 500);
      }

      const editToken = randomHex32();
      const editTokenHash = await sha256Hex(editToken);

      await env.FAMILY_SYNC_DB.prepare(
        'INSERT INTO shared_cookbooks ' +
          '(code, edit_token_hash, title, author_name, description, tags_json, recipe_count, photo_count, cover_photo_url, is_public, downloads, payload_json, created_at, updated_at) ' +
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?)'
      )
        .bind(
          code,
          editTokenHash,
          title,
          authorName,
          description,
          tagsJson,
          recipeCount,
          photoCount,
          coverPhotoUrl,
          isPublic,
          payloadJson,
          now,
          now
        )
        .run();

      return jsonResponse({
        ok: true,
        code,
        editToken,
        shareUrl: `${url.origin}/book/${code}`,
        isPublic: Boolean(isPublic),
        recipeCount,
        photoCount,
        updatedAt: now,
      });
    }

    if (request.method === 'GET' && url.pathname === '/api/books') {
      await ensureBooksTable(env);
      const q = String(url.searchParams.get('q') || '').trim().toLowerCase();
      const sort = url.searchParams.get('sort') === 'newest' ? 'newest' : 'popular';
      const limit = Math.min(Math.max(Number(url.searchParams.get('limit') || 30), 1), 60);
      const offset = Math.max(Number(url.searchParams.get('offset') || 0), 0);

      const orderBy =
        sort === 'newest'
          ? 'updated_at DESC, downloads DESC'
          : 'downloads DESC, updated_at DESC';

      const rows = q
        ? await env.FAMILY_SYNC_DB.prepare(
            'SELECT code, title, author_name, description, tags_json, recipe_count, photo_count, cover_photo_url, downloads, updated_at ' +
              'FROM shared_cookbooks WHERE is_public = 1 AND ' +
              '(LOWER(title) LIKE ? OR LOWER(author_name) LIKE ? OR LOWER(description) LIKE ? OR LOWER(tags_json) LIKE ? OR LOWER(code) LIKE ?) ' +
              `ORDER BY ${orderBy} LIMIT ? OFFSET ?`
          )
            .bind(`%${q}%`, `%${q}%`, `%${q}%`, `%${q}%`, `%${q}%`, limit, offset)
            .all()
        : await env.FAMILY_SYNC_DB.prepare(
            'SELECT code, title, author_name, description, tags_json, recipe_count, photo_count, cover_photo_url, downloads, updated_at ' +
              `FROM shared_cookbooks WHERE is_public = 1 ORDER BY ${orderBy} LIMIT ? OFFSET ?`
          )
            .bind(limit, offset)
            .all();

      const items = (rows?.results || []).map((r) => {
        let tags = [];
        try {
          tags = JSON.parse(r.tags_json || '[]');
        } catch {}
        return {
          code: r.code,
          title: r.title,
          authorName: r.author_name || '',
          description: r.description || '',
          tags: Array.isArray(tags) ? tags : [],
          recipeCount: Number(r.recipe_count || 0),
          photoCount: Number(r.photo_count || 0),
          coverPhotoUrl: r.cover_photo_url || '',
          downloads: Number(r.downloads || 0),
          updatedAt: Number(r.updated_at || 0),
        };
      });

      return jsonResponse({ ok: true, items });
    }

    const bookApiMatch = /^\/api\/books\/([A-Za-z0-9\-]{4,24})$/.exec(url.pathname);
    if (bookApiMatch) {
      await ensureBooksTable(env);
      const bookCode = bookApiMatch[1].toUpperCase();

      if (request.method === 'GET') {
        const row = await env.FAMILY_SYNC_DB.prepare(
          'SELECT code, title, author_name, description, tags_json, recipe_count, photo_count, cover_photo_url, is_public, downloads, payload_json, updated_at ' +
            'FROM shared_cookbooks WHERE code = ?'
        )
          .bind(bookCode)
          .first();

        if (!row) {
          return jsonResponse({ ok: false, error: 'Book not found' }, 404);
        }

        await env.FAMILY_SYNC_DB.prepare(
          'UPDATE shared_cookbooks SET downloads = downloads + 1 WHERE code = ?'
        )
          .bind(bookCode)
          .run();

        let pack = {};
        let tags = [];
        try {
          pack = JSON.parse(row.payload_json || '{}');
        } catch {}
        try {
          tags = JSON.parse(row.tags_json || '[]');
        } catch {}

        return jsonResponse({
          ok: true,
          book: {
            code: row.code,
            title: row.title,
            authorName: row.author_name || '',
            description: row.description || '',
            tags: Array.isArray(tags) ? tags : [],
            recipeCount: Number(row.recipe_count || 0),
            photoCount: Number(row.photo_count || 0),
            coverPhotoUrl: row.cover_photo_url || '',
            isPublic: Boolean(row.is_public),
            downloads: Number(row.downloads || 0) + 1,
            updatedAt: Number(row.updated_at || 0),
          },
          pack,
        });
      }

      if (request.method === 'DELETE') {
        const existing = await env.FAMILY_SYNC_DB.prepare(
          'SELECT edit_token_hash FROM shared_cookbooks WHERE code = ?'
        )
          .bind(bookCode)
          .first();
        if (!existing) {
          return jsonResponse({ ok: false, error: 'Book not found' }, 404);
        }
        const editToken = String(request.headers.get('x-book-edit-token') || '').trim();
        const hash = editToken ? await sha256Hex(editToken) : '';
        if (!hash || hash !== existing.edit_token_hash) {
          return jsonResponse({ ok: false, error: 'Invalid X-Book-Edit-Token' }, 403);
        }
        await env.FAMILY_SYNC_DB.prepare('DELETE FROM shared_cookbooks WHERE code = ?')
          .bind(bookCode)
          .run();
        return jsonResponse({ ok: true, code: bookCode });
      }
    }

    const bookPageMatch =
      request.method === 'GET' ? /^\/book\/([A-Za-z0-9\-]{4,24})$/.exec(url.pathname) : null;
    if (bookPageMatch) {
      await ensureBooksTable(env);
      const bookCode = bookPageMatch[1].toUpperCase();
      const row = await env.FAMILY_SYNC_DB.prepare(
        'SELECT code, title, author_name, description, recipe_count, photo_count, cover_photo_url, downloads FROM shared_cookbooks WHERE code = ?'
      )
        .bind(bookCode)
        .first();
      if (!row) {
        return htmlResponse(
          '<!doctype html><html><body style="background:#0c111a;color:#f1f5f9;font-family:sans-serif;padding:40px;text-align:center"><h2>Книга рецептов не найдена</h2><p>Проверьте номер книги.</p></body></html>',
          404
        );
      }

      const safeTitle = escapeHtml(row.title);
      const safeAuthor = escapeHtml(row.author_name || 'Семья');
      const safeDesc = escapeHtml(row.description);
      const safeCode = escapeHtml(row.code);
      const cover = row.cover_photo_url
        ? `<img src="${escapeHtml(row.cover_photo_url)}" alt="${safeTitle}" style="width:100%;max-height:220px;object-fit:cover;border-radius:12px;margin-bottom:16px;" />`
        : '';

      const html = `<!doctype html>
<html lang="ru">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>${safeTitle} — Что пожрать?</title>
</head>
<body style="margin:0;background:#0c111a;color:#f1f5f9;font-family:system-ui,-apple-system,Segoe UI,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;padding:20px;">
  <div style="max-width:480px;width:100%;background:rgba(20,27,40,0.9);border:1px solid rgba(255,255,255,0.12);border-radius:18px;padding:24px;box-sizing:border-box;">
    ${cover}
    <div style="font-size:12px;color:#38bdf8;font-weight:700;letter-spacing:1px;text-transform:uppercase;margin-bottom:6px;">Что пожрать? · Книга рецептов</div>
    <h1 style="margin:0 0 8px;font-size:22px;line-height:1.25;">${safeTitle}</h1>
    <div style="color:#94a3b8;font-size:14px;margin-bottom:12px;">Автор: ${safeAuthor} · ${Number(row.recipe_count || 0)} рецептов · ${Number(row.photo_count || 0)} фото</div>
    ${safeDesc ? `<p style="color:#cbd5e1;font-size:14px;line-height:1.45;margin:0 0 16px;">${safeDesc}</p>` : ''}
    <div style="background:rgba(16,185,129,0.12);border:1px solid rgba(16,185,129,0.45);border-radius:12px;padding:14px;text-align:center;margin-bottom:16px;">
      <div style="font-size:12px;color:#6ee7b7;margin-bottom:4px;">Скопируйте код и вставьте в приложении → Обмен книгами</div>
      <div style="font-size:26px;font-weight:800;letter-spacing:2px;color:#ecfdf5;user-select:all;">${safeCode}</div>
    </div>
    <a href="https://github.com/88888x88888x88888-ops/chto-pozhrat" style="display:block;text-align:center;padding:12px 16px;border-radius:999px;background:#38bdf8;color:#082f49;font-weight:700;text-decoration:none;">Скачать «Что пожрать?» (Windows + Android)</a>
  </div>
</body>
</html>`;
      return htmlResponse(html);
    }

    // ─── Family Sync Merge ───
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
