import React, { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  ArrowLeft,
  ChevronRight,
  CloudUpload,
  Database,
  FlaskConical,
  Globe,
  Info,
  LogIn,
  LogOut,
  Moon,
  Palette,
  Play,
  RefreshCw,
  RotateCw,
  Search,
  Shield,
  Sparkles,
  User,
  X,
} from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import {
  COUNTRIES,
  EQ_PRESETS,
  LYRICS_ANIM_STYLES,
  LYRICS_FONTS,
  LYRICS_PROVIDERS,
  PLAYER_BGS,
  PLAYER_STYLES,
  PROVIDERS,
  SLIDER_STYLES,
  STORAGE_KEYS,
  THEMES,
  UI_THEME_STYLES,
} from '../lib/constants';
import { callAi, fetchAiModels } from '../lib/ai';
import AiBotIcon from './AiBotIcon';
import StyledSelect from './StyledSelect';

const SUBPAGE_TITLES = {
  main: 'Settings',
  appearance: 'Appearance',
  player: 'Player and audio',
  content: 'Content & Lyrics',
  account: 'Account & Sync',
  privacy: 'Privacy',
  storage: 'Storage',
  backup: 'Backup and restore',
  ai: 'OpenTune AI & Voice',
  experimental: 'Experimental Settings',
  updates: 'Updates',
  about: 'About',
};

const AUDIO_QUALITIES = [
  { id: 'auto', label: 'Auto (Best Available)' },
  { id: 'high', label: 'High (Opus / Max Bitrate)' },
  { id: 'low', label: 'Low (Data Saver)' },
];

const SPEEDS = [
  { id: 0.5, label: '0.5x' },
  { id: 0.75, label: '0.75x' },
  { id: 1, label: '1.0x (Normal)' },
  { id: 1.25, label: '1.25x' },
  { id: 1.5, label: '1.5x' },
  { id: 2, label: '2.0x' },
];

const CROSSFADES = [
  { id: 0, label: 'Off' },
  { id: 2, label: '2 seconds' },
  { id: 5, label: '5 seconds' },
  { id: 8, label: '8 seconds' },
];

const AI_PROVIDERS_LIST = [
  { id: 'pollinations', label: 'Pollinations AI (Free • No Key)' },
  { id: 'gemini', label: 'Google Gemini (Free Tier)' },
  { id: 'groq', label: 'Groq (Free Tier • Fast)' },
  { id: 'openrouter', label: 'OpenRouter (Free Models)' },
  { id: 'custom', label: 'Custom OpenAI Endpoint' },
];

const TRANSLATE_LANGS = [
  { id: 'English', label: 'English' },
  { id: 'Hindi', label: 'Hindi' },
  { id: 'Hinglish', label: 'Hinglish' },
  { id: 'Spanish', label: 'Spanish' },
  { id: 'Japanese', label: 'Japanese' },
  { id: 'Korean', label: 'Korean' },
];

export default function SettingsModal() {
  const {
    settingsOpen,
    setSettingsOpen,
    setLoginOpen,
    prefs,
    updatePref,
    detectRegionByIp,
    loadHomeFeed,
    homeChip,
    SPEECH_PACKS,
    installedSpeechPacks,
    speechDownload,
    downloadSpeechPack,
    deleteSpeechPack,
    miniModelInstalled,
    miniModelProgress,
    downloadMiniModel,
    deleteMiniModel,
    wakeWordActive,
    toggleWakeWord,
    enrollWakeSample,
    aiConfig,
    saveAiConfig,
    accountName,
    accountEmail,
    accountHandle,
    accountAvatar,
    ytCookie,
    googleToken,
    spotifyToken,
    syncing,
    syncError,
    signOut,
    syncGoogleLibrary,
    syncSpotifyLibrary,
    syncYtPlaylists,
    importYtPlaylist,
    importSpotify,
    sleepEndAt,
    sleepMinutesLeft,
    startSleepTimer,
    liked,
    playlists,
    recent,
    clearHistory,
    restoreBackup,
    requestBackgroundPermissions,
    toast,
  } = usePlayer();

  const [page, setPage] = useState('main');
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState('');
  const [ytPlUrl, setYtPlUrl] = useState('');
  const [spUrl, setSpUrl] = useState('');

  const [aiDraft, setAiDraft] = useState(aiConfig);
  const [enrollStatus, setEnrollStatus] = useState('');
  const [enrollingWake, setEnrollingWake] = useState(false);
  const [models, setModels] = useState([]);
  const [aiStatus, setAiStatus] = useState('');
  const [mics, setMics] = useState([]);
  const [micId, setMicId] = useState(() => localStorage.getItem(STORAGE_KEYS.micId) || '');

  useEffect(() => {
    if (!settingsOpen) return;
    setPage('main');
    setSearching(false);
    setQuery('');
    setAiDraft(aiConfig);
    navigator.mediaDevices?.enumerateDevices?.().then((devs) => {
      setMics(devs.filter((d) => d.kind === 'audioinput'));
    }).catch(() => {});
  }, [settingsOpen, aiConfig]);

  const exportBackup = () => {
    const data = { liked, playlists, recent, prefs };
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'opentune-web-backup.json';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
    toast('Backup downloaded');
  };

  const hardRefreshApp = async () => {
    toast('Clearing cache & fetching latest app...');
    try {
      localStorage.removeItem('opentune_web_stream_cache_v1');
      localStorage.removeItem('opentune_web_offline_tracks');
      localStorage.removeItem('opentune_web_played_cache_ids_v1');
      window.dispatchEvent(new Event('opentune:offline-updated'));
    } catch {}
    try {
      if (typeof caches !== 'undefined') {
        const keys = await caches.keys();
        await Promise.all(keys.map((k) => caches.delete(k)));
      }
    } catch {}
    try {
      if ('serviceWorker' in navigator) {
        const regs = await navigator.serviceWorker.getRegistrations();
        await Promise.all(regs.map((r) => r.unregister()));
      }
    } catch {}
    const baseUrl = window.location.origin + window.location.pathname;
    window.location.replace(`${baseUrl}?_refresh=${Date.now()}`);
  };

  const handleImportBackup = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      restoreBackup(JSON.parse(await file.text()));
    } catch {
      toast('Invalid backup file');
    }
  };

  const q = query.trim().toLowerCase();

  const groups = [
    {
      label: 'USER INTERFACE',
      items: [
        {
          id: 'appearance',
          Icon: Palette,
          title: 'Appearance',
          subtitle: THEMES.find((t) => t.id === prefs.theme)?.label || 'Dark theme',
          keywords: 'theme palette monet pure black player design style seekbar slider liquid glass blur corner radius',
        },
      ],
    },
    {
      label: 'PLAYER & CONTENT',
      items: [
        {
          id: 'player',
          Icon: Play,
          title: 'Player and audio',
          subtitle: `Quality: ${prefs.audioQuality} • ${prefs.speed}x • EQ: ${prefs.eqPreset}`,
          keywords: 'audio quality volume crossfade speed playback equalizer sleep timer skip silence normalize',
        },
        {
          id: 'content',
          Icon: Globe,
          title: 'Content',
          subtitle: `Region (${prefs.autoRegion ? `Auto • ${prefs.contentCountry}` : prefs.contentCountry}) & Synced Lyrics`,
          keywords: 'content language country explicit video lyrics lrclib netease kugou animation',
        },
        {
          id: 'account',
          Icon: User,
          title: 'Account & Sync',
          subtitle: accountName ? `Signed in as ${accountName}` : ytCookie ? 'Synced via YouTube Music' : 'Sign in to YouTube Music',
          keywords: 'account login google youtube music spotify import sync',
        },
      ],
    },
    {
      label: 'PRIVACY & SECURITY',
      items: [
        {
          id: 'privacy',
          Icon: Shield,
          title: 'Privacy',
          subtitle: prefs.pauseHistory ? 'Listen history paused' : 'Pause listen history',
          keywords: 'privacy history pause',
        },
      ],
    },
    {
      label: 'STORAGE & DATA',
      items: [
        {
          id: 'storage',
          Icon: Database,
          title: 'Storage',
          subtitle: 'Cache',
          keywords: 'storage cache clear',
        },
        {
          id: 'backup',
          Icon: CloudUpload,
          title: 'Backup and restore',
          subtitle: 'Backup',
          keywords: 'backup restore export import json',
        },
      ],
    },
    {
      label: 'INTEGRATIONS',
      items: [
        {
          id: 'ai',
          Icon: AiBotIcon,
          title: 'OpenTune AI & Voice',
          subtitle: `${PROVIDERS[aiConfig.provider]?.label || aiConfig.provider}`,
          keywords: 'ai gemini groq openrouter pollinations voice wake mic',
        },
      ],
    },
    {
      label: 'SYSTEM & ABOUT',
      items: [
        {
          id: 'experimental',
          Icon: FlaskConical,
          title: 'Experimental Settings',
          subtitle: 'Misc',
          keywords: 'experimental codec seek extra seconds',
        },
        {
          id: 'updates',
          Icon: RotateCw,
          title: 'Updates',
          subtitle: '3.1.28',
          keywords: 'updates changelog version',
        },
        {
          id: 'about',
          Icon: Info,
          title: 'About',
          subtitle: 'OpenTune',
          keywords: 'about opentune info',
        },
      ],
    },
  ];

  const filteredGroups = groups
    .map((g) => ({
      ...g,
      items: g.items.filter(
        (it) =>
          !q ||
          it.title.toLowerCase().includes(q) ||
          it.subtitle.toLowerCase().includes(q) ||
          it.keywords.includes(q)
      ),
    }))
    .filter((g) => g.items.length > 0);

  return (
    <AnimatePresence>
      {settingsOpen && (
        <motion.div
          className="sheet-backdrop player-sheet-backdrop"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          onClick={(e) => { if (e.target === e.currentTarget) setSettingsOpen(false); }}
        >
          <motion.div
            className="sheet-card android-settings-sheet"
            initial={{ y: '100%' }}
            animate={{ y: 0 }}
            exit={{ y: '100%' }}
            transition={{ type: 'spring', stiffness: 340, damping: 32 }}
          >
            {/* Android Settings TopAppBar */}
            <div className="android-settings-topbar">
              <button
                type="button"
                className="icon-btn"
                aria-label="Back"
                onClick={() => (page === 'main' ? setSettingsOpen(false) : setPage('main'))}
              >
                <ArrowLeft size={22} />
              </button>

              {searching && page === 'main' ? (
                <div className="settings-inline-search">
                  <input
                    type="search"
                    placeholder="Search settings..."
                    autoFocus
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                  />
                  <button
                    type="button"
                    className="icon-btn tiny"
                    aria-label="Close search"
                    onClick={() => { setSearching(false); setQuery(''); }}
                  >
                    <X size={17} />
                  </button>
                </div>
              ) : (
                <>
                  <h2 className="android-settings-title">{SUBPAGE_TITLES[page] || 'Settings'}</h2>
                  {page === 'main' ? (
                    <button type="button" className="icon-btn" aria-label="Search settings" onClick={() => setSearching(true)}>
                      <Search size={21} />
                    </button>
                  ) : (
                    <span style={{ width: 38 }} />
                  )}
                </>
              )}
            </div>

            <div className="settings-scroll">
              <AnimatePresence mode="wait">
                {page === 'main' && (
                  <motion.div
                    key="settings-main"
                    initial={{ opacity: 0, x: -16 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: -16 }}
                    transition={{ duration: 0.16 }}
                    className="stack"
                  >
                    {!q && (
                      <div className="settings-quick-row">
                        <button type="button" className="squick-btn" onClick={() => setLoginOpen(true)}>
                          <LogIn size={18} /><span>Sign In</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('appearance')}>
                          <Palette size={18} /><span>Theme</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('player')}>
                          <Play size={18} /><span>Audio</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('backup')}>
                          <CloudUpload size={18} /><span>Backup</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={hardRefreshApp} title="Clear app & audio cache and reload latest code">
                          <RefreshCw size={18} /><span>Hard Refresh</span>
                        </button>
                      </div>
                    )}

                    {filteredGroups.map((g) => (
                      <div key={g.label} className="android-sgroup-wrap">
                        <div className="android-sgroup-label">{g.label}</div>
                        <div className="android-sgroup-card">
                          {g.items.map((item, idx) => (
                            <button
                              key={`${item.title}-${idx}`}
                              type="button"
                              className="android-srow"
                              onClick={() => setPage(item.id)}
                            >
                              <span className="android-srow-icon">
                                <item.Icon size={20} />
                              </span>
                              <span className="android-srow-text">
                                <strong>{item.title}</strong>
                                <span>{item.subtitle}</span>
                              </span>
                              <ChevronRight size={18} className="android-srow-chev" />
                            </button>
                          ))}
                        </div>
                      </div>
                    ))}
                  </motion.div>
                )}

                {page === 'appearance' && (
                  <motion.div
                    key="settings-appearance"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <label className="field-group">
                      <span>Theme Palette</span>
                      <StyledSelect
                        value={prefs.theme}
                        options={THEMES}
                        onChange={(val) => {
                          updatePref('theme', val);
                          if (val === 'studio-light' || val === 'studio-dark') {
                            updatePref('uiThemeStyle', 'studio');
                          }
                        }}
                      />
                    </label>
                    {prefs.theme === 'custom' && (
                      <label className="toggle-row">
                        <span>Custom Monet Seed Color</span>
                        <input
                          type="color"
                          value={prefs.customSeed || '#fa2d48'}
                          onChange={(e) => updatePref('customSeed', e.target.value)}
                          style={{ width: 44, height: 32, padding: 2, borderRadius: 10, cursor: 'pointer' }}
                        />
                      </label>
                    )}
                    <label className="toggle-row">
                      <span>Song Theme Sync (Monet Dynamic)</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.dynamicTheme} onChange={(e) => updatePref('dynamicTheme', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Pure Black (AMOLED)</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.pureBlack} onChange={(e) => updatePref('pureBlack', e.target.checked)} />
                    </label>
                    <div className="field-group">
                      <span>UI Visual Style</span>
                      <div className="style-card-grid">
                        {UI_THEME_STYLES.map((s) => (
                          <button
                            key={s.id}
                            type="button"
                            className={`style-option ${(prefs.uiThemeStyle || 'default') === s.id ? 'active' : ''}`}
                            onClick={() => {
                              updatePref('uiThemeStyle', s.id);
                              if (s.id === 'studio' && prefs.theme !== 'studio-light' && prefs.theme !== 'studio-dark') {
                                updatePref('theme', 'studio-light');
                              }
                            }}
                          >
                            <strong>{s.name}</strong>
                            <span>{s.desc}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                    <div className="field-group">
                      <span>Player Design Style</span>
                      <div className="style-card-grid">
                        {PLAYER_STYLES.map((s) => (
                          <button
                            key={s.id}
                            type="button"
                            className={`style-option ${prefs.playerStyle === s.id ? 'active' : ''}`}
                            onClick={() => updatePref('playerStyle', s.id)}
                          >
                            <strong>{s.name}</strong>
                            <span>{s.desc}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                    <label className="field-group">
                      <span>Player Background</span>
                      <StyledSelect
                        value={prefs.playerBg}
                        options={PLAYER_BGS}
                        onChange={(val) => updatePref('playerBg', val)}
                      />
                    </label>
                    <div className="field-group">
                      <span>Seekbar Style (SliderStyle)</span>
                      <div className="style-card-grid">
                        {SLIDER_STYLES.map((s) => (
                          <button
                            key={s.id}
                            type="button"
                            className={`style-option ${prefs.sliderStyle === s.id ? 'active' : ''}`}
                            onClick={() => updatePref('sliderStyle', s.id)}
                          >
                            <strong>{s.name}</strong>
                            <span>{s.desc}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                    <label className="field-group">
                      <span>Artwork Corner Radius ({prefs.cornerRadius}px)</span>
                      <input
                        type="range"
                        min="8"
                        max="40"
                        value={prefs.cornerRadius}
                        onChange={(e) => updatePref('cornerRadius', Number(e.target.value))}
                        className="native-slider"
                      />
                    </label>
                    <label className="field-group">
                      <span>Blur Radius ({prefs.blurRadius}px)</span>
                      <input
                        type="range"
                        min="0"
                        max="48"
                        value={prefs.blurRadius}
                        onChange={(e) => updatePref('blurRadius', Number(e.target.value))}
                        className="native-slider"
                      />
                    </label>
                    <label className="toggle-row">
                      <span>Disable Blur Effects</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.disableBlur} onChange={(e) => updatePref('disableBlur', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Liquid Glass Surfaces</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.liquidGlass} onChange={(e) => updatePref('liquidGlass', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Apple Cover Motion Animation</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.coverAnim} onChange={(e) => updatePref('coverAnim', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Show Home Category Chips</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.showHomeChips} onChange={(e) => updatePref('showHomeChips', e.target.checked)} />
                    </label>
                  </motion.div>
                )}

                {page === 'player' && (
                  <motion.div
                    key="settings-player"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <div className="field-group">
                      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
                        <span>Lock-Screen &amp; Background Permissions</span>
                        <button
                          type="button"
                          className="pill-btn compact-pill active"
                          onClick={() => requestBackgroundPermissions(false)}
                        >
                          {typeof Notification !== 'undefined' && Notification.permission === 'granted'
                            ? 'Permissions Granted'
                            : 'Allow Permissions'}
                        </button>
                      </div>
                      <span className="muted small">
                        Enables notification &amp; lock-screen media controls and persistent offline audio storage.
                      </span>
                    </div>
                    <label className="field-group">
                      <span>Audio Quality</span>
                      <StyledSelect
                        value={prefs.audioQuality}
                        options={AUDIO_QUALITIES}
                        onChange={(val) => { updatePref('audioQuality', val); toast(`Audio quality: ${val}`); }}
                      />
                    </label>
                    <label className="field-group">
                      <span>Playback Speed</span>
                      <StyledSelect
                        value={prefs.speed}
                        options={SPEEDS}
                        onChange={(val) => { updatePref('speed', Number(val)); toast(`Speed: ${val}x`); }}
                      />
                    </label>
                    <label className="field-group">
                      <span>Equalizer Preset</span>
                      <StyledSelect
                        value={prefs.eqPreset}
                        options={EQ_PRESETS}
                        onChange={(val) => { updatePref('eqPreset', val); toast(`EQ: ${val}`); }}
                      />
                    </label>
                    <label className="field-group">
                      <span>Audio Volume ({Math.round((prefs.audioVolume ?? 1) * 100)}%)</span>
                      <input
                        type="range"
                        min="0"
                        max="1"
                        step="0.05"
                        value={prefs.audioVolume ?? 1}
                        onChange={(e) => updatePref('audioVolume', Number(e.target.value))}
                        className="native-slider"
                      />
                    </label>
                    <label className="field-group">
                      <span>Crossfade</span>
                      <StyledSelect
                        value={prefs.crossfade}
                        options={CROSSFADES}
                        onChange={(val) => updatePref('crossfade', Number(val))}
                      />
                    </label>
                    <div className="field-group">
                      <span>
                        <Moon size={13} style={{ verticalAlign: 'middle', marginRight: 4 }} />
                        Sleep Timer {sleepMinutesLeft > 0 ? `(${sleepMinutesLeft}m left)` : sleepEndAt === -1 ? '(End of song)' : '(Off)'}
                      </span>
                      <div className="btn-row wrap">
                        {[5, 15, 30, 45, 60].map((m) => (
                          <button key={m} type="button" className="pill-btn compact-pill" onClick={() => startSleepTimer(m)}>{m}m</button>
                        ))}
                        <button type="button" className="pill-btn compact-pill" onClick={() => startSleepTimer(-1)}>End</button>
                        {sleepEndAt !== 0 && (
                          <button type="button" className="pill-btn compact-pill active" onClick={() => startSleepTimer(0)}>Off</button>
                        )}
                      </div>
                    </div>
                    <label className="toggle-row">
                      <span>Audio Normalization</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.normalizeAudio} onChange={(e) => updatePref('normalizeAudio', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Skip Silence</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.skipSilence} onChange={(e) => updatePref('skipSilence', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Persistent Queue</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.persistentQueue} onChange={(e) => updatePref('persistentQueue', e.target.checked)} />
                    </label>
                  </motion.div>
                )}

                {page === 'content' && (
                  <motion.div
                    key="settings-content"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <label className="toggle-row">
                      <span>Auto-detect Region by IP</span>
                      <input
                        type="checkbox"
                        checked={Boolean(prefs.autoRegion)}
                        onChange={(e) => {
                          const on = e.target.checked;
                          updatePref('autoRegion', on);
                          if (on) detectRegionByIp(false);
                        }}
                      />
                    </label>
                    <label className="field-group">
                      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
                        <span>Content Country / Region</span>
                        <button
                          type="button"
                          className="pill-btn compact-pill"
                          onClick={() => detectRegionByIp(false)}
                        >
                          Detect by IP
                        </button>
                      </div>
                      <StyledSelect
                        value={prefs.contentCountry}
                        options={COUNTRIES}
                        onChange={(val) => {
                          updatePref('autoRegion', false);
                          updatePref('contentCountry', val);
                          loadHomeFeed(homeChip);
                          toast(`Region set to ${val}`);
                        }}
                      />
                    </label>
                    <label className="field-group">
                      <span>Preferred Lyrics Provider</span>
                      <StyledSelect
                        value={prefs.lyricsProvider}
                        options={LYRICS_PROVIDERS}
                        onChange={(val) => updatePref('lyricsProvider', val)}
                      />
                    </label>
                    <label className="field-group">
                      <span>Lyrics Animation Style</span>
                      <StyledSelect
                        value={prefs.lyricsAnimStyle}
                        options={LYRICS_ANIM_STYLES}
                        onChange={(val) => updatePref('lyricsAnimStyle', val)}
                      />
                    </label>
                    <label className="field-group">
                      <span>Lyrics Font</span>
                      <StyledSelect
                        value={prefs.lyricsFont || 'default'}
                        options={LYRICS_FONTS.map((f) => ({ id: f.id, label: f.label }))}
                        onChange={(val) => updatePref('lyricsFont', val)}
                      />
                    </label>
                    <label className="field-group">
                      <span>Lyrics Font Size ({prefs.lyricsFontSize}px)</span>
                      <input
                        type="range"
                        min="16"
                        max="28"
                        value={prefs.lyricsFontSize}
                        onChange={(e) => updatePref('lyricsFontSize', Number(e.target.value))}
                        className="native-slider"
                      />
                    </label>
                    <label className="field-group">
                      <span>Lyrics Sync Offset ({Number(prefs.lyricsOffset).toFixed(1)}s)</span>
                      <input
                        type="range"
                        min="-5"
                        max="5"
                        step="0.2"
                        value={prefs.lyricsOffset}
                        onChange={(e) => updatePref('lyricsOffset', Number(e.target.value))}
                        className="native-slider"
                      />
                    </label>
                    <label className="toggle-row">
                      <span>Hide Explicit Songs</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.hideExplicit} onChange={(e) => updatePref('hideExplicit', e.target.checked)} />
                    </label>
                  </motion.div>
                )}

                {page === 'account' && (
                  <motion.div
                    key="settings-account"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="stack"
                  >
                    <div className="android-sgroup-card pad stack">
                      <div className="account-profile-row">
                        {accountAvatar ? (
                          <img src={accountAvatar} alt="" className="account-avatar-lg" />
                        ) : (
                          <div className="account-avatar-lg placeholder">
                            {(accountName?.trim()[0] || 'O').toUpperCase()}
                          </div>
                        )}
                        <div className="track-info">
                          <strong style={{ fontSize: '1.04rem' }}>{accountName || 'Not signed in'}</strong>
                          <div className="muted small">
                            {accountHandle || accountEmail || 'Sign in to YouTube Music or set up your profile'}
                          </div>
                        </div>
                        {(accountName || ytCookie || googleToken || spotifyToken) && (
                          <button type="button" className="icon-btn" title="Sign Out" onClick={signOut}>
                            <LogOut size={18} />
                          </button>
                        )}
                      </div>

                      <div className="btn-row wrap">
                        <button type="button" className="primary-btn" onClick={() => setLoginOpen(true)}>
                          <LogIn size={16} /> {accountName ? 'Switch Account' : 'Sign In with Google / Spotify'}
                        </button>
                        {(ytCookie || googleToken || spotifyToken) && (
                          <button
                            type="button"
                            className="secondary-btn compact"
                            disabled={syncing}
                            onClick={() => {
                              if (googleToken) syncGoogleLibrary(googleToken);
                              else if (spotifyToken) syncSpotifyLibrary(spotifyToken);
                              else if (ytCookie) syncYtPlaylists(ytCookie);
                              else setLoginOpen(true);
                            }}
                          >
                            <RefreshCw size={15} className={syncing ? 'spin' : ''} /> {syncing ? 'Syncing...' : 'Sync Library'}
                          </button>
                        )}
                        {(accountName || ytCookie || googleToken || spotifyToken) && (
                          <button type="button" className="secondary-btn compact" onClick={signOut}>
                            <LogOut size={14} /> Sign Out
                          </button>
                        )}
                      </div>
                      {syncError && (
                        <div className="muted small" style={{ color: 'var(--accent)' }}>
                          {syncError}
                        </div>
                      )}
                    </div>

                    <div className="android-sgroup-card pad stack">
                      <strong>Import Playlists by URL</strong>
                      <label className="field-group">
                        <span>YouTube Music Playlist URL</span>
                        <input type="url" placeholder="https://music.youtube.com/playlist?list=..." value={ytPlUrl} onChange={(e) => setYtPlUrl(e.target.value)} />
                      </label>
                      <button type="button" className="secondary-btn compact" onClick={() => importYtPlaylist(ytPlUrl)}>Import YT Playlist</button>
                      <label className="field-group">
                        <span>Spotify Playlist URL</span>
                        <input type="url" placeholder="https://open.spotify.com/playlist/..." value={spUrl} onChange={(e) => setSpUrl(e.target.value)} />
                      </label>
                      <button type="button" className="secondary-btn compact" onClick={() => importSpotify(spUrl)}>Import Spotify Playlist</button>
                    </div>
                  </motion.div>
                )}

                {page === 'privacy' && (
                  <motion.div
                    key="settings-privacy"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <label className="toggle-row">
                      <span>Pause Listen History</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.pauseHistory} onChange={(e) => updatePref('pauseHistory', e.target.checked)} />
                    </label>
                  </motion.div>
                )}

                {page === 'storage' && (
                  <motion.div
                    key="settings-storage"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <div className="muted small">History items: {recent.length} • Liked songs: {liked.length} • Playlists: {playlists.length}</div>
                    <button type="button" className="secondary-btn compact" onClick={clearHistory}>Clear Listen History</button>
                    <button type="button" className="primary-btn compact" onClick={hardRefreshApp} style={{ display: 'inline-flex', alignItems: 'center', gap: 8, justifyContent: 'center' }}>
                      <RefreshCw size={15} /> Hard Refresh &amp; Clear Cache / Downloads
                    </button>
                    <div className="muted small">
                      Unregisters old Service Worker, deletes cached app files, stream URLs, and downloaded songs, then loads the newest version from server.
                    </div>
                  </motion.div>
                )}

                {page === 'backup' && (
                  <motion.div
                    key="settings-backup"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <div className="btn-row wrap">
                      <button type="button" className="primary-btn compact" onClick={exportBackup}>Export Backup (.json)</button>
                      <label className="secondary-btn compact" style={{ cursor: 'pointer' }}>
                        Import Backup
                        <input type="file" accept="application/json" hidden onChange={handleImportBackup} />
                      </label>
                    </div>
                  </motion.div>
                )}

                {page === 'ai' && (
                  <motion.div
                    key="settings-ai"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <label className="field-group">
                      <span>AI Provider</span>
                      <StyledSelect
                        value={aiDraft.provider}
                        options={AI_PROVIDERS_LIST}
                        onChange={(p) => setAiDraft((d) => ({ ...d, provider: p, model: PROVIDERS[p]?.defaultModel || '' }))}
                      />
                    </label>
                    <label className="field-group">
                      <span>Model</span>
                      <input type="text" value={aiDraft.model || ''} onChange={(e) => setAiDraft((d) => ({ ...d, model: e.target.value }))} placeholder="gemini-3.1-flash-lite-preview" />
                    </label>
                    {models.length > 0 && (
                      <label className="field-group">
                        <span>Fetched Models</span>
                        <StyledSelect
                          value={aiDraft.model}
                          options={models}
                          onChange={(val) => setAiDraft((d) => ({ ...d, model: val }))}
                        />
                      </label>
                    )}
                    {aiDraft.provider !== 'pollinations' && aiDraft.provider !== 'opentune_mini' && (
                      <label className="field-group">
                        <span>API Key</span>
                        <input type="password" value={aiDraft.apiKey || ''} onChange={(e) => setAiDraft((d) => ({ ...d, apiKey: e.target.value }))} placeholder="Paste your free API key" />
                      </label>
                    )}
                    {aiDraft.provider === 'custom' && (
                      <label className="field-group">
                        <span>Custom Endpoint URL</span>
                        <input type="url" value={aiDraft.customEndpoint || ''} onChange={(e) => setAiDraft((d) => ({ ...d, customEndpoint: e.target.value }))} placeholder="https://api.example.com/v1/chat/completions" />
                      </label>
                    )}
                    <label className="field-group">
                      <span>Lyrics Translation Language</span>
                      <StyledSelect
                        value={aiDraft.translateLanguage}
                        options={TRANSLATE_LANGS}
                        onChange={(val) => setAiDraft((d) => ({ ...d, translateLanguage: val }))}
                      />
                    </label>
                    <label className="field-group">
                      <span>Voice Wake Phrase</span>
                      <input type="text" value={aiDraft.wakePhrase || ''} onChange={(e) => setAiDraft((d) => ({ ...d, wakePhrase: e.target.value }))} />
                    </label>
                    <div className="field-group" style={{ background: 'rgba(255,255,255,0.04)', padding: '10px 12px', borderRadius: 12 }}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 10 }}>
                        <div>
                          <div style={{ fontWeight: 600, fontSize: 13 }}>Train My Voice Wake Word</div>
                          <div style={{ fontSize: 11.5, opacity: 0.72 }}>Record your voice so wake-up recognizes your accent &amp; mic.</div>
                        </div>
                        <button
                          type="button"
                          className="btn-outline"
                          disabled={enrollingWake}
                          onClick={async () => {
                            setEnrollingWake(true);
                            setEnrollStatus(`Listening (3.5s) — say "${aiDraft.wakePhrase || 'hey opentune'}"...`);
                            const res = await enrollWakeSample();
                            if (res?.ok && res.heard?.length >= 3) {
                              const prev = Array.isArray(aiDraft.wakeAliases) ? aiDraft.wakeAliases : [];
                              const next = Array.from(new Set([...prev, res.heard.toLowerCase().trim()]));
                              setAiDraft((d) => ({ ...d, wakeAliases: next }));
                              saveAiConfig({ wakeAliases: next });
                              setEnrollStatus(`Added "${res.heard}" to your voice aliases!`);
                            } else {
                              setEnrollStatus(res?.error || 'Could not capture wake phrase.');
                            }
                            setEnrollingWake(false);
                          }}
                        >
                          {enrollingWake ? 'Listening...' : 'Record Voice'}
                        </button>
                      </div>
                      {enrollStatus && <div style={{ fontSize: 11.5, marginTop: 6, color: 'var(--accent)' }}>{enrollStatus}</div>}
                      {Array.isArray(aiDraft.wakeAliases) && aiDraft.wakeAliases.length > 0 && (
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 8 }}>
                          {aiDraft.wakeAliases.map((alias) => (
                            <button
                              key={alias}
                              type="button"
                              className="chip"
                              onClick={() => {
                                const next = aiDraft.wakeAliases.filter((a) => a !== alias);
                                setAiDraft((d) => ({ ...d, wakeAliases: next }));
                                saveAiConfig({ wakeAliases: next });
                              }}
                            >
                              {alias} ×
                            </button>
                          ))}
                        </div>
                      )}
                    </div>
                    <label className="toggle-row">
                      <span>Hands-free Wake Word ({wakeWordActive ? 'On' : 'Off'})</span>
                      <input type="checkbox" className="m3-switch" checked={wakeWordActive} onChange={toggleWakeWord} />
                    </label>
                    <label className="toggle-row">
                      <span>Voice Replies (Spoken TTS)</span>
                      <input
                        type="checkbox"
                        className="m3-switch"
                        checked={aiDraft.voiceReplies !== false}
                        onChange={(e) => {
                          const v = e.target.checked;
                          setAiDraft((d) => ({ ...d, voiceReplies: v }));
                          saveAiConfig({ voiceReplies: v });
                        }}
                      />
                    </label>
                    <label className="field-group">
                      <span>Offline Speech Language</span>
                      <StyledSelect
                        value={aiDraft.speechLanguage || 'auto'}
                        options={[
                          { id: 'auto', label: 'Auto (Hinglish Priority)' },
                          { id: 'en-in', label: 'Hinglish / English (India)' },
                          { id: 'en', label: 'English (US)' },
                          { id: 'hi', label: 'Hindi (हिन्दी)' },
                        ]}
                        onChange={(val) => setAiDraft((d) => ({ ...d, speechLanguage: val }))}
                      />
                    </label>
                    <div className="field-group">
                      <span>OpenTune Mini Model (Under 100 MB)</span>
                      <div
                        style={{
                          display: 'flex',
                          alignItems: 'center',
                          justifyContent: 'space-between',
                          gap: 10,
                          padding: '10px 12px',
                          borderRadius: 12,
                          background: 'rgba(255,255,255,0.05)',
                          border: '1px solid var(--border)',
                          marginTop: 4,
                        }}
                      >
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ fontWeight: 600, fontSize: '0.86rem' }}>
                            OpenTune Mini Neural LLM <span className="muted">(~90 MB • Under 100 MB)</span>
                          </div>
                          <div className="muted small">
                            {miniModelProgress > 0
                              ? `Downloading neural weights (${miniModelProgress}%)...`
                              : miniModelInstalled
                              ? 'SmolLM2-135M (4-bit) cached offline'
                              : 'Download real ~90 MB LLM for ChatGPT-style talking offline'}
                          </div>
                        </div>
                        <button
                          type="button"
                          className={miniModelInstalled ? 'secondary-btn compact' : 'primary-btn compact'}
                          disabled={miniModelProgress > 0}
                          onClick={() => (miniModelInstalled ? deleteMiniModel() : downloadMiniModel())}
                        >
                          {miniModelProgress > 0 ? `${miniModelProgress}%` : miniModelInstalled ? 'Delete' : 'Download'}
                        </button>
                      </div>
                    </div>
                    <div className="field-group">
                      <span>Offline Speech Packs (Vosk)</span>
                      <div className="stack" style={{ gap: 8, marginTop: 4 }}>
                        {SPEECH_PACKS.map((p) => {
                          const installed = installedSpeechPacks.includes(p.id);
                          const prog = speechDownload.packId === p.id ? speechDownload : null;
                          return (
                            <div
                              key={p.id}
                              style={{
                                display: 'flex',
                                alignItems: 'center',
                                justifyContent: 'space-between',
                                gap: 10,
                                padding: '8px 10px',
                                borderRadius: 12,
                                background: 'rgba(255,255,255,0.05)',
                                border: '1px solid var(--border)',
                              }}
                            >
                              <div style={{ flex: 1, minWidth: 0 }}>
                                <div style={{ fontWeight: 600, fontSize: '0.84rem' }}>
                                  {p.label} <span className="muted">({p.approxSizeMb} MB)</span>
                                </div>
                                <div className="muted small">
                                  {prog ? `${prog.status} (${prog.progress}%)` : installed ? 'Cached offline' : p.subtitle}
                                </div>
                              </div>
                              <button
                                type="button"
                                className={installed ? 'secondary-btn compact' : 'primary-btn compact'}
                                disabled={Boolean(prog)}
                                onClick={() => (installed ? deleteSpeechPack(p.id) : downloadSpeechPack(p))}
                              >
                                {prog ? `${prog.progress}%` : installed ? 'Delete' : 'Download'}
                              </button>
                            </div>
                          );
                        })}
                      </div>
                    </div>
                    <label className="field-group">
                      <span>Microphone Input</span>
                      <StyledSelect
                        value={micId}
                        options={[
                          { id: '', label: 'Auto (System Default)' },
                          ...mics.map((m, i) => ({ id: m.deviceId, label: m.label || `Microphone ${i + 1}` })),
                        ]}
                        onChange={(val) => { setMicId(val); localStorage.setItem(STORAGE_KEYS.micId, val || ''); }}
                      />
                    </label>
                    <div className="btn-row wrap">
                      <button
                        type="button"
                        className="secondary-btn compact"
                        onClick={async () => {
                          setAiStatus('Fetching models...');
                          try {
                            const list = await fetchAiModels(aiDraft);
                            setModels(list);
                            if (list[0]) setAiDraft((d) => ({ ...d, model: list[0].id }));
                            setAiStatus(`Loaded ${list.length} models`);
                          } catch (e) { setAiStatus(`Fetch failed: ${e.message}`); }
                        }}
                      >
                        Fetch Models
                      </button>
                      <button
                        type="button"
                        className="secondary-btn compact"
                        onClick={async () => {
                          setAiStatus('Testing...');
                          try {
                            const r = await callAi(aiDraft, [{ role: 'user', content: 'Reply with just: OK' }], 0);
                            setAiStatus(`Connected! Reply: ${r.slice(0, 40)}`);
                          } catch (e) { setAiStatus(`Failed: ${e.message}`); }
                        }}
                      >
                        Test Connection
                      </button>
                      <button
                        type="button"
                        className="primary-btn compact"
                        onClick={() => { saveAiConfig({ ...aiDraft, wakePhrase: (aiDraft.wakePhrase || 'hey opentune').trim().toLowerCase() }); toast('AI settings saved'); }}
                      >
                        Save AI
                      </button>
                    </div>
                    {aiStatus && <div className="muted small">{aiStatus}</div>}
                    <div className="btn-row wrap">
                      <a className="pill-btn" href="https://console.groq.com/keys" target="_blank" rel="noopener noreferrer">Free Groq Key</a>
                      <a className="pill-btn" href="https://aistudio.google.com/apikey" target="_blank" rel="noopener noreferrer">Free Gemini Key</a>
                      <a className="pill-btn" href="https://openrouter.ai/keys" target="_blank" rel="noopener noreferrer">Free OpenRouter Key</a>
                    </div>
                  </motion.div>
                )}

                {page === 'experimental' && (
                  <motion.div
                    key="settings-exp"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <label className="toggle-row">
                      <span>Show Codec Badge on Player</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.showCodecOnPlayer} onChange={(e) => updatePref('showCodecOnPlayer', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Seek Extra Seconds (10s Skip)</span>
                      <input type="checkbox" className="m3-switch" checked={prefs.seekExtraSeconds} onChange={(e) => updatePref('seekExtraSeconds', e.target.checked)} />
                    </label>
                  </motion.div>
                )}

                {page === 'updates' && (
                  <motion.div
                    key="settings-updates"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <strong>OpenTune Web v3.1.28</strong>
                    <span className="muted small">Up to date • React + Framer Motion + Full YouTube Audio + Monet Dynamic Theme</span>
                  </motion.div>
                )}

                {page === 'about' && (
                  <motion.div
                    key="settings-about"
                    initial={{ opacity: 0, x: 20 }}
                    animate={{ opacity: 1, x: 0 }}
                    exit={{ opacity: 0, x: 20 }}
                    transition={{ duration: 0.16 }}
                    className="android-sgroup-card pad stack"
                  >
                    <strong>OpenTune</strong>
                    <span className="muted small">Version 3.1.28</span>
                    <span className="muted small">Built with React, Framer Motion, Material 3 Expressive styling, and multi-provider synced lyrics.</span>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
