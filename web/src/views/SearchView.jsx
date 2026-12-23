import React, { useEffect, useRef, useState } from 'react';
import { motion } from 'framer-motion';
import { ArrowUpLeft, Download, History, MoreVertical, Search, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fmtTime, searchSongs } from '../lib/media';
import { getTrackMenuProps } from '../lib/trackMenuProps';
import ArtImage from '../components/ArtImage';

const SEARCH_HIST_KEY = 'opentune_web_search_history';

function loadSearchHistory() {
  try {
    const arr = JSON.parse(localStorage.getItem(SEARCH_HIST_KEY) || '[]');
    return Array.isArray(arr) ? arr : [];
  } catch {
    return [];
  }
}

export default function SearchView() {
  const { currentTrack, playTrack, openVideo, downloadTrack, openTrackMenu, homeFeed, liked, recent, offlineTracks } = usePlayer();
  const [query, setQuery] = useState('');
  const [type, setType] = useState('song');
  const [status, setStatus] = useState('');
  const [results, setResults] = useState([]);
  const [suggestions, setSuggestions] = useState([]);
  const [showSuggest, setShowSuggest] = useState(false);
  const [history, setHistory] = useState(loadSearchHistory);
  const [loading, setLoading] = useState(false);
  const suggestTimerRef = useRef(null);

  useEffect(() => {
    const q = query.trim();
    clearTimeout(suggestTimerRef.current);
    if (q.length < 2) {
      setSuggestions([]);
      return;
    }
    suggestTimerRef.current = setTimeout(async () => {
      try {
        const r = await fetch(`/api/search?suggest=1&q=${encodeURIComponent(q)}`, {
          signal: AbortSignal.timeout(4000),
        });
        if (r.ok) {
          const d = await r.json();
          if (Array.isArray(d?.suggestions)) {
            setSuggestions(d.suggestions);
          }
        }
      } catch {}
    }, 200);
    return () => clearTimeout(suggestTimerRef.current);
  }, [query]);

  const runSearch = async (qStr, searchType = type) => {
    const q = String(qStr || '').trim();
    if (!q) return;
    setQuery(q);
    setShowSuggest(false);
    setLoading(true);
    setStatus('');
    setHistory((prev) => {
      const next = [q, ...prev.filter((x) => x.toLowerCase() !== q.toLowerCase())].slice(0, 12);
      localStorage.setItem(SEARCH_HIST_KEY, JSON.stringify(next));
      return next;
    });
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

  const matchingHistory = history.filter((h) => !query.trim() || h.toLowerCase().includes(query.trim().toLowerCase())).slice(0, 4);
  const qLower = query.trim().toLowerCase();
  const localPoolSuggestions = qLower.length >= 2
    ? [...(recent || []), ...(liked || []), ...(offlineTracks || []), ...(homeFeed || [])]
        .map((t) => t?.title)
        .filter((title, i, arr) => title && arr.indexOf(title) === i && title.toLowerCase().includes(qLower))
        .slice(0, 4)
    : [];
  const combinedOnline = [...suggestions, ...localPoolSuggestions];
  const mergedSuggestions = [
    ...matchingHistory.map((text) => ({ text, isHistory: true })),
    ...combinedOnline
      .filter((s, i, arr) => arr.findIndex((x) => x.toLowerCase() === s.toLowerCase()) === i)
      .filter((s) => !matchingHistory.some((h) => h.toLowerCase() === s.toLowerCase()))
      .map((text) => ({ text, isHistory: false })),
  ].slice(0, 9);

  return (
    <div className="view-stack">
      <form
        className="search-bar"
        onSubmit={(e) => { e.preventDefault(); runSearch(query, type); }}
      >
        <Search size={19} className="muted" />
        <input
          type="text"
          placeholder="Search songs, artists, albums, playlists..."
          autoComplete="off"
          value={query}
          onFocus={() => setShowSuggest(true)}
          onChange={(e) => { setQuery(e.target.value); setShowSuggest(true); }}
        />
        {query && (
          <button
            type="button"
            className="icon-btn tiny"
            aria-label="Clear search"
            onClick={() => { setQuery(''); setResults([]); setSuggestions([]); setStatus(''); setShowSuggest(true); }}
          >
            <X size={16} />
          </button>
        )}
        <button type="submit" className="primary-btn compact">Go</button>
      </form>

      {showSuggest && mergedSuggestions.length > 0 && !loading && (
        <div className="glass-card" style={{ padding: '6px 8px', display: 'flex', flexDirection: 'column', gap: 2 }}>
          {mergedSuggestions.map((item) => (
            <button
              key={`${item.isHistory ? 'h' : 's'}-${item.text}`}
              type="button"
              className="android-srow"
              style={{ padding: '10px 10px', borderRadius: 12 }}
              onClick={() => runSearch(item.text, type)}
            >
              {item.isHistory ? <History size={16} className="muted" /> : <Search size={16} className="muted" />}
              <span style={{ flex: 1, textAlign: 'left', fontSize: '0.9rem' }}>{item.text}</span>
              <ArrowUpLeft size={15} className="muted" />
            </button>
          ))}
        </div>
      )}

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
            {...getTrackMenuProps(t, openTrackMenu)}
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
            <button
              type="button"
              className="icon-btn"
              aria-label="More options"
              onClick={(e) => { e.stopPropagation(); openTrackMenu(t, e.clientX, e.clientY); }}
            >
              <MoreVertical size={18} />
            </button>
          </motion.div>
        ))}
      </div>
    </div>
  );
}
