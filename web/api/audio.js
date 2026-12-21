// Vercel Serverless Function: /api/audio?id=VIDEO_ID[&proxy=1]
// Resolves playable audio stream URL via InnerTube / Piped / Invidious and optionally proxies audio bytes with CORS headers for offline caching.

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
  const r = await fetch('https://music.youtube.com/youtubei/v1/player?prettyPrint=false', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'com.google.android.apps.youtube.music/7.02.52 (Linux; U; Android 14)',
    },
    body: JSON.stringify({
      videoId,
      context: {
        client: {
          clientName: 'ANDROID_MUSIC',
          clientVersion: '7.02.52',
          androidSdkVersion: 34,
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
  formats.sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
  return { url: formats[0].url, mimeType: formats[0].mimeType || 'audio/mp4' };
}

async function resolveFromPiped(videoId) {
  for (const base of PIPED_INSTANCES) {
    try {
      const r = await fetch(`${base}/streams/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(5000),
      });
      if (!r.ok) continue;
      const d = await r.json();
      const streams = Array.isArray(d?.audioStreams) ? d.audioStreams : [];
      if (!streams.length) continue;
      streams.sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
      return { url: streams[0].url, mimeType: streams[0].mimeType || 'audio/mp4' };
    } catch {}
  }
  return null;
}

async function resolveFromInvidious(videoId) {
  for (const base of INVIDIOUS_INSTANCES) {
    try {
      const r = await fetch(`${base}/api/v1/videos/${encodeURIComponent(videoId)}`, {
        signal: AbortSignal.timeout(5500),
      });
      if (!r.ok) continue;
      const d = await r.json();
      const streams = (d?.adaptiveFormats || []).filter((f) => f?.url && String(f.type || '').startsWith('audio/'));
      if (!streams.length) continue;
      streams.sort((a, b) => Number(b.bitrate || 0) - Number(a.bitrate || 0));
      return { url: streams[0].url, mimeType: streams[0].type || 'audio/mp4' };
    } catch {}
  }
  return null;
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const videoId = String(req.query?.id || '').trim();
  const proxy = req.query?.proxy === '1';
  if (!videoId) return res.status(400).json({ ok: false, error: 'Missing id' });

  try {
    const stream =
      (await resolveFromInnerTube(videoId).catch(() => null)) ||
      (await resolveFromPiped(videoId).catch(() => null)) ||
      (await resolveFromInvidious(videoId).catch(() => null));

    if (!stream?.url) {
      return res.status(404).json({ ok: false, error: 'No audio stream found' });
    }

    if (!proxy) {
      return res.status(200).json({ ok: true, url: stream.url, mimeType: stream.mimeType });
    }

    const upstream = await fetch(stream.url, {
      headers: { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36' },
      signal: AbortSignal.timeout(25000),
    });
    if (!upstream.ok) {
      return res.status(502).json({ ok: false, error: `Upstream HTTP ${upstream.status}` });
    }
    const buf = Buffer.from(await upstream.arrayBuffer());
    res.setHeader('Content-Type', upstream.headers.get('content-type') || stream.mimeType || 'audio/mp4');
    res.setHeader('Cache-Control', 'public, max-age=3600');
    return res.status(200).send(buf);
  } catch (e) {
    return res.status(500).json({ ok: false, error: e.message });
  }
};
