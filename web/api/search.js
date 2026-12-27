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

  function inferBrowseType(browseId, pageType = '', subText = '') {
    const id = String(browseId || '');
    const pt = String(pageType || '').toUpperCase();
    const sub = String(subText || '').toLowerCase();
    if (pt.includes('ARTIST') || id.startsWith('UC')) return 'artist';
    if (pt.includes('ALBUM') || id.startsWith('MPREb_')) return 'album';
    if (pt.includes('PLAYLIST') || id.startsWith('VL') || id.startsWith('PL') || id.startsWith('RDCLAK')) return 'playlist';
    if (sub.includes('artist')) return 'artist';
    if (sub.includes('album') || sub.includes('ep') || sub.includes('single')) return 'album';
    if (sub.includes('playlist')) return 'playlist';
    return 'playlist';
  }

  function walk(node) {
    if (!node || typeof node !== 'object') return;
    if (Array.isArray(node)) {
      for (const item of node) walk(item);
      return;
    }
    const card = node.musicCardShelfRenderer;
    if (card) {
      const videoId =
        card?.onTap?.watchEndpoint?.videoId ||
        (Array.isArray(card?.buttons)
          ? card.buttons.map((b) => b?.buttonRenderer?.navigationEndpoint?.watchEndpoint?.videoId).find(Boolean)
          : '') ||
        '';
      const browseEp =
        card?.onTap?.browseEndpoint ||
        card?.title?.runs?.[0]?.navigationEndpoint?.browseEndpoint;
      const browseId = browseEp?.browseId || '';
      const pageType = browseEp?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
      const title = getRunsText(card?.title?.runs);
      const subRuns = card?.subtitle?.runs || [];
      const subFull = getRunsText(subRuns);
      const subParts = subFull.split('•').map((s) => s.trim()).filter(Boolean);
      const artistRun = subRuns.find((r) => r?.navigationEndpoint?.browseEndpoint?.browseId?.startsWith('UC'));
      const artistId = artistRun?.navigationEndpoint?.browseEndpoint?.browseId || '';
      const durPart = subParts.find((p) => /^\d+:\d{2}(:\d{2})?$/.test(p)) || '';
      const typeLabel = subParts[0]?.toLowerCase() || '';
      const artist = ['song', 'video', 'album', 'playlist', 'ep', 'single'].includes(typeLabel)
        ? (subParts[1] || subFull)
        : typeLabel === 'artist'
          ? subFull
          : (subParts[0] || subFull);
      const thumbnail = getBestThumb(card?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);

      if (videoId && title && !seen.has(`v:${videoId}`)) {
        seen.add(`v:${videoId}`);
        out.push({
          id: videoId,
          itemType: typeLabel === 'video' ? 'video' : 'song',
          isTopResult: true,
          title,
          artist,
          artistId,
          durationText: durPart,
          duration: parseDurationText(durPart),
          thumbnail,
        });
      } else if (browseId && title && !seen.has(`b:${browseId}`)) {
        seen.add(`b:${browseId}`);
        const itemType = inferBrowseType(browseId, pageType, subFull);
        out.push({
          id: browseId,
          browseId,
          itemType,
          isTopResult: true,
          title,
          artist: subFull,
          artistId: itemType === 'artist' ? browseId : artistId,
          durationText: '',
          duration: 0,
          thumbnail,
        });
      }

      if (Array.isArray(card.contents)) {
        walk(card.contents);
      }
      return;
    }

    const resp = node.musicResponsiveListItemRenderer;
    if (resp) {
      const watchEp =
        resp?.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer?.playNavigationEndpoint?.watchEndpoint ||
        resp?.navigationEndpoint?.watchEndpoint;
      const videoId = resp?.playlistItemData?.videoId || watchEp?.videoId;
      const musicVideoType =
        watchEp?.watchEndpointMusicSupportedConfigs?.watchEndpointMusicConfig?.musicVideoType || '';

      const browseEp = resp?.navigationEndpoint?.browseEndpoint;
      const browseId = browseEp?.browseId || '';
      const pageType = browseEp?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';

      const cols = Array.isArray(resp.flexColumns) ? resp.flexColumns : [];
      const title = getRunsText(cols[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs);
      const subRuns = cols[1]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs || [];
      const subFull = getRunsText(subRuns);
      const subParts = subFull.split('•').map((s) => s.trim()).filter(Boolean);
      const artistRun = subRuns.find((r) => r?.navigationEndpoint?.browseEndpoint?.browseId?.startsWith('UC'));
      const artistId = artistRun?.navigationEndpoint?.browseEndpoint?.browseId || '';
      const albumRun = subRuns.find((r) => r?.navigationEndpoint?.browseEndpoint?.browseId?.startsWith('MPREb_'));
      const albumId = albumRun?.navigationEndpoint?.browseEndpoint?.browseId || '';
      const durPart = subParts.find((p) => /^\d+:\d{2}(:\d{2})?$/.test(p)) || '';
      const typeLabel = subParts[0]?.toLowerCase() || '';
      const hasTypePrefix = ['song', 'video', 'album', 'playlist', 'ep', 'single'].includes(typeLabel);
      const artist = hasTypePrefix ? (subParts[1] || subParts[0] || '') : (subParts[0] || '');
      const albumCandidate = hasTypePrefix ? subParts[2] : subParts[1];
      const album =
        albumRun?.text ||
        (albumCandidate &&
        !/^\d+:\d{2}(:\d{2})?$/.test(albumCandidate) &&
        !/\bviews?\b/i.test(albumCandidate) &&
        !/\bsubscribers?\b/i.test(albumCandidate)
          ? albumCandidate
          : '');
      const isVideo =
        typeLabel === 'video' ||
        musicVideoType === 'MUSIC_VIDEO_TYPE_OMV' ||
        musicVideoType === 'MUSIC_VIDEO_TYPE_UGC' ||
        /\b\d+(?:\.\d+)?[KMB]?\s*views?\b/i.test(subFull);
      const thumbnail = getBestThumb(resp?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);

      if (videoId && !seen.has(`v:${videoId}`)) {
        if (title) {
          seen.add(`v:${videoId}`);
          out.push({
            id: videoId,
            itemType: isVideo ? 'video' : 'song',
            title,
            artist,
            artistId,
            album,
            albumId,
            durationText: durPart,
            duration: parseDurationText(durPart),
            thumbnail,
          });
        }
      } else if (browseId && !seen.has(`b:${browseId}`)) {
        if (title) {
          seen.add(`b:${browseId}`);
          const itemType = inferBrowseType(browseId, pageType, subFull);
          out.push({
            id: browseId,
            browseId,
            itemType,
            title,
            artist: subFull,
            artistId: itemType === 'artist' ? browseId : artistId,
            durationText: '',
            duration: 0,
            thumbnail,
          });
        }
      }
      return;
    }

    const twoRow = node.musicTwoRowItemRenderer;
    if (twoRow) {
      const videoId = twoRow?.navigationEndpoint?.watchEndpoint?.videoId || '';
      const browseEp = twoRow?.navigationEndpoint?.browseEndpoint;
      const browseId = browseEp?.browseId || '';
      const pageType = browseEp?.browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType || '';
      const title = getRunsText(twoRow?.title?.runs);
      const subFull = getRunsText(twoRow?.subtitle?.runs);
      const thumbnail = getBestThumb(twoRow?.thumbnailRenderer?.musicThumbnailRenderer?.thumbnail?.thumbnails);
      if (videoId && title && !seen.has(`v:${videoId}`)) {
        seen.add(`v:${videoId}`);
        out.push({
          id: videoId,
          itemType: 'video',
          title,
          artist: subFull,
          duration: 0,
          thumbnail,
        });
      } else if (browseId && title && !seen.has(`b:${browseId}`)) {
        seen.add(`b:${browseId}`);
        const itemType = inferBrowseType(browseId, pageType, subFull);
        out.push({
          id: browseId,
          browseId,
          itemType,
          title,
          artist: subFull,
          artistId: itemType === 'artist' ? browseId : '',
          duration: 0,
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

const YTM_SEARCH_PARAMS = {
  all: undefined,
  song: 'EgWKAQIIAWoKEAkQChADEAQQBQ==',
  video: 'EgWKAQIQAWoKEAkQChADEAQQBQ==',
  videos: 'EgWKAQIQAWoKEAkQChADEAQQBQ==',
  album: 'EgWKAQIYAWoKEAkQChADEAQQBQ==',
  artist: 'EgWKAQIgAWoKEAkQChADEAQQBQ==',
  playlist: 'EgWKAQIoAWoKEAkQChADEAQQBQ==',
  community_playlist: 'EgeKAQQoAEABagoQAxAEEAoQCRAF',
};

async function browseYtm(browseId, hl = 'en', gl = 'IN') {
  const r = await fetch('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false', {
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
      browseId,
    }),
    signal: AbortSignal.timeout(7000),
  });
  if (!r.ok) throw new Error(`YTM Browse HTTP ${r.status}`);
  const data = await r.json();
  const h =
    data?.header?.musicImmersiveHeaderRenderer ||
    data?.header?.musicDetailHeaderRenderer ||
    data?.header?.musicResponsiveHeaderRenderer ||
    {};
  const title = getRunsText(h?.title?.runs);
  const subtitle = getRunsText(h?.subtitle?.runs) || getRunsText(h?.description?.runs);
  const thumbnail =
    getBestThumb(h?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails) ||
    getBestThumb(h?.foregroundThumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails);
  const items = extractYtmItems(data);
  return { title, subtitle, thumbnail, items };
}

function extractYtmContinuation(json) {
  const contShelf =
    json?.continuationContents?.musicShelfContinuation?.continuations?.[0]?.nextContinuationData?.continuation ||
    json?.continuationContents?.sectionListContinuation?.continuations?.[0]?.nextContinuationData?.continuation;
  if (contShelf) return contShelf;

  const tabs = json?.contents?.tabbedSearchResultsRenderer?.tabs || [];
  const activeTab = tabs.find((t) => t?.tabRenderer?.selected) || tabs[0];
  const sec = activeTab?.tabRenderer?.content?.sectionListRenderer;
  const secCont = sec?.continuations?.[0]?.nextContinuationData?.continuation;
  if (secCont) return secCont;

  const contents = Array.isArray(sec?.contents) ? sec.contents : [];
  for (const item of contents) {
    const c = item?.musicShelfRenderer?.continuations?.[0]?.nextContinuationData?.continuation;
    if (c) return c;
  }
  return '';
}

async function fetchYtmSearchPage(body, continuation = '') {
  const url = continuation
    ? `${INNERTUBE_YTM_URL}&ctoken=${encodeURIComponent(continuation)}&continuation=${encodeURIComponent(continuation)}`
    : INNERTUBE_YTM_URL;
  const r = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      Origin: 'https://music.youtube.com',
      Referer: 'https://music.youtube.com/',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(6500),
  });
  if (!r.ok) throw new Error(`YTM HTTP ${r.status}`);
  const data = await r.json();
  return {
    items: extractYtmItems(data),
    continuation: extractYtmContinuation(data),
  };
}

function wordSimilar(a, b) {
  if (a === b) return true;
  if (a.length >= 4 && b.startsWith(a.slice(0, 3))) return true;
  if (Math.abs(a.length - b.length) > 2 || Math.min(a.length, b.length) < 4) return false;
  let same = 0;
  const used = new Array(b.length).fill(false);
  for (const ch of a) {
    const idx = b.split('').findIndex((c, i) => !used[i] && c === ch);
    if (idx !== -1) {
      used[idx] = true;
      same++;
    }
  }
  return same / Math.max(a.length, b.length) >= 0.72;
}

function resolveCorrectedQuery(baseQuery, queries) {
  const topQuery = (queries || []).find((q) => q && !q.isHistory && q.text)?.text || '';
  if (!topQuery || topQuery.toLowerCase() === baseQuery.toLowerCase()) return baseQuery;
  const rawWords = baseQuery.toLowerCase().split(/\s+/).filter(Boolean);
  const topWords = topQuery.toLowerCase().split(/\s+/).filter(Boolean);
  const useCorrected =
    rawWords.length === topWords.length &&
    rawWords.every((w, i) => wordSimilar(w, topWords[i]));
  return useCorrected ? topQuery : baseQuery;
}

async function fetchYtmSuggestData(q, hl, gl) {
  try {
    const r = await fetch('https://music.youtube.com/youtubei/v1/music/get_search_suggestions?prettyPrint=false', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        Origin: 'https://music.youtube.com',
        Referer: 'https://music.youtube.com/',
      },
      body: JSON.stringify({
        input: q,
        context: {
          client: { clientName: 'WEB_REMIX', clientVersion: '1.20241118.01.00', hl, gl },
        },
      }),
      signal: AbortSignal.timeout(3500),
    });
    if (!r.ok) return { queries: [], items: [] };
    const j = await r.json().catch(() => ({}));
    const queries = [];
    const seenQ = new Set();
    const sections = j?.contents || [];
    for (const sec of sections) {
      const contents = sec?.searchSuggestionsSectionRenderer?.contents || [];
      for (const row of contents) {
        const hist = row?.historySuggestionRenderer;
        const sug = row?.searchSuggestionRenderer;
        const txt = getRunsText((hist || sug)?.suggestion?.runs);
        if (txt && !seenQ.has(txt.toLowerCase())) {
          seenQ.add(txt.toLowerCase());
          queries.push({ text: txt, isHistory: Boolean(hist) });
        }
      }
    }
    const items = extractYtmItems(j).filter((x) => x && x.id && x.itemType !== 'video');
    return { queries, items };
  } catch {
    return { queries: [], items: [] };
  }
}

async function searchYtmInnerTube(q, type, hl, gl, continuation = '') {
  const context = {
    client: { clientName: 'WEB_REMIX', clientVersion: '1.20250101.01.00', hl, gl },
  };
  if (continuation) {
    return fetchYtmSearchPage({ context }, continuation);
  }

  const rawQuery = String(q || '').trim();
  const cleanQuery = rawQuery.startsWith('@') ? rawQuery.replace(/^@+/, '').trim() || rawQuery : rawQuery;
  const suggestData = await fetchYtmSuggestData(cleanQuery, hl, gl);
  const searchQuery = resolveCorrectedQuery(cleanQuery, suggestData.queries);

  // Match desktop/ytmusic.js: for 'all' search, query untyped + song + album + artist + playlist + suggest in parallel
  if (type === 'all') {
    const [untypedRes, songRes, albumRes, artistRes, playlistRes] = await Promise.allSettled([
      fetchYtmSearchPage({ context, query: searchQuery }),
      fetchYtmSearchPage({ context, query: searchQuery, params: YTM_SEARCH_PARAMS.song }),
      fetchYtmSearchPage({ context, query: searchQuery, params: YTM_SEARCH_PARAMS.album }),
      fetchYtmSearchPage({ context, query: searchQuery, params: YTM_SEARCH_PARAMS.artist }),
      fetchYtmSearchPage({ context, query: searchQuery, params: YTM_SEARCH_PARAMS.playlist }),
    ]);

    const merged = [];
    const seen = new Set();
    const pushUnique = (items, forceType = null) => {
      if (!Array.isArray(items)) return;
      for (const it of items) {
        if (!it || !it.id) continue;
        const item = forceType ? { ...it, itemType: forceType } : it;
        const key = `${item.itemType || 'song'}:${item.id}`;
        if (!seen.has(key)) {
          seen.add(key);
          merged.push(item);
        }
      }
    };

    const untypedItems = untypedRes.status === 'fulfilled' ? (untypedRes.value?.items || []) : [];
    // 1. Top Result from untyped first
    pushUnique(untypedItems.filter((x) => x.isTopResult));
    // 1b. Sub-songs inside the Top Result card (e.g. FA9LA inside a playlist/movie Top Result)
    pushUnique(untypedItems.filter((x) => !x.isTopResult && x.itemType === 'song'), 'song');
    // 2. Official Top Results from get_search_suggestions (ensures songs visible in suggestions always appear)
    pushUnique(suggestData.items.filter((x) => x.itemType === 'song'), 'song');
    // 3. Real Songs from the Songs tab (just like desktop)
    if (songRes.status === 'fulfilled') pushUnique(songRes.value?.items, 'song');
    // 4. Videos / extra items from untyped (only true videos, never polluting Songs with UGC titles)
    pushUnique(untypedItems.filter((x) => !x.isTopResult && x.itemType === 'video'));
    // 5. Albums, Artists, Playlists from their dedicated tabs
    if (albumRes.status === 'fulfilled') pushUnique(albumRes.value?.items, 'album');
    if (artistRes.status === 'fulfilled') pushUnique(artistRes.value?.items, 'artist');
    if (playlistRes.status === 'fulfilled') pushUnique(playlistRes.value?.items, 'playlist');

    const nextCont =
      (songRes.status === 'fulfilled' && songRes.value?.continuation) ||
      (untypedRes.status === 'fulfilled' && untypedRes.value?.continuation) ||
      '';

    return { items: merged, continuation: nextCont };
  }

  const params = YTM_SEARCH_PARAMS[type];
  const body = { context, query: searchQuery };
  if (params) body.params = params;
  const page1 = await fetchYtmSearchPage(body);
  const suggestTop = type === 'song' ? suggestData.items : [];
  let allItems = [];
  const seenIds = new Set();
  if (type === 'song' && Array.isArray(suggestTop)) {
    for (const s of suggestTop) {
      if (s?.id && s.itemType === 'song' && !seenIds.has(`song:${s.id}`)) {
        seenIds.add(`song:${s.id}`);
        allItems.push(s);
      }
    }
  }
  for (const it of page1.items) {
    const k = `${it.itemType || 'song'}:${it.id}`;
    if (!seenIds.has(k)) {
      seenIds.add(k);
      allItems.push(it);
    }
  }
  let nextCont = page1.continuation;

  // Automatically fetch one extra continuation page so initial results are ~40 instead of capped at 20
  if (nextCont && allItems.length > 0 && allItems.length < 40) {
    try {
      const page2 = await fetchYtmSearchPage({ context }, nextCont);
      const seenIds = new Set(allItems.map((it) => `${it.itemType || 'song'}:${it.id}`));
      for (const it of page2.items) {
        const key = `${it.itemType || 'song'}:${it.id}`;
        if (!seenIds.has(key)) {
          seenIds.add(key);
          allItems.push(it);
        }
      }
      nextCont = page2.continuation || '';
    } catch {}
  }

  return { items: allItems, continuation: nextCont };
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

  if (req.query?.geo === '1') {
    let country = String(req.headers['x-vercel-ip-country'] || '').trim().toUpperCase();
    let city = String(req.headers['x-vercel-ip-city'] || '').trim();
    let source = country ? 'vercel-ip' : '';
    if (!country || country === 'XX') {
      try {
        const ipRes = await fetch('https://ipwho.is/', { signal: AbortSignal.timeout(3000) });
        if (ipRes.ok) {
          const ipJson = await ipRes.json().catch(() => ({}));
          if (ipJson?.success && ipJson?.country_code) {
            country = String(ipJson.country_code).toUpperCase();
            city = ipJson.city || city;
            source = 'ipwho.is';
          }
        }
      } catch {}
    }
    if (!country || !/^[A-Z]{2}$/.test(country)) {
      country = 'IN';
      source = source || 'default';
    }
    return res.status(200).json({ ok: true, country, city, source });
  }

  const browseIdParam = String(req.query?.browseId || '').trim();
  const artistNameParam = String(req.query?.artistName || '').trim();
  if (browseIdParam || artistNameParam) {
    try {
      let targetBrowseId = browseIdParam;
      let fallbackTitle = artistNameParam;
      if (!targetBrowseId && artistNameParam) {
        const cleanArt = artistNameParam.split(/,|&|•|\bfeat\.?\b|\bft\.?\b/i)[0].trim() || artistNameParam;
        const artHits = (await searchYtmInnerTube(cleanArt, 'artist', hl, gl).catch(() => ({ items: [] }))).items || [];
        const firstArt = artHits.find((x) => x.itemType === 'artist' && x.browseId);
        if (firstArt) {
          targetBrowseId = firstArt.browseId;
          fallbackTitle = firstArt.title || cleanArt;
        }
      }
      if (targetBrowseId) {
        const browsed = await browseYtm(targetBrowseId, hl, gl);
        const tracks = browsed.items.filter((x) => x.itemType === 'song' || x.itemType === 'video');
        const collections = browsed.items.filter((x) => x.itemType === 'album' || x.itemType === 'playlist');
        const related = browsed.items.filter((x) => x.itemType === 'artist');
        return res.status(200).json({
          ok: true,
          browseId: targetBrowseId,
          title: browsed.title || fallbackTitle,
          subtitle: browsed.subtitle || '',
          thumbnail: browsed.thumbnail || tracks[0]?.thumbnail || '',
          tracks,
          collections,
          related,
        });
      }
      const songHits = (await searchYtmInnerTube(fallbackTitle, 'song', hl, gl).catch(() => ({ items: [] }))).items || [];
      return res.status(200).json({
        ok: songHits.length > 0,
        browseId: '',
        title: fallbackTitle,
        subtitle: 'Artist',
        thumbnail: songHits[0]?.thumbnail || '',
        tracks: songHits,
        collections: [],
        related: [],
      });
    } catch (e) {
      return res.status(200).json({ ok: false, error: e.message, tracks: [], collections: [], related: [] });
    }
  }

  if (req.query?.action === 'radio') {
    const videoId = String(req.query?.videoId || '').trim();
    if (!videoId) return res.status(400).json({ ok: false, items: [], error: 'Missing videoId' });
    try {
      const nextRes = await fetch('https://music.youtube.com/youtubei/v1/next?prettyPrint=false', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          'Origin': 'https://music.youtube.com',
          'Referer': 'https://music.youtube.com/',
          'Cookie': YT_CONSENT_COOKIE,
        },
        body: JSON.stringify({
          videoId,
          playlistId: `RDAMVM${videoId}`,
          isAudioOnly: true,
          enablePersistentPlaylistPanel: true,
          tunerSettingValue: 'AUTOMIX_SETTING_NORMAL',
          context: {
            client: {
              clientName: 'WEB_REMIX',
              clientVersion: '1.20241118.01.00',
              hl,
              gl,
            },
          },
        }),
        signal: AbortSignal.timeout(7000),
      });
      if (!nextRes.ok) throw new Error(`YTM next HTTP ${nextRes.status}`);
      const nextJson = await nextRes.json();
      const radioItems = [];
      const seen = new Set([videoId]);
      const walkRadio = (node) => {
        if (!node || typeof node !== 'object') return;
        if (Array.isArray(node)) {
          for (const it of node) walkRadio(it);
          return;
        }
        const pvr = node.playlistPanelVideoRenderer;
        if (pvr?.videoId && !seen.has(pvr.videoId)) {
          const id = pvr.videoId;
          const title = getRunsText(pvr?.title?.runs);
          const byline = getRunsText(pvr?.longBylineText?.runs || pvr?.shortBylineText?.runs);
          const artist = byline.split('•')[0]?.trim() || byline || 'Unknown';
          const durText = getRunsText(pvr?.lengthText?.runs);
          const thumb = getBestThumb(pvr?.thumbnail?.thumbnails);
          if (title) {
            seen.add(id);
            radioItems.push({
              id,
              itemType: 'song',
              title,
              artist,
              durationText: durText,
              duration: parseDurationText(durText),
              thumbnail: thumb,
            });
          }
        }
        for (const k of Object.keys(node)) {
          if (k !== 'playlistPanelVideoRenderer') walkRadio(node[k]);
        }
      };
      walkRadio(nextJson);
      return res.status(200).json({ ok: radioItems.length > 0, source: 'ytm_radio', items: radioItems.slice(0, 30) });
    } catch (e) {
      return res.status(200).json({ ok: false, source: 'ytm_radio', items: [], error: e.message });
    }
  }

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
        const rawTop = extractYtmItems(ytmJson);
        // Prefer official songs/albums/artists over raw YouTube UGC/view-count videos in Top Results
        topResults = [
          ...rawTop.filter((x) => x.itemType !== 'video'),
          ...rawTop.filter((x) => x.itemType === 'video'),
        ].slice(0, 5);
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

    const nonVideoTop = topResults.filter((x) => x.itemType !== 'video');
    if (nonVideoTop.length < 3 && q.length >= 2) {
      try {
        const songTop = ((await searchYtmInnerTube(q, 'song', hl, gl)).items || []).slice(0, 4);
        const seenTop = new Set(nonVideoTop.map((x) => x.id));
        topResults = [
          ...nonVideoTop,
          ...songTop.filter((x) => x?.id && !seenTop.has(x.id)),
        ].slice(0, 5);
      } catch {}
    }

    return res.status(200).json({
      ok: true,
      suggestions: suggestions.slice(0, 8),
      topResults: topResults.slice(0, 5),
    });
  }

  const continuation = String(req.query?.continuation || '').trim();
  if (continuation) {
    try {
      const page = await searchYtmInnerTube(q, type, hl, gl, continuation);
      return res.status(200).json({
        ok: true,
        source: 'ytmusic',
        items: page.items || [],
        continuation: page.continuation || '',
      });
    } catch (err) {
      return res.status(200).json({ ok: false, source: 'ytmusic', items: [], continuation: '', error: err.message });
    }
  }

  const isCollectionOrArtist = ['album', 'artist', 'playlist', 'community_playlist'].includes(type);
  const steps = isCollectionOrArtist
    ? [{ name: 'ytmusic', fn: () => searchYtmInnerTube(q, type, hl, gl) }]
    : [
        { name: 'ytmusic', fn: () => searchYtmInnerTube(q, type, hl, gl) },
        { name: 'ytweb', fn: () => searchYtWebInnerTube(type === 'song' ? `${q} audio` : q, hl, gl) },
        { name: 'ythtml', fn: () => searchYtHtml(type === 'song' ? `${q} song` : q) },
        { name: 'invidious', fn: () => searchInvidious(type === 'song' ? `${q} song` : q) },
        { name: 'piped', fn: () => searchPipedServer(q, type) },
      ];

  let lastErr = '';
  for (const step of steps) {
    try {
      const raw = await step.fn();
      const items = Array.isArray(raw) ? raw : (raw?.items || []);
      const nextCont = Array.isArray(raw) ? '' : (raw?.continuation || '');
      if (items.length > 0) {
        return res.status(200).json({ ok: true, source: step.name, items, continuation: nextCont });
      }
    } catch (err) {
      lastErr = err.message;
    }
  }

  return res.status(200).json({ ok: false, source: 'none', items: [], continuation: '', error: lastErr || 'No results' });
};
