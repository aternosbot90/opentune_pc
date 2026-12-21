import React, { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { HOME_CHIPS, STORAGE_KEYS, loadJson, saveJson } from '../lib/constants';
import {
  downloadTrack,
  extractArtColors,
  getAudioStreamUrl,
  loadYtIframeApi,
  normalizeTrack,
  searchSongs,
} from '../lib/media';
import { callAi, extractJson } from '../lib/ai';

const PlayerContext = createContext(null);

export function usePlayer() {
  const ctx = useContext(PlayerContext);
  if (!ctx) throw new Error('usePlayer must be used inside PlayerProvider');
  return ctx;
}

const DEFAULT_AI = {
  provider: 'pollinations',
  model: 'openai-fast',
  apiKey: '',
  customEndpoint: '',
  translateLanguage: 'English',
  wakePhrase: 'hey opentune',
  wakeEnabled: true,
  voiceReplies: true,
};

export function PlayerProvider({ children }) {
  const [activeView, setActiveView] = useState('home');
  const [playerOpen, setPlayerOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [toastMsg, setToastMsg] = useState('');
  const [online, setOnline] = useState(() => navigator.onLine !== false);

  const [queue, setQueue] = useState([]);
  const [queueIndex, setQueueIndex] = useState(-1);
  const [currentTrack, setCurrentTrack] = useState(null);
  const [isPlaying, setIsPlaying] = useState(false);
  const [isShuffle, setIsShuffle] = useState(false);
  const [repeatMode, setRepeatMode] = useState('none');
  const [currentTime, setCurrentTime] = useState(0);
  const [duration, setDuration] = useState(0);
  const [currentVideoId, setCurrentVideoId] = useState('');
  const [pendingVideoQuery, setPendingVideoQuery] = useState('');

  const [liked, setLiked] = useState(() => loadJson(STORAGE_KEYS.liked, []));
  const [playlists, setPlaylists] = useState(() => loadJson(STORAGE_KEYS.playlists, []));
  const [recent, setRecent] = useState(() => loadJson(STORAGE_KEYS.recent, []));
  const [playCount, setPlayCount] = useState(() => Number(localStorage.getItem(STORAGE_KEYS.playCount) || 0));
  const [accountName, setAccountName] = useState(() => localStorage.getItem(STORAGE_KEYS.accountName) || '');
  const [ytCookie, setYtCookie] = useState(() => localStorage.getItem(STORAGE_KEYS.ytCookie) || '');

  const [homeFeed, setHomeFeed] = useState([]);
  const [homeLoading, setHomeLoading] = useState(false);
  const [homeChip, setHomeChip] = useState(HOME_CHIPS[0].query);

  const [voiceState, setVoiceState] = useState({ open: false, title: 'OpenTune AI • Listening...', text: "Yes? I'm listening..." });

  const [prefs, setPrefs] = useState(() => ({
    theme: localStorage.getItem(STORAGE_KEYS.theme) || 'rustle',
    playerStyle: localStorage.getItem(STORAGE_KEYS.playerStyle) || 'v4',
    playerBg: localStorage.getItem(STORAGE_KEYS.playerBg) || 'glow-animated',
    sliderStyle: localStorage.getItem(STORAGE_KEYS.sliderStyle) || 'wavy',
    cornerRadius: Number(localStorage.getItem(STORAGE_KEYS.cornerRadius) || 24),
    coverAnim: localStorage.getItem(STORAGE_KEYS.coverAnim) !== '0',
    liquidGlass: localStorage.getItem(STORAGE_KEYS.liquidGlass) !== '0',
    speed: Number(localStorage.getItem(STORAGE_KEYS.speed) || 1),
    lyricsProvider: localStorage.getItem(STORAGE_KEYS.lyricsProvider) || 'auto',
    lyricsOffset: Number(localStorage.getItem(STORAGE_KEYS.lyricsOffset) || 0),
    pauseHistory: localStorage.getItem(STORAGE_KEYS.pauseHistory) === '1',
  }));

  const [aiConfig, setAiConfig] = useState(() => ({
    ...DEFAULT_AI,
    ...loadJson(STORAGE_KEYS.ai, {}),
  }));

  const audioRef = useRef(null);
  const ytPlayerRef = useRef(null);
  const ytReadyRef = useRef(false);
  const ytHostRef = useRef(null);
  const engineRef = useRef('audio');
  const toastTimerRef = useRef(null);
  const stateRef = useRef({});
  stateRef.current = { queue, queueIndex, currentTrack, isShuffle, repeatMode, prefs, aiConfig };

  const toast = useCallback((msg) => {
    setToastMsg(msg);
    clearTimeout(toastTimerRef.current);
    toastTimerRef.current = setTimeout(() => setToastMsg(''), 2600);
  }, []);

  // Apply theme & visual prefs to body
  useEffect(() => {
    document.body.dataset.theme = prefs.theme;
    document.body.dataset.playerStyle = prefs.playerStyle;
    document.body.dataset.playerBg = prefs.playerBg;
    document.body.dataset.sliderStyle = prefs.sliderStyle;
    document.body.classList.toggle('cover-anim', Boolean(prefs.coverAnim));
    document.body.classList.toggle('no-glass', !prefs.liquidGlass);
    document.documentElement.style.setProperty('--art-radius', `${prefs.cornerRadius}px`);
    if (audioRef.current) audioRef.current.playbackRate = prefs.speed || 1;
    if (ytPlayerRef.current && ytReadyRef.current) {
      try { ytPlayerRef.current.setPlaybackRate(prefs.speed || 1); } catch {}
    }
  }, [prefs]);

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
    const storageKeyMap = {
      theme: STORAGE_KEYS.theme,
      playerStyle: STORAGE_KEYS.playerStyle,
      playerBg: STORAGE_KEYS.playerBg,
      sliderStyle: STORAGE_KEYS.sliderStyle,
      cornerRadius: STORAGE_KEYS.cornerRadius,
      coverAnim: STORAGE_KEYS.coverAnim,
      liquidGlass: STORAGE_KEYS.liquidGlass,
      speed: STORAGE_KEYS.speed,
      lyricsProvider: STORAGE_KEYS.lyricsProvider,
      lyricsOffset: STORAGE_KEYS.lyricsOffset,
      pauseHistory: STORAGE_KEYS.pauseHistory,
    };
    const sk = storageKeyMap[key];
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
      const items = await searchSongs(q, 'song');
      if (items.length) setHomeFeed(items);
    } catch {
      toast('Could not load home feed');
    } finally {
      setHomeLoading(false);
    }
  }, [toast]);

  useEffect(() => {
    loadHomeFeed(HOME_CHIPS[0].query);
  }, [loadHomeFeed]);

  const pauseAll = useCallback(() => {
    audioRef.current?.pause();
    if (ytPlayerRef.current && ytReadyRef.current) {
      try { ytPlayerRef.current.pauseVideo(); } catch {}
    }
    setIsPlaying(false);
  }, []);

  const playNextRef = useRef(() => {});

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
            else if (s === 0) playNextRef.current();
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

  // Poll YouTube player progress when active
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

  const playTrack = useCallback(async (rawTrack, newQueue = null, idx = 0) => {
    if (!rawTrack?.id) return;
    const track = normalizeTrack(rawTrack);
    if (Array.isArray(newQueue)) {
      const normalized = newQueue.map(normalizeTrack).filter(Boolean);
      setQueue(normalized);
      setQueueIndex(idx);
    }
    setCurrentTrack(track);
    setCurrentTime(0);
    setDuration(Number(track.duration) || 0);
    extractArtColors(track.thumbnail);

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
        navigator.mediaSession.metadata = new MediaMetadata({
          title: track.title,
          artist: track.artist || 'OpenTune',
          artwork: [{ src: track.thumbnail || '/icon.png', sizes: '512x512', type: 'image/png' }],
        });
      } catch {}
    }

    if (track.previewUrl) {
      if (ytPlayerRef.current && ytReadyRef.current) {
        try { ytPlayerRef.current.pauseVideo(); } catch {}
      }
      engineRef.current = 'audio';
      const el = audioRef.current;
      if (el) {
        el.src = track.previewUrl;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        el.play().then(() => setIsPlaying(true)).catch(() => toast('Tap Play to start audio'));
      }
      return;
    }

    toast(`Playing ${track.title}...`);
    try {
      audioRef.current?.pause();
      engineRef.current = 'yt';
      const player = await ensureYtPlayer(track.id);
      if (player.loadVideoById) player.loadVideoById(track.id);
      player.setPlaybackRate?.(stateRef.current.prefs.speed || 1);
      player.playVideo?.();
      setIsPlaying(true);
      return;
    } catch {}

    try {
      engineRef.current = 'audio';
      const url = await getAudioStreamUrl(track);
      const el = audioRef.current;
      if (el) {
        el.src = url;
        el.playbackRate = stateRef.current.prefs.speed || 1;
        await el.play();
        setIsPlaying(true);
      }
    } catch {
      toast('Opening Video Player...');
      setCurrentVideoId(track.id);
      setActiveView('video');
    }
  }, [ensureYtPlayer, toast]);

  const seekTo = useCallback((sec) => {
    const target = Math.max(0, Number(sec) || 0);
    if (engineRef.current === 'yt' && ytPlayerRef.current?.seekTo) {
      try { ytPlayerRef.current.seekTo(target, true); } catch {}
    } else if (audioRef.current) {
      audioRef.current.currentTime = target;
    }
    setCurrentTime(target);
  }, []);

  const togglePlayback = useCallback(() => {
    if (engineRef.current === 'yt' && ytPlayerRef.current && ytReadyRef.current) {
      if (isPlaying) ytPlayerRef.current.pauseVideo();
      else ytPlayerRef.current.playVideo();
      return;
    }
    const el = audioRef.current;
    if (!el) return;
    if (el.paused) el.play().catch(() => {});
    else el.pause();
  }, [isPlaying]);

  const playNext = useCallback(() => {
    const { queue: q, queueIndex: qi, isShuffle: sh, repeatMode: rm } = stateRef.current;
    if (!q.length) return;
    if (rm === 'one') {
      seekTo(0);
      if (engineRef.current === 'yt') ytPlayerRef.current?.playVideo?.();
      else audioRef.current?.play?.().catch(() => {});
      return;
    }
    let nextIdx = sh ? Math.floor(Math.random() * q.length) : qi + 1;
    if (nextIdx >= q.length) {
      if (rm === 'all') nextIdx = 0;
      else return;
    }
    playTrack(q[nextIdx], q, nextIdx);
  }, [playTrack, seekTo]);

  playNextRef.current = playNext;

  const playPrev = useCallback(() => {
    if (currentTime > 4) {
      seekTo(0);
      return;
    }
    const { queue: q, queueIndex: qi } = stateRef.current;
    if (!q.length) return;
    const prevIdx = Math.max(0, qi - 1);
    playTrack(q[prevIdx], q, prevIdx);
  }, [currentTime, playTrack, seekTo]);

  useEffect(() => {
    if ('mediaSession' in navigator) {
      try {
        navigator.mediaSession.setActionHandler('play', togglePlayback);
        navigator.mediaSession.setActionHandler('pause', togglePlayback);
        navigator.mediaSession.setActionHandler('nexttrack', playNext);
        navigator.mediaSession.setActionHandler('previoustrack', playPrev);
      } catch {}
    }
  }, [togglePlayback, playNext, playPrev]);

  const toggleLike = useCallback((track = currentTrack) => {
    if (!track?.id) return;
    setLiked((prev) => {
      const exists = prev.some((x) => x.id === track.id);
      const next = exists ? prev.filter((x) => x.id !== track.id) : [normalizeTrack(track), ...prev];
      saveJson(STORAGE_KEYS.liked, next);
      toast(exists ? 'Removed from Liked' : 'Added to Liked Music');
      return next;
    });
  }, [currentTrack, toast]);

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

  const deletePlaylist = useCallback((idx) => {
    setPlaylists((prev) => {
      const next = prev.filter((_, i) => i !== idx);
      saveJson(STORAGE_KEYS.playlists, next);
      return next;
    });
    toast('Playlist deleted');
  }, [toast]);

  const clearHistory = useCallback(() => {
    setRecent([]);
    saveJson(STORAGE_KEYS.recent, []);
    toast('History cleared');
  }, [toast]);

  const clearQueue = useCallback(() => {
    setQueue(currentTrack ? [currentTrack] : []);
    setQueueIndex(currentTrack ? 0 : -1);
    toast('Queue cleared');
  }, [currentTrack, toast]);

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
  }, [pauseAll]);

  const saveAccount = useCallback((name, cookie) => {
    setAccountName(name);
    localStorage.setItem(STORAGE_KEYS.accountName, name);
    if (cookie) {
      setYtCookie(cookie);
      localStorage.setItem(STORAGE_KEYS.ytCookie, cookie);
    }
    toast('Account saved');
  }, [toast]);

  const signOut = useCallback(() => {
    setAccountName('');
    setYtCookie('');
    localStorage.removeItem(STORAGE_KEYS.accountName);
    localStorage.removeItem(STORAGE_KEYS.ytCookie);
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

  const restoreBackup = useCallback((parsed) => {
    if (Array.isArray(parsed.liked)) { setLiked(parsed.liked); saveJson(STORAGE_KEYS.liked, parsed.liked); }
    if (Array.isArray(parsed.playlists)) { setPlaylists(parsed.playlists); saveJson(STORAGE_KEYS.playlists, parsed.playlists); }
    if (Array.isArray(parsed.recent)) { setRecent(parsed.recent); saveJson(STORAGE_KEYS.recent, parsed.recent); }
    if (parsed.prefs && typeof parsed.prefs === 'object') {
      setPrefs((prev) => ({ ...prev, ...parsed.prefs }));
    }
    toast('Backup restored');
  }, [toast]);

  const triggerVoiceMic = useCallback((onTranscript) => {
    const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!SpeechRec) return toast('Speech recognition not available');
    try {
      setVoiceState({ open: true, title: 'OpenTune AI • Listening...', text: 'Speak now...' });
      const rec = new SpeechRec();
      rec.continuous = false;
      rec.interimResults = false;
      rec.lang = 'en-US';
      rec.onresult = async (ev) => {
        const text = ev.results[0][0].transcript;
        setVoiceState({ open: true, title: 'OpenTune AI', text });
        if (onTranscript) {
          onTranscript(text);
        } else {
          const playMatch = text.match(/^play\s+(.+)/i);
          if (playMatch) {
            const hits = await searchSongs(playMatch[1].trim(), 'song').catch(() => []);
            if (hits[0]) playTrack(hits[0], hits, 0);
          } else {
            setActiveView('ai');
          }
        }
        setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 1200);
      };
      rec.onerror = () => setVoiceState((v) => ({ ...v, open: false }));
      rec.onend = () => setTimeout(() => setVoiceState((v) => ({ ...v, open: false })), 1200);
      rec.start();
    } catch {
      toast('Microphone unavailable');
    }
  }, [playTrack, toast]);

  const value = {
    activeView, setActiveView,
    playerOpen, setPlayerOpen,
    settingsOpen, setSettingsOpen,
    toastMsg, toast, online,
    queue, queueIndex, currentTrack, isPlaying, isShuffle, setIsShuffle, repeatMode, cycleRepeat,
    currentTime, duration, seekTo,
    currentVideoId, setCurrentVideoId, pendingVideoQuery, setPendingVideoQuery,
    liked, playlists, recent, playCount, accountName, ytCookie,
    homeFeed, homeLoading, homeChip, loadHomeFeed,
    voiceState, setVoiceState, triggerVoiceMic,
    prefs, updatePref,
    aiConfig, saveAiConfig,
    playTrack, togglePlayback, playNext, playPrev, pauseAll,
    toggleLike, savePlaylist, deletePlaylist, clearHistory, clearQueue,
    openVideo, saveAccount, signOut, importSpotify, syncYtPlaylists, importYtPlaylist,
    restoreBackup,
    downloadTrack: (t) => downloadTrack(t || currentTrack, toast),
  };

  return (
    <PlayerContext.Provider value={value}>
      {children}
      <div ref={ytHostRef} className="yt-audio-host" aria-hidden="true" />
      <audio
        ref={audioRef}
        playsInline
        preload="auto"
        onTimeUpdate={(e) => {
          if (engineRef.current !== 'audio') return;
          setCurrentTime(e.currentTarget.currentTime || 0);
          if (Number.isFinite(e.currentTarget.duration)) setDuration(e.currentTarget.duration);
        }}
        onPlay={() => { if (engineRef.current === 'audio') setIsPlaying(true); }}
        onPause={() => { if (engineRef.current === 'audio') setIsPlaying(false); }}
        onEnded={() => { if (engineRef.current === 'audio') playNext(); }}
      />
    </PlayerContext.Provider>
  );
}
