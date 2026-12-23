import React, { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  Download,
  Heart,
  ListPlus,
  ListVideo,
  Play,
  Plus,
  Radio,
  Share2,
  SkipForward,
  Video,
  X,
} from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import ArtImage from './ArtImage';

export default function TrackContextMenu() {
  const {
    trackMenu,
    closeTrackMenu,
    playTrack,
    playNextInQueue,
    addToQueue,
    startRadio,
    liked,
    toggleLike,
    playlists,
    savePlaylist,
    addTrackToPlaylist,
    downloadTrack,
    openVideo,
    toast,
  } = usePlayer();

  const [playlistOpen, setPlaylistOpen] = useState(false);
  const [newPlName, setNewPlName] = useState('');

  useEffect(() => {
    setPlaylistOpen(false);
    setNewPlName('');
  }, [trackMenu?.track?.id]);

  useEffect(() => {
    if (!trackMenu) return;
    const onKey = (e) => { if (e.key === 'Escape') closeTrackMenu(); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [trackMenu, closeTrackMenu]);

  const track = trackMenu?.track;
  const isLiked = Boolean(track && liked.some((t) => t.id === track.id));

  const isMobile = typeof window !== 'undefined' && window.innerWidth <= 680;
  const posStyle = !trackMenu || isMobile
    ? {}
    : {
        left: `${Math.min(Math.max(12, trackMenu.x), Math.max(12, window.innerWidth - 292))}px`,
        top: `${Math.min(Math.max(12, trackMenu.y), Math.max(12, window.innerHeight - 410))}px`,
      };

  const handleCreatePlaylist = (e) => {
    e?.preventDefault();
    const name = newPlName.trim();
    if (!name || !track) return;
    savePlaylist(name, [track]);
    setNewPlName('');
    closeTrackMenu();
  };

  return (
    <AnimatePresence>
      {track && (
        <motion.div
          key="track-ctx-backdrop"
          className="modal-backdrop"
          style={{ zIndex: 1200, alignItems: isMobile ? 'flex-end' : 'flex-start', justifyContent: isMobile ? 'center' : 'flex-start', background: isMobile ? 'rgba(0,0,0,0.58)' : 'transparent' }}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          onClick={closeTrackMenu}
        >
          <motion.div
            className="glass-card"
            style={{
              position: isMobile ? 'relative' : 'fixed',
              width: isMobile ? '100%' : '278px',
              maxWidth: isMobile ? '460px' : '278px',
              maxHeight: '82vh',
              overflowY: 'auto',
              padding: '12px',
              borderRadius: isMobile ? '22px 22px 0 0' : '18px',
              boxShadow: '0 18px 48px rgba(0,0,0,0.55)',
              display: 'flex',
              flexDirection: 'column',
              gap: '4px',
              ...posStyle,
            }}
            initial={isMobile ? { y: 40, opacity: 0 } : { scale: 0.94, opacity: 0 }}
            animate={isMobile ? { y: 0, opacity: 1 } : { scale: 1, opacity: 1 }}
            exit={isMobile ? { y: 40, opacity: 0 } : { scale: 0.94, opacity: 0 }}
            transition={{ duration: 0.16 }}
            onClick={(e) => e.stopPropagation()}
          >
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '4px 4px 10px', borderBottom: '1px solid rgba(255,255,255,0.1)', marginBottom: 4 }}>
              <ArtImage src={track.thumbnail} fallback={track.rawThumbnail} alt={track.title} style={{ width: 42, height: 42, borderRadius: 10, flexShrink: 0 }} />
              <div style={{ minWidth: 0, flex: 1 }}>
                <div style={{ fontWeight: 700, fontSize: 13.5, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{track.title}</div>
                <div className="muted small" style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{track.artist || 'OpenTune'}</div>
              </div>
              <button type="button" className="icon-btn tiny" onClick={closeTrackMenu}><X size={16} /></button>
            </div>

            {!playlistOpen ? (
              <>
                <button type="button" className="android-srow" onClick={() => { playTrack(track, [track], 0); closeTrackMenu(); }}>
                  <Play size={16} /> <span>Play Now</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { playNextInQueue(track); closeTrackMenu(); }}>
                  <SkipForward size={16} /> <span>Play Next</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { addToQueue(track); closeTrackMenu(); }}>
                  <ListVideo size={16} /> <span>Add to Queue</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { startRadio(track); closeTrackMenu(); }}>
                  <Radio size={16} /> <span>Start Radio</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { toggleLike(track); closeTrackMenu(); }}>
                  <Heart size={16} fill={isLiked ? 'currentColor' : 'none'} /> <span>{isLiked ? 'Remove from Liked' : 'Add to Liked Songs'}</span>
                </button>
                <button type="button" className="android-srow" onClick={() => setPlaylistOpen(true)}>
                  <ListPlus size={16} /> <span>Add / Create Playlist</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { downloadTrack(track); closeTrackMenu(); }}>
                  <Download size={16} /> <span>Download Offline</span>
                </button>
                <button type="button" className="android-srow" onClick={() => { openVideo(track.id); closeTrackMenu(); }}>
                  <Video size={16} /> <span>Watch Official Video</span>
                </button>
                <button
                  type="button"
                  className="android-srow"
                  onClick={() => {
                    const url = `https://www.youtube.com/watch?v=${track.id}`;
                    navigator.clipboard?.writeText(url).then(() => toast('Song link copied!')).catch(() => {});
                    closeTrackMenu();
                  }}
                >
                  <Share2 size={16} /> <span>Copy Song Link</span>
                </button>
              </>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8, paddingTop: 4 }}>
                <form onSubmit={handleCreatePlaylist} style={{ display: 'flex', gap: 6 }}>
                  <input
                    type="text"
                    placeholder="New playlist name..."
                    value={newPlName}
                    onChange={(e) => setNewPlName(e.target.value)}
                    autoFocus
                    style={{ flex: 1, minWidth: 0, padding: '8px 10px', borderRadius: 10, border: '1px solid rgba(255,255,255,0.18)', background: 'rgba(255,255,255,0.06)', color: 'inherit', fontSize: 13 }}
                  />
                  <button type="submit" className="primary-btn compact" style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}>
                    <Plus size={14} /> Create
                  </button>
                </form>
                <div style={{ maxHeight: 200, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 2 }}>
                  {playlists.map((p) => (
                    <button
                      key={p.id}
                      type="button"
                      className="android-srow"
                      onClick={() => { addTrackToPlaylist(p.id, track); closeTrackMenu(); }}
                    >
                      <ListPlus size={15} />
                      <span style={{ flex: 1, textAlign: 'left', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{p.name}</span>
                      <span className="muted small">{p.tracks?.length || 0}</span>
                    </button>
                  ))}
                  {playlists.length === 0 && <div className="muted small" style={{ padding: '6px 8px' }}>No playlists yet — create one above!</div>}
                </div>
                <button type="button" className="pill-btn" onClick={() => setPlaylistOpen(false)}>Back</button>
              </div>
            )}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
