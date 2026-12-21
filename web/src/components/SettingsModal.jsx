import React, { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  CloudUpload,
  Info,
  Palette,
  Play,
  Search,
  Shield,
  Sparkles,
  User,
} from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import {
  LYRICS_PROVIDERS,
  PLAYER_BGS,
  PLAYER_STYLES,
  PROVIDERS,
  SLIDER_STYLES,
  STORAGE_KEYS,
  THEMES,
} from '../lib/constants';
import { callAi, fetchAiModels } from '../lib/ai';

export default function SettingsModal() {
  const {
    settingsOpen,
    setSettingsOpen,
    prefs,
    updatePref,
    aiConfig,
    saveAiConfig,
    accountName,
    ytCookie,
    saveAccount,
    signOut,
    syncYtPlaylists,
    importYtPlaylist,
    importSpotify,
    liked,
    playlists,
    recent,
    clearHistory,
    restoreBackup,
    toast,
  } = usePlayer();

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
    setNameInput(accountName);
    setAiDraft(aiConfig);
    navigator.mediaDevices?.enumerateDevices?.().then((devs) => {
      setMics(devs.filter((d) => d.kind === 'audioinput'));
    }).catch(() => {});
  }, [settingsOpen, accountName, aiConfig]);

  const q = query.trim().toLowerCase();
  const match = (text) => !q || text.toLowerCase().includes(q);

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

  return (
    <AnimatePresence>
      {settingsOpen && (
        <motion.div
          className="sheet-backdrop"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          onClick={(e) => { if (e.target === e.currentTarget) setSettingsOpen(false); }}
        >
          <motion.div
            className="sheet-card settings-sheet-card"
            initial={{ y: '100%' }}
            animate={{ y: 0 }}
            exit={{ y: '100%' }}
            transition={{ type: 'spring', stiffness: 340, damping: 32 }}
          >
            <div className="sheet-head">
              <h3>Settings</h3>
              <button type="button" className="pill-btn" onClick={() => setSettingsOpen(false)}>Done</button>
            </div>

            <div className="search-bar compact-search">
              <Search size={18} className="muted" />
              <input
                type="search"
                placeholder="Search settings..."
                value={query}
                onChange={(e) => setQuery(e.target.value)}
              />
            </div>

            <div className="settings-scroll">
              {match('appearance theme palette player design style background seekbar slider corner radius cover motion liquid glass') && (
                <>
                  <div className="settings-group-label">USER INTERFACE</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-pink"><Palette size={20} /></span>
                      <div className="settings-row-text">
                        <strong>Appearance</strong>
                        <span className="muted small">Theme, player style, seekbar &amp; glass</span>
                      </div>
                    </div>
                    <div className="settings-inner stack">
                      <label className="field-group">
                        <span>Theme Palette</span>
                        <select value={prefs.theme} onChange={(e) => updatePref('theme', e.target.value)}>
                          {THEMES.map((t) => <option key={t.id} value={t.id}>{t.label}</option>)}
                        </select>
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

                      <label className="toggle-row">
                        <span>Apple Cover Motion Animation</span>
                        <input type="checkbox" checked={prefs.coverAnim} onChange={(e) => updatePref('coverAnim', e.target.checked)} />
                      </label>
                      <label className="toggle-row">
                        <span>Liquid Glass Blur Surfaces</span>
                        <input type="checkbox" checked={prefs.liquidGlass} onChange={(e) => updatePref('liquidGlass', e.target.checked)} />
                      </label>
                    </div>
                  </div>
                </>
              )}

              {match('player audio speed lyrics provider lrclib netease kugou offset') && (
                <>
                  <div className="settings-group-label">PLAYER &amp; CONTENT</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-amber"><Play size={20} fill="currentColor" /></span>
                      <div className="settings-row-text">
                        <strong>Player and audio</strong>
                        <span className="muted small">Speed, lyrics providers &amp; sync offset</span>
                      </div>
                    </div>
                    <div className="settings-inner stack">
                      <label className="field-group">
                        <span>Playback Speed</span>
                        <select value={String(prefs.speed)} onChange={(e) => { updatePref('speed', Number(e.target.value)); toast(`Speed: ${e.target.value}x`); }}>
                          <option value="0.75">0.75x</option>
                          <option value="1">1.0x (Normal)</option>
                          <option value="1.25">1.25x</option>
                          <option value="1.5">1.5x</option>
                          <option value="2">2.0x</option>
                        </select>
                      </label>
                      <label className="field-group">
                        <span>Preferred Lyrics Provider</span>
                        <select value={prefs.lyricsProvider} onChange={(e) => updatePref('lyricsProvider', e.target.value)}>
                          {LYRICS_PROVIDERS.map((lp) => <option key={lp.id} value={lp.id}>{lp.label}</option>)}
                        </select>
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
                    </div>
                  </div>
                </>
              )}

              {match('account sync youtube music cookie spotify playlist import sign out') && (
                <>
                  <div className="settings-group-label">ACCOUNT &amp; SYNC</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-teal"><User size={20} /></span>
                      <div className="settings-row-text">
                        <strong>Account &amp; Playlists</strong>
                        <span className="muted small">
                          {accountName ? `Signed in: ${accountName}` : ytCookie ? 'Synced via Cookie' : 'Guest'}
                        </span>
                      </div>
                    </div>
                    <div className="settings-inner stack">
                      <label className="field-group">
                        <span>Display Name</span>
                        <input type="text" placeholder="Your name" value={nameInput} onChange={(e) => setNameInput(e.target.value)} />
                      </label>
                      <label className="field-group">
                        <span>YouTube Music Cookie (Optional Sync)</span>
                        <input type="password" placeholder="Paste cookie to sync YT Music playlists" value={cookieInput} onChange={(e) => setCookieInput(e.target.value)} />
                      </label>
                      <div className="btn-row wrap">
                        <button type="button" className="primary-btn compact" onClick={() => saveAccount(nameInput.trim(), cookieInput.trim())}>Save Account</button>
                        <button type="button" className="secondary-btn compact" onClick={() => syncYtPlaylists(cookieInput.trim())}>Sync YT Playlists</button>
                        <button type="button" className="secondary-btn compact" onClick={() => { signOut(); setNameInput(''); setCookieInput(''); }}>Sign Out</button>
                      </div>
                      <label className="field-group">
                        <span>Import YouTube Music Playlist URL</span>
                        <input type="url" placeholder="https://music.youtube.com/playlist?list=..." value={ytPlUrl} onChange={(e) => setYtPlUrl(e.target.value)} />
                      </label>
                      <button type="button" className="secondary-btn compact" onClick={() => importYtPlaylist(ytPlUrl)}>Import YT Playlist</button>
                      <label className="field-group">
                        <span>Import Spotify Playlist URL</span>
                        <input type="url" placeholder="https://open.spotify.com/playlist/..." value={spUrl} onChange={(e) => setSpUrl(e.target.value)} />
                      </label>
                      <button type="button" className="secondary-btn compact" onClick={() => importSpotify(spUrl)}>Import Spotify Playlist</button>
                    </div>
                  </div>
                </>
              )}

              {match('privacy security pause listen history') && (
                <>
                  <div className="settings-group-label">PRIVACY &amp; SECURITY</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-purple"><Shield size={20} /></span>
                      <div className="settings-row-text">
                        <strong>Privacy</strong>
                        <span className="muted small">Pause listen history</span>
                      </div>
                    </div>
                    <div className="settings-inner">
                      <label className="toggle-row">
                        <span>Pause Listen History</span>
                        <input type="checkbox" checked={prefs.pauseHistory} onChange={(e) => updatePref('pauseHistory', e.target.checked)} />
                      </label>
                    </div>
                  </div>
                </>
              )}

              {match('ai integrations pollinations gemini groq openrouter voice wake microphone model key') && (
                <>
                  <div className="settings-group-label">INTEGRATIONS &amp; AI</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-blue"><Sparkles size={20} /></span>
                      <div className="settings-row-text">
                        <strong>OpenTune AI &amp; Voice</strong>
                        <span className="muted small">Free cloud or bring your API key</span>
                      </div>
                    </div>
                    <div className="settings-inner stack">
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
                        <select
                          value={micId}
                          onChange={(e) => {
                            setMicId(e.target.value);
                            localStorage.setItem(STORAGE_KEYS.micId, e.target.value || '');
                          }}
                        >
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
                            } catch (e) {
                              setAiStatus(`Fetch failed: ${e.message}`);
                            }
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
                            } catch (e) {
                              setAiStatus(`Failed: ${e.message}`);
                            }
                          }}
                        >
                          Test Connection
                        </button>
                        <button
                          type="button"
                          className="primary-btn compact"
                          onClick={() => {
                            saveAiConfig({ ...aiDraft, wakePhrase: (aiDraft.wakePhrase || 'hey opentune').trim().toLowerCase() });
                            toast('AI settings saved');
                          }}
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
                    </div>
                  </div>
                </>
              )}

              {match('storage backup restore export import json clear history') && (
                <>
                  <div className="settings-group-label">STORAGE &amp; DATA</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-green"><CloudUpload size={20} /></span>
                      <div className="settings-row-text">
                        <strong>Backup and restore</strong>
                        <span className="muted small">Export or restore your library &amp; settings</span>
                      </div>
                    </div>
                    <div className="settings-inner btn-row wrap">
                      <button type="button" className="secondary-btn compact" onClick={exportBackup}>Export (.json)</button>
                      <label className="secondary-btn compact" style={{ cursor: 'pointer' }}>
                        Import Backup
                        <input type="file" accept="application/json" hidden onChange={handleImportBackup} />
                      </label>
                      <button type="button" className="secondary-btn compact" onClick={clearHistory}>Clear History</button>
                    </div>
                  </div>
                </>
              )}

              {match('system about opentune version') && (
                <>
                  <div className="settings-group-label">SYSTEM &amp; ABOUT</div>
                  <div className="settings-group-card">
                    <div className="settings-row-head">
                      <span className="settings-icon-tile c-slate"><Info size={20} /></span>
                      <div className="settings-row-text">
                        <strong>OpenTune Web</strong>
                        <span className="muted small">v3.1.28 • React + Framer Motion + Synced Lyrics</span>
                      </div>
                    </div>
                  </div>
                </>
              )}
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
