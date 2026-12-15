const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';
const SECRETS_URL = 'https://code.thetadev.de/ThetaDev/spotify-secrets/raw/branch/main/secrets/secretDict.json';
const FALLBACK_SECRET = {
  version: 61,
  bytes: [44, 55, 47, 42, 70, 40, 34, 114, 76, 74, 50, 111, 120, 97, 75, 76, 94, 102, 43, 69, 49, 120, 118, 80, 64, 78]
};
const OPERATIONS = ['fetchPlaylist', 'fetchLibraryTracks', 'libraryV3', 'profileAttributes'];
const PAGE_SIZE = 343;
const LIBRARY_PAGE = 50;

function between(haystack, start, end) {
  const s = haystack.indexOf(start);
  if (s < 0) return null;
  const from = s + start.length;
  const e = haystack.indexOf(end, from);
  if (e < 0) return null;
  return haystack.slice(from, e);
}

function parseSpotifySource(link) {
  const raw = String(link || '').trim();
  if (!raw) throw new Error('Enter a Spotify playlist link or ID');
  if (raw.includes('/collection/tracks') || raw.toLowerCase() === 'liked') {
    return { type: 'liked', id: 'liked' };
  }
  let id = '';
  if (raw.startsWith('spotify:playlist:')) {
    id = raw.slice('spotify:playlist:'.length).split(':')[0];
  } else if (raw.includes('://')) {
    let u;
    try { u = new URL(raw); } catch (_) { throw new Error('Invalid Spotify URL'); }
    if (u.hostname !== 'open.spotify.com' && u.hostname !== 'www.open.spotify.com') {
      throw new Error('That is not an open.spotify.com link');
    }
    const parts = u.pathname.split('/').filter(p => p && !p.startsWith('intl-'));
    if (parts[0] === 'playlist' && parts[1]) {
      id = parts[1];
    } else {
      throw new Error('Please paste a Spotify playlist link (open.spotify.com/playlist/...)');
    }
  } else {
    id = raw;
  }
  if (!/^[A-Za-z0-9]{22}$/.test(id)) {
    throw new Error('Invalid Spotify playlist ID or link');
  }
  return { type: 'playlist', id };
}

function parseSpotifyCookie(rawText) {
  const raw = String(rawText || '').trim();
  if (!raw) return null;
  if (/^[A-Za-z0-9_-]{40,}$/.test(raw) && !raw.includes('=')) {
    return raw;
  }
  // Netscape cookies.txt lines
  for (const line of raw.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const cols = trimmed.split('\t');
    if (cols.length >= 7 && cols[5].trim() === 'sp_dc' && cols[6].trim()) {
      return cols[6].trim();
    }
  }
  // Header or semicolon cookie string
  const m = raw.match(/(?:^|[;\s])sp_dc=([^;\s\r\n]+)/i);
  if (m && m[1]) return m[1].trim();
  return null;
}

async function getTotpSecret() {
  try {
    const res = await fetch(SECRETS_URL, { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(5000) });
    if (res.ok) {
      const data = await res.json();
      let bestVer = -1;
      let bestBytes = null;
      for (const [k, v] of Object.entries(data || {})) {
        const ver = parseInt(k, 10);
        if (Number.isFinite(ver) && Array.isArray(v) && ver > bestVer) {
          bestVer = ver;
          bestBytes = v.map(n => Number(n) & 0xff);
        }
      }
      if (bestVer >= 0 && bestBytes && bestBytes.length > 0) {
        return { version: bestVer, bytes: bestBytes };
      }
    }
  } catch (_) {}
  return FALLBACK_SECRET;
}

function computeTotp(secretBytes, unixSec) {
  const keyStr = secretBytes.map((b, i) => String(b ^ ((i % 33) + 9))).join('');
  const counter = BigInt(Math.floor(unixSec / 30));
  const buf = Buffer.alloc(8);
  buf.writeBigUInt64BE(counter);
  const hmac = crypto.createHmac('sha1', Buffer.from(keyStr, 'utf8')).update(buf).digest();
  const offset = hmac[19] & 0x0f;
  const code = ((hmac[offset] & 0x7f) << 24)
    | ((hmac[offset + 1] & 0xff) << 16)
    | ((hmac[offset + 2] & 0xff) << 8)
    | (hmac[offset + 3] & 0xff);
  return String(code % 1000000).padStart(6, '0');
}

function findOpHash(text, opName) {
  const needle = `"${opName}"`;
  let idx = 0;
  while ((idx = text.indexOf(needle, idx)) !== -1) {
    const windowStr = text.slice(idx, idx + 220);
    const m = windowStr.match(/"sha256Hash"\s*:\s*"([0-9a-f]{64})"/i)
      || windowStr.match(/sha256Hash\s*:\s*"([0-9a-f]{64})"/i)
      || text.slice(Math.max(0, idx - 120), idx + 120).match(/"([0-9a-f]{64})"/i);
    if (m && m[1]) return m[1];
    idx += needle.length;
  }
  return null;
}

async function resolveQueryHashes(bundleUrl, dataDir) {
  const cachePath = dataDir ? path.join(dataDir, 'spotify_queries.json') : null;
  if (cachePath && fs.existsSync(cachePath)) {
    try {
      const cached = JSON.parse(fs.readFileSync(cachePath, 'utf8'));
      if (cached && cached.bundle === bundleUrl && cached.ops?.fetchPlaylist) {
        return cached.ops;
      }
    } catch (_) {}
  }

  const res = await fetch(bundleUrl, { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(25000) });
  if (!res.ok) throw new Error(`Failed to fetch Spotify web bundle (${res.status})`);
  const js = await res.text();
  const ops = {};
  for (const op of OPERATIONS) {
    const h = findOpHash(js, op);
    if (h) ops[op] = h;
  }

  // Fallback: scan lazy chunk references if any required op hash was not in the main bundle
  if (!ops.fetchPlaylist || !ops.libraryV3) {
    const chunkMatches = [...js.matchAll(/["'](xpui-routes-[^"']+\.js|web-player[^"']+\.js)["']/g)].slice(0, 8);
    const baseUrl = bundleUrl.slice(0, bundleUrl.lastIndexOf('/') + 1);
    for (const cm of chunkMatches) {
      if (OPERATIONS.every(op => ops[op])) break;
      try {
        const cUrl = cm[1].startsWith('http') ? cm[1] : `${baseUrl}${cm[1]}`;
        const cRes = await fetch(cUrl, { headers: { 'User-Agent': UA }, signal: AbortSignal.timeout(12000) });
        if (!cRes.ok) continue;
        const cJs = await cRes.text();
        for (const op of OPERATIONS) {
          if (!ops[op]) {
            const h = findOpHash(cJs, op);
            if (h) ops[op] = h;
          }
        }
      } catch (_) {}
    }
  }

  if (!ops.fetchPlaylist) throw new Error('Could not locate Spotify playlist query hash');
  if (cachePath) {
    try { fs.writeFileSync(cachePath, JSON.stringify({ bundle: bundleUrl, ops }, null, 2)); } catch (_) {}
  }
  return ops;
}

async function connectSpotify(spDc, dataDir) {
  const homeRes = await fetch('https://open.spotify.com', {
    headers: { 'User-Agent': UA, ...(spDc ? { Cookie: `sp_dc=${spDc}` } : {}) },
    signal: AbortSignal.timeout(12000)
  });
  if (!homeRes.ok) throw new Error(`open.spotify.com returned ${homeRes.status}`);

  const setCookies = typeof homeRes.headers.getSetCookie === 'function'
    ? homeRes.headers.getSetCookie()
    : [homeRes.headers.get('set-cookie') || ''];
  let deviceId = '';
  for (const sc of setCookies) {
    const m = String(sc || '').match(/sp_t=([^;]+)/);
    if (m && m[1]) { deviceId = m[1]; break; }
  }

  const html = await homeRes.text();
  const cfgB64 = between(html, '<script id="appServerConfig" type="text/plain">', '</script>');
  if (!cfgB64) throw new Error('open.spotify.com is missing appServerConfig');
  const cfg = JSON.parse(Buffer.from(cfgB64.trim(), 'base64').toString('utf8'));
  const clientVersion = cfg.clientVersion;
  if (!clientVersion) throw new Error('Spotify appServerConfig has no clientVersion');

  const scriptMatches = [...html.matchAll(/<script[^>]+src="([^"]+)"/g)].map(m => m[1]);
  const bundleUrl = scriptMatches.find(s => s.includes('web-player/web-player') && s.endsWith('.js'));
  if (!bundleUrl) throw new Error('open.spotify.com has no web-player bundle');

  const [{ version, bytes }, ops] = await Promise.all([
    getTotpSecret(),
    resolveQueryHashes(bundleUrl, dataDir)
  ]);

  const totp = computeTotp(bytes, Math.floor(Date.now() / 1000));
  const cookieHeader = [`sp_t=${deviceId}`];
  if (spDc) cookieHeader.push(`sp_dc=${spDc}`);

  const tokUrl = new URL('https://open.spotify.com/api/token');
  tokUrl.searchParams.set('reason', 'init');
  tokUrl.searchParams.set('productType', 'web-player');
  tokUrl.searchParams.set('totp', totp);
  tokUrl.searchParams.set('totpServer', totp);
  tokUrl.searchParams.set('totpVer', String(version));

  const tokRes = await fetch(tokUrl.toString(), {
    headers: { 'User-Agent': UA, Cookie: cookieHeader.join('; ') },
    signal: AbortSignal.timeout(12000)
  });
  if (!tokRes.ok) throw new Error(`Spotify token request failed (${tokRes.status})`);
  const tokData = await tokRes.json();
  if (spDc && tokData.isAnonymous !== false) {
    const err = new Error('Your Spotify sign-in has expired. Please sign in to Spotify again.');
    err.code = 'SPOTIFY_SIGNED_OUT';
    throw err;
  }
  const accessToken = tokData.accessToken;
  const clientId = tokData.clientId;
  if (!accessToken || !clientId) throw new Error('Spotify returned no access token');

  const ctRes = await fetch('https://clienttoken.spotify.com/v1/clienttoken', {
    method: 'POST',
    headers: {
      'User-Agent': UA,
      Accept: 'application/json',
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({
      client_data: {
        client_version: clientVersion,
        client_id: clientId,
        js_sdk_data: {
          device_brand: 'unknown',
          device_model: 'unknown',
          os: 'windows',
          os_version: 'NT 10.0',
          device_id: deviceId,
          device_type: 'computer'
        }
      }
    }),
    signal: AbortSignal.timeout(12000)
  });
  if (!ctRes.ok) throw new Error(`Spotify clienttoken failed (${ctRes.status})`);
  const ctData = await ctRes.json();
  const clientToken = ctData?.granted_token?.token;
  if (!clientToken) throw new Error('Spotify refused client token');

  const query = async (operationName, variables) => {
    const sha256Hash = ops[operationName];
    if (!sha256Hash) throw new Error(`Missing Spotify query hash for ${operationName}`);
    const qUrl = new URL('https://api-partner.spotify.com/pathfinder/v1/query');
    qUrl.searchParams.set('operationName', operationName);
    qUrl.searchParams.set('variables', JSON.stringify(variables || {}));
    qUrl.searchParams.set('extensions', JSON.stringify({ persistedQuery: { version: 1, sha256Hash } }));
    for (let attempt = 1; attempt <= 3; attempt++) {
      const r = await fetch(qUrl.toString(), {
        method: 'POST',
        headers: {
          'User-Agent': UA,
          Authorization: `Bearer ${accessToken}`,
          'Client-Token': clientToken,
          'Spotify-App-Version': clientVersion,
          'Accept-Language': 'en',
          'Content-Length': '0'
        },
        signal: AbortSignal.timeout(15000)
      });
      if (r.ok) return await r.json();
      if ((r.status >= 500 || r.status === 429) && attempt < 3) {
        await new Promise(res => setTimeout(res, 500 * attempt));
        continue;
      }
      throw new Error(`Spotify ${operationName} failed (${r.status})`);
    }
  };

  return { accessToken, query };
}

function pickArt(sources) {
  if (!Array.isArray(sources) || sources.length === 0) return '';
  const sorted = [...sources].sort((a, b) => (b.width || 0) - (a.width || 0));
  return sorted[0]?.url || '';
}

function parseTrackItem(item) {
  let t = item?.itemV2 || item?.item || item?.track || item;
  if (t?.data && typeof t.data === 'object') t = t.data;
  const name = String(t?.name || '').trim();
  if (!name) return null;
  if (t?.__typename === 'LocalTrack') {
    const artists = String(t?.artistName || '').split(/[,;]/).map(s => s.trim()).filter(Boolean);
    return { name, artists: artists.length ? artists : ['Unknown Artist'], local: true, art: '', durationSec: 0 };
  }
  const rawArtists = t?.artists?.items || t?.artists;
  if (!Array.isArray(rawArtists)) return null;
  const artists = rawArtists.map(a => String(a?.profile?.name || a?.name || '').trim()).filter(Boolean);
  if (artists.length === 0) return null;
  const art = pickArt(t?.albumOfTrack?.coverArt?.sources);
  const ms = t?.trackDuration?.totalMilliseconds || t?.duration?.totalMilliseconds || t?.duration_ms || 0;
  return {
    name,
    artists,
    local: false,
    art,
    durationSec: ms > 0 ? Math.round(ms / 1000) : 0
  };
}

async function fetchSpotifyAccount(spDc, dataDir) {
  const client = await connectSpotify(spDc, dataDir);
  let name = 'Spotify User';
  try {
    const prof = await client.query('profileAttributes', {});
    name = prof?.data?.me?.profile?.name || name;
  } catch (_) {}

  const library = [];
  let likedCount = null;
  try {
    const lk = await client.query('fetchLibraryTracks', { offset: 0, limit: 1 });
    likedCount = lk?.data?.me?.library?.tracks?.totalCount ?? null;
  } catch (_) {}
  library.push({
    sourceType: 'liked',
    id: 'liked',
    name: 'Liked Songs',
    owner: name,
    count: likedCount,
    art: ''
  });

  let loadedViaV3 = false;
  try {
    const first = await client.query('libraryV3', {
      filters: ['Playlists'],
      order: null,
      textFilter: null,
      features: ['LIKED_SONGS'],
      limit: LIBRARY_PAGE,
      offset: 0,
      flatten: true,
      folderUri: null,
      includeFoldersWhenFlattening: true
    });
    const libObj = first?.data?.me?.libraryV3;
    if (libObj && Array.isArray(libObj.items)) {
      loadedViaV3 = true;
      const total = Number(libObj.totalCount || libObj.items.length);
      const allItems = [...libObj.items];
      for (let off = LIBRARY_PAGE; off < total; off += LIBRARY_PAGE) {
        const more = await client.query('libraryV3', {
          filters: ['Playlists'],
          order: null,
          textFilter: null,
          features: ['LIKED_SONGS'],
          limit: LIBRARY_PAGE,
          offset: off,
          flatten: true,
          folderUri: null,
          includeFoldersWhenFlattening: true
        });
        if (Array.isArray(more?.data?.me?.libraryV3?.items)) {
          allItems.push(...more.data.me.libraryV3.items);
        }
      }
      for (const entry of allItems) {
        const node = entry?.item?.data || entry?.item;
        const uri = String(node?.uri || entry?.item?._uri || '');
        if (!uri.startsWith('spotify:playlist:')) continue;
        const pid = uri.split(':')[2];
        const pName = String(node?.name || '').trim();
        if (!pid || !pName) continue;
        library.push({
          sourceType: 'playlist',
          id: pid,
          name: pName,
          owner: String(node?.ownerV2?.data?.name || ''),
          count: node?.content?.totalCount ?? null,
          art: pickArt(node?.images?.items?.[0]?.sources)
        });
      }
    }
  } catch (_) {}

  if (!loadedViaV3) {
    let url = 'https://api.spotify.com/v1/me/playlists?limit=50';
    while (url) {
      const r = await fetch(url, {
        headers: { 'User-Agent': UA, Authorization: `Bearer ${client.accessToken}` },
        signal: AbortSignal.timeout(12000)
      });
      if (!r.ok) break;
      const page = await r.json();
      for (const p of (page?.items || [])) {
        if (!p?.id || !p?.name) continue;
        library.push({
          sourceType: 'playlist',
          id: p.id,
          name: String(p.name).trim(),
          owner: String(p?.owner?.display_name || ''),
          count: p?.tracks?.total ?? p?.items?.total ?? null,
          art: p?.images?.[0]?.url || ''
        });
      }
      url = page?.next || null;
    }
  }

  return { name, library };
}

async function fetchSpotifyPlaylist(playlistId, spDc, dataDir) {
  const client = await connectSpotify(spDc, dataDir);
  const first = await client.query('fetchPlaylist', {
    uri: `spotify:playlist:${playlistId}`,
    offset: 0,
    limit: PAGE_SIZE,
    enableWatchFeedEntrypoint: false
  });
  const pl = first?.data?.playlistV2;
  if (!pl || pl.__typename === 'NotFound') {
    throw new Error('Spotify could not find that playlist. If it is private, sign in to Spotify first.');
  }
  const name = String(pl.name || 'Spotify Playlist').trim();
  const art = pickArt(pl?.images?.items?.[0]?.sources);
  const content = pl.content || {};
  const total = Number(content.totalCount || (content.items || []).length);
  const rawItems = [...(content.items || [])];

  for (let off = PAGE_SIZE; off < total; off += PAGE_SIZE) {
    const more = await client.query('fetchPlaylist', {
      uri: `spotify:playlist:${playlistId}`,
      offset: off,
      limit: PAGE_SIZE,
      enableWatchFeedEntrypoint: false
    });
    const moreItems = more?.data?.playlistV2?.content?.items;
    if (Array.isArray(moreItems)) rawItems.push(...moreItems);
  }

  const tracks = [];
  let skipped = 0;
  for (const item of rawItems) {
    const parsed = parseTrackItem(item);
    if (parsed) tracks.push(parsed);
    else skipped++;
  }
  if (tracks.length === 0) throw new Error('That Spotify playlist has no importable songs.');
  return { name, art, tracks, skipped };
}

async function fetchSpotifyLiked(spDc, dataDir) {
  if (!spDc) throw new Error('Sign in to Spotify first to import your Liked Songs.');
  const client = await connectSpotify(spDc, dataDir);
  const first = await client.query('fetchLibraryTracks', { offset: 0, limit: LIBRARY_PAGE });
  const tr = first?.data?.me?.library?.tracks;
  if (!tr) throw new Error('Spotify did not return Liked Songs. Please sign in again.');
  const total = Number(tr.totalCount || (tr.items || []).length);
  const rawItems = [...(tr.items || [])];

  for (let off = LIBRARY_PAGE; off < total; off += LIBRARY_PAGE) {
    const more = await client.query('fetchLibraryTracks', { offset: off, limit: LIBRARY_PAGE });
    const moreItems = more?.data?.me?.library?.tracks?.items;
    if (Array.isArray(moreItems)) rawItems.push(...moreItems);
  }

  const tracks = [];
  let skipped = 0;
  for (const item of rawItems) {
    const parsed = parseTrackItem(item);
    if (parsed) tracks.push(parsed);
    else skipped++;
  }
  if (tracks.length === 0) throw new Error('Your Spotify Liked Songs list is empty.');
  return { name: 'Spotify Liked Songs', art: '', tracks, skipped };
}

module.exports = {
  parseSpotifySource,
  parseSpotifyCookie,
  fetchSpotifyAccount,
  fetchSpotifyPlaylist,
  fetchSpotifyLiked
};
