export const STORAGE_KEYS = {
  ai: 'opentune_web_ai_cfg',
  playlists: 'opentune_web_playlists',
  liked: 'opentune_web_liked',
  recent: 'opentune_web_recent',
  theme: 'opentune_web_theme',
  installDismissed: 'opentune_web_ios_dismissed',
  speed: 'opentune_web_speed',
  playerStyle: 'opentune_web_player_style',
  playerBg: 'opentune_web_player_bg',
  sliderStyle: 'opentune_web_slider_style',
  cornerRadius: 'opentune_web_corner_radius',
  coverAnim: 'opentune_web_cover_anim',
  liquidGlass: 'opentune_web_liquid_glass',
  lyricsProvider: 'opentune_web_lyrics_provider',
  lyricsOffset: 'opentune_web_lyrics_offset',
  pauseHistory: 'opentune_web_pause_history',
  playCount: 'opentune_web_play_count',
  accountName: 'opentune_web_account_name',
  ytCookie: 'opentune_web_yt_cookie',
  micId: 'opentune_web_mic_id',
};

export const PROVIDERS = {
  pollinations: { label: 'Pollinations AI', endpoint: 'https://text.pollinations.ai/openai', defaultModel: 'openai-fast' },
  gemini: { label: 'Google Gemini', endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', defaultModel: 'gemini-3.1-flash-lite-preview' },
  groq: { label: 'Groq', endpoint: 'https://api.groq.com/openai/v1/chat/completions', defaultModel: 'llama-3.3-70b-versatile' },
  openrouter: { label: 'OpenRouter', endpoint: 'https://openrouter.ai/api/v1/chat/completions', defaultModel: 'meta-llama/llama-3.3-70b-instruct:free' },
  custom: { label: 'Custom', endpoint: '', defaultModel: '' },
};

export const PIPED_INSTANCES = [
  'https://pipedapi.kavin.rocks',
  'https://pipedapi.adminforge.de',
  'https://api.piped.yt',
];

export const HOME_CHIPS = [
  { label: 'All', query: 'trending hindi english songs' },
  { label: 'Romance', query: 'romantic hits bollywood english' },
  { label: 'Feel good', query: 'feel good pop hits' },
  { label: 'Relax', query: 'chill relaxing lofi beats' },
  { label: 'Energize', query: 'gym workout hype songs' },
  { label: 'Party', query: 'party dance hits' },
  { label: 'Bollywood', query: 'latest bollywood hits 2026' },
  { label: 'Punjabi', query: 'punjabi hits latest' },
];

export const THEMES = [
  { id: 'rustle', label: 'Rustle (Default Dark)' },
  { id: 'rustle-black', label: 'Pure Black (AMOLED)' },
  { id: 'ocean', label: 'Ocean Blue' },
  { id: 'spotify', label: 'Spotify Green' },
  { id: 'tokyo', label: 'Tokyo Night' },
  { id: 'crimson', label: 'Crimson Red' },
  { id: 'lavender', label: 'Lavender Haze' },
];

export const PLAYER_STYLES = [
  { id: 'v4', name: 'V4 Classic', desc: 'Squircle' },
  { id: 'v8', name: 'V8 Apple', desc: 'Full Bleed' },
  { id: 'spotify', name: 'Spotify', desc: 'Clean' },
  { id: 'v2', name: 'V2 Pill', desc: 'Expressive' },
];

export const PLAYER_BGS = [
  { id: 'glow-animated', label: 'Animated Glow (Default)' },
  { id: 'blur', label: 'Blurred Cover Art' },
  { id: 'blur-gradient', label: 'Blur + Gradient' },
  { id: 'gradient', label: 'Extracted Gradient' },
  { id: 'default', label: 'Solid / Pure Black' },
];

export const SLIDER_STYLES = [
  { id: 'standard', name: 'Standard', desc: 'M3 Track' },
  { id: 'wavy', name: 'Wavy', desc: 'Squiggly' },
  { id: 'thick', name: 'Thick', desc: 'Apple' },
  { id: 'simple', name: 'Simple', desc: 'Slim' },
];

export const LYRICS_PROVIDERS = [
  { id: 'auto', label: 'Auto (LRCLIB, NetEase, KuGou, Lyrics.ovh)' },
  { id: 'lrclib', label: 'LRCLIB (Synced)' },
  { id: 'netease', label: 'NetEase (Synced)' },
  { id: 'kugou', label: 'KuGou (Synced)' },
  { id: 'lyricsovh', label: 'Lyrics.ovh (Plain)' },
];

export function loadJson(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    return raw ? JSON.parse(raw) : fallback;
  } catch {
    return fallback;
  }
}

export function saveJson(key, val) {
  try {
    localStorage.setItem(key, JSON.stringify(val));
  } catch {}
}
