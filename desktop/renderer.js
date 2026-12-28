// OpenTune PC Desktop Renderer
// Full parity with OpenTune Android (Material 3 Expressive, Lyrics, History, Stats, Playlists, Sleep Timer, Radio)

// Global safety net to prevent any UI or rendering error from crashing the window
window.onerror = function (message, source, lineno, colno, error) {
  console.warn('Safely recovered renderer error:', message, error);
  return true;
};
window.addEventListener('unhandledrejection', function (event) {
  console.warn('Safely recovered unhandled rejection in renderer:', event.reason);
  event.preventDefault();
});

// State
let currentPlaybackSpeed = 1.0;
// High-Resolution Cover Art Helper
function cleanArtistName(raw) {
  if (!raw || typeof raw !== 'string') return '';
  let cleaned = raw
    .replace(/\s*[•|·\-–—]\s*\d[\d.,]*\s*[KMB]?(?:\s*(?:views?|plays?))?\b/gi, '')
    .replace(/\b\d[\d.,]*\s*[KMB]?\s*(?:views?|plays?)\b/gi, '')
    .replace(/\s+\d+(?:[.,]\d+)?\s*[KMB]\b/gi, '')
    .replace(/\s*[-–—:]\s*topic\b/gi, '')
    .replace(/\s*\(topic\)\s*/gi, '')
    .replace(/\bTopic\b/gi, '')
    .replace(/\s+official(?:\s+channel)?\b/gi, '')
    .replace(/\s+records\b/gi, '')
    .replace(/(?:Official|Music|VEVO)$/i, '')
    .replace(/\s+(?:VEVO|Official|Music)\b/gi, '')
    .replace(/\s*[-–—]\s*$/g, '')
    .replace(/\s{2,}/g, ' ')
    .trim();
  return cleaned || raw.trim();
}

function upgradeCover(url, size = 544) {
  if (!url || typeof url !== 'string') return 'assets/icon.png';
  let clean = url.trim();
  if (clean.startsWith('//')) clean = 'https:' + clean;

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

function isYtVideoThumb(url) {
  if (!url || typeof url !== 'string') return false;
  return /i\.ytimg\.com\/vi\//i.test(url) || /ytimg\.com/i.test(url);
}

function handleCoverError(img) {
  if (!img || !img.src) return;
  const src = img.src;
  if (src.includes('maxresdefault.jpg')) {
    img.src = src.replace('maxresdefault.jpg', 'hq720.jpg');
  } else if (src.includes('hq720.jpg')) {
    img.src = src.replace('hq720.jpg', 'sddefault.jpg');
  } else if (src.includes('sddefault.jpg')) {
    img.src = src.replace('sddefault.jpg', 'hqdefault.jpg');
  } else if (!src.includes('assets/icon.png')) {
    img.src = 'assets/icon.png';
  }
}

const state = {
  currentTrack: null,
  queue: [],
  queueIndex: -1,
  shuffleBag: [],
  shuffleHistory: [],
  shuffleForwardStack: [],
  priorityNextIndices: [],
  queueEditing: false,
  npQueueEditing: false,
  showPlayedInQueue: false,
  playRequestToken: 0,
  searchRequestToken: 0,
  isPlaying: false,
  isShuffle: false,
  repeatMode: 'none', // 'none' | 'all' | 'one'
  volume: 0.8,
  isMuted: false,
  previousVolume: 0.8,
  likedSongs: new Set(),
  likedSongsData: [],
  currentLyrics: [],
  rawLyricsText: '',
  lyricsSource: null,
  lyricsOffset: 0,
  activeLyricsIndex: -1,
  activePanel: null, // null | 'lyrics' | 'queue'
  history: ['home'],
  historyIndex: 0,
  userProfile: null,
  selectedContextTrack: null,
  activePlaylistId: null
};

function showToast(message, type = 'info', durationMs = 3600, action = null) {
  const container = document.getElementById('toast-container');
  if (!container) return;

  const toast = document.createElement('div');
  toast.className = `toast toast-${type}`;

  const msgSpan = document.createElement('span');
  msgSpan.textContent = message;
  toast.appendChild(msgSpan);

  if (action && typeof action.onClick === 'function' && action.label) {
    const actBtn = document.createElement('button');
    actBtn.className = 'toast-action-btn';
    actBtn.type = 'button';
    actBtn.textContent = action.label;
    actBtn.addEventListener('click', () => {
      action.onClick();
      toast.remove();
    });
    toast.appendChild(actBtn);
  }

  container.appendChild(toast);
  setTimeout(() => {
    toast.style.opacity = '0';
    toast.style.transform = 'translateY(8px)';
    toast.style.transition = 'opacity 0.2s ease, transform 0.2s ease';
    setTimeout(() => toast.remove(), 220);
  }, durationMs);
}

// DOM Elements
const audio = document.getElementById('audio-player');
const searchInput = document.getElementById('search-input');
const searchClearBtn = document.getElementById('search-clear-btn');
const suggestionsDropdown = document.getElementById('suggestions-dropdown');

// Window control & responsive navigation elements
document.getElementById('win-min')?.addEventListener('click', () => window.api.minimize());
document.getElementById('win-max')?.addEventListener('click', () => window.api.maximize());
document.getElementById('win-close')?.addEventListener('click', () => window.api.close());

const sidebarEl = document.querySelector('.sidebar');
const sidebarBackdropEl = document.getElementById('sidebar-backdrop');
function setMobileSidebarOpen(open) {
  if (sidebarEl) sidebarEl.classList.toggle('mobile-open', open);
  if (sidebarBackdropEl) sidebarBackdropEl.classList.toggle('active', open);
}
document.getElementById('mobile-nav-toggle')?.addEventListener('click', () => {
  setMobileSidebarOpen(!sidebarEl?.classList.contains('mobile-open'));
});
sidebarBackdropEl?.addEventListener('click', () => setMobileSidebarOpen(false));

// Mini-Player Toggle Integration
async function toggleMiniPlayerMode(forceState = null) {
  if (!window.api?.setMiniPlayer) return;
  try {
    const res = await window.api.setMiniPlayer({
      enable: forceState,
      alwaysOnTop: settings?.pipAlwaysOnTop !== false
    });
    applyMiniPlayerClass(!!res?.isMini);
  } catch (err) {
    console.warn('Mini player toggle error:', err);
  }
}

function applyMiniPlayerClass(isMini) {
  document.body.classList.toggle('mini-player-mode', isMini);
  if (isMini) {
    if (typeof closeNowPlaying === 'function') closeNowPlaying();
    if (typeof closeDrawer === 'function' && state.activePanel) closeDrawer();
  }
  const miniHeaderBtn = document.getElementById('header-mini-btn');
  if (miniHeaderBtn) {
    miniHeaderBtn.title = isMini ? 'Restore Full Window' : 'Toggle Mini-Player';
    miniHeaderBtn.classList.toggle('active', isMini);
  }
  const npMiniBtn = document.getElementById('np-mini-btn');
  if (npMiniBtn) npMiniBtn.classList.toggle('active', isMini);
  const plMiniBtn = document.getElementById('player-mini-btn');
  if (plMiniBtn) plMiniBtn.classList.toggle('active', isMini);
  if (typeof refreshVisualFrame === 'function') {
    setTimeout(() => {
      if (typeof invalidateWaveMetrics === 'function') invalidateWaveMetrics();
      refreshVisualFrame(true);
    }, 80);
  }
}

document.getElementById('sidebar-collapse-btn')?.addEventListener('click', () => {
  settings.compactSidebar = !settings.compactSidebar;
  saveSettings();
});

document.getElementById('player-mini-btn')?.addEventListener('click', () => toggleMiniPlayerMode());
document.getElementById('header-mini-btn')?.addEventListener('click', () => toggleMiniPlayerMode());
document.getElementById('np-mini-btn')?.addEventListener('click', () => toggleMiniPlayerMode(true));
window.api?.onMiniPlayerChange?.((isMini) => applyMiniPlayerClass(!!isMini));

// Sidebar Navigation
const navItems = document.querySelectorAll('.nav-item');
const views = document.querySelectorAll('.view-section');

function navigateTo(viewName, addToHistory = true) {
  setMobileSidebarOpen(false);
  navItems.forEach(item => {
    const isMatch = item.dataset.view === viewName;
    item.classList.toggle('active', isMatch);
    if ('selected' in item) item.selected = isMatch;
  });

  views.forEach(view => {
    view.classList.toggle('active', view.id === `view-${viewName}`);
  });

  if (addToHistory) {
    if (state.history[state.historyIndex] !== viewName) {
      state.history = state.history.slice(0, state.historyIndex + 1);
      state.history.push(viewName);
      state.historyIndex++;
    }
  }
  updateHistoryButtons();

  if (viewName === 'home') {
    if (document.getElementById('home-trending-list').children.length === 0) loadHomeFeed();
  } else if (viewName === 'explore') {
    loadExplore();
  } else if (viewName === 'charts') {
    loadCharts();
  } else if (viewName === 'search') {
    if (!currentSearchQuery) renderSearchDiscovery();
  } else if (viewName === 'liked') {
    renderLikedSongs();
  } else if (viewName === 'playlists') {
    loadPlaylists();
  } else if (viewName === 'history') {
    loadHistory();
  } else if (viewName === 'stats') {
    loadStats();
  } else if (viewName === 'settings') {
    initCustomSelects();
  }
}

navItems.forEach(item => {
  item.addEventListener('click', () => {
    navigateTo(item.dataset.view);
  });
});

// History Navigation (< >)
const navBack = document.getElementById('nav-back');
const navForward = document.getElementById('nav-forward');

function updateHistoryButtons() {
  if (navBack) navBack.disabled = state.historyIndex <= 0;
  if (navForward) navForward.disabled = state.historyIndex >= state.history.length - 1;
}

navBack?.addEventListener('click', () => {
  if (state.historyIndex > 0) {
    state.historyIndex--;
    navigateTo(state.history[state.historyIndex], false);
  }
});

navForward?.addEventListener('click', () => {
  if (state.historyIndex < state.history.length - 1) {
    state.historyIndex++;
    navigateTo(state.history[state.historyIndex], false);
  }
});

// Player Controls
const btnPlayPause = document.getElementById('btn-play-pause');
const iconPlay = document.getElementById('icon-play');
const iconPause = document.getElementById('icon-pause');
const btnPrev = document.getElementById('btn-prev');
const btnNext = document.getElementById('btn-next');
const btnShuffle = document.getElementById('btn-shuffle');
const btnRepeat = document.getElementById('btn-repeat');
const progressTrack = document.getElementById('progress-track');
const progressFill = document.getElementById('progress-fill');
const timeCurrent = document.getElementById('time-current');
const timeTotal = document.getElementById('time-total');
const volumeTrack = document.getElementById('volume-track');
const volumeFill = document.getElementById('volume-fill');
const btnMute = document.getElementById('btn-mute');

function formatTime(seconds) {
  if (isNaN(seconds) || seconds < 0) return '0:00';
  const mins = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60);
  return `${mins}:${secs < 10 ? '0' : ''}${secs}`;
}

function formatCompactNumber(num) {
  const n = Number(num);
  if (isNaN(n) || n === 0) return num || '--';
  if (n >= 1e9) return (n / 1e9).toFixed(1).replace(/\.0$/, '') + 'B';
  if (n >= 1e6) return (n / 1e6).toFixed(1).replace(/\.0$/, '') + 'M';
  if (n >= 1e3) return (n / 1e3).toFixed(1).replace(/\.0$/, '') + 'K';
  return n.toLocaleString();
}

function parseDurationToSeconds(dur) {
  if (!dur) return 180;
  const parts = dur.split(':').map(Number);
  if (parts.length === 2) return parts[0] * 60 + parts[1];
  if (parts.length === 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  return 180;
}

function formatTimeAgo(timestamp) {
  if (!timestamp) return 'Recently';
  const diff = Date.now() - timestamp;
  const mins = Math.floor(diff / 60000);
  if (mins < 1) return 'Just now';
  if (mins < 60) return `${mins}m ago`;
  const hours = Math.floor(mins / 60);
  if (hours < 24) return `${hours}h ago`;
  const days = Math.floor(hours / 24);
  if (days === 1) return 'Yesterday';
  return `${days}d ago`;
}

function parseColorToRgb(colorStr) {
  if (!colorStr || typeof colorStr !== 'string') return [237, 85, 100];
  const hexMatch = colorStr.trim().match(/^#([0-9a-f]{3}|[0-9a-f]{6})$/i);
  if (hexMatch) {
    let h = hexMatch[1];
    if (h.length === 3) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
  }
  const rgbMatch = colorStr.match(/rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/i);
  if (rgbMatch) {
    return [parseInt(rgbMatch[1], 10), parseInt(rgbMatch[2], 10), parseInt(rgbMatch[3], 10)];
  }
  return [237, 85, 100];
}

function clampThemeRgbForMode(r, g, b) {
  const isLight = typeof settings !== 'undefined' && settings.darkMode === 'light';
  let rr = Math.max(0, Math.min(255, r));
  let gg = Math.max(0, Math.min(255, g));
  let bb = Math.max(0, Math.min(255, b));

  // Gently boost chroma if too gray/muted so dynamic accents look vivid
  const avg = (rr + gg + bb) / 3;
  const maxDiff = Math.max(Math.abs(rr - avg), Math.abs(gg - avg), Math.abs(bb - avg));
  if (maxDiff > 4 && maxDiff < 38) {
    const boost = 38 / maxDiff;
    rr = Math.max(0, Math.min(255, Math.round(avg + (rr - avg) * boost)));
    gg = Math.max(0, Math.min(255, Math.round(avg + (gg - avg) * boost)));
    bb = Math.max(0, Math.min(255, Math.round(avg + (bb - avg) * boost)));
  }

  const lum = (rr * 299 + gg * 587 + bb * 114) / 1000;
  if (isLight && lum > 142) {
    const scale = 132 / Math.max(1, lum);
    rr = Math.round(rr * scale);
    gg = Math.round(gg * scale);
    bb = Math.round(bb * scale);
  } else if (!isLight && lum < 105) {
    const lift = lum < 20 ? 115 : (120 - lum);
    rr = Math.min(255, Math.round(rr + lift));
    gg = Math.min(255, Math.round(gg + lift));
    bb = Math.min(255, Math.round(bb + lift));
  }
  return [rr, gg, bb];
}

const m3eThemeEl = document.getElementById('m3e-theme');
const PURE_BLACK_TOKENS = {
  '--md-sys-color-surface': '#000000',
  '--md-sys-color-background': '#000000',
  '--md-sys-color-surface-dim': '#000000',
  '--md-sys-color-surface-container-lowest': '#000000',
  '--md-sys-color-surface-container-low': '#0a0a0a',
  '--md-sys-color-surface-container': '#111111',
  '--md-sys-color-surface-container-high': '#1a1a1a',
  '--md-sys-color-surface-container-highest': '#222222'
};

function rgbToHex(r, g, b) {
  return '#' + [r, g, b].map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, '0')).join('');
}

function applyThemeRgbAccent(r, g, b, isDynamic = false) {
  const [cr, cg, cb] = clampThemeRgbForMode(r, g, b);
  const isLight = typeof settings !== 'undefined' && settings.darkMode === 'light';
  const isPureBlack = typeof settings !== 'undefined' && settings.darkMode === 'pure-black';
  const highContrast = typeof settings !== 'undefined' && Boolean(settings.highContrast);

  // @m3e/web derives the full Material 3 tonal palette from the seed color.
  if (m3eThemeEl) {
    const hex = rgbToHex(cr, cg, cb);
    if (m3eThemeEl.color !== hex) m3eThemeEl.color = hex;
    const scheme = isLight ? 'light' : 'dark';
    if (m3eThemeEl.scheme !== scheme) m3eThemeEl.scheme = scheme;
    const contrast = highContrast ? 'high' : 'standard';
    if (m3eThemeEl.contrast !== contrast) m3eThemeEl.contrast = contrast;
  }

  const docStyle = document.documentElement.style;
  const accentHex = rgbToHex(cr, cg, cb);
  docStyle.setProperty('--rustle-accent', accentHex);
  docStyle.setProperty('--rustle-accent-rgb', `${cr}, ${cg}, ${cb}`);
  // Legacy glow/hover helpers (everything else maps to --md-sys-color-* in styles.css)
  docStyle.setProperty('--accent-glow', `rgba(${cr}, ${cg}, ${cb}, ${isLight ? 0.32 : 0.45})`);
  docStyle.setProperty('--accent-hover', isLight ? `rgba(${cr}, ${cg}, ${cb}, 0.88)` : `rgb(${Math.min(255, cr + 30)}, ${Math.min(255, cg + 30)}, ${Math.min(255, cb + 30)})`);

  // Pure-black (AMOLED) overrides the surface roles only.
  Object.entries(PURE_BLACK_TOKENS).forEach(([k, v]) => {
    if (isPureBlack) docStyle.setProperty(k, v);
    else docStyle.removeProperty(k);
  });

  const b1 = document.getElementById('ambient-blob-1');
  const b2 = document.getElementById('ambient-blob-2');
  const blobAlpha1 = isLight ? 0.28 : 0.42;
  const blobAlpha2 = isLight ? 0.2 : 0.32;
  if (b1) b1.style.background = `radial-gradient(circle, rgba(${cr}, ${cg}, ${cb}, ${blobAlpha1}) 0%, transparent 70%)`;
  if (b2) b2.style.background = `radial-gradient(circle, rgba(${Math.min(255, cr + 36)}, ${Math.max(0, cg - 16)}, ${Math.min(255, cb + 44)}, ${blobAlpha2}) 0%, transparent 70%)`;
}

// Dynamic Ambient Color Extractor (matches OpenTune Android PlayerColorExtractor.kt)
function extractAlbumColors(imgUrl) {
  if (!imgUrl || !settings.dynamicTheme) return;
  const sampleUrl = /^https?:\/\//i.test(imgUrl) ? upgradeCover(imgUrl, 120) : imgUrl;
  const img = new Image();
  img.crossOrigin = 'Anonymous';
  img.onload = () => {
    try {
      const canvas = document.createElement('canvas');
      canvas.width = 16;
      canvas.height = 16;
      const ctx = canvas.getContext('2d');
      ctx.drawImage(img, 0, 0, 16, 16);
      const data = ctx.getImageData(0, 0, 16, 16).data;
      let r = 0, g = 0, b = 0, count = 0;
      for (let i = 0; i < data.length; i += 4) {
        const brightness = (data[i] * 299 + data[i + 1] * 587 + data[i + 2] * 114) / 1000;
        if (brightness > 28 && brightness < 238) {
          r += data[i];
          g += data[i + 1];
          b += data[i + 2];
          count++;
        }
      }
      if (count > 0) {
        applyThemeRgbAccent(Math.round(r / count), Math.round(g / count), Math.round(b / count), true);
      }
    } catch (_) {}
  };
  img.onerror = () => {};
  img.src = sampleUrl;
}

// Listening History & Analytics Tracking Engine
function recordSongPlay(track) {
  if (!track || !track.id) return;

  // History record
  if (!settings.pauseHistory) {
    try {
      let history = JSON.parse(localStorage.getItem('opentune_history') || '[]');
      history = history.filter(t => t.id !== track.id);
      history.unshift({
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album || '',
        duration: track.duration || '',
        thumbnail: track.thumbnail || '',
        timestamp: Date.now()
      });
      if (history.length > 100) history = history.slice(0, 100);
      localStorage.setItem('opentune_history', JSON.stringify(history));
    } catch (_) {}
  }

  // Stats record
  try {
    let stats = { totalPlays: 0, totalSeconds: 0, songs: {}, artists: {} };
    const saved = localStorage.getItem('opentune_stats');
    if (saved) stats = { ...stats, ...JSON.parse(saved) };

    stats.totalPlays = (stats.totalPlays || 0) + 1;
    const sec = parseDurationToSeconds(track.duration);
    stats.totalSeconds = (stats.totalSeconds || 0) + sec;

    stats.songs = stats.songs || {};
    if (!stats.songs[track.id]) {
      stats.songs[track.id] = { ...track, playCount: 0 };
    }
    stats.songs[track.id].playCount++;

    stats.artists = stats.artists || {};
    if (track.artist) {
      stats.artists[track.artist] = (stats.artists[track.artist] || 0) + 1;
    }

    localStorage.setItem('opentune_stats', JSON.stringify(stats));
  } catch (_) {}
}

// Fisher-Yates Shuffle Bag & Queue Integrity Helpers
function rebuildShuffleBag(excludeIndex = state.queueIndex) {
  const prioritySet = new Set(state.priorityNextIndices || []);
  const indices = [];
  for (let i = 0; i < state.queue.length; i++) {
    if (i !== excludeIndex && !prioritySet.has(i)) indices.push(i);
  }
  for (let i = indices.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [indices[i], indices[j]] = [indices[j], indices[i]];
  }
  state.shuffleBag = indices;
}

function getNextShuffleIndex() {
  if (state.queue.length <= 1) return state.queue.length === 1 ? 0 : -1;
  state.shuffleBag = (state.shuffleBag || []).filter(i => i >= 0 && i < state.queue.length && i !== state.queueIndex);
  if (state.shuffleBag.length === 0) {
    rebuildShuffleBag(state.queueIndex);
  }
  return state.shuffleBag.length > 0 ? state.shuffleBag.shift() : -1;
}

function shiftQueueTrackingIndices(fromIdx, delta) {
  const shiftArr = (arr) => (arr || [])
    .map(i => (i >= fromIdx ? i + delta : i))
    .filter(i => i >= 0 && i < state.queue.length);
  state.priorityNextIndices = shiftArr(state.priorityNextIndices);
  state.shuffleBag = shiftArr(state.shuffleBag);
  state.shuffleHistory = shiftArr(state.shuffleHistory);
  state.shuffleForwardStack = shiftArr(state.shuffleForwardStack);
}

function removeIndexFromTracking(idx) {
  state.priorityNextIndices = (state.priorityNextIndices || []).filter(i => i !== idx);
  state.shuffleBag = (state.shuffleBag || []).filter(i => i !== idx);
  state.shuffleHistory = (state.shuffleHistory || []).filter(i => i !== idx);
  state.shuffleForwardStack = (state.shuffleForwardStack || []).filter(i => i !== idx);
}

function remapIndexOnMove(idx, fromIndex, toIndex) {
  if (idx === fromIndex) return toIndex;
  if (fromIndex < toIndex) {
    return (idx > fromIndex && idx <= toIndex) ? idx - 1 : idx;
  }
  return (idx >= toIndex && idx < fromIndex) ? idx + 1 : idx;
}

function getOrderedUpcomingIndices() {
  const len = state.queue.length;
  if (len === 0) return [];
  const seen = new Set();
  if (state.queueIndex >= 0 && state.queueIndex < len) {
    seen.add(state.queueIndex);
  }
  const ordered = [];

  (state.priorityNextIndices || []).forEach((idx) => {
    if (typeof idx === 'number' && idx >= 0 && idx < len && !seen.has(idx)) {
      seen.add(idx);
      ordered.push(idx);
    }
  });

  if (state.isShuffle) {
    const fwd = state.shuffleForwardStack || [];
    for (let i = fwd.length - 1; i >= 0; i--) {
      const idx = fwd[i];
      if (typeof idx === 'number' && idx >= 0 && idx < len && !seen.has(idx)) {
        seen.add(idx);
        ordered.push(idx);
      }
    }
    (state.shuffleBag || []).forEach((idx) => {
      if (typeof idx === 'number' && idx >= 0 && idx < len && !seen.has(idx)) {
        seen.add(idx);
        ordered.push(idx);
      }
    });
    const historySet = new Set(state.shuffleHistory || []);
    for (let i = 0; i < len; i++) {
      if (!seen.has(i) && !historySet.has(i)) {
        seen.add(i);
        ordered.push(i);
      }
    }
  } else {
    const startIdx = state.queueIndex >= 0 ? state.queueIndex + 1 : 0;
    for (let i = startIdx; i < len; i++) {
      if (!seen.has(i)) {
        seen.add(i);
        ordered.push(i);
      }
    }
    if (state.repeatMode === 'all' && state.queueIndex > 0) {
      for (let i = 0; i < state.queueIndex; i++) {
        if (!seen.has(i)) {
          seen.add(i);
          ordered.push(i);
        }
      }
    }
  }
  return ordered;
}

function preloadAdjacentTracks() {
  if (!window.api?.preloadStream || state.queue.length <= 1) return;
  const candidates = [];
  const upcoming = getOrderedUpcomingIndices();
  if (upcoming.length > 0 && state.queue[upcoming[0]]) {
    candidates.push(state.queue[upcoming[0]].id);
  }
  if (upcoming.length > 1 && state.queue[upcoming[1]]) {
    candidates.push(state.queue[upcoming[1]].id);
  }
  if (state.queueIndex > 0 && state.queue[state.queueIndex - 1]) {
    candidates.push(state.queue[state.queueIndex - 1].id);
  }
  candidates.filter(Boolean).forEach(vid => {
    window.api.preloadStream({ id: vid, quality: settings.audioQuality || 'standard' }).catch(() => {});
  });
}

async function openArtistByNameOrId(artistId, artistName, onBeforeNavigate = null) {
  if (typeof onBeforeNavigate === 'function') {
    try { onBeforeNavigate(); } catch {}
  }

  const cleanId = typeof artistId === 'string' ? artistId.trim() : '';
  if (cleanId) {
    return openArtistDetail(cleanId);
  }

  const rawName = cleanArtistName(typeof artistName === 'string' ? artistName.trim() : '');
  if (!rawName || rawName === 'Unknown Artist' || rawName === 'Ready to play' || rawName === 'Various Artists') {
    return;
  }

  navigateTo('artist-detail');
  const titleEl = document.getElementById('artist-detail-name');
  const subsEl = document.getElementById('artist-detail-subs');
  const descEl = document.getElementById('artist-detail-desc');
  const avatarEl = document.getElementById('artist-detail-avatar');
  const songsList = document.getElementById('artist-detail-songs-list');
  const albumsSec = document.getElementById('artist-detail-albums-section');
  const singlesSec = document.getElementById('artist-detail-singles-section');
  const relatedSec = document.getElementById('artist-detail-related-section');
  const featuredSec = document.getElementById('artist-detail-featured-section');

  if (titleEl) titleEl.textContent = rawName;
  if (subsEl) subsEl.textContent = 'Resolving artist profile...';
  if (descEl) { descEl.textContent = ''; descEl.style.display = 'none'; }
  if (avatarEl) avatarEl.src = 'assets/icon.png';
  if (albumsSec) albumsSec.style.display = 'none';
  if (singlesSec) singlesSec.style.display = 'none';
  if (relatedSec) relatedSec.style.display = 'none';
  if (featuredSec) featuredSec.style.display = 'none';
  if (songsList) {
    songsList.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';
  }

  try {
    const unwrapSearchItems = (res) => Array.isArray(res) ? res : (Array.isArray(res?.items) ? res.items : []);
    let candidates = unwrapSearchItems(await window.api.search(rawName, 'artist'));
    let queryUsed = rawName;

    if (candidates.length === 0) {
      const primaryName = rawName.split(/\s*(?:,|&|\bfeat\.?\b|\bft\.?\b|\bx\b)\s*/i)[0]?.trim();
      if (primaryName && primaryName.toLowerCase() !== rawName.toLowerCase()) {
        queryUsed = primaryName;
        candidates = unwrapSearchItems(await window.api.search(primaryName, 'artist'));
      }
    }

    if (candidates.length === 0) {
      const allRes = await window.api.search(queryUsed, 'all');
      const allObj = allRes?.items && !Array.isArray(allRes.items) ? allRes.items : allRes;
      if (Array.isArray(allObj?.artists) && allObj.artists.length > 0) {
        candidates = allObj.artists;
      }
    }

    if (Array.isArray(candidates) && candidates.length > 0) {
      const targetLower = queryUsed.toLowerCase();
      const exactMatch = candidates.find(a => (a?.name || '').trim().toLowerCase() === targetLower && a?.id);
      const chosen = exactMatch || candidates.find(a => a?.id);
      if (chosen?.id) {
        return openArtistDetail(chosen.id);
      }
    }
  } catch (err) {
    console.warn('Artist lookup failed, falling back to search:', err?.message || err);
  }

  if (searchInput) searchInput.value = rawName;
  executeSearch(rawName, 'all');
}

function navigateToArtistFromTrack(track, onBeforeNavigate = null) {
  if (!track) return;
  const linkedArtist = Array.isArray(track.artistLinks) ? track.artistLinks.find(a => a.id) : null;
  const resolvedId = track.artistId || linkedArtist?.id || '';
  const resolvedName = linkedArtist?.name || track.artist || '';
  openArtistByNameOrId(resolvedId, resolvedName, onBeforeNavigate);
}

function navigateToAlbumFromTrack(track) {
  if (!track) return;
  if (track.albumId) {
    openAlbumDetail(track.albumId);
  } else if (track.album) {
    searchInput.value = track.album;
    executeSearch(track.album, 'album');
  }
}

function splitArtistNamesBySetting(rawArtistStr) {
  const text = cleanArtistName(String(rawArtistStr || '')).trim();
  if (!text) return ['Unknown Artist'];
  const rawSymbols = (typeof settings !== 'undefined' && settings.artistSplitSymbols)
    ? settings.artistSplitSymbols
    : ', & feat. ft. x /';
  const tokens = rawSymbols.split(/\s+/).map(s => s.trim()).filter(Boolean);
  if (tokens.length === 0) return [text];
  const escaped = tokens.map(t => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  // Split on symbol tokens (words need whitespace boundary so "x" doesn't split inside names)
  const parts = escaped.map(tok => (/^[a-zA-Z0-9.]+$/.test(tok) ? `\\s+${tok}\\s+` : `\\s*${tok}\\s*`));
  const regex = new RegExp(parts.join('|'), 'gi');
  const split = text.split(regex).map(s => s.trim()).filter(Boolean);
  return split.length > 0 ? split : [text];
}

function renderArtistLinksHtml(track) {
  if (Array.isArray(track?.artistLinks) && track.artistLinks.length > 0) {
    return track.artistLinks.map((a, idx) => {
      const cleanName = cleanArtistName(a.name);
      const idAttr = a.id ? `data-artist-id="${String(a.id).replace(/"/g, '&quot;')}"` : '';
      return `<span class="clickable-artist-link" ${idAttr} data-artist-name="${String(cleanName).replace(/"/g, '&quot;')}">${cleanName}</span>${idx < track.artistLinks.length - 1 ? ', ' : ''}`;
    }).join('');
  }
  const cleanTrackArtist = cleanArtistName(track?.artist || 'Unknown Artist');
  const names = splitArtistNamesBySetting(cleanTrackArtist);
  return names.map((name, idx) => {
    const cleanName = cleanArtistName(name);
    const idAttr = (idx === 0 && track?.artistId && names.length === 1)
      ? `data-artist-id="${String(track.artistId).replace(/"/g, '&quot;')}"`
      : '';
    return `<span class="clickable-artist-link" ${idAttr} data-artist-name="${String(cleanName).replace(/"/g, '&quot;')}">${cleanName}</span>`;
  }).join(', ');
}

function bindArtistLinksInContainer(container, fallbackTrack, onBeforeNavigate = null) {
  if (!container) return;
  container.querySelectorAll('.clickable-artist-link').forEach(el => {
    el.addEventListener('click', (e) => {
      e.stopPropagation();
      const artistId = el.dataset.artistId || '';
      const artistName = cleanArtistName(el.dataset.artistName || fallbackTrack?.artist || '');
      const resolvedId = artistId || ((fallbackTrack?.artistId && artistName === fallbackTrack.artist) ? fallbackTrack.artistId : '');
      openArtistByNameOrId(resolvedId, artistName, onBeforeNavigate);
    });
  });
}

function updateShuffleRepeatUI() {
  btnShuffle?.classList.toggle('active', state.isShuffle);
  document.getElementById('np-shuffle-btn')?.classList.toggle('active', state.isShuffle);

  const npRepeat = document.getElementById('np-repeat-btn');
  const repeatTitle = state.repeatMode === 'one' ? 'Repeat: One' : (state.repeatMode === 'all' ? 'Repeat: All' : 'Repeat: Off');
  if (btnRepeat) {
    btnRepeat.classList.toggle('active', state.repeatMode !== 'none');
    btnRepeat.dataset.repeat = state.repeatMode;
    btnRepeat.title = repeatTitle;
  }
  if (npRepeat) {
    npRepeat.classList.toggle('active', state.repeatMode !== 'none');
    npRepeat.dataset.repeat = state.repeatMode;
    npRepeat.title = repeatTitle;
  }
}

function syncPlayerTrackMetadataUI(track) {
  const thumbEl = document.getElementById('player-thumb');
  const titleEl = document.getElementById('player-title');
  const artistEl = document.getElementById('player-artist');
  const albumEl = document.getElementById('player-album');
  const sepEl = document.getElementById('player-meta-sep');

  if (thumbEl) {
    const thumbSrc = upgradeCover(track.thumbnail, 800);
    thumbEl.src = thumbSrc;
    thumbEl.onerror = () => handleCoverError(thumbEl);
    thumbEl.classList.toggle('yt-crop-letterbox', isYtVideoThumb(thumbSrc));
  }
  if (titleEl) titleEl.textContent = track.title || 'Unknown Title';

  if (artistEl) {
    artistEl.innerHTML = renderArtistLinksHtml(track);
    bindArtistLinksInContainer(artistEl, track);
  }

  if (albumEl && sepEl) {
    const albText = track.album ? (track.year ? `${track.album} (${track.year})` : track.album) : (track.year || '');
    if (albText) {
      albumEl.textContent = albText;
      albumEl.style.display = 'inline';
      sepEl.style.display = 'inline';
      albumEl.onclick = (e) => {
        e.stopPropagation();
        navigateToAlbumFromTrack(track);
      };
    } else {
      albumEl.style.display = 'none';
      sepEl.style.display = 'none';
      albumEl.onclick = null;
    }
  }

  const statBadge = document.getElementById('player-stat-badge');
  if (statBadge) {
    let cachedStats = null;
    try {
      cachedStats = JSON.parse(localStorage.getItem('opentune_track_stats_' + track.id) || 'null');
    } catch (_) {}
    const rawV = track.views || track.plays || cachedStats?.views;
    if (rawV) {
      const vText = typeof rawV === 'number' ? formatCompactNumber(rawV) : String(rawV).replace(/\s*(?:views?|plays?)/i, '');
      statBadge.innerHTML = `<svg width="10" height="10" viewBox="0 0 24 24" fill="currentColor" style="vertical-align:-1px; margin-right:3px;"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>${vText}`;
      statBadge.style.display = 'inline-flex';
      statBadge.title = typeof rawV === 'number' ? `${Number(rawV).toLocaleString()} views` : String(rawV);
      statBadge.onclick = (e) => {
        e.stopPropagation();
        openSongInfoModal(track);
      };
    } else {
      statBadge.style.display = 'none';
      statBadge.onclick = null;
    }
  }
}

const sessionDownloadedIds = new Set();

function updateNpDownloadButtonState(trackId) {
  const npDlBtn = document.getElementById('np-download-btn');
  if (!npDlBtn) return;
  const isDone = Boolean(trackId && sessionDownloadedIds.has(trackId));
  npDlBtn.classList.toggle('is-downloaded', isDone);
  npDlBtn.title = isDone ? 'Downloaded Offline' : 'Download Song for Offline';
  npDlBtn.innerHTML = isDone
    ? '<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg>'
    : '<svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor"><path d="M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z"/></svg>';
}

function persistDownloadedTrack(track, extraData = {}) {
  if (!track?.id) return;
  sessionDownloadedIds.add(track.id);
  const localThumb = extraData.localThumbnail || track.localThumbnail || '';
  const finalThumb = localThumb || track.thumbnail || '';
  const finalAlbum = track.album || extraData.metadata?.album || '';

  // Cache lyrics if returned
  if (extraData.lyrics?.content) {
    try {
      localStorage.setItem('opentune_custom_lyrics_' + track.id, extraData.lyrics.content);
    } catch (_) {}
  }
  // Cache stats / metadata if returned
  if (extraData.metadata) {
    try {
      localStorage.setItem('opentune_track_stats_' + track.id, JSON.stringify(extraData.metadata));
    } catch (_) {}
  }

  try {
    const saved = JSON.parse(localStorage.getItem('opentune_downloaded_tracks') || '[]');
    const filtered = Array.isArray(saved) ? saved.filter(t => t && t.id !== track.id) : [];
    filtered.unshift({
      id: track.id,
      title: track.title || 'Unknown Track',
      artist: track.artist || 'Unknown Artist',
      album: finalAlbum,
      duration: track.duration || '',
      thumbnail: finalThumb,
      localThumbnail: localThumb
    });
    localStorage.setItem('opentune_downloaded_tracks', JSON.stringify(filtered.slice(0, 1000)));
  } catch (_) {}
  updateLibraryBentoCounts?.();
}

function hydrateDownloadedTrackSet() {
  try {
    const saved = JSON.parse(localStorage.getItem('opentune_downloaded_tracks') || '[]');
    if (Array.isArray(saved)) {
      saved.forEach(t => { if (t?.id) sessionDownloadedIds.add(t.id); });
    }
  } catch (_) {}
}
hydrateDownloadedTrackSet();

async function downloadTrackWithFeedback(track, triggerBtn = null) {
  if (!track || !track.id) return;
  if (triggerBtn) triggerBtn.disabled = true;
  showToast(`Downloading "${track.title}"...`, 'info', 2500);
  try {
    const res = await window.api.downloadSingleTrack({
      track,
      downloadDir: settings.downloadPath || ''
    });
    if (res.success) {
      persistDownloadedTrack(track, res);
      if (state.currentTrack?.id === track.id) updateNpDownloadButtonState(track.id);
      showToast(`Downloaded "${track.title}" (Artwork & Lyrics Included)`, 'success', 5500, {
        label: 'Open Folder',
        onClick: () => window.api.openDownloadFolder(res.folderPath)
      });
    } else {
      showToast(`Could not download track: ${res.error}`, 'error', 5000);
    }
  } catch (err) {
    showToast(`Could not download track: ${err?.message || err}`, 'error', 5000);
  } finally {
    if (triggerBtn) triggerBtn.disabled = false;
  }
}

function appendTracksToQueue(tracks, label = 'tracks') {
  if (!Array.isArray(tracks) || tracks.length === 0) return;
  state.queue.push(...tracks);
  state.shuffleForwardStack = [];
  if (state.isShuffle) rebuildShuffleBag(state.queueIndex);
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
  showToast(`Added ${tracks.length} ${label} to queue`, 'success');
}

async function startRadioFromTrack(track) {
  if (!track || !track.id) return;
  showToast(`Starting radio mix from "${track.title}"...`, 'info', 2200);
  try {
    const radio = await window.api.getUpNext(track.id);
    if (radio && radio.length > 0) {
      playTrack(track, [track, ...radio], 0);
    } else {
      playTrack(track);
    }
  } catch (_) {
    playTrack(track);
  }
}

async function playTrack(track, queue = null, explicitIndex = null, options = {}) {
  if (!track || !track.id) return;
  if (track.artist) track.artist = cleanArtistName(track.artist);
  if (Array.isArray(track.artists)) track.artists = track.artists.map(cleanArtistName);
  if (Array.isArray(track.artistLinks)) {
    track.artistLinks.forEach(a => { if (a && a.name) a.name = cleanArtistName(a.name); });
  }
  const requestToken = ++state.playRequestToken;

  // 1. Immediately stop & unload previous audio so it NEVER plays over new song selections
  try {
    audio.pause();
    audio.removeAttribute('src');
    audio.load();
  } catch (_) {}
  state.isPlaying = false;
  state.isLoadingTrack = true;
  updatePlayPauseUI();

  state.currentTrack = track;

  if (queue) {
    state.queue = [...queue];
    state.queueIndex = (explicitIndex !== null && explicitIndex >= 0 && explicitIndex < state.queue.length)
      ? explicitIndex
      : state.queue.findIndex(t => t.id === track.id);
    if (state.queueIndex < 0) state.queueIndex = 0;
    state.priorityNextIndices = [];
    state.shuffleHistory = [];
    state.shuffleForwardStack = [];
    if (state.isShuffle) rebuildShuffleBag(state.queueIndex);
  } else if (explicitIndex !== null && explicitIndex >= 0 && explicitIndex < state.queue.length) {
    state.queueIndex = explicitIndex;
    state.priorityNextIndices = (state.priorityNextIndices || []).filter(i => i !== explicitIndex);
    state.shuffleBag = (state.shuffleBag || []).filter(i => i !== explicitIndex);
    if (!options?.preserveShuffleForward) {
      state.shuffleForwardStack = [];
    } else {
      state.shuffleForwardStack = (state.shuffleForwardStack || []).filter(i => i !== explicitIndex);
    }
  } else {
    const existingIdx = state.queue.findIndex(t => t.id === track.id);
    if (existingIdx !== -1) {
      state.queueIndex = existingIdx;
      state.priorityNextIndices = (state.priorityNextIndices || []).filter(i => i !== existingIdx);
      state.shuffleBag = (state.shuffleBag || []).filter(i => i !== existingIdx);
    } else {
      state.queue.push(track);
      state.queueIndex = state.queue.length - 1;
    }
    if (!options?.preserveShuffleForward) {
      state.shuffleForwardStack = [];
    } else {
      state.shuffleForwardStack = (state.shuffleForwardStack || []).filter(i => i !== state.queueIndex);
    }
  }

  // Record History & Stats
  recordSongPlay(track);

  // Update Player UI immediately
  syncPlayerTrackMetadataUI(track);
  updateLikeButtonUI();
  extractAlbumColors(track.thumbnail);

  // Highlight active track rows across current view
  document.querySelectorAll('.track-row').forEach(r => r.classList.toggle('active', r.dataset.trackId === track.id));

  // Reset progress UI
  progressFill.style.width = '0%';
  timeCurrent.textContent = '0:00';
  timeTotal.textContent = track.duration || '--:--';
  const npFill = document.getElementById('np-progress-fill');
  if (npFill) npFill.style.width = '0%';
  const npCur = document.getElementById('np-time-current');
  const npTot = document.getElementById('np-time-total');
  if (npCur) npCur.textContent = '0:00';
  if (npTot) npTot.textContent = track.duration || '--:--';

  syncNowPlayingUI();
  renderQueue();
  savePersistentQueue();
  if (typeof proactivelyExtendInfiniteQueue === 'function') {
    proactivelyExtendInfiniteQueue(track);
  }

  // Background fetch stats (views, likes, rating) & high-res official album cover to enrich Now Playing & track rows
  (async () => {
    try {
      const details = await window.api.getTrackDetails(track.id, {
        title: track.title,
        artist: track.artist,
        album: track.album,
        thumbnail: track.thumbnail
      });
      if (details && !details.error && state.currentTrack?.id === track.id) {
        try {
          localStorage.setItem('opentune_track_stats_' + track.id, JSON.stringify(details));
        } catch (_) {}

        if (details.albumCover && (!track.thumbnail || !track.thumbnail.includes('googleusercontent.com') || details.albumCover !== track.thumbnail)) {
          track.thumbnail = details.albumCover;
          if (track.localThumbnail) track.localThumbnail = details.albumCover;
          const coverImg = document.getElementById('np-cover-img');
          if (coverImg) {
            coverImg.classList.add('art-switching');
            setTimeout(() => {
              coverImg.src = upgradeCover(details.albumCover, 1200);
              coverImg.classList.remove('art-switching');
            }, 100);
          }
          const pThumb = document.getElementById('player-thumb');
          if (pThumb) pThumb.src = upgradeCover(details.albumCover, 800);
          const ambientBg = document.getElementById('np-ambient-bg');
          if (ambientBg) ambientBg.style.backgroundImage = `url("${upgradeCover(details.albumCover, 1200)}")`;
          const rowThumb = document.querySelector(`.track-row[data-track-id="${track.id}"] .track-thumb`);
          if (rowThumb) rowThumb.src = upgradeCover(details.albumCover, 544);
        }

        syncNowPlayingUI();
        syncPlayerTrackMetadataUI(track);
        const row = document.querySelector(`.track-row[data-track-id="${track.id}"]`);
        if (row) {
          const statsPills = row.querySelector('.track-stats-pills');
          const views = details.views ? formatCompactNumber(details.views) + ' views' : '';
          const likes = details.likes ? formatCompactNumber(details.likes) + ' likes' : '';
          if (statsPills && (views || likes)) {
            let html = '';
            if (views) html += `<span class="track-stat-pill track-stat-views" title="Total Plays / Views: ${escapeHtmlSafe(views)}"><svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg><span>${escapeHtmlSafe(views)}</span></span>`;
            if (likes) html += `<span class="track-stat-pill track-stat-likes" title="Total Likes: ${escapeHtmlSafe(likes)}"><svg width="10" height="10" viewBox="0 0 24 24" fill="currentColor"><path d="M1 21h4V9H1v12zm22-11c0-1.1-.9-2-2-2h-6.31l.95-4.57.03-.32c0-.41-.17-.79-.44-1.06L14.17 1 7.59 7.59C7.22 7.95 7 8.45 7 9v10c0 1.1.9 2 2 2h9c.83 0 1.54-.5 1.84-1.22l3.02-7.05c.09-.23.14-.47.14-.73v-2z"/></svg><span>${escapeHtmlSafe(likes)}</span></span>`;
            statsPills.innerHTML = html;
          }
        }
      }
    } catch (_) {}
  })();

  // Reset & immediately fetch lyrics in parallel (never leave previous song lyrics lingering)
  state.currentLyrics = [];
  state.activeLyricsIndex = -1;
  state.rawLyricsText = '';
  state.lyricsSource = null;
  lyricDomCache.drawer = [];
  lyricDomCache.np = [];
  lyricDomCache.lastLineProgressDrawer = -1;
  lyricDomCache.lastLineProgressNp = -1;

  const lyricsLoadingHtml = '<div class="lyrics-loading"><div class="spinner"></div><p style="margin-top:12px;font-size:0.85rem;color:var(--text-muted);">Fetching synchronized lyrics...</p></div>';
  lyricsView.innerHTML = lyricsLoadingHtml;
  const npLyricsContent = document.getElementById('np-lyrics-content');
  if (npLyricsContent) npLyricsContent.innerHTML = lyricsLoadingHtml;

  fetchLyrics(track);

  // Reset independent video audio/timeline on new track
  if (typeof stopIndependentVideoAudio === 'function') stopIndependentVideoAudio();
  if (typeof isVideoTimelineIndependent !== 'undefined') isVideoTimelineIndependent = false;
  if (typeof currentResolvedVideoId !== 'undefined') currentResolvedVideoId = '';
  if (typeof loadSponsorBlockForTrack === 'function') loadSponsorBlockForTrack(track.id);

  // Default playback to Song/Audio mode so all tracks play natively with audio, artwork, waveforms & lyrics
  if (isVideoMode && !options?.preserveVideoMode) {
    isVideoMode = false;
    npFullscreen?.classList.remove('video-mode');
    const songBtn = document.getElementById('np-mode-song-btn');
    const videoBtn = document.getElementById('np-mode-video-btn');
    const coverCont = document.getElementById('np-cover-container');
    const videoCont = document.getElementById('np-video-container');
    const videoFrame = document.getElementById('np-video-frame');
    songBtn?.classList.add('active');
    videoBtn?.classList.remove('active');
    if (videoCont) videoCont.style.display = 'none';
    if (coverCont) coverCont.style.display = 'block';
    if (videoFrame) videoFrame.src = '';
    if (typeof stopNativeVideoSync === 'function') stopNativeVideoSync();
    stopVideoPlaybackTicker();
  }

  // If Video mode is active, refresh the synced video stream for the new track without interrupting audio
  if (isVideoMode && typeof loadSyncedNativeVideo === 'function') {
    loadSyncedNativeVideo(track);
  }

  const playOnlineStream = async () => {
    try {
      const res = await window.api.getStreamUrl({
        id: track.id,
        title: track.title,
        artist: track.artist,
        quality: settings.audioQuality || 'standard'
      });
      if (requestToken !== state.playRequestToken) return; // User already switched songs!

      if (res && res.success && res.url) {
        if (res.alternativeId && res.alternativeId !== track.id) {
          console.log(`[OpenTune] Playing via alternative stream candidate: ${res.alternativeId}`);
          track.alternativeId = res.alternativeId;
          if (state.currentTrack) state.currentTrack.alternativeId = res.alternativeId;
        }
        if (typeof ensureEqualizerReady === 'function') ensureEqualizerReady();
        if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
          eqAudioCtx.resume().catch(() => {});
        }
        audio.autoplay = true;
        audio.preload = 'auto';
        audio.src = res.url;
        audio.load();
        audio.volume = state.isMuted ? 0 : state.volume;
        audio.playbackRate = currentPlaybackSpeed;
        if (options?.startTime && options.startTime > 0) {
          try { audio.currentTime = options.startTime; } catch (_) {}
        }

        const startOnlinePlayback = () => {
          if (requestToken !== state.playRequestToken) return;
          if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
            eqAudioCtx.resume().catch(() => {});
          }
          const onPlaySuccess = () => {
            if (requestToken !== state.playRequestToken) return;
            state.isLoadingTrack = false;
            state.isPlaying = true;
        startVisualAnimLoop();
            updatePlayPauseUI();
            preloadAdjacentTracks();
            if (typeof window.api.cacheTrackAudio === 'function') {
              window.api.cacheTrackAudio(track).catch(() => {});
            }
          };
          const p = audio.play();
          if (p !== undefined) {
            p.then(onPlaySuccess).catch((err) => {
              console.warn('Online audio play waiting for buffer:', err.message);
              let handled = false;
              const cleanup = () => {
                audio.removeEventListener('canplay', onReady);
                audio.removeEventListener('loadeddata', onReady);
                audio.removeEventListener('canplaythrough', onReady);
              };
              const onReady = () => {
                if (handled) return;
                if (requestToken !== state.playRequestToken) {
                  handled = true;
                  cleanup();
                  return;
                }
                if (audio.readyState < 2) return;
                handled = true;
                cleanup();
                if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
                  eqAudioCtx.resume().catch(() => {});
                }
                audio.play().then(onPlaySuccess).catch((err2) => {
                  console.warn('Online play retry error:', err2.message);
                  if (requestToken !== state.playRequestToken) return;
                  state.isLoadingTrack = false;
                  state.isPlaying = false;
                  updatePlayPauseUI();
                  if (settings.autoSkipOnError !== false && state.queue.length > 1) {
                    setTimeout(() => { if (requestToken === state.playRequestToken && !state.isPlaying) btnNext?.click(); }, 900);
                  }
                });
              };
              audio.addEventListener('canplay', onReady);
              audio.addEventListener('loadeddata', onReady);
              audio.addEventListener('canplaythrough', onReady);
              if (audio.readyState >= 2) {
                onReady();
              } else {
                setTimeout(() => {
                  if (!handled) {
                    handled = true;
                    cleanup();
                    if (requestToken === state.playRequestToken && !state.isPlaying && audio.readyState >= 2) {
                      audio.play().then(onPlaySuccess).catch(() => {});
                    } else if (requestToken === state.playRequestToken && !state.isPlaying) {
                      state.isLoadingTrack = false;
                      updatePlayPauseUI();
                    }
                  }
                }, 12000);
              }
            });
          }
        };
        startOnlinePlayback();

        updateMediaSession(track);
        if (settings.trackNotifications && document.hidden && typeof Notification !== 'undefined' && Notification.permission === 'granted') {
          try {
            new Notification(track.title || 'Now Playing', {
              body: cleanArtistName(track.artist) || 'OpenTune Desktop',
              icon: upgradeCover(track.thumbnail, 256),
              silent: true
            });
          } catch (_) {}
        }
      } else {
        console.warn(`Could not load direct stream for "${track.title}":`, res?.error);
        state.isLoadingTrack = false;
        state.isPlaying = false;
        updatePlayPauseUI();
        showToast(`Could not load audio for "${track.title}"`, 'error');
        if (settings.autoSkipOnError !== false && state.queue.length > 1) {
          setTimeout(() => { if (!state.isPlaying) btnNext?.click(); }, 1200);
        }
      }
    } catch (err) {
      if (requestToken !== state.playRequestToken) return;
      console.error(`Playback start error for "${track.title}":`, err);
      state.isLoadingTrack = false;
      state.isPlaying = false;
      updatePlayPauseUI();
      showToast(`Playback error: ${err.message}`, 'error');
      if (settings.autoSkipOnError !== false && state.queue.length > 1) {
        setTimeout(() => { if (!state.isPlaying) btnNext?.click(); }, 1200);
      }
    }
  };

  // 1. Instant Playback for downloaded offline songs (0ms latency, works offline)
  let localFile = null;
  try {
    localFile = await window.api.checkLocalTrackFile(track, settings.downloadPath);
  } catch (_) {}

  if (requestToken !== state.playRequestToken) return;

  if (localFile && localFile.exists && localFile.fileUrl) {
    if (localFile.animatedCoverUrl) {
      track.animatedCoverUrl = localFile.animatedCoverUrl;
    }
    if (localFile.thumbnailUrl) {
      track.localThumbnail = localFile.thumbnailUrl;
      track.thumbnail = localFile.thumbnailUrl;
      const pThumb = document.getElementById('player-thumb');
      if (pThumb) pThumb.src = localFile.thumbnailUrl;
      const npCover = document.getElementById('np-cover-img');
      if (npCover) npCover.src = localFile.thumbnailUrl;
      const npGlow = document.getElementById('np-ambient-glow');
      if (npGlow) npGlow.style.backgroundImage = `url("${localFile.thumbnailUrl}")`;
      const aodCover = document.getElementById('aod-cover-img');
      if (aodCover) aodCover.src = localFile.thumbnailUrl;
    }
    if (localFile.parsedLyrics && Array.isArray(localFile.parsedLyrics) && localFile.parsedLyrics.length > 0) {
      state.currentLyrics = localFile.parsedLyrics;
      state.lyricsSource = 'Offline (Synced)';
      state.activeLyricsIndex = -1;
      renderLyrics(localFile.parsedLyrics);
    }
    if (localFile.metadata) {
      try {
        localStorage.setItem('opentune_track_stats_' + track.id, JSON.stringify(localFile.metadata));
      } catch (_) {}
    }
    if (typeof ensureEqualizerReady === 'function') ensureEqualizerReady();
    if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
      eqAudioCtx.resume().catch(() => {});
    }
    audio.autoplay = true;
    audio.preload = 'auto';
    audio.src = localFile.fileUrl;
    audio.volume = state.isMuted ? 0 : state.volume;
    audio.playbackRate = currentPlaybackSpeed;
    if (options?.startTime && options.startTime > 0) {
      try { audio.currentTime = options.startTime; } catch (_) {}
    }

    const startLocalPlayback = () => {
      if (requestToken !== state.playRequestToken) return;
      if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
        eqAudioCtx.resume().catch(() => {});
      }
      const p = audio.play();
      if (p !== undefined) {
        p.then(() => {
          if (requestToken !== state.playRequestToken) return;
          state.isLoadingTrack = false;
          state.isPlaying = true;
        startVisualAnimLoop();
          updatePlayPauseUI();
          preloadAdjacentTracks();
        }).catch((err) => {
          console.warn('Local audio play error, waiting for buffer:', err.message);
          let handled = false;
          const onReady = () => {
            if (handled) return;
            handled = true;
            audio.removeEventListener('canplay', onReady);
            audio.removeEventListener('loadeddata', onReady);
            if (requestToken !== state.playRequestToken) return;
            if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
              eqAudioCtx.resume().catch(() => {});
            }
            audio.play().then(() => {
              if (requestToken !== state.playRequestToken) return;
              state.isLoadingTrack = false;
              state.isPlaying = true;
        startVisualAnimLoop();
              updatePlayPauseUI();
              preloadAdjacentTracks();
              if (typeof window.api.cacheTrackAudio === 'function') {
                window.api.cacheTrackAudio(track).catch(() => {});
              }
            }).catch((err2) => {
              console.warn('Local play retry error, falling back to online stream:', err2.message);
              if (requestToken !== state.playRequestToken) return;
              playOnlineStream();
            });
          };
          audio.addEventListener('canplay', onReady, { once: true });
          audio.addEventListener('loadeddata', onReady, { once: true });
          setTimeout(() => {
            if (!handled && requestToken === state.playRequestToken && !state.isPlaying) {
              handled = true;
              console.warn('Local audio buffer timeout, falling back to online stream');
              playOnlineStream();
            }
          }, 1000);
        });
      }
    };
    startLocalPlayback();

    updateMediaSession(track);
    updateNpDownloadButtonState(track.id, true);
    if (settings.trackNotifications && document.hidden && typeof Notification !== 'undefined' && Notification.permission === 'granted') {
      try {
        new Notification(track.title || 'Now Playing', {
          body: cleanArtistName(track.artist) || 'OpenTune Desktop',
          icon: upgradeCover(track.thumbnail, 256),
          silent: true
        });
      } catch (_) {}
    }
    return;
  }

  // 2. Fetch direct online audio stream URL (or notify if offline)
  if (!navigator.onLine) {
    state.isLoadingTrack = false;
    state.isPlaying = false;
    updatePlayPauseUI();
    showToast(`"${track.title}" is not cached or downloaded for offline playback`, 'info');
    return;
  }

  await playOnlineStream();
}

audio.addEventListener('error', async (e) => {
  // If the error was an abort (e.g. user switched songs or paused), ignore safely
  if (audio.error && audio.error.code === 1 /* MEDIA_ERR_ABORTED */) return;
  const errMsg = audio.error?.message || '';
  if (!audio.getAttribute('src')) return;
  console.error('HTML5 audio error:', errMsg || e);

  // Retry up to twice via fresh extraction before skipping, preserving playback position
  const track = state.currentTrack;
  const reqToken = state.playRequestToken;
  const resumeTime = (Number.isFinite(audio.currentTime) && audio.currentTime > 1) ? audio.currentTime : 0;
  if (state.retriedPlayToken !== reqToken) {
    state.retriedPlayToken = reqToken;
    state.retriedPlayCount = 0;
  }
  if (track?.id && (state.retriedPlayCount || 0) < 2) {
    state.retriedPlayCount = (state.retriedPlayCount || 0) + 1;
    try {
      const retryRes = await window.api.getStreamUrl({
        id: track.id,
        title: track.title,
        artist: track.artist,
        quality: settings.audioQuality || 'standard',
        forceRefresh: true
      });
      if (reqToken === state.playRequestToken && retryRes?.success && retryRes.url) {
        audio.src = retryRes.url;
        if (resumeTime > 0) {
          const onMeta = () => {
            try {
              if (reqToken === state.playRequestToken && Number.isFinite(audio.duration) && resumeTime < audio.duration) {
                audio.currentTime = resumeTime;
              }
            } catch (_) {}
          };
          audio.addEventListener('loadedmetadata', onMeta, { once: true });
        }
        audio.load();
        await audio.play();
        state.isLoadingTrack = false;
        state.isPlaying = true;
        updatePlayPauseUI();
        return;
      }
    } catch (_) {}
  }

  if (reqToken !== state.playRequestToken) return;
  state.isLoadingTrack = false;
  state.isPlaying = false;
  updatePlayPauseUI();
  if (settings.autoSkipOnError !== false && state.queue.length > 1) {
    showToast('Stream unavailable. Skipping to next track...', 'info', 2500);
    setTimeout(() => { if (!state.isPlaying && reqToken === state.playRequestToken) btnNext?.click(); }, 800);
  } else {
    showToast('Audio playback error', 'error');
  }
});

function updatePlayPauseUI() {
  if (state.isPlaying) {
    iconPlay.style.display = 'none';
    iconPause.style.display = 'block';
  } else {
    iconPlay.style.display = 'block';
    iconPause.style.display = 'none';
  }

  const npPlay = document.getElementById('np-icon-play');
  const npPause = document.getElementById('np-icon-pause');
  if (npPlay && npPause) {
    npPlay.style.display = state.isPlaying ? 'none' : 'block';
    npPause.style.display = state.isPlaying ? 'block' : 'none';
  }

  const aodPlay = document.getElementById('aod-icon-play');
  const aodPause = document.getElementById('aod-icon-pause');
  if (aodPlay && aodPause) {
    aodPlay.style.display = state.isPlaying ? 'none' : 'block';
    aodPause.style.display = state.isPlaying ? 'block' : 'none';
  }

  const vPlay = document.getElementById('np-video-btn-play-icon');
  const vPause = document.getElementById('np-video-btn-pause-icon');
  if (vPlay && vPause) {
    vPlay.style.display = state.isPlaying ? 'none' : 'block';
    vPause.style.display = state.isPlaying ? 'block' : 'none';
  }
  const vWrap = document.getElementById('np-video-wrapper');
  if (vWrap) {
    vWrap.classList.toggle('controls-visible', !state.isPlaying);
  }
}

function triggerBitChordAnim(el, cls) {
  if (!el) return;
  el.classList.remove(cls);
  void el.offsetWidth;
  el.classList.add(cls);
}

btnPlayPause.addEventListener('click', () => {
  triggerBitChordAnim(btnPlayPause, 'bc-anim-pop');
  if (!state.currentTrack) return;
  if (isVideoMode && isVideoTimelineIndependent) {
    const nativeVideo = document.getElementById('np-native-video');
    const videoAudio = document.getElementById('np-video-audio');
    const masterAudio = (videoAudio && videoAudio.src) ? videoAudio : nativeVideo;
    if (masterAudio && masterAudio.src) {
      if (masterAudio.paused) {
        if (videoAudio && videoAudio.src) videoAudio.play().catch(() => {});
        if (nativeVideo && nativeVideo.src && nativeVideo.readyState >= 2) nativeVideo.play().catch(() => {});
        state.isPlaying = true;
        startVisualAnimLoop();
      } else {
        if (videoAudio) videoAudio.pause();
        if (nativeVideo) nativeVideo.pause();
        state.isPlaying = false;
      }
      updatePlayPauseUI();
      return;
    }
  }
  const currentSrc = audio.getAttribute('src');
  if (!currentSrc || currentSrc === '' || currentSrc === window.location.href) {
    playTrack(state.currentTrack, null, state.queueIndex, {
      startTime: state.savedPlaybackPosition || 0,
      preserveShuffleForward: true
    });
    return;
  }
  if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
    eqAudioCtx.resume().catch(() => {});
  }
  if (audio.paused) {
    const playPromise = audio.play();
    if (playPromise !== undefined) {
      playPromise.then(() => {
        state.isPlaying = true;
        startVisualAnimLoop();
        updatePlayPauseUI();
      }).catch(err => {
        console.warn('Play button click failed, re-initiating track playback:', err.message);
        playTrack(state.currentTrack, null, state.queueIndex, {
          startTime: audio.currentTime || 0,
          preserveShuffleForward: true
        });
      });
    } else {
      state.isPlaying = true;
      updatePlayPauseUI();
    }
  } else {
    audio.pause();
    state.isPlaying = false;
    updatePlayPauseUI();
  }
});

let _infiniteQueueSeed = '';
function proactivelyExtendInfiniteQueue(seedTrack) {
  if (!seedTrack?.id || settings.autoplayRadio === false || state.repeatMode === 'one') return;
  const remaining = (state.queue?.length || 0) - 1 - (state.queueIndex ?? -1);
  if (remaining > 2) return;
  if (_infiniteQueueSeed === seedTrack.id) return;
  _infiniteQueueSeed = seedTrack.id;
  window.api.getUpNext(seedTrack.id).then(items => {
    const existingIds = new Set((state.queue || []).map(t => t?.id).filter(Boolean));
    const fresh = Array.isArray(items)
      ? items.filter(t => t && t.id && !existingIds.has(t.id))
      : [];
    if (fresh.length > 0) {
      const startIdx = state.queue.length;
      state.queue.push(...fresh);
      if (state.isShuffle) {
        for (let i = startIdx; i < state.queue.length; i++) {
          state.shuffleBag.push(i);
        }
      }
      renderQueue();
      savePersistentQueue();
    }
  }).catch(() => {}).finally(() => {
    setTimeout(() => {
      if (_infiniteQueueSeed === seedTrack.id) _infiniteQueueSeed = '';
    }, 5000);
  });
}

function triggerAutoplayRadioFallback() {
  if (settings.autoplayRadio !== false && state.currentTrack) {
    window.api.getUpNext(state.currentTrack.id).then(items => {
      const existingIds = new Set((state.queue || []).map(t => t?.id).filter(Boolean));
      const freshItems = Array.isArray(items)
        ? items.filter(t => t && t.id && t.id !== state.currentTrack?.id && !existingIds.has(t.id))
        : [];
      const fallbackItems = freshItems.length > 0
        ? freshItems
        : (Array.isArray(items) ? items.filter(t => t && t.id && t.id !== state.currentTrack?.id) : []);
      if (fallbackItems.length > 0) {
        const startIdx = state.queue.length;
        state.queue.push(...fallbackItems);
        if (state.isShuffle) {
          for (let i = startIdx; i < state.queue.length; i++) {
            state.shuffleBag.push(i);
          }
        }
        renderQueue();
        savePersistentQueue();
        playTrack(fallbackItems[0], null, startIdx, { preserveShuffleForward: true });
      } else if (state.queue.length > 0) {
        playTrack(state.queue[0], null, 0);
      }
    }).catch(() => {
      if (state.queue.length > 0) playTrack(state.queue[0], null, 0);
    });
  } else if (state.queue.length > 0) {
    playTrack(state.queue[0], null, 0);
  }
}

btnNext.addEventListener('click', () => {
  triggerBitChordAnim(btnNext, 'bc-anim-skip');
  if (state.queue.length === 0) return;

  // Always consume explicit "Play Next" items first (Shuffle ON or OFF)
  while (state.priorityNextIndices && state.priorityNextIndices.length > 0) {
    const priorityIdx = state.priorityNextIndices.shift();
    if (priorityIdx >= 0 && priorityIdx < state.queue.length && priorityIdx !== state.queueIndex) {
      if (state.isShuffle && state.queueIndex >= 0 && state.queueIndex < state.queue.length) {
        state.shuffleHistory.push(state.queueIndex);
        if (state.shuffleHistory.length > 100) state.shuffleHistory.shift();
      }
      playTrack(state.queue[priorityIdx], null, priorityIdx, { preserveShuffleForward: true });
      return;
    }
  }

  if (state.isShuffle) {
    if (state.queue.length === 1) {
      if (state.repeatMode !== 'all' && settings.autoplayRadio !== false && state.currentTrack) {
        triggerAutoplayRadioFallback();
      } else {
        playTrack(state.queue[0], null, 0, { preserveShuffleForward: true });
      }
      return;
    }
    if (state.queueIndex >= 0 && state.queueIndex < state.queue.length) {
      state.shuffleHistory.push(state.queueIndex);
      if (state.shuffleHistory.length > 100) state.shuffleHistory.shift();
    }
    let nextIdx = -1;
    while (state.shuffleForwardStack && state.shuffleForwardStack.length > 0) {
      const candidate = state.shuffleForwardStack.pop();
      if (candidate >= 0 && candidate < state.queue.length && candidate !== state.queueIndex) {
        nextIdx = candidate;
        break;
      }
    }
    if (nextIdx < 0) {
      const remainingBag = (state.shuffleBag || []).filter(i => i >= 0 && i < state.queue.length && i !== state.queueIndex);
      if (remainingBag.length === 0 && state.repeatMode !== 'all' && settings.autoplayRadio !== false && state.currentTrack) {
        triggerAutoplayRadioFallback();
        return;
      }
      nextIdx = getNextShuffleIndex();
    }
    if (nextIdx < 0 && state.queue.length > 0) {
      nextIdx = (state.queueIndex + 1) % state.queue.length;
    }
    if (nextIdx >= 0 && state.queue[nextIdx]) {
      playTrack(state.queue[nextIdx], null, nextIdx, { preserveShuffleForward: true });
    }
  } else if (state.queueIndex < state.queue.length - 1) {
    const nextIdx = state.queueIndex + 1;
    playTrack(state.queue[nextIdx], null, nextIdx);
  } else if (state.repeatMode === 'all') {
    playTrack(state.queue[0], null, 0);
  } else {
    triggerAutoplayRadioFallback();
  }
});

btnPrev.addEventListener('click', () => {
  triggerBitChordAnim(btnPrev, 'bc-anim-prev');
  if (audio.currentTime > 3) {
    audio.currentTime = 0;
    return;
  }
  if (state.isShuffle && state.shuffleHistory.length > 0) {
    const prevIdx = state.shuffleHistory.pop();
    if (prevIdx >= 0 && prevIdx < state.queue.length) {
      if (state.queueIndex >= 0 && state.queueIndex < state.queue.length && state.queueIndex !== prevIdx) {
        state.shuffleForwardStack = state.shuffleForwardStack || [];
        state.shuffleForwardStack.push(state.queueIndex);
        if (state.shuffleForwardStack.length > 100) state.shuffleForwardStack.shift();
      }
      playTrack(state.queue[prevIdx], null, prevIdx, { preserveShuffleForward: true });
      return;
    }
  }
  if (state.queueIndex > 0) {
    const prevIdx = state.queueIndex - 1;
    playTrack(state.queue[prevIdx], null, prevIdx);
  } else if (state.repeatMode === 'all' && state.queue.length > 0) {
    const lastIdx = state.queue.length - 1;
    playTrack(state.queue[lastIdx], null, lastIdx);
  } else if (state.currentTrack) {
    audio.currentTime = 0;
  }
});

btnShuffle.addEventListener('click', () => {
  state.isShuffle = !state.isShuffle;
  state.shuffleForwardStack = [];
  if (state.isShuffle) {
    rebuildShuffleBag(state.queueIndex);
    state.shuffleHistory = [];
  } else {
    state.shuffleBag = [];
  }
  updateShuffleRepeatUI();
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
});

btnRepeat.addEventListener('click', () => {
  if (state.repeatMode === 'none') {
    state.repeatMode = 'all';
  } else if (state.repeatMode === 'all') {
    state.repeatMode = 'one';
  } else {
    state.repeatMode = 'none';
  }
  updateShuffleRepeatUI();
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
});

// Double-click Desktop Now Playing album cover: right half +5s, left half -5s
const npCoverEl = document.getElementById('np-cover-img');
if (npCoverEl) {
  npCoverEl.addEventListener('dblclick', (e) => {
    const dur = audio.duration;
    if (!Number.isFinite(dur) || dur <= 0) return;
    const rect = npCoverEl.getBoundingClientRect();
    const isRight = (e.clientX - rect.left) >= rect.width / 2;
    audio.currentTime = isRight
      ? Math.min(dur, audio.currentTime + 5)
      : Math.max(0, audio.currentTime - 5);
    showToast(isRight ? 'Forward +5s' : 'Backward -5s', 'info', 1200);
  });
}

// Audio progress, zero-reflow Wavy seekbar, smooth scrub & 60fps synced lyrics RAF loop
let seekWavePhase = 0;
let visualAnimRafId = null;
let lastWaveDrawTs = 0;
let lastRenderedSecond = -1;
let lastRenderedDuration = -1;
let isScrubbingSeek = false;
const waveMetricsCache = new WeakMap();
let waveResizeObserver = null;

function measureWaveTrack(trackEl) {
  if (!trackEl) return null;
  const w = trackEl.clientWidth;
  const h = trackEl.clientHeight;
  if (w <= 0 || h <= 0) return null;
  const prev = waveMetricsCache.get(trackEl);
  const metrics = {
    w,
    h,
    lastW: prev?.lastW || 0,
    lastH: prev?.lastH || 0
  };
  waveMetricsCache.set(trackEl, metrics);
  return metrics;
}

function observeWaveTrack(trackEl) {
  if (!trackEl) return;
  if (typeof ResizeObserver !== 'undefined') {
    if (!waveResizeObserver) {
      waveResizeObserver = new ResizeObserver((entries) => {
        for (const entry of entries) {
          const el = entry.target;
          const prev = waveMetricsCache.get(el) || {};
          waveMetricsCache.set(el, {
            w: Math.round(entry.contentRect.width) || el.clientWidth,
            h: Math.round(entry.contentRect.height) || el.clientHeight,
            lastW: prev.lastW || 0,
            lastH: prev.lastH || 0
          });
        }
      });
    }
    waveResizeObserver.observe(trackEl);
  }
  measureWaveTrack(trackEl);
}

function invalidateWaveMetrics() {
  measureWaveTrack(progressTrack);
  const npTrack = document.getElementById('np-progress-track');
  if (npTrack) measureWaveTrack(npTrack);
  lastWaveDrawTs = 0;
}

const WAVE_SPECS = {
  bar: { amp: 3.2, len: 34, stroke: 4, gap: 7, ramp: 16 },
  np: { amp: 4.4, len: 42, stroke: 5, gap: 9, ramp: 20 }
};
const WAVE_SPEED_PX_S = 24;
let waveSettleRaf = null;

function updateWaveSvgTrack(trackEl, percent, phase, isPlaying) {
  if (!trackEl) return;
  let m = waveMetricsCache.get(trackEl);
  if (!m || m.w <= 0 || m.h <= 0) m = measureWaveTrack(trackEl);
  if (!m || m.w <= 0 || m.h <= 0) return;

  const svg = trackEl._waveSvg || (trackEl._waveSvg = trackEl.querySelector('.seek-wave-svg'));
  if (!svg) return;
  const bgPath = trackEl._waveBg || (trackEl._waveBg = svg.querySelector('.seek-wave-bg'));
  const fgPath = trackEl._waveFg || (trackEl._waveFg = svg.querySelector('.seek-wave-fg'));
  if (!bgPath || !fgPath) return;
  let dot = trackEl._waveDot;
  if (!dot) {
    dot = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
    dot.setAttribute('class', 'seek-wave-dot');
    svg.appendChild(dot);
    trackEl._waveDot = dot;
  }

  const spec = trackEl.id === 'np-progress-track' ? WAVE_SPECS.np : WAVE_SPECS.bar;
  const w = m.w;
  const h = m.h;
  if (m.lastW !== w || m.lastH !== h) {
    svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
    m.lastW = w;
    m.lastH = h;
    bgPath.style.strokeWidth = spec.stroke;
    fgPath.style.strokeWidth = spec.stroke;
  }

  // amplitude eases towards its target (≈120 ms time constant)
  const now = performance.now();
  const st = trackEl._wv || (trackEl._wv = { amp: 0, t: now });
  const dt = Math.min(64, Math.max(0, now - st.t));
  st.t = now;
  const target = (isPlaying && !settings.reducedMotion) ? spec.amp : 0;
  st.amp += (target - st.amp) * (1 - Math.exp(-dt / 120));
  if (Math.abs(target - st.amp) < 0.02) st.amp = target;
  if (st.amp !== target && !waveSettleRaf) {
    waveSettleRaf = requestAnimationFrame(() => { waveSettleRaf = null; refreshVisualFrame(true); });
  }

  const midY = h / 2;
  const pct = Math.max(0, Math.min(100, percent || 0));
  const splitX = (pct / 100) * w;
  const fgEnd = Math.max(0, splitX - spec.gap);
  const bgStart = Math.min(w, splitX + spec.gap);
  const k = (Math.PI * 2) / spec.len;
  const off = ((now / 1000) * WAVE_SPEED_PX_S) % spec.len;

  let d = '';
  if (fgEnd > 0.5) {
    if (st.amp < 0.05) {
      d = `M 0 ${midY.toFixed(2)} L ${fgEnd.toFixed(2)} ${midY.toFixed(2)}`;
    } else {
      const step = 2;
      d = `M 0 ${midY.toFixed(2)}`;
      for (let x = step; x < fgEnd; x += step) {
        const t = x / spec.ramp;
        const env = t >= 1 ? 1 : t * t * (3 - 2 * t);
        d += ` L ${x} ${(midY + Math.sin((x - off) * k) * st.amp * env).toFixed(2)}`;
      }
      const t = fgEnd / spec.ramp;
      const env = t >= 1 ? 1 : t * t * (3 - 2 * t);
      d += ` L ${fgEnd.toFixed(2)} ${(midY + Math.sin((fgEnd - off) * k) * st.amp * env).toFixed(2)}`;
    }
  }
  fgPath.setAttribute('d', d);

  const dotX = w - spec.stroke / 2;
  const bgEnd = w - spec.stroke * 2.2;
  bgPath.setAttribute('d', bgStart < bgEnd ? `M ${bgStart.toFixed(2)} ${midY.toFixed(2)} L ${bgEnd.toFixed(2)} ${midY.toFixed(2)}` : '');
  const dotVisible = bgStart < dotX - spec.stroke;
  dot.setAttribute('cx', dotX.toFixed(2));
  dot.setAttribute('cy', midY.toFixed(2));
  dot.setAttribute('r', (spec.stroke / 2).toFixed(2));
  dot.style.display = dotVisible ? '' : 'none';
}

function refreshVisualFrame(forceWave = false) {
  const activeMedia = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
  const duration = (activeMedia && Number.isFinite(activeMedia.duration) && activeMedia.duration > 0)
    ? activeMedia.duration
    : (audio.duration || parseDurationToSeconds(state.currentTrack?.duration) || 0);
  const current = (activeMedia && Number.isFinite(activeMedia.currentTime)) ? activeMedia.currentTime : (audio.currentTime || 0);
  const percent = duration > 0 ? Math.min(100, Math.max(0, (current / duration) * 100)) : 0;

  const npOverlay = document.getElementById('now-playing-fullscreen');
  const isNpOpen = Boolean(npOverlay && npOverlay.style.display === 'flex');

  progressFill.style.width = `${percent}%`;
  const npFill = document.getElementById('np-progress-fill');
  if (isNpOpen && npFill) npFill.style.width = `${percent}%`;
  if (isVideoMode) {
    const vFill = document.getElementById('np-video-seek-fill');
    if (vFill) vFill.style.width = `${percent}%`;
    const vTime = document.getElementById('np-video-time');
    if (vTime) {
      const totLabel = duration > 0 ? formatTime(duration) : (state.currentTrack?.duration || '0:00');
      vTime.textContent = `${formatTime(current)} / ${totLabel}`;
    }
  }

  const sec = Math.floor(current);
  const durSec = Math.floor(duration);
  const isRustleNp = npOverlay?.dataset?.playerDesign === 'rustle';

  if (sec !== lastRenderedSecond) {
    lastRenderedSecond = sec;
    const label = formatTime(current);
    timeCurrent.textContent = label;
    const npCurrent = document.getElementById('np-time-current');
    if (npCurrent) npCurrent.textContent = label;
    if (isRustleNp && duration > 0) {
      const npTotal = document.getElementById('np-time-total');
      if (npTotal) npTotal.textContent = `-${formatTime(Math.max(0, duration - current))}`;
    }
  }

  if (durSec !== lastRenderedDuration) {
    lastRenderedDuration = durSec;
    const durLabel = duration > 0 ? formatTime(duration) : (state.currentTrack?.duration || '0:00');
    timeTotal.textContent = durLabel;
    const npTotal = document.getElementById('np-time-total');
    if (npTotal) {
      npTotal.textContent = (isRustleNp && duration > 0)
        ? `-${formatTime(Math.max(0, duration - current))}`
        : durLabel;
    }
  }

  const aodEl = document.getElementById('aod-overlay');
  if (aodEl && aodEl.style.display === 'flex') {
    const aodFill = document.getElementById('aod-progress-fill');
    const aodCur = document.getElementById('aod-time-cur');
    const aodTot = document.getElementById('aod-time-tot');
    if (aodFill) aodFill.style.width = `${percent}%`;
    if (aodCur) aodCur.textContent = formatTime(current);
    if (aodTot) aodTot.textContent = duration > 0 ? formatTime(duration) : (state.currentTrack?.duration || '0:00');
  }

  if (settings.sliderStyle === 'wavy') {
    const nowTs = performance.now();
    if (forceWave || !state.isPlaying || (nowTs - lastWaveDrawTs >= 32)) {
      const dt = lastWaveDrawTs > 0 ? Math.min(64, nowTs - lastWaveDrawTs) : 32;
      lastWaveDrawTs = nowTs;
      if (state.isPlaying && !settings.reducedMotion) {
        seekWavePhase = (seekWavePhase - (dt * 0.0042)) % (Math.PI * 2);
      }
      updateWaveSvgTrack(progressTrack, percent, seekWavePhase, state.isPlaying);
      if (isNpOpen) {
        updateWaveSvgTrack(document.getElementById('np-progress-track'), percent, seekWavePhase, state.isPlaying);
      }
    }
  }

  if (state.currentLyrics && state.currentLyrics.length > 0) {
    updateSyncedLyrics(current);
  }
}

function startVisualAnimLoop() {
  if (visualAnimRafId) return;
  observeWaveTrack(progressTrack);
  const npTrack = document.getElementById('np-progress-track');
  if (npTrack) observeWaveTrack(npTrack);

  const tick = () => {
    refreshVisualFrame();
    const activeMedia = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
    if (state.isPlaying && activeMedia && !activeMedia.paused) {
      visualAnimRafId = requestAnimationFrame(tick);
    } else {
      visualAnimRafId = null;
    }
  };
  visualAnimRafId = requestAnimationFrame(tick);
}

audio.addEventListener('play', () => {
  if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
    eqAudioCtx.resume().catch(() => {});
  }
  state.isPlaying = true;
  updatePlayPauseUI();
  startVisualAnimLoop();
});

audio.addEventListener('playing', () => {
  if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
    eqAudioCtx.resume().catch(() => {});
  }
  state.isPlaying = true;
  updatePlayPauseUI();
  startVisualAnimLoop();
});

audio.addEventListener('pause', () => {
  if (isVideoMode && isVideoTimelineIndependent) return;
  if (audio.paused && !audio.ended) {
    state.isPlaying = false;
    updatePlayPauseUI();
    if (visualAnimRafId) {
      cancelAnimationFrame(visualAnimRafId);
      visualAnimRafId = null;
    }
    if (!isNaN(audio.currentTime) && audio.currentTime > 0) {
      state.savedPlaybackPosition = audio.currentTime;
      savePersistentQueue();
    }
    refreshVisualFrame(true);
  }
});

let lastPersistentTimeSaveTs = 0;
audio.addEventListener('timeupdate', () => {
  if (!audio.duration || isScrubbingSeek) return;
  state.savedPlaybackPosition = audio.currentTime;
  const now = Date.now();
  if (now - lastPersistentTimeSaveTs > 3000) {
    lastPersistentTimeSaveTs = now;
    savePersistentQueue();
  }
  if (!visualAnimRafId) {
    refreshVisualFrame(true);
  }
});

audio.addEventListener('ended', async () => {
  if (
    Number.isFinite(audio.duration) &&
    audio.duration > 30 &&
    Number.isFinite(audio.currentTime) &&
    audio.currentTime > 2 &&
    audio.currentTime < audio.duration - 8 &&
    state.currentTrack?.id
  ) {
    const resumeAt = audio.currentTime;
    const reqToken = state.playRequestToken;
    if ((state.prematureEndRecoverToken !== reqToken)) {
      state.prematureEndRecoverToken = reqToken;
      try {
        const retryRes = await window.api.getStreamUrl({
          id: state.currentTrack.id,
          title: state.currentTrack.title,
          artist: state.currentTrack.artist,
          quality: settings.audioQuality || 'standard',
          forceRefresh: true
        });
        if (reqToken === state.playRequestToken && retryRes?.success && retryRes.url) {
          audio.src = retryRes.url;
          audio.addEventListener('loadedmetadata', () => {
            try {
              if (reqToken === state.playRequestToken && Number.isFinite(audio.duration) && resumeAt < audio.duration) {
                audio.currentTime = resumeAt;
              }
            } catch (_) {}
          }, { once: true });
          audio.load();
          await audio.play();
          state.isPlaying = true;
          updatePlayPauseUI();
          return;
        }
      } catch (_) {}
    }
  }
  if (sleepTimerMode === 'end_of_track') {
    setSleepTimer('0');
    audio.pause();
    state.isPlaying = false;
    updatePlayPauseUI();
    return;
  }

  if (state.repeatMode === 'one') {
    audio.currentTime = 0;
    audio.play();
  } else {
    btnNext.click();
  }
});

function handleSeekFromClientX(clientX, trackEl, rectOverride = null, commit = true) {
  if (!trackEl) return;
  const activeMedia = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
  const targetDuration = (activeMedia && Number.isFinite(activeMedia.duration) && activeMedia.duration > 0)
    ? activeMedia.duration
    : (audio.duration || parseDurationToSeconds(state.currentTrack?.duration) || 0);
  if (!targetDuration) return;
  const rect = rectOverride || trackEl.getBoundingClientRect();
  if (!rect.width) return;
  const ratio = Math.max(0, Math.min(0.996, (clientX - rect.left) / rect.width));
  const newTime = Math.min(Math.max(0, targetDuration - 0.35), ratio * targetDuration);
  if (!commit) {
    const pct = `${ratio * 100}%`;
    if (progressFill) progressFill.style.width = pct;
    const npFill = document.getElementById('np-progress-fill');
    if (npFill) npFill.style.width = pct;
    const npVidFill = document.getElementById('np-video-seek-fill');
    if (npVidFill) npVidFill.style.width = pct;
    const curStr = formatTime(newTime);
    if (timeCurrentEl) timeCurrentEl.textContent = curStr;
    const npCur = document.getElementById('np-time-current');
    if (npCur) npCur.textContent = curStr;
    return;
  }
  if (isVideoMode && isVideoTimelineIndependent) {
    const nativeVideo = document.getElementById('np-native-video');
    const videoAudio = document.getElementById('np-video-audio');
    if (nativeVideo && nativeVideo.src) {
      try { nativeVideo.currentTime = newTime; } catch (_) {}
    }
    if (videoAudio && videoAudio.src) {
      try { videoAudio.currentTime = newTime; } catch (_) {}
    }
  } else {
    audio.currentTime = newTime;
    if (isVideoMode) {
      const nativeVideo = document.getElementById('np-native-video');
      if (nativeVideo && nativeVideo.src) {
        try {
          const vDur = Number.isFinite(nativeVideo.duration) && nativeVideo.duration > 0 ? nativeVideo.duration : newTime;
          nativeVideo.currentTime = Math.min(vDur, newTime);
        } catch (_) {}
      } else {
        sendVideoCommand('seekTo', [newTime, true]);
      }
    }
  }
  lastRenderedSecond = -1;
  refreshVisualFrame(true);
}

function attachSmoothSeek(trackEl) {
  if (!trackEl) return;
  observeWaveTrack(trackEl);
  let activeRect = null;

  trackEl.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return;
    isScrubbingSeek = true;
    activeRect = trackEl.getBoundingClientRect();
    try { trackEl.setPointerCapture(e.pointerId); } catch (_) {}
    handleSeekFromClientX(e.clientX, trackEl, activeRect, false);
  });

  trackEl.addEventListener('pointermove', (e) => {
    if (!isScrubbingSeek) return;
    handleSeekFromClientX(e.clientX, trackEl, activeRect, false);
  });

  const endScrub = (e) => {
    if (!isScrubbingSeek) return;
    handleSeekFromClientX(e.clientX, trackEl, activeRect, true);
    isScrubbingSeek = false;
    activeRect = null;
    try { trackEl.releasePointerCapture(e.pointerId); } catch (_) {}
  };

  trackEl.addEventListener('pointerup', endScrub);
  trackEl.addEventListener('pointercancel', endScrub);
}

attachSmoothSeek(progressTrack);
attachSmoothSeek(document.getElementById('np-progress-track'));
attachSmoothSeek(document.getElementById('np-video-seek-track'));

// Volume controls
function syncVideoMuteButtonUI() {
  const volIcon = document.getElementById('np-video-btn-vol-icon');
  const muteIcon = document.getElementById('np-video-btn-mute-icon');
  const effectivelyMuted = state.isMuted || state.volume <= 0.005;
  if (volIcon && muteIcon) {
    volIcon.style.display = effectivelyMuted ? 'none' : 'block';
    muteIcon.style.display = effectivelyMuted ? 'block' : 'none';
  }
}

function setVolume(v) {
  state.volume = Math.max(0, Math.min(1, v));
  audio.volume = state.isMuted ? 0 : state.volume;
  const videoAudio = document.getElementById('np-video-audio');
  if (videoAudio) videoAudio.volume = state.isMuted ? 0 : state.volume;
  const pct = `${state.volume * 100}%`;
  if (volumeFill) volumeFill.style.width = pct;
  const npVolFill = document.getElementById('np-volume-fill');
  if (npVolFill) npVolFill.style.width = pct;
  syncVideoMuteButtonUI();
  if (settings.pauseOnZeroVol && state.volume <= 0.005 && state.isPlaying) {
    audio.pause();
    if (videoAudio) videoAudio.pause();
    const nv = document.getElementById('np-native-video');
    if (nv && isVideoTimelineIndependent) nv.pause();
    state.isPlaying = false;
    updatePlayPauseUI();
  }
}

let isDraggingVolume = false;

function bindVolumeTrackDrag(trackEl) {
  if (!trackEl) return;
  let dragging = false;
  const applyFromEvt = (e) => {
    const rect = trackEl.getBoundingClientRect();
    if (rect.width <= 0) return;
    const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
    if (state.isMuted && ratio > 0) {
      state.isMuted = false;
      btnMute?.classList.remove('active');
    }
    setVolume(ratio);
  };
  trackEl.addEventListener('pointerdown', (e) => {
    dragging = true;
    isDraggingVolume = true;
    try { trackEl.setPointerCapture(e.pointerId); } catch (_) {}
    trackEl.classList.add('dragging');
    applyFromEvt(e);
  });
  trackEl.addEventListener('pointermove', (e) => {
    if (dragging) applyFromEvt(e);
  });
  const stopDrag = (e) => {
    if (!dragging) return;
    dragging = false;
    isDraggingVolume = false;
    try { trackEl.releasePointerCapture(e.pointerId); } catch (_) {}
    trackEl.classList.remove('dragging');
  };
  trackEl.addEventListener('pointerup', stopDrag);
  trackEl.addEventListener('pointercancel', stopDrag);
}

bindVolumeTrackDrag(volumeTrack);
bindVolumeTrackDrag(document.getElementById('np-volume-track'));

btnMute.addEventListener('click', () => {
  state.isMuted = !state.isMuted;
  audio.volume = state.isMuted ? 0 : state.volume;
  const videoAudio = document.getElementById('np-video-audio');
  if (videoAudio) videoAudio.volume = state.isMuted ? 0 : state.volume;
  const npVolFill = document.getElementById('np-volume-fill');
  if (npVolFill) npVolFill.style.width = state.isMuted ? '0%' : `${state.volume * 100}%`;
  btnMute.classList.toggle('active', state.isMuted);
  syncVideoMuteButtonUI();
  if (settings.pauseOnZeroVol && state.isMuted && state.isPlaying) {
    audio.pause();
    if (videoAudio) videoAudio.pause();
    const nv = document.getElementById('np-native-video');
    if (nv && isVideoTimelineIndependent) nv.pause();
    state.isPlaying = false;
    updatePlayPauseUI();
  }
});

// Drawer Panels (Lyrics & Queue)
const sideDrawer = document.getElementById('side-drawer');
const drawerTitle = document.getElementById('drawer-title');
const lyricsView = document.getElementById('lyrics-drawer-view');
const queueView = document.getElementById('queue-drawer-view');

function openDrawer(panel) {
  if (state.activePanel === panel) {
    closeDrawer();
    return;
  }
  state.activePanel = panel;
  sideDrawer.classList.add('open');
  document.body.classList.add('drawer-open');

  const lyricsActions = document.getElementById('drawer-lyrics-actions');
  const lyricsBadge = document.getElementById('lyrics-source-badge');

  if (panel === 'lyrics') {
    drawerTitle.textContent = 'Synchronized Lyrics';
    if (lyricsActions) lyricsActions.style.display = 'inline-flex';
    lyricsView.style.display = 'flex';
    queueView.style.display = 'none';
    requestAnimationFrame(() => refreshLyricsViewsNow(true, true));
  } else {
    drawerTitle.textContent = 'Up Next Queue';
    if (lyricsActions) lyricsActions.style.display = 'none';
    if (lyricsBadge) lyricsBadge.style.display = 'none';
    lyricsView.style.display = 'none';
    queueView.style.display = 'block';
    renderQueue();
  }
}

function closeDrawer() {
  state.activePanel = null;
  sideDrawer.classList.remove('open');
  document.body.classList.remove('drawer-open');
  if (typeof updateLyricsResyncPills === 'function') updateLyricsResyncPills();
}

document.getElementById('drawer-close').addEventListener('click', closeDrawer);
document.getElementById('player-lyrics-btn').addEventListener('click', () => openDrawer('lyrics'));
document.getElementById('player-queue-btn').addEventListener('click', () => openDrawer('queue'));

// Lyrics Helpers & Parsers
function formatTimeTag(seconds) {
  const m = Math.floor(seconds / 60);
  const s = Math.floor(seconds % 60);
  const ms = Math.floor((seconds % 1) * 100);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}.${String(ms).padStart(2, '0')}`;
}

function parseLrc(lrcText) {
  if (!lrcText) return [];
  const lines = lrcText.split('\n');
  const result = [];
  const timeRegex = /\[(\d{2}):(\d{2})\.?(\d{2,3})?\](.*)/;

  for (const line of lines) {
    const match = timeRegex.exec(line.trim());
    if (match) {
      const minutes = parseInt(match[1], 10);
      const seconds = parseInt(match[2], 10);
      const ms = match[3] ? parseInt(match[3].padEnd(3, '0').substring(0, 3), 10) : 0;
      const totalSeconds = minutes * 60 + seconds + ms / 1000;
      const text = match[4].trim();
      if (text) {
        result.push({ time: totalSeconds, text });
      }
    }
  }

  return result.sort((a, b) => a.time - b.time);
}

// Lyrics Engine
let lyricsRequestToken = 0;

async function fetchLyrics(track) {
  if (!track || !track.id) return;
  const token = ++lyricsRequestToken;
  const targetTrackId = track.id;

  // Load saved timing offset
  const savedOffset = parseFloat(localStorage.getItem('opentune_lyrics_offset_' + track.id) || '0');
  state.lyricsOffset = isNaN(savedOffset) ? 0 : savedOffset;

  // 1. Check for user-customized lyrics in localStorage
  const customLyrics = localStorage.getItem('opentune_custom_lyrics_' + track.id);
  if (customLyrics && customLyrics.trim().length > 0) {
    if (token !== lyricsRequestToken || state.currentTrack?.id !== targetTrackId) return;
    state.rawLyricsText = customLyrics;
    state.lyricsSource = 'Custom / User Saved';
    const parsed = parseLrc(customLyrics);
    if (parsed.length > 0) {
      state.currentLyrics = parsed;
      state.activeLyricsIndex = -1;
      renderLyrics(parsed);
    } else {
      state.currentLyrics = [];
      renderPlainLyrics(customLyrics);
    }
    return;
  }

  // 2. Fetch from LRCLIB / Online
  try {
    const durSec = parseDurationToSeconds(track.duration);
    const res = await window.api.getLyrics(track.title, track.artist, durSec, track.id);
    if (token !== lyricsRequestToken || state.currentTrack?.id !== targetTrackId) return;

    const syncedLines = res.synced || res.lines || [];

    if (res.success && syncedLines.length > 0) {
      state.currentLyrics = syncedLines;
      state.rawLyricsText = syncedLines.map(l => `[${formatTimeTag(l.time)}] ${l.text}`).join('\n');
      state.lyricsSource = 'LRCLIB (Synced)';
      state.activeLyricsIndex = -1;
      renderLyrics(syncedLines);
      const current = audio.currentTime || 0;
      if (current > 0) {
        updateSyncedLyrics(current);
      }
    } else if (res.success && res.plain && res.plain.trim().length > 0) {
      state.currentLyrics = [];
      state.rawLyricsText = res.plain.trim();
      state.lyricsSource = 'LRCLIB (Plain Text)';
      renderPlainLyrics(res.plain.trim());
    } else {
      state.currentLyrics = [];
      state.rawLyricsText = '';
      state.lyricsSource = null;
      renderEmptyLyrics(track);
    }
  } catch (err) {
    if (token !== lyricsRequestToken || state.currentTrack?.id !== targetTrackId) return;
    renderEmptyLyrics(track);
  }
}

function buildLyricLineContent(lineEl, text) {
  lineEl.innerHTML = '';
  const tokens = String(text || '').split(/(\s+)/);
  const totalNonSpace = tokens.filter(t => !/^\s+$/.test(t)).join('').length || 1;
  let charCursor = 0;

  tokens.forEach((tok) => {
    if (!tok) return;
    if (/^\s+$/.test(tok)) {
      lineEl.appendChild(document.createTextNode(tok));
      return;
    }
    const span = document.createElement('span');
    span.className = 'lyric-word upcoming';
    const startRatio = charCursor / totalNonSpace;
    charCursor += tok.length;
    const endRatio = charCursor / totalNonSpace;
    span.dataset.wstart = startRatio.toFixed(4);
    span.dataset.wend = endRatio.toFixed(4);
    span.textContent = tok;
    lineEl.appendChild(span);
  });
}

const lyricDomCache = {
  drawer: [],
  np: [],
  lastLineProgressDrawer: -1,
  lastLineProgressNp: -1
};

function cacheLyricWords(lineEl) {
  const words = [];
  lineEl.querySelectorAll('.lyric-word').forEach((wordEl) => {
    words.push({
      el: wordEl,
      ws: parseFloat(wordEl.dataset.wstart || '0'),
      we: parseFloat(wordEl.dataset.wend || '1'),
      state: 'upcoming',
      lastWp: -1
    });
  });
  return { el: lineEl, words };
}

function renderLyrics(lines) {
  lyricsView.innerHTML = '';
  const npLyricsContent = document.getElementById('np-lyrics-content');
  if (npLyricsContent) npLyricsContent.innerHTML = '';

  lyricDomCache.drawer = [];
  lyricDomCache.np = [];
  lyricDomCache.lastLineProgressDrawer = -1;
  lyricDomCache.lastLineProgressNp = -1;

  const animStyle = settings.lyricsAnim || 'apple';
  const alignStyle = settings.lyricsAlign || 'center';
  lyricsView.dataset.anim = animStyle;
  lyricsView.dataset.align = alignStyle;
  if (npLyricsContent) {
    npLyricsContent.dataset.anim = animStyle;
    npLyricsContent.dataset.align = alignStyle;
  }

  if (state.lyricsSource) {
    const banner = document.createElement('div');
    banner.style.cssText = 'font-size: 0.74rem; color: var(--text-muted); text-align: center; margin-bottom: 16px; opacity: 0.75;';
    banner.innerHTML = `Source: <strong>${state.lyricsSource}</strong> ${state.lyricsOffset !== 0 ? `• Offset: ${state.lyricsOffset > 0 ? '+' : ''}${state.lyricsOffset.toFixed(1)}s` : ''}`;
    lyricsView.appendChild(banner);
  }

  const drawerFrag = document.createDocumentFragment();
  const npFrag = npLyricsContent ? document.createDocumentFragment() : null;

  lines.forEach((line, index) => {
    const el = document.createElement('div');
    el.className = 'lyrics-line dist-far';
    el.dataset.index = index;
    buildLyricLineContent(el, line.text);
    el.addEventListener('click', () => {
      if (settings.lyricsClickSeek === false) return;
      lyricsScrollPause.drawerUntil = 0;
      lyricsScrollPause.npUntil = 0;
      updateLyricsResyncPills();
      audio.currentTime = Math.max(0, line.time - (state.lyricsOffset || 0));
      refreshVisualFrame(true);
      requestAnimationFrame(() => {
        centerScrollLyricElement(lyricsView, el, true);
      });
    });
    lyricDomCache.drawer.push(cacheLyricWords(el));
    drawerFrag.appendChild(el);

    if (npFrag) {
      const npEl = document.createElement('div');
      npEl.className = 'lyrics-line dist-far';
      npEl.dataset.index = index;
      buildLyricLineContent(npEl, line.text);
      npEl.addEventListener('click', () => {
        if (settings.lyricsClickSeek === false) return;
        lyricsScrollPause.drawerUntil = 0;
        lyricsScrollPause.npUntil = 0;
        updateLyricsResyncPills();
        audio.currentTime = Math.max(0, line.time - (state.lyricsOffset || 0));
        refreshVisualFrame(true);
        requestAnimationFrame(() => {
          centerScrollLyricElement(npLyricsContent, npEl, true);
        });
      });
      lyricDomCache.np.push(cacheLyricWords(npEl));
      npFrag.appendChild(npEl);
    }
  });

  lyricsView.appendChild(drawerFrag);
  if (npLyricsContent && npFrag) npLyricsContent.appendChild(npFrag);
  updateBestPartButton(lines);
}

function findBestPartSeconds(lines, durationSec = 0) {
  if (!Array.isArray(lines) || lines.length < 4) return null;
  if (durationSec > 0 && durationSec < 60) return null;
  const timed = lines
    .filter(l => l && Number.isFinite(l.time) && l.time >= 0 && String(l.text || '').trim().length > 0)
    .sort((a, b) => a.time - b.time);
  if (timed.length < 4) return null;
  const keys = timed.map(l => String(l.text || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097f\u0a00-\u0a7f]+/g, ''));
  const counts = new Map();
  for (const k of keys) {
    if (k.length >= 4) counts.set(k, (counts.get(k) || 0) + 1);
  }
  let most = 0;
  for (const c of counts.values()) if (c > most) most = c;
  if (most < 2) return null;
  const maxStart = durationSec > 0 ? (durationSec - 30) : Infinity;
  const firstIdx = keys.findIndex((k, idx) => counts.get(k) === most && timed[idx].time >= 5 && timed[idx].time <= maxStart);
  if (firstIdx < 0) return null;
  let start = firstIdx;
  while (start > 0) {
    const cnt = counts.get(keys[start - 1]) || 0;
    if (cnt < 2 || cnt + 1 < most || timed[start - 1].time < 5 || (firstIdx - start) >= 4) break;
    start--;
  }
  return Math.max(0, timed[start].time - 0.25);
}

let bestPartHideTimer = null;

function hideBestPartButton(immediate = false) {
  if (bestPartHideTimer) {
    clearTimeout(bestPartHideTimer);
    bestPartHideTimer = null;
  }
  const btn = document.getElementById('np-best-part-btn');
  if (!btn) return;
  if (immediate) {
    btn.classList.remove('is-hiding');
    btn.style.display = 'none';
    return;
  }
  btn.classList.add('is-hiding');
  setTimeout(() => {
    if (btn.classList.contains('is-hiding')) {
      btn.style.display = 'none';
      btn.classList.remove('is-hiding');
    }
  }, 260);
}

function updateBestPartButton(lines) {
  const btn = document.getElementById('np-best-part-btn');
  if (!btn) return;
  if (bestPartHideTimer) {
    clearTimeout(bestPartHideTimer);
    bestPartHideTimer = null;
  }
  const dur = audio.duration || parseDurationToSeconds(state.currentTrack?.duration) || 0;
  const bestSec = findBestPartSeconds(lines, dur);
  if (bestSec === null) {
    hideBestPartButton(true);
    btn.onclick = null;
    return;
  }
  btn.classList.remove('is-hiding');
  btn.style.display = 'inline-flex';
  bestPartHideTimer = setTimeout(() => {
    hideBestPartButton(false);
  }, 5000);
  btn.onclick = () => {
    const media = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
    if (media) {
      try { media.currentTime = bestSec; } catch (_) {}
    }
    if (isVideoMode) {
      const nv = document.getElementById('np-native-video');
      if (nv && nv.src) try { nv.currentTime = bestSec; } catch (_) {}
    }
    lastRenderedSecond = -1;
    refreshVisualFrame(true);
    hideBestPartButton(true);
    showToast(`Jumped to Best Part (${formatTime(bestSec)})`);
  };
}

let activeSponsorSegments = [];
let sponsorBlockReqToken = 0;
let lastSponsorSkippedEnd = -1;

async function loadSponsorBlockForTrack(videoId) {
  activeSponsorSegments = [];
  lastSponsorSkippedEnd = -1;
  if (!videoId || settings.sponsorblock === false || !window.api?.getSponsorBlockSegments) return;
  const token = ++sponsorBlockReqToken;
  try {
    const segs = await window.api.getSponsorBlockSegments(videoId);
    if (token !== sponsorBlockReqToken) return;
    activeSponsorSegments = Array.isArray(segs) ? segs : [];
  } catch (_) {}
}

function checkSponsorBlockSkip(mediaEl) {
  if (!mediaEl || settings.sponsorblock === false || activeSponsorSegments.length === 0) return;
  const cur = mediaEl.currentTime || 0;
  const dur = Number.isFinite(mediaEl.duration) ? mediaEl.duration : 0;
  for (const seg of activeSponsorSegments) {
    if (seg.videoDuration > 0 && dur > 0 && Math.abs(seg.videoDuration - dur) >= 3) continue;
    if (cur >= seg.start && cur < seg.end - 0.5 && Math.abs(lastSponsorSkippedEnd - seg.end) > 1) {
      lastSponsorSkippedEnd = seg.end;
      try { mediaEl.currentTime = seg.end; } catch (_) {}
      if (isVideoMode) {
        const nv = document.getElementById('np-native-video');
        if (nv && nv.src && nv !== mediaEl) try { nv.currentTime = seg.end; } catch (_) {}
      }
      showToast('Skipped non-music segment (SponsorBlock)', 'info', 2000);
      break;
    }
  }
}

audio.addEventListener('timeupdate', () => {
  if (!isVideoTimelineIndependent) checkSponsorBlockSkip(audio);
});
document.getElementById('np-video-audio')?.addEventListener('timeupdate', (e) => {
  if (isVideoMode && isVideoTimelineIndependent) checkSponsorBlockSkip(e.target);
});

function renderPlainLyrics(plainText) {
  hideBestPartButton(true);
  const searchIconSvg = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M21 21l-4.35-4.35"/></svg>';
  const headerInfo = `
    <div style="font-size: 0.76rem; color: var(--text-muted); text-align: center; margin-bottom: 14px; opacity: 0.85;">
      Plain Text Lyrics • <button id="btn-search-lyrics-from-plain" class="btn-subtle" style="font-size:0.72rem; padding:2px 8px; margin-left:4px;">${searchIconSvg} Search Synced LRC</button>
    </div>
  `;
  const bodyText = `<div style="line-height: 1.9; font-size: 0.95rem; color: var(--text-secondary); text-align: center; white-space: pre-wrap; padding: 10px 16px;">${plainText}</div>`;

  lyricsView.innerHTML = headerInfo + bodyText;
  document.getElementById('btn-search-lyrics-from-plain')?.addEventListener('click', openLyricsSearchModal);

  const npLyricsContent = document.getElementById('np-lyrics-content');
  if (npLyricsContent) {
    npLyricsContent.innerHTML = headerInfo + bodyText;
    npLyricsContent.querySelector('#btn-search-lyrics-from-plain')?.addEventListener('click', openLyricsSearchModal);
  }
}

function renderEmptyLyrics(track) {
  hideBestPartButton(true);
  const searchIconSvg = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M21 21l-4.35-4.35"/></svg>';
  const editIconSvg = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M3 17.25V21h3.75L17.81 9.94l-3.75-3.75L3 17.25zM20.71 7.04a.996.996 0 000-1.41l-2.34-2.34a.996.996 0 00-1.41 0l-1.83 1.83 3.75 3.75 1.83-1.83z"/></svg>';
  const emptyHtml = `
    <div class="lyrics-empty" style="text-align: center; padding: 40px 20px;">
      <svg width="42" height="42" viewBox="0 0 24 24" fill="var(--text-muted)" style="opacity: 0.4; margin-bottom: 12px;"><path d="M12 3v10.55c-.59-.34-1.27-.55-2-.55-2.21 0-4 1.79-4 4s1.79 4 4 4 4-1.79 4-4V7h4V3h-6z"/></svg>
      <div style="font-size: 0.95rem; font-weight: 600; margin-bottom: 6px;">No synchronized lyrics found</div>
      <p style="font-size: 0.82rem; color: var(--text-secondary); margin-bottom: 18px;">
        Search LRCLIB database or add your own synchronized LRC lyrics.
      </p>
      <div style="display: flex; gap: 10px; justify-content: center; flex-wrap: wrap;">
        <button class="btn-primary-action trigger-search-lyrics" style="padding: 8px 16px; font-size: 0.82rem;">${searchIconSvg} Find Lyrics Online</button>
        <button class="btn-subtle trigger-edit-lyrics" style="padding: 8px 16px; font-size: 0.82rem;">${editIconSvg} Add / Paste Lyrics</button>
      </div>
    </div>
  `;
  lyricsView.innerHTML = emptyHtml;
  lyricsView.querySelector('.trigger-search-lyrics')?.addEventListener('click', openLyricsSearchModal);
  lyricsView.querySelector('.trigger-edit-lyrics')?.addEventListener('click', openLyricsEditModal);

  const npLyricsContent = document.getElementById('np-lyrics-content');
  if (npLyricsContent) {
    npLyricsContent.innerHTML = emptyHtml;
    npLyricsContent.querySelector('.trigger-search-lyrics')?.addEventListener('click', openLyricsSearchModal);
    npLyricsContent.querySelector('.trigger-edit-lyrics')?.addEventListener('click', openLyricsEditModal);
  }
}

function resetCachedLineWords(lineEntry) {
  if (!lineEntry) return;
  for (let w = 0; w < lineEntry.words.length; w++) {
    const item = lineEntry.words[w];
    if (item.state !== 'upcoming') {
      item.el.classList.remove('sung', 'word-active');
      item.el.classList.add('upcoming');
      item.el.style.removeProperty('--wp');
      item.state = 'upcoming';
      item.lastWp = -1;
    }
  }
}

function updateLineWordProgressCached(lineEntry, progress, isSlideStyle) {
  if (!lineEntry) return;
  if (isSlideStyle) {
    lineEntry.el.style.setProperty('--line-progress', `${(progress * 100).toFixed(1)}%`);
  }
  const words = lineEntry.words;
  const lead = Math.min(1, progress * 1.04);
  for (let w = 0; w < words.length; w++) {
    const item = words[w];
    if (lead >= item.we) {
      if (item.state !== 'sung') {
        item.el.classList.add('sung');
        item.el.classList.remove('word-active', 'upcoming');
        item.el.style.removeProperty('--wp');
        item.state = 'sung';
        item.lastWp = 100;
      }
    } else if (lead >= item.ws) {
      const spanDur = Math.max(0.01, item.we - item.ws);
      const wp = Math.max(0, Math.min(100, ((lead - item.ws) / spanDur) * 100));
      if (item.state !== 'word-active') {
        item.el.classList.add('word-active');
        item.el.classList.remove('sung', 'upcoming');
        item.state = 'word-active';
      }
      if (Math.abs(wp - item.lastWp) >= 0.35 || wp >= 99) {
        item.lastWp = wp;
        item.el.style.setProperty('--wp', `${wp.toFixed(1)}%`);
      }
    } else if (item.state !== 'upcoming') {
      item.el.classList.add('upcoming');
      item.el.classList.remove('sung', 'word-active');
      item.el.style.removeProperty('--wp');
      item.state = 'upcoming';
      item.lastWp = -1;
    }
  }
}

const lyricsScrollPause = { drawerUntil: 0, npUntil: 0 };

function getLyricsScrollContainer(contentEl) {
  if (!contentEl) return null;
  if (contentEl.id === 'lyrics-drawer-view') {
    return contentEl.closest('.drawer-content') || contentEl.parentElement || contentEl;
  }
  if (contentEl.id === 'np-lyrics-content') {
    return document.getElementById('np-lyrics-container') || contentEl.parentElement || contentEl;
  }
  return contentEl;
}

function isNowPlayingOpen() {
  const npOverlay = document.getElementById('now-playing-fullscreen');
  return Boolean(npOverlay && npOverlay.classList.contains('open'));
}

function updateLyricsResyncPills() {
  const now = Date.now();
  const drawerBtn = document.getElementById('drawer-lyrics-resync-btn');
  const npBtn = document.getElementById('np-lyrics-resync-btn');
  if (drawerBtn) {
    const showDrawer = now < lyricsScrollPause.drawerUntil && sideDrawer.classList.contains('open') && state.activePanel === 'lyrics';
    drawerBtn.style.display = showDrawer ? 'inline-flex' : 'none';
  }
  if (npBtn) {
    const npLyrWrap = document.getElementById('np-lyrics-container');
    const showNp = now < lyricsScrollPause.npUntil && isNowPlayingOpen() && npLyrWrap && npLyrWrap.style.display !== 'none';
    npBtn.style.display = showNp ? 'inline-flex' : 'none';
  }
}

(function bindManualLyricsScrollPause() {
  const pauseDrawer = () => {
    if (!sideDrawer.classList.contains('open') || state.activePanel !== 'lyrics') return;
    if (!state.currentLyrics || state.currentLyrics.length === 0) return;
    lyricsScrollPause.drawerUntil = Date.now() + 4500;
    updateLyricsResyncPills();
  };
  const pauseNp = () => {
    const npLyrWrap = document.getElementById('np-lyrics-container');
    if (!isNowPlayingOpen() || !npLyrWrap || npLyrWrap.style.display === 'none') return;
    if (!state.currentLyrics || state.currentLyrics.length === 0) return;
    lyricsScrollPause.npUntil = Date.now() + 4500;
    updateLyricsResyncPills();
  };

  const drawerBox = document.querySelector('#side-drawer .drawer-content');
  const npBox = document.getElementById('np-lyrics-container');
  ['wheel', 'touchmove'].forEach((evt) => {
    drawerBox?.addEventListener(evt, pauseDrawer, { passive: true });
    npBox?.addEventListener(evt, pauseNp, { passive: true });
  });

  document.getElementById('drawer-lyrics-resync-btn')?.addEventListener('click', () => {
    lyricsScrollPause.drawerUntil = 0;
    updateLyricsResyncPills();
    refreshLyricsViewsNow(true, true);
  });
  document.getElementById('np-lyrics-resync-btn')?.addEventListener('click', () => {
    lyricsScrollPause.npUntil = 0;
    updateLyricsResyncPills();
    refreshLyricsViewsNow(true, true);
  });
})();

function centerScrollLyricElement(scrollContainer, lineEl, instant = false) {
  const targetBox = getLyricsScrollContainer(scrollContainer);
  if (!targetBox || !lineEl) return;
  const cRect = targetBox.getBoundingClientRect();
  const lRect = lineEl.getBoundingClientRect();
  if (cRect.height <= 0 || lRect.height <= 0) return;
  const targetTop = targetBox.scrollTop + (lRect.top - cRect.top) - (cRect.height * 0.46) + (lRect.height * 0.5);
  targetBox.scrollTo({
    top: Math.max(0, targetTop),
    behavior: (instant || settings.reducedMotion) ? 'auto' : 'smooth'
  });
}

function applyLyricsWindowState(cachedLines, scrollContainer, prevIdx, activeIdx, forceFull = false, ignorePause = false) {
  if (!cachedLines || cachedLines.length === 0) return;

  const setLineClass = (i) => {
    if (i < 0 || i >= cachedLines.length) return;
    const entry = cachedLines[i];
    const dist = Math.abs(i - activeIdx);
    const isActive = i === activeIdx;
    const cls = entry.el.classList;
    cls.toggle('active', isActive);
    cls.toggle('past', !isActive && i < activeIdx);
    cls.toggle('dist-1', !isActive && dist === 1);
    cls.toggle('dist-2', !isActive && dist === 2);
    cls.toggle('dist-far', !isActive && dist >= 3);
    if (!isActive) resetCachedLineWords(entry);
  };

  if (forceFull || prevIdx < 0) {
    for (let i = 0; i < cachedLines.length; i++) setLineClass(i);
  } else {
    const startPrev = Math.max(0, prevIdx - 4);
    const endPrev = Math.min(cachedLines.length - 1, prevIdx + 4);
    for (let i = startPrev; i <= endPrev; i++) setLineClass(i);

    const startNew = Math.max(0, activeIdx - 4);
    const endNew = Math.min(cachedLines.length - 1, activeIdx + 4);
    for (let i = startNew; i <= endNew; i++) setLineClass(i);
  }

  const isDrawerTarget = scrollContainer && scrollContainer.id === 'lyrics-drawer-view';
  const pausedUntil = isDrawerTarget ? lyricsScrollPause.drawerUntil : lyricsScrollPause.npUntil;
  const isPaused = !ignorePause && Date.now() < pausedUntil;

  if (settings.lyricsAutoScroll !== false && !isPaused && activeIdx >= 0 && cachedLines[activeIdx]) {
    centerScrollLyricElement(scrollContainer, cachedLines[activeIdx].el, forceFull && ignorePause);
  }
  updateLyricsResyncPills();
}

function refreshLyricsViewsNow(forceFull = false, ignorePause = false) {
  if (!state.currentLyrics || state.currentLyrics.length === 0) return;
  const idx = state.activeLyricsIndex;
  const drawerVisible = sideDrawer.classList.contains('open') && state.activePanel === 'lyrics';
  if (drawerVisible && lyricDomCache.drawer.length > 0) {
    applyLyricsWindowState(lyricDomCache.drawer, lyricsView, idx, idx, forceFull, ignorePause);
  }
  const npLyrWrap = document.getElementById('np-lyrics-container');
  const npScroll = document.getElementById('np-lyrics-content');
  const npVisible = isNowPlayingOpen() && npLyrWrap && npLyrWrap.style.display !== 'none';
  if (npVisible && lyricDomCache.np.length > 0) {
    applyLyricsWindowState(lyricDomCache.np, npScroll || npLyrWrap, idx, idx, forceFull, ignorePause);
  }
}

function updateSyncedLyrics(currentTime) {
  if (!state.currentLyrics || state.currentLyrics.length === 0) return;

  const drawerVisible = sideDrawer.classList.contains('open') && state.activePanel === 'lyrics';
  const npLyrWrap = document.getElementById('np-lyrics-container');
  const npScroll = document.getElementById('np-lyrics-content');
  const npVisible = Boolean(isNowPlayingOpen() && npLyrWrap && npLyrWrap.style.display !== 'none');

  const animMode = settings.lyricsAnim || 'apple';
  const anticipation = (animMode === 'apple' || animMode === 'karaoke') ? 0.14 : 0.08;
  const effectiveTime = currentTime + (state.lyricsOffset || 0) + anticipation;

  let activeIdx = -1;
  const len = state.currentLyrics.length;
  for (let i = 0; i < len; i++) {
    if (effectiveTime >= state.currentLyrics[i].time) {
      activeIdx = i;
    } else {
      break;
    }
  }

  const prevIdx = state.activeLyricsIndex;
  const changed = activeIdx !== prevIdx && activeIdx >= 0;
  if (changed) {
    state.activeLyricsIndex = activeIdx;
  }

  updateLyricsResyncPills();
  if (!drawerVisible && !npVisible) return;

  if (changed) {
    if (drawerVisible) applyLyricsWindowState(lyricDomCache.drawer, lyricsView, prevIdx, activeIdx, false);
    if (npVisible) applyLyricsWindowState(lyricDomCache.np, npScroll || npLyrWrap, prevIdx, activeIdx, false);
  }

  if (activeIdx >= 0) {
    const curStart = state.currentLyrics[activeIdx].time;
    const nextStart = activeIdx + 1 < len
      ? state.currentLyrics[activeIdx + 1].time
      : Math.max(curStart + 4.0, (audio.duration || curStart + 4.0));
    const lineDur = Math.max(0.55, nextStart - curStart);
    const progress = Math.max(0, Math.min(1, (effectiveTime - curStart) / lineDur));
    const isSlideStyle = (settings.lyricsAnim || 'apple') === 'slide';

    if (drawerVisible && lyricDomCache.drawer[activeIdx]) {
      updateLineWordProgressCached(lyricDomCache.drawer[activeIdx], progress, isSlideStyle);
    }
    if (npVisible && lyricDomCache.np[activeIdx]) {
      updateLineWordProgressCached(lyricDomCache.np[activeIdx], progress, isSlideStyle);
    }
  }
}

// --- Lyrics Finder / Search Modal ---
const lyricsSearchModal = document.getElementById('lyrics-search-modal');
const lyricsSearchQueryInput = document.getElementById('lyrics-search-query-input');
const lyricsSearchSubmitBtn = document.getElementById('lyrics-search-submit-btn');
const lyricsSearchResultsList = document.getElementById('lyrics-search-results-list');
const lyricsSearchStatus = document.getElementById('lyrics-search-status');

function openAppDialog(el) {
  if (!el) return;
  if (typeof el.show === 'function') {
    el.style.display = '';
    el.open = true;
    el.show();
  } else {
    el.style.display = 'flex';
  }
}

function closeAppDialog(el) {
  if (!el) return;
  if (typeof el.hide === 'function') {
    el.hide();
    el.open = false;
    el.style.display = '';
  } else {
    el.style.display = 'none';
  }
}

function isAppDialogOpen(el) {
  if (!el) return false;
  if (typeof el.show === 'function') {
    return Boolean(el.open || el.shadowRoot?.querySelector('dialog[open]'));
  }
  return el.style.display === 'flex';
}

function stripViewsPlaysMetadata(str, isArtist = false) {
  let out = String(str || '')
    .replace(/\s*[•|·-]\s*\d[\d.,]*\s*[KMB]?(?:\s*(?:views?|plays?))?\b/gi, '')
    .replace(/\b\d[\d.,]*\s*[KMB]?\s*(?:views?|plays?)\b/gi, '');
  if (isArtist) {
    out = out.replace(/\b\d+(?:[.,]\d+)?\s*[KMB]\b/gi, '');
  }
  return out.replace(/\s{2,}/g, ' ').trim();
}

function openLyricsSearchModal() {
  if (!lyricsSearchModal) return;
  const cleanTitle = stripViewsPlaysMetadata(state.currentTrack?.title || '', false).replace(/Unknown Title/gi, '').trim();
  const cleanArtist = stripViewsPlaysMetadata(cleanArtistName(state.currentTrack?.artist || ''), true).replace(/Unknown Artist/gi, '').trim();
  const defaultQuery = state.currentTrack ? `${cleanTitle} ${cleanArtist}`.trim() : '';
  if (lyricsSearchQueryInput) {
    lyricsSearchQueryInput.value = defaultQuery;
  }
  if (lyricsSearchResultsList) lyricsSearchResultsList.innerHTML = '';
  if (lyricsSearchStatus) lyricsSearchStatus.style.display = 'none';
  openAppDialog(lyricsSearchModal);
  lyricsSearchQueryInput?.focus();
  if (defaultQuery) {
    executeLyricsSearch(defaultQuery);
  }
}

function closeLyricsSearchModal() {
  closeAppDialog(lyricsSearchModal);
}

let activeLyricsProviderFilter = 'All';
let lastLyricsSearchItems = [];

function renderLyricsProviderChips(items) {
  const chipsWrap = document.getElementById('lyrics-provider-chips');
  if (!chipsWrap) return;
  const knownProviders = ['All', 'LRCLIB', 'BetterLyrics', 'KuGou', 'NetEase', 'YouTube Music', 'Lyrics.ovh'];
  const counts = { All: items.length };
  items.forEach(it => {
    const p = it.provider || 'LRCLIB';
    counts[p] = (counts[p] || 0) + 1;
  });

  chipsWrap.innerHTML = '';
  knownProviders.forEach(prov => {
    const cnt = counts[prov] || 0;
    const chip = document.createElement('button');
    chip.type = 'button';
    const isActive = activeLyricsProviderFilter === prov;
    chip.style.cssText = `padding: 4px 10px; border-radius: 999px; font-size: 0.74rem; font-weight: 600; cursor: pointer; opacity: ${prov !== 'All' && cnt === 0 ? '0.55' : '1'}; border: 1px solid ${isActive ? 'var(--md-sys-color-primary)' : 'var(--md-sys-color-outline-variant)'}; background: ${isActive ? 'color-mix(in srgb, var(--md-sys-color-primary) 20%, transparent)' : 'transparent'}; color: ${isActive ? 'var(--md-sys-color-primary)' : 'var(--text-secondary)'}; font-family: inherit;`;
    chip.textContent = `${prov} (${cnt})`;
    chip.addEventListener('click', () => {
      activeLyricsProviderFilter = prov;
      renderLyricsProviderChips(lastLyricsSearchItems);
      renderLyricsSearchItems(lastLyricsSearchItems);
    });
    chipsWrap.appendChild(chip);
  });
}

function renderLyricsSearchItems(items) {
  if (!lyricsSearchResultsList) return;
  lyricsSearchResultsList.innerHTML = '';
  const filtered = activeLyricsProviderFilter === 'All'
    ? items
    : items.filter(it => (it.provider || 'LRCLIB') === activeLyricsProviderFilter);

  if (filtered.length === 0) {
    if (lyricsSearchStatus) {
      lyricsSearchStatus.style.display = 'block';
      lyricsSearchStatus.textContent = activeLyricsProviderFilter === 'All'
        ? 'No lyrics found across providers. Try searching with just the song title.'
        : `No results from ${activeLyricsProviderFilter}.`;
    }
    return;
  }
  if (lyricsSearchStatus) lyricsSearchStatus.style.display = 'none';

  filtered.forEach(item => {
    const providerName = item.provider || 'LRCLIB';
    const card = document.createElement('div');
    card.style.cssText = 'display: flex; align-items: center; justify-content: space-between; padding: 12px 14px; background: var(--bg-surface); border: var(--glass-border); border-radius: var(--radius-sm); gap: 12px; transition: background 0.2s ease;';
    card.innerHTML = `
      <div style="flex: 1; min-width: 0;">
        <div style="font-size: 0.9rem; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: var(--text-primary);">${escapeHtmlSafe(item.trackName)}</div>
        <div style="font-size: 0.8rem; color: var(--text-secondary); white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">${escapeHtmlSafe(item.artistName)} • ${escapeHtmlSafe(item.albumName || 'Single')}</div>
      </div>
      <div style="display: flex; align-items: center; gap: 6px; flex-shrink: 0;">
        <span style="font-size: 0.7rem; padding: 3px 8px; border-radius: 999px; font-weight: 600; background: color-mix(in srgb, var(--md-sys-color-primary) 16%, transparent); color: var(--md-sys-color-primary);">
          ${escapeHtmlSafe(providerName)}
        </span>
        <span style="font-size: 0.72rem; padding: 3px 8px; border-radius: 4px; font-weight: 600; background: ${item.hasSynced ? 'rgba(78, 205, 196, 0.2)' : 'rgba(255, 255, 255, 0.08)'}; color: ${item.hasSynced ? 'var(--secondary)' : 'var(--text-muted)'};">
          ${item.hasSynced ? 'Synced LRC' : 'Plain'}
        </span>
        <button class="btn-primary-action btn-apply-this-lyrics" style="padding: 6px 14px; font-size: 0.78rem;">Apply</button>
      </div>
    `;

    card.querySelector('.btn-apply-this-lyrics').onclick = () => {
      if (!state.currentTrack) return;
      const lyricsText = item.syncedLyrics || item.plainLyrics;
      if (!lyricsText) return;

      localStorage.setItem('opentune_custom_lyrics_' + state.currentTrack.id, lyricsText);
      state.rawLyricsText = lyricsText;
      state.lyricsSource = `${providerName} (${item.hasSynced ? 'Synced' : 'Plain'})`;

      if (item.hasSynced && item.syncedLyrics) {
        state.currentLyrics = parseLrc(item.syncedLyrics);
        state.activeLyricsIndex = -1;
        renderLyrics(state.currentLyrics);
      } else {
        state.currentLyrics = [];
        renderPlainLyrics(item.plainLyrics);
      }

      closeLyricsSearchModal();
    };

    lyricsSearchResultsList.appendChild(card);
  });
}

async function executeLyricsSearch(query) {
  if (!query || !query.trim()) return;
  activeLyricsProviderFilter = 'All';
  lastLyricsSearchItems = [];
  if (lyricsSearchStatus) {
    lyricsSearchStatus.style.display = 'block';
    lyricsSearchStatus.style.whiteSpace = 'normal';
    lyricsSearchStatus.innerHTML = '<span class="spinner" style="width:14px;height:14px;display:inline-block;margin-right:6px;vertical-align:middle;"></span> Searching LRCLIB, BetterLyrics, KuGou, NetEase, YouTube Music &amp; Lyrics.ovh...';
  }
  if (lyricsSearchResultsList) lyricsSearchResultsList.innerHTML = '';

  try {
    const cleanQuery = stripViewsPlaysMetadata(query, false);
    const cleanArtist = stripViewsPlaysMetadata(cleanArtistName(state.currentTrack?.artist || ''), true);
    const res = await Promise.race([
      window.api.searchLyrics({
        query: cleanQuery,
        title: stripViewsPlaysMetadata(state.currentTrack?.title || '', false),
        artist: cleanArtist,
        videoId: state.currentTrack?.id || ''
      }),
      new Promise((_, reject) => setTimeout(() => reject(new Error('Lyrics search timed out')), 12000))
    ]);
    const items = res.results || res || [];
    lastLyricsSearchItems = Array.isArray(items) ? items : [];
    renderLyricsProviderChips(lastLyricsSearchItems);
    renderLyricsSearchItems(lastLyricsSearchItems);
  } catch (err) {
    if (lyricsSearchStatus) lyricsSearchStatus.textContent = 'Search failed: ' + err.message;
  }
}

lyricsSearchSubmitBtn?.addEventListener('click', () => {
  executeLyricsSearch(lyricsSearchQueryInput?.value || '');
});

lyricsSearchQueryInput?.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') {
    executeLyricsSearch(lyricsSearchQueryInput.value);
  }
});

document.getElementById('lyrics-search-modal-close')?.addEventListener('click', closeLyricsSearchModal);
document.getElementById('btn-search-lyrics-open')?.addEventListener('click', openLyricsSearchModal);
document.getElementById('np-btn-search-lyrics')?.addEventListener('click', openLyricsSearchModal);
lyricsSearchModal?.addEventListener('click', (e) => {
  if (e.target === lyricsSearchModal) closeLyricsSearchModal();
});

// --- Lyrics Editor & Sync Offset Modal ---
const lyricsEditModal = document.getElementById('lyrics-edit-modal');
const lyricsEditTextarea = document.getElementById('lyrics-edit-textarea');
const lyricsOffsetDisplay = document.getElementById('lyrics-offset-display');
const lyricsEditSongLabel = document.getElementById('lyrics-edit-song-label');

function updateOffsetDisplay() {
  if (!lyricsOffsetDisplay) return;
  const off = state.lyricsOffset || 0;
  lyricsOffsetDisplay.textContent = (off >= 0 ? '+' : '') + off.toFixed(1) + 's';
}

const lyricsConvertHinglishBtn = document.getElementById('lyrics-convert-hinglish-btn');

function hasHindiOrUrduScript(text) {
  return /[\u0900-\u097F\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF\u0A00-\u0A7F]/.test(text || '');
}

function updateHinglishConvertBtn() {
  if (!lyricsConvertHinglishBtn) return;
  const val = lyricsEditTextarea?.value || '';
  lyricsConvertHinglishBtn.style.display = hasHindiOrUrduScript(val) ? 'inline-flex' : 'none';
}

lyricsEditTextarea?.addEventListener('input', updateHinglishConvertBtn);

lyricsConvertHinglishBtn?.addEventListener('click', async () => {
  if (!lyricsEditTextarea) return;
  const raw = lyricsEditTextarea.value || '';
  if (!hasHindiOrUrduScript(raw)) return;
  const prevHtml = lyricsConvertHinglishBtn.innerHTML;
  lyricsConvertHinglishBtn.disabled = true;
  lyricsConvertHinglishBtn.innerHTML = '<span class="spinner" style="width:13px;height:13px;display:inline-block;"></span> Converting...';
  try {
    const res = await window.api.transliterateLyricsHinglish(raw);
    if (res?.success && res.text) {
      lyricsEditTextarea.value = res.text;
      updateHinglishConvertBtn();
      showToast('Converted to Hinglish — click "Save & Apply Lyrics" to apply', 'success', 3500);
    } else {
      showToast('Could not convert lyrics to Hinglish.', 'error');
    }
  } catch (err) {
    showToast(`Conversion error: ${err?.message || err}`, 'error');
  } finally {
    lyricsConvertHinglishBtn.disabled = false;
    lyricsConvertHinglishBtn.innerHTML = prevHtml;
  }
});

function openLyricsEditModal() {
  if (!lyricsEditModal) return;
  if (lyricsEditSongLabel) {
    lyricsEditSongLabel.textContent = state.currentTrack ? `${state.currentTrack.title} • ${state.currentTrack.artist}` : 'Editing lyrics';
  }
  if (lyricsEditTextarea) {
    lyricsEditTextarea.value = state.rawLyricsText || '';
  }
  updateHinglishConvertBtn();
  updateOffsetDisplay();
  openAppDialog(lyricsEditModal);
  lyricsEditTextarea?.focus();
}

function closeLyricsEditModal() {
  closeAppDialog(lyricsEditModal);
}

document.getElementById('lyrics-offset-minus')?.addEventListener('click', () => {
  state.lyricsOffset = (state.lyricsOffset || 0) - 0.5;
  updateOffsetDisplay();
  if (state.currentTrack) {
    localStorage.setItem('opentune_lyrics_offset_' + state.currentTrack.id, state.lyricsOffset);
  }
});

document.getElementById('lyrics-offset-plus')?.addEventListener('click', () => {
  state.lyricsOffset = (state.lyricsOffset || 0) + 0.5;
  updateOffsetDisplay();
  if (state.currentTrack) {
    localStorage.setItem('opentune_lyrics_offset_' + state.currentTrack.id, state.lyricsOffset);
  }
});

document.getElementById('lyrics-offset-reset')?.addEventListener('click', () => {
  state.lyricsOffset = 0;
  updateOffsetDisplay();
  if (state.currentTrack) {
    localStorage.setItem('opentune_lyrics_offset_' + state.currentTrack.id, '0');
  }
});

document.getElementById('lyrics-edit-save-btn')?.addEventListener('click', () => {
  if (!state.currentTrack) return;
  const val = lyricsEditTextarea?.value || '';
  localStorage.setItem('opentune_custom_lyrics_' + state.currentTrack.id, val);
  state.rawLyricsText = val;
  state.lyricsSource = 'User Saved';

  const parsed = parseLrc(val);
  if (parsed.length > 0) {
    state.currentLyrics = parsed;
    state.activeLyricsIndex = -1;
    renderLyrics(parsed);
  } else if (val.trim().length > 0) {
    state.currentLyrics = [];
    renderPlainLyrics(val.trim());
  } else {
    state.currentLyrics = [];
    renderEmptyLyrics(state.currentTrack);
  }

  closeLyricsEditModal();
});

document.getElementById('lyrics-edit-reset-btn')?.addEventListener('click', () => {
  if (!state.currentTrack) return;
  localStorage.removeItem('opentune_custom_lyrics_' + state.currentTrack.id);
  localStorage.removeItem('opentune_lyrics_offset_' + state.currentTrack.id);
  state.lyricsOffset = 0;
  updateOffsetDisplay();
  closeLyricsEditModal();
  fetchLyrics(state.currentTrack);
});

document.getElementById('lyrics-edit-cancel-btn')?.addEventListener('click', closeLyricsEditModal);
document.getElementById('lyrics-edit-modal-close')?.addEventListener('click', closeLyricsEditModal);
document.getElementById('btn-edit-lyrics-open')?.addEventListener('click', openLyricsEditModal);
document.getElementById('np-btn-edit-lyrics')?.addEventListener('click', openLyricsEditModal);
document.getElementById('np-btn-lyrics-font')?.addEventListener('click', () => {
  const order = ['default', 'sf-pro', 'poppins', 'jakarta', 'serif', 'space-grotesk', 'jetbrains'];
  const cur = state.settings.lyricsFont || 'default';
  const next = order[(order.indexOf(cur) + 1) % order.length];
  state.settings.lyricsFont = next;
  applySettings();
  saveSettings();
});
lyricsEditModal?.addEventListener('click', (e) => {
  if (e.target === lyricsEditModal) closeLyricsEditModal();
});

// Queue Management, Edit Mode & Drag-and-Drop Reorder
let draggedQueueIdx = -1;

function moveQueueItem(fromIndex, toIndex, options = {}) {
  if (
    fromIndex < 0 || fromIndex >= state.queue.length ||
    toIndex < 0 || toIndex >= state.queue.length ||
    fromIndex === toIndex
  ) return;

  const [moved] = state.queue.splice(fromIndex, 1);
  state.queue.splice(toIndex, 0, moved);

  state.queueIndex = state.queueIndex >= 0 ? remapIndexOnMove(state.queueIndex, fromIndex, toIndex) : -1;
  state.priorityNextIndices = (state.priorityNextIndices || []).map(i => remapIndexOnMove(i, fromIndex, toIndex));
  state.shuffleBag = (state.shuffleBag || []).map(i => remapIndexOnMove(i, fromIndex, toIndex));
  state.shuffleHistory = (state.shuffleHistory || []).map(i => remapIndexOnMove(i, fromIndex, toIndex));
  state.shuffleForwardStack = (state.shuffleForwardStack || []).map(i => remapIndexOnMove(i, fromIndex, toIndex));

  if (!options.skipRender) {
    renderQueue();
    savePersistentQueue();
    preloadAdjacentTracks();
  }
}

function moveUpcomingQueueItem(fromQueueIdx, toQueueIdx) {
  if (fromQueueIdx === toQueueIdx || fromQueueIdx < 0 || toQueueIdx < 0) return;
  const upcoming = getOrderedUpcomingIndices();
  const fromPos = upcoming.indexOf(fromQueueIdx);
  const toPos = upcoming.indexOf(toQueueIdx);

  if (fromPos === -1 || toPos === -1) {
    moveQueueItem(fromQueueIdx, toQueueIdx);
    return;
  }

  const prevPrioritySet = new Set(state.priorityNextIndices || []);
  const prevPriorityCount = (state.priorityNextIndices || []).filter(i => upcoming.includes(i)).length;
  const newOrder = [...upcoming];
  const [moved] = newOrder.splice(fromPos, 1);
  newOrder.splice(toPos, 0, moved);

  let nextPriorityCount = prevPriorityCount;
  if (!prevPrioritySet.has(fromQueueIdx) && prevPrioritySet.has(toQueueIdx)) {
    nextPriorityCount = Math.min(newOrder.length, prevPriorityCount + 1);
  } else if (prevPrioritySet.has(fromQueueIdx) && !prevPrioritySet.has(toQueueIdx) && toPos >= prevPriorityCount - 1) {
    nextPriorityCount = Math.max(0, prevPriorityCount - 1);
  }

  state.priorityNextIndices = newOrder.slice(0, nextPriorityCount);

  if (state.isShuffle) {
    state.shuffleForwardStack = [];
    state.shuffleBag = newOrder.slice(nextPriorityCount);
    renderQueue();
    savePersistentQueue();
    preloadAdjacentTracks();
  } else {
    moveQueueItem(fromQueueIdx, toQueueIdx);
  }
}

function removeQueueItemAt(index) {
  if (index < 0 || index >= state.queue.length) return;
  const wasCurrent = index === state.queueIndex;
  state.queue.splice(index, 1);
  removeIndexFromTracking(index);
  shiftQueueTrackingIndices(index + 1, -1);

  if (index < state.queueIndex) {
    state.queueIndex--;
  } else if (wasCurrent) {
    if (state.queue.length === 0) {
      state.queueIndex = -1;
      audio.pause();
      state.isPlaying = false;
      updatePlayPauseUI();
    } else {
      const nextUpcoming = getOrderedUpcomingIndices();
      const nextIdx = nextUpcoming.length > 0 ? nextUpcoming[0] : Math.min(index, state.queue.length - 1);
      playTrack(state.queue[nextIdx], null, nextIdx, { preserveShuffleForward: true });
      return;
    }
  }

  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
}

let draggedNpQueueIdx = -1;

function updateQueueSummary() {
  const summaryEl = document.getElementById('queue-summary');
  if (!summaryEl) return;
  if (state.queue.length === 0) {
    summaryEl.textContent = '0 tracks in queue';
    return;
  }
  const upcomingCount = getOrderedUpcomingIndices().length;
  const currentCount = (state.queueIndex >= 0 && state.queueIndex < state.queue.length) ? 1 : 0;
  const playedCount = Math.max(0, state.queue.length - upcomingCount - currentCount);
  const totalSec = state.queue.reduce((acc, t) => acc + parseDurationToSeconds(t.duration), 0);
  const mins = Math.round(totalSec / 60);
  const durLabel = mins >= 60 ? `${Math.floor(mins / 60)}h ${mins % 60}m` : `${mins}m`;
  const playedSuffix = playedCount > 0 && !state.showPlayedInQueue ? ` • ${playedCount} played hidden` : '';
  summaryEl.textContent = `${upcomingCount} up next • ~${durLabel}${playedSuffix}`;
}

function renderNowPlayingQueue() {
  const npList = document.getElementById('np-queue-list');
  const npCount = document.getElementById('np-queue-count');
  if (!npList) return;
  npList.innerHTML = '';

  const npEditBtn = document.getElementById('np-btn-edit-queue');
  if (npEditBtn) npEditBtn.classList.toggle('active', Boolean(state.npQueueEditing));
  const npPlayedBtn = document.getElementById('np-btn-toggle-played-queue');
  if (npPlayedBtn) {
    npPlayedBtn.classList.toggle('active', Boolean(state.showPlayedInQueue));
    npPlayedBtn.title = state.showPlayedInQueue ? 'Hide previously played songs' : 'Show previously played songs';
  }

  if (state.queue.length === 0) {
    if (npCount) npCount.textContent = 'Up Next (0)';
    npList.innerHTML = '<div style="padding:24px;text-align:center;color:var(--text-muted);font-size:0.84rem;">Queue is empty. Play a song, album, or playlist to fill Up Next.</div>';
    return;
  }

  const upcomingIndices = getOrderedUpcomingIndices();
  const prioritySet = new Set(state.priorityNextIndices || []);
  const currentIdx = (state.queueIndex >= 0 && state.queueIndex < state.queue.length) ? state.queueIndex : -1;
  const shownSet = new Set(upcomingIndices);
  if (currentIdx !== -1) shownSet.add(currentIdx);
  const pastIndices = [];
  for (let i = 0; i < state.queue.length; i++) {
    if (!shownSet.has(i)) pastIndices.push(i);
  }

  if (npCount) {
    npCount.textContent = `Up Next • ${upcomingIndices.length} track${upcomingIndices.length === 1 ? '' : 's'}${state.isShuffle ? ' • Shuffled' : ''}`;
  }

  const appendNpRow = (index, labelHtml, options = {}) => {
    const track = state.queue[index];
    if (!track) return;
    const { isCurrent = false, isPast = false, isUpcoming = false, upcomingPos = -1, upcomingLen = 0, isPriorityNext = false } = options;
    const row = document.createElement('div');
    row.className = `np-queue-item ${isCurrent ? 'active' : ''} ${isPast ? 'played-past' : ''} ${state.npQueueEditing && isUpcoming ? 'np-queue-editing' : ''}`;
    row.dataset.queueIndex = String(index);
    row.draggable = Boolean(isUpcoming);

    const numInner = isCurrent
      ? '<span class="eq-bars"><span></span><span></span><span></span></span>'
      : (isUpcoming
        ? `<span class="np-queue-drag-handle" title="Drag to reorder">${labelHtml}</span>`
        : labelHtml);

    const actionsHtml = isUpcoming
      ? `
        <div class="np-queue-actions">
          <button type="button" class="track-action-btn np-move-up" title="Move up" ${upcomingPos <= 0 ? 'disabled' : ''}>
            <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M7.41 15.41L12 10.83l4.59 4.58L18 14l-6-6-6 6z"/></svg>
          </button>
          <button type="button" class="track-action-btn np-move-down" title="Move down" ${upcomingPos >= upcomingLen - 1 ? 'disabled' : ''}>
            <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M7.41 8.59L12 13.17l4.59-4.58L18 10l-6 6-6-6z"/></svg>
          </button>
          <button type="button" class="track-action-btn np-remove-queue" title="Remove from queue">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>
          </button>
        </div>
      `
      : '';

    let qStats = null;
    try {
      qStats = JSON.parse(localStorage.getItem('opentune_track_stats_' + track.id) || 'null');
    } catch (_) {}
    const qViews = track.views || track.plays || qStats?.views;
    const qViewsText = qViews ? (typeof qViews === 'number' ? formatCompactNumber(qViews) : String(qViews).replace(/\s*(?:views?|plays?)/i, '')) : '';
    const qViewsHtml = qViewsText ? `<span class="track-stat-pill track-stat-views" style="font-size:0.68rem;padding:1px 5px;" title="${escapeHtmlSafe(String(qViews))}"><svg width="9" height="9" viewBox="0 0 24 24" fill="currentColor"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg><span>${escapeHtmlSafe(qViewsText)}</span></span>` : '';

    row.innerHTML = `
      <span class="np-queue-num">${numInner}</span>
      <img class="np-queue-thumb" src="${upgradeCover(track.thumbnail, 256)}" loading="lazy">
      <div class="np-queue-info">
        <div style="display:flex;align-items:center;gap:6px;min-width:0;">
          <span class="np-queue-title">${track.title || 'Unknown'}</span>
          ${isPriorityNext ? '<span class="queue-next-pill">Next</span>' : ''}
        </div>
        <div style="display:flex;align-items:center;gap:6px;min-width:0;">
          <span class="np-queue-artist">${cleanArtistName(track.artist) || 'Unknown Artist'}</span>
          ${qViewsHtml}
        </div>
      </div>
      <span class="np-queue-dur">${track.duration || ''}</span>
      ${actionsHtml}
    `;

    if (isUpcoming) {
      const btnUp = row.querySelector('.np-move-up');
      const btnDown = row.querySelector('.np-move-down');
      const btnRemove = row.querySelector('.np-remove-queue');

      btnUp?.addEventListener('click', (e) => {
        e.stopPropagation();
        e.preventDefault();
        if (upcomingPos > 0) {
          moveUpcomingQueueItem(index, upcomingIndices[upcomingPos - 1]);
          renderNowPlayingQueue();
        }
      });

      btnDown?.addEventListener('click', (e) => {
        e.stopPropagation();
        e.preventDefault();
        if (upcomingPos < upcomingLen - 1) {
          moveUpcomingQueueItem(index, upcomingIndices[upcomingPos + 1]);
          renderNowPlayingQueue();
        }
      });

      btnRemove?.addEventListener('click', (e) => {
        e.stopPropagation();
        e.preventDefault();
        removeQueueItemAt(index);
        renderNowPlayingQueue();
      });

      row.addEventListener('dragstart', () => {
        draggedNpQueueIdx = index;
        row.classList.add('dragging-row');
      });
      row.addEventListener('dragend', () => {
        draggedNpQueueIdx = -1;
        row.classList.remove('dragging-row');
        npList.querySelectorAll('.np-queue-item').forEach(r => r.classList.remove('drag-over-top', 'drag-over-bottom'));
      });
      row.addEventListener('dragover', (e) => {
        e.preventDefault();
        if (draggedNpQueueIdx === -1 || draggedNpQueueIdx === index) return;
        const rect = row.getBoundingClientRect();
        const isTop = e.clientY < rect.top + rect.height / 2;
        row.classList.toggle('drag-over-top', isTop);
        row.classList.toggle('drag-over-bottom', !isTop);
      });
      row.addEventListener('dragleave', () => {
        row.classList.remove('drag-over-top', 'drag-over-bottom');
      });
      row.addEventListener('drop', (e) => {
        e.preventDefault();
        row.classList.remove('drag-over-top', 'drag-over-bottom');
        if (draggedNpQueueIdx !== -1 && draggedNpQueueIdx !== index) {
          moveUpcomingQueueItem(draggedNpQueueIdx, index);
          renderNowPlayingQueue();
        }
      });
    }

    row.addEventListener('click', (e) => {
      if (e.target.closest('.track-action-btn, button, .np-queue-actions')) return;
      playTrack(track, null, index);
    });
    row.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      e.stopPropagation();
      showContextMenu(e, track);
    });
    npList.appendChild(row);
  };

  if (currentIdx !== -1) {
    appendNpRow(currentIdx, '', { isCurrent: true });
  }
  upcomingIndices.forEach((idx, pos) => {
    appendNpRow(idx, `${pos + 1}`, {
      isUpcoming: true,
      upcomingPos: pos,
      upcomingLen: upcomingIndices.length,
      isPriorityNext: prioritySet.has(idx)
    });
  });
  if (state.showPlayedInQueue && pastIndices.length > 0) {
    const divider = document.createElement('div');
    divider.className = 'queue-section-label';
    divider.style.padding = '8px 6px 2px';
    divider.innerHTML = `<span>Earlier (${pastIndices.length})</span>`;
    npList.appendChild(divider);
    pastIndices.forEach((idx) => {
      appendNpRow(idx, `${idx + 1}`, { isPast: true });
    });
  }
}

function renderQueue() {
  const list = document.getElementById('queue-track-list');
  if (!list) return;
  list.innerHTML = '';
  updateQueueSummary();
  renderNowPlayingQueue();

  const editBtn = document.getElementById('btn-edit-queue');
  if (editBtn) editBtn.classList.toggle('active', state.queueEditing);
  const togglePlayedBtn = document.getElementById('btn-toggle-played-queue');
  if (togglePlayedBtn) {
    togglePlayedBtn.classList.toggle('active', Boolean(state.showPlayedInQueue));
    togglePlayedBtn.title = state.showPlayedInQueue ? 'Hide previously played songs' : 'Show previously played songs';
  }

  if (state.queue.length === 0) {
    list.innerHTML = '<div style="text-align:center; padding: 28px 16px; color: var(--text-muted); font-size: 0.86rem;">Queue is empty</div>';
    return;
  }

  const upcomingIndices = getOrderedUpcomingIndices();
  const prioritySet = new Set(state.priorityNextIndices || []);
  const currentIdx = (state.queueIndex >= 0 && state.queueIndex < state.queue.length) ? state.queueIndex : -1;
  const shownSet = new Set(upcomingIndices);
  if (currentIdx !== -1) shownSet.add(currentIdx);
  const pastIndices = [];
  for (let i = 0; i < state.queue.length; i++) {
    if (!shownSet.has(i)) pastIndices.push(i);
  }

  const buildQueueCard = (index, displayNum, options = {}) => {
    const track = state.queue[index];
    if (!track) return;
    const { isCurrent = false, isPast = false, isUpcoming = false, upcomingPos = -1, upcomingLen = 0 } = options;
    const card = document.createElement('div');
    card.className = `queue-item-card ${isCurrent ? 'active' : ''} ${isPast ? 'played-past' : ''} ${state.queueEditing && isUpcoming ? 'queue-editing' : ''}`;
    card.dataset.queueIndex = String(index);
    card.draggable = Boolean(state.queueEditing && isUpcoming);

    const actionsHtml = (state.queueEditing && isUpcoming)
      ? `
        <button class="track-action-btn move-queue-up" title="Move up" ${upcomingPos <= 0 ? 'disabled' : ''}>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M7.41 15.41L12 10.83l4.59 4.58L18 14l-6-6-6 6z"/></svg>
        </button>
        <button class="track-action-btn move-queue-down" title="Move down" ${upcomingPos >= upcomingLen - 1 ? 'disabled' : ''}>
          <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M7.41 8.59L12 13.17l4.59-4.58L18 10l-6 6-6-6z"/></svg>
        </button>
        <button class="track-action-btn remove-queue" title="Remove from queue">
          <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>
        </button>
      `
      : `
        <button class="track-action-btn remove-queue" title="Remove from queue">
          <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>
        </button>
      `;

    const numContent = isCurrent
      ? '<span class="eq-bars"><span></span><span></span><span></span></span>'
      : ((state.queueEditing && isUpcoming)
        ? '<span class="queue-drag-handle" title="Drag to reorder"><svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M11 18c0 1.1-.9 2-2 2s-2-.9-2-2 .9-2 2-2 2 .9 2 2zm-2-8c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0-6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm6 4c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z"/></svg></span>'
        : displayNum);

    card.innerHTML = `
      <span class="queue-item-num">${numContent}</span>
      <img class="queue-item-thumb" src="${upgradeCover(track.thumbnail, 256)}" loading="lazy">
      <div class="queue-item-info">
        <div class="queue-item-title-row">
          <span class="queue-item-title">${track.title || 'Unknown'}</span>
          ${isUpcoming && prioritySet.has(index) ? '<span class="queue-next-pill">Next</span>' : ''}
        </div>
        <span class="queue-item-artist">${renderArtistLinksHtml(track)}</span>
      </div>
      <span class="queue-item-dur">${track.duration || ''}</span>
      <div class="queue-item-actions">${actionsHtml}</div>
    `;

    bindArtistLinksInContainer(card, track);

    if (state.queueEditing && isUpcoming) {
      card.addEventListener('dragstart', () => {
        draggedQueueIdx = index;
        card.classList.add('dragging-row');
      });
      card.addEventListener('dragend', () => {
        draggedQueueIdx = -1;
        card.classList.remove('dragging-row');
        list.querySelectorAll('.queue-item-card').forEach(r => r.classList.remove('drag-over-top', 'drag-over-bottom'));
      });
      card.addEventListener('dragover', (e) => {
        e.preventDefault();
        if (draggedQueueIdx === -1 || draggedQueueIdx === index) return;
        const rect = card.getBoundingClientRect();
        const isTop = e.clientY < rect.top + rect.height / 2;
        card.classList.toggle('drag-over-top', isTop);
        card.classList.toggle('drag-over-bottom', !isTop);
      });
      card.addEventListener('dragleave', () => {
        card.classList.remove('drag-over-top', 'drag-over-bottom');
      });
      card.addEventListener('drop', (e) => {
        e.preventDefault();
        card.classList.remove('drag-over-top', 'drag-over-bottom');
        if (draggedQueueIdx !== -1 && draggedQueueIdx !== index) {
          moveUpcomingQueueItem(draggedQueueIdx, index);
        }
      });
    }

    card.addEventListener('click', (e) => {
      if (isUpcoming && e.target.closest('.move-queue-up')) {
        e.stopPropagation();
        if (upcomingPos > 0) moveUpcomingQueueItem(index, upcomingIndices[upcomingPos - 1]);
        return;
      }
      if (isUpcoming && e.target.closest('.move-queue-down')) {
        e.stopPropagation();
        if (upcomingPos < upcomingLen - 1) moveUpcomingQueueItem(index, upcomingIndices[upcomingPos + 1]);
        return;
      }
      if (e.target.closest('.remove-queue')) {
        e.stopPropagation();
        removeQueueItemAt(index);
        return;
      }
      if (e.target.closest('.clickable-artist-link')) return;
      playTrack(track, null, index);
    });
    card.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      e.stopPropagation();
      showContextMenu(e, track);
    });

    list.appendChild(card);
  };

  if (currentIdx !== -1) {
    const label = document.createElement('div');
    label.className = 'queue-section-label';
    label.innerHTML = '<span>Now Playing</span>';
    list.appendChild(label);
    buildQueueCard(currentIdx, '', { isCurrent: true });
  }

  if (upcomingIndices.length > 0) {
    const label = document.createElement('div');
    label.className = 'queue-section-label';
    label.innerHTML = `<span>Up Next (${upcomingIndices.length})</span><span>${state.isShuffle ? 'Shuffle On' : ''}</span>`;
    list.appendChild(label);
    upcomingIndices.forEach((idx, pos) => {
      buildQueueCard(idx, pos + 1, {
        isUpcoming: true,
        upcomingPos: pos,
        upcomingLen: upcomingIndices.length
      });
    });
  }

  if (state.showPlayedInQueue && pastIndices.length > 0) {
    const label = document.createElement('div');
    label.className = 'queue-section-label';
    label.innerHTML = `<span>Earlier in Queue (${pastIndices.length})</span>`;
    list.appendChild(label);
    pastIndices.forEach((idx, pos) => {
      buildQueueCard(idx, pos + 1, { isPast: true });
    });
  }
}

document.getElementById('btn-edit-queue')?.addEventListener('click', () => {
  state.queueEditing = !state.queueEditing;
  renderQueue();
});

const toggleShowPlayedInQueue = () => {
  state.showPlayedInQueue = !state.showPlayedInQueue;
  if (typeof settings !== 'undefined') {
    settings.showPlayedInQueue = state.showPlayedInQueue;
    try { localStorage.setItem('opentune_settings', JSON.stringify(settings)); } catch (_) {}
    setElementValue?.('setting-show-played-queue', settings.showPlayedInQueue);
  }
  renderQueue();
  showToast(state.showPlayedInQueue ? 'Showing previously played songs' : 'Hiding previously played songs', 'info', 2000);
};

document.getElementById('btn-toggle-played-queue')?.addEventListener('click', toggleShowPlayedInQueue);
document.getElementById('np-btn-toggle-played-queue')?.addEventListener('click', toggleShowPlayedInQueue);

document.getElementById('np-btn-edit-queue')?.addEventListener('click', () => {
  state.npQueueEditing = !state.npQueueEditing;
  renderNowPlayingQueue();
});

document.getElementById('np-btn-shuffle-queue')?.addEventListener('click', () => {
  document.getElementById('btn-shuffle-queue')?.click();
});

document.getElementById('btn-shuffle-queue')?.addEventListener('click', () => {
  if (state.queue.length <= 2) return;
  if (state.isShuffle) {
    const prioritySet = new Set(state.priorityNextIndices || []);
    const bag = (state.shuffleBag || []).filter(i => i >= 0 && i < state.queue.length && i !== state.queueIndex && !prioritySet.has(i));
    for (let i = bag.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [bag[i], bag[j]] = [bag[j], bag[i]];
    }
    state.shuffleBag = bag;
    state.shuffleForwardStack = [];
  } else {
    const start = state.queueIndex >= 0 ? state.queueIndex + 1 : 0;
    const tail = state.queue.slice(start);
    if (tail.length <= 1) return;
    for (let i = tail.length - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [tail[i], tail[j]] = [tail[j], tail[i]];
    }
    state.queue.splice(start, tail.length, ...tail);
    state.priorityNextIndices = [];
  }
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
  showToast('Up Next queue shuffled.', 'info');
});

document.getElementById('btn-clear-queue')?.addEventListener('click', () => {
  if (state.queue.length === 0) return;
  state.queue = [];
  state.queueIndex = -1;
  state.priorityNextIndices = [];
  state.shuffleBag = [];
  state.shuffleHistory = [];
  state.shuffleForwardStack = [];
  renderQueue();
  savePersistentQueue();
  showToast('Queue cleared.', 'info');
});

document.getElementById('btn-save-queue-playlist')?.addEventListener('click', () => {
  if (state.queue.length === 0) {
    showToast('Queue is empty — nothing to save.', 'error');
    return;
  }
  const pls = getLocalPlaylists();
  const stamp = new Date().toLocaleDateString(undefined, { month: 'short', day: 'numeric' });
  const newPl = {
    id: `pl_q_${Date.now()}`,
    title: `Queue (${stamp})`,
    description: `Saved from Playback Queue (${state.queue.length} tracks)`,
    thumbnail: state.queue[0]?.thumbnail || 'assets/icon.png',
    tracks: [...state.queue],
    createdAt: Date.now()
  };
  pls.unshift(newPl);
  saveLocalPlaylists(pls);
  showToast(`Saved ${state.queue.length} tracks to "${newPl.title}"`, 'success');
});

// Windows Media Session
function updateMediaSession(track) {
  if ('mediaSession' in navigator) {
    try {
      const hasArtwork = track.thumbnail && track.thumbnail.startsWith('http');
      navigator.mediaSession.metadata = new MediaMetadata({
        title: track.title || 'Unknown Title',
        artist: cleanArtistName(track.artist) || 'Unknown Artist',
        album: track.album || 'OpenTune Music',
        artwork: hasArtwork ? [{ src: upgradeCover(track.thumbnail, 512), sizes: '512x512', type: 'image/jpeg' }] : []
      });
    } catch (e) {
      console.warn('MediaSession metadata update failed:', e);
    }

    navigator.mediaSession.setActionHandler('play', () => {
      audio.play().catch(() => {}); state.isPlaying = true; updatePlayPauseUI();
    });
    navigator.mediaSession.setActionHandler('pause', () => {
      audio.pause(); state.isPlaying = false; updatePlayPauseUI();
    });
    navigator.mediaSession.setActionHandler('previoustrack', () => btnPrev.click());
    navigator.mediaSession.setActionHandler('nexttrack', () => btnNext.click());
    navigator.mediaSession.setActionHandler('seekto', (details) => { if (details.seekTime) audio.currentTime = details.seekTime; });
  }
}

// Search History, Auto-Suggestions & Discovery
const SEARCH_HISTORY_KEY = 'opentune_search_history';
let searchDebounce = null;

function getSearchHistory() {
  try {
    const arr = JSON.parse(localStorage.getItem(SEARCH_HISTORY_KEY) || '[]');
    return Array.isArray(arr) ? arr : [];
  } catch (_) {
    return [];
  }
}

function addSearchHistory(query) {
  const clean = (query || '').trim();
  if (!clean) return;
  let hist = getSearchHistory().filter(q => q.toLowerCase() !== clean.toLowerCase());
  hist.unshift(clean);
  if (hist.length > 20) hist = hist.slice(0, 20);
  localStorage.setItem(SEARCH_HISTORY_KEY, JSON.stringify(hist));
}

function removeSearchHistoryItem(query) {
  const hist = getSearchHistory().filter(q => q !== query);
  localStorage.setItem(SEARCH_HISTORY_KEY, JSON.stringify(hist));
  renderSearchDiscovery();
}

function renderSearchDiscovery() {
  const discoveryPanel = document.getElementById('search-discovery-panel');
  const histSection = document.getElementById('search-history-section');
  const histChips = document.getElementById('search-history-chips');
  const recentSection = document.getElementById('search-recent-tracks-section');
  const recentGrid = document.getElementById('search-recent-tracks-grid');
  const emptyBox = document.getElementById('search-discovery-empty');
  const showDiscBtn = document.getElementById('btn-search-show-discover');
  const titleEl = document.getElementById('search-title');
  const countEl = document.getElementById('search-count');

  [
    document.getElementById('search-container-all'),
    document.getElementById('search-container-songs'),
    document.getElementById('search-container-albums'),
    document.getElementById('search-container-artists'),
    document.getElementById('search-container-playlists')
  ].forEach(c => { if (c) c.style.display = 'none'; });

  if (discoveryPanel) discoveryPanel.style.display = 'block';
  if (showDiscBtn) showDiscBtn.style.display = 'none';
  if (titleEl) titleEl.textContent = 'Search & Discover';
  if (countEl) countEl.textContent = 'Browse your recent searches and recently played music';

  const hist = getSearchHistory();
  if (histSection && histChips) {
    histChips.innerHTML = '';
    if (hist.length > 0) {
      histSection.style.display = 'block';
      hist.forEach(q => {
        const chip = document.createElement('div');
        chip.className = 'search-history-chip';
        chip.innerHTML = `
          <svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor" style="opacity:0.65;"><path d="M13 3c-4.97 0-9 4.03-9 9H1l3.89 3.89.07.14L9 12H6c0-3.87 3.13-7 7-7s7 3.13 7 7-3.13 7-7 7c-1.93 0-3.68-.79-4.94-2.06l-1.42 1.42C8.27 19.99 10.51 21 13 21c4.97 0 9-4.03 9-9s-4.03-9-9-9zm-1 5v5l4.28 2.54.72-1.21-3.5-2.08V8H12z"/></svg>
          <span>${q}</span>
          <m3e-icon-button class="search-history-remove" title="Remove" size="extra-small" aria-label="Remove"><svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg></m3e-icon-button>
        `;
        chip.addEventListener('click', (e) => {
          if (e.target.closest('.search-history-remove')) {
            e.stopPropagation();
            removeSearchHistoryItem(q);
            return;
          }
          searchInput.value = q;
          searchClearBtn.style.display = 'block';
          executeSearch(q, currentSearchFilter);
        });
        histChips.appendChild(chip);
      });
    } else {
      histSection.style.display = 'none';
    }
  }

  let recentTracks = [];
  try {
    recentTracks = JSON.parse(localStorage.getItem('opentune_history') || '[]').slice(0, 10);
  } catch (_) {}

  if (recentSection && recentGrid) {
    recentGrid.innerHTML = '';
    if (recentTracks.length > 0) {
      recentSection.style.display = 'block';
      recentTracks.forEach(track => {
        recentGrid.appendChild(createTrackCard(track, recentTracks));
      });
    } else {
      recentSection.style.display = 'none';
    }
  }

  if (emptyBox) {
    emptyBox.style.display = (hist.length === 0 && recentTracks.length === 0) ? 'flex' : 'none';
  }
}

document.getElementById('btn-clear-search-history')?.addEventListener('click', () => {
  localStorage.removeItem(SEARCH_HISTORY_KEY);
  renderSearchDiscovery();
  showToast('Search history cleared.', 'info');
});

document.getElementById('btn-search-show-discover')?.addEventListener('click', () => {
  currentSearchQuery = '';
  renderSearchDiscovery();
});

function showRecentSearchDropdown() {
  const hist = getSearchHistory().slice(0, 6);
  if (hist.length === 0) {
    suggestionsDropdown.style.display = 'none';
    return;
  }
  suggestionsDropdown.innerHTML = '';
  hist.forEach(q => {
    const item = document.createElement('div');
    item.className = 'suggestion-item';
    item.innerHTML = `
      <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" style="opacity:0.65;"><path d="M13 3c-4.97 0-9 4.03-9 9H1l3.89 3.89.07.14L9 12H6c0-3.87 3.13-7 7-7s7 3.13 7 7-3.13 7-7 7c-1.93 0-3.68-.79-4.94-2.06l-1.42 1.42C8.27 19.99 10.51 21 13 21c4.97 0 9-4.03 9-9s-4.03-9-9-9zm-1 5v5l4.28 2.54.72-1.21-3.5-2.08V8H12z"/></svg>
      <span style="flex:1;">${q}</span>
    `;
    item.addEventListener('click', () => {
      searchInput.value = q;
      searchClearBtn.style.display = 'block';
      suggestionsDropdown.style.display = 'none';
      executeSearch(q);
    });
    suggestionsDropdown.appendChild(item);
  });
  suggestionsDropdown.style.display = 'block';
}

let suggestReqSeq = 0;

function setSuggestSelectionByIdx(idx) {
  const rows = Array.from(suggestionsDropdown?.querySelectorAll('.suggestion-item') || []);
  if (rows.length === 0) return;
  const targetIdx = ((idx % rows.length) + rows.length) % rows.length;
  rows.forEach((r, i) => r.classList.toggle('selected', i === targetIdx));
  rows[targetIdx]?.scrollIntoView({ block: 'nearest' });
}

async function fetchAndShowSearchSuggestions(query) {
  const reqId = ++suggestReqSeq;
  try {
    const raw = await window.api.getSearchSuggestions(query);
    if (reqId !== suggestReqSeq || searchInput.value.trim() !== query) return;
    const queries = Array.isArray(raw) ? raw : (Array.isArray(raw?.queries) ? raw.queries : []);
    const items = Array.isArray(raw?.items) ? raw.items : [];
    if (queries.length > 0 || items.length > 0) {
      suggestionsDropdown.innerHTML = '';
      const lowerQ = query.toLowerCase();
      queries.slice(0, 8).forEach(s => {
        const sObj = typeof s === 'string' ? { text: s, isHistory: false } : (s || {});
        const sStr = String(sObj.text || '');
        if (!sStr) return;
        const item = document.createElement('div');
        item.className = 'suggestion-item';
        const iconSvg = sObj.isHistory
          ? '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" style="opacity:0.65; flex-shrink:0;"><path d="M13 3c-4.97 0-9 4.03-9 9H1l3.89 3.89.07.14L9 12H6c0-3.87 3.13-7 7-7s7 3.13 7 7-3.13 7-7 7c-1.93 0-3.68-.79-4.94-2.06l-1.42 1.42C8.27 19.99 10.51 21 13 21c4.97 0 9-4.03 9-9s-4.03-9-9-9zm-1 5v5l4.28 2.54.72-1.21-3.5-2.08V8H12z"/></svg>'
          : '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" style="opacity:0.65; flex-shrink:0;"><path d="M15.5 14h-.79l-.28-.27C15.41 12.59 16 11.11 16 9.5 16 5.91 13.09 3 9.5 3S3 5.91 3 9.5 5.91 16 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/></svg>';
        item.innerHTML = `${iconSvg}<span class="suggest-label"><span class="suggest-typed"></span><span class="suggest-rest"></span></span>`;
        const matchPrefix = sStr.toLowerCase().startsWith(lowerQ) ? query.length : 0;
        item.querySelector('.suggest-typed').textContent = sStr.slice(0, matchPrefix);
        item.querySelector('.suggest-rest').textContent = sStr.slice(matchPrefix);
        item.addEventListener('click', () => {
          searchInput.value = sStr;
          suggestionsDropdown.style.display = 'none';
          executeSearch(sStr);
        });
        suggestionsDropdown.appendChild(item);
      });
      if (queries.length > 0 && items.length > 0) {
        const div = document.createElement('div');
        div.className = 'suggestion-divider';
        suggestionsDropdown.appendChild(div);
      }
      items.slice(0, 10).forEach(entry => {
        const row = document.createElement('div');
        row.className = 'suggestion-item suggestion-rich-item';
        const isRound = entry.itemType === 'artist' || Boolean(entry.round);
        const thumb = upgradeCover(entry.thumbnail || 'assets/icon.png', 160);
        const kindLabel = entry.itemType === 'artist' ? 'Artist' : entry.itemType === 'album' ? 'Album' : entry.itemType === 'playlist' ? 'Playlist' : entry.itemType === 'video' ? 'Video' : 'Song';
        const sub = entry.subText || [kindLabel, entry.itemType === 'artist' ? entry.subscribers : entry.artist, entry.viewsText].filter(Boolean).join(' • ');
        row.innerHTML = `
          <img class="suggestion-rich-thumb${isRound ? ' round' : ''}" src="${thumb}" alt="" loading="lazy">
          <div class="suggestion-rich-meta">
            <div class="suggestion-rich-title"></div>
            <div class="suggestion-rich-sub"></div>
          </div>
        `;
        const titleEl = row.querySelector('.suggestion-rich-title');
        titleEl.textContent = entry.title || entry.name || '';
        if (entry.explicit) {
          const eBadge = document.createElement('span');
          eBadge.className = 'suggestion-explicit-badge';
          eBadge.textContent = 'E';
          titleEl.appendChild(eBadge);
        }
        row.querySelector('.suggestion-rich-sub').textContent = sub;
        row.addEventListener('click', () => {
          suggestionsDropdown.style.display = 'none';
          if (entry.itemType === 'artist') {
            openArtistByNameOrId(entry.id, entry.name || entry.title);
          } else if (entry.itemType === 'album') {
            openAlbumDetail(entry.id);
          } else if (entry.itemType === 'playlist') {
            openOnlinePlaylist(entry.id);
          } else {
            playTrack(entry, items.filter((x) => x.itemType !== 'artist' && x.itemType !== 'album' && x.itemType !== 'playlist'));
          }
        });
        if (entry.itemType !== 'artist' && entry.itemType !== 'album' && entry.itemType !== 'playlist') {
          row.addEventListener('contextmenu', (e) => {
            e.preventDefault();
            e.stopPropagation();
            showContextMenu(e, entry);
          });
        }
        suggestionsDropdown.appendChild(row);
      });
      suggestionsDropdown.style.display = 'block';
      suggestionsDropdown._setSelection = setSuggestSelectionByIdx;
    } else {
      suggestionsDropdown.style.display = 'none';
    }
  } catch (_) {}
}

searchInput.addEventListener('focus', () => {
  const existing = searchInput.value.trim();
  if (!existing) {
    showRecentSearchDropdown();
    if (!document.getElementById('view-search')?.classList.contains('active')) {
      navigateTo('search');
    }
    if (!currentSearchQuery) renderSearchDiscovery();
  } else {
    fetchAndShowSearchSuggestions(existing);
  }
});

searchInput.addEventListener('input', () => {
  const query = searchInput.value.trim();
  searchClearBtn.style.display = query ? 'block' : 'none';

  clearTimeout(searchDebounce);
  if (!query) {
    suggestReqSeq++;
    showRecentSearchDropdown();
    if (document.getElementById('view-search')?.classList.contains('active')) {
      currentSearchQuery = '';
      renderSearchDiscovery();
    }
    return;
  }

  searchDebounce = setTimeout(() => {
    fetchAndShowSearchSuggestions(query);
  }, 150);
});

searchClearBtn.addEventListener('click', () => {
  searchInput.value = '';
  searchClearBtn.style.display = 'none';
  suggestionsDropdown.style.display = 'none';
  currentSearchQuery = '';
  renderSearchDiscovery();
});

searchInput.addEventListener('keydown', (e) => {
  const isOpen = suggestionsDropdown && suggestionsDropdown.style.display === 'block';
  const rows = isOpen ? Array.from(suggestionsDropdown.querySelectorAll('.suggestion-item')) : [];
  const curIdx = rows.findIndex(r => r.classList.contains('selected'));
  if (e.key === 'ArrowDown' && isOpen && rows.length > 0) {
    e.preventDefault();
    suggestionsDropdown._setSelection?.(curIdx + 1);
  } else if (e.key === 'ArrowUp' && isOpen && rows.length > 0) {
    e.preventDefault();
    suggestionsDropdown._setSelection?.(curIdx <= 0 ? rows.length - 1 : curIdx - 1);
  } else if (e.key === 'Escape' && isOpen) {
    suggestionsDropdown.style.display = 'none';
  } else if (e.key === 'Enter') {
    if (isOpen && curIdx >= 0 && rows[curIdx]) {
      e.preventDefault();
      rows[curIdx].click();
      return;
    }
    suggestionsDropdown.style.display = 'none';
    executeSearch(searchInput.value.trim());
  }
});

document.getElementById('search-submit-btn')?.addEventListener('click', () => {
  suggestionsDropdown.style.display = 'none';
  executeSearch(searchInput.value.trim());
});

document.addEventListener('click', (e) => {
  if (!e.target.closest('.search-container')) {
    suggestionsDropdown.style.display = 'none';
  }
  // Close song context menu if clicked outside
  const ctx = document.getElementById('song-context-menu');
  if (ctx && ctx.style.display === 'block' && !e.target.closest('.song-context-menu') && !e.target.closest('.track-menu-btn') && !e.target.closest('#np-more-btn')) {
    ctx.style.display = 'none';
  }
  const colCtx = document.getElementById('collection-context-menu');
  if (colCtx && colCtx.style.display === 'block' && !e.target.closest('#collection-context-menu')) {
    colCtx.style.display = 'none';
  }
});

let currentSearchQuery = '';
let currentSearchFilter = 'all';

// Search Filter Chips (Songs, Albums, Artists, Playlists, All)
const searchFilterChips = document.querySelectorAll('#search-filter-chips .chip');
searchFilterChips.forEach(chip => {
  chip.addEventListener('click', () => {
    searchFilterChips.forEach(c => c.classList.remove('active'));
    chip.classList.add('active');
    currentSearchFilter = chip.dataset.searchFilter || 'all';
    if (currentSearchQuery) {
      executeSearch(currentSearchQuery, currentSearchFilter);
    }
  });
});

function createTrackCard(track, queueList) {
  const card = document.createElement('div');
  card.className = 'music-card';
  card._ctxTrack = track;
  card.innerHTML = `
    <div class="card-img-wrapper">
      <img class="card-img" src="${upgradeCover(track.thumbnail, 544)}" loading="lazy">
      <div class="card-play-overlay">
        <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
      </div>
    </div>
    <div class="card-title">${track.title || 'Unknown Title'}</div>
    <div class="card-subtitle">${renderArtistLinksHtml(track)}</div>
  `;
  bindArtistLinksInContainer(card, track);
  card.addEventListener('click', (e) => {
    if (e.target.closest('.clickable-artist-link')) return;
    playTrack(track, queueList);
  });
  card.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showContextMenu(e, track);
  });
  return card;
}

function createAlbumCard(album) {
  const card = document.createElement('div');
  card.className = 'music-card';
  card._ctxCollection = { type: 'album', item: album };
  card.innerHTML = `
    <div class="card-img-wrapper">
      <span class="card-type-badge">${album.releaseType || 'Album'}</span>
      <img class="card-img" src="${upgradeCover(album.thumbnail, 544)}" loading="lazy">
      <div class="card-play-overlay">
        <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
      </div>
    </div>
    <div class="card-title">${album.title}</div>
    <div class="card-subtitle">${album.artist ? `<span class="clickable-artist-link" ${album.artistId ? `data-artist-id="${album.artistId}"` : ''} data-artist-name="${String(album.artist).replace(/"/g, '&quot;')}">${album.artist}</span>` : ''} ${album.year ? '• ' + album.year : ''}</div>
  `;
  bindArtistLinksInContainer(card, album);
  card.addEventListener('click', (e) => {
    if (e.target.closest('.clickable-artist-link')) return;
    openAlbumDetail(album.id);
  });
  card.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showCollectionContextMenu(e, 'album', album);
  });
  return card;
}

function createArtistCard(artist) {
  const card = document.createElement('div');
  card.className = 'music-card';
  card._ctxCollection = { type: 'artist', item: artist };
  card.innerHTML = `
    <div class="card-img-wrapper" style="border-radius: 50% !important; overflow: hidden;">
      <img class="card-img artist-card-img" src="${upgradeCover(artist.thumbnail, 544)}" loading="lazy">
      <div class="card-play-overlay" style="border-radius: 50% !important;">
        <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
      </div>
    </div>
    <div class="card-title" style="text-align: center;">${artist.name}</div>
    <div class="card-subtitle" style="text-align: center;">${artist.subscribers || 'Artist'}</div>
  `;
  card.addEventListener('click', () => openArtistDetail(artist.id));
  card.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showCollectionContextMenu(e, 'artist', artist);
  });
  return card;
}

function createPlaylistCard(playlist) {
  const card = document.createElement('div');
  card.className = 'music-card';
  card._ctxCollection = { type: 'playlist', item: playlist };
  card.innerHTML = `
    <div class="card-img-wrapper">
      <span class="card-type-badge">Playlist</span>
      <img class="card-img" src="${upgradeCover(playlist.thumbnail, 544)}" loading="lazy">
      <div class="card-play-overlay">
        <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
      </div>
    </div>
    <div class="card-title">${playlist.title}</div>
    <div class="card-subtitle">${playlist.author || ''} ${playlist.itemCount ? '• ' + playlist.itemCount : ''}</div>
  `;
  card.addEventListener('click', () => openOnlinePlaylist(playlist.id));
  card.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showCollectionContextMenu(e, 'playlist', playlist);
  });
  return card;
}

function fisherYatesShuffle(arr) {
  const copy = [...(arr || [])];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

function escapeHtmlSafe(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}
const escapeHtml = escapeHtmlSafe;

function parseDurationToSecondsSafe(durStr) {
  if (!durStr || typeof durStr !== 'string') return 0;
  const parts = durStr.trim().split(':').map(n => parseInt(n, 10));
  if (parts.some(Number.isNaN)) return 0;
  if (parts.length === 2) return parts[0] * 60 + parts[1];
  if (parts.length === 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  return 0;
}

function formatTotalDurationText(tracks) {
  const totalSec = (tracks || []).reduce((acc, t) => acc + parseDurationToSecondsSafe(t.duration), 0);
  if (totalSec <= 0) return '';
  const hrs = Math.floor(totalSec / 3600);
  const mins = Math.floor((totalSec % 3600) / 60);
  if (hrs > 0) return `${hrs} hr ${mins} min`;
  return `${Math.max(1, mins)} min`;
}

// Execute Search across Songs, Albums, Artists, Playlists, All
async function executeSearch(query, filter = 'all') {
  const cleanQuery = (query || '').trim();
  if (!cleanQuery) {
    renderSearchDiscovery();
    return;
  }

  currentSearchQuery = cleanQuery;
  currentSearchFilter = filter || 'all';
  if (searchFilterChips) {
    searchFilterChips.forEach(c => {
      c.classList.toggle('active', (c.dataset.searchFilter || 'all') === currentSearchFilter);
    });
  }
  addSearchHistory(cleanQuery);

  const reqToken = ++state.searchRequestToken;
  navigateTo('search');

  const discoveryPanel = document.getElementById('search-discovery-panel');
  const showDiscBtn = document.getElementById('btn-search-show-discover');
  const titleEl = document.getElementById('search-title');
  const countEl = document.getElementById('search-count');

  const cAll = document.getElementById('search-container-all');
  const cSongs = document.getElementById('search-container-songs');
  const cAlbums = document.getElementById('search-container-albums');
  const cArtists = document.getElementById('search-container-artists');
  const cPlaylists = document.getElementById('search-container-playlists');

  if (discoveryPanel) discoveryPanel.style.display = 'none';
  if (showDiscBtn) showDiscBtn.style.display = 'inline-flex';
  if (titleEl) titleEl.textContent = `Search Results for "${cleanQuery}"`;
  if (countEl) countEl.textContent = 'Searching YouTube Music...';

  [cAll, cSongs, cAlbums, cArtists, cPlaylists].forEach(c => { if (c) c.style.display = 'none'; });

  const allSongsList = document.getElementById('search-all-songs-list');
  const allAlbumsSec = document.getElementById('search-all-albums-section');
  const allAlbumsGrid = document.getElementById('search-all-albums-grid');
  const allArtistsSec = document.getElementById('search-all-artists-section');
  const allArtistsGrid = document.getElementById('search-all-artists-grid');
  const allPlaylistsSec = document.getElementById('search-all-playlists-section');
  const allPlaylistsGrid = document.getElementById('search-all-playlists-grid');
  const songsList = document.getElementById('search-results-list');

  // Show loading indicator in active container
  if (currentSearchFilter === 'all') {
    if (cAll) cAll.style.display = 'block';
    if (allSongsList) allSongsList.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 36px;"><div class="spinner"></div></td></tr>';
    if (allAlbumsSec) allAlbumsSec.style.display = 'none';
    if (allArtistsSec) allArtistsSec.style.display = 'none';
    if (allPlaylistsSec) allPlaylistsSec.style.display = 'none';
  } else if (currentSearchFilter === 'song') {
    if (cSongs) cSongs.style.display = 'block';
    if (songsList) songsList.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';
  } else if (currentSearchFilter === 'album') {
    if (cAlbums) {
      cAlbums.style.display = 'grid';
      cAlbums.innerHTML = '<div class="spinner"></div>';
    }
  } else if (currentSearchFilter === 'artist') {
    if (cArtists) {
      cArtists.style.display = 'grid';
      cArtists.innerHTML = '<div class="spinner"></div>';
    }
  } else if (currentSearchFilter === 'playlist') {
    if (cPlaylists) {
      cPlaylists.style.display = 'grid';
      cPlaylists.innerHTML = '<div class="spinner"></div>';
    }
  }

  try {
    const res = await window.api.search(cleanQuery, currentSearchFilter);
    if (reqToken !== state.searchRequestToken) return;

    if (res && res.success === false) {
      throw new Error(res.error || 'Search failed');
    }

    if (currentSearchFilter === 'all') {
      const data = (res && res.items && !Array.isArray(res.items)) ? res.items : (res || {});
      const songs = Array.isArray(data.songs) ? data.songs : [];
      const albums = Array.isArray(data.albums) ? data.albums : [];
      const artists = Array.isArray(data.artists) ? data.artists : [];
      const playlists = Array.isArray(data.playlists) ? data.playlists : [];

      const totalCount = songs.length + albums.length + artists.length + playlists.length;
      if (countEl) countEl.textContent = `${totalCount} result${totalCount === 1 ? '' : 's'} across songs, albums, artists & playlists`;

      const songsSec = document.getElementById('search-all-songs-section');
      if (allSongsList) {
        allSongsList.innerHTML = '';
        if (songs.length > 0) {
          if (songsSec) songsSec.style.display = 'block';
          const frag = document.createDocumentFragment();
          songs.slice(0, 10).forEach((t, i) => frag.appendChild(createTrackRow(t, i + 1, songs)));
          allSongsList.appendChild(frag);
        } else if (totalCount > 0) {
          if (songsSec) songsSec.style.display = 'none';
        } else {
          if (songsSec) songsSec.style.display = 'block';
          allSongsList.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 42px; color: var(--text-muted);">No results found for "${escapeHtmlSafe(cleanQuery)}". Try a different spelling or keyword.</td></tr>`;
        }
      }

      if (allAlbumsSec && allAlbumsGrid) {
        allAlbumsGrid.innerHTML = '';
        if (albums.length > 0) {
          allAlbumsSec.style.display = 'block';
          albums.slice(0, 10).forEach(al => allAlbumsGrid.appendChild(createAlbumCard(al)));
        } else {
          allAlbumsSec.style.display = 'none';
        }
      }

      if (allArtistsSec && allArtistsGrid) {
        allArtistsGrid.innerHTML = '';
        if (artists.length > 0) {
          allArtistsSec.style.display = 'block';
          artists.slice(0, 10).forEach(ar => allArtistsGrid.appendChild(createArtistCard(ar)));
        } else {
          allArtistsSec.style.display = 'none';
        }
      }

      if (allPlaylistsSec && allPlaylistsGrid) {
        allPlaylistsGrid.innerHTML = '';
        if (playlists.length > 0) {
          allPlaylistsSec.style.display = 'block';
          playlists.slice(0, 10).forEach(pl => allPlaylistsGrid.appendChild(createPlaylistCard(pl)));
        } else {
          allPlaylistsSec.style.display = 'none';
        }
      }
      return;
    }

    const items = Array.isArray(res) ? res : (Array.isArray(res?.items) ? res.items : []);
    if (countEl) countEl.textContent = `${items.length} ${currentSearchFilter}${items.length === 1 ? '' : 's'} found`;

    if (currentSearchFilter === 'song' && songsList) {
      songsList.innerHTML = '';
      if (items.length === 0) {
        songsList.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No songs found for "${escapeHtmlSafe(cleanQuery)}".</td></tr>`;
      } else {
        const frag = document.createDocumentFragment();
        items.forEach((t, i) => frag.appendChild(createTrackRow(t, i + 1, items)));
        songsList.appendChild(frag);
      }
    } else if (currentSearchFilter === 'album' && cAlbums) {
      cAlbums.innerHTML = '';
      if (items.length === 0) {
        cAlbums.innerHTML = `<div class="empty-state-box" style="grid-column: 1 / -1;"><h4>No albums found</h4><p>No albums matched "${escapeHtmlSafe(cleanQuery)}".</p></div>`;
      } else {
        items.forEach(al => cAlbums.appendChild(createAlbumCard(al)));
      }
    } else if (currentSearchFilter === 'artist' && cArtists) {
      cArtists.innerHTML = '';
      if (items.length === 0) {
        cArtists.innerHTML = `<div class="empty-state-box" style="grid-column: 1 / -1;"><h4>No artists found</h4><p>No artists matched "${escapeHtmlSafe(cleanQuery)}".</p></div>`;
      } else {
        items.forEach(ar => cArtists.appendChild(createArtistCard(ar)));
      }
    } else if (currentSearchFilter === 'playlist' && cPlaylists) {
      cPlaylists.innerHTML = '';
      if (items.length === 0) {
        cPlaylists.innerHTML = `<div class="empty-state-box" style="grid-column: 1 / -1;"><h4>No playlists found</h4><p>No playlists matched "${escapeHtmlSafe(cleanQuery)}".</p></div>`;
      } else {
        items.forEach(pl => cPlaylists.appendChild(createPlaylistCard(pl)));
      }
    }
  } catch (err) {
    if (reqToken !== state.searchRequestToken) return;
    if (countEl) countEl.textContent = `Search error: ${err.message}`;
    const errHtml = `
      <div class="empty-state-box" style="grid-column: 1 / -1;">
        <h4>Could not complete search</h4>
        <p>${escapeHtmlSafe(err.message || 'Check your internet connection and try again.')}</p>
        <button class="btn-primary-action retry-search-btn" type="button" style="margin-top: 14px;">Retry Search</button>
      </div>
    `;
    if (currentSearchFilter === 'all' && allSongsList) {
      if (document.getElementById('search-all-songs-section')) {
        document.getElementById('search-all-songs-section').style.display = 'block';
      }
      allSongsList.innerHTML = `<tr><td colspan="5">${errHtml}</td></tr>`;
      allSongsList.querySelector('.retry-search-btn')?.addEventListener('click', () => executeSearch(cleanQuery, currentSearchFilter));
    } else if (currentSearchFilter === 'song' && songsList) {
      songsList.innerHTML = `<tr><td colspan="5">${errHtml}</td></tr>`;
      songsList.querySelector('.retry-search-btn')?.addEventListener('click', () => executeSearch(cleanQuery, currentSearchFilter));
    } else {
      const targetGrid = currentSearchFilter === 'album' ? cAlbums : (currentSearchFilter === 'artist' ? cArtists : cPlaylists);
      if (targetGrid) {
        targetGrid.innerHTML = errHtml;
        targetGrid.querySelector('.retry-search-btn')?.addEventListener('click', () => executeSearch(cleanQuery, currentSearchFilter));
      }
    }
  }
}

// Open Album Detail View
async function openAlbumDetail(albumId) {
  if (!albumId) return;
  navigateTo('album-detail');

  const badgeEl = document.getElementById('album-detail-badge');
  const pillsEl = document.getElementById('album-detail-meta-pills');
  const titleEl = document.getElementById('album-detail-title');
  const artistEl = document.getElementById('album-detail-artist');
  const infoEl = document.getElementById('album-detail-info');
  const descEl = document.getElementById('album-detail-desc');
  const thumbEl = document.getElementById('album-detail-thumb');
  const listEl = document.getElementById('album-detail-tracks-list');
  const similarSec = document.getElementById('album-detail-similar-section');
  const similarGrid = document.getElementById('album-detail-similar-grid');

  if (badgeEl) badgeEl.textContent = 'ALBUM';
  if (pillsEl) pillsEl.innerHTML = '';
  if (titleEl) titleEl.textContent = 'Loading Album...';
  if (artistEl) {
    artistEl.textContent = '';
    artistEl.onclick = null;
  }
  if (infoEl) infoEl.textContent = '';
  if (descEl) {
    descEl.textContent = '';
    descEl.style.display = 'none';
  }
  if (thumbEl) thumbEl.src = 'assets/icon.png';
  if (similarSec) similarSec.style.display = 'none';
  if (listEl) listEl.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';

  try {
    const album = await window.api.getAlbum(albumId);
    if (!album) throw new Error('Album details not available.');

    const tracks = Array.isArray(album.tracks) ? album.tracks : [];
    const totalDuration = formatTotalDurationText(tracks);

    if (badgeEl) badgeEl.textContent = (album.releaseType || 'Album').toUpperCase();
    if (titleEl) titleEl.textContent = album.title || 'Unknown Album';
    if (thumbEl) thumbEl.src = upgradeCover(album.thumbnail, 800);

    if (artistEl) {
      artistEl.textContent = album.artist || 'Various Artists';
      if (album.artistId) {
        artistEl.classList.add('clickable-entity-link');
        artistEl.title = `Open artist: ${album.artist}`;
        artistEl.onclick = () => openArtistDetail(album.artistId);
      } else if (album.artist) {
        artistEl.classList.add('clickable-entity-link');
        artistEl.title = `Open artist: ${album.artist}`;
        artistEl.onclick = () => openArtistByNameOrId('', album.artist);
      }
    }

    if (pillsEl) {
      const pills = [];
      if (album.year) pills.push(`<span class="meta-pill">${escapeHtmlSafe(album.year)}</span>`);
      pills.push(`<span class="meta-pill">${tracks.length} track${tracks.length === 1 ? '' : 's'}</span>`);
      if (totalDuration) pills.push(`<span class="meta-pill">${escapeHtmlSafe(totalDuration)}</span>`);
      pillsEl.innerHTML = pills.join('');
    }

    if (infoEl) {
      const parts = [album.releaseType || 'Album'];
      if (album.year) parts.push(album.year);
      parts.push(`${tracks.length} songs`);
      if (totalDuration) parts.push(totalDuration);
      infoEl.textContent = parts.join(' • ');
    }

    if (descEl && album.description) {
      descEl.textContent = album.description;
      descEl.style.display = 'block';
    }

    if (listEl) {
      listEl.innerHTML = '';
      if (tracks.length === 0) {
        listEl.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No tracks found in this album.</td></tr>';
      } else {
        const frag = document.createDocumentFragment();
        tracks.forEach((t, i) => {
          const enriched = {
            ...t,
            album: t.album || album.title,
            albumId: t.albumId || album.id || albumId,
            artistId: t.artistId || album.artistId,
            year: t.year || album.year,
            thumbnail: t.thumbnail || album.thumbnail
          };
          frag.appendChild(createTrackRow(enriched, t.trackNumber || (i + 1), tracks));
        });
        listEl.appendChild(frag);
      }
    }

    const playBtn = document.getElementById('album-detail-play-btn');
    if (playBtn) {
      playBtn.onclick = () => {
        if (tracks.length > 0) playTrack(tracks[0], tracks, 0);
      };
    }

    const shuffleBtn = document.getElementById('album-detail-shuffle-btn');
    if (shuffleBtn) {
      shuffleBtn.onclick = () => {
        if (tracks.length === 0) return;
        const shuffled = fisherYatesShuffle(tracks);
        state.isShuffle = true;
        updateShuffleRepeatUI();
        playTrack(shuffled[0], shuffled, 0);
      };
    }

    const dlBtn = document.getElementById('album-detail-download-btn');
    const dlStatus = document.getElementById('album-detail-download-status');
    if (dlBtn) {
      dlBtn.onclick = () => {
        if (tracks.length > 0) {
          startBatchDownload(album.title || 'Album', tracks, dlBtn, dlStatus);
        }
      };
    }

    const qBtn = document.getElementById('album-detail-queue-btn');
    if (qBtn) {
      qBtn.onclick = () => appendTracksToQueue(tracks, 'album tracks');
    }

    const radioBtn = document.getElementById('album-detail-radio-btn');
    if (radioBtn) {
      radioBtn.onclick = () => {
        if (tracks.length > 0) startRadioFromTrack(tracks[0]);
      };
    }

    if (similarSec && similarGrid) {
      const similar = Array.isArray(album.similarAlbums) ? album.similarAlbums : [];
      similarGrid.innerHTML = '';
      if (similar.length > 0) {
        similarSec.style.display = 'block';
        similar.forEach(sim => similarGrid.appendChild(createAlbumCard(sim)));
      } else {
        similarSec.style.display = 'none';
      }
    }
  } catch (err) {
    if (titleEl) titleEl.textContent = 'Could not load album';
    if (listEl) {
      listEl.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 40px; color: #ff5252;">Failed loading album: ${escapeHtmlSafe(err.message)}</td></tr>`;
    }
  }
}

// Open Artist Detail View
async function openArtistDetail(artistId) {
  if (!artistId) return;
  navigateTo('artist-detail');

  const nameEl = document.getElementById('artist-detail-name');
  const subsEl = document.getElementById('artist-detail-subs');
  const avatarEl = document.getElementById('artist-detail-avatar');
  const bioWrap = document.getElementById('artist-detail-bio-wrap');
  const bioEl = document.getElementById('artist-detail-bio');
  const bioToggle = document.getElementById('artist-detail-bio-toggle');
  const songsList = document.getElementById('artist-detail-songs-list');
  const albumsSec = document.getElementById('artist-detail-albums-section');
  const albumsGrid = document.getElementById('artist-detail-albums-grid');
  const singlesSec = document.getElementById('artist-detail-singles-section');
  const singlesGrid = document.getElementById('artist-detail-singles-grid');
  const relatedSec = document.getElementById('artist-detail-related-section');
  const relatedGrid = document.getElementById('artist-detail-related-grid');
  const featuredSec = document.getElementById('artist-detail-featured-section');
  const featuredGrid = document.getElementById('artist-detail-featured-grid');

  if (nameEl) nameEl.textContent = 'Loading Artist...';
  if (subsEl) subsEl.textContent = 'Artist on YouTube Music';
  if (avatarEl) avatarEl.src = 'assets/icon.png';
  if (bioWrap) bioWrap.style.display = 'none';
  if (bioToggle) bioToggle.style.display = 'none';
  if (albumsSec) albumsSec.style.display = 'none';
  if (singlesSec) singlesSec.style.display = 'none';
  if (relatedSec) relatedSec.style.display = 'none';
  if (featuredSec) featuredSec.style.display = 'none';
  if (songsList) songsList.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';

  try {
    const artist = await window.api.getArtist(artistId);
    if (!artist) throw new Error('Artist details not available.');

    if (nameEl) nameEl.textContent = artist.name || 'Unknown Artist';
    if (subsEl) subsEl.textContent = artist.subscribers || 'Artist on YouTube Music';
    if (avatarEl) avatarEl.src = upgradeCover(artist.thumbnail, 800);

    if (bioWrap && bioEl) {
      if (artist.description && artist.description.trim()) {
        bioWrap.style.display = 'block';
        bioEl.textContent = artist.description.trim();
        bioEl.classList.remove('expanded');
        if (bioToggle) {
          const isLong = artist.description.trim().length > 180;
          bioToggle.style.display = isLong ? 'inline-block' : 'none';
          bioToggle.textContent = 'Read more';
          bioToggle.onclick = () => {
            const expanded = bioEl.classList.toggle('expanded');
            bioToggle.textContent = expanded ? 'Show less' : 'Read more';
          };
        }
      } else {
        bioWrap.style.display = 'none';
      }
    }

    const allSongs = Array.isArray(artist.topSongs) ? artist.topSongs : [];
    const countBadge = document.getElementById('artist-detail-songs-count-badge');
    if (countBadge) {
      countBadge.textContent = `${allSongs.length} songs`;
      countBadge.style.display = allSongs.length > 0 ? 'inline-block' : 'none';
    }

    const btnAllSongs = document.getElementById('btn-artist-songs-all');
    const btnTopSongs = document.getElementById('btn-artist-songs-top');
    const artistSortSelect = document.getElementById('artist-songs-sort-select');
    if (artistSortSelect) artistSortSelect.value = 'default';
    let currentShowAll = true;
    let currentSortedArtistSongs = allSongs;

    const renderArtistSongsList = (showAll = currentShowAll, skipEnrich = false) => {
      if (!songsList) return;
      currentShowAll = showAll;
      const sortMode = artistSortSelect?.value || 'default';
      const sortedAll = sortTracksByMode(allSongs, sortMode);
      currentSortedArtistSongs = sortedAll;
      songsList.innerHTML = '';
      const listToRender = showAll ? sortedAll : sortedAll.slice(0, 10);
      if (btnAllSongs) btnAllSongs.classList.toggle('active', showAll);
      if (btnTopSongs) btnTopSongs.classList.toggle('active', !showAll);

      if (listToRender.length === 0) {
        songsList.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 32px; color: var(--text-muted);">No songs listed for this artist.</td></tr>';
      } else {
        const frag = document.createDocumentFragment();
        listToRender.forEach((t, i) => {
          const enriched = { ...t, artistId: t.artistId || artist.id || artistId };
          frag.appendChild(createTrackRow(enriched, i + 1, sortedAll));
        });
        songsList.appendChild(frag);
      }

      if (!skipEnrich && sortMode !== 'default' && allSongs.length > 0) {
        enrichTracksForSort(allSongs, sortMode, () => {
          if ((artistSortSelect?.value || 'default') === sortMode) {
            renderArtistSongsList(currentShowAll, true);
          }
        });
      }
    };

    if (btnAllSongs) {
      btnAllSongs.onclick = () => renderArtistSongsList(true);
    }
    if (btnTopSongs) {
      btnTopSongs.onclick = () => renderArtistSongsList(false);
    }
    if (artistSortSelect) {
      if (artistSortSelect._sortChangeHandler) {
        artistSortSelect.removeEventListener('change', artistSortSelect._sortChangeHandler);
      }
      artistSortSelect._sortChangeHandler = () => renderArtistSongsList(currentShowAll);
      artistSortSelect.addEventListener('change', artistSortSelect._sortChangeHandler);
    }

    renderArtistSongsList(true);

    const playBtn = document.getElementById('artist-detail-play-btn');
    if (playBtn) {
      playBtn.onclick = () => {
        if (currentSortedArtistSongs.length > 0) playTrack(currentSortedArtistSongs[0], currentSortedArtistSongs, 0);
      };
    }

    const shuffleBtn = document.getElementById('artist-detail-shuffle-btn');
    if (shuffleBtn) {
      shuffleBtn.onclick = () => {
        if (allSongs.length === 0) return;
        const shuffled = fisherYatesShuffle(allSongs);
        state.isShuffle = true;
        updateShuffleRepeatUI();
        playTrack(shuffled[0], shuffled, 0);
      };
    }

    const dlBtn = document.getElementById('artist-detail-download-btn');
    const dlStatus = document.getElementById('artist-detail-download-status');
    if (dlBtn) {
      dlBtn.onclick = () => {
        if (allSongs.length > 0) {
          startBatchDownload(`${artist.name || 'Artist'} - All Songs`, allSongs, dlBtn, dlStatus);
        }
      };
    }

    if (albumsSec && albumsGrid) {
      albumsGrid.innerHTML = '';
      const albums = Array.isArray(artist.albums) ? artist.albums : [];
      if (albums.length > 0) {
        albumsSec.style.display = 'block';
        albums.forEach(al => albumsGrid.appendChild(createAlbumCard({ ...al, artist: al.artist || artist.name, artistId: al.artistId || artistId })));
      }
    }

    if (singlesSec && singlesGrid) {
      singlesGrid.innerHTML = '';
      const singles = Array.isArray(artist.singles) ? artist.singles : [];
      if (singles.length > 0) {
        singlesSec.style.display = 'block';
        singles.forEach(s => singlesGrid.appendChild(createAlbumCard({ ...s, releaseType: s.releaseType || 'Single', artist: s.artist || artist.name, artistId: s.artistId || artistId })));
      }
    }

    if (relatedSec && relatedGrid) {
      relatedGrid.innerHTML = '';
      const related = Array.isArray(artist.relatedArtists) ? artist.relatedArtists : [];
      if (related.length > 0) {
        relatedSec.style.display = 'block';
        related.forEach(ra => relatedGrid.appendChild(createArtistCard(ra)));
      }
    }

    if (featuredSec && featuredGrid) {
      featuredGrid.innerHTML = '';
      const featured = Array.isArray(artist.featuredOn) ? artist.featuredOn : [];
      if (featured.length > 0) {
        featuredSec.style.display = 'block';
        featured.forEach(pl => featuredGrid.appendChild(createPlaylistCard(pl)));
      }
    }
  } catch (err) {
    if (nameEl) nameEl.textContent = 'Could not load artist';
    if (songsList) {
      songsList.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 40px; color: #ff5252;">Failed loading artist: ${escapeHtmlSafe(err.message)}</td></tr>`;
    }
  }
}

// Open Online YouTube Music Playlist
async function openOnlinePlaylist(playlistId, forceRefresh = false) {
  navigateTo('playlist-detail');
  const titleEl = document.getElementById('detail-playlist-title');
  const countEl = document.getElementById('detail-playlist-count');
  const thumbEl = document.getElementById('detail-playlist-thumb');
  const deleteBtn = document.getElementById('detail-playlist-delete-btn');
  const playBtn = document.getElementById('detail-playlist-play-btn');
  const importBtn = document.getElementById('detail-playlist-import-btn');
  const pushYtBtn = document.getElementById('detail-playlist-push-yt-btn');
  const syncBtn = document.getElementById('detail-playlist-sync-btn');
  const syncBadge = document.getElementById('detail-playlist-sync-badge');
  const list = document.getElementById('detail-playlist-tracks-list');

  if (deleteBtn) deleteBtn.style.display = 'none';
  if (pushYtBtn) pushYtBtn.style.display = 'none';
  if (syncBtn) syncBtn.style.display = 'none';
  if (syncBadge) {
    syncBadge.style.display = 'none';
    syncBadge.className = 'sync-status-pill';
  }
  if (importBtn) {
    importBtn.style.display = 'none';
  }

  titleEl.textContent = 'Loading Playlist...';
  countEl.textContent = '';
  list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';

  try {
    const pl = await window.api.getPlaylist(playlistId, { forceRefresh });
    state.currentPlaylistTracks = pl.tracks;
    state.currentPlaylistTitle = pl.title;

    titleEl.textContent = pl.title;
    countEl.textContent = `${pl.tracks.length} tracks • By ${pl.author}`;
    thumbEl.src = upgradeCover(pl.thumbnail, 800);

    const cleanYtId = String(playlistId || '').replace(/^VL/, '');
    state.activePlaylistId = cleanYtId;
    state.isCurrentPlaylistLocal = false;
    if (importBtn) {
      importBtn.style.display = 'none';
    }

    list.innerHTML = '';
    if (pl.tracks.length === 0) {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No tracks in this playlist.</td></tr>';
      return;
    }

    if (countEl) countEl.textContent = `${pl.tracks.length} tracks`;
    renderPlaylistTrackList(pl.tracks, false);
    loadPlaylistSuggestions(pl.tracks);

    const refreshPlBtn = document.getElementById('detail-playlist-refresh-btn');
    if (refreshPlBtn) {
      refreshPlBtn.onclick = async () => {
        if (!state.activePlaylistId) return;
        refreshPlBtn.disabled = true;
        try {
          await openOnlinePlaylist(state.activePlaylistId, true);
          showToast('Playlist refreshed', 'info');
        } catch (err) {
          showToast(err?.message || 'Failed to refresh playlist', 'error');
        } finally {
          refreshPlBtn.disabled = false;
        }
      };
    }

    if (playBtn) {
      playBtn.onclick = () => {
        if (pl.tracks.length > 0) playTrack(pl.tracks[0], pl.tracks);
      };
    }

    const shuffleBtn = document.getElementById('detail-playlist-shuffle-btn');
    if (shuffleBtn) {
      shuffleBtn.onclick = () => {
        if (pl.tracks.length > 0) {
          const shuffled = fisherYatesShuffle(pl.tracks);
          state.isShuffle = true;
          updateShuffleRepeatUI();
          playTrack(shuffled[0], shuffled, 0);
        }
      };
    }

    const dlBtn = document.getElementById('detail-playlist-download-btn');
    const dlStatus = document.getElementById('detail-playlist-download-status');
    if (dlBtn) {
      dlBtn.onclick = () => {
        if (pl.tracks.length > 0) {
          startBatchDownload(pl.title, pl.tracks, dlBtn, dlStatus);
        }
      };
    }

    const qBtn = document.getElementById('detail-playlist-queue-btn');
    if (qBtn) {
      qBtn.onclick = () => appendTracksToQueue(pl.tracks, 'playlist tracks');
    }

    const radioBtn = document.getElementById('detail-playlist-radio-btn');
    if (radioBtn) {
      radioBtn.onclick = () => {
        if (pl.tracks.length > 0) startRadioFromTrack(pl.tracks[0]);
      };
    }
  } catch (err) {
    list.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 40px; color: #ff5252;">Failed loading playlist: ${err.message}</td></tr>`;
  }
}

document.getElementById('btn-back-from-album')?.addEventListener('click', () => {
  if (state.historyIndex > 0) {
    state.historyIndex--;
    navigateTo(state.history[state.historyIndex], false);
  } else {
    navigateTo('home');
  }
});

document.getElementById('btn-back-from-artist')?.addEventListener('click', () => {
  if (state.historyIndex > 0) {
    state.historyIndex--;
    navigateTo(state.history[state.historyIndex], false);
  } else {
    navigateTo('home');
  }
});

const RENDERER_BOOT_TS = Date.now();
const statsPrefetchQueue = [];
let isProcessingStatsQueue = false;
let statsPrefetchWarmupTimer = null;

function enqueueTrackStatsPrefetch(track) {
  if (!track || !track.id || !navigator.onLine) return;
  if (statsPrefetchQueue.length >= 100) return;
  try {
    const raw = localStorage.getItem('opentune_track_stats_' + track.id);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && (parsed.views || parsed.likes)) return;
    }
  } catch (_) {}
  if (statsPrefetchQueue.some(t => t.id === track.id)) return;
  statsPrefetchQueue.push(track);
  if (!isProcessingStatsQueue) {
    const bootRemaining = Math.max(0, 2600 - (Date.now() - RENDERER_BOOT_TS));
    if (bootRemaining > 0) {
      if (!statsPrefetchWarmupTimer) {
        statsPrefetchWarmupTimer = setTimeout(() => {
          statsPrefetchWarmupTimer = null;
          processStatsPrefetchQueue();
        }, bootRemaining);
      }
    } else {
      processStatsPrefetchQueue();
    }
  }
}

async function processStatsPrefetchQueue() {
  if (statsPrefetchQueue.length === 0 || !navigator.onLine) {
    isProcessingStatsQueue = false;
    return;
  }
  isProcessingStatsQueue = true;
  const batch = statsPrefetchQueue.splice(0, 3);
  await Promise.allSettled(batch.map(async (t) => {
    try {
      let stats = null;
      if (typeof window.api?.getFastTrackStats === 'function') {
        stats = await window.api.getFastTrackStats(t.id);
      }
      if (stats && !stats.error && (stats.views || stats.likes)) {
        try { localStorage.setItem('opentune_track_stats_' + t.id, JSON.stringify(stats)); } catch (_) {}
        updateTrackRowStats(t.id, stats);
      }
    } catch (_) {}
  }));
  setTimeout(processStatsPrefetchQueue, 350);
}

function updateTrackRowStats(trackId, stats) {
  if (!trackId || !stats) return;
  const rawViews = stats.views;
  const rawLikes = stats.likes;
  let viewsText = '';
  if (rawViews) {
    const s = typeof rawViews === 'number' ? formatCompactNumber(rawViews) : String(rawViews).trim();
    viewsText = /(?:plays?|views?)$/i.test(s) ? s : (formatCompactNumber(s) || s) + ' views';
  }
  let likesText = '';
  if (rawLikes) {
    const s = typeof rawLikes === 'number' ? formatCompactNumber(rawLikes) : String(rawLikes).trim();
    likesText = /likes?$/i.test(s) ? s : (formatCompactNumber(s) || s) + ' likes';
  }

  document.querySelectorAll(`.track-album-plays[data-plays-id="${trackId}"]`).forEach(el => {
    if (viewsText) {
      const prevAlbum = el.closest('.track-col-album')?.querySelector('.clickable-album-link');
      if (prevAlbum) {
        el.innerHTML = ` • <svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor" style="vertical-align: -1px; margin-right: 3px; opacity: 0.8;"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>${escapeHtmlSafe(viewsText)}`;
      } else {
        el.innerHTML = `<svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor" style="vertical-align: -1px; margin-right: 4px; opacity: 0.8;"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>${escapeHtmlSafe(viewsText)}`;
      }
      el.title = `Total Plays / Views: ${viewsText}`;
    }
  });

  document.querySelectorAll(`.track-stat-pill[data-track-id="${trackId}"][data-stat-type="views"]`).forEach(el => {
    if (viewsText) {
      el.style.display = 'inline-flex';
      const span = el.querySelector('span');
      if (span) span.textContent = viewsText;
      el.title = `Total Plays / Views: ${viewsText}`;
    }
  });
  document.querySelectorAll(`.track-stat-pill[data-track-id="${trackId}"][data-stat-type="likes"]`).forEach(el => {
    if (likesText) {
      el.style.display = 'inline-flex';
      const span = el.querySelector('span');
      if (span) span.textContent = likesText;
      el.title = `Total Likes: ${likesText}`;
    }
  });
}

// Track Row Component with Clickable Artist & Album Links, Like, Views & Likes Badges, and Viewport-Safe Context Menu
const multiSelectTracks = new Map();

function ensureMultiSelectBar() {
  let bar = document.getElementById('multi-select-bar');
  if (bar) return bar;
  bar = document.createElement('div');
  bar.id = 'multi-select-bar';
  bar.className = 'multi-select-bar';
  bar.innerHTML = `
    <span class="multi-select-count" id="multi-select-count">0 selected</span>
    <button type="button" class="multi-select-btn" id="multi-select-all-btn">Select Visible</button>
    <button type="button" class="multi-select-btn primary" id="multi-select-playlist-btn">Add to Playlist</button>
    <button type="button" class="multi-select-btn" id="multi-select-remove-pl-btn" style="display:none;">Remove from Playlist</button>
    <button type="button" class="multi-select-btn" id="multi-select-download-btn">Download</button>
    <button type="button" class="multi-select-btn" id="multi-select-clear-btn">Cancel</button>
  `;
  document.body.appendChild(bar);
  bar.querySelector('#multi-select-all-btn')?.addEventListener('click', selectAllVisibleTracks);
  bar.querySelector('#multi-select-playlist-btn')?.addEventListener('click', () => {
    const selected = Array.from(multiSelectTracks.values());
    if (selected.length > 0) openAddToPlaylistModal(selected);
  });
  bar.querySelector('#multi-select-remove-pl-btn')?.addEventListener('click', () => {
    const selected = Array.from(multiSelectTracks.values());
    if (selected.length > 0) {
      removeTracksFromActivePlaylist(selected);
      clearMultiSelect();
    }
  });
  bar.querySelector('#multi-select-download-btn')?.addEventListener('click', () => {
    const selected = Array.from(multiSelectTracks.values());
    if (selected.length > 0) {
      startBatchDownload(`Selected (${selected.length})`, selected);
      clearMultiSelect();
    }
  });
  bar.querySelector('#multi-select-clear-btn')?.addEventListener('click', clearMultiSelect);
  return bar;
}

function updateMultiSelectBar() {
  const bar = ensureMultiSelectBar();
  const count = multiSelectTracks.size;
  document.body.classList.toggle('multi-select-mode', count > 0);
  bar.classList.toggle('open', count > 0);
  const countEl = bar.querySelector('#multi-select-count');
  if (countEl) countEl.textContent = `${count} selected`;
  const rmPlBtn = bar.querySelector('#multi-select-remove-pl-btn');
  if (rmPlBtn) {
    const inPlDetail = document.getElementById('view-playlist-detail')?.classList.contains('active') && Boolean(state.activePlaylistId);
    rmPlBtn.style.display = inPlDetail ? 'inline-flex' : 'none';
  }
  document.querySelectorAll('.track-row').forEach((row) => {
    const selKey = row.dataset.selectKey || row.dataset.trackId;
    const isSel = multiSelectTracks.has(selKey);
    row.classList.toggle('multi-selected', isSel);
    const cb = row.querySelector('.track-select-cb');
    if (cb) cb.checked = isSel;
  });
}

function getTrackSelectKey(track, rowEl = null) {
  if (!track || !track.id) return '';
  if (rowEl?.dataset?.selectKey) return rowEl.dataset.selectKey;
  if (track.setVideoId) return `${track.id}::${track.setVideoId}`;
  return String(track.id);
}

function toggleMultiSelectTrack(track, forceState = null, explicitKey = null) {
  if (!track || !track.id) return;
  const key = explicitKey || getTrackSelectKey(track);
  const shouldSelect = forceState !== null ? Boolean(forceState) : !multiSelectTracks.has(key);
  if (shouldSelect) {
    multiSelectTracks.set(key, track);
  } else {
    multiSelectTracks.delete(key);
  }
  updateMultiSelectBar();
}

function selectAllVisibleTracks() {
  const activeView = document.querySelector('.view.active') || document;
  activeView.querySelectorAll('.track-row').forEach((row) => {
    if (row._trackRef && row._trackRef.id) {
      multiSelectTracks.set(getTrackSelectKey(row._trackRef, row), row._trackRef);
    }
  });
  updateMultiSelectBar();
}

function clearMultiSelect() {
  multiSelectTracks.clear();
  updateMultiSelectBar();
}

function createTrackRow(track, number, playlistQueue) {
  const tr = document.createElement('tr');
  const selectKey = track.setVideoId ? `${track.id}::${track.setVideoId}` : `${track.id}::${number}`;
  tr.dataset.trackId = track.id;
  tr.dataset.selectKey = selectKey;
  tr._trackRef = track;
  tr.className = `track-row ${state.currentTrack?.id === track.id ? 'active' : ''}${multiSelectTracks.has(selectKey) ? ' multi-selected' : ''}`;
  const isLiked = state.likedSongs.has(track.id);
  const isDownloaded = typeof sessionDownloadedIds !== 'undefined' && sessionDownloadedIds.has(track.id);

  let cachedStats = null;
  try {
    cachedStats = JSON.parse(localStorage.getItem('opentune_track_stats_' + track.id) || 'null');
  } catch (_) {}

  const rawViews = track.views || track.plays || cachedStats?.views;
  const rawLikes = track.likes || cachedStats?.likes;

  let viewsText = '';
  if (rawViews) {
    if (typeof rawViews === 'number') {
      viewsText = formatCompactNumber(rawViews) + ' views';
    } else {
      const s = String(rawViews).trim();
      viewsText = /(?:plays?|views?)$/i.test(s) ? s : (formatCompactNumber(s) || s) + ' views';
    }
  }

  let likesText = '';
  if (rawLikes) {
    if (typeof rawLikes === 'number') {
      likesText = formatCompactNumber(rawLikes) + ' likes';
    } else {
      const s = String(rawLikes).trim();
      likesText = /likes?$/i.test(s) ? s : (formatCompactNumber(s) || s) + ' likes';
    }
  }

  if (!viewsText || !likesText) {
    enqueueTrackStatsPrefetch(track);
  }

  const statPillsHtml = `
    <span class="track-stat-pill track-stat-views" data-stat-type="views" data-track-id="${track.id}" style="${viewsText ? '' : 'display:none;'}" title="Total Plays / Views: ${escapeHtmlSafe(viewsText)}">
      <svg width="10" height="10" viewBox="0 0 24 24" fill="currentColor"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg><span>${escapeHtmlSafe(viewsText)}</span>
    </span>
    <span class="track-stat-pill track-stat-likes" data-stat-type="likes" data-track-id="${track.id}" style="${likesText ? '' : 'display:none;'}" title="Total Likes: ${escapeHtmlSafe(likesText)}">
      <svg width="10" height="10" viewBox="0 0 24 24" fill="currentColor"><path d="M1 21h4V9H1v12zm22-11c0-1.1-.9-2-2-2h-6.31l.95-4.57.03-.32c0-.41-.17-.79-.44-1.06L14.17 1 7.59 7.59C7.22 7.95 7 8.45 7 9v10c0 1.1.9 2 2 2h9c.83 0 1.54-.5 1.84-1.22l3.02-7.05c.09-.23.14-.47.14-.73v-2z"/></svg><span>${escapeHtmlSafe(likesText)}</span>
    </span>
  `;

  const albumText = track.album || '';
  let albumHtml = '';
  if (albumText && albumText.toLowerCase() !== 'single') {
    const playsPart = viewsText ? ` • <span class="track-album-plays" data-plays-id="${track.id}"><svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor" style="vertical-align: -1px; margin-right: 3px; opacity: 0.8;"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>${escapeHtmlSafe(viewsText)}</span>` : `<span class="track-album-plays" data-plays-id="${track.id}"></span>`;
    albumHtml = `<span class="clickable-album-link">${escapeHtmlSafe(albumText)}</span>${playsPart}`;
  } else if (viewsText) {
    albumHtml = `<span class="track-album-plays" data-plays-id="${track.id}" title="Total Plays / Views: ${escapeHtmlSafe(viewsText)}"><svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor" style="vertical-align: -1px; margin-right: 4px; opacity: 0.8;"><path d="M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17c-2.76 0-5-2.24-5-5s2.24-5 5-5 5 2.24 5 5-2.24 5-5 5zm0-8c-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3-1.34-3-3-3z"/></svg>${escapeHtmlSafe(viewsText)}</span>`;
  } else {
    albumHtml = `<span class="track-album-plays" data-plays-id="${track.id}">${albumText ? escapeHtmlSafe(albumText) : '—'}</span>`;
  }
  const thumbSrc = upgradeCover(track.localThumbnail || track.thumbnail, 544);
  const isVideoThumb = isYtVideoThumb(thumbSrc);

  tr.innerHTML = `
    <td class="track-col-num">
      <span class="track-num-text">${number}</span>
      <input type="checkbox" class="track-select-cb" title="Select song" aria-label="Select song" ${multiSelectTracks.has(track.id) ? 'checked' : ''}>
    </td>
    <td class="track-col-title">
      <img class="track-thumb ${isVideoThumb ? 'yt-crop-letterbox' : ''}" src="${thumbSrc}" loading="lazy" onerror="this.onerror=null;this.src='assets/icon.png';" title="${track.album ? 'Open album: ' + escapeHtmlSafe(track.album) : ''}">
      <div class="track-info">
        <span class="track-name">${escapeHtmlSafe(track.title)}</span>
        <div class="track-artist-row">
          <span class="track-artist">${renderArtistLinksHtml(track)}</span>
          <div class="track-stats-pills">${statPillsHtml}</div>
        </div>
      </div>
    </td>
    <td class="track-col-album">${albumHtml}</td>
    <td class="track-col-duration">${track.duration || ''}</td>
    <td class="track-col-actions">
      ${isDownloaded ? '<span class="track-downloaded-badge" title="Downloaded Offline"><svg width="11" height="11" viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg></span>' : ''}
      <m3e-icon-button class="track-action-btn ${isLiked ? 'liked' : ''}" title="Like" aria-label="Like">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="${isLiked ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
      </m3e-icon-button>
      <m3e-icon-button class="track-action-btn track-menu-btn" title="More options" aria-label="More options">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M12 8c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z"/></svg>
      </m3e-icon-button>
    </td>
  `;

  tr.querySelectorAll('.track-stat-pill').forEach(pill => {
    pill.style.cursor = 'pointer';
    pill.addEventListener('click', (e) => {
      e.stopPropagation();
      openSongInfoModal(track);
    });
  });

  bindArtistLinksInContainer(tr, track);

  const albumSpan = tr.querySelector('.clickable-album-link');
  if (albumSpan && track.album) {
    albumSpan.title = `View album: ${track.album}`;
    albumSpan.addEventListener('click', (e) => {
      e.stopPropagation();
      navigateToAlbumFromTrack(track);
    });
  }

  const thumbEl = tr.querySelector('.track-thumb');
  if (thumbEl && track.albumId) {
    thumbEl.style.cursor = 'pointer';
    thumbEl.addEventListener('click', (e) => {
      e.stopPropagation();
      openAlbumDetail(track.albumId);
    });
  }

  const selectCb = tr.querySelector('.track-select-cb');
  if (selectCb) {
    selectCb.addEventListener('click', (e) => {
      e.stopPropagation();
      toggleMultiSelectTrack(track, selectCb.checked, selectKey);
    });
  }

  tr.addEventListener('click', (e) => {
    if (e.target.closest('.track-action-btn, .clickable-artist-link, .clickable-album-link, .track-select-cb')) return;
    if (document.body.classList.contains('multi-select-mode')) {
      toggleMultiSelectTrack(track, null, selectKey);
      return;
    }
    playTrack(track, playlistQueue);
  });

  const likeBtn = tr.querySelector('.track-action-btn:not(.track-menu-btn)');
  likeBtn.addEventListener('click', (e) => {
    e.stopPropagation();
    toggleLikeSong(track);
    const nowLiked = state.likedSongs.has(track.id);
    likeBtn.classList.toggle('liked', nowLiked);
    likeBtn.querySelector('svg').setAttribute('fill', nowLiked ? 'currentColor' : 'none');
  });

  const menuBtn = tr.querySelector('.track-menu-btn');
  menuBtn.addEventListener('click', (e) => {
    e.stopPropagation();
    showContextMenu(e, track);
  });

  tr.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showContextMenu(e, track);
  });

  return tr;
}

// Song Context Menu Logic (Viewport-measured positioning + Artist/Album navigation)
function showContextMenu(e, track) {
  if (!track) return;
  const colMenu = document.getElementById('collection-context-menu');
  if (colMenu) colMenu.style.display = 'none';
  state.selectedContextTrack = track;
  const menu = document.getElementById('song-context-menu');
  if (!menu) return;
  if (menu.parentElement !== document.body) document.body.appendChild(menu);

  let selectBtn = document.getElementById('ctx-select-song');
  if (!selectBtn) {
    selectBtn = document.createElement('div');
    selectBtn.id = 'ctx-select-song';
    selectBtn.className = 'context-menu-item';
    selectBtn.innerHTML = `
      <svg viewBox="0 0 24 24"><path d="M19 3H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm-9 14l-5-5 1.41-1.41L10 14.17l7.59-7.59L19 8l-9 9z"/></svg>
      <span>Select Song</span>
    `;
    selectBtn.addEventListener('click', () => {
      menu.style.display = 'none';
      if (state.selectedContextTrack) toggleMultiSelectTrack(state.selectedContextTrack);
    });
    menu.appendChild(selectBtn);
  }

  let rmPlCtxBtn = document.getElementById('ctx-remove-from-playlist');
  if (!rmPlCtxBtn) {
    rmPlCtxBtn = document.createElement('div');
    rmPlCtxBtn.id = 'ctx-remove-from-playlist';
    rmPlCtxBtn.className = 'context-menu-item';
    rmPlCtxBtn.innerHTML = `
      <svg viewBox="0 0 24 24"><path d="M6 19c0 1.1.9 2 2 2h8c1.1 0 2-.9 2-2V7H6v12zM19 4h-3.5l-1-1h-5l-1 1H5v2h14V4z"/></svg>
      <span>Remove from Playlist</span>
    `;
    rmPlCtxBtn.addEventListener('click', () => {
      menu.style.display = 'none';
      if (state.selectedContextTrack) removeTracksFromActivePlaylist([state.selectedContextTrack]);
    });
    menu.appendChild(rmPlCtxBtn);
  }
  const inPlaylistView = document.getElementById('view-playlist-detail')?.classList.contains('active') && Boolean(state.activePlaylistId);
  rmPlCtxBtn.style.display = inPlaylistView ? 'flex' : 'none';

  const isLiked = Boolean(state.likedSongs?.has(track.id));
  const likeText = document.getElementById('ctx-like-text');
  if (likeText) likeText.textContent = isLiked ? 'Unlike Song' : 'Like Song';

  const goArtist = document.getElementById('ctx-go-artist');
  const goAlbum = document.getElementById('ctx-go-album');
  if (goArtist) goArtist.style.display = (track.artist && track.artist !== 'Unknown Artist') ? 'flex' : 'none';
  if (goAlbum) goAlbum.style.display = (track.albumId || track.album) ? 'flex' : 'none';

  menu.style.position = 'fixed';
  menu.style.zIndex = '999999';
  menu.style.visibility = 'hidden';
  menu.style.display = 'block';
  const rect = menu.getBoundingClientRect();
  const menuWidth = rect.width || 210;
  const menuHeight = rect.height || 260;

  let x = Number.isFinite(e?.clientX) ? e.clientX : 120;
  let y = Number.isFinite(e?.clientY) ? e.clientY : 120;
  if (x + menuWidth > window.innerWidth - 8) x = Math.max(8, window.innerWidth - menuWidth - 10);
  if (y + menuHeight > window.innerHeight - 8) y = Math.max(8, window.innerHeight - menuHeight - 10);

  menu.style.left = `${x}px`;
  menu.style.top = `${y}px`;
  menu.style.visibility = 'visible';
}

function showCollectionContextMenu(e, type, item) {
  if (!item) return;
  const songMenu = document.getElementById('song-context-menu');
  if (songMenu) songMenu.style.display = 'none';

  let menu = document.getElementById('collection-context-menu');
  if (!menu) {
    menu = document.createElement('div');
    menu.id = 'collection-context-menu';
    menu.className = 'song-context-menu';
    menu.style.display = 'none';
    document.body.appendChild(menu);
  }

  const labelType = type === 'album' ? 'Album' : (type === 'artist' ? 'Artist' : 'Playlist');
  const resolveTracks = async () => {
    if (type === 'playlist') {
      if (Array.isArray(item.tracks) && item.tracks.length > 0) return item.tracks;
      if (item.id) {
        const res = await window.api.getPlaylist(item.id);
        return Array.isArray(res?.tracks) ? res.tracks : [];
      }
      return [];
    }
    if (type === 'album') {
      const res = await window.api.getAlbum(item.id);
      return Array.isArray(res?.tracks) ? res.tracks : [];
    }
    if (type === 'artist') {
      if (item.id) {
        const res = await window.api.getArtist(item.id);
        return Array.isArray(res?.topSongs) ? res.topSongs : [];
      }
      if (item.name) {
        const sr = await window.api.search(item.name, 'song');
        return Array.isArray(sr?.items) ? sr.items.slice(0, 25) : [];
      }
      return [];
    }
    return [];
  };

  const buildItem = (iconPath, text, onClick) => {
    const btn = document.createElement('div');
    btn.className = 'context-menu-item';
    btn.setAttribute('role', 'menuitem');
    btn.tabIndex = 0;
    btn.innerHTML = `<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">${iconPath}</svg><span>${escapeHtmlSafe(text)}</span>`;
    btn.addEventListener('click', () => {
      menu.style.display = 'none';
      onClick();
    });
    return btn;
  };

  menu.innerHTML = '';
  menu.appendChild(buildItem(
    '<path d="M12 4l-1.41 1.41L16.17 11H4v2h12.17l-5.58 5.59L12 20l8-8z"/>',
    `Open ${labelType}`,
    () => {
      if (type === 'album') openAlbumDetail(item.id);
      else if (type === 'artist') {
        if (item.id) openArtistDetail(item.id);
        else if (item.name) openArtistByNameOrId('', item.name);
      } else if (item.isLocal) {
        openPlaylistDetail(item, true);
      } else {
        openOnlinePlaylist(item.id);
      }
    }
  ));
  menu.appendChild(buildItem(
    '<path d="M8 5v14l11-7z"/>',
    `Play ${labelType}`,
    async () => {
      const tracks = await resolveTracks();
      if (tracks.length > 0) playTrack(tracks[0], tracks, 0);
      else showToast(`No tracks found in ${labelType.toLowerCase()}.`, 'info');
    }
  ));
  if (type !== 'artist') {
    menu.appendChild(buildItem(
      '<path d="M10.59 9.17L5.41 4 4 5.41l5.17 5.17 1.42-1.41zM14.5 4l2.04 2.04L4 18.59 5.41 20 17.96 7.46 20 9.5V4h-5.5zm.33 9.41l-1.41 1.41 3.13 3.13L14.5 20H20v-5.5l-2.04 2.04-3.13-3.13z"/>',
      'Shuffle Play',
      async () => {
        const tracks = await resolveTracks();
        if (tracks.length > 0) {
          const shuffled = fisherYatesShuffle(tracks);
          state.isShuffle = true;
          updateShuffleRepeatUI();
          playTrack(shuffled[0], shuffled, 0);
        }
      }
    ));
    menu.appendChild(buildItem(
      '<path d="M15 6H3v2h12V6zm0 4H3v2h12v-2zM3 16h8v-2H3v2zM17 6v8.18c-.31-.11-.65-.18-1-.18-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3V8h3V6h-5z"/>',
      'Add to Queue',
      async () => {
        const tracks = await resolveTracks();
        if (tracks.length > 0) appendTracksToQueue(tracks, `${labelType.toLowerCase()} tracks`);
      }
    ));
  }
  if (type === 'playlist' && item.id) {
    const cleanYtId = String(item.id).replace(/^VL/, '');
    const alreadyImported = getLocalPlaylists().some(lp => lp.remoteId === cleanYtId);
    menu.appendChild(buildItem(
      alreadyImported ? '<path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/>' : '<path d="M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z"/>',
      alreadyImported ? 'Open Synced Copy' : 'Import to OpenTune',
      () => importYtPlaylistDirect(cleanYtId, null, true)
    ));
  }
  if (item.id) {
    menu.appendChild(buildItem(
      '<path d="M3.9 12c0-1.71 1.39-3.1 3.1-3.1h4V7H7c-2.76 0-5 2.24-5 5s2.24 5 5 5h4v-1.9H7c-1.71 0-3.1-1.39-3.1-3.1zM8 13h8v-2H8v2zm9-6h-4v1.9h4c1.71 0 3.1 1.39 3.1 3.1s-1.39 3.1-3.1 3.1h-4V17h4c2.76 0 5-2.24 5-5s-2.24-5-5-5z"/>',
      'Copy Link',
      () => {
        const cleanId = String(item.id).replace(/^VL/, '');
        const url = type === 'artist'
          ? `https://music.youtube.com/channel/${cleanId}`
          : (type === 'album' ? `https://music.youtube.com/browse/${cleanId}` : `https://music.youtube.com/playlist?list=${cleanId}`);
        navigator.clipboard?.writeText(url);
        showToast('Link copied to clipboard', 'success');
      }
    ));
  }

  menu.style.position = 'fixed';
  menu.style.zIndex = '999999';
  menu.style.visibility = 'hidden';
  menu.style.display = 'block';
  const rect = menu.getBoundingClientRect();
  const menuWidth = rect.width || 210;
  const menuHeight = rect.height || 220;
  let x = e.clientX;
  let y = e.clientY;
  if (x + menuWidth > window.innerWidth - 8) x = Math.max(8, window.innerWidth - menuWidth - 10);
  if (y + menuHeight > window.innerHeight - 8) y = Math.max(8, window.innerHeight - menuHeight - 10);
  menu.style.left = `${x}px`;
  menu.style.top = `${y}px`;
  menu.style.visibility = 'visible';
}

// Capture-phase fallback so right-click works reliably on any track/collection card even if nested elements or text nodes are clicked
document.addEventListener('contextmenu', (e) => {
  const elTarget = e.target?.nodeType === 1 ? e.target : e.target?.parentElement;
  let card = elTarget?.closest?.('.music-card, .quick-tile, .keep-tile');
  if (!card && typeof e.composedPath === 'function') {
    const path = e.composedPath();
    card = path.find((n) => n?.classList?.contains?.('music-card') || n?.classList?.contains?.('quick-tile') || n?.classList?.contains?.('keep-tile'));
  }
  if (!card) return;
  if (card._ctxTrack) {
    e.preventDefault();
    e.stopPropagation();
    showContextMenu(e, card._ctxTrack);
  } else if (card._ctxCollection) {
    e.preventDefault();
    e.stopPropagation();
    showCollectionContextMenu(e, card._ctxCollection.type, card._ctxCollection.item);
  }
}, true);

document.getElementById('ctx-play-next')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  document.getElementById('song-context-menu').style.display = 'none';
  if (!track) return;

  if (state.queue.length === 0) {
    state.queue.push(track);
    state.priorityNextIndices = [0];
  } else {
    const insertAt = Math.min(Math.max(0, state.queueIndex + 1), state.queue.length);
    state.queue.splice(insertAt, 0, track);
    shiftQueueTrackingIndices(insertAt, 1);
    state.shuffleBag = (state.shuffleBag || []).filter(i => i !== insertAt);
    state.shuffleForwardStack = (state.shuffleForwardStack || []).filter(i => i !== insertAt);
    state.priorityNextIndices = [insertAt, ...(state.priorityNextIndices || []).filter(i => i !== insertAt)];
  }
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
  showToast(`Playing next: ${track.title}`, 'success');
});

document.getElementById('ctx-add-queue')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  document.getElementById('song-context-menu').style.display = 'none';
  if (!track) return;
  const newIdx = state.queue.length;
  state.queue.push(track);
  if (state.isShuffle) {
    state.shuffleBag = state.shuffleBag || [];
    state.shuffleBag.push(newIdx);
  }
  renderQueue();
  savePersistentQueue();
  preloadAdjacentTracks();
  showToast(`Added "${track.title}" to queue`, 'info');
});

document.getElementById('ctx-go-artist')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  document.getElementById('song-context-menu').style.display = 'none';
  navigateToArtistFromTrack(track, () => closeNowPlaying());
});

document.getElementById('ctx-go-album')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  document.getElementById('song-context-menu').style.display = 'none';
  closeNowPlaying();
  navigateToAlbumFromTrack(track);
});

document.getElementById('ctx-add-playlist')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  if (!track) return;
  document.getElementById('song-context-menu').style.display = 'none';
  openAddToPlaylistModal(track);
});

document.getElementById('ctx-start-radio')?.addEventListener('click', async () => {
  const track = state.selectedContextTrack;
  if (!track) return;
  document.getElementById('song-context-menu').style.display = 'none';
  await startRadioFromTrack(track);
});

document.getElementById('ctx-toggle-like')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  if (track) toggleLikeSong(track);
  document.getElementById('song-context-menu').style.display = 'none';
});

document.getElementById('ctx-copy-link')?.addEventListener('click', () => {
  const track = state.selectedContextTrack;
  if (track) {
    navigator.clipboard.writeText(`https://music.youtube.com/watch?v=${track.id}`);
  }
  document.getElementById('song-context-menu').style.display = 'none';
});

document.getElementById('ctx-download-track')?.addEventListener('click', async () => {
  const track = state.selectedContextTrack;
  document.getElementById('song-context-menu').style.display = 'none';
  if (!track) return;
  await downloadTrackWithFeedback(track);
});

// Like / Favorite Songs handling
function toggleLikeSong(track) {
  if (!track || !track.id) return;
  if (state.likedSongs.has(track.id)) {
    state.likedSongs.delete(track.id);
    state.likedSongsData = state.likedSongsData.filter(t => t.id !== track.id);
  } else {
    state.likedSongs.add(track.id);
    state.likedSongsData.unshift(track);
    if (settings.autoDownloadOnLike && typeof downloadTrackWithFeedback === 'function') {
      downloadTrackWithFeedback(track);
    }
  }
  updateLikeButtonUI();
  updateLibraryBentoCounts?.();
  localStorage.setItem('opentune_liked_songs', JSON.stringify(state.likedSongsData));
}

function updateLikeButtonUI() {
  const btn = document.getElementById('player-like-btn');
  const npBtn = document.getElementById('np-like-btn');
  if (!state.currentTrack) return;
  const isLiked = state.likedSongs.has(state.currentTrack.id);
  if (btn) {
    btn.classList.toggle('liked', isLiked);
    btn.querySelector('svg').setAttribute('fill', isLiked ? 'currentColor' : 'none');
  }
  if (npBtn) {
    npBtn.classList.toggle('liked', isLiked);
    npBtn.querySelector('svg').setAttribute('fill', isLiked ? 'currentColor' : 'none');
  }
}

document.getElementById('player-like-btn').addEventListener('click', () => {
  if (state.currentTrack) toggleLikeSong(state.currentTrack);
});

document.getElementById('np-like-btn')?.addEventListener('click', () => {
  if (state.currentTrack) toggleLikeSong(state.currentTrack);
});

function loadLocalLikedSongs() {
  try {
    const raw = localStorage.getItem('opentune_liked_songs');
    if (raw) {
      state.likedSongsData = JSON.parse(raw);
      state.likedSongs = new Set(state.likedSongsData.map(t => t.id));
    }
  } catch (_) {}
}

function renderLikedTrackList(tracks, totalCount = null) {
  const list = document.getElementById('liked-songs-list');
  const count = document.getElementById('liked-count');
  if (count) count.textContent = `${state.likedSongsData.length} tracks`;
  if (!list) return;
  list.innerHTML = '';

  const total = totalCount !== null ? totalCount : state.likedSongsData.length;

  if (!tracks || tracks.length === 0) {
    if (total === 0) {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No liked songs yet. Click the heart icon on any song!</td></tr>';
    } else {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No liked songs matching your filter search.</td></tr>';
    }
    return;
  }

  const fragment = document.createDocumentFragment();
  tracks.forEach((track, idx) => {
    const originalIdx = state.likedSongsData.indexOf(track);
    const displayNumber = originalIdx >= 0 ? originalIdx + 1 : idx + 1;
    fragment.appendChild(createTrackRow(track, displayNumber, state.likedSongsData));
  });
  list.appendChild(fragment);
}

function filterLikedSongs() {
  const likedInput = document.getElementById('liked-search-input');
  const likedClear = document.getElementById('liked-search-clear');
  const likedFilterCount = document.getElementById('liked-filter-count');
  const tracks = state.likedSongsData || [];

  const query = likedInput ? (likedInput.value || '').trim().toLowerCase() : '';

  if (!query) {
    state.currentFilteredLikedTracks = null;
    if (likedClear) likedClear.style.display = 'none';
    if (likedFilterCount) likedFilterCount.style.display = 'none';
    renderLikedTrackList(tracks);
    return;
  }

  if (likedClear) likedClear.style.display = 'inline-flex';
  const filtered = tracks.filter(t => {
    const title = (t.title || '').toLowerCase();
    const artist = (t.artist || '').toLowerCase();
    const album = (t.album || '').toLowerCase();
    return title.includes(query) || artist.includes(query) || album.includes(query);
  });

  state.currentFilteredLikedTracks = filtered;

  if (likedFilterCount) {
    likedFilterCount.style.display = 'inline-block';
    likedFilterCount.textContent = `${filtered.length} of ${tracks.length} tracks`;
  }

  renderLikedTrackList(filtered, tracks.length);
}

function renderLikedSongs() {
  filterLikedSongs();
}

function setupLikedFilter() {
  const likedInput = document.getElementById('liked-search-input');
  const likedClear = document.getElementById('liked-search-clear');

  if (!likedInput) return;

  likedInput.addEventListener('input', () => {
    filterLikedSongs();
  });

  if (likedClear) {
    likedClear.addEventListener('click', () => {
      likedInput.value = '';
      likedInput.focus();
      filterLikedSongs();
    });
  }

  likedInput.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      likedInput.value = '';
      filterLikedSongs();
      likedInput.blur();
    }
  });
}
setupLikedFilter();

document.getElementById('btn-play-all-liked')?.addEventListener('click', () => {
  const activeTracks = state.currentFilteredLikedTracks || state.likedSongsData;
  if (activeTracks && activeTracks.length > 0) {
    playTrack(activeTracks[0], activeTracks);
  }
});

document.getElementById('btn-shuffle-liked')?.addEventListener('click', () => {
  const activeTracks = state.currentFilteredLikedTracks || state.likedSongsData;
  if (activeTracks && activeTracks.length > 0) {
    const shuffled = fisherYatesShuffle(activeTracks);
    state.isShuffle = true;
    updateShuffleRepeatUI();
    playTrack(shuffled[0], shuffled, 0);
  }
});

document.getElementById('btn-download-liked')?.addEventListener('click', () => {
  const activeTracks = state.currentFilteredLikedTracks || state.likedSongsData;
  if (!activeTracks || activeTracks.length === 0) {
    showToast('No liked songs to download yet.', 'info');
    return;
  }
  startBatchDownload('Liked Songs', activeTracks, document.getElementById('btn-download-liked'), document.getElementById('liked-download-status'));
});

// ---------------------------------------------------------------------------
// Home: mood chips, hero carousel (m3e-carousel), "Keep listening", quick picks & offline caching
// ---------------------------------------------------------------------------
const HOME_MOODS = {
  podcasts: { query: 'Podcast episodes popular', title: 'Podcasts' },
  sleep: { query: 'Sleep calm piano ambient', title: 'Sleep' },
  sad: { query: 'Sad songs emotional', title: 'Sad' },
  party: { query: 'Party dance hits', title: 'Party' },
  relax: { query: 'Chill acoustic relaxing songs', title: 'Relax' },
  feelgood: { query: 'Feel good happy songs', title: 'Feel good' },
  commute: { query: 'Commute driving top hits', title: 'Commute' },
  workout: { query: 'Gym workout motivation music', title: 'Workout' },
  focus: { query: 'Deep focus study ambient music', title: 'Focus' },
  energize: { query: 'Energy boost EDM hits', title: 'Energize' }
};

function homeChipEls() {
  return document.querySelectorAll('#home-mood-chips .chip');
}

homeChipEls().forEach((chip) => {
  chip.addEventListener('click', () => {
    const wasActive = chip.classList.contains('active');
    homeChipEls().forEach((c) => c.classList.remove('active'));
    if (wasActive) {
      loadHomeFeed();
    } else {
      chip.classList.add('active');
      loadCategoryFeed(chip.dataset.chip);
    }
  });
});

function createQuickPickTile(track, queueList) {
  const tile = document.createElement('div');
  tile.className = 'quick-tile';
  tile._ctxTrack = track;
  tile.tabIndex = 0;
  tile.setAttribute('role', 'button');
  const img = document.createElement('img');
  img.className = 'quick-tile-art';
  img.loading = 'lazy';
  img.alt = '';
  img.src = upgradeCover(track.thumbnail, 226);
  const text = document.createElement('div');
  text.className = 'quick-tile-text';
  const t = document.createElement('div');
  t.className = 'quick-tile-title';
  t.textContent = track.title || 'Unknown Title';
  const a = document.createElement('div');
  a.className = 'quick-tile-sub';
  a.textContent = track.artist || '';
  text.append(t, a);
  tile.append(img, text);
  const play = () => playTrack(track, queueList);
  tile.addEventListener('click', play);
  tile.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    e.stopPropagation();
    showContextMenu(e, track);
  });
  tile.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); play(); } });
  return tile;
}

// Tap-and-hold / mouse-drag horizontal swipe for all horizontal scroll rows (.h-scroll, .quick-grid, .home-chips-row)
(function initHorizontalDragScroll() {
  let scroller = null;
  let startX = 0;
  let startScrollLeft = 0;
  let hasDragged = false;
  let suppressClickUntil = 0;
  let prevSnapType = '';

  const resetDrag = () => {
    if (scroller) {
      scroller.classList.remove('is-drag-scrolling');
      scroller.style.scrollSnapType = prevSnapType;
      scroller = null;
    }
    hasDragged = false;
  };

  document.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return;
    if (e.target.closest('button, input, textarea, select, m3e-button, m3e-icon-button')) return;
    const target = e.target.closest('.h-scroll, .quick-grid, .home-chips-row');
    if (!target || target.scrollWidth <= target.clientWidth + 2) return;
    scroller = target;
    startX = e.clientX;
    startScrollLeft = target.scrollLeft;
    hasDragged = false;
    prevSnapType = target.style.scrollSnapType || '';
  });

  document.addEventListener('pointermove', (e) => {
    if (!scroller) return;
    const dx = e.clientX - startX;
    if (!hasDragged && Math.abs(dx) > 6) {
      hasDragged = true;
      scroller.classList.add('is-drag-scrolling');
      scroller.style.scrollSnapType = 'none';
    }
    if (hasDragged) {
      scroller.scrollLeft = startScrollLeft - dx;
    }
  });

  document.addEventListener('pointerup', () => {
    if (hasDragged) {
      suppressClickUntil = Date.now() + 120;
    }
    resetDrag();
  });

  document.addEventListener('pointercancel', resetDrag);

  document.addEventListener('dragstart', (e) => {
    if (e.target.closest('.h-scroll, .quick-grid, .home-chips-row')) {
      e.preventDefault();
    }
  });

  document.addEventListener('click', (e) => {
    if (Date.now() < suppressClickUntil && e.target.closest('.h-scroll, .quick-grid, .home-chips-row')) {
      e.preventDefault();
      e.stopPropagation();
    }
  }, true);
})();

function renderHomeHero(items) {
  const wrap = document.getElementById('home-hero');
  if (!wrap) return;
  const list = (items || []).filter((t) => t && t.thumbnail).slice(0, 14);
  wrap.innerHTML = '';
  if (list.length === 0) { wrap.hidden = true; return; }
  wrap.hidden = false;
  const carousel = document.createElement('m3e-carousel');
  carousel.id = 'home-hero-carousel';
  carousel.setAttribute('variant', 'multi-browse');
  list.forEach((track) => {
    const item = document.createElement('m3e-carousel-item');
    item.className = 'hero-item';
    item.setAttribute('label', `${track.title || ''}${track.artist ? ' — ' + track.artist : ''}`);
    const img = document.createElement('img');
    img.src = upgradeCover(track.thumbnail, 800);
    img.alt = '';
    img.draggable = false;
    const title = document.createElement('span');
    title.slot = 'title';
    title.textContent = track.title || 'Unknown Title';
    const sub = document.createElement('span');
    sub.slot = 'subtitle';
    sub.textContent = track.artist || '';
    item.append(img, title, sub);
    item.addEventListener('click', () => playTrack(track, list));
    item.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      e.stopPropagation();
      showContextMenu(e, track);
    });
    carousel.appendChild(item);
  });
  wrap.appendChild(carousel);
}

function renderKeepListening() {
  const sec = document.getElementById('home-keep-section');
  const row = document.getElementById('home-keep-row');
  if (!sec || !row) return;
  let tracks = [];
  try { tracks = JSON.parse(localStorage.getItem('opentune_history') || '[]'); } catch (_) {}
  const seen = new Set(tracks.map((t) => t.id));
  (Array.isArray(state.likedSongsData) ? state.likedSongsData : []).slice(0, 12).forEach((t) => {
    if (t && t.id && !seen.has(t.id)) { tracks.push(t); seen.add(t.id); }
  });
  tracks = tracks.filter((t) => t && t.id && t.thumbnail).slice(0, 24);
  row.innerHTML = '';
  if (tracks.length < 2) { sec.hidden = true; return; }
  sec.hidden = false;

  const artistsShown = new Set();
  const addTile = (kind, title, sub, thumb, onClick, idx = 0, ctxData = null) => {
    const el = document.createElement('div');
    el.className = `keep-tile ${kind}`;
    el.tabIndex = 0;
    el.setAttribute('role', 'button');
    if (ctxData?.track) el._ctxTrack = ctxData.track;
    if (ctxData?.collection) el._ctxCollection = ctxData.collection;
    const art = document.createElement('div');
    art.className = 'keep-art';
    const img = document.createElement('img');
    img.loading = idx < 8 ? 'eager' : 'lazy';
    img.alt = '';
    img.src = upgradeCover(thumb, 360);
    img.onerror = () => handleCoverError(img);
    art.appendChild(img);
    const t = document.createElement('div');
    t.className = 'keep-title';
    t.textContent = title;
    const s = document.createElement('div');
    s.className = 'keep-sub';
    s.textContent = sub;
    el.append(art, t, s);
    el.addEventListener('click', onClick);
    if (ctxData?.track) {
      el.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        e.stopPropagation();
        showContextMenu(e, ctxData.track);
      });
    } else if (ctxData?.collection) {
      el.addEventListener('contextmenu', (e) => {
        e.preventDefault();
        e.stopPropagation();
        showCollectionContextMenu(e, ctxData.collection.type, ctxData.collection.item);
      });
    }
    el.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); onClick(); } });
    row.appendChild(el);
  };

  tracks.forEach((track, i) => {
    addTile('keep-track', track.title || 'Unknown', track.artist || '', track.thumbnail, () => playTrack(track, tracks), i, { track });
    const artist = String(track.artist || '').split(/,|&| x | feat\.?| ft\.?/i)[0].trim();
    if (artist && i % 3 === 1 && !artistsShown.has(artist.toLowerCase())) {
      artistsShown.add(artist.toLowerCase());
      addTile('keep-artist', artist, 'Artist', track.thumbnail, () => {
        openArtistByNameOrId('', artist);
      }, i, { collection: { type: 'artist', item: { id: track.artistId || '', name: artist, thumbnail: track.thumbnail } } });
    }
  });
}

async function loadCategoryFeed(cat) {
  if (!cat || cat === 'all') {
    loadHomeFeed();
    return;
  }
  const mood = HOME_MOODS[cat];
  if (!mood) { loadHomeFeed(); return; }
  const quickPicksSec = document.getElementById('home-quick-picks-section');
  const quickPicks = document.getElementById('home-quick-picks');
  const trendingSec = document.getElementById('home-trending-section');
  const title = document.getElementById('home-section-title');
  const userPlaylistsSec = document.getElementById('home-user-playlists-section');
  const extraSections = document.getElementById('home-extra-sections');
  if (userPlaylistsSec) userPlaylistsSec.style.display = 'none';
  if (trendingSec) trendingSec.style.display = 'none';
  if (extraSections) extraSections.innerHTML = '';
  if (quickPicksSec) quickPicksSec.style.display = 'block';
  if (title) title.textContent = mood.title;
  if (quickPicks) quickPicks.innerHTML = '<div class="shimmer-loader-wrap"><div class="shimmer-grid-skeleton"><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div><div class="shimmer-tile"></div></div><div class="shimmer-center-overlay"><m3e-loading-indicator class="spinner"></m3e-loading-indicator></div></div>';

  try {
    const res = await window.api.search(mood.query, 'song');
    if (quickPicks) quickPicks.innerHTML = '';
    const songs = (res.success && res.items) ? res.items.slice(0, 24) : [];
    if (songs.length > 0) {
      renderHomeHero(songs.slice(0, 10));
      songs.forEach((track) => quickPicks.appendChild(createQuickPickTile(track, songs)));
    } else {
      quickPicks.innerHTML = '<p class="home-empty">No tracks found for this mood.</p>';
    }
  } catch (_) {
    loadHomeFeed();
  }
}

function renderHomeFeedSections(feed) {
  const quickPicksSec = document.getElementById('home-quick-picks-section');
  const quickPicks = document.getElementById('home-quick-picks');
  const trendingSec = document.getElementById('home-trending-section');
  const trendingList = document.getElementById('home-trending-list');
  const trendingTitle = document.getElementById('home-trending-title');
  const homeTitle = document.getElementById('home-section-title');
  const extraSections = document.getElementById('home-extra-sections');

  if (quickPicks) quickPicks.innerHTML = '';
  if (trendingList) trendingList.innerHTML = '';
  if (extraSections) extraSections.innerHTML = '';

  const sections = Array.isArray(feed) ? feed.filter((s) => s && Array.isArray(s.items) && s.items.length > 0) : [];
  if (sections.length === 0) {
    renderHomeHero([]);
    if (quickPicks) quickPicks.innerHTML = '<p class="home-empty">Search your favorite songs or artists to get started.</p>';
    if (trendingSec) trendingSec.style.display = 'none';
    return;
  }

  // Classify each section by true content type
  const isSongSection = (sec) => {
    if (!sec) return false;
    if (sec.sectionType === 'song') return true;
    if (sec.sectionType === 'playlist' || sec.sectionType === 'artist' || sec.sectionType === 'album') return false;
    const t = String(sec.title || '').toLowerCase();
    if (t.includes('playlist') || t.includes('community') || t.includes('artist') || t.includes('album')) return false;
    return sec.items.some(x => x.itemType === 'song' || (!x.itemType && !x.subscribers && (x.duration || x.artist)));
  };

  const songSections = [];
  const cardSections = [];

  sections.forEach((sec) => {
    if (isSongSection(sec)) {
      songSections.push(sec);
    } else {
      cardSections.push(sec);
    }
  });

  // Hero carousel: first section with rich thumbnails
  const heroCandidates = (songSections[0]?.items || sections[0].items || []).filter(t => t && t.thumbnail);
  renderHomeHero(heroCandidates.slice(0, 14));

  // Quick picks: First song section
  const quickSec = songSections[0];
  if (quickSec && quickPicks && quickSec.items.length > 0) {
    if (quickPicksSec) quickPicksSec.style.display = 'block';
    if (homeTitle) homeTitle.textContent = quickSec.title || 'Quick Picks';
    const tracks = quickSec.items.slice(0, 24);
    tracks.forEach((track) => quickPicks.appendChild(createQuickPickTile(track, tracks)));
  } else if (quickPicksSec) {
    quickPicksSec.style.display = 'none';
  }

  // Trending section: Second song section (only if it contains real tracks)
  const trendSec = songSections[1];
  if (trendSec && trendingList && trendSec.items.length > 0) {
    if (trendingSec) trendingSec.style.display = 'block';
    if (trendingTitle) trendingTitle.textContent = trendSec.title || 'Trending Now';
    trendSec.items.forEach((track, idx) => trendingList.appendChild(createTrackRow(track, idx + 1, trendSec.items)));
  } else if (trendingSec) {
    trendingSec.style.display = 'none';
  }

  // All remaining sections: cardSections (playlists, artists, albums) + any extra song sections
  const remainingSections = [
    ...cardSections,
    ...songSections.slice(2)
  ];

  if (extraSections && remainingSections.length > 0) {
    remainingSections.forEach((sec) => {
      if (!sec.items || sec.items.length === 0) return;
      const wrap = document.createElement('div');
      wrap.className = 'dynamic-section-wrap home-block';
      const head = document.createElement('div');
      head.className = 'section-header';
      const h2 = document.createElement('h2');
      h2.className = 'home-heading';
      h2.textContent = sec.title || 'Recommended For You';
      head.appendChild(h2);

      const rowEl = document.createElement('div');
      rowEl.className = 'h-scroll';

      const t = String(sec.title || '').toLowerCase();
      const isPlaylistSec = sec.sectionType === 'playlist' || t.includes('playlist') || t.includes('community');
      const isArtistSec = sec.sectionType === 'artist' || t.includes('artist');
      const isAlbumSec = sec.sectionType === 'album' || t.includes('album');

      sec.items.forEach((item) => {
        if (isPlaylistSec || item.itemType === 'playlist') {
          rowEl.appendChild(createPlaylistCard(item));
        } else if (isArtistSec || item.itemType === 'artist') {
          rowEl.appendChild(createArtistCard(item));
        } else if (isAlbumSec || item.itemType === 'album') {
          rowEl.appendChild(createAlbumCard(item));
        } else {
          rowEl.appendChild(createTrackCard(item, sec.items));
        }
      });

      wrap.append(head, rowEl);
      extraSections.appendChild(wrap);
    });
  }
}

let _sharedProfileInflight = null;
let _sharedProfileCache = { data: null, fetchedAt: 0 };
let _sharedLibraryInflight = null;
let _sharedLibraryCache = { data: null, fetchedAt: 0 };

async function getSharedAccountProfile(forceRefresh = false) {
  if (!forceRefresh && _sharedProfileCache.data && (Date.now() - _sharedProfileCache.fetchedAt) < 10000) {
    return _sharedProfileCache.data;
  }
  if (_sharedProfileInflight) return await _sharedProfileInflight;
  _sharedProfileInflight = window.api.getAccountProfile()
    .then((res) => {
      _sharedProfileCache = { data: res, fetchedAt: Date.now() };
      return res;
    })
    .finally(() => {
      _sharedProfileInflight = null;
    });
  return await _sharedProfileInflight;
}

async function getSharedLibrary(forceRefresh = false) {
  if (!forceRefresh && _sharedLibraryCache.data && (Date.now() - _sharedLibraryCache.fetchedAt) < 8000) {
    return _sharedLibraryCache.data;
  }
  if (_sharedLibraryInflight) return await _sharedLibraryInflight;
  _sharedLibraryInflight = window.api.getLibrary()
    .then((res) => {
      _sharedLibraryCache = { data: res, fetchedAt: Date.now() };
      return res;
    })
    .finally(() => {
      _sharedLibraryInflight = null;
    });
  return await _sharedLibraryInflight;
}

// Home Feed with YouTube Music Account Playlists, Recommendations & Taste Profile
async function loadHomeFeed() {
  const quickPicks = document.getElementById('home-quick-picks');
  const userPlaylistsSec = document.getElementById('home-user-playlists-section');
  const userPlaylistsGrid = document.getElementById('home-user-playlists-grid');
  const homeTitle = document.getElementById('home-section-title');
  const trendingTitle = document.getElementById('home-trending-title');

  if (homeTitle) homeTitle.textContent = 'Quick Picks';
  if (trendingTitle) trendingTitle.textContent = 'Trending Now';
  const quickPicksSec = document.getElementById('home-quick-picks-section');
  const trendingSec = document.getElementById('home-trending-section');
  if (quickPicksSec) quickPicksSec.style.display = 'block';
  if (trendingSec) trendingSec.style.display = 'none';
  renderKeepListening();

  // 1. Immediately preload from disk/localStorage cache if available!
  let hasCachedFeed = false;
  try {
    const cached = JSON.parse(localStorage.getItem('opentune_cached_home_feed') || 'null');
    if (Array.isArray(cached) && cached.length > 0) {
      renderHomeFeedSections(cached);
      hasCachedFeed = true;
    }
  } catch (_) {}

  const offlineInd = document.getElementById('offline-mode-indicator');
  if (offlineInd) offlineInd.style.display = navigator.onLine ? 'none' : 'inline-flex';

  // Let initial UI frame paint cleanly before starting online network fetches
  await new Promise((resolve) => requestAnimationFrame(() => resolve()));

  // 2. Showcase user's connected YouTube Music Playlists & Library
  if (navigator.onLine) {
    try {
      const profile = await getSharedAccountProfile();
      if (profile && profile.isLoggedIn && userPlaylistsSec && userPlaylistsGrid) {
        const lib = await getSharedLibrary();
        const playlists = lib.playlists || [];
        if (playlists.length > 0) {
          cachedYtPlaylists = playlists;
          if (typeof renderRustleSidebarPlaylists === 'function') renderRustleSidebarPlaylists();
          const frag = document.createDocumentFragment();
          playlists.slice(0, 12).forEach((pl) => frag.appendChild(createPlaylistCard(pl)));
          userPlaylistsGrid.innerHTML = '';
          userPlaylistsGrid.appendChild(frag);
          userPlaylistsSec.style.display = 'block';
        } else {
          userPlaylistsSec.style.display = 'none';
        }
      } else if (userPlaylistsSec) {
        userPlaylistsSec.style.display = 'none';
      }
    } catch (err) {
      if (userPlaylistsSec) userPlaylistsSec.style.display = 'none';
    }

    // 3. YouTube Music personalised feed -> hero carousel, quick picks, trending table, rows
    try {
      const feed = await window.api.getHomeFeed();
      if (Array.isArray(feed) && feed.length > 0) {
        try { localStorage.setItem('opentune_cached_home_feed', JSON.stringify(feed)); } catch (_) {}
        renderHomeFeedSections(feed);
      }
    } catch (err) {
      console.warn('Home feed fetch notice:', err.message);
      if (!hasCachedFeed) {
        renderHomeHero([]);
        if (quickPicks) quickPicks.innerHTML = '<p class="home-empty">Connecting to YouTube Music... Click Search to find songs.</p>';
      }
    }
  } else {
    // OFFLINE MODE: if no cached home feed, display downloaded & cached songs in home view
    if (!hasCachedFeed) {
      try {
        let offlineTracks = [];
        if (typeof window.api?.getCachedTracks === 'function') {
          offlineTracks = await window.api.getCachedTracks();
        }
        if (offlineTracks.length > 0) {
          const fakeSec = [{
            title: 'Downloaded & Cached Music',
            items: offlineTracks.slice(0, 16)
          }];
          renderHomeFeedSections(fakeSec);
        } else {
          renderHomeHero([]);
          if (quickPicks) quickPicks.innerHTML = '<p class="home-empty">You are offline. Download songs or play cached music from your Library.</p>';
        }
      } catch (_) {}
    }
  }
}

document.getElementById('home-btn-view-all-playlists')?.addEventListener('click', () => {
  switchView('playlists');
});

// Explore & Moods
async function loadExplore() {
  const container = document.getElementById('explore-categories');
  const newReleasesContainer = document.getElementById('explore-new-releases');
  if (container && container.children.length > 0) return;

  try {
    const data = await window.api.getExploreData();
    if (container && data.moods) {
      container.innerHTML = '';
      data.moods.forEach(cat => {
        const card = document.createElement('div');
        card.className = 'category-card';
        card.style.background = `linear-gradient(135deg, ${cat.color || '#ED5564'}, #111)`;
        card.textContent = cat.title;
        card.addEventListener('click', () => {
          searchInput.value = cat.query;
          executeSearch(cat.query, 'all');
        });
        container.appendChild(card);
      });
    }

    if (newReleasesContainer && data.newReleases) {
      newReleasesContainer.innerHTML = '';
      data.newReleases.slice(0, 15).forEach(item => {
        const card = createAlbumCard(item);
        newReleasesContainer.appendChild(card);
      });
    }
  } catch (_) {}
}

// Charts View (Top 20 Leaderboard)
async function loadCharts() {
  const list = document.getElementById('charts-songs-list');
  if (!list) return;
  list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px;"><div class="spinner"></div></td></tr>';

  try {
    const data = await window.api.getExploreData();
    list.innerHTML = '';
    const tracks = data.trending || [];
    if (tracks.length === 0) {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No chart tracks found.</td></tr>';
      return;
    }

    tracks.forEach((track, idx) => {
      list.appendChild(createTrackRow(track, `#${idx + 1}`, tracks));
    });
  } catch (err) {
    list.innerHTML = `<tr><td colspan="5" style="text-align:center; padding: 40px; color: #ff5252;">Failed loading charts: ${err.message}</td></tr>`;
  }
}

// History View (Matching Android HistoryScreen.kt)
function loadHistory() {
  const list = document.getElementById('history-songs-list');
  if (!list) return;
  list.innerHTML = '';

  let history = [];
  try {
    history = JSON.parse(localStorage.getItem('opentune_history') || '[]');
  } catch (_) {}

  if (history.length === 0) {
    list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No listening history yet. Play some tracks to see history here!</td></tr>';
    return;
  }

  history.forEach((track, idx) => {
    const tr = document.createElement('tr');
    tr.dataset.trackId = track.id;
    tr.className = `track-row ${state.currentTrack?.id === track.id ? 'active' : ''}`;
    const timeAgo = formatTimeAgo(track.timestamp);
    const isLiked = state.likedSongs.has(track.id);

    tr.innerHTML = `
      <td class="track-col-num">${idx + 1}</td>
      <td class="track-col-title">
        <img class="track-thumb" src="${upgradeCover(track.thumbnail, 544)}" loading="lazy">
        <div class="track-info">
          <span class="track-name">${track.title}</span>
          <span class="track-artist">${renderArtistLinksHtml(track)}</span>
        </div>
      </td>
      <td class="track-col-album" style="color: var(--text-muted); font-size: 0.82rem;">${timeAgo}</td>
      <td class="track-col-duration">${track.duration || ''}</td>
      <td class="track-col-actions">
        <m3e-icon-button class="track-action-btn ${isLiked ? 'liked' : ''}" title="Like" aria-label="Like">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="${isLiked ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
        </m3e-icon-button>
        <m3e-icon-button class="track-action-btn track-menu-btn" title="More options" aria-label="More options">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M12 8c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z"/></svg>
        </m3e-icon-button>
      </td>
    `;

    bindArtistLinksInContainer(tr, track);

    tr.addEventListener('click', (e) => {
      if (e.target.closest('.track-action-btn') || e.target.closest('.clickable-artist-link')) return;
      playTrack(track, history);
    });

    const likeBtn = tr.querySelector('.track-action-btn:not(.track-menu-btn)');
    likeBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      toggleLikeSong(track);
      likeBtn.classList.toggle('liked', state.likedSongs.has(track.id));
      likeBtn.querySelector('svg').setAttribute('fill', state.likedSongs.has(track.id) ? 'currentColor' : 'none');
    });

    const menuBtn = tr.querySelector('.track-menu-btn');
    menuBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      showContextMenu(e, track);
    });

    tr.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      e.stopPropagation();
      showContextMenu(e, track);
    });

    list.appendChild(tr);
  });
}

document.getElementById('clear-history-btn')?.addEventListener('click', () => {
  localStorage.removeItem('opentune_history');
  loadHistory();
  showToast('Listening history cleared.', 'info');
});

// Stats View (Matching Android StatsScreen.kt)
function loadStats() {
  let stats = { totalPlays: 0, totalSeconds: 0, songs: {}, artists: {} };
  try {
    const raw = localStorage.getItem('opentune_stats');
    if (raw) stats = { ...stats, ...JSON.parse(raw) };
  } catch (_) {}

  const totalPlaysEl = document.getElementById('stat-total-plays');
  const totalTimeEl = document.getElementById('stat-total-time');
  const topArtistEl = document.getElementById('stat-top-artist');

  if (totalPlaysEl) totalPlaysEl.textContent = stats.totalPlays || 0;
  if (totalTimeEl) {
    const mins = Math.round((stats.totalSeconds || 0) / 60);
    if (mins >= 60) {
      totalTimeEl.textContent = `${(mins / 60).toFixed(1)}h`;
    } else {
      totalTimeEl.textContent = `${mins}m`;
    }
  }

  let topArtist = '—';
  let maxArtistCount = 0;
  for (const [artist, count] of Object.entries(stats.artists || {})) {
    if (count > maxArtistCount) {
      maxArtistCount = count;
      topArtist = artist;
    }
  }
  if (topArtistEl) topArtistEl.textContent = topArtist;

  const list = document.getElementById('stats-songs-list');
  if (!list) return;
  list.innerHTML = '';

  const songsArray = Object.values(stats.songs || {}).sort((a, b) => (b.playCount || 0) - (a.playCount || 0)).slice(0, 10);
  if (songsArray.length === 0) {
    list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No playback statistics yet. Start listening to build your insights!</td></tr>';
    return;
  }

  songsArray.forEach((track, idx) => {
    const tr = document.createElement('tr');
    tr.dataset.trackId = track.id;
    tr.className = `track-row ${state.currentTrack?.id === track.id ? 'active' : ''}`;
    const isLiked = state.likedSongs.has(track.id);

    tr.innerHTML = `
      <td class="track-col-num"><span class="rank-badge">#${idx + 1}</span></td>
      <td class="track-col-title">
        <img class="track-thumb" src="${upgradeCover(track.thumbnail, 544)}" loading="lazy">
        <div class="track-info">
          <span class="track-name">${track.title}</span>
          <span class="track-artist">${renderArtistLinksHtml(track)}</span>
        </div>
      </td>
      <td class="track-col-album"><span style="background: rgba(237, 85, 100, 0.15); color: var(--accent); padding: 3px 8px; border-radius: 9999px; font-weight: 700; font-size: 0.78rem;">${track.playCount} plays</span></td>
      <td class="track-col-duration">${track.duration || ''}</td>
      <td class="track-col-actions">
        <m3e-icon-button class="track-action-btn ${isLiked ? 'liked' : ''}" title="Like" aria-label="Like">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="${isLiked ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>
        </m3e-icon-button>
        <m3e-icon-button class="track-action-btn track-menu-btn" title="More options" aria-label="More options">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M12 8c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z"/></svg>
        </m3e-icon-button>
      </td>
    `;

    bindArtistLinksInContainer(tr, track);

    tr.addEventListener('click', (e) => {
      if (e.target.closest('.track-action-btn') || e.target.closest('.clickable-artist-link')) return;
      playTrack(track, songsArray);
    });

    const likeBtn = tr.querySelector('.track-action-btn:not(.track-menu-btn)');
    likeBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      toggleLikeSong(track);
      likeBtn.classList.toggle('liked', state.likedSongs.has(track.id));
      likeBtn.querySelector('svg').setAttribute('fill', state.likedSongs.has(track.id) ? 'currentColor' : 'none');
    });

    const menuBtn = tr.querySelector('.track-menu-btn');
    menuBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      showContextMenu(e, track);
    });

    tr.addEventListener('contextmenu', (e) => {
      e.preventDefault();
      e.stopPropagation();
      showContextMenu(e, track);
    });

    list.appendChild(tr);
  });
}

// Playlists Hub (Local + YouTube Music)
let _lastSavedLocalPlaylistsJson = null;

function getLocalPlaylists() {
  try {
    const raw = localStorage.getItem('opentune_local_playlists') || '[]';
    _lastSavedLocalPlaylistsJson = raw;
    return JSON.parse(raw);
  } catch (_) {
    return [];
  }
}

function saveLocalPlaylists(pls) {
  try {
    const serialized = JSON.stringify(pls);
    if (serialized === _lastSavedLocalPlaylistsJson) return;
    localStorage.setItem('opentune_local_playlists', serialized);
    _lastSavedLocalPlaylistsJson = serialized;
    if (typeof renderRustleSidebarPlaylists === 'function') renderRustleSidebarPlaylists();
  } catch (e) {
    console.error('Failed to save playlists to localStorage:', e);
    if (typeof showToast === 'function') {
      showToast('Storage quota exceeded while saving playlists.', 'error');
    }
  }
}

const ICON_DOWNLOAD_SVG = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z"/></svg>';
const ICON_CHECK_SVG = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg>';
const ICON_SYNC_SVG = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M12 4V1L8 5l4 4V6c3.31 0 6 2.69 6 6 0 1.01-.25 1.97-.7 2.8l1.46 1.46A7.93 7.93 0 0020 12c0-4.42-3.58-8-8-8zm0 14c-3.31 0-6-2.69-6-6 0-1.01.25-1.97.7-2.8L5.24 7.74A7.93 7.93 0 004 12c0 4.42 3.58 8 8 8v3l4-4-4-4v3z"/></svg>';
const ICON_CLOUD_SVG = '<svg class="btn-svg-icon" viewBox="0 0 24 24" fill="currentColor"><path d="M19.35 10.04A7.49 7.49 0 0012 4C9.11 4 6.6 5.64 5.35 8.04A5.994 5.994 0 000 14c0 3.31 2.69 6 6 6h13c2.76 0 5-2.24 5-5 0-2.64-2.05-4.78-4.65-4.96z"/></svg>';

let isBatchDownloading = false;
let activeProgressUnsub = null;
let cachedYtPlaylists = [];

async function startBatchDownload(title, tracks, btnEl, statusEl) {
  const pill = document.getElementById('sidebar-download-pill');
  const pillTitle = document.getElementById('sidebar-download-title');
  const pillBar = document.getElementById('sidebar-download-bar-fill');
  const pillSub = document.getElementById('sidebar-download-sub');
  const pillCancel = document.getElementById('sidebar-download-cancel');

  const hideSidebarPill = () => {
    if (pill) pill.style.display = 'none';
    if (pillBar) pillBar.style.width = '0%';
  };

  if (isBatchDownloading) {
    showToast('A download is already in progress.', 'info', 4000, {
      label: 'Stop Download',
      onClick: async () => {
        await window.api.cancelPlaylistDownload();
        isBatchDownloading = false;
        hideSidebarPill();
        showToast('Download stopped.', 'info');
      }
    });
    return;
  }

  if (typeof activeProgressUnsub === 'function') {
    activeProgressUnsub();
    activeProgressUnsub = null;
  }

  isBatchDownloading = true;
  const totalCount = Array.isArray(tracks) ? tracks.length : 0;
  const originalBtnText = btnEl ? btnEl.innerHTML : `${ICON_DOWNLOAD_SVG} Download`;
  if (btnEl) {
    btnEl.disabled = true;
    btnEl.style.opacity = '0.85';
    btnEl.innerHTML = `<span class="spinner" style="width:14px;height:14px;display:inline-block;vertical-align:middle;"></span> Downloading (0/${totalCount})...`;
  }

  if (pill) {
    pill.style.display = 'block';
    if (pillTitle) pillTitle.textContent = `Downloading ${title || 'tracks'}`;
    if (pillBar) pillBar.style.width = '4%';
    if (pillSub) pillSub.textContent = `0 / ${totalCount} tracks`;
  }

  const cancelDownload = async () => {
    await window.api.cancelPlaylistDownload();
    isBatchDownloading = false;
    hideSidebarPill();
    if (statusEl) statusEl.textContent = 'Download cancelled.';
    if (btnEl) {
      btnEl.disabled = false;
      btnEl.style.opacity = '1';
      btnEl.innerHTML = originalBtnText;
    }
    showToast('Download cancelled.', 'info');
  };

  if (pillCancel) pillCancel.onclick = cancelDownload;

  const bindCancel = () => {
    document.getElementById('btn-cancel-active-download')?.addEventListener('click', cancelDownload);
  };

  if (statusEl) {
    statusEl.style.display = 'inline-flex';
    statusEl.innerHTML = `<span>Starting download...</span> <button id="btn-cancel-active-download" class="btn-cancel-download" type="button">Cancel</button>`;
    bindCancel();
  }

  activeProgressUnsub = window.api.onDownloadProgress((data) => {
    if (!isBatchDownloading) return;
    if (data.trackSucceeded && data.trackId) {
      const doneTrack = Array.isArray(tracks) ? tracks.find(t => t && (t.id === data.trackId || t.videoId === data.trackId)) : null;
      persistDownloadedTrack(doneTrack || { id: data.trackId, title: data.trackTitle }, data);
    }
    const pct = data.total > 0 ? Math.min(100, Math.round((data.downloadedCount / data.total) * 100)) : 0;
    if (btnEl) {
      btnEl.innerHTML = `<span class="spinner" style="width:14px;height:14px;display:inline-block;vertical-align:middle;"></span> Downloading (${data.downloadedCount}/${data.total})...`;
    }
    if (statusEl) {
      statusEl.innerHTML = `<span>Downloading <strong>${escapeHtmlSafe(data.trackTitle)}</strong> (${data.downloadedCount}/${data.total})</span> <button id="btn-cancel-active-download" class="btn-cancel-download" type="button">Cancel</button>`;
      bindCancel();
    }
    if (pill) {
      if (pillTitle) pillTitle.textContent = data.trackTitle || `Downloading ${title || ''}`;
      if (pillBar) pillBar.style.width = `${pct}%`;
      if (pillSub) pillSub.textContent = `${data.downloadedCount} / ${data.total} (${pct}%)`;
    }
  });

  try {
    const res = await window.api.downloadPlaylist({
      title,
      tracks,
      downloadDir: settings.downloadPath || ''
    });
    if (typeof activeProgressUnsub === 'function') {
      activeProgressUnsub();
      activeProgressUnsub = null;
    }
    isBatchDownloading = false;
    hideSidebarPill();
    if (btnEl) {
      btnEl.disabled = false;
      btnEl.style.opacity = '1';
    }

    if (res.success) {
      if (btnEl) btnEl.innerHTML = `${ICON_CHECK_SVG} Downloaded (${res.count})`;
      if (statusEl) {
        const failNote = res.failedCount > 0 ? ` (${res.failedCount} skipped)` : '';
        statusEl.innerHTML = `${ICON_CHECK_SVG} Saved ${res.count} tracks${failNote} <a href="#" id="open-dl-folder-link" style="color:var(--accent); text-decoration:underline; font-weight:600; margin-left:6px;">Open Folder</a>`;
        document.getElementById('open-dl-folder-link')?.addEventListener('click', (e) => {
          e.preventDefault();
          window.api.openDownloadFolder(res.folderPath);
        });
      }
      showToast(`Saved ${res.count} tracks to "${title}"`, 'success', 5500, {
        label: 'Open Folder',
        onClick: () => window.api.openDownloadFolder(res.folderPath)
      });
    } else if (res.aborted) {
      if (btnEl) btnEl.innerHTML = originalBtnText;
      if (statusEl) statusEl.textContent = 'Download stopped.';
    } else {
      if (btnEl) btnEl.innerHTML = originalBtnText;
      if (statusEl) statusEl.textContent = `Download error: ${res.error || 'Could not download playlist'}`;
      showToast(`Download error: ${res.error || 'Could not complete batch download'}`, 'error');
    }
  } catch (err) {
    if (typeof activeProgressUnsub === 'function') {
      activeProgressUnsub();
      activeProgressUnsub = null;
    }
    isBatchDownloading = false;
    hideSidebarPill();
    if (btnEl) {
      btnEl.disabled = false;
      btnEl.style.opacity = '1';
      btnEl.innerHTML = originalBtnText;
    }
    if (statusEl) statusEl.textContent = `Download error: ${err.message}`;
    showToast(`Download error: ${err.message}`, 'error');
  }
}

async function importYtPlaylistDirect(ytPlaylistId, triggerBtn = null, navigateAfter = false, preloadedPl = null) {
  const cleanId = String(ytPlaylistId || '').replace(/^VL/, '').trim();
  if (!cleanId) return null;

  const existingPls = getLocalPlaylists();
  const already = existingPls.find(p => p.remoteId === cleanId);
  if (already) {
    if (navigateAfter) openPlaylistDetail(already, true);
    return already;
  }

  const prevHtml = triggerBtn ? triggerBtn.innerHTML : '';
  if (triggerBtn) {
    triggerBtn.disabled = true;
    triggerBtn.innerHTML = '<span class="spinner" style="width:13px;height:13px;display:inline-block;"></span> Importing...';
  }

  try {
    const pl = preloadedPl || await window.api.getPlaylist(cleanId);
    const tracks = Array.isArray(pl?.tracks) ? pl.tracks : [];
    const newPl = {
      id: `yt_${cleanId}_${Date.now()}`,
      remoteId: cleanId,
      autoSync: true,
      lastSyncedAt: Date.now(),
      syncedIds: tracks.map(t => t.id),
      title: pl?.title || 'YouTube Music Playlist',
      description: pl?.description || `Synced with YouTube Music (${pl?.author || 'YouTube Music'})`,
      thumbnail: pl?.thumbnail || (tracks[0]?.thumbnail || 'assets/icon.png'),
      tracks,
      author: pl?.author || 'YouTube Music',
      isImported: true,
      createdAt: Date.now()
    };

    const pls = getLocalPlaylists();
    pls.unshift(newPl);
    saveLocalPlaylists(pls);

    if (triggerBtn) {
      triggerBtn.disabled = false;
      triggerBtn.classList.add('imported');
      triggerBtn.innerHTML = `${ICON_CHECK_SVG} Synced in OpenTune`;
    }

    if (navigateAfter) {
      openPlaylistDetail(newPl, true);
    } else {
      loadPlaylists();
    }
    return newPl;
  } catch (err) {
    if (triggerBtn) {
      triggerBtn.disabled = false;
      triggerBtn.innerHTML = prevHtml;
    }
    console.error('Direct YT playlist import failed:', err.message);
    return null;
  }
}

async function pushPlaylistToYtMusic(localPlId, triggerBtn = null) {
  const pls = getLocalPlaylists();
  const pl = pls.find(p => p.id === localPlId);
  if (!pl) return;

  const prevHtml = triggerBtn ? triggerBtn.innerHTML : '';
  if (triggerBtn) {
    triggerBtn.disabled = true;
    triggerBtn.innerHTML = '<span class="spinner" style="width:13px;height:13px;display:inline-block;"></span> Pushing...';
  }

  try {
    const videoIds = (pl.tracks || []).map(t => t.id).filter(Boolean);
    const res = await window.api.createYtPlaylist({
      title: pl.title,
      videoIds,
      privacyStatus: 'PRIVATE',
      description: pl.description || 'Synced from OpenTune Desktop'
    });
    if (!res?.success || !res.playlistId) {
      throw new Error(res?.error || 'Could not create YouTube Music playlist');
    }
    pl.remoteId = res.playlistId;
    pl.autoSync = true;
    pl.lastSyncedAt = Date.now();
    pl.syncedIds = [...videoIds];
    saveLocalPlaylists(pls);

    if (state.activePlaylistId === pl.id) {
      openPlaylistDetail(pl, true);
    }
    await syncLibrary();
  } catch (err) {
    if (triggerBtn) {
      triggerBtn.disabled = false;
      triggerBtn.innerHTML = prevHtml;
    }
    alert(`Could not sync to YouTube Music: ${err.message}\n\nMake sure you are signed in to your Google / YouTube account in Settings.`);
  }
}

let isSyncingPlaylistLock = new Set();

async function syncLinkedPlaylist(localPlId, { quiet = true, forceRefresh = true } = {}) {
  const pls = getLocalPlaylists();
  const pl = pls.find(p => p.id === localPlId);
  if (!pl || !pl.remoteId || pl.autoSync === false) return false;
  if (isSyncingPlaylistLock.has(localPlId)) return false;
  isSyncingPlaylistLock.add(localPlId);

  try {
    const remote = await window.api.getPlaylist(pl.remoteId, { forceRefresh });
    if (!remote || !Array.isArray(remote.tracks)) return false;

    // Re-read latest local playlists after async fetch so tracks added while getPlaylist() was in-flight are never overwritten
    const freshPls = getLocalPlaylists();
    const freshPl = freshPls.find(p => p.id === localPlId);
    if (!freshPl) return false;

    const localTracks = freshPl.tracks || [];
    const remoteTracks = remote.tracks;
    const remoteMap = new Map(remoteTracks.map(t => [t.id, t]));
    const remoteIdSet = new Set(remoteTracks.map(t => t.id));
    const baselineIds = new Set(freshPl.syncedIds || remoteTracks.map(t => t.id));

    // Ignore corrupted offline_* synthetic IDs if a previous disk-scan polluted localTracks
    const validLocalTracks = localTracks.filter(t => t && t.id && !String(t.id).startsWith('offline_'));

    // 1. Offline / un-synced local additions -> push to YT Music
    const nowTs = Date.now();
    const addedOfflineIds = [...new Set(
      validLocalTracks
        .filter(t => !remoteIdSet.has(t.id) && (!baselineIds.has(t.id) || (t.addedAt && (nowTs - t.addedAt) < 120000)))
        .map(t => t.id)
    )];
    const pushedAddSet = new Set();
    if (addedOfflineIds.length > 0) {
      try {
        const addRes = await window.api.addToYtPlaylist({ playlistId: freshPl.remoteId, videoIds: addedOfflineIds });
        if (addRes?.success !== false) {
          for (const id of addedOfflineIds) pushedAddSet.add(id);
        } else if (!quiet && typeof showToast === 'function') {
          showToast(addRes?.error || 'Could not sync added songs to YouTube Music', 'error');
        }
      } catch (e) {
        if (!quiet) console.warn('Push offline adds notice:', e.message);
      }
    }

    // 2. Explicit offline local removals -> push ONLY user-initiated removals to YT Music
    // Never infer mass deletions by diffing localTracks vs baselineIds (prevents wiping remote playlists if local data is corrupted/empty).
    const pendingRemovals = Array.isArray(freshPl.pendingRemoteRemovals) ? freshPl.pendingRemoteRemovals : [];
    const removedOfflineItems = pendingRemovals.filter(r => r && r.id && remoteIdSet.has(r.id));
    const removedOfflineIds = removedOfflineItems.map(r => r.id);
    let activeRemovedIds = removedOfflineIds;
    if (removedOfflineIds.length > 0) {
      const setIds = removedOfflineItems.map(r => r.setVideoId || remoteMap.get(r.id)?.setVideoId).filter(Boolean);
      try {
        const rmRes = await window.api.removeFromYtPlaylist({ playlistId: freshPl.remoteId, videoIds: removedOfflineIds, setVideoIds: setIds });
        if (rmRes?.success !== false) {
          const clearedSet = new Set(removedOfflineIds);
          freshPl.pendingRemoteRemovals = pendingRemovals.filter(r => !clearedSet.has(r?.id));
        } else if (forceRefresh) {
          // On explicit Refresh, don't let un-removable stale pending removals hide live remote tracks
          freshPl.pendingRemoteRemovals = [];
          activeRemovedIds = [];
        }
      } catch (e) {
        if (!quiet) console.warn('Push offline removals notice:', e.message);
        if (forceRefresh) {
          freshPl.pendingRemoteRemovals = [];
          activeRemovedIds = [];
        }
      }
    } else if (pendingRemovals.length > 0) {
      // Clean up pending removals that are already gone on remote
      freshPl.pendingRemoteRemovals = pendingRemovals.filter(r => r && r.id && remoteIdSet.has(r.id));
    }

    // 3. Reconcile merged local list: keep local items unless removed on remote (was in baseline, now missing in remote)
    // Protect recently added tracks (< 2 min) from YouTube eventual-consistency lag
    const removedSet = new Set(activeRemovedIds);
    let merged = validLocalTracks.filter(t => {
      if (removedSet.has(t.id)) return false;
      const isRecentlyAdded = t.addedAt && (nowTs - t.addedAt) < 120000;
      if (isRecentlyAdded || pushedAddSet.has(t.id)) return true;
      return !(baselineIds.has(t.id) && !remoteIdSet.has(t.id) && !addedOfflineIds.includes(t.id));
    });
    // Update setVideoIds & append tracks added remotely on YT Music (preserve duplicate tracks by remote occurrence count)
    const mergedKeys = new Set(merged.map(t => (t.setVideoId ? `${t.id}::${t.setVideoId}` : null)).filter(Boolean));
    const mergedIdCounts = new Map();
    for (const t of merged) {
      mergedIdCounts.set(t.id, (mergedIdCounts.get(t.id) || 0) + 1);
    }
    const remoteIdCounts = new Map();
    for (const rt of remoteTracks) {
      remoteIdCounts.set(rt.id, (remoteIdCounts.get(rt.id) || 0) + 1);
    }
    merged = merged.map(t => remoteMap.get(t.id) ? { ...t, setVideoId: t.setVideoId || remoteMap.get(t.id).setVideoId } : t);
    for (const rt of remoteTracks) {
      if (removedSet.has(rt.id)) continue;
      if (rt.setVideoId) {
        const rtKey = `${rt.id}::${rt.setVideoId}`;
        if (!mergedKeys.has(rtKey)) {
          merged.push(rt);
          mergedKeys.add(rtKey);
          mergedIdCounts.set(rt.id, (mergedIdCounts.get(rt.id) || 0) + 1);
        }
      } else {
        const curCount = mergedIdCounts.get(rt.id) || 0;
        const targetCount = remoteIdCounts.get(rt.id) || 0;
        if (curCount < targetCount) {
          merged.push(rt);
          mergedIdCounts.set(rt.id, curCount + 1);
        }
      }
    }

    // 4. Automatically deduplicate playlist tracks (keep richer metadata copy, remove extra copies remotely too)
    const { uniqueTracks: dedupedMerged, removedTracks: dupRemoved } = dedupePlaylistTracks(merged);
    if (dupRemoved.length > 0) {
      merged = dedupedMerged;
      const dupSetIds = dupRemoved
        .filter(t => !(t.addedAt && (nowTs - t.addedAt) < 120000))
        .map(t => t.setVideoId)
        .filter(Boolean);
      if (dupSetIds.length > 0) {
        try {
          console.info('[Sync] Removing duplicate setVideoIds:', dupSetIds);
          await window.api.removeFromYtPlaylist({ playlistId: freshPl.remoteId, videoIds: [], setVideoIds: dupSetIds });
        } catch (_) {}
      }
    }

    const changed = merged.length !== localTracks.length ||
      merged.some((t, idx) => localTracks[idx]?.id !== t.id || (t.setVideoId && localTracks[idx]?.setVideoId !== t.setVideoId));

    freshPl.tracks = merged;
    if (remote.title && remote.title !== 'Untitled Playlist') freshPl.title = remote.title;
    if (remote.thumbnail && !remote.thumbnail.includes('assets/icon.png')) {
      freshPl.thumbnail = remote.thumbnail;
    } else if ((!freshPl.thumbnail || freshPl.thumbnail.includes('assets/icon.png')) && merged[0]?.thumbnail) {
      freshPl.thumbnail = merged[0].thumbnail;
    }
    // Only record IDs confirmed on remote (or just pushed) in syncedIds so un-pushed local tracks are never treated as remotely deleted
    freshPl.syncedIds = merged.map(t => t.id).filter(id => remoteIdSet.has(id) || pushedAddSet.has(id));
    freshPl.lastSyncedAt = Date.now();
    saveLocalPlaylists(freshPls);

    if (changed && state.activePlaylistId === freshPl.id && document.getElementById('view-playlist-detail')?.classList.contains('active')) {
      openPlaylistDetail(freshPl, true, true);
    }
    return changed;
  } catch (e) {
    if (!quiet) console.warn('Sync linked playlist notice:', e.message);
    return false;
  } finally {
    isSyncingPlaylistLock.delete(localPlId);
  }
}

async function removeTrackFromLocalPlaylist(localPlId, track) {
  const pls = getLocalPlaylists();
  const pl = pls.find(p => p.id === localPlId);
  if (!pl) return;

  if (track?.setVideoId) {
    pl.tracks = (pl.tracks || []).filter(t => t.setVideoId !== track.setVideoId);
  } else {
    let removedOne = false;
    pl.tracks = (pl.tracks || []).filter(t => {
      if (!removedOne && t.id === track.id) {
        removedOne = true;
        return false;
      }
      return true;
    });
  }
  pl.syncedIds = (pl.tracks || []).map(t => t.id);
  if (pl.remoteId && pl.autoSync !== false && track?.id && !String(track.id).startsWith('offline_')) {
    pl.pendingRemoteRemovals = Array.isArray(pl.pendingRemoteRemovals) ? pl.pendingRemoteRemovals : [];
    if (!pl.pendingRemoteRemovals.some(r => r.id === track.id)) {
      pl.pendingRemoteRemovals.push({ id: track.id, setVideoId: track.setVideoId || '' });
    }
  }
  saveLocalPlaylists(pls);

  if (state.activePlaylistId === pl.id) {
    openPlaylistDetail(pl, true, true);
  }

  if (pl.remoteId && pl.autoSync !== false) {
    try {
      const rmRes = await window.api.removeFromYtPlaylist({
        playlistId: pl.remoteId,
        videoIds: [track.id],
        setVideoIds: track.setVideoId ? [track.setVideoId] : []
      });
      if (rmRes?.success !== false) {
        const latestPls = getLocalPlaylists();
        const latestPl = latestPls.find(p => p.id === localPlId);
        if (latestPl && Array.isArray(latestPl.pendingRemoteRemovals)) {
          latestPl.pendingRemoteRemovals = latestPl.pendingRemoteRemovals.filter(r => r.id !== track.id);
          saveLocalPlaylists(latestPls);
        }
      }
    } catch (e) {
      console.warn('Real-time remote track removal notice:', e.message);
    }
  }
}

function renderPlaylistsSections(localPls, ytPlaylists) {
  const ytSection = document.getElementById('yt-playlists-section');
  const ytGrid = document.getElementById('yt-playlists-grid');
  const localSection = document.getElementById('local-playlists-section');
  const localHeading = document.getElementById('local-playlists-heading');
  const container = document.getElementById('playlists-grid');
  if (!container) return;

  if (localSection) localSection.style.display = 'none';
  if (localHeading) localHeading.style.display = 'none';
  container.innerHTML = '';

  if (ytSection && ytGrid) {
    if (ytPlaylists.length > 0) {
      ytSection.style.display = 'block';
      ytGrid.innerHTML = '';

      ytPlaylists.forEach(pl => {
        const card = document.createElement('div');
        card.className = 'music-card';
        card.innerHTML = `
          <div class="card-img-wrapper">
            <img class="card-img" src="${upgradeCover(pl.thumbnail, 544)}">
            <span class="card-type-badge">YT MUSIC</span>
            <div class="card-play-overlay">
              <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
            </div>
          </div>
          <div class="card-title">${pl.title}</div>
          <div class="card-subtitle">${pl.itemCount || pl.author || 'YouTube Music'}</div>
        `;
        card.addEventListener('click', () => {
          openOnlinePlaylist(pl.id);
        });
        ytGrid.appendChild(card);
      });
    } else {
      ytSection.style.display = 'block';
      ytGrid.innerHTML = '<p style="color: var(--text-muted); grid-column: 1 / -1;">No playlists yet. Sign in with Google in Settings to see and manage your YouTube Music playlists.</p>';
    }
  }
  return;

  container.innerHTML = '';
  if (localPls.length === 0 && ytPlaylists.length === 0) {
    container.innerHTML = '<p style="color: var(--text-muted); grid-column: 1 / -1;">No playlists yet. Click "+ Create Playlist" to start your first playlist, or sign in with Google in Settings to see and import your YouTube Music playlists.</p>';
    return;
  }

  if (localPls.length === 0) {
    container.innerHTML = '<p style="color: var(--text-muted); grid-column: 1 / -1;">Click "Import to OpenTune" on any YouTube Music playlist above or create a new local playlist.</p>';
    return;
  }

  localPls.forEach(pl => {
    const isSynced = Boolean(pl.remoteId && pl.autoSync !== false);
    const card = document.createElement('div');
    card.className = 'music-card';
    card._ctxCollection = { type: 'playlist', item: { ...pl, isLocal: true } };
    card.innerHTML = `
      <div class="card-img-wrapper">
        <img class="card-img" src="${upgradeCover(pl.thumbnail, 544)}">
        ${isSynced ? `<span class="card-type-badge" style="color:#6ee7a0;">${ICON_SYNC_SVG} SYNCED</span>` : ''}
        <button type="button" class="playlist-card-delete-btn" title="Delete Playlist" aria-label="Delete Playlist">
          <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor"><path d="M6 19c0 1.1.9 2 2 2h8c1.1 0 2-.9 2-2V7H6v12zM19 4h-3.5l-1-1h-5l-1 1H5v2h14V4z"/></svg>
        </button>
        <div class="card-play-overlay">
          <svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg>
        </div>
      </div>
      <div class="card-title">${escapeHtmlSafe(pl.title || 'Untitled Playlist')}</div>
      <div class="card-subtitle">${pl.tracks?.length || 0} tracks • ${isSynced ? '2-Way Cloud Sync' : 'Local'}</div>
    `;
    const delBtn = card.querySelector('.playlist-card-delete-btn');
    if (delBtn) {
      delBtn.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        if (confirm(`Delete playlist "${pl.title}" from OpenTune?`)) {
          const remaining = deleteLocalPlaylistEntry(pl);
          renderPlaylistsSections(remaining, cachedYtPlaylists);
          showToast(`Deleted "${pl.title}"`, 'info');
        }
      });
    }
    card.addEventListener('click', (e) => {
      if (e.target.closest('.playlist-card-delete-btn')) return;
      openPlaylistDetail(pl, true);
    });
    container.appendChild(card);
  });
  if (typeof renderRustleSidebarPlaylists === 'function') renderRustleSidebarPlaylists();
}

function renderRustleSidebarPlaylists() {
  const listEl = document.getElementById('rustle-sidebar-playlist-items');
  if (!listEl) return;
  const localPls = getLocalPlaylists();
  const seenRemoteIds = new Set(localPls.map(p => p.remoteId).filter(Boolean));
  const ytPls = (Array.isArray(cachedYtPlaylists) ? cachedYtPlaylists : []).filter(p => p && p.id && !seenRemoteIds.has(String(p.id).replace(/^VL/, '')));
  const combined = [
    ...localPls.map(pl => ({ pl, isLocal: true })),
    ...ytPls.map(pl => ({ pl, isLocal: false }))
  ];
  listEl.innerHTML = '';
  if (combined.length === 0) {
    const empty = document.createElement('div');
    empty.className = 'rustle-sidebar-pl-empty';
    empty.textContent = 'No playlists yet';
    listEl.appendChild(empty);
    return;
  }
  combined.slice(0, 24).forEach(({ pl, isLocal }) => {
    const row = document.createElement('button');
    row.type = 'button';
    row.className = 'rustle-sidebar-pl-item';
    row.title = pl.title || 'Playlist';
    const img = document.createElement('img');
    img.src = upgradeCover(pl.thumbnail || 'assets/icon.png', 120);
    img.alt = '';
    img.loading = 'lazy';
    const label = document.createElement('span');
    label.textContent = pl.title || 'Untitled Playlist';
    row.append(img, label);
    row.addEventListener('click', () => {
      if (isLocal) openPlaylistDetail(pl, true);
      else openOnlinePlaylist(pl.id);
    });
    listEl.appendChild(row);
  });
}

document.getElementById('rustle-sidebar-add-playlist')?.addEventListener('click', () => {
  const modal = document.getElementById('create-playlist-modal');
  if (modal) openAppDialog(modal);
});

document.getElementById('rustle-sidebar-pl-toggle')?.addEventListener('click', (e) => {
  const wrap = document.getElementById('rustle-sidebar-playlists');
  if (wrap) wrap.classList.toggle('collapsed');
  e.currentTarget?.classList.toggle('collapsed', wrap?.classList.contains('collapsed'));
});

document.getElementById('rustle-sidebar-search-btn')?.addEventListener('click', () => {
  navigateTo('search');
  setTimeout(() => {
    searchInput?.focus();
    searchInput?.select();
  }, 40);
});

setTimeout(async () => {
  try {
    if (typeof window.api?.scanDownloadedPlaylists === 'function') {
      const scanned = await window.api.scanDownloadedPlaylists();
      if (Array.isArray(scanned) && scanned.length > 0) {
        const deletedKeys = getDeletedPlaylistKeys();
        const localPls = getLocalPlaylists();
        let changed = false;
        for (const pl of scanned) {
          const dirKey = pl.title ? `dir:${String(pl.title).trim().toLowerCase()}` : '';
          if (deletedKeys.has(String(pl.id)) || (dirKey && deletedKeys.has(dirKey))) {
            continue;
          }
          const exists = localPls.some(p => p.id === pl.id || (p.title || '').toLowerCase() === (pl.title || '').toLowerCase());
          if (!exists) {
            localPls.push(pl);
            changed = true;
          }
        }
        if (changed) saveLocalPlaylists(localPls);
        else renderRustleSidebarPlaylists();
      }
    }
  } catch (_) {}
}, 450);

function getDeletedPlaylistKeys() {
  try {
    const arr = JSON.parse(localStorage.getItem('opentune_deleted_playlist_keys') || '[]');
    return new Set(Array.isArray(arr) ? arr : []);
  } catch (_) {
    return new Set();
  }
}

function markPlaylistDeleted(pl) {
  if (!pl) return;
  const set = getDeletedPlaylistKeys();
  if (pl.id) set.add(String(pl.id));
  if (pl.title) {
    set.add(`dir:${String(pl.title).trim().toLowerCase()}`);
  }
  try {
    localStorage.setItem('opentune_deleted_playlist_keys', JSON.stringify(Array.from(set)));
  } catch (_) {}
  try {
    window.api?.markPlaylistDeleted?.({ id: pl.id, title: pl.title });
  } catch (_) {}
}

function deleteLocalPlaylistEntry(pl) {
  markPlaylistDeleted(pl);
  const remaining = getLocalPlaylists().filter(p => p.id !== pl.id);
  saveLocalPlaylists(remaining);
  return remaining;
}

async function loadPlaylists({ skipDiskScan = false, ytPlaylistsOverride = null } = {}) {
  const container = document.getElementById('playlists-grid');
  if (!container) return;
  const deletedKeys = getDeletedPlaylistKeys();

  if (!skipDiskScan) {
    // 1. Automatically discover downloaded playlists from disk and merge into local playlists
    try {
      if (typeof window.api?.scanDownloadedPlaylists === 'function') {
        const scanned = await window.api.scanDownloadedPlaylists();
        if (Array.isArray(scanned) && scanned.length > 0) {
          const localPls = getLocalPlaylists();
          let changed = false;
          for (const pl of scanned) {
            const dirKey = pl.title ? `dir:${String(pl.title).trim().toLowerCase()}` : '';
            if (deletedKeys.has(String(pl.id)) || (dirKey && deletedKeys.has(dirKey))) {
              continue;
            }
            const idx = localPls.findIndex(p => p.id === pl.id || p.title.toLowerCase() === pl.title.toLowerCase());
            if (idx >= 0) {
              const targetPl = localPls[idx];
              // NEVER overwrite a cloud-synced or imported playlist's tracks/cover with a folder scan!
              if (targetPl.remoteId || targetPl.isImported || !String(targetPl.id || '').startsWith('local_dir_')) {
                // Safely enrich matching existing tracks with offline file paths without altering IDs/titles/artists/cover
                const scannedById = new Map((pl.tracks || []).map(t => [t.id, t]));
                const scannedByArtistTitle = new Map((pl.tracks || []).map(t => [
                  `${cleanArtistName(t.artist || '').toLowerCase()}::${String(t.title || '').trim().toLowerCase()}`,
                  t
                ]));
                for (const lt of (targetPl.tracks || [])) {
                  const match = scannedById.get(lt.id) ||
                    scannedByArtistTitle.get(`${cleanArtistName(lt.artist || '').toLowerCase()}::${String(lt.title || '').trim().toLowerCase()}`);
                  if (match) {
                    if (!lt.localFilePath && match.localFilePath) {
                      lt.localFilePath = match.localFilePath;
                      lt.isDownloaded = true;
                      changed = true;
                    }
                    if (!lt.localThumbnail && match.localThumbnail) {
                      lt.localThumbnail = match.localThumbnail;
                      changed = true;
                    }
                  }
                }
              } else {
                const prevTracks = targetPl.tracks || [];
                if (prevTracks.length !== pl.tracks.length || prevTracks[0]?.id !== pl.tracks[0]?.id) {
                  targetPl.tracks = pl.tracks;
                  targetPl.trackCount = pl.tracks.length;
                  if (pl.thumbnail && pl.thumbnail !== 'assets/icon.png') {
                    targetPl.thumbnail = pl.thumbnail;
                  }
                  changed = true;
                }
              }
            } else {
              localPls.unshift(pl);
              changed = true;
            }
          }
          if (changed) saveLocalPlaylists(localPls);
        }
      }
    } catch (_) {}

    // 2. Automatically discover cached songs from disk and expose "Offline Cached Music" playlist
    try {
      if (!deletedKeys.has('offline_cached_music_playlist') && typeof window.api?.getCachedTracks === 'function') {
        const cachedTracks = await window.api.getCachedTracks();
        if (Array.isArray(cachedTracks) && cachedTracks.length > 0) {
          const localPls = getLocalPlaylists();
          const cachePlIdx = localPls.findIndex(p => p.id === 'offline_cached_music_playlist');
          const prevCache = cachePlIdx >= 0 ? localPls[cachePlIdx] : null;
          const prevList = prevCache?.tracks || [];
          const nextThumb = cachedTracks[0].localThumbnail || cachedTracks[0].thumbnail || 'assets/icon.png';
          const isUnchanged = prevCache &&
            prevList.length === cachedTracks.length &&
            prevList[0]?.id === cachedTracks[0]?.id &&
            prevList[prevList.length - 1]?.id === cachedTracks[cachedTracks.length - 1]?.id &&
            prevCache.thumbnail === nextThumb;

          if (!isUnchanged) {
            const cachePl = {
              id: 'offline_cached_music_playlist',
              title: 'Offline Cached Music',
              author: 'OpenTune Disk Cache',
              trackCount: cachedTracks.length,
              tracks: cachedTracks,
              thumbnail: nextThumb,
              isLocal: true,
              isCached: true
            };
            if (cachePlIdx >= 0) {
              localPls[cachePlIdx] = cachePl;
            } else {
              localPls.unshift(cachePl);
            }
            saveLocalPlaylists(localPls);
          }
        }
      }
    } catch (_) {}
  }

  const playlistsViewActive = document.getElementById('view-playlists')?.classList.contains('active');
  const localPls = getLocalPlaylists();
  if (playlistsViewActive) {
    if (cachedYtPlaylists.length > 0) {
      renderPlaylistsSections(localPls, cachedYtPlaylists);
    } else if (localPls.length === 0) {
      container.innerHTML = '<div class="spinner"></div>';
    } else {
      renderPlaylistsSections(localPls, cachedYtPlaylists);
    }
  }

  let ytPlaylists = Array.isArray(ytPlaylistsOverride) ? ytPlaylistsOverride : cachedYtPlaylists;
  if (!Array.isArray(ytPlaylistsOverride)) {
    if (navigator.onLine) {
      try {
        const lib = await getSharedLibrary();
        if (Array.isArray(lib?.playlists)) {
          ytPlaylists = lib.playlists;
          cachedYtPlaylists = ytPlaylists;
          try { localStorage.setItem('opentune_cached_yt_playlists', JSON.stringify(ytPlaylists)); } catch (_) {}
        }
      } catch (_) {}
    } else {
      try {
        ytPlaylists = JSON.parse(localStorage.getItem('opentune_cached_yt_playlists') || '[]');
        cachedYtPlaylists = ytPlaylists;
      } catch (_) {}
    }
  } else {
    cachedYtPlaylists = ytPlaylistsOverride;
    try { localStorage.setItem('opentune_cached_yt_playlists', JSON.stringify(ytPlaylistsOverride)); } catch (_) {}
  }

  if (playlistsViewActive || !skipDiskScan) {
    renderPlaylistsSections(getLocalPlaylists(), ytPlaylists);
  }
}

async function removeTracksFromActivePlaylist(tracksToRemove) {
  const list = (Array.isArray(tracksToRemove) ? tracksToRemove : [tracksToRemove]).filter(t => t && t.id);
  if (!state.activePlaylistId || list.length === 0) return;

  if (state.isCurrentPlaylistLocal) {
    for (const tr of list) {
      await removeTrackFromLocalPlaylist(state.activePlaylistId, tr);
    }
    return;
  }

  const removeIds = new Set(list.map(t => t.id));
  const setVideoIds = list.map(t => t.setVideoId).filter(Boolean);
  try {
    if (typeof window.api?.removeFromYtPlaylist === 'function') {
      const res = await window.api.removeFromYtPlaylist({
        playlistId: String(state.activePlaylistId).replace(/^VL/, ''),
        videoIds: Array.from(removeIds),
        setVideoIds: setVideoIds.length > 0 ? setVideoIds : undefined
      });
      if (res && res.success === false) {
        showToast(res.error || 'Could not remove from YouTube Music playlist', 'error');
        return;
      }
    }
    const removeSetIds = new Set(setVideoIds);
    const remainingCounts = new Map();
    for (const tr of list) {
      if (!tr.setVideoId) {
        remainingCounts.set(tr.id, (remainingCounts.get(tr.id) || 0) + 1);
      }
    }
    state.currentPlaylistTracks = (state.currentPlaylistTracks || []).filter(t => {
      if (t.setVideoId && removeSetIds.has(t.setVideoId)) return false;
      const rem = remainingCounts.get(t.id) || 0;
      if (rem > 0) {
        remainingCounts.set(t.id, rem - 1);
        return false;
      }
      return true;
    });
    filterCurrentPlaylist(true);
    showToast(
      list.length === 1 ? `Removed "${list[0].title}" from playlist` : `Removed ${list.length} songs from playlist`,
      'info'
    );
  } catch (err) {
    showToast(err?.message || 'Failed to remove song from playlist', 'error');
  }
}

function renderPlaylistTrackList(tracks, isLocal, totalCount = null) {
  const list = document.getElementById('detail-playlist-tracks-list');
  if (!list) return;
  list.innerHTML = '';

  const total = totalCount !== null ? totalCount : (state.currentPlaylistTracks ? state.currentPlaylistTracks.length : 0);

  if (!tracks || tracks.length === 0) {
    if (total === 0) {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No tracks in this playlist yet. Click "•••" on any song to add it!</td></tr>';
    } else {
      list.innerHTML = '<tr><td colspan="5" style="text-align:center; padding: 40px; color: var(--text-muted);">No tracks found matching your filter search.</td></tr>';
    }
    return;
  }

  const fragment = document.createDocumentFragment();
  const allTracks = state.currentPlaylistTracks || tracks;
  tracks.forEach((track, idx) => {
    const originalIdx = allTracks.indexOf(track);
    const displayNumber = originalIdx >= 0 ? originalIdx + 1 : idx + 1;
    const row = createTrackRow(track, displayNumber, allTracks);
    if (state.activePlaylistId) {
      const actCell = row.querySelector('.track-col-actions');
      if (actCell) {
        const rmBtn = document.createElement('button');
        rmBtn.className = 'track-action-btn remove-from-pl-btn';
        rmBtn.title = 'Remove from playlist';
        rmBtn.innerHTML = '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>';
        rmBtn.addEventListener('click', (ev) => {
          ev.stopPropagation();
          removeTracksFromActivePlaylist([track]);
        });
        actCell.prepend(rmBtn);
      }
    }
    fragment.appendChild(row);
  });
  list.appendChild(fragment);
}

const trackSortStatsMemory = new Map();

function parseTrackMetricNumber(val) {
  if (typeof val === 'number' && Number.isFinite(val)) return val;
  const s = String(val || '').toLowerCase().replace(/,/g, '').trim();
  if (!s) return 0;
  const m = s.match(/([\d.]+)\s*([kmb])?/);
  if (!m) return 0;
  const num = parseFloat(m[1]);
  if (!Number.isFinite(num)) return 0;
  const suf = m[2];
  if (suf === 'b') return Math.round(num * 1e9);
  if (suf === 'm') return Math.round(num * 1e6);
  if (suf === 'k') return Math.round(num * 1e3);
  return Math.round(num);
}

function getTrackSortMetrics(track) {
  if (!track?.id) return { views: 0, likes: 0, releaseTs: 0 };
  let mem = trackSortStatsMemory.get(track.id);
  if (!mem) {
    try {
      const raw = localStorage.getItem('opentune_track_stats_' + track.id);
      if (raw) mem = JSON.parse(raw);
    } catch (_) {}
  }
  const views = parseTrackMetricNumber(mem?.views ?? track.views ?? track.plays);
  const likes = parseTrackMetricNumber(mem?.likes ?? track.likes);
  const dateStr = mem?.uploadDate || track.uploadDate || track.releaseDate || track.publishedAt || '';
  let releaseTs = 0;
  if (dateStr) {
    const parsed = Date.parse(dateStr);
    if (Number.isFinite(parsed)) releaseTs = parsed;
  }
  if (!releaseTs && (mem?.year || track.year)) {
    const yr = parseInt(String(mem?.year || track.year).match(/\d{4}/)?.[0] || '', 10);
    if (yr >= 1900 && yr <= 2100) releaseTs = Date.UTC(yr, 0, 1);
  }
  if (!releaseTs && track.addedAt) {
    releaseTs = Number(track.addedAt) || 0;
  }
  return { views, likes, releaseTs };
}

function sortTracksByMode(tracks, sortMode = 'default') {
  if (!Array.isArray(tracks) || tracks.length <= 1 || !sortMode || sortMode === 'default') {
    return tracks || [];
  }
  const copy = [...tracks];
  copy.sort((a, b) => {
    const ma = getTrackSortMetrics(a);
    const mb = getTrackSortMetrics(b);
    if (sortMode === 'likes_desc') return mb.likes - ma.likes;
    if (sortMode === 'likes_asc') return ma.likes - mb.likes;
    if (sortMode === 'views_desc') return mb.views - ma.views;
    if (sortMode === 'views_asc') return ma.views - mb.views;
    if (sortMode === 'recent') return mb.releaseTs - ma.releaseTs;
    return 0;
  });
  return copy;
}

let enrichSortToken = 0;
async function enrichTracksForSort(tracks, sortMode, onComplete) {
  if (!Array.isArray(tracks) || tracks.length === 0 || sortMode === 'default') return;
  const token = ++enrichSortToken;
  const needStats = tracks.slice(0, 60).filter(t => {
    if (!t?.id) return false;
    const m = getTrackSortMetrics(t);
    if (sortMode === 'recent') return m.releaseTs === 0;
    return m.likes === 0 && m.views === 0;
  });
  if (needStats.length === 0) return;

  const batchSize = 6;
  let updatedAny = false;
  for (let i = 0; i < needStats.length; i += batchSize) {
    if (token !== enrichSortToken) return;
    const batch = needStats.slice(i, i + batchSize);
    await Promise.all(batch.map(async (t) => {
      try {
        let existing = trackSortStatsMemory.get(t.id) || {};
        if (sortMode === 'recent' && typeof window.api?.getTrackDetails === 'function') {
          const det = await window.api.getTrackDetails(t.id, { title: t.title, artist: t.artist });
          if (det && !det.error) {
            existing = { ...existing, ...det };
            updatedAny = true;
          }
        } else if (typeof window.api?.getFastTrackStats === 'function') {
          const st = await window.api.getFastTrackStats(t.id);
          if (st) {
            existing = { ...existing, views: st.views ?? existing.views, likes: st.likes ?? existing.likes };
            updatedAny = true;
          }
        }
        trackSortStatsMemory.set(t.id, existing);
        try {
          const prev = JSON.parse(localStorage.getItem('opentune_track_stats_' + t.id) || '{}');
          localStorage.setItem('opentune_track_stats_' + t.id, JSON.stringify({ ...prev, ...existing }));
        } catch (_) {}
      } catch (_) {}
    }));
  }
  if (token === enrichSortToken && updatedAny && typeof onComplete === 'function') {
    onComplete();
  }
}

function filterCurrentPlaylist(skipEnrich = false) {
  const plSearchInput = document.getElementById('detail-playlist-search-input');
  const plSearchClear = document.getElementById('detail-playlist-search-clear');
  const plFilterCount = document.getElementById('detail-playlist-filter-count');
  const plSortSelect = document.getElementById('detail-playlist-sort-select');
  const tracks = state.currentPlaylistTracks || [];
  const isLocal = !!state.isCurrentPlaylistLocal;

  const query = plSearchInput ? (plSearchInput.value || '').trim().toLowerCase() : '';
  const sortMode = plSortSelect ? (plSortSelect.value || 'default') : 'default';

  let result = tracks;
  if (query) {
    if (plSearchClear) plSearchClear.style.display = 'inline-flex';
    result = tracks.filter(t => {
      const title = (t.title || '').toLowerCase();
      const artist = (t.artist || '').toLowerCase();
      const album = (t.album || '').toLowerCase();
      return title.includes(query) || artist.includes(query) || album.includes(query);
    });
  } else {
    if (plSearchClear) plSearchClear.style.display = 'none';
  }

  result = sortTracksByMode(result, sortMode);

  if (!query && sortMode === 'default') {
    state.currentFilteredPlaylistTracks = null;
    if (plFilterCount) plFilterCount.style.display = 'none';
    renderPlaylistTrackList(tracks, isLocal);
    return;
  }

  state.currentFilteredPlaylistTracks = result;
  if (plFilterCount) {
    if (query) {
      plFilterCount.style.display = 'inline-block';
      plFilterCount.textContent = `${result.length} of ${tracks.length} tracks`;
    } else {
      plFilterCount.style.display = 'none';
    }
  }

  renderPlaylistTrackList(result, isLocal, tracks.length);

  if (!skipEnrich && sortMode !== 'default' && result.length > 0) {
    enrichTracksForSort(result, sortMode, () => {
      if ((document.getElementById('detail-playlist-sort-select')?.value || 'default') === sortMode) {
        filterCurrentPlaylist(true);
      }
    });
  }
}

function setupPlaylistFilter() {
  const plSearchInput = document.getElementById('detail-playlist-search-input');
  const plSearchClear = document.getElementById('detail-playlist-search-clear');
  const plSortSelect = document.getElementById('detail-playlist-sort-select');

  if (plSortSelect) {
    plSortSelect.addEventListener('change', () => {
      filterCurrentPlaylist();
    });
  }

  if (!plSearchInput) return;

  plSearchInput.addEventListener('input', () => {
    filterCurrentPlaylist();
  });

  if (plSearchClear) {
    plSearchClear.addEventListener('click', () => {
      plSearchInput.value = '';
      plSearchInput.focus();
      filterCurrentPlaylist();
    });
  }

  plSearchInput.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') {
      plSearchInput.value = '';
      filterCurrentPlaylist();
      plSearchInput.blur();
    }
  });
}
setupPlaylistFilter();

let plSuggestReqToken = 0;
async function loadPlaylistSuggestions(tracks, seedIdx = null) {
  const sec = document.getElementById('detail-playlist-suggestions');
  const listEl = document.getElementById('detail-playlist-suggestions-list');
  const refreshBtn = document.getElementById('detail-playlist-suggestions-refresh');
  if (!sec || !listEl) return;

  const currentPid = state.activePlaylistId;
  if (!currentPid || !navigator.onLine) {
    sec.style.display = 'none';
    return;
  }

  const reqToken = ++plSuggestReqToken;
  sec.style.display = 'block';
  listEl.innerHTML = '<div style="font-size:0.84rem;color:var(--text-muted);padding:8px 0;">Finding recommendations...</div>';

  if (refreshBtn) {
    refreshBtn.onclick = () => {
      const curTracks = state.currentPlaylistTracks || [];
      const nextSeed = curTracks.length > 0 ? Math.floor(Math.random() * curTracks.length) : 0;
      loadPlaylistSuggestions(curTracks, nextSeed);
    };
  }

  try {
    const arr = Array.isArray(tracks) ? tracks : [];
    let raw = [];
    if (arr.length > 0) {
      const idx = (seedIdx !== null && seedIdx >= 0 && seedIdx < arr.length)
        ? seedIdx
        : Math.floor(Math.random() * Math.min(arr.length, 6));
      const seed = arr[idx] || arr[0];
      if (seed?.id && typeof window.api?.getUpNext === 'function') {
        raw = await window.api.getUpNext(seed.id);
      }
    } else if (typeof window.api?.searchMusic === 'function') {
      const sr = await window.api.searchMusic('Top trending music hits', 'songs');
      raw = Array.isArray(sr) ? sr : (sr?.results || []);
    }

    if (reqToken !== plSuggestReqToken || state.activePlaylistId !== currentPid) return;

    const existingIds = new Set(arr.map(t => t?.id).filter(Boolean));
    const existingKeys = new Set(arr.map(t => normalizeTrackMatchKey(t)).filter(Boolean));
    const suggestions = (Array.isArray(raw) ? raw : []).filter(t => {
      if (!t || !t.id || existingIds.has(t.id)) return false;
      const k = normalizeTrackMatchKey(t);
      return !(k && existingKeys.has(k));
    }).slice(0, 8);

    if (suggestions.length === 0) {
      sec.style.display = 'none';
      return;
    }

    listEl.innerHTML = '';
    suggestions.forEach((sug) => {
      const row = document.createElement('div');
      row.className = 'playlist-suggestion-row';
      const thumb = upgradeCover(sug.thumbnail || 'assets/icon.png', 160);
      row.innerHTML = `
        <img class="playlist-suggestion-thumb" src="${thumb}" alt="" onerror="this.onerror=null;this.src='assets/icon.png';">
        <div class="playlist-suggestion-meta">
          <div class="playlist-suggestion-title">${escapeHtmlSafe(sug.title || 'Unknown Title')}</div>
          <div class="playlist-suggestion-artist">${escapeHtmlSafe(sug.artist || 'Unknown Artist')}</div>
        </div>
        <button type="button" class="playlist-suggestion-add-btn">+ Add</button>
      `;
      row.addEventListener('click', (e) => {
        if (e.target.closest('.playlist-suggestion-add-btn')) return;
        playTrack(sug, suggestions);
      });
      const addBtn = row.querySelector('.playlist-suggestion-add-btn');
      addBtn?.addEventListener('click', async (e) => {
        e.stopPropagation();
        addBtn.disabled = true;
        addBtn.textContent = 'Adding...';
        try {
          if (state.isCurrentPlaylistLocal) {
            const localPls = getLocalPlaylists();
            const target = localPls.find(p => p.id === state.activePlaylistId);
            if (!target) throw new Error('Playlist not found');
            target.tracks = target.tracks || [];
            const { nonDuplicates } = splitPlaylistDuplicates(target.tracks, [sug]);
            if (nonDuplicates.length === 0) {
              addBtn.textContent = 'Added';
              showToast(`Already in "${target.title}"`, 'info');
              return;
            }
            const addedEntry = { ...sug, addedAt: Date.now() };
            target.tracks.push(addedEntry);
            if (Array.isArray(target.pendingRemoteRemovals)) {
              target.pendingRemoteRemovals = target.pendingRemoteRemovals.filter(r => r?.id !== sug.id);
            }
            if (target.tracks.length === 1 && sug.thumbnail) target.thumbnail = sug.thumbnail;
            saveLocalPlaylists(localPls);
            if (target.remoteId && target.autoSync !== false && typeof window.api?.addToYtPlaylist === 'function') {
              const res = await window.api.addToYtPlaylist({ playlistId: target.remoteId, videoIds: [sug.id] });
              if (res && res.success === false) {
                throw new Error(res.error || 'Could not sync added song to YouTube Music');
              }
              const latestPls = getLocalPlaylists();
              const latestTarget = latestPls.find(p => p.id === target.id);
              if (latestTarget) {
                latestTarget.syncedIds = [...new Set([...(latestTarget.syncedIds || []), sug.id])];
                latestTarget.lastSyncedAt = Date.now();
                saveLocalPlaylists(latestPls);
              }
            }
            const latestTracks = (getLocalPlaylists().find(p => p.id === state.activePlaylistId)?.tracks) || target.tracks;
            state.currentPlaylistTracks = latestTracks;
            filterCurrentPlaylist(true);
            document.getElementById('detail-playlist-count').textContent = `${latestTracks.length} tracks`;
          } else {
            const cleanPid = String(state.activePlaylistId).replace(/^VL/, '');
            const res = await window.api.addToYtPlaylist({ playlistId: cleanPid, videoIds: [sug.id] });
            if (res && res.success === false) {
              throw new Error(res.error || 'Sign in to Google to add to YouTube Music playlists');
            }
            state.currentPlaylistTracks = [...(state.currentPlaylistTracks || []), sug];
            filterCurrentPlaylist(true);
          }
          addBtn.textContent = 'Added';
          showToast(`Added "${sug.title}" to playlist`, 'success');
        } catch (err) {
          addBtn.disabled = false;
          addBtn.textContent = '+ Add';
          showToast(err?.message || 'Could not add song', 'error');
        }
      });
      listEl.appendChild(row);
    });
  } catch (_) {
    if (reqToken === plSuggestReqToken) sec.style.display = 'none';
  }
}

function openPlaylistDetail(playlist, isLocal = false, skipBackgroundSync = false) {
  if (isLocal && Array.isArray(playlist?.tracks) && playlist.tracks.length > 1) {
    const { uniqueTracks, removedTracks } = dedupePlaylistTracks(playlist.tracks);
    if (removedTracks.length > 0) {
      playlist.tracks = uniqueTracks;
      const pls = getLocalPlaylists();
      const idx = pls.findIndex(p => p.id === playlist.id);
      if (idx >= 0) {
        pls[idx].tracks = uniqueTracks;
        pls[idx].syncedIds = uniqueTracks.map(t => t.id);
        saveLocalPlaylists(pls);
      }
      if (playlist.remoteId && playlist.autoSync !== false) {
        const dupSetIds = removedTracks.map(t => t.setVideoId).filter(Boolean);
        if (dupSetIds.length > 0) {
          window.api?.removeFromYtPlaylist?.({ playlistId: playlist.remoteId, videoIds: [], setVideoIds: dupSetIds }).catch(() => {});
        }
      }
    }
  }
  const isDifferentPlaylist = state.activePlaylistId !== playlist.id;
  state.activePlaylistId = playlist.id;
  state.currentPlaylistTracks = playlist.tracks || [];
  state.currentPlaylistTitle = playlist.title || 'Playlist';
  state.isCurrentPlaylistLocal = !!isLocal;
  navigateTo('playlist-detail');
  loadPlaylistSuggestions(playlist.tracks || []);

  const refreshPlBtn = document.getElementById('detail-playlist-refresh-btn');
  if (refreshPlBtn) {
    refreshPlBtn.onclick = async () => {
      if (!state.activePlaylistId) return;
      refreshPlBtn.disabled = true;
      try {
        if (state.isCurrentPlaylistLocal) {
          const cur = getLocalPlaylists().find(p => p.id === state.activePlaylistId);
          if (cur?.remoteId && typeof syncLinkedPlaylist === 'function') {
            await syncLinkedPlaylist(cur.id, { quiet: false, forceRefresh: true });
          } else {
            await loadPlaylists({ skipDiskScan: false });
          }
          const updated = getLocalPlaylists().find(p => p.id === state.activePlaylistId) || cur;
          if (updated) openPlaylistDetail(updated, true, true);
        } else {
          await openOnlinePlaylist(state.activePlaylistId, true);
        }
        showToast('Playlist refreshed', 'info');
      } catch (err) {
        showToast(err?.message || 'Failed to refresh playlist', 'error');
      } finally {
        refreshPlBtn.disabled = false;
      }
    };
  }

  document.getElementById('detail-playlist-title').textContent = playlist.title;
  document.getElementById('detail-playlist-count').textContent = `${playlist.tracks?.length || 0} tracks`;

  const thumbEl = document.getElementById('detail-playlist-thumb');
  if (thumbEl) {
    const defaultSvg = `data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200" viewBox="0 0 24 24"><rect width="24" height="24" fill="%23222530" rx="4"/><path d="M12 3v10.55c-.59-.34-1.27-.55-2-.55-2.21 0-4 1.79-4 4s1.79 4 4 4 4-1.79 4-4V7h4V3h-6z" fill="%23ED5564"/></svg>`;
    let coverSrc = playlist.thumbnail;
    if (playlist.id === 'downloaded-offline' && Array.isArray(playlist.tracks)) {
      const withLocal = playlist.tracks.find(t => t?.localThumbnail);
      if (withLocal?.localThumbnail) coverSrc = withLocal.localThumbnail;
    }
    thumbEl.onerror = function() {
      this.onerror = null;
      this.src = defaultSvg;
    };
    thumbEl.src = coverSrc ? upgradeCover(coverSrc, 800) : defaultSvg;
  }

  const importBtn = document.getElementById('detail-playlist-import-btn');
  if (importBtn) importBtn.style.display = 'none';

  const syncBadge = document.getElementById('detail-playlist-sync-badge');
  const pushYtBtn = document.getElementById('detail-playlist-push-yt-btn');
  const syncBtn = document.getElementById('detail-playlist-sync-btn');
  const syncLabel = document.getElementById('detail-playlist-sync-label');

  if (isLocal && playlist.remoteId) {
    if (pushYtBtn) pushYtBtn.style.display = 'none';
    if (syncBtn) {
      syncBtn.style.display = 'inline-flex';
      const autoOn = playlist.autoSync !== false;
      if (syncLabel) syncLabel.textContent = autoOn ? 'Real-Time Sync: ON' : 'Real-Time Sync: OFF';
      syncBtn.onclick = async () => {
        const pls = getLocalPlaylists();
        const target = pls.find(p => p.id === playlist.id);
        if (!target) return;
        target.autoSync = target.autoSync === false;
        saveLocalPlaylists(pls);
        if (target.autoSync) {
          if (syncLabel) syncLabel.textContent = 'Syncing...';
          await syncLinkedPlaylist(target.id, { quiet: false });
        }
        const updated = getLocalPlaylists().find(p => p.id === playlist.id) || target;
        openPlaylistDetail(updated, true, true);
      };
    }
    if (syncBadge) {
      const autoOn = playlist.autoSync !== false;
      syncBadge.style.display = 'inline-flex';
      syncBadge.className = `sync-status-pill ${autoOn ? 'synced' : ''}`;
      syncBadge.innerHTML = autoOn ? `${ICON_CHECK_SVG} Two-Way Cloud Sync Active` : 'Cloud Sync Paused';
    }
    if (!skipBackgroundSync && playlist.autoSync !== false) {
      syncLinkedPlaylist(playlist.id, { quiet: true, forceRefresh: true });
    }
  } else if (isLocal) {
    if (syncBtn) syncBtn.style.display = 'none';
    if (syncBadge) syncBadge.style.display = 'none';
    if (pushYtBtn) {
      pushYtBtn.style.display = 'inline-flex';
      pushYtBtn.disabled = false;
      pushYtBtn.innerHTML = `${ICON_CLOUD_SVG} Sync with YT Music`;
      pushYtBtn.onclick = () => pushPlaylistToYtMusic(playlist.id, pushYtBtn);
    }
  } else {
    if (syncBtn) syncBtn.style.display = 'none';
    if (pushYtBtn) pushYtBtn.style.display = 'none';
    if (syncBadge) syncBadge.style.display = 'none';
  }

  const deleteBtn = document.getElementById('detail-playlist-delete-btn');
  if (deleteBtn) {
    deleteBtn.style.display = isLocal ? 'inline-flex' : 'none';
    deleteBtn.onclick = () => {
      if (confirm(`Delete playlist "${playlist.title}" from OpenTune?`)) {
        deleteLocalPlaylistEntry(playlist);
        navigateTo('playlists');
      }
    };
  }

  const playBtn = document.getElementById('detail-playlist-play-btn');
  if (playBtn) {
    playBtn.onclick = () => {
      const activeTracks = state.currentFilteredPlaylistTracks || playlist.tracks;
      if (activeTracks && activeTracks.length > 0) {
        playTrack(activeTracks[0], activeTracks);
      }
    };
  }

  const shuffleBtn = document.getElementById('detail-playlist-shuffle-btn');
  if (shuffleBtn) {
    shuffleBtn.onclick = () => {
      const activeTracks = state.currentFilteredPlaylistTracks || playlist.tracks;
      if (activeTracks && activeTracks.length > 0) {
        const shuffled = fisherYatesShuffle(activeTracks);
        state.isShuffle = true;
        updateShuffleRepeatUI();
        playTrack(shuffled[0], shuffled, 0);
      }
    };
  }

  const dlBtn = document.getElementById('detail-playlist-download-btn');
  const dlStatus = document.getElementById('detail-playlist-download-status');
  if (dlBtn) {
    dlBtn.onclick = () => {
      const activeTracks = state.currentFilteredPlaylistTracks || playlist.tracks;
      if (activeTracks && activeTracks.length > 0) {
        startBatchDownload(playlist.title, activeTracks, dlBtn, dlStatus);
      }
    };
  }

  const qBtn = document.getElementById('detail-playlist-queue-btn');
  if (qBtn) {
    qBtn.onclick = () => {
      const activeTracks = state.currentFilteredPlaylistTracks || playlist.tracks;
      appendTracksToQueue(activeTracks || [], 'playlist tracks');
    };
  }

  const radioBtn = document.getElementById('detail-playlist-radio-btn');
  if (radioBtn) {
    radioBtn.onclick = () => {
      const activeTracks = state.currentFilteredPlaylistTracks || playlist.tracks;
      if (activeTracks && activeTracks.length > 0) startRadioFromTrack(activeTracks[0]);
    };
  }

  const plSearchInput = document.getElementById('detail-playlist-search-input');
  const plSortSelect = document.getElementById('detail-playlist-sort-select');
  if (isDifferentPlaylist && plSearchInput) {
    plSearchInput.value = '';
  }
  if (isDifferentPlaylist && plSortSelect) {
    plSortSelect.value = 'default';
  }

  filterCurrentPlaylist();
}

document.getElementById('btn-back-to-playlists')?.addEventListener('click', () => {
  navigateTo('playlists');
});

// Create Playlist Modal
const createPlModal = document.getElementById('create-playlist-modal');
document.getElementById('btn-create-playlist-open')?.addEventListener('click', () => {
  openAppDialog(createPlModal);
});

document.getElementById('create-playlist-modal-close')?.addEventListener('click', () => {
  closeAppDialog(createPlModal);
});

document.getElementById('create-playlist-cancel-btn')?.addEventListener('click', () => {
  closeAppDialog(createPlModal);
});

document.getElementById('create-playlist-confirm-btn')?.addEventListener('click', () => {
  const nameInput = document.getElementById('create-playlist-name');
  const descInput = document.getElementById('create-playlist-desc');
  const title = (nameInput?.value || '').trim();
  if (!title) {
    alert('Please enter a playlist name.');
    return;
  }

  const newPl = {
    id: `pl_${Date.now()}`,
    title,
    description: (descInput?.value || '').trim(),
    thumbnail: 'assets/icon.png',
    tracks: [],
    createdAt: Date.now()
  };

  const pls = getLocalPlaylists();
  pls.unshift(newPl);
  saveLocalPlaylists(pls);

  if (nameInput) nameInput.value = '';
  if (descInput) descInput.value = '';
  closeAppDialog(createPlModal);

  loadPlaylists();
});

// Import YouTube Playlist Modal
const importPlModal = document.getElementById('import-playlist-modal');
const importPlInput = document.getElementById('import-playlist-input');
const importPlStatus = document.getElementById('import-playlist-status');

document.getElementById('btn-import-yt-playlist-open')?.addEventListener('click', () => {
  if (importPlModal) {
    openAppDialog(importPlModal);
    if (importPlInput) {
      importPlInput.value = '';
      importPlInput.focus();
    }
    if (importPlStatus) importPlStatus.style.display = 'none';
  }
});

document.getElementById('import-playlist-modal-close')?.addEventListener('click', () => {
  closeAppDialog(importPlModal);
});

document.getElementById('import-playlist-cancel-btn')?.addEventListener('click', () => {
  closeAppDialog(importPlModal);
});

document.getElementById('btn-sync-yt-playlists')?.addEventListener('click', async () => {
  await syncLibrary();
  loadPlaylists();
});

document.getElementById('import-playlist-confirm-btn')?.addEventListener('click', async () => {
  const raw = (importPlInput?.value || '').trim();
  if (!raw) {
    alert('Please enter a YouTube playlist URL or ID.');
    return;
  }

  let playlistId = raw;
  if (raw.includes('list=')) {
    try {
      const u = new URL(raw.startsWith('http') ? raw : `https://${raw}`);
      playlistId = u.searchParams.get('list') || raw;
    } catch (_) {
      const match = raw.match(/list=([a-zA-Z0-9_-]+)/);
      if (match) playlistId = match[1];
    }
  }

  if (importPlStatus) {
    importPlStatus.style.display = 'block';
    importPlStatus.style.color = 'var(--text-secondary)';
    importPlStatus.innerHTML = '<span class="spinner" style="width:16px;height:16px;display:inline-block;margin-right:8px;vertical-align:middle;"></span> Fetching playlist details from YouTube Music...';
  }

  try {
    const pl = await window.api.getPlaylist(playlistId, { forceRefresh });
    if (!pl || !pl.tracks || pl.tracks.length === 0) {
      if (importPlStatus) {
        importPlStatus.style.color = '#ff5252';
        importPlStatus.textContent = 'Could not find tracks for this playlist ID. Please verify the link or ID.';
      }
      return;
    }

    const cleanRemote = String(pl.id || playlistId || '').replace(/^VL/, '');
    const newPl = {
      id: `yt_${cleanRemote}_${Date.now()}`,
      remoteId: cleanRemote,
      autoSync: true,
      lastSyncedAt: Date.now(),
      syncedIds: pl.tracks.map(t => t.id),
      title: pl.title || 'Imported Playlist',
      description: pl.description || `Imported from YouTube Music (${pl.author || 'YouTube'})`,
      thumbnail: pl.thumbnail || (pl.tracks[0]?.thumbnail || 'assets/icon.png'),
      tracks: pl.tracks,
      author: pl.author,
      isImported: true,
      createdAt: Date.now()
    };

    const pls = getLocalPlaylists();
    pls.unshift(newPl);
    saveLocalPlaylists(pls);

    closeAppDialog(importPlModal);
    loadPlaylists();
    openPlaylistDetail(newPl, true);
  } catch (err) {
    if (importPlStatus) {
      importPlStatus.style.color = '#ff5252';
      importPlStatus.textContent = `Import failed: ${err.message}`;
    }
  }
});

// Add to Playlist Modal (supports single track or batch array + duplicate check for local & YT playlists)
const ytPlaylistTracksCache = new Map();

function normalizeTrackMatchKey(t) {
  if (!t) return '';
  const title = String(t.title || '').toLowerCase().replace(/\s*\([^)]*\)|\s*\[[^\]]*\]/g, '').trim();
  const artist = cleanArtistName(t.artist || '').toLowerCase().trim();
  return title ? `${artist}::${title}` : '';
}

function dedupePlaylistTracks(tracks) {
  const arr = Array.isArray(tracks) ? tracks : [];
  const uniqueTracks = [];
  const removedTracks = [];
  const seenIds = new Map();
  const seenKeys = new Map();

  const scoreTrack = (t) => (
    (t?.album ? 2 : 0) +
    (t?.duration ? 2 : 0) +
    (t?.localFilePath ? 3 : 0) +
    (t?.setVideoId ? 1 : 0)
  );

  for (const t of arr) {
    if (!t || !t.id) continue;
    let existingIdx = seenIds.has(t.id) ? seenIds.get(t.id) : -1;
    if (existingIdx < 0 && t.alternativeId && seenIds.has(t.alternativeId)) {
      existingIdx = seenIds.get(t.alternativeId);
    }

    if (existingIdx >= 0) {
      const existing = uniqueTracks[existingIdx];
      if (scoreTrack(t) > scoreTrack(existing)) {
        removedTracks.push(existing);
        uniqueTracks[existingIdx] = {
          ...t,
          localFilePath: t.localFilePath || existing.localFilePath,
          isDownloaded: t.isDownloaded || existing.isDownloaded,
          localThumbnail: t.localThumbnail || existing.localThumbnail
        };
        seenIds.set(t.id, existingIdx);
        if (t.alternativeId) seenIds.set(t.alternativeId, existingIdx);
      } else {
        removedTracks.push(t);
      }
      continue;
    }

    const idx = uniqueTracks.length;
    uniqueTracks.push(t);
    seenIds.set(t.id, idx);
    if (t.alternativeId) seenIds.set(t.alternativeId, idx);
  }
  return { uniqueTracks, removedTracks };
}

function splitPlaylistDuplicates(existingTracks, candidateTracks) {
  const existingIds = new Set();
  for (const t of (Array.isArray(existingTracks) ? existingTracks : [])) {
    if (t?.id) existingIds.add(t.id);
    if (t?.alternativeId) existingIds.add(t.alternativeId);
  }
  const duplicates = [];
  const nonDuplicates = [];
  for (const cand of candidateTracks) {
    const isDup = existingIds.has(cand.id) || (cand.alternativeId && existingIds.has(cand.alternativeId));
    if (isDup) duplicates.push(cand);
    else nonDuplicates.push(cand);
  }
  return { duplicates, nonDuplicates };
}

function openAddToPlaylistModal(trackOrTracks) {
  const tracksList = (Array.isArray(trackOrTracks) ? trackOrTracks : [trackOrTracks]).filter(t => t && t.id);
  if (tracksList.length === 0) return;

  const modal = document.getElementById('add-to-playlist-modal');
  const list = document.getElementById('add-to-playlist-list');
  const titleLabel = document.getElementById('add-to-playlist-song-title');
  if (!modal || !list) return;

  if (titleLabel) {
    titleLabel.textContent = tracksList.length === 1
      ? `Add "${tracksList[0].title}" to:`
      : `Add ${tracksList.length} selected songs to:`;
  }

  const commitToLocalPlaylist = (pl, toAdd) => {
    if (!toAdd || toAdd.length === 0) {
      showToast('Skipped duplicate', 'info');
      closeAppDialog(modal);
      return;
    }
    const localPls = getLocalPlaylists();
    const target = localPls.find(p => p.id === pl.id);
    if (!target) return;
    target.tracks = target.tracks || [];
    const { nonDuplicates: safeToAdd } = splitPlaylistDuplicates(target.tracks, toAdd);
    if (safeToAdd.length === 0) {
      showToast(`Already in "${target.title}" — duplicate blocked`, 'info');
      closeAppDialog(modal);
      return;
    }
    for (const tr of safeToAdd) {
      target.tracks.push({ ...tr, addedAt: Date.now() });
      if (target.tracks.length === 1 && tr.thumbnail) target.thumbnail = tr.thumbnail;
    }
    saveLocalPlaylists(localPls);
    if (target.remoteId && target.autoSync !== false) {
      const vids = safeToAdd.map(t => t.id);
      window.api.addToYtPlaylist({
        playlistId: target.remoteId,
        videoIds: vids
      }).then((res) => {
        if (res?.success) {
          const updatedPls = getLocalPlaylists();
          const targetPl = updatedPls.find(p => p.id === target.id);
          if (targetPl) {
            targetPl.syncedIds = [...new Set([...(targetPl.syncedIds || []), ...vids])];
            targetPl.lastSyncedAt = Date.now();
            saveLocalPlaylists(updatedPls);
          }
        } else {
          showToast(res?.error || 'Could not sync added songs to YouTube Music', 'error');
        }
      }).catch((err) => {
        showToast(err?.message || 'Could not sync added songs to YouTube Music', 'error');
      });
    }
    showToast(
      toAdd.length === 1
        ? `Added "${toAdd[0].title}" to "${target.title}"`
        : `Added ${toAdd.length} songs to "${target.title}"`,
      'success'
    );
    if (tracksList.length > 1) clearMultiSelect();
    closeAppDialog(modal);
  };

  const renderModalList = (ytList) => {
    list.innerHTML = '';
    const ytPls = (Array.isArray(ytList) ? ytList : []).filter(p => {
      if (!p || !p.id) return false;
      const cleanId = String(p.id).replace(/^VL/, '');
      if (cleanId === 'LM' || cleanId === 'SE') return false;
      return true;
    });

    if (ytPls.length === 0) {
      list.innerHTML = '<p style="font-size:0.85rem; color:var(--text-muted); padding:10px;">No YouTube Music playlists found. Sign in with Google in Settings or create a playlist.</p>';
      return;
    }

    if (ytPls.length > 0) {
      const sep = document.createElement('div');
      sep.style.cssText = 'font-size:0.72rem;font-weight:700;letter-spacing:0.06em;text-transform:uppercase;color:var(--text-muted);padding:10px 6px 4px;opacity:0.8;';
      sep.textContent = 'YouTube Music Playlists';
      list.appendChild(sep);

      ytPls.forEach(ytPl => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'add-to-playlist-item';
        const thumbUrl = ytPl.thumbnail && !String(ytPl.thumbnail).includes('assets/icon.png')
          ? upgradeCover(ytPl.thumbnail, 120)
          : 'assets/icon.png';
        const subText = ytPl.subtitle || (ytPl.trackCount ? `${ytPl.trackCount} tracks` : 'YouTube Music');
        btn.innerHTML = `
          <img class="add-to-playlist-thumb" src="${thumbUrl}" alt="" onerror="this.onerror=null;this.src='assets/icon.png';">
          <span class="add-to-playlist-meta">
            <span class="add-to-playlist-name">${escapeHtmlSafe(ytPl.title || 'Untitled Playlist')}</span>
            <span class="add-to-playlist-sub">${escapeHtmlSafe(subText)} • YT Music</span>
          </span>
          <span class="add-to-playlist-status" title="Add to YouTube Music playlist">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor"><path d="M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z"/></svg>
          </span>
        `;
        const commitYtPlaylist = async (toAdd) => {
          closeAppDialog(modal);
          if (!toAdd || toAdd.length === 0) {
            showToast('Skipped duplicate', 'info');
            return;
          }
          try {
            const cleanPid = String(ytPl.id).replace(/^VL/, '');
            const res = await window.api.addToYtPlaylist({
              playlistId: cleanPid,
              videoIds: toAdd.map(t => t.id)
            });
            if (res?.success) {
              const cached = ytPlaylistTracksCache.get(cleanPid);
              if (Array.isArray(cached)) {
                ytPlaylistTracksCache.set(cleanPid, [...cached, ...toAdd]);
              }
              if (String(state.activePlaylistId || '').replace(/^VL/, '') === cleanPid && !state.isCurrentPlaylistLocal) {
                state.currentPlaylistTracks = [...(state.currentPlaylistTracks || []), ...toAdd];
                const countEl = document.getElementById('detail-playlist-count');
                if (countEl) countEl.textContent = `${state.currentPlaylistTracks.length} tracks`;
                if (typeof filterCurrentPlaylist === 'function') filterCurrentPlaylist(true);
              }
              showToast(
                toAdd.length === 1
                  ? `Added "${toAdd[0].title}" to "${ytPl.title}" on YouTube Music`
                  : `Added ${toAdd.length} songs to "${ytPl.title}" on YouTube Music`,
                'success'
              );
              if (tracksList.length > 1) clearMultiSelect();
            } else {
              showToast(res?.error || 'Sign in to Google to add to YouTube Music playlists', 'error');
            }
          } catch (err) {
            showToast(err?.message || 'Failed to add to YouTube Music playlist', 'error');
          }
        };

        btn.addEventListener('click', async () => {
          const cleanPid = String(ytPl.id).replace(/^VL/, '');
          let existingTracks = ytPlaylistTracksCache.get(cleanPid);
          if (!existingTracks && typeof window.api?.getPlaylist === 'function') {
            btn.disabled = true;
            const subEl = btn.querySelector('.add-to-playlist-sub');
            const prevSub = subEl ? subEl.textContent : '';
            if (subEl) subEl.textContent = 'Checking for duplicates...';
            try {
              const det = await window.api.getPlaylist(cleanPid);
              existingTracks = Array.isArray(det?.tracks) ? det.tracks : [];
              ytPlaylistTracksCache.set(cleanPid, existingTracks);
            } catch (_) {
              existingTracks = [];
            } finally {
              btn.disabled = false;
              if (subEl) subEl.textContent = prevSub;
            }
          }
          const { duplicates, nonDuplicates } = splitPlaylistDuplicates(existingTracks || [], tracksList);
          if (nonDuplicates.length === 0) {
            showToast(`Already in "${ytPl.title}" — duplicate blocked`, 'info');
            closeAppDialog(modal);
            return;
          }
          if (duplicates.length > 0) {
            showToast(`Skipped ${duplicates.length} duplicate${duplicates.length > 1 ? 's' : ''}`, 'info');
          }
          await commitYtPlaylist(nonDuplicates);
        });
        list.appendChild(btn);
      });
    }
  };

  let initialYt = Array.isArray(cachedYtPlaylists) && cachedYtPlaylists.length > 0 ? cachedYtPlaylists : [];
  if (initialYt.length === 0) {
    try {
      const stored = JSON.parse(localStorage.getItem('opentune_cached_yt_playlists') || '[]');
      if (Array.isArray(stored) && stored.length > 0) {
        initialYt = stored;
        cachedYtPlaylists = stored;
      }
    } catch (_) {}
  }

  renderModalList(initialYt);
  openAppDialog(modal);

  if (initialYt.length === 0 && navigator.onLine && typeof getSharedLibrary === 'function') {
    getSharedLibrary().then((lib) => {
      if (Array.isArray(lib?.playlists) && lib.playlists.length > 0) {
        cachedYtPlaylists = lib.playlists;
        try { localStorage.setItem('opentune_cached_yt_playlists', JSON.stringify(lib.playlists)); } catch (_) {}
        renderModalList(lib.playlists);
      }
    }).catch(() => {});
  }
}

document.getElementById('add-to-playlist-close')?.addEventListener('click', () => {
  closeAppDialog(document.getElementById('add-to-playlist-modal'));
});

// Fullscreen Now Playing Overlay Logic
const npFullscreen = document.getElementById('now-playing-fullscreen');
const btnFullscreen = document.getElementById('player-fullscreen-btn');
const btnCollapseNp = document.getElementById('btn-collapse-now-playing');
const npTabCover = document.getElementById('np-tab-cover');
const npTabLyrics = document.getElementById('np-tab-lyrics');
const npTabQueue = document.getElementById('np-tab-queue');
const npCoverContainer = document.getElementById('np-cover-container');
const npLyricsContainer = document.getElementById('np-lyrics-container');
const npQueueContainer = document.getElementById('np-queue-container');
let lastNpTrackId = null;

let isVideoMode = false;
let currentVideoOffsetSec = 0;
let videoCurrentTime = 0;
let videoDuration = 0;
let videoTickerInterval = null;
let lastVideoFramePingTs = 0;

function getVideoEmbedUrl(videoId, startTime = 0) {
  const targetId = (state.currentTrack && (state.currentTrack.id === videoId || state.currentTrack.alternativeId === videoId) && state.currentTrack.alternativeId)
    ? state.currentTrack.alternativeId
    : videoId;
  const start = Math.max(0, Math.floor(startTime));
  return `https://www.youtube-nocookie.com/embed/${targetId}?autoplay=1&start=${start}&enablejsapi=1&playsinline=1&rel=0`;
}

function sendVideoCommand(func, args = []) {
  const videoFrame = document.getElementById('np-video-frame');
  if (videoFrame && videoFrame.contentWindow) {
    try {
      videoFrame.contentWindow.postMessage(JSON.stringify({
        event: 'command',
        func: func,
        args: Array.isArray(args) ? args : [args]
      }), '*');
    } catch (e) {
      console.warn('sendVideoCommand warning:', e);
    }
  }
}

function showVideoIndicator(action) {
  const indicator = document.getElementById('np-video-play-indicator');
  const playIcon = document.getElementById('np-video-indicator-play');
  const pauseIcon = document.getElementById('np-video-indicator-pause');
  if (!indicator) return;

  if (action === 'play') {
    if (playIcon) playIcon.style.display = 'block';
    if (pauseIcon) pauseIcon.style.display = 'none';
  } else {
    if (playIcon) playIcon.style.display = 'none';
    if (pauseIcon) pauseIcon.style.display = 'block';
  }
  indicator.classList.remove('show');
  void indicator.offsetWidth;
  indicator.classList.add('show');
  setTimeout(() => {
    indicator.classList.remove('show');
  }, 650);
}

function toggleVideoPlayPause() {
  if (!state.currentTrack) return;
  if (state.isPlaying) {
    sendVideoCommand('pauseVideo');
    state.isPlaying = false;
    stopVideoPlaybackTicker();
    updatePlayPauseUI();
    showVideoIndicator('pause');
  } else {
    sendVideoCommand('playVideo');
    state.isPlaying = true;
    startVideoPlaybackTicker();
    updatePlayPauseUI();
    showVideoIndicator('play');
  }
}

function startVideoPlaybackTicker() {
  stopVideoPlaybackTicker();
  videoTickerInterval = setInterval(() => {
    if (!isVideoMode || !state.isPlaying) {
      stopVideoPlaybackTicker();
      return;
    }
    const dur = videoDuration > 0 ? videoDuration : (parseDurationToSeconds(state.currentTrack?.duration) || 180);
    videoCurrentTime = Math.min(dur, (videoCurrentTime || 0) + 0.25);
    refreshVisualFrame(true);

    const now = Date.now();
    if (now - lastVideoFramePingTs > 2500) {
      lastVideoFramePingTs = now;
      sendVideoCommand('getCurrentTime');
    }
  }, 250);
}

function stopVideoPlaybackTicker() {
  if (videoTickerInterval) {
    clearInterval(videoTickerInterval);
    videoTickerInterval = null;
  }
}

// Global Message Listener for YouTube IFrame API communication
window.addEventListener('message', (event) => {
  if (!isVideoMode) return;
  let data = event.data;
  if (typeof data === 'string') {
    try { data = JSON.parse(data); } catch (_) { return; }
  }
  if (!data || typeof data !== 'object') return;

  if (data.event === 'infoDelivery' && data.info) {
    if (typeof data.info.currentTime === 'number') {
      videoCurrentTime = data.info.currentTime;
      if (typeof data.info.duration === 'number' && data.info.duration > 0) {
        videoDuration = data.info.duration;
      }
      refreshVisualFrame(true);
    }
    if (typeof data.info.playerState === 'number') {
      // 1 = PLAYING, 2 = PAUSED, 0 = ENDED, 3 = BUFFERING
      if (data.info.playerState === 1 && !state.isPlaying) {
        state.isPlaying = true;
        startVisualAnimLoop();
        startVideoPlaybackTicker();
        updatePlayPauseUI();
      } else if (data.info.playerState === 2 && state.isPlaying) {
        state.isPlaying = false;
        stopVideoPlaybackTicker();
        updatePlayPauseUI();
      } else if (data.info.playerState === 0) {
        stopVideoPlaybackTicker();
        if (state.repeatMode === 'one') {
          videoCurrentTime = 0;
          sendVideoCommand('seekTo', [0, true]);
          sendVideoCommand('playVideo');
          state.isPlaying = true;
        startVisualAnimLoop();
          startVideoPlaybackTicker();
          updatePlayPauseUI();
        } else {
          btnNext.click();
        }
      }
    }
  } else if (data.event === 'initialDelivery') {
    sendVideoCommand('setVolume', [Math.round((state.isMuted ? 0 : state.volume) * 100)]);
    if (state.isMuted) sendVideoCommand('mute');
    if (currentPlaybackSpeed !== 1.0) sendVideoCommand('setPlaybackRate', [currentPlaybackSpeed]);
    if (state.isPlaying) sendVideoCommand('playVideo');
  } else if (data.event === 'onError' || (data.info && data.info.errorCode)) {
    console.warn('Video embed restricted or failed:', data);
    showToast('Video restricted by rights holder — playing audio seamlessly 🎵');
    setSongVideoMode('song');
  }
});

function setNowPlayingTab(tabName) {
  const isRustleSplit = (settings.playerDesign || 'expressive') === 'rustle' && window.innerWidth > 860;
  const activeTab = (isRustleSplit && (!tabName || tabName === 'cover')) ? 'lyrics' : (tabName || 'cover');
  npTabCover?.classList.toggle('active', activeTab === 'cover');
  npTabLyrics?.classList.toggle('active', activeTab === 'lyrics');
  npTabQueue?.classList.toggle('active', activeTab === 'queue');
  document.getElementById('np-quick-lyrics-btn')?.classList.toggle('active', activeTab === 'lyrics');
  document.getElementById('np-quick-queue-btn')?.classList.toggle('active', activeTab === 'queue');

  const npVideoContainer = document.getElementById('np-video-container');
  const npModeSwitcher = document.getElementById('np-mode-switcher');

  if (activeTab === 'cover' || isRustleSplit) {
    if (npModeSwitcher) npModeSwitcher.style.display = 'inline-flex';
    if (npCoverContainer) npCoverContainer.style.display = isVideoMode ? 'none' : 'block';
    if (npVideoContainer) npVideoContainer.style.display = isVideoMode ? 'block' : 'none';
  } else {
    if (npModeSwitcher) npModeSwitcher.style.display = 'none';
    if (npCoverContainer) npCoverContainer.style.display = 'none';
    if (npVideoContainer) npVideoContainer.style.display = 'none';
  }

  if (npLyricsContainer) npLyricsContainer.style.display = activeTab === 'lyrics' ? 'block' : 'none';
  if (npQueueContainer) npQueueContainer.style.display = activeTab === 'queue' ? 'flex' : 'none';

  const btnSearch = document.getElementById('np-btn-search-lyrics');
  const btnEdit = document.getElementById('np-btn-edit-lyrics');
  const btnFont = document.getElementById('np-btn-lyrics-font');
  const showLyricsActions = activeTab === 'lyrics';
  if (btnSearch) btnSearch.style.display = showLyricsActions ? 'inline-flex' : 'none';
  if (btnEdit) btnEdit.style.display = showLyricsActions ? 'inline-flex' : 'none';
  if (btnFont) btnFont.style.display = showLyricsActions ? 'inline-flex' : 'none';

  if (activeTab === 'queue') {
    renderNowPlayingQueue();
  } else if (activeTab === 'lyrics') {
    requestAnimationFrame(() => {
      refreshLyricsViewsNow(true);
      setTimeout(() => refreshLyricsViewsNow(true), 80);
    });
  }
  requestAnimationFrame(() => {
    invalidateWaveMetrics();
    refreshVisualFrame(true);
  });
}

let nativeVideoSyncTimer = null;
let nativeVideoReqToken = 0;
let nativeVideoEventAbort = null;
let isVideoTimelineIndependent = false;
let currentVideoAudioUrl = '';
let currentResolvedVideoId = '';

function getActiveMedia() {
  if (isVideoMode && isVideoTimelineIndependent) {
    const va = document.getElementById('np-video-audio');
    if (va && va.src) return va;
    const nv = document.getElementById('np-native-video');
    if (nv && nv.src) return nv;
  }
  return audio;
}

function stopIndependentVideoAudio() {
  const videoAudio = document.getElementById('np-video-audio');
  if (videoAudio) {
    try {
      videoAudio.pause();
      videoAudio.removeAttribute('src');
      videoAudio.load();
    } catch (_) {}
  }
}

function updateVideoTimelineButtonUI() {
  const btn = document.getElementById('np-video-timeline-btn');
  if (!btn) return;
  if (!isVideoMode || !currentVideoAudioUrl) {
    btn.style.display = 'none';
    return;
  }
  btn.style.display = 'inline-flex';
  btn.classList.toggle('active', isVideoTimelineIndependent);
  btn.textContent = isVideoTimelineIndependent ? 'Video Audio' : 'Synced Audio';
}

function setVideoTimelineMode(independent, { silent = false } = {}) {
  const nativeVideo = document.getElementById('np-native-video');
  const videoAudio = document.getElementById('np-video-audio');
  const useIndependent = Boolean(independent && currentVideoAudioUrl && isVideoMode);
  isVideoTimelineIndependent = useIndependent;
  updateVideoTimelineButtonUI();

  if (useIndependent) {
    // Pause Song Audio without resetting its currentTime so switching back to Song resumes seamlessly
    if (!audio.paused) audio.pause();
    if (videoAudio) {
      if (videoAudio.src !== currentVideoAudioUrl) {
        videoAudio.src = currentVideoAudioUrl;
        videoAudio.load();
      }
      videoAudio.volume = state.isMuted ? 0 : state.volume;
      videoAudio.playbackRate = audio.playbackRate || 1;
      try { videoAudio.currentTime = nativeVideo?.currentTime || 0; } catch (_) {}
      if (state.isPlaying) {
        videoAudio.play().catch(() => {});
      }
    }
    if (nativeVideo && state.isPlaying && nativeVideo.paused && nativeVideo.readyState >= 2) {
      nativeVideo.play().catch(() => {});
    }
    if (state.isPlaying) startVisualAnimLoop();
    if (!silent) showToast('Video has a different timeline — playing video audio');
  } else {
    stopIndependentVideoAudio();
    if (isVideoMode && state.isPlaying && audio.paused && audio.getAttribute('src')) {
      audio.play().catch(() => {});
      startVisualAnimLoop();
    }
    if (!silent) showToast('Synced video with Song Audio');
  }
  lastRenderedSecond = -1;
  lastRenderedDuration = -1;
  refreshVisualFrame(true);
}

function stopNativeVideoSync() {
  if (nativeVideoSyncTimer) {
    clearInterval(nativeVideoSyncTimer);
    nativeVideoSyncTimer = null;
  }
  if (nativeVideoEventAbort) {
    try { nativeVideoEventAbort.abort(); } catch (_) {}
    nativeVideoEventAbort = null;
  }
}

async function loadSyncedNativeVideo(trackOrId, resolutionOverride = null) {
  const nativeVideo = document.getElementById('np-native-video');
  const videoAudio = document.getElementById('np-video-audio');
  const videoFrame = document.getElementById('np-video-frame');
  const loadingPill = document.getElementById('np-video-loading-pill');
  const resSelect = document.getElementById('np-video-res-select');
  const track = (trackOrId && typeof trackOrId === 'object') ? trackOrId : state.currentTrack;
  const videoId = (trackOrId && typeof trackOrId === 'object') ? trackOrId.id : (trackOrId || state.currentTrack?.id);
  if (!nativeVideo || !videoId) return;

  const reqToken = ++nativeVideoReqToken;
  const resolution = resolutionOverride || resSelect?.value || 'auto';
  const keepCurrentTime = resolutionOverride !== null ? (isVideoTimelineIndependent ? (nativeVideo.currentTime || 0) : (audio.currentTime || 0)) : null;

  stopNativeVideoSync();
  if (videoFrame) {
    videoFrame.style.display = 'none';
    videoFrame.src = '';
  }
  nativeVideo.style.display = 'block';
  nativeVideo.muted = true;
  nativeVideo.preload = 'auto';
  nativeVideo.pause();
  if (loadingPill) {
    loadingPill.textContent = resolution === '1080' ? 'Loading 1080p video...' : 'Loading official video...';
    loadingPill.style.display = 'block';
  }

  try {
    const res = await Promise.race([
      window.api.getVideoStreamUrl({
        id: videoId,
        title: track?.title || '',
        artist: track?.artist || '',
        resolution
      }),
      new Promise((_, reject) => setTimeout(() => reject(new Error('Video stream request timed out')), 10000))
    ]);
    if (reqToken !== nativeVideoReqToken || !isVideoMode || state.currentTrack?.id !== videoId) return;
    if (!res?.success || !res.url) throw new Error(res?.error || 'No video stream');

    currentResolvedVideoId = res.resolvedVideoId || videoId;
    currentVideoOffsetSec = Number(res.videoOffsetSec) || 0;
    if (currentResolvedVideoId && currentResolvedVideoId !== videoId && typeof loadSponsorBlockForTrack === 'function') {
      loadSponsorBlockForTrack(currentResolvedVideoId);
    }
    currentVideoAudioUrl = res.videoAudioUrl || '';
    updateVideoTimelineButtonUI();

    nativeVideoEventAbort = new AbortController();
    const { signal } = nativeVideoEventAbort;
    let lastSeekSyncTs = 0;
    let initialSeekDone = false;

    if (videoAudio) {
      videoAudio.addEventListener('playing', () => {
        if (isVideoMode && isVideoTimelineIndependent) startVisualAnimLoop();
      }, { signal });
      videoAudio.addEventListener('ended', () => {
        if (isVideoMode && isVideoTimelineIndependent) btnNext.click();
      }, { signal });
    }

    const loadWatchdog = setTimeout(() => {
      if (reqToken !== nativeVideoReqToken || !isVideoMode) return;
      if (nativeVideo.readyState < 2) {
        hideLoading();
        if (resolution === '1080' || resolution === 'auto') {
          if (resSelect) resSelect.value = '720';
          loadSyncedNativeVideo(track, '720');
        } else if (resolution !== '360') {
          if (resSelect) resSelect.value = '360';
          loadSyncedNativeVideo(track, '360');
        } else {
          nativeVideo.style.display = 'none';
          if (videoFrame) {
            videoFrame.style.display = 'block';
            videoFrame.src = getVideoEmbedUrl(videoId, Math.floor(audio.currentTime || 0));
          }
        }
      }
    }, 10000);
    signal.addEventListener('abort', () => clearTimeout(loadWatchdog), { once: true });
    const hideLoading = () => {
      clearTimeout(loadWatchdog);
      if (loadingPill) loadingPill.style.display = 'none';
    };
    const syncNow = (forceSeek = false) => {
      if (!isVideoMode || reqToken !== nativeVideoReqToken) return;

      // Audio is ALWAYS the master clock so audio never fluctuates or lags!
      const masterAudio = (isVideoTimelineIndependent && videoAudio && videoAudio.src) ? videoAudio : audio;
      if (isVideoTimelineIndependent && videoAudio && videoAudio.src) {
        videoAudio.volume = state.isMuted ? 0 : state.volume;
        videoAudio.playbackRate = audio.playbackRate || 1;
        if (state.isPlaying && videoAudio.paused && videoAudio.readyState >= 2) {
          videoAudio.play().catch(() => {});
        } else if (!state.isPlaying && !videoAudio.paused) {
          videoAudio.pause();
        }
      }

      const rawTarget = (masterAudio.currentTime || 0) + (isVideoTimelineIndependent ? 0 : currentVideoOffsetSec);
      const targetTime = Math.max(0, rawTarget);
      const vDur = Number.isFinite(nativeVideo.duration) && nativeVideo.duration > 0 ? nativeVideo.duration : targetTime;
      const clampedTarget = Math.min(vDur, targetTime);

      if (nativeVideo.readyState >= 1 && !nativeVideo.seeking) {
        const drift = Math.abs((nativeVideo.currentTime || 0) - clampedTarget);
        const now = Date.now();
        const shouldSeek = forceSeek || (!initialSeekDone && targetTime > 0.2) || (drift > 0.65 && (now - lastSeekSyncTs) > 1500 && nativeVideo.readyState >= 3);
        if (shouldSeek) {
          initialSeekDone = true;
          lastSeekSyncTs = now;
          try { nativeVideo.currentTime = clampedTarget; } catch (_) {}
        }
      }

      nativeVideo.playbackRate = masterAudio.playbackRate || 1;
      if (!masterAudio.paused && nativeVideo.paused && nativeVideo.readyState >= 2) {
        nativeVideo.play().catch(() => {});
      } else if (masterAudio.paused && !nativeVideo.paused) {
        nativeVideo.pause();
      }
    };

    nativeVideo.addEventListener('loadedmetadata', () => {
      if (reqToken !== nativeVideoReqToken || !isVideoMode) return;
      const aDur = audio.duration || parseDurationToSeconds(state.currentTrack?.duration) || 0;
      const vDur = Number.isFinite(nativeVideo.duration) ? nativeVideo.duration : 0;
      const timelineDiffers = aDur > 0 && vDur > 0 && Math.abs(vDur - aDur) > 4;

      if (resolutionOverride !== null && keepCurrentTime !== null) {
        try { nativeVideo.currentTime = Math.min(vDur || keepCurrentTime, keepCurrentTime); } catch (_) {}
        if (isVideoTimelineIndependent && videoAudio && videoAudio.src) {
          try { videoAudio.currentTime = nativeVideo.currentTime || 0; } catch (_) {}
        }
      } else if (timelineDiffers && currentVideoAudioUrl) {
        setVideoTimelineMode(true);
      } else {
        setVideoTimelineMode(false, { silent: true });
      }
      syncNow(true);
    }, { once: true, signal });
    nativeVideo.addEventListener('loadeddata', () => { hideLoading(); syncNow(false); }, { signal });
    nativeVideo.addEventListener('canplay', () => { hideLoading(); syncNow(false); if (state.isPlaying && isVideoTimelineIndependent) startVisualAnimLoop(); }, { signal });
    nativeVideo.addEventListener('playing', () => { hideLoading(); if (isVideoTimelineIndependent) startVisualAnimLoop(); }, { signal });
    nativeVideo.addEventListener('pause', () => {
      if (isVideoMode && isVideoTimelineIndependent && !state.isPlaying) {
        refreshVisualFrame(true);
      }
    }, { signal });
    nativeVideo.addEventListener('seeked', () => { hideLoading(); syncNow(false); }, { signal });
    nativeVideo.addEventListener('ended', () => {
      if (isVideoMode && isVideoTimelineIndependent) {
        btnNext.click();
      }
    }, { signal });
    nativeVideo.addEventListener('waiting', () => {
      if (loadingPill && isVideoMode) {
        loadingPill.textContent = 'Buffering video...';
        loadingPill.style.display = 'block';
      }
    }, { signal });
    nativeVideo.addEventListener('error', () => {
      hideLoading();
      if (reqToken !== nativeVideoReqToken || !isVideoMode) return;
      if (resolution === '1080' || resolution === 'auto') {
        if (resSelect) resSelect.value = '720';
        showToast('1080p stream unavailable for this video, switching to 720p');
        loadSyncedNativeVideo(track, '720');
      } else if (resolution !== '360') {
        if (resSelect) resSelect.value = '360';
        loadSyncedNativeVideo(track, '360');
      }
    }, { once: true, signal });

    nativeVideo.src = res.url;
    nativeVideo.load();
    nativeVideoSyncTimer = setInterval(() => syncNow(false), 300);
  } catch (err) {
    console.warn('Native video stream unavailable, trying YouTube embed fallback:', err?.message || err);
    if (loadingPill) loadingPill.style.display = 'none';
    if (reqToken !== nativeVideoReqToken || !isVideoMode) return;
    if (resolution === '1080') {
      if (resSelect) resSelect.value = '720';
      return loadSyncedNativeVideo(track, '720');
    }
    nativeVideo.style.display = 'none';
    if (videoFrame) {
      videoFrame.style.display = 'block';
      videoFrame.src = getVideoEmbedUrl(videoId, Math.floor(audio.currentTime || 0));
    }
  }
}

function setSongVideoMode(mode) {
  const songBtn = document.getElementById('np-mode-song-btn');
  const videoBtn = document.getElementById('np-mode-video-btn');
  const coverCont = document.getElementById('np-cover-container');
  const videoCont = document.getElementById('np-video-container');
  const videoFrame = document.getElementById('np-video-frame');
  const nativeVideo = document.getElementById('np-native-video');
  const loadingPill = document.getElementById('np-video-loading-pill');

  if (mode === 'video') {
    if (!state.currentTrack?.id) {
      showToast('Select a song first to view video');
      return;
    }
    isVideoMode = true;
    npFullscreen?.classList.add('video-mode');
    songBtn?.classList.remove('active');
    songBtn?.removeAttribute('selected');
    videoBtn?.classList.add('active');
    videoBtn?.setAttribute('selected', '');
    if (coverCont) coverCont.style.display = 'none';
    if (videoCont) videoCont.style.display = 'flex';
    loadSyncedNativeVideo(state.currentTrack);
    refreshVisualFrame(true);
    updatePlayPauseUI();
    syncVideoMuteButtonUI();
  } else {
    isVideoMode = false;
    npFullscreen?.classList.remove('video-mode');
    currentVideoOffsetSec = 0;
    nativeVideoReqToken++;
    const wasIndependent = isVideoTimelineIndependent;
    const videoAudio = document.getElementById('np-video-audio');
    const videoLeftOffTime = wasIndependent ? (videoAudio?.currentTime || nativeVideo?.currentTime || 0) : 0;
    isVideoTimelineIndependent = false;
    currentVideoAudioUrl = '';
    stopIndependentVideoAudio();
    updateVideoTimelineButtonUI();

    songBtn?.classList.add('active');
    songBtn?.setAttribute('selected', '');
    videoBtn?.classList.remove('active');
    videoBtn?.removeAttribute('selected');
    if (videoCont) videoCont.style.display = 'none';
    if (coverCont) coverCont.style.display = 'block';
    if (loadingPill) loadingPill.style.display = 'none';
    if (document.fullscreenElement === document.getElementById('np-video-wrapper')) {
      document.exitFullscreen().catch(() => {});
    }

    stopNativeVideoSync();
    stopVideoPlaybackTicker();
    if (nativeVideo) {
      try {
        nativeVideo.pause();
        nativeVideo.removeAttribute('src');
        nativeVideo.load();
      } catch (_) {}
      nativeVideo.style.display = 'none';
    }
    if (videoFrame) {
      try { sendVideoCommand('pauseVideo'); } catch (_) {}
      videoFrame.src = '';
    }
    if (wasIndependent && audio.getAttribute('src')) {
      const aDur = Number.isFinite(audio.duration) && audio.duration > 0 ? audio.duration : videoLeftOffTime;
      const resumeAt = Math.max(0, Math.min(aDur, videoLeftOffTime));
      try { audio.currentTime = resumeAt; } catch (_) {}
      if (state.isPlaying && audio.paused) {
        audio.play().catch(() => {});
        startVisualAnimLoop();
      }
    }
    lastRenderedSecond = -1;
    lastRenderedDuration = -1;
    refreshVisualFrame(true);
  }
}

document.getElementById('np-mode-song-btn')?.addEventListener('click', () => setSongVideoMode('song'));
document.getElementById('np-mode-video-btn')?.addEventListener('click', () => setSongVideoMode('video'));
document.getElementById('np-video-timeline-btn')?.addEventListener('click', (e) => {
  e.stopPropagation();
  if (!isVideoMode || !currentVideoAudioUrl) return;
  setVideoTimelineMode(!isVideoTimelineIndependent);
});
document.getElementById('np-video-play-btn')?.addEventListener('click', (e) => {
  e.stopPropagation();
  btnPlayPause.click();
});
document.getElementById('np-video-mute-btn')?.addEventListener('click', (e) => {
  e.stopPropagation();
  btnMute.click();
});
document.getElementById('np-video-res-select')?.addEventListener('change', (e) => {
  e.stopPropagation();
  if (isVideoMode && state.currentTrack) {
    loadSyncedNativeVideo(state.currentTrack, e.target.value);
  }
});
function toggleVideoFullscreen() {
  const wrapper = document.getElementById('np-video-wrapper');
  if (!wrapper) return;
  if (document.fullscreenElement === wrapper) {
    document.exitFullscreen().catch(() => {});
  } else {
    wrapper.requestFullscreen().catch(() => {});
  }
}
document.getElementById('np-video-fullscreen-btn')?.addEventListener('click', (e) => {
  e.stopPropagation();
  toggleVideoFullscreen();
});
document.addEventListener('fullscreenchange', () => {
  const wrapper = document.getElementById('np-video-wrapper');
  const isFs = Boolean(wrapper && document.fullscreenElement === wrapper);
  const fsEnter = document.getElementById('np-video-fs-enter');
  const fsExit = document.getElementById('np-video-fs-exit');
  if (fsEnter && fsExit) {
    fsEnter.style.display = isFs ? 'none' : 'block';
    fsExit.style.display = isFs ? 'block' : 'none';
  }
});
document.getElementById('np-video-click-overlay')?.addEventListener('click', (e) => {
  e.preventDefault();
  e.stopPropagation();
  const wasPaused = audio.paused;
  btnPlayPause.click();
  showVideoIndicator(wasPaused ? 'play' : 'pause');
});
document.getElementById('np-video-click-overlay')?.addEventListener('dblclick', (e) => {
  e.preventDefault();
  e.stopPropagation();
  toggleVideoFullscreen();
});

let npCloseTimer = null;

function openNowPlaying() {
  if (!npFullscreen) return;
  if (npCloseTimer) {
    clearTimeout(npCloseTimer);
    npCloseTimer = null;
  }
  document.body.classList.add('now-playing-open');
  const bottomBar = document.querySelector('.player-bar');
  if (bottomBar) bottomBar.style.display = 'none';
  npFullscreen.style.display = 'flex';
  void npFullscreen.offsetWidth;
  npFullscreen.classList.add('open');
  if ((settings.playerDesign || 'expressive') === 'rustle' && window.innerWidth > 860) {
    setNowPlayingTab('lyrics');
  }
  syncNowPlayingUI();
  requestAnimationFrame(() => {
    invalidateWaveMetrics();
    refreshVisualFrame(true);
    refreshLyricsViewsNow(true, true);
  });
}

function closeNowPlaying() {
  if (!npFullscreen) return;
  const animVid = document.getElementById('np-animated-cover');
  if (animVid && !animVid.paused) {
    try { animVid.pause(); } catch (_) {}
  }
  document.body.classList.remove('now-playing-open');
  const bottomBar = document.querySelector('.player-bar');
  if (bottomBar) bottomBar.style.display = '';
  npFullscreen.classList.remove('open');
  if (npCloseTimer) clearTimeout(npCloseTimer);
  npCloseTimer = setTimeout(() => {
    if (!npFullscreen.classList.contains('open')) {
      npFullscreen.style.display = 'none';
    }
    npCloseTimer = null;
  }, 380);
}

btnFullscreen?.addEventListener('click', () => {
  if (isNowPlayingOpen()) closeNowPlaying();
  else openNowPlaying();
});
document.getElementById('player-thumb-trigger')?.addEventListener('click', openNowPlaying);
document.getElementById('player-thumb')?.addEventListener('click', (e) => {
  e.stopPropagation();
  openNowPlaying();
});
document.querySelector('.player-meta')?.addEventListener('click', (e) => {
  if (settings.clickBarToExpand === false) return;
  if (e.target.closest('button, a, .clickable-artist-link')) return;
  openNowPlaying();
});
btnCollapseNp?.addEventListener('click', closeNowPlaying);
npFullscreen?.querySelector('.np-sheet-grabber')?.addEventListener('click', closeNowPlaying);

npTabCover?.addEventListener('click', () => setNowPlayingTab('cover'));
npTabLyrics?.addEventListener('click', () => setNowPlayingTab('lyrics'));
npTabQueue?.addEventListener('click', () => setNowPlayingTab('queue'));

document.getElementById('np-open-queue-drawer')?.addEventListener('click', () => {
  closeNowPlaying();
  openDrawer('queue');
});

let animatedCoverReqToken = 0;
let lastAnimatedTrackId = null;

function clearAnimatedCoverUI() {
  const animVid = document.getElementById('np-animated-cover');
  if (!animVid) return;
  animVid.classList.remove('ready');
  animVid.style.display = 'none';
  try { animVid.pause(); } catch (_) {}
  if (animVid.getAttribute('src')) {
    animVid.removeAttribute('src');
    animVid.load();
  }
  lastAnimatedTrackId = null;
}

async function syncAnimatedCoverForTrack(track) {
  const animVid = document.getElementById('np-animated-cover');
  if (!animVid) return;
  if (!track || !track.id || settings.animatedCovers === false || settings.reducedMotion || isVideoMode) {
    clearAnimatedCoverUI();
    return;
  }

  if (lastAnimatedTrackId === track.id && animVid.getAttribute('src')) {
    animVid.style.display = 'block';
    if (isNowPlayingOpen() && animVid.paused) {
      animVid.play().catch(() => {});
    }
    return;
  }

  const reqToken = ++animatedCoverReqToken;
  clearAnimatedCoverUI();
  lastAnimatedTrackId = track.id;

  let mediaUrl = track.animatedCoverUrl || '';
  if (!mediaUrl && typeof window.api?.getAnimatedCover === 'function') {
    try {
      const res = await window.api.getAnimatedCover({
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        isDownloaded: Boolean(track.isDownloaded),
        isCachedOffline: Boolean(track.isCachedOffline),
        localFilePath: track.localFilePath || ''
      });
      mediaUrl = res?.url || '';
    } catch (_) {}
  }

  if (reqToken !== animatedCoverReqToken || state.currentTrack?.id !== track.id || !mediaUrl || settings.animatedCovers === false || isVideoMode) {
    return;
  }

  track.animatedCoverUrl = mediaUrl;
  animVid.onerror = () => clearAnimatedCoverUI();
  animVid.oncanplay = () => {
    if (reqToken === animatedCoverReqToken && state.currentTrack?.id === track.id) {
      animVid.classList.add('ready');
    }
  };
  animVid.src = mediaUrl;
  animVid.style.display = 'block';
  animVid.play().catch(() => {});
}

// ── Rustle Kawarp WebGL Fullscreen Backdrop ───────────────────────────────────
const kawarpState = {
  gl: null,
  program: null,
  texA: null,
  texB: null,
  uniforms: {},
  lastUrl: '',
  hasA: false,
  hasB: false,
  blend: 1,
  blendStart: 0,
  time: 0,
  lastFrameMs: 0,
  rafId: 0,
  failed: false,
  ready: false,
  observerInit: false
};

function initKawarpGL(canvas) {
  if (kawarpState.ready || kawarpState.failed || !canvas) return kawarpState.ready;
  try {
    const gl = canvas.getContext('webgl', { alpha: true, antialias: false, depth: false, stencil: false, preserveDrawingBuffer: false });
    if (!gl) { kawarpState.failed = true; return false; }

    const vsSrc = `
      attribute vec2 a_pos;
      varying vec2 v_uv;
      void main() {
        v_uv = a_pos * 0.5 + 0.5;
        v_uv.y = 1.0 - v_uv.y;
        gl_Position = vec4(a_pos, 0.0, 1.0);
      }
    `;
    const fsSrc = `
      precision highp float;
      uniform sampler2D u_a;
      uniform sampler2D u_b;
      uniform float u_blend;
      uniform float u_time;
      uniform float u_intensity;
      uniform float u_scale;
      uniform float u_saturation;
      uniform float u_dim;
      uniform float u_contrast;
      varying vec2 v_uv;

      vec3 mod289(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
      vec2 mod289(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
      vec3 permute(vec3 x) { return mod289(((x * 34.0) + 1.0) * x); }
      float snoise(vec2 v) {
        const vec4 C = vec4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
        vec2 i = floor(v + dot(v, C.yy));
        vec2 x0 = v - i + dot(i, C.xx);
        vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
        vec4 x12 = x0.xyxy + C.xxzz;
        x12.xy -= i1;
        i = mod289(i);
        vec3 p = permute(permute(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
        vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
        m = m * m; m = m * m;
        vec3 x = 2.0 * fract(p * C.www) - 1.0;
        vec3 h = abs(x) - 0.5;
        vec3 ox = floor(x + 0.5);
        vec3 a0 = x - ox;
        m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
        vec3 g;
        g.x = a0.x * x0.x + h.x * x0.y;
        g.yz = a0.yz * x12.xz + h.yz * x12.yw;
        return 130.0 * dot(m, g);
      }

      void main() {
        vec2 uv = (v_uv - 0.5) / u_scale + 0.5;
        float t = u_time * 0.065;
        float centerWeight = 1.0 - smoothstep(0.0, 0.72, length(uv - 0.5));
        float n1 = snoise(uv * 0.35 + vec2(t, t * 0.7));
        float n2 = snoise(uv * 0.35 + vec2(-t * 0.8, t * 0.5) + vec2(50.0, 50.0));
        float n3 = snoise(uv * 0.9 + vec2(t * 1.2, -t) + vec2(100.0, 0.0));
        float n4 = snoise(uv * 0.9 + vec2(-t, t * 1.1) + vec2(0.0, 100.0));
        vec2 warp = vec2(n1 * 0.65 + n3 * 0.35, n2 * 0.65 + n4 * 0.35) * centerWeight;
        vec2 w = clamp(uv + warp * u_intensity, 0.0, 1.0);

        vec3 color = mix(texture2D(u_b, w).rgb, texture2D(u_a, w).rgb, u_blend);
        vec2 c = v_uv - 0.5;
        color *= 1.0 - dot(c, c) * 0.32;
        float gray = dot(color, vec3(0.299, 0.587, 0.114));
        color = mix(vec3(gray), color, u_saturation);
        color = (color - 0.5) * u_contrast + 0.5;
        color = clamp(color * u_dim, 0.0, 1.0);
        gl_FragColor = vec4(color, 1.0);
      }
    `;

    const compile = (type, src) => {
      const s = gl.createShader(type);
      gl.shaderSource(s, src);
      gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
      return s;
    };
    const prog = gl.createProgram();
    gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
    gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
    gl.useProgram(prog);

    const buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
    const posLoc = gl.getAttribLocation(prog, 'a_pos');
    gl.enableVertexAttribArray(posLoc);
    gl.vertexAttribPointer(posLoc, 2, gl.FLOAT, false, 0, 0);

    const mkTex = () => {
      const t = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, t);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([18, 22, 34, 255]));
      return t;
    };

    kawarpState.gl = gl;
    kawarpState.program = prog;
    kawarpState.texA = mkTex();
    kawarpState.texB = mkTex();
    kawarpState.uniforms = {
      a: gl.getUniformLocation(prog, 'u_a'),
      b: gl.getUniformLocation(prog, 'u_b'),
      blend: gl.getUniformLocation(prog, 'u_blend'),
      time: gl.getUniformLocation(prog, 'u_time'),
      intensity: gl.getUniformLocation(prog, 'u_intensity'),
      scale: gl.getUniformLocation(prog, 'u_scale'),
      saturation: gl.getUniformLocation(prog, 'u_saturation'),
      dim: gl.getUniformLocation(prog, 'u_dim'),
      contrast: gl.getUniformLocation(prog, 'u_contrast')
    };
    kawarpState.ready = true;
    return true;
  } catch (err) {
    kawarpState.failed = true;
    return false;
  }
}

function kickKawarpLoop() {
  if (kawarpState.rafId || !kawarpState.ready || kawarpState.failed) return;
  kawarpState.lastFrameMs = performance.now();
  const tick = (now) => {
    kawarpState.rafId = 0;
    const fs = document.getElementById('now-playing-fullscreen');
    const canvas = document.getElementById('np-kawarp-canvas');
    if (!fs || !canvas || !fs.classList.contains('open') || document.body.classList.contains('no-blur') || !kawarpState.hasA) {
      return;
    }
    const dt = Math.min(0.05, Math.max(0, (now - kawarpState.lastFrameMs) / 1000));
    kawarpState.lastFrameMs = now;
    const isPlaying = document.body.classList.contains('is-playing');
    kawarpState.time += dt * (isPlaying ? 1.0 : 0.14);

    if (kawarpState.blend < 1) {
      const p = Math.min(1, (now - kawarpState.blendStart) / 850);
      kawarpState.blend = p < 0.5 ? 2 * p * p : 1 - Math.pow(-2 * p + 2, 2) / 2;
    }

    const gl = kawarpState.gl;
    const w = Math.max(240, Math.min(480, Math.floor(canvas.clientWidth * 0.35)));
    const h = Math.max(160, Math.min(320, Math.floor(canvas.clientHeight * 0.35)));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
      gl.viewport(0, 0, w, h);
    }

    gl.useProgram(kawarpState.program);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, kawarpState.texA);
    gl.uniform1i(kawarpState.uniforms.a, 0);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, kawarpState.texB);
    gl.uniform1i(kawarpState.uniforms.b, 1);

    const isRustle = fs.getAttribute('data-player-design') === 'rustle';
    gl.uniform1f(kawarpState.uniforms.blend, kawarpState.hasB ? kawarpState.blend : 1.0);
    gl.uniform1f(kawarpState.uniforms.time, kawarpState.time);
    gl.uniform1f(kawarpState.uniforms.intensity, isRustle ? 0.44 : 0.32);
    gl.uniform1f(kawarpState.uniforms.scale, 1.18);
    gl.uniform1f(kawarpState.uniforms.saturation, isRustle ? 1.82 : 1.45);
    gl.uniform1f(kawarpState.uniforms.dim, isRustle ? 0.56 : 0.42);
    gl.uniform1f(kawarpState.uniforms.contrast, 1.12);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

    if (isPlaying || kawarpState.blend < 1) {
      kawarpState.rafId = requestAnimationFrame(tick);
    }
  };
  kawarpState.rafId = requestAnimationFrame(tick);
}

function updateKawarpBackdrop(url) {
  const canvas = document.getElementById('np-kawarp-canvas');
  const fs = document.getElementById('now-playing-fullscreen');
  if (!canvas || !fs) return;
  if (!kawarpState.observerInit) {
    kawarpState.observerInit = true;
    const obs = new MutationObserver(() => {
      if (fs.classList.contains('open')) kickKawarpLoop();
    });
    obs.observe(fs, { attributes: true, attributeFilter: ['class', 'data-player-design'] });
    const bodyObs = new MutationObserver(() => {
      if (document.body.classList.contains('is-playing') && fs.classList.contains('open')) kickKawarpLoop();
    });
    bodyObs.observe(document.body, { attributes: true, attributeFilter: ['class'] });
  }
  if (!url) {
    canvas.style.opacity = '0';
    return;
  }
  if (url === kawarpState.lastUrl && kawarpState.hasA) {
    canvas.style.opacity = '1';
    kickKawarpLoop();
    return;
  }
  if (!initKawarpGL(canvas)) {
    canvas.style.opacity = '0';
    return;
  }
  kawarpState.lastUrl = url;
  const img = new Image();
  img.crossOrigin = 'anonymous';
  img.onload = () => {
    try {
      const off = document.createElement('canvas');
      off.width = 64;
      off.height = 64;
      const ctx = off.getContext('2d');
      ctx.filter = 'blur(6px) saturate(1.25)';
      ctx.drawImage(img, -4, -4, 72, 72);
      const gl = kawarpState.gl;
      if (kawarpState.hasA) {
        const tmp = kawarpState.texB;
        kawarpState.texB = kawarpState.texA;
        kawarpState.texA = tmp;
        kawarpState.hasB = true;
      }
      gl.bindTexture(gl.TEXTURE_2D, kawarpState.texA);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, off);
      kawarpState.hasA = true;
      kawarpState.blend = kawarpState.hasB ? 0 : 1;
      kawarpState.blendStart = performance.now();
      canvas.style.opacity = '1';
      kickKawarpLoop();
    } catch (_) {
      canvas.style.opacity = '0';
    }
  };
  img.onerror = () => {
    canvas.style.opacity = '0';
  };
  img.src = url;
}

function syncNowPlayingUI() {
  if (!state.currentTrack) return;
  const track = state.currentTrack;
  const coverImg = document.getElementById('np-cover-img');
  const ambientBg = document.getElementById('np-ambient-bg');
  const trackTitle = document.getElementById('np-track-title');
  const trackArtist = document.getElementById('np-track-artist');
  const trackAlbum = document.getElementById('np-track-album');
  const trackYear = document.getElementById('np-track-year');
  const trackDurationPill = document.getElementById('np-track-duration-pill');

  const hiResThumb = upgradeCover(track.thumbnail, 1200);
  const needsYtCrop = isYtVideoThumb(hiResThumb);
  if (coverImg) {
    coverImg.onerror = () => handleCoverError(coverImg);
    coverImg.classList.toggle('yt-crop-letterbox', needsYtCrop);
    if (track.id && track.id !== lastNpTrackId) {
      lastNpTrackId = track.id;
      coverImg.classList.add('art-switching');
      setTimeout(() => {
        coverImg.src = hiResThumb;
        coverImg.classList.remove('art-switching');
      }, 110);
    } else {
      coverImg.src = hiResThumb;
    }
  }
  syncAnimatedCoverForTrack(track);
  const npTotal = document.getElementById('np-time-total');
  if (npTotal && !(audio.duration > 0)) {
    npTotal.textContent = track.duration || '0:00';
  }
  if (ambientBg) {
    ambientBg.style.backgroundImage = hiResThumb && hiResThumb !== 'assets/icon.png' ? `url("${hiResThumb}")` : 'none';
    if (typeof updateKawarpBackdrop === 'function') {
      updateKawarpBackdrop(hiResThumb && hiResThumb !== 'assets/icon.png' ? hiResThumb : '');
    }
  }

  if (trackTitle) trackTitle.textContent = track.title || 'OpenTune';

  if (trackArtist) {
    trackArtist.innerHTML = renderArtistLinksHtml(track);
    bindArtistLinksInContainer(trackArtist, track, () => closeNowPlaying());
  }

  if (trackAlbum) {
    if (track.album) {
      trackAlbum.style.display = 'inline-flex';
      trackAlbum.textContent = track.album;
      trackAlbum.title = `Open album: ${track.album}`;
      trackAlbum.onclick = () => {
        closeNowPlaying();
        navigateToAlbumFromTrack(track);
      };
    } else {
      trackAlbum.style.display = 'none';
      trackAlbum.onclick = null;
    }
  }

  if (trackYear) {
    if (track.year) {
      trackYear.style.display = 'inline-flex';
      trackYear.textContent = track.year;
    } else {
      trackYear.style.display = 'none';
    }
  }

  if (trackDurationPill) {
    if (track.duration) {
      trackDurationPill.style.display = 'inline-flex';
      trackDurationPill.textContent = track.duration;
    } else {
      trackDurationPill.style.display = 'none';
    }
  }

  const qualMap = { max: 'MAX • Highest', high: 'M4A • 256 kbps', standard: 'OPUS • 160 kbps', low: 'AAC • 64 kbps' };
  const qualLabel = qualMap[settings.audioQuality] || 'OPUS • 160 kbps';
  const formatPill = document.getElementById('np-track-format-pill');
  if (formatPill) {
    formatPill.textContent = qualLabel;
    formatPill.onclick = () => openSongInfoModal(track);
  }
  const timelineCodecPill = document.getElementById('np-timeline-codec-pill');
  if (timelineCodecPill) {
    timelineCodecPill.textContent = qualLabel.replace(' • ', ' ');
    timelineCodecPill.onclick = () => openSongInfoModal(track);
  }

  const npViewsBadge = document.getElementById('np-track-views-badge');
  const npViewsText = document.getElementById('np-track-views-text');
  const npLikesBadge = document.getElementById('np-track-likes-badge');
  const npLikesText = document.getElementById('np-track-likes-text');

  let cachedStats = null;
  try {
    cachedStats = JSON.parse(localStorage.getItem('opentune_track_stats_' + track.id) || 'null');
  } catch (_) {}

  const currentViews = track.views || track.plays || cachedStats?.views;
  const currentLikes = track.likes || cachedStats?.likes;

  if (npViewsBadge && npViewsText) {
    if (currentViews) {
      const vStr = typeof currentViews === 'number' ? formatCompactNumber(currentViews) + ' views' : String(currentViews);
      npViewsText.textContent = vStr;
      npViewsBadge.style.display = 'inline-flex';
      npViewsBadge.title = `Total Views / Plays: ${typeof currentViews === 'number' ? Number(currentViews).toLocaleString() : currentViews}`;
      npViewsBadge.onclick = () => openSongInfoModal(track);
    } else {
      npViewsBadge.style.display = 'none';
      npViewsBadge.onclick = null;
    }
  }

  if (npLikesBadge && npLikesText) {
    if (currentLikes) {
      const lStr = typeof currentLikes === 'number' ? formatCompactNumber(currentLikes) + ' likes' : String(currentLikes);
      npLikesText.textContent = lStr;
      npLikesBadge.style.display = 'inline-flex';
      npLikesBadge.title = `Total Likes: ${typeof currentLikes === 'number' ? Number(currentLikes).toLocaleString() : currentLikes}`;
      npLikesBadge.onclick = () => openSongInfoModal(track);
    } else {
      npLikesBadge.style.display = 'none';
      npLikesBadge.onclick = null;
    }
  }

  if (isVideoMode && track.id) {
    const videoFrame = document.getElementById('np-video-frame');
    if (videoFrame && !videoFrame.src.includes(track.id)) {
      videoCurrentTime = 0;
      videoDuration = parseDurationToSeconds(track.duration) || 0;
      videoFrame.src = getVideoEmbedUrl(track.id, 0);
      state.isPlaying = true;
      startVideoPlaybackTicker();
      updatePlayPauseUI();
      try { audio.pause(); } catch (_) {}
    }
  }

  const _npVolFill = document.getElementById('np-volume-fill');
  if (_npVolFill) _npVolFill.style.width = state.isMuted ? '0%' : `${(state.volume ?? 1) * 100}%`;
  if (typeof syncAodOverlay === 'function') syncAodOverlay();

  updatePlayPauseUI();
  updateLikeButtonUI();
  updateShuffleRepeatUI();
  updateNpDownloadButtonState(track.id);
  if (npQueueContainer && npQueueContainer.style.display !== 'none') {
    renderNowPlayingQueue();
  }
}

document.getElementById('np-play-pause-btn')?.addEventListener('click', () => btnPlayPause.click());
document.getElementById('np-prev-btn')?.addEventListener('click', () => btnPrev.click());
document.getElementById('np-next-btn')?.addEventListener('click', () => btnNext.click());
document.getElementById('np-shuffle-btn')?.addEventListener('click', () => btnShuffle.click());
document.getElementById('np-repeat-btn')?.addEventListener('click', () => btnRepeat.click());
document.getElementById('np-download-btn')?.addEventListener('click', (e) => {
  if (!state.currentTrack) return;
  downloadTrackWithFeedback(state.currentTrack, e.currentTarget);
});
document.getElementById('np-add-playlist-btn')?.addEventListener('click', () => {
  if (!state.currentTrack) return;
  openAddToPlaylistModal(state.currentTrack);
});
document.getElementById('np-more-btn')?.addEventListener('click', (e) => {
  e.stopPropagation();
  if (!state.currentTrack) return;
  showContextMenu(e, state.currentTrack);
});
document.getElementById('np-quick-queue-btn')?.addEventListener('click', () => setNowPlayingTab('queue'));
document.getElementById('np-quick-lyrics-btn')?.addEventListener('click', () => setNowPlayingTab('lyrics'));
document.getElementById('np-quick-radio-btn')?.addEventListener('click', () => {
  if (state.currentTrack) startRadioFromTrack(state.currentTrack);
});

// Comments Modal (YouTube Comments & User Commenting)
const commentsModal = document.getElementById('comments-modal');
const commentsModalClose = document.getElementById('comments-modal-close');
const commentsList = document.getElementById('comments-list');
const commentsCountBadge = document.getElementById('comments-count-badge');
const commentInput = document.getElementById('comment-input');
const commentPostBtn = document.getElementById('comment-post-btn');
const commentStatusMsg = document.getElementById('comment-status-msg');
let activeCommentsVideoId = '';
let isLoadingMoreComments = false;
let commentsReqToken = 0;

async function openCommentsModal() {
  if (!state.currentTrack?.id) {
    showToast('Select a song to view comments');
    return;
  }
  const reqToken = ++commentsReqToken;
  activeCommentsVideoId = state.currentTrack.id;
  isLoadingMoreComments = false;
  openAppDialog(commentsModal);
  if (commentsCountBadge) commentsCountBadge.textContent = '...';
  if (commentsList) commentsList.innerHTML = '<div class="comments-loading">Loading comments...</div>';
  if (commentStatusMsg) {
    commentStatusMsg.textContent = '';
    commentStatusMsg.style.color = '';
  }
  if (commentInput) commentInput.value = '';

  try {
    const res = await Promise.race([
      window.api.getTrackComments({
        id: state.currentTrack.id,
        resolvedVideoId: currentResolvedVideoId || '',
        title: state.currentTrack.title,
        artist: state.currentTrack.artist,
        preferOfficialVideo: true
      }),
      new Promise((_, reject) => setTimeout(() => reject(new Error('Comment request timed out')), 12000))
    ]);
    if (reqToken !== commentsReqToken) return;
    activeCommentsVideoId = res?.videoId || state.currentTrack.id;
    if (!res || !Array.isArray(res.comments) || res.comments.length === 0) {
      if (commentsList) commentsList.innerHTML = '<div class="comments-empty">No comments found for this video.</div>';
      if (commentsCountBadge) commentsCountBadge.textContent = '0';
      return;
    }

    if (commentsCountBadge) commentsCountBadge.textContent = res.totalCount || String(res.comments.length);
    renderCommentsList(res.comments, false, Boolean(res.hasMore));
  } catch (err) {
    if (reqToken !== commentsReqToken) return;
    if (commentsCountBadge) commentsCountBadge.textContent = '0';
    if (commentsList) commentsList.innerHTML = `<div class="comments-empty">Could not load comments: ${escapeHtml(err.message)}</div>`;
  }
}

function buildCommentItemHtml(c) {
  return `
    <div class="comment-item">
      <img class="comment-avatar" src="${escapeHtml(c.authorAvatar || 'assets/icon.png')}" alt="${escapeHtml(c.author)}" onerror="this.src='assets/icon.png'">
      <div class="comment-body">
        <div class="comment-header-line">
          <span class="comment-author">${escapeHtml(c.author)}</span>
          ${c.isPinned ? '<span class="comment-pinned-badge">Pinned</span>' : ''}
          <span class="comment-time">${escapeHtml(c.publishedTime || '')}</span>
        </div>
        <div class="comment-text">${escapeHtml(c.text)}</div>
        ${c.likeCount && c.likeCount !== '0' ? `
          <div class="comment-footer-line">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M1 21h4V9H1v12zm22-11c0-1.1-.9-2-2-2h-6.31l.95-4.57.03-.32c0-.41-.17-.79-.44-1.06L14.17 1 7.59 7.59C7.22 7.95 7 8.45 7 9v10c0 1.1.9 2 2 2h9c.83 0 1.54-.5 1.84-1.22l3.02-7.05c.09-.23.14-.47.14-.73v-2z"/></svg>
            <span>${escapeHtml(c.likeCount)}</span>
          </div>
        ` : ''}
      </div>
    </div>
  `;
}

function renderCommentsList(comments, append = false, hasMore = false) {
  if (!commentsList) return;
  const oldLoadMore = document.getElementById('comments-load-more-wrap');
  if (oldLoadMore) oldLoadMore.remove();

  const html = comments.map(buildCommentItemHtml).join('');
  if (append) {
    commentsList.insertAdjacentHTML('beforeend', html);
  } else {
    commentsList.innerHTML = html;
  }

  if (hasMore) {
    const wrap = document.createElement('div');
    wrap.id = 'comments-load-more-wrap';
    wrap.style.cssText = 'display:flex;justify-content:center;padding:12px 0;';
    const btn = document.createElement('button');
    btn.id = 'comments-load-more-btn';
    btn.type = 'button';
    btn.className = 'btn-subtle btn-compact';
    btn.textContent = 'Load more comments';
    btn.style.cssText = 'padding:8px 16px;border-radius:999px;border:1px solid rgba(255,255,255,0.16);background:rgba(255,255,255,0.08);color:var(--text-primary,#fff);cursor:pointer;font-size:0.8rem;font-weight:600;';
    btn.addEventListener('click', loadMoreCommentsAction);
    wrap.appendChild(btn);
    commentsList.appendChild(wrap);
  }
}

async function loadMoreCommentsAction() {
  if (isLoadingMoreComments || !activeCommentsVideoId || typeof window.api.getMoreTrackComments !== 'function') return;
  isLoadingMoreComments = true;
  const btn = document.getElementById('comments-load-more-btn');
  if (btn) {
    btn.disabled = true;
    btn.textContent = 'Loading more comments...';
  }
  try {
    const res = await window.api.getMoreTrackComments(activeCommentsVideoId);
    if (res && Array.isArray(res.comments) && res.comments.length > 0) {
      renderCommentsList(res.comments, true, Boolean(res.hasMore));
    } else {
      document.getElementById('comments-load-more-wrap')?.remove();
    }
  } catch (_) {
    if (btn) {
      btn.disabled = false;
      btn.textContent = 'Load more comments';
    }
  } finally {
    isLoadingMoreComments = false;
  }
}

commentsList?.addEventListener('scroll', () => {
  if (isLoadingMoreComments) return;
  const btn = document.getElementById('comments-load-more-btn');
  if (!btn) return;
  if (commentsList.scrollTop + commentsList.clientHeight >= commentsList.scrollHeight - 160) {
    loadMoreCommentsAction();
  }
});

async function postCommentAction() {
  const text = commentInput?.value?.trim();
  if (!text) {
    if (commentStatusMsg) {
      commentStatusMsg.textContent = 'Please enter a comment';
      commentStatusMsg.style.color = '#e57373';
    }
    return;
  }
  if (!state.currentTrack?.id) return;

  if (commentPostBtn) commentPostBtn.disabled = true;
  if (commentStatusMsg) {
    commentStatusMsg.textContent = 'Posting comment...';
    commentStatusMsg.style.color = 'var(--text-muted)';
  }

  try {
    const res = await window.api.postTrackComment(activeCommentsVideoId || state.currentTrack.id, text, {
      title: state.currentTrack.title,
      artist: state.currentTrack.artist
    });
    if (res && res.success) {
      if (commentInput) commentInput.value = '';
      if (commentStatusMsg) {
        commentStatusMsg.textContent = 'Comment posted successfully!';
        commentStatusMsg.style.color = '#81c784';
      }
      showToast('Comment posted! 🎉');
      const newItem = document.createElement('div');
      newItem.className = 'comment-item';
      newItem.innerHTML = `
        <img class="comment-avatar" src="assets/icon.png" alt="You">
        <div class="comment-body">
          <div class="comment-header-line">
            <span class="comment-author">You</span>
            <span class="comment-time">Just now</span>
          </div>
          <div class="comment-text">${escapeHtml(text)}</div>
        </div>
      `;
      commentsList?.prepend(newItem);
    } else {
      throw new Error(res?.error || 'Failed to post comment');
    }
  } catch (err) {
    if (commentStatusMsg) {
      commentStatusMsg.textContent = err.message || 'Login required to post comments';
      commentStatusMsg.style.color = '#e57373';
    }
  } finally {
    if (commentPostBtn) commentPostBtn.disabled = false;
  }
}

document.getElementById('np-comments-btn')?.addEventListener('click', openCommentsModal);
document.getElementById('np-quick-comments-btn')?.addEventListener('click', openCommentsModal);
commentsModalClose?.addEventListener('click', () => {
  closeAppDialog(commentsModal);
});
commentsModal?.addEventListener('click', (e) => {
  if (e.target === commentsModal) closeAppDialog(commentsModal);
});
commentPostBtn?.addEventListener('click', postCommentAction);

// Song Info & Stats Modal (Likes, Dislikes, Rating, Views, Release Date)
const songInfoModal = document.getElementById('song-info-modal');
const songInfoModalClose = document.getElementById('song-info-modal-close');

function formatSongDate(dateStr) {
  if (!dateStr || typeof dateStr !== 'string') return '--';
  const clean = dateStr.trim();
  if (/^\d{4}$/.test(clean)) return clean;
  try {
    const d = new Date(clean);
    if (!isNaN(d.getTime())) {
      return d.toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' });
    }
  } catch (_) {}
  return clean;
}

function formatCompactNumber(num) {
  const n = Number(num);
  if (isNaN(n) || n === 0) return num || '--';
  if (n >= 1e9) return (n / 1e9).toFixed(1).replace(/\.0$/, '') + 'B';
  if (n >= 1e6) return (n / 1e6).toFixed(1).replace(/\.0$/, '') + 'M';
  if (n >= 1e3) return (n / 1e3).toFixed(1).replace(/\.0$/, '') + 'K';
  return n.toLocaleString();
}

async function openSongInfoModal(targetTrack = null) {
  const track = (targetTrack && targetTrack.id) ? targetTrack : state.currentTrack;
  if (!track?.id) {
    showToast('Select a song to view stats & info');
    return;
  }
  openAppDialog(songInfoModal);

  const titleEl = document.getElementById('info-track-title');
  const artistEl = document.getElementById('info-track-artist');
  const coverEl = document.getElementById('info-track-cover');
  const viewsEl = document.getElementById('info-stat-views');
  const viewsBadge = document.getElementById('info-stat-views-badge');
  const likesEl = document.getElementById('info-stat-likes');
  const likesBadge = document.getElementById('info-stat-likes-badge');
  const dislikesEl = document.getElementById('info-stat-dislikes');
  const dislikesBadge = document.getElementById('info-stat-dislikes-badge');
  const ratingEl = document.getElementById('info-stat-rating');
  const ratingBadge = document.getElementById('info-stat-rating-badge');
  const ratingPctEl = document.getElementById('info-rating-pct');
  const ratingFillEl = document.getElementById('info-rating-fill');
  const dateEl = document.getElementById('info-stat-date');
  const formatEl = document.getElementById('info-stat-format');
  const durationEl = document.getElementById('info-stat-duration');
  const descEl = document.getElementById('info-stat-description');
  const qualityBadge = document.getElementById('info-badge-quality');
  const statusBadge = document.getElementById('info-badge-status');

  if (titleEl) titleEl.textContent = track.title || 'Unknown Title';
  if (artistEl) artistEl.textContent = cleanArtistName(track.artist || 'Unknown Artist');

  if (coverEl) {
    const coverSrc = upgradeCover(track.localThumbnail || track.thumbnail, 400);
    coverEl.src = coverSrc;
    coverEl.onerror = function() { this.src = 'assets/icon.png'; };
    const needsCrop = isYtVideoThumb(coverSrc) || isYtVideoThumb(track.thumbnail);
    coverEl.classList.toggle('yt-crop-letterbox', Boolean(needsCrop));
  }

  const qualMap = { max: 'MAX • Highest Available (Best Bitrate)', high: 'M4A • 256 kbps (High Fidelity)', standard: 'OPUS • 160 kbps (Standard)', low: 'AAC • 64 kbps (Data Saver)' };
  if (formatEl) formatEl.textContent = qualMap[settings.audioQuality] || 'OPUS • 160 kbps (Standard)';
  if (durationEl) durationEl.textContent = track.duration || formatTime(audio.duration || 0);

  if (qualityBadge) {
    qualityBadge.textContent = settings.audioQuality === 'max'
      ? 'Max Quality Stream'
      : (settings.audioQuality === 'high' ? 'High-Res Audio • 256k' : (settings.audioQuality === 'low' ? 'Data Saver • 64k' : 'Standard Stream'));
  }
  if (statusBadge) {
    statusBadge.textContent = 'Official Release';
  }

  function applyStatsDetails(details) {
    if (!details) return;
    if (viewsEl) viewsEl.textContent = typeof details.views === 'number' ? Number(details.views).toLocaleString() : (details.views || '--');
    if (viewsBadge) viewsBadge.textContent = details.views ? formatCompactNumber(details.views) : '';

    if (likesEl) likesEl.textContent = typeof details.likes === 'number' ? Number(details.likes).toLocaleString() : (details.likes || '--');
    if (likesBadge) likesBadge.textContent = details.likes ? formatCompactNumber(details.likes) : '';

    if (dislikesEl) dislikesEl.textContent = typeof details.dislikes === 'number' ? Number(details.dislikes).toLocaleString() : (details.dislikes || '--');
    if (dislikesBadge) dislikesBadge.textContent = details.dislikes ? formatCompactNumber(details.dislikes) : '';

    const totalVotes = (Number(details.likes) || 0) + (Number(details.dislikes) || 0);
    let pct = 100;
    if (totalVotes > 0) {
      pct = Math.round(((Number(details.likes) || 0) / totalVotes) * 100);
    } else if (details.rating) {
      pct = Math.round((details.rating / 5) * 100);
    }
    if (ratingEl) ratingEl.textContent = `${pct}% Positive`;
    if (ratingBadge) {
      const score = details.rating ? `★ ${Number(details.rating).toFixed(1)}` : (pct >= 95 ? '★ Superb' : pct >= 80 ? '★ Great' : '★ Good');
      ratingBadge.textContent = score;
    }
    if (ratingPctEl) ratingPctEl.innerHTML = `<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" style="vertical-align: -2px; margin-right: 4px;"><path d="M1 21h4V9H1v12zm22-11c0-1.1-.9-2-2-2h-6.31l.95-4.57.03-.32c0-.41-.17-.79-.44-1.06L14.17 1 7.59 7.59C7.22 7.95 7 8.45 7 9v10c0 1.1.9 2 2 2h9c.83 0 1.54-.5 1.84-1.22l3.02-7.05c.09-.23.14-.47.14-.73v-2z"/></svg>Community Approval: ${pct}%`;
    if (ratingFillEl) ratingFillEl.style.width = `${pct}%`;

    if (dateEl) dateEl.textContent = formatSongDate(details.uploadDate || track.year) || 'Available on YouTube Music';
    if (descEl) descEl.textContent = details.description || 'Offline track profile & metadata loaded.';
  }

  let cachedStats = null;
  try {
    cachedStats = JSON.parse(localStorage.getItem('opentune_track_stats_' + track.id) || 'null');
  } catch (_) {}

  if (cachedStats) {
    applyStatsDetails(cachedStats);
  } else {
    if (viewsEl) viewsEl.textContent = 'Loading...';
    if (viewsBadge) viewsBadge.textContent = '';
    if (likesEl) likesEl.textContent = 'Loading...';
    if (likesBadge) likesBadge.textContent = '';
    if (dislikesEl) dislikesEl.textContent = 'Loading...';
    if (dislikesBadge) dislikesBadge.textContent = '';
    if (ratingEl) ratingEl.textContent = 'Loading...';
    if (ratingBadge) ratingBadge.textContent = '';
    if (dateEl) dateEl.textContent = 'Loading...';
    if (descEl) descEl.textContent = 'Fetching description & metadata...';
  }

  const btnOpenYt = document.getElementById('info-open-yt-btn');
  if (btnOpenYt) {
    btnOpenYt.onclick = () => {
      window.api.openExternalUrl(`https://www.youtube.com/watch?v=${track.id}`);
    };
  }
  const btnCopyStats = document.getElementById('info-copy-details-btn');
  if (btnCopyStats) {
    btnCopyStats.onclick = () => {
      const summaryText = `Track: ${track.title} - ${cleanArtistName(track.artist)}\nRelease: ${dateEl ? dateEl.textContent : ''}\nViews: ${viewsEl ? viewsEl.textContent : ''}\nLikes: ${likesEl ? likesEl.textContent : ''}\nRating: ${ratingEl ? ratingEl.textContent : ''}\nLink: https://www.youtube.com/watch?v=${track.id}`;
      navigator.clipboard.writeText(summaryText)
        .then(() => showToast('Song info & stats copied to clipboard! 📋'))
        .catch(() => showToast('Could not copy to clipboard', 'error'));
    };
  }

  try {
    const details = await window.api.getTrackDetails(track.id, {
      title: track.title,
      artist: track.artist,
      album: track.album,
      thumbnail: track.thumbnail
    });
    if (!details || details.error) return;
    if (details.albumCover && coverEl) {
      coverEl.src = upgradeCover(details.albumCover, 400);
    }
    applyStatsDetails(details);
    try {
      localStorage.setItem('opentune_track_stats_' + track.id, JSON.stringify(details));
    } catch (_) {}
  } catch (err) {
    console.warn('Song info notice:', err.message);
    if (!cachedStats && descEl) descEl.textContent = 'Basic metadata loaded from active playback session.';
  }
}

document.getElementById('np-track-format-pill')?.addEventListener('click', openSongInfoModal);
document.getElementById('np-quick-info-btn')?.addEventListener('click', openSongInfoModal);
songInfoModalClose?.addEventListener('click', () => {
  closeAppDialog(songInfoModal);
});
songInfoModal?.addEventListener('click', (e) => {
  if (e.target === songInfoModal) closeAppDialog(songInfoModal);
});

// Sleep Timer System (Matching OpenTune Android SleepTimer)
let sleepTimerId = null;
let sleepTimerMinutesLeft = 0;
let sleepTimerMode = null; // 'minutes' | 'end_of_track' | null

function setSleepTimer(val) {
  if (sleepTimerId) {
    clearInterval(sleepTimerId);
    sleepTimerId = null;
  }

  const ind = document.getElementById('player-sleep-indicator');
  const npBadge = document.getElementById('np-sleep-badge');

  if (val === '0' || !val) {
    sleepTimerMode = null;
    sleepTimerMinutesLeft = 0;
    if (ind) ind.style.display = 'none';
    if (npBadge) npBadge.style.display = 'none';
    return;
  }

  if (val === 'end_of_track') {
    sleepTimerMode = 'end_of_track';
    if (ind) { ind.style.display = 'inline'; ind.textContent = 'End'; }
    if (npBadge) { npBadge.style.display = 'inline'; npBadge.textContent = 'End'; }
    return;
  }

  const mins = parseInt(val, 10);
  if (!mins) return;
  sleepTimerMode = 'minutes';
  sleepTimerMinutesLeft = mins;

  const updateBadge = () => {
    if (ind) { ind.style.display = 'inline'; ind.textContent = `${sleepTimerMinutesLeft}m`; }
    if (npBadge) { npBadge.style.display = 'inline'; npBadge.textContent = `${sleepTimerMinutesLeft}m`; }
  };
  updateBadge();

  sleepTimerId = setInterval(() => {
    sleepTimerMinutesLeft--;
    if (sleepTimerMinutesLeft <= 0) {
      clearInterval(sleepTimerId);
      sleepTimerId = null;
      sleepTimerMode = null;
      audio.pause();
      state.isPlaying = false;
      updatePlayPauseUI();
      if (ind) ind.style.display = 'none';
      if (npBadge) npBadge.style.display = 'none';
    } else {
      updateBadge();
    }
  }, 60000);
}

const sleepModal = document.getElementById('sleep-timer-modal');
document.getElementById('player-sleep-btn')?.addEventListener('click', () => {
  openAppDialog(sleepModal);
});
document.getElementById('np-sleep-btn')?.addEventListener('click', () => {
  openAppDialog(sleepModal);
});
document.getElementById('sleep-timer-modal-close')?.addEventListener('click', () => {
  closeAppDialog(sleepModal);
});

document.querySelectorAll('.sleep-option-btn').forEach(btn => {
  btn.addEventListener('click', () => {
    setSleepTimer(btn.dataset.minutes);
    closeAppDialog(sleepModal);
  });
});

// Speed & Pitch Tweaker Modal Controller
const speedPitchModal = document.getElementById('speed-pitch-modal');
const speedPitchModalClose = document.getElementById('speed-pitch-modal-close');
const tweakerSpeedSlider = document.getElementById('tweaker-speed-slider');
const tweakerSpeedVal = document.getElementById('tweaker-speed-val');
const tweakerPitchSlider = document.getElementById('tweaker-pitch-slider');
const tweakerPitchVal = document.getElementById('tweaker-pitch-val');
const tweakerPreservePitch = document.getElementById('tweaker-preserve-pitch');
const tweakerResetBtn = document.getElementById('tweaker-reset-btn');

let currentPitchSemitones = 0;

function syncTweakerUI() {
  const curSpeed = audio.playbackRate || 1.0;
  if (tweakerSpeedSlider) tweakerSpeedSlider.value = curSpeed;
  if (tweakerSpeedVal) tweakerSpeedVal.textContent = `${Number(curSpeed).toFixed(2)}x`;
  if (tweakerPitchSlider) tweakerPitchSlider.value = currentPitchSemitones;
  if (tweakerPitchVal) tweakerPitchVal.textContent = currentPitchSemitones === 0 ? '0 st (Natural)' : `${currentPitchSemitones > 0 ? '+' : ''}${currentPitchSemitones} st`;
  if (tweakerPreservePitch) tweakerPreservePitch.checked = audio.preservesPitch !== false;
}

function openSpeedPitchModal() {
  openAppDialog(speedPitchModal);
  syncTweakerUI();
}

function applyTweakerSettings(speed, pitch, preservePitch) {
  const s = Math.max(0.25, Math.min(3.0, Number(speed) || 1.0));
  currentPlaybackSpeed = s;
  audio.playbackRate = s;
  audio.preservesPitch = Boolean(preservePitch);
  currentPitchSemitones = Number(pitch) || 0;

  const label = s === 1.0 && currentPitchSemitones === 0 ? '1.0x' : `${Number(s).toFixed(2)}x`;
  const speedBtn = document.getElementById('player-speed-btn');
  const npSpeedBtn = document.getElementById('np-speed-btn');
  if (speedBtn) speedBtn.textContent = label;
  if (npSpeedBtn) npSpeedBtn.textContent = label;

  syncTweakerUI();
}

tweakerSpeedSlider?.addEventListener('input', (e) => {
  applyTweakerSettings(e.target.value, currentPitchSemitones, tweakerPreservePitch?.checked);
});

tweakerPitchSlider?.addEventListener('input', (e) => {
  const p = Number(e.target.value);
  if (p !== 0 && tweakerPreservePitch) {
    tweakerPreservePitch.checked = false;
  }
  const factor = Math.pow(2, p / 12);
  const baseSpeed = Number(tweakerSpeedSlider?.value || 1.0);
  applyTweakerSettings(baseSpeed * factor, p, false);
});

tweakerPreservePitch?.addEventListener('change', (e) => {
  audio.preservesPitch = e.target.checked;
});

tweakerResetBtn?.addEventListener('click', () => {
  applyTweakerSettings(1.0, 0, true);
  document.querySelectorAll('.preset-chip').forEach(c => c.classList.toggle('active', c.dataset.preset === 'normal'));
  showToast('Speed & pitch reset to default');
});

document.querySelectorAll('.preset-chip').forEach(btn => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.preset-chip').forEach(c => c.classList.remove('active'));
    btn.classList.add('active');
    const preset = btn.dataset.preset;
    if (preset === 'normal') {
      applyTweakerSettings(1.0, 0, true);
    } else if (preset === 'nightcore') {
      applyTweakerSettings(1.25, 3.8, false);
    } else if (preset === 'slowed') {
      applyTweakerSettings(0.85, -2.8, false);
    } else if (preset === 'chipmunk') {
      applyTweakerSettings(1.35, 5.2, false);
    } else if (preset === 'deep') {
      applyTweakerSettings(0.80, -3.8, false);
    }
  });
});

document.getElementById('player-speed-btn')?.addEventListener('click', openSpeedPitchModal);
document.getElementById('np-speed-btn')?.addEventListener('click', openSpeedPitchModal);
speedPitchModalClose?.addEventListener('click', () => {
  closeAppDialog(speedPitchModal);
});
speedPitchModal?.addEventListener('click', (e) => {
  if (e.target === speedPitchModal) closeAppDialog(speedPitchModal);
});

// Google Sign-In & Login Modal (Device Auth + Webview + Cookie)
const loginBtn = document.getElementById('login-btn');
const logoutBtn = document.getElementById('logout-btn');
const userLoggedInBox = document.getElementById('user-logged-in-box');
const userAvatar = document.getElementById('user-avatar');
const userName = document.getElementById('user-name');

const loginModal = document.getElementById('login-modal');
const loginModalClose = document.getElementById('login-modal-close');
const modalGoogleBtn = document.getElementById('modal-google-signin-btn');
const modalCookieInput = document.getElementById('modal-cookie-input');
const modalSaveCookieBtn = document.getElementById('modal-save-cookie-btn');
const modalStatusMsg = document.getElementById('modal-status-msg');

const authTabDevice = document.getElementById('auth-tab-device');
const authTabWebview = document.getElementById('auth-tab-webview');
const authTabCookie = document.getElementById('auth-tab-cookie');
const paneAuthDevice = document.getElementById('pane-auth-device');
const paneAuthWebview = document.getElementById('pane-auth-webview');
const paneAuthCookie = document.getElementById('pane-auth-cookie');

const deviceAuthCode = document.getElementById('device-auth-code');
const deviceAuthCopyBtn = document.getElementById('device-auth-copy-btn');
const deviceAuthCopyText = document.getElementById('device-auth-copy-text');
const deviceAuthOpenBrowserBtn = document.getElementById('device-auth-open-browser-btn');
const deviceAuthStatusText = document.getElementById('device-auth-status-text');

let currentVerificationUrl = 'https://www.google.com/device';
let currentDeviceCode = '';
let deviceAuthActive = false;

function setAuthTab(tab) {
  [authTabDevice, authTabWebview, authTabCookie].forEach(t => t?.classList.remove('active'));
  [paneAuthDevice, paneAuthWebview, paneAuthCookie].forEach(p => { if (p) p.style.display = 'none'; });

  if (tab === 'device') {
    authTabDevice?.classList.add('active');
    if (paneAuthDevice) paneAuthDevice.style.display = 'flex';
    initDeviceAuth();
  } else if (tab === 'webview') {
    authTabWebview?.classList.add('active');
    if (paneAuthWebview) paneAuthWebview.style.display = 'flex';
  } else if (tab === 'cookie') {
    authTabCookie?.classList.add('active');
    if (paneAuthCookie) paneAuthCookie.style.display = 'flex';
  }
}

authTabDevice?.addEventListener('click', () => setAuthTab('device'));
authTabWebview?.addEventListener('click', () => setAuthTab('webview'));
authTabCookie?.addEventListener('click', () => setAuthTab('cookie'));

async function initDeviceAuth() {
  if (deviceAuthActive) return;
  deviceAuthActive = true;
  if (deviceAuthCode) {
    deviceAuthCode.textContent = 'Generating code...';
    deviceAuthCode.style.color = 'var(--accent)';
  }
  if (deviceAuthStatusText) {
    deviceAuthStatusText.textContent = 'Connecting to Google device authorization...';
  }

  try {
    const res = await window.api.startGoogleDeviceAuth();
    if (res && res.success && res.profile) {
      if (deviceAuthStatusText) deviceAuthStatusText.textContent = 'Signed in successfully! Loading library...';
      if (deviceAuthCode) deviceAuthCode.style.color = '#4caf50';
      updateAuthUI(res.profile);
      setTimeout(() => {
        closeAppDialog(loginModal);
      }, 1000);
    } else if (res && res.error) {
      if (deviceAuthStatusText) deviceAuthStatusText.textContent = `Notice: ${res.error}`;
    }
  } catch (err) {
    console.warn('Device auth ended:', err.message);
  } finally {
    deviceAuthActive = false;
  }
}

window.api.onAuthDevicePending((data) => {
  if (data && data.user_code) {
    currentDeviceCode = data.user_code;
    currentVerificationUrl = data.verification_url || 'https://www.google.com/device';
    if (deviceAuthCode) {
      deviceAuthCode.textContent = data.user_code;
    }
    if (deviceAuthStatusText) {
      deviceAuthStatusText.textContent = 'Enter this code on google.com/device in your browser';
    }
  }
});

deviceAuthCopyBtn?.addEventListener('click', () => {
  if (!currentDeviceCode) return;
  navigator.clipboard.writeText(currentDeviceCode).then(() => {
    if (deviceAuthCopyText) deviceAuthCopyText.textContent = 'Copied';
    setTimeout(() => {
      if (deviceAuthCopyText) deviceAuthCopyText.textContent = 'Copy Code';
    }, 2000);
  });
});

deviceAuthOpenBrowserBtn?.addEventListener('click', () => {
  if (currentDeviceCode) {
    navigator.clipboard.writeText(currentDeviceCode).then(() => {
      if (deviceAuthCopyText) deviceAuthCopyText.textContent = 'Copied';
      setTimeout(() => {
        if (deviceAuthCopyText) deviceAuthCopyText.textContent = 'Copy Code';
      }, 2000);
    });
  }
  window.api.openExternalUrl(currentVerificationUrl);
});

function showModalStatus(text, isError = false) {
  if (!modalStatusMsg) return;
  modalStatusMsg.style.display = 'block';
  modalStatusMsg.style.color = isError ? '#ff5252' : '#4caf50';
  modalStatusMsg.textContent = text;
}

function updateAuthUI(profile) {
  const settingsAccName = document.getElementById('settings-account-name');
  const settingsAccDesc = document.getElementById('settings-account-desc');
  const btnSettingsLogin = document.getElementById('btn-settings-login');
  const btnSettingsSync = document.getElementById('btn-settings-sync-library');
  const btnSettingsLogout = document.getElementById('btn-settings-logout');

  if (profile && profile.isLoggedIn) {
    loginBtn.style.display = 'none';
    userLoggedInBox.style.display = 'flex';
    userName.textContent = profile.name || 'YouTube User';
    userAvatar.src = profile.avatar || 'assets/icon.png';
    userLoggedInBox.title = profile.name ? `${profile.name} (YouTube Music)` : 'YouTube Music Account';

    if (settingsAccName) settingsAccName.textContent = profile.name || 'Connected YouTube User';
    if (settingsAccDesc) settingsAccDesc.textContent = profile.email ? `Signed in as ${profile.email}. Library and playlists in sync.` : 'Connected to YouTube Music session. Library and playlists in sync.';
    if (btnSettingsLogin) btnSettingsLogin.style.display = 'none';
    if (btnSettingsSync) btnSettingsSync.style.display = 'inline-flex';
    if (btnSettingsLogout) btnSettingsLogout.style.display = 'inline-flex';

    syncLibrary();
  } else {
    loginBtn.style.display = 'flex';
    userLoggedInBox.style.display = 'none';

    if (settingsAccName) settingsAccName.textContent = 'Guest Mode';
    if (settingsAccDesc) settingsAccDesc.textContent = 'Sign in with your Google Account or sync via cookie to access your YouTube Music library, liked songs, and private playlists.';
    if (btnSettingsLogin) btnSettingsLogin.style.display = 'inline-flex';
    if (btnSettingsSync) btnSettingsSync.style.display = 'none';
    if (btnSettingsLogout) btnSettingsLogout.style.display = 'none';
  }
}

loginBtn.addEventListener('click', () => {
  if (loginModal) {
    openAppDialog(loginModal);
    if (modalStatusMsg) modalStatusMsg.style.display = 'none';
    setAuthTab('device');
  }
});

function closeLoginModal() {
  closeAppDialog(loginModal);
  if (deviceAuthActive) {
    window.api.cancelGoogleDeviceAuth();
    deviceAuthActive = false;
  }
}

loginModalClose?.addEventListener('click', closeLoginModal);

loginModal?.addEventListener('click', (e) => {
  if (e.target === loginModal) {
    closeLoginModal();
  }
});

modalGoogleBtn?.addEventListener('click', async () => {
  showModalStatus('Opening in-app YouTube Music window. Sign in with your Google account...');
  try {
    const res = await window.api.openLoginWindow();
    if (res.success && res.profile) {
      updateAuthUI(res.profile);
      closeAppDialog(loginModal);
    } else if (res.cancelled) {
      showModalStatus('Sign-in window closed.', true);
    }
  } catch (err) {
    showModalStatus(`Login error: ${err.message}`, true);
  }
});

modalSaveCookieBtn?.addEventListener('click', async () => {
  const cookie = (modalCookieInput?.value || '').trim();
  if (!cookie) {
    showModalStatus('Please paste a valid cookie string.', true);
    return;
  }
  showModalStatus('Validating session...');
  try {
    const res = await window.api.saveManualCookie(cookie);
    if (res.success && res.profile) {
      updateAuthUI(res.profile);
      closeAppDialog(loginModal);
    } else {
      showModalStatus(res.error || 'Invalid cookie.', true);
    }
  } catch (err) {
    showModalStatus(`Error: ${err.message}`, true);
  }
});

document.getElementById('modal-open-ytm-cookie-btn')?.addEventListener('click', () => {
  window.api.openExternalUrl('https://music.youtube.com/');
});

document.getElementById('modal-paste-cookie-btn')?.addEventListener('click', async () => {
  try {
    const clip = (await navigator.clipboard.readText())?.trim();
    if (!clip) {
      showModalStatus('Clipboard is empty. Copy the Cookie header from music.youtube.com first.', true);
      return;
    }
    const input = document.getElementById('modal-cookie-input');
    if (input) input.value = clip;
    document.getElementById('modal-save-cookie-btn')?.click();
  } catch (err) {
    showModalStatus('Could not read clipboard automatically — paste into the box above.', true);
  }
});

logoutBtn.addEventListener('click', async () => {
  await window.api.signOut();
  updateAuthUI({ isLoggedIn: false });
});

window.api.onAuthChanged((profile) => {
  updateAuthUI(profile);
  if (profile?.isLoggedIn) {
    syncLibrary();
  } else {
    cachedYtPlaylists = [];
    loadPlaylists();
  }
});

let isLibrarySyncRunning = false;

async function syncLibrary() {
  if (isLibrarySyncRunning) return;
  isLibrarySyncRunning = true;
  try {
    const lib = await getSharedLibrary();
    if (Array.isArray(lib?.playlists)) {
      cachedYtPlaylists = lib.playlists;
    }
    if (lib.likedSongs && lib.likedSongs.length > 0) {
      let addedAny = false;
      lib.likedSongs.forEach(track => {
        if (!state.likedSongs.has(track.id)) {
          state.likedSongs.add(track.id);
          state.likedSongsData.push(track);
          addedAny = true;
        }
      });
      if (addedAny) {
        localStorage.setItem('opentune_liked_songs', JSON.stringify(state.likedSongsData));
        updateLibraryBentoCounts();
        if (document.getElementById('view-liked')?.classList.contains('active')) {
          renderLikedSongs();
        }
      }
    }

    // Two-way real-time sync for all linked local <-> YouTube Music playlists
    const localLinked = getLocalPlaylists().filter(p => p.remoteId && p.autoSync !== false);
    for (const pl of localLinked) {
      await syncLinkedPlaylist(pl.id, { quiet: true });
    }

    const playlistsViewActive = document.getElementById('view-playlists')?.classList.contains('active');
    await loadPlaylists({
      skipDiskScan: !playlistsViewActive,
      ytPlaylistsOverride: Array.isArray(lib?.playlists) ? lib.playlists : null
    });
  } catch (err) {
    console.error('Library sync error:', err);
  } finally {
    isLibrarySyncRunning = false;
  }
}

// 10-Band Web Audio Equalizer Engine
const EQ_STORAGE_KEY = 'opentune_eq';
const EQ_BANDS = [
  { freq: 32, label: '32', type: 'lowshelf' },
  { freq: 64, label: '64', type: 'peaking' },
  { freq: 125, label: '125', type: 'peaking' },
  { freq: 250, label: '250', type: 'peaking' },
  { freq: 500, label: '500', type: 'peaking' },
  { freq: 1000, label: '1K', type: 'peaking' },
  { freq: 2000, label: '2K', type: 'peaking' },
  { freq: 4000, label: '4K', type: 'peaking' },
  { freq: 8000, label: '8K', type: 'peaking' },
  { freq: 16000, label: '16K', type: 'highshelf' }
];

const EQ_PRESETS = {
  flat: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  bass: [7, 6, 5, 3, 1, 0, 0, 0, 1, 2],
  treble: [0, 0, 0, 0, 1, 2, 4, 5, 6, 7],
  vocal: [-2, -1, 0, 2, 4, 5, 4, 2, 0, -1],
  rock: [5, 4, 2, 0, -1, 1, 3, 4, 5, 5],
  electronic: [6, 5, 2, 0, -2, 1, 2, 4, 5, 6],
  acoustic: [4, 3, 2, 1, 2, 2, 3, 3, 2, 1],
  latenight: [3, 2, 0, -1, 1, 2, 2, 1, 0, -2]
};

let eqState = {
  enabled: false,
  preset: 'flat',
  gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
};
let eqAudioCtx = null;
let eqMediaSource = null;
let eqFilters = [];

function loadEqState() {
  try {
    const raw = localStorage.getItem(EQ_STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (typeof parsed.enabled === 'boolean') eqState.enabled = parsed.enabled;
      if (parsed.preset) eqState.preset = parsed.preset;
      if (Array.isArray(parsed.gains) && parsed.gains.length === 10) {
        eqState.gains = parsed.gains.map(v => Math.max(-12, Math.min(12, Number(v) || 0)));
      }
    }
  } catch (_) {}
}

function saveEqState() {
  try {
    localStorage.setItem(EQ_STORAGE_KEY, JSON.stringify(eqState));
  } catch (_) {}
}

function applyEqGains() {
  if (eqFilters.length === 10) {
    EQ_BANDS.forEach((_, idx) => {
      const targetGain = eqState.enabled ? (eqState.gains[idx] || 0) : 0;
      eqFilters[idx].gain.value = targetGain;
    });
  }
  ['header-eq-btn', 'player-eq-btn', 'np-eq-btn'].forEach(id => {
    document.getElementById(id)?.classList.toggle('active', Boolean(eqState.enabled));
  });
}

let eqGainNode = null;
let eqCompressorNode = null;

function applyAudioDspNodes() {
  try {
    if (eqGainNode && eqAudioCtx) {
      const db = Math.max(0, Math.min(6, Number(settings.loudnessBoost) || 0));
      eqGainNode.gain.setTargetAtTime(Math.pow(10, db / 20), eqAudioCtx.currentTime, 0.04);
    }
    if (eqCompressorNode && eqAudioCtx) {
      const normOn = settings.audioNormalization !== false;
      eqCompressorNode.threshold.setTargetAtTime(normOn ? -20 : 0, eqAudioCtx.currentTime, 0.04);
      eqCompressorNode.ratio.setTargetAtTime(normOn ? 4 : 1, eqAudioCtx.currentTime, 0.04);
    }
  } catch (_) {}
}

function ensureEqualizerReady() {
  try {
    const isEqActive = Boolean(eqState.enabled || (Number(settings?.loudnessBoost) > 0));
    // ONLY connect Web Audio API if equalizer or loudness boost is actually enabled!
    // When inactive, HTML5 audio plays natively directly through the hardware audio pipeline (zero suspension risks)
    if (!isEqActive && !eqAudioCtx) return;

    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;

    if (!eqAudioCtx) {
      eqAudioCtx = new AudioCtx();
      eqMediaSource = eqAudioCtx.createMediaElementSource(audio);
      eqFilters = EQ_BANDS.map((band) => {
        const filter = eqAudioCtx.createBiquadFilter();
        filter.type = band.type;
        filter.frequency.value = band.freq;
        filter.Q.value = 1.4;
        filter.gain.value = 0;
        return filter;
      });
      eqCompressorNode = eqAudioCtx.createDynamicsCompressor();
      eqCompressorNode.knee.value = 18;
      eqCompressorNode.attack.value = 0.004;
      eqCompressorNode.release.value = 0.22;
      eqGainNode = eqAudioCtx.createGain();

      let node = eqMediaSource;
      eqFilters.forEach((f) => {
        node.connect(f);
        node = f;
      });
      node.connect(eqCompressorNode);
      eqCompressorNode.connect(eqGainNode);
      eqGainNode.connect(eqAudioCtx.destination);

      eqAudioCtx.onstatechange = () => {
        if (state.isPlaying && eqAudioCtx && eqAudioCtx.state === 'suspended') {
          eqAudioCtx.resume().catch(() => {});
        }
      };
    }

    if (eqAudioCtx.state === 'suspended') {
      eqAudioCtx.resume().catch(() => {});
    }
    applyEqGains();
    applyAudioDspNodes();
  } catch (err) {
    console.warn('Equalizer init skipped (direct playback active):', err.message);
  }
}

// Global gesture unlock for Web Audio context to ensure instant playback without delay
const unlockAudioContextOnGesture = () => {
  if (eqAudioCtx && eqAudioCtx.state === 'suspended') {
    eqAudioCtx.resume().catch(() => {});
  }
};
window.addEventListener('pointerdown', unlockAudioContextOnGesture, { passive: true });
window.addEventListener('keydown', unlockAudioContextOnGesture, { passive: true });

function renderEqBandsUI() {
  const container = document.getElementById('eq-bands-container');
  const enabledChk = document.getElementById('eq-enabled-checkbox');
  const presetSel = document.getElementById('eq-preset-select');
  if (enabledChk) enabledChk.checked = Boolean(eqState.enabled);
  if (presetSel) presetSel.value = EQ_PRESETS[eqState.preset] ? eqState.preset : 'custom';

  if (!container) return;
  container.innerHTML = '';

  EQ_BANDS.forEach((band, idx) => {
    const col = document.createElement('div');
    col.className = 'eq-band-col';

    const val = eqState.gains[idx] || 0;
    const dbLabel = document.createElement('span');
    dbLabel.className = 'eq-band-db';
    dbLabel.textContent = `${val > 0 ? '+' : ''}${val} dB`;

    const wrap = document.createElement('div');
    wrap.className = 'eq-slider-wrap';

    const slider = document.createElement('input');
    slider.type = 'range';
    slider.className = 'eq-slider';
    slider.min = '-12';
    slider.max = '12';
    slider.step = '1';
    slider.value = String(val);
    slider.title = `${band.label} Hz`;

    slider.addEventListener('input', () => {
      const nextVal = parseInt(slider.value, 10) || 0;
      eqState.gains[idx] = nextVal;
      eqState.preset = 'custom';
      eqState.enabled = true;
      dbLabel.textContent = `${nextVal > 0 ? '+' : ''}${nextVal} dB`;
      if (enabledChk) enabledChk.checked = true;
      if (presetSel) presetSel.value = 'custom';
      ensureEqualizerReady();
      applyEqGains();
      saveEqState();
    });

    const freqLabel = document.createElement('span');
    freqLabel.className = 'eq-band-freq';
    freqLabel.textContent = band.label;

    wrap.appendChild(slider);
    col.appendChild(dbLabel);
    col.appendChild(wrap);
    col.appendChild(freqLabel);
    container.appendChild(col);
  });
}

function openEqModal() {
  const modal = document.getElementById('eq-modal');
  if (!modal) return;
  renderEqBandsUI();
  openAppDialog(modal);
}

function closeEqModal() {
  closeAppDialog(document.getElementById('eq-modal'));
}

function initEqualizerUI() {
  loadEqState();
  applyEqGains();

  document.getElementById('header-eq-btn')?.addEventListener('click', openEqModal);
  document.getElementById('player-eq-btn')?.addEventListener('click', openEqModal);
  document.getElementById('np-eq-btn')?.addEventListener('click', openEqModal);
  document.getElementById('eq-modal-close')?.addEventListener('click', closeEqModal);
  document.getElementById('eq-modal')?.addEventListener('click', (e) => {
    if (e.target === e.currentTarget) closeEqModal();
  });

  document.getElementById('eq-enabled-checkbox')?.addEventListener('change', (e) => {
    eqState.enabled = Boolean(e.target.checked);
    ensureEqualizerReady();
    applyEqGains();
    saveEqState();
  });

  document.getElementById('eq-preset-select')?.addEventListener('change', (e) => {
    const key = e.target.value;
    if (EQ_PRESETS[key]) {
      eqState.preset = key;
      eqState.gains = [...EQ_PRESETS[key]];
      eqState.enabled = key !== 'flat' ? true : eqState.enabled;
      ensureEqualizerReady();
      applyEqGains();
      saveEqState();
      renderEqBandsUI();
    }
  });

  document.getElementById('eq-reset-btn')?.addEventListener('click', () => {
    eqState.preset = 'flat';
    eqState.gains = [...EQ_PRESETS.flat];
    ensureEqualizerReady();
    applyEqGains();
    saveEqState();
    renderEqBandsUI();
    showToast('Equalizer reset to Flat.', 'info');
  });
}

// Global Keyboard Shortcuts
window.addEventListener('keydown', (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
    e.preventDefault();
    searchInput?.focus();
    searchInput?.select();
    return;
  }

  if (e.key === 'Escape') {
    if (typeof closeAodMode === 'function') closeAodMode();
    closeEqModal();
    closeNowPlaying();
    const shortcutsModal = document.getElementById('shortcuts-modal');
    closeAppDialog(shortcutsModal);
    const ctx = document.getElementById('song-context-menu');
    if (ctx) ctx.style.display = 'none';
    return;
  }

  if (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA' || e.target.tagName === 'SELECT') return;

  if (e.code === 'Space') {
    e.preventDefault();
    btnPlayPause.click();
  } else if (e.code === 'ArrowRight') {
    const seekStep = Math.max(1, Number(settings.fastSeek) || 10);
    const activeMedia = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
    if (activeMedia?.duration) {
      activeMedia.currentTime = Math.min(activeMedia.duration, activeMedia.currentTime + seekStep);
    }
  } else if (e.code === 'ArrowLeft') {
    const seekStep = Math.max(1, Number(settings.fastSeek) || 10);
    const activeMedia = (typeof getActiveMedia === 'function') ? getActiveMedia() : audio;
    if (activeMedia?.duration) {
      activeMedia.currentTime = Math.max(0, activeMedia.currentTime - seekStep);
    }
  } else if (e.key === 'a' || e.key === 'A') {
    if (typeof openAodMode === 'function') openAodMode();
  } else if (e.code === 'ArrowUp') {
    setVolume(Math.min(1, state.volume + 0.05));
  } else if (e.code === 'ArrowDown') {
    setVolume(Math.max(0, state.volume - 0.05));
  } else if (e.key === 'n' || e.key === 'N') {
    btnNext.click();
  } else if (e.key === 'p' || e.key === 'P') {
    btnPrev.click();
  } else if (e.key === 'f' || e.key === 'F') {
    if (isNowPlayingOpen()) closeNowPlaying();
    else openNowPlaying();
  } else if (e.key === 'Escape') {
    if (isNowPlayingOpen()) {
      closeNowPlaying();
    } else if (typeof sideDrawer !== 'undefined' && sideDrawer?.classList.contains('open')) {
      closeDrawer();
    }
  } else if (e.key === 'e' || e.key === 'E') {
    const eqModal = document.getElementById('eq-modal');
    if (isAppDialogOpen(eqModal)) closeEqModal();
    else openEqModal();
  } else if (e.key === 'i' || e.key === 'I') {
    toggleMiniPlayerMode();
  } else if (e.key === '/') {
    e.preventDefault();
    searchInput?.focus();
    searchInput?.select();
  } else if (e.key === 'm' || e.key === 'M') {
    btnMute.click();
  } else if (e.key === 'l' || e.key === 'L') {
    openDrawer('lyrics');
  } else if (e.key === 'q' || e.key === 'Q') {
    openDrawer('queue');
  } else if (e.key === 's' || e.key === 'S') {
    btnShuffle.click();
  } else if (e.key === 'r' || e.key === 'R') {
    btnRepeat.click();
  } else if (e.key === '?') {
    const sm = document.getElementById('shortcuts-modal');
    if (sm) sm.style.display = 'flex';
  }
});

// Settings Hub & Accessibility Engine
const defaultSettings = {
  darkMode: 'dark',
  accentColor: '#ED5564',
  dynamicTheme: true,
  randomTheme: false,
  liquidGlass: true,
  disableBlur: false,
  fontFamily: 'poppins',
  showHomeChips: true,
  gridCellSize: 'medium',
  showLibraryBento: true,
  playerDesign: 'expressive',
  playerBg: 'blur',
  playerButtons: 'tonal',
  artShape: 'rounded',
  artRadius: 16,
  cropThumbnails: true,
  hidePlayerThumb: false,
  sliderStyle: 'wavy',
  lyricsAnim: 'apple',
  lyricsBlur: true,
  lyricsAlign: 'center',
  lyricsSize: 24,
  lyricsFont: 'default',
  lyricsSpacing: 1.35,
  lyricsAutoScroll: true,
  lyricsClickSeek: true,
  smoothAnimations: true,
  downloadPath: '',
  audioQuality: 'standard',
  audioNormalization: true,
  loudnessBoost: 0,
  crossfade: 5,
  fastSeek: 10,
  autoplayRadio: true,
  persistentQueue: true,
  permanentShuffle: false,
  autoDownloadOnLike: false,
  skipSilence: false,
  sponsorblock: true,
  pauseOnZeroVol: false,
  autoSkipOnError: true,
  artistSplitSymbols: ', & feat. ft. x /',
  stopOnClose: true,
  pauseHistory: false,
  highContrast: false,
  largeText: false,
  reducedMotion: false,
  country: 'US',
  filterExplicit: false,
  aodStyle: 'ambient',
  aodArtShape: 'rounded',
  aodBtnStyle: 'rounded',
  aodRelSize: 100,
  aodDarkness: 82,
  aodShowClock: true,
  aodShowTitle: true,
  aodShowArtist: true,
  aodShowTime: true,
  aodShowProgress: true,
  aodShowControls: true,
  uiThemeStyle: 'default',
  sidebarStyle: 'default',
  compactSidebar: false,
  clickBarToExpand: true,
  audioOutputId: '',
  showPlayedInQueue: false,
  pipAlwaysOnTop: true,
  trackNotifications: false,
  animatedCovers: true
};

const PALETTE_SWATCH_COLORS = ['#ED5564', '#1DB954', '#00E5FF', '#8E44AD', '#FF9F1C', '#E74C3C', '#2ECC71', '#FF6B8B'];
const GRID_MIN_MAP = { big: '220px', medium: '185px', compact: '142px' };
const ART_RADIUS_MAP = { sharp: '4px', rounded: '16px', squircle: '28px', circle: '50%' };

let settings = { ...defaultSettings };
let defaultDownloadDirCache = '';
window.addEventListener('resize', () => {
  if (typeof refreshVisualFrame === 'function') refreshVisualFrame();
});

function loadSettings() {
  try {
    const raw = localStorage.getItem('opentune_settings');
    if (raw) {
      const saved = JSON.parse(raw);
      settings = { ...defaultSettings, ...saved };
      if (!saved.playerDesign || saved.playerDesign === 'cinematic') settings.playerDesign = 'expressive';
    }
  } catch (_) {}
  if (settings.randomTheme) {
    settings.accentColor = PALETTE_SWATCH_COLORS[Math.floor(Math.random() * PALETTE_SWATCH_COLORS.length)];
  }
  applySettings();
}

function saveSettings() {
  localStorage.setItem('opentune_settings', JSON.stringify(settings));
  applySettings();
  if (typeof syncSettingsUI === 'function') {
    syncSettingsUI();
  }
}

function applyAccentColorVars(hex) {
  const c = hex || '#ED5564';
  const [r, g, b] = parseColorToRgb(c);
  applyThemeRgbAccent(r, g, b);
  const b1 = document.getElementById('ambient-blob-1');
  const b2 = document.getElementById('ambient-blob-2');
  if (!settings.dynamicTheme || !state.currentTrack?.thumbnail) {
    if (b1) b1.style.background = `radial-gradient(circle, rgba(${r},${g},${b},0.42) 0%, transparent 70%)`;
    if (b2) b2.style.background = `radial-gradient(circle, rgba(${r},${g},${b},0.22) 0%, transparent 70%)`;
  }
}

function setElementValue(id, value) {
  const el = document.getElementById(id);
  if (!el) return;
  if (el.type === 'checkbox') el.checked = Boolean(value);
  else el.value = String(value);
}

function applySettings() {
  document.body.classList.toggle('pure-black', settings.darkMode === 'pure-black');
  document.body.classList.toggle('light-theme', settings.darkMode === 'light');
  const isStudioTheme = settings.uiThemeStyle === 'studio';
  document.body.classList.toggle('compact-sidebar', isStudioTheme ? true : Boolean(settings.compactSidebar));
  document.body.dataset.playerDesign = settings.playerDesign || 'expressive';
  document.body.dataset.uiTheme = settings.uiThemeStyle || 'default';
  document.body.dataset.sidebarStyle = settings.sidebarStyle || ((settings.uiThemeStyle === 'rustle' || settings.uiThemeStyle === 'rustle-black' || settings.uiThemeStyle === 'bitchord') ? 'rustle' : 'default');
  if (typeof renderRustleSidebarPlaylists === 'function') renderRustleSidebarPlaylists();
  if (typeof updateStudioDashboardHeader === 'function') updateStudioDashboardHeader();

  const isRustleTheme = (settings.uiThemeStyle === 'rustle' || settings.uiThemeStyle === 'rustle-black' || settings.uiThemeStyle === 'bitchord');
  const c = settings.accentColor || (isStudioTheme ? '#FF5A1F' : isRustleTheme ? '#fa233b' : '#ED5564');
  applyAccentColorVars(c);
  if (settings.dynamicTheme && state.currentTrack?.thumbnail) {
    extractAlbumColors(upgradeCover(state.currentTrack.thumbnail, 120));
  }

  const blurOff = Boolean(settings.disableBlur) || !settings.liquidGlass;
  document.body.classList.toggle('no-blur', blurOff);
  document.body.classList.toggle('liquid-glass', Boolean(settings.liquidGlass) && !settings.disableBlur);

  const FONT_FAMILY_MAP = {
    poppins: "'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    jakarta: "'Plus Jakarta Sans', 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    inter: "'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif",
    outfit: "'Outfit', 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    montserrat: "'Montserrat', 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    'roboto-flex': "'Roboto Flex', 'Roboto', -apple-system, BlinkMacSystemFont, sans-serif",
    'space-grotesk': "'Space Grotesk', 'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    playfair: "'Playfair Display', Georgia, 'Times New Roman', serif",
    jetbrains: "'JetBrains Mono', Consolas, 'Courier New', monospace",
    system: "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif"
  };
  const chosenFont = FONT_FAMILY_MAP[settings.fontFamily] || FONT_FAMILY_MAP.poppins;
  document.documentElement.style.setProperty('--font-family', chosenFont);
  document.body.style.fontFamily = chosenFont;

  const LYRICS_FONT_CSS = {
    default: chosenFont,
    'sf-pro': "-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Inter', sans-serif",
    poppins: "'Poppins', -apple-system, BlinkMacSystemFont, sans-serif",
    jakarta: "'Plus Jakarta Sans', 'Poppins', sans-serif",
    serif: "'Playfair Display', Georgia, 'Times New Roman', serif",
    'space-grotesk': "'Space Grotesk', 'Poppins', sans-serif",
    jetbrains: "'JetBrains Mono', Consolas, monospace"
  };
  const lyricsFontKey = settings.lyricsFont || 'default';
  document.documentElement.style.setProperty('--lyrics-font-family', LYRICS_FONT_CSS[lyricsFontKey] || chosenFont);
  const npFontBtn = document.getElementById('np-btn-lyrics-font');
  if (npFontBtn) {
    const labels = { default: 'Aa Default', 'sf-pro': 'Aa SF Pro', poppins: 'Aa Poppins', jakarta: 'Aa Jakarta', serif: 'Aa Serif', 'space-grotesk': 'Aa Grotesk', jetbrains: 'Aa Mono' };
    npFontBtn.textContent = labels[lyricsFontKey] || 'Aa Font';
  }

  document.documentElement.style.setProperty('--grid-min-col', GRID_MIN_MAP[settings.gridCellSize] || '185px');
  const effectiveRadius = settings.artShape === 'circle'
    ? '50%'
    : (Number.isFinite(Number(settings.artRadius)) ? `${settings.artRadius}px` : (ART_RADIUS_MAP[settings.artShape] || '16px'));
  document.documentElement.style.setProperty('--art-radius', effectiveRadius);

  document.documentElement.style.setProperty('--lyrics-font-size', `${Math.max(16, Math.min(34, Number(settings.lyricsSize) || 24))}px`);
  document.documentElement.style.setProperty('--lyrics-line-height', String(Math.max(1.1, Math.min(1.8, Number(settings.lyricsSpacing) || 1.35))));

  document.body.classList.toggle('hide-home-chips', settings.showHomeChips === false);
  document.body.classList.toggle('hide-library-bento', settings.showLibraryBento === false);
  document.body.classList.toggle('hide-player-thumb', Boolean(settings.hidePlayerThumb));
  document.body.classList.toggle('no-crop-thumbs', settings.cropThumbnails === false);
  document.body.classList.toggle('high-contrast', !!settings.highContrast);
  document.body.classList.toggle('large-text', !!settings.largeText);
  document.body.classList.toggle('reduced-motion', !!settings.reducedMotion);
  document.body.dataset.sliderStyle = settings.sliderStyle || 'wavy';
  document.body.dataset.playerButtons = settings.playerButtons || 'tonal';
  document.body.classList.toggle('lyrics-no-blur', settings.lyricsBlur === false);
  document.body.classList.toggle('smooth-animations', settings.smoothAnimations !== false && !settings.reducedMotion);

  const wantShowPlayed = Boolean(settings.showPlayedInQueue);
  if (state.showPlayedInQueue !== wantShowPlayed) {
    state.showPlayedInQueue = wantShowPlayed;
    if (typeof renderQueue === 'function') renderQueue();
  }

  const targetSink = settings.audioOutputId || '';
  if (typeof audio !== 'undefined' && typeof audio.setSinkId === 'function') {
    if (audio.sinkId !== targetSink) {
      audio.setSinkId(targetSink).catch(() => {});
    }
  }
  if (typeof eqAudioCtx !== 'undefined' && eqAudioCtx && typeof eqAudioCtx.setSinkId === 'function') {
    eqAudioCtx.setSinkId(targetSink).catch(() => {});
  }

  const npOverlay = document.getElementById('now-playing-fullscreen');
  if (npOverlay) {
    npOverlay.dataset.playerDesign = settings.playerDesign || 'expressive';
    npOverlay.dataset.playerBg = settings.playerBg || 'blur';
  }

  ['lyrics-drawer-view', 'np-lyrics-content'].forEach((lyrId) => {
    const el = document.getElementById(lyrId);
    if (el) {
      el.dataset.anim = settings.lyricsAnim || 'apple';
      el.dataset.align = settings.lyricsAlign || 'center';
    }
  });

  const dlDisplay = document.getElementById('setting-download-path-display');
  if (dlDisplay) dlDisplay.textContent = settings.downloadPath || defaultDownloadDirCache || 'Downloads/OpenTune';

  const valLabels = [
    ['setting-art-radius-val', `${settings.artRadius ?? 16}px`],
    ['setting-lyrics-size-val', `${settings.lyricsSize ?? 24}px`],
    ['setting-lyrics-spacing-val', `${Number(settings.lyricsSpacing ?? 1.35).toFixed(2).replace(/\.00$/, '')}x`],
    ['setting-loudness-boost-val', `+${settings.loudnessBoost ?? 0} dB`],
    ['setting-aod-darkness-val', `${settings.aodDarkness ?? 82}%`],
    ['bento-sub-appearance', `${settings.darkMode === 'light' ? 'Light' : settings.darkMode === 'pure-black' ? 'AMOLED' : 'Dark'} • ${settings.dynamicTheme ? 'Dynamic' : 'Palette'}`],
    ['bento-sub-player', `${(settings.playerDesign || 'expressive').replace(/^./, (m) => m.toUpperCase())} • ${(settings.sliderStyle || 'wavy').replace(/^./, (m) => m.toUpperCase())} bar`],
    ['bento-sub-aod', `${(settings.aodStyle || 'ambient').replace(/^./, (m) => m.toUpperCase())} • ${settings.aodDarkness ?? 82}% dim`]
  ];
  valLabels.forEach(([id, txt]) => {
    const el = document.getElementById(id);
    if (el) el.textContent = txt;
  });

  // Sync all DOM inputs declaratively
  const controlMap = {
    'setting-ui-theme-style': settings.uiThemeStyle || 'default',
    'setting-dark-mode': settings.darkMode,
    'setting-custom-color': c.startsWith('#') ? c : '#ED5564',
    'setting-dynamic-theme': settings.dynamicTheme,
    'setting-random-theme': !!settings.randomTheme,
    'setting-liquid-glass': settings.liquidGlass,
    'setting-disable-blur': !!settings.disableBlur,
    'setting-font-family': settings.fontFamily,
    'setting-show-home-chips': settings.showHomeChips !== false,
    'setting-grid-size': settings.gridCellSize || 'medium',
    'setting-show-library-bento': settings.showLibraryBento !== false,
    'setting-compact-sidebar': !!settings.compactSidebar,
    'setting-sidebar-style': settings.sidebarStyle || 'default',
    'setting-player-design': settings.playerDesign || 'expressive',
    'setting-player-bg': settings.playerBg || 'blur',
    'setting-player-buttons': settings.playerButtons || 'tonal',
    'setting-art-shape': settings.artShape || 'rounded',
    'setting-art-radius': settings.artRadius ?? 16,
    'setting-crop-thumbs': settings.cropThumbnails !== false,
    'setting-hide-player-thumb': !!settings.hidePlayerThumb,
    'setting-animated-covers': settings.animatedCovers !== false,
    'setting-bar-expand': settings.clickBarToExpand !== false,
    'setting-slider-style': settings.sliderStyle || 'wavy',
    'setting-lyrics-anim': settings.lyricsAnim || 'apple',
    'setting-lyrics-blur': settings.lyricsBlur !== false,
    'setting-lyrics-align': settings.lyricsAlign || 'center',
    'setting-lyrics-size': settings.lyricsSize ?? 24,
    'setting-lyrics-spacing': settings.lyricsSpacing ?? 1.35,
    'setting-lyrics-autoscroll': settings.lyricsAutoScroll !== false,
    'setting-lyrics-click-seek': settings.lyricsClickSeek !== false,
    'setting-smooth-animations': settings.smoothAnimations !== false,
    'setting-audio-quality': settings.audioQuality,
    'setting-audio-output': settings.audioOutputId || '',
    'setting-audio-normalization': settings.audioNormalization !== false,
    'setting-loudness-boost': settings.loudnessBoost ?? 0,
    'setting-crossfade': settings.crossfade,
    'setting-fast-seek': settings.fastSeek ?? 10,
    'setting-autoplay-radio': settings.autoplayRadio,
    'setting-persistent-queue': settings.persistentQueue,
    'setting-permanent-shuffle': !!settings.permanentShuffle,
    'setting-show-played-queue': !!settings.showPlayedInQueue,
    'setting-pip-on-top': settings.pipAlwaysOnTop !== false,
    'setting-track-notifications': !!settings.trackNotifications,
    'setting-auto-dl-like': !!settings.autoDownloadOnLike,
    'setting-skip-silence': !!settings.skipSilence,
    'setting-sponsorblock': settings.sponsorblock !== false,
    'setting-pause-zero-vol': !!settings.pauseOnZeroVol,
    'setting-auto-skip-error': settings.autoSkipOnError !== false,
    'setting-artist-split': settings.artistSplitSymbols || ', & feat. ft. x /',
    'setting-stop-on-close': settings.stopOnClose !== false,
    'setting-pause-history': !!settings.pauseHistory,
    'setting-high-contrast': !!settings.highContrast,
    'setting-large-text': !!settings.largeText,
    'setting-reduced-motion': !!settings.reducedMotion,
    'setting-country': settings.country,
    'setting-filter-explicit': !!settings.filterExplicit,
    'setting-aod-style': settings.aodStyle || 'ambient',
    'setting-aod-art-shape': settings.aodArtShape || 'rounded',
    'setting-aod-btn-style': settings.aodBtnStyle || 'rounded',
    'setting-aod-rel-size': settings.aodRelSize ?? 100,
    'setting-aod-darkness': settings.aodDarkness ?? 82,
    'setting-aod-show-clock': settings.aodShowClock !== false,
    'setting-aod-show-title': settings.aodShowTitle !== false,
    'setting-aod-show-artist': settings.aodShowArtist !== false,
    'setting-aod-show-time': settings.aodShowTime !== false,
    'setting-aod-show-progress': settings.aodShowProgress !== false,
    'setting-aod-show-controls': settings.aodShowControls !== false
  };
  Object.entries(controlMap).forEach(([id, val]) => setElementValue(id, val));

  document.querySelectorAll('.color-swatch').forEach(sw => {
    sw.classList.toggle('active', sw.dataset.color.toLowerCase() === c.toLowerCase());
  });
  document.querySelectorAll('.theme-preset-btn').forEach(btn => {
    const matchMode = btn.dataset.presetMode === settings.darkMode;
    const matchColor = (btn.dataset.presetColor || '').toLowerCase() === c.toLowerCase() && !settings.dynamicTheme;
    const matchStyle = !btn.dataset.presetStyle || btn.dataset.presetStyle === (settings.uiThemeStyle || 'default');
    btn.classList.toggle('active', matchMode && matchColor && matchStyle);
  });

  const expOpenTuneBtn = document.getElementById('btn-exp-opentune');
  const expRustleBtn = document.getElementById('btn-exp-rustle');
  const expRustleBlackBtn = document.getElementById('btn-exp-rustle-black');
  if (expOpenTuneBtn || expRustleBtn || expRustleBlackBtn) {
    const curTheme = settings.uiThemeStyle || 'default';
    const curPlayer = settings.playerDesign || 'expressive';
    expOpenTuneBtn?.classList.toggle('active', curTheme !== 'rustle' && curTheme !== 'rustle-black' && curPlayer !== 'rustle');
    expRustleBtn?.classList.toggle('active', curTheme === 'rustle');
    expRustleBlackBtn?.classList.toggle('active', curTheme === 'rustle-black');
  }

  if (typeof applyAudioDspNodes === 'function') applyAudioDspNodes();
  if (typeof syncNowPlayingUI === 'function' && state.currentTrack) {
    const qualMap = { max: 'MAX • Highest', high: 'M4A • 256 kbps', standard: 'OPUS • 160 kbps', low: 'AAC • 64 kbps' };
    const qualLabel = qualMap[settings.audioQuality] || 'OPUS • 160 kbps';
    const formatPill = document.getElementById('np-track-format-pill');
    if (formatPill) formatPill.textContent = qualLabel;
    const timelineCodecPill = document.getElementById('np-timeline-codec-pill');
    if (timelineCodecPill) timelineCodecPill.textContent = qualLabel.replace(' • ', ' ');
  }
  const _npVolFill = document.getElementById('np-volume-fill');
  if (_npVolFill) _npVolFill.style.width = state.isMuted ? '0%' : `${(state.volume ?? 1) * 100}%`;
  const _settingsTitleEl = document.querySelector('#view-settings .section-title');
  if (_settingsTitleEl) {
    const _catTitles = {
      all: 'General',
      account: 'Account',
      appearance: 'Appearance',
      player: 'Player & Lyrics',
      audio: 'Sound',
      aod: 'Always On Display',
      storage: 'Storage & Data'
    };
    _settingsTitleEl.textContent = isRustleTheme ? (_catTitles[activeSettingsCat] || 'Settings') : 'Settings';
  }
  if (typeof syncAodOverlay === 'function') syncAodOverlay();
}

let activeSettingsCat = 'all';
function applySettingsFilter(cat, rawQuery) {
  if (cat !== undefined && cat !== null) activeSettingsCat = cat || 'all';
  const query = String(rawQuery !== undefined ? rawQuery : (document.getElementById('settings-search-input')?.value || '')).trim().toLowerCase();

  document.querySelectorAll('.settings-bento-card[data-settings-cat], .settings-cat-chips .chip[data-settings-cat], .rustle-settings-tab[data-settings-cat]').forEach((el) => {
    el.classList.toggle('active', el.dataset.settingsCat === activeSettingsCat);
  });

  const isRustleTheme = (settings.uiThemeStyle === 'rustle' || settings.uiThemeStyle === 'rustle-black' || settings.uiThemeStyle === 'bitchord');
  const titleEl = document.querySelector('#view-settings .section-title');
  if (titleEl) {
    const catTitles = {
      all: 'General',
      account: 'Account',
      appearance: 'Appearance',
      player: 'Player & Lyrics',
      audio: 'Sound',
      aod: 'Always On Display',
      storage: 'Storage & Data'
    };
    titleEl.textContent = isRustleTheme ? (catTitles[activeSettingsCat] || 'Settings') : 'Settings';
  }

  const clearBtn = document.getElementById('settings-search-clear');
  if (clearBtn) clearBtn.style.display = query ? 'inline-flex' : 'none';

  document.querySelectorAll('#view-settings .settings-group').forEach((grp) => {
    const grpCat = grp.dataset.cat || 'all';
    const catMatch = (activeSettingsCat === 'all' || grpCat === activeSettingsCat) || Boolean(query);
    if (!catMatch) {
      grp.style.display = 'none';
      return;
    }

    const rowSelector = '.setting-row, .setting-item';
    if (!query) {
      grp.style.display = '';
      grp.querySelectorAll(rowSelector).forEach((item) => { item.style.display = ''; });
      return;
    }

    const headerText = (grp.querySelector('.settings-group-header')?.textContent || '').toLowerCase();
    const headerMatch = headerText.includes(query);
    let anyChildVisible = false;
    grp.querySelectorAll(rowSelector).forEach((item) => {
      const txt = `${item.textContent || ''} ${item.dataset?.search || ''}`.toLowerCase();
      const matched = headerMatch || txt.includes(query);
      item.style.display = matched ? '' : 'none';
      if (matched) anyChildVisible = true;
    });
    grp.style.display = (headerMatch || anyChildVisible) ? '' : 'none';
  });
}

function filterSettingsCategory(cat) {
  applySettingsFilter(cat, undefined);
}

function updateStudioDashboardHeader() {
  const darkDash = document.getElementById('studio-dark-dashboard');
  const hdr = document.getElementById('studio-dashboard-header');
  const isStudio = settings.uiThemeStyle === 'studio';
  const isLight = settings.darkMode === 'light';
  if (darkDash) {
    darkDash.hidden = !(isStudio && !isLight);
    if (isStudio && !isLight && typeof renderStudioDarkDashboard === 'function') {
      renderStudioDarkDashboard();
    }
  }
  if (!hdr) return;
  hdr.hidden = !(isStudio && isLight);
  if (!(isStudio && isLight)) return;
  const likedCount = state.likedSongs?.size ?? state.likedSongsData?.length ?? 0;
  const plCount = (state.playlists || []).length;
  const recCount = (state.history || []).length;
  const qCount = (state.queue || []).length;
  const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = String(val); };
  setTxt('studio-kpi-liked', likedCount);
  setTxt('studio-kpi-liked-badge', `+${Math.min(9, likedCount)}`);
  setTxt('studio-kpi-playlists', plCount);
  setTxt('studio-kpi-home-badge', qCount || 12);
  setTxt('studio-kpi-recent', recCount);
  setTxt('studio-kpi-queue-badge', qCount);
  const nowPill = document.getElementById('studio-tl-now-pill');
  if (nowPill) {
    nowPill.textContent = state.currentTrack?.title ? `${state.currentTrack.title}` : 'Ready to play';
  }
  const dateEl = document.getElementById('studio-tl-date');
  if (dateEl) {
    dateEl.textContent = new Date().toLocaleDateString(undefined, { day: 'numeric', month: 'short' });
  }
}

const SD_ARTISTS = [
  { id: 'luna', name: 'Luna Vale', genres: ['Pop', 'R&B'], avatar: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=240&q=80' },
  { id: 'riff', name: 'Riff Stanton', genres: ['Electronic', 'House'], avatar: 'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=240&q=80' },
  { id: 'zara', name: 'Zara Bloom', genres: ['Indie', 'Pop'], avatar: 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=240&q=80' },
  { id: 'kairo', name: 'Kairo West', genres: ['Hip Hop'], avatar: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=240&q=80' },
  { id: 'jax', name: 'Jax Merd', genres: ['Rock', 'Lo-fi'], avatar: 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=240&q=80' },
];
const SD_SESSIONS = [
  { artist: 'Jax Merd', role: 'Producer / Mixer', type: 'Mix Review', datetime: '28 Mar 2025 • 2:15 pm', status: 'In Progress', badge: 'progress', desc: 'Finalize the mix and master for the album launch.' },
  { artist: 'Zara Bloom', role: 'Artist / Singer', type: 'Contract Sign', datetime: '28 Mar 2025 • 4:00 pm', status: 'Scheduled', badge: 'scheduled', desc: 'Review distribution splits and publishing terms.' },
  { artist: 'Kairo West', role: 'Producer / Beatmaker', type: 'Mastering Session', datetime: '28 Mar 2025 • 6:30 pm', status: 'Upcoming', badge: 'upcoming', desc: 'Check -9 LUFS target across streaming & vinyl masters.' },
  { artist: 'Luna Vale', role: 'Singer / Songwriter', type: 'Vocal Comp', datetime: '28 Mar 2025 • 10:00 am', status: 'Completed', badge: 'completed', desc: 'Locked lead vocal takes and harmonies for Midnight Echoes.' },
];
const sdState = {
  genre: 'All',
  status: 'All',
  artistId: 'luna',
  notes: [
    { sender: 'Jax', time: '2:11 pm', text: 'Pushed the vocal up +1.5 dB on the chorus — check the low end on verse 2.' },
    { sender: 'You', time: '2:13 pm', text: 'Sounds cleaner. Can we tighten the sub around 55 Hz before the master?' },
    { sender: 'Jax', time: '2:14 pm', text: 'Master is hitting -9 LUFS with plenty of headroom. Sending Mix v4 in ten.' },
    { sender: 'You', time: '2:16 pm', text: 'Great, let’s lock it in for the album launch.' },
  ],
};

function renderStudioDarkDashboard() {
  const clock = document.getElementById('sd-clock');
  if (clock) clock.textContent = new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }).toLowerCase();

  const artistsRow = document.getElementById('sd-artists-row');
  const artistsCount = document.getElementById('sd-artists-count');
  if (artistsRow) {
    const list = sdState.genre === 'All'
      ? SD_ARTISTS
      : SD_ARTISTS.filter((a) => a.genres.some((g) => g.toLowerCase() === sdState.genre.toLowerCase()));
    if (artistsCount) artistsCount.textContent = `${list.length} artists`;
    artistsRow.innerHTML = list.map((a, idx) => `
      <div class="sd-artist-card ${sdState.artistId === a.id ? 'active' : ''}" data-sd-artist="${a.id}" style="animation-delay:${idx * 45}ms">
        <img class="sd-artist-avatar" src="${a.avatar}" alt="${a.name}">
        <div class="sd-artist-name">${a.name}</div>
        <div class="sd-tag-row">${a.genres.map((g) => `<span class="sd-tag">${g}</span>`).join('')}</div>
      </div>
    `).join('');
    artistsRow.querySelectorAll('[data-sd-artist]').forEach((el) => {
      el.addEventListener('click', () => {
        sdState.artistId = el.dataset.sdArtist;
        renderStudioDarkDashboard();
      });
    });
  }

  const chatList = document.getElementById('sd-chat-list');
  if (chatList) {
    chatList.innerHTML = sdState.notes.map((m, idx) => `
      <div class="sd-msg ${m.sender === 'You' ? 'you' : 'other'}" style="animation-delay:${Math.min(idx, 5) * 60}ms">
        <div class="sd-msg-meta"><span>${m.sender}</span><span>${m.time}</span></div>
        <div>${m.text}</div>
      </div>
    `).join('');
    chatList.scrollTop = chatList.scrollHeight;
  }

  const sesRow = document.getElementById('sd-sessions-row');
  if (sesRow) {
    const list = sdState.status === 'All' ? SD_SESSIONS : SD_SESSIONS.filter((s) => s.status === sdState.status);
    sesRow.innerHTML = list.map((s, idx) => `
      <div class="sd-session-card" style="animation-delay:${idx * 50}ms">
        <div class="sd-session-top">
          <div><div class="sd-session-artist">${s.artist}</div><div class="sd-session-role">${s.role}</div></div>
          <span class="sd-badge ${s.badge}">${s.status}</span>
        </div>
        <div class="sd-session-title">${s.type}</div>
        <div class="sd-session-time">${s.datetime}</div>
        <div class="sd-session-desc">${s.desc}</div>
      </div>
    `).join('');
  }
}

document.getElementById('sd-genre-bar')?.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-sd-genre]');
  if (!btn) return;
  sdState.genre = btn.dataset.sdGenre;
  document.querySelectorAll('#sd-genre-bar .sd-pill').forEach((p) => p.classList.toggle('active', p === btn));
  renderStudioDarkDashboard();
});
document.getElementById('sd-session-tabs')?.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-sd-status]');
  if (!btn) return;
  sdState.status = btn.dataset.sdStatus;
  document.querySelectorAll('#sd-session-tabs .sd-pill').forEach((p) => p.classList.toggle('active', p === btn));
  renderStudioDarkDashboard();
});
document.getElementById('sd-chat-form')?.addEventListener('submit', (e) => {
  e.preventDefault();
  const inp = document.getElementById('sd-chat-input');
  const txt = inp?.value.trim();
  if (!txt) return;
  const t = new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }).toLowerCase();
  sdState.notes.push({ sender: 'You', time: t, text: txt });
  inp.value = '';
  renderStudioDarkDashboard();
});
document.getElementById('sd-btn-search')?.addEventListener('click', () => document.getElementById('search-input')?.focus());
document.getElementById('sd-btn-notif')?.addEventListener('click', () => showToast('Mix_v4 ready for review', 'info'));
document.getElementById('sd-btn-avatar')?.addEventListener('click', () => switchView('settings'));
document.getElementById('sd-doc-list')?.addEventListener('click', (e) => {
  const doc = e.target.closest('[data-doc]');
  if (doc) showToast(`Opened ${doc.dataset.doc}`, 'info');
});

document.getElementById('studio-new-playlist-btn')?.addEventListener('click', () => {
  document.getElementById('btn-create-playlist')?.click();
});
document.getElementById('studio-tl-next-btn')?.addEventListener('click', () => {
  document.getElementById('btn-next')?.click();
});
document.querySelectorAll('.studio-kpi[data-studio-nav]').forEach((el) => {
  el.addEventListener('click', () => {
    const view = el.dataset.studioNav;
    if (view && typeof switchView === 'function') switchView(view);
  });
});

function initSettingsListeners() {
  const bindings = [
    { id: 'setting-ui-theme-style', key: 'uiThemeStyle', type: 'value', onSet: (v) => {
      if (v === 'rustle' || v === 'rustle-black' || v === 'bitchord' || v === 'studio') {
        settings.playerDesign = 'rustle';
        settings.sidebarStyle = 'rustle';
        settings.sliderStyle = 'standard';
        settings.liquidGlass = true;
        settings.disableBlur = false;
        settings.dynamicTheme = false;
        if (v === 'bitchord') {
          settings.accentColor = settings.darkMode === 'light' ? '#D60017' : '#FA233B';
        } else if (v === 'studio') {
          settings.accentColor = '#FF5A1F';
        }
      } else if (v === 'default') {
        settings.playerDesign = 'expressive';
        settings.sidebarStyle = 'default';
        settings.sliderStyle = 'wavy';
      }
    } },
    { id: 'setting-dark-mode', key: 'darkMode', type: 'value' },
    { id: 'setting-dynamic-theme', key: 'dynamicTheme', type: 'checked' },
    { id: 'setting-random-theme', key: 'randomTheme', type: 'checked' },
    { id: 'setting-liquid-glass', key: 'liquidGlass', type: 'checked', onSet: (v) => { if (v) settings.disableBlur = false; } },
    { id: 'setting-disable-blur', key: 'disableBlur', type: 'checked' },
    { id: 'setting-font-family', key: 'fontFamily', type: 'value' },
    { id: 'setting-show-home-chips', key: 'showHomeChips', type: 'checked' },
    { id: 'setting-grid-size', key: 'gridCellSize', type: 'value' },
    { id: 'setting-show-library-bento', key: 'showLibraryBento', type: 'checked' },
    { id: 'setting-player-design', key: 'playerDesign', type: 'value' },
    { id: 'setting-player-bg', key: 'playerBg', type: 'value' },
    { id: 'setting-player-buttons', key: 'playerButtons', type: 'value' },
    { id: 'setting-art-shape', key: 'artShape', type: 'value', onSet: (v) => {
      const presetRadius = { sharp: 4, rounded: 16, squircle: 28, circle: 44 }[v];
      if (presetRadius !== undefined) settings.artRadius = presetRadius;
    } },
    { id: 'setting-art-radius', key: 'artRadius', type: 'number', event: 'input' },
    { id: 'setting-crop-thumbs', key: 'cropThumbnails', type: 'checked' },
    { id: 'setting-hide-player-thumb', key: 'hidePlayerThumb', type: 'checked' },
    { id: 'setting-slider-style', key: 'sliderStyle', type: 'value', after: () => refreshVisualFrame(true) },
    { id: 'setting-lyrics-anim', key: 'lyricsAnim', type: 'value' },
    { id: 'setting-lyrics-blur', key: 'lyricsBlur', type: 'checked' },
    { id: 'setting-lyrics-align', key: 'lyricsAlign', type: 'value' },
    { id: 'setting-lyrics-size', key: 'lyricsSize', type: 'number', event: 'input' },
    { id: 'setting-lyrics-spacing', key: 'lyricsSpacing', type: 'float', event: 'input' },
    { id: 'setting-lyrics-autoscroll', key: 'lyricsAutoScroll', type: 'checked' },
    { id: 'setting-lyrics-click-seek', key: 'lyricsClickSeek', type: 'checked' },
    { id: 'setting-smooth-animations', key: 'smoothAnimations', type: 'checked' },
    { id: 'setting-audio-quality', key: 'audioQuality', type: 'value' },
    { id: 'setting-audio-normalization', key: 'audioNormalization', type: 'checked' },
    { id: 'setting-loudness-boost', key: 'loudnessBoost', type: 'number', event: 'input' },
    { id: 'setting-crossfade', key: 'crossfade', type: 'number' },
    { id: 'setting-fast-seek', key: 'fastSeek', type: 'number' },
    { id: 'setting-autoplay-radio', key: 'autoplayRadio', type: 'checked' },
    { id: 'setting-persistent-queue', key: 'persistentQueue', type: 'checked' },
    { id: 'setting-permanent-shuffle', key: 'permanentShuffle', type: 'checked', onSet: (v) => {
      if (v) {
        state.isShuffle = true;
        rebuildShuffleBag(state.queueIndex);
        updateShuffleRepeatUI();
      }
    } },
    { id: 'setting-auto-dl-like', key: 'autoDownloadOnLike', type: 'checked' },
    { id: 'setting-skip-silence', key: 'skipSilence', type: 'checked' },
    { id: 'setting-sponsorblock', key: 'sponsorblock', type: 'checked' },
    { id: 'setting-pause-zero-vol', key: 'pauseOnZeroVol', type: 'checked' },
    { id: 'setting-auto-skip-error', key: 'autoSkipOnError', type: 'checked' },
    { id: 'setting-artist-split', key: 'artistSplitSymbols', type: 'value' },
    { id: 'setting-stop-on-close', key: 'stopOnClose', type: 'checked' },
    { id: 'setting-pause-history', key: 'pauseHistory', type: 'checked' },
    { id: 'setting-high-contrast', key: 'highContrast', type: 'checked' },
    { id: 'setting-large-text', key: 'largeText', type: 'checked' },
    { id: 'setting-reduced-motion', key: 'reducedMotion', type: 'checked' },
    { id: 'setting-country', key: 'country', type: 'value' },
    { id: 'setting-filter-explicit', key: 'filterExplicit', type: 'checked' },
    { id: 'setting-aod-style', key: 'aodStyle', type: 'value' },
    { id: 'setting-aod-art-shape', key: 'aodArtShape', type: 'value' },
    { id: 'setting-aod-btn-style', key: 'aodBtnStyle', type: 'value' },
    { id: 'setting-aod-rel-size', key: 'aodRelSize', type: 'number', event: 'input' },
    { id: 'setting-aod-darkness', key: 'aodDarkness', type: 'number', event: 'input' },
    { id: 'setting-aod-show-clock', key: 'aodShowClock', type: 'checked' },
    { id: 'setting-aod-show-title', key: 'aodShowTitle', type: 'checked' },
    { id: 'setting-aod-show-artist', key: 'aodShowArtist', type: 'checked' },
    { id: 'setting-aod-show-time', key: 'aodShowTime', type: 'checked' },
    { id: 'setting-aod-show-progress', key: 'aodShowProgress', type: 'checked' },
    { id: 'setting-aod-show-controls', key: 'aodShowControls', type: 'checked' },
    { id: 'setting-compact-sidebar', key: 'compactSidebar', type: 'checked' },
    { id: 'setting-sidebar-style', key: 'sidebarStyle', type: 'value' },
    { id: 'setting-animated-covers', key: 'animatedCovers', type: 'checked', after: () => {
      if (typeof syncNowPlayingUI === 'function') syncNowPlayingUI();
    } },
    { id: 'setting-bar-expand', key: 'clickBarToExpand', type: 'checked' },
    { id: 'setting-audio-output', key: 'audioOutputId', type: 'value' },
    { id: 'setting-show-played-queue', key: 'showPlayedInQueue', type: 'checked' },
    { id: 'setting-pip-on-top', key: 'pipAlwaysOnTop', type: 'checked', after: (v) => {
      if (state.isMiniPlayer && window.api?.setMiniPlayer) {
        window.api.setMiniPlayer({ enable: true, alwaysOnTop: v !== false });
      }
    } },
    { id: 'setting-track-notifications', key: 'trackNotifications', type: 'checked', onSet: (v) => {
      if (v && typeof Notification !== 'undefined' && Notification.permission === 'default') {
        Notification.requestPermission().catch(() => {});
      }
    } }
  ];

  document.getElementById('btn-exp-opentune')?.addEventListener('click', () => {
    settings.uiThemeStyle = 'default';
    settings.playerDesign = 'expressive';
    settings.sidebarStyle = 'default';
    settings.sliderStyle = 'wavy';
    saveSettings();
    if (npFullscreen?.classList.contains('open')) setNowPlayingTab('cover');
    showToast('Switched to OpenTune Expressive experience', 'success', 2000);
  });
  document.getElementById('btn-exp-rustle')?.addEventListener('click', () => {
    settings.uiThemeStyle = 'rustle';
    settings.playerDesign = 'rustle';
    settings.sidebarStyle = 'rustle';
    settings.compactSidebar = false;
    settings.sliderStyle = 'standard';
    settings.accentColor = '#fa2d48';
    settings.liquidGlass = true;
    settings.disableBlur = false;
    settings.smoothAnimations = true;
    settings.lyricsBlur = true;
    settings.dynamicTheme = false;
    saveSettings();
    if (npFullscreen?.classList.contains('open') && window.innerWidth > 860) setNowPlayingTab('lyrics');
    showToast('Switched to Rustle Liquid Glass experience', 'success', 2000);
  });
  document.getElementById('btn-exp-rustle-black')?.addEventListener('click', () => {
    settings.uiThemeStyle = 'rustle-black';
    settings.playerDesign = 'rustle';
    settings.sidebarStyle = 'rustle';
    settings.compactSidebar = false;
    settings.sliderStyle = 'standard';
    settings.accentColor = '#fa2d48';
    settings.liquidGlass = true;
    settings.disableBlur = false;
    settings.smoothAnimations = true;
    settings.lyricsBlur = true;
    settings.dynamicTheme = false;
    saveSettings();
    if (npFullscreen?.classList.contains('open') && window.innerWidth > 860) setNowPlayingTab('lyrics');
    showToast('Switched to Rustle Black OLED experience', 'success', 2000);
  });

  bindings.forEach((b) => {
    const el = document.getElementById(b.id);
    if (!el) return;
    el.addEventListener(b.event || 'change', (e) => {
      const val = b.type === 'checked'
        ? e.target.checked
        : b.type === 'number'
          ? parseInt(e.target.value, 10)
          : b.type === 'float'
            ? parseFloat(e.target.value)
            : e.target.value;
      settings[b.key] = val;
      if (b.onSet) b.onSet(val);
      saveSettings();
      if (b.after) b.after(val);
    });
  });

  document.querySelectorAll('.settings-bento-card[data-settings-cat], .settings-cat-chips .chip[data-settings-cat], .rustle-settings-tab[data-settings-cat]').forEach((el) => {
    el.addEventListener('click', () => filterSettingsCategory(el.dataset.settingsCat));
  });

  document.querySelectorAll('.color-swatch').forEach(sw => {
    sw.addEventListener('click', () => {
      settings.accentColor = sw.dataset.color;
      settings.dynamicTheme = false; // Selecting a palette swatch switches immediately to chosen color
      saveSettings();
    });
  });

  document.getElementById('setting-custom-color')?.addEventListener('input', (e) => {
    settings.accentColor = e.target.value;
    settings.dynamicTheme = false;
    saveSettings();
  });

  document.getElementById('btn-reset-all-settings')?.addEventListener('click', () => {
    settings = { ...defaultSettings };
    saveSettings();
    showToast('Settings restored to defaults', 'info');
  });

  document.getElementById('btn-launch-aod')?.addEventListener('click', () => openAodMode());
  document.getElementById('btn-launch-aod-group')?.addEventListener('click', () => openAodMode());

  const settingsSearchInput = document.getElementById('settings-search-input');
  const settingsSearchClear = document.getElementById('settings-search-clear');
  settingsSearchInput?.addEventListener('input', (e) => applySettingsFilter(undefined, e.target.value));
  settingsSearchClear?.addEventListener('click', () => {
    if (settingsSearchInput) settingsSearchInput.value = '';
    applySettingsFilter(undefined, '');
    settingsSearchInput?.focus();
  });

  document.querySelectorAll('.theme-preset-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const mode = btn.dataset.presetMode;
      const color = btn.dataset.presetColor;
      const style = btn.dataset.presetStyle;
      if (mode) settings.darkMode = mode;
      if (color) settings.accentColor = color;
      if (style) settings.uiThemeStyle = style;
      if (style === 'bitchord' || style === 'rustle' || style === 'rustle-black' || style === 'studio') {
        settings.playerDesign = 'rustle';
        settings.sidebarStyle = 'rustle';
        settings.sliderStyle = 'standard';
        settings.liquidGlass = true;
        settings.disableBlur = false;
      }
      settings.dynamicTheme = false;
      saveSettings();
      showToast(`Applied ${btn.textContent.trim()} theme`, 'success', 1800);
    });
  });

  const refreshAudioOutputs = async () => {
    const sel = document.getElementById('setting-audio-output');
    if (!sel) return;
    try {
      await customElements.whenDefined('m3e-select').catch(() => {});
      let outputs = [];
      if (navigator.mediaDevices?.enumerateDevices) {
        const devices = await navigator.mediaDevices.enumerateDevices();
        outputs = devices.filter(d => d.kind === 'audiooutput');
      }

      const frag = document.createDocumentFragment();
      const defOpt = document.createElement('m3e-option');
      defOpt.value = '';
      defOpt.textContent = 'System Default Output';
      frag.appendChild(defOpt);

      const seenIds = new Set(['', 'default']);
      outputs.forEach((dev, idx) => {
        if (!dev.deviceId || seenIds.has(dev.deviceId)) return;
        seenIds.add(dev.deviceId);
        const opt = document.createElement('m3e-option');
        opt.value = dev.deviceId;
        opt.textContent = dev.label || `Audio Output ${idx + 1}`;
        frag.appendChild(opt);
      });

      sel.innerHTML = '';
      sel.appendChild(frag);

      const wanted = settings.audioOutputId || '';
      const hasWanted = seenIds.has(wanted);
      const nextVal = hasWanted ? wanted : '';
      Array.from(sel.querySelectorAll('m3e-option')).forEach((opt) => {
        opt.selected = opt.value === nextVal;
      });
      queueMicrotask(() => {
        sel.value = nextVal;
      });
    } catch (_) {}
  };
  refreshAudioOutputs();
  navigator.mediaDevices?.addEventListener?.('devicechange', refreshAudioOutputs);
  document.getElementById('np-aod-btn')?.addEventListener('click', () => openAodMode());

  document.getElementById('btn-choose-download-dir')?.addEventListener('click', async () => {
    try {
      const res = await window.api.chooseDownloadFolder();
      if (!res?.canceled && res?.downloadDir) {
        settings.downloadPath = res.downloadDir;
        saveSettings();
      }
    } catch (err) {
      alert(`Could not change folder: ${err.message}`);
    }
  });

  document.getElementById('btn-open-download-dir')?.addEventListener('click', async () => {
    await window.api.openDownloadFolder(settings.downloadPath || '');
  });

  document.getElementById('btn-reset-download-dir')?.addEventListener('click', async () => {
    try {
      const res = await window.api.setDownloadConfig({ downloadDir: '' });
      settings.downloadPath = '';
      if (res?.defaultDir) defaultDownloadDirCache = res.defaultDir;
      saveSettings();
    } catch (_) {}
  });

  document.getElementById('btn-clear-history-settings')?.addEventListener('click', () => {
    if (confirm('Clear all listening history tracks?')) {
      localStorage.removeItem('opentune_history');
      loadHistory();
      updateLibraryBentoCounts();
      alert('Listening history cleared.');
    }
  });

  document.getElementById('btn-reset-stats-settings')?.addEventListener('click', () => {
    if (confirm('Reset all listening statistics and play counts?')) {
      localStorage.removeItem('opentune_stats');
      loadStats();
      alert('Playback stats have been reset.');
    }
  });

  document.getElementById('btn-clear-cache-settings')?.addEventListener('click', async () => {
    try {
      await window.api.clearCache();
      alert('Audio stream and image cache cleared successfully!');
    } catch (err) {
      alert('Cache clean notice: ' + err.message);
    }
  });

  // Account Settings Actions
  document.getElementById('btn-settings-login')?.addEventListener('click', () => {
    if (loginModal) {
      openAppDialog(loginModal);
      setAuthTab(navigator.platform?.toLowerCase().includes('win') ? 'webview' : 'device');
    }
  });

  // Spotify Import & Account Controls
  const spModal = document.getElementById('spotify-import-modal');
  const spLinkInput = document.getElementById('spotify-import-link-input');
  const spNameInput = document.getElementById('spotify-import-name-input');
  const spProgWrap = document.getElementById('spotify-import-progress-wrap');
  const spStatus = document.getElementById('spotify-import-status');
  const spProgFill = document.getElementById('spotify-import-progress-fill');
  const spStartBtn = document.getElementById('spotify-import-start-btn');
  const spLibWrap = document.getElementById('spotify-library-wrap');
  const spLibList = document.getElementById('spotify-library-list');

  let selectedSpotifySource = null;

  function renderSpotifySessionUI(sessionData) {
    const isLoggedIn = Boolean(sessionData?.isLoggedIn);
    const name = sessionData?.name || 'Spotify User';
    const lib = Array.isArray(sessionData?.library) ? sessionData.library : [];

    const setName = document.getElementById('settings-spotify-name');
    const setDesc = document.getElementById('settings-spotify-desc');
    const setLogin = document.getElementById('btn-settings-spotify-login');
    const setLogout = document.getElementById('btn-settings-spotify-logout');
    if (setName) setName.textContent = isLoggedIn ? `Spotify: ${name}` : 'Spotify Import & Account';
    if (setDesc) setDesc.textContent = isLoggedIn
      ? `Connected (${lib.length} library items available to import).`
      : 'Import public Spotify playlists by link, or sign in to Spotify to transfer your Liked Songs and private playlists.';
    if (setLogin) setLogin.style.display = isLoggedIn ? 'none' : 'inline-flex';
    if (setLogout) setLogout.style.display = isLoggedIn ? 'inline-flex' : 'none';

    const mName = document.getElementById('spotify-modal-acct-name');
    const mSub = document.getElementById('spotify-modal-acct-sub');
    const mLogin = document.getElementById('spotify-modal-login-btn');
    const mLogout = document.getElementById('spotify-modal-logout-btn');
    if (mName) mName.textContent = isLoggedIn ? `Signed in as ${name}` : 'Not signed in to Spotify';
    if (mSub) mSub.textContent = isLoggedIn
      ? 'Pick Liked Songs or any playlist below, or paste a public Spotify link.'
      : 'Public playlist links work without login. Sign in to import Liked Songs & private playlists.';
    if (mLogin) mLogin.style.display = isLoggedIn ? 'none' : 'inline-flex';
    if (mLogout) mLogout.style.display = isLoggedIn ? 'inline-flex' : 'none';

    if (spLibWrap && spLibList) {
      spLibList.innerHTML = '';
      if (isLoggedIn && lib.length > 0) {
        spLibWrap.style.display = 'block';
        lib.forEach((entry) => {
          const row = document.createElement('button');
          row.type = 'button';
          row.className = 'spotify-lib-row';
          row.innerHTML = `
            <img src="${entry.art || 'assets/icon.png'}" alt="">
            <div class="spotify-lib-row-meta">
              <div class="spotify-lib-row-title">${escapeHtmlSafe(entry.name || 'Playlist')}</div>
              <div class="spotify-lib-row-sub">${entry.sourceType === 'liked' ? 'Your Liked Songs' : escapeHtmlSafe(entry.owner || 'Playlist')}${entry.count != null ? ` • ${entry.count} tracks` : ''}</div>
            </div>
          `;
          row.addEventListener('click', () => {
            spLibList.querySelectorAll('.spotify-lib-row').forEach(r => r.classList.remove('selected'));
            row.classList.add('selected');
            selectedSpotifySource = entry;
            if (spLinkInput) {
              spLinkInput.value = entry.sourceType === 'liked'
                ? 'https://open.spotify.com/collection/tracks'
                : `https://open.spotify.com/playlist/${entry.id}`;
            }
            if (spNameInput && (!spNameInput.value.trim() || spNameInput.dataset.auto === '1')) {
              spNameInput.value = entry.name || '';
              spNameInput.dataset.auto = '1';
            }
          });
          spLibList.appendChild(row);
        });
      } else {
        spLibWrap.style.display = 'none';
      }
    }
  }

  async function refreshSpotifySession() {
    if (!window.api?.spotifyGetSession) return;
    try {
      const res = await window.api.spotifyGetSession();
      renderSpotifySessionUI(res);
    } catch (_) {}
  }

  async function openSpotifyImportModal() {
    if (!spModal) return;
    selectedSpotifySource = null;
    if (spProgWrap) spProgWrap.style.display = 'none';
    if (spProgFill) spProgFill.style.width = '0%';
    if (spStartBtn) spStartBtn.disabled = false;
    openAppDialog(spModal);
    await refreshSpotifySession();
  }

  async function handleSpotifyLoginClick() {
    if (!window.api?.spotifyLoginWindow) return;
    showToast('Opening Spotify sign-in window...', 'info', 2500);
    const res = await window.api.spotifyLoginWindow();
    if (res && res.success) {
      renderSpotifySessionUI(res);
      showToast(`Signed in to Spotify as ${res.name || 'User'}`, 'success');
    } else if (res && res.error) {
      showToast(`Spotify sign-in failed: ${res.error}`, 'error');
    }
  }

  async function handleSpotifyLogoutClick() {
    if (!window.api?.spotifyLogout) return;
    await window.api.spotifyLogout();
    renderSpotifySessionUI({ isLoggedIn: false, name: '', library: [] });
    showToast('Disconnected Spotify account', 'info');
  }

  document.getElementById('btn-import-spotify-open')?.addEventListener('click', openSpotifyImportModal);
  document.getElementById('btn-settings-spotify-import')?.addEventListener('click', openSpotifyImportModal);
  document.getElementById('btn-settings-spotify-login')?.addEventListener('click', handleSpotifyLoginClick);
  document.getElementById('btn-settings-spotify-logout')?.addEventListener('click', handleSpotifyLogoutClick);
  document.getElementById('spotify-modal-login-btn')?.addEventListener('click', handleSpotifyLoginClick);
  document.getElementById('spotify-modal-logout-btn')?.addEventListener('click', handleSpotifyLogoutClick);
  document.getElementById('spotify-import-modal-close')?.addEventListener('click', () => closeAppDialog(spModal));
  document.getElementById('spotify-import-cancel-btn')?.addEventListener('click', () => closeAppDialog(spModal));

  spNameInput?.addEventListener('input', () => {
    spNameInput.dataset.auto = '0';
  });

  if (window.api?.onSpotifyImportProgress) {
    window.api.onSpotifyImportProgress((p) => {
      if (!spProgWrap || !spStatus || !spProgFill) return;
      spProgWrap.style.display = 'block';
      if (p.phase === 'fetching') {
        spStatus.textContent = p.title || 'Reading Spotify playlist...';
        spProgFill.style.width = '8%';
      } else if (p.total > 0) {
        const pct = Math.max(8, Math.round((p.done / p.total) * 100));
        spProgFill.style.width = `${pct}%`;
        spStatus.textContent = `Matching ${p.done} / ${p.total} (${p.matchedCount} found): ${p.title || ''}`;
      }
    });
  }

  spStartBtn?.addEventListener('click', async () => {
    const linkOrId = (spLinkInput?.value || '').trim();
    const isLiked = selectedSpotifySource?.sourceType === 'liked' || linkOrId.includes('/collection/tracks');
    if (!isLiked && !linkOrId) {
      showToast('Paste a Spotify playlist link or choose one from your library.', 'warning');
      return;
    }

    spStartBtn.disabled = true;
    if (spProgWrap) spProgWrap.style.display = 'block';
    if (spProgFill) spProgFill.style.width = '5%';
    if (spStatus) spStatus.textContent = 'Connecting to Spotify...';

    try {
      const res = await window.api.spotifyImportSource({
        linkOrId,
        sourceType: isLiked ? 'liked' : 'playlist'
      });
      if (!res || !res.success) {
        showToast(res?.error || 'Spotify import failed.', 'error');
        if (spStatus) spStatus.textContent = res?.error || 'Import failed.';
        spStartBtn.disabled = false;
        return;
      }

      const customName = (spNameInput?.value || '').trim();
      const finalTitle = customName || res.name || 'Imported Spotify Playlist';
      const newPl = {
        id: `pl_sp_${Date.now()}`,
        title: finalTitle,
        description: `Imported from Spotify (${res.tracks.length}/${res.total} matched)`,
        thumbnail: res.thumbnail || res.tracks[0]?.thumbnail || 'assets/icon.png',
        tracks: res.tracks || [],
        createdAt: Date.now()
      };
      const pls = getLocalPlaylists();
      pls.unshift(newPl);
      saveLocalPlaylists(pls);
      loadPlaylists({ skipDiskScan: true });

      closeAppDialog(spModal);
      showToast(`Imported "${finalTitle}" (${res.tracks.length} of ${res.total} songs)!`, 'success', 4000);
      openPlaylistDetail(newPl, true);
    } catch (err) {
      showToast(`Spotify import error: ${err.message}`, 'error');
    } finally {
      spStartBtn.disabled = false;
    }
  });

  setTimeout(refreshSpotifySession, 900);

  document.getElementById('btn-settings-sync-library')?.addEventListener('click', async () => {
    await syncLibrary();
    loadPlaylists();
    alert('YouTube Music playlists synchronized!');
  });

  document.getElementById('btn-settings-logout')?.addEventListener('click', async () => {
    if (confirm('Sign out of YouTube Music?')) {
      await window.api.signOut();
      updateAuthUI({ isLoggedIn: false });
    }
  });

  document.getElementById('btn-settings-save-cookie')?.addEventListener('click', async () => {
    const input = document.getElementById('settings-cookie-input');
    const val = (input?.value || '').trim();
    if (!val) {
      alert('Please enter a valid YouTube Music cookie string.');
      return;
    }
    const res = await window.api.saveManualCookie(val);
    if (res.success) {
      alert('YouTube Music cookie connected successfully!');
      if (input) input.value = '';
      updateAuthUI(res.profile);
    } else {
      alert(`Cookie connection failed: ${res.error}`);
    }
  });

  document.getElementById('setting-high-contrast')?.addEventListener('change', (e) => {
    settings.highContrast = e.target.checked;
    saveSettings();
  });

  document.getElementById('setting-large-text')?.addEventListener('change', (e) => {
    settings.largeText = e.target.checked;
    saveSettings();
  });

  document.getElementById('setting-reduced-motion')?.addEventListener('change', (e) => {
    settings.reducedMotion = e.target.checked;
    saveSettings();
  });

  document.getElementById('setting-country')?.addEventListener('change', (e) => {
    settings.country = e.target.value;
    saveSettings();
    loadHomeFeed();
  });

  document.getElementById('setting-filter-explicit')?.addEventListener('change', (e) => {
    settings.filterExplicit = e.target.checked;
    saveSettings();
  });

  const shortcutsModal = document.getElementById('shortcuts-modal');
  document.getElementById('btn-show-shortcuts')?.addEventListener('click', () => {
    openAppDialog(shortcutsModal);
  });
  document.getElementById('shortcuts-modal-close')?.addEventListener('click', () => {
    closeAppDialog(shortcutsModal);
  });
  shortcutsModal?.addEventListener('click', (e) => {
    if (e.target === shortcutsModal) closeAppDialog(shortcutsModal);
  });

  document.getElementById('btn-export-backup')?.addEventListener('click', () => {
    const backupData = {
      version: '3.1.1',
      date: new Date().toISOString(),
      settings,
      likedSongs: state.likedSongsData,
      localPlaylists: getLocalPlaylists(),
      history: JSON.parse(localStorage.getItem('opentune_history') || '[]'),
      stats: JSON.parse(localStorage.getItem('opentune_stats') || '{}')
    };
    const blob = new Blob([JSON.stringify(backupData, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `opentune_backup_${new Date().toISOString().slice(0, 10)}.json`;
    a.click();
    URL.revokeObjectURL(url);
  });

  const fileInput = document.getElementById('file-import-backup');
  document.getElementById('btn-import-backup-trigger')?.addEventListener('click', () => {
    fileInput?.click();
  });

  fileInput?.addEventListener('change', (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = (evt) => {
      try {
        const imported = JSON.parse(evt.target.result);
        if (imported.settings) {
          settings = { ...defaultSettings, ...imported.settings };
          saveSettings();
        }
        if (Array.isArray(imported.likedSongs)) {
          state.likedSongsData = imported.likedSongs;
          state.likedSongs = new Set(imported.likedSongs.map(t => t.id));
          localStorage.setItem('opentune_liked_songs', JSON.stringify(state.likedSongsData));
          renderLikedSongs();
        }
        if (Array.isArray(imported.localPlaylists)) {
          saveLocalPlaylists(imported.localPlaylists);
          loadPlaylists();
        }
        if (Array.isArray(imported.history)) {
          localStorage.setItem('opentune_history', JSON.stringify(imported.history));
        }
        if (imported.stats) {
          localStorage.setItem('opentune_stats', JSON.stringify(imported.stats));
        }
        alert('Backup successfully restored!');
      } catch (err) {
        alert('Failed to parse backup JSON: ' + err.message);
      }
    };
    reader.readAsText(file);
  });
}

function savePersistentQueue() {
  if (!settings.persistentQueue) return;
  try {
    const savedQueue = state.queue.slice(0, 100);
    const curTime = (audio && !isNaN(audio.currentTime) && audio.currentTime > 0)
      ? audio.currentTime
      : (state.savedPlaybackPosition || 0);
    const data = {
      queue: savedQueue,
      queueIndex: state.queueIndex,
      priorityNextIndices: (state.priorityNextIndices || []).filter(i => i >= 0 && i < savedQueue.length),
      currentTrack: state.currentTrack,
      currentTime: curTime,
      isShuffle: Boolean(state.isShuffle),
      repeatMode: state.repeatMode || 'none',
      savedAt: Date.now()
    };
    localStorage.setItem('opentune_saved_queue', JSON.stringify(data));
  } catch (_) {}
}

window.addEventListener('beforeunload', () => {
  if (typeof savePersistentQueue === 'function') savePersistentQueue();
});

function restorePersistentQueue() {
  if (!settings.persistentQueue) return;
  try {
    const raw = localStorage.getItem('opentune_saved_queue');
    if (raw) {
      const data = JSON.parse(raw);
      if (typeof data.isShuffle === 'boolean') state.isShuffle = data.isShuffle;
      if (['none', 'all', 'one'].includes(data.repeatMode)) state.repeatMode = data.repeatMode;

      if (Array.isArray(data.queue) && data.queue.length > 0) {
        state.queue = data.queue;
        state.queueIndex = (typeof data.queueIndex === 'number' && data.queueIndex >= 0 && data.queueIndex < data.queue.length)
          ? data.queueIndex
          : 0;
        state.priorityNextIndices = Array.isArray(data.priorityNextIndices)
          ? data.priorityNextIndices.filter(i => typeof i === 'number' && i >= 0 && i < data.queue.length && i !== state.queueIndex)
          : [];
        if (state.isShuffle) rebuildShuffleBag(state.queueIndex);

        const track = data.currentTrack || data.queue[state.queueIndex];
        if (track) {
          state.currentTrack = track;
          state.savedPlaybackPosition = Number(data.currentTime) || 0;
          const thumbUrl = upgradeCover(track.thumbnail, 800);
          document.getElementById('player-thumb').src = thumbUrl;
          syncPlayerTrackMetadataUI(track);
          timeTotal.textContent = track.duration || '--:--';
          if (state.savedPlaybackPosition > 0) {
            timeCurrent.textContent = formatDuration(state.savedPlaybackPosition);
            const totalSec = parseDurationToSeconds(track.duration);
            if (totalSec > 0) {
              const pct = Math.min(100, Math.max(0, (state.savedPlaybackPosition / totalSec) * 100));
              progressFill.style.width = `${pct}%`;
              const npFill = document.getElementById('np-progress-fill');
              if (npFill) npFill.style.width = `${pct}%`;
              const npCur = document.getElementById('np-time-current');
              if (npCur) npCur.textContent = formatDuration(state.savedPlaybackPosition);
            }
          }
          extractAlbumColors(thumbUrl);
          renderQueue();
          updateLikeButtonUI();
          syncNowPlayingUI();
        }
      }
      updateShuffleRepeatUI();
    }
  } catch (_) {}
}

// Custom Material 3 Frosted Select Dropdowns
const customSelectRegistry = [];
let activeCustomSelect = null;

function closeAllCustomSelects() {
  customSelectRegistry.forEach((entry) => {
    entry.wrapper.classList.remove('open');
    entry.menu.classList.remove('open');
  });
  activeCustomSelect = null;
}

function syncCustomSelectEntry(entry) {
  if (!entry) return;
  const currentVal = entry.select.value;
  let activeLabel = '';
  entry.optionBtns.forEach(({ opt, btn }) => {
    const isSel = opt.value === currentVal;
    btn.classList.toggle('selected', isSel);
    if (isSel) activeLabel = opt.textContent;
  });
  if (!activeLabel && entry.select.selectedOptions?.[0]) {
    activeLabel = entry.select.selectedOptions[0].textContent;
  }
  entry.labelEl.textContent = activeLabel || 'Select...';
}

function positionCustomSelectMenu(entry) {
  const rect = entry.trigger.getBoundingClientRect();
  const menu = entry.menu;
  menu.style.minWidth = `${Math.max(190, rect.width)}px`;

  // Measure menu height
  menu.style.visibility = 'hidden';
  menu.classList.add('open');
  const menuHeight = Math.min(280, menu.scrollHeight || 220);
  const spaceBelow = window.innerHeight - rect.bottom - 12;
  const openUpward = spaceBelow < menuHeight && rect.top > spaceBelow;

  const left = Math.max(8, Math.min(window.innerWidth - Math.max(196, rect.width) - 8, rect.left));
  const top = openUpward
    ? Math.max(8, rect.top - menuHeight - 6)
    : Math.min(window.innerHeight - menuHeight - 8, rect.bottom + 6);

  menu.style.left = `${left}px`;
  menu.style.top = `${top}px`;
  menu.style.transformOrigin = openUpward ? 'bottom center' : 'top center';
  menu.style.visibility = 'visible';
}

function initCustomSelects() {
  const selects = document.querySelectorAll('select.setting-select');
  selects.forEach((selectEl) => {
    if (selectEl.dataset.m3Enhanced === '1') return;
    selectEl.dataset.m3Enhanced = '1';

    const wrapper = document.createElement('div');
    wrapper.className = 'm3-select';
    selectEl.parentNode.insertBefore(wrapper, selectEl);
    wrapper.appendChild(selectEl);
    selectEl.classList.add('m3-select-native');
    selectEl.tabIndex = -1;

    const trigger = document.createElement('button');
    trigger.type = 'button';
    trigger.className = 'm3-select-trigger';
    trigger.setAttribute('aria-haspopup', 'listbox');

    const labelEl = document.createElement('span');
    labelEl.className = 'm3-select-label';

    const chevron = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    chevron.setAttribute('viewBox', '0 0 24 24');
    chevron.setAttribute('fill', 'none');
    chevron.setAttribute('stroke', 'currentColor');
    chevron.setAttribute('stroke-width', '2.2');
    chevron.setAttribute('stroke-linecap', 'round');
    chevron.setAttribute('stroke-linejoin', 'round');
    chevron.setAttribute('class', 'm3-select-chevron');
    const poly = document.createElementNS('http://www.w3.org/2000/svg', 'polyline');
    poly.setAttribute('points', '6 9 12 15 18 9');
    chevron.appendChild(poly);

    trigger.appendChild(labelEl);
    trigger.appendChild(chevron);
    wrapper.appendChild(trigger);

    const menu = document.createElement('div');
    menu.className = 'm3-select-menu';
    menu.setAttribute('role', 'listbox');
    document.body.appendChild(menu);

    const optionBtns = [];
    Array.from(selectEl.options).forEach((opt) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'm3-select-option';
      btn.setAttribute('role', 'option');
      btn.innerHTML = `
        <span>${escapeHtmlSafe(opt.textContent)}</span>
        <svg class="m3-select-check" viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg>
      `;
      btn.addEventListener('click', (e) => {
        e.stopPropagation();
        if (selectEl.value !== opt.value) {
          selectEl.value = opt.value;
          selectEl.dispatchEvent(new Event('change', { bubbles: true }));
        }
        syncCustomSelectEntry(entry);
        closeAllCustomSelects();
        trigger.focus();
      });
      menu.appendChild(btn);
      optionBtns.push({ opt, btn });
    });

    const entry = { select: selectEl, wrapper, trigger, labelEl, menu, optionBtns };
    customSelectRegistry.push(entry);

    // Override .value setter on this select so programmatic updates always sync the custom trigger UI
    const protoDescriptor = Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, 'value');
    if (protoDescriptor && protoDescriptor.get && protoDescriptor.set) {
      Object.defineProperty(selectEl, 'value', {
        get() {
          return protoDescriptor.get.call(this);
        },
        set(val) {
          protoDescriptor.set.call(this, val);
          syncCustomSelectEntry(entry);
        }
      });
    }

    selectEl.addEventListener('change', () => syncCustomSelectEntry(entry));
    syncCustomSelectEntry(entry);

    trigger.addEventListener('click', (e) => {
      e.stopPropagation();
      const willOpen = !wrapper.classList.contains('open');
      closeAllCustomSelects();
      if (willOpen) {
        wrapper.classList.add('open');
        positionCustomSelectMenu(entry);
        activeCustomSelect = entry;
      }
    });
  });

  if (!window.__m3SelectListenersBound) {
    window.__m3SelectListenersBound = true;
    document.addEventListener('click', (e) => {
      if (activeCustomSelect && !e.target.closest('.m3-select') && !e.target.closest('.m3-select-menu')) {
        closeAllCustomSelects();
      }
    });
    window.addEventListener('resize', closeAllCustomSelects);
    window.addEventListener('scroll', (e) => {
      if (activeCustomSelect && e.target !== activeCustomSelect.menu) {
        closeAllCustomSelects();
      }
    }, true);
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && activeCustomSelect) {
        closeAllCustomSelects();
      }
    });
  }
}

let aodClockTimerId = null;

function syncAodOverlay() {
  const aod = document.getElementById('aod-overlay');
  if (!aod) return;

  aod.dataset.aodStyle = settings.aodStyle || 'ambient';
  aod.dataset.aodArtShape = settings.aodArtShape || 'rounded';
  aod.dataset.aodBtnStyle = settings.aodBtnStyle || 'rounded';

  const shapeRadii = { rounded: '22px', squircle: '34px', circle: '50%', diamond: '14px' };
  aod.style.setProperty('--aod-art-radius', shapeRadii[settings.aodArtShape] || '22px');
  aod.style.setProperty('--aod-rel-scale', String((Number(settings.aodRelSize) || 100) / 100));
  aod.style.setProperty('--aod-darkness', String((Number(settings.aodDarkness) || 82) / 100));

  const clockEl = document.getElementById('aod-clock');
  const titleEl = document.getElementById('aod-track-title');
  const artistEl = document.getElementById('aod-track-artist');
  const progEl = document.getElementById('aod-progress-wrap');
  const ctrlEl = document.getElementById('aod-controls');
  const curEl = document.getElementById('aod-time-cur');
  const totEl = document.getElementById('aod-time-tot');

  if (clockEl) {
    clockEl.style.display = settings.aodShowClock !== false ? 'block' : 'none';
    const d = new Date();
    clockEl.textContent = `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  }
  if (titleEl) titleEl.style.display = settings.aodShowTitle !== false ? 'block' : 'none';
  if (artistEl) artistEl.style.display = settings.aodShowArtist !== false ? 'block' : 'none';
  if (progEl) progEl.style.display = settings.aodShowProgress !== false ? 'flex' : 'none';
  if (ctrlEl) ctrlEl.style.display = settings.aodShowControls !== false ? 'flex' : 'none';
  const showTime = settings.aodShowTime !== false;
  if (curEl) curEl.style.display = showTime ? 'inline' : 'none';
  if (totEl) totEl.style.display = showTime ? 'inline' : 'none';

  const track = state.currentTrack;
  const img = document.getElementById('aod-cover-img');
  const bg = document.getElementById('aod-backdrop');
  if (track) {
    const cover = upgradeCover(track.thumbnail, 800);
    if (img) img.src = cover;
    if (bg) bg.style.backgroundImage = cover && cover !== 'assets/icon.png' ? `url("${cover}")` : 'none';
    if (titleEl) titleEl.textContent = track.title || 'OpenTune';
    if (artistEl) artistEl.textContent = cleanArtistName(track.artist) || 'Unknown Artist';
  }
  updatePlayPauseUI();
}

function openAodMode() {
  const aod = document.getElementById('aod-overlay');
  if (!aod) return;
  syncAodOverlay();
  aod.style.display = 'flex';
  refreshVisualFrame(true);
  if (aodClockTimerId) clearInterval(aodClockTimerId);
  aodClockTimerId = setInterval(() => syncAodOverlay(), 15000);
}

function closeAodMode() {
  const aod = document.getElementById('aod-overlay');
  if (aod) aod.style.display = 'none';
  if (aodClockTimerId) {
    clearInterval(aodClockTimerId);
    aodClockTimerId = null;
  }
}

document.getElementById('aod-exit-btn')?.addEventListener('click', closeAodMode);
document.getElementById('aod-play-pause-btn')?.addEventListener('click', () => btnPlayPause.click());
document.getElementById('aod-prev-btn')?.addEventListener('click', () => btnPrev.click());
document.getElementById('aod-next-btn')?.addEventListener('click', () => btnNext.click());

function updateLibraryBentoCounts() {
  const likedSub = document.getElementById('bento-liked-sub');
  const dlSub = document.getElementById('bento-downloaded-sub');
  const histSub = document.getElementById('bento-history-sub');
  if (likedSub) likedSub.textContent = `${state.likedSongsData?.length || 0} songs`;
  try {
    const dlList = JSON.parse(localStorage.getItem('opentune_downloaded_tracks') || '[]');
    if (dlSub) dlSub.textContent = `${Array.isArray(dlList) ? dlList.length : 0} offline tracks`;
  } catch (_) {}
  try {
    const histList = JSON.parse(localStorage.getItem('opentune_history') || '[]');
    if (histSub) histSub.textContent = `${Array.isArray(histList) ? histList.length : 0} recent listens`;
  } catch (_) {}
}

async function syncDownloadedOfflineLibrary() {
  try {
    const saved = JSON.parse(localStorage.getItem('opentune_downloaded_tracks') || '[]');
    if (!Array.isArray(saved) || saved.length === 0) return;
    if (window.api?.syncOfflineTracks) {
      const synced = await window.api.syncOfflineTracks(saved);
      if (Array.isArray(synced) && synced.length > 0) {
        localStorage.setItem('opentune_downloaded_tracks', JSON.stringify(synced.slice(0, 1000)));
        if (navigator.onLine && window.api?.cacheMissingOfflineAssets) {
          window.api.cacheMissingOfflineAssets(synced.slice(0, 50)).catch(() => {});
        }
      }
    }
  } catch (_) {}
}

function initLibraryBentoListeners() {
  document.getElementById('bento-card-liked')?.addEventListener('click', () => navigateTo('liked'));
  document.getElementById('bento-card-top50')?.addEventListener('click', () => navigateTo('stats'));
  document.getElementById('bento-card-cached')?.addEventListener('click', () => navigateTo('history'));
  document.getElementById('bento-card-downloaded')?.addEventListener('click', async () => {
    try {
      const saved = JSON.parse(localStorage.getItem('opentune_downloaded_tracks') || '[]');
      if (Array.isArray(saved) && saved.length > 0) {
        let activeTracks = saved;
        if (window.api?.syncOfflineTracks) {
          try {
            const synced = await window.api.syncOfflineTracks(saved);
            if (Array.isArray(synced) && synced.length > 0) {
              activeTracks = synced;
              localStorage.setItem('opentune_downloaded_tracks', JSON.stringify(synced.slice(0, 1000)));
            }
          } catch (_) {}
        }
        const topCover = activeTracks.find(t => t?.localThumbnail)?.localThumbnail || activeTracks[0]?.thumbnail || 'assets/icon.png';
        openPlaylistDetail({
          id: 'downloaded-offline',
          title: 'Downloaded Offline',
          thumbnail: topCover,
          tracks: activeTracks
        }, true, true);
        return;
      }
    } catch (_) {}
    window.api.openDownloadFolder(settings.downloadPath || '');
  });
}

setTimeout(() => syncDownloadedOfflineLibrary(), 4200);
window.addEventListener('online', () => {
  setTimeout(() => syncDownloadedOfflineLibrary(), 1500);
});

// --- In-App Auto Update System (Windows & macOS) ---
function initAppUpdaterUI() {
  const banner = document.getElementById('app-update-banner');
  const bannerTitle = document.getElementById('update-banner-title');
  const bannerDesc = document.getElementById('update-banner-desc');
  const bannerActionBtn = document.getElementById('update-banner-action-btn');
  const bannerDismissBtn = document.getElementById('update-banner-dismiss-btn');
  const bannerProgressWrap = document.getElementById('update-banner-progress-wrap');
  const bannerProgressBar = document.getElementById('update-banner-progress-bar');

  const settingStatusText = document.getElementById('setting-update-status-text');
  const settingProgressWrap = document.getElementById('setting-update-progress-wrap');
  const settingProgressBar = document.getElementById('setting-update-progress-bar');
  const btnCheckUpdates = document.getElementById('btn-check-for-updates');
  const btnInstallNow = document.getElementById('btn-install-update-now');
  const versionBadge = document.getElementById('setting-app-version-badge');

  function formatUpdaterErrorMessage(rawError = '') {
    const errStr = String(rawError || '');
    if (errStr.includes('404') && (errStr.includes('releases.atom') || errStr.includes('authentication token') || errStr.includes('latest.yml') || errStr.includes('latest-mac.yml'))) {
      return 'No published update package found for this platform on GitHub. Check GitHub Releases for the latest DMG or installer.';
    }
    if (errStr.includes('Code signature') || errStr.includes('ShipIt') || errStr.includes('code object is not signed')) {
      return 'macOS requires an Apple Developer code-signed certificate for silent in-app updates. Download the latest DMG directly from GitHub Releases.';
    }
    if (errStr.includes('ERR_INTERNET_DISCONNECTED') || errStr.includes('ENOTFOUND')) {
      return 'Cannot connect to GitHub. Please check your internet connection.';
    }
    const firstLine = errStr.split('\n')[0].replace(/^Error:\s*/i, '').trim();
    return firstLine.slice(0, 160) || 'Could not check for updates.';
  }

  const APP_CHANGELOG = [
    {
      version: '3.1.57',
      date: '2026-12-26',
      title: 'Now Playing Song/Video Centering & Full Theme Sync',
      items: [
        'Centered the Song / Video switcher directly above the album cover in Now Playing.',
        'Synced Song / Video, Best Part, and AI Explain buttons with the active UI theme and frosted glass styling.'
      ]
    },
    {
      version: '3.1.56',
      date: '2026-12-26',
      title: 'YouTube Music Synced Lyrics, Centered Shimmer Loading & AI Explain Auto-Hide',
      items: [
        'Added real YouTube Music synced lyrics (timedLyricsData via ANDROID_MUSIC 7.16.53) and YouTube timed caption fallback.',
        'Centered Desktop loading indicators across Home, Explore, Moods, and Playlists with a smooth shimmer skeleton UI.',
        'Added a 10-second auto-hide timer to the AI Explain button in the Now Playing lyrics panel.'
      ]
    },
    {
      version: '3.1.55',
      date: '2026-12-26',
      title: 'Desktop OpenTune Mini Playlist, AI DJ & Queue Parity with Web',
      items: [
        'Matched Web OpenTune Mini behavior: Playlist Generator and AI DJ now pull up to the requested track count (up to 25) from YouTube Music Top Result + Songs instead of capping at 10.',
        'Fixed AI DJ to automatically use the currently playing song/artist when no custom mood is entered, and fixed generated playlist titles & descriptions.',
        'Added direct "queue <song>", "add <song> to queue", and "play next <song>" local command support.'
      ]
    },
    {
      version: '3.1.54',
      date: '2026-12-26',
      title: 'OpenTune Mini Default, Top Result Song Extraction & Queue/Shuffle Commands',
      items: [
        'Set OpenTune Mini (Inbuilt Offline) as the default AI engine with instant Test Connection and live YouTube Music background search.',
        'Extracted YouTube Music Top Result card nested sub-songs (e.g. movie/dance hits) first so queries like "akshaye khanna entry song" play the exact track.',
        'Added support for natural queue & shuffle modifiers ("play ... next in shuffle") and multi-song movie/album/playlist queueing.',
        'Fixed the OpenTune AI chat input bar getting hidden behind the floating bottom player bar.'
      ]
    },
    {
      version: '3.1.53',
      date: '2026-12-24',
      title: 'Spotify PKCE OAuth Login, Search Accuracy, AI Commands & Dialog Theming',
      items: [
        'Added official Spotify PKCE OAuth login, session persistence, and playlist/liked-songs import directly in Desktop.',
        'Applied active UI themes (Rustle, Liquid Glass, Hairline, Spectral Glow, Impeccable) to Song Info & Stats, Edit Lyrics & Sync Offset, and Lyrics Finder dialogs.',
        'Fixed Search Results vs Suggestions mismatch by merging YouTube Music suggestion Top Results and close spelling corrections into All & Songs searches.',
        'Synced AI chat [ACTION] and natural "Playing ..." command execution with offline cache fallback.'
      ]
    },
    {
      version: '3.1.37',
      date: '2026-12-18',
      title: 'Accurate Official Music Video Matching (Desktop & Android)',
      items: [
        'Fixed Video mode picking wrong songs by prioritizing YouTube Music paired counterparts (getPairedMusicVideo) and romanized YouTube Music video results before YouTube Web search.',
        'Tightened title-token matching (>= 75% overlap) and 11-char video ID validation so unrelated videos never override the real official video.'
      ]
    },
    {
      version: '3.1.37',
      date: '2026-12-18',
      title: 'Official Music Video Auto-Match, Parallel Synced Lyrics & Mobile UI Polish',
      items: [
        'Improved Official Music Video matching on both Desktop and Android to reliably pick the first official video when switching to Video mode.',
        'Parallelized Lyrics Finder across 6 providers (LRCLIB, BetterLyrics, KuGou, NetEase, YouTube Music, Lyrics.ovh) with synced lyrics sorted first.',
        'Added native Android Video Fullscreen support, faster 64KB/progressive video buffering, and smooth touch drag/swipe timeline seeking.',
        'Fixed Artist page loading, offline track & playlist downloading, and mobile modal/timeline layout.'
      ]
    },
    {
      version: '3.1.35',
      date: '2026-12-17',
      title: 'Exact YouTube Music Search & Native WebView2 Spotify Sign-In',
      items: [
        'Fixed YouTube Music search on Android and Desktop to parse Top Result cards and dedicated Songs shelves for exact matches.',
        'Updated Windows Spotify Sign-In to use native Edge WebView2 (webview2-login.exe --spotify) for reliable login in published builds.'
      ]
    },
    {
      version: '3.1.34',
      date: '2026-12-17',
      title: 'Android Mobile UI Redesign & Direct YouTube Music Playlists',
      items: [
        'Redesigned the Android mobile UI to match native Material 3 Expressive dimensions, floating navigation toolbar, and pill MiniPlayer.',
        'Removed redundant local playlist clutter and Import to OpenTune buttons so YouTube Music playlists are controlled directly.'
      ]
    },
    {
      version: '3.1.36',
      date: '2026-12-18',
      title: 'WebView2 Google Login & What\'s New / Comments Fix',
      items: [
        'Updated native Windows Edge WebView2 sign-in helper (webview2-login.exe) with Rustle browser flags (--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,DeviceBoundSessions,EnableBoundSessionCredentials) for reliable Google sign-in.',
        'Fixed missing escapeHtml helper in renderer.js so the What\'s New button, automatic update changelog modal, and comments rendering all work properly.'
      ]
    },
    {
      version: '3.1.28',
      date: '2026-12-16',
      title: 'Full-Song VISIONOS Streaming & Progressive <=512KB Range Proxy',
      items: [
        'Switched primary audio and 1080p video extraction to YouTube VISIONOS with visitorData (~280ms), eliminating the 1 MB ANDROID_VR 403 cap that caused songs to stall or skip around 30 seconds.',
        'Implemented progressive <=512 KB range-splitting proxy with AbortController cleanup, 256 KB/fresh-URL 403 retry, full-song background RAM buffering, and 96-chunk LRU seek caching (~32ms seeks).'
      ]
    },
    {
      version: '3.1.27',
      date: '2026-12-15',
      title: 'Full-Song Parallel Audio Buffering & Premature-Skip Recovery',
      items: [
        'Added parallel 2MB bounded-chunk prefetching (concurrency 3) in the local audio proxy with 25s retry per chunk so full songs buffer completely without dropping mid-track.',
        'Added premature-end recovery on HTML5 audio so if a stream ever truncates early, playback automatically refreshes and resumes at the exact timestamp instead of skipping.'
      ]
    },
    {
      version: '3.1.26',
      date: '2026-12-15',
      title: 'Bounded-Chunk Proxy Streaming (Fixes 403 & Instant Start)',
      items: [
        'Fixed googlevideo.com 403 Forbidden errors on ANDROID_VR audio and 1080p video streams by translating open-ended Range: bytes=0- requests into bounded 512KB/1MB upstream range chunks.',
        'Restored instant (~500ms) audio and 1080p video startup with zero 403 refresh loops or "Stream unavailable" skips.'
      ]
    },
    {
      version: '3.1.25',
      date: '2026-12-15',
      title: 'Instant Playback & IPv4 403 Stream Fix',
      items: [
        'Enforced IPv4-first DNS resolution and consistent IPv4 socket binding across Innertube, the local stream proxy, and yt-dlp (--force-ipv4) to eliminate dual-stack 403 Forbidden errors and slow IPv6 connection stalls.',
        'Updated proxy 403/410 recovery to refresh via yt-dlp --force-ipv4 directly instead of looping on the same Innertube URL.'
      ]
    },
    {
      version: '3.1.24',
      date: '2026-12-15',
      title: 'Stream Timeout, Proxy Tail Safety & Stuck Video Loader Fix',
      items: [
        'Added 4.5s per-client Innertube timeouts and 12s proxy upstream timeouts with automatic URL refresh so stalled streams recover immediately instead of hanging or skipping.',
        'Hardened prewarmStreamHead proxy streaming to verify the tail response before flushing headers, preventing truncated audio streams.',
        'Added 10s video stream & buffer watchdog timers plus loadeddata handling so Video mode never gets stuck on "Loading official video..." and steps down gracefully from 1080p -> 720p -> 360p -> embed.'
      ]
    },
    {
      version: '3.1.23',
      date: '2026-12-15',
      title: 'Fast Playback, 30s Skip Fix, 1080p Official Video & Google-Login Comments',
      items: [
        'Switched Innertube audio/video extraction to ANDROID_VR first (~450ms) and fixed prewarmStreamHead proxy tail streaming so songs never truncate or auto-skip at 30–32 seconds.',
        'Fixed timeline scrub auto-skip by committing seek positions on pointerup and resuming mid-song retries at the exact playback timestamp.',
        'Improved official music video matching (parallel paired/search lookup with caching) and upgraded Auto video quality to target 1080p with avc1/vp9 codec priority.',
        'Fixed YouTube Music comments loading and posting after Google login using direct WEB_REMIX SAPISIDHASH requests.',
        'Improved Rustle lyrics readability for unsynced/intro lines and stripped duplicate view counts from artist names.'
      ]
    },
    {
      version: '3.1.22',
      date: '2026-12-15',
      title: 'WebView2 Sign-In Hotfix',
      items: [
        'Fixed ReferenceError: os is not defined when launching the native WebView2 YouTube Music sign-in window.'
      ]
    },
    {
      version: '3.1.21',
      date: '2026-12-15',
      title: 'Packaged Build Hotfix (Spotify Module)',
      items: [
        'Included spotify.js in the packaged app.asar build so Spotify Import & Sign-In load cleanly in the installed desktop app.'
      ]
    },
    {
      version: '3.1.20',
      date: '2026-12-15',
      title: 'Rustle Liquid Glass UI, Kawarp Animated Backdrop, Spotify Import & Live Search',
      items: [
        'Added Rustle (Apple Music Liquid Glass) & Rustle Black UI themes, Left Sidebar style switcher, and Rustle Fullscreen Now Playing layout while preserving Material 3 Expressive (Default).',
        'Added GPU-accelerated WebGL Kawarp animated album-art background blur with smooth track crossfade, play/pause breathing, and Liquid Glass specular rim lighting.',
        'Added Spotify Playlist Import & Sign-In (open.spotify.com session or public playlist URL/search) with automatic YouTube Music track matching.',
        'Added live YouTube Music search suggestions dropdown, Rustle macOS/iOS grouped Settings tabs, and larger karaoke word-by-word lyrics animations.',
        'Fixed icon alignment, Forgotten Favorites/Keep Listening card spacing & right-click menus, local playlist delete button, and Google WebView2 sign-in.'
      ]
    },
    {
      version: '3.1.19',
      date: '2026-12-14',
      title: 'Playlist & Artist Sorting Filters + Find Lyrics Improvements',
      items: [
        'Added Material 3 Expressive sorting dropdowns on Playlist and Artist pages: Default Order, Likes (High to Low / Low to High), Views (High to Low / Low to High), and Recently Released with background stats enrichment.',
        'Fixed Find Lyrics search query stripping view/play counts (e.g. 7M, 4.3M views) from artist metadata.',
        'Fixed Find Lyrics provider chips to display all providers with result counts and added timeouts so search never hangs.'
      ]
    },
    {
      version: '3.1.18',
      date: '2026-12-04',
      title: 'Playback Reliability, YouTube Official Video Search & Embed Error Fix',
      items: [
        'Fixed currentPlaybackSpeed ReferenceError that prevented tracks from starting and caused songs to auto-skip.',
        'Added direct full-YouTube official video search ("<song> <artist> official video") in findOfficialMusicVideo for much more accurate music video matching.',
        'Added guest Innertube client fallback in stream.js to prevent PlayerErrorCommand failures, plus HLS/codec filtering and yt-dlp retry on 403/410.',
        'Added retry-before-skip on HTML5 audio errors and automatic fallback to original track ID / 360p native video to eliminate YouTube embed Error 152-4.'
      ]
    },
    {
      version: '3.1.17',
      date: '2026-12-04',
      title: 'Instant YouTube-Speed Song & Video Loading + Multi-Artist Video Fix',
      items: [
        'Moved in-process Innertube stream extraction (IOS/TV/ANDROID) ahead of yt-dlp for ~300ms song and video loading (up to 10x faster), with automatic yt-dlp fallback.',
        'Expanded queue preloading to the next 2 upcoming tracks for instant skipping.',
        'Fixed official music video matching for multi-artist and soundtrack tracks (e.g. Tere Bin, Baari) by matching all listed artists and stripping soundtrack suffixes.'
      ]
    },
    {
      version: '3.1.16',
      date: '2026-12-02',
      title: 'Official Video Accuracy, Smooth Video Audio & Fast Comments',
      items: [
        'Improved Official Music Video matching to reject mashups and third-party re-uploads (fixing songs like Blue Eyes and Bilal Saeed tracks).',
        'Made Video Audio the master clock in independent-timeline mode so high-resolution video playback has zero audio fluctuation or lag.',
        'Fixed stuck comment loading with fast first-page loading, resolved official-video fallback, and Art Track/Topic resilience.',
        'Added one-click Open music.youtube.com in Browser and Paste & Connect in the Manual Cookie sign-in tab.',
        'Added this in-app What\'s New changelog modal shown automatically after updates and from Settings.'
      ]
    },
    {
      version: '3.1.15',
      date: '2026-12-02',
      title: 'Native Video Player, Resolution Controls, Max Audio & Multi-Provider Lyrics',
      items: [
        'Replaced blocked YouTube embeds (Error 152-4) with native synced video streaming, Auto/1080p/720p/480p/360p resolution selector, fullscreen, and clean SVG player controls.',
        'Added automatic and manual Video Audio / Synced Audio timeline switching, keeping 60fps wavy seekbar animation smooth and resuming Song Audio seamlessly.',
        'Added paginated official video comments with Load more comments and infinite scroll.',
        'Added 4th Max (Highest Available) audio quality tier, 10 font style options, and expanded lyrics providers (LRCLIB, BetterLyrics, KuGou, NetEase, YouTube Music, Lyrics.ovh).',
        'Added Punjabi (Gurmukhi) and Hindi/Urdu to Hinglish lyrics conversion and fixed Forgotten Favorites right-click menus.'
      ]
    }
  ];

  function openWhatsNewModal(currentVer = '') {
    const modal = document.getElementById('whats-new-modal');
    const badge = document.getElementById('whats-new-version-badge');
    const listEl = document.getElementById('whats-new-list');
    if (!modal || !listEl) return;
    const displayVer = currentVer || APP_CHANGELOG[0]?.version || '';
    if (badge && displayVer) badge.textContent = `v${displayVer}`;
    listEl.innerHTML = APP_CHANGELOG.map((rel, idx) => `
      <div style="padding:14px 16px;border-radius:16px;background:rgba(255,255,255,${idx === 0 ? '0.07' : '0.03'});border:1px solid rgba(255,255,255,${idx === 0 ? '0.14' : '0.07'});max-width:100%;box-sizing:border-box;overflow-wrap:anywhere;word-break:break-word;">
        <div style="display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:6px 10px;margin-bottom:8px;min-width:0;">
          <strong style="font-size:0.95rem;color:var(--text-primary,#fff);min-width:0;flex:1 1 180px;overflow-wrap:anywhere;word-break:break-word;">v${escapeHtml(rel.version)} — ${escapeHtml(rel.title)}</strong>
          <span style="font-size:0.75rem;color:var(--text-muted);flex:0 0 auto;">${escapeHtml(rel.date)}</span>
        </div>
        <ul style="margin:0;padding-left:18px;display:flex;flex-direction:column;gap:5px;color:var(--text-secondary);font-size:0.84rem;line-height:1.45;overflow-wrap:anywhere;word-break:break-word;">
          ${rel.items.map(it => `<li style="overflow-wrap:anywhere;word-break:break-word;">${escapeHtml(it)}</li>`).join('')}
        </ul>
      </div>
    `).join('');
    openAppDialog(modal);
  }

  document.getElementById('whats-new-modal-close')?.addEventListener('click', () => closeAppDialog(document.getElementById('whats-new-modal')));
  document.getElementById('whats-new-done-btn')?.addEventListener('click', () => closeAppDialog(document.getElementById('whats-new-modal')));
  document.getElementById('setting-whats-new-btn')?.addEventListener('click', async () => {
    const ver = await window.api?.getAppVersion?.().catch(() => '');
    openWhatsNewModal(ver || '');
  });

  if (window.api?.getAppVersion) {
    window.api.getAppVersion().then(ver => {
      if (ver && versionBadge) versionBadge.textContent = `v${ver}`;
      if (ver) {
        const lastSeen = localStorage.getItem('opentune_last_seen_version');
        if (lastSeen !== ver) {
          localStorage.setItem('opentune_last_seen_version', ver);
          setTimeout(() => openWhatsNewModal(ver), 900);
        }
      }
    }).catch(() => {});
  }

  bannerDismissBtn?.addEventListener('click', () => {
    if (banner) banner.style.display = 'none';
  });

  btnInstallNow?.addEventListener('click', () => {
    window.api?.installUpdateNow();
  });

  btnCheckUpdates?.addEventListener('click', async () => {
    btnCheckUpdates.disabled = true;
    const oldText = btnCheckUpdates.innerHTML;
    btnCheckUpdates.innerHTML = 'Checking...';
    if (settingStatusText) settingStatusText.textContent = 'Contacting GitHub Releases server...';

    try {
      const res = await window.api?.checkForUpdates();
      if (!res?.success) {
        const cleanErr = formatUpdaterErrorMessage(res?.error);
        if (settingStatusText) settingStatusText.textContent = cleanErr;
        showToast(cleanErr, 'error');
      }
    } catch (err) {
      const cleanErr = formatUpdaterErrorMessage(err.message);
      if (settingStatusText) settingStatusText.textContent = cleanErr;
    } finally {
      setTimeout(() => {
        btnCheckUpdates.disabled = false;
        btnCheckUpdates.innerHTML = oldText;
      }, 2000);
    }
  });

  if (window.api?.onUpdateStatus) {
    window.api.onUpdateStatus((data) => {
      if (!data) return;

      if (data.status === 'checking') {
        if (settingStatusText) settingStatusText.textContent = 'Checking for updates on GitHub...';
      } else if (data.status === 'available') {
        const verStr = data.version ? `v${data.version}` : 'New version';
        if (settingStatusText) settingStatusText.textContent = `Update ${verStr} available! Click download to proceed.`;
        if (banner) {
          if (bannerTitle) bannerTitle.textContent = `Update ${verStr} Available!`;
          if (bannerDesc) bannerDesc.textContent = `A new version of OpenTune is ready to download.`;
          if (bannerActionBtn) {
            bannerActionBtn.textContent = 'Download';
            bannerActionBtn.style.display = 'inline-flex';
            bannerActionBtn.disabled = false;
            bannerActionBtn.onclick = () => {
              bannerActionBtn.disabled = true;
              bannerActionBtn.textContent = 'Downloading...';
              window.api?.downloadUpdate();
            };
          }
          if (bannerProgressWrap) bannerProgressWrap.style.display = 'none';
          banner.style.display = 'block';
        }
      } else if (data.status === 'not-available') {
        const verStr = data.version ? `v${data.version}` : '';
        if (settingStatusText) settingStatusText.textContent = `OpenTune is up to date (${verStr}).`;
      } else if (data.status === 'downloading') {
        const pct = Math.max(0, Math.min(100, Number(data.percent) || 0));
        if (settingStatusText) settingStatusText.textContent = `Downloading update: ${pct}%...`;
        if (settingProgressWrap) {
          settingProgressWrap.style.display = 'block';
          if (settingProgressBar) settingProgressBar.style.width = `${pct}%`;
        }
        if (banner) {
          banner.style.display = 'block';
          if (bannerTitle) bannerTitle.textContent = `Downloading Update (${pct}%)...`;
          if (bannerDesc) bannerDesc.textContent = `Please wait while the update downloads in the background.`;
          if (bannerProgressWrap) {
            bannerProgressWrap.style.display = 'block';
            if (bannerProgressBar) bannerProgressBar.style.width = `${pct}%`;
          }
          if (bannerActionBtn) bannerActionBtn.style.display = 'none';
        }
      } else if (data.status === 'downloaded') {
        const verStr = data.version ? `v${data.version}` : '';
        if (settingStatusText) settingStatusText.textContent = `Update ${verStr} downloaded successfully! Restart to apply.`;
        if (settingProgressWrap) settingProgressWrap.style.display = 'none';
        if (btnInstallNow) btnInstallNow.style.display = 'inline-flex';

        if (banner) {
          banner.style.display = 'block';
          if (bannerTitle) bannerTitle.textContent = `Update ${verStr} Ready to Install!`;
          if (bannerDesc) bannerDesc.textContent = `Restart OpenTune to finish applying the update.`;
          if (bannerProgressWrap) bannerProgressWrap.style.display = 'none';
          if (bannerActionBtn) {
            bannerActionBtn.style.display = 'inline-flex';
            bannerActionBtn.textContent = 'Restart & Install';
            bannerActionBtn.disabled = false;
            bannerActionBtn.onclick = () => window.api?.installUpdateNow();
          }
        }
        showToast(`OpenTune ${verStr} downloaded! Ready to install. 🎉`, 'info', 5000);
      } else if (data.status === 'error') {
        const cleanErr = formatUpdaterErrorMessage(data.error);
        if (settingStatusText) settingStatusText.textContent = cleanErr;
        if (banner) banner.style.display = 'none';
      }
    });
  }
}

async function init() {
  loadSettings();
  initSettingsListeners();
  initLibraryBentoListeners();
  initEqualizerUI();

  if (settings.permanentShuffle) {
    state.isShuffle = true;
  }

  applySettings();
  loadLocalLikedSongs();
  restorePersistentQueue();
  if (settings.permanentShuffle && !state.isShuffle) {
    state.isShuffle = true;
    rebuildShuffleBag(state.queueIndex);
    updateShuffleRepeatUI();
  }
  updateLibraryBentoCounts();
  refreshVisualFrame();

  // Paint first frame cleanly before populating Home & running background sync
  await new Promise((resolve) => requestAnimationFrame(() => resolve()));
  loadHomeFeed();

  // Defer Settings custom select DOM construction until browser is idle (or Settings opens)
  const scheduleCustomSelects = () => initCustomSelects();
  if (typeof requestIdleCallback === 'function') {
    requestIdleCallback(scheduleCustomSelects, { timeout: 600 });
  } else {
    setTimeout(scheduleCustomSelects, 180);
  }

  window.api.getDownloadConfig().then((dlCfg) => {
    if (dlCfg?.defaultDir) defaultDownloadDirCache = dlCfg.defaultDir;
    if (dlCfg?.downloadDir && !settings.downloadPath) {
      settings.downloadPath = dlCfg.downloadDir;
      const dlDisplay = document.getElementById('setting-download-path-display');
      if (dlDisplay) dlDisplay.textContent = settings.downloadPath || defaultDownloadDirCache || 'Downloads/OpenTune';
    }
  }).catch(() => {});

  // Stagger account + library sync so UI remains immediately interactive at open
  setTimeout(async () => {
    try {
      const profile = await getSharedAccountProfile();
      updateAuthUI(profile);
      if (profile?.isLoggedIn) {
        syncLibrary();
      }
    } catch (_) {}
  }, 900);

  // Asynchronous background discovery of downloaded playlists/cache after startup settles
  setTimeout(() => {
    loadPlaylists({ skipDiskScan: false }).catch(() => {});
  }, 2800);

  // Periodic background real-time sync (every 90s + when window regains focus)
  setInterval(async () => {
    try {
      const p = await getSharedAccountProfile(true);
      if (p?.isLoggedIn) syncLibrary();
    } catch (_) {}
  }, 90000);

  window.addEventListener('focus', async () => {
    try {
      const activePlView = document.getElementById('view-playlist-detail')?.classList.contains('active');
      if (activePlView && state.activePlaylistId) {
        syncLinkedPlaylist(state.activePlaylistId, { quiet: true });
      }
    } catch (_) {}
  });
  initAppUpdaterUI();
}

init();
