/**
 * LRCLIB synced lyrics service
 */

function parseLrc(lrcText) {
  if (!lrcText) return [];
  const lines = lrcText.split('\n');
  const result = [];
  const timeRegex = /\[(\d{2}):(\d{2})\.?(\d{2,3})?\](.*)/;

  for (const line of lines) {
    const match = timeRegex.exec(line.trim());
    if (match) {
      const minutes = parseInt(match[1], 10);
      const seconds = parseInt(match[2], 10);
      const ms = match[3] ? parseInt(match[3].padEnd(3, '0').substring(0, 3), 10) : 0;
      const totalSeconds = minutes * 60 + seconds + ms / 1000;
      const text = match[4].trim();
      if (text) {
        result.push({ time: totalSeconds, text });
      }
    }
  }

  return result.sort((a, b) => a.time - b.time);
}

function formatLrc(syncedLines) {
  if (!Array.isArray(syncedLines) || syncedLines.length === 0) return '';
  return syncedLines.map(line => {
    const totalSec = Math.max(0, Number(line.time) || 0);
    const min = Math.floor(totalSec / 60);
    const sec = Math.floor(totalSec % 60);
    const ms = Math.floor((totalSec % 1) * 100);
    const mm = String(min).padStart(2, '0');
    const ss = String(sec).padStart(2, '0');
    const xx = String(ms).padStart(2, '0');
    return `[${mm}:${ss}.${xx}]${line.text || ''}`;
  }).join('\n');
}

function sanitizeArtist(artistName) {
  if (!artistName || typeof artistName !== 'string') return '';
  return artistName
    .replace(/\s*[•|·-]\s*\d[\d.,]*\s*[KMB]?(?:\s*(?:views?|plays?))?\b/gi, '')
    .replace(/\b\d[\d.,]*\s*[KMB]\b(?:\s*(?:views?|plays?))?/gi, '')
    .replace(/\b\d[\d.,]*\s*(?:views?|plays?)\b/gi, '')
    .replace(/\s*[-–—:]\s*topic\b/gi, '')
    .replace(/\s*\(topic\)\s*/gi, '')
    .replace(/\bTopic\b/gi, '')
    .replace(/\s+official(?:\s+channel)?\b/gi, '')
    .replace(/\s+records\b/gi, '')
    .replace(/(?:Official|Music|VEVO)$/i, '')
    .replace(/\s+(?:VEVO|Official|Music)\b/gi, '')
    .replace(/,.*|&.*/gi, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

function sanitizeTrack(trackName) {
  if (!trackName || typeof trackName !== 'string') return '';
  return trackName
    .replace(/\(.*?\)|\[.*?\]/gi, '')
    .replace(/\s*[-–—]\s*(?:official\s*(?:video|audio|music\s*video)|lyrics?|visualizer|remaster(?:ed)?)\b/gi, '')
    .replace(/\b(?:feat|ft)\b\.?.*$/gi, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

function isTrackTitleMatch(queryTitle, candidateTitle) {
  if (!queryTitle || !candidateTitle) return false;
  const norm = (s) => String(s).toLowerCase().replace(/&/g, ' and ').replace(/[^a-z0-9\u0900-\u097F\u0A00-\u0A7F]+/g, ' ').trim();
  const qStr = norm(queryTitle);
  const cStr = norm(candidateTitle);
  if (!qStr || !cStr) return false;
  const qCompact = qStr.replace(/\s+/g, '');
  const cCompact = cStr.replace(/\s+/g, '');
  if (qCompact.includes(cCompact) || cCompact.includes(qCompact)) return true;
  const qWords = qStr.split(/\s+/).filter(Boolean);
  const cWords = new Set(cStr.split(/\s+/).filter(Boolean));
  if (qWords.length === 0 || cWords.size === 0) return false;
  let overlap = 0;
  for (const w of qWords) if (cWords.has(w)) overlap++;
  return overlap / Math.max(qWords.length, cWords.size) >= 0.65;
}

let lyricsInnertubeProvider = null;
function setInnertubeProvider(fn) {
  lyricsInnertubeProvider = typeof fn === 'function' ? fn : null;
}

function parseTtmlTimestamp(ts) {
  if (!ts) return -1;
  const parts = String(ts).trim().split(':');
  if (parts.length === 3) {
    return parseFloat(parts[0]) * 3600 + parseFloat(parts[1]) * 60 + parseFloat(parts[2]);
  }
  if (parts.length === 2) {
    return parseFloat(parts[0]) * 60 + parseFloat(parts[1]);
  }
  if (/^\d+(\.\d+)?s?$/i.test(ts)) {
    return parseFloat(ts);
  }
  return -1;
}

function decodeXmlEntities(str) {
  return String(str || '')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, (_m, n) => String.fromCharCode(Number(n)))
    .replace(/\s+/g, ' ')
    .trim();
}

function parseTtmlToLrc(ttml) {
  if (!ttml || typeof ttml !== 'string') return { syncedLyrics: '', plainLyrics: '' };
  const pMatches = [...ttml.matchAll(/<p\b([^>]*)>([\s\S]*?)<\/p>/gi)];
  const lrcLines = [];
  const plainLines = [];
  for (const m of pMatches) {
    const attrs = m[1] || '';
    const inner = m[2] || '';
    const beginMatch = attrs.match(/\bbegin\s*=\s*["']([^"']+)["']/i);
    const text = decodeXmlEntities(inner.replace(/<[^>]+>/g, ' '));
    if (!text) continue;
    plainLines.push(text);
    const sec = beginMatch ? parseTtmlTimestamp(beginMatch[1]) : -1;
    if (sec >= 0 && !Number.isNaN(sec)) {
      const min = Math.floor(sec / 60);
      const rem = sec % 60;
      const whole = Math.floor(rem);
      const cs = Math.floor((rem - whole) * 100);
      lrcLines.push(`[${String(min).padStart(2, '0')}:${String(whole).padStart(2, '0')}.${String(cs).padStart(2, '0')}]${text}`);
    }
  }
  return {
    syncedLyrics: lrcLines.join('\n'),
    plainLyrics: plainLines.join('\n')
  };
}

function stripLrcTimestamps(lrc) {
  return String(lrc || '').replace(/\[\d{2}:\d{2}(?:\.\d{1,3})?\]/g, '').trim();
}

function withTimeout(promise, ms, fallback = []) {
  return Promise.race([
    promise,
    new Promise((resolve) => setTimeout(() => resolve(fallback), ms))
  ]);
}

let cachedMxmToken = '';
let cachedMxmTokenExp = 0;

async function getMusixmatchToken() {
  if (cachedMxmToken && Date.now() < cachedMxmTokenExp) return cachedMxmToken;
  try {
    const res = await fetch('https://apic-desktop.musixmatch.com/ws/1.1/token.get?app_id=web-desktop-app-v1.0', {
      headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        Cookie: 'x-mxm-user-id='
      },
      signal: AbortSignal.timeout(4000)
    });
    if (!res.ok) return '';
    const d = await res.json().catch(() => ({}));
    const tok = d?.message?.body?.user_token || '';
    if (tok && !tok.includes('UpgradeOnly')) {
      cachedMxmToken = tok;
      cachedMxmTokenExp = Date.now() + 10 * 60 * 1000;
      return tok;
    }
  } catch (_) {}
  return '';
}

async function fetchMusixmatchLyrics(trackName, artistName, durationSec = 0) {
  const t = sanitizeTrack(trackName) || String(trackName || '').trim();
  const a = sanitizeArtist(artistName) || String(artistName || '').trim();
  if (!t) return [];
  try {
    const token = await getMusixmatchToken();
    if (!token) return [];
    const mxHeaders = {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      Cookie: 'x-mxm-user-id='
    };
    const params = new URLSearchParams({
      format: 'json',
      app_id: 'web-desktop-app-v1.0',
      usertoken: token,
      q_track: t,
      q_artist: a,
      subtitle_format: 'lrc'
    });
    if (durationSec && Number(durationSec) > 45) {
      params.set('f_subtitle_length', String(Math.round(Number(durationSec))));
    }
    const res = await fetch(`https://apic-desktop.musixmatch.com/ws/1.1/matcher.subtitle.get?${params.toString()}`, {
      headers: mxHeaders,
      signal: AbortSignal.timeout(4500)
    });
    if (res.ok) {
      const d = await res.json().catch(() => ({}));
      const raw = d?.message?.body?.subtitle?.subtitle_body || '';
      const synced = parseLrc(raw);
      if (synced.length > 0) {
        return [{
          id: `musixmatch:${t}:${a}`,
          provider: 'Musixmatch',
          trackName: t,
          artistName: a || 'Unknown Artist',
          albumName: 'Musixmatch Synced',
          duration: Number(durationSec) || 0,
          hasSynced: true,
          syncedLyrics: raw,
          plainLyrics: stripLrcTimestamps(raw)
        }];
      }
    }
    const lp = new URLSearchParams({
      format: 'json',
      app_id: 'web-desktop-app-v1.0',
      usertoken: token,
      q_track: t,
      q_artist: a
    });
    const lr = await fetch(`https://apic-desktop.musixmatch.com/ws/1.1/matcher.lyrics.get?${lp.toString()}`, {
      headers: mxHeaders,
      signal: AbortSignal.timeout(4000)
    });
    if (lr.ok) {
      const ld = await lr.json().catch(() => ({}));
      const body = String(ld?.message?.body?.lyrics?.lyrics_body || '')
        .replace(/\*+[\s\S]*This Lyrics is NOT for Commercial use[\s\S]*$/i, '')
        .trim();
      if (body) {
        return [{
          id: `musixmatch-plain:${t}:${a}`,
          provider: 'Musixmatch',
          trackName: t,
          artistName: a || 'Unknown Artist',
          albumName: 'Musixmatch',
          duration: Number(durationSec) || 0,
          hasSynced: false,
          syncedLyrics: '',
          plainLyrics: body
        }];
      }
    }
  } catch (_) {}
  return [];
}

async function fetchBetterLyricsSingle(trackName, artistName) {
  if (!trackName) return [];
  try {
    const res = await fetch(
      `https://lyrics-api.boidu.dev/getLyrics?s=${encodeURIComponent(trackName)}&a=${encodeURIComponent(artistName || '')}`,
      { signal: AbortSignal.timeout(3500), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
    );
    if (!res.ok) return [];
    const data = await res.json();
    const ttml = data?.ttml || '';
    if (!ttml) return [];
    const { syncedLyrics, plainLyrics } = parseTtmlToLrc(ttml);
    if (!syncedLyrics && !plainLyrics) return [];
    return [{
      id: `betterlyrics:${trackName}:${artistName}`,
      provider: 'BetterLyrics',
      trackName,
      artistName: artistName || 'Unknown Artist',
      albumName: 'Apple Music TTML',
      duration: 0,
      hasSynced: Boolean(syncedLyrics),
      syncedLyrics,
      plainLyrics
    }];
  } catch (_) {
    return [];
  }
}

async function fetchBetterLyrics(trackName, artistName, rawQuery = '') {
  if (!trackName && !rawQuery) return [];
  const primaryArtist = String(artistName || '').split(/[,&]|feat\.?/i)[0].trim();
  if (trackName && artistName) {
    const attempts = [fetchBetterLyricsSingle(trackName, artistName)];
    if (primaryArtist && primaryArtist !== artistName) {
      attempts.push(fetchBetterLyricsSingle(trackName, primaryArtist));
    }
    const settled = await Promise.allSettled(attempts);
    for (const r of settled) {
      if (r.status === 'fulfilled' && r.value.length > 0) return r.value;
    }
  }
  const suggestQ = String(rawQuery || `${trackName} ${artistName}`).trim();
  if (suggestQ) {
    try {
      const sugRes = await fetch(
        `https://api.lyrics.ovh/suggest/${encodeURIComponent(suggestQ)}`,
        { signal: AbortSignal.timeout(3000), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
      );
      if (sugRes.ok) {
        const sugJson = await sugRes.json();
        const top = Array.isArray(sugJson?.data) ? sugJson.data.slice(0, 2) : [];
        const hits = await Promise.allSettled(
          top
            .map(item => ({ sTitle: item?.title_short || item?.title || '', sArtist: item?.artist?.name || '' }))
            .filter(x => x.sTitle && x.sArtist)
            .map(x => fetchBetterLyricsSingle(x.sTitle, x.sArtist))
        );
        for (const r of hits) {
          if (r.status === 'fulfilled' && r.value.length > 0) return r.value;
        }
      }
    } catch (_) {}
  }
  return [];
}

async function fetchKuGouLyrics(query, trackName = '', artistName = '') {
  const kw = String(query || `${trackName} ${artistName}`).trim();
  if (!kw) return [];

  const candidates = [];
  // 1. Search KuGou song catalog via mobilecdn (HTTP) to get track hashes, then fetch lyric candidates by hash
  try {
    const songRes = await fetch(
      `http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=${encodeURIComponent(kw)}&page=1&pagesize=3`,
      { signal: AbortSignal.timeout(5500), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
    );
    if (songRes.ok) {
      const songJson = await songRes.json();
      const songs = Array.isArray(songJson?.data?.info) ? songJson.data.info.slice(0, 3) : [];
      const hashLists = await Promise.allSettled(songs.filter(s => s?.hash).map(async (s) => {
        const lr = await fetch(
          `https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&hash=${encodeURIComponent(s.hash)}`,
          { signal: AbortSignal.timeout(4500) }
        );
        if (!lr.ok) return [];
        const lj = await lr.json();
        return Array.isArray(lj?.candidates) ? lj.candidates.slice(0, 2) : [];
      }));
      for (const r of hashLists) {
        if (r.status === 'fulfilled' && Array.isArray(r.value)) {
          candidates.push(...r.value);
        }
      }
    }
  } catch (_) {}

  // 2. Direct keyword fallback
  if (candidates.length === 0) {
    try {
      const searchRes = await fetch(
        `https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=${encodeURIComponent(kw)}`,
        { signal: AbortSignal.timeout(5500), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
      );
      if (searchRes.ok) {
        const searchJson = await searchRes.json();
        if (Array.isArray(searchJson?.candidates)) {
          candidates.push(...searchJson.candidates.slice(0, 3));
        }
      }
    } catch (_) {}
  }

  const seenIds = new Set();
  const uniqueCandidates = candidates.filter(c => {
    if (!c?.id || !c?.accesskey || seenIds.has(c.id)) return false;
    seenIds.add(c.id);
    return true;
  }).slice(0, 4);
  if (uniqueCandidates.length === 0) return [];

  const results = [];
  await Promise.allSettled(uniqueCandidates.map(async (cand) => {
    const dlRes = await fetch(
      `https://lyrics.kugou.com/download?ver=1&client=pc&id=${cand.id}&accesskey=${cand.accesskey}&fmt=lrc&charset=utf8`,
      { signal: AbortSignal.timeout(5000) }
    );
    if (!dlRes.ok) return;
    const dlJson = await dlRes.json();
    const rawLrc = dlJson?.content ? Buffer.from(dlJson.content, 'base64').toString('utf8') : '';
    if (!rawLrc.trim()) return;
    const parsed = parseLrc(rawLrc);
    const plain = stripLrcTimestamps(rawLrc);
    if (!plain) return;
    results.push({
      id: `kugou:${cand.id}`,
      provider: 'KuGou',
      trackName: cand.song || trackName || kw,
      artistName: cand.singer || artistName || 'Unknown Artist',
      albumName: 'KuGou Music',
      duration: cand.duration ? Math.round(Number(cand.duration) / 1000) : 0,
      hasSynced: parsed.length > 0,
      syncedLyrics: parsed.length > 0 ? rawLrc : '',
      plainLyrics: plain
    });
  }));
  return results;
}

async function fetchNetEaseLyrics(query, trackName = '', artistName = '') {
  const kw = String(query || `${trackName} ${artistName}`).trim();
  if (!kw) return [];
  const res = await fetch(
    `https://music.163.com/api/search/get?type=1&limit=3&s=${encodeURIComponent(kw)}`,
    {
      signal: AbortSignal.timeout(5500),
      headers: { Referer: 'https://music.163.com/', 'User-Agent': 'Mozilla/5.0' }
    }
  );
  if (!res.ok) return [];
  const json = await res.json();
  const songs = Array.isArray(json?.result?.songs) ? json.result.songs.slice(0, 3) : [];
  if (songs.length === 0) return [];

  const results = [];
  await Promise.allSettled(songs.map(async (song) => {
    const lrcRes = await fetch(
      `https://music.163.com/api/song/lyric?os=pc&id=${song.id}&lv=-1`,
      { signal: AbortSignal.timeout(5000), headers: { Referer: 'https://music.163.com/' } }
    );
    if (!lrcRes.ok) return;
    const lrcJson = await lrcRes.json();
    const rawLrc = lrcJson?.lrc?.lyric || '';
    if (!rawLrc.trim()) return;
    const parsed = parseLrc(rawLrc);
    const plain = stripLrcTimestamps(rawLrc);
    if (!plain || plain.length < 20) return;
    const artist = Array.isArray(song.artists) ? song.artists.map(a => a.name).filter(Boolean).join(', ') : (artistName || '');
    results.push({
      id: `netease:${song.id}`,
      provider: 'NetEase',
      trackName: song.name || trackName || kw,
      artistName: artist || 'Unknown Artist',
      albumName: song.album?.name || 'NetEase Cloud',
      duration: song.duration ? Math.round(Number(song.duration) / 1000) : 0,
      hasSynced: parsed.length > 0,
      syncedLyrics: parsed.length > 0 ? rawLrc : '',
      plainLyrics: plain
    });
  }));
  return results;
}

async function fetchLyricsOvhSingle(trackName, artistName) {
  if (!trackName || !artistName) return null;
  try {
    const res = await fetch(
      `https://api.lyrics.ovh/v1/${encodeURIComponent(artistName)}/${encodeURIComponent(trackName)}`,
      { signal: AbortSignal.timeout(5500), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
    );
    if (!res.ok) return null;
    const data = await res.json();
    const plain = String(data?.lyrics || '').trim();
    if (!plain) return null;
    return {
      id: `lyricsovh:${trackName}:${artistName}`,
      provider: 'Lyrics.ovh',
      trackName,
      artistName,
      albumName: 'Lyrics.ovh',
      duration: 0,
      hasSynced: false,
      syncedLyrics: '',
      plainLyrics: plain
    };
  } catch (_) {
    return null;
  }
}

async function fetchLyricsOvh(trackName, artistName, rawQuery = '') {
  const primaryArtist = String(artistName || '').split(/[,&]|feat\.?/i)[0].trim();
  if (trackName && artistName) {
    const direct = await fetchLyricsOvhSingle(trackName, artistName);
    if (direct) return [direct];
    if (primaryArtist && primaryArtist !== artistName) {
      const prim = await fetchLyricsOvhSingle(trackName, primaryArtist);
      if (prim) return [prim];
    }
  }
  const suggestQ = String(rawQuery || `${trackName} ${artistName}`).trim();
  if (!suggestQ) return [];
  try {
    const sugRes = await fetch(
      `https://api.lyrics.ovh/suggest/${encodeURIComponent(suggestQ)}`,
      { signal: AbortSignal.timeout(5000), headers: { 'User-Agent': 'OpenTune-Desktop/3.1.32' } }
    );
    if (!sugRes.ok) return [];
    const sugJson = await sugRes.json();
    const candidates = Array.isArray(sugJson?.data) ? sugJson.data.slice(0, 3) : [];
    const seen = new Set();
    const out = [];
    for (const item of candidates) {
      const sTitle = item?.title_short || item?.title || '';
      const sArtist = item?.artist?.name || '';
      const key = `${sArtist.toLowerCase()}::${sTitle.toLowerCase()}`;
      if (!sTitle || !sArtist || seen.has(key)) continue;
      seen.add(key);
      const hit = await fetchLyricsOvhSingle(sTitle, sArtist);
      if (hit) out.push(hit);
      if (out.length >= 2) break;
    }
    return out;
  } catch (_) {
    return [];
  }
}

function formatLrcTag(sec) {
  const s = Math.max(0, Number(sec) || 0);
  const mm = String(Math.floor(s / 60)).padStart(2, '0');
  const ss = (s % 60).toFixed(2).padStart(5, '0');
  return `[${mm}:${ss}]`;
}

async function fetchYouTubeMusicLyrics(videoId, trackName = '', artistName = '') {
  if (!videoId) return [];
  const results = [];
  const ytmHeaders = {
    'Content-Type': 'application/json',
    'User-Agent': 'com.google.android.apps.youtube.music/7.16.53 (Linux; U; Android 14) gzip'
  };
  const ytmContext = {
    client: { clientName: 'ANDROID_MUSIC', clientVersion: '7.16.53', androidSdkVersion: 34, hl: 'en', gl: 'IN' }
  };

  try {
    // 1. Fetch Lyrics tab browseId via ANDROID_MUSIC 7.16.53 /next -> /browse for real timedLyricsData
    const nextRes = await fetch('https://music.youtube.com/youtubei/v1/next?prettyPrint=false', {
      method: 'POST',
      headers: ytmHeaders,
      body: JSON.stringify({ videoId, context: ytmContext }),
      signal: AbortSignal.timeout(4500)
    });
    if (nextRes.ok) {
      const nextJson = await nextRes.json().catch(() => null);
      const tabs = nextJson?.contents?.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs || [];
      const browseId = tabs.find(t => t?.tabRenderer?.title === 'Lyrics')?.tabRenderer?.endpoint?.browseEndpoint?.browseId || '';
      if (browseId) {
        const bRes = await fetch('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false', {
          method: 'POST',
          headers: ytmHeaders,
          body: JSON.stringify({ browseId, context: ytmContext }),
          signal: AbortSignal.timeout(4500)
        });
        if (bRes.ok) {
          const bJson = await bRes.json().catch(() => null);
          const timed = bJson?.contents?.elementRenderer?.newElement?.type?.componentType?.model?.timedLyricsModel?.lyricsData?.timedLyricsData;
          if (Array.isArray(timed) && timed.length > 0) {
            const lrcLines = [];
            for (const row of timed) {
              const ms = Number(row?.cueRange?.startTimeMilliseconds);
              const txt = String(row?.lyricLine || '').trim();
              if (Number.isFinite(ms) && txt) {
                lrcLines.push(`${formatLrcTag(ms / 1000)} ${txt}`);
              }
            }
            if (lrcLines.length > 0) {
              const syncedStr = lrcLines.join('\n');
              results.push({
                id: `ytmusic-synced:${videoId}`,
                provider: 'YouTube Music',
                trackName: trackName || 'YouTube Music Track',
                artistName: artistName || 'YouTube Music',
                albumName: 'YouTube Music Synced',
                duration: 0,
                hasSynced: true,
                syncedLyrics: syncedStr,
                plainLyrics: stripLrcTimestamps(syncedStr)
              });
            }
          }
          if (results.length === 0) {
            const descRuns = bJson?.contents?.sectionListRenderer?.contents?.[0]?.musicDescriptionShelfRenderer?.description?.runs;
            const plain = Array.isArray(descRuns) ? descRuns.map(r => r?.text || '').join('').trim() : '';
            if (plain) {
              results.push({
                id: `ytmusic:${videoId}`,
                provider: 'YouTube Music',
                trackName: trackName || 'YouTube Music Track',
                artistName: artistName || 'YouTube Music',
                albumName: 'YouTube Music',
                duration: 0,
                hasSynced: false,
                syncedLyrics: '',
                plainLyrics: plain
              });
            }
          }
        }
      }
    }

    // 2. Fallback: YouTube timed captions (json3) via Innertube if not already synced
    if (results.length === 0 && lyricsInnertubeProvider) {
      const yt = await Promise.race([
        lyricsInnertubeProvider(),
        new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), 3000))
      ]).catch(() => null);
      if (yt && typeof yt.getInfo === 'function') {
        const info = await Promise.race([
          yt.getInfo(videoId),
          new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), 4000))
        ]).catch(() => null);
        const tracks = info?.captions?.caption_tracks || [];
        const picked = tracks.find(t => t?.base_url && !String(t.vss_id || '').startsWith('a.'))
          || tracks.find(t => t?.base_url);
        if (picked?.base_url) {
          const capUrl = `${picked.base_url}${picked.base_url.includes('?') ? '&' : '?'}fmt=json3`;
          const capRes = await fetch(capUrl, { signal: AbortSignal.timeout(4000) });
          if (capRes.ok) {
            const capJson = await capRes.json().catch(() => null);
            const events = Array.isArray(capJson?.events) ? capJson.events : [];
            const lrcLines = [];
            for (const ev of events) {
              if (!Array.isArray(ev?.segs) || typeof ev?.tStartMs !== 'number') continue;
              const txt = ev.segs.map(s => s?.utf8 || '').join('').replace(/\s+/g, ' ').trim();
              if (!txt || /^\[.*\]$/.test(txt)) continue;
              lrcLines.push(`${formatLrcTag(ev.tStartMs / 1000)} ${txt}`);
            }
            if (lrcLines.length >= 4) {
              const syncedStr = lrcLines.join('\n');
              results.unshift({
                id: `ytmusic-sub:${videoId}`,
                provider: 'YouTube Music',
                trackName: trackName || 'YouTube Music Track',
                artistName: artistName || 'YouTube Music',
                albumName: 'YouTube Captions (Synced)',
                duration: 0,
                hasSynced: true,
                syncedLyrics: syncedStr,
                plainLyrics: stripLrcTimestamps(syncedStr)
              });
            }
          }
        }
      }
    }
    return results;
  } catch (_) {
    return results;
  }
}

async function fetchSimpMusicLyrics(videoId) {
  if (!videoId) return [];
  try {
    const res = await fetch(`https://api-lyrics.simpmusic.org/v1/${encodeURIComponent(videoId)}`, {
      headers: { 'User-Agent': 'OpenTune/3.1.19' },
      signal: AbortSignal.timeout(5500)
    });
    if (!res.ok) return [];
    const payload = await res.json();
    const list = Array.isArray(payload?.data) ? payload.data : (Array.isArray(payload) ? payload : []);
    return list.map((item, idx) => {
      const synced = item.syncedLyrics || item.lrc || '';
      const plain = item.plainLyrics || item.plainLyric || stripLrcTimestamps(synced);
      if (!synced && !plain) return null;
      return {
        id: `simpmusic:${videoId}:${idx}`,
        provider: 'SimpMusic',
        trackName: item.songTitle || item.title || '',
        artistName: item.artistName || item.artist || '',
        albumName: item.albumName || '',
        duration: Number(item.durationSeconds || item.duration) || 0,
        hasSynced: Boolean(synced),
        syncedLyrics: synced,
        plainLyrics: plain
      };
    }).filter(Boolean);
  } catch (_) {
    return [];
  }
}

async function getLyrics(trackName, artistName, durationSec, videoId = '') {
  const cleanTrack = sanitizeTrack(trackName) || (trackName || '').trim();
  const cleanArtist = sanitizeArtist(artistName) || (artistName || '').trim();
  let plainFallback = null;

  try {
    // 1. LRCLIB exact -> search -> title-only
    const query = new URLSearchParams({
      track_name: cleanTrack,
      artist_name: cleanArtist
    });
    if (durationSec && Number(durationSec) > 0) {
      query.set('duration', Math.round(Number(durationSec)));
    }

    const lrclibHeaders = { 'User-Agent': 'OpenTune/3.1.19 (https://github.com/opentune)' };
    let res = await fetch(`https://lrclib.net/api/get?${query.toString()}`, { headers: lrclibHeaders, signal: AbortSignal.timeout(5500) });
    if (res.ok) {
      const data = await res.json();
      if (data.syncedLyrics) {
        return {
          synced: parseLrc(data.syncedLyrics),
          plain: data.plainLyrics || stripLrcTimestamps(data.syncedLyrics),
          source: 'LRCLIB'
        };
      }
      if (data.plainLyrics && !plainFallback) {
        plainFallback = { synced: [], plain: data.plainLyrics, source: 'LRCLIB' };
      }
    }

    const pickLrclibItem = (items) => {
      if (!Array.isArray(items) || items.length === 0) return null;
      const dur = Number(durationSec) || 0;
      const matching = items.filter((it) =>
        isTrackTitleMatch(cleanTrack, it.trackName) ||
        (dur > 0 && Number(it.duration) > 0 && Math.abs(Number(it.duration) - dur) <= 4)
      );
      if (matching.length === 0) return null;
      if (dur > 0) {
        matching.sort((a, b) => {
          const syncDiff = (b.syncedLyrics ? 1 : 0) - (a.syncedLyrics ? 1 : 0);
          if (syncDiff !== 0) return syncDiff;
          return Math.abs((Number(a.duration) || dur) - dur) - Math.abs((Number(b.duration) || dur) - dur);
        });
      }
      return matching.find(it => it.syncedLyrics) || matching[0];
    };

    const structuredParams = new URLSearchParams({ track_name: cleanTrack });
    if (cleanArtist) structuredParams.set('artist_name', cleanArtist);
    const [structRes, wideRes] = await Promise.allSettled([
      fetch(`https://lrclib.net/api/search?${structuredParams.toString()}`, { headers: lrclibHeaders, signal: AbortSignal.timeout(5500) }),
      fetch(`https://lrclib.net/api/search?q=${encodeURIComponent((cleanTrack + ' ' + cleanArtist).trim())}`, { headers: lrclibHeaders, signal: AbortSignal.timeout(5500) })
    ]);
    const combinedLrclib = [];
    for (const r of [structRes, wideRes]) {
      if (r.status === 'fulfilled' && r.value.ok) {
        const arr = await r.value.json().catch(() => []);
        if (Array.isArray(arr)) combinedLrclib.push(...arr);
      }
    }
    const bestItem = pickLrclibItem(combinedLrclib);
    if (bestItem?.syncedLyrics) {
      return {
        synced: parseLrc(bestItem.syncedLyrics),
        plain: bestItem.plainLyrics || stripLrcTimestamps(bestItem.syncedLyrics),
        source: 'LRCLIB'
      };
    }
    if (bestItem?.plainLyrics && !plainFallback) {
      plainFallback = { synced: [], plain: bestItem.plainLyrics, source: 'LRCLIB' };
    }
  } catch (err) {
    console.warn('LRCLIB lyrics fetch warning:', err.message);
  }

  // 2. Fallback across BetterLyrics (Apple TTML), LyricsPlus, KuGou, NetEase, YouTube Music (Synced), and Lyrics.ovh
  try {
    const fetchLyricsPlus = async () => {
      try {
        const params = new URLSearchParams({ title: cleanTrack || '', artist: cleanArtist || '' });
        if (durationSec > 0) params.set('duration', String(Math.round(durationSec)));
        const res = await fetch(`https://lyricsplus.prjktla.my.id/v2/lyrics/get?${params.toString()}`, {
          signal: AbortSignal.timeout(5000),
        });
        if (!res.ok) return [];
        const d = await res.json();
        const raw = Array.isArray(d?.lyrics) ? d.lyrics : [];
        if (!raw.length) return [];
        const syncedLyrics = raw
          .map((l) => {
            const sec = Math.max(0, Number(l.time || 0)) / 1000;
            const txt = String(l.text || '').trim();
            if (!txt) return '';
            const m = Math.floor(sec / 60).toString().padStart(2, '0');
            const s = (sec % 60).toFixed(2).padStart(5, '0');
            return `[${m}:${s}] ${txt}`;
          })
          .filter(Boolean)
          .join('\n');
        if (!syncedLyrics) return [];
        return [{
          id: `lyricsplus:${cleanTrack}`,
          provider: 'LyricsPlus',
          hasSynced: true,
          syncedLyrics,
          plainLyrics: stripLrcTimestamps(syncedLyrics),
        }];
      } catch {
        return [];
      }
    };

    const providerSettled = await Promise.allSettled([
      fetchBetterLyrics(cleanTrack, cleanArtist),
      fetchLyricsPlus(),
      videoId ? fetchYouTubeMusicLyrics(videoId, cleanTrack, cleanArtist) : Promise.resolve([]),
      fetchKuGouLyrics(`${cleanTrack} ${cleanArtist}`, cleanTrack, cleanArtist),
      fetchNetEaseLyrics(`${cleanTrack} ${cleanArtist}`, cleanTrack, cleanArtist),
      fetchLyricsOvh(cleanTrack, cleanArtist)
    ]);

    const allCandidates = providerSettled.flatMap(r => (r.status === 'fulfilled' && Array.isArray(r.value) ? r.value : []));
    const syncedHit = allCandidates.find(c => c.hasSynced && c.syncedLyrics);
    if (syncedHit) {
      return {
        synced: parseLrc(syncedHit.syncedLyrics),
        plain: syncedHit.plainLyrics || stripLrcTimestamps(syncedHit.syncedLyrics),
        source: syncedHit.provider
      };
    }
    if (plainFallback) return plainFallback;
    const plainHit = allCandidates.find(c => c.plainLyrics);
    if (plainHit) {
      return {
        synced: [],
        plain: plainHit.plainLyrics,
        source: plainHit.provider
      };
    }
  } catch (err) {
    console.warn('Multi-provider lyrics fallback warning:', err.message);
  }

  return plainFallback || { synced: [], plain: '', source: null };
}

async function searchLyrics(payload) {
  const isObj = payload && typeof payload === 'object';
  const rawQuery = isObj ? String(payload.query || '').trim() : String(payload || '').trim();
  const query = rawQuery
    .replace(/\s*[•|·-]\s*\d[\d.,]*\s*[KMB]?\s*(?:views?|plays?)\b/gi, '')
    .replace(/\b\d[\d.,]*\s*[KMB]?\s*(?:views?|plays?)\b/gi, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
  const trackHint = isObj ? sanitizeTrack(payload.title || '') : '';
  const artistHint = isObj ? sanitizeArtist(payload.artist || '') : '';
  const videoId = isObj ? String(payload.videoId || '').trim() : '';
  if (!query && !trackHint) return [];

  const effectiveTrack = trackHint || query;
  const effectiveArtist = artistHint || '';

  const lrclibSearch = async () => {
    const res = await fetch(`https://lrclib.net/api/search?q=${encodeURIComponent(query || effectiveTrack)}`, { signal: AbortSignal.timeout(5500) });
    if (!res.ok) return [];
    const items = await res.json();
    if (!Array.isArray(items)) return [];
    return items.map(item => ({
      id: `lrclib:${item.id}`,
      provider: 'LRCLIB',
      trackName: item.trackName || '',
      artistName: item.artistName || '',
      albumName: item.albumName || '',
      duration: item.duration || 0,
      hasSynced: !!item.syncedLyrics,
      syncedLyrics: item.syncedLyrics || '',
      plainLyrics: item.plainLyrics || stripLrcTimestamps(item.syncedLyrics)
    }));
  };

  const settled = await Promise.allSettled([
    withTimeout(lrclibSearch(), 6000, []),
    withTimeout(fetchBetterLyrics(effectiveTrack, effectiveArtist, query), 6500, []),
    videoId ? withTimeout(fetchYouTubeMusicLyrics(videoId, effectiveTrack, effectiveArtist), 6000, []) : Promise.resolve([]),
    withTimeout(fetchKuGouLyrics(query, effectiveTrack, effectiveArtist), 6500, []),
    withTimeout(fetchNetEaseLyrics(query, effectiveTrack, effectiveArtist), 6000, []),
    withTimeout(fetchLyricsOvh(effectiveTrack, effectiveArtist, query), 6500, [])
  ]);

  const combined = settled.flatMap(r => (r.status === 'fulfilled' && Array.isArray(r.value) ? r.value : []));
  combined.sort((a, b) => (b.hasSynced ? 1 : 0) - (a.hasSynced ? 1 : 0));
  return combined;
}

const DEVANAGARI_RE = /[\u0900-\u097F]/;
const URDU_ARABIC_RE = /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/;
const GURMUKHI_RE = /[\u0A00-\u0A7F]/;

function offlineDevanagariToHinglish(text) {
  const vowels = {
    'अ': 'a', 'आ': 'aa', 'इ': 'i', 'ई': 'ee', 'उ': 'u', 'ऊ': 'oo',
    'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऑ': 'o'
  };
  const matras = {
    'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'oo',
    'ृ': 'ri', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o'
  };
  const consonants = {
    'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'ng',
    'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'ny',
    'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
    'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n',
    'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm',
    'य': 'y', 'र': 'r', 'ल': 'l', 'व': 'v', 'श': 'sh',
    'ष': 'sh', 'स': 's', 'ह': 'h',
    'क़': 'q', 'ख़': 'kh', 'ग़': 'gh', 'ज़': 'z', 'ड़': 'd', 'ढ़': 'dh', 'फ़': 'f', 'य़': 'y'
  };
  const nuktaMap = { 'क': 'q', 'ख': 'kh', 'ग': 'gh', 'ज': 'z', 'ड': 'r', 'ढ': 'rh', 'फ': 'f', 'य': 'y' };
  const halant = '्';
  const nukta = '़';
  const anusvara = 'ं';
  const chandrabindu = 'ँ';
  const visarga = 'ः';

  return text.split(/(\s+)/).map(token => {
    if (!DEVANAGARI_RE.test(token)) return token;
    const chars = Array.from(token);
    let out = '';
    for (let i = 0; i < chars.length; i++) {
      const ch = chars[i];
      const next = chars[i + 1] || '';
      if (vowels[ch]) {
        out += vowels[ch];
        continue;
      }
      if (consonants[ch]) {
        let base = consonants[ch];
        let j = i + 1;
        if (chars[j] === nukta) {
          base = nuktaMap[ch] || base;
          j++;
        }
        const after = chars[j] || '';
        const afterNext = chars[j + 1] || '';
        if (after === halant) {
          out += base;
          i = j;
        } else if (matras[after]) {
          out += base + matras[after];
          i = j;
        } else {
          // Schwa deletion at word end
          const isWordEnd = !after || (!consonants[after] && !vowels[after] && after !== anusvara && after !== chandrabindu && after !== visarga);
          const isBeforeAnusvaraEnd = (after === anusvara || after === chandrabindu) && (!afterNext || (!consonants[afterNext] && !vowels[afterNext]));
          out += (isWordEnd && !isBeforeAnusvaraEnd) ? base : (base + 'a');
          i = j - 1;
        }
        continue;
      }
      if (ch === anusvara || ch === chandrabindu) {
        out += 'n';
      } else if (ch === visarga) {
        out += 'h';
      } else if (matras[ch]) {
        out += matras[ch];
      } else if (ch === '।' || ch === '॥') {
        out += '';
      } else if (ch !== halant && ch !== nukta) {
        out += ch;
      }
    }
    return out;
  }).join('');
}

function offlineUrduToHinglish(text) {
  const map = {
    'ا': 'a', 'آ': 'aa', 'ب': 'b', 'پ': 'p', 'ت': 't', 'ٹ': 't', 'ث': 's',
    'ج': 'j', 'چ': 'ch', 'ح': 'h', 'خ': 'kh', 'د': 'd', 'ڈ': 'd', 'ذ': 'z',
    'ر': 'r', 'ڑ': 'r', 'ز': 'z', 'ژ': 'zh', 'س': 's', 'ش': 'sh', 'ص': 's',
    'ض': 'z', 'ط': 't', 'ظ': 'z', 'ع': 'a', 'غ': 'gh', 'ف': 'f', 'ق': 'q',
    'ک': 'k', 'گ': 'g', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ں': 'n', 'و': 'o',
    'ہ': 'h', 'ھ': 'h', 'ء': "'", 'ی': 'i', 'ے': 'e', 'ي': 'i', 'أ': 'a',
    'إ': 'i', 'ؤ': 'o', 'ئ': 'i', 'ۃ': 't', '۔': '.', '،': ','
  };
  return Array.from(text).map(c => (map[c] !== undefined ? map[c] : c)).join('');
}

function offlineGurmukhiToHinglish(text) {
  const vowels = {
    'ਅ': 'a', 'ਆ': 'aa', 'ਇ': 'i', 'ਈ': 'ee', 'ਉ': 'u', 'ਊ': 'oo',
    'ਏ': 'e', 'ਐ': 'ai', 'ਓ': 'o', 'ਔ': 'au',
    'ੲ': 'i', 'ੳ': 'u'
  };
  const matras = {
    'ਾ': 'a', 'ਿ': 'i', 'ੀ': 'i', 'ੁ': 'u', 'ੂ': 'oo',
    'ੇ': 'e', 'ੈ': 'ai', 'ੋ': 'o', 'ੌ': 'au'
  };
  const consonants = {
    'ਕ': 'k', 'ਖ': 'kh', 'ਗ': 'g', 'ਘ': 'gh', 'ਙ': 'ng',
    'ਚ': 'ch', 'ਛ': 'chh', 'ਜ': 'j', 'ਝ': 'jh', 'ਞ': 'ny',
    'ਟ': 't', 'ਠ': 'th', 'ਡ': 'd', 'ਢ': 'dh', 'ਣ': 'n',
    'ਤ': 't', 'ਥ': 'th', 'ਦ': 'd', 'ਧ': 'dh', 'ਨ': 'n',
    'ਪ': 'p', 'ਫ': 'ph', 'ਬ': 'b', 'ਭ': 'bh', 'ਮ': 'm',
    'ਯ': 'y', 'ਰ': 'r', 'ਲ': 'l', 'ਵ': 'v', 'ੜ': 'r',
    'ਸ': 's', 'ਹ': 'h', 'ਸ਼': 'sh', 'ਖ਼': 'kh', 'ਗ਼': 'gh', 'ਜ਼': 'z', 'ਫ਼': 'f', 'ਲ਼': 'l'
  };
  const nuktaMap = { 'ਸ': 'sh', 'ਖ': 'kh', 'ਗ': 'gh', 'ਜ': 'z', 'ਫ': 'f', 'ਲ': 'l' };
  const halant = '੍';
  const nukta = '਼';
  const bindi = 'ਂ';
  const tippi = 'ੰ';
  const addak = 'ੱ';

  return text.split(/(\s+)/).map(token => {
    if (!GURMUKHI_RE.test(token)) return token;
    const chars = Array.from(token);
    let out = '';
    let doubleNext = false;
    for (let i = 0; i < chars.length; i++) {
      const ch = chars[i];
      if (ch === addak) {
        doubleNext = true;
        continue;
      }
      if (vowels[ch]) {
        out += vowels[ch];
        doubleNext = false;
        continue;
      }
      if (consonants[ch]) {
        let base = consonants[ch];
        let j = i + 1;
        if (chars[j] === nukta) {
          base = nuktaMap[ch] || base;
          j++;
        }
        if (doubleNext) {
          base = base.charAt(0) + base;
          doubleNext = false;
        }
        const after = chars[j] || '';
        const afterNext = chars[j + 1] || '';
        if (after === halant) {
          out += base;
          i = j;
        } else if (matras[after]) {
          out += base + matras[after];
          i = j;
        } else {
          const isWordEnd = !after || (!consonants[after] && !vowels[after] && after !== bindi && after !== tippi);
          const isBeforeNasalEnd = (after === bindi || after === tippi) && (!afterNext || (!consonants[afterNext] && !vowels[afterNext]));
          out += (isWordEnd && !isBeforeNasalEnd) ? base : (base + 'a');
          i = j - 1;
        }
        continue;
      }
      if (ch === bindi || ch === tippi) {
        out += 'n';
      } else if (matras[ch]) {
        out += matras[ch];
      } else if (ch === '।' || ch === '॥') {
        out += '';
      } else if (ch !== halant && ch !== nukta) {
        out += ch;
      }
    }
    return out;
  }).join('');
}

async function fetchGoogleRomanization(lines, sourceLang) {
  const joined = lines.join('\n');
  const url = `https://translate.googleapis.com/translate_a/single?client=gtx&sl=${sourceLang}&tl=en&dt=rm&q=${encodeURIComponent(joined)}`;
  const res = await fetch(url, {
    headers: { 'User-Agent': 'Mozilla/5.0' },
    signal: AbortSignal.timeout(8000)
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const data = await res.json();
  const blocks = Array.isArray(data?.[0]) ? data[0] : [];
  const romanFull = blocks.map(b => (Array.isArray(b) && typeof b[3] === 'string' ? b[3] : '')).join('');
  if (!romanFull.trim()) throw new Error('Empty romanization');
  return romanFull.split('\n');
}

async function transliterateToHinglish(rawText) {
  if (!rawText || typeof rawText !== 'string') return { success: false, text: rawText || '' };
  const lines = rawText.split('\n');
  const parsedLines = lines.map(rawLine => {
    // Preserve leading LRC timestamp(s) or metadata tags like [00:12.34] or [ar:Artist]
    const match = rawLine.match(/^((?:\[\d{2}:\d{2}(?:\.\d{1,3})?\]\s*)+)(.*)$/);
    if (match) {
      return { prefix: match[1], body: match[2], isMeta: false };
    }
    if (/^\[[a-z]{1,4}:.*\]$/i.test(rawLine.trim())) {
      return { prefix: rawLine, body: '', isMeta: true };
    }
    return { prefix: '', body: rawLine, isMeta: false };
  });

  const targetIndices = [];
  let hasDevanagari = false;
  let hasUrdu = false;
  let hasGurmukhi = false;
  parsedLines.forEach((entry, idx) => {
    if (!entry.isMeta && entry.body && (DEVANAGARI_RE.test(entry.body) || URDU_ARABIC_RE.test(entry.body) || GURMUKHI_RE.test(entry.body))) {
      if (DEVANAGARI_RE.test(entry.body)) hasDevanagari = true;
      if (URDU_ARABIC_RE.test(entry.body)) hasUrdu = true;
      if (GURMUKHI_RE.test(entry.body)) hasGurmukhi = true;
      targetIndices.push(idx);
    }
  });

  if (targetIndices.length === 0) {
    return { success: true, text: rawText, convertedCount: 0 };
  }

  const sl = hasGurmukhi ? 'pa' : (hasDevanagari ? 'hi' : (hasUrdu ? 'ur' : 'auto'));
  const normalizeToPlainHinglish = (s) => {
    const pre = String(s || '')
      .replace(/ḵẖ|ḴH̱/g, (m) => (m[0] === 'K' ? 'Kh' : 'kh'))
      .replace(/[āĀ]/g, (m) => (m === 'Ā' ? 'A' : 'a'))
      .replace(/[īĪ]/g, (m) => (m === 'Ī' ? 'I' : 'i'))
      .replace(/[ūŪ]/g, (m) => (m === 'Ū' ? 'U' : 'u'))
      .replace(/[ēĒ]/g, (m) => (m === 'Ē' ? 'E' : 'e'))
      .replace(/[ōŌ]/g, (m) => (m === 'Ō' ? 'O' : 'o'))
      .replace(/[śṣŚṢ]/g, (m) => (m === 'Ś' || m === 'Ṣ' ? 'Sh' : 'sh'))
      .replace(/[ṛṚ]/g, (m) => (m === 'Ṛ' ? 'R' : 'r'))
      .replace(/[ṭṬ]/g, (m) => (m === 'Ṭ' ? 'T' : 't'))
      .replace(/[ḍḌ]/g, (m) => (m === 'Ḍ' ? 'D' : 'd'))
      .replace(/[ṇṅñṁṃṆṄÑṀṂ]/g, (m) => (m === m.toUpperCase() ? 'N' : 'n'))
      .replace(/[ḻḶ]/g, (m) => (m === 'Ḷ' ? 'L' : 'l'))
      .replace(/[ḥḤ]/g, (m) => (m === 'Ḥ' ? 'H' : 'h'))
      .replace(/[ġĠ]/g, (m) => (m === 'Ġ' ? 'Gh' : 'gh'))
      .replace(/[ẓẒ]/g, (m) => (m === 'Ẓ' ? 'Z' : 'z'));
    return pre.normalize('NFKD').replace(/[\u0300-\u036F]/g, '');
  };
  const cleanLine = (s) => {
    const t = normalizeToPlainHinglish(s).replace(/\s+/g, ' ').trim();
    return t ? t.charAt(0).toUpperCase() + t.slice(1) : '';
  };

  // Process in batches of 25 lines to keep URL length safe
  for (let i = 0; i < targetIndices.length; i += 25) {
    const batchIdx = targetIndices.slice(i, i + 25);
    const batchBodies = batchIdx.map(idx => parsedLines[idx].body.replace(/<\d{2}:\d{2}(?:\.\d{1,3})?>/g, '').trim());
    let convertedBatch = null;
    try {
      const rom = await fetchGoogleRomanization(batchBodies, sl);
      if (rom.length === batchBodies.length) {
        convertedBatch = rom;
      }
    } catch (_) {}

    batchIdx.forEach((lineIdx, pos) => {
      const origBody = parsedLines[lineIdx].body;
      let romLine = convertedBatch?.[pos];
      if (!romLine || DEVANAGARI_RE.test(romLine) || URDU_ARABIC_RE.test(romLine) || GURMUKHI_RE.test(romLine)) {
        if (GURMUKHI_RE.test(origBody)) {
          romLine = offlineGurmukhiToHinglish(origBody);
        } else if (DEVANAGARI_RE.test(origBody)) {
          romLine = offlineDevanagariToHinglish(origBody);
        } else {
          romLine = offlineUrduToHinglish(origBody);
        }
      }
      parsedLines[lineIdx].body = cleanLine(romLine);
    });
  }

  const outText = parsedLines.map(p => (p.isMeta ? p.prefix : `${p.prefix}${p.body}`)).join('\n');
  return { success: true, text: outText, convertedCount: targetIndices.length };
}

module.exports = {
  getLyrics,
  searchLyrics,
  parseLrc,
  formatLrc,
  transliterateToHinglish,
  setInnertubeProvider
};

