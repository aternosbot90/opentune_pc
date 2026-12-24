// Vercel Serverless Function: /api/search?q=...&type=song|video&gl=IN&hl=en
// Multi-source YouTube Music + YouTube Web fallback (always returns full songs, never 29s previews)

const INNERTUBE_YTM_URL = 'https://music.youtube.com/youtubei/v1/search?prettyPrint=false';
const INNERTUBE_YT_URL = 'https://www.youtube.com/youtubei/v1/search?prettyPrint=false';
const PIPED_INSTANCES = [
  'https://pipedapi.kavin.rocks',
  'https://pipedapi.adminforge.de',
  'https://api.piped.yt',
];
const INVIDIOUS_INSTANCES = [
  'https://inv.nadeko.net',
  'https://invidious.nerdvpn.de',
  'https://yt.artemislena.eu',
];
const YT_CONSENT_COOKIE = 'SOCS=CAESHAgBEhJnd3NfMjAyMzA4MTAtMF9SQzIaAmVuIAEaBgiA_LyaBg';

function getRunsText(runs) {
  if (!Array.isArray(runs)) return '';
  return runs.map((r) => r?.text || '').join('').trim();
}

function getBestThumb(thumbnails) {
  if (!Array.isArray(thumbnails) || thumbnails.length === 0) return '';
  return thumbnails[thumbnails.length - 1]?.url || thumbnails[0]?.url || '';
}

function parseDurationText(durText) {
  if (!durText || !/^\d+(:\d{2}){1,2}$/.test(durText)) return 0;
  return durText.split(':').reduce((acc, v) => acc * 60 + Number(v), 0);
}

function extractYtmItems(json) {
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
            duration: parseDurationText(durPart),
            thumbnail,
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

function extractYtWebItems(json) {
  const out = [];
  const seen = new Set();

  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) {
      for (const item of node) walk(item);
      return;
    }
    const v = node.videoRenderer;
    if (v && v.videoId && !seen.has(v.videoId)) {
      const title = getRunsText(v.title?.runs) || v.title?.simpleText || '';
      const artist = getRunsText(v.ownerText?.runs) || getRunsText(v.shortBylineText?.runs) || '';
      const durPart = v.lengthText?.simpleText || '';
      const thumbnail = getBestThumb(v.thumbnail?.thumbnails) || `https://i.ytimg.com/vi/${v.videoId}/hq720.jpg`;
      if (title) {
        seen.add(v.videoId);
        out.push({
          id: v.videoId,
          title,
          artist,
          durationText: durPart,
          duration: parseDurationText(durPart),
          thumbnail,
        });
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

async function searchYtmInnerTube(q, type, hl, gl) {
  const params = type === 'video' ? 'EgWKAQIQAWoKEAkQChADEAQQBQ%3D%3D' : 'EgWKAQIIAWoKEAkQChADEAQQBQ%3D%3D';
  const r = await fetch(INNERTUBE_YTM_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      Origin: 'https://music.youtube.com',
      Referer: 'https://music.youtube.com/',
    },
    body: JSON.stringify({
      context: {
        client: { clientName: 'WEB_REMIX', clientVersion: '1.20250101.01.00', hl, gl },
      },
      query: q,
      params,
    }),
    signal: AbortSignal.timeout(6500),
  });
  if (!r.ok) throw new Error(`YTM HTTP ${r.status}`);
  const data = await r.json();
  return extractYtmItems(data);
}

async function searchYtWebInnerTube(q, hl, gl) {
  const r = await fetch(INNERTUBE_YT_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      Origin: 'https://www.youtube.com',
      Referer: 'https://www.youtube.com/',
      Cookie: YT_CONSENT_COOKIE,
    },
    body: JSON.stringify({
      context: {
        client: { clientName: 'WEB', clientVersion: '2.20250101.00.00', hl, gl },
      },
      query: q,
      params: 'EgIQAQ%3D%3D',
    }),
    signal: AbortSignal.timeout(6500),
  });
  if (!r.ok) throw new Error(`YT HTTP ${r.status}`);
  const data = await r.json();
  return extractYtWebItems(data);
}

async function searchYtHtml(q) {
  const r = await fetch(`https://www.youtube.com/results?search_query=${encodeURIComponent(q)}&sp=EgIQAQ%253D%253D`, {
    headers: {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36',
      'Accept-Language': 'en-US,en;q=0.9',
      Cookie: YT_CONSENT_COOKIE,
    },
    signal: AbortSignal.timeout(6500),
  });
  if (!r.ok) throw new Error(`YT HTML ${r.status}`);
  const html = await r.text();
  const m = html.match(/var ytInitialData = (\{.*?\});<\/script>/);
  if (!m) return [];
  return extractYtWebItems(JSON.parse(m[1]));
}

async function searchInvidious(q) {
  for (const base of INVIDIOUS_INSTANCES) {
    try {
      const r = await fetch(`${base}/api/v1/search?q=${encodeURIComponent(q)}&type=video`, {
        signal: AbortSignal.timeout(5000),
      });
      if (!r.ok) continue;
      const arr = await r.json();
      if (!Array.isArray(arr)) continue;
      const items = arr
        .filter((v) => v && v.videoId && v.lengthSeconds > 40)
        .map((v) => ({
          id: v.videoId,
          title: v.title || 'Unknown',
          artist: v.author || '',
          duration: v.lengthSeconds || 0,
          thumbnail: `https://i.ytimg.com/vi/${v.videoId}/hq720.jpg`,
        }));
      if (items.length) return items;
    } catch {}
  }
  return [];
}

async function searchPipedServer(q, type) {
  const filter = type === 'video' ? 'videos' : 'music_songs';
  for (const base of PIPED_INSTANCES) {
    try {
      const r = await fetch(`${base}/search?q=${encodeURIComponent(q)}&filter=${filter}`, {
        signal: AbortSignal.timeout(5000),
      });
      if (!r.ok) continue;
      const d = await r.json();
      const items = (d?.items || [])
        .filter((it) => it && it.url && (it.type === 'stream' || !it.type))
        .map((it) => {
          const m = String(it.url).match(/[?&]v=([^&]+)/);
          const id = m ? m[1] : String(it.url).split('/').pop();
          return {
            id,
            title: it.title || 'Unknown',
            artist: it.uploaderName || '',
            duration: it.duration || 0,
            thumbnail: it.thumbnail || `https://i.ytimg.com/vi/${id}/hq720.jpg`,
          };
        })
        .filter((t) => t.id);
      if (items.length) return items;
    } catch {}
  }
  return [];
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const q = String(req.query?.q || '').trim();
  const type = String(req.query?.type || 'song').toLowerCase();
  const hl = String(req.query?.hl || 'en').slice(0, 5);
  const gl = String(req.query?.gl || 'IN').slice(0, 2).toUpperCase();
  if (!q) return res.status(400).json({ ok: false, items: [], error: 'Missing query' });

  if (req.query?.web === '1') {
    try {
      let answer = '';
      let sourceUrl = '';
      const ddgRes = await fetch(
        `https://api.duckduckgo.com/?q=${encodeURIComponent(q)}&format=json&no_html=1&skip_disambig=1`,
        { signal: AbortSignal.timeout(5000) }
      ).catch(() => null);
      if (ddgRes?.ok) {
        const ddg = await ddgRes.json().catch(() => ({}));
        answer = ddg?.AbstractText || ddg?.Answer || ddg?.Definition || '';
        sourceUrl = ddg?.AbstractURL || '';
      }
      if (!answer) {
        const cleanTopic = q.replace(/^(?:who is|what is|tell me about|search|define|about)\s+/i, '').trim();
        const wkRes = await fetch(
          `https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(cleanTopic)}`,
          { signal: AbortSignal.timeout(5000) }
        ).catch(() => null);
        if (wkRes?.ok) {
          const wk = await wkRes.json().catch(() => ({}));
          if (wk?.extract) {
            answer = wk.extract;
            sourceUrl = wk?.content_urls?.desktop?.page || '';
          }
        }
      }
      return res.status(200).json({ ok: Boolean(answer), query: q, answer: answer.slice(0, 420), sourceUrl });
    } catch (e) {
      return res.status(200).json({ ok: false, query: q, answer: '', error: e.message });
    }
  }

  if (req.query?.suggest === '1') {
    let suggestions = [];
    let topResults = [];

    // 1. Primary: YouTube Music get_search_suggestions (returns music queries + Top Results tracks)
    try {
      const ytmRes = await fetch('https://music.youtube.com/youtubei/v1/music/get_search_suggestions?prettyPrint=false', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          'Origin': 'https://music.youtube.com',
          'Referer': 'https://music.youtube.com/',
        },
        body: JSON.stringify({
          input: q,
          context: {
            client: {
              clientName: 'WEB_REMIX',
              clientVersion: '1.20241118.01.00',
              hl,
              gl,
            },
          },
        }),
        signal: AbortSignal.timeout(4000),
      });
      if (ytmRes.ok) {
        const ytmJson = await ytmRes.json().catch(() => ({}));
        const contents = Array.isArray(ytmJson?.contents) ? ytmJson.contents : [];
        for (const section of contents) {
          const items = section?.searchSuggestionsSectionRenderer?.contents || [];
          for (const entry of items) {
            const sugText = getRunsText(entry?.searchSuggestionRenderer?.suggestion?.runs);
            if (sugText && !suggestions.includes(sugText)) {
              suggestions.push(sugText);
            }
          }
        }
        topResults = extractYtmItems(ytmJson).slice(0, 5);
      }
    } catch {}

    // 2. Fallback/supplement: YouTube autocomplete + quick top songs if needed
    if (suggestions.length < 4) {
      try {
        const r = await fetch(
          `https://suggestqueries-clients6.youtube.com/complete/search?client=firefox&ds=yt&hl=${encodeURIComponent(hl)}&gl=${encodeURIComponent(gl)}&q=${encodeURIComponent(q)}`,
          { signal: AbortSignal.timeout(3500) }
        );
        const arr = await r.json();
        if (Array.isArray(arr?.[1])) {
          for (const s of arr[1]) {
            const clean = String(s || '').trim();
            if (clean && !suggestions.some((x) => x.toLowerCase() === clean.toLowerCase())) {
              suggestions.push(clean);
            }
          }
        }
      } catch {}
    }

    if (topResults.length === 0 && q.length >= 2) {
      try {
        topResults = (await searchYtmInnerTube(q, 'song', hl, gl)).slice(0, 4);
      } catch {}
    }

    return res.status(200).json({
      ok: true,
      suggestions: suggestions.slice(0, 8),
      topResults: topResults.slice(0, 5),
    });
  }

  const steps = [
    { name: 'ytmusic', fn: () => searchYtmInnerTube(q, type, hl, gl) },
    { name: 'ytweb', fn: () => searchYtWebInnerTube(type === 'song' ? `${q} audio` : q, hl, gl) },
    { name: 'ythtml', fn: () => searchYtHtml(type === 'song' ? `${q} song` : q) },
    { name: 'invidious', fn: () => searchInvidious(type === 'song' ? `${q} song` : q) },
    { name: 'piped', fn: () => searchPipedServer(q, type) },
  ];

  let lastErr = '';
  for (const step of steps) {
    try {
      const items = (await step.fn()).slice(0, 20);
      if (items.length > 0) {
        return res.status(200).json({ ok: true, source: step.name, items });
      }
    } catch (err) {
      lastErr = err.message;
    }
  }

  return res.status(200).json({ ok: false, source: 'none', items: [], error: lastErr || 'No results' });
};
