// Vercel Serverless Function: /api/account
// Verifies a YouTube Music cookie via InnerTube account_menu and returns user profile info

const crypto = require('crypto');

const INNERTUBE_ACCOUNT_URL = 'https://music.youtube.com/youtubei/v1/account/account_menu?prettyPrint=false';
const WEB_REMIX_CLIENT = {
  clientName: 'WEB_REMIX',
  clientVersion: '1.20250101.01.00',
  hl: 'en',
  gl: 'IN',
};

function cleanCookieInput(raw) {
  let s = String(raw || '').trim();
  // Support pasting a full `cookie: ...` header or `curl ... -H 'cookie: ...'`
  const headerMatch = s.match(/(?:^|\n|-H\s+['"])cookie:\s*([^\n'"]+)/i);
  if (headerMatch) s = headerMatch[1].trim();
  return s.replace(/^cookie:\s*/i, '').trim();
}

function buildAuthHeader(cookie) {
  const m = cookie.match(/(?:^|;\s*)(?:__Secure-3PAPISID|SAPISID)=([^;]+)/);
  if (!m) return '';
  const sapisid = m[1].trim();
  const ts = Math.floor(Date.now() / 1000);
  const origin = 'https://music.youtube.com';
  const hash = crypto.createHash('sha1').update(`${ts} ${sapisid} ${origin}`).digest('hex');
  return `SAPISIDHASH ${ts}_${hash}`;
}

function getRunsText(runs) {
  if (!Array.isArray(runs)) return '';
  return runs.map((r) => r?.text || '').join('').trim();
}

function extractAccountInfo(json) {
  let name = '';
  let handle = '';
  let email = '';
  let avatar = '';

  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) { node.forEach(walk); return; }
    const hdr = node.activeAccountHeaderRenderer;
    if (hdr) {
      name = getRunsText(hdr.accountName?.runs) || hdr.accountName?.simpleText || name;
      handle = getRunsText(hdr.channelHandle?.runs) || hdr.channelHandle?.simpleText || handle;
      email = getRunsText(hdr.email?.runs) || hdr.email?.simpleText || email;
      const thumbs = hdr.accountPhoto?.thumbnails;
      if (Array.isArray(thumbs) && thumbs.length) {
        avatar = thumbs[thumbs.length - 1]?.url || thumbs[0]?.url || avatar;
      }
      return;
    }
    for (const k of Object.keys(node)) walk(node[k]);
  }

  walk(json);
  return { name, handle, email, avatar };
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST,OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const body = req.method === 'POST'
    ? (typeof req.body === 'string' ? JSON.parse(req.body || '{}') : (req.body || {}))
    : {};

  // Fallback: fetch public/editorial Spotify playlist tracks via embed page when Dev Mode API restricts /tracks
  const spotifyPlaylistId = String(body.spotifyPlaylistId || '').trim();
  if (spotifyPlaylistId) {
    try {
      const emRes = await fetch(`https://open.spotify.com/embed/playlist/${encodeURIComponent(spotifyPlaylistId)}`, {
        headers: { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36' },
        signal: AbortSignal.timeout(7000),
      });
      if (!emRes.ok) throw new Error(`Spotify embed HTTP ${emRes.status}`);
      const html = await emRes.text();
      const m = html.match(/<script id="__NEXT_DATA__" type="application\/json">([\s\S]*?)<\/script>/);
      if (!m) throw new Error('No embed data');
      const nextData = JSON.parse(m[1]);
      const entity = nextData?.props?.pageProps?.state?.data?.entity || {};
      const trackList = Array.isArray(entity.trackList) ? entity.trackList : [];
      const tracks = trackList.map((t, idx) => ({
        id: `itunes_sp_${t.uri ? t.uri.split(':').pop() : `${spotifyPlaylistId}_${idx}`}`,
        title: t.title || 'Unknown',
        artist: t.subtitle || '',
        duration: Math.round((t.duration || 0) / 1000),
        thumbnail: entity.coverArt?.sources?.[0]?.url || '/icon.png',
      }));
      return res.status(200).json({ ok: true, title: entity.name || '', tracks });
    } catch (e) {
      return res.status(200).json({ ok: false, tracks: [], error: e.message });
    }
  }

  // Handle Spotify OAuth token or sp_dc cookie sign-in
  const spotifyToken = String(body.spotifyToken || '').trim();
  const spotifyCookieRaw = String(body.spotifyCookie || '').trim();
  if (spotifyToken || spotifyCookieRaw) {
    try {
      let spAccess = spotifyToken;
      if (!spAccess && spotifyCookieRaw) {
        const spDcMatch = spotifyCookieRaw.match(/sp_dc=([^;\s]+)/i);
        const spDcVal = spDcMatch ? spDcMatch[1] : spotifyCookieRaw.replace(/^sp_dc=/i, '').trim();
        const tokRes = await fetch('https://open.spotify.com/get_access_token?reason=transport&productType=web_player', {
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
            Cookie: `sp_dc=${spDcVal}`,
            Accept: 'application/json',
          },
          signal: AbortSignal.timeout(7000),
        });
        if (!tokRes.ok) throw new Error(`Spotify token HTTP ${tokRes.status}`);
        const tokData = await tokRes.json().catch(() => ({}));
        spAccess = tokData?.accessToken || '';
        if (!spAccess || tokData?.isAnonymous) {
          throw new Error('Spotify cookie expired or invalid — please sign in to open.spotify.com and copy sp_dc again');
        }
      }

      const meRes = await fetch('https://api.spotify.com/v1/me', {
        headers: { Authorization: `Bearer ${spAccess}` },
        signal: AbortSignal.timeout(6000),
      });
      if (!meRes.ok) throw new Error(`Spotify Profile HTTP ${meRes.status}`);
      const me = await meRes.json();
      return res.status(200).json({
        ok: true,
        spotifyToken: spAccess,
        name: me.display_name || me.id || 'Spotify User',
        email: me.email || '',
        handle: me.id ? `@${me.id}` : '',
        avatar: me.images?.[0]?.url || '',
      });
    } catch (e) {
      return res.status(200).json({ ok: false, error: e.message });
    }
  }

  // Handle Google OAuth Access Token sign-in
  const accessToken = String(body.accessToken || '').trim();
  if (accessToken) {
    try {
      const uRes = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
        headers: { Authorization: `Bearer ${accessToken}` },
        signal: AbortSignal.timeout(6000),
      });
      if (!uRes.ok) throw new Error(`Google Auth HTTP ${uRes.status}`);
      const u = await uRes.json();
      let playlists = [];
      try {
        const pRes = await fetch('https://www.googleapis.com/youtube/v3/playlists?part=snippet,contentDetails&mine=true&maxResults=12', {
          headers: { Authorization: `Bearer ${accessToken}` },
          signal: AbortSignal.timeout(6000),
        });
        if (pRes.ok) {
          const pd = await pRes.json();
          playlists = (pd.items || []).map((it) => ({
            id: `VL${it.id}`,
            title: it.snippet?.title || 'YouTube Playlist',
          }));
        }
      } catch {}
      return res.status(200).json({
        ok: true,
        name: u.name || u.given_name || 'Google User',
        email: u.email || '',
        handle: u.email ? `@${u.email.split('@')[0]}` : '',
        avatar: u.picture || '',
        playlists,
      });
    } catch (e) {
      return res.status(200).json({ ok: false, error: e.message });
    }
  }

  // Handle YouTube @handle / Channel lookup without requiring cookie
  const handleQuery = String(body.handle || '').trim();
  if (handleQuery && !body.cookie) {
    try {
      const clean = handleQuery.startsWith('@')
        ? handleQuery
        : `@${handleQuery.replace(/^https?:\/\/(www\.|music\.)?youtube\.com\//, '').replace(/^@/, '')}`;
      const r = await fetch(`https://www.youtube.com/${encodeURIComponent(clean)}`, {
        headers: {
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
          Cookie: 'SOCS=CAESHAgBEhJnd3NfMjAyMzA4MTAtMF9SQzIaAmVuIAEaBgiA_LyaBg',
        },
        signal: AbortSignal.timeout(6500),
      });
      if (!r.ok && r.status === 404) {
        return res.status(200).json({ ok: false, error: `Channel ${clean} not found` });
      }
      const html = await r.text();
      const titleM = html.match(/<meta property="og:title" content="([^"]+)"/);
      const imgM = html.match(/<meta property="og:image" content="([^"]+)"/);
      const name = titleM?.[1] || clean.replace(/^@/, '');
      const avatar = imgM?.[1] || '';
      return res.status(200).json({ ok: true, name, handle: clean, email: '', avatar });
    } catch (e) {
      return res.status(200).json({ ok: false, error: e.message });
    }
  }

  const cookie = cleanCookieInput(body.cookie || '');
  if (!cookie) return res.status(400).json({ ok: false, error: 'Missing cookie' });

  const headers = {
    'Content-Type': 'application/json',
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    Origin: 'https://music.youtube.com',
    Referer: 'https://music.youtube.com/',
    Cookie: cookie,
    'X-Origin': 'https://music.youtube.com',
  };
  const auth = buildAuthHeader(cookie);
  if (auth) headers.Authorization = auth;

  try {
    const ytRes = await fetch(INNERTUBE_ACCOUNT_URL, {
      method: 'POST',
      headers,
      body: JSON.stringify({ context: { client: WEB_REMIX_CLIENT } }),
      signal: AbortSignal.timeout(7500),
    });
    if (!ytRes.ok) throw new Error(`HTTP ${ytRes.status}`);
    const data = await ytRes.json();
    const info = extractAccountInfo(data);
    if (!info.name && !info.email && !info.handle) {
      return res.status(200).json({ ok: false, error: 'Cookie expired or not signed into YouTube Music' });
    }
    return res.status(200).json({ ok: true, cookie, ...info });
  } catch (err) {
    return res.status(200).json({ ok: false, error: err.message });
  }
};
