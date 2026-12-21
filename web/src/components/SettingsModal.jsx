import React, { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  ArrowLeft,
  ChevronRight,
  CloudUpload,
  Database,
  ExternalLink,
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
  LYRICS_PROVIDERS,
  PLAYER_BGS,
  PLAYER_STYLES,
  PROVIDERS,
  SLIDER_STYLES,
  STORAGE_KEYS,
  THEMES,
} from '../lib/constants';
import { callAi, fetchAiModels } from '../lib/ai';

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

export default function SettingsModal() {
  const {
    settingsOpen,
    setSettingsOpen,
    prefs,
    updatePref,
    aiConfig,
    saveAiConfig,
    accountName,
    accountEmail,
    accountHandle,
    accountAvatar,
    ytCookie,
    saveAccount,
    loginWithCookie,
    signOut,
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
    toast,
  } = usePlayer();

  const [page, setPage] = useState('main');
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState('');

  const [nameInput, setNameInput] = useState(accountName);
  const [cookieInput, setCookieInput] = useState('');
  const [ytPlUrl, setYtPlUrl] = useState('');
  const [spUrl, setSpUrl] = useState('');

  const [aiDraft, setAiDraft] = useState(aiConfig);
  const [models, setModels] = useState([]);
  const [aiStatus, setAiStatus] = useState('');
  const [mics, setMics] = useState([]);
  const [micId, setMicId] = useState(() => localStorage.getItem(STORAGE_KEYS.micId) || '');

  useEffect(() => {
    if (!settingsOpen) return;
    setPage('main');
    setSearching(false);
    setQuery('');
    setNameInput(accountName);
    setAiDraft(aiConfig);
    navigator.mediaDevices?.enumerateDevices?.().then((devs) => {
      setMics(devs.filter((d) => d.kind === 'audioinput'));
    }).catch(() => {});
  }, [settingsOpen, accountName, aiConfig]);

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
          keywords: 'theme palette player design style seekbar slider liquid glass blur corner radius',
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
          subtitle: `Audio quality • ${prefs.speed}x • EQ: ${prefs.eqPreset}`,
          keywords: 'audio quality speed playback equalizer sleep timer skip silence',
        },
        {
          id: 'content',
          Icon: Globe,
          title: 'Content',
          subtitle: `Default content language (${prefs.contentCountry}) & Lyrics`,
          keywords: 'content language country explicit video lyrics lrclib netease kugou animation',
        },
        {
          id: 'account',
          Icon: User,
          title: 'Account & Sync',
          subtitle: accountName ? `Signed in as ${accountName}` : ytCookie ? 'Synced via cookie' : 'YouTube Music & Spotify',
          keywords: 'account login cookie youtube music spotify import sync',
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
          Icon: Sparkles,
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
                    {/* Quick Actions Row matching Android SettingsQuickActions */}
                    {!q && (
                      <div className="settings-quick-row">
                        <button type="button" className="squick-btn" onClick={() => setPage('account')}>
                          <User size={18} /><span>Account</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('appearance')}>
                          <Palette size={18} /><span>Theme</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('player')}>
                          <Play size={18} /><span>Player</span>
                        </button>
                        <button type="button" className="squick-btn" onClick={() => setPage('backup')}>
                          <CloudUpload size={18} /><span>Backup</span>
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
                      <select value={prefs.theme} onChange={(e) => updatePref('theme', e.target.value)}>
                        {THEMES.map((t) => <option key={t.id} value={t.id}>{t.label}</option>)}
                      </select>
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
                      <input type="checkbox" checked={prefs.dynamicTheme} onChange={(e) => updatePref('dynamicTheme', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Pure Black (AMOLED)</span>
                      <input type="checkbox" checked={prefs.pureBlack} onChange={(e) => updatePref('pureBlack', e.target.checked)} />
                    </label>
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
                      <select value={prefs.playerBg} onChange={(e) => updatePref('playerBg', e.target.value)}>
                        {PLAYER_BGS.map((b) => <option key={b.id} value={b.id}>{b.label}</option>)}
                      </select>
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
                      <input type="checkbox" checked={prefs.disableBlur} onChange={(e) => updatePref('disableBlur', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Liquid Glass Surfaces</span>
                      <input type="checkbox" checked={prefs.liquidGlass} onChange={(e) => updatePref('liquidGlass', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Apple Cover Motion Animation</span>
                      <input type="checkbox" checked={prefs.coverAnim} onChange={(e) => updatePref('coverAnim', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Show Home Category Chips</span>
                      <input type="checkbox" checked={prefs.showHomeChips} onChange={(e) => updatePref('showHomeChips', e.target.checked)} />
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
                    <label className="field-group">
                      <span>Audio Quality</span>
                      <select value={prefs.audioQuality} onChange={(e) => updatePref('audioQuality', e.target.value)}>
                        <option value="auto">Auto (Best Available)</option>
                        <option value="high">High (Opus / 256kbps+)</option>
                        <option value="low">Low (Data Saver)</option>
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Playback Speed</span>
                      <select value={String(prefs.speed)} onChange={(e) => { updatePref('speed', Number(e.target.value)); toast(`Speed: ${e.target.value}x`); }}>
                        <option value="0.5">0.5x</option>
                        <option value="0.75">0.75x</option>
                        <option value="1">1.0x (Normal)</option>
                        <option value="1.25">1.25x</option>
                        <option value="1.5">1.5x</option>
                        <option value="2">2.0x</option>
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Equalizer Preset</span>
                      <select value={prefs.eqPreset} onChange={(e) => { updatePref('eqPreset', e.target.value); toast(`EQ: ${e.target.value}`); }}>
                        {EQ_PRESETS.map((eq) => <option key={eq.id} value={eq.id}>{eq.label}</option>)}
                      </select>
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
                      <span>Persistent Queue</span>
                      <input type="checkbox" checked={prefs.persistentQueue} onChange={(e) => updatePref('persistentQueue', e.target.checked)} />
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
                    <label className="field-group">
                      <span>Content Country</span>
                      <select value={prefs.contentCountry} onChange={(e) => updatePref('contentCountry', e.target.value)}>
                        {COUNTRIES.map((c) => <option key={c.id} value={c.id}>{c.label}</option>)}
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Preferred Lyrics Provider</span>
                      <select value={prefs.lyricsProvider} onChange={(e) => updatePref('lyricsProvider', e.target.value)}>
                        {LYRICS_PROVIDERS.map((lp) => <option key={lp.id} value={lp.id}>{lp.label}</option>)}
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Lyrics Animation Style</span>
                      <select value={prefs.lyricsAnimStyle} onChange={(e) => updatePref('lyricsAnimStyle', e.target.value)}>
                        {LYRICS_ANIM_STYLES.map((a) => <option key={a.id} value={a.id}>{a.label}</option>)}
                      </select>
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
                      <input type="checkbox" checked={prefs.hideExplicit} onChange={(e) => updatePref('hideExplicit', e.target.checked)} />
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
                    {/* Profile Card */}
                    <div className="android-sgroup-card pad">
                      <div className="account-profile-row">
                        {accountAvatar ? (
                          <img src={accountAvatar} alt="" className="account-avatar-lg" />
                        ) : (
                          <div className="account-avatar-lg placeholder">
                            {(accountName?.trim()[0] || 'O').toUpperCase()}
                          </div>
                        )}
                        <div className="track-info">
                          <strong style={{ fontSize: '1.04rem' }}>{accountName || 'Guest Account'}</strong>
                          <div className="muted small">
                            {accountHandle || accountEmail || (ytCookie ? 'YouTube Music connected' : 'Sign in to sync your YouTube Music library')}
                          </div>
                        </div>
                        {(accountName || ytCookie) && (
                          <button
                            type="button"
                            className="icon-btn"
                            title="Sign Out"
                            onClick={() => { signOut(); setNameInput(''); setCookieInput(''); }}
                          >
                            <LogOut size={18} />
                          </button>
                        )}
                      </div>
                    </div>

                    {/* Google / YouTube Music Login */}
                    <div className="android-sgroup-card pad stack">
                      <strong>Sign in with YouTube Music</strong>
                      <span className="muted small">
                        1. Open Google / YouTube Music sign-in, then copy your cookie (or cURL header) and paste below to verify &amp; sync your real account.
                      </span>
                      <a
                        className="secondary-btn compact"
                        href="https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com"
                        target="_blank"
                        rel="noopener noreferrer"
                      >
                        <ExternalLink size={15} /> Open Google Sign-In (YouTube Music)
                      </a>
                      <label className="field-group">
                        <span>YouTube Music Cookie / cURL Header</span>
                        <textarea
                          rows={2}
                          placeholder="Paste SAPISID / cookie string or full cURL header..."
                          value={cookieInput}
                          onChange={(e) => setCookieInput(e.target.value)}
                        />
                      </label>
                      <div className="btn-row wrap">
                        <button
                          type="button"
                          className="primary-btn compact"
                          onClick={async () => {
                            const r = await loginWithCookie(cookieInput);
                            if (r?.ok) {
                              setCookieInput('');
                              syncYtPlaylists(r.data?.cookie || '');
                            }
                          }}
                        >
                          <LogIn size={15} /> Sign In &amp; Sync
                        </button>
                        {ytCookie && (
                          <button type="button" className="secondary-btn compact" onClick={() => syncYtPlaylists(ytCookie)}>
                            <RefreshCw size={15} /> Sync Library
                          </button>
                        )}
                      </div>
                    </div>

                    {/* Quick Local Profile */}
                    <div className="android-sgroup-card pad stack">
                      <strong>Local Profile</strong>
                      <label className="field-group">
                        <span>Display Name</span>
                        <input type="text" placeholder="Your name" value={nameInput} onChange={(e) => setNameInput(e.target.value)} />
                      </label>
                      <button
                        type="button"
                        className="secondary-btn compact"
                        onClick={() => nameInput.trim() ? saveAccount(nameInput.trim(), cookieInput.trim()) : toast('Enter a display name')}
                      >
                        Save Profile Name
                      </button>
                    </div>

                    {/* Playlist URL Imports */}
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
                      <input type="checkbox" checked={prefs.pauseHistory} onChange={(e) => updatePref('pauseHistory', e.target.checked)} />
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
                      <select
                        value={aiDraft.provider}
                        onChange={(e) => {
                          const p = e.target.value;
                          setAiDraft((d) => ({ ...d, provider: p, model: PROVIDERS[p]?.defaultModel || '' }));
                        }}
                      >
                        <option value="pollinations">Pollinations AI (Free • No Key)</option>
                        <option value="gemini">Google Gemini (Free Tier)</option>
                        <option value="groq">Groq (Free Tier • Fast)</option>
                        <option value="openrouter">OpenRouter (Free Models)</option>
                        <option value="custom">Custom OpenAI Endpoint</option>
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Model</span>
                      <input type="text" value={aiDraft.model || ''} onChange={(e) => setAiDraft((d) => ({ ...d, model: e.target.value }))} placeholder="gemini-3.1-flash-lite-preview" />
                    </label>
                    {models.length > 0 && (
                      <label className="field-group">
                        <span>Fetched Models</span>
                        <select value={aiDraft.model} onChange={(e) => setAiDraft((d) => ({ ...d, model: e.target.value }))}>
                          {models.map((m) => <option key={m.id} value={m.id}>{m.label}</option>)}
                        </select>
                      </label>
                    )}
                    {aiDraft.provider !== 'pollinations' && (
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
                      <select value={aiDraft.translateLanguage} onChange={(e) => setAiDraft((d) => ({ ...d, translateLanguage: e.target.value }))}>
                        <option value="English">English</option>
                        <option value="Hindi">Hindi</option>
                        <option value="Hinglish">Hinglish</option>
                        <option value="Spanish">Spanish</option>
                        <option value="Japanese">Japanese</option>
                        <option value="Korean">Korean</option>
                      </select>
                    </label>
                    <label className="field-group">
                      <span>Voice Wake Phrase</span>
                      <input type="text" value={aiDraft.wakePhrase || ''} onChange={(e) => setAiDraft((d) => ({ ...d, wakePhrase: e.target.value }))} />
                    </label>
                    <label className="field-group">
                      <span>Microphone Input</span>
                      <select value={micId} onChange={(e) => { setMicId(e.target.value); localStorage.setItem(STORAGE_KEYS.micId, e.target.value || ''); }}>
                        <option value="">Auto (System Default)</option>
                        {mics.map((m, i) => <option key={m.deviceId} value={m.deviceId}>{m.label || `Microphone ${i + 1}`}</option>)}
                      </select>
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
                      <input type="checkbox" checked={prefs.showCodecOnPlayer} onChange={(e) => updatePref('showCodecOnPlayer', e.target.checked)} />
                    </label>
                    <label className="toggle-row">
                      <span>Seek Extra Seconds (10s Skip)</span>
                      <input type="checkbox" checked={prefs.seekExtraSeconds} onChange={(e) => updatePref('seekExtraSeconds', e.target.checked)} />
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
                    <span className="muted small">Up to date • React + Framer Motion + Full YouTube Audio + Parallel Synced Lyrics</span>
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
