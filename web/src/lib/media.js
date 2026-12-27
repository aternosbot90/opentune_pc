import { PIPED_INSTANCES } from './constants';

export function fmtTime(sec) {
  if (!Number.isFinite(sec) || sec < 0) return '0:00';
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60).toString().padStart(2, '0');
  return `${m}:${s}`;
}

// Exact port of Android YouTubeUtils.kt highRes()
export function hiResThumb(url) {
  if (!url) return '/icon.png';
  const s = String(url);
  if (s.includes('googleusercontent.com') || s.includes('ggpht.com')) {
    if (/=w\d+-h\d+/.test(s)) return `${s.split('=w')[0]}=w1080-h1080-p-l90-rj`;
    if (/w\d+-h\d+/.test(s)) return s.replace(/w\d+-h\d+/g, 'w1080-h1080');
    if (/^https:\/\/yt3\.ggpht\.com\/.*=s\d+/.test(s)) return `${s.split('=s')[0]}=s1080`;
    return s;
  }
  if (s.includes('i.ytimg.com')) {
    const cleanBase = s.split('?')[0];
    const tokens = [
      'sddefault', 'hqdefault', 'mqdefault', 'default',
      'sd1', 'sd2', 'sd3', 'hq1', 'hq2', 'hq3', 'mq1', 'mq2', 'mq3',
    ];
    for (const tok of tokens) {
      if (cleanBase.includes(`${tok}.jpg`)) return cleanBase.replace(`${tok}.jpg`, 'hq720.jpg');
    }
    return s;
  }
  if (s.includes('mzstatic.com')) {
    return s.replace(/\/\d+x\d+bb\./, '/1000x1000bb.');
  }
  return s;
}

export function normalizeTrack(t) {
  if (!t) return null;
  const rawThumb = t.rawThumbnail || t.thumbnail || '/icon.png';
  return { ...t, rawThumbnail: rawThumb, thumbnail: hiResThumb(rawThumb) };
}

function rgbToHsl(r, g, b) {
  r /= 255; g /= 255; b /= 255;
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  let h = 0, s = 0;
  const l = (max + min) / 2;
  if (max !== min) {
    const d = max - min;
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
    switch (max) {
      case r: h = (g - b) / d + (g < b ? 6 : 0); break;
      case g: h = (b - r) / d + 2; break;
      default: h = (r - g) / d + 4; break;
    }
    h /= 6;
  }
  return [Math.round(h * 360), Math.round(s * 100), Math.round(l * 100)];
}

export function hexToRgb(hex) {
  const clean = String(hex || '#fa2d48').replace('#', '');
  const num = parseInt(clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean, 16);
  if (Number.isNaN(num)) return [250, 45, 72];
  return [(num >> 16) & 255, (num >> 8) & 255, num & 255];
}

export function applyMonetPalette(r, g, b, pureBlack = false) {
  const [h, s] = rgbToHsl(r, g, b);
  const sat = Math.max(58, Math.min(90, s));
  const bgSat = Math.min(30, Math.max(12, s));
  const root = document.documentElement.style;
  const accent = `hsl(${h}, ${sat}%, 60%)`;
  const accent2 = `hsl(${(h + 22) % 360}, ${sat}%, 72%)`;
  const bg = pureBlack ? '#000000' : `hsl(${h}, ${bgSat}%, 5%)`;
  root.setProperty('--accent', accent);
  root.setProperty('--accent-2', accent2);
  root.setProperty('--accent-soft', `hsla(${h}, ${sat}%, 56%, 0.24)`);
  root.setProperty('--accent-text', `hsl(${h}, 92%, 88%)`);
  root.setProperty('--bg', bg);
  root.setProperty('--surface', pureBlack ? 'rgba(16, 16, 16, 0.86)' : `hsla(${h}, ${bgSat}%, 12%, 0.76)`);
  root.setProperty('--surface-strong', pureBlack ? 'rgba(12, 12, 12, 0.96)' : `hsla(${h}, ${bgSat}%, 11%, 0.94)`);
  root.setProperty('--card-bg', pureBlack ? 'rgba(18, 18, 18, 0.9)' : `hsla(${h}, ${bgSat}%, 11%, 0.86)`);
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', bg);
}

export function clearMonetOverrides() {
  const root = document.documentElement.style;
  ['--accent', '--accent-2', '--accent-soft', '--accent-text', '--bg', '--surface', '--surface-strong', '--card-bg'].forEach((p) => root.removeProperty(p));
}

export function extractArtColors(url, applyMonet = false, pureBlack = false) {
  if (!url || url === '/icon.png') {
    document.documentElement.style.setProperty('--art-c1', '#fa2d48');
    document.documentElement.style.setProperty('--art-c2', '#6c5ce7');
    return;
  }
  const img = new Image();
  img.crossOrigin = 'anonymous';
  img.onload = () => {
    try {
      const c = document.createElement('canvas');
      c.width = 24;
      c.height = 24;
      const ctx = c.getContext('2d');
      ctx.drawImage(img, 0, 0, 24, 24);
      const data = ctx.getImageData(0, 0, 24, 24).data;
      let r1 = 0, g1 = 0, b1 = 0, n1 = 0;
      let r2 = 0, g2 = 0, b2 = 0, n2 = 0;
      for (let i = 0; i < data.length; i += 4) {
        const r = data[i], g = data[i + 1], b = data[i + 2];
        const max = Math.max(r, g, b);
        const min = Math.min(r, g, b);
        const sat = max === 0 ? 0 : (max - min) / max;
        if (i < data.length / 2) {
          if (sat > 0.18 || n1 < 10) { r1 += r; g1 += g; b1 += b; n1++; }
        } else {
          if (sat > 0.18 || n2 < 10) { r2 += r; g2 += g; b2 += b; n2++; }
        }
      }
      const cr1 = n1 ? Math.round(r1 / n1) : 250;
      const cg1 = n1 ? Math.round(g1 / n1) : 45;
      const cb1 = n1 ? Math.round(b1 / n1) : 72;
      if (n1) document.documentElement.style.setProperty('--art-c1', `rgb(${cr1},${cg1},${cb1})`);
      if (n2) document.documentElement.style.setProperty('--art-c2', `rgb(${Math.round(r2 / n2)},${Math.round(g2 / n2)},${Math.round(b2 / n2)})`);
      if (applyMonet) applyMonetPalette(cr1, cg1, cb1, pureBlack);
    } catch {}
  };
  img.src = url;
}

export async function pipedFetch(path) {
  let lastErr;
  for (const base of PIPED_INSTANCES) {
    try {
      const res = await fetch(`${base}${path}`, { signal: AbortSignal.timeout(7000) });
      if (res.ok) return await res.json();
      lastErr = new Error(`HTTP ${res.status}`);
    } catch (e) {
      lastErr = e;
    }
  }
  throw lastErr || new Error('Music API unreachable');
}

export async function searchSongsPaged(query, type = 'song', opts = {}) {
  const q = String(query || '').trim();
  if (!q) return { items: [], continuation: '', source: '' };
  const rawType = String(type || 'song').toLowerCase();
  const normType = rawType === 'videos' ? 'video' : rawType;
  const gl = opts.gl || 'IN';
  const hl = opts.hl || 'en';
  const continuation = opts.continuation ? String(opts.continuation) : '';

  try {
    const contParam = continuation ? `&continuation=${encodeURIComponent(continuation)}` : '';
    const apiRes = await fetch(`/api/search?q=${encodeURIComponent(q)}&type=${normType}&gl=${encodeURIComponent(gl)}&hl=${encodeURIComponent(hl)}${contParam}`, {
      signal: AbortSignal.timeout(10000),
    });
    if (apiRes.ok) {
      const apiData = await apiRes.json();
      if (apiData?.ok && Array.isArray(apiData.items) && (apiData.items.length > 0 || continuation)) {
        return {
          items: apiData.items.map(normalizeTrack),
          continuation: apiData.continuation || '',
          source: apiData.source || 'ytmusic',
        };
      }
    }
  } catch {}

  if (continuation) {
    return { items: [], continuation: '', source: '' };
  }

  try {
    const data = await pipedFetch(`/search?q=${encodeURIComponent(q)}&filter=${normType === 'video' ? 'videos' : 'music_songs'}`);
    const items = Array.isArray(data?.items) ? data.items : [];
    const mapped = items
      .filter((it) => it && it.url && (it.type === 'stream' || !it.type))
      .map((it) => {
        const m = String(it.url).match(/[?&]v=([^&]+)/);
        const id = m ? m[1] : String(it.url).split('/').pop();
        return normalizeTrack({
          id,
          title: it.title || 'Unknown',
          artist: it.uploaderName || '',
          duration: it.duration || 0,
          thumbnail: it.thumbnail || '/icon.png',
        });
      })
      .filter((t) => t?.id);
    if (mapped.length > 0) return { items: mapped, continuation: '', source: 'piped' };
  } catch {}

  // Never fall back to 30-second iTunes previews — try Invidious full tracks instead
  const invInstances = ['https://inv.nadeko.net', 'https://invidious.nerdvpn.de', 'https://yt.artemislena.eu'];
  for (const base of invInstances) {
    try {
      const r = await fetch(`${base}/api/v1/search?q=${encodeURIComponent(q)}&type=video`, {
        signal: AbortSignal.timeout(5500),
      });
      if (!r.ok) continue;
      const arr = await r.json();
      if (Array.isArray(arr) && arr.length) {
        return {
          items: arr
            .filter((v) => v && v.videoId)
            .map((v) =>
              normalizeTrack({
                id: v.videoId,
                title: v.title || 'Unknown',
                artist: v.author || '',
                duration: v.lengthSeconds || 0,
                thumbnail: `https://i.ytimg.com/vi/${v.videoId}/hq720.jpg`,
              })
            ),
          continuation: '',
          source: 'invidious',
        };
      }
    } catch {}
  }

  throw new Error('Could not reach music search servers');
}

export async function searchSongs(query, type = 'song', opts = {}) {
  const res = await searchSongsPaged(query, type, opts);
  return res.items;
}

function saavnMatches(reqTitle, reqArtist, candidateTitle, candidateArtists) {
  const words = (s) => String(s || '').toLowerCase().replace(/\([^)]*\)|\[[^\]]*\]/g, ' ').replace(/[^a-z0-9\s]/g, ' ').split(/\s+/).filter((w) => w.length >= 2);
  const tReq = words(reqTitle);
  const tCand = new Set(words(candidateTitle));
  if (!tReq.length || !tCand.size) return false;
  const tHits = tReq.filter((w) => tCand.has(w)).length;
  const minRatio = tReq.length <= 2 ? 1 : 0.75;
  if (tHits / tReq.length < minRatio) return false;

  const aReq = words(reqArtist);
  if (aReq.length) {
    const aCand = new Set(words(candidateArtists));
    if (!aReq.some((w) => aCand.has(w))) return false;
  }
  return true;
}

export async function resolveSaavnStream(title, artist, quality = 'auto') {
  const cleanTitle = String(title || '').replace(/\s*[\(\[].*?[\)\]]\s*/g, ' ').trim();
  const q = `${cleanTitle || title || ''} ${artist || ''}`.trim();
  if (!q) return '';
  try {
    const r = await fetch(`https://saavn.sumit.co/api/search/songs?query=${encodeURIComponent(q)}&limit=5`, {
      signal: AbortSignal.timeout(4500),
    });
    if (!r.ok) return '';
    const d = await r.json();
    const results = Array.isArray(d?.data?.results) ? d.data.results : [];
    const hit = results.find((item) => {
      const artists = (item?.artists?.primary || []).map((a) => a.name).join(' ');
      return saavnMatches(title, artist, item?.name, artists);
    });
    if (!hit) return '';
    const dl = Array.isArray(hit.downloadUrl) ? hit.downloadUrl : [];
    if (!dl.length) return '';
    if (quality === 'low') return dl[1]?.url || dl[0]?.url || '';
    return dl[dl.length - 1]?.url || dl[0]?.url || '';
  } catch {
    return '';
  }
}

const STREAM_URL_STORAGE_KEY = 'opentune_web_stream_cache_v1';
const PLAYED_CACHE_IDS_KEY = 'opentune_web_played_cache_ids_v1';
const MAX_AUTO_CACHED_TRACKS = 60;

const streamUrlCache = (() => {
  const map = new Map();
  try {
    const raw = JSON.parse(localStorage.getItem(STREAM_URL_STORAGE_KEY) || '{}');
    const now = Date.now();
    for (const [k, v] of Object.entries(raw)) {
      if (v?.url && v.expireAt > now) map.set(k, v);
    }
  } catch {}
  return map;
})();
const inflightStreamMap = new Map();

function saveStreamUrlCache(key, url) {
  const entry = { url, expireAt: Date.now() + 25 * 60 * 1000 };
  streamUrlCache.set(key, entry);
  try {
    const obj = {};
    const now = Date.now();
    let count = 0;
    for (const [k, v] of streamUrlCache.entries()) {
      if (v?.expireAt > now && count++ < 120) obj[k] = v;
    }
    localStorage.setItem(STREAM_URL_STORAGE_KEY, JSON.stringify(obj));
  } catch {}
}

function raceFirstString(promises) {
  return new Promise((resolve) => {
    let pending = promises.length;
    if (!pending) return resolve('');
    let settled = false;
    for (const p of promises) {
      Promise.resolve(p)
        .then((val) => {
          if (!settled && typeof val === 'string' && val.startsWith('http')) {
            settled = true;
            resolve(val);
          }
        })
        .catch(() => {})
        .finally(() => {
          pending -= 1;
          if (!settled && pending === 0) resolve('');
        });
    }
  });
}

export async function getAudioStreamUrl(track, quality = 'auto') {
  if (!track?.id) throw new Error('No audio stream available');
  const cacheKey = `${track.id}:${quality}`;
  const cached = streamUrlCache.get(cacheKey);
  if (cached && cached.expireAt > Date.now()) {
    return cached.url;
  }
  if (inflightStreamMap.has(cacheKey)) {
    return await inflightStreamMap.get(cacheKey);
  }

  const task = (async () => {
    const fastUrl = await fetch(
      `/api/audio?id=${encodeURIComponent(track.id)}&title=${encodeURIComponent(track.title || '')}&artist=${encodeURIComponent(track.artist || '')}&quality=${encodeURIComponent(quality)}`,
      { signal: AbortSignal.timeout(4500) }
    )
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => (d?.ok && d.url ? d.url : ''))
      .catch(() => '');

    if (fastUrl) {
      saveStreamUrlCache(cacheKey, fastUrl);
      return fastUrl;
    }

    throw new Error('No audio stream available');
  })().finally(() => {
    inflightStreamMap.delete(cacheKey);
  });

  inflightStreamMap.set(cacheKey, task);
  return await task;
}

export function prefetchAudioStream(track, quality = 'auto') {
  if (!track?.id || String(track.id).startsWith('itunes_')) return;
  getAudioStreamUrl(track, quality).catch(() => {});
}

function normalizeBaseTitle(title) {
  return String(title || '')
    .toLowerCase()
    .replace(/\s*[\(\[][^\)\]]*[\)\]]\s*/g, ' ')
    .replace(/\b(feat\.?|ft\.?|official|video|audio|lyrics|slowed|reverb|lofi|remix|cover|unplugged|live)\b/g, ' ')
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export async function getTasteRadioTracks(seedTrack, opts = {}) {
  if (!seedTrack?.title) return [];
  const baseTitle = normalizeBaseTitle(seedTrack.title);
  const artist = String(seedTrack.artist || '').split(/[,&]/)[0].trim();

  const results = [];
  const seenIds = new Set([seedTrack.id]);
  const seenTitles = new Set(baseTitle ? [baseTitle] : []);

  const pushHit = (h) => {
    if (!h?.id || seenIds.has(h.id)) return;
    const normT = normalizeBaseTitle(h.title);
    if (baseTitle && normT && (normT === baseTitle || normT.includes(baseTitle) || baseTitle.includes(normT))) {
      return;
    }
    if (normT && seenTitles.has(normT)) return;
    seenIds.add(h.id);
    if (normT) seenTitles.add(normT);
    results.push(normalizeTrack(h));
  };

  // 1. Primary: genuine YouTube Music Up Next / Radio (RDAMVM) for accurate genre & vibe matching
  if (seedTrack.id && !String(seedTrack.id).startsWith('itunes_')) {
    try {
      const gl = encodeURIComponent(opts?.gl || 'IN');
      const hl = encodeURIComponent(opts?.hl || 'en');
      const r = await fetch(`/api/search?action=radio&videoId=${encodeURIComponent(seedTrack.id)}&gl=${gl}&hl=${hl}`, {
        signal: AbortSignal.timeout(7000),
      });
      if (r.ok) {
        const d = await r.json();
        const items = Array.isArray(d?.items) ? d.items : [];
        for (const h of items) {
          pushHit(h);
          if (results.length >= 25) return results;
        }
      }
    } catch {}
  }

  if (results.length >= 10) return results;

  // 2. Fallback: artist/genre query if YouTube Music Radio returned too few items
  const queries = [];
  if (artist && artist.toLowerCase() !== 'unknown' && artist.toLowerCase() !== 'youtube') {
    queries.push(`${artist} top songs`);
    queries.push(`${artist} hits mix`);
  } else {
    queries.push(`${seedTrack.title} similar songs mix`);
  }

  for (const q of queries) {
    try {
      const hits = await searchSongs(q, 'song', opts);
      for (const h of hits) {
        pushHit(h);
        if (results.length >= 25) return results;
      }
    } catch {}
  }
  return results;
}

export async function resolveVideoStreamClient(videoId) {
  if (!videoId || String(videoId).startsWith('itunes_')) return null;
  try {
    const r = await fetch(`/api/audio?id=${encodeURIComponent(videoId)}&video=1`, {
      signal: AbortSignal.timeout(7000),
    });
    if (r.ok) {
      const d = await r.json();
      if (d?.ok && d.videoUrl) return d;
    }
  } catch {}
  return null;
}

const autoCachingInflight = new Set();

export async function autoCachePlayedTrack(track, streamUrl = '') {
  if (!track?.id || String(track.id).startsWith('itunes_') || !('caches' in window)) return;
  const id = String(track.id);
  if (autoCachingInflight.has(id)) return;
  autoCachingInflight.add(id);

  try {
    const cache = await caches.open(OFFLINE_AUDIO_CACHE);
    const cacheKey = `/offline-audio/${encodeURIComponent(id)}`;
    const existing = await cache.match(cacheKey);
    if (existing) return;

    const candidates = [];
    if (streamUrl && /^https:\/\/[a-z0-9.-]+\.saavncdn\.com\//i.test(streamUrl)) {
      candidates.push(streamUrl);
    }

    let cachedBlob = null;
    let cachedMime = 'audio/mp4';
    for (const url of candidates) {
      try {
        const resp = await fetch(url, { signal: AbortSignal.timeout(20000) });
        if (!resp.ok) continue;
        const ct = resp.headers.get('content-type') || 'audio/mp4';
        if (ct.includes('text/html') || ct.includes('application/json')) continue;
        const blob = await resp.blob();
        if (blob && blob.size >= 32768) {
          cachedBlob = blob;
          cachedMime = ct;
          break;
        }
      } catch {}
    }

    if (!cachedBlob) {
      try {
        const b = await fetchChunkedProxy(track, 'low', null);
        if (b && b.size >= 32768) {
          cachedBlob = b;
          cachedMime = b.type || 'audio/mp4';
        }
      } catch {}
    }

    if (cachedBlob) {
      await cache.put(
        cacheKey,
        new Response(cachedBlob, {
          status: 200,
          headers: { 'Content-Type': cachedMime, 'Content-Length': String(cachedBlob.size) },
        })
      );

      try {
        const ids = JSON.parse(localStorage.getItem(PLAYED_CACHE_IDS_KEY) || '[]');
        const next = [id, ...(Array.isArray(ids) ? ids.filter((x) => x !== id) : [])];
        while (next.length > MAX_AUTO_CACHED_TRACKS) {
          const evictId = next.pop();
          if (evictId && !isTrackCached(evictId)) {
            await cache.delete(`/offline-audio/${encodeURIComponent(evictId)}`);
          }
        }
        localStorage.setItem(PLAYED_CACHE_IDS_KEY, JSON.stringify(next));
      } catch {}
      return;
    }
  } catch {
  } finally {
    autoCachingInflight.delete(id);
  }
}

export function parseLrc(raw) {
  if (!raw) return [];
  const out = [];
  for (const row of String(raw).split(/\r?\n/)) {
    const ms = [...row.matchAll(/\[(\d+):(\d{2}(?:\.\d+)?)\]/g)];
    if (!ms.length) continue;
    const text = row.replace(/\[\d+:\d{2}(?:\.\d+)?\]/g, '').trim();
    for (const m of ms) {
      const time = Number(m[1]) * 60 + Number(m[2]);
      if (Number.isFinite(time) && text) out.push({ time, text });
    }
  }
  return out.sort((a, b) => a.time - b.time);
}

export async function fetchLyricsData(title, artist, provider = 'auto', duration = 0, videoId = '') {
  if (!title) return { lines: [], plain: '', provider: '' };
  try {
    const r = await fetch(
      `/api/lyrics?title=${encodeURIComponent(title)}&artist=${encodeURIComponent(artist || '')}&duration=${Math.round(duration || 0)}&provider=${encodeURIComponent(provider)}&videoId=${encodeURIComponent(videoId || '')}`,
      { signal: AbortSignal.timeout(10000) }
    );
    if (r.ok) {
      const d = await r.json();
      if (d?.ok && (d.lines?.length || d.plainLyrics)) {
        return { lines: d.lines || [], plain: d.plainLyrics || '', provider: d.provider || 'Synced' };
      }
    }
  } catch {}

  const order = provider === 'auto' ? ['lrclib', 'lyricsovh'] : [provider];
  for (const p of order) {
    try {
      if (p === 'lrclib') {
        const r = await fetch(`https://lrclib.net/api/get?track_name=${encodeURIComponent(title)}&artist_name=${encodeURIComponent(artist || '')}`);
        if (r.ok) {
          const d = await r.json();
          const lines = parseLrc(d.syncedLyrics || '');
          const plain = String(d.plainLyrics || lines.map((x) => x.text).join('\n')).trim();
          if (lines.length || plain) return { lines, plain, provider: 'LRCLIB' };
        }
      }
      if (p === 'lyricsovh') {
        const r = await fetch(`https://api.lyrics.ovh/v1/${encodeURIComponent(artist || '')}/${encodeURIComponent(title)}`);
        if (r.ok) {
          const d = await r.json();
          if (d.lyrics) return { lines: [], plain: String(d.lyrics).trim(), provider: 'Lyrics.ovh' };
        }
      }
    } catch {}
  }
  return { lines: [], plain: '', provider: '' };
}

export async function searchAllLyricsProviders(title, artist, duration = 0, videoId = '') {
  if (!title) return [];
  try {
    const r = await fetch(
      `/api/lyrics?all=1&title=${encodeURIComponent(title)}&artist=${encodeURIComponent(artist || '')}&duration=${Math.round(duration || 0)}&videoId=${encodeURIComponent(videoId || '')}`,
      { signal: AbortSignal.timeout(10000) }
    );
    if (r.ok) {
      const d = await r.json();
      if (Array.isArray(d?.results) && d.results.length > 0) {
        return d.results;
      }
    }
  } catch {}

  const fallback = [];
  try {
    const q = `${title} ${artist || ''}`.trim();
    const r = await fetch(`https://lrclib.net/api/search?q=${encodeURIComponent(q)}`, {
      signal: AbortSignal.timeout(6000),
    });
    if (r.ok) {
      const arr = await r.json();
      if (Array.isArray(arr)) {
        for (const item of arr.slice(0, 6)) {
          const lines = parseLrc(item.syncedLyrics || '');
          const plain = String(item.plainLyrics || lines.map((x) => x.text).join('\n')).trim();
          if (lines.length || plain) {
            fallback.push({
              provider: 'LRCLIB',
              title: item.trackName || title,
              artist: item.artistName || artist || '',
              syncedLyrics: item.syncedLyrics || '',
              plainLyrics: plain,
              lines,
              isSynced: lines.length > 0,
              preview: plain.split(/\r?\n/).filter(Boolean).slice(0, 2).join(' / '),
            });
          }
        }
      }
    }
  } catch {}
  return fallback;
}

export const OFFLINE_AUDIO_CACHE = 'opentune-offline-audio-v1';
export const OFFLINE_META_KEY = 'opentune_web_offline_tracks';

export function getOfflineTracks() {
  try {
    const list = JSON.parse(localStorage.getItem(OFFLINE_META_KEY) || '[]');
    return Array.isArray(list) ? list : [];
  } catch {
    return [];
  }
}

export function isTrackCached(id) {
  if (!id) return false;
  return getOfflineTracks().some((t) => t.id === id);
}

export async function getOfflineAudioUrl(id) {
  if (!id || typeof caches === 'undefined') return '';
  try {
    const cache = await caches.open(OFFLINE_AUDIO_CACHE);
    const match = await cache.match(`/offline-audio/${encodeURIComponent(id)}`);
    if (!match) return '';
    const blob = await match.blob();
    if (!blob || blob.size < 1024) return '';
    return URL.createObjectURL(blob);
  } catch {
    return '';
  }
}

export async function removeOfflineTrack(id) {
  if (!id) return;
  try {
    if (typeof caches !== 'undefined') {
      const cache = await caches.open(OFFLINE_AUDIO_CACHE);
      await cache.delete(`/offline-audio/${encodeURIComponent(id)}`);
    }
  } catch {}
  const next = getOfflineTracks().filter((t) => t.id !== id);
  localStorage.setItem(OFFLINE_META_KEY, JSON.stringify(next));
  window.dispatchEvent(new Event('opentune:offline-updated'));
}

async function fetchBlobWithProgress(url, onProgress, timeoutMs = 25000) {
  const res = await fetch(url, { signal: AbortSignal.timeout(timeoutMs) });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const total = Number(res.headers.get('content-length') || 0);
  if (!res.body || !res.body.getReader) {
    onProgress?.(50);
    const b = await res.blob();
    onProgress?.(100);
    return b;
  }
  const reader = res.body.getReader();
  const chunks = [];
  let received = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    received += value.byteLength;
    if (total > 0) {
      onProgress?.(Math.min(99, Math.round((received / total) * 100)));
    } else {
      onProgress?.(Math.min(95, Math.round(15 + (received / (1024 * 1024)) * 20)));
    }
  }
  const mime = res.headers.get('content-type') || 'audio/mp4';
  onProgress?.(100);
  return new Blob(chunks, { type: mime });
}

async function fetchChunkedProxy(track, quality, onProgress) {
  const metaRes = await fetch(
    `/api/audio?id=${encodeURIComponent(track.id)}&title=${encodeURIComponent(track.title || '')}&artist=${encodeURIComponent(track.artist || '')}&quality=${quality}`,
    { signal: AbortSignal.timeout(15000) }
  );
  if (!metaRes.ok) throw new Error(`Meta HTTP ${metaRes.status}`);
  const meta = await metaRes.json();
  if (!meta?.ok || !meta.url) throw new Error('No stream');

  // First try direct browser fetch (works for Saavn / CORS-open CDNs of any size)
  try {
    const direct = await fetchBlobWithProgress(meta.url, onProgress, 18000);
    if (direct && direct.size > 4096) return direct;
  } catch {}

  const total = Number(meta.contentLength || 0);
  const uParam = /^https:\/\/[a-z0-9.-]+\.(googlevideo\.com|saavncdn\.com)\//i.test(meta.url)
    ? `&u=${encodeURIComponent(meta.url)}`
    : '';
  const baseProxy = `/api/audio?id=${encodeURIComponent(track.id)}&title=${encodeURIComponent(track.title || '')}&artist=${encodeURIComponent(track.artist || '')}&quality=${quality}&proxy=1${uParam}`;

  if (total > 0 && total <= 3400000) {
    const single = await fetchBlobWithProgress(baseProxy, onProgress, 20000);
    if (single && single.size > 4096) return single;
  }

  // Download in 512KB byte-range chunks (googlevideo ANDROID_VR rejects >1MB ranges with 403)
  const chunkSize = 524288;
  const parts = [];
  let offset = 0;
  let knownTotal = total;
  let mime = meta.mimeType || 'audio/mp4';

  while (true) {
    const end = knownTotal > 0 ? Math.min(knownTotal - 1, offset + chunkSize - 1) : offset + chunkSize - 1;
    const r = await fetch(`${baseProxy}&range=${encodeURIComponent(`bytes=${offset}-${end}`)}`, {
      signal: AbortSignal.timeout(15000),
    });
    if (!r.ok && r.status !== 206) throw new Error(`Chunk HTTP ${r.status}`);
    mime = r.headers.get('content-type') || mime;
    const cr = r.headers.get('content-range') || '';
    const m = cr.match(/\/(\d+)$/);
    if (m) knownTotal = Number(m[1]);
    const buf = await r.arrayBuffer();
    if (!buf.byteLength) break;
    parts.push(buf);
    offset += buf.byteLength;
    if (knownTotal > 0) {
      onProgress?.(Math.min(99, Math.round((offset / knownTotal) * 100)));
      if (offset >= knownTotal) break;
    } else if (buf.byteLength < chunkSize) {
      break;
    }
  }
  onProgress?.(100);
  return new Blob(parts, { type: mime });
}

export async function downloadTrack(track, onToast, onProgress) {
  if (!track?.id) return false;
  if (isTrackCached(track.id)) {
    const cachedUrl = await getOfflineAudioUrl(track.id);
    if (cachedUrl) {
      URL.revokeObjectURL(cachedUrl);
      onProgress?.(100);
      onToast?.(`Already cached offline: ${track.title}`);
      return true;
    }
  }
  onProgress?.(5);
  onToast?.(`Downloading ${track.title}...`);
  try {
    let blob = null;

    // 1. Try resolved direct CDN URL (e.g. aac.saavncdn.com via /api/audio is CORS-open and fast)
    try {
      const directUrl = await getAudioStreamUrl(track, 'auto');
      if (directUrl && !directUrl.includes('googlevideo.com')) {
        const b = await fetchBlobWithProgress(directUrl, onProgress, 25000);
        if (b && b.size > 4096) blob = b;
      }
    } catch {}

    // 2. Chunked YouTube/proxy download (512KB chunks)
    for (let attempt = 0; attempt < 2 && !blob; attempt++) {
      try {
        const b = await fetchChunkedProxy(track, 'auto', onProgress);
        if (b && b.size > 4096) blob = b;
      } catch {}
    }

    if (!blob) {
      try {
        const b = await fetchChunkedProxy(track, 'low', onProgress);
        if (b && b.size > 4096) blob = b;
      } catch {}
    }

    // 3. Final fallback: simplified title-only JioSaavn fetch (for heavily tagged YouTube titles)
    if (!blob && track.title) {
      try {
        const simpleTitle = String(track.title)
          .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
          .replace(/\|.*$/g, ' ')
          .replace(/\s+/g, ' ')
          .trim()
          .split(/\s+/)
          .slice(0, 3)
          .join(' ');
        if (simpleTitle) {
          const r = await fetch(`/api/audio?title=${encodeURIComponent(simpleTitle)}&quality=auto`, {
            signal: AbortSignal.timeout(8000),
          });
          const d = r.ok ? await r.json() : null;
          if (d?.ok && d.url) {
            const b = await fetchBlobWithProgress(d.url, onProgress, 25000);
            if (b && b.size > 4096) blob = b;
          }
        }
      } catch {}
    }

    if (!blob) throw new Error('Could not download audio');

    if (typeof caches !== 'undefined') {
      const cache = await caches.open(OFFLINE_AUDIO_CACHE);
      await cache.put(
        `/offline-audio/${encodeURIComponent(track.id)}`,
        new Response(blob, {
          headers: {
            'Content-Type': blob.type || 'audio/mp4',
            'Content-Length': String(blob.size),
          },
        })
      );
    }

    const cleanTrack = normalizeTrack({
      ...track,
      cachedAt: Date.now(),
      cachedBytes: blob.size,
    });
    const prev = getOfflineTracks().filter((t) => t.id !== track.id);
    localStorage.setItem(OFFLINE_META_KEY, JSON.stringify([cleanTrack, ...prev]));
    window.dispatchEvent(new Event('opentune:offline-updated'));
    onProgress?.(100);
    onToast?.(`Downloaded offline: ${track.title}`);
    return true;
  } catch {
    onToast?.(`Could not cache ${track.title}`);
    return false;
  }
}

let ytReadyPromise = null;
export function loadYtIframeApi() {
  if (window.YT && window.YT.Player) return Promise.resolve();
  if (ytReadyPromise) return ytReadyPromise;
  ytReadyPromise = new Promise((resolve) => {
    const prev = window.onYouTubeIframeAPIReady;
    window.onYouTubeIframeAPIReady = () => {
      if (typeof prev === 'function') prev();
      resolve();
    };
    const tag = document.createElement('script');
    tag.src = 'https://www.youtube.com/iframe_api';
    tag.async = true;
    document.head.appendChild(tag);
    setTimeout(resolve, 6000);
  });
  return ytReadyPromise;
}
