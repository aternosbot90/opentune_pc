import { PROVIDERS } from './constants';
import { generateLocalLlmReply } from './localLlm';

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

export async function callAi(aiConfig, messages, temp = 0.7) {
  if (aiConfig?.provider === 'opentune_mini') {
    const sys = String(messages?.find((m) => m.role === 'system')?.content || '');
    const userMsg = String([...(messages || [])].reverse().find((m) => m.role === 'user')?.content || '');
    if (sys.includes('"tracks"') && sys.includes('JSON')) {
      const cleanPrompt = userMsg.replace(/Now playing:.*?Vibe:/i, '').trim() || 'OpenTune Mix';
      return JSON.stringify({
        title: `${cleanPrompt.slice(0, 26)} Mix`,
        intro: `OpenTune Mini built a local mix for "${cleanPrompt.slice(0, 40)}".`,
        description: 'Generated offline by OpenTune Mini',
        tracks: [
          { title: 'Chaleya', artist: 'Arijit Singh' },
          { title: 'Kesariya', artist: 'Arijit Singh' },
          { title: '295', artist: 'Sidhu Moose Wala' },
          { title: 'Blinding Lights', artist: 'The Weeknd' },
          { title: 'Brown Rang', artist: 'Yo Yo Honey Singh' },
          { title: 'Apna Bana Le', artist: 'Arijit Singh' },
        ],
      });
    }
    if (localStorage.getItem('opentune_web_mini_model_v2') === '1') {
      try {
        const reply = await generateLocalLlmReply(userMsg);
        if (reply) return reply;
      } catch {}
    }
    return "I'm OpenTune Mini. Download the ~90 MB Neural LLM in Settings → OpenTune AI & Voice for full offline ChatGPT-style talking!";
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
