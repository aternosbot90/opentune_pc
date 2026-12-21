import { PROVIDERS } from './constants';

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
