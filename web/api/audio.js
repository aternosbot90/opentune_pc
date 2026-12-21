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

async function resolveFromInnerTube(videoId) {
  const r = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1)',
    },
    body: JSON.stringify({
      videoId,
      context: {
        client: {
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
    signal: AbortSignal.timeout(6500),
  });
  if (!r.ok) return null;
  const d = await r.json();
  const formats = [
    ...(d?.streamingData?.adaptiveFormats || []),
    ...(d?.streamingData?.formats || []),
  ].filter((f) => f?.url && String(f.mimeType || '').startsWith('audio/'));
  if (!formats.length) return null;
  formats.sort((a, b) => {
    const aMp4 = String(a.mimeType || '').includes('audio/mp4') ? 1 : 0;
    const bMp4 = String(b.mimeType || '').includes('audio/mp4') ? 1 : 0;
    if (aMp4 !== bMp4) return bMp4 - aMp4;
    return (b.bitrate || 0) - (a.bitrate || 0);
  });
  return { url: formats[0].url, mimeType: formats[0].mimeType || 'audio/mp4', source: 'youtube' };
}

async function resolveFromPiped(videoId) {
  for (const base of PIPED_INSTANCES) {
    try {
      const r = await fetch(`${base}/streams/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(4500),
      });
      if (!r.ok) continue;
      const d = await r.json();
      const streams = Array.isArray(d?.audioStreams) ? d.audioStreams : [];
      if (!streams.length) continue;
      streams.sort((a, b) => {
        const aMp4 = String(a.mimeType || '').includes('mp4') ? 1 : 0;
        const bMp4 = String(b.mimeType || '').includes('mp4') ? 1 : 0;
        if (aMp4 !== bMp4) return bMp4 - aMp4;
        return (b.bitrate || 0) - (a.bitrate || 0);
      });
      return { url: streams[0].url, mimeType: streams[0].mimeType || 'audio/mp4', source: 'piped' };
    } catch {}
  }
  return null;
}

async function resolveFromInvidious(videoId) {
  for (const base of INVIDIOUS_INSTANCES) {
    try {
      const r = await fetch(`${base}/api/v1/videos/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(4500),
      });
      if (!r.ok) continue;
      const d = await r.json();
      const streams = (d?.adaptiveFormats || []).filter((f) => f?.url && String(f.type || '').startsWith('audio/'));
      if (!streams.length) continue;
      streams.sort((a, b) => {
        const aMp4 = String(a.type || '').includes('audio/mp4') ? 1 : 0;
        const bMp4 = String(b.type || '').includes('audio/mp4') ? 1 : 0;
        if (aMp4 !== bMp4) return bMp4 - aMp4;
        return Number(b.bitrate || 0) - Number(a.bitrate || 0);
      });
      return { url: streams[0].url, mimeType: streams[0].type || 'audio/mp4', source: 'invidious' };
    } catch {}
  }
  return null;
}

async function resolveFromSaavn(title, artist) {
  const q = `${title || ''} ${artist || ''}`.trim();
  if (!q) return null;
  try {
    const r = await fetch(`https://saavn.sumit.co/api/search/songs?query=${encodeURIComponent(q)}&limit=3`, {
      signal: AbortSignal.timeout(5500),
    });
    if (!r.ok) return null;
    const d = await r.json();
    const hit = d?.data?.results?.[0];
    const dl = Array.isArray(hit?.downloadUrl) ? hit.downloadUrl : [];
    const best = dl[dl.length - 1]?.url || dl[0]?.url;
    if (!best) return null;
    return { url: best, mimeType: 'audio/mp4', source: 'saavn' };
  } catch {
    return null;
  }
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const videoId = String(req.query?.id || '').trim();
  const title = String(req.query?.title || '').trim();
  const artist = String(req.query?.artist || '').trim();
  const proxy = req.query?.proxy === '1';
  if (!videoId && !title) return res.status(400).json({ ok: false, error: 'Missing id' });

  try {
    let stream = null;
    if (videoId) {
      stream =
        (await resolveFromInnerTube(videoId).catch(() => null)) ||
        (await resolveFromPiped(videoId).catch(() => null)) ||
        (await resolveFromInvidious(videoId).catch(() => null));
    }
    if (!stream?.url && title) {
      stream = await resolveFromSaavn(title, artist).catch(() => null);
    }

    if (!stream?.url) {
      return res.status(404).json({ ok: false, error: 'No audio stream found' });
    }

    if (!proxy) {
      return res.status(200).json({ ok: true, url: stream.url, mimeType: stream.mimeType, source: stream.source });
    }

    let upstream = await fetch(stream.url, {
      headers: { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36' },
      signal: AbortSignal.timeout(20000),
    }).catch(() => null);

    if ((!upstream || !upstream.ok) && title && stream.source !== 'saavn') {
      const saavn = await resolveFromSaavn(title, artist).catch(() => null);
      if (saavn?.url) {
        upstream = await fetch(saavn.url, { signal: AbortSignal.timeout(20000) }).catch(() => null);
      }
    }

    if (!upstream || !upstream.ok) {
      return res.status(502).json({ ok: false, error: `Upstream HTTP ${upstream?.status || 502}` });
    }

    const buf = Buffer.from(await upstream.arrayBuffer());
    res.setHeader('Content-Type', upstream.headers.get('content-type') || stream.mimeType || 'audio/mp4');
    res.setHeader('Content-Length', String(buf.length));
    res.setHeader('Cache-Control', 'public, max-age=3600');
    return res.status(200).send(buf);
  } catch (e) {
    return res.status(500).json({ ok: false, error: e.message });
  }
};
