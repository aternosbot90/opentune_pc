import React, { useEffect, useRef, useState } from 'react';
import { motion } from 'framer-motion';
import { ArrowUpLeft, Download, History, MoreVertical, Search, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fmtTime, searchSongsPaged } from '../lib/media';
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
  const {
    currentTrack,
    playTrack,
    openVideo,
    openArtist,
    openBrowseItem,
    downloadTrack,
    openTrackMenu,
    homeFeed,
    liked,
    recent,
    offlineTracks,
    prefs,
  } = usePlayer();
  const [query, setQuery] = useState('');
  const [type, setType] = useState('all');
  const [status, setStatus] = useState('');
  const [results, setResults] = useState([]);
  const [continuation, setContinuation] = useState('');
  const [activeQuery, setActiveQuery] = useState('');
  const [loadingMore, setLoadingMore] = useState(false);
  const [suggestions, setSuggestions] = useState([]);
  const [topResults, setTopResults] = useState([]);
  const [showSuggest, setShowSuggest] = useState(false);
  const [history, setHistory] = useState(loadSearchHistory);
  const [loading, setLoading] = useState(false);
  const suggestTimerRef = useRef(null);
  const inputRef = useRef(null);

  useEffect(() => {
    const q = query.trim();
    clearTimeout(suggestTimerRef.current);
    if (q.length < 2) {
      setSuggestions([]);
      setTopResults([]);
      return;
    }
    suggestTimerRef.current = setTimeout(async () => {
      try {
        const r = await fetch(`/api/search?suggest=1&q=${encodeURIComponent(q)}&gl=${encodeURIComponent(prefs?.contentCountry || 'IN')}&hl=${encodeURIComponent(prefs?.contentLang || 'en')}`, {
          signal: AbortSignal.timeout(5000),
        });
        if (r.ok) {
          const d = await r.json();
          if (Array.isArray(d?.suggestions)) {
            setSuggestions(d.suggestions);
          }
          if (Array.isArray(d?.topResults)) {
            setTopResults(d.topResults);
          }
        }
      } catch {}
    }, 180);
    return () => clearTimeout(suggestTimerRef.current);
  }, [query]);

  const runSearch = async (qStr, searchType = type) => {
    const q = String(qStr || '').trim();
    if (!q) return;
    setQuery(q);
    setActiveQuery(q);
    setShowSuggest(false);
    setLoading(true);
    setStatus('');
    setContinuation('');
    setHistory((prev) => {
      const next = [q, ...prev.filter((x) => x.toLowerCase() !== q.toLowerCase())].slice(0, 12);
      localStorage.setItem(SEARCH_HIST_KEY, JSON.stringify(next));
      return next;
    });
    try {
      const res = await searchSongsPaged(q, searchType, {
        gl: prefs?.contentCountry || 'IN',
        hl: prefs?.contentLang || 'en',
      });
      let nextItems = Array.isArray(res?.items) ? res.items : [];
      const nextCont = res?.continuation || '';

      // Guarantee any Top Result shown in the live suggestion box for this query also appears in All / Songs
      if ((searchType === 'all' || searchType === 'song') && topResults.length > 0 && q.toLowerCase().includes(query.trim().toLowerCase())) {
        const existingIds = new Set(nextItems.map((it) => it.id));
        const missingTop = topResults
          .filter((tr) => tr?.id && !existingIds.has(tr.id) && (searchType === 'all' || !tr.itemType || tr.itemType === 'song'))
          .map((tr) => (searchType === 'all' ? { ...tr, isTopResult: true } : tr));
        if (missingTop.length > 0) {
          nextItems = [...missingTop, ...nextItems];
        }
      }

      setResults(nextItems);
      setContinuation(nextCont);
      setStatus(`${nextItems.length}${nextCont ? '+' : ''} results for "${q}"`);
    } catch (e) {
      setResults([]);
      setContinuation('');
      setStatus(`Search failed: ${e.message}`);
    } finally {
      setLoading(false);
    }
  };

  const loadMore = async () => {
    if (!continuation || !activeQuery || loadingMore) return;
    setLoadingMore(true);
    try {
      const res = await searchSongsPaged(activeQuery, type, {
        continuation,
        gl: prefs?.contentCountry || 'IN',
        hl: prefs?.contentLang || 'en',
      });
      const more = Array.isArray(res?.items) ? res.items : [];
      const nextCont = res?.continuation || '';
      setResults((prev) => {
        const seen = new Set(prev.map((x) => `${x.itemType || 'song'}:${x.id}`));
        const uniqueMore = more.filter((x) => {
          const k = `${x.itemType || 'song'}:${x.id}`;
          if (seen.has(k)) return false;
          seen.add(k);
          return true;
        });
        const combined = [...prev, ...uniqueMore];
        setStatus(`${combined.length}${nextCont ? '+' : ''} results for "${activeQuery}"`);
        return combined;
      });
      setContinuation(nextCont);
    } catch {}
    setLoadingMore(false);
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
          ref={inputRef}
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
            onClick={() => { setQuery(''); setActiveQuery(''); setResults([]); setContinuation(''); setSuggestions([]); setTopResults([]); setStatus(''); setShowSuggest(true); inputRef.current?.focus(); }}
          >
            <X size={16} />
          </button>
        )}
        <button type="submit" className="primary-btn compact">Go</button>
      </form>

      {showSuggest && (mergedSuggestions.length > 0 || topResults.length > 0) && !loading && (
        <div className="glass-card" style={{ padding: '6px 8px', display: 'flex', flexDirection: 'column', gap: 2 }}>
          {mergedSuggestions.map((item) => (
            <div
              key={`${item.isHistory ? 'h' : 's'}-${item.text}`}
              className="android-srow"
              style={{ padding: '9px 10px', borderRadius: 12, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 10 }}
              onClick={() => runSearch(item.text, type)}
            >
              {item.isHistory ? <History size={16} className="muted" /> : <Search size={16} className="muted" />}
              <span style={{ flex: 1, textAlign: 'left', fontSize: '0.9rem' }}>{item.text}</span>
              <button
                type="button"
                className="icon-btn tiny"
                aria-label="Fill query"
                onClick={(e) => {
                  e.stopPropagation();
                  setQuery(item.text);
                  setShowSuggest(true);
                  inputRef.current?.focus();
                }}
              >
                <ArrowUpLeft size={15} className="muted" />
              </button>
            </div>
          ))}

          {topResults.length > 0 && (
            <div style={{ marginTop: mergedSuggestions.length ? 8 : 2, paddingTop: 6, borderTop: mergedSuggestions.length ? '1px solid rgba(255,255,255,0.08)' : 'none' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '4px 10px 6px', fontSize: '0.82rem', fontWeight: 700, opacity: 0.78 }}>
                <span style={{ width: 2, height: 13, borderRadius: 2, background: 'var(--accent, #8ab4f8)' }} />
                <span>Top Results</span>
              </div>
              {topResults.map((t, idx) => (
                <div
                  key={`top-${t.id}-${idx}`}
                  className="android-srow"
                  style={{ padding: '8px 10px', borderRadius: 12, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 10 }}
                  {...getTrackMenuProps(t, openTrackMenu)}
                  onClick={() => {
                    setShowSuggest(false);
                    playTrack(t, topResults, idx);
                  }}
                >
                  <ArtImage
                    src={t.thumbnail}
                    fallback={t.rawThumbnail}
                    alt={t.title}
                    style={{ width: 42, height: 42, borderRadius: 8, objectFit: 'cover', flexShrink: 0 }}
                  />
                  <div style={{ flex: 1, minWidth: 0, textAlign: 'left' }}>
                    <div style={{ fontSize: '0.9rem', fontWeight: 600, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{t.title}</div>
                    <div className="muted" style={{ fontSize: '0.76rem', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      {t.artist || ''}{t.album ? ` • ${t.album}` : ''}{t.duration ? ` • ${fmtTime(t.duration)}` : ''}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="icon-btn tiny"
                    aria-label="More options"
                    onClick={(e) => {
                      e.stopPropagation();
                      openTrackMenu(t, e.clientX, e.clientY);
                    }}
                  >
                    <MoreVertical size={16} />
                  </button>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      <div className="chip-strip">
        {[
          { id: 'all', label: 'All' },
          { id: 'song', label: 'Songs' },
          { id: 'video', label: 'Videos' },
          { id: 'album', label: 'Albums' },
          { id: 'artist', label: 'Artists' },
          { id: 'community_playlist', label: 'Community Playlists' },
          { id: 'playlist', label: 'Playlists' },
        ].map((cat) => {
          const active = type === cat.id;
          return (
            <button
              key={cat.id}
              type="button"
              className={`mood-chip ${active ? 'active' : ''}`}
              onClick={() => { setType(cat.id); if (query.trim()) runSearch(query, cat.id); }}
            >
              {active && (
                <motion.span
                  layoutId="searchTypeBg"
                  className="chip-bg"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                />
              )}
              <span className="chip-label">{cat.label}</span>
            </button>
          );
        })}
      </div>

      {loading && <div className="muted small">Searching YouTube Music...</div>}
      {!loading && status && <div className="muted small">{status}</div>}

      {!loading && results.length === 0 && !query.trim() && (
        <div className="view-stack" style={{ gap: 16 }}>
          {history.length > 0 && (
            <div className="glass-card pad stack" style={{ gap: 8 }}>
              <div className="section-head">
                <strong>Recent Searches</strong>
                <button
                  type="button"
                  className="pill-btn compact-pill"
                  onClick={() => {
                    setHistory([]);
                    localStorage.removeItem(SEARCH_HIST_KEY);
                  }}
                >
                  Clear
                </button>
              </div>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {history.map((h) => (
                  <div
                    key={`hist-chip-${h}`}
                    className="mood-chip"
                    style={{ display: 'inline-flex', alignItems: 'center', gap: 6, padding: '6px 10px', cursor: 'pointer' }}
                    onClick={() => runSearch(h, type)}
                  >
                    <History size={13} className="muted" />
                    <span style={{ fontSize: '0.84rem' }}>{h}</span>
                    <button
                      type="button"
                      className="icon-btn tiny"
                      aria-label={`Remove ${h}`}
                      onClick={(e) => {
                        e.stopPropagation();
                        setHistory((prev) => {
                          const next = prev.filter((x) => x !== h);
                          localStorage.setItem(SEARCH_HIST_KEY, JSON.stringify(next));
                          return next;
                        });
                      }}
                    >
                      <X size={12} />
                    </button>
                  </div>
                ))}
              </div>
            </div>
          )}

          <div>
            <div className="section-head"><h3>Browse Moods &amp; Genres</h3></div>
            <div className="chip-strip">
              {[
                'Trending Music',
                'Bollywood Romantic',
                'Punjabi Hits',
                'English Pop',
                'Lo-Fi Chill',
                'Workout Phonk',
                'Party Mix',
                '90s Classics',
              ].map((mood) => (
                <button
                  key={mood}
                  type="button"
                  className="mood-chip"
                  onClick={() => runSearch(mood, type)}
                >
                  <span className="chip-label">{mood}</span>
                </button>
              ))}
            </div>
          </div>

          {([...(recent || []), ...(homeFeed || [])].length > 0) && (
            <div>
              <div className="section-head"><h3>Recommended Songs &amp; Albums</h3></div>
              <div className="pick-row">
                {[...(recent || []), ...(homeFeed || [])]
                  .filter((t, i, arr) => t?.id && arr.findIndex((x) => x.id === t.id) === i)
                  .slice(0, 12)
                  .map((t, idx, list) => (
                    <div
                      key={`rec-${t.id}`}
                      className="pick-card"
                      {...getTrackMenuProps(t, openTrackMenu)}
                      onClick={() => playTrack(t, list, idx)}
                    >
                      <div className="pick-art-wrap">
                        <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                      </div>
                      <div className="pick-title">{t.title}</div>
                      <div className="pick-sub">{t.artist || ''}</div>
                    </div>
                  ))}
              </div>
            </div>
          )}
        </div>
      )}

      {(() => {
        const playableTracks = results.filter((x) => !x.itemType || x.itemType === 'song');
        const renderRow = (t, i) => {
          const kind = t.itemType || (type === 'video' ? 'video' : 'song');
          const isCollection = kind === 'album' || kind === 'playlist';
          const isArtist = kind === 'artist';
          const playIdx = Math.max(0, playableTracks.findIndex((x) => x.id === t.id));
          return (
            <motion.div
              key={`${t.id}-${i}`}
              className={`track-row ${currentTrack?.id === t.id ? 'active-track' : ''}`}
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.18, delay: Math.min(i * 0.015, 0.22) }}
              whileTap={{ scale: 0.985 }}
              {...(!isArtist && !isCollection ? getTrackMenuProps(t, openTrackMenu) : {})}
              onClick={() => {
                if (isArtist) return openArtist(t.title, t.browseId || t.id);
                if (isCollection) return openBrowseItem(t);
                if (kind === 'video') return openVideo(t.id);
                return playTrack(t, playableTracks.length ? playableTracks : [t], playIdx);
              }}
            >
              <ArtImage
                src={t.thumbnail}
                fallback={t.rawThumbnail}
                alt={t.title}
                style={isArtist ? { borderRadius: '50%' } : undefined}
              />
              <div className="track-info">
                <div className="track-title">{t.title}</div>
                <div className="track-sub">
                  {t.isTopResult ? 'Top Result • ' : ''}
                  {t.artist || (isArtist ? 'Artist' : isCollection ? (kind === 'album' ? 'Album' : 'Playlist') : '')}
                  {!isArtist && !isCollection && t.album ? ` • ${t.album}` : ''}
                  {t.duration ? ` • ${fmtTime(t.duration)}` : ''}
                </div>
              </div>
              {!isArtist && !isCollection && (
                <>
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
                </>
              )}
            </motion.div>
          );
        };

        if (type === 'all' && results.length > 0) {
          const topItems = results.filter((r) => r.isTopResult);
          const rest = results.filter((r) => !r.isTopResult);
          const sections = [
            { key: 'top', label: 'Top Result', tab: null, items: topItems },
            { key: 'song', label: 'Songs', tab: 'song', items: rest.filter((r) => !r.itemType || r.itemType === 'song') },
            { key: 'video', label: 'Videos', tab: 'video', items: rest.filter((r) => r.itemType === 'video') },
            { key: 'album', label: 'Albums', tab: 'album', items: rest.filter((r) => r.itemType === 'album') },
            { key: 'artist', label: 'Artists', tab: 'artist', items: rest.filter((r) => r.itemType === 'artist') },
            { key: 'playlist', label: 'Playlists', tab: 'playlist', items: rest.filter((r) => r.itemType === 'playlist') },
          ].filter((s) => s.items.length > 0);

          return (
            <div className="view-stack" style={{ gap: 16 }}>
              {sections.map((sec) => (
                <div key={sec.key} className="stack" style={{ gap: 6 }}>
                  <div className="section-head">
                    <h3>
                      {sec.label}{' '}
                      <span className="muted" style={{ fontSize: '0.82rem', fontWeight: 500 }}>
                        ({sec.items.length})
                      </span>
                    </h3>
                    {sec.tab && (
                      <button
                        type="button"
                        className="pill-btn compact-pill"
                        onClick={() => { setType(sec.tab); runSearch(activeQuery || query, sec.tab); }}
                      >
                        See all
                      </button>
                    )}
                  </div>
                  <div className="track-list">
                    {sec.items.map((t, i) => renderRow(t, i))}
                  </div>
                </div>
              ))}
            </div>
          );
        }

        return (
          <div className="track-list">
            {results.map((t, i) => renderRow(t, i))}
          </div>
        );
      })()}

      {!loading && continuation && (
        <div style={{ display: 'flex', justifyContent: 'center', padding: '12px 0 24px' }}>
          <button
            type="button"
            className="pill-btn"
            disabled={loadingMore}
            onClick={loadMore}
          >
            {loadingMore ? 'Loading more...' : 'Load more results'}
          </button>
        </div>
      )}
    </div>
  );
}
