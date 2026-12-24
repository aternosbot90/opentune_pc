// Vercel Serverless Function: /api/lyrics?title=...&artist=...&duration=...&provider=auto|lrclib|netease|kugou|lyricsovh
// Parallel provider lookup so synced lyrics return in <1.5s

function parseLrc(raw) {
  if (!raw || typeof raw !== 'string') return [];
  const lines = [];
  for (const row of raw.split(/\r?\n/)) {
    const matches = [...row.matchAll(/\[(\d+):(\d{2}(?:\.\d+)?)\]/g)];
    if (!matches.length) continue;
    const text = row.replace(/\[\d+:\d{2}(?:\.\d+)?\]/g, '').trim();
    for (const m of matches) {
      const time = Number(m[1]) * 60 + Number(m[2]);
      if (Number.isFinite(time) && text) lines.push({ time, text });
    }
  }
  return lines.sort((a, b) => a.time - b.time);
}

function cleanTitle(t) {
  return String(t || '')
    .replace(/\([^)]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live|feat\.?[^)]*|ft\.?[^)]*)[^)]*\)/gi, '')
    .replace(/\[[^\]]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live)[^\]]*\]/gi, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function cleanArtist(a) {
  return String(a || '')
    .replace(/\s*-\s*Topic$/i, '')
    .split(/[,&]|feat\.?|ft\.?|x\s/i)[0]
    .trim();
}

async function tryLrcLib(title, artist, duration) {
  const t = cleanTitle(title);
  const a = cleanArtist(artist);
  const params = new URLSearchParams({ track_name: t, artist_name: a });
  // Ignore short preview durations (<45s) so LRCLIB matches the full track
  if (duration >= 45) params.set('duration', String(Math.round(duration)));

  try {
    const r = await fetch(`https://lrclib.net/api/get?${params.toString()}`, {
      headers: { 'User-Agent': 'OpenTune-Web/3.1 (https://github.com/Arturo254/OpenTune)' },
      signal: AbortSignal.timeout(4500),
    });
    if (r.ok) {
      const d = await r.json();
      const lines = parseLrc(d.syncedLyrics || '');
      const plain = String(d.plainLyrics || lines.map((x) => x.text).join('\n')).trim();
      if (lines.length || plain) {
        return { provider: 'LRCLIB', syncedLyrics: d.syncedLyrics || '', plainLyrics: plain, lines };
      }
    }
  } catch {}

  try {
    const q = `${t} ${a}`.trim();
    const r = await fetch(`https://lrclib.net/api/search?q=${encodeURIComponent(q)}`, {
      headers: { 'User-Agent': 'OpenTune-Web/3.1 (https://github.com/Arturo254/OpenTune)' },
      signal: AbortSignal.timeout(4500),
    });
    if (r.ok) {
      const arr = await r.json();
      if (Array.isArray(arr) && arr.length) {
        const best = arr.find((x) => x.syncedLyrics) || arr[0];
        const lines = parseLrc(best.syncedLyrics || '');
        const plain = String(best.plainLyrics || lines.map((x) => x.text).join('\n')).trim();
        if (lines.length || plain) {
          return { provider: 'LRCLIB', syncedLyrics: best.syncedLyrics || '', plainLyrics: plain, lines };
        }
      }
    }
  } catch {}
  return null;
}

async function tryLrcLibSearchAll(title, artist) {
  const q = `${cleanTitle(title)} ${cleanArtist(artist)}`.trim();
  if (!q) return [];
  try {
    const r = await fetch(`https://lrclib.net/api/search?q=${encodeURIComponent(q)}`, {
      headers: { 'User-Agent': 'OpenTune-Web/3.1 (https://github.com/Arturo254/OpenTune)' },
      signal: AbortSignal.timeout(4500),
    });
    if (!r.ok) return [];
    const arr = await r.json();
    if (!Array.isArray(arr)) return [];
    return arr
      .map((item) => {
        const lines = parseLrc(item.syncedLyrics || '');
        const plain = String(item.plainLyrics || lines.map((x) => x.text).join('\n')).trim();
        if (!lines.length && !plain) return null;
        return {
          provider: 'LRCLIB',
          title: item.trackName || title,
          artist: item.artistName || artist,
          duration: Number(item.duration || 0) || 0,
          syncedLyrics: item.syncedLyrics || '',
          plainLyrics: plain,
          lines,
        };
      })
      .filter(Boolean)
      .slice(0, 6);
  } catch {
    return [];
  }
}

async function tryNetEase(title, artist) {
  const kw = `${cleanTitle(title)} ${cleanArtist(artist)}`.trim();
  if (!kw) return null;
  try {
    const sr = await fetch(`https://music.163.com/api/search/get?type=1&limit=3&s=${encodeURIComponent(kw)}`, {
      headers: { Referer: 'https://music.163.com/', 'User-Agent': 'Mozilla/5.0' },
      signal: AbortSignal.timeout(4000),
    });
    if (!sr.ok) return null;
    const sd = await sr.json();
    const songs = sd?.result?.songs;
    if (!Array.isArray(songs)) return null;
    for (const s of songs) {
      if (!s?.id) continue;
      const lr = await fetch(`https://music.163.com/api/song/lyric?os=pc&id=${s.id}&lv=-1`, {
        headers: { Referer: 'https://music.163.com/', 'User-Agent': 'Mozilla/5.0' },
        signal: AbortSignal.timeout(3500),
      });
      if (!lr.ok) continue;
      const ld = await lr.json();
      const raw = String(ld?.lrc?.lyric || '').trim();
      if (raw.length < 20) continue;
      const lines = parseLrc(raw);
      const plain = lines.length ? lines.map((x) => x.text).join('\n') : raw.replace(/\[\d+:\d{2}(?:\.\d+)?\]/g, '').trim();
      if (lines.length || plain) {
        return { provider: 'NetEase', syncedLyrics: lines.length ? raw : '', plainLyrics: plain, lines };
      }
    }
  } catch {}
  return null;
}

async function tryKuGou(title, artist, duration) {
  const kw = `${cleanTitle(title)} ${cleanArtist(artist)}`.trim();
  if (!kw) return null;
  try {
    const durMs = duration >= 45 ? Math.round(duration * 1000) : 0;
    const sr = await fetch(`https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=${encodeURIComponent(kw)}&duration=${durMs}`, {
      headers: { 'User-Agent': 'Mozilla/5.0' },
      signal: AbortSignal.timeout(4000),
    });
    if (!sr.ok) return null;
    const sd = await sr.json();
    const c = sd?.candidates?.[0];
    if (!c?.id || !c?.accesskey) return null;
    const dr = await fetch(`https://lyrics.kugou.com/download?ver=1&client=pc&id=${c.id}&accesskey=${c.accesskey}&fmt=lrc&charset=utf8`, {
      headers: { 'User-Agent': 'Mozilla/5.0' },
      signal: AbortSignal.timeout(3500),
    });
    if (!dr.ok) return null;
    const dd = await dr.json();
    if (!dd?.content) return null;
    const raw = Buffer.from(dd.content, 'base64').toString('utf8').trim();
    const lines = parseLrc(raw);
    const plain = lines.length ? lines.map((x) => x.text).join('\n') : raw.replace(/\[[^\]]+\]/g, '').trim();
    if (lines.length || plain) {
      return { provider: 'KuGou', syncedLyrics: lines.length ? raw : '', plainLyrics: plain, lines };
    }
  } catch {}
  return null;
}

async function tryLyricsOvh(title, artist) {
  const t = cleanTitle(title);
  const a = cleanArtist(artist);
  if (!t || !a) return null;
  try {
    const r = await fetch(`https://api.lyrics.ovh/v1/${encodeURIComponent(a)}/${encodeURIComponent(t)}`, {
      headers: { 'User-Agent': 'OpenTune-Web/3.1' },
      signal: AbortSignal.timeout(4000),
    });
    if (!r.ok) return null;
    const d = await r.json();
    const plain = String(d?.lyrics || '').trim();
    if (plain) {
      return { provider: 'Lyrics.ovh', syncedLyrics: '', plainLyrics: plain, lines: [] };
    }
  } catch {}
  return null;
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const title = String(req.query?.title || '').trim();
  const artist = String(req.query?.artist || '').trim();
  const duration = Number(req.query?.duration || 0) || 0;
  const provider = String(req.query?.provider || 'auto').toLowerCase();
  const allMode = req.query?.all === '1' || req.query?.all === 'true';

  if (!title) return res.status(400).json({ ok: false, error: 'Missing title', lines: [], plainLyrics: '' });

  const runners = {
    lrclib: () => tryLrcLib(title, artist, duration),
    netease: () => tryNetEase(title, artist),
    kugou: () => tryKuGou(title, artist, duration),
    lyricsovh: () => tryLyricsOvh(title, artist),
  };

  if (allMode) {
    const [lrcGet, lrcList, netease, kugou, ovh] = await Promise.allSettled([
      tryLrcLib(title, artist, duration),
      tryLrcLibSearchAll(title, artist),
      tryNetEase(title, artist),
      tryKuGou(title, artist, duration),
      tryLyricsOvh(title, artist),
    ]);
    const rawList = [];
    if (lrcGet.status === 'fulfilled' && lrcGet.value) {
      rawList.push({ title, artist, duration, ...lrcGet.value });
    }
    if (lrcList.status === 'fulfilled' && Array.isArray(lrcList.value)) {
      rawList.push(...lrcList.value);
    }
    for (const s of [netease, kugou, ovh]) {
      if (s.status === 'fulfilled' && s.value) {
        rawList.push({ title, artist, duration, ...s.value });
      }
    }
    const seen = new Set();
    const results = [];
    for (const item of rawList) {
      const sig = `${item.provider}|${(item.plainLyrics || '').slice(0, 60)}`;
      if (seen.has(sig)) continue;
      seen.add(sig);
      results.push({
        ...item,
        isSynced: Boolean(item.lines && item.lines.length > 0),
        preview: String(item.plainLyrics || '').split(/\r?\n/).filter(Boolean).slice(0, 2).join(' / '),
      });
    }
    results.sort((a, b) => Number(b.isSynced) - Number(a.isSynced));
    return res.status(200).json({ ok: results.length > 0, results });
  }

  if (provider !== 'auto' && runners[provider]) {
    const result = await runners[provider]();
    if (result) return res.status(200).json({ ok: true, ...result });
    return res.status(200).json({ ok: false, provider: '', syncedLyrics: '', plainLyrics: '', lines: [] });
  }

  // Parallel race: prefer synced results in priority order
  const priority = ['lrclib', 'netease', 'kugou', 'lyricsovh'];
  const settled = await Promise.allSettled(priority.map((k) => runners[k]()));
  const results = settled.map((s) => (s.status === 'fulfilled' ? s.value : null)).filter(Boolean);
  const synced = results.find((r) => r.lines && r.lines.length > 0);
  const best = synced || results[0];
  if (best) return res.status(200).json({ ok: true, ...best });

  return res.status(200).json({ ok: false, provider: '', syncedLyrics: '', plainLyrics: '', lines: [] });
};
