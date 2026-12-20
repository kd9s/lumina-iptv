const MAX_BODY_BYTES = 2 * 1024 * 1024; // 2 MB cap
const VAULT_ID_RE = /^[a-f0-9]{64}$/;
const AUTH_TOKEN_RE = /^[a-f0-9]{64}$/;
const TTL_SECONDS = 365 * 24 * 60 * 60;

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-Sync-Auth',
};

function jsonResponse(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      ...CORS_HEADERS,
    },
  });
}

async function sha256Bytes(input) {
  const data = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest('SHA-256', data);
  return new Uint8Array(digest);
}

function bytesToHex(bytes) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

function hexToBytes(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

async function verifyAuthToken(providedToken, storedHashHex) {
  if (!AUTH_TOKEN_RE.test(providedToken) || !VAULT_ID_RE.test(storedHashHex)) {
    return false;
  }
  const providedHash = await sha256Bytes('lumina-kv-auth::' + providedToken);
  const storedBytes = hexToBytes(storedHashHex);
  if (providedHash.byteLength !== storedBytes.byteLength) return false;
  return crypto.subtle.timingSafeEqual(providedHash, storedBytes);
}

async function readBoundedText(request, maxBytes) {
  const declared = Number(request.headers.get('content-length') || '0');
  if (declared > maxBytes) {
    throw new Error('PAYLOAD_TOO_LARGE');
  }
  if (!request.body) return '';
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > maxBytes) {
      await reader.cancel();
      throw new Error('PAYLOAD_TOO_LARGE');
    }
    chunks.push(value);
  }
  const merged = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    merged.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(merged);
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);

    if (url.pathname === '/health' && request.method === 'GET') {
      return jsonResponse({ ok: true, service: 'lumina-iptv-sync', version: 1 });
    }

    const match = /^\/v1\/vault\/([a-f0-9]{64})$/.exec(url.pathname);
    if (!match) {
      return jsonResponse({ error: 'Not found' }, 404);
    }

    const vaultId = match[1];
    const authToken = (request.headers.get('X-Sync-Auth') || '').trim().toLowerCase();
    if (!AUTH_TOKEN_RE.test(authToken)) {
      return jsonResponse({ error: 'Missing or invalid X-Sync-Auth header' }, 401);
    }

    const kvKey = 'vault:' + vaultId;

    if (request.method === 'GET') {
      const existing = await env.LUMINA_SYNC_KV.get(kvKey, { type: 'json' });
      if (!existing) {
        return jsonResponse({ error: 'Vault not found' }, 404);
      }
      const authorized = await verifyAuthToken(authToken, existing.authHash);
      if (!authorized) {
        console.log(JSON.stringify({ event: 'auth_failed', method: 'GET', vaultPrefix: vaultId.slice(0, 8) }));
        return jsonResponse({ error: 'Unauthorized' }, 403);
      }
      return jsonResponse({
        ciphertext: existing.ciphertext,
        nonce: existing.nonce,
        mac: existing.mac,
        revision: existing.revision,
        updatedAt: existing.updatedAt,
      });
    }

    if (request.method === 'PUT') {
      let bodyText = '';
      try {
        bodyText = await readBoundedText(request, MAX_BODY_BYTES);
      } catch (e) {
        if (String(e.message) === 'PAYLOAD_TOO_LARGE') {
          return jsonResponse({ error: 'Payload exceeds 2MB limit' }, 413);
        }
        return jsonResponse({ error: 'Failed to read body' }, 400);
      }

      let payload;
      try {
        payload = JSON.parse(bodyText);
      } catch {
        return jsonResponse({ error: 'Invalid JSON body' }, 400);
      }

      if (
        typeof payload?.ciphertext !== 'string' ||
        typeof payload?.nonce !== 'string' ||
        typeof payload?.mac !== 'string' ||
        payload.ciphertext.length === 0
      ) {
        return jsonResponse({ error: 'Missing ciphertext, nonce, or mac' }, 400);
      }

      const existing = await env.LUMINA_SYNC_KV.get(kvKey, { type: 'json' });
      let authHash;
      let nextRevision = 1;

      if (existing) {
        const authorized = await verifyAuthToken(authToken, existing.authHash);
        if (!authorized) {
          console.log(JSON.stringify({ event: 'auth_failed', method: 'PUT', vaultPrefix: vaultId.slice(0, 8) }));
          return jsonResponse({ error: 'Unauthorized' }, 403);
        }
        authHash = existing.authHash;
        nextRevision = (Number(existing.revision) || 0) + 1;
      } else {
        authHash = bytesToHex(await sha256Bytes('lumina-kv-auth::' + authToken));
      }

      const now = Date.now();
      const record = {
        authHash,
        ciphertext: payload.ciphertext,
        nonce: payload.nonce,
        mac: payload.mac,
        revision: nextRevision,
        updatedAt: typeof payload.updatedAt === 'number' ? payload.updatedAt : now,
      };

      await env.LUMINA_SYNC_KV.put(kvKey, JSON.stringify(record), {
        expirationTtl: TTL_SECONDS,
      });

      console.log(
        JSON.stringify({
          event: 'vault_saved',
          vaultPrefix: vaultId.slice(0, 8),
          revision: nextRevision,
          bytes: bodyText.length,
        })
      );

      return jsonResponse({
        ok: true,
        revision: nextRevision,
        updatedAt: record.updatedAt,
      });
    }

    if (request.method === 'DELETE') {
      const existing = await env.LUMINA_SYNC_KV.get(kvKey, { type: 'json' });
      if (!existing) {
        return jsonResponse({ ok: true, deleted: false });
      }
      const authorized = await verifyAuthToken(authToken, existing.authHash);
      if (!authorized) {
        return jsonResponse({ error: 'Unauthorized' }, 403);
      }
      await env.LUMINA_SYNC_KV.delete(kvKey);
      console.log(JSON.stringify({ event: 'vault_deleted', vaultPrefix: vaultId.slice(0, 8) }));
      return jsonResponse({ ok: true, deleted: true });
    }

    return jsonResponse({ error: 'Method not allowed' }, 405);
  },
};
