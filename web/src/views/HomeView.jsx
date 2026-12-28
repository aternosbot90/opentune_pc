import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Download, Play, Plus, Volume2 } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { HOME_CHIPS, STORAGE_KEYS } from '../lib/constants';
import { fmtTime } from '../lib/media';
import { getTrackMenuProps } from '../lib/trackMenuProps';
import ArtImage from '../components/ArtImage';
import PlaylistCollage from '../components/PlaylistCollage';

export default function HomeView() {
  const {
    homeFeed,
    homeLoading,
    homeChip,
    loadHomeFeed,
    recent,
    liked,
    playlists,
    offlineTracks,
    online,
    offlineMode,
    prefs,
    currentTrack,
    isPlaying,
    playTrack,
    downloadTrack,
    openTrackMenu,
    openCreatePlaylist,
    setActiveView,
    setActivePlaylistId,
    setSettingsOpen,
  } = usePlayer();

  const isIos = /iphone|ipad|ipod/i.test(navigator.userAgent);
  const isStandalone = window.navigator.standalone === true || window.matchMedia('(display-mode: standalone)').matches;
  const [showIosBanner, setShowIosBanner] = useState(
    () => isIos && !isStandalone && !localStorage.getItem(STORAGE_KEYS.installDismissed)
  );

  const heroItems = homeFeed.slice(0, 6);
  const sdItems = (recent.length >= 6 ? [...recent, ...homeFeed] : homeFeed)
    .filter((t, i, arr) => arr.findIndex((x) => x.id === t.id) === i)
    .slice(0, 12);
  const keepItems = recent.length ? recent.slice(0, 10) : homeFeed.slice(6, 16);
  const trendItems = homeFeed.slice(0, 12);
  const isStudio = prefs.uiThemeStyle === 'studio' || prefs.theme === 'studio-light' || prefs.theme === 'studio-dark';

  return (
    <div className="view-stack">
      {isStudio && (
        <div className="studio-hero-header">
          <div className="studio-hero-title-row">
            <h1 className="studio-wordmark">
              STUDI<span className="studio-vinyl-o" aria-hidden="true"><span /></span>
            </h1>
            <button
              type="button"
              className="studio-new-pill"
              onClick={() => openCreatePlaylist([])}
            >
              <Plus size={14} /> New
            </button>
          </div>
          <div className="studio-kpi-row">
            <div className="studio-kpi" onClick={() => setActiveView('library')}>
              <span className="studio-kpi-num">{liked.length}</span>
              <span className="studio-kpi-label">liked <span className="studio-kpi-badge green">+{Math.min(9, liked.length)}</span></span>
            </div>
            <div className="studio-kpi" onClick={() => setActiveView('library')}>
              <span className="studio-kpi-num">{playlists.length}</span>
              <span className="studio-kpi-label">playlists <span className="studio-kpi-badge orange">{homeFeed.length}</span></span>
            </div>
            <div className="studio-kpi" onClick={() => setActiveView('library')}>
              <span className="studio-kpi-num">{offlineTracks.length}</span>
              <span className="studio-kpi-label">offline</span>
            </div>
          </div>
        </div>
      )}
      {(offlineMode || !online) && (
        <div className="glass-card pad stack">
          <div className="section-head">
            <div>
              <strong>Offline Mode</strong>
              <div className="muted small">{offlineTracks.length} downloaded songs available without internet</div>
            </div>
            {offlineTracks.length > 0 && (
              <button
                type="button"
                className="primary-btn compact"
                onClick={() => playTrack(offlineTracks[0], offlineTracks, 0)}
              >
                <Play size={14} fill="currentColor" /> Play Offline
              </button>
            )}
          </div>
          {offlineTracks.length > 0 && (
            <div className="track-list">
              {offlineTracks.slice(0, 8).map((t, i) => (
                <div key={`home-off-${t.id}`} className="track-row" onClick={() => playTrack(t, offlineTracks, i)}>
                  <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                  <div className="track-info">
                    <div className="track-title">{t.title}</div>
                    <div className="track-sub">{t.artist || 'Cached offline'}</div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}
      {prefs.showHomeChips && (
        <div className="chip-strip">
          {HOME_CHIPS.map((c) => {
            const active = homeChip === c.query;
            return (
              <button
                key={c.label}
                type="button"
                className={`mood-chip ${active ? 'active' : ''}`}
                onClick={() => loadHomeFeed(c.query)}
              >
                {active && (
                  <motion.span
                    layoutId="homeChipBg"
                    className="chip-bg"
                    transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                  />
                )}
                <span className="chip-label">{c.label}</span>
              </button>
            );
          })}
        </div>
      )}

      {showIosBanner && (
        <div className="glass-card install-banner">
          <div>
            <strong>Install OpenTune on iPhone / iPad</strong>
            <p className="muted">Tap Share, then Add to Home Screen for full-screen app mode.</p>
          </div>
          <button
            type="button"
            className="pill-btn"
            onClick={() => { localStorage.setItem(STORAGE_KEYS.installDismissed, '1'); setShowIosBanner(false); }}
          >
            Got it
          </button>
        </div>
      )}

      {/* Hero Carousel */}
      <div className="hero-strip">
        {heroItems.length > 0 ? heroItems.map((t, i) => {
          const active = currentTrack?.id === t.id && isPlaying;
          return (
            <motion.div
              key={t.id}
              className="hero-slide"
              whileTap={{ scale: 0.97 }}
              {...getTrackMenuProps(t, openTrackMenu)}
              onClick={() => playTrack(t, homeFeed, i)}
            >
              <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} loading="eager" />
              {active && (
                <span className="hero-playing-pill">
                  <Volume2 size={16} />
                </span>
              )}
              <div className="hero-slide-overlay">
                <div className="hero-slide-title">{t.title}</div>
                <div className="hero-slide-artist">{t.artist || ''}</div>
              </div>
            </motion.div>
          );
        }) : (
          <div className="muted small" style={{ padding: '12px 0' }}>
            {homeLoading ? 'Loading featured songs...' : 'Tap Refresh to load songs.'}
          </div>
        )}
      </div>

      {/* Keep Listening (right below Hero Carousel, matching Android Home) */}
      <div className="section-head">
        <h2>Keep listening</h2>
        <button type="button" className="link-btn" onClick={() => setActiveView('history')}>See all</button>
      </div>
      <div className="keep-listening-row">
        {keepItems.length > 0 ? keepItems.map((t, i) => (
          <motion.div
            key={`kp-${t.id}`}
            className="pick-card"
            whileTap={{ scale: 0.96 }}
            {...getTrackMenuProps(t, openTrackMenu)}
            onClick={() => playTrack(t, keepItems, i)}
          >
            <div className="pick-art-wrap">
              <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
              <span className="pick-play-badge"><Play size={14} fill="currentColor" style={{ marginLeft: 1 }} /></span>
            </div>
            <div className="pick-title">{t.title}</div>
            <div className="pick-artist">{t.artist || ''}</div>
          </motion.div>
        )) : <div className="muted small">Play a song to build your listening shelf.</div>}
      </div>

      {/* Speed Dial */}
      <div className="section-head">
        <h2>Speed dial</h2>
        <button type="button" className="link-btn" onClick={() => loadHomeFeed(homeChip)}>
          {homeLoading ? 'Loading...' : 'Refresh'}
        </button>
      </div>
      <div className="speed-dial-grid">
        {sdItems.length > 0 ? sdItems.map((t, i) => (
          <motion.div
            key={`sd-${t.id}`}
            className="sd-tile"
            whileTap={{ scale: 0.95 }}
            {...getTrackMenuProps(t, openTrackMenu)}
            onClick={() => playTrack(t, sdItems, i)}
          >
            <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
            <div className="sd-tile-grad">
              <div className="sd-tile-title">{t.title}</div>
            </div>
          </motion.div>
        )) : <div className="muted small">Loading quick tiles...</div>}
      </div>

      {/* Trending Now */}
      <div className="section-head">
        <h2>Trending now</h2>
        <button type="button" className="link-btn" onClick={() => setActiveView('search')}>Search</button>
      </div>
      <div className="track-list">
        {trendItems.length > 0 ? trendItems.map((t, i) => (
          <motion.div
            key={`tr-${t.id}`}
            className={`track-row ${currentTrack?.id === t.id ? 'active-track' : ''}`}
            whileTap={{ scale: 0.985 }}
            {...getTrackMenuProps(t, openTrackMenu)}
            onClick={() => playTrack(t, trendItems, i)}
          >
            <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
            <div className="track-info">
              <div className="track-title">{t.title}</div>
              <div className="track-sub">{t.artist || ''}{t.duration ? ` • ${fmtTime(t.duration)}` : ''}</div>
            </div>
            <button
              type="button"
              className="icon-btn"
              aria-label="Download"
              onClick={(e) => { e.stopPropagation(); downloadTrack(t); }}
            >
              <Download size={18} />
            </button>
          </motion.div>
        )) : <div className="muted small">Tap Refresh to load trending songs.</div>}
      </div>

      {/* Your Playlists */}
      <div className="section-head">
        <h2>Your playlists</h2>
        <div className="btn-row">
          <button
            type="button"
            className="pill-btn"
            onClick={() => openCreatePlaylist([])}
          >
            New
          </button>
          <button type="button" className="pill-btn" onClick={() => setSettingsOpen(true)}>Import</button>
        </div>
      </div>
      <div className="android-pl-list">
        {playlists.length > 0 ? playlists.map((p) => (
          <div
            key={p.id}
            className="android-pl-card"
            onClick={() => p.tracks?.length && playTrack(p.tracks[0], p.tracks, 0)}
          >
            <PlaylistCollage tracks={p.tracks} size={56} />
            <div className="track-info">
              <div className="android-pl-title">{p.name}</div>
              <div className="android-pl-sub">{p.tracks.length} songs</div>
            </div>
            <button type="button" className="primary-btn compact">Play</button>
          </div>
        )) : <div className="muted small">Create or import a playlist to see it here.</div>}
      </div>
    </div>
  );
}
