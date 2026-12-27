// Vercel Serverless Function: /api/audio?id=VIDEO_ID[&title=...&artist=...&proxy=1]
// Resolves playable audio stream URL via InnerTube ANDROID_VR / Piped / Invidious / Saavn and optionally proxies audio bytes with CORS headers.

const PIPED_INSTANCES = [
  'https://pipedapi.kavin.rocks',
  'https://pipedapi.tokhmi.xyz',
  'https://pipedapi.moomoo.me',
  'https://api.piped.private.coffee',
];

const INVIDIOUS_INSTANCES = [
  'https://inv.nadeko.net',
  'https://invidious.nerdvpn.de',
  'https://yt.artemislena.eu',
];

let ytInstancePromise = null;
async function getYtClient() {
  if (!ytInstancePromise) {
    ytInstancePromise = import('youtubei.js').then(({ Innertube }) =>
      Innertube.create({ retrieve_player: false })
    );
  }
  return ytInstancePromise;
}

async function resolveFromYoutubeJs(videoId, quality = 'auto') {
  const yt = await getYtClient();
  return raceFirstTruthy(
    ['VISIONOS', 'ANDROID_VR', 'TV', 'IOS'].map(async (client) => {
      const info = await yt.getBasicInfo(videoId, { client });
      const formats = (info?.streaming_data?.adaptive_formats || []).filter(
        (f) => f?.url && String(f.mime_type || '').startsWith('audio/')
      );
      if (!formats.length) return null;
      formats.sort((a, b) => {
        const aMp4 = String(a.mime_type || '').includes('audio/mp4') ? 1 : 0;
        const bMp4 = String(b.mime_type || '').includes('audio/mp4') ? 1 : 0;
        if (aMp4 !== bMp4) return bMp4 - aMp4;
        return quality === 'low' ? (a.bitrate || 0) - (b.bitrate || 0) : (b.bitrate || 0) - (a.bitrate || 0);
      });
      return {
        url: formats[0].url,
        mimeType: formats[0].mime_type || 'audio/mp4',
        contentLength: Number(formats[0].content_length || 0),
        source: 'youtubejs',
      };
    })
  );
}

async function resolveFromInnerTube(videoId, quality = 'auto', clientType = 'ANDROID_VR') {
  const isIos = clientType === 'IOS';
  const isVision = clientType === 'VISIONOS';
  const headers = {
    'Content-Type': 'application/json',
    'User-Agent': isVision
      ? 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)'
      : isIos
      ? 'com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)'
      : 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1)',
  };
  if (isVision) {
    headers['X-YouTube-Client-Name'] = '101';
    headers['X-YouTube-Client-Version'] = '1.02';
    headers['Origin'] = 'https://www.youtube.com';
  }
  const r = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
    method: 'POST',
    headers,
    body: JSON.stringify({
      videoId,
      contentCheckOk: true,
      racyCheckOk: true,
      context: {
        client: isVision
          ? {
              clientName: 'VISIONOS',
              clientVersion: '1.02',
              deviceMake: 'Apple',
              deviceModel: 'RealityDevice17,1',
              userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
              osName: 'visionOS',
              osVersion: '26.5.23O471',
              hl: 'en',
              gl: 'US',
            }
          : isIos
          ? {
              clientName: 'IOS',
              clientVersion: '19.29.1',
              deviceMake: 'Apple',
              deviceModel: 'iPhone16,2',
              osName: 'iPhone',
              osVersion: '17.5.1.21F90',
              hl: 'en',
              gl: 'IN',
            }
          : {
              clientName: 'ANDROID_VR',
              clientVersion: '1.60.19',
              androidSdkVersion: 32,
              osName: 'Android',
              osVersion: '12',
              hl: 'en',
              gl: 'IN',
            },
      },
    }),
    signal: AbortSignal.timeout(4500),
  });
  if (!r.ok) return null;
  const d = await r.json();
  const formats = [
    ...(d?.streamingData?.adaptiveFormats || []),
    ...(d?.streamingData?.formats || []),
  ].filter((f) => f?.url && !String(f.url).includes('.m3u8') && String(f.mimeType || '').startsWith('audio/'));
  if (!formats.length) return null;
  formats.sort((a, b) => {
    const aMp4 = String(a.mimeType || '').includes('audio/mp4') ? 1 : 0;
    const bMp4 = String(b.mimeType || '').includes('audio/mp4') ? 1 : 0;
    if (aMp4 !== bMp4) return bMp4 - aMp4;
    return quality === 'low' ? (a.bitrate || 0) - (b.bitrate || 0) : (b.bitrate || 0) - (a.bitrate || 0);
  });
  return {
    url: formats[0].url,
    mimeType: formats[0].mimeType || 'audio/mp4',
    contentLength: Number(formats[0].contentLength || 0),
    source: isVision ? 'youtube-visionos' : isIos ? 'youtube-ios' : 'youtube-vr',
  };
}

const audioStreamCache = new Map();

function raceFirstTruthy(promises) {
  return new Promise((resolve) => {
    let pending = promises.length;
    if (pending === 0) return resolve(null);
    let settled = false;
    for (const p of promises) {
      Promise.resolve(p)
        .then((val) => {
          if (!settled && val?.url) {
            settled = true;
            resolve(val);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve(null);
        });
    }
  });
}

async function resolveFromPiped(videoId) {
  return raceFirstTruthy(
    PIPED_INSTANCES.map(async (base) => {
      const r = await fetch(`${base}/streams/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(3500),
      });
      if (!r.ok) return null;
      const d = await r.json();
      const streams = Array.isArray(d?.audioStreams) ? d.audioStreams : [];
      if (!streams.length) return null;
      streams.sort((a, b) => {
        const aMp4 = String(a.mimeType || '').includes('mp4') ? 1 : 0;
        const bMp4 = String(b.mimeType || '').includes('mp4') ? 1 : 0;
        if (aMp4 !== bMp4) return bMp4 - aMp4;
        return (b.bitrate || 0) - (a.bitrate || 0);
      });
      return { url: streams[0].url, mimeType: streams[0].mimeType || 'audio/mp4', source: 'piped' };
    })
  );
}

async function resolveFromInvidious(videoId) {
  return raceFirstTruthy(
    INVIDIOUS_INSTANCES.map(async (base) => {
      const r = await fetch(`${base}/api/v1/videos/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(3500),
      });
      if (!r.ok) return null;
      const d = await r.json();
      const streams = (d?.adaptiveFormats || []).filter((f) => f?.url && String(f.type || '').startsWith('audio/'));
      if (!streams.length) return null;
      streams.sort((a, b) => {
        const aMp4 = String(a.type || '').includes('audio/mp4') ? 1 : 0;
        const bMp4 = String(b.type || '').includes('audio/mp4') ? 1 : 0;
        if (aMp4 !== bMp4) return bMp4 - aMp4;
        return Number(b.bitrate || 0) - Number(a.bitrate || 0);
      });
      return { url: streams[0].url, mimeType: streams[0].type || 'audio/mp4', source: 'invidious' };
    })
  );
}

function cleanSaavnQueryParts(title, artist) {
  const raw = String(title || '');
  const cleanTitle = raw
    .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
    .replace(/\|.*$/g, ' ')
    .replace(/\s+(?:ft\.?|feat\.?)\s+.*$/i, ' ')
    .replace(/\s+-\s+(official|lyric|audio|video|full|hd|4k|slowed|reverb|lofi|remix|status).*$/i, ' ')
    .replace(/\b(slowed|reverb|lofi|lo-fi|remix|mashup|8d|bass\s*boosted|full\s*song|official\s*video|lyric\s*video|audio)\b/gi, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  const rawArtist = String(artist || '').trim();
  const isBogusArtist =
    !rawArtist ||
    /^\d+:\d+$/.test(rawArtist) ||
    /\bviews?\b/i.test(rawArtist) ||
    /^(episode|unknown|various artists|topic|official|youtube|yt\b)/i.test(rawArtist);
  const cleanArtist = isBogusArtist
    ? ''
    : rawArtist.replace(/\s*[-&|,].*$/, '').trim();
  return { cleanTitle, cleanArtist };
}

function saavnMatches(reqTitle, reqArtist, candidateTitle, candidateArtists) {
  const words = (s) =>
    String(s || '')
      .toLowerCase()
      .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
      .replace(/[^a-z0-9\s]/g, ' ')
      .split(/\s+/)
      .filter((w) => w.length >= 2);
  const { cleanTitle, cleanArtist } = cleanSaavnQueryParts(reqTitle, reqArtist);
  const tReq = words(cleanTitle || reqTitle);
  const tCandArr = words(candidateTitle);
  const tCand = new Set(tCandArr);
  if (!tReq.length || !tCand.size) return false;
  const wordMatches = (w) =>
    tCand.has(w) ||
    (w.length >= 4 &&
      tCandArr.some(
        (c) =>
          Math.abs(c.length - w.length) <= 2 &&
          (c.startsWith(w) || w.startsWith(c))
      ));
  const tHits = tReq.filter(wordMatches).length;
  const minRatio = tReq.length <= 2 ? 0.8 : 0.6;
  if (tHits / tReq.length < minRatio) return false;

  const aReq = words(cleanArtist);
  if (aReq.length && candidateArtists) {
    const aCand = new Set(words(candidateArtists));
    if (aCand.size && !aReq.some((w) => aCand.has(w))) {
      // Allow exact/strong title match even if JioSaavn credits differ (e.g. composer vs singer)
      if (tHits / tReq.length < 0.9) return false;
    }
  }
  return true;
}

async function resolveFromSaavn(title, artist) {
  const { cleanTitle, cleanArtist } = cleanSaavnQueryParts(title, artist);
  const queries = [];
  if (cleanTitle && cleanArtist) queries.push(`${cleanTitle} ${cleanArtist}`);
  if (cleanTitle) queries.push(cleanTitle);
  const shortTitle = cleanTitle.split(/\s+/).slice(0, 3).join(' ').trim();
  if (shortTitle && shortTitle !== cleanTitle) queries.push(shortTitle);
  // Also try pipe-separated segments (e.g. "Rahman Dakait Entry Song | Dhurandhar | FA9LA")
  for (const seg of String(title || '').split('|').map((s) => s.replace(/\([^)]*\)|\[[^\]]*\]/g, '').trim()).filter((s) => s.length >= 3 && s.length <= 28)) {
    if (!queries.includes(seg)) queries.push(seg);
  }
  if (!queries.length) return null;

  const ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';

  for (const q of queries) {
    // 1. Primary: direct JioSaavn official API (no third-party mirror rate limits)
    try {
      const searchUrl = `https://www.jiosaavn.com/api.php?__call=search.getResults&_format=json&_marker=0&cc=in&includeMetaTags=1&n=6&q=${encodeURIComponent(q)}`;
      const r = await fetch(searchUrl, {
        headers: { 'User-Agent': ua },
        signal: AbortSignal.timeout(4500),
      });
      if (r.ok) {
        const data = await r.json();
        const list = Array.isArray(data?.results) ? data.results : [];
        const picked =
          list.find((song) => {
            const candTitle = song?.song || song?.title || '';
            const candArtists =
              song?.primary_artists ||
              song?.singers ||
              song?.more_info?.singers ||
              song?.subtitle ||
              '';
            return saavnMatches(title, artist, candTitle, candArtists);
          }) ||
          list.find((song) => {
            const candTitle = String(song?.song || song?.title || '').toLowerCase();
            const qWords = q.toLowerCase().split(/\s+/).filter((w) => w.length >= 3);
            return qWords.length > 0 && qWords.some((w) => candTitle.includes(w));
          });
        if (picked) {
          const enc = picked?.encrypted_media_url || picked?.more_info?.encrypted_media_url;
          if (enc) {
            const authRes = await fetch(
              `https://www.jiosaavn.com/api.php?__call=song.generateAuthToken&url=${encodeURIComponent(enc)}&bitrate=320&api_version=4&_format=json&ctx=web6dot0&_marker=0`,
              { headers: { 'User-Agent': ua }, signal: AbortSignal.timeout(4000) }
            );
            if (authRes.ok) {
              const authJson = await authRes.json();
              if (authJson?.auth_url) {
                const aacUrl = authJson.auth_url
                  .split('?')[0]
                  .replace(/^https?:\/\/[a-z0-9.-]+\.saavncdn\.com/i, 'https://aac.saavncdn.com');
                return { url: aacUrl, mimeType: 'audio/mp4', source: 'jiosaavn' };
              }
            }
          }
        }
      }
    } catch (_) {}

    // 2. Fallback: saavn.sumit.co if not rate-limited
    try {
      const r = await fetch(`https://saavn.sumit.co/api/search/songs?query=${encodeURIComponent(q)}&limit=6`, {
        signal: AbortSignal.timeout(4500),
      });
      if (r.ok) {
        const data = await r.json();
        const list = data?.data?.results || data?.results || [];
        for (const song of list) {
          const candTitle = song?.name || song?.title || '';
          const candArtists =
            song?.artists?.primary?.map((a) => a.name).join(' ') ||
            song?.primaryArtists ||
            song?.artist ||
            '';
          if (!saavnMatches(title, artist, candTitle, candArtists)) continue;
          const urls = song?.downloadUrl;
          if (!Array.isArray(urls) || !urls.length) continue;
          const best = urls[urls.length - 1]?.url || urls[urls.length - 1]?.link || urls[0]?.url || urls[0]?.link;
          if (best) return { url: best, mimeType: 'audio/mp4', source: 'saavn' };
        }
      }
    } catch (_) {}
  }
  return null;
}

const videoStreamCache = new Map();

function buildQualitiesMap(videoFormats, bestAudioUrl, source) {
  const byHeight = new Map();
  for (const f of videoFormats) {
    const h = Number(f.height) || parseInt(String(f.qualityLabel || '').replace(/\D+/g, ''), 10) || 0;
    if (!h || !f.url) continue;
    const prev = byHeight.get(h);
    if (!prev || (Number(f.bitrate) || 0) > (Number(prev.bitrate) || 0)) {
      byHeight.set(h, { height: h, label: `${h}p`, videoUrl: f.url, audioUrl: bestAudioUrl || '', bitrate: Number(f.bitrate) || 0, source });
    }
  }
  const list = [...byHeight.values()].sort((a, b) => b.height - a.height);
  if (!list.length) return null;
  const preferred = list.find((x) => x.height <= 720) || list[list.length - 1];
  return {
    videoUrl: preferred.videoUrl,
    audioUrl: preferred.audioUrl,
    source,
    qualities: list.map(({ height, label, videoUrl, audioUrl }) => ({ height, label, videoUrl, audioUrl })),
  };
}

async function resolveVideoFromVisionOS(videoId, maxHeight = 1080) {
  const r = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-YouTube-Client-Name': '101',
      'X-YouTube-Client-Version': '1.02',
      'Origin': 'https://www.youtube.com',
      'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
    },
    body: JSON.stringify({
      videoId,
      contentCheckOk: true,
      racyCheckOk: true,
      context: {
        client: {
          clientName: 'VISIONOS',
          clientVersion: '1.02',
          deviceMake: 'Apple',
          deviceModel: 'RealityDevice17,1',
          userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
          osName: 'visionOS',
          osVersion: '26.5.23O471',
          hl: 'en',
          gl: 'US',
        },
      },
    }),
    signal: AbortSignal.timeout(4500),
  });
  if (!r.ok) return null;
  const d = await r.json();
  const adaptive = Array.isArray(d?.streamingData?.adaptiveFormats) ? d.streamingData.adaptiveFormats : [];
  const muxed = Array.isArray(d?.streamingData?.formats) ? d.streamingData.formats : [];

  const vCandidates = adaptive
    .filter((f) => f?.url && String(f.mimeType || '').startsWith('video/mp4') && String(f.mimeType || '').includes('avc1'))
    .filter((f) => Number(f.height) > 0 && Number(f.height) <= maxHeight);
  const aCandidates = adaptive
    .filter((f) => f?.url && (String(f.mimeType || '').startsWith('audio/mp4') || String(f.mimeType || '').startsWith('audio/webm')))
    .sort((a, b) => (Number(b.bitrate) || 0) - (Number(a.bitrate) || 0));

  if (vCandidates.length && aCandidates[0]?.url) {
    return buildQualitiesMap(vCandidates, aCandidates[0].url, 'visionos');
  }
  const mux = muxed.filter((f) => f?.url && String(f.mimeType || '').startsWith('video/'));
  return buildQualitiesMap(mux, '', 'visionos-muxed');
}

async function resolveVideoFromPiped(videoId) {
  return new Promise((resolve) => {
    let pending = PIPED_INSTANCES.length;
    let settled = false;
    for (const base of PIPED_INSTANCES) {
      fetch(`${base}/streams/${encodeURIComponent(videoId)}`, { signal: AbortSignal.timeout(4000) })
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (settled || !d) return;
          const vStreams = (d.videoStreams || []).filter((s) => s?.url && String(s.mimeType || '').includes('mp4'));
          const aStreams = (d.audioStreams || []).filter((s) => s?.url).sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
          const res = buildQualitiesMap(vStreams, aStreams[0]?.url || '', 'piped');
          if (res?.videoUrl) {
            settled = true;
            resolve(res);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve(null);
        });
    }
  });
}

async function resolveVideoFromInvidious(videoId) {
  return new Promise((resolve) => {
    let pending = INVIDIOUS_INSTANCES.length;
    let settled = false;
    for (const base of INVIDIOUS_INSTANCES) {
      fetch(`${base}/api/v1/videos/${encodeURIComponent(videoId)}`, { signal: AbortSignal.timeout(4000) })
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (settled || !d) return;
          const adaptive = Array.isArray(d.adaptiveFormats) ? d.adaptiveFormats : [];
          const vStreams = adaptive.filter((s) => s?.url && String(s.type || '').startsWith('video/mp4'));
          const aStreams = adaptive.filter((s) => s?.url && String(s.type || '').startsWith('audio/')).sort((a, b) => Number(b.bitrate || 0) - Number(a.bitrate || 0));
          const res = buildQualitiesMap(vStreams, aStreams[0]?.url || '', 'invidious');
          if (res?.videoUrl) {
            settled = true;
            resolve(res);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve(null);
        });
    }
  });
}

async function resolveVideoFromYoutubeJs(videoId) {
  const yt = await getYtClient();
  return new Promise((resolve) => {
    const clients = ['ANDROID_VR', 'TV', 'IOS'];
    let pending = clients.length;
    let settled = false;
    for (const client of clients) {
      yt.getBasicInfo(videoId, { client })
        .then((info) => {
          if (settled) return;
          const allFormats = [
            ...(info?.streaming_data?.adaptive_formats || []),
            ...(info?.streaming_data?.formats || []),
          ];
          const vFormats = allFormats.filter(
            (f) => f?.url && f.has_video && !String(f.url).includes('.m3u8')
          ).map((f) => ({
            height: f.height || 0,
            qualityLabel: f.quality_label || '',
            url: f.url,
            bitrate: f.bitrate || 0,
          }));
          const aFormats = allFormats
            .filter((f) => f?.url && !f.has_video && String(f.mime_type || '').startsWith('audio/'))
            .sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
          const res = buildQualitiesMap(vFormats, aFormats[0]?.url || '', `youtubejs-${client}`);
          if (res?.videoUrl) {
            settled = true;
            resolve(res);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve(null);
        });
    }
  });
}

async function resolveMultiQualityVideo(videoId) {
  const cached = videoStreamCache.get(videoId);
  if (cached && cached.expireAt > Date.now()) return cached.data;

  const data = await new Promise((resolve) => {
    const racers = [
      resolveVideoFromYoutubeJs(videoId),
      resolveVideoFromVisionOS(videoId, 1080),
      resolveVideoFromPiped(videoId),
      resolveVideoFromInvidious(videoId),
    ];
    let pending = racers.length;
    let settled = false;
    for (const p of racers) {
      Promise.resolve(p)
        .then((val) => {
          if (!settled && val?.videoUrl) {
            settled = true;
            resolve(val);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve(null);
        });
    }
  });

  if (data) {
    videoStreamCache.set(videoId, { data, expireAt: Date.now() + 45 * 60 * 1000 });
  }
  return data;
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const videoId = String(req.query?.id || '').trim();
  const title = String(req.query?.title || '').trim();
  const artist = String(req.query?.artist || '').trim();
  const quality = String(req.query?.quality || 'auto').trim();
  const directUrl = String(req.query?.u || '').trim();
  const proxy = req.query?.proxy === '1';
  const wantVideo = req.query?.video === '1';
  const videoProxy = req.query?.videoProxy === '1';
  if (!videoId && !title && !directUrl) return res.status(400).json({ ok: false, error: 'Missing id' });

  try {
    if (videoProxy && directUrl && /^https:\/\/[a-z0-9.-]+\.googlevideo\.com\//i.test(directUrl)) {
      const reqRange = String(req.headers?.range || 'bytes=0-1572863');
      const m = reqRange.match(/bytes=(\d+)-(\d*)/i);
      const start = m ? Number(m[1]) : 0;
      const requestedEnd = m && m[2] ? Number(m[2]) : start + 1572863;
      const end = Math.min(requestedEnd, start + 1572863); // 1.5MB chunk (< Vercel 4.5MB limit)
      const upstream = await fetch(directUrl, {
        headers: { Range: `bytes=${start}-${end}` },
        signal: AbortSignal.timeout(9000),
      });
      if (!upstream.ok && upstream.status !== 206) {
        return res.status(502).json({ ok: false, error: `Video upstream ${upstream.status}` });
      }
      res.setHeader('Content-Type', upstream.headers.get('content-type') || 'video/mp4');
      res.setHeader('Accept-Ranges', 'bytes');
      const cr = upstream.headers.get('content-range');
      const len = upstream.headers.get('content-length');
      if (cr) res.setHeader('Content-Range', cr);
      if (len) res.setHeader('Content-Length', len);
      res.setHeader('Cache-Control', 'public, max-age=1800');
      const buf = Buffer.from(await upstream.arrayBuffer());
      return res.status(upstream.status === 206 ? 206 : 200).send(buf);
    }

    if (wantVideo && videoId) {
      const vid = await resolveMultiQualityVideo(videoId).catch(() => null);
      if (vid?.videoUrl) {
        return res.status(200).json({ ok: true, ...vid });
      }
      return res.status(200).json({ ok: false, fallback: 'embed', error: 'Direct video stream unavailable' });
    }
    let stream = null;
    if (proxy && directUrl && /^https:\/\/[a-z0-9.-]+\.(googlevideo\.com|saavncdn\.com)\//i.test(directUrl)) {
      stream = { url: directUrl, mimeType: 'audio/mp4', source: 'direct' };
    }
    const cacheKey = `${videoId}:${quality}`;
    if (!stream?.url && videoId) {
      const cached = audioStreamCache.get(cacheKey);
      if (cached && cached.expireAt > Date.now()) {
        stream = cached.stream;
      }
    }
    const resolveFreshStream = async () => {
      const racers = [];
      if (videoId) {
        racers.push(resolveFromInnerTube(videoId, quality, 'VISIONOS'));
        racers.push(resolveFromInnerTube(videoId, quality, 'ANDROID_VR'));
        racers.push(resolveFromInnerTube(videoId, quality, 'IOS'));
        racers.push(resolveFromYoutubeJs(videoId, quality));
        racers.push(resolveFromPiped(videoId));
        racers.push(resolveFromInvidious(videoId));
      }
      if (title) {
        racers.push(resolveFromSaavn(title, artist));
      }
      return await raceFirstTruthy(racers);
    };

    if (!stream?.url && (videoId || title)) {
      stream = await resolveFreshStream();
      if (stream?.url && videoId) {
        audioStreamCache.set(cacheKey, { stream, expireAt: Date.now() + 20 * 60 * 1000 });
        if (audioStreamCache.size > 300) {
          const firstKey = audioStreamCache.keys().next().value;
          audioStreamCache.delete(firstKey);
        }
      }
    }

    if (!stream?.url) {
      return res.status(404).json({ ok: false, error: 'No audio stream found' });
    }

    if (!proxy) {
      return res.status(200).json({
        ok: true,
        url: stream.url,
        mimeType: stream.mimeType,
        contentLength: stream.contentLength || 0,
        source: stream.source,
      });
    }

    const reqRange = String(req.query?.range || req.headers?.range || '').trim();
    const fetchHeaders = {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
      'Referer': 'https://music.youtube.com/',
    };
    if (reqRange) {
      const m = reqRange.match(/bytes=(\d+)-(\d*)/i);
      if (m) {
        const s = Number(m[1]);
        const e = m[2] ? Math.min(Number(m[2]), s + 524287) : s + 524287;
        fetchHeaders.Range = `bytes=${s}-${e}`;
      } else {
        fetchHeaders.Range = reqRange;
      }
    }
    let upstream = await fetch(stream.url, {
      headers: fetchHeaders,
      signal: AbortSignal.timeout(9000),
    }).catch(() => null);

    // If cached/direct URL failed (e.g. 403 IP-lock or expired), re-resolve across ALL providers
    if (!upstream || (!upstream.ok && upstream.status !== 206)) {
      audioStreamCache.delete(cacheKey);
      const fresh = await resolveFreshStream().catch(() => null);
      if (fresh?.url) {
        stream = fresh;
        upstream = await fetch(fresh.url, { headers: fetchHeaders, signal: AbortSignal.timeout(9000) }).catch(() => null);
      }
    }

    if (!upstream || (!upstream.ok && upstream.status !== 206)) {
      return res.status(502).json({ ok: false, error: `Upstream HTTP ${upstream?.status || 502}` });
    }

    let buf = Buffer.from(await upstream.arrayBuffer());
    let status = upstream.status === 206 ? 206 : 200;
    let cr = upstream.headers.get('content-range');
    let len = upstream.headers.get('content-length');

    // If upstream ignored Range and sent full >4MB file, slice cleanly so Vercel 4.5MB limit never fails
    if (reqRange && status === 200) {
      const m = reqRange.match(/bytes=(\d+)-(\d*)/i);
      if (m) {
        const start = Number(m[1]);
        const end = Math.min(buf.length - 1, m[2] ? Number(m[2]) : start + 1048575);
        const totalLen = buf.length;
        buf = buf.subarray(start, end + 1);
        status = 206;
        cr = `bytes ${start}-${end}/${totalLen}`;
        len = String(buf.length);
      }
    }

    res.setHeader('Content-Type', upstream.headers.get('content-type') || stream.mimeType || 'audio/mp4');
    if (len) res.setHeader('Content-Length', len);
    if (cr) res.setHeader('Content-Range', cr);
    res.setHeader('Accept-Ranges', 'bytes');
    res.setHeader('Cache-Control', 'public, max-age=3600');
    return res.status(status).send(buf);
  } catch (e) {
    return res.status(500).json({ ok: false, error: e.message });
  }
};
