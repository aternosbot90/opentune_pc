// OpenTune Desktop AI Engine
// Default: Free, cloud-hosted Pollinations AI (no API key, no local PC server required)
// Optional free-tier BYOK providers: Groq, Google Gemini, OpenRouter, or custom OpenAI-compatible endpoint.

const fs = require('fs');
const path = require('path');

const PROVIDERS = {
  opentune_mini: {
    id: 'opentune_mini',
    label: 'OpenTune Mini (Inbuilt Offline • Zero Key)',
    endpoint: 'local://opentune-mini',
    defaultModel: 'opentune-mini-v1',
    requiresKey: false,
    models: ['opentune-mini-v1']
  },
  pollinations: {
    id: 'pollinations',
    label: 'Pollinations AI (Free Cloud • No Key)',
    endpoint: 'https://text.pollinations.ai/openai',
    defaultModel: 'openai-fast',
    requiresKey: false,
    models: ['openai-fast']
  },
  groq: {
    id: 'groq',
    label: 'Groq (Free Tier • Ultra Fast)',
    endpoint: 'https://api.groq.com/openai/v1/chat/completions',
    defaultModel: 'llama-3.3-70b-versatile',
    requiresKey: true,
    models: ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant', 'gemma2-9b-it']
  },
  gemini: {
    id: 'gemini',
    label: 'Google Gemini (Free Tier • AI Studio)',
    endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
    defaultModel: 'gemini-3.1-flash-lite-preview',
    requiresKey: true,
    models: ['gemini-3.1-flash-lite-preview', 'gemini-3.5-flash-lite', 'gemini-4-hydrogen']
  },
  openrouter: {
    id: 'openrouter',
    label: 'OpenRouter (Free :free Models)',
    endpoint: 'https://openrouter.ai/api/v1/chat/completions',
    defaultModel: 'meta-llama/llama-3.3-70b-instruct:free',
    requiresKey: true,
    models: [
      'meta-llama/llama-3.3-70b-instruct:free',
      'google/gemini-2.0-flash-exp:free',
      'mistralai/mistral-7b-instruct:free'
    ]
  },
  custom: {
    id: 'custom',
    label: 'Custom OpenAI-Compatible Endpoint',
    endpoint: '',
    defaultModel: '',
    requiresKey: false,
    models: []
  }
};

const DEFAULT_CONFIG = {
  provider: 'opentune_mini',
  model: 'opentune-mini-v1',
  apiKey: '',
  customEndpoint: '',
  temperature: 0.7,
  djAutoQueue: false,
  translateLanguage: 'English',
  wakeWordEnabled: false,
  wakePhrase: 'hey opentune',
  voiceReplies: true,
  speechLanguage: 'auto'
};

const SPEECH_PACKS = [
  {
    id: 'en-in',
    label: 'Hinglish / English (India)',
    subtitle: 'Best for English + Hinglish songs & commands',
    url: 'https://alphacephei.com/vosk/models/vosk-model-small-en-in-0.4.zip',
    approxSizeMb: 36,
  },
  {
    id: 'en',
    label: 'English (US)',
    subtitle: 'Fast lightweight offline English recognition',
    url: 'https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip',
    approxSizeMb: 40,
  },
  {
    id: 'hi',
    label: 'Hindi (हिन्दी)',
    subtitle: 'Native Hindi speech recognition offline',
    url: 'https://alphacephei.com/vosk/models/vosk-model-small-hi-0.22.zip',
    approxSizeMb: 42,
  },
];

let configPath = null;
let speechRootDir = null;
let miniModelPath = null;
let hfCacheDir = null;
let localLlmPipePromise = null;
let localLlmPipe = null;
let cachedConfig = null;

function initAi(userDataDir) {
  configPath = path.join(userDataDir, 'ai-config.json');
  speechRootDir = path.join(userDataDir, 'vosk-models');
  miniModelPath = path.join(userDataDir, 'opentune-mini-v2.json');
  hfCacheDir = path.join(userDataDir, 'hf-models');
  cachedConfig = loadConfig();
}

function loadConfig() {
  try {
    if (configPath && fs.existsSync(configPath)) {
      const parsed = JSON.parse(fs.readFileSync(configPath, 'utf8'));
      const merged = { ...DEFAULT_CONFIG, ...parsed };
      if (merged.provider === 'pollinations' && (!merged.model || merged.model === 'openai' || merged.model === 'mistral')) {
        merged.model = 'openai-fast';
      }
      if (merged.provider === 'gemini' && (!merged.model || ['gemini-2.0-flash', 'gemini-1.5-flash', 'gemini-2.5-flash', 'gemini-2.5-flash-lite'].includes(merged.model))) {
        merged.model = 'gemini-3.1-flash-lite-preview';
      }
      return merged;
    }
  } catch (err) {
    console.warn('[AI] Failed to load config:', err.message);
  }
  return { ...DEFAULT_CONFIG };
}

function getConfig() {
  if (!cachedConfig) cachedConfig = loadConfig();
  return { ...cachedConfig };
}

function getPublicConfig() {
  const cfg = getConfig();
  return {
    provider: cfg.provider,
    model: cfg.model,
    hasApiKey: Boolean(cfg.apiKey && cfg.apiKey.trim()),
    apiKeyMasked: cfg.apiKey ? `${cfg.apiKey.slice(0, 4)}••••${cfg.apiKey.slice(-3)}` : '',
    customEndpoint: cfg.customEndpoint || '',
    temperature: cfg.temperature,
    djAutoQueue: Boolean(cfg.djAutoQueue),
    translateLanguage: cfg.translateLanguage || 'English',
    wakeWordEnabled: Boolean(cfg.wakeWordEnabled),
    wakePhrase: cfg.wakePhrase || 'hey opentune',
    voiceReplies: cfg.voiceReplies !== false,
    speechLanguage: cfg.speechLanguage || 'auto',
    providers: Object.values(PROVIDERS)
  };
}

function saveConfig(patch = {}) {
  const current = getConfig();
  const next = { ...current };
  if (typeof patch.provider === 'string' && PROVIDERS[patch.provider]) {
    next.provider = patch.provider;
  }
  if (typeof patch.model === 'string') {
    next.model = patch.model.trim() || PROVIDERS[next.provider].defaultModel;
  }
  if (typeof patch.customEndpoint === 'string') {
    next.customEndpoint = patch.customEndpoint.trim();
  }
  if (typeof patch.apiKey === 'string') {
    // Only replace if caller explicitly sends a new non-masked key or empty string to clear
    if (!patch.apiKey.includes('••••')) {
      next.apiKey = patch.apiKey.trim();
    }
  }
  if (typeof patch.temperature === 'number' && Number.isFinite(patch.temperature)) {
    next.temperature = Math.min(1.5, Math.max(0, patch.temperature));
  }
  if (typeof patch.djAutoQueue === 'boolean') {
    next.djAutoQueue = patch.djAutoQueue;
  }
  if (typeof patch.translateLanguage === 'string' && patch.translateLanguage.trim()) {
    next.translateLanguage = patch.translateLanguage.trim();
  }
  if (typeof patch.wakeWordEnabled === 'boolean') {
    next.wakeWordEnabled = patch.wakeWordEnabled;
  }
  if (typeof patch.wakePhrase === 'string' && patch.wakePhrase.trim()) {
    next.wakePhrase = patch.wakePhrase.trim().toLowerCase();
  }
  if (typeof patch.voiceReplies === 'boolean') {
    next.voiceReplies = patch.voiceReplies;
  }
  if (typeof patch.speechLanguage === 'string' && patch.speechLanguage.trim()) {
    next.speechLanguage = patch.speechLanguage.trim();
  }
  cachedConfig = next;
  try {
    if (configPath) {
      fs.writeFileSync(configPath, JSON.stringify(next, null, 2), 'utf8');
    }
  } catch (err) {
    console.warn('[AI] Failed to save config:', err.message);
  }
  return getPublicConfig();
}

function extractJsonObject(rawText) {
  if (!rawText || typeof rawText !== 'string') return null;
  let cleaned = rawText.trim();
  // Strip markdown code fences if present
  cleaned = cleaned.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
  try {
    return JSON.parse(cleaned);
  } catch {
    const firstBrace = cleaned.indexOf('{');
    const lastBrace = cleaned.lastIndexOf('}');
    if (firstBrace !== -1 && lastBrace > firstBrace) {
      try {
        return JSON.parse(cleaned.slice(firstBrace, lastBrace + 1));
      } catch {
        return null;
      }
    }
    return null;
  }
}

async function fetchOpenAiCompatible({ endpoint, apiKey, model, messages, temperature = 0.7, timeoutMs = 25000 }) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const headers = {
      'Content-Type': 'application/json'
    };
    if (apiKey) {
      headers['Authorization'] = `Bearer ${apiKey}`;
    }
    if (endpoint.includes('openrouter.ai')) {
      headers['HTTP-Referer'] = 'https://github.com/aternosbot90/opentune_pc';
      headers['X-Title'] = 'OpenTune Desktop';
    }
    const res = await fetch(endpoint, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        model,
        messages,
        temperature
      }),
      signal: controller.signal
    });
    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      throw new Error(`HTTP ${res.status}${errText ? `: ${errText.slice(0, 180)}` : ''}`);
    }
    const data = await res.json();
    const content = data?.choices?.[0]?.message?.content;
    if (typeof content === 'string' && content.trim()) {
      return content.trim();
    }
    throw new Error('Empty AI response');
  } finally {
    clearTimeout(timer);
  }
}

async function discoverGeminiModels(apiKey) {
  try {
    const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}`);
    if (!res.ok) return [];
    const data = await res.json();
    const list = Array.isArray(data?.models) ? data.models : [];
    return list
      .filter(m => Array.isArray(m.supportedGenerationMethods) && m.supportedGenerationMethods.includes('generateContent'))
      .map(m => String(m.name || '').replace(/^models\//, ''))
      .filter(name => name && /gemini/i.test(name) && !/embedding|imagen|veo|tts|audio|live/i.test(name))
      .sort((a, b) => {
        const score = (s) => (/flash/i.test(s) ? 0 : 10) + (/lite/i.test(s) ? 2 : 0) + (/preview|exp/i.test(s) ? 3 : 0);
        return score(a) - score(b);
      })
      .slice(0, 4);
  } catch {
    return [];
  }
}

let miniModelCache = null;

function loadMiniModel() {
  if (miniModelCache) return miniModelCache;
  const candidates = [miniModelPath, path.join(__dirname, 'opentune-mini-v2.json')].filter(Boolean);
  for (const p of candidates) {
    try {
      if (fs.existsSync(p)) {
        const parsed = JSON.parse(fs.readFileSync(p, 'utf8'));
        if (parsed?.idf && parsed?.centroids) {
          miniModelCache = parsed;
          return miniModelCache;
        }
      }
    } catch {}
  }
  return null;
}

function predictTrainedIntent(text) {
  const model = loadMiniModel();
  if (!model?.idf || !model?.centroids) return null;
  const clean = String(text || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
  const words = clean.split(' ').filter(Boolean);
  if (!words.length) return null;
  const grams = [...words];
  for (let i = 0; i < words.length - 1; i++) grams.push(`${words[i]}_${words[i + 1]}`);
  const joined = words.join(' ');
  for (let i = 0; i <= joined.length - 3; i++) grams.push(`c:${joined.slice(i, i + 3)}`);

  const tf = {};
  for (const tok of grams) tf[tok] = (tf[tok] || 0) + 1;
  const qVec = {};
  let qSq = 0;
  for (const [tok, cnt] of Object.entries(tf)) {
    const idf = model.idf[tok];
    if (idf) {
      const w = (1 + Math.log(cnt)) * idf;
      qVec[tok] = w;
      qSq += w * w;
    }
  }
  const qNorm = Math.sqrt(qSq) || 1;
  let bestIntent = null;
  let bestScore = -1;
  for (const [intent, cVec] of Object.entries(model.centroids)) {
    let dot = 0;
    for (const [k, v] of Object.entries(qVec)) {
      if (cVec[k]) dot += v * cVec[k];
    }
    const score = dot / qNorm;
    if (score > bestScore) {
      bestScore = score;
      bestIntent = intent;
    }
  }
  if (!bestIntent || bestScore < 0.22) return null;
  const meta = model.intentMeta?.[bestIntent] || {};
  return { intent: bestIntent, score: Number(bestScore.toFixed(3)), action: meta.action || null, reply: meta.reply || '' };
}

function extractDesktopMusicIntentQuery(raw, predictedIntent) {
  const t = String(raw || '').trim().replace(/[.!?,]+$/, '');
  const m = t.match(/^(?:please\s+)?(?:can you\s+|could you\s+)?(?:play|listen to|put on|i want to (?:hear|listen(?: to)?)|suggest and play|find and play|chalao|sunao|baja)\s+(.+)$/i);
  if (m?.[1]) {
    return m[1].replace(/^(?:some|the|a|an|this|that)\s+/i, '').trim() || null;
  }
  if (/\b(?:movie song|movie songs|film song|soundtrack|ost|gaana|gaane|playlist|album|jukebox)\b/i.test(t) || ['play_song', 'song_search'].includes(predictedIntent)) {
    return t.replace(/^(?:please\s+|play\s+|find\s+|search\s+|this\s+|that\s+)+/i, '').trim() || null;
  }
  return null;
}

async function callAi(messages, opts = {}) {
  const cfg = opts.configOverride ? { ...getConfig(), ...opts.configOverride } : getConfig();
  if (cfg.provider === 'opentune_mini') {
    if (opts.isTest) {
      return {
        text: 'OK (OpenTune Mini ready)',
        provider: 'opentune_mini',
        model: 'opentune-mini-v1'
      };
    }
    const userMsg = String([...(messages || [])].reverse().find(m => m.role === 'user')?.content || '');
    const sysMsg = String(messages?.find(m => m.role === 'system')?.content || '');
    let ytmusic = null;
    try { ytmusic = require('./ytmusic'); } catch (_) {}

    if ((sysMsg.includes('Playlist Curator') || sysMsg.includes('AI DJ')) && sysMsg.includes('"tracks"')) {
      const reqCount = Math.min(25, Math.max(5, Number(sysMsg.match(/exactly\s+(\d+)/i)?.[1]) || 12));
      const nowPlayingMatch = sysMsg.match(/Currently Playing:\s*"([^"]+)"(?:\s+by\s+([^\n]+))?/i);
      const isGenericDjPrompt = /pick the best next songs/i.test(userMsg);
      let cleanTopic = userMsg
        .replace(/^Keep the vibe:\s*/i, '')
        .replace(/Now playing:.*?Vibe:/i, '')
        .trim();
      if ((isGenericDjPrompt || !cleanTopic) && nowPlayingMatch?.[1]) {
        cleanTopic = `${nowPlayingMatch[1]} ${nowPlayingMatch[2] && nowPlayingMatch[2] !== 'Unknown' ? nowPlayingMatch[2] : ''} mix`.trim();
      }
      if (!cleanTopic) cleanTopic = 'Feel-good late night drive';

      let liveTracks = [];
      if (ytmusic?.search && cleanTopic) {
        try {
          const allHits = await ytmusic.search(cleanTopic, 'all').catch(() => null);
          const allSongs = Array.isArray(allHits?.songs) ? allHits.songs : [];
          const songRes = allSongs.length >= reqCount ? null : await ytmusic.search(cleanTopic, 'song').catch(() => null);
          const extraSongs = Array.isArray(songRes) ? songRes : (Array.isArray(songRes?.items) ? songRes.items : []);
          const merged = [];
          const seenIds = new Set();
          for (const x of [...allSongs, ...extraSongs]) {
            if (x && x.title && !seenIds.has(x.id || x.title)) {
              seenIds.add(x.id || x.title);
              merged.push(x);
            }
          }
          liveTracks = merged.slice(0, reqCount).map(x => ({
            title: x.title,
            artist: x.artist || 'Various Artists',
            reason: `Live match for "${cleanTopic.slice(0, 28)}"`
          }));
        } catch (_) {}
      }
      const mixTitle = `${cleanTopic.slice(0, 28) || 'OpenTune'} Mix`;
      return {
        text: JSON.stringify({
          title: mixTitle,
          playlistTitle: mixTitle,
          description: liveTracks.length ? `Live YouTube Music mix for "${cleanTopic.slice(0, 48)}"` : 'OpenTune Mini offline mix',
          reply: liveTracks.length ? `OpenTune Mini curated ${liveTracks.length} live tracks for "${cleanTopic.slice(0, 28)}".` : 'OpenTune Mini built a local mix for you.',
          djIntro: `OpenTune Mini built a mix for "${cleanTopic.slice(0, 32)}".`,
          action: null,
          tracks: liveTracks.length ? liveTracks : [
            { title: 'Chaleya', artist: 'Arijit Singh', reason: 'Smooth upbeat vibe' },
            { title: '295', artist: 'Sidhu Moose Wala', reason: 'High-energy anthem' },
            { title: 'Blinding Lights', artist: 'The Weeknd', reason: 'Synth drive hit' },
            { title: 'Brown Rang', artist: 'Yo Yo Honey Singh', reason: 'Classic party track' }
          ]
        }),
        provider: 'opentune_mini',
        model: liveTracks.length ? 'opentune-mini-live' : 'opentune-mini-v1'
      };
    }
    const pred = predictTrainedIntent(userMsg);
    if (pred && !['play_song', 'song_search', 'web_search'].includes(pred.intent)) {
      return {
        text: JSON.stringify({ reply: pred.reply, action: pred.action || null }),
        provider: 'opentune_mini',
        model: 'opentune-mini-v2'
      };
    }
    const musicQ = extractDesktopMusicIntentQuery(userMsg, pred?.intent);
    if (musicQ) {
      const wantsPlaylist = /\b(?:playlist|mix|album|jukebox|songs|gaane)\b/i.test(userMsg);
      if (ytmusic?.search) {
        try {
          const allRes = await ytmusic.search(musicQ, 'all');
          const songsList = Array.isArray(allRes) ? allRes : (Array.isArray(allRes?.songs) ? allRes.songs : []);
          const firstSong = songsList.find(s => s && s.title);
          if (wantsPlaylist) {
            return {
              text: JSON.stringify({
                reply: firstSong ? `Playing "${musicQ}" mix starting with ${firstSong.title}.` : `Playing "${musicQ}" playlist.`,
                action: { type: 'play_playlist', name: musicQ }
              }),
              provider: 'opentune_mini',
              model: 'opentune-mini-live'
            };
          }
          if (firstSong) {
            const fullQ = firstSong.artist ? `${firstSong.title} ${firstSong.artist}` : firstSong.title;
            return {
              text: JSON.stringify({
                reply: `Playing "${firstSong.title}"${firstSong.artist ? ` by ${firstSong.artist}` : ''}.`,
                action: { type: 'play_song', query: fullQ }
              }),
              provider: 'opentune_mini',
              model: 'opentune-mini-live'
            };
          }
        } catch (_) {}
      }
      return {
        text: JSON.stringify({
          reply: `Searching and playing "${musicQ}".`,
          action: wantsPlaylist ? { type: 'play_playlist', name: musicQ } : { type: 'play_song', query: musicQ }
        }),
        provider: 'opentune_mini',
        model: 'opentune-mini-live'
      };
    }
    const ws = await webSearch(userMsg).catch(() => ({ answer: '' }));
    if (ws?.answer) {
      return {
        text: JSON.stringify({ reply: ws.answer, action: null }),
        provider: 'opentune_mini',
        model: 'opentune-mini-web'
      };
    }
    if (pred?.reply) {
      return {
        text: JSON.stringify({ reply: pred.reply, action: pred.action || null }),
        provider: 'opentune_mini',
        model: 'opentune-mini-v2'
      };
    }
    return {
      text: JSON.stringify({
        reply: "I'm OpenTune Mini (Instant Engine). Ask me to play any song, control playback, or ask a question!",
        action: null
      }),
      provider: 'opentune_mini',
      model: 'opentune-mini-v1'
    };
  }
  const providerMeta = PROVIDERS[cfg.provider] || PROVIDERS.pollinations;
  const temperature = typeof opts.temperature === 'number' ? opts.temperature : cfg.temperature;
  const timeoutMs = opts.timeoutMs || 28000;

  const attempts = [];

  if (cfg.provider === 'custom' && cfg.customEndpoint) {
    attempts.push({
      provider: 'custom',
      endpoint: cfg.customEndpoint,
      apiKey: cfg.apiKey || '',
      model: cfg.model || 'gpt-4o-mini'
    });
  } else if (cfg.provider !== 'pollinations') {
    if (!cfg.apiKey && opts.isTest) {
      throw new Error(`Please paste your ${providerMeta.label} API key first, then click Test Connection.`);
    }
    if (cfg.apiKey) {
      const primaryModel = cfg.model || providerMeta.defaultModel;
      attempts.push({
        provider: cfg.provider,
        endpoint: providerMeta.endpoint,
        apiKey: cfg.apiKey,
        model: primaryModel
      });
      // For Gemini, try alternate current free models before failing
      if (cfg.provider === 'gemini') {
        for (const alt of providerMeta.models.filter(m => m !== primaryModel)) {
          attempts.push({
            provider: 'gemini',
            endpoint: providerMeta.endpoint,
            apiKey: cfg.apiKey,
            model: alt
          });
        }
      }
    }
  }

  // Only fall back to free Pollinations when using Pollinations directly OR when no key is set (never hide a real BYOK error during test or active key use)
  const shouldFallbackToPollinations = cfg.provider === 'pollinations' || (!opts.isTest && !cfg.apiKey);
  if (shouldFallbackToPollinations) {
    attempts.push({
      provider: 'pollinations',
      endpoint: PROVIDERS.pollinations.endpoint,
      apiKey: '',
      model: 'openai-fast'
    });
  }

  let lastErr = null;
  let firstErr = null;
  let retried503 = false;
  let didGeminiDiscovery = false;
  for (let i = 0; i < attempts.length; i++) {
    const attempt = attempts[i];
    try {
      const text = await fetchOpenAiCompatible({
        endpoint: attempt.endpoint,
        apiKey: attempt.apiKey,
        model: attempt.model,
        messages,
        temperature,
        timeoutMs
      });
      return {
        text,
        provider: attempt.provider,
        model: attempt.model
      };
    } catch (err) {
      if (!firstErr) firstErr = err;
      lastErr = err;
      console.warn(`[AI] ${attempt.provider}/${attempt.model} failed:`, err.message);

      // If Gemini returns 404, auto-discover live models enabled for this user's exact API key
      if (attempt.provider === 'gemini' && /HTTP 404|NOT_FOUND|no longer available/i.test(err.message) && !didGeminiDiscovery && attempt.apiKey) {
        didGeminiDiscovery = true;
        const discovered = await discoverGeminiModels(attempt.apiKey);
        const alreadyTried = new Set(attempts.map(a => a.model));
        for (const m of discovered) {
          if (!alreadyTried.has(m)) {
            attempts.push({
              provider: 'gemini',
              endpoint: attempt.endpoint,
              apiKey: attempt.apiKey,
              model: m
            });
          }
        }
      }

      // Clean handling for Pollinations rate limits / temporary 503 busy spikes
      if (attempt.provider === 'pollinations') {
        if (/HTTP 503|SERVICE_UNAVAILABLE/i.test(err.message) && !retried503) {
          const match = err.message.match(/Retry after\s*(\d+)s/i);
          const waitSec = Math.min(12, Math.max(2, match ? Number(match[1]) : 5));
          retried503 = true;
          await new Promise(r => setTimeout(r, waitSec * 1000));
          i--; // Retry same model once after waiting
          continue;
        }
        if (/FREE_LIMIT|HTTP 402|HTTP 429/i.test(err.message)) {
          throw new Error('Free cloud AI is cooling down right now. Wait ~45s or add a free Groq / Gemini / OpenRouter key in AI Settings.');
        }
        if (/HTTP 503|SERVICE_UNAVAILABLE/i.test(err.message)) {
          throw new Error('Pollinations free cloud is temporarily busy (503). Retry in a few seconds, or add a free Groq / Gemini / OpenRouter key in AI Settings.');
        }
      }
    }
  }

  const reportedErr = opts.isTest && firstErr ? firstErr : lastErr;
  throw new Error(reportedErr ? `AI unavailable: ${reportedErr.message}` : 'AI request failed');
}

function buildContextSummary(context = {}) {
  const lines = [];
  if (context.currentTrack?.title) {
    lines.push(`Now Playing: "${context.currentTrack.title}" by ${context.currentTrack.artist || 'Unknown'}`);
  }
  if (Array.isArray(context.recentTracks) && context.recentTracks.length > 0) {
    const sample = context.recentTracks.slice(0, 8).map(t => `"${t.title}" (${t.artist || 'Unknown'})`).join(', ');
    lines.push(`Recent Listening: ${sample}`);
  }
  if (Array.isArray(context.likedSample) && context.likedSample.length > 0) {
    const sample = context.likedSample.slice(0, 6).map(t => `"${t.title}" (${t.artist || 'Unknown'})`).join(', ');
    lines.push(`Liked Songs Sample: ${sample}`);
  }
  return lines.join('\n');
}

async function chat({ messages = [], context = {} }) {
  const contextSummary = buildContextSummary(context);
  const systemPrompt = [
    'You are OpenTune AI, a friendly, sharp, concise voice & chat music assistant built inside the OpenTune music player.',
    'You can control the app directly, discover music, match moods, explain songs/genres, and build playlists.',
    contextSummary ? `\nCurrent user listening context:\n${contextSummary}` : '',
    '\nIMPORTANT: Always respond with valid JSON ONLY (no markdown fences) in this exact shape:',
    '{"reply":"short natural answer","action":null,"playlistTitle":"optional catchy title","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"brief 3-7 word vibe note"}]}',
    'Optional "action" object when user wants to control OpenTune:',
    '- {"type":"play_song","query":"song title artist"}',
    '- {"type":"play_playlist","name":"playlist name"}',
    '- {"type":"pause"} | {"type":"resume"} | {"type":"next"} | {"type":"previous"}',
    '- {"type":"set_volume","value":50} | {"type":"toggle_mute"}',
    '- {"type":"toggle_shuffle","value":true} | {"type":"like_current"}',
    '- {"type":"navigate","view":"home|search|playlists|liked|history|stats|settings|ai"}',
    'Keep "reply" concise (1-2 sentences) so it sounds great when spoken aloud. Set "action": null if no app action is requested.'
  ].filter(Boolean).join('\n');

  const trimmedHistory = Array.isArray(messages)
    ? messages.slice(-10).map(m => ({
        role: m.role === 'assistant' ? 'assistant' : 'user',
        content: String(m.content || '').slice(0, 1500)
      }))
    : [];

  const result = await callAi([
    { role: 'system', content: systemPrompt },
    ...trimmedHistory
  ]);

  const parsed = extractJsonObject(result.text);
  if (parsed && typeof parsed.reply === 'string') {
    return {
      ok: true,
      reply: parsed.reply,
      action: parsed.action && typeof parsed.action === 'object' ? parsed.action : null,
      playlistTitle: typeof parsed.playlistTitle === 'string' ? parsed.playlistTitle : '',
      tracks: Array.isArray(parsed.tracks)
        ? parsed.tracks
            .filter(t => t && t.title)
            .slice(0, 12)
            .map(t => ({
              title: String(t.title).trim(),
              artist: String(t.artist || '').trim(),
              reason: String(t.reason || '').trim()
            }))
        : [],
      provider: result.provider,
      model: result.model
    };
  }

  return {
    ok: true,
    reply: result.text,
    playlistTitle: '',
    tracks: [],
    provider: result.provider,
    model: result.model
  };
}

async function generatePlaylist({ prompt, count = 12, seedTracks = [] }) {
  const safeCount = Math.min(25, Math.max(5, Number(count) || 12));
  const seedText = Array.isArray(seedTracks) && seedTracks.length > 0
    ? `\nUser vibe reference tracks: ${seedTracks.slice(0, 6).map(t => `"${t.title}" by ${t.artist || ''}`).join(', ')}`
    : '';

  const systemPrompt = [
    'You are OpenTune AI Playlist Curator.',
    `Create a cohesive playlist of exactly ${safeCount} real, playable songs matching the user prompt.${seedText}`,
    'Respond with valid JSON ONLY (no markdown fences):',
    '{"title":"Catchy Playlist Title","description":"1 concise sentence describing the vibe","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"short reason"}]}'
  ].join('\n');

  const result = await callAi([
    { role: 'system', content: systemPrompt },
    { role: 'user', content: String(prompt || 'Feel-good late night drive').slice(0, 800) }
  ], { temperature: 0.75 });

  const parsed = extractJsonObject(result.text);
  if (!parsed || !Array.isArray(parsed.tracks) || parsed.tracks.length === 0) {
    throw new Error('AI returned an unexpected playlist format. Please try again.');
  }

  return {
    ok: true,
    title: String(parsed.title || 'AI Curated Mix').trim(),
    description: String(parsed.description || '').trim(),
    tracks: parsed.tracks
      .filter(t => t && t.title)
      .slice(0, safeCount)
      .map(t => ({
        title: String(t.title).trim(),
        artist: String(t.artist || '').trim(),
        reason: String(t.reason || '').trim()
      })),
    provider: result.provider,
    model: result.model
  };
}

async function analyzeLyrics({ title, artist, lyrics, mode = 'both', targetLanguage = 'English' }) {
  const cleanLyrics = String(lyrics || '').trim().slice(0, 6000);
  if (!cleanLyrics) {
    throw new Error('No lyrics available for this song yet.');
  }

  const modeInstruction = mode === 'translate'
    ? `Translate the lyrics naturally into ${targetLanguage}, keeping line breaks readable. Leave "meaning" empty.`
    : mode === 'explain'
      ? 'Explain the song meaning, themes, mood, and key lyrical metaphors concisely. Leave "translation" empty.'
      : `Provide BOTH: (1) a concise meaning/themes breakdown of the song, and (2) a natural translation into ${targetLanguage} keeping line breaks readable.`;

  const systemPrompt = [
    'You are OpenTune AI Lyrics Expert.',
    modeInstruction,
    'Respond with valid JSON ONLY (no markdown fences):',
    '{"mood":"2-4 words","meaning":"concise markdown-free explanation","keyLines":[{"line":"quote","note":"short insight"}],"translation":"translated lyrics with line breaks"}'
  ].join('\n');

  const userMsg = `Song: "${title || 'Unknown'}" by ${artist || 'Unknown'}\n\nLyrics:\n${cleanLyrics}`;
  const result = await callAi([
    { role: 'system', content: systemPrompt },
    { role: 'user', content: userMsg }
  ], { temperature: 0.45 });

  const parsed = extractJsonObject(result.text);
  if (parsed) {
    return {
      ok: true,
      mood: String(parsed.mood || '').trim(),
      meaning: String(parsed.meaning || '').trim(),
      keyLines: Array.isArray(parsed.keyLines) ? parsed.keyLines.slice(0, 5) : [],
      translation: String(parsed.translation || '').trim(),
      provider: result.provider,
      model: result.model
    };
  }

  return {
    ok: true,
    mood: '',
    meaning: mode === 'translate' ? '' : result.text,
    keyLines: [],
    translation: mode === 'translate' ? result.text : '',
    provider: result.provider,
    model: result.model
  };
}

async function aiDjQueue({ currentTrack, recentTracks = [], mood = '', count = 6 }) {
  const safeCount = Math.min(12, Math.max(3, Number(count) || 6));
  const contextLines = [];
  if (currentTrack?.title) {
    contextLines.push(`Currently Playing: "${currentTrack.title}" by ${currentTrack.artist || 'Unknown'}`);
  }
  if (recentTracks.length > 0) {
    contextLines.push(`Recently Played (avoid repeating): ${recentTracks.slice(0, 10).map(t => `"${t.title}" - ${t.artist || ''}`).join(', ')}`);
  }
  if (mood) {
    contextLines.push(`Requested DJ Vibe/Mood: ${mood}`);
  }

  const systemPrompt = [
    'You are OpenTune AI DJ. Queue seamless next tracks that flow smoothly in energy, tempo, and vibe.',
    contextLines.join('\n'),
    `Pick exactly ${safeCount} real songs that are NOT already in the recently played list.`,
    'Respond with valid JSON ONLY (no markdown fences):',
    '{"djIntro":"1 fun short DJ host line about this transition","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"short transition/vibe note"}]}'
  ].join('\n');

  const result = await callAi([
    { role: 'system', content: systemPrompt },
    { role: 'user', content: mood ? `Keep the vibe: ${mood}` : 'Pick the best next songs to keep the flow going.' }
  ], { temperature: 0.8 });

  const parsed = extractJsonObject(result.text);
  if (!parsed || !Array.isArray(parsed.tracks) || parsed.tracks.length === 0) {
    throw new Error('AI DJ could not generate queue picks right now.');
  }

  return {
    ok: true,
    djIntro: String(parsed.djIntro || 'Transitioning into your next set.').trim(),
    tracks: parsed.tracks
      .filter(t => t && t.title)
      .slice(0, safeCount)
      .map(t => ({
        title: String(t.title).trim(),
        artist: String(t.artist || '').trim(),
        reason: String(t.reason || '').trim()
      })),
    provider: result.provider,
    model: result.model
  };
}

async function listModels(configOverride = null) {
  const cfg = configOverride ? { ...getConfig(), ...configOverride } : getConfig();
  const provider = cfg.provider || 'pollinations';
  const apiKey = (cfg.apiKey && !cfg.apiKey.includes('••••')) ? cfg.apiKey.trim() : getConfig().apiKey;

  if (provider === 'opentune_mini') {
    return { ok: true, provider, models: [{ id: 'opentune-mini-v1', label: 'OpenTune Mini v1 (Inbuilt Offline)' }] };
  }

  if (provider === 'pollinations') {
    const res = await fetch('https://text.pollinations.ai/models');
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    const arr = Array.isArray(data) ? data : [data];
    const models = arr.filter(m => m && m.name).map(m => ({
      id: m.name,
      label: m.description ? `${m.name} — ${m.description.slice(0, 48)}` : m.name
    }));
    return { ok: true, provider, models };
  }

  if (provider === 'gemini') {
    if (!apiKey) throw new Error('Enter your Google AI Studio API key first (or Save it), then click Fetch Models.');
    const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}`);
    if (!res.ok) {
      const txt = await res.text().catch(() => '');
      throw new Error(`HTTP ${res.status}: ${txt.slice(0, 160)}`);
    }
    const data = await res.json();
    const list = Array.isArray(data?.models) ? data.models : [];
    const models = list
      .filter(m => Array.isArray(m.supportedGenerationMethods) && m.supportedGenerationMethods.includes('generateContent'))
      .map(m => {
        const id = String(m.name || '').replace(/^models\//, '');
        const label = m.displayName ? `${m.displayName} (${id})` : id;
        return { id, label };
      })
      .filter(m => m.id && !/embedding|imagen|veo|tts|aqa/i.test(m.id));
    return { ok: true, provider, models };
  }

  if (provider === 'groq') {
    if (!apiKey) throw new Error('Enter your Groq API key first, then click Fetch Models.');
    const res = await fetch('https://api.groq.com/openai/v1/models', {
      headers: { Authorization: `Bearer ${apiKey}` }
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    const models = (Array.isArray(data?.data) ? data.data : [])
      .filter(m => m?.id)
      .map(m => ({ id: m.id, label: m.id }));
    return { ok: true, provider, models };
  }

  if (provider === 'openrouter') {
    const res = await fetch('https://openrouter.ai/api/v1/models', {
      headers: apiKey ? { Authorization: `Bearer ${apiKey}` } : {}
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    const list = Array.isArray(data?.data) ? data.data : [];
    const free = list.filter(m => String(m?.id || '').endsWith(':free'));
    const chosen = free.length > 0 ? free : list.slice(0, 50);
    const models = chosen.map(m => ({
      id: m.id,
      label: m.name ? `${m.name} (${m.id})` : m.id
    }));
    return { ok: true, provider, models };
  }

  if (provider === 'custom' && cfg.customEndpoint) {
    const modelsUrl = cfg.customEndpoint.replace(/\/chat\/completions\/?$/i, '/models');
    const res = await fetch(modelsUrl, {
      headers: apiKey ? { Authorization: `Bearer ${apiKey}` } : {}
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    const models = (Array.isArray(data?.data) ? data.data : [])
      .filter(m => m?.id)
      .map(m => ({ id: m.id, label: m.id }));
    return { ok: true, provider, models };
  }

  throw new Error('Could not fetch models for this provider.');
}

async function testConnection(configOverride = null) {
  const start = Date.now();
  const result = await callAi(
    [{ role: 'user', content: 'Reply with just: OK' }],
    { configOverride, temperature: 0, timeoutMs: 15000, isTest: true }
  );
  return {
    ok: true,
    reply: result.text.slice(0, 60),
    provider: result.provider,
    model: result.model,
    latencyMs: Date.now() - start
  };
}

function isSpeechPackInstalled(packId) {
  if (!speechRootDir) return false;
  const dir = path.join(speechRootDir, packId);
  if (!fs.existsSync(dir)) return false;
  return ['am', 'conf', 'graph'].some((sub) => fs.existsSync(path.join(dir, sub)));
}

function listSpeechPacks() {
  return SPEECH_PACKS.map((p) => ({
    ...p,
    installed: isSpeechPackInstalled(p.id),
  }));
}

async function downloadSpeechPack(packId, onProgress) {
  const pack = SPEECH_PACKS.find((p) => p.id === packId);
  if (!pack) throw new Error('Unknown speech pack');
  if (!speechRootDir) throw new Error('AI storage not initialized');
  fs.mkdirSync(speechRootDir, { recursive: true });
  const zipPath = path.join(speechRootDir, `${pack.id}.zip`);
  const tmpDir = path.join(speechRootDir, `${pack.id}_tmp`);
  const finalDir = path.join(speechRootDir, pack.id);

  try { fs.rmSync(tmpDir, { recursive: true, force: true }); } catch {}
  onProgress?.({ packId: pack.id, progress: 2, status: 'Connecting...' });

  const res = await fetch(pack.url, { signal: AbortSignal.timeout(120000) });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const total = Number(res.headers.get('content-length') || 0);
  const ws = fs.createWriteStream(zipPath);
  let received = 0;
  if (res.body && typeof res.body.getReader === 'function') {
    const reader = res.body.getReader();
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      ws.write(Buffer.from(value));
      received += value.byteLength;
      const pct = total > 0 ? Math.min(88, Math.round((received / total) * 88)) : 45;
      onProgress?.({ packId: pack.id, progress: pct, status: `Downloading (${Math.round(received / 1048576)} MB)...` });
    }
  } else {
    const buf = Buffer.from(await res.arrayBuffer());
    ws.write(buf);
  }
  await new Promise((resolve) => ws.end(resolve));

  onProgress?.({ packId: pack.id, progress: 92, status: 'Extracting offline model...' });
  fs.mkdirSync(tmpDir, { recursive: true });
  const { execFile } = require('child_process');
  await new Promise((resolve, reject) => {
    if (process.platform === 'win32') {
      execFile(
        'powershell.exe',
        ['-NoProfile', '-Command', `Expand-Archive -Path '${zipPath.replace(/'/g, "''")}' -DestinationPath '${tmpDir.replace(/'/g, "''")}' -Force`],
        (err) => (err ? reject(err) : resolve())
      );
    } else {
      execFile('unzip', ['-oq', zipPath, '-d', tmpDir], (err) => (err ? reject(err) : resolve()));
    }
  });

  // Unwrap single nested folder if present
  const entries = fs.readdirSync(tmpDir);
  let sourceDir = tmpDir;
  if (entries.length === 1) {
    const nested = path.join(tmpDir, entries[0]);
    if (fs.statSync(nested).isDirectory()) sourceDir = nested;
  }
  try { fs.rmSync(finalDir, { recursive: true, force: true }); } catch {}
  fs.renameSync(sourceDir, finalDir);
  try { fs.rmSync(tmpDir, { recursive: true, force: true }); } catch {}
  try { fs.rmSync(zipPath, { force: true }); } catch {}

  onProgress?.({ packId: pack.id, progress: 100, status: 'Installed' });
  return listSpeechPacks();
}

function deleteSpeechPack(packId) {
  if (!speechRootDir) return listSpeechPacks();
  try { fs.rmSync(path.join(speechRootDir, packId), { recursive: true, force: true }); } catch {}
  return listSpeechPacks();
}

function getMiniModelStatus() {
  const installed = Boolean(miniModelPath && fs.existsSync(miniModelPath));
  let sizeKb = 0;
  if (installed) {
    try { sizeKb = Math.round(fs.statSync(miniModelPath).size / 1024); } catch {}
  }
  return { installed, sizeKb, name: 'OpenTune Mini v2 (<100MB)' };
}

async function downloadMiniModel() {
  if (!miniModelPath) throw new Error('AI storage not initialized');
  const bundled = path.join(__dirname, 'opentune-mini-v2.json');
  if (fs.existsSync(bundled)) {
    fs.copyFileSync(bundled, miniModelPath);
    miniModelCache = null;
  }
  return getMiniModelStatus();
}

function deleteMiniModel() {
  localLlmPipe = null;
  localLlmPipePromise = null;
  if (miniModelPath && fs.existsSync(miniModelPath)) {
    try { fs.unlinkSync(miniModelPath); } catch {}
  }
  if (hfCacheDir && fs.existsSync(hfCacheDir)) {
    try { fs.rmSync(hfCacheDir, { recursive: true, force: true }); } catch {}
  }
  return getMiniModelStatus();
}

async function webSearch(query) {
  const q = String(query || '').trim();
  if (!q) return { ok: false, answer: '' };
  let answer = '';
  try {
    const weatherMatch = q.match(/weather\s+(?:in|of|for|at)?\s*([a-zA-Z\s]{2,40})/i);
    if (weatherMatch && weatherMatch[1]) {
      const wr = await fetch(`https://wttr.in/${encodeURIComponent(weatherMatch[1].trim())}?format=3`, { signal: AbortSignal.timeout(3500) });
      if (wr.ok) {
        const wt = (await wr.text()).trim();
        if (wt && !wt.includes('Unknown location')) return { ok: true, answer: wt.slice(0, 320) };
      }
    }
  } catch {}
  try {
    const r = await fetch(
      `https://api.duckduckgo.com/?q=${encodeURIComponent(q)}&format=json&no_html=1&skip_disambig=1`,
      { signal: AbortSignal.timeout(4000) }
    );
    if (r.ok) {
      const d = await r.json();
      answer = d?.AbstractText || d?.Answer || d?.Definition || '';
    }
  } catch {}
  if (!answer) {
    try {
      const topic = q.replace(/^(?:who is|what is|tell me about|define|about|search|explain|when was|where is)\s+/i, '').trim() || q;
      const wr = await fetch(
        `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(topic)}&format=json&origin=*&srlimit=2`,
        { signal: AbortSignal.timeout(4500) }
      );
      if (wr.ok) {
        const w = await wr.json();
        const hits = w?.query?.search || [];
        if (hits.length) {
          answer = hits.map((h) => `${h.title}: ${String(h.snippet || '').replace(/<[^>]+>/g, '')}`).join('\n');
        }
      }
    } catch {}
  }
  return { ok: Boolean(answer), answer: String(answer || '').slice(0, 420) };
}

module.exports = {
  PROVIDERS,
  initAi,
  getConfig,
  getPublicConfig,
  saveConfig,
  chat,
  generatePlaylist,
  analyzeLyrics,
  aiDjQueue,
  listModels,
  testConnection,
  listSpeechPacks,
  downloadSpeechPack,
  deleteSpeechPack,
  getMiniModelStatus,
  downloadMiniModel,
  deleteMiniModel,
  webSearch
};
