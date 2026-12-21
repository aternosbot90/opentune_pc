// Vercel Serverless Function: /api/playlists
// Fetches real YouTube Music playlist tracks (by playlistId) OR user library playlists (with optional cookie header)

const crypto = require('crypto');

const INNERTUBE_BROWSE_URL = 'https://music.youtube.com/youtubei/v1/browse?prettyPrint=false';

function buildAuthHeader(cookie) {
  const m = String(cookie || '').match(/(?:^|;\s*)(?:__Secure-3PAPISID|SAPISID)=([^;]+)/);
  if (!m) return '';
  const ts = Math.floor(Date.now() / 1000);
  const origin = 'https://music.youtube.com';
  const hash = crypto.createHash('sha1').update(`${ts} ${m[1].trim()} ${origin}`).digest('hex');
  return `SAPISIDHASH ${ts}_${hash}`;
}
const WEB_REMIX_CLIENT = {
  clientName: 'WEB_REMIX',
  clientVersion: '1.20250101.01.00',
  hl: 'en',
  gl: 'IN'
};

function getRunsText(runs) {
  if (!Array.isArray(runs)) return '';
  return runs.map((r) => r?.text || '').join('').trim();
}

function getBestThumb(thumbnails) {
  if (!Array.isArray(thumbnails) || thumbnails.length === 0) return '';
  return thumbnails[thumbnails.length - 1]?.url || thumbnails[0]?.url || '';
}

function extractSongs(json) {
  const out = [];
  const seen = new Set();
  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) { node.forEach(walk); return; }
    const resp = node.musicResponsiveListItemRenderer;
    if (resp) {
      const videoId =
        resp?.playlistItemData?.videoId ||
        resp?.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer?.playNavigationEndpoint?.watchEndpoint?.videoId;
      if (videoId && !seen.has(videoId)) {
        const cols = Array.isArray(resp.flexColumns) ? resp.flexColumns : [];
        const title = getRunsText(cols[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs);
        const subParts = getRunsText(cols[1]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs).split('•').map(s => s.trim()).filter(Boolean);
        const thumbnail = getBestThumb(resp?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);
        if (title) {
          seen.add(videoId);
          out.push({ id: videoId, title, artist: subParts[0] || '', thumbnail });
        }
      }
      return;
    }
    for (const k of Object.keys(node)) {
      if (k !== 'thumbnails') walk(node[k]);
    }
  }
  walk(json);
  return out;
}

function extractPlaylistCards(json) {
  const out = [];
  const seen = new Set();
  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) { node.forEach(walk); return; }
    const card = node.musicTwoRowItemRenderer;
    if (card) {
      const browseId = card?.navigationEndpoint?.browseEndpoint?.browseId || '';
      if (browseId.startsWith('VL') && !seen.has(browseId)) {
        seen.add(browseId);
        const title = getRunsText(card?.title?.runs) || 'Playlist';
        const subtitle = getRunsText(card?.subtitle?.runs);
        const thumbnail = getBestThumb(card?.thumbnailRenderer?.musicThumbnailRenderer?.thumbnail?.thumbnails);
        out.push({ id: browseId, title, subtitle, thumbnail });
      }
      return;
    }
    for (const k of Object.keys(node)) {
      if (k !== 'thumbnails') walk(node[k]);
    }
  }
  walk(json);
  return out;
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,POST,OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const body = req.method === 'POST' ? (typeof req.body === 'string' ? JSON.parse(req.body || '{}') : (req.body || {})) : {};
  const playlistId = String(req.query?.id || body.playlistId || '').trim();
  const cookie = String(body.cookie || req.headers['x-yt-cookie'] || '').trim();

  const headers = {
    'Content-Type': 'application/json',
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    'Origin': 'https://music.youtube.com',
    'Referer': 'https://music.youtube.com/'
  };
  if (cookie) {
    headers.Cookie = cookie;
    headers['X-Origin'] = 'https://music.youtube.com';
    const auth = buildAuthHeader(cookie);
    if (auth) headers.Authorization = auth;
  }

  try {
    if (playlistId) {
      const browseId = playlistId.startsWith('VL') ? playlistId : `VL${playlistId}`;
      const ytRes = await fetch(INNERTUBE_BROWSE_URL, {
        method: 'POST',
        headers,
        body: JSON.stringify({ context: { client: WEB_REMIX_CLIENT }, browseId })
      });
      if (!ytRes.ok) throw new Error(`HTTP ${ytRes.status}`);
      const data = await ytRes.json();
      const tracks = extractSongs(data).slice(0, 100);
      const title =
        getRunsText(data?.header?.musicResponsiveHeaderRenderer?.title?.runs) ||
        getRunsText(data?.header?.musicDetailHeaderRenderer?.title?.runs) ||
        'YouTube Music Playlist';
      return res.status(200).json({ ok: true, id: browseId, title, tracks });
    }

    // Fetch logged-in user's YouTube Music library playlists
    const ytRes = await fetch(INNERTUBE_BROWSE_URL, {
      method: 'POST',
      headers,
      body: JSON.stringify({ context: { client: WEB_REMIX_CLIENT }, browseId: 'FEmusic_liked_playlists' })
    });
    if (!ytRes.ok) throw new Error(`HTTP ${ytRes.status}`);
    const data = await ytRes.json();
    const playlists = extractPlaylistCards(data);
    return res.status(200).json({ ok: true, playlists });
  } catch (err) {
    return res.status(200).json({ ok: false, error: err.message, tracks: [], playlists: [] });
  }
};
