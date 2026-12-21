// Vercel Serverless Function: /api/search?q=...&type=song|video
// Queries YouTube Music InnerTube directly server-side (zero CORS, real YT Music results!)

const INNERTUBE_SEARCH_URL = 'https://music.youtube.com/youtubei/v1/search?prettyPrint=false';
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

function extractItems(json) {
  const out = [];
  const seen = new Set();

  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) {
      for (const item of node) walk(item);
      return;
    }
    const resp = node.musicResponsiveListItemRenderer;
    if (resp) {
      const videoId =
        resp?.playlistItemData?.videoId ||
        resp?.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer?.playNavigationEndpoint?.watchEndpoint?.videoId ||
        resp?.navigationEndpoint?.watchEndpoint?.videoId;

      if (videoId && !seen.has(videoId)) {
        const cols = Array.isArray(resp.flexColumns) ? resp.flexColumns : [];
        const title = getRunsText(cols[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs);
        const subRuns = cols[1]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs || [];
        const subParts = getRunsText(subRuns).split('•').map((s) => s.trim()).filter(Boolean);
        const artist = subParts[0] || '';
        const durPart = subParts.find((p) => /^\d+:\d{2}(:\d{2})?$/.test(p)) || '';
        const thumbnail = getBestThumb(resp?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);

        if (title) {
          seen.add(videoId);
          out.push({
            id: videoId,
            title,
            artist,
            durationText: durPart,
            duration: durPart
              ? durPart.split(':').reduce((acc, v) => acc * 60 + Number(v), 0)
              : 0,
            thumbnail
          });
        }
      }
      return;
    }
    for (const key of Object.keys(node)) {
      if (key !== 'thumbnails') walk(node[key]);
    }
  }

  walk(json);
  return out;
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const q = String(req.query?.q || '').trim();
  const type = String(req.query?.type || 'song').toLowerCase();
  if (!q) return res.status(400).json({ ok: false, items: [], error: 'Missing query' });

  // InnerTube params: songs vs videos
  const params = type === 'video' ? 'EgWKAQIQAWoKEAkQChADEAQQBQ%3D%3D' : 'EgWKAQIIAWoKEAkQChADEAQQBQ%3D%3D';

  try {
    const ytRes = await fetch(INNERTUBE_SEARCH_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        'Origin': 'https://music.youtube.com',
        'Referer': 'https://music.youtube.com/'
      },
      body: JSON.stringify({
        context: { client: WEB_REMIX_CLIENT },
        query: q,
        params
      })
    });

    if (!ytRes.ok) {
      throw new Error(`YouTube Music HTTP ${ytRes.status}`);
    }

    const data = await ytRes.json();
    const items = extractItems(data).slice(0, 20);
    return res.status(200).json({ ok: true, source: 'ytmusic', items });
  } catch (err) {
    return res.status(200).json({ ok: false, source: 'error', items: [], error: err.message });
  }
};
