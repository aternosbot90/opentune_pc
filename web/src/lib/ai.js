import { PROVIDERS } from './constants';

export async function webSearchContext(query) {
  const q = String(query || '').trim();
  if (!q || (typeof navigator !== 'undefined' && navigator.onLine === false)) return '';
  try {
    const weatherMatch = q.match(/weather\s+(?:in|of|for|at)?\s*([a-zA-Z\s]{2,40})/i);
    if (weatherMatch && weatherMatch[1]) {
      const wr = await fetch(`https://wttr.in/${encodeURIComponent(weatherMatch[1].trim())}?format=3`, { signal: AbortSignal.timeout(3500) });
      if (wr.ok) {
        const wt = (await wr.text()).trim();
        if (wt && !wt.includes('Unknown location')) return wt.slice(0, 320);
      }
    }
  } catch {}
  try {
    const ddg = await fetch(
      `https://api.duckduckgo.com/?q=${encodeURIComponent(q)}&format=json&no_html=1&skip_disambig=1`,
      { signal: AbortSignal.timeout(3500) }
    );
    if (ddg.ok) {
      const d = await ddg.json();
      const ans = d?.AbstractText || d?.Answer || d?.Definition || '';
      if (ans) return String(ans).slice(0, 420);
    }
  } catch {}
  try {
    const cleanQ = q.replace(/^(?:who is|what is|tell me about|define|search|explain|when was|where is)\s+/i, '').trim() || q;
    const wk = await fetch(
      `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(cleanQ)}&format=json&origin=*&srlimit=2`,
      { signal: AbortSignal.timeout(4000) }
    );
    if (wk.ok) {
      const wd = await wk.json();
      const hits = wd?.query?.search || [];
      if (hits.length) {
        const snippets = hits
          .map((h) => `${h.title}: ${String(h.snippet || '').replace(/<[^>]+>/g, '')}`)
          .join('\n');
        return snippets.slice(0, 420);
      }
    }
  } catch {}
  return '';
}

export function extractJson(raw) {
  const s = String(raw || '').trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
  try { return JSON.parse(s); } catch {}
  const a = s.indexOf('{');
  const b = s.lastIndexOf('}');
  if (a !== -1 && b > a) {
    try { return JSON.parse(s.slice(a, b + 1)); } catch {}
  }
  return null;
}

function extractWebMusicQuery(raw) {
  const t = String(raw || '').trim().replace(/[.!?,]+$/, '');
  const m = t.match(/^(?:please\s+)?(?:can you\s+|could you\s+)?(?:play|listen to|put on|i want to (?:hear|listen(?: to)?)|suggest and play|find and play|chalao|sunao|baja)\s+(.+)$/i);
  if (m?.[1]) {
    return m[1].replace(/^(?:some|the|a|an|this|that)\s+/i, '').trim() || null;
  }
  if (/\b(?:movie song|movie songs|film song|soundtrack|ost|gaana|gaane|playlist|album|jukebox)\b/i.test(t)) {
    return t.replace(/^(?:please\s+|play\s+|find\s+|search\s+|this\s+|that\s+)+/i, '').trim() || null;
  }
  return null;
}

async function bgSearchWebMusic(query, type = 'song') {
  try {
    const r = await fetch(`/api/search?q=${encodeURIComponent(query)}&type=${encodeURIComponent(type)}&gl=IN&hl=en`);
    if (!r.ok) return [];
    const d = await r.json().catch(() => ({}));
    return Array.isArray(d?.items) ? d.items : [];
  } catch {
    return [];
  }
}

export async function callAi(aiConfig, messages, temp = 0.7) {
  if (aiConfig?.provider === 'opentune_mini') {
    const sys = String(messages?.find((m) => m.role === 'system')?.content || '');
    const userMsg = String([...(messages || [])].reverse().find((m) => m.role === 'user')?.content || '');
    if (userMsg.trim() === 'Reply with just: OK') {
      return 'OK (OpenTune Mini ready)';
    }
    if ((sys.includes('Playlist Curator') || sys.includes('AI DJ')) && sys.includes('"tracks"')) {
      const cleanPrompt = userMsg.replace(/Now playing:.*?Vibe:/i, '').trim() || 'OpenTune Mix';
      const liveHits = await bgSearchWebMusic(cleanPrompt, 'song');
      const liveTracks = liveHits
        .filter((h) => h && h.title)
        .slice(0, 10)
        .map((h) => ({ title: h.title, artist: h.artist || 'Various Artists' }));
      return JSON.stringify({
        title: `${cleanPrompt.slice(0, 26)} Mix`,
        intro: liveTracks.length
          ? `OpenTune Mini curated ${liveTracks.length} live tracks for "${cleanPrompt.slice(0, 40)}".`
          : `OpenTune Mini built a local mix for "${cleanPrompt.slice(0, 40)}".`,
        description: liveTracks.length ? `Live YouTube Music mix for ${cleanPrompt}` : 'Generated offline by OpenTune Mini',
        tracks: liveTracks.length ? liveTracks : [
          { title: 'Chaleya', artist: 'Arijit Singh' },
          { title: 'Kesariya', artist: 'Arijit Singh' },
          { title: '295', artist: 'Sidhu Moose Wala' },
          { title: 'Blinding Lights', artist: 'The Weeknd' },
          { title: 'Brown Rang', artist: 'Yo Yo Honey Singh' },
          { title: 'Apna Bana Le', artist: 'Arijit Singh' },
        ],
      });
    }
    const musicQ = extractWebMusicQuery(userMsg);
    if (musicQ) {
      const wantsPlaylist = /\b(?:playlist|mix|album|jukebox|songs|gaane)\b/i.test(userMsg);
      const hits = await bgSearchWebMusic(musicQ, 'all');
      const songHit = hits.find((h) => h && h.title && (h.itemType === 'song' || !h.itemType));
      if (wantsPlaylist && hits.length > 0) {
        return `Playing "${musicQ}" playlist! [ACTION:PLAYLIST|${musicQ}]`;
      }
      if (songHit) {
        const label = songHit.artist ? `${songHit.title} ${songHit.artist}` : songHit.title;
        return `Playing "${songHit.title}"${songHit.artist ? ` by ${songHit.artist}` : ''}. [ACTION:PLAY|${label}]`;
      }
      return `Searching and playing "${musicQ}". [ACTION:PLAY|${musicQ}]`;
    }
    const webContext = await webSearchContext(userMsg);
    if (webContext) return webContext;
    return "I'm OpenTune Mini (Instant Engine). Ask me to play any song, movie song, playlist, control playback, or ask a question!";
  }
  const p = PROVIDERS[aiConfig.provider] || PROVIDERS.pollinations;
  const endpoint = aiConfig.provider === 'custom' ? aiConfig.customEndpoint : p.endpoint;
  const model = aiConfig.model || p.defaultModel;
  const headers = { 'Content-Type': 'application/json' };
  if (aiConfig.apiKey && aiConfig.provider !== 'pollinations') {
    headers.Authorization = `Bearer ${aiConfig.apiKey}`;
  }
  if (endpoint.includes('openrouter.ai')) {
    headers['HTTP-Referer'] = location.href;
    headers['X-Title'] = 'OpenTune Web';
  }
  const res = await fetch(endpoint, {
    method: 'POST',
    headers,
    body: JSON.stringify({ model, messages, temperature: temp }),
  });
  if (!res.ok) {
    const txt = await res.text().catch(() => '');
    throw new Error(`HTTP ${res.status}: ${txt.slice(0, 140)}`);
  }
  const data = await res.json();
  return data?.choices?.[0]?.message?.content?.trim() || '';
}

export async function fetchAiModels(cfg) {
  if (cfg.provider === 'opentune_mini') {
    return [{ id: 'opentune-mini-v1', label: 'OpenTune Mini v1 (Inbuilt Offline)' }];
  }
  if (cfg.provider === 'pollinations') {
    return [
      { id: 'openai-fast', label: 'openai-fast (Free)' },
      { id: 'openai', label: 'openai (Free)' },
      { id: 'mistral', label: 'mistral (Free)' },
    ];
  }
  if (cfg.provider === 'gemini') {
    if (!cfg.apiKey) throw new Error('Enter your Gemini API key first');
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(cfg.apiKey)}`);
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const d = await r.json();
    return (d.models || [])
      .filter((m) => (m.supportedGenerationMethods || []).includes('generateContent'))
      .map((m) => ({ id: m.name.replace('models/', ''), label: m.displayName || m.name.replace('models/', '') }));
  }
  const base =
    cfg.provider === 'groq'
      ? 'https://api.groq.com/openai/v1/models'
      : cfg.provider === 'openrouter'
      ? 'https://openrouter.ai/api/v1/models'
      : (cfg.customEndpoint || '').replace(/\/chat\/completions\/?$/, '/models');
  if (!base) throw new Error('Enter a custom endpoint URL first');
  const headers = cfg.apiKey ? { Authorization: `Bearer ${cfg.apiKey}` } : {};
  const r = await fetch(base, { headers });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  const d = await r.json();
  return (d.data || []).slice(0, 60).map((m) => ({ id: m.id, label: m.name || m.id }));
}
