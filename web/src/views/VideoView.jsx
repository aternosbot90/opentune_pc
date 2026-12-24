import React, { useEffect, useRef, useState } from 'react';
import { ExternalLink, Search } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { resolveVideoStreamClient, searchSongs } from '../lib/media';
import ArtImage from '../components/ArtImage';
import CustomVideoPlayer from '../components/CustomVideoPlayer';

const webVideoStreamCache = new Map();

export default function VideoView() {
  const { currentTrack, currentVideoId, setCurrentVideoId, pauseAll, prefs, toast } = usePlayer();
  const [query, setQuery] = useState('');
  const [results, setResults] = useState([]);
  const [loading, setLoading] = useState(false);
  const [directStream, setDirectStream] = useState(null);
  const [useEmbedFallback, setUseEmbedFallback] = useState(false);
  const failedIdsRef = useRef(new Set());
  const videoRef = useRef(null);
  const audioRef = useRef(null);

  const runVideoSearch = async (q) => {
    const clean = String(q || '').trim();
    if (!clean) return;
    setLoading(true);
    failedIdsRef.current.clear();
    try {
      const items = await searchSongs(clean, 'videos', {
        gl: prefs?.contentCountry || 'IN',
        hl: prefs?.contentLang || 'en',
      });
      setResults(items);
      if (items[0]) {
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
    if (currentTrack && !query && currentVideoId) {
      setQuery(`${currentTrack.title} ${currentTrack.artist || ''}`.trim());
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

    resolveVideoStreamClient(watchId)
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
        {watchId ? (
          <CustomVideoPlayer
            videoId={watchId}
            stream={directStream}
            embedFallback={useEmbedFallback}
            onEmbedFallback={() => setUseEmbedFallback(true)}
            onVideoError={async () => {
              failedIdsRef.current.add(watchId);
              let pool = results;
              if ((!pool || pool.length <= 1) && (query.trim() || currentTrack?.title)) {
                const q = query.trim() || `${currentTrack?.title || ''} ${currentTrack?.artist || ''} video`.trim();
                pool = await searchSongs(q, 'videos', {
                  gl: prefs?.contentCountry || 'IN',
                  hl: prefs?.contentLang || 'en',
                }).catch(() => []);
                if (pool.length) setResults(pool);
              }
              const next = (pool || []).find((it) => it?.id && !failedIdsRef.current.has(it.id));
              if (next && failedIdsRef.current.size < 5) {
                pauseAll();
                setCurrentVideoId(next.id);
              } else {
                toast('Video unavailable in your region — try another result below or switch Region in Settings');
              }
            }}
          />
        ) : (
          <div className="muted small" style={{ display: 'grid', placeItems: 'center', height: '100%' }}>
            Search and select a video to play.
          </div>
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
