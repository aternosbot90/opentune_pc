import React, { useEffect, useState } from 'react';
import { ExternalLink, Search } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { searchSongs } from '../lib/media';
import ArtImage from '../components/ArtImage';

export default function VideoView() {
  const { currentTrack, currentVideoId, setCurrentVideoId, pauseAll } = usePlayer();
  const [query, setQuery] = useState('');
  const [results, setResults] = useState([]);
  const [loading, setLoading] = useState(false);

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
        <iframe
          title="Official Music Video"
          src={watchId ? `https://www.youtube.com/embed/${encodeURIComponent(watchId)}?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1` : ''}
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          allowFullScreen
        />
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
