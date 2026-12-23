import React, { useEffect, useRef, useState } from 'react';
import { ExternalLink, Search } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { searchSongs } from '../lib/media';
import ArtImage from '../components/ArtImage';

const webVideoStreamCache = new Map();

export default function VideoView() {
  const { currentTrack, currentVideoId, setCurrentVideoId, pauseAll } = usePlayer();
  const [query, setQuery] = useState('');
  const [results, setResults] = useState([]);
  const [loading, setLoading] = useState(false);
  const [directStream, setDirectStream] = useState(null);
  const [useEmbedFallback, setUseEmbedFallback] = useState(false);
  const videoRef = useRef(null);
  const audioRef = useRef(null);

  const runVideoSearch = async (q) => {
    const clean = String(q || '').trim();
    if (!clean) return;
    setLoading(true);
    try {
      const items = await searchSongs(clean, 'videos');
      setResults(items.slice(0, 10));
      if (items[0] && !currentVideoId) {
        pauseAll();
        setCurrentVideoId(items[0].id);
      }
    } catch {
      setResults([]);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (currentTrack && !query && !currentVideoId) {
      const autoQ = `${currentTrack.title} ${currentTrack.artist || ''} official video`.trim();
      setQuery(autoQ);
      runVideoSearch(autoQ);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentTrack?.id]);

  const watchId = currentVideoId;

  useEffect(() => {
    if (!watchId || watchId.startsWith('itunes_')) {
      setDirectStream(null);
      setUseEmbedFallback(false);
      return;
    }
    let cancelled = false;
    setDirectStream(null);
    setUseEmbedFallback(false);

    const cached = webVideoStreamCache.get(watchId);
    if (cached && cached.expireAt > Date.now()) {
      setDirectStream(cached.data);
      return;
    }

    fetch(`/api/audio?id=${encodeURIComponent(watchId)}&video=1`)
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (cancelled) return;
        if (d?.ok && d.videoUrl) {
          webVideoStreamCache.set(watchId, { data: d, expireAt: Date.now() + 40 * 60 * 1000 });
          setDirectStream(d);
        } else {
          setUseEmbedFallback(true);
        }
      })
      .catch(() => {
        if (!cancelled) setUseEmbedFallback(true);
      });

    return () => { cancelled = true; };
  }, [watchId]);

  // Keep adaptive audio element synced with <video>
  useEffect(() => {
    const v = videoRef.current;
    const a = audioRef.current;
    if (!v || !a || !directStream?.audioUrl) return;
    const onPlay = () => { a.currentTime = v.currentTime; a.play().catch(() => {}); };
    const onPause = () => { a.pause(); };
    const onSeeked = () => { a.currentTime = v.currentTime; };
    const onRate = () => { a.playbackRate = v.playbackRate; };
    const onVol = () => { a.volume = v.volume; a.muted = v.muted; };
    v.addEventListener('play', onPlay);
    v.addEventListener('pause', onPause);
    v.addEventListener('seeked', onSeeked);
    v.addEventListener('ratechange', onRate);
    v.addEventListener('volumechange', onVol);
    return () => {
      v.removeEventListener('play', onPlay);
      v.removeEventListener('pause', onPause);
      v.removeEventListener('seeked', onSeeked);
      v.removeEventListener('ratechange', onRate);
      v.removeEventListener('volumechange', onVol);
    };
  }, [directStream]);

  return (
    <div className="view-stack">
      <div className="section-head">
        <h2>Official Music Video</h2>
        {watchId && !watchId.startsWith('itunes_') && (
          <a
            className="pill-btn"
            href={`https://www.youtube.com/watch?v=${watchId}`}
            target="_blank"
            rel="noopener noreferrer"
          >
            <ExternalLink size={14} /> YouTube
          </a>
        )}
      </div>

      <form className="search-bar" onSubmit={(e) => { e.preventDefault(); runVideoSearch(query); }}>
        <Search size={19} className="muted" />
        <input
          type="search"
          placeholder="Search official music video..."
          value={query}
          onChange={(e) => setQuery(e.target.value)}
        />
        <button type="submit" className="primary-btn compact">Play</button>
      </form>

      <div className="video-frame-wrap glass-card">
        {directStream?.videoUrl && !useEmbedFallback ? (
          <>
            <video
              ref={videoRef}
              src={directStream.videoUrl}
              controls
              autoPlay
              playsInline
              style={{ width: '100%', height: '100%', objectFit: 'contain', background: '#000' }}
              onError={() => setUseEmbedFallback(true)}
            />
            {directStream.audioUrl && (
              <audio ref={audioRef} src={directStream.audioUrl} preload="auto" />
            )}
          </>
        ) : (
          <iframe
            title="Official Music Video"
            src={watchId && useEmbedFallback ? `https://www.youtube.com/embed/${encodeURIComponent(watchId)}?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1` : ''}
            allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
            allowFullScreen
          />
        )}
      </div>

      {loading && <div className="muted small">Searching official videos...</div>}

      <div className="track-list">
        {results.map((t) => (
          <div
            key={t.id}
            className={`track-row ${watchId === t.id ? 'active-track' : ''}`}
            onClick={() => { pauseAll(); setCurrentVideoId(t.id); }}
          >
            <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
            <div className="track-info">
              <div className="track-title">{t.title}</div>
              <div className="track-sub">{t.artist || ''}</div>
            </div>
            <button type="button" className="primary-btn compact">Watch</button>
          </div>
        ))}
      </div>
    </div>
  );
}
