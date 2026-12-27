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

let cachedMxmToken = '';
let cachedMxmTokenExp = 0;

async function getMusixmatchToken() {
  if (cachedMxmToken && Date.now() < cachedMxmTokenExp) return cachedMxmToken;
  try {
    const r = await fetch('https://apic-desktop.musixmatch.com/ws/1.1/token.get?app_id=web-desktop-app-v1.0', {
      headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        Cookie: 'x-mxm-user-id=',
      },
      signal: AbortSignal.timeout(4000),
    });
    if (!r.ok) return '';
    const d = await r.json().catch(() => ({}));
    const tok = d?.message?.body?.user_token || '';
    if (tok && !tok.includes('UpgradeOnly')) {
      cachedMxmToken = tok;
      cachedMxmTokenExp = Date.now() + 10 * 60 * 1000;
      return tok;
    }
  } catch {}
  return '';
}

async function tryMusixmatch(title, artist, duration) {
  const t = cleanTitle(title);
  const a = cleanArtist(artist);
  if (!t) return null;
  try {
    const token = await getMusixmatchToken();
    if (!token) return null;
    const mxHeaders = {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      Cookie: 'x-mxm-user-id=',
    };
    const params = new URLSearchParams({
      format: 'json',
      app_id: 'web-desktop-app-v1.0',
      usertoken: token,
      q_track: t,
      q_artist: a,
      subtitle_format: 'lrc',
    });
    if (duration > 45) params.set('f_subtitle_length', String(Math.round(duration)));
    const r = await fetch(`https://apic-desktop.musixmatch.com/ws/1.1/matcher.subtitle.get?${params.toString()}`, {
      headers: mxHeaders,
      signal: AbortSignal.timeout(4500),
    });
    if (r.ok) {
      const d = await r.json().catch(() => ({}));
      const raw = d?.message?.body?.subtitle?.subtitle_body || '';
      const lines = parseLrc(raw);
      if (lines.length) {
        const plain = lines.map((l) => l.text).join('\n');
        return { provider: 'Musixmatch', syncedLyrics: raw, plainLyrics: plain, lines };
      }
    }
    const lp = new URLSearchParams({
      format: 'json',
      app_id: 'web-desktop-app-v1.0',
      usertoken: token,
      q_track: t,
      q_artist: a,
    });
    const lr = await fetch(`https://apic-desktop.musixmatch.com/ws/1.1/matcher.lyrics.get?${lp.toString()}`, {
      headers: mxHeaders,
      signal: AbortSignal.timeout(4000),
    });
    if (lr.ok) {
      const ld = await lr.json().catch(() => ({}));
      const body = String(ld?.message?.body?.lyrics?.lyrics_body || '')
        .replace(/\*+[\s\S]*This Lyrics is NOT for Commercial use[\s\S]*$/i, '')
        .trim();
      if (body) return { provider: 'Musixmatch', syncedLyrics: '', plainLyrics: body, lines: [] };
    }
  } catch {}
  return null;
}

async function trySimpMusic(videoId, duration) {
  const vid = String(videoId || '').trim();
  if (!/^[a-zA-Z0-9_-]{11}$/.test(vid)) return null;
  try {
    const r = await fetch(`https://api-lyrics.simpmusic.org/v1/${encodeURIComponent(vid)}`, {
      headers: { 'User-Agent': 'SimpMusicLyrics/1.0' },
      signal: AbortSignal.timeout(4500),
    });
    if (!r.ok) return null;
    const d = await r.json().catch(() => ({}));
    const list = Array.isArray(d?.data) ? d.data : [];
    const pick =
      (duration > 0 && list.find((x) => Math.abs((x?.durationSeconds || 0) - duration) <= 10 && x?.syncedLyrics)) ||
      list.find((x) => x?.syncedLyrics) ||
      list[0];
    if (!pick) return null;
    const raw = pick.syncedLyrics || '';
    const lines = parseLrc(raw);
    const plain = (pick.plainLyric || lines.map((l) => l.text).join('\n')).trim();
    if (!lines.length && !plain) return null;
    return { provider: 'SimpMusic', syncedLyrics: lines.length ? raw : '', plainLyrics: plain, lines };
  } catch {
    return null;
  }
}

function parseTtmlTimeSec(ts) {
  const s = String(ts || '').trim();
  if (!s) return NaN;
  if (s.endsWith('s')) return parseFloat(s);
  const parts = s.split(':').map(Number);
  if (parts.some(Number.isNaN)) return NaN;
  if (parts.length === 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  if (parts.length === 2) return parts[0] * 60 + parts[1];
  return parts[0];
}

async function tryBetterLyrics(title, artist) {
  const t = cleanTitle(title);
  const a = cleanArtist(artist);
  if (!t) return null;
  try {
    const r = await fetch(
      `https://lyrics-api.boidu.dev/getLyrics?s=${encodeURIComponent(t)}&a=${encodeURIComponent(a)}`,
      { headers: { 'User-Agent': 'OpenTune-Web/3.1.28' }, signal: AbortSignal.timeout(4000) }
    );
    if (!r.ok) return null;
    const d = await r.json().catch(() => ({}));
    const ttml = String(d?.ttml || '');
    if (!ttml) return null;
    const lrcRows = [];
    const plainRows = [];
    const pRegex = /<p\b([^>]*)>([\s\S]*?)<\/p>/gi;
    let m;
    while ((m = pRegex.exec(ttml)) !== null) {
      const attrs = m[1] || '';
      const beginMatch = attrs.match(/\bbegin="([^"]+)"/i);
      const text = m[2].replace(/<[^>]+>/g, '').replace(/&amp;/g, '&').replace(/&apos;/g, "'").replace(/&quot;/g, '"').trim();
      if (!text) continue;
      plainRows.push(text);
      if (beginMatch?.[1]) {
        const sec = parseTtmlTimeSec(beginMatch[1]);
        if (Number.isFinite(sec)) {
          const mm = String(Math.floor(sec / 60)).padStart(2, '0');
          const ss = (sec % 60).toFixed(2).padStart(5, '0');
          lrcRows.push(`[${mm}:${ss}] ${text}`);
        }
      }
    }
    const raw = lrcRows.join('\n');
    const lines = parseLrc(raw);
    const plain = plainRows.join('\n').trim();
    if (!lines.length && !plain) return null;
    return { provider: 'BetterLyrics', syncedLyrics: lines.length ? raw : '', plainLyrics: plain, lines };
  } catch {
    return null;
  }
}

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const title = String(req.query?.title || '').trim();
  const artist = String(req.query?.artist || '').trim();
  const videoId = String(req.query?.videoId || '').trim();
  const duration = Number(req.query?.duration || 0) || 0;
  const provider = String(req.query?.provider || 'auto').toLowerCase();
  const allMode = req.query?.all === '1' || req.query?.all === 'true';

  if (!title) return res.status(400).json({ ok: false, error: 'Missing title', lines: [], plainLyrics: '' });

async function tryYouTubeMusic(videoId) {
  const vid = String(videoId || '').trim();
  if (!/^[a-zA-Z0-9_-]{11}$/.test(vid)) return null;
  const headers = {
    'Content-Type': 'application/json',
    'User-Agent': 'com.google.android.apps.youtube.music/7.16.53 (Linux; U; Android 14) gzip',
  };
  const context = {
    client: { clientName: 'ANDROID_MUSIC', clientVersion: '7.16.53', androidSdkVersion: 34, hl: 'en', gl: 'IN' },
  };
  try {
    const nextRes = await fetch('https://music.youtube.com/youtubei/v1/next?prettyPrint=false', {
      method: 'POST',
      headers,
      body: JSON.stringify({ videoId: vid, context }),
      signal: AbortSignal.timeout(4500),
    });
    if (!nextRes.ok) return null;
    const nextJson = await nextRes.json().catch(() => null);
    const tabs = nextJson?.contents?.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs || [];
    const browseId = tabs.find((t) => t?.tabRenderer?.title === 'Lyrics')?.tabRenderer?.endpoint?.browseEndpoint?.browseId || '';
    if (!browseId) return null;
    const bRes = await fetch('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false', {
      method: 'POST',
      headers,
      body: JSON.stringify({ browseId, context }),
      signal: AbortSignal.timeout(4500),
    });
    if (!bRes.ok) return null;
    const bJson = await bRes.json().catch(() => null);
    const timed = bJson?.contents?.elementRenderer?.newElement?.type?.componentType?.model?.timedLyricsModel?.lyricsData?.timedLyricsData;
    if (Array.isArray(timed) && timed.length > 0) {
      const lrcRows = [];
      for (const row of timed) {
        const ms = Number(row?.cueRange?.startTimeMilliseconds);
        const txt = String(row?.lyricLine || '').trim();
        if (Number.isFinite(ms) && txt) {
          const sec = ms / 1000;
          const mm = String(Math.floor(sec / 60)).padStart(2, '0');
          const ss = (sec % 60).toFixed(2).padStart(5, '0');
          lrcRows.push(`[${mm}:${ss}] ${txt}`);
        }
      }
      if (lrcRows.length > 0) {
        const raw = lrcRows.join('\n');
        const lines = parseLrc(raw);
        const plain = lines.map((l) => l.text).join('\n');
        return { provider: 'YouTube Music', syncedLyrics: raw, plainLyrics: plain, lines };
      }
    }
    const descRuns = bJson?.contents?.sectionListRenderer?.contents?.[0]?.musicDescriptionShelfRenderer?.description?.runs;
    const plain = Array.isArray(descRuns) ? descRuns.map((r) => r?.text || '').join('').trim() : '';
    if (plain) return { provider: 'YouTube Music', syncedLyrics: '', plainLyrics: plain, lines: [] };
  } catch {}
  return null;
}

async function tryLyricsPlus(title, artist, duration) {
  try {
    const params = new URLSearchParams({ title: title || '', artist: artist || '' });
    if (duration > 0) params.set('duration', String(Math.round(duration)));
    const r = await fetch(`https://lyricsplus.prjktla.my.id/v2/lyrics/get?${params.toString()}`, {
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) return null;
    const d = await r.json();
    const rawLines = Array.isArray(d?.lyrics) ? d.lyrics : [];
    if (!rawLines.length) return null;
    const lines = rawLines
      .map((l) => ({
        time: Math.max(0, Number(l.time || 0)) / 1000,
        text: String(l.text || '').trim(),
      }))
      .filter((l) => l.text);
    if (!lines.length) return null;
    const syncedLyrics = lines
      .map((l) => {
        const m = Math.floor(l.time / 60).toString().padStart(2, '0');
        const s = (l.time % 60).toFixed(2).padStart(5, '0');
        return `[${m}:${s}] ${l.text}`;
      })
      .join('\n');
    const plainLyrics = lines.map((l) => l.text).join('\n');
    return { provider: 'LyricsPlus', syncedLyrics, plainLyrics, lines };
  } catch {
    return null;
  }
}

  const runners = {
    ytmusic: () => tryYouTubeMusic(videoId),
    betterlyrics: () => tryBetterLyrics(title, artist),
    lyricsplus: () => tryLyricsPlus(title, artist, duration),
    lrclib: () => tryLrcLib(title, artist, duration),
    netease: () => tryNetEase(title, artist),
    kugou: () => tryKuGou(title, artist, duration),
    lyricsovh: () => tryLyricsOvh(title, artist),
  };

  if (allMode) {
    const [ytm, better, lplus, lrcGet, lrcList, netease, kugou, ovh] = await Promise.allSettled([
      tryYouTubeMusic(videoId),
      tryBetterLyrics(title, artist),
      tryLyricsPlus(title, artist, duration),
      tryLrcLib(title, artist, duration),
      tryLrcLibSearchAll(title, artist),
      tryNetEase(title, artist),
      tryKuGou(title, artist, duration),
      tryLyricsOvh(title, artist),
    ]);
    const rawList = [];
    for (const s of [ytm, better, lplus, lrcGet]) {
      if (s.status === 'fulfilled' && s.value) {
        rawList.push({ title, artist, duration, ...s.value });
      }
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
  const priority = ['ytmusic', 'betterlyrics', 'lyricsplus', 'lrclib', 'netease', 'kugou', 'lyricsovh'];
  const settled = await Promise.allSettled(priority.map((k) => runners[k]()));
  const results = settled.map((s) => (s.status === 'fulfilled' ? s.value : null)).filter(Boolean);
  const synced = results.find((r) => r.lines && r.lines.length > 0);
  const best = synced || results[0];
  if (best) return res.status(200).json({ ok: true, ...best });

  return res.status(200).json({ ok: false, provider: '', syncedLyrics: '', plainLyrics: '', lines: [] });
};
