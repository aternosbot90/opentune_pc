export const STORAGE_KEYS = {
  ai: 'opentune_web_ai_cfg',
  playlists: 'opentune_web_playlists',
  liked: 'opentune_web_liked',
  recent: 'opentune_web_recent',
  theme: 'opentune_web_theme',
  dynamicTheme: 'opentune_web_dynamic_theme',
  pureBlack: 'opentune_web_pure_black',
  customSeed: 'opentune_web_custom_seed',
  installDismissed: 'opentune_web_ios_dismissed',
  speed: 'opentune_web_speed',
  playerStyle: 'opentune_web_player_style',
  uiThemeStyle: 'opentune_web_ui_style',
  playerBg: 'opentune_web_player_bg',
  playerButtonsStyle: 'opentune_web_player_buttons_style',
  sliderStyle: 'opentune_web_slider_style',
  cornerRadius: 'opentune_web_corner_radius',
  blurRadius: 'opentune_web_blur_radius',
  disableBlur: 'opentune_web_disable_blur',
  coverAnim: 'opentune_web_cover_anim',
  liquidGlass: 'opentune_web_liquid_glass',
  showHomeChips: 'opentune_web_show_home_chips',
  audioQuality: 'opentune_web_audio_quality',
  eqPreset: 'opentune_web_eq_preset',
  skipSilence: 'opentune_web_skip_silence',
  persistentQueue: 'opentune_web_persistent_queue',
  contentCountry: 'opentune_web_content_country',
  autoRegion: 'opentune_web_auto_region',
  contentLang: 'opentune_web_content_lang',
  hideExplicit: 'opentune_web_hide_explicit',
  hideVideo: 'opentune_web_hide_video',
  lyricsProvider: 'opentune_web_lyrics_provider',
  lyricsFont: 'opentune_web_lyrics_font',
  lyricsAnimStyle: 'opentune_web_lyrics_anim_style',
  lyricsFontSize: 'opentune_web_lyrics_font_size',
  lyricsOffset: 'opentune_web_lyrics_offset',
  showCodecOnPlayer: 'opentune_web_show_codec',
  seekExtraSeconds: 'opentune_web_seek_extra',
  pauseHistory: 'opentune_web_pause_history',
  playCount: 'opentune_web_play_count',
  accountName: 'opentune_web_account_name',
  ytCookie: 'opentune_web_yt_cookie',
  micId: 'opentune_web_mic_id',
};

export const PROVIDERS = {
  opentune_mini: { label: 'OpenTune Mini (Inbuilt Offline)', endpoint: 'local://opentune-mini', defaultModel: 'opentune-mini-v1' },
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
  { id: 'rustle', label: 'Rustle (Default)' },
  { id: 'studio-light', label: 'Studio Label (Light)' },
  { id: 'studio-dark', label: 'Studio Label (Dark)' },
  { id: 'bitchord', label: 'BitChord (Apple Music)' },
  { id: 'monet', label: 'Monet (Dynamic Song Theme)' },
  { id: 'ocean', label: 'Ocean Blue' },
  { id: 'spotify', label: 'Spotify Green' },
  { id: 'tokyo', label: 'Tokyo Night' },
  { id: 'crimson', label: 'Crimson Red' },
  { id: 'lavender', label: 'Lavender Haze' },
  { id: 'amber', label: 'Sunset Amber' },
  { id: 'emerald', label: 'Emerald Mint' },
  { id: 'custom', label: 'Custom Monet Color' },
];

export const PLAYER_STYLES = [
  { id: 'v4', name: 'V4 Classic', desc: 'Squircle (Default)' },
  { id: 'v8', name: 'V8 Apple', desc: 'Full Bleed' },
  { id: 'v7', name: 'V7 Cinematic', desc: 'Backdrop' },
  { id: 'spotify', name: 'Spotify', desc: 'Clean' },
  { id: 'v2', name: 'V2 Pill', desc: 'Expressive' },
  { id: 'v3', name: 'V3 Minimal', desc: 'Compact' },
];

export const UI_THEME_STYLES = [
  { id: 'default', name: 'Default', desc: 'OpenTune Expressive' },
  { id: 'studio', name: 'Studio Label', desc: 'Orange & Stone Dashboard' },
  { id: 'bitchord', name: 'BitChord', desc: 'Apple Music Glass' },
  { id: 'liquid-glass', name: 'Liquid Glass', desc: 'Refractive Blur' },
  { id: 'hairline', name: 'Hairline', desc: '1px Crisp Minimal' },
  { id: 'spectral', name: 'Spectral Glow', desc: 'Perceptual Aura' },
  { id: 'impeccable', name: 'Impeccable', desc: 'Editorial Motion' },
];

export const PLAYER_BGS = [
  { id: 'glow-animated', label: 'Glow Animated (Default)' },
  { id: 'glow', label: 'Glow Static' },
  { id: 'blur', label: 'Blurred Cover Art' },
  { id: 'blur-gradient', label: 'Blur + Gradient' },
  { id: 'gradient', label: 'Extracted Gradient' },
  { id: 'coloring', label: 'Coloring' },
  { id: 'default', label: 'Solid / Pure Black' },
];

export const SLIDER_STYLES = [
  { id: 'standard', name: 'Standard', desc: 'M3 Track' },
  { id: 'wavy', name: 'Wavy', desc: 'Squiggly' },
  { id: 'thick', name: 'Thick', desc: 'Apple' },
  { id: 'circular', name: 'Circular', desc: 'Dot Thumb' },
  { id: 'simple', name: 'Simple', desc: 'Slim' },
];

export const LYRICS_FONTS = [
  { id: 'default', label: 'Default (Inter / SF)', css: "'Inter', -apple-system, BlinkMacSystemFont, sans-serif" },
  { id: 'sf-pro', label: 'Apple SF Pro', css: "-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Inter', sans-serif" },
  { id: 'serif', label: 'Editorial Serif', css: "'Playfair Display', Georgia, 'Times New Roman', serif" },
  { id: 'rounded', label: 'Rounded UI', css: "'SF Pro Rounded', 'Nunito', 'Inter', system-ui, sans-serif" },
  { id: 'mono', label: 'Monospace', css: "'JetBrains Mono', ui-monospace, SFMono-Regular, Menlo, monospace" },
];

export const EQ_PRESETS = [
  { id: 'flat', label: 'Flat (Default)' },
  { id: 'bass', label: 'Bass Boost' },
  { id: 'pop', label: 'Pop' },
  { id: 'rock', label: 'Rock' },
  { id: 'vocal', label: 'Vocal / Clear' },
  { id: 'club', label: 'Club / Party' },
];

export const LYRICS_PROVIDERS = [
  { id: 'auto', label: 'Auto (YouTube Music, BetterLyrics, LRCLIB, NetEase...)' },
  { id: 'ytmusic', label: 'YouTube Music (Synced)' },
  { id: 'betterlyrics', label: 'BetterLyrics (Synced)' },
  { id: 'lrclib', label: 'LRCLIB (Synced)' },
  { id: 'netease', label: 'NetEase (Synced)' },
  { id: 'kugou', label: 'KuGou (Synced)' },
  { id: 'lyricsovh', label: 'Lyrics.ovh (Plain)' },
];

export const LYRICS_ANIM_STYLES = [
  { id: 'apple', label: 'Apple Music (Scale + Glow)' },
  { id: 'glow', label: 'Glow Focus' },
  { id: 'slide', label: 'Slide Up' },
  { id: 'none', label: 'Instant (No Animation)' },
];

export const COUNTRIES = [
  { id: 'IN', label: 'India (IN)' },
  { id: 'US', label: 'United States (US)' },
  { id: 'GB', label: 'United Kingdom (GB)' },
  { id: 'CA', label: 'Canada (CA)' },
  { id: 'AU', label: 'Australia (AU)' },
  { id: 'AE', label: 'United Arab Emirates (AE)' },
  { id: 'SG', label: 'Singapore (SG)' },
  { id: 'DE', label: 'Germany (DE)' },
  { id: 'FR', label: 'France (FR)' },
  { id: 'JP', label: 'Japan (JP)' },
  { id: 'KR', label: 'South Korea (KR)' },
  { id: 'BR', label: 'Brazil (BR)' },
  { id: 'PK', label: 'Pakistan (PK)' },
  { id: 'BD', label: 'Bangladesh (BD)' },
  { id: 'NP', label: 'Nepal (NP)' },
  { id: 'LK', label: 'Sri Lanka (LK)' },
  { id: 'MY', label: 'Malaysia (MY)' },
  { id: 'ID', label: 'Indonesia (ID)' },
  { id: 'NL', label: 'Netherlands (NL)' },
  { id: 'IT', label: 'Italy (IT)' },
  { id: 'ES', label: 'Spain (ES)' },
  { id: 'SE', label: 'Sweden (SE)' },
  { id: 'MX', label: 'Mexico (MX)' },
  { id: 'ZA', label: 'South Africa (ZA)' },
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
