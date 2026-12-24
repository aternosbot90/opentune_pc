import React, { useEffect, useState } from 'react';
import { ArrowLeft, Download, MoreVertical, Play, Shuffle, User } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fmtTime } from '../lib/media';
import { getTrackMenuProps } from '../lib/trackMenuProps';
import ArtImage from '../components/ArtImage';

export default function ArtistView() {
  const {
    activeArtist,
    currentTrack,
    playTrack,
    downloadTrack,
    openTrackMenu,
    openBrowseItem,
    openArtist,
    goBack,
  } = usePlayer();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const name = activeArtist?.name || '';
    const browseId = activeArtist?.browseId || '';
    if (!name && !browseId) {
      setLoading(false);
      return;
    }
    let cancelled = false;
    setLoading(true);
    setData(null);
    const params = new URLSearchParams();
    if (browseId) params.set('browseId', browseId);
    if (name) params.set('artistName', name);
    fetch(`/api/search?${params.toString()}`, { signal: AbortSignal.timeout(9000) })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (!cancelled) setData(d);
      })
      .catch(() => {})
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => { cancelled = true; };
  }, [activeArtist?.name, activeArtist?.browseId]);

  const title = data?.title || activeArtist?.name || 'Artist';
  const tracks = data?.tracks || [];
  const collections = data?.collections || [];
  const related = data?.related || [];

  return (
    <div className="view-stack">
      <div className="glass-card pad" style={{ display: 'flex', alignItems: 'center', gap: 16, flexWrap: 'wrap' }}>
        <button type="button" className="icon-btn" aria-label="Back" onClick={goBack}>
          <ArrowLeft size={19} />
        </button>
        {data?.thumbnail ? (
          <ArtImage
            src={data.thumbnail}
            alt={title}
            style={{ width: 84, height: 84, borderRadius: '50%', objectFit: 'cover', flexShrink: 0 }}
          />
        ) : (
          <div style={{ width: 84, height: 84, borderRadius: '50%', background: 'rgba(255,255,255,0.08)', display: 'grid', placeItems: 'center', flexShrink: 0 }}>
            <User size={34} className="muted" />
          </div>
        )}
        <div style={{ flex: 1, minWidth: 180 }}>
          <div className="muted small">Artist</div>
          <h2 style={{ margin: '2px 0 4px' }}>{title}</h2>
          {data?.subtitle && <div className="muted small">{data.subtitle}</div>}
          {tracks.length > 0 && (
            <div className="btn-row wrap" style={{ marginTop: 10 }}>
              <button
                type="button"
                className="primary-btn compact"
                onClick={() => playTrack(tracks[0], tracks, 0)}
              >
                <Play size={15} fill="currentColor" /> Play Top Songs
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
            </div>
          )}
        </div>
      </div>

      {loading && <div className="muted small">Loading artist...</div>}

      {!loading && tracks.length > 0 && (
        <>
          <div className="section-head"><h3>Top Songs</h3></div>
          <div className="track-list">
            {tracks.map((t, i) => (
              <div
                key={`${t.id}-${i}`}
                className={`track-row ${currentTrack?.id === t.id ? 'active-track' : ''}`}
                {...getTrackMenuProps(t, openTrackMenu)}
                onClick={() => playTrack(t, tracks, i)}
              >
                <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                <div className="track-info">
                  <div className="track-title">{t.title}</div>
                  <div className="track-sub">{t.artist || title}{t.duration ? ` • ${fmtTime(t.duration)}` : ''}</div>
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
        </>
      )}

      {!loading && collections.length > 0 && (
        <>
          <div className="section-head"><h3>Albums & Singles</h3></div>
          <div className="pick-row">
            {collections.map((c) => (
              <div
                key={c.browseId || c.id}
                className="pick-card"
                onClick={() => openBrowseItem(c)}
              >
                <div className="pick-art-wrap">
                  <ArtImage src={c.thumbnail} alt={c.title} />
                </div>
                <div className="pick-title">{c.title}</div>
                <div className="pick-sub">{c.artist || 'Album'}</div>
              </div>
            ))}
          </div>
        </>
      )}

      {!loading && related.length > 0 && (
        <>
          <div className="section-head"><h3>Fans Also Like</h3></div>
          <div className="pick-row">
            {related.map((r) => (
              <div
                key={r.browseId || r.id}
                className="pick-card"
                onClick={() => openArtist(r.title, r.browseId || r.id)}
              >
                <div className="pick-art-wrap" style={{ borderRadius: '50%' }}>
                  <ArtImage src={r.thumbnail} alt={r.title} />
                </div>
                <div className="pick-title" style={{ textAlign: 'center' }}>{r.title}</div>
                <div className="pick-sub" style={{ textAlign: 'center' }}>Artist</div>
              </div>
            ))}
          </div>
        </>
      )}
    </div>
  );
}
