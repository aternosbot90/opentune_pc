import React, { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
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

const menuBtnStyle = {
  display: 'flex',
  alignItems: 'center',
  gap: 10,
  width: '100%',
  padding: '9px 11px',
  border: 'none',
  borderRadius: 10,
  background: 'transparent',
  color: '#f4f4f6',
  fontSize: 13.5,
  fontWeight: 500,
  textAlign: 'left',
  cursor: 'pointer',
};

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
  const openedAtRef = useRef(0);

  useEffect(() => {
    setPlaylistOpen(false);
    setNewPlName('');
    if (trackMenu?.track) {
      openedAtRef.current = Date.now();
    }
  }, [trackMenu?.track?.id]);

  useEffect(() => {
    if (!trackMenu) return;
    const onKey = (e) => { if (e.key === 'Escape') closeTrackMenu(); };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [trackMenu, closeTrackMenu]);

  const track = trackMenu?.track;
  if (!track || typeof document === 'undefined') return null;

  const isLiked = liked.some((t) => t.id === track.id);
  const isMobile = window.innerWidth <= 680;
  const thumbSrc = track.thumbnail || track.rawThumbnail || '';

  const panelStyle = isMobile
    ? {
        position: 'fixed',
        left: 12,
        right: 12,
        bottom: 16,
        margin: '0 auto',
        maxWidth: 440,
        maxHeight: '78vh',
        overflowY: 'auto',
      }
    : {
        position: 'fixed',
        left: Math.min(Math.max(12, trackMenu.x), Math.max(12, window.innerWidth - 296)),
        top: Math.min(Math.max(12, trackMenu.y), Math.max(12, window.innerHeight - 430)),
        width: 280,
        maxHeight: '80vh',
        overflowY: 'auto',
      };

  const handleCreatePlaylist = (e) => {
    e?.preventDefault();
    const name = newPlName.trim();
    if (!name) return;
    savePlaylist(name, [track]);
    setNewPlName('');
    closeTrackMenu();
  };

  return createPortal(
    <div
      style={{
        position: 'fixed',
        inset: 0,
        zIndex: 99999,
        background: isMobile ? 'rgba(0,0,0,0.58)' : 'rgba(0,0,0,0.18)',
      }}
      onClick={() => {
        if (window.__opentuneMenuTouchActive || Date.now() - openedAtRef.current < 450) return;
        closeTrackMenu();
      }}
      onContextMenu={(e) => {
        e.preventDefault();
        if (window.__opentuneMenuTouchActive || Date.now() - openedAtRef.current < 450) return;
        closeTrackMenu();
      }}
    >
      <div
        style={{
          ...panelStyle,
          background: 'rgba(20, 20, 25, 0.96)',
          backdropFilter: 'blur(24px)',
          WebkitBackdropFilter: 'blur(24px)',
          border: '1px solid rgba(255,255,255,0.16)',
          borderRadius: 18,
          padding: 10,
          boxShadow: '0 20px 52px rgba(0,0,0,0.65)',
          color: '#f4f4f6',
          display: 'flex',
          flexDirection: 'column',
          gap: 2,
        }}
        onClick={(e) => e.stopPropagation()}
      >
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 10,
            padding: '4px 4px 10px',
            borderBottom: '1px solid rgba(255,255,255,0.1)',
            marginBottom: 4,
          }}
        >
          {thumbSrc && (
            <img
              src={thumbSrc}
              alt={track.title}
              style={{ width: 42, height: 42, minWidth: 42, minHeight: 42, borderRadius: 10, objectFit: 'cover', flexShrink: 0 }}
            />
          )}
          <div style={{ minWidth: 0, flex: 1 }}>
            <div style={{ fontWeight: 700, fontSize: 13.5, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {track.title}
            </div>
            <div style={{ fontSize: 12, opacity: 0.72, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              {track.artist || 'OpenTune'}
            </div>
          </div>
          <button
            type="button"
            onClick={() => {
        if (Date.now() - openedAtRef.current < 380) return;
        closeTrackMenu();
      }}
            style={{ background: 'rgba(255,255,255,0.08)', border: 'none', color: '#fff', width: 28, height: 28, borderRadius: 999, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}
          >
            <X size={15} />
          </button>
        </div>

        {!playlistOpen ? (
          <>
            <button type="button" style={menuBtnStyle} onClick={() => { playTrack(track, [track], 0); closeTrackMenu(); }}>
              <Play size={16} /> <span>Play Now</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { playNextInQueue(track); closeTrackMenu(); }}>
              <SkipForward size={16} /> <span>Play Next</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { addToQueue(track); closeTrackMenu(); }}>
              <ListVideo size={16} /> <span>Add to Queue</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { startRadio(track); closeTrackMenu(); }}>
              <Radio size={16} /> <span>Start Radio</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { toggleLike(track); closeTrackMenu(); }}>
              <Heart size={16} fill={isLiked ? 'currentColor' : 'none'} /> <span>{isLiked ? 'Remove from Liked' : 'Add to Liked Songs'}</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => setPlaylistOpen(true)}>
              <ListPlus size={16} /> <span>Add / Create Playlist</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { downloadTrack(track); closeTrackMenu(); }}>
              <Download size={16} /> <span>Download Offline</span>
            </button>
            <button type="button" style={menuBtnStyle} onClick={() => { openVideo(track.id); closeTrackMenu(); }}>
              <Video size={16} /> <span>Watch Official Video</span>
            </button>
            <button
              type="button"
              style={menuBtnStyle}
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
                style={{
                  flex: 1,
                  minWidth: 0,
                  padding: '8px 10px',
                  borderRadius: 10,
                  border: '1px solid rgba(255,255,255,0.2)',
                  background: 'rgba(255,255,255,0.07)',
                  color: '#fff',
                  fontSize: 13,
                }}
              />
              <button
                type="submit"
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 4,
                  padding: '0 12px',
                  borderRadius: 10,
                  border: 'none',
                  background: 'var(--accent, #ed5564)',
                  color: '#fff',
                  fontWeight: 600,
                  fontSize: 12.5,
                  cursor: 'pointer',
                }}
              >
                <Plus size={14} /> Create
              </button>
            </form>
            <div style={{ maxHeight: 200, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 2 }}>
              {playlists.map((p) => (
                <button
                  key={p.id}
                  type="button"
                  style={menuBtnStyle}
                  onClick={() => { addTrackToPlaylist(p.id, track); closeTrackMenu(); }}
                >
                  <ListPlus size={15} />
                  <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{p.name}</span>
                  <span style={{ fontSize: 12, opacity: 0.65 }}>{p.tracks?.length || 0}</span>
                </button>
              ))}
              {playlists.length === 0 && (
                <div style={{ fontSize: 12, opacity: 0.65, padding: '6px 8px' }}>No playlists yet — create one above!</div>
              )}
            </div>
            <button
              type="button"
              onClick={() => setPlaylistOpen(false)}
              style={{ ...menuBtnStyle, justifyContent: 'center', background: 'rgba(255,255,255,0.08)' }}
            >
              Back
            </button>
          </div>
        )}
      </div>
    </div>,
    document.body
  );
}
