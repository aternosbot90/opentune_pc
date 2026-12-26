const { Innertube, UniversalCache } = require('youtubei.js');
const fs = require('fs');
const path = require('path');
const http = require('http');
const https = require('https');

// Node's built-in undici fetch enforces a 16KB header limit that YouTube responses can exceed (UND_ERR_HEADERS_OVERFLOW).
// Use Node's http/https with maxHeaderSize: 131072 so Innertube creation, OAuth device auth, and browse calls never fail.
function innertubeFetch(input, init = {}, redirectCount = 0) {
  return new Promise((resolve, reject) => {
    const urlStr = typeof input === 'string' ? input : (input instanceof URL ? input.href : input?.url);
    if (!urlStr) return reject(new TypeError('Invalid URL in innertubeFetch'));
    const url = new URL(urlStr);
    const lib = url.protocol === 'https:' ? https : http;

    const headers = {};
    if (input && typeof input === 'object' && input.headers && typeof input.headers.forEach === 'function') {
      input.headers.forEach((v, k) => { headers[k] = v; });
    }
    if (init.headers) {
      if (typeof init.headers.forEach === 'function') {
        init.headers.forEach((v, k) => { headers[k] = v; });
      } else if (Array.isArray(init.headers)) {
        for (const [k, v] of init.headers) headers[k] = v;
      } else {
        Object.assign(headers, init.headers);
      }
    }

    const method = (init.method || (input && typeof input === 'object' && input.method) || 'GET').toUpperCase();
    const signal = init.signal || (input && typeof input === 'object' ? input.signal : undefined);

    const req = lib.request(url, {
      method,
      headers,
      family: 4,
      maxHeaderSize: 131072
    }, (res) => {
      const status = res.statusCode || 200;
      if ([301, 302, 303, 307, 308].includes(status) && res.headers.location && redirectCount < 5) {
        res.resume();
        const nextUrl = new URL(res.headers.location, url).href;
        const nextInit = status === 303
          ? { ...init, method: 'GET', body: undefined }
          : init;
        innertubeFetch(nextUrl, nextInit, redirectCount + 1).then(resolve, reject);
        return;
      }

      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        const buf = Buffer.concat(chunks);
        const resHeaders = new Headers();
        for (const [k, v] of Object.entries(res.headers)) {
          if (Array.isArray(v)) {
            for (const item of v) resHeaders.append(k, item);
          } else if (v !== undefined) {
            resHeaders.set(k, String(v));
          }
        }
        const noBodyStatus = status === 204 || status === 304;
        resolve(new Response(noBodyStatus ? null : buf, {
          status,
          statusText: res.statusMessage || '',
          headers: resHeaders
        }));
      });
    });

    if (signal) {
      if (signal.aborted) {
        req.destroy(signal.reason || new Error('Aborted'));
        return;
      }
      const onAbort = () => req.destroy(signal.reason || new Error('Aborted'));
      signal.addEventListener('abort', onAbort, { once: true });
      req.on('close', () => signal.removeEventListener('abort', onAbort));
    }

    req.on('error', reject);

    const sendBody = async () => {
      let body = init.body;
      if (body === undefined && input && typeof input === 'object' && typeof input.arrayBuffer === 'function' && method !== 'GET' && method !== 'HEAD') {
        try {
          body = Buffer.from(await input.clone().arrayBuffer());
        } catch (_) {}
      }
      if (body !== undefined && body !== null) {
        if (typeof body === 'string' || Buffer.isBuffer(body)) {
          req.write(body);
        } else if (body instanceof Uint8Array || ArrayBuffer.isView(body)) {
          req.write(Buffer.from(body.buffer, body.byteOffset, body.byteLength));
        } else if (body instanceof ArrayBuffer) {
          req.write(Buffer.from(body));
        } else {
          req.write(String(body));
        }
      }
      req.end();
    };
    sendBody().catch((err) => {
      req.destroy(err);
      reject(err);
    });
  });
}

let ytInstance = null;
let guestInstance = null;
let ytInitPromise = null;
let guestInitPromise = null;
let libraryInflightPromise = null;
let libraryCache = { data: null, fetchedAt: 0 };
let accountProfileInflight = null;
let currentCookie = '';

function clearLibraryCache() {
  libraryCache = { data: null, fetchedAt: 0 };
}

function getSessionFilePath() {
  let userDataDir = path.join(__dirname, '.session');
  try {
    const electron = require('electron');
    if (electron && electron.app && typeof electron.app.getPath === 'function') {
      userDataDir = electron.app.getPath('userData');
    }
  } catch (_) {}

  if (!fs.existsSync(userDataDir)) {
    try { fs.mkdirSync(userDataDir, { recursive: true }); } catch (_) {}
  }
  return path.join(userDataDir, 'youtube_session.json');
}

function loadSavedSession() {
  try {
    const file = getSessionFilePath();
    if (fs.existsSync(file)) {
      const data = JSON.parse(fs.readFileSync(file, 'utf8'));
      return {
        cookie: data.cookie || '',
        credentials: data.credentials || null,
        profile: data.profile || null
      };
    }
  } catch (e) {
    console.error('Error loading session file:', e.message);
  }
  return { cookie: '', credentials: null, profile: null };
}

function saveSession({ cookie = '', credentials = null, profile = null } = {}) {
  try {
    const file = getSessionFilePath();
    const existing = loadSavedSession();
    const data = {
      cookie: cookie || existing.cookie || '',
      credentials: credentials || existing.credentials || null,
      profile: profile || existing.profile || null,
      updatedAt: Date.now()
    };
    fs.writeFileSync(file, JSON.stringify(data, null, 2));
  } catch (e) {
    console.error('Error saving session file:', e.message);
  }
}

function clearSavedSession() {
  clearLibraryCache();
  try {
    const file = getSessionFilePath();
    if (fs.existsSync(file)) {
      fs.unlinkSync(file);
    }
  } catch (e) {
    console.error('Error clearing session:', e.message);
  }
}

async function getGuestInnertube() {
  if (guestInstance) return guestInstance;
  if (!guestInitPromise) {
    guestInitPromise = Innertube.create({
      cache: new UniversalCache(false),
      fetch: innertubeFetch
    }).then((inst) => {
      guestInstance = inst;
      return inst;
    }).finally(() => {
      guestInitPromise = null;
    });
  }
  return await guestInitPromise;
}

async function getInnertube(cookie = null) {
  if (cookie !== null) {
    currentCookie = cookie;
    saveSession({ cookie: currentCookie, credentials: null });
    clearLibraryCache();
    ytInstance = null;
    ytInitPromise = Innertube.create({
      cookie: currentCookie,
      cache: new UniversalCache(false),
      fetch: innertubeFetch
    }).then((inst) => {
      ytInstance = inst;
      return inst;
    }).finally(() => {
      ytInitPromise = null;
    });
    return await ytInitPromise;
  }

  if (ytInstance) return ytInstance;

  if (!ytInitPromise) {
    ytInitPromise = (async () => {
      const saved = loadSavedSession();

      if (saved.cookie) {
        currentCookie = saved.cookie;
        try {
          ytInstance = await Innertube.create({
            cookie: currentCookie,
            cache: new UniversalCache(false),
            fetch: innertubeFetch
          });
          return ytInstance;
        } catch (err) {
          console.warn('Could not restore saved cookie session:', err.message);
        }
      }

      if (saved.credentials) {
        try {
          ytInstance = await Innertube.create({
            cache: new UniversalCache(false),
            fetch: innertubeFetch
          });
          ytInstance.session.on('update-credentials', ({ credentials }) => {
            if (credentials) saveSession({ credentials });
          });
          try {
            await ytInstance.session.signIn(saved.credentials);
          } catch (_) {
            await ytInstance.session.oauth.init(saved.credentials);
          }
          return ytInstance;
        } catch (err) {
          console.warn('Could not restore saved oauth session:', err.message);
        }
      }

      // Default guest instance
      ytInstance = await getGuestInnertube();
      return ytInstance;
    })().finally(() => {
      ytInitPromise = null;
    });
  }

  return await ytInitPromise;
}

// Resilient wrapper: if an action fails due to 400/auth error or requests guest fallback, fall back to guest client
async function executeMusicAction(fn) {
  try {
    const yt = await getInnertube();
    const isGuest = !yt.session?.logged_in;
    return await fn(yt, isGuest);
  } catch (err) {
    const infoStr = err && err.info
      ? (typeof err.info === 'string' ? err.info : (err.info.message || err.info.status || ''))
      : '';
    const msgStr = typeof err?.message === 'string' ? err.message : '';
    const shouldFallback = Boolean(err && (
      err.isFallbackToGuest ||
      err.status === 400 ||
      err.status === 401 ||
      err.status === 403 ||
      /400|401|403|INVALID_ARGUMENT|UNAUTHENTICATED|FAILED_PRECONDITION|PERMISSION_DENIED/.test(msgStr) ||
      /INVALID_ARGUMENT|UNAUTHENTICATED|FAILED_PRECONDITION|PERMISSION_DENIED/.test(String(infoStr))
    ));
    if (shouldFallback) {
      console.warn('Authenticated music request failed or returned empty. Falling back to guest client...');
      const guest = await getGuestInnertube();
      return await fn(guest, true);
    }
    throw err;
  }
}

// Google RFC 8628 Device Authorization Flow (for account pairing)
let activeAuthAbort = null;

async function startDeviceAuth(onPending) {
  if (activeAuthAbort) {
    activeAuthAbort();
    activeAuthAbort = null;
  }

  const yt = await Innertube.create({
    cache: new UniversalCache(false),
    retrieve_player: false,
    fetch: innertubeFetch
  });

  return new Promise((resolve, reject) => {
    let isSettled = false;

    const cleanup = () => {
      yt.session.removeAllListeners('auth-pending');
      yt.session.removeAllListeners('auth');
      yt.session.removeAllListeners('auth-error');
      activeAuthAbort = null;
    };

    activeAuthAbort = () => {
      if (!isSettled) {
        isSettled = true;
        cleanup();
        reject(new Error('Google sign-in was cancelled by user.'));
      }
    };

    yt.session.on('auth-pending', (data) => {
      if (!isSettled && typeof onPending === 'function') {
        onPending(data);
      }
    });

    yt.session.once('auth', async ({ credentials }) => {
      if (isSettled) return;
      isSettled = true;
      cleanup();
      ytInstance = yt;
      ytInstance.session.on('update-credentials', ({ credentials: nextCreds }) => {
        if (nextCreds) saveSession({ credentials: nextCreds });
      });

      currentCookie = '';
      let profile = {
        isLoggedIn: true,
        name: 'Connected Google User',
        email: '',
        avatar: 'assets/icon.png'
      };

      try {
        const info = await yt.account.getInfo();
        if (info && (info.name || info.email)) {
          profile.name = info.name || profile.name;
          profile.email = info.email || '';
          if (info.thumbnails?.[0]?.url) profile.avatar = info.thumbnails[0].url;
        }
      } catch (_) {}

      saveSession({ credentials, profile });
      resolve({ success: true, profile });
    });

    yt.session.once('auth-error', (err) => {
      if (isSettled) return;
      isSettled = true;
      cleanup();
      reject(err);
    });

    yt.session.signIn().catch((err) => {
      if (isSettled) return;
      isSettled = true;
      cleanup();
      reject(err);
    });
  });
}

function cancelDeviceAuth() {
  if (activeAuthAbort) {
    activeAuthAbort();
    activeAuthAbort = null;
  }
}

async function signOut() {
  clearSavedSession();
  if (ytInstance?.session?.logged_in) {
    try {
      await ytInstance.session.oauth?.revokeCredentials?.();
    } catch (_) {}
  }
  currentCookie = '';
  ytInstance = await getGuestInnertube();
  return { success: true };
}

// High-Resolution Cover Art Helper
function upgradeThumbnail(url, size = 544) {
  if (!url || typeof url !== 'string') return 'assets/icon.png';
  let clean = url.trim();
  if (clean.startsWith('//')) clean = 'https:' + clean;

  // Google CDN (YouTube Music album artwork & artist avatars)
  if (clean.includes('googleusercontent.com') || clean.includes('ggpht.com')) {
    clean = clean
      .replace(/=w\d+-h\d+[^?#]*/, `=w${size}-h${size}-c-l90-rj`)
      .replace(/=s\d+[^?#]*/, `=s${size}-c`);
    if (!clean.includes(`=w${size}`) && !clean.includes(`=s${size}`)) {
      if (clean.includes('=')) {
        clean = clean.split('=')[0] + `=w${size}-h${size}-c-l90-rj`;
      } else {
        clean += `=w${size}-h${size}-c-l90-rj`;
      }
    }
    return clean;
  }

  // YouTube video thumbnails
  if (clean.includes('i.ytimg.com')) {
    if (size >= 500) {
      clean = clean.replace(/\/(default|mqdefault|hqdefault|sddefault)\.jpg/, '/maxresdefault.jpg');
    } else {
      clean = clean.replace(/\/(default|mqdefault)\.jpg/, '/hqdefault.jpg');
    }
    return clean;
  }

  return clean;
}

// Format helpers
function cleanArtistName(raw) {
  if (!raw || typeof raw !== 'string') return '';
  let cleaned = raw
    .replace(/\s*[-–—:]\s*topic\b/gi, '')
    .replace(/\s*\(topic\)\s*/gi, '')
    .replace(/\bTopic\b/gi, '')
    .replace(/\s*[-–—]\s*$/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
  return cleaned || raw.trim();
}

function extractBrowseIdByType(runs, pageTypeMatch, prefixMatch) {
  if (!Array.isArray(runs)) return '';
  for (const run of runs) {
    const browseId = run?.endpoint?.payload?.browseId || '';
    const pageType = run?.endpoint?.payload?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
    if (browseId && ((pageTypeMatch && pageType.includes(pageTypeMatch)) || (prefixMatch && browseId.startsWith(prefixMatch)))) {
      return browseId;
    }
  }
  return '';
}

function extractThumbnailUrl(item, fallbackId = '') {
  let thumbnail = '';
  if (Array.isArray(item?.thumbnails) && item.thumbnails.length > 0) {
    thumbnail = item.thumbnails[item.thumbnails.length - 1].url;
  } else if (Array.isArray(item?.thumbnail) && item.thumbnail.length > 0) {
    thumbnail = item.thumbnail[item.thumbnail.length - 1].url;
  } else if (Array.isArray(item?.thumbnail?.contents) && item.thumbnail.contents.length > 0) {
    thumbnail = item.thumbnail.contents[item.thumbnail.contents.length - 1].url;
  } else if (Array.isArray(item?.content_image?.image?.sources) && item.content_image.image.sources.length > 0) {
    thumbnail = item.content_image.image.sources[item.content_image.image.sources.length - 1].url;
  } else if (fallbackId) {
    thumbnail = `https://i.ytimg.com/vi/${fallbackId}/hqdefault.jpg`;
  }
  return upgradeThumbnail(thumbnail, 544);
}

function formatSongItem(item, defaultAlbum = '') {
  if (!item) return null;
  const id = item.id
    || item.videoId
    || item.video_id
    || item.content_id
    || item.endpoint?.payload?.videoId
    || item.overlay?.content?.endpoint?.payload?.videoId
    || item.flex_columns?.[0]?.title?.runs?.[0]?.endpoint?.payload?.videoId
    || item.menu?.items?.find?.(m => m?.endpoint?.payload?.videoId)?.endpoint?.payload?.videoId;
  if (!id) return null;

  let title = item.title?.text || (typeof item.title === 'string' ? item.title : '') || item.metadata?.title?.text || 'Unknown Title';
  if (typeof title !== 'string') title = String(title);

  let artists = [];
  const artistLinks = [];
  const pushArtist = (name, channelId = '') => {
    let cleanName = typeof name === 'string' ? name.trim() : '';
    cleanName = cleanArtistName(cleanName);
    if (!cleanName || cleanName === '•' || cleanName === ',' || cleanName === '&') return;
    if (!artists.includes(cleanName)) artists.push(cleanName);
    if (!artistLinks.some(a => a.name === cleanName)) {
      artistLinks.push({ name: cleanName, id: channelId || '' });
    }
  };

  if (Array.isArray(item.artists) && item.artists.length > 0) {
    for (const a of item.artists) {
      pushArtist(a.name || a.text || '', a.channel_id || a.id || a.endpoint?.payload?.browseId || '');
    }
  } else if (Array.isArray(item.authors) && item.authors.length > 0) {
    for (const a of item.authors) {
      pushArtist(a.name || a.text || '', a.channel_id || a.id || a.endpoint?.payload?.browseId || '');
    }
  } else if (item.author) {
    pushArtist(
      item.author.name || item.author.text || (typeof item.author === 'string' ? item.author : ''),
      item.author.channel_id || item.author.id || item.author.endpoint?.payload?.browseId || ''
    );
  } else if (item.artists_description) {
    pushArtist(item.artists_description, '');
  }

  let album = item.album?.name || item.album?.text || (typeof item.album === 'string' ? item.album : '') || defaultAlbum || '';
  if (typeof album !== 'string') album = String(album?.text || album?.name || '');
  let albumId = item.album?.id || item.album?.browseId || item.album?.endpoint?.payload?.browseId || '';
  let year = item.year?.text || (typeof item.year === 'string' ? item.year : '') || '';

  if (Array.isArray(item.flex_columns)) {
    for (let c = 1; c < item.flex_columns.length; c++) {
      const colTitle = item.flex_columns[c]?.title;
      const runs = colTitle?.runs || [];
      if (artistLinks.length === 0 && runs.length > 0) {
        for (const r of runs) {
          const rBrowse = r?.endpoint?.payload?.browseId || '';
          const rPageType = r?.endpoint?.payload?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
          if (rBrowse && (rPageType.includes('ARTIST') || rBrowse.startsWith('UC'))) {
            pushArtist(r.text || '', rBrowse);
          }
        }
      }
      if (!albumId && runs.length > 0) {
        const albRun = runs.find(r => {
          const b = r?.endpoint?.payload?.browseId || '';
          const pt = r?.endpoint?.payload?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
          return b && (pt.includes('ALBUM') || b.startsWith('MPRE'));
        });
        if (albRun) {
          albumId = albRun.endpoint.payload.browseId;
          if (!album && albRun.text) album = albRun.text.trim();
        }
      }
      if (artists.length === 0 && colTitle?.text) {
        const subtitleParts = colTitle.text.split('•').map(s => s.trim()).filter(Boolean);
        if (subtitleParts.length > 0) pushArtist(subtitleParts[0], extractBrowseIdByType(runs, 'ARTIST', 'UC'));
      }
      if (!year && colTitle?.text) {
        const yMatch = colTitle.text.match(/\b(19\d{2}|20\d{2})\b/);
        if (yMatch) year = yMatch[1];
      }
    }
  }

  // Fallback menu browse endpoints for artist/album if still missing
  if (Array.isArray(item.menu?.items)) {
    for (const mi of item.menu.items) {
      const bId = mi?.endpoint?.payload?.browseId || '';
      if (!bId) continue;
      const pt = mi?.endpoint?.payload?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
      if ((pt.includes('ALBUM') || bId.startsWith('MPRE')) && !albumId) {
        albumId = bId;
      } else if ((pt.includes('ARTIST') || bId.startsWith('UC')) && artistLinks.length > 0 && !artistLinks[0].id) {
        artistLinks[0].id = bId;
      }
    }
  }

  if (artists.length === 0 && Array.isArray(item.metadata?.metadata?.metadata_rows)) {
    const metaArtist = item.metadata.metadata.metadata_rows[0]?.metadata_parts?.[0]?.text;
    if (metaArtist) pushArtist(metaArtist, '');
  }

  const artist = cleanArtistName(artists.filter(Boolean).join(', ')) || 'Unknown Artist';
  const primaryArtistId = artistLinks.find(a => a.id)?.id || '';
  let duration = item.duration?.text || (typeof item.duration === 'string' ? item.duration : '') || '';
  if (typeof item.duration === 'object' && item.duration?.text) duration = item.duration.text;
  if (!duration && Array.isArray(item.flex_columns)) {
    for (const fc of item.flex_columns) {
      const txt = fc?.title?.text || '';
      const dMatch = txt.match(/\b(\d{1,2}:\d{2}(?::\d{2})?)\b/);
      if (dMatch) {
        duration = dMatch[1];
        break;
      }
    }
  }

  const thumbnail = extractThumbnailUrl(item, id);

  let views = item.views?.text || (typeof item.views === 'string' ? item.views : '') || item.view_count || item.short_view_count_text?.text || '';
  if (!views && Array.isArray(item.flex_columns)) {
    for (const fc of item.flex_columns) {
      const runs = fc?.title?.runs || [];
      for (const r of runs) {
        const txt = r?.text || '';
        if (/(?:views?|plays?)\b/i.test(txt)) {
          views = txt.trim();
          break;
        }
      }
      if (views) break;
      const colTxt = fc?.title?.text || '';
      if (/(?:views?|plays?)\b/i.test(colTxt)) {
        views = colTxt.trim();
        break;
      }
    }
  }
  if (!views && Array.isArray(item.subtitle?.runs)) {
    for (const r of item.subtitle.runs) {
      const txt = r?.text || '';
      if (/(?:views?|plays?)\b/i.test(txt)) {
        views = txt.trim();
        break;
      }
    }
  }

  let likes = item.likes?.text || (typeof item.likes === 'string' ? item.likes : '') || item.like_count || '';
  if (!likes && Array.isArray(item.subtitle?.runs)) {
    for (const r of item.subtitle.runs) {
      const txt = r?.text || '';
      if (/likes?\b/i.test(txt)) {
        likes = txt.trim();
        break;
      }
    }
  }

  const setVideoId = item.set_video_id || item.setVideoId || item.playlist_item_data?.playlistSetVideoId || item.playlistItemData?.playlistSetVideoId || '';

  return {
    id,
    setVideoId: setVideoId || undefined,
    title,
    artist,
    artists,
    artistId: primaryArtistId || undefined,
    artistLinks: artistLinks.length > 0 ? artistLinks : undefined,
    album,
    albumId: albumId || undefined,
    year: year || undefined,
    duration,
    views: views || undefined,
    plays: views || undefined,
    likes: likes || undefined,
    thumbnail
  };
}

function formatAlbumItem(item) {
  if (!item) return null;
  const id = item.id || item.browseId || item.browse_id || item.endpoint?.payload?.browseId || item.on_tap?.payload?.browseId;
  if (!id) return null;

  let title = item.title?.text || (typeof item.title === 'string' ? item.title : '') || 'Untitled Album';
  if (typeof title !== 'string') title = String(title);

  let artist = '';
  let artistId = '';
  let year = '';
  let releaseType = '';

  if (Array.isArray(item.artists) && item.artists.length > 0) {
    artist = item.artists.map(a => cleanArtistName(a.name || a.text || '')).filter(Boolean).join(', ');
    artistId = item.artists.find(a => a.channel_id || a.id)?.channel_id || item.artists.find(a => a.id)?.id || '';
  } else if (item.author?.name) {
    artist = cleanArtistName(item.author.name);
    artistId = item.author.channel_id || item.author.id || '';
  } else if (item.flex_columns && item.flex_columns[1]?.title?.text) {
    const runs = item.flex_columns[1]?.title?.runs || [];
    artistId = extractBrowseIdByType(runs, 'ARTIST', 'UC');
    const parts = item.flex_columns[1].title.text.split('•').map(p => p.trim()).filter(Boolean);
    for (const part of parts) {
      if (/^(Album|Single|EP)$/i.test(part)) releaseType = part;
      else if (/^(19\d{2}|20\d{2})$/.test(part)) year = part;
      else if (!artist) artist = cleanArtistName(part);
    }
  } else if (item.subtitle?.text) {
    const runs = item.subtitle?.runs || [];
    artistId = extractBrowseIdByType(runs, 'ARTIST', 'UC');
    const parts = item.subtitle.text.split('•').map(p => p.trim()).filter(Boolean);
    for (const part of parts) {
      if (/^(Album|Single|EP)$/i.test(part)) releaseType = part;
      else if (/^(19\d{2}|20\d{2})$/.test(part)) year = part;
      else if (!artist) artist = cleanArtistName(part);
    }
  }

  if (!year && item.year?.text) year = item.year.text;
  const thumbnail = extractThumbnailUrl(item) || 'assets/icon.png';

  const setVideoId = item.set_video_id || item.setVideoId || item.playlist_item_data?.playlistSetVideoId || item.playlistItemData?.playlistSetVideoId || '';

  return {
    id,
    setVideoId: setVideoId || undefined,
    title,
    artist: artist || releaseType || 'Album',
    artistId: artistId || undefined,
    year: year || '',
    releaseType: releaseType || undefined,
    thumbnail
  };
}

function formatPlaylistItem(item) {
  if (!item) return null;
  const id = item.id || item.playlistId || item.playlist_id || item.endpoint?.payload?.browseId;
  if (!id) return null;

  let title = item.title?.text || (typeof item.title === 'string' ? item.title : '') || 'Untitled Playlist';
  if (typeof title !== 'string') title = String(title);

  let author = item.author?.name || item.authors?.[0]?.name || '';
  let itemCount = item.item_count?.text || item.itemCount || '';

  if (item.flex_columns && item.flex_columns[1]?.title?.text) {
    const parts = item.flex_columns[1].title.text.split('•').map(p => p.trim()).filter(Boolean);
    if (parts.length > 0 && !author) author = parts[0];
    if (parts.length > 1 && !itemCount) itemCount = parts[parts.length - 1];
  } else if (item.subtitle?.text) {
    const parts = item.subtitle.text.split('•').map(p => p.trim()).filter(Boolean);
    if (parts.length > 0 && !author) author = parts[0];
    if (parts.length > 1 && !itemCount) itemCount = parts[parts.length - 1];
  }

  const thumbnail = extractThumbnailUrl(item) || 'assets/icon.png';

  const setVideoId = item.set_video_id || item.setVideoId || item.playlist_item_data?.playlistSetVideoId || item.playlistItemData?.playlistSetVideoId || '';

  return {
    id,
    setVideoId: setVideoId || undefined,
    title,
    author: author || 'YouTube Music',
    itemCount: itemCount || '',
    thumbnail
  };
}

function formatArtistItem(item) {
  if (!item) return null;
  const id = item.id || item.channelId || item.channel_id || item.endpoint?.payload?.browseId;
  if (!id) return null;

  let name = item.name || item.title?.text || (typeof item.title === 'string' ? item.title : '') || 'Artist';
  if (typeof name !== 'string') name = String(name);
  name = cleanArtistName(name);

  let subscribers = item.subscribers?.text || '';
  if (!subscribers && item.flex_columns && item.flex_columns[1]?.title?.text) {
    subscribers = item.flex_columns[1].title.text;
  } else if (!subscribers && item.subtitle?.text) {
    subscribers = item.subtitle.text;
  }

  const thumbnail = extractThumbnailUrl(item) || 'assets/icon.png';

  return {
    id,
    name,
    subscribers,
    thumbnail
  };
}

function appendUntypedSearchBuckets(results, buckets) {
  if (!results) return;
  const pushSongs = (arr) => {
    for (const s of (arr || [])) {
      const item = formatSongItem(s);
      if (item && !buckets.songs.some(x => x.id === item.id)) buckets.songs.push(item);
    }
  };
  const pushAlbums = (arr) => {
    for (const a of (arr || [])) {
      const item = formatAlbumItem(a);
      if (item && !buckets.albums.some(x => x.id === item.id)) buckets.albums.push(item);
    }
  };
  const pushArtists = (arr) => {
    for (const ar of (arr || [])) {
      const item = formatArtistItem(ar);
      if (item && !buckets.artists.some(x => x.id === item.id)) buckets.artists.push(item);
    }
  };
  const pushPlaylists = (arr) => {
    for (const p of (arr || [])) {
      const item = formatPlaylistItem(p);
      if (item && !buckets.playlists.some(x => x.id === item.id)) buckets.playlists.push(item);
    }
  };

  if (results.songs?.contents) pushSongs(results.songs.contents);
  if (results.videos?.contents) pushSongs(results.videos.contents);
  if (results.albums?.contents) pushAlbums(results.albums.contents);
  if (results.artists?.contents) pushArtists(results.artists.contents);
  if (results.playlists?.contents) pushPlaylists(results.playlists.contents);

  const shelves = results.results || results.contents || [];
  for (const shelf of shelves) {
    const titleLower = (shelf?.title?.text || shelf?.header?.title?.text || '').toLowerCase();
    const items = shelf?.contents || [];
    if (shelf?.type === 'MusicCardShelf') {
      const tapPayload = shelf.on_tap?.payload || {};
      if (tapPayload.videoId) {
        const song = formatSongItem({
          id: tapPayload.videoId,
          title: shelf.title?.text,
          author: shelf.subtitle?.runs?.[2]?.text || shelf.subtitle?.runs?.[0]?.text || 'Various',
          thumbnail: shelf.thumbnail?.contents?.[0],
          duration: shelf.subtitle?.runs?.[shelf.subtitle.runs.length - 1]?.text
        });
        if (song && !buckets.songs.some(x => x.id === song.id)) buckets.songs.unshift(song);
      } else if (tapPayload.browseId) {
        const bid = String(tapPayload.browseId);
        if (bid.startsWith('UC') || titleLower.includes('artist')) {
          const ar = formatArtistItem(shelf);
          if (ar && !buckets.artists.some(x => x.id === ar.id)) buckets.artists.unshift(ar);
        } else if (bid.startsWith('MPRE')) {
          const al = formatAlbumItem(shelf);
          if (al && !buckets.albums.some(x => x.id === al.id)) buckets.albums.unshift(al);
        } else if (bid.startsWith('VL') || bid.startsWith('PL') || bid.startsWith('RDCLAK')) {
          const pl = formatPlaylistItem(shelf);
          if (pl && !buckets.playlists.some(x => x.id === pl.id)) buckets.playlists.unshift(pl);
        }
      }
      // Also extract sub-items inside the Top Result card (e.g. "FA9LA" inside a movie/dance playlist card)
      for (const sub of items) {
        if (sub?.id || sub?.videoId || sub?.on_tap?.payload?.videoId || sub?.flex_columns) {
          const subSong = formatSongItem(sub);
          if (subSong && !buckets.songs.some(x => x.id === subSong.id)) buckets.songs.push(subSong);
        }
      }
      continue;
    }
    if (!items.length) continue;
    if (titleLower.includes('song') || titleLower.includes('video')) pushSongs(items);
    else if (titleLower.includes('album')) pushAlbums(items);
    else if (titleLower.includes('artist')) pushArtists(items);
    else if (titleLower.includes('playlist')) pushPlaylists(items);
  }
}

// Search with complete category filters (Songs, Albums, Artists, Playlists, All)
// Fully supports creator handles (@username), direct channel IDs (UC...), and playlist URLs/IDs
async function fetchSuggestData(yt, query) {
  const q = String(query || '').trim();
  if (!q) return { queries: [], items: [] };
  const extractRuns = (runs) => (Array.isArray(runs) ? runs.map(r => r?.text || '').join('').trim() : '');
  const pickThumb = (thumbs) => {
    if (!Array.isArray(thumbs) || thumbs.length === 0) return '';
    return thumbs[thumbs.length - 1]?.url || thumbs[0]?.url || '';
  };
  const queries = [];
  const seenQueries = new Set();
  const items = [];
  const pushQuery = (text, isHistory = false) => {
    const clean = String(text || '').trim();
    if (!clean) return;
    const key = clean.toLowerCase();
    if (seenQueries.has(key)) return;
    seenQueries.add(key);
    queries.push({ text: clean, isHistory: Boolean(isHistory) });
  };
  const pushUniqueItem = (entry) => {
    if (!entry || (!entry.id && !entry.name) || items.length >= 8) return;
    if (!items.some((x) => x.itemType === entry.itemType && x.id === entry.id && x.title === entry.title)) {
      items.push(entry);
    }
  };

  try {
    const res = await yt.actions.execute('/music/get_search_suggestions', {
      input: q,
      client: 'YTMUSIC'
    });
    const sections = res?.data?.contents || [];
    for (const sec of sections) {
      const rows = sec?.searchSuggestionsSectionRenderer?.contents || [];
      for (const row of rows) {
        const hist = row?.historySuggestionRenderer;
        const sug = row?.searchSuggestionRenderer;
        if (hist || sug) {
          const txt = extractRuns((hist || sug).suggestion?.runs);
          if (txt) pushQuery(txt, Boolean(hist));
          continue;
        }
        const m = row?.musicResponsiveListItemRenderer;
        if (!m) continue;

        const title = extractRuns(m.flexColumns?.[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs);
        if (!title) continue;
        const subRuns = m.flexColumns?.[1]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs || [];
        const subText = extractRuns(subRuns);
        const thumbnail = pickThumb(m.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);
        const explicit = Boolean(m.badges?.some(b => String(b?.musicInlineBadgeRenderer?.icon?.iconType || '').includes('EXPLICIT')));

        const browseEp = m.navigationEndpoint?.browseEndpoint
          || m.flexColumns?.[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs?.[0]?.navigationEndpoint?.browseEndpoint;
        const browseId = browseEp?.browseId || '';
        const pageType = browseEp?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
        const videoId = m.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer?.playNavigationEndpoint?.watchEndpoint?.videoId
          || m.playlistItemData?.videoId
          || m.navigationEndpoint?.watchEndpoint?.videoId
          || m.flexColumns?.[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs?.[0]?.navigationEndpoint?.watchEndpoint?.videoId
          || '';

        if (pageType.includes('ARTIST') || browseId.startsWith('UC')) {
          pushUniqueItem({
            id: browseId,
            name: title,
            title,
            itemType: 'artist',
            round: true,
            thumbnail,
            subText: subText || 'Artist',
            subscribers: subText.replace(/^Artist\s*•\s*/i, '').trim()
          });
        } else if (pageType.includes('ALBUM') || browseId.startsWith('MPRE')) {
          pushUniqueItem({
            id: browseId,
            title,
            itemType: 'album',
            thumbnail,
            subText: subText || 'Album',
            artist: subText.replace(/^Album\s*•\s*/i, '').split('•')[0]?.trim() || ''
          });
        } else if (pageType.includes('PLAYLIST') || browseId.startsWith('VL') || browseId.startsWith('PL')) {
          pushUniqueItem({
            id: browseId,
            title,
            itemType: 'playlist',
            thumbnail,
            subText: subText || 'Playlist'
          });
        } else if (videoId) {
          const parts = subText.split('•').map(s => s.trim()).filter(Boolean);
          const isVideo = /^video$/i.test(parts[0] || '');
          const artistRuns = subRuns.filter(r => r?.navigationEndpoint?.browseEndpoint?.browseId?.startsWith('UC'));
          const artistId = artistRuns[0]?.navigationEndpoint?.browseEndpoint?.browseId || '';
          const artistPart = parts.find((p, idx) => {
            if (idx === 0 && /^(song|video|episode)$/i.test(p)) return false;
            if (/^\d+(?:[.,]\d+)?\s*[KMB]?\s*(?:plays?|views?)$/i.test(p)) return false;
            return true;
          }) || (artistRuns.map(r => r.text).join(', ')) || 'Unknown Artist';
          pushUniqueItem({
            id: videoId,
            title,
            artist: artistPart,
            artistId,
            thumbnail,
            explicit,
            itemType: isVideo ? 'video' : 'song',
            subText
          });
        }
      }
    }
  } catch {}

  if (queries.length === 0 && items.length === 0) {
    try {
      const parsedSecs = await yt.music.getSearchSuggestions(q);
      for (const sec of (Array.isArray(parsedSecs) ? parsedSecs : [])) {
        for (const node of (sec?.contents || [])) {
          const txt = node?.query || node?.suggestion?.text || node?.title?.text || '';
          if (txt) pushQuery(txt, node?.type === 'HistorySuggestion');
        }
      }
    } catch {}
  }

  return { queries: queries.slice(0, 6), items: items.slice(0, 8) };
}

async function search(query, filter = 'song') {
  return executeMusicAction(async (yt, isGuest = false) => {
    const rawQuery = (query || '').trim();
    const isHandle = rawQuery.startsWith('@');
    const cleanHandle = isHandle ? rawQuery.replace(/^@+/, '').trim() : rawQuery;
    const isChannelId = /^UC[a-zA-Z0-9_-]{20,}$/.test(rawQuery);
    const playlistUrlMatch = rawQuery.match(/[?&]list=([a-zA-Z0-9_-]+)/) || rawQuery.match(/^(?:VL)?(PL|RDCLAK|OLAK)[a-zA-Z0-9_-]+/);
    const directPlaylistId = playlistUrlMatch
      ? (playlistUrlMatch[1] ? (playlistUrlMatch[0].startsWith('http') ? playlistUrlMatch[1] : playlistUrlMatch[0]) : playlistUrlMatch[0])
      : null;

    if (filter === 'all') {
      // If direct playlist ID was searched, resolve directly first
      let resolvedDirectPlaylist = null;
      if (directPlaylistId) {
        try {
          const directPl = await getPlaylist(directPlaylistId);
          if (directPl && directPl.id) {
            resolvedDirectPlaylist = {
              id: directPl.id,
              title: directPl.title || 'Playlist',
              author: directPl.author || 'YouTube Music',
              itemCount: `${directPl.tracks?.length || 0} tracks`,
              thumbnail: directPl.thumbnail || 'assets/icon.png',
              itemType: 'playlist'
            };
          }
        } catch (_) {}
      }

      // If direct channel ID was searched, resolve directly first
      let resolvedDirectArtist = null;
      if (isChannelId) {
        try {
          const directArt = await getArtist(rawQuery);
          if (directArt && directArt.id) {
            resolvedDirectArtist = {
              id: directArt.id,
              name: directArt.name || 'Artist',
              subscribers: directArt.subscribers || '',
              thumbnail: directArt.thumbnail || 'assets/icon.png',
              itemType: 'artist'
            };
          }
        } catch (_) {}
      }

      const baseQuery = isHandle ? cleanHandle : rawQuery;
      const suggestData = (!isHandle && !isChannelId && !directPlaylistId)
        ? await fetchSuggestData(yt, baseQuery).catch(() => ({ queries: [], items: [] }))
        : { queries: [], items: [] };
      const topQuery = suggestData.queries.find((q) => !q.isHistory)?.text || '';
      const rawWords = baseQuery.toLowerCase().split(/\s+/).filter(Boolean);
      const topWords = topQuery.toLowerCase().split(/\s+/).filter(Boolean);
      const useCorrected = topQuery &&
        topQuery.toLowerCase() !== baseQuery.toLowerCase() &&
        rawWords.length === topWords.length &&
        rawWords.every((w, i) => w === topWords[i] || (w.length >= 4 && topWords[i].startsWith(w.slice(0, 3))));
      const searchQuery = useCorrected ? topQuery : baseQuery;

      const [untypedRes, songsRes, albumsRes, artistsRes, playlistsRes, handleArtistsRes, handlePlaylistsRes] = await Promise.allSettled([
        yt.music.search(searchQuery),
        yt.music.search(searchQuery, { type: 'song' }),
        yt.music.search(searchQuery, { type: 'album' }),
        yt.music.search(searchQuery, { type: 'artist' }),
        yt.music.search(searchQuery, { type: 'playlist' }),
        isHandle ? yt.music.search(rawQuery, { type: 'artist' }) : Promise.resolve(null),
        isHandle ? yt.music.search(rawQuery, { type: 'playlist' }) : Promise.resolve(null)
      ]);

      const settled = [songsRes, albumsRes, artistsRes, playlistsRes];
      const allRejected = settled.every(r => r.status === 'rejected');
      if (allRejected && !resolvedDirectPlaylist && !resolvedDirectArtist) {
        const firstErr = settled[0].reason || new Error('Search requests failed');
        if (!isGuest) firstErr.isFallbackToGuest = true;
        throw firstErr;
      }

      const buckets = { songs: [], albums: [], artists: [], playlists: [] };

      if (resolvedDirectPlaylist) {
        buckets.playlists.push(resolvedDirectPlaylist);
      }
      if (resolvedDirectArtist) {
        buckets.artists.push(resolvedDirectArtist);
      }

      // Prepend suggestion Top Results so songs/albums/artists shown in suggestions always appear at the top of All
      for (const sItem of (suggestData.items || [])) {
        if (!sItem?.id) continue;
        if (sItem.itemType === 'song' && !buckets.songs.some(x => x.id === sItem.id)) {
          buckets.songs.push(sItem);
        } else if (sItem.itemType === 'album' && !buckets.albums.some(x => x.id === sItem.id)) {
          buckets.albums.push(sItem);
        } else if (sItem.itemType === 'artist' && !buckets.artists.some(x => x.id === sItem.id)) {
          buckets.artists.push(sItem);
        } else if (sItem.itemType === 'playlist' && !buckets.playlists.some(x => x.id === sItem.id)) {
          buckets.playlists.push(sItem);
        }
      }

      if (untypedRes.status === 'fulfilled' && untypedRes.value) {
        try { appendUntypedSearchBuckets(untypedRes.value, buckets); } catch (_) {}
      }

      if (songsRes.status === 'fulfilled' && songsRes.value) {
        const rawSongs = songsRes.value.songs?.contents || songsRes.value.contents || songsRes.value.results || [];
        for (const s of rawSongs) {
          const item = formatSongItem(s);
          if (item && !buckets.songs.some(x => x.id === item.id)) buckets.songs.push(item);
        }
      }

      if (albumsRes.status === 'fulfilled' && albumsRes.value) {
        const rawAlbums = albumsRes.value.albums?.contents || albumsRes.value.contents || albumsRes.value.results || [];
        for (const a of rawAlbums) {
          const item = formatAlbumItem(a);
          if (item && !buckets.albums.some(x => x.id === item.id)) buckets.albums.push(item);
        }
      }

      // Merge artist results from both clean handle and raw @handle query
      const rawArtistsList = [];
      if (handleArtistsRes.status === 'fulfilled' && handleArtistsRes.value) {
        rawArtistsList.push(...(handleArtistsRes.value.artists?.contents || handleArtistsRes.value.contents || handleArtistsRes.value.results || []));
      }
      if (artistsRes.status === 'fulfilled' && artistsRes.value) {
        rawArtistsList.push(...(artistsRes.value.artists?.contents || artistsRes.value.contents || artistsRes.value.results || []));
      }
      for (const ar of rawArtistsList) {
        const item = formatArtistItem(ar);
        if (item && !buckets.artists.some(x => x.id === item.id)) {
          // If artist name matches the handle closely, place at the top of results
          const isExactHandleMatch = isHandle && (
            item.name.toLowerCase() === cleanHandle.toLowerCase() ||
            item.name.toLowerCase().replace(/\s+/g, '') === cleanHandle.toLowerCase()
          );
          if (isExactHandleMatch) {
            buckets.artists.unshift(item);
          } else {
            buckets.artists.push(item);
          }
        }
      }

      // Merge playlist results
      const rawPlaylistsList = [];
      if (handlePlaylistsRes.status === 'fulfilled' && handlePlaylistsRes.value) {
        rawPlaylistsList.push(...(handlePlaylistsRes.value.playlists?.contents || handlePlaylistsRes.value.contents || handlePlaylistsRes.value.results || []));
      }
      if (playlistsRes.status === 'fulfilled' && playlistsRes.value) {
        rawPlaylistsList.push(...(playlistsRes.value.playlists?.contents || playlistsRes.value.contents || playlistsRes.value.results || []));
      }
      for (const p of rawPlaylistsList) {
        const item = formatPlaylistItem(p);
        if (item && !buckets.playlists.some(x => x.id === item.id)) buckets.playlists.push(item);
      }

      const anyRejected = settled.some(r => r.status === 'rejected');
      const totalCount = buckets.songs.length + buckets.albums.length + buckets.artists.length + buckets.playlists.length;

      // Resilient backup: untyped YTMusic search if typed queries yielded 0 in any bucket
      if (totalCount === 0 || (buckets.songs.length === 0 && buckets.artists.length === 0)) {
        try {
          const untyped = await yt.music.search(searchQuery);
          appendUntypedSearchBuckets(untyped, buckets);
        } catch {}
      }

      const finalTotal = buckets.songs.length + buckets.albums.length + buckets.artists.length + buckets.playlists.length;
      if (!isGuest && (finalTotal === 0 || (anyRejected && buckets.songs.length === 0))) {
        throw Object.assign(new Error('Authenticated All search incomplete; retrying with guest client'), {
          isFallbackToGuest: true
        });
      }

      return {
        type: 'all',
        songs: buckets.songs.slice(0, 15),
        albums: buckets.albums.slice(0, 10),
        artists: buckets.artists.slice(0, 10),
        playlists: buckets.playlists.slice(0, 10)
      };
    }

    try {
      if (filter === 'album') {
        const results = await yt.music.search(isHandle ? cleanHandle : rawQuery, { type: 'album' });
        const raw = results.albums?.contents || results.contents || results.results || [];
        const items = raw.map(formatAlbumItem).filter(Boolean);
        if (!isGuest && items.length === 0) {
          throw Object.assign(new Error('Empty album search; retrying as guest'), { isFallbackToGuest: true });
        }
        return items;
      }

      if (filter === 'artist') {
        // Direct channel ID lookup
        if (isChannelId) {
          try {
            const direct = await getArtist(rawQuery);
            if (direct && direct.id) {
              return [{
                id: direct.id,
                name: direct.name,
                subscribers: direct.subscribers || '',
                thumbnail: direct.thumbnail
              }];
            }
          } catch (_) {}
        }

        const [r1, r2] = await Promise.allSettled([
          yt.music.search(isHandle ? cleanHandle : rawQuery, { type: 'artist' }),
          isHandle ? yt.music.search(rawQuery, { type: 'artist' }) : Promise.resolve(null)
        ]);

        const items = [];
        const combined = [];
        if (r2.status === 'fulfilled' && r2.value) {
          combined.push(...(r2.value.artists?.contents || r2.value.contents || []));
        }
        if (r1.status === 'fulfilled' && r1.value) {
          combined.push(...(r1.value.artists?.contents || r1.value.contents || []));
        }
        for (const ar of combined) {
          const item = formatArtistItem(ar);
          if (item && !items.some(x => x.id === item.id)) items.push(item);
        }
        if (!isGuest && items.length === 0) {
          throw Object.assign(new Error('Empty artist search; retrying as guest'), { isFallbackToGuest: true });
        }
        return items;
      }

      if (filter === 'playlist') {
        // Direct playlist URL or ID lookup
        if (directPlaylistId) {
          try {
            const pl = await getPlaylist(directPlaylistId);
            if (pl && pl.id) {
              return [{
                id: pl.id,
                title: pl.title || 'Playlist',
                author: pl.author || 'YouTube Music',
                itemCount: `${pl.tracks?.length || 0} tracks`,
                thumbnail: pl.thumbnail || 'assets/icon.png'
              }];
            }
          } catch (_) {}
        }

        const [r1, r2] = await Promise.allSettled([
          yt.music.search(isHandle ? cleanHandle : rawQuery, { type: 'playlist' }),
          isHandle ? yt.music.search(rawQuery, { type: 'playlist' }) : Promise.resolve(null)
        ]);

        const items = [];
        const combined = [];
        if (r2.status === 'fulfilled' && r2.value) {
          combined.push(...(r2.value.playlists?.contents || r2.value.contents || []));
        }
        if (r1.status === 'fulfilled' && r1.value) {
          combined.push(...(r1.value.playlists?.contents || r1.value.contents || []));
        }
        for (const p of combined) {
          const item = formatPlaylistItem(p);
          if (item && !items.some(x => x.id === item.id)) items.push(item);
        }
        if (!isGuest && items.length === 0) {
          throw Object.assign(new Error('Empty playlist search; retrying as guest'), { isFallbackToGuest: true });
        }
        return items;
      }

      // Default: 'song' or 'video'
      const searchOpts = {};
      if (filter === 'video') searchOpts.type = 'video';
      else searchOpts.type = 'song';

      const baseSongQuery = isHandle ? cleanHandle : rawQuery;
      const [results, suggestData] = await Promise.all([
        yt.music.search(baseSongQuery, searchOpts),
        (!isHandle && !isChannelId && !directPlaylistId && filter !== 'video')
          ? fetchSuggestData(yt, baseSongQuery).catch(() => ({ queries: [], items: [] }))
          : Promise.resolve({ queries: [], items: [] }),
      ]);
      const items = [];
      for (const sItem of (suggestData.items || [])) {
        if (sItem?.id && sItem.itemType === 'song' && !items.some(x => x.id === sItem.id)) {
          items.push(sItem);
        }
      }
      const rawList = results.videos?.contents || results.songs?.contents || results.contents || results.results || [];
      for (const item of rawList) {
        if (item.type === 'MusicResponsiveListItem') {
          const song = formatSongItem(item);
          if (song && !items.some(x => x.id === song.id)) items.push(song);
        } else if (item.type === 'MusicCardShelf') {
          const song = formatSongItem({
            id: item.on_tap?.payload?.videoId,
            title: item.title?.text,
            author: item.subtitle?.runs?.[1]?.text || 'Various',
            thumbnail: item.thumbnail?.contents?.[0],
            duration: item.subtitle?.runs?.[item.subtitle.runs.length - 1]?.text
          });
          if (song && !items.some(x => x.id === song.id)) items.push(song);
        }
      }
      if (!isGuest && items.length === 0) {
        throw Object.assign(new Error('Empty song search; retrying as guest'), { isFallbackToGuest: true });
      }
      return items;
    } catch (err) {
      if (!isGuest && err) err.isFallbackToGuest = true;
      throw err;
    }
  });
}

async function getSearchSuggestions(query) {
  if (!query || query.trim().length === 0) return { queries: [], items: [] };
  try {
    return await executeMusicAction(async (yt) => {
      const data = await fetchSuggestData(yt, query.trim());
      return { queries: data.queries, items: data.items.slice(0, 6) };
    });
  } catch (err) {
    return { queries: [], items: [] };
  }
}

// Album details with tracklist & similar releases
async function getAlbum(albumId) {
  if (!albumId) throw new Error('Album ID is required');

  // If albumId is already a playlist or audio playlist ID (e.g. starting with OLAK, VLOLAK, PL, RD)
  const cleanId = albumId.startsWith('VL') ? albumId.substring(2) : albumId;
  if (cleanId.startsWith('OLAK') || cleanId.startsWith('PL') || cleanId.startsWith('RD')) {
    const pl = await getPlaylist(albumId);
    let albTitle = (pl.title || '').replace(/^Album\s*[-–]\s*/i, '');
    if (!albTitle || albTitle === 'Untitled Playlist' || albTitle === 'Untitled Album') {
      albTitle = pl.tracks?.[0]?.album || 'Album';
    }
    let albArtist = cleanArtistName(pl.author || '');
    if (!albArtist || albArtist === 'YouTube Music' || albArtist === 'YouTube') {
      albArtist = cleanArtistName(pl.tracks?.[0]?.artist || '') || 'Various Artists';
    }
    return {
      id: albumId,
      title: albTitle,
      artist: albArtist,
      artistId: pl.tracks?.[0]?.artistId || '',
      year: pl.tracks?.[0]?.year || '',
      releaseType: 'Album',
      duration: pl.duration || '',
      description: pl.description || '',
      thumbnail: pl.thumbnail || pl.tracks?.[0]?.thumbnail || 'assets/icon.png',
      tracks: pl.tracks || [],
      similarAlbums: []
    };
  }

  return executeMusicAction(async (yt) => {
    let details;
    try {
      details = await yt.music.getAlbum(albumId);
    } catch (err) {
      // Graceful fallback: try resolving through getPlaylist if album id fails
      try {
        const pl = await getPlaylist(albumId);
        if (pl && pl.tracks && pl.tracks.length > 0) {
          return {
            id: albumId,
            title: (pl.title || 'Untitled Album').replace(/^Album\s*[-–]\s*/i, ''),
            artist: cleanArtistName(pl.author || '') || 'Various Artists',
            artistId: pl.tracks[0]?.artistId || '',
            year: pl.tracks[0]?.year || '',
            releaseType: 'Album',
            duration: pl.duration || '',
            description: pl.description || '',
            thumbnail: pl.thumbnail || 'assets/icon.png',
            tracks: pl.tracks,
            similarAlbums: []
          };
        }
      } catch {}
      throw err;
    }

    const title = details.header?.title?.text || details.title || 'Untitled Album';
    const strapRuns = details.header?.strapline_text_one?.runs || [];
    const artist = cleanArtistName(details.header?.strapline_text_one?.text || details.header?.author?.name || 'Various Artists');
    const artistId = details.header?.strapline_text_one?.endpoint?.payload?.browseId || extractBrowseIdByType(strapRuns, 'ARTIST', 'UC') || '';

    const rawSubtitle = details.header?.subtitle?.text || details.header?.year?.text || '';
    const subParts = rawSubtitle.split('•').map(s => s.trim()).filter(Boolean);
    let releaseType = '';
    let year = '';
    for (const p of subParts) {
      if (/^(19\d{2}|20\d{2})$/.test(p)) year = p;
      else if (/^(Album|Single|EP)$/i.test(p)) releaseType = p;
    }
    if (!year && rawSubtitle) year = rawSubtitle;

    const duration = details.header?.second_subtitle?.text || '';
    const description = details.header?.description?.description?.text || details.header?.description?.text || '';

    let thumbnail = '';
    if (details.header?.thumbnail?.contents?.[0]?.url) {
      thumbnail = details.header.thumbnail.contents[0].url;
    } else if (details.thumbnails?.[0]?.url) {
      thumbnail = details.thumbnails[0].url;
    }
    thumbnail = upgradeThumbnail(thumbnail, 800);

    // Collect all tracks across contents, multi-disc sections, and continuations
    const rawContents = [...(details.contents || [])];

    // Follow continuations if long album / box set
    let page = details;
    let continuationCount = 0;
    while (page && page.has_continuation && continuationCount < 50) {
      try {
        page = await page.getContinuation();
        const nextBatch = page.contents || page.items || [];
        if (nextBatch.length === 0) break;
        rawContents.push(...nextBatch);
        continuationCount++;
      } catch {
        break;
      }
    }

    // Inspect sections for multi-disc shelves (e.g. Disc 1, Disc 2, or MusicShelf) vs similar releases
    const similarAlbums = [];
    const seenSimilar = new Set([albumId]);
    for (const sec of details.sections || []) {
      const secTitle = (sec.title?.text || sec.header?.title?.text || '').toLowerCase();
      const rawSecItems = sec.contents || sec.items || [];
      const isDiscOrTrackSection = sec.type === 'MusicShelf' ||
        secTitle.includes('disc') ||
        secTitle.includes('part') ||
        secTitle.includes('volume') ||
        secTitle.includes('vol') ||
        secTitle.includes('bonus') ||
        secTitle.includes('track');

      if (isDiscOrTrackSection) {
        for (const item of rawSecItems) {
          if (item.type === 'MusicResponsiveListItem' || item.videoId || item.id) {
            rawContents.push(item);
          }
        }
      } else {
        for (const item of rawSecItems) {
          const alb = formatAlbumItem(item);
          if (alb && !seenSimilar.has(alb.id)) {
            seenSimilar.add(alb.id);
            similarAlbums.push(alb);
          }
        }
      }
    }

    const tracks = [];
    const seenTrackIds = new Set();
    for (let i = 0; i < rawContents.length; i++) {
      const item = rawContents[i];
      const song = formatSongItem(item, title);
      if (song && !seenTrackIds.has(song.id)) {
        seenTrackIds.add(song.id);
        if (!song.artist || song.artist === 'Unknown Artist') song.artist = artist;
        if (!song.artistId && artistId) song.artistId = artistId;
        if (!song.albumId) song.albumId = albumId;
        if (!song.album) song.album = title;
        if (!song.year && year) song.year = year;
        if ((!song.thumbnail || song.thumbnail.includes('hqdefault.jpg')) && thumbnail && !thumbnail.includes('icon.png')) {
          song.thumbnail = thumbnail;
        }
        song.trackNumber = tracks.length + 1;
        tracks.push(song);
      }
    }

    // Fallback if rawContents had 0 tracks: retrieve from album audio playlist
    if (tracks.length === 0) {
      const playButton = details.header?.buttons?.find(b => b.type === 'MusicPlayButton' || b.endpoint?.payload?.playlistId);
      const audioPlId = playButton?.endpoint?.payload?.playlistId || details.url?.match(/list=([a-zA-Z0-9_-]+)/)?.[1];
      if (audioPlId) {
        try {
          const pl = await getPlaylist(audioPlId);
          if (pl?.tracks?.length > 0) {
            for (const t of pl.tracks) {
              if (!seenTrackIds.has(t.id)) {
                seenTrackIds.add(t.id);
                tracks.push({
                  ...t,
                  album: title,
                  albumId,
                  trackNumber: tracks.length + 1
                });
              }
            }
          }
        } catch {}
      }
    }

    return {
      id: albumId,
      title,
      artist,
      artistId,
      year,
      releaseType: releaseType || 'Album',
      duration,
      description,
      thumbnail: thumbnail || 'assets/icon.png',
      tracks,
      similarAlbums: similarAlbums.slice(0, 12)
    };
  });
}

// Helpers for YouTube TV / OAuth browse parsing & cloud playlist sync
function collectNodesByKey(obj, targetKey, results = []) {
  if (!obj || typeof obj !== 'object') return results;
  if (Array.isArray(obj)) {
    for (const item of obj) collectNodesByKey(item, targetKey, results);
    return results;
  }
  if (Object.prototype.hasOwnProperty.call(obj, targetKey)) {
    results.push(obj[targetKey]);
  }
  for (const val of Object.values(obj)) {
    collectNodesByKey(val, targetKey, results);
  }
  return results;
}

function findFirstContinuationToken(obj) {
  if (!obj || typeof obj !== 'object') return null;
  if (Array.isArray(obj)) {
    for (const item of obj) {
      const token = findFirstContinuationToken(item);
      if (token) return token;
    }
    return null;
  }
  if (obj.nextContinuationData?.continuation) {
    return obj.nextContinuationData.continuation;
  }
  for (const val of Object.values(obj)) {
    const token = findFirstContinuationToken(val);
    if (token) return token;
  }
  return null;
}

function getTvText(node) {
  if (!node) return '';
  if (typeof node === 'string') return node;
  if (node.simpleText) return String(node.simpleText);
  if (Array.isArray(node.runs)) return node.runs.map(r => r.text || '').join('');
  return '';
}

function parseTvPlaylistTile(tile) {
  if (!tile || typeof tile !== 'object') return null;
  const meta = tile.metadata?.tileMetadataRenderer || {};
  const titleText = getTvText(meta.title).trim();
  const navBrowseId = meta.title?.runs?.[0]?.navigationEndpoint?.browseEndpoint?.browseId ||
    tile.onSelectCommand?.browseEndpoint?.browseId || '';

  let rawId = navBrowseId || tile.playlistId || tile.contentId || '';
  if (!rawId) return null;
  const cleanId = rawId.startsWith('VL') ? rawId.slice(2) : rawId;

  // Must look like a playlist browse/playlist id
  const isPlaylistLike = navBrowseId.startsWith('VL') ||
    cleanId.startsWith('PL') ||
    cleanId.startsWith('RD') ||
    cleanId.startsWith('OLAK') ||
    tile.contentType === 'TILE_CONTENT_TYPE_PLAYLIST';
  if (!isPlaylistLike) return null;

  const lineStrings = (meta.lines || []).map(l =>
    (l.lineRenderer?.items || []).map(i => getTvText(i.lineItemRenderer?.text)).join(' ').trim()
  ).filter(Boolean);

  let author = 'YouTube Music';
  let itemCount = '';
  for (const line of lineStrings) {
    const countMatch = line.match(/(\d[\d,]*\s*(?:track|song|video)s?)/i);
    if (countMatch) itemCount = countMatch[1];
    if (line.includes('•')) {
      const parts = line.split('•').map(s => s.trim()).filter(Boolean);
      const authorPart = parts.find(p => !/playlist|auto playlist|view|track|song|video/i.test(p));
      if (authorPart) author = cleanArtistName(authorPart);
    } else if (!/playlist|track|song|video|view/i.test(line)) {
      author = cleanArtistName(line);
    }
  }

  const thumbs = tile.header?.tileHeaderRenderer?.thumbnail?.thumbnails || [];
  let thumb = thumbs.length ? thumbs[thumbs.length - 1].url : '';
  thumb = upgradeThumbnail(thumb, 544);

  return {
    id: cleanId,
    browseId: `VL${cleanId}`,
    title: titleText || 'Untitled Playlist',
    author: author || 'YouTube Music',
    itemCount: itemCount || '',
    thumbnail: thumb || 'assets/icon.png',
    isCloudPlaylist: true
  };
}

function parseTvVideoTile(tile) {
  if (!tile || typeof tile !== 'object') return null;
  const videoId = tile.contentId || tile.onSelectCommand?.watchEndpoint?.videoId || '';
  if (!videoId || videoId.length < 5) return null;
  if (tile.contentType && tile.contentType !== 'TILE_CONTENT_TYPE_VIDEO') return null;

  const meta = tile.metadata?.tileMetadataRenderer || {};
  const title = getTvText(meta.title).trim() || 'Unknown Title';

  let artist = 'Unknown Artist';
  let artistId = '';
  const lines = meta.lines || [];
  if (lines.length > 0) {
    const lineItems = lines[0].lineRenderer?.items || [];
    const firstLineText = lineItems
      .map(i => getTvText(i.lineItemRenderer?.text))
      .join(' ')
      .trim();
    if (firstLineText) artist = cleanArtistName(firstLineText);
    for (const li of lineItems) {
      const bId = li.lineItemRenderer?.text?.runs?.[0]?.navigationEndpoint?.browseEndpoint?.browseId || '';
      if (bId && bId.startsWith('UC')) {
        artistId = bId;
        break;
      }
    }
  }

  let duration = '';
  const overlays = tile.header?.tileHeaderRenderer?.thumbnailOverlays || [];
  for (const ov of overlays) {
    const dText = getTvText(ov.thumbnailOverlayTimeStatusRenderer?.text).trim();
    if (dText && /\d+:\d+/.test(dText)) {
      duration = dText;
      break;
    }
  }

  let setVideoId = '';
  const menuItems = tile.onLongPressCommand?.showMenuCommand?.menu?.menuRenderer?.items || [];
  for (const mi of menuItems) {
    const actions = mi.menuServiceItemRenderer?.serviceEndpoint?.playlistEditEndpoint?.actions || [];
    const removeAct = actions.find(a => a.action === 'ACTION_REMOVE_VIDEO' && a.setVideoId);
    if (removeAct) {
      setVideoId = removeAct.setVideoId;
      break;
    }
  }

  const thumbs = tile.header?.tileHeaderRenderer?.thumbnail?.thumbnails || [];
  let thumb = thumbs.length ? thumbs[thumbs.length - 1].url : `https://i.ytimg.com/vi/${videoId}/hqdefault.jpg`;
  thumb = upgradeThumbnail(thumb, 544);

  return {
    id: videoId,
    setVideoId: setVideoId || undefined,
    title,
    artist,
    artists: [artist],
    artistId: artistId || undefined,
    album: '',
    duration,
    thumbnail: thumb
  };
}

async function fetchTvPlaylistBrowse(yt, browseId, maxPages = 60) {
  const res = await yt.actions.execute('/browse', { browseId, client: 'TV' });
  const headerMeta = collectNodesByKey(res.data, 'entityMetadataRenderer')[0];
  const title = getTvText(headerMeta?.title).trim() || 'Untitled Playlist';
  const description = getTvText(headerMeta?.description).trim() || '';

  const tracks = [];
  const seenKeys = new Set();
  const pushTiles = (data) => {
    const tiles = collectNodesByKey(data, 'tileRenderer');
    for (const t of tiles) {
      const song = parseTvVideoTile(t);
      if (song) {
        const key = song.setVideoId || `${song.id}:${tracks.length}`;
        if (!seenKeys.has(key)) {
          seenKeys.add(key);
          song.trackNumber = tracks.length + 1;
          tracks.push(song);
        }
      }
    }
  };

  pushTiles(res.data);

  let cont = findFirstContinuationToken(res.data);
  let pageCount = 1;
  while (cont && pageCount < maxPages) {
    try {
      const nextRes = await yt.actions.execute('/browse', { continuation: cont, client: 'TV' });
      const beforeCount = tracks.length;
      pushTiles(nextRes.data);
      if (tracks.length === beforeCount) break;
      cont = findFirstContinuationToken(nextRes.data);
      pageCount++;
    } catch (e) {
      console.warn('TV playlist continuation notice:', e.message);
      break;
    }
  }

  const thumb = upgradeThumbnail(tracks[0]?.thumbnail || '', 800) || 'assets/icon.png';
  const isEditable = tracks.some(t => Boolean(t.setVideoId));

  return {
    id: browseId.startsWith('VL') ? browseId.slice(2) : browseId,
    title,
    author: 'YouTube Music',
    description,
    duration: '',
    thumbnail: thumb,
    itemCount: tracks.length,
    isEditable,
    tracks
  };
}

// Online YouTube Music Playlist with tracklist (with complete continuation pagination)
const playlistCache = new Map();

async function getPlaylist(playlistId, opts = {}) {
  const forceRefresh = Boolean(opts?.forceRefresh);
  const cleanId = String(playlistId || '').startsWith('VL') ? String(playlistId).substring(2) : String(playlistId || '');
  const cachedPl = !forceRefresh ? playlistCache.get(cleanId) : null;
  if (cachedPl && cachedPl.expireAt > Date.now()) {
    return { ...cachedPl.data, id: playlistId };
  }
  const saved = loadSavedSession();
  const isOAuthOnly = !currentCookie && !saved.cookie && Boolean(saved.credentials?.access_token);

  // For OAuth TV device-auth sessions, query via client: 'TV' first so private playlists & setVideoIds work!
  if (isOAuthOnly) {
    try {
      const yt = await getInnertube();
      if (yt?.session?.logged_in) {
        const tvPl = await fetchTvPlaylistBrowse(yt, `VL${cleanId}`, 80);
        if (tvPl && (tvPl.tracks.length > 0 || tvPl.title !== 'Untitled Playlist')) {
          return { ...tvPl, id: playlistId };
        }
      }
    } catch (tvErr) {
      console.warn('TV playlist browse fallback note:', tvErr.message);
    }
  }

  return executeMusicAction(async (yt) => {
    let title = 'Untitled Playlist';
    let author = 'YouTube Music';
    let description = '';
    let duration = '';
    let thumbnail = '';
    let rawItems = [];

    try {
      const res = await yt.music.getPlaylist(cleanId);
      title = res.header?.title?.text || res.title || title;
      author = res.header?.author?.name || res.header?.strapline_text_one?.text || author;
      description = res.header?.description?.description?.text || '';
      duration = res.header?.second_subtitle?.text || '';

      if (res.header?.thumbnail?.contents?.[0]?.url) {
        thumbnail = res.header.thumbnail.contents[0].url;
      } else if (res.thumbnails?.[0]?.url) {
        thumbnail = res.thumbnails[0].url;
      }

      rawItems = [...(res.items || res.contents || [])];
      let page = res;
      let continuationCount = 0;
      while (page && page.has_continuation && continuationCount < 20) {
        try {
          page = await page.getContinuation();
          const nextBatch = page.items || page.contents || [];
          if (nextBatch.length === 0) break;
          rawItems.push(...nextBatch);
          continuationCount++;
        } catch (err) {
          console.warn('Playlist continuation fetch note:', err.message);
          break;
        }
      }
    } catch (musicErr) {
      console.warn('yt.music.getPlaylist failed, will try standard yt.getPlaylist fallback:', musicErr.message);
    }

    // Also fetch standard YouTube playlist API when music.getPlaylist returned empty, fewer items than subtitle count, or lacks set_video_id
    const subtitleCountMatch = String(duration || '').match(/(\d+)\s*(?:songs?|tracks?|videos?)/i);
    const expectedCount = subtitleCountMatch ? parseInt(subtitleCountMatch[1], 10) : 0;
    const missingSetVideoIds = rawItems.length > 0 && !rawItems.some(it => it?.set_video_id || it?.setVideoId || it?.playlist_item_data?.playlistSetVideoId);
    if (rawItems.length === 0 || (expectedCount > rawItems.length && rawItems.length < 100) || missingSetVideoIds) {
      try {
        const ytRes = await yt.getPlaylist(cleanId);
        title = title === 'Untitled Playlist' ? (ytRes.info?.title || title) : title;
        author = author === 'YouTube Music' ? (ytRes.info?.author?.name || 'YouTube') : author;
        description = description || ytRes.info?.description || '';
        if (!thumbnail && ytRes.info?.thumbnails?.[0]?.url) {
          thumbnail = ytRes.info.thumbnails[0].url;
        }

        const stdItems = [...(ytRes.items || ytRes.videos || [])];
        let ytPage = ytRes;
        let continuationCount = 0;
        while (ytPage && ytPage.has_continuation && continuationCount < 20) {
          try {
            ytPage = await ytPage.getContinuation();
            const nextBatch = ytPage.items || ytPage.videos || [];
            if (nextBatch.length === 0) break;
            stdItems.push(...nextBatch);
            continuationCount++;
          } catch (err) {
            console.warn('Standard playlist continuation fetch note:', err.message);
            break;
          }
        }
        if (stdItems.length > rawItems.length) {
          // Preserve setVideoId from music.getPlaylist items if any, while keeping stdItems' set_video_id
          const setIdsByVideo = new Map();
          for (const mi of rawItems) {
            const vid = mi?.id || mi?.videoId || mi?.video_id || mi?.endpoint?.payload?.videoId;
            const svid = mi?.set_video_id || mi?.setVideoId || mi?.playlist_item_data?.playlistSetVideoId || '';
            if (vid && svid) {
              if (!setIdsByVideo.has(vid)) setIdsByVideo.set(vid, []);
              setIdsByVideo.get(vid).push(svid);
            }
          }
          for (const si of stdItems) {
            const vid = si?.id || si?.videoId || si?.video_id;
            const list = vid ? setIdsByVideo.get(vid) : null;
            if (list && list.length > 0 && !si.setVideoId && !si.set_video_id) {
              si.setVideoId = list.shift();
            }
          }
          rawItems = stdItems;
        } else if (missingSetVideoIds && stdItems.length > 0) {
          // Attach set_video_id from standard yt.getPlaylist onto music.getPlaylist items in order
          const setIdsByVideo = new Map();
          for (const si of stdItems) {
            const vid = si?.id || si?.videoId || si?.video_id;
            const svid = si?.set_video_id || si?.setVideoId || '';
            if (vid && svid) {
              if (!setIdsByVideo.has(vid)) setIdsByVideo.set(vid, []);
              setIdsByVideo.get(vid).push(svid);
            }
          }
          for (const mi of rawItems) {
            const vid = mi?.id || mi?.videoId || mi?.video_id || mi?.endpoint?.payload?.videoId;
            const list = vid ? setIdsByVideo.get(vid) : null;
            if (list && list.length > 0 && !mi.setVideoId && !mi.set_video_id) {
              mi.setVideoId = list.shift();
            }
          }
        }
      } catch (stdErr) {
        if (rawItems.length === 0) throw stdErr;
      }
    }

    thumbnail = upgradeThumbnail(thumbnail, 800);

    const tracks = [];
    for (let i = 0; i < rawItems.length; i++) {
      const song = formatSongItem(rawItems[i]);
      if (song) {
        song.trackNumber = tracks.length + 1;
        tracks.push(song);
      }
    }

    const result = {
      id: playlistId,
      title,
      author,
      description,
      duration,
      thumbnail: thumbnail || 'assets/icon.png',
      itemCount: tracks.length,
      tracks
    };
    if (tracks.length > 0) {
      playlistCache.set(cleanId, { data: result, expireAt: Date.now() + 3 * 60 * 1000 });
    }
    return result;
  });
}

// Artist discography, top tracks, related artists, and featured playlists
async function getArtist(artistId) {
  return executeMusicAction(async (yt, isGuest = false) => {
    let res;
    try {
      res = await yt.music.getArtist(artistId);
    } catch (err) {
      if (!isGuest && err) err.isFallbackToGuest = true;
      throw err;
    }

    const name = cleanArtistName(res.header?.title?.text || res.name || 'Artist');
    const description = res.header?.description?.text || res.header?.description?.description?.text || '';
    let subscribers = res.header?.subscription_button?.subscribe?.subscriber_count_text?.text
      || res.header?.subscription_button?.subscriber_count_text?.text
      || res.header?.subscriber_count?.text
      || res.header?.subtitle?.text
      || '';
    if (!subscribers) {
      const a11yLabel = res.header?.subscription_button?.subscribe_accessibility_label
        || res.header?.subscription_button?.unsubscribe_accessibility_label
        || '';
      const subMatch = String(a11yLabel).match(/(\d[\d.,]*\s*(?:million|billion|thousand|[KMB])?)/i);
      if (subMatch && subMatch[1]) {
        subscribers = `${subMatch[1].trim()} subscribers`;
      }
    }

    let thumbnail = '';
    if (res.header?.thumbnail?.contents?.length > 0) {
      thumbnail = res.header.thumbnail.contents[res.header.thumbnail.contents.length - 1].url;
    } else if (Array.isArray(res.header?.thumbnail?.thumbnails) && res.header.thumbnail.thumbnails.length > 0) {
      thumbnail = res.header.thumbnail.thumbnails[res.header.thumbnail.thumbnails.length - 1].url;
    } else if (Array.isArray(res.header?.thumbnail) && res.header.thumbnail.length > 0) {
      thumbnail = res.header.thumbnail[res.header.thumbnail.length - 1].url;
    }
    thumbnail = upgradeThumbnail(thumbnail, 800);

    const topSongs = [];
    const albums = [];
    const singles = [];
    const relatedArtists = [];
    const featuredOn = [];
    let songsBrowseId = '';

    for (const sec of res.sections || []) {
      const secTitle = (sec.title?.text || sec.header?.title?.text || '').toLowerCase();
      const raw = sec.contents || sec.items || [];

      if (secTitle.includes('top song') || secTitle === 'songs') {
        songsBrowseId = sec.endpoint?.payload?.browseId || sec.bottom_button?.endpoint?.payload?.browseId || '';
        for (const item of raw) {
          const song = formatSongItem(item);
          if (song) {
            if (!song.artistId) song.artistId = artistId;
            if (!song.artist || song.artist === 'Unknown Artist') song.artist = name;
            topSongs.push(song);
          }
        }
      } else if (secTitle.includes('album')) {
        for (const item of raw) {
          const alb = formatAlbumItem(item);
          if (alb) {
            if (!alb.artist || alb.artist === 'Album') alb.artist = name;
            if (!alb.artistId) alb.artistId = artistId;
            albums.push(alb);
          }
        }
      } else if (secTitle.includes('single') || secTitle.includes('ep')) {
        for (const item of raw) {
          const sgl = formatAlbumItem(item);
          if (sgl) {
            if (!sgl.artist || sgl.artist === 'Album') sgl.artist = name;
            if (!sgl.artistId) sgl.artistId = artistId;
            singles.push(sgl);
          }
        }
      } else if (secTitle.includes('fans might') || secTitle.includes('similar') || secTitle.includes('related')) {
        for (const item of raw) {
          const rel = formatArtistItem(item);
          if (rel && rel.id !== artistId) relatedArtists.push(rel);
        }
      } else if (secTitle.includes('featured') || secTitle.includes('playlist')) {
        for (const item of raw) {
          const pl = formatPlaylistItem(item);
          if (pl) featuredOn.push(pl);
        }
      }
    }

    // If artist has a full songs browse playlist endpoint (VLOLAK...), fetch the complete catalog (100+ songs!)
    if (songsBrowseId) {
      try {
        const fullPlaylist = await getPlaylist(songsBrowseId);
        if (fullPlaylist?.tracks?.length > 0) {
          const seen = new Set();
          const merged = [];
          for (const t of fullPlaylist.tracks) {
            if (!seen.has(t.id)) {
              seen.add(t.id);
              merged.push({
                ...t,
                artist: t.artist || name,
                artistId: t.artistId || artistId
              });
            }
          }
          if (merged.length > topSongs.length) {
            topSongs.length = 0;
            topSongs.push(...merged);
          }
        }
      } catch (err) {
        console.warn('Artist full songs browse note:', err.message);
      }
    }

    // Additional fallback: If topSongs is still sparse (< 15 tracks), search for more songs by this artist
    if (topSongs.length < 15 && name && name !== 'Artist') {
      try {
        const searchResults = await search(`${name}`, 'song');
        const seen = new Set(topSongs.map(s => s.id));
        for (const s of searchResults) {
          if (!seen.has(s.id)) {
            seen.add(s.id);
            topSongs.push({
              ...s,
              artist: s.artist || name,
              artistId: s.artistId || artistId
            });
            if (topSongs.length >= 60) break;
          }
        }
      } catch (searchErr) {
        console.warn('Artist search fallback note:', searchErr.message);
      }
    }

    return {
      id: artistId,
      name,
      subscribers,
      description,
      thumbnail: thumbnail || 'assets/icon.png',
      topSongs, // full catalog of songs (no artificial 20-track cap)
      albums: albums.slice(0, 25),
      singles: singles.slice(0, 25),
      relatedArtists: relatedArtists.slice(0, 15),
      featuredOn: featuredOn.slice(0, 15)
    };
  });
}

// Home feed (resilient with zero infinite spinner guarantee)
const homeFeedCache = { data: null, expireAt: 0 };

async function getHomeFeed() {
  if (homeFeedCache.data && homeFeedCache.expireAt > Date.now()) {
    return homeFeedCache.data;
  }
  try {
    const feed = await executeMusicAction(async (yt) => yt.music.getHomeFeed());
    const sections = [];

    const rawSections = feed.sections || feed.contents || [];
    for (const sec of rawSections) {
      const title = sec.title?.text || sec.header?.title?.text || '';
      if (!title) continue;

      const items = [];
      const rawItems = sec.contents || sec.items || [];
      for (const item of rawItems) {
        if (!item) continue;
        const pageType = item.endpoint?.payload?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
        const browseId = item.endpoint?.payload?.browseId || item.id || '';

        if (pageType.includes('PLAYLIST') || browseId.startsWith('VL') || browseId.startsWith('PL')) {
          const pl = formatPlaylistItem(item);
          if (pl) {
            pl.itemType = 'playlist';
            items.push(pl);
          }
        } else if (pageType.includes('ARTIST') || browseId.startsWith('UC')) {
          const ar = formatArtistItem(item);
          if (ar) {
            ar.itemType = 'artist';
            items.push(ar);
          }
        } else if (pageType.includes('ALBUM') || browseId.startsWith('MPRE')) {
          const alb = formatAlbumItem(item);
          if (alb) {
            alb.itemType = 'album';
            items.push(alb);
          }
        } else {
          const song = formatSongItem(item);
          if (song && song.id) {
            song.itemType = 'song';
            items.push(song);
          } else {
            // Check if generic item is playlist or artist
            const maybePl = formatPlaylistItem(item);
            if (maybePl && maybePl.id) {
              maybePl.itemType = 'playlist';
              items.push(maybePl);
            }
          }
        }
      }

      if (items.length > 0) {
        const isPl = items.every(x => x.itemType === 'playlist') || /playlist|community/i.test(title);
        const isAr = items.every(x => x.itemType === 'artist') || /artist/i.test(title);
        const isAlb = items.every(x => x.itemType === 'album') || /album/i.test(title);
        const sectionType = isPl ? 'playlist' : (isAr ? 'artist' : (isAlb ? 'album' : 'song'));
        sections.push({ title, items, sectionType });
      }
    }

    // Ensure "From the Community" community playlists section exists
    const hasCommunity = sections.some(s => /community|playlists/i.test(s.title));
    if (!hasCommunity) {
      try {
        const commPls = await executeMusicAction(async (yt) => {
          const res = await yt.music.search('Trending Community Playlists', { type: 'playlist' });
          const raw = res.playlists?.contents || res.contents || [];
          return raw.map(formatPlaylistItem).filter(Boolean);
        });
        if (commPls && commPls.length > 0) {
          sections.push({
            title: 'From the Community',
            sectionType: 'playlist',
            items: commPls.slice(0, 10).map(p => ({ ...p, itemType: 'playlist' }))
          });
        }
      } catch (_) {}
    }

    // Ensure "Recommended Artists" / Subscribed Artists section exists
    const hasArtists = sections.some(s => /artist/i.test(s.title));
    if (!hasArtists) {
      try {
        const topArtists = await executeMusicAction(async (yt) => {
          const res = await yt.music.search('Top Trending Global Artists', { type: 'artist' });
          const raw = res.artists?.contents || res.contents || [];
          return raw.map(formatArtistItem).filter(Boolean);
        });
        if (topArtists && topArtists.length > 0) {
          sections.push({
            title: 'Recommended Artists',
            sectionType: 'artist',
            items: topArtists.slice(0, 10).map(a => ({ ...a, itemType: 'artist' }))
          });
        }
      } catch (_) {}
    }

    if (sections.length > 0) {
      homeFeedCache.data = sections;
      homeFeedCache.expireAt = Date.now() + 3 * 60 * 1000;
      return sections;
    }
  } catch (err) {
    console.warn('Home feed fetch warning, generating fallback hits:', err.message);
  }

  // Guaranteed fallback so Home is NEVER blank or spinning
  const [trending, chill, commPls, topArtists] = await Promise.all([
    search('Top Trending Global Hits 2026', 'song').catch(() => []),
    search('Chill Acoustic Hits', 'song').catch(() => []),
    search('Community Playlists 2026', 'playlist').catch(() => []),
    search('Top Global Artists', 'artist').catch(() => [])
  ]);

  return [
    { title: 'Quick Picks', sectionType: 'song', items: (trending.length > 0 ? trending : []).slice(0, 20).map(s => ({ ...s, itemType: 'song' })) },
    { title: 'Trending Hits', sectionType: 'song', items: (chill.length > 0 ? chill : trending).slice(0, 15).map(s => ({ ...s, itemType: 'song' })) },
    { title: 'From the Community', sectionType: 'playlist', items: (commPls.length > 0 ? commPls : []).slice(0, 10).map(p => ({ ...p, itemType: 'playlist' })) },
    { title: 'Recommended Artists', sectionType: 'artist', items: (topArtists.length > 0 ? topArtists : []).slice(0, 10).map(a => ({ ...a, itemType: 'artist' })) }
  ];
}

async function getExploreCategories() {
  return [
    { title: 'Chill & Relax', query: 'Chill Acoustic Vibes Songs', color: '#06D6A0' },
    { title: 'Workout Energy', query: 'Gym Workout Motivation Music', color: '#E63946' },
    { title: 'Focus & Study', query: 'Deep Focus Ambient Study Music', color: '#457B9D' },
    { title: 'Party & Dance', query: 'EDM Club Party Dance Hits', color: '#9B5DE5' },
    { title: 'Rock & Metal', query: 'Classic Rock Alternative Metal Hits', color: '#D00000' },
    { title: 'Hip-Hop & Rap', query: 'Hip Hop Rap Hits', color: '#F77F00' },
    { title: 'Pop & Viral', query: 'Top Pop Viral Music', color: '#00BBF9' },
    { title: 'Romance & Love', query: 'Romantic Love Songs Acoustic', color: '#F15BB5' },
    { title: 'Sleep & Night', query: 'Deep Sleep Calm Night Waves', color: '#1D3557' },
    { title: 'Indie & Alt', query: 'Indie Folk Rock Vibes', color: '#2A9D8F' }
  ];
}

async function getAccountProfile() {
  const saved = loadSavedSession();
  if (saved.profile && saved.profile.isLoggedIn) {
    return saved.profile;
  }

  if (!(currentCookie || saved.cookie)) {
    return { isLoggedIn: false };
  }

  if (!accountProfileInflight) {
    accountProfileInflight = (async () => {
      try {
        const yt = await getInnertube();
        try {
          const info = await yt.account.getInfo();
          if (info && (info.name || info.email)) {
            const prof = {
              isLoggedIn: true,
              name: info.name || 'YouTube User',
              email: info.email || '',
              avatar: info.thumbnails?.[0]?.url || 'assets/icon.png'
            };
            saveSession({ profile: prof });
            return prof;
          }
        } catch (_) {}

        return {
          isLoggedIn: true,
          name: 'Connected YouTube User',
          email: '',
          avatar: 'assets/icon.png'
        };
      } catch (err) {
        console.warn('Account profile lookup note:', err.message);
        return { isLoggedIn: false };
      }
    })().finally(() => {
      accountProfileInflight = null;
    });
  }

  return await accountProfileInflight;
}

async function getLibrary() {
  const saved = loadSavedSession();
  const hasCookie = Boolean(currentCookie || saved.cookie);
  const hasOAuth = Boolean(saved.credentials && (saved.credentials.access_token || saved.credentials.refresh_token));

  if (!hasCookie && !hasOAuth) {
    return { playlists: [], likedSongs: [] };
  }

  if (libraryCache.data && (Date.now() - libraryCache.fetchedAt) < 8000) {
    return libraryCache.data;
  }

  if (libraryInflightPromise) {
    return await libraryInflightPromise;
  }

  const EXCLUDED_SYSTEM_IDS = new Set(['LM', 'VLLM', 'LL', 'VLLL', 'WL', 'VLWL', 'SE', 'VLSE']);

  libraryInflightPromise = (async () => {
    try {
      const yt = await getInnertube();
      let likedSongs = [];
      const playlistsMap = new Map();

      const addPlaylist = (pl) => {
        if (!pl || !pl.id) return;
        const cleanId = pl.id.startsWith('VL') ? pl.id.slice(2) : pl.id;
        if (!cleanId || EXCLUDED_SYSTEM_IDS.has(cleanId) || EXCLUDED_SYSTEM_IDS.has(pl.id)) return;
        if (!playlistsMap.has(cleanId)) {
          playlistsMap.set(cleanId, { ...pl, id: cleanId });
        }
      };

      if (hasCookie) {
        try {
          const liked = await yt.music.getPlaylist('LM');
          let rawLiked = [...(liked.items || liked.contents || [])];
          let page = liked;
          let continuationCount = 0;
          while (page && page.has_continuation && continuationCount < 50) {
            try {
              page = await page.getContinuation();
              const nextBatch = page.items || page.contents || [];
              if (nextBatch.length === 0) break;
              rawLiked.push(...nextBatch);
              continuationCount++;
            } catch (_) {
              break;
            }
          }
          likedSongs = rawLiked.map(item => formatSongItem(item)).filter(Boolean);
        } catch (e) {
          console.warn('Liked songs fetch info:', e.message);
        }

        try {
          const lib = await yt.music.getLibrary();
          const raw = lib.playlists?.contents || lib.playlists || lib.sections?.[0]?.contents || [];
          for (const p of raw) {
            addPlaylist(formatPlaylistItem(p));
          }
        } catch (e) {
          console.warn('YouTube Music library playlists fetch note:', e.message);
        }

        if (playlistsMap.size === 0) {
          try {
            const mainLib = await yt.getLibrary();
            const raw = mainLib.playlists?.contents || mainLib.playlists || [];
            for (const p of raw) {
              addPlaylist(formatPlaylistItem(p));
            }
          } catch (e) {
            console.warn('Main YouTube library playlists fetch note:', e.message);
          }
        }
      }

      // OAuth TV Device Auth (or fallback): fetch via client 'TV' which accepts TV OAuth credentials cleanly
      if (!hasCookie || playlistsMap.size === 0) {
        for (const browseId of ['FEmusic_liked_playlists', 'FElibrary', 'FEplaylist_aggregation']) {
          try {
            const tvRes = await yt.actions.execute('/browse', { browseId, client: 'TV' });
            const tiles = collectNodesByKey(tvRes.data, 'tileRenderer');
            for (const t of tiles) {
              addPlaylist(parseTvPlaylistTile(t));
            }
          } catch (e) {
            console.warn(`TV ${browseId} fetch note:`, e.message);
          }
        }
      }

      if ((!hasCookie || likedSongs.length === 0) && yt?.session?.logged_in) {
        try {
          const vllmPl = await fetchTvPlaylistBrowse(yt, 'VLLM', 20);
          if (vllmPl && Array.isArray(vllmPl.tracks) && vllmPl.tracks.length > 0) {
            likedSongs = vllmPl.tracks;
          }
        } catch (e) {
          console.warn('TV Liked Music (VLLM) fetch note:', e.message);
        }
      }

      const result = { playlists: Array.from(playlistsMap.values()), likedSongs };
      libraryCache = { data: result, fetchedAt: Date.now() };
      return result;
    } catch (err) {
      console.error('Error fetching library:', err.message);
      return { playlists: [], likedSongs: [] };
    }
  })().finally(() => {
    libraryInflightPromise = null;
  });

  return await libraryInflightPromise;
}

async function executeCloudPlaylistRequest(yt, apiPath, body) {
  const saved = loadSavedSession();
  const isOAuthOnly = !currentCookie && !saved.cookie && Boolean(saved.credentials?.access_token);
  const payload = isOAuthOnly ? { ...body, client: 'TV' } : body;
  return await yt.actions.execute(apiPath, payload);
}

async function createOnlinePlaylist(title, videoIds = [], privacyStatus = 'PRIVATE', description = '') {
  const saved = loadSavedSession();
  const hasAuth = Boolean(currentCookie || saved.cookie || saved.credentials?.access_token);
  if (!hasAuth) {
    return { success: false, error: 'Please sign in to Google / YouTube Music first.' };
  }
  const yt = await getInnertube();
  if (!yt?.session?.logged_in && !currentCookie && !saved.cookie) {
    return { success: false, error: 'Session is not authenticated.' };
  }

  const cleanIds = (Array.isArray(videoIds) ? videoIds : []).map(id => String(id || '').trim()).filter(Boolean);
  const initialBatch = cleanIds.slice(0, 50);
  const remaining = cleanIds.slice(50);

  const reqBody = {
    title: String(title || 'OpenTune Playlist').trim(),
    privacyStatus: privacyStatus || 'PRIVATE'
  };
  if (description) reqBody.description = String(description);
  if (initialBatch.length > 0) reqBody.videoIds = initialBatch;

  const res = await executeCloudPlaylistRequest(yt, '/playlist/create', reqBody);
  const playlistId = res.data?.playlistId || '';
  if (!playlistId) {
    return { success: false, error: 'YouTube did not return a playlist ID.' };
  }

  if (remaining.length > 0) {
    await addTracksToOnlinePlaylist(playlistId, remaining);
  }

  return { success: true, playlistId };
}

async function addTracksToOnlinePlaylist(playlistId, videoIds = []) {
  const cleanPlId = String(playlistId || '').replace(/^VL/, '').trim();
  playlistCache.delete(cleanPlId);
  const cleanIds = (Array.isArray(videoIds) ? videoIds : []).map(id => String(id || '').trim()).filter(Boolean);
  if (!cleanPlId || cleanIds.length === 0) {
    return { success: false, error: 'Missing playlistId or videoIds.' };
  }

  const yt = await getInnertube();
  for (let i = 0; i < cleanIds.length; i += 50) {
    const chunk = cleanIds.slice(i, i + 50);
    const res = await executeCloudPlaylistRequest(yt, '/browse/edit_playlist', {
      playlistId: cleanPlId,
      actions: chunk.map(id => ({ action: 'ACTION_ADD_VIDEO', addedVideoId: id }))
    });
    const st = res?.data?.status;
    if (st && st !== 'STATUS_SUCCEEDED') {
      return { success: false, error: `YouTube playlist edit failed (${st})` };
    }
  }
  playlistCache.delete(cleanPlId);
  return { success: true, playlistId: cleanPlId, added: cleanIds.length };
}

async function removeTracksFromOnlinePlaylist(playlistId, videoIds = [], setVideoIds = []) {
  const cleanPlId = String(playlistId || '').replace(/^VL/, '').trim();
  if (!cleanPlId) return { success: false, error: 'Missing playlistId.' };
  playlistCache.delete(cleanPlId);

  let targetSetIds = (Array.isArray(setVideoIds) ? setVideoIds : []).map(s => String(s || '').trim()).filter(Boolean);
  const cleanVids = (Array.isArray(videoIds) ? videoIds : []).map(id => String(id || '').trim()).filter(Boolean);

  if (targetSetIds.length === 0 && cleanVids.length > 0) {
    const remotePl = await getPlaylist(`VL${cleanPlId}`, { forceRefresh: true });
    const remainingCounts = new Map();
    for (const vid of cleanVids) {
      remainingCounts.set(vid, (remainingCounts.get(vid) || 0) + 1);
    }
    targetSetIds = [];
    for (const t of (remotePl?.tracks || [])) {
      const rem = remainingCounts.get(t.id) || 0;
      if (rem > 0 && t.setVideoId) {
        targetSetIds.push(t.setVideoId);
        remainingCounts.set(t.id, rem - 1);
      }
    }
  }

  if (targetSetIds.length === 0) {
    return { success: false, error: 'Matching track setVideoId not found on remote playlist.' };
  }

  const yt = await getInnertube();
  for (let i = 0; i < targetSetIds.length; i += 50) {
    const chunk = targetSetIds.slice(i, i + 50);
    await executeCloudPlaylistRequest(yt, '/browse/edit_playlist', {
      playlistId: cleanPlId,
      actions: chunk.map(sid => ({ action: 'ACTION_REMOVE_VIDEO', setVideoId: sid }))
    });
  }
  playlistCache.delete(cleanPlId);
  return { success: true, playlistId: cleanPlId, removed: targetSetIds.length };
}

async function getUpNext(videoId) {
  try {
    return await executeMusicAction(async (yt) => {
      const next = await yt.music.getUpNext(videoId);
      const items = [];
      const raw = Array.isArray(next) ? next : (next.contents || []);
      for (const item of raw) {
        const song = formatSongItem(item);
        if (song) items.push(song);
      }
      return items;
    });
  } catch (err) {
    console.warn('getUpNext error:', err.message);
    return [];
  }
}

async function getExploreData() {
  try {
    return await executeMusicAction(async (yt) => {
      const explore = await yt.music.getExplore();
      const result = {
        trending: [],
        newReleases: [],
        moods: []
      };

      for (const sec of explore.sections || []) {
        const title = ((sec.header ? sec.header.title.text : sec.title?.text) || '').toLowerCase();
        const rawItems = sec.contents || sec.items || [];

        if (title.includes('trending') || title.includes('videos') || title.includes('charts')) {
          for (const item of rawItems) {
            const song = formatSongItem(item);
            if (song) result.trending.push(song);
          }
        } else if (title.includes('new') || title.includes('album') || title.includes('single')) {
          for (const item of rawItems) {
            const alb = formatAlbumItem(item);
            if (alb) result.newReleases.push(alb);
          }
        } else if (title.includes('mood') || title.includes('genre')) {
          for (const item of rawItems) {
            if (item.title?.text) {
              result.moods.push({
                title: item.title.text,
                query: `${item.title.text} playlist`,
                color: item.color || '#ED5564'
              });
            }
          }
        }
      }

      if (result.trending.length === 0) {
        result.trending = (await search('Trending Global Hits 2026', 'song')).slice(0, 20);
      }
      if (result.newReleases.length === 0) {
        result.newReleases = (await search('New Music Releases 2026', 'album')).slice(0, 15);
      }
      if (result.moods.length === 0) {
        result.moods = await getExploreCategories();
      }

      return result;
    });
  } catch (err) {
    console.warn('Explore fetch fallback:', err.message);
    const [trending, newReleases] = await Promise.all([
      search('Top Trending Global Hits 2026', 'song').catch(() => []),
      search('New Music Releases 2026', 'album').catch(() => [])
    ]);

    return {
      trending: trending.slice(0, 20),
      newReleases: newReleases.slice(0, 15),
      moods: await getExploreCategories()
    };
  }
}

// Track Details (Release Date, Views, Likes, Dislikes, Description, High-Res Album Cover)
async function getTrackDetails(videoId, meta = {}) {
  if (!videoId) throw new Error('Video ID is required');
  let basic = null;
  let dislikeData = null;
  let albumCover = null;

  // Run basic info and dislike stats in parallel for instant response
  await Promise.allSettled([
    executeMusicAction(async (yt) => {
      const info = await yt.getBasicInfo(videoId);
      return {
        title: info.basic_info.title || '',
        author: cleanArtistName(info.basic_info.author || ''),
        channelId: info.basic_info.channel_id || '',
        views: Number(info.basic_info.view_count) || 0,
        likes: Number(info.basic_info.like_count) || 0,
        uploadDate: info.basic_info.upload_date || '',
        description: info.basic_info.short_description || '',
        isLive: info.basic_info.is_live || false,
        keywords: info.basic_info.keywords || []
      };
    }).then(res => { basic = res; }).catch(err => {
      console.warn('getBasicInfo notice:', err.message);
    }),
    fetch(`https://returnyoutubedislikeapi.com/votes?videoId=${encodeURIComponent(videoId)}`, {
      signal: AbortSignal.timeout(3000)
    }).then(r => r.ok ? r.json() : null).then(data => {
      if (data) dislikeData = data;
    }).catch(e => {
      console.warn('Return YouTube Dislike API notice:', e.message);
    })
  ]);

  // 1. If meta already provides an official Google CDN square cover, upgrade to 1200
  if (meta.thumbnail && (meta.thumbnail.includes('googleusercontent.com') || meta.thumbnail.includes('ggpht.com'))) {
    albumCover = upgradeThumbnail(meta.thumbnail, 1200);
  } else if (!meta.forStatsOnly) {
    // 2. Search YouTube Music for the official song release to extract pure 1:1 square artwork
    try {
      const qTitle = meta.title || basic?.title || '';
      const qArtist = meta.artist || basic?.author || '';
      if (qTitle) {
        const query = (qTitle + ' ' + (qArtist || '')).trim();
        const songResults = await search(query, 'song');
        const match = (songResults || []).find(r => r.thumbnail && (r.thumbnail.includes('googleusercontent.com') || r.thumbnail.includes('ggpht.com'))) || songResults?.[0];
        if (match?.thumbnail) {
          albumCover = upgradeThumbnail(match.thumbnail, 1200);
        }
      }
    } catch (_) {}
  }

  // 3. Fallback to upgraded thumbnail if no official square cover found
  if (!albumCover) {
    if (meta.thumbnail) {
      albumCover = upgradeThumbnail(meta.thumbnail, 1200);
    } else if (videoId) {
      albumCover = `https://i.ytimg.com/vi/${videoId}/maxresdefault.jpg`;
    }
  }

  return {
    videoId,
    title: basic?.title || '',
    author: basic?.author || '',
    channelId: basic?.channelId || '',
    views: Number(basic?.views) || Number(dislikeData?.viewCount) || 0,
    likes: Number(basic?.likes) || Number(dislikeData?.likes) || 0,
    dislikes: dislikeData?.dislikes || 0,
    rating: dislikeData?.rating ? Number(dislikeData.rating.toFixed(2)) : null,
    uploadDate: basic?.uploadDate || dislikeData?.dateCreated || '',
    description: basic?.description || '',
    keywords: basic?.keywords || [],
    albumCover: albumCover || null
  };
}

// Track Comments (Read & Post)
const commentsSessionCache = new Map();

function formatCommentItems(contents = []) {
  const out = [];
  for (const item of (contents || [])) {
    const c = item?.comment || item?.comment_view;
    if (!c) continue;
    out.push({
      id: c.comment_id || '',
      author: c.author?.name || c.author_text || 'Anonymous',
      authorAvatar: c.author?.thumbnails?.[0]?.url || c.author?.avatar_thumbnail_url || 'assets/icon.png',
      channelId: c.author?.id || '',
      text: c.content?.text || c.content_text || '',
      publishedTime: c.published_time || '',
      likeCount: c.like_count || '0',
      isPinned: Boolean(c.is_pinned),
      isHearted: Boolean(c.is_hearted)
    });
  }
  return out;
}

async function tryFetchComments(yt, id) {
  if (!id) return null;
  try {
    const commentsObj = await yt.getComments(id);
    const list = formatCommentItems(commentsObj?.contents);
    return { commentsObj, list };
  } catch (err) {
    console.warn(`tryFetchComments(${id}) notice:`, err.message);
    return null;
  }
}

function buildMusicCommentHeaders(cookieStr = '', origin = 'https://music.youtube.com', clientName = '67', clientVersion = '1.20241127.01.00') {
  const headers = {
    'Content-Type': 'application/json',
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Origin': origin,
    'Referer': `${origin}/`,
    'X-YouTube-Client-Name': clientName,
    'X-YouTube-Client-Version': clientVersion
  };
  if (cookieStr) {
    headers['Cookie'] = cookieStr;
    headers['X-Goog-AuthUser'] = '0';
    const sapisidMatch = cookieStr.match(/(?:__Secure-3PAPISID|SAPISID)=([^;\s]+)/);
    if (sapisidMatch) {
      const ts = Math.floor(Date.now() / 1000);
      const hash = crypto.createHash('sha1').update(`${ts} ${sapisidMatch[1]} ${origin}`).digest('hex');
      headers['Authorization'] = `SAPISIDHASH ${ts}_${hash}`;
    }
  }
  return headers;
}

async function fetchWebNextJson(bodyObj, cookieStr = '', timeoutMs = 7000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch('https://www.youtube.com/youtubei/v1/next?prettyPrint=false', {
      method: 'POST',
      headers: buildMusicCommentHeaders(cookieStr, 'https://www.youtube.com', '1', '2.20241126.01.00'),
      body: JSON.stringify({
        context: { client: { clientName: 'WEB', clientVersion: '2.20241126.01.00', hl: 'en', gl: 'US' } },
        ...bodyObj
      }),
      signal: controller.signal
    });
    if (!res.ok) return null;
    return await res.json();
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function fetchWebCommentsContext(videoId, cookieStr = '') {
  if (!videoId) return null;
  const watchData = await fetchWebNextJson({ videoId }, cookieStr, 6000);
  if (!watchData) return null;

  const panels = watchData?.engagementPanels || [];
  let commentsToken = '';
  for (const p of panels) {
    const panel = p?.engagementPanelSectionListRenderer;
    const panelId = panel?.panelIdentifier || '';
    if (panelId.includes('comment')) {
      commentsToken = findDeepKey(panel, 'token') || '';
      if (commentsToken) break;
    }
  }
  if (!commentsToken) return null;

  const pageData = await fetchWebNextJson({ continuation: commentsToken }, cookieStr, 7000);
  if (!pageData) return null;

  const items = findDeepKey(pageData, 'continuationItems') || [];
  let createCommentParams = findDeepKey(pageData, 'createCommentParams') || '';
  let totalCount = '0';
  const comments = [];
  const mutations = pageData?.frameworkUpdates?.entityBatchUpdate?.mutations || [];
  const entitiesByKey = new Map();
  for (const m of mutations) {
    if (m?.entityKey && m?.payload) entitiesByKey.set(m.entityKey, m.payload);
  }

  for (const item of items) {
    const header = item?.commentsHeaderRenderer;
    if (header) {
      const runs = header?.countText?.runs;
      if (Array.isArray(runs)) totalCount = runs.map(r => r.text || '').join('').trim() || totalCount;
      else if (header?.commentsCount?.simpleText) totalCount = header.commentsCount.simpleText;
      createCommentParams = findDeepKey(header?.createRenderer, 'createCommentParams') || createCommentParams;
      continue;
    }
    const thread = item?.commentThreadRenderer;
    if (!thread) continue;
    const vm = thread?.commentViewModel?.commentViewModel;
    if (vm?.commentKey) {
      const payload = entitiesByKey.get(vm.commentKey)?.commentEntityPayload;
      if (payload) {
        const props = payload.properties || {};
        const author = payload.author || {};
        const toolbar = payload.toolbar || {};
        const text = props.content?.content || '';
        if (text) {
          comments.push({
            id: props.commentId || '',
            author: author.displayName || 'YouTube User',
            authorAvatar: author.avatarThumbnailUrl || 'assets/icon.png',
            channelId: author.channelId || '',
            text,
            publishedTime: props.publishedTime || '',
            likeCount: toolbar.likeCountNotliked || toolbar.likeCountA11y || '0',
            isPinned: Boolean(thread?.renderingPriority === 'RENDERING_PRIORITY_PINNED_COMMENT'),
            isHearted: Boolean(toolbar.heartActiveTooltip)
          });
        }
      }
    }
  }

  return { videoId, totalCount: totalCount || String(comments.length), comments, createCommentParams };
}

function findDeepKey(obj, targetKey, depth = 0) {
  if (!obj || typeof obj !== 'object' || depth > 14) return null;
  if (Object.prototype.hasOwnProperty.call(obj, targetKey) && obj[targetKey] !== undefined && obj[targetKey] !== null) {
    return obj[targetKey];
  }
  if (Array.isArray(obj)) {
    for (const item of obj) {
      const found = findDeepKey(item, targetKey, depth + 1);
      if (found !== null) return found;
    }
    return null;
  }
  for (const val of Object.values(obj)) {
    if (val && typeof val === 'object') {
      const found = findDeepKey(val, targetKey, depth + 1);
      if (found !== null) return found;
    }
  }
  return null;
}

async function fetchMusicNextJson(bodyObj, cookieStr = '', timeoutMs = 6000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch('https://music.youtube.com/youtubei/v1/next?prettyPrint=false', {
      method: 'POST',
      headers: buildMusicCommentHeaders(cookieStr),
      body: JSON.stringify({
        context: { client: { clientName: 'WEB_REMIX', clientVersion: '1.20241127.01.00', hl: 'en', gl: 'US' } },
        ...bodyObj
      }),
      signal: controller.signal
    });
    if (!res.ok) return null;
    return await res.json();
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function fetchMusicCommentsContext(videoId, cookieStr = '') {
  if (!videoId) return null;
  const watchData = await fetchMusicNextJson({ videoId, isAudioOnly: true }, cookieStr, 5000);
  if (!watchData) return null;

  const tabs = watchData?.contents?.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs || [];
  let commentsToken = '';
  for (const t of tabs) {
    const tr = t?.tabRenderer;
    const ep = tr?.endpoint?.browseEndpoint?.browseId || '';
    const title = String(tr?.title || '').toLowerCase();
    if (title.includes('comment') || ep.includes('comment')) {
      commentsToken = findDeepKey(tr, 'token') || findDeepKey(tr, 'continuation') || '';
      if (commentsToken) break;
    }
  }
  if (!commentsToken) return null;

  const pageData = await fetchMusicNextJson({ continuation: commentsToken }, cookieStr, 6000);
  if (!pageData) return null;

  const items = findDeepKey(pageData, 'continuationItems') || [];
  let createCommentParams = '';
  let totalCount = '0';
  const comments = [];
  const mutations = pageData?.frameworkUpdates?.entityBatchUpdate?.mutations || [];
  const entitiesByKey = new Map();
  for (const m of mutations) {
    if (m?.entityKey && m?.payload) entitiesByKey.set(m.entityKey, m.payload);
  }

  for (const item of items) {
    const header = item?.commentsHeaderRenderer;
    if (header) {
      const runs = header?.countText?.runs;
      if (Array.isArray(runs)) totalCount = runs.map(r => r.text || '').join('').trim() || totalCount;
      else if (header?.commentsCount?.simpleText) totalCount = header.commentsCount.simpleText;
      createCommentParams = findDeepKey(header?.createRenderer, 'createCommentParams') || createCommentParams;
      continue;
    }
    const thread = item?.commentThreadRenderer;
    if (!thread) continue;
    const vm = thread?.commentViewModel?.commentViewModel;
    if (vm?.commentKey) {
      const payload = entitiesByKey.get(vm.commentKey)?.commentEntityPayload;
      if (payload) {
        const props = payload.properties || {};
        const author = payload.author || {};
        const toolbar = payload.toolbar || {};
        const text = props.content?.content || '';
        if (text) {
          comments.push({
            id: props.commentId || '',
            author: author.displayName || 'YouTube User',
            authorAvatar: author.avatarThumbnailUrl || 'assets/icon.png',
            channelId: author.channelId || '',
            text,
            publishedTime: props.publishedTime || '',
            likeCount: toolbar.likeCountNotliked || toolbar.likeCountA11y || '0',
            isPinned: Boolean(thread?.renderingPriority === 'RENDERING_PRIORITY_PINNED_COMMENT'),
            isHearted: Boolean(toolbar.heartActiveTooltip)
          });
        }
      }
    }
  }

  return { videoId, totalCount: totalCount || String(comments.length), comments, createCommentParams };
}

async function getTrackComments(payload) {
  const videoId = (typeof payload === 'object' && payload !== null) ? String(payload.id || payload.videoId || '').trim() : String(payload || '').trim();
  const knownOfficialId = (typeof payload === 'object' && payload !== null && payload.resolvedVideoId) ? String(payload.resolvedVideoId).trim() : '';
  const title = (typeof payload === 'object' && payload !== null && payload.title) ? String(payload.title).trim() : '';
  const artist = (typeof payload === 'object' && payload !== null && payload.artist) ? String(payload.artist).trim() : '';
  const preferOfficialVideo = Boolean(typeof payload === 'object' && payload !== null && payload.preferOfficialVideo);

  if (!videoId) throw new Error('Video ID is required');
  try {
    const yt = await getGuestInnertube();
    const saved = loadSavedSession();
    const cookieStr = currentCookie || saved.cookie || '';

    // Run official video resolution in parallel if not already known, instead of blocking 4s before first fetch
    const officialPromise = (!knownOfficialId && title)
      ? Promise.race([
          findOfficialMusicVideo(videoId, title, artist).catch(() => ''),
          new Promise((resolve) => setTimeout(() => resolve(''), 3500))
        ])
      : Promise.resolve(knownOfficialId);

    const firstId = (preferOfficialVideo && knownOfficialId) ? knownOfficialId : videoId;
    const firstFetchPromise = Promise.race([
      tryFetchComments(yt, firstId),
      new Promise((resolve) => setTimeout(() => resolve(null), 5000))
    ]);

    const [firstFetched, officialId] = await Promise.all([firstFetchPromise, officialPromise]);

    let targetId = firstId;
    let bestResult = (firstFetched && firstFetched.list.length > 0) ? firstFetched : null;

    if (!bestResult) {
      const candidates = [];
      if (preferOfficialVideo && officialId) {
        if (officialId !== firstId) candidates.push(officialId);
        if (videoId !== firstId) candidates.push(videoId);
      } else {
        if (officialId && officialId !== firstId) candidates.push(officialId);
      }
      for (const candId of candidates) {
        const fetched = await Promise.race([
          tryFetchComments(yt, candId),
          new Promise((resolve) => setTimeout(() => resolve(null), 5000))
        ]);
        if (fetched && fetched.list.length > 0) {
          bestResult = fetched;
          targetId = candId;
          break;
        }
      }
    }

    if (bestResult) {
      const commentsObj = bestResult.commentsObj;
      const list = [...bestResult.list];
      const totalCount = commentsObj?.header?.count?.text || commentsObj?.header?.comments_count?.text || String(list.length);
      if (commentsObj) {
        commentsSessionCache.set(targetId, { commentsObj, totalCount });
      }
      return {
        videoId: targetId,
        totalCount,
        comments: list,
        hasMore: Boolean(commentsObj?.has_continuation)
      };
    }

    // Fallback: query music.youtube.com & www.youtube.com /youtubei/v1/next directly
    const fallbackIds = Array.from(new Set([officialId, videoId].filter(Boolean)));
    for (const candId of fallbackIds) {
      const direct = await fetchMusicCommentsContext(candId, cookieStr);
      if (direct && direct.comments.length > 0) {
        return {
          videoId: candId,
          totalCount: direct.totalCount,
          comments: direct.comments,
          hasMore: false
        };
      }
      const webDirect = await fetchWebCommentsContext(candId, cookieStr);
      if (webDirect && webDirect.comments.length > 0) {
        return {
          videoId: candId,
          totalCount: webDirect.totalCount,
          comments: webDirect.comments,
          hasMore: false
        };
      }
    }

    return { videoId: officialId || videoId, totalCount: '0', comments: [], hasMore: false };
  } catch (err) {
    console.warn('getTrackComments notice:', err.message);
    return { videoId, totalCount: '0', comments: [], hasMore: false };
  }
}

async function getMoreTrackComments(videoId) {
  const targetId = String(videoId || '').trim();
  if (!targetId || !commentsSessionCache.has(targetId)) {
    return { videoId: targetId, comments: [], hasMore: false };
  }
  try {
    const entry = commentsSessionCache.get(targetId);
    let commentsObj = entry.commentsObj;
    if (!commentsObj?.has_continuation) {
      return { videoId: targetId, comments: [], hasMore: false };
    }
    const batch = [];
    let pages = 0;
    while (commentsObj?.has_continuation && pages < 3) {
      commentsObj = await commentsObj.getContinuation();
      const more = formatCommentItems(commentsObj?.contents);
      if (!more.length) break;
      batch.push(...more);
      pages++;
    }
    entry.commentsObj = commentsObj;
    return {
      videoId: targetId,
      comments: batch,
      hasMore: Boolean(commentsObj?.has_continuation)
    };
  } catch (err) {
    console.warn('getMoreTrackComments notice:', err.message);
    return { videoId: targetId, comments: [], hasMore: false };
  }
}

async function postMusicCommentDirect(videoId, text, cookieStr) {
  if (!cookieStr || !videoId || !text) return null;
  let useWeb = false;
  let ctx = await fetchWebCommentsContext(videoId, cookieStr);
  if (ctx?.createCommentParams) {
    useWeb = true;
  } else {
    ctx = await fetchMusicCommentsContext(videoId, cookieStr);
  }
  const createCommentParams = ctx?.createCommentParams || '';
  if (!createCommentParams) return null;

  const endpoint = useWeb
    ? 'https://www.youtube.com/youtubei/v1/comment/create_comment?prettyPrint=false'
    : 'https://music.youtube.com/youtubei/v1/comment/create_comment?prettyPrint=false';
  const headers = useWeb
    ? buildMusicCommentHeaders(cookieStr, 'https://www.youtube.com', '1', '2.20241126.01.00')
    : buildMusicCommentHeaders(cookieStr);
  const client = useWeb
    ? { clientName: 'WEB', clientVersion: '2.20241126.01.00', hl: 'en', gl: 'US' }
    : { clientName: 'WEB_REMIX', clientVersion: '1.20241127.01.00', hl: 'en', gl: 'US' };

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 8000);
  try {
    const res = await fetch(endpoint, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        context: { client },
        createCommentParams,
        commentText: text
      }),
      signal: controller.signal
    });
    const data = await res.json().catch(() => null);
    if (!res.ok || data?.error) {
      throw new Error(data?.error?.message || `HTTP ${res.status}`);
    }
    return { success: true, comment: data, videoId };
  } finally {
    clearTimeout(timer);
  }
}

async function postTrackComment(videoId, commentText, meta = {}) {
  if (!videoId || !commentText?.trim()) throw new Error('Video ID and comment text are required');
  const trimmedText = commentText.trim();
  const saved = loadSavedSession();
  const cookieStr = currentCookie || saved.cookie || '';
  const hasCookie = Boolean(cookieStr);

  // Primary path for Google WebView2 / Cookie sign-in: Rustle-style direct WEB_REMIX create_comment with SAPISIDHASH
  if (hasCookie) {
    const candidateIds = [videoId];
    if (meta?.title) {
      const officialId = await Promise.race([
        findOfficialMusicVideo(videoId, meta.title, meta.artist || '').catch(() => ''),
        new Promise((resolve) => setTimeout(() => resolve(''), 3500))
      ]);
      if (officialId && officialId !== videoId) candidateIds.push(officialId);
    }
    let lastDirectErr = null;
    for (const candId of candidateIds) {
      try {
        const directRes = await postMusicCommentDirect(candId, trimmedText, cookieStr);
        if (directRes?.success) return directRes;
      } catch (err) {
        lastDirectErr = err;
      }
    }
    if (lastDirectErr) {
      console.warn('postMusicCommentDirect notice:', lastDirectErr.message);
    }
  }

  return executeMusicAction(async (yt) => {
    const hasAuth = Boolean(hasCookie || saved.credentials?.access_token || yt?.session?.logged_in);
    if (!hasAuth) {
      throw new Error('Please sign in to Google / YouTube Music to post comments');
    }

    let targetId = videoId;
    let comments = null;
    try {
      comments = await yt.getComments(targetId);
    } catch (err) {
      if (meta?.title) {
        const officialId = await findOfficialMusicVideo(videoId, meta.title, meta.artist || '').catch(() => '');
        if (officialId && officialId !== targetId) {
          targetId = officialId;
          comments = await yt.getComments(targetId);
        } else {
          throw err;
        }
      } else {
        throw err;
      }
    }

    const button = comments?.header?.create_renderer?.submit_button;
    if (button && typeof comments.createComment === 'function') {
      const res = await comments.createComment(trimmedText);
      return { success: true, comment: res, videoId: targetId };
    }
    if (!hasCookie) {
      throw new Error('Posting comments requires YouTube cookie sign-in (use Embedded Window or Manual Cookie in Sign In)');
    }
    throw new Error('YouTube did not provide a comment submit button for this account/video');
  });
}

function parseViewCountNumber(viewsText) {
  const s = String(viewsText || '').toLowerCase().replace(/,/g, '').trim();
  const m = s.match(/([\d.]+)\s*([kmb])?/);
  if (!m) return 0;
  const num = parseFloat(m[1]);
  if (!Number.isFinite(num)) return 0;
  const suffix = m[2];
  if (suffix === 'b') return num * 1e9;
  if (suffix === 'm') return num * 1e6;
  if (suffix === 'k') return num * 1e3;
  return num;
}

function tokenizeForMatch(str) {
  const stop = new Set([
    'official', 'video', 'music', 'full', 'song', 'songs', 'hd', '4k', 'uhd',
    'ft', 'feat', 'featuring', 'audio', 'lyric', 'lyrics', 'lyrical', 'from',
    'latest', 'new', 'punjabi', 'hindi', 'bollywood', 'the', 'a', 'an', 'by'
  ]);
  return String(str || '')
    .toLowerCase()
    .replace(/['’`]/g, '')
    .replace(/[^a-z0-9\u0900-\u097f\u0a00-\u0a7f]+/g, ' ')
    .trim()
    .split(/\s+/)
    .filter(w => w.length > 0 && !stop.has(w));
}

function wordsApproximatelyMatch(a, b) {
  if (a === b) return true;
  if (a.length >= 4 && b.length >= 4) {
    if (a.startsWith(b) || b.startsWith(a)) return true;
    // Allow 1-2 char spelling variations like anmule vs anmulle, maan vs mann
    if (Math.abs(a.length - b.length) <= 2) {
      let i = 0, j = 0, diffs = 0;
      while (i < a.length && j < b.length) {
        if (a[i] === b[j]) { i++; j++; }
        else {
          diffs++;
          if (diffs > 2) return false;
          if (a.length > b.length) i++;
          else if (b.length > a.length) j++;
          else { i++; j++; }
        }
      }
      diffs += (a.length - i) + (b.length - j);
      return diffs <= 2;
    }
  }
  return false;
}

async function searchYouTubeVideosRaw(query) {
  try {
    const yt = await getGuestInnertube();
    const res = await yt.actions.execute('/search', { query, params: 'EgIQAQ%3D%3D' });
    const found = [];
    const walk = (obj) => {
      if (!obj || typeof obj !== 'object' || found.length >= 12) return;
      if (obj.shortsLockupViewModel) return;
      if (obj.videoRenderer && obj.videoRenderer.videoId) {
        const v = obj.videoRenderer;
        if (v.navigationEndpoint?.reelWatchEndpoint) return;
        found.push({
          id: v.videoId,
          title: v.title?.runs?.map(r => r.text).join('') || '',
          artist: v.ownerText?.runs?.map(r => r.text).join('') || '',
          views: v.viewCountText?.simpleText || '',
          duration: v.lengthText?.simpleText || ''
        });
        return;
      }
      if (obj.lockupViewModel && obj.lockupViewModel.contentId) {
        const l = obj.lockupViewModel;
        const meta = l.metadata?.lockupMetadataViewModel;
        const rows = meta?.metadata?.contentMetadataViewModel?.metadataRows || [];
        const parts = rows.flatMap(r => (r.metadataParts || []).map(p => p.text?.content).filter(Boolean));
        const viewsPart = parts.find(p => /^\d[\d.,]*\s*[KMB]?(?:\s+views)?$/i.test(p.trim())) || '';
        const avatarLabel = meta?.image?.decoratedAvatarViewModel?.rendererContext?.accessibilityContext?.label || '';
        const channelFromAvatar = avatarLabel.replace(/^Go to channel\s+/i, '').trim();
        const channelPart = channelFromAvatar || parts.find(p => p !== viewsPart && !/ago$/i.test(p) && p.length > 1) || '';
        found.push({
          id: l.contentId,
          title: meta?.title?.content || '',
          artist: channelPart,
          views: viewsPart,
          duration: ''
        });
        return;
      }
      if (Array.isArray(obj)) obj.forEach(walk);
      else Object.values(obj).forEach(walk);
    };
    walk(res?.data);
    return found;
  } catch (_) {
    return [];
  }
}

async function getSongOwnerMeta(videoId) {
  const id = String(videoId || '').trim();
  if (!id) return { label: '', durationSec: 0 };
  if (!getSongOwnerMeta._cache) getSongOwnerMeta._cache = new Map();
  if (getSongOwnerMeta._cache.has(id)) return getSongOwnerMeta._cache.get(id);

  let label = '';
  let durationSec = 0;
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2000);
    try {
      const res = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
          'Origin': 'https://www.youtube.com'
        },
        body: JSON.stringify({
          context: { client: { clientName: 'WEB', clientVersion: '2.20250101.00.00', hl: 'en', gl: 'US' } },
          videoId: id
        }),
        signal: controller.signal
      });
      if (res.ok) {
        const data = await res.json();
        durationSec = parseInt(data?.videoDetails?.lengthSeconds || '0', 10) || 0;
        const desc = String(data?.videoDetails?.shortDescription || '');
        const pMatch = desc.match(/(?:℗|©|\(P\)|\(C\))\s*(?:19|20)\d{2}\s+([^\r\n]+)/i);
        const provMatch = desc.match(/Provided to YouTube by\s+([^\r\n]+)/i);
        const raw = (pMatch?.[1] || provMatch?.[1] || '').trim();
        label = raw
          .replace(/\s*(?:Auto-generated by YouTube\.|under exclusive license.*|,\s*a division of.*)$/i, '')
          .replace(/[.]+$/, '')
          .trim();
      }
    } finally {
      clearTimeout(timer);
    }
  } catch (_) {}

  const out = { label, durationSec };
  getSongOwnerMeta._cache.set(id, out);
  return out;
}

async function findOfficialMusicVideo(videoId, title = '', artist = '') {
  const cleanTitle = String(title || '')
    .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
    .replace(/\s+[-|]\s+(?:from|feat\.?|ft\.?).*$/i, '')
    .replace(/\s+/g, ' ')
    .trim();
  const artistsList = String(artist || '').split(/[,&•]/).map(s => s.trim()).filter(Boolean);
  const cleanArtist = artistsList.slice(0, 2).join(' ').trim();
  const allArtistsText = artistsList.slice(0, 3).join(' ').trim();
  if (!cleanTitle) return videoId;

  const cacheKey = `${videoId || ''}|${cleanTitle.toLowerCase()}|${allArtistsText.toLowerCase()}`;
  if (!findOfficialMusicVideo._cache) findOfficialMusicVideo._cache = new Map();
  if (findOfficialMusicVideo._cache.has(cacheKey)) {
    return findOfficialMusicVideo._cache.get(cacheKey);
  }

  try {
    const [ownerMeta, rYtPlain, rYtOfficial, rPlain, rOfficial] = await Promise.all([
      getSongOwnerMeta(videoId).catch(() => ({ label: '', durationSec: 0 })),
      searchYouTubeVideosRaw(`${cleanTitle} ${cleanArtist}`.trim()),
      searchYouTubeVideosRaw(`${cleanTitle} ${cleanArtist} official video`.trim()),
      search(`${cleanTitle} ${cleanArtist}`.trim(), 'video'),
      search(`${cleanTitle} ${cleanArtist} official video`.trim(), 'video')
    ].map((p, i) => i === 0 ? p : Promise.allSettled([p]).then(a => a[0])));
    const ownerLabel = ownerMeta?.label || '';
    const songDurSec = ownerMeta?.durationSec || 0;
    const ownerLabelLower = String(ownerLabel || '').toLowerCase();
    const ownerTokens = tokenizeForMatch(ownerLabel || '');
    const merged = [];
    const byId = new Map();
    const pushMerged = (item) => {
      if (!item?.id) return;
      const existing = byId.get(item.id);
      if (!existing) {
        const copy = { ...item, extraOwners: [item.artist].filter(Boolean) };
        byId.set(item.id, copy);
        merged.push(copy);
      } else {
        if (item.artist && !existing.extraOwners.includes(item.artist)) {
          existing.extraOwners.push(item.artist);
        }
        if (!existing.views && item.views) existing.views = item.views;
        if (!existing.duration && item.duration) existing.duration = item.duration;
      }
    };
    for (const r of [rPlain, rOfficial, rYtPlain, rYtOfficial]) {
      if (r && r.status === 'fulfilled' && Array.isArray(r.value)) {
        for (const item of r.value) pushMerged(item);
      }
    }
    if (ownerLabel && !merged.some(item => {
      const a = `${item?.artist || ''} ${(item?.extraOwners || []).join(' ')}`.toLowerCase();
      return (ownerLabelLower && a.includes(ownerLabelLower)) || (ownerTokens.length > 0 && ownerTokens.every(ot => a.includes(ot)));
    })) {
      try {
        const labelHits = await searchYouTubeVideosRaw(`${cleanTitle} ${ownerLabel}`.trim());
        for (const item of (labelHits || [])) pushMerged(item);
      } catch (_) {}
    }

    if (merged.length > 0) {
      const titleLower = cleanTitle.toLowerCase();
      const artistLower = (artistsList[0] || '').toLowerCase();
      const stopWords = new Set(['ke', 'ki', 'ka', 'ko', 'se', 'me', 'mein', 'pe', 'par', 'hai', 'ho', 'the', 'of', 'in', 'to', 'on', 'at', 'is', 'a', 'an', 'and', 'or', 'by', 'for', 'with', 'from']);
      const allTitleTokens = tokenizeForMatch(cleanTitle);
      const titleTokens = allTitleTokens.filter(t => !stopWords.has(t));
      const effectiveTitleTokens = titleTokens.length > 0 ? titleTokens : allTitleTokens;
      const artistTokens = tokenizeForMatch(allArtistsText);
      const officialLabelRe = /t-series|wave music|speed records|white hill|zee music|sony music|yrf|yash raj|tips|times music|saga|vevo|desimusicfactory|geet mp3|jass records|crown records|humble music|brand b|shemaroo|saregama|eros|republic|atlantic|interscope|columbia|universal|warner|rca|capitol|def jam|virgin|monstercat|spinnin|one two records|official/;
      const badTitleRe = /audio only|official audio|topic|slowed|reverb|sped up|lofi|lo-fi|cover|remix|status|whatsapp|shorts|reaction|teaser|trailer|karaoke|instrumental|8d|16d|3d version|mashup|jukebox|full album|\.mp4|\.wmv|#viral|#trending|live performance|concert|unplugged|\bx\b/;
      const lyricOnlyRe = /\blyric(s|al)?\b/;

      let bestId = videoId;
      let bestScore = -999;

      for (let i = 0; i < Math.min(merged.length, 15); i++) {
        const item = merged[i];
        const t = String(item.title || '').toLowerCase();
        const a = `${item.artist || ''} ${(item.extraOwners || []).join(' ')}`.toLowerCase();
        const candTitleTokens = tokenizeForMatch(item.title);
        const itemArtistTokens = tokenizeForMatch(item.artist);
        const candAllTokens = tokenizeForMatch(`${item.title} ${item.artist}`);

        // Require genuine content-word title match so unrelated label hits never win
        let titleMatchCount = 0;
        for (const tw of effectiveTitleTokens) {
          if (candTitleTokens.some(cw => wordsApproximatelyMatch(tw, cw))) {
            titleMatchCount++;
          }
        }
        const titleRatio = effectiveTitleTokens.length > 0 ? (titleMatchCount / effectiveTitleTokens.length) : 0;
        if (effectiveTitleTokens.length >= 2 && titleRatio < 0.75) continue;
        if (effectiveTitleTokens.length === 1 && titleRatio < 1) continue;

        // Penalize extra unrelated words in candidate title (e.g. mashups like "Imran Khan Ft. Arun Singh - Imaginary Blue eyes")
        let extraTokens = 0;
        for (const cw of candTitleTokens) {
          const inTitle = effectiveTitleTokens.some(tw => wordsApproximatelyMatch(tw, cw));
          const inArtist = artistTokens.some(aw => wordsApproximatelyMatch(aw, cw));
          if (!inTitle && !inArtist) extraTokens++;
        }

        let artistOnChannel = false;
        if (artistTokens.length > 0) {
          artistOnChannel = artistTokens.some(aw => itemArtistTokens.some(cw => wordsApproximatelyMatch(aw, cw)))
            || (artistLower && a.includes(artistLower));
        }

        let artistMatchCount = 0;
        for (const aw of artistTokens) {
          if (candAllTokens.some(cw => wordsApproximatelyMatch(aw, cw))) {
            artistMatchCount++;
          }
        }
        const hasArtistMatch = artistTokens.length === 0 || artistMatchCount > 0 || (artistLower && (a.includes(artistLower) || t.includes(artistLower)));
        const isOfficialLabel = officialLabelRe.test(a);
        if (!hasArtistMatch && !isOfficialLabel) continue;

        // Parse duration (skip < 60s shorts/teasers or > 12m jukeboxes)
        let durSec = 0;
        const durMatch = String(item.duration || '').match(/(?:(\d+):)?(\d+):(\d+)/);
        if (durMatch) {
          durSec = (parseInt(durMatch[1] || '0', 10) * 3600) + (parseInt(durMatch[2], 10) * 60) + parseInt(durMatch[3], 10);
        }
        if (durSec > 0 && (durSec < 60 || durSec > 720)) continue;

        const views = parseViewCountNumber(item.views || item.plays);
        let score = 0;

        score += Math.round(titleRatio * 45);
        if (t === titleLower) score += 28;
        else if (t.includes(titleLower)) score += 16;
        if (extraTokens === 0 && titleRatio === 1) score += 22;
        else score -= Math.min(28, extraTokens * 5);
        if (i === 0) score += 10;
        else if (i === 1) score += 5;

        if (artistOnChannel) score += 32;
        else if (isOfficialLabel) score += 26;
        else if (hasArtistMatch) score += 8;

        const matchesOwnerLabel = Boolean(
          ownerLabelLower && (
            a.includes(ownerLabelLower) ||
            (ownerTokens.length > 0 && ownerTokens.every(ot => a.includes(ot)))
          )
        );
        if (matchesOwnerLabel) score += 65;

        if (songDurSec > 0 && durSec > 0) {
          const diff = Math.abs(durSec - songDurSec);
          if (diff <= 35) score += 18;
          else if (diff > 90) score -= 18;
        }

        if (!artistOnChannel && !isOfficialLabel) score -= 22;

        if (t.includes('official music video') || t.includes('official video')) score += 12;
        else if (t.includes('full video') || t.includes('music video')) score += 8;
        if (item.id === videoId) score += 10;

        if (views > 0) {
          score += Math.min(30, Math.log10(views + 1) * 4.5);
          if (views < 50000) score -= 28;
        } else if (artistOnChannel || isOfficialLabel) {
          // YouTube Music's top OMV card often omits views count
          score += 22;
        }

        if (badTitleRe.test(t) || a.includes(' - topic')) {
          score -= 50;
        } else if (lyricOnlyRe.test(t) && !isOfficialLabel && !artistOnChannel && views < 1000000) {
          score -= 22;
        }

        if (score > bestScore) {
          bestScore = score;
          bestId = item.id;
        }
      }

      if (bestScore > 0 && bestId) {
        findOfficialMusicVideo._cache.set(cacheKey, bestId);
        return bestId;
      }

      // Fallback: pick the first non-lyric/non-cover video that still matches the song title
      const firstClean = merged.find(item => {
        if (!item?.id || !/^[a-zA-Z0-9_-]{11}$/.test(String(item.id))) return false;
        const t = String(item?.title || '').toLowerCase();
        const a = String(item?.artist || '').toLowerCase();
        if (badTitleRe.test(t) || a.includes(' - topic')) return false;
        if (titleTokens.length === 0) return true;
        const cTokens = tokenizeForMatch(item.title);
        const hits = titleTokens.filter(tw => cTokens.some(cw => wordsApproximatelyMatch(tw, cw))).length;
        return (hits / titleTokens.length) >= 0.5;
      });
      if (firstClean?.id) {
        findOfficialMusicVideo._cache.set(cacheKey, firstClean.id);
        return firstClean.id;
      }
    }
  } catch (err) {
    console.warn('[OpenTune] Official video lookup fallback:', err.message);
  }
  return videoId;
}

async function getPairedMusicVideo(songId) {
  const id = String(songId || '').trim();
  if (!id) return null;
  if (!getPairedMusicVideo._cache) getPairedMusicVideo._cache = new Map();
  if (getPairedMusicVideo._cache.has(id)) return getPairedMusicVideo._cache.get(id);

  const session = loadSavedSession();
  const cookieStr = session?.cookie || '';

  try {
    const headers = {
      'Content-Type': 'application/json',
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      'Origin': 'https://music.youtube.com',
      'Referer': 'https://music.youtube.com/',
      'X-YouTube-Client-Name': '67',
      'X-YouTube-Client-Version': '1.20241127.01.00',
    };
    if (cookieStr) {
      headers['Cookie'] = cookieStr;
      const sapisidMatch = cookieStr.match(/(?:__Secure-3PAPISID|SAPISID)=([^;\s]+)/);
      if (sapisidMatch) {
        const ts = Math.floor(Date.now() / 1000);
        const hash = crypto.createHash('sha1').update(`${ts} ${sapisidMatch[1]} https://music.youtube.com`).digest('hex');
        headers['Authorization'] = `SAPISIDHASH ${ts}_${hash}`;
      }
    }

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2800);
    let data;
    try {
      const res = await fetch('https://music.youtube.com/youtubei/v1/next?prettyPrint=false', {
        method: 'POST',
        headers,
        body: JSON.stringify({
          context: { client: { clientName: 'WEB_REMIX', clientVersion: '1.20241127.01.00', hl: 'en', gl: 'US' } },
          videoId: id,
          isAudioOnly: true,
          enablePersistentPlaylistPanel: true,
        }),
        signal: controller.signal,
      });
      if (!res.ok) return null;
      data = await res.json();
    } finally {
      clearTimeout(timer);
    }

    const contents = data?.contents?.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs?.[0]?.tabRenderer?.content?.musicQueueRenderer?.content?.playlistPanelRenderer?.contents;
    if (!Array.isArray(contents)) return null;
    for (const item of contents) {
      const c = item?.automixPlaylistVideoRenderer ? null : item;
      const counter = c?.playlistPanelVideoWrapperRenderer?.counterpart?.[0] || c?.counterpartRenderer ? c : null;
      const counterpartList = c?.playlistPanelVideoWrapperRenderer?.counterpart;
      const match = Array.isArray(counterpartList) ? counterpartList.find((x) => x?.counterpartRenderer?.playlistPanelVideoRenderer?.videoId) : (counter?.counterpartRenderer?.playlistPanelVideoRenderer?.videoId ? counter : null);
      if (!match) continue;
      const primaryId = c?.playlistPanelVideoWrapperRenderer?.primaryRenderer?.playlistPanelVideoRenderer?.videoId;
      if (primaryId && primaryId !== id) continue;
      const pairedId = match.counterpartRenderer.playlistPanelVideoRenderer.videoId;
      const seg = match.segmentMap?.segment?.[0];
      const videoStartMs = Number(seg?.counterpartVideoStartTimeMilliseconds);
      const songStartMs = Number(seg?.primaryVideoStartTimeMilliseconds);
      const offsetMs = (Number.isFinite(videoStartMs) && Number.isFinite(songStartMs)) ? (videoStartMs - songStartMs) : 0;
      const result = { videoId: pairedId, offsetMs };
      getPairedMusicVideo._cache.set(id, result);
      return result;
    }
  } catch (_) {}
  return null;
}

module.exports = {
  getInnertube,
  getGuestInnertube,
  loadSavedSession,
  saveSession,
  clearSavedSession,
  startDeviceAuth,
  cancelDeviceAuth,
  signOut,
  search,
  getSearchSuggestions,
  getAlbum,
  getPlaylist,
  getArtist,
  getHomeFeed,
  getExploreCategories,
  getExploreData,
  getUpNext,
  getAccountProfile,
  getLibrary,
  createOnlinePlaylist,
  addTracksToOnlinePlaylist,
  removeTracksFromOnlinePlaylist,
  getTrackDetails,
  getTrackComments,
  getMoreTrackComments,
  postTrackComment,
  findOfficialMusicVideo,
  getPairedMusicVideo
};
