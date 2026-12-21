import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Download, Search, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fmtTime, searchSongs } from '../lib/media';
import ArtImage from '../components/ArtImage';

export default function SearchView() {
  const { currentTrack, playTrack, openVideo, downloadTrack } = usePlayer();
  const [query, setQuery] = useState('');
  const [type, setType] = useState('song');
  const [status, setStatus] = useState('');
  const [results, setResults] = useState([]);
  const [loading, setLoading] = useState(false);

  const runSearch = async (qStr, searchType = type) => {
    const q = String(qStr || '').trim();
    if (!q) return;
    setLoading(true);
    setStatus('');
    try {
      const items = await searchSongs(q, searchType);
      setResults(items);
      setStatus(`${items.length} results for "${q}"`);
    } catch (e) {
      setResults([]);
      setStatus(`Search failed: ${e.message}`);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="view-stack">
      <form
        className="search-bar"
        onSubmit={(e) => { e.preventDefault(); runSearch(query, type); }}
      >
        <Search size={19} className="muted" />
        <input
          type="search"
          placeholder="Search songs, artists, albums, playlists..."
          autoComplete="off"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
        />
        {query && (
          <button
            type="button"
            className="icon-btn tiny"
            aria-label="Clear search"
            onClick={() => { setQuery(''); setResults([]); setStatus(''); }}
          >
            <X size={16} />
          </button>
        )}
        <button type="submit" className="primary-btn compact">Go</button>
      </form>

      <div className="chip-strip">
        {['song', 'video'].map((t) => {
          const active = type === t;
          return (
            <button
              key={t}
              type="button"
              className={`mood-chip ${active ? 'active' : ''}`}
              onClick={() => { setType(t); if (query.trim()) runSearch(query, t); }}
            >
              {active && (
                <motion.span
                  layoutId="searchTypeBg"
                  className="chip-bg"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                />
              )}
              <span className="chip-label">{t === 'song' ? 'Songs' : 'Videos'}</span>
            </button>
          );
        })}
      </div>

      {loading && <div className="muted small">Searching YouTube Music...</div>}
      {!loading && status && <div className="muted small">{status}</div>}

      <div className="track-list">
        {results.map((t, i) => (
          <motion.div
            key={`${t.id}-${i}`}
            className={`track-row ${currentTrack?.id === t.id ? 'active-track' : ''}`}
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.18, delay: Math.min(i * 0.02, 0.25) }}
            whileTap={{ scale: 0.985 }}
            onClick={() => (type === 'video' ? openVideo(t.id) : playTrack(t, results, i))}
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
        ))}
      </div>
    </div>
  );
}
