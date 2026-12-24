// Vercel Serverless Function: /api/comments?id=VIDEO_ID[&sort=top|newest][&statsOnly=1]
// Fetches real YouTube views, likes, and comments with in-memory caching.

const cache = new Map();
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

  if (!videoId || videoId.startsWith('itunes_')) {
    return res.status(200).json({ ok: false, views: 0, likes: 0, comments: [] });
  }

  const cacheKey = `${videoId}:${statsOnly ? 'stats' : sort}`;
  const cached = cache.get(cacheKey);
  if (cached && cached.expireAt > Date.now()) {
    return res.status(200).json(cached.data);
  }

  try {
    if (statsOnly) {
      const stats = await fetchStats(videoId);
      const payload = { ok: true, ...stats, comments: [] };
      cache.set(cacheKey, { data: payload, expireAt: Date.now() + 10 * 60 * 1000 });
      return res.status(200).json(payload);
    }

    const [stats, comments] = await Promise.all([
      fetchStats(videoId),
      getYtClient()
        .then(async (yt) => {
          const cObj = await yt.getComments(videoId, sort).catch(() => yt.getComments(videoId));
          return formatCommentItems(cObj?.contents).slice(0, 40);
        })
        .catch(() => []),
    ]);

    const payload = { ok: true, ...stats, comments };
    cache.set(cacheKey, { data: payload, expireAt: Date.now() + 10 * 60 * 1000 });
    if (cache.size > 200) {
      const firstKey = cache.keys().next().value;
      cache.delete(firstKey);
    }
    return res.status(200).json(payload);
  } catch (e) {
    return res.status(200).json({ ok: false, views: 0, likes: 0, comments: [], error: e.message });
  }
}
