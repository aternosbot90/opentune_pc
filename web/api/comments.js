// Vercel Serverless Function: /api/comments?id=VIDEO_ID[&sort=top|newest][&statsOnly=1]
// Fetches real YouTube views, likes, and comments with in-memory caching.

const cache = new Map();
const threadCache = new Map();
let ytInstancePromise = null;

async function getYtClient() {
  if (!ytInstancePromise) {
    ytInstancePromise = import('youtubei.js').then(({ Innertube }) =>
      Innertube.create({ retrieve_player: false })
    );
  }
  return ytInstancePromise;
}

function formatCommentItems(contents = []) {
  const out = [];
  for (const item of contents || []) {
    const c = item?.comment || item?.comment_view;
    if (!c) continue;
    const text = c.content?.text || c.content_text || '';
    if (!text) continue;
    out.push({
      id: c.comment_id || `${out.length}`,
      author: c.author?.name || c.author_text || 'Listener',
      authorAvatar: c.author?.thumbnails?.[0]?.url || c.author?.avatar_thumbnail_url || '',
      channelId: c.author?.id || '',
      text,
      publishedTime: c.published_time || '',
      likeCount: c.like_count || '0',
      isPinned: Boolean(c.is_pinned),
      isHearted: Boolean(c.is_hearted),
    });
  }
  return out;
}

async function fetchStats(videoId) {
  const [rydRes, ytRes] = await Promise.allSettled([
    fetch(`https://returnyoutubedislikeapi.com/votes?videoId=${encodeURIComponent(videoId)}`, {
      signal: AbortSignal.timeout(3500),
    }).then((r) => (r.ok ? r.json() : null)),
    getYtClient()
      .then((yt) => yt.getBasicInfo(videoId))
      .catch(() => null),
  ]);

  const ryd = rydRes.status === 'fulfilled' ? rydRes.value : null;
  const basic = ytRes.status === 'fulfilled' ? ytRes.value?.basic_info : null;

  return {
    views: Number(basic?.view_count || basic?.views || ryd?.viewCount || 0) || 0,
    likes: Number(basic?.like_count || basic?.likes || ryd?.likes || 0) || 0,
    channelId: basic?.channel_id || '',
  };
}

export default async function handler(req, res) {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET,OPTIONS');
  if (req.method === 'OPTIONS') return res.status(200).end();

  const videoId = String(req.query?.id || '').trim();
  const sort = String(req.query?.sort || 'top').toLowerCase() === 'newest' ? 'NEWEST_FIRST' : 'TOP_COMMENTS';
  const statsOnly = req.query?.statsOnly === '1';
  const loadMore = req.query?.more === '1';

  if (!videoId || videoId.startsWith('itunes_')) {
    return res.status(200).json({ ok: false, views: 0, likes: 0, comments: [], hasMore: false });
  }

  const cacheKey = `${videoId}:${statsOnly ? 'stats' : sort}`;
  if (!loadMore) {
    const cached = cache.get(cacheKey);
    if (cached && cached.expireAt > Date.now()) {
      return res.status(200).json(cached.data);
    }
  }

  try {
    if (statsOnly) {
      const stats = await fetchStats(videoId);
      const payload = { ok: true, ...stats, comments: [], hasMore: false };
      cache.set(cacheKey, { data: payload, expireAt: Date.now() + 10 * 60 * 1000 });
      return res.status(200).json(payload);
    }

    if (loadMore) {
      const entry = threadCache.get(cacheKey);
      if (entry?.cObj && entry.cObj.has_continuation) {
        try {
          const nextObj = await entry.cObj.getContinuation();
          const moreItems = formatCommentItems(nextObj?.contents);
          const seen = new Set(entry.items.map((x) => x.id));
          const uniqueMore = moreItems.filter((x) => !seen.has(x.id));
          entry.cObj = nextObj;
          entry.items = [...entry.items, ...uniqueMore];
          entry.expireAt = Date.now() + 10 * 60 * 1000;
          const hasMore = Boolean(nextObj?.has_continuation);
          const cached = cache.get(cacheKey);
          if (cached?.data) {
            cached.data = { ...cached.data, comments: entry.items, hasMore };
          }
          return res.status(200).json({ ok: true, comments: uniqueMore, allComments: entry.items, hasMore });
        } catch {}
      }
      return res.status(200).json({ ok: true, comments: [], hasMore: false });
    }

    const [stats, commentRes] = await Promise.all([
      fetchStats(videoId),
      getYtClient()
        .then(async (yt) => {
          let cObj = await yt.getComments(videoId, sort).catch(() => yt.getComments(videoId));
          let items = formatCommentItems(cObj?.contents);
          const seen = new Set(items.map((x) => x.id));
          // Fetch up to 2 extra continuation pages (~60 comments on initial open instead of 20)
          for (let page = 0; page < 2 && cObj?.has_continuation; page++) {
            try {
              cObj = await cObj.getContinuation();
              for (const it of formatCommentItems(cObj?.contents)) {
                if (!seen.has(it.id)) {
                  seen.add(it.id);
                  items.push(it);
                }
              }
            } catch {
              break;
            }
          }
          threadCache.set(cacheKey, { cObj, items, expireAt: Date.now() + 10 * 60 * 1000 });
          if (threadCache.size > 100) {
            const fk = threadCache.keys().next().value;
            threadCache.delete(fk);
          }
          return { items, hasMore: Boolean(cObj?.has_continuation) };
        })
        .catch(() => ({ items: [], hasMore: false })),
    ]);

    const payload = { ok: true, ...stats, comments: commentRes.items, hasMore: commentRes.hasMore };
    cache.set(cacheKey, { data: payload, expireAt: Date.now() + 10 * 60 * 1000 });
    if (cache.size > 200) {
      const firstKey = cache.keys().next().value;
      cache.delete(firstKey);
    }
    return res.status(200).json(payload);
  } catch (e) {
    return res.status(200).json({ ok: false, views: 0, likes: 0, comments: [], hasMore: false, error: e.message });
  }
}
