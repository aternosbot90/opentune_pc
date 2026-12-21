import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Disc3, Download, Heart, History, ListMusic, Music2, User, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import ArtImage from '../components/ArtImage';

const FILTERS = [
  { id: 'all', label: 'All', Icon: ListMusic },
  { id: 'playlists', label: 'Playlists', Icon: ListMusic },
  { id: 'songs', label: 'Songs', Icon: Music2 },
  { id: 'artists', label: 'Artists', Icon: User },
  { id: 'spotify', label: 'Spotify', Icon: Disc3 },
];

export default function LibraryView() {
  const {
    liked,
    recent,
    playlists,
    playTrack,
    savePlaylist,
    deletePlaylist,
    downloadTrack,
    importSpotify,
    setActiveView,
    setSettingsOpen,
    toast,
  } = usePlayer();

  const [filter, setFilter] = useState('all');
  const [detailPl, setDetailPl] = useState(null);
  const [spInput, setSpInput] = useState('');

  const heading =
    filter === 'all' ? 'Your Library'
      : filter === 'playlists' ? 'Playlists'
      : filter === 'songs' ? 'Songs'
      : filter === 'artists' ? 'Artists'
      : 'Spotify Import';

  const combinedSongs = [...liked, ...recent].filter((t, i, a) => a.findIndex((x) => x.id === t.id) === i);
  const artistCounts = {};
  combinedSongs.forEach((t) => {
    const a = (t.artist || '').split(',')[0].trim();
    if (a) artistCounts[a] = (artistCounts[a] || 0) + 1;
  });
  const topArtists = Object.entries(artistCounts).sort((a, b) => b[1] - a[1]);

  return (
    <div className="view-stack">
      <div className="chip-strip">
        {FILTERS.map(({ id, label, Icon }) => {
          const active = filter === id;
          return (
            <button
              key={id}
              type="button"
              className={`mood-chip ${active ? 'active' : ''}`}
              onClick={() => { setFilter(id); setDetailPl(null); }}
            >
              {active && (
                <motion.span
                  layoutId="libChipBg"
                  className="chip-bg"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                />
              )}
              <span className="chip-label">
                <Icon size={15} />
                {label}
              </span>
            </button>
          );
        })}
      </div>

      <div className="section-head">
        <h2>{heading}</h2>
        <div className="btn-row">
          <button type="button" className="pill-btn" onClick={() => setSettingsOpen(true)}>Import</button>
          <button
            type="button"
            className="pill-btn"
            onClick={() => { const n = prompt('New playlist name:'); if (n?.trim()) savePlaylist(n.trim(), []); }}
          >
            New
          </button>
        </div>
      </div>

      {filter === 'all' && (
        <div className="library-mix-grid">
          <motion.div
            className="lib-tile liked"
            whileTap={{ scale: 0.96 }}
            onClick={() => (liked.length ? setDetailPl({ name: 'Liked Music', tracks: liked }) : toast('Tap the heart icon on any song to like it'))}
          >
            <div className="lib-tile-icon"><Heart size={20} fill="currentColor" /></div>
            <div className="lib-tile-title">Liked Music</div>
            <div className="lib-tile-sub">{liked.length} songs</div>
          </motion.div>
          <motion.div className="lib-tile history" whileTap={{ scale: 0.96 }} onClick={() => setActiveView('history')}>
            <div className="lib-tile-icon"><History size={20} /></div>
            <div className="lib-tile-title">Recent History</div>
            <div className="lib-tile-sub">{recent.length} songs</div>
          </motion.div>
        </div>
      )}

      {(filter === 'all' || filter === 'playlists') && (
        <div className="playlist-list">
          {playlists.length > 0 ? playlists.map((p, i) => (
            <div key={p.id} className="track-row">
              {p.tracks?.[0] && <ArtImage src={p.tracks[0].thumbnail} fallback={p.tracks[0].rawThumbnail} alt={p.name} />}
              <div className="track-info" onClick={() => setDetailPl(p)}>
                <div className="track-title">{p.name}</div>
                <div className="track-sub">{p.tracks.length} songs</div>
              </div>
              <button
                type="button"
                className="primary-btn compact"
                onClick={(e) => { e.stopPropagation(); if (p.tracks?.length) playTrack(p.tracks[0], p.tracks, 0); }}
              >
                Play
              </button>
              <button
                type="button"
                className="icon-btn"
                aria-label="Delete"
                onClick={(e) => { e.stopPropagation(); deletePlaylist(i); }}
              >
                <X size={18} />
              </button>
            </div>
          )) : (
            <div className="glass-card muted small">No playlists yet. Create one or import from YouTube Music / Spotify.</div>
          )}
        </div>
      )}

      {filter === 'songs' && (
        <div className="track-list">
          {combinedSongs.length > 0 ? combinedSongs.map((t, i) => (
            <div key={t.id} className="track-row" onClick={() => playTrack(t, combinedSongs, i)}>
              <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
              <div className="track-info">
                <div className="track-title">{t.title}</div>
                <div className="track-sub">{t.artist || ''}</div>
              </div>
              <button type="button" className="icon-btn" aria-label="Download" onClick={(e) => { e.stopPropagation(); downloadTrack(t); }}>
                <Download size={18} />
              </button>
            </div>
          )) : <div className="glass-card muted small">No saved songs yet.</div>}
        </div>
      )}

      {filter === 'artists' && (
        <div className="track-list">
          {topArtists.length > 0 ? topArtists.map(([name, c]) => (
            <div key={name} className="track-row">
              <div className="track-info">
                <div className="track-title">{name}</div>
                <div className="track-sub">{c} track{c === 1 ? '' : 's'}</div>
              </div>
            </div>
          )) : <div className="glass-card muted small">Play some tracks to see your artists here.</div>}
        </div>
      )}

      {filter === 'spotify' && (
        <div className="glass-card stack">
          <strong>Import any public Spotify playlist</strong>
          <span className="muted small">Paste a Spotify playlist URL or name to bring its songs into OpenTune.</span>
          <input type="url" placeholder="https://open.spotify.com/playlist/..." value={spInput} onChange={(e) => setSpInput(e.target.value)} />
          <button type="button" className="primary-btn compact" onClick={() => importSpotify(spInput)}>Import Playlist</button>
        </div>
      )}

      {detailPl && (
        <motion.div className="glass-card stack" initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }}>
          <div className="section-head">
            <div>
              <h3>{detailPl.name}</h3>
              <div className="muted small">{detailPl.tracks.length} songs</div>
            </div>
            <div className="btn-row">
              <button
                type="button"
                className="primary-btn compact"
                onClick={() => detailPl.tracks.length && playTrack(detailPl.tracks[0], detailPl.tracks, 0)}
              >
                Play All
              </button>
              <button type="button" className="secondary-btn compact" onClick={() => setDetailPl(null)}>Close</button>
            </div>
          </div>
          <div className="track-list">
            {detailPl.tracks.map((t, ti) => (
              <div key={`${t.id}-${ti}`} className="track-row" onClick={() => playTrack(t, detailPl.tracks, ti)}>
                <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                <div className="track-info">
                  <div className="track-title">{t.title}</div>
                  <div className="track-sub">{t.artist || ''}</div>
                </div>
                <button type="button" className="icon-btn" aria-label="Download" onClick={(e) => { e.stopPropagation(); downloadTrack(t); }}>
                  <Download size={18} />
                </button>
              </div>
            ))}
          </div>
        </motion.div>
      )}
    </div>
  );
}
