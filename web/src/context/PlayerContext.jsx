import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { HOME_CHIPS, STORAGE_KEYS, loadJson, saveJson } from '../lib/constants';
import {
  applyMonetPalette,
  autoCachePlayedTrack,
  clearMonetOverrides,
  downloadTrack,
  extractArtColors,
  getAudioStreamUrl,
  getOfflineAudioUrl,
  getOfflineTracks,
  hexToRgb,
  isTrackCached,
  loadYtIframeApi,
  normalizeTrack,
  prefetchAudioStream,
  getTasteRadioTracks,
  removeOfflineTrack,
  searchSongs,
} from '../lib/media';
import { callAi, extractJson, webSearchContext } from '../lib/ai';
import { extractAfterWakePhrase, matchOfflineCommand, runOpenTuneMiniTalk } from '../lib/offlineCommands';

const PlayerContext = createContext(null);

export function usePlayer() {
  const ctx = useContext(PlayerContext);
  if (!ctx) throw new Error('usePlayer must be used inside PlayerProvider');
  return ctx;
}

const DEFAULT_AI = {
  provider: 'opentune_mini',
  model: 'opentune-mini-v1',
  apiKey: '',
  customEndpoint: '',
  translateLanguage: 'English',
  wakePhrase: 'hey opentune',
  wakeAliases: [],
  wakeEnabled: false,
  voiceReplies: true,
  speechLanguage: 'auto',
};

export const SPEECH_PACKS = [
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

const VALID_VIEWS = new Set(['home', 'studio', 'search', 'library', 'video', 'ai', 'history', 'stats', 'artist', 'browse']);

function parseRoute(pathname) {
  const clean = String(pathname || '/').replace(/\/+$/, '') || '/';
  if (clean === '/') return { view: 'home', playlistId: '' };
  const parts = clean.slice(1).split('/');
  if (parts[0] === 'library' && parts[1]) {
    return { view: 'library', playlistId: decodeURIComponent(parts[1]) };
  }
  if (VALID_VIEWS.has(parts[0])) return { view: parts[0], playlistId: '' };
  return { view: 'home', playlistId: '' };
}

function toRoutePath(view, playlistId = '') {
  if (view === 'library' && playlistId) return `/library/${encodeURIComponent(playlistId)}`;
  if (!view || view === 'home') return '/';
  return `/${view}`;
}

export function PlayerProvider({ children }) {
  const initialRoute = parseRoute(window.location.pathname);
  const [activeView, setActiveViewState] = useState(initialRoute.view);
  const [activePlaylistId, setActivePlaylistIdState] = useState(initialRoute.playlistId);
  const [activeArtist, setActiveArtist] = useState(null);
  const [activeBrowse, setActiveBrowse] = useState(null);
  const [navState, setNavState] = useState(() => ({ idx: 0, maxIdx: 0 }));
  const [playerOpen, setPlayerOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [loginOpen, setLoginOpen] = useState(false);
  const [createPlaylistModal, setCreatePlaylistModal] = useState({ open: false, initialTracks: [] });
  const [toastMsg, setToastMsg] = useState('');
  const [online, setOnline] = useState(() => navigator.onLine !== false);
const PLAYBACK_STATE_KEY = 'opentune_web_playback_state';

function loadSavedPlayback() {
  if (localStorage.getItem(STORAGE_KEYS.persistentQueue) === '0') return null;
  const saved = loadJson(PLAYBACK_STATE_KEY, null);
  if (!saved || !saved.currentTrack?.id) return null;
  return saved;
}
  const [offlineMode, setOfflineModeState] = useState(() => localStorage.getItem('opentune_web_offline_mode') === '1');
  const [offlineTracks, setOfflineTracks] = useState(() => getOfflineTracks());
  const offlineBlobUrlRef = useRef('');
  const playSeqRef = useRef(0);

  useEffect(() => {
    const syncOff = () => setOfflineTracks(getOfflineTracks());
    window.addEventListener('opentune:offline-updated', syncOff);
    return () => window.removeEventListener('opentune:offline-updated', syncOff);
  }, []);

  useEffect(() => {
    const hash = window.location.hash || '';
    const search = window.location.search || '';
    if (hash.includes('access_token=') || search.includes('code=')) return;
    if (!window.history.state || typeof window.history.state.idx !== 'number') {
      window.history.replaceState({ idx: 0, view: initialRoute.view, playlistId: initialRoute.playlistId }, '', toRoutePath(initialRoute.view, initialRoute.playlistId));
    }
    const onPopState = (e) => {
      const ui = uiOpenRef.current;
      if (ui.voiceOpen) { setVoiceState((v) => ({ ...v, open: false })); return; }
      if (ui.trackMenuOpen) { setTrackMenu(null); return; }
      if (ui.createPlaylistOpen) { setCreatePlaylistModal({ open: false, initialTracks: [] }); return; }
      if (ui.loginOpen) { setLoginOpen(false); return; }
      if (ui.settingsOpen) { setSettingsOpen(false); return; }
      if (ui.playerOpen) { setPlayerOpen(false); return; }

      const r = e.state?.view ? { view: e.state.view, playlistId: e.state.playlistId || '' } : parseRoute(window.location.pathname);
      const idx = typeof e.state?.idx === 'number' ? e.state.idx : 0;
      setActiveViewState(r.view);
      setActivePlaylistIdState(r.playlistId);
      setNavState((prev) => ({ idx, maxIdx: Math.max(prev.maxIdx, idx) }));
    };
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
  }, []);

  const [trackMenu, setTrackMenu] = useState(null);
  const [voiceState, setVoiceState] = useState({ open: false, title: 'OpenTune AI • Listening...', text: "Yes? I'm listening..." });
  const uiOpenRef = useRef({
    playerOpen: false,
    settingsOpen: false,
    loginOpen: false,
    createPlaylistOpen: false,
    voiceOpen: false,
    trackMenuOpen: false,
  });
  const prevUiOpenRef = useRef({ ...uiOpenRef.current });

  useEffect(() => {
    const next = {
      playerOpen,
      settingsOpen,
      loginOpen,
      createPlaylistOpen: createPlaylistModal.open,
      voiceOpen: voiceState.open,
      trackMenuOpen: Boolean(trackMenu),
    };
    const prev = prevUiOpenRef.current;
    uiOpenRef.current = next;
    const newlyOpened =
      (!prev.playerOpen && next.playerOpen) ||
      (!prev.settingsOpen && next.settingsOpen) ||
      (!prev.loginOpen && next.loginOpen) ||
      (!prev.createPlaylistOpen && next.createPlaylistOpen) ||
      (!prev.voiceOpen && next.voiceOpen) ||
      (!prev.trackMenuOpen && next.trackMenuOpen);
    prevUiOpenRef.current = next;
    if (newlyOpened) {
      try {
        window.history.pushState({ ...(window.history.state || {}), _modal: true }, '', window.location.pathname + window.location.search);
      } catch {}
    }
  }, [playerOpen, settingsOpen, loginOpen, createPlaylistModal.open, voiceState.open, trackMenu]);

  const navigate = useCallback((view, playlistId = '') => {
    const nextPath = toRoutePath(view, playlistId);
    const curPath = toRoutePath(activeView, activePlaylistId);
    if (nextPath === curPath) return;
    setActiveViewState(view);
    setActivePlaylistIdState(playlistId);
    setNavState((prev) => {
      const nextIdx = prev.idx + 1;
      window.history.pushState({ idx: nextIdx, view, playlistId }, '', nextPath);
      return { idx: nextIdx, maxIdx: nextIdx };
    });
  }, [activeView, activePlaylistId]);

  const setActiveView = useCallback((view) => {
    navigate(view, '');
  }, [navigate]);

  const setActivePlaylistId = useCallback((plId) => {
    navigate('library', plId || '');
  }, [navigate]);

  const goBack = useCallback(() => {
    if (navState.idx > 0) window.history.back();
  }, [navState.idx]);

  const goForward = useCallback(() => {
    if (navState.idx < navState.maxIdx) window.history.forward();
  }, [navState.idx, navState.maxIdx]);

  const setOfflineMode = useCallback((val) => {
    const next = Boolean(val);
    setOfflineModeState(next);
    localStorage.setItem('opentune_web_offline_mode', next ? '1' : '0');
  }, []);

  const initialPlayback = useMemo(() => loadSavedPlayback(), []);
  const [queue, setQueue] = useState(() => Array.isArray(initialPlayback?.queue) ? initialPlayback.queue : []);
  const [queueIndex, setQueueIndex] = useState(() => (typeof initialPlayback?.queueIndex === 'number' ? initialPlayback.queueIndex : -1));
  const [currentTrack, setCurrentTrack] = useState(() => initialPlayback?.currentTrack || null);
  const [isPlaying, setIsPlaying] = useState(false);
  const [isShuffle, setIsShuffle] = useState(() => Boolean(initialPlayback?.isShuffle));
  const [repeatMode, setRepeatMode] = useState(() => initialPlayback?.repeatMode || 'none');
  const [currentTime, setCurrentTime] = useState(() => Number(initialPlayback?.currentTime) || 0);
  const [duration, setDuration] = useState(() => Number(initialPlayback?.duration) || Number(initialPlayback?.currentTrack?.duration) || 0);
  const [currentVideoId, setCurrentVideoId] = useState('');
  const pendingRestoreSeekRef = useRef(Number(initialPlayback?.currentTime) > 1 ? Number(initialPlayback.currentTime) : 0);
  const restoringSeekRef = useRef(0);
  const lastSavedPlaybackAtRef = useRef(0);

  // Sleep Timer state
  const [sleepEndAt, setSleepEndAt] = useState(0); // timestamp ms, or -1 for end of song
  const [sleepMinutesLeft, setSleepMinutesLeft] = useState(0);

  const [liked, setLiked] = useState(() => loadJson(STORAGE_KEYS.liked, []).filter((t) => t?.id && !String(t.id).startsWith('itunes_')));
  const [playlists, setPlaylists] = useState(() => loadJson(STORAGE_KEYS.playlists, []));
  const [recent, setRecent] = useState(() => loadJson(STORAGE_KEYS.recent, []).filter((t) => t?.id && !String(t.id).startsWith('itunes_')));
  const [playCount, setPlayCount] = useState(() => Number(localStorage.getItem(STORAGE_KEYS.playCount) || 0));
  const [accountName, setAccountName] = useState(() => localStorage.getItem(STORAGE_KEYS.accountName) || '');
  const [accountEmail, setAccountEmail] = useState(() => localStorage.getItem('opentune_web_account_email') || '');
  const [accountHandle, setAccountHandle] = useState(() => localStorage.getItem('opentune_web_account_handle') || '');
  const [accountAvatar, setAccountAvatar] = useState(() => localStorage.getItem('opentune_web_account_avatar') || '');
  const [ytCookie, setYtCookie] = useState(() => localStorage.getItem(STORAGE_KEYS.ytCookie) || '');
  const [googleToken, setGoogleToken] = useState(() => localStorage.getItem('opentune_web_google_token') || '');
  const [spotifyToken, setSpotifyToken] = useState(() => localStorage.getItem('opentune_web_spotify_token') || '');
  const [syncing, setSyncing] = useState(false);
  const [syncError, setSyncError] = useState('');

  const [homeFeed, setHomeFeed] = useState([]);
  const [homeLoading, setHomeLoading] = useState(false);
  const [homeChip, setHomeChip] = useState(HOME_CHIPS[0].query);

  const [prefs, setPrefs] = useState(() => ({
    theme: localStorage.getItem(STORAGE_KEYS.theme) || 'rustle',
    dynamicTheme: localStorage.getItem(STORAGE_KEYS.dynamicTheme) === '1',
    pureBlack: localStorage.getItem(STORAGE_KEYS.pureBlack) === '1',
    customSeed: localStorage.getItem(STORAGE_KEYS.customSeed) || '#fa2d48',
    playerStyle: localStorage.getItem(STORAGE_KEYS.playerStyle) || 'v4',
    uiThemeStyle: localStorage.getItem(STORAGE_KEYS.uiThemeStyle) || 'default',
    playerBg: localStorage.getItem(STORAGE_KEYS.playerBg) || 'glow-animated',
    playerButtonsStyle: localStorage.getItem(STORAGE_KEYS.playerButtonsStyle) || 'default',
    sliderStyle: localStorage.getItem(STORAGE_KEYS.sliderStyle) || 'wavy',
    cornerRadius: Number(localStorage.getItem(STORAGE_KEYS.cornerRadius) || 24),
    blurRadius: Number(localStorage.getItem(STORAGE_KEYS.blurRadius) || 36),
    disableBlur: localStorage.getItem(STORAGE_KEYS.disableBlur) === '1',
    coverAnim: localStorage.getItem(STORAGE_KEYS.coverAnim) !== '0',
    liquidGlass: localStorage.getItem(STORAGE_KEYS.liquidGlass) !== '0',
    showHomeChips: localStorage.getItem(STORAGE_KEYS.showHomeChips) !== '0',
    speed: Number(localStorage.getItem(STORAGE_KEYS.speed) || 1),
    audioQuality: localStorage.getItem(STORAGE_KEYS.audioQuality) || 'auto',
    audioVolume: Number(localStorage.getItem('opentune_web_volume') ?? 1),
    crossfade: Number(localStorage.getItem('opentune_web_crossfade') || 0),
    normalizeAudio: localStorage.getItem('opentune_web_normalize') === '1',
    eqPreset: localStorage.getItem(STORAGE_KEYS.eqPreset) || 'flat',
    skipSilence: localStorage.getItem(STORAGE_KEYS.skipSilence) === '1',
    persistentQueue: localStorage.getItem(STORAGE_KEYS.persistentQueue) !== '0',
    contentCountry: localStorage.getItem(STORAGE_KEYS.contentCountry) || 'IN',
    autoRegion: localStorage.getItem(STORAGE_KEYS.autoRegion) === '1',
    contentLang: localStorage.getItem(STORAGE_KEYS.contentLang) || 'en',
    hideExplicit: localStorage.getItem(STORAGE_KEYS.hideExplicit) === '1',
    hideVideo: localStorage.getItem(STORAGE_KEYS.hideVideo) === '1',
    lyricsProvider: localStorage.getItem(STORAGE_KEYS.lyricsProvider) || 'auto',
    lyricsFont: localStorage.getItem(STORAGE_KEYS.lyricsFont) || 'default',
    lyricsAnimStyle: localStorage.getItem(STORAGE_KEYS.lyricsAnimStyle) || 'apple',
    lyricsFontSize: Number(localStorage.getItem(STORAGE_KEYS.lyricsFontSize) || 20),
    lyricsOffset: Number(localStorage.getItem(STORAGE_KEYS.lyricsOffset) || 0),
    showCodecOnPlayer: localStorage.getItem(STORAGE_KEYS.showCodecOnPlayer) !== '0',
    seekExtraSeconds: localStorage.getItem(STORAGE_KEYS.seekExtraSeconds) === '1',
    pauseHistory: localStorage.getItem(STORAGE_KEYS.pauseHistory) === '1',
  }));

  const [aiConfig, setAiConfig] = useState(() => ({
    ...DEFAULT_AI,
    ...loadJson(STORAGE_KEYS.ai, {}),
  }));

  const audioRef = useRef(null);
  const wantPlayingRef = useRef(false);
  const bgResumeGuardRef = useRef(false);
  const lastAudioTimeRef = useRef(0);
  const recoveryRef = useRef({ id: '', count: 0 });

  const logAudioDiag = useCallback((event, extra = {}) => {
    try {
      const el = audioRef.current;
      console.info('[OpenTune Audio]', event, {
        engine: engineRef.current,
        trackId: stateRef.current.currentTrack?.id || '',
        visibility: document.visibilityState,
        readyState: el ? el.readyState : -1,
        networkState: el ? el.networkState : -1,
        paused: el ? el.paused : true,
        currentTime: el ? Number((el.currentTime || 0).toFixed(2)) : 0,
        error: el?.error ? { code: el.error.code, message: el.error.message } : null,
        ...extra,
      });
    } catch {}
  }, []);
  const preloadedRef = useRef({ id: '', url: '' });
  const preloadedBlobRef = useRef({ id: '', blobUrl: '' });
  const infiniteQueueSeedRef = useRef('');
  const ytPlayerRef = useRef(null);
  const ytReadyRef = useRef(false);
  const ytHostRef = useRef(null);
  const engineRef = useRef('audio');
  const inlineVideoCtrlRef = useRef(null);
  const shuffleHistoryRef = useRef([]);
  const shuffleForwardRef = useRef([]);
  const [nextShuffleIdx, setNextShuffleIdx] = useState(-1);
  const toastTimerRef = useRef(null);
  const stateRef = useRef({});
  stateRef.current = { queue, queueIndex, currentTrack, isPlaying, isShuffle, repeatMode, prefs, aiConfig, sleepEndAt };

  const toast = useCallback((msg) => {
    setToastMsg(msg);
    clearTimeout(toastTimerRef.current);
    toastTimerRef.current = setTimeout(() => setToastMsg(''), 2600);
  }, []);

  useEffect(() => {
    const useSongMonet = prefs.dynamicTheme || prefs.theme === 'monet';
    document.body.dataset.theme = prefs.pureBlack ? 'rustle-black' : prefs.theme;
    document.body.dataset.uiTheme = prefs.uiThemeStyle || 'default';
    document.body.dataset.playerStyle = prefs.playerStyle;
    document.body.dataset.playerBg = prefs.playerBg;
    document.body.dataset.sliderStyle = prefs.sliderStyle;
    document.body.classList.toggle('cover-anim', Boolean(prefs.coverAnim));
    document.body.classList.toggle('no-glass', !prefs.liquidGlass || prefs.disableBlur);
    document.body.classList.toggle('pure-black', Boolean(prefs.pureBlack));
    document.documentElement.style.setProperty('--art-radius', `${prefs.cornerRadius}px`);
    document.documentElement.style.setProperty('--player-blur', `${prefs.disableBlur ? 0 : prefs.blurRadius}px`);

    if (useSongMonet && currentTrack?.thumbnail) {
      extractArtColors(currentTrack.thumbnail, true, prefs.pureBlack);
    } else if (prefs.theme === 'custom') {
      const [r, g, b] = hexToRgb(prefs.customSeed);
      applyMonetPalette(r, g, b, prefs.pureBlack);
    } else {
      clearMonetOverrides();
      const themeBgMap = {
        rustle: '#0c0809',
        'studio-light': '#f3f3f1',
        'studio-dark': '#0c0c0e',
        monet: '#0c0809',
        ocean: '#071018',
        spotify: '#08110b',
        tokyo: '#0f111c',
        crimson: '#110709',
        lavender: '#0e0914',
        amber: '#110b06',
        emerald: '#06110d',
      };
      const bg = prefs.pureBlack ? '#000000' : (themeBgMap[prefs.theme] || '#0c0809');
      const meta = document.querySelector('meta[name="theme-color"]');
      if (meta) meta.setAttribute('content', bg);
    }

    if (audioRef.current) {
      audioRef.current.playbackRate = prefs.speed || 1;
      audioRef.current.volume = Math.max(0, Math.min(1, prefs.audioVolume ?? 1));
    }
    if (ytPlayerRef.current && ytReadyRef.current) {
      try {
        ytPlayerRef.current.setPlaybackRate(prefs.speed || 1);
        ytPlayerRef.current.setVolume(Math.round((prefs.audioVolume ?? 1) * 100));
      } catch {}
    }
  }, [prefs, currentTrack?.thumbnail]);

  useEffect(() => {
    document.body.classList.toggle('is-playing', isPlaying);
    document.body.classList.toggle('has-mini-player', Boolean(currentTrack));
  }, [isPlaying, currentTrack]);

  useEffect(() => {
    const onNet = () => setOnline(navigator.onLine !== false);
    window.addEventListener('online', onNet);
    window.addEventListener('offline', onNet);
    return () => {
      window.removeEventListener('online', onNet);
      window.removeEventListener('offline', onNet);
    };
  }, []);

  const updatePref = useCallback((key, value) => {
    const keyMap = {
      theme: STORAGE_KEYS.theme,
      dynamicTheme: STORAGE_KEYS.dynamicTheme,
      pureBlack: STORAGE_KEYS.pureBlack,
      customSeed: STORAGE_KEYS.customSeed,
      playerStyle: STORAGE_KEYS.playerStyle,
      uiThemeStyle: STORAGE_KEYS.uiThemeStyle,
      playerBg: STORAGE_KEYS.playerBg,
      playerButtonsStyle: STORAGE_KEYS.playerButtonsStyle,
      sliderStyle: STORAGE_KEYS.sliderStyle,
      cornerRadius: STORAGE_KEYS.cornerRadius,
      blurRadius: STORAGE_KEYS.blurRadius,
      disableBlur: STORAGE_KEYS.disableBlur,
      coverAnim: STORAGE_KEYS.coverAnim,
      liquidGlass: STORAGE_KEYS.liquidGlass,
      showHomeChips: STORAGE_KEYS.showHomeChips,
      speed: STORAGE_KEYS.speed,
      audioQuality: STORAGE_KEYS.audioQuality,
      audioVolume: 'opentune_web_volume',
      crossfade: 'opentune_web_crossfade',
      normalizeAudio: 'opentune_web_normalize',
      eqPreset: STORAGE_KEYS.eqPreset,
      skipSilence: STORAGE_KEYS.skipSilence,
      persistentQueue: STORAGE_KEYS.persistentQueue,
      contentCountry: STORAGE_KEYS.contentCountry,
      autoRegion: STORAGE_KEYS.autoRegion,
      contentLang: STORAGE_KEYS.contentLang,
      hideExplicit: STORAGE_KEYS.hideExplicit,
      hideVideo: STORAGE_KEYS.hideVideo,
      lyricsProvider: STORAGE_KEYS.lyricsProvider,
      lyricsFont: STORAGE_KEYS.lyricsFont,
      lyricsAnimStyle: STORAGE_KEYS.lyricsAnimStyle,
      lyricsFontSize: STORAGE_KEYS.lyricsFontSize,
      lyricsOffset: STORAGE_KEYS.lyricsOffset,
      showCodecOnPlayer: STORAGE_KEYS.showCodecOnPlayer,
      seekExtraSeconds: STORAGE_KEYS.seekExtraSeconds,
      pauseHistory: STORAGE_KEYS.pauseHistory,
    };
    const sk = keyMap[key];
    if (sk) {
      localStorage.setItem(sk, typeof value === 'boolean' ? (value ? '1' : '0') : String(value));
    }
    setPrefs((prev) => ({ ...prev, [key]: value }));
  }, []);

  const saveAiConfig = useCallback((nextCfg) => {
    setAiConfig(nextCfg);
    saveJson(STORAGE_KEYS.ai, nextCfg);
  }, []);

  const loadHomeFeed = useCallback(async (query) => {
    const q = query || HOME_CHIPS[0].query;
    setHomeChip(q);
    setHomeLoading(true);
    try {
      const items = await searchSongs(q, 'song', {
        gl: stateRef.current.prefs.contentCountry,
        hl: stateRef.current.prefs.contentLang,
      });
      if (items.length) {
        setHomeFeed(items);
        setTimeout(() => {
          items.slice(0, 3).forEach((t) => prefetchAudioStream(t, stateRef.current.prefs.audioQuality));
        }, 350);
      }
    } catch {
      toast('Could not load home feed');
    } finally {
      setHomeLoading(false);
    }
  }, [toast]);

  useEffect(() => {
    loadHomeFeed(HOME_CHIPS[0].query);
  }, [loadHomeFeed]);

  const detectRegionByIp = useCallback(async (silent = false) => {
    try {
      const r = await fetch('/api/search?geo=1', { signal: AbortSignal.timeout(4500) });
      if (!r.ok) return null;
      const d = await r.json();
      const code = String(d?.country || 'IN').toUpperCase();
      if (/^[A-Z]{2}$/.test(code)) {
        const prev = stateRef.current.prefs.contentCountry;
        updatePref('contentCountry', code);
        if (!silent) toast(`Region detected: ${code}${d?.city ? ` (${d.city})` : ''}`);
        if (prev !== code) {
          loadHomeFeed(stateRef.current.homeChip);
        }
        return code;
      }
    } catch {
      if (!silent) toast('Could not detect region from IP');
    }
    return null;
  }, [updatePref, toast, loadHomeFeed]);

  useEffect(() => {
    if (prefs.autoRegion) {
      detectRegionByIp(true);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [prefs.autoRegion]);

  const pauseAll = useCallback(() => {
    audioRef.current?.pause();
    if (ytPlayerRef.current && ytReadyRef.current) {
      try { ytPlayerRef.current.pauseVideo(); } catch {}
    }
    setIsPlaying(false);
  }, []);

  // Sleep Timer countdown
  useEffect(() => {
    if (sleepEndAt <= 0) {
      setSleepMinutesLeft(0);
      return undefined;
    }
    const tick = () => {
      const diff = sleepEndAt - Date.now();
      if (diff <= 0) {
        pauseAll();
        setSleepEndAt(0);
        setSleepMinutesLeft(0);
        toast('Sleep timer paused playback');
      } else {
        setSleepMinutesLeft(Math.ceil(diff / 60000));
      }
    };
    tick();
    const id = setInterval(tick, 1000);
    return () => clearInterval(id);
  }, [sleepEndAt, pauseAll, toast]);

  const startSleepTimer = useCallback((minutes) => {
    if (minutes === -1) {
      setSleepEndAt(-1);
      toast('Sleep timer: pause after current song');
    } else if (minutes > 0) {
      setSleepEndAt(Date.now() + minutes * 60000);
      toast(`Sleep timer set for ${minutes} min`);
    } else {
      setSleepEndAt(0);
      toast('Sleep timer cancelled');
    }
  }, [toast]);

  const playNextRef = useRef(() => {});
  const playPrevRef = useRef(() => {});
  const seekToRef = useRef(() => {});
  const bgPermAskedRef = useRef(false);

  const requestBackgroundPermissions = useCallback(async (quiet = false) => {
    const results = [];
    if ('Notification' in window) {
      try {
        if (Notification.permission === 'default') {
          const perm = await Notification.requestPermission();
          results.push(`Notifications: ${perm}`);
        } else {
          results.push(`Notifications: ${Notification.permission}`);
        }
      } catch {}
    }
    if (navigator.storage?.persist) {
      try {
        const persisted = await navigator.storage.persist();
        results.push(`Offline Storage: ${persisted ? 'persistent' : 'standard'}`);
      } catch {}
    }
    if (!quiet && results.length) {
      toast(results.join(' • '));
    }
    return results;
  }, [toast]);

  const ensureYtPlayer = useCallback(async (initialVideoId) => {
    await loadYtIframeApi();
    if (ytPlayerRef.current && ytReadyRef.current) return ytPlayerRef.current;
    if (!window.YT || !window.YT.Player) throw new Error('YouTube Player API unavailable');
    return new Promise((resolve, reject) => {
      const host = ytHostRef.current;
      if (!host) return reject(new Error('Missing YouTube host'));
      host.innerHTML = '<div id="yt-audio-player"></div>';
      ytPlayerRef.current = new window.YT.Player('yt-audio-player', {
        height: '2',
        width: '2',
        videoId: initialVideoId || '',
        playerVars: {
          autoplay: 1,
          playsinline: 1,
          controls: 0,
          rel: 0,
          modestbranding: 1,
          origin: location.origin,
        },
        events: {
          onReady: () => {
            ytReadyRef.current = true;
            resolve(ytPlayerRef.current);
          },
          onStateChange: (ev) => {
            if (engineRef.current !== 'yt') return;
            const s = ev.data;
            if (s === 1 || s === 3) setIsPlaying(true);
            else if (s === 2) setIsPlaying(false);
            else if (s === 0) {
              if (stateRef.current.sleepEndAt === -1) {
                setSleepEndAt(0);
                setIsPlaying(false);
                toast('Sleep timer paused playback');
              } else {
                playNextRef.current();
              }
            }
          },
          onError: () => {
            if (engineRef.current === 'yt') {
              setIsPlaying(false);
              toast('Stream unavailable — try another track');
            }
          },
        },
      });
    });
  }, [toast]);

  useEffect(() => {
    const id = setInterval(() => {
      if (engineRef.current === 'yt' && ytPlayerRef.current && ytReadyRef.current) {
        try {
          const cur = Number(ytPlayerRef.current.getCurrentTime?.() || 0);
          const dur = Number(ytPlayerRef.current.getDuration?.() || 0);
          setCurrentTime(cur);
          if (dur > 0) setDuration(dur);
        } catch {}
      }
    }, 250);
    return () => clearInterval(id);
  }, []);

  // Restore dynamic art colors for saved track on mount
  useEffect(() => {
    if (initialPlayback?.currentTrack?.thumbnail) {
      extractArtColors(
        initialPlayback.currentTrack.thumbnail,
        prefs.dynamicTheme || prefs.theme === 'monet',
        prefs.pureBlack,
      );
    }
  }, []);

  // Persist current song, queue, and timeline position across refreshes
  useEffect(() => {
    if (!prefs.persistentQueue || !currentTrack?.id) return;
    const now = Date.now();
    if (now - lastSavedPlaybackAtRef.current < 5000 && isPlaying) return;
    lastSavedPlaybackAtRef.current = now;
    saveJson(PLAYBACK_STATE_KEY, {
      currentTrack,
      queue: (queue || []).slice(0, 80),
      queueIndex,
      isShuffle,
      repeatMode,
      currentTime,
      duration,
    });
  }, [prefs.persistentQueue, currentTrack, queue, queueIndex, isShuffle, repeatMode, currentTime, duration, isPlaying]);

  useEffect(() => {
    const flushPlayback = () => {
      const s = stateRef.current;
      if (!s.prefs?.persistentQueue || !s.currentTrack?.id) return;
      saveJson(PLAYBACK_STATE_KEY, {
        currentTrack: s.currentTrack,
        queue: (s.queue || []).slice(0, 80),
        queueIndex: s.queueIndex,
        isShuffle: s.isShuffle,
        repeatMode: s.repeatMode,
        currentTime: audioRef.current?.currentTime || s.currentTime || 0,
        duration: audioRef.current?.duration || s.duration || 0,
      });
    };
    window.addEventListener('beforeunload', flushPlayback);
    window.addEventListener('pagehide', flushPlayback);
    return () => {
      window.removeEventListener('beforeunload', flushPlayback);
      window.removeEventListener('pagehide', flushPlayback);
    };
  }, []);

  const applyRestoreSeekSafely = useCallback((el) => {
    const target = restoringSeekRef.current;
    if (!el || target <= 1) return;
    const doSeek = () => {
      try {
        el.currentTime = target;
        setCurrentTime(target);
        restoringSeekRef.current = 0;
      } catch {}
    };
    if (el.readyState >= 1) {
      doSeek();
    } else {
      const onMeta = () => {
        el.removeEventListener('loadedmetadata', onMeta);
        el.removeEventListener('canplay', onMeta);
        doSeek();
      };
      el.addEventListener('loadedmetadata', onMeta);
      el.addEventListener('canplay', onMeta);
    }
  }, []);

  // Pre-warm restored track URL on mount so clicking Play after reload is instant
  useEffect(() => {
    const saved = initialPlayback?.currentTrack;
    if (!saved?.id || String(saved.id).startsWith('itunes_')) return;
    let cancelled = false;
    (async () => {
      try {
        const off = await getOfflineAudioUrl(saved.id);
        if (cancelled) { if (off) URL.revokeObjectURL(off); return; }
        if (off) {
          preloadedBlobRef.current = { id: saved.id, blobUrl: off };
          preloadedRef.current = { id: saved.id, url: off };
          return;
        }
        if (online && !offlineMode) {
          const url = await getAudioStreamUrl(saved, stateRef.current.prefs.audioQuality);
          if (!cancelled && url) preloadedRef.current = { id: saved.id, url };
        }
      } catch {}
    })();
    return () => { cancelled = true; };
  }, []);

  const playTrack = useCallback(async (rawTrack, newQueue = null, idx = 0, opts = {}) => {
    if (!rawTrack?.id) return;
    const seq = ++playSeqRef.current;
    const alreadyStartedUrl = opts?.alreadyStartedUrl || '';

    // Synchronously preserve iOS Safari / PWA user-gesture token by starting HTML5 <audio>
    // BEFORE any await (avoids NotAllowedError and prevents falling back to YouTube IFrame,
    // which iOS always pauses when minimized or screen-locked).
    let syncPlayPromise = null;
    let syncStartedUrl = '';
    if (
      !alreadyStartedUrl &&
      !String(rawTrack.id).startsWith('itunes_') &&
      online &&
      !offlineMode &&
      !isTrackCached(rawTrack.id) &&
      audioRef.current
    ) {
      try {
        const el = audioRef.current;
        const qVal = stateRef.current.prefs.audioQuality || 'auto';
        if (preloadedBlobRef.current.id === rawTrack.id && preloadedBlobRef.current.blobUrl) {
          syncStartedUrl = preloadedBlobRef.current.blobUrl;
        } else if (preloadedRef.current.id === rawTrack.id && preloadedRef.current.url) {
          const pre = preloadedRef.current.url;
          syncStartedUrl = /^https:\/\/[a-z0-9.-]+\.googlevideo\.com\//i.test(pre)
            ? `/api/audio?id=${encodeURIComponent(rawTrack.id)}&quality=${encodeURIComponent(qVal)}&proxy=1&u=${encodeURIComponent(pre)}`
            : pre;
        } else {
          syncStartedUrl = `/api/audio?id=${encodeURIComponent(rawTrack.id)}&title=${encodeURIComponent(rawTrack.title || '')}&artist=${encodeURIComponent(rawTrack.artist || '')}&quality=${encodeURIComponent(qVal)}&proxy=1`;
        }
        engineRef.current = 'audio';
        wantPlayingRef.current = true;
        lastAudioTimeRef.current = 0;
        recoveryRef.current = { id: rawTrack.id, count: 0 };
        el.src = syncStartedUrl;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        el.volume = Math.max(0, Math.min(1, stateRef.current.prefs.audioVolume ?? 1));
        applyRestoreSeekSafely(el);
        syncPlayPromise = el.play();
      } catch {}
    }

    // Pause previous song unless onEnded or synchronous start already kicked off the track
    if (!alreadyStartedUrl && !syncPlayPromise) {
      try {
        if (audioRef.current && !audioRef.current.paused) {
          audioRef.current.pause();
        }
      } catch {}
    }
    try { ytPlayerRef.current?.stopVideo?.(); } catch {}
    if (!alreadyStartedUrl && !syncPlayPromise) setIsPlaying(false);

    let track = normalizeTrack(rawTrack);
    delete track.previewUrl;

    // Always resolve legacy itunes_ IDs to full YouTube tracks
    if (String(track.id).startsWith('itunes_')) {
      toast(`Finding full song for ${track.title}...`);
      try {
        const ytHits = await searchSongs(`${track.title} ${track.artist || ''}`, 'song', {
          gl: stateRef.current.prefs.contentCountry,
          hl: stateRef.current.prefs.contentLang,
        });
        if (playSeqRef.current !== seq) return;
        const fullMatch = ytHits.find((h) => h.id && !String(h.id).startsWith('itunes_'));
        if (fullMatch) {
          track = { ...fullMatch, thumbnail: fullMatch.thumbnail || track.thumbnail, rawThumbnail: fullMatch.rawThumbnail || track.rawThumbnail };
        }
      } catch {}
    }

    if (playSeqRef.current !== seq) return;
    if (String(track.id).startsWith('itunes_')) {
      return toast('Could not resolve full song stream. Try another result.');
    }

    if (Array.isArray(newQueue)) {
      const normalized = newQueue.map(normalizeTrack).filter(Boolean);
      if (normalized[idx]) normalized[idx] = track;
      setQueue(normalized);
      setQueueIndex(idx);
      stateRef.current = { ...stateRef.current, queue: normalized, queueIndex: idx, currentTrack: track };
      shuffleHistoryRef.current = [];
      shuffleForwardRef.current = [];
    } else {
      const curQ = stateRef.current.queue || [];
      const resolvedIdx = (typeof idx === 'number' && idx >= 0 && curQ[idx]?.id === track.id)
        ? idx
        : curQ.findIndex((t) => t?.id === track.id);
      if (resolvedIdx >= 0) {
        setQueueIndex(resolvedIdx);
        stateRef.current = { ...stateRef.current, queueIndex: resolvedIdx, currentTrack: track };
      } else {
        stateRef.current = { ...stateRef.current, currentTrack: track };
      }
    }
    setCurrentTrack(track);
    if (restoringSeekRef.current <= 0) {
      pendingRestoreSeekRef.current = 0;
      setCurrentTime(0);
    }
    setDuration(Number(track.duration) || 0);
    extractArtColors(track.thumbnail, stateRef.current.prefs.dynamicTheme || stateRef.current.prefs.theme === 'monet', stateRef.current.prefs.pureBlack);

    if (!stateRef.current.prefs.pauseHistory) {
      setRecent((prev) => {
        const next = [track, ...prev.filter((t) => t.id !== track.id)].slice(0, 30);
        saveJson(STORAGE_KEYS.recent, next);
        return next;
      });
      setPlayCount((prev) => {
        const n = prev + 1;
        localStorage.setItem(STORAGE_KEYS.playCount, String(n));
        return n;
      });
    }

    if ('mediaSession' in navigator) {
      try {
        const art = track.thumbnail || '/icon.png';
        navigator.mediaSession.metadata = new MediaMetadata({
          title: track.title,
          artist: track.artist || 'OpenTune',
          album: track.album || 'OpenTune',
          artwork: [
            { src: art, sizes: '96x96', type: 'image/jpeg' },
            { src: art, sizes: '128x128', type: 'image/jpeg' },
            { src: art, sizes: '256x256', type: 'image/jpeg' },
            { src: art, sizes: '512x512', type: 'image/jpeg' },
          ],
        });
      } catch {}
    }

    // 0a. If synchronous user-gesture play was kicked off at the top of playTrack, await it and return
    if (syncPlayPromise && audioRef.current) {
      try {
        await syncPlayPromise;
        if (playSeqRef.current !== seq) { audioRef.current.pause(); return; }
        applyRestoreSeekSafely(audioRef.current);
        setIsPlaying(true);
        try { if ('mediaSession' in navigator) navigator.mediaSession.playbackState = 'playing'; } catch {}
        autoCachePlayedTrack(track, syncStartedUrl);
        const qList = Array.isArray(newQueue) ? newQueue : stateRef.current.queue;
        const curI = Array.isArray(newQueue) ? idx : (typeof idx === 'number' && idx >= 0 ? idx : stateRef.current.queueIndex);
        if (qList?.[curI + 1]) prefetchAudioStream(qList[curI + 1], stateRef.current.prefs.audioQuality);
        if (qList?.[curI + 2]) prefetchAudioStream(qList[curI + 2], stateRef.current.prefs.audioQuality);
        return;
      } catch {}
    }

    // 0. If onEnded already started this track synchronously from preloaded cache/URL, just sync state & preload next
    if (alreadyStartedUrl && audioRef.current) {
      engineRef.current = 'audio';
      setIsPlaying(true);
      const qList = Array.isArray(newQueue) ? newQueue : stateRef.current.queue;
      const curI = Array.isArray(newQueue) ? idx : (typeof idx === 'number' && idx >= 0 ? idx : stateRef.current.queueIndex);
      if (qList?.[curI + 1]) prefetchAudioStream(qList[curI + 1], stateRef.current.prefs.audioQuality);
      if (qList?.[curI + 2]) prefetchAudioStream(qList[curI + 2], stateRef.current.prefs.audioQuality);
      return;
    }

    // 0b. Instantaneous in-memory preloaded Blob URL (0ms wait)
    if (preloadedBlobRef.current.id === track.id && preloadedBlobRef.current.blobUrl && audioRef.current) {
      try {
        if (offlineBlobUrlRef.current && offlineBlobUrlRef.current !== preloadedBlobRef.current.blobUrl) {
          URL.revokeObjectURL(offlineBlobUrlRef.current);
        }
        offlineBlobUrlRef.current = preloadedBlobRef.current.blobUrl;
        engineRef.current = 'audio';
        const el = audioRef.current;
        el.src = preloadedBlobRef.current.blobUrl;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        el.volume = Math.max(0, Math.min(1, stateRef.current.prefs.audioVolume ?? 1));
        applyRestoreSeekSafely(el);
        await el.play();
        if (playSeqRef.current !== seq) { el.pause(); return; }
        applyRestoreSeekSafely(el);
        setIsPlaying(true);
        const qList = Array.isArray(newQueue) ? newQueue : stateRef.current.queue;
        const curI = Array.isArray(newQueue) ? idx : (typeof idx === 'number' && idx >= 0 ? idx : stateRef.current.queueIndex);
        if (qList?.[curI + 1]) prefetchAudioStream(qList[curI + 1], stateRef.current.prefs.audioQuality);
        if (qList?.[curI + 2]) prefetchAudioStream(qList[curI + 2], stateRef.current.prefs.audioQuality);
        return;
      } catch {}
    }

    // 1. Play from browser offline cache first (zero internet used)
    try {
      const cachedUrl = await getOfflineAudioUrl(track.id);
      if (playSeqRef.current !== seq) {
        if (cachedUrl) URL.revokeObjectURL(cachedUrl);
        return;
      }
      if (cachedUrl) {
        if (offlineBlobUrlRef.current) URL.revokeObjectURL(offlineBlobUrlRef.current);
        offlineBlobUrlRef.current = cachedUrl;
        engineRef.current = 'audio';
        const el = audioRef.current;
        if (el) {
          el.src = cachedUrl;
          el.playbackRate = stateRef.current.prefs.speed || 1;
          el.volume = Math.max(0, Math.min(1, stateRef.current.prefs.audioVolume ?? 1));
          applyRestoreSeekSafely(el);
          await el.play();
          if (playSeqRef.current !== seq) { el.pause(); return; }
          applyRestoreSeekSafely(el);
          setIsPlaying(true);
          toast(`Playing offline: ${track.title}`);
          return;
        }
      }
    } catch {}

    if (playSeqRef.current !== seq) return;
    if (offlineMode || !online) {
      toast('Offline mode — this song is not downloaded yet');
      return;
    }

    toast(`Playing ${track.title}...`);
    wantPlayingRef.current = true;
    lastAudioTimeRef.current = 0;
    recoveryRef.current = { id: track.id, count: 0 };
    // 2. Try native <audio> stream FIRST (route IP-locked googlevideo URLs straight through proxy=1 so there is zero 403 stall)
    try {
      const qVal = stateRef.current.prefs.audioQuality;
      const url = (preloadedRef.current.id === track.id && preloadedRef.current.url)
        ? preloadedRef.current.url
        : await getAudioStreamUrl(track, qVal);
      if (playSeqRef.current !== seq) return;
      const playableUrl = /^https:\/\/[a-z0-9.-]+\.googlevideo\.com\//i.test(url)
        ? `/api/audio?id=${encodeURIComponent(track.id)}&quality=${encodeURIComponent(qVal)}&proxy=1&u=${encodeURIComponent(url)}`
        : url;
      engineRef.current = 'audio';
      const el = audioRef.current;
      if (el) {
        el.src = playableUrl;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        el.volume = Math.max(0, Math.min(1, stateRef.current.prefs.audioVolume ?? 1));
        applyRestoreSeekSafely(el);
        await el.play();
        if (playSeqRef.current !== seq) { el.pause(); return; }
        applyRestoreSeekSafely(el);
        setIsPlaying(true);
        autoCachePlayedTrack(track, url);
        const qList = Array.isArray(newQueue) ? newQueue : stateRef.current.queue;
        const curI = Array.isArray(newQueue) ? idx : (typeof idx === 'number' && idx >= 0 ? idx : stateRef.current.queueIndex);
        if (qList?.[curI + 1]) prefetchAudioStream(qList[curI + 1], stateRef.current.prefs.audioQuality);
        if (qList?.[curI + 2]) prefetchAudioStream(qList[curI + 2], stateRef.current.prefs.audioQuality);
        return;
      }
    } catch {}

    if (playSeqRef.current !== seq) return;
    // 2b. If direct stream failed (e.g. IP-locked googlevideo URL), play exact YouTube ID via /api/audio proxy
    try {
      const el = audioRef.current;
      if (el) {
        engineRef.current = 'audio';
        el.src = `/api/audio?id=${encodeURIComponent(track.id)}&title=${encodeURIComponent(track.title || '')}&artist=${encodeURIComponent(track.artist || '')}&quality=low&proxy=1`;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        el.volume = Math.max(0, Math.min(1, stateRef.current.prefs.audioVolume ?? 1));
        applyRestoreSeekSafely(el);
        await el.play();
        if (playSeqRef.current !== seq) { el.pause(); return; }
        applyRestoreSeekSafely(el);
        setIsPlaying(true);
        autoCachePlayedTrack(track);
        const qList = Array.isArray(newQueue) ? newQueue : stateRef.current.queue;
        const curI = Array.isArray(newQueue) ? idx : (typeof idx === 'number' && idx >= 0 ? idx : stateRef.current.queueIndex);
        if (qList?.[curI + 1]) prefetchAudioStream(qList[curI + 1], stateRef.current.prefs.audioQuality);
        if (qList?.[curI + 2]) prefetchAudioStream(qList[curI + 2], stateRef.current.prefs.audioQuality);
        return;
      }
    } catch {}

    if (playSeqRef.current !== seq) return;
    // 3. Fallback to YouTube IFrame if direct audio stream failed
    try {
      audioRef.current?.pause();
      engineRef.current = 'yt';
      const player = await ensureYtPlayer(track.id);
      if (playSeqRef.current !== seq) return;
      if (player.loadVideoById) player.loadVideoById(track.id);
      player.setPlaybackRate?.(stateRef.current.prefs.speed || 1);
      player.setVolume?.(Math.round((stateRef.current.prefs.audioVolume ?? 1) * 100));
      if (restoringSeekRef.current > 1) {
        const seekTarget = restoringSeekRef.current;
        restoringSeekRef.current = 0;
        try {
          player.seekTo?.(seekTarget, true);
          setCurrentTime(seekTarget);
        } catch {}
      }
      player.playVideo?.();
      setIsPlaying(true);
      return;
    } catch {
      if (playSeqRef.current !== seq) return;
      toast('Opening Video Player...');
      setCurrentVideoId(track.id);
      setActiveView('video');
    }
  }, [ensureYtPlayer, offlineMode, online, setActiveView, toast]);

  const startRadio = useCallback(async (track = currentTrack) => {
    if (!track?.title) return;
    toast(`Starting radio from ${track.title}...`);
    try {
      const hits = await getTasteRadioTracks(track, {
        gl: stateRef.current.prefs.contentCountry,
        hl: stateRef.current.prefs.contentLang,
      });
      const radioQueue = [track, ...hits.filter((h) => h.id !== track.id)].slice(0, 30);
      setQueue(radioQueue);
      setQueueIndex(0);
      toast(`Radio queue ready (${radioQueue.length} songs)`);
    } catch {
      toast('Could not start radio');
    }
  }, [currentTrack, toast]);

  const playWithTasteRadio = useCallback(async (rawTrack) => {
    if (!rawTrack?.id) return;
    const norm = normalizeTrack(rawTrack);
    await playTrack(norm, [norm], 0);
    getTasteRadioTracks(norm, {
      gl: stateRef.current.prefs.contentCountry,
      hl: stateRef.current.prefs.contentLang,
    }).then((tasteHits) => {
      if (!tasteHits.length) return;
      if (stateRef.current.currentTrack?.id !== norm.id) return;
      const merged = [norm, ...tasteHits.filter((h) => h.id !== norm.id)].slice(0, 30);
      setQueue(merged);
      setQueueIndex(0);
      stateRef.current = { ...stateRef.current, queue: merged, queueIndex: 0 };
      const q = stateRef.current.prefs.audioQuality;
      if (merged[1]) prefetchAudioStream(merged[1], q);
      if (merged[2]) prefetchAudioStream(merged[2], q);
    }).catch(() => {});
  }, [playTrack]);

  const registerInlineVideo = useCallback((ctrl) => {
    inlineVideoCtrlRef.current = ctrl || null;
    if (ctrl) {
      try { audioRef.current?.pause(); } catch {}
      try { ytPlayerRef.current?.pauseVideo?.(); } catch {}
    }
  }, []);

  const syncInlineVideo = useCallback(({ currentTime: t, duration: d, isPlaying: p }) => {
    if (typeof t === 'number' && Number.isFinite(t)) setCurrentTime(t);
    if (typeof d === 'number' && Number.isFinite(d) && d > 0) setDuration(d);
    if (typeof p === 'boolean') setIsPlaying(p);
  }, []);

  const seekTo = useCallback((sec) => {
    const target = Math.max(0, Number(sec) || 0);
    if (pendingRestoreSeekRef.current > 0 && !audioRef.current?.getAttribute('src') && !audioRef.current?.currentSrc) {
      pendingRestoreSeekRef.current = target;
      setCurrentTime(target);
      return;
    }
    if (inlineVideoCtrlRef.current?.seekTo) {
      inlineVideoCtrlRef.current.seekTo(target);
      setCurrentTime(target);
      return;
    }
    if (engineRef.current === 'yt' && ytPlayerRef.current?.seekTo) {
      try { ytPlayerRef.current.seekTo(target, true); } catch {}
    } else if (audioRef.current) {
      audioRef.current.currentTime = target;
    }
    setCurrentTime(target);
  }, []);

  const togglePlayback = useCallback(() => {
    if (inlineVideoCtrlRef.current?.togglePlay) {
      inlineVideoCtrlRef.current.togglePlay();
      return;
    }
    if (engineRef.current === 'yt' && ytPlayerRef.current && ytReadyRef.current) {
      if (isPlaying) ytPlayerRef.current.pauseVideo();
      else ytPlayerRef.current.playVideo();
      return;
    }
    const el = audioRef.current;
    if (!el) return;
    if (!el.getAttribute('src') && !el.currentSrc && stateRef.current.currentTrack?.id) {
      restoringSeekRef.current = pendingRestoreSeekRef.current;
      pendingRestoreSeekRef.current = 0;
      playTrack(stateRef.current.currentTrack, null, stateRef.current.queueIndex);
      return;
    }
    if (el.paused) {
      wantPlayingRef.current = true;
      el.play().catch(() => {});
    } else {
      wantPlayingRef.current = false;
      el.pause();
    }
  }, [isPlaying, playTrack]);

  const resumeAudioAt = useCallback((sec, shouldPlay = true) => {
    inlineVideoCtrlRef.current = null;
    const target = Math.max(0, Number(sec) || 0);
    if (engineRef.current === 'yt' && ytPlayerRef.current && ytReadyRef.current) {
      try {
        ytPlayerRef.current.seekTo(target, true);
        if (shouldPlay) ytPlayerRef.current.playVideo();
      } catch {}
    } else if (audioRef.current) {
      try { audioRef.current.currentTime = target; } catch {}
      if (shouldPlay) audioRef.current.play().catch(() => {});
    }
    setCurrentTime(target);
    if (shouldPlay) setIsPlaying(true);
  }, []);

  const pickNextShuffleIdx = useCallback((qLen, curIdx, historyArr) => {
    if (qLen <= 1) return -1;
    const recentSet = new Set(historyArr.slice(-(qLen - 1)));
    recentSet.add(curIdx);
    const pool = [];
    for (let i = 0; i < qLen; i++) {
      if (!recentSet.has(i)) pool.push(i);
    }
    if (pool.length === 0) {
      for (let i = 0; i < qLen; i++) {
        if (i !== curIdx) pool.push(i);
      }
    }
    return pool[Math.floor(Math.random() * pool.length)];
  }, []);

  useEffect(() => {
    if (!isShuffle || queue.length <= 1) {
      setNextShuffleIdx(-1);
      return;
    }
    if (shuffleForwardRef.current.length > 0) {
      const peek = shuffleForwardRef.current[shuffleForwardRef.current.length - 1];
      if (peek >= 0 && peek < queue.length && peek !== queueIndex) {
        setNextShuffleIdx(peek);
        prefetchAudioStream(queue[peek], stateRef.current.prefs.audioQuality);
        return;
      }
    }
    const candidate = pickNextShuffleIdx(queue.length, queueIndex, shuffleHistoryRef.current);
    setNextShuffleIdx(candidate);
    if (candidate >= 0 && queue[candidate]) {
      prefetchAudioStream(queue[candidate], stateRef.current.prefs.audioQuality);
    }
  }, [isShuffle, queue, queueIndex, pickNextShuffleIdx]);

  const nextUpIndex = useMemo(() => {
    if (!queue.length) return -1;
    if (repeatMode === 'one') return queueIndex;
    if (isShuffle && queue.length > 1) return nextShuffleIdx;
    if (queueIndex + 1 < queue.length) return queueIndex + 1;
    if (repeatMode === 'all') return 0;
    return -1;
  }, [queue.length, queueIndex, repeatMode, isShuffle, nextShuffleIdx]);

  // Pre-buffer & cache the next upcoming track in memory/Cache Storage for seamless zero-wait transitions
  useEffect(() => {
    if (!online) return;
    if (nextUpIndex < 0 || nextUpIndex >= queue.length) return;
    const nextTrack = queue[nextUpIndex];
    if (!nextTrack?.id || nextTrack.id === currentTrack?.id || String(nextTrack.id).startsWith('itunes_')) return;

    let cancelled = false;
    const quality = prefs.audioQuality;
    const timer = setTimeout(async () => {
      try {
        // 1. If already in offline Cache Storage, load Blob URL into memory immediately
        const cachedBlobUrl = await getOfflineAudioUrl(nextTrack.id);
        if (cancelled) {
          if (cachedBlobUrl) URL.revokeObjectURL(cachedBlobUrl);
          return;
        }
        if (cachedBlobUrl) {
          if (preloadedBlobRef.current.blobUrl && preloadedBlobRef.current.blobUrl !== cachedBlobUrl) {
            URL.revokeObjectURL(preloadedBlobRef.current.blobUrl);
          }
          preloadedBlobRef.current = { id: nextTrack.id, blobUrl: cachedBlobUrl };
          preloadedRef.current = { id: nextTrack.id, url: cachedBlobUrl };
          return;
        }

        if (offlineMode) return;
        // 2. Resolve stream URL and pre-cache audio bytes into Cache Storage + memory Blob
        const url = await getAudioStreamUrl(nextTrack, quality);
        if (cancelled || !url) return;
        preloadedRef.current = { id: nextTrack.id, url };
        await autoCachePlayedTrack(nextTrack, url);
        if (cancelled) return;
        const freshBlobUrl = await getOfflineAudioUrl(nextTrack.id);
        if (cancelled) {
          if (freshBlobUrl) URL.revokeObjectURL(freshBlobUrl);
          return;
        }
        if (freshBlobUrl) {
          if (preloadedBlobRef.current.blobUrl && preloadedBlobRef.current.blobUrl !== freshBlobUrl) {
            URL.revokeObjectURL(preloadedBlobRef.current.blobUrl);
          }
          preloadedBlobRef.current = { id: nextTrack.id, blobUrl: freshBlobUrl };
        }
      } catch {}
      // Also warm stream URLs (lightweight, no parallel multi-MB downloads) for the next 2 tracks
      if (!offlineMode) {
        for (const offset of [1, 2]) {
          const t = queue[(nextUpIndex + offset) % queue.length];
          if (t?.id && t.id !== currentTrack?.id && t.id !== nextTrack.id) {
            prefetchAudioStream(t, quality);
          }
        }
      }
    }, 1200);

    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [nextUpIndex, queue, currentTrack?.id, prefs.audioQuality, online, offlineMode]);

  const extendInfiniteQueue = useCallback(async (seedTrack, autoPlayAdded = false) => {
    if (!seedTrack?.id || !seedTrack?.title || !online || offlineMode) return;
    if (infiniteQueueSeedRef.current === seedTrack.id && !autoPlayAdded) return;
    infiniteQueueSeedRef.current = seedTrack.id;
    try {
      const tasteHits = await getTasteRadioTracks(seedTrack, {
        gl: stateRef.current.prefs.contentCountry,
        hl: stateRef.current.prefs.contentLang,
      });
      if (!tasteHits.length) return;
      const curQ = stateRef.current.queue || [];
      const existingIds = new Set(curQ.map((t) => t?.id).filter(Boolean));
      const fresh = tasteHits.filter((t) => t?.id && !existingIds.has(t.id)).slice(0, 25);
      if (!fresh.length) return;
      const startIdx = curQ.length;
      const updated = [...curQ, ...fresh];
      setQueue(updated);
      stateRef.current = { ...stateRef.current, queue: updated };
      if (autoPlayAdded && fresh[0]) {
        playTrack(fresh[0], null, startIdx);
      }
    } catch {}
  }, [online, offlineMode, playTrack]);

  // Automatically make any single/random song or end-of-queue infinite
  useEffect(() => {
    if (!currentTrack?.id || !online || offlineMode) return;
    if (repeatMode === 'one') return;
    const remaining = queue.length - 1 - queueIndex;
    if (queue.length <= 10 || remaining <= 6) {
      const seed = queue[queue.length - 1] || currentTrack;
      const t = setTimeout(() => {
        extendInfiniteQueue(seed, false);
      }, 600);
      return () => clearTimeout(t);
    }
  }, [currentTrack?.id, queue.length, queueIndex, repeatMode, online, offlineMode, extendInfiniteQueue]);

  const playNext = useCallback((opts = {}) => {
    const { queue: q, queueIndex: qi, isShuffle: sh, repeatMode: rm } = stateRef.current;
    if (!q.length) return;
    if (rm === 'one') {
      seekTo(0);
      if (engineRef.current === 'yt') ytPlayerRef.current?.playVideo?.();
      else audioRef.current?.play?.().catch(() => {});
      return;
    }
    let nextIdx = qi + 1;
    if (sh && q.length > 1) {
      if (qi >= 0 && qi < q.length) {
        shuffleHistoryRef.current = [...shuffleHistoryRef.current.slice(-99), qi];
      }
      if (shuffleForwardRef.current.length > 0) {
        const fwd = shuffleForwardRef.current.pop();
        nextIdx = (fwd >= 0 && fwd < q.length && fwd !== qi) ? fwd : pickNextShuffleIdx(q.length, qi, shuffleHistoryRef.current);
      } else if (nextShuffleIdx >= 0 && nextShuffleIdx < q.length && nextShuffleIdx !== qi) {
        nextIdx = nextShuffleIdx;
      } else {
        nextIdx = pickNextShuffleIdx(q.length, qi, shuffleHistoryRef.current);
      }
    }
    if (nextIdx >= q.length || nextIdx < 0) {
      if (rm === 'all') {
        nextIdx = 0;
      } else {
        const seed = q[qi] || stateRef.current.currentTrack;
        if (seed) extendInfiniteQueue(seed, true);
        return;
      }
    }
    playTrack(q[nextIdx], null, nextIdx, opts);
  }, [playTrack, seekTo, nextShuffleIdx, pickNextShuffleIdx, extendInfiniteQueue]);

  playNextRef.current = playNext;

  const playPrev = useCallback(() => {
    if (currentTime > 4) {
      seekTo(0);
      return;
    }
    const { queue: q, queueIndex: qi, isShuffle: sh } = stateRef.current;
    if (!q.length) return;
    if (sh && shuffleHistoryRef.current.length > 0) {
      const prevIdx = shuffleHistoryRef.current.pop();
      if (prevIdx >= 0 && prevIdx < q.length && prevIdx !== qi) {
        if (qi >= 0 && qi < q.length) {
          shuffleForwardRef.current.push(qi);
        }
        playTrack(q[prevIdx], null, prevIdx);
        return;
      }
    }
    const prevIdx = Math.max(0, qi - 1);
    if (sh && prevIdx !== qi && qi >= 0 && qi < q.length) {
      shuffleForwardRef.current.push(qi);
    }
    playTrack(q[prevIdx], null, prevIdx);
  }, [currentTime, playTrack, seekTo]);

  useEffect(() => {
    seekToRef.current = seekTo;
  }, [seekTo]);

  useEffect(() => {
    if (!('mediaSession' in navigator)) return;
    try {
      navigator.mediaSession.setActionHandler('play', () => {
        logAudioDiag('mediaSession:play');
        if (inlineVideoCtrlRef.current?.play) {
          inlineVideoCtrlRef.current.play();
          return;
        }
        if (engineRef.current === 'yt' && ytPlayerRef.current?.playVideo) {
          ytPlayerRef.current.playVideo();
          setIsPlaying(true);
          return;
        }
        const el = audioRef.current;
        if (!el) return;
        if (!el.getAttribute('src') && !el.currentSrc && stateRef.current.currentTrack?.id) {
          restoringSeekRef.current = pendingRestoreSeekRef.current;
          pendingRestoreSeekRef.current = 0;
          playTrack(stateRef.current.currentTrack, null, stateRef.current.queueIndex);
          return;
        }
        el.play().then(() => {
          wantPlayingRef.current = true;
          setIsPlaying(true);
          try { navigator.mediaSession.playbackState = 'playing'; } catch {}
        }).catch(() => {});
      });
      navigator.mediaSession.setActionHandler('pause', () => {
        logAudioDiag('mediaSession:pause');
        if (inlineVideoCtrlRef.current?.pause) {
          inlineVideoCtrlRef.current.pause();
          return;
        }
        if (engineRef.current === 'yt' && ytPlayerRef.current?.pauseVideo) {
          ytPlayerRef.current.pauseVideo();
          setIsPlaying(false);
          return;
        }
        if (audioRef.current) {
          wantPlayingRef.current = false;
          audioRef.current.pause();
          setIsPlaying(false);
          try { navigator.mediaSession.playbackState = 'paused'; } catch {}
        }
      });
      navigator.mediaSession.setActionHandler('nexttrack', () => { logAudioDiag('mediaSession:nexttrack'); playNextRef.current(); });
      navigator.mediaSession.setActionHandler('previoustrack', () => { logAudioDiag('mediaSession:previoustrack'); playPrevRef.current(); });
      navigator.mediaSession.setActionHandler('seekto', (d) => {
        logAudioDiag('mediaSession:seekto', { seekTime: d?.seekTime });
        if (typeof d?.seekTime === 'number') seekToRef.current(d.seekTime);
      });
      navigator.mediaSession.setActionHandler('seekbackward', (d) => {
        logAudioDiag('mediaSession:seekbackward', { seekOffset: d?.seekOffset });
        const cur = audioRef.current?.currentTime ?? stateRef.current.currentTime ?? 0;
        seekToRef.current(Math.max(0, cur - (d?.seekOffset || 10)));
      });
      navigator.mediaSession.setActionHandler('seekforward', (d) => {
        logAudioDiag('mediaSession:seekforward', { seekOffset: d?.seekOffset });
        const cur = audioRef.current?.currentTime ?? stateRef.current.currentTime ?? 0;
        const dur = audioRef.current?.duration || stateRef.current.duration || cur + 10;
        seekToRef.current(Math.min(dur, cur + (d?.seekOffset || 10)));
      });
    } catch {}
  }, [playTrack, logAudioDiag]);

  useEffect(() => {
    if ('mediaSession' in navigator) {
      try {
        navigator.mediaSession.playbackState = isPlaying ? 'playing' : 'paused';
        if (duration > 0 && typeof navigator.mediaSession.setPositionState === 'function') {
          navigator.mediaSession.setPositionState({
            duration: Number(duration) || 0,
            playbackRate: stateRef.current.prefs.speed || 1,
            position: Math.min(Number(duration) || 0, Math.max(0, Number(audioRef.current?.currentTime || 0))),
          });
        }
      } catch {}
    }
  }, [isPlaying, duration, currentTrack?.id]);

  useEffect(() => {
    const onVis = () => {
      logAudioDiag('visibilitychange', { hidden: document.hidden });
      if (document.hidden) {
        bgResumeGuardRef.current = false;
        // Ask notification/storage permission quietly once during active playback if not yet decided
        if (stateRef.current.isPlaying && !bgPermAskedRef.current && 'Notification' in window && Notification.permission === 'default') {
          bgPermAskedRef.current = true;
          Notification.requestPermission().catch(() => {});
        }
        // Do NOT pause HTML5 <audio> when hidden; only hand off if YouTube IFrame was active
        if (engineRef.current === 'yt' && stateRef.current.isPlaying && stateRef.current.currentTrack?.id && audioRef.current) {
          const track = stateRef.current.currentTrack;
          const pos = Number(ytPlayerRef.current?.getCurrentTime?.() || stateRef.current.currentTime || 0);
          try { ytPlayerRef.current?.pauseVideo?.(); } catch {}
          engineRef.current = 'audio';
          restoringSeekRef.current = pos;
          const el = audioRef.current;
          el.src = `/api/audio?id=${encodeURIComponent(track.id)}&title=${encodeURIComponent(track.title || '')}&artist=${encodeURIComponent(track.artist || '')}&quality=low&proxy=1`;
          el.playbackRate = stateRef.current.prefs.speed || 1;
          el.play().then(() => {
            if (pos > 1) try { el.currentTime = pos; } catch {}
            setIsPlaying(true);
            try { if ('mediaSession' in navigator) navigator.mediaSession.playbackState = 'playing'; } catch {}
          }).catch(() => {});
        }
      } else if (engineRef.current === 'audio' && audioRef.current) {
        bgResumeGuardRef.current = false;
        setCurrentTime(audioRef.current.currentTime || 0);
        if (Number.isFinite(audioRef.current.duration)) setDuration(audioRef.current.duration);
      }
    };
    document.addEventListener('visibilitychange', onVis);
    return () => document.removeEventListener('visibilitychange', onVis);
  }, [logAudioDiag]);

  const toggleLike = useCallback((track = currentTrack) => {
    if (!track?.id) return;
    setLiked((prev) => {
      const exists = prev.some((x) => x.id === track.id);
      const next = exists ? prev.filter((x) => x.id !== track.id) : [normalizeTrack(track), ...prev];
      saveJson(STORAGE_KEYS.liked, next);
      toast(exists ? 'Removed from Liked' : 'Added to Liked Songs');
      return next;
    });
  }, [currentTrack, toast]);

  const openCreatePlaylist = useCallback((initialTracks = []) => {
    setCreatePlaylistModal({ open: true, initialTracks: Array.isArray(initialTracks) ? initialTracks : [] });
  }, []);

  const closeCreatePlaylist = useCallback(() => {
    setCreatePlaylistModal({ open: false, initialTracks: [] });
  }, []);

  const createPlaylistWithSync = useCallback(async ({
    name,
    description = '',
    privacy = 'private',
    syncToAccount = true,
    tracks = [],
  }) => {
    const cleanName = String(name || '').trim() || 'OpenTune Mix';
    const normTracks = (Array.isArray(tracks) ? tracks : []).map(normalizeTrack).filter(Boolean);
    let playlistId = `pl_${Date.now()}`;
    let syncedToYt = false;
    let ytSyncErr = '';

    if (syncToAccount && googleToken) {
      try {
        const res = await fetch(
          `https://www.googleapis.com/youtube/v3/playlists?part=snippet,status&access_token=${encodeURIComponent(googleToken)}`,
          {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              snippet: { title: cleanName, description: description || '' },
              status: { privacyStatus: privacy || 'private' },
            }),
          }
        );
        const data = await res.json().catch(() => ({}));
        if (!res.ok || !data?.id) {
          ytSyncErr = data?.error?.message || `HTTP ${res.status}`;
        } else {
          playlistId = `yt_${data.id}`;
          syncedToYt = true;
          for (const tr of normTracks) {
            if (!tr?.id || String(tr.id).startsWith('itunes_')) continue;
            await fetch(
              `https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&access_token=${encodeURIComponent(googleToken)}`,
              {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                  snippet: {
                    playlistId: data.id,
                    resourceId: { kind: 'youtube#video', videoId: tr.id },
                  },
                }),
              }
            ).catch(() => {});
          }
        }
      } catch (e) {
        ytSyncErr = e.message;
      }
    }

    const pl = { id: playlistId, name: cleanName, tracks: normTracks };
    setPlaylists((prev) => {
      const next = [pl, ...prev];
      saveJson(STORAGE_KEYS.playlists, next);
      return next;
    });
    if (syncedToYt) {
      toast(`Created "${cleanName}" & synced to YouTube`);
    } else if (ytSyncErr) {
      toast(`Saved "${cleanName}" locally (YouTube sync: ${ytSyncErr})`);
    } else {
      toast(`Saved "${cleanName}" (${normTracks.length} songs)`);
    }
    return pl;
  }, [googleToken, toast]);

  const savePlaylist = useCallback((name, tracks = []) => {
    const cleanName = name?.trim() || 'OpenTune Mix';
    const pl = { id: `pl_${Date.now()}`, name: cleanName, tracks: tracks.map(normalizeTrack).filter(Boolean) };
    setPlaylists((prev) => {
      const next = [pl, ...prev];
      saveJson(STORAGE_KEYS.playlists, next);
      return next;
    });
    toast(`Saved "${cleanName}" (${pl.tracks.length} songs)`);
    return pl;
  }, [toast]);

  const addTrackToPlaylist = useCallback(async (playlistId, track = currentTrack) => {
    if (!track?.id) return;
    const norm = normalizeTrack(track);
    setPlaylists((prev) => {
      const next = prev.map((p) => {
        if (p.id !== playlistId) return p;
        if (p.tracks.some((t) => t.id === norm.id)) return p;
        return { ...p, tracks: [...p.tracks, norm] };
      });
      saveJson(STORAGE_KEYS.playlists, next);
      return next;
    });
    if (String(playlistId).startsWith('yt_') && googleToken && !String(norm.id).startsWith('itunes_')) {
      const ytId = String(playlistId).slice(3);
      try {
        const res = await fetch(
          `https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&access_token=${encodeURIComponent(googleToken)}`,
          {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              snippet: {
                playlistId: ytId,
                resourceId: { kind: 'youtube#video', videoId: norm.id },
              },
            }),
          }
        );
        if (res.ok) {
          toast(`Added "${track.title}" & synced to YouTube`);
          return;
        }
      } catch {}
    }
    toast(`Added "${track.title}" to playlist`);
  }, [currentTrack, googleToken, toast]);

  const deletePlaylist = useCallback((idx) => {
    setPlaylists((prev) => {
      const next = prev.filter((_, i) => i !== idx);
      saveJson(STORAGE_KEYS.playlists, next);
      return next;
    });
    toast('Playlist deleted');
  }, [toast]);

  const openTrackMenu = useCallback((track, x = 0, y = 0) => {
    if (!track?.id) return;
    setTrackMenu({ track: normalizeTrack(track), x, y });
  }, []);

  const closeTrackMenu = useCallback(() => setTrackMenu(null), []);

  const playNextInQueue = useCallback((track) => {
    if (!track?.id) return;
    const norm = normalizeTrack(track);
    setQueue((prev) => {
      if (!prev.length) {
        setTimeout(() => playTrack(norm, [norm], 0), 0);
        return [norm];
      }
      const next = [...prev];
      const idx = Math.max(0, queueIndex + 1);
      next.splice(idx, 0, norm);
      return next;
    });
    toast(`Playing "${norm.title}" next`);
  }, [playTrack, queueIndex, toast]);

  const addToQueue = useCallback((track) => {
    if (!track?.id) return;
    const norm = normalizeTrack(track);
    setQueue((prev) => {
      if (!prev.length) {
        setTimeout(() => playTrack(norm, [norm], 0), 0);
        return [norm];
      }
      return [...prev, norm];
    });
    toast(`Added "${norm.title}" to queue`);
  }, [playTrack, toast]);

  const clearHistory = useCallback(() => {
    setRecent([]);
    saveJson(STORAGE_KEYS.recent, []);
    toast('History cleared');
  }, [toast]);

  const clearQueue = useCallback(() => {
    shuffleHistoryRef.current = [];
    shuffleForwardRef.current = [];
    setQueue(currentTrack ? [currentTrack] : []);
    setQueueIndex(currentTrack ? 0 : -1);
    toast('Queue cleared');
  }, [currentTrack, toast]);

  const moveQueueItem = useCallback((fromIdx, toIdx) => {
    setQueue((prev) => {
      if (fromIdx < 0 || toIdx < 0 || fromIdx >= prev.length || toIdx >= prev.length || fromIdx === toIdx) return prev;
      const next = [...prev];
      const [moved] = next.splice(fromIdx, 1);
      next.splice(toIdx, 0, moved);
      setQueueIndex((cur) => {
        if (cur === fromIdx) return toIdx;
        if (fromIdx < cur && toIdx >= cur) return cur - 1;
        if (fromIdx > cur && toIdx <= cur) return cur + 1;
        return cur;
      });
      return next;
    });
  }, []);

  const removeFromQueue = useCallback((idx) => {
    setQueue((prev) => {
      if (idx < 0 || idx >= prev.length) return prev;
      const next = prev.filter((_, i) => i !== idx);
      setQueueIndex((cur) => {
        if (next.length === 0) return -1;
        if (idx < cur) return cur - 1;
        if (idx === cur) return Math.min(cur, next.length - 1);
        return cur;
      });
      return next;
    });
    toast('Removed from queue');
  }, [toast]);

  const cycleRepeat = useCallback(() => {
    setRepeatMode((prev) => {
      const next = prev === 'none' ? 'all' : prev === 'all' ? 'one' : 'none';
      toast(`Repeat: ${next}`);
      return next;
    });
  }, [toast]);

  const openVideo = useCallback((id) => {
    pauseAll();
    setCurrentVideoId(id);
    setPlayerOpen(false);
    setActiveView('video');
  }, [pauseAll, setActiveView]);

  const openArtist = useCallback((name, browseId = '') => {
    if (!name && !browseId) return;
    setActiveArtist({ name: String(name || '').trim(), browseId: String(browseId || '').trim() });
    setPlayerOpen(false);
    setActiveView('artist');
  }, [setActiveView]);

  const openBrowseItem = useCallback((item) => {
    if (!item) return;
    setActiveBrowse(item);
    setPlayerOpen(false);
    setActiveView('browse');
  }, [setActiveView]);

  const saveAccount = useCallback((name, cookie, extra = {}) => {
    setAccountName(name);
    localStorage.setItem(STORAGE_KEYS.accountName, name);
    if (extra.email !== undefined) {
      setAccountEmail(extra.email);
      localStorage.setItem('opentune_web_account_email', extra.email);
    }
    if (extra.handle !== undefined) {
      setAccountHandle(extra.handle);
      localStorage.setItem('opentune_web_account_handle', extra.handle);
    }
    if (extra.avatar !== undefined) {
      setAccountAvatar(extra.avatar);
      localStorage.setItem('opentune_web_account_avatar', extra.avatar);
    }
    if (cookie) {
      setYtCookie(cookie);
      localStorage.setItem(STORAGE_KEYS.ytCookie, cookie);
    }
    toast('Signed in!');
  }, [toast]);

  const loginWithHandle = useCallback(async (handle) => {
    const clean = String(handle || '').trim();
    if (!clean) return { ok: false };
    toast('Signing in...');
    try {
      const res = await fetch('/api/account', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ handle: clean }),
      });
      const text = await res.text();
      const data = text ? JSON.parse(text) : {};
      if (!data?.ok) {
        toast(data?.error || 'Could not find channel');
        return { ok: false };
      }
      saveAccount(data.name || clean, '', {
        email: '',
        handle: data.handle || clean,
        avatar: data.avatar || '',
      });
      return { ok: true, data };
    } catch (e) {
      toast(`Sign in failed: ${e.message}`);
      return { ok: false };
    }
  }, [saveAccount, toast]);

  const loginWithCookie = useCallback(async (rawCookie) => {
    const raw = String(rawCookie || '').trim();
    if (!raw) return { ok: false, error: 'Paste your YouTube Music cookie first' };
    toast('Verifying YouTube Music account...');
    try {
      const res = await fetch('/api/account', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ cookie: raw }),
      });
      const text = await res.text();
      const data = text ? JSON.parse(text) : {};
      if (!data?.ok) {
        toast(data?.error || 'Could not verify cookie');
        return { ok: false, error: data?.error || 'Verification failed' };
      }
      saveAccount(data.name || data.handle || 'YouTube Music User', data.cookie || raw, {
        email: data.email || '',
        handle: data.handle || '',
        avatar: data.avatar || '',
      });
      return { ok: true, data };
    } catch (e) {
      toast(`Login failed: ${e.message}`);
      return { ok: false, error: e.message };
    }
  }, [saveAccount, toast]);

  const signOut = useCallback(() => {
    setAccountName('');
    setAccountEmail('');
    setAccountHandle('');
    setAccountAvatar('');
    setYtCookie('');
    setGoogleToken('');
    setSpotifyToken('');
    localStorage.removeItem(STORAGE_KEYS.accountName);
    localStorage.removeItem('opentune_web_account_email');
    localStorage.removeItem('opentune_web_account_handle');
    localStorage.removeItem('opentune_web_account_avatar');
    localStorage.removeItem(STORAGE_KEYS.ytCookie);
    localStorage.removeItem('opentune_web_google_token');
    localStorage.removeItem('opentune_web_spotify_token');
    toast('Signed out');
  }, [toast]);

  const importSpotify = useCallback(async (rawUrl) => {
    const raw = String(rawUrl || '').trim();
    if (!raw) return toast('Paste a Spotify playlist URL first');
    toast('Importing playlist via OpenTune AI...');
    try {
      const reply = await callAi(stateRef.current.aiConfig, [
        { role: 'system', content: 'Return JSON only: {"title":"Playlist Name","tracks":[{"title":"Song","artist":"Artist"}]}' },
        { role: 'user', content: `Suggest 10 matching real songs for this Spotify playlist link/name: ${raw}` },
      ], 0.7);
      const parsed = extractJson(reply);
      if (!parsed?.tracks?.length) throw new Error('Could not parse playlist');
      const resolved = [];
      for (const t of parsed.tracks.slice(0, 10)) {
        const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (h[0]) resolved.push(h[0]);
      }
      if (resolved.length) {
        savePlaylist(parsed.title || 'Spotify Import', resolved);
        setSettingsOpen(false);
        setActiveView('library');
      } else toast('Could not match songs');
    } catch (e) {
      toast(`Import failed: ${e.message}`);
    }
  }, [savePlaylist, toast]);

  const syncYtPlaylists = useCallback(async (cookieOverride = '') => {
    const cookie = cookieOverride || ytCookie || '';
    toast('Syncing YouTube Music playlists...');
    try {
      const res = await fetch('/api/playlists', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ cookie }),
      });
      const data = await res.json();
      if (!data?.ok || !Array.isArray(data.playlists) || !data.playlists.length) {
        return toast(cookie ? 'No playlists returned — check cookie' : 'Paste your YT Music cookie first');
      }
      let added = 0;
      const toAdd = [];
      for (const pl of data.playlists.slice(0, 8)) {
        const plRes = await fetch('/api/playlists', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ playlistId: pl.id, cookie }),
        });
        const plData = await plRes.json();
        if (plData?.ok && plData.tracks?.length && !playlists.some((p) => p.id === pl.id)) {
          toAdd.push({ id: pl.id, name: plData.title || pl.title, tracks: plData.tracks.map(normalizeTrack) });
          added++;
        }
      }
      if (toAdd.length) {
        setPlaylists((prev) => {
          const next = [...prev, ...toAdd];
          saveJson(STORAGE_KEYS.playlists, next);
          return next;
        });
      }
      toast(added ? `Synced ${added} playlists` : 'Already up to date');
    } catch (e) {
      toast(`Sync failed: ${e.message}`);
    }
  }, [playlists, toast, ytCookie]);

  const importYtPlaylist = useCallback(async (rawUrl) => {
    const raw = String(rawUrl || '').trim();
    const m = raw.match(/[?&]list=([^&]+)/);
    const plId = m ? m[1] : raw;
    if (!plId) return toast('Paste a YouTube Music playlist URL first');
    toast('Importing YT Music playlist...');
    try {
      const res = await fetch('/api/playlists', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ playlistId: plId, cookie: ytCookie }),
      });
      const data = await res.json();
      if (!data?.ok || !data.tracks?.length) return toast('Could not load playlist tracks');
      savePlaylist(data.title || 'YT Music Playlist', data.tracks);
      setSettingsOpen(false);
      setActiveView('library');
    } catch (e) {
      toast(`Import failed: ${e.message}`);
    }
  }, [savePlaylist, toast, ytCookie]);

  const syncGoogleLibrary = useCallback(async (tokenOverride = '') => {
    const token = tokenOverride || googleToken;
    if (!token) {
      setSyncError('Google session token missing or expired. Click Reconnect Google to sync playlists.');
      return;
    }
    setSyncing(true);
    setSyncError('');
    toast('Syncing your YouTube playlists & liked songs...');
    try {
      // Fetch all user playlists with pagination
      const rawPlaylists = [];
      let plPageToken = '';
      do {
        const pageUrl = `https://www.googleapis.com/youtube/v3/playlists?part=snippet,contentDetails&mine=true&maxResults=50${plPageToken ? `&pageToken=${encodeURIComponent(plPageToken)}` : ''}&access_token=${encodeURIComponent(token)}`;
        const pRes = await fetch(pageUrl);
        const pd = await pRes.json().catch(() => ({}));
        if (!pRes.ok) {
          const msg = pd?.error?.message || `YouTube sync HTTP ${pRes.status}`;
          const reason = pd?.error?.errors?.[0]?.reason || '';
          if (pRes.status === 401) {
            setGoogleToken('');
            localStorage.removeItem('opentune_web_google_token');
            const err = 'Google sign-in expired. Click Reconnect Google to sync playlists.';
            setSyncError(err);
            toast(err);
            return;
          }
          if (reason === 'accessNotConfigured' || /has not been used in project|is disabled/i.test(msg)) {
            const err = 'YouTube Data API v3 is not enabled in your Google Cloud project (opentune). Enable it, then click Sync.';
            setSyncError(err);
            toast(err);
            return;
          }
          if (reason === 'insufficientPermissions' || reason === 'forbidden' || pRes.status === 403) {
            const err = `YouTube permission missing (${msg}). Reconnect Google and allow "View your YouTube account".`;
            setSyncError(err);
            toast(err);
            return;
          }
          setSyncError(msg);
          toast(msg);
          return;
        }
        if (Array.isArray(pd.items)) rawPlaylists.push(...pd.items);
        plPageToken = pd.nextPageToken || '';
      } while (plPageToken && rawPlaylists.length < 100);

      const fetchedPlaylists = [];
      for (const pl of rawPlaylists) {
        try {
          const tracks = [];
          let itemPageToken = '';
          do {
            const iUrl = `https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&maxResults=50${itemPageToken ? `&pageToken=${encodeURIComponent(itemPageToken)}` : ''}&playlistId=${encodeURIComponent(pl.id)}&access_token=${encodeURIComponent(token)}`;
            const iRes = await fetch(iUrl);
            if (!iRes.ok) break;
            const idata = await iRes.json();
            for (const item of (idata.items || [])) {
              const sn = item.snippet;
              const vid = sn?.resourceId?.videoId;
              if (!vid || sn?.title === 'Deleted video' || sn?.title === 'Private video') continue;
              const thumbs = sn?.thumbnails || {};
              const thumb = thumbs.maxres?.url || thumbs.high?.url || thumbs.medium?.url || `https://i.ytimg.com/vi/${vid}/hqdefault.jpg`;
              const fb = thumbs.high?.url || thumbs.medium?.url || `https://i.ytimg.com/vi/${vid}/hqdefault.jpg`;
              tracks.push(normalizeTrack({
                id: vid,
                title: sn.title || 'Unknown',
                artist: (sn.videoOwnerChannelTitle || '').replace(/\s*-\s*Topic$/i, ''),
                thumbnail: thumb,
                rawThumbnail: fb,
              }));
            }
            itemPageToken = idata.nextPageToken || '';
          } while (itemPageToken && tracks.length < 500);

          fetchedPlaylists.push({
            id: `yt_${pl.id}`,
            name: pl.snippet?.title || 'YouTube Playlist',
            tracks,
          });
        } catch {}
      }

      if (fetchedPlaylists.length) {
        setPlaylists((prev) => {
          const map = new Map(prev.map((p) => [p.id, p]));
          fetchedPlaylists.forEach((fp) => map.set(fp.id, fp));
          const next = Array.from(map.values());
          saveJson(STORAGE_KEYS.playlists, next);
          return next;
        });
      }

      // Also sync Liked Videos/Music with pagination
      let likedAdded = 0;
      try {
        const likedTracks = [];
        let likePageToken = '';
        do {
          const lRes = await fetch(
            `https://www.googleapis.com/youtube/v3/videos?part=snippet&myRating=like&maxResults=50${likePageToken ? `&pageToken=${encodeURIComponent(likePageToken)}` : ''}&access_token=${encodeURIComponent(token)}`
          );
          if (!lRes.ok) break;
          const ld = await lRes.json();
          for (const v of (ld.items || [])) {
            const sn = v.snippet;
            const thumbs = sn?.thumbnails || {};
            const thumb = thumbs.maxres?.url || thumbs.high?.url || thumbs.medium?.url || `https://i.ytimg.com/vi/${v.id}/hqdefault.jpg`;
            const fb = thumbs.high?.url || thumbs.medium?.url || `https://i.ytimg.com/vi/${v.id}/hqdefault.jpg`;
            likedTracks.push(normalizeTrack({
              id: v.id,
              title: sn?.title || 'Unknown',
              artist: (sn?.channelTitle || '').replace(/\s*-\s*Topic$/i, ''),
              thumbnail: thumb,
              rawThumbnail: fb,
            }));
          }
          likePageToken = ld.nextPageToken || '';
        } while (likePageToken && likedTracks.length < 250);

        if (likedTracks.length) {
          likedAdded = likedTracks.length;
          setLiked((prev) => {
            const merged = [...likedTracks, ...prev.filter((p) => !likedTracks.some((lt) => lt.id === p.id))];
            saveJson(STORAGE_KEYS.liked, merged);
            return merged;
          });
        }
      } catch {}

      toast(`Synced ${fetchedPlaylists.length} playlists${likedAdded ? ` & ${likedAdded} liked` : ''}!`);
    } catch (e) {
      setSyncError(e.message || 'Sync failed');
      toast(`Sync failed: ${e.message}`);
    } finally {
      setSyncing(false);
    }
  }, [googleToken, toast]);

  const loginWithGoogleToken = useCallback(async (accessToken) => {
    if (!accessToken) return { ok: false };
    toast('Signing in with Google...');
    setGoogleToken(accessToken);
    localStorage.setItem('opentune_web_google_token', accessToken);
    try {
      let data = null;
      try {
        const uRes = await fetch(
          `https://www.googleapis.com/oauth2/v3/userinfo?access_token=${encodeURIComponent(accessToken)}`
        );
        if (uRes.ok) {
          const u = await uRes.json();
          data = {
            ok: true,
            name: u.name || u.given_name || 'Google User',
            email: u.email || '',
            handle: u.email ? `@${u.email.split('@')[0]}` : '',
            avatar: u.picture || '',
          };
        }
      } catch {}

      if (!data) {
        try {
          const tRes = await fetch(
            `https://oauth2.googleapis.com/tokeninfo?access_token=${encodeURIComponent(accessToken)}`
          );
          if (tRes.ok) {
            const ti = await tRes.json();
            if (ti?.email || ti?.sub) {
              data = {
                ok: true,
                name: ti.email ? ti.email.split('@')[0] : 'Google User',
                email: ti.email || '',
                handle: ti.email ? `@${ti.email.split('@')[0]}` : '',
                avatar: '',
              };
            }
          }
        } catch {}
      }

      if (!data) {
        data = { ok: true, name: 'Google User', email: '', handle: '', avatar: '' };
      }

      saveAccount(data.name || 'Google User', '', {
        email: data.email || '',
        handle: data.handle || '',
        avatar: data.avatar || '',
      });
      syncGoogleLibrary(accessToken);
      return { ok: true, data };
    } catch (e) {
      toast(`Google sign in failed: ${e.message}`);
      return { ok: false };
    }
  }, [saveAccount, syncGoogleLibrary, toast]);

  const syncSpotifyLibrary = useCallback(async (tokenOverride = '') => {
    const token = tokenOverride || spotifyToken || localStorage.getItem('opentune_web_spotify_token') || '';
    if (!token) return;
    setSyncing(true);
    setSyncError('');
    toast('Syncing your Spotify playlists & liked songs...');
    try {
      const rawPls = [];
      let plUrl = 'https://api.spotify.com/v1/me/playlists?limit=50';
      while (plUrl && rawPls.length < 100) {
        const pRes = await fetch(plUrl, {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (!pRes.ok) {
          const errJson = await pRes.json().catch(() => ({}));
          if (pRes.status === 403) {
            throw new Error('Spotify Dev Mode 403: Add your Spotify email in Spotify Dashboard → Settings → User Management, or use sp_dc cookie in Sign In → Spotify.');
          }
          throw new Error(errJson?.error?.message || `Spotify sync HTTP ${pRes.status}`);
        }
        const pd = await pRes.json();
        if (Array.isArray(pd.items)) rawPls.push(...pd.items);
        plUrl = pd.next || '';
      }

      const fetchedPlaylists = [];
      for (const pl of rawPls.slice(0, 30)) {
        let tracks = [];
        try {
          let tRes = await fetch(`https://api.spotify.com/v1/playlists/${encodeURIComponent(pl.id)}/tracks?limit=50`, {
            headers: { Authorization: `Bearer ${token}` },
          });
          if (!tRes.ok && (tRes.status === 403 || tRes.status === 404 || tRes.status === 400)) {
            tRes = await fetch(`https://api.spotify.com/v1/playlists/${encodeURIComponent(pl.id)}/items?limit=50`, {
              headers: { Authorization: `Bearer ${token}` },
            });
          }
          if (tRes.ok) {
            const td = await tRes.json();
            tracks = (td.items || [])
              .map((it) => it?.track || it?.item || it)
              .filter((tr) => tr?.name)
              .map((tr) => normalizeTrack({
                id: `itunes_sp_${tr.id || `${pl.id}_${tr.name}`}`,
                title: tr.name,
                artist: (tr.artists || []).map((a) => a.name).join(', '),
                album: tr.album?.name || '',
                duration: Math.round((tr.duration_ms || 0) / 1000),
                thumbnail: tr.album?.images?.[0]?.url || pl.images?.[0]?.url || '/icon.png',
                rawThumbnail: tr.album?.images?.[0]?.url || pl.images?.[0]?.url || '/icon.png',
              }));
          } else {
            // Fallback to Spotify embed page for editorial/restricted playlists
            const emRes = await fetch('/api/account', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ spotifyPlaylistId: pl.id }),
            });
            const emData = emRes.ok ? await emRes.json() : null;
            if (emData?.ok && Array.isArray(emData.tracks)) {
              tracks = emData.tracks.map(normalizeTrack);
            }
          }
        } catch {}

        fetchedPlaylists.push({
          id: `sp_${pl.id}`,
          name: pl.name || 'Spotify Playlist',
          tracks,
        });
      }

      if (fetchedPlaylists.length) {
        setPlaylists((prev) => {
          const map = new Map(prev.map((p) => [p.id, p]));
          fetchedPlaylists.forEach((fp) => map.set(fp.id, fp));
          const next = Array.from(map.values());
          saveJson(STORAGE_KEYS.playlists, next);
          return next;
        });
      }

      let likedAdded = 0;
      try {
        const lRes = await fetch('https://api.spotify.com/v1/me/tracks?limit=50', {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (lRes.ok) {
          const ld = await lRes.json();
          const likedTracks = (ld.items || [])
            .map((it) => it?.track || it?.item)
            .filter((tr) => tr?.id && tr?.name)
            .map((tr) => normalizeTrack({
              id: `itunes_sp_${tr.id}`,
              title: tr.name,
              artist: (tr.artists || []).map((a) => a.name).join(', '),
              album: tr.album?.name || '',
              duration: Math.round((tr.duration_ms || 0) / 1000),
              thumbnail: tr.album?.images?.[0]?.url || '/icon.png',
              rawThumbnail: tr.album?.images?.[0]?.url || '/icon.png',
            }));
          if (likedTracks.length) {
            setLiked((prev) => {
              const seen = new Set(prev.map((x) => x.id));
              const extra = likedTracks.filter((x) => !seen.has(x.id));
              likedAdded = extra.length;
              const next = [...extra, ...prev];
              saveJson(STORAGE_KEYS.liked, next);
              return next;
            });
          }
        }
      } catch {}

      toast(`Synced ${fetchedPlaylists.length} Spotify playlists${likedAdded ? ` & ${likedAdded} liked songs` : ''}!`);
    } catch (e) {
      setSyncError(e.message);
      toast(`Spotify sync failed: ${e.message}`);
    } finally {
      setSyncing(false);
    }
  }, [spotifyToken, toast]);

  const loginWithSpotifyToken = useCallback(async (accessToken) => {
    const token = String(accessToken || '').trim();
    if (!token) return { ok: false };
    try {
      setSpotifyToken(token);
      localStorage.setItem('opentune_web_spotify_token', token);
      let d = null;
      let meErr = '';
      try {
        const meRes = await fetch('https://api.spotify.com/v1/me', {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (meRes.ok) {
          const me = await meRes.json();
          d = {
            ok: true,
            name: me.display_name || me.id || 'Spotify User',
            email: me.email || '',
            handle: me.id ? `@${me.id}` : '',
            avatar: me.images?.[0]?.url || '',
          };
        } else {
          const txt = await meRes.text().catch(() => '');
          meErr = `Spotify ${meRes.status}${txt ? `: ${txt.slice(0, 120)}` : ''}`;
        }
      } catch {}
      if (!d) {
        const r = await fetch('/api/account', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ spotifyToken: token }),
        });
        d = r.ok ? await r.json() : null;
      }
      if (!d?.ok) {
        const errText = d?.error || meErr || 'Spotify access blocked — check Developer Dashboard User Management or use sp_dc cookie';
        setSyncError(errText);
        toast(errText);
        d = { ok: true, name: 'Spotify User', email: '', handle: '@spotify', avatar: '' };
      }
      saveAccount(d.name || 'Spotify User', '', {
        email: d.email || '',
        handle: d.handle || '@spotify',
        avatar: d.avatar || '',
      });
      await syncSpotifyLibrary(token);
      return { ok: true, data: d };
    } catch (e) {
      toast(`Spotify sign in failed: ${e.message}`);
      return { ok: false, error: e.message };
    }
  }, [saveAccount, syncSpotifyLibrary, toast]);

  const loginWithSpotifyCookie = useCallback(async (rawCookie) => {
    const clean = String(rawCookie || '').trim();
    if (!clean) return { ok: false, error: 'Paste your Spotify sp_dc cookie first' };
    try {
      const r = await fetch('/api/account', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ spotifyCookie: clean }),
      });
      const d = r.ok ? await r.json() : null;
      if (!d?.ok || !d?.spotifyToken) {
        const err = d?.error || 'Spotify sign in failed';
        toast(err);
        return { ok: false, error: err };
      }
      setSpotifyToken(d.spotifyToken);
      localStorage.setItem('opentune_web_spotify_token', d.spotifyToken);
      saveAccount(d.name || 'Spotify User', '', {
        email: d.email || '',
        handle: d.handle || '',
        avatar: d.avatar || '',
      });
      syncSpotifyLibrary(d.spotifyToken);
      return { ok: true, data: d };
    } catch (e) {
      toast(`Spotify sign in failed: ${e.message}`);
      return { ok: false, error: e.message };
    }
  }, [saveAccount, syncSpotifyLibrary, toast]);

  const spotifyPkceCodeRef = useRef('');
  useEffect(() => {
    const sp = new URLSearchParams(window.location.search || '');
    const code = sp.get('code');
    const state = sp.get('state');
    if (!code || state !== 'spotify_pkce') return;
    if (spotifyPkceCodeRef.current === code) return;
    spotifyPkceCodeRef.current = code;
    const verifier = sessionStorage.getItem('opentune_sp_verifier') || localStorage.getItem('opentune_sp_verifier') || '';
    const cid = '4f128d3c495f4e508fc6c5c74f14cfea';
    window.history.replaceState(null, '', window.location.pathname);
    if (!verifier) {
      toast('Spotify login session expired — please try Continue with Spotify again');
      return;
    }
    (async () => {
      try {
        const res = await fetch('https://accounts.spotify.com/api/token', {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: new URLSearchParams({
            client_id: cid,
            grant_type: 'authorization_code',
            code,
            redirect_uri: `${window.location.origin}/`,
            code_verifier: verifier,
          }),
        });
        const data = await res.json();
        if (data?.access_token) {
          await loginWithSpotifyToken(data.access_token);
        } else {
          toast(data?.error_description || data?.error || 'Spotify login failed');
        }
      } catch (e) {
        toast(`Spotify login error: ${e.message}`);
      } finally {
        sessionStorage.removeItem('opentune_sp_verifier');
        localStorage.removeItem('opentune_sp_verifier');
      }
    })();
  }, [loginWithSpotifyToken, toast]);

  useEffect(() => {
    const hash = window.location.hash || '';
    if (!hash.includes('access_token=')) return;
    const params = new URLSearchParams(hash.replace(/^#/, ''));
    const token = params.get('access_token');
    if (token) {
      window.history.replaceState(null, '', window.location.pathname + window.location.search);
      loginWithGoogleToken(token);
    }
  }, [loginWithGoogleToken]);

  const restoreBackup = useCallback((parsed) => {
    if (Array.isArray(parsed.liked)) { setLiked(parsed.liked); saveJson(STORAGE_KEYS.liked, parsed.liked); }
    if (Array.isArray(parsed.playlists)) { setPlaylists(parsed.playlists); saveJson(STORAGE_KEYS.playlists, parsed.playlists); }
    if (Array.isArray(parsed.recent)) { setRecent(parsed.recent); saveJson(STORAGE_KEYS.recent, parsed.recent); }
    if (parsed.prefs && typeof parsed.prefs === 'object') {
      setPrefs((prev) => ({ ...prev, ...parsed.prefs }));
    }
    toast('Backup restored');
  }, [toast]);

  const [installedSpeechPacks, setInstalledSpeechPacks] = useState(() => loadJson('opentune_web_speech_packs', []));
  const [speechDownload, setSpeechDownload] = useState({ packId: '', progress: 0, status: '' });
  const [miniModelInstalled, setMiniModelInstalled] = useState(() => localStorage.getItem('opentune_web_mini_model_v2') === '1');
  const [miniModelProgress, setMiniModelProgress] = useState(0);
  const [wakeWordActive, setWakeWordActive] = useState(false);
  const wakeRecRef = useRef(null);
  const savedDuckVolRef = useRef(null);
  const duckTimerRef = useRef(null);

  const downloadMiniModel = useCallback(async () => {
    setMiniModelProgress(20);
    try {
      const r = await fetch('/models/opentune-mini-v2.json');
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      if (typeof caches !== 'undefined') {
        const cache = await caches.open('opentune-mini-model-v2');
        await cache.put('/models/opentune-mini-model-v2.json', r);
      }
      localStorage.setItem('opentune_web_mini_model_v2', '1');
      setMiniModelInstalled(true);
      setMiniModelProgress(100);
      toast('OpenTune Mini instant model ready!');
      setTimeout(() => setMiniModelProgress(0), 600);
    } catch (e) {
      setMiniModelProgress(0);
      toast(`Model download failed: ${e.message}`);
    }
  }, [toast]);

  const deleteMiniModel = useCallback(async () => {
    localStorage.removeItem('opentune_web_mini_model_v2');
    try {
      if (typeof caches !== 'undefined') await caches.delete('opentune-mini-model-v2');
    } catch {}
    setMiniModelInstalled(false);
    toast('OpenTune Mini model removed');
  }, [toast]);

  const downloadSpeechPack = useCallback(async (pack) => {
    if (!pack?.id) return;
    setSpeechDownload({ packId: pack.id, progress: 3, status: 'Connecting...' });
    try {
      const res = await fetch(pack.url, { signal: AbortSignal.timeout(120000) });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const total = Number(res.headers.get('content-length') || 0);
      let blob;
      if (res.body && res.body.getReader) {
        const reader = res.body.getReader();
        const chunks = [];
        let received = 0;
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          chunks.push(value);
          received += value.byteLength;
          const pct = total > 0 ? Math.min(98, Math.round((received / total) * 98)) : 50;
          setSpeechDownload({ packId: pack.id, progress: pct, status: `Downloading (${Math.round(received / 1048576)} MB)...` });
        }
        blob = new Blob(chunks, { type: 'application/zip' });
      } else {
        blob = await res.blob();
      }
      if (typeof caches !== 'undefined') {
        const cache = await caches.open('opentune-vosk-models-v1');
        await cache.put(`/vosk-models/${pack.id}.zip`, new Response(blob));
      }
      setInstalledSpeechPacks((prev) => {
        const next = prev.includes(pack.id) ? prev : [...prev, pack.id];
        saveJson('opentune_web_speech_packs', next);
        return next;
      });
      setSpeechDownload({ packId: '', progress: 0, status: '' });
      toast(`${pack.label} cached offline!`);
    } catch (e) {
      setSpeechDownload({ packId: '', progress: 0, status: '' });
      toast(`Speech pack download failed: ${e.message}`);
    }
  }, [toast]);

  const deleteSpeechPack = useCallback(async (packId) => {
    try {
      if (typeof caches !== 'undefined') {
        const cache = await caches.open('opentune-vosk-models-v1');
        await cache.delete(`/vosk-models/${packId}.zip`);
      }
    } catch {}
    setInstalledSpeechPacks((prev) => {
      const next = prev.filter((id) => id !== packId);
      saveJson('opentune_web_speech_packs', next);
      return next;
    });
    toast('Offline speech pack removed');
  }, [toast]);

  const restoreMusicVolume = useCallback(() => {
    clearTimeout(duckTimerRef.current);
    duckTimerRef.current = null;
    if (savedDuckVolRef.current !== null && audioRef.current) {
      audioRef.current.volume = savedDuckVolRef.current;
      try { ytPlayerRef.current?.setVolume?.(Math.round(savedDuckVolRef.current * 100)); } catch {}
    }
    savedDuckVolRef.current = null;
  }, []);

  const duckMusicVolume = useCallback((durationMs = 8000) => {
    if (savedDuckVolRef.current === null) {
      savedDuckVolRef.current = audioRef.current ? audioRef.current.volume : (stateRef.current.prefs.audioVolume ?? 1);
    }
    const ducked = Math.min(savedDuckVolRef.current, Math.max(0.05, savedDuckVolRef.current * 0.22));
    if (audioRef.current) audioRef.current.volume = ducked;
    try { ytPlayerRef.current?.setVolume?.(Math.round(ducked * 100)); } catch {}
    clearTimeout(duckTimerRef.current);
    if (durationMs > 0) duckTimerRef.current = setTimeout(restoreMusicVolume, durationMs);
  }, [restoreMusicVolume]);

  const speakReply = useCallback((text) => {
    if (!stateRef.current.aiConfig.voiceReplies || !('speechSynthesis' in window) || !text) return;
    try {
      window.speechSynthesis.cancel();
      const u = new SpeechSynthesisUtterance(String(text).slice(0, 260));
      u.rate = 1.03;
      duckMusicVolume(8000);
      u.onend = () => restoreMusicVolume();
      u.onerror = () => restoreMusicVolume();
      window.speechSynthesis.speak(u);
    } catch {}
  }, [duckMusicVolume, restoreMusicVolume]);

  const [downloadQueue, setDownloadQueue] = useState([]);
  const dlQueueRef = useRef([]);
  dlQueueRef.current = downloadQueue;
  const dlWorkersRef = useRef(0);

  const runDownloadWorker = useCallback(() => {
    const startNext = async () => {
      if (dlWorkersRef.current >= 2) return;
      const next = dlQueueRef.current.find((it) => it.status === 'queued');
      if (!next) return;
      dlWorkersRef.current += 1;
      setDownloadQueue((prev) =>
        prev.map((it) => (it.id === next.id ? { ...it, status: 'downloading', progress: 5 } : it))
      );
      const ok = await downloadTrack(
        next.track,
        null,
        (pct) => {
          setDownloadQueue((prev) =>
            prev.map((it) => (it.id === next.id ? { ...it, progress: pct } : it))
          );
        }
      );
      setDownloadQueue((prev) =>
        prev.map((it) =>
          it.id === next.id
            ? { ...it, status: ok ? 'done' : 'error', progress: ok ? 100 : it.progress }
            : it
        )
      );
      dlWorkersRef.current -= 1;
      startNext();
    };
    startNext();
    startNext();
  }, []);

  const enqueueDownload = useCallback((track) => {
    if (!track?.id) return;
    const clean = normalizeTrack(track);
    setDownloadQueue((prev) => {
      if (prev.some((x) => x.id === clean.id && (x.status === 'queued' || x.status === 'downloading'))) {
        return prev;
      }
      const next = prev.filter((x) => x.id !== clean.id);
      return [...next, { id: clean.id, title: clean.title, artist: clean.artist || '', track: clean, status: 'queued', progress: 0 }];
    });
    toast(`Added ${clean.title} to download queue`);
    setTimeout(runDownloadWorker, 0);
  }, [runDownloadWorker, toast]);

  const downloadPlaylist = useCallback((tracks, name = 'Playlist') => {
    const list = (Array.isArray(tracks) ? tracks : []).map(normalizeTrack).filter((t) => t?.id);
    if (!list.length) return;
    setDownloadQueue((prev) => {
      const map = new Map(prev.map((x) => [x.id, x]));
      list.forEach((t) => {
        const cur = map.get(t.id);
        if (!cur || cur.status === 'error') {
          map.set(t.id, { id: t.id, title: t.title, artist: t.artist || '', track: t, status: 'queued', progress: 0 });
        }
      });
      return Array.from(map.values());
    });
    toast(`Queued ${list.length} songs from ${name}`);
    setTimeout(runDownloadWorker, 0);
  }, [runDownloadWorker, toast]);

  const clearDownloadQueue = useCallback(() => {
    setDownloadQueue((prev) => prev.filter((it) => it.status === 'downloading' || it.status === 'queued'));
  }, []);

  const retryFailedDownloads = useCallback(() => {
    setDownloadQueue((prev) =>
      prev.map((it) => (it.status === 'error' ? { ...it, status: 'queued', progress: 0 } : it))
    );
    setTimeout(runDownloadWorker, 0);
  }, [runDownloadWorker]);

  const setVolumeDirect = useCallback((vol) => {
    const v = Math.max(0, Math.min(1, Number(vol) || 0));
    updatePref('audioVolume', v);
    if (audioRef.current) audioRef.current.volume = v;
    try { ytPlayerRef.current?.setVolume?.(Math.round(v * 100)); } catch {}
  }, [updatePref]);

  const runAutoFix = useCallback((hint = '') => {
    const actions = [];
    try {
      setSyncError('');
      if (/download/.test(hint)) {
        retryFailedDownloads();
        actions.push('retried failed downloads');
      } else if (/sync|playlist/.test(hint)) {
        if (googleToken) syncGoogleLibrary(googleToken);
        else if (ytCookie) syncYtPlaylists(ytCookie);
        actions.push('refreshed library sync');
      } else if (/home/.test(hint)) {
        loadHomeFeed(homeChip);
        actions.push('reloaded home feed');
      } else {
        retryFailedDownloads();
        loadHomeFeed(homeChip);
        if (googleToken) syncGoogleLibrary(googleToken);
        actions.push('reloaded home feed, retried downloads & cleared sync errors');
      }
    } catch {}
    toast('Auto-Fix applied');
    return actions.join(', ') || 'checked app health';
  }, [googleToken, homeChip, loadHomeFeed, retryFailedDownloads, syncGoogleLibrary, syncYtPlaylists, toast, ytCookie]);

  const runOfflineCommand = useCallback((text) => {
    return runOpenTuneMiniTalk(text, {
      isPlaying,
      currentTrack,
      currentTime,
      duration,
      queue,
      queueIndex,
      liked,
      playlists,
      recent,
      offlineTracks,
      online,
      offlineMode,
      volume: prefs.audioVolume ?? 1,
      speed: prefs.speed || 1,
      togglePlayback,
      playNext,
      playPrev,
      seekTo,
      playTrack,
      setIsShuffle,
      setRepeatMode,
      setVolume: setVolumeDirect,
      updatePref,
      startSleepTimer,
      toggleLike,
      downloadTrack: (t) => enqueueDownload(t),
      setOfflineMode,
      setActiveView,
      setSettingsOpen,
      setPlayerOpen,
      goBack,
      runAutoFix,
    });
  }, [
    currentTime, currentTrack, duration, enqueueDownload, goBack, isPlaying, liked,
    offlineMode, offlineTracks, online, playNext, playPrev, playTrack, playlists,
    prefs.audioVolume, prefs.speed, queue, queueIndex, recent, runAutoFix, seekTo, setActiveView,
    setOfflineMode, setVolumeDirect, startSleepTimer, toggleLike, togglePlayback, updatePref,
  ]);

  const executeVoiceCommand = useCallback(async (rawText) => {
    const text = String(rawText || '').trim();
    if (!text) return;
    setVoiceState({ open: true, title: 'OpenTune AI • Thinking...', text });

    const local = runOfflineCommand(text);
    if (local?.handled) {
      setVoiceState({ open: true, title: 'OpenTune AI', text: local.reply });
      speakReply(local.reply);
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), local.dismiss ? 1600 : 2600);
      return;
    }

    if (local?.songSearchQuery) {
      if (offlineMode || !online) {
        const offHits = (offlineTracks || []).filter((t) =>
          `${t.title} ${t.artist || ''}`.toLowerCase().includes(local.songSearchQuery.toLowerCase())
        );
        const msg = offHits.length
          ? `Found ${offHits.length} offline match: playing ${offHits[0].title}.`
          : `Offline mode — "${local.songSearchQuery}" is not cached locally.`;
        if (offHits[0]) playTrack(offHits[0], offHits, 0);
        setVoiceState({ open: true, title: 'OpenTune Mini (Offline)', text: msg });
        speakReply(msg);
        setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 2800);
        return;
      }
      const hits = await searchSongs(local.songSearchQuery, 'song').catch(() => []);
      if (hits[0]) {
        playTrack(hits[0], hits, 0);
        const msg = `Found ${hits.length} songs. Playing ${hits[0].title}.`;
        setVoiceState({ open: true, title: 'OpenTune Mini', text: msg });
        speakReply(msg);
      } else {
        setVoiceState({ open: true, title: 'OpenTune Mini', text: `No songs found for ${local.songSearchQuery}` });
      }
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 2400);
      return;
    }

    if (local?.webSearchQuery) {
      if (offlineMode || !online) {
        const msg = `Offline mode — cannot search the internet for "${local.webSearchQuery}" without connection.`;
        setVoiceState({ open: true, title: 'OpenTune Mini (Offline)', text: msg });
        speakReply(msg);
        setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 3000);
        return;
      }
      try {
        const r = await fetch(`/api/search?web=1&q=${encodeURIComponent(local.webSearchQuery)}`);
        const d = await r.json();
        const ans = d?.answer || `No instant web summary found for "${local.webSearchQuery}".`;
        setVoiceState({ open: true, title: 'OpenTune Mini • Web Search', text: ans });
        speakReply(ans);
        setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 5000);
        return;
      } catch {}
    }

    if (offlineMode || !online || stateRef.current.aiConfig.provider === 'opentune_mini') {
      if (local?.playQuery && online && !offlineMode) {
        const hits = await searchSongs(local.playQuery, 'song').catch(() => []);
        if (hits[0]) {
          playTrack(hits[0], hits, 0);
          const msg = `Playing ${hits[0].title}`;
          setVoiceState({ open: true, title: 'OpenTune AI', text: msg });
          speakReply(msg);
          setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 1800);
          return;
        }
      }
      if (online && !offlineMode) {
        const webCtx = await webSearchContext(text).catch(() => '');
        if (webCtx) {
          setVoiceState({ open: true, title: 'OpenTune Mini • Web', text: webCtx });
          speakReply(webCtx);
          setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 5000);
          return;
        }
      }
      const msg = local?.playQuery
        ? `"${local.playQuery}" is not downloaded offline. Try playing a downloaded song or playlist.`
        : (local?.reply || "I'm OpenTune Mini (Instant Engine). Try any music command or ask a question!");
      setVoiceState({ open: true, title: 'OpenTune Mini (Offline)', text: msg });
      speakReply(msg);
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 3000);
      return;
    }

    if (local?.playQuery) {
      const hits = await searchSongs(local.playQuery, 'song').catch(() => []);
      if (hits[0]) {
        playTrack(hits[0], hits, 0);
        const msg = `Playing ${hits[0].title}`;
        setVoiceState({ open: true, title: 'OpenTune AI', text: msg });
        speakReply(msg);
      } else {
        setVoiceState({ open: true, title: 'OpenTune AI', text: `No songs found for ${local.playQuery}` });
      }
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 1800);
      return;
    }

    try {
      const reply = await callAi(stateRef.current.aiConfig, [
        { role: 'system', content: 'You are OpenTune AI, a concise voice music assistant. Reply in 1-2 short sentences.' },
        { role: 'user', content: text },
      ]);
      setVoiceState({ open: true, title: 'OpenTune AI', text: reply });
      speakReply(reply);
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 4000);
    } catch {
      const fallback = 'Offline mode — try: pause, next, volume 50, shuffle on, or play downloaded songs.';
      setVoiceState({ open: true, title: 'OpenTune AI', text: fallback });
      speakReply(fallback);
      setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 2800);
    }
  }, [offlineMode, online, playTrack, runOfflineCommand, speakReply]);

  const stopWakeWord = useCallback(() => {
    setWakeWordActive(false);
    if (wakeRecRef.current) {
      try { wakeRecRef.current.stop(); } catch {}
      wakeRecRef.current = null;
    }
    restoreMusicVolume();
  }, [restoreMusicVolume]);

  const startWakeWord = useCallback(() => {
    const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SpeechRec) return toast('Voice recognition not supported on this browser');
    if (wakeRecRef.current) return;
    const rec = new SpeechRec();
    rec.continuous = true;
    rec.interimResults = true;
    const sl = stateRef.current.aiConfig.speechLanguage;
    rec.lang = sl === 'hi' ? 'hi-IN' : sl === 'en' ? 'en-US' : 'en-IN';
    wakeRecRef.current = rec;
    setWakeWordActive(true);
    let awaitUntil = 0;

    rec.onresult = (ev) => {
      const phrase = String(stateRef.current.aiConfig.wakePhrase || 'hey opentune').toLowerCase().trim();
      const aliases = stateRef.current.aiConfig.wakeAliases || [];
      const res = ev.results[ev.results.length - 1];
      const spoken = String(res?.[0]?.transcript || '').trim();
      const lower = spoken.toLowerCase();
      if (!res.isFinal) {
        const afterInterim = extractAfterWakePhrase(lower, phrase, aliases);
        if (afterInterim !== null) {
          duckMusicVolume(9000);
          setVoiceState({ open: true, title: 'OpenTune AI • Listening...', text: afterInterim || "Yes? I'm listening..." });
        } else if (Date.now() < awaitUntil && spoken) {
          setVoiceState({ open: true, title: 'OpenTune AI • Listening...', text: spoken });
        }
        return;
      }
      const after = extractAfterWakePhrase(lower, phrase, aliases);
      if (after !== null) {
        if (after.length >= 2) {
          awaitUntil = 0;
          executeVoiceCommand(after);
        } else {
          awaitUntil = Date.now() + 9000;
          duckMusicVolume(9000);
          setVoiceState({ open: true, title: 'OpenTune AI • Listening...', text: "Yes? I'm listening..." });
        }
      } else if (Date.now() < awaitUntil && spoken.length >= 2) {
        awaitUntil = 0;
        executeVoiceCommand(spoken);
      }
    };
    rec.onerror = () => {
      wakeRecRef.current = null;
      setWakeWordActive(false);
    };
    rec.onend = () => {
      wakeRecRef.current = null;
      if (stateRef.current.aiConfig.wakeEnabled) {
        setTimeout(() => startWakeWord(), 250);
      } else {
        setWakeWordActive(false);
      }
    };
    try { rec.start(); } catch { wakeRecRef.current = null; setWakeWordActive(false); }
  }, [duckMusicVolume, executeVoiceCommand, toast]);

  useEffect(() => {
    if (aiConfig.wakeEnabled && !wakeRecRef.current) {
      startWakeWord();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const toggleWakeWord = useCallback(() => {
    if (wakeWordActive) {
      saveAiConfig({ wakeEnabled: false });
      stopWakeWord();
      toast('Wake word stopped');
    } else {
      saveAiConfig({ wakeEnabled: true });
      startWakeWord();
      toast(`Wake word active — say "${stateRef.current.aiConfig.wakePhrase || 'hey opentune'}"`);
    }
  }, [saveAiConfig, startWakeWord, stopWakeWord, toast, wakeWordActive]);

  const enrollWakeSample = useCallback(() => new Promise((resolve) => {
    const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SR) {
      resolve({ ok: false, error: 'Speech recognition is not supported in this browser.' });
      return;
    }
    const wasActive = Boolean(wakeRecRef.current);
    if (wasActive) {
      try { wakeRecRef.current.onend = null; wakeRecRef.current.stop(); } catch {}
      wakeRecRef.current = null;
    }
    const rec = new SR();
    rec.lang = stateRef.current.aiConfig.speechLanguage === 'hi' ? 'hi-IN' : 'en-IN';
    rec.interimResults = true;
    rec.continuous = false;
    let best = '';
    let settled = false;
    const finish = (res) => {
      if (settled) return;
      settled = true;
      try { rec.stop(); } catch {}
      if (wasActive) setTimeout(() => { try { startWakeWord(); } catch {} }, 250);
      resolve(res);
    };
    const timer = setTimeout(() => {
      if (best) finish({ ok: true, heard: best });
      else finish({ ok: false, error: 'No speech heard. Speak closer to mic.' });
    }, 3800);
    rec.onresult = (ev) => {
      let txt = '';
      for (let i = 0; i < ev.results.length; i++) {
        txt += ' ' + (ev.results[i][0]?.transcript || '');
      }
      best = txt.trim().toLowerCase();
      if (ev.results[ev.results.length - 1]?.isFinal && best) {
        clearTimeout(timer);
        finish({ ok: true, heard: best });
      }
    };
    rec.onerror = (e) => {
      clearTimeout(timer);
      finish({ ok: false, error: e?.error || 'Mic capture failed' });
    };
    try { rec.start(); } catch (e) { clearTimeout(timer); finish({ ok: false, error: e.message }); }
  }), [startWakeWord]);

  const triggerVoiceMic = useCallback((onTranscript) => {
    const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SpeechRec) return toast('Speech recognition not available');
    try {
      duckMusicVolume(10000);
      setVoiceState({ open: true, title: 'OpenTune AI • Listening...', text: 'Speak now...' });
      const rec = new SpeechRec();
      rec.continuous = false;
      rec.interimResults = false;
      const sl = stateRef.current.aiConfig.speechLanguage;
      rec.lang = sl === 'hi' ? 'hi-IN' : sl === 'en' ? 'en-US' : 'en-IN';
      rec.onresult = async (ev) => {
        const text = ev.results[0][0].transcript;
        if (onTranscript) {
          setVoiceState({ open: true, title: 'OpenTune AI', text });
          onTranscript(text);
          setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 1200);
        } else {
          await executeVoiceCommand(text);
        }
      };
      rec.onerror = () => { restoreMusicVolume(); setVoiceState((v) => ({ ...v, open: false })); };
      rec.onend = () => restoreMusicVolume();
      rec.start();
    } catch {
      restoreMusicVolume();
      toast('Microphone unavailable');
    }
  }, [duckMusicVolume, executeVoiceCommand, restoreMusicVolume, toast]);

  const value = {
    activeView, setActiveView, activePlaylistId, setActivePlaylistId, activeArtist, activeBrowse, navigate,
    goBack, goForward, canGoBack: navState.idx > 0, canGoForward: navState.idx < navState.maxIdx,
    playerOpen, setPlayerOpen,
    settingsOpen, setSettingsOpen,
    loginOpen, setLoginOpen,
    toastMsg, toast, online, offlineMode, setOfflineMode, offlineTracks, removeOfflineTrack,
    downloadQueue, enqueueDownload, downloadPlaylist, clearDownloadQueue, retryFailedDownloads,
    queue, queueIndex, nextUpIndex, currentTrack, isPlaying, isShuffle, setIsShuffle, repeatMode, cycleRepeat,
    currentTime, duration, seekTo,
    currentVideoId, setCurrentVideoId,
    sleepEndAt, sleepMinutesLeft, startSleepTimer,
    liked, playlists, recent, playCount, accountName, accountEmail, accountHandle, accountAvatar, ytCookie, googleToken, spotifyToken, syncing, syncError, setSyncError,
    homeFeed, homeLoading, homeChip, loadHomeFeed,
    voiceState, setVoiceState, triggerVoiceMic, runOfflineCommand,
    wakeWordActive, toggleWakeWord, enrollWakeSample,
    miniModelInstalled, miniModelProgress, downloadMiniModel, deleteMiniModel,
    SPEECH_PACKS, installedSpeechPacks, speechDownload, downloadSpeechPack, deleteSpeechPack,
    prefs, updatePref, detectRegionByIp,
    aiConfig, saveAiConfig,
    playTrack, playWithTasteRadio, startRadio, togglePlayback, playNext, playPrev, pauseAll, registerInlineVideo, syncInlineVideo, resumeAudioAt,
    toggleLike, savePlaylist, createPlaylistModal, openCreatePlaylist, closeCreatePlaylist, createPlaylistWithSync, addTrackToPlaylist, deletePlaylist, clearHistory, clearQueue, moveQueueItem, removeFromQueue,
    trackMenu, openTrackMenu, closeTrackMenu, playNextInQueue, addToQueue,
    openVideo, openArtist, openBrowseItem, saveAccount, loginWithGoogleToken, syncGoogleLibrary, loginWithSpotifyToken, loginWithSpotifyCookie, syncSpotifyLibrary, loginWithHandle, loginWithCookie, signOut, importSpotify, syncYtPlaylists, importYtPlaylist,
    restoreBackup,
    requestBackgroundPermissions,
    downloadTrack: (t) => enqueueDownload(t || currentTrack),
  };

  return (
    <PlayerContext.Provider value={value}>
      {children}
      <div ref={ytHostRef} className="yt-audio-host" aria-hidden="true" />
      <audio
        ref={audioRef}
        playsInline
        x-webkit-airplay="allow"
        preload="auto"
        onTimeUpdate={(e) => {
          if (engineRef.current !== 'audio' || inlineVideoCtrlRef.current) return;
          const curT = e.currentTarget.currentTime || 0;
          const durT = Number.isFinite(e.currentTarget.duration) ? e.currentTarget.duration : 0;
          if (curT > 0) lastAudioTimeRef.current = curT;
          if (!document.hidden) {
            setCurrentTime(curT);
            if (durT > 0) setDuration(durT);
          }
          if (durT > 0 && 'mediaSession' in navigator && typeof navigator.mediaSession.setPositionState === 'function') {
            const now = Date.now();
            if (!audioRef.current._lastPosSync || now - audioRef.current._lastPosSync > 2000) {
              audioRef.current._lastPosSync = now;
              try {
                navigator.mediaSession.setPositionState({
                  duration: durT,
                  playbackRate: e.currentTarget.playbackRate || 1,
                  position: Math.min(durT, Math.max(0, curT)),
                });
              } catch {}
            }
          }
        }}
        onPlay={() => {
          if (engineRef.current === 'audio' && !inlineVideoCtrlRef.current) {
            wantPlayingRef.current = true;
            logAudioDiag('audio:play');
            setIsPlaying(true);
            try { if ('mediaSession' in navigator) navigator.mediaSession.playbackState = 'playing'; } catch {}
          }
        }}
        onPause={() => {
          if (engineRef.current === 'audio') {
            logAudioDiag('audio:pause', { wantPlaying: wantPlayingRef.current });
            setIsPlaying(false);
            try { if ('mediaSession' in navigator) navigator.mediaSession.playbackState = 'paused'; } catch {}
          }
        }}
        onStalled={() => {
          if (engineRef.current === 'audio') logAudioDiag('audio:stalled');
        }}
        onEnded={() => {
          if (engineRef.current !== 'audio') return;
          logAudioDiag('audio:ended');
          if (stateRef.current.sleepEndAt === -1) {
            wantPlayingRef.current = false;
            setSleepEndAt(0);
            setIsPlaying(false);
            toast('Sleep timer paused playback');
          } else {
            // Synchronously kick off preloaded next track (preferring in-memory cached Blob) so auto-next never stalls
            const { queue: q, queueIndex: qi, isShuffle: sh, repeatMode: rm } = stateRef.current;
            const candidateIdx = (!sh && rm !== 'one' && qi + 1 < q.length)
              ? qi + 1
              : (rm === 'all' && q.length > 0 ? 0 : -1);
            const nextT = candidateIdx >= 0 ? q[candidateIdx] : null;
            let startedUrl = '';
            if (nextT && audioRef.current) {
              const readyRaw = (preloadedBlobRef.current.id === nextT.id && preloadedBlobRef.current.blobUrl)
                ? preloadedBlobRef.current.blobUrl
                : (preloadedRef.current.id === nextT.id && preloadedRef.current.url)
                  ? preloadedRef.current.url
                  : '';
              const qVal = stateRef.current.prefs.audioQuality || 'auto';
              const readyUrl = readyRaw
                ? (/^https:\/\/[a-z0-9.-]+\.googlevideo\.com\//i.test(readyRaw)
                  ? `/api/audio?id=${encodeURIComponent(nextT.id)}&quality=${encodeURIComponent(qVal)}&proxy=1&u=${encodeURIComponent(readyRaw)}`
                  : readyRaw)
                : `/api/audio?id=${encodeURIComponent(nextT.id)}&title=${encodeURIComponent(nextT.title || '')}&artist=${encodeURIComponent(nextT.artist || '')}&quality=${encodeURIComponent(qVal)}&proxy=1`;
              if (readyUrl) {
                try {
                  audioRef.current.src = readyUrl;
                  audioRef.current.playbackRate = stateRef.current.prefs.speed || 1;
                  audioRef.current.play().catch(() => {});
                  startedUrl = readyUrl;
                } catch {}
              }
            }
            playNext(startedUrl ? { alreadyStartedUrl: startedUrl } : {});
          }
        }}
        onError={() => {
          if (engineRef.current !== 'audio') return;
          logAudioDiag('audio:error');
          const cur = stateRef.current.currentTrack;
          const el = audioRef.current;
          if (!cur?.id || !el) return;
          if (recoveryRef.current.id !== cur.id) {
            recoveryRef.current = { id: cur.id, count: 0 };
          }
          if (recoveryRef.current.count >= 2) {
            logAudioDiag('audio:recovery_exhausted');
            return;
          }
          recoveryRef.current.count += 1;
          const resumeAt = lastAudioTimeRef.current || el.currentTime || 0;
          logAudioDiag('audio:recovering_stream', { attempt: recoveryRef.current.count, resumeAt });
          const nextSrc = !String(el.src || '').includes('proxy=1')
            ? `/api/audio?id=${encodeURIComponent(cur.id)}&title=${encodeURIComponent(cur.title || '')}&artist=${encodeURIComponent(cur.artist || '')}&quality=low&proxy=1`
            : `/api/audio?id=${encodeURIComponent(cur.id)}&title=${encodeURIComponent(cur.title || '')}&artist=${encodeURIComponent(cur.artist || '')}&quality=auto&proxy=1&_t=${Date.now()}`;
          el.src = nextSrc;
          if (resumeAt > 1) restoringSeekRef.current = resumeAt;
          el.play().then(() => {
            if (resumeAt > 1) try { el.currentTime = resumeAt; } catch {}
            logAudioDiag('audio:recovered');
          }).catch(() => {});
        }}
      />
    </PlayerContext.Provider>
  );
}
