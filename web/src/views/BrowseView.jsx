import React, { useEffect, useState } from 'react';
import { ArrowLeft, Download, ListPlus, MoreVertical, Play, Shuffle } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fmtTime } from '../lib/media';
import { getTrackMenuProps } from '../lib/trackMenuProps';
import ArtImage from '../components/ArtImage';

export default function BrowseView() {
  const {
    activeBrowse,
    currentTrack,
    playTrack,
    downloadTrack,
    downloadPlaylist,
    savePlaylist,
    openTrackMenu,
    goBack,
  } = usePlayer();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const browseId = activeBrowse?.browseId || activeBrowse?.id || '';
    if (!browseId) {
      setLoading(false);
      return;
    }
    let cancelled = false;
    setLoading(true);
    setData(null);
    fetch(`/api/search?browseId=${encodeURIComponent(browseId)}`, { signal: AbortSignal.timeout(9000) })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (!cancelled) setData(d);
      })
      .catch(() => {})
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => { cancelled = true; };
  }, [activeBrowse?.browseId, activeBrowse?.id]);

  const title = data?.title || activeBrowse?.title || 'Collection';
  const subtitle = data?.subtitle || activeBrowse?.artist || '';
  const thumb = data?.thumbnail || activeBrowse?.thumbnail || '';
  const tracks = data?.tracks || [];

  return (
    <div className="view-stack">
      <div className="glass-card pad" style={{ display: 'flex', alignItems: 'center', gap: 16, flexWrap: 'wrap' }}>
        <button type="button" className="icon-btn" aria-label="Back" onClick={goBack}>
          <ArrowLeft size={19} />
        </button>
        {thumb && (
          <ArtImage
            src={thumb}
            alt={title}
            style={{ width: 92, height: 92, borderRadius: 14, objectFit: 'cover', flexShrink: 0 }}
          />
        )}
        <div style={{ flex: 1, minWidth: 180 }}>
          <div className="muted small">{activeBrowse?.itemType === 'album' ? 'Album' : 'Playlist'}</div>
          <h2 style={{ margin: '2px 0 4px' }}>{title}</h2>
          {subtitle && <div className="muted small">{subtitle}</div>}
          {tracks.length > 0 && (
            <div className="btn-row wrap" style={{ marginTop: 10 }}>
              <button
                type="button"
                className="primary-btn compact"
                onClick={() => playTrack(tracks[0], tracks, 0)}
              >
                <Play size={15} fill="currentColor" /> Play All
              </button>
              <button
                type="button"
                className="secondary-btn compact"
                onClick={() => {
                  const idx = Math.floor(Math.random() * tracks.length);
                  playTrack(tracks[idx], tracks, idx);
                }}
              >
                <Shuffle size={15} /> Shuffle
              </button>
              <button
                type="button"
                className="secondary-btn compact"
                onClick={() => savePlaylist(title, tracks)}
              >
                <ListPlus size={15} /> Save
              </button>
              <button
                type="button"
                className="secondary-btn compact"
                onClick={() => downloadPlaylist(tracks, title)}
              >
                <Download size={15} /> Download
              </button>
            </div>
          )}
        </div>
      </div>

      {loading && <div className="muted small">Loading tracks...</div>}

      <div className="track-list">
        {tracks.map((t, i) => (
          <div
            key={`${t.id}-${i}`}
            className={`track-row ${currentTrack?.id === t.id ? 'active-track' : ''}`}
            {...getTrackMenuProps(t, openTrackMenu)}
            onClick={() => playTrack(t, tracks, i)}
          >
            <ArtImage src={t.thumbnail || thumb} fallback={t.rawThumbnail} alt={t.title} />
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
            <button
              type="button"
              className="icon-btn"
              aria-label="More options"
              onClick={(e) => { e.stopPropagation(); openTrackMenu(t, e.clientX, e.clientY); }}
            >
              <MoreVertical size={18} />
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
