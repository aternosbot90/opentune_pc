import React, { useEffect, useMemo, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  ChevronDown,
  Download,
  FileText,
  Heart,
  ListMusic,
  Mic,
  MoreHorizontal,
  Pause,
  Play,
  Repeat,
  Repeat1,
  Share2,
  Shuffle,
  SkipBack,
  SkipForward,
  Sparkles,
  Trash2,
  Video,
} from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { fetchLyricsData, fmtTime } from '../lib/media';
import ArtImage from './ArtImage';
import SeekSlider from './SeekSlider';

export default function FullPlayer() {
  const {
    playerOpen,
    setPlayerOpen,
    currentTrack,
    isPlaying,
    isShuffle,
    setIsShuffle,
    repeatMode,
    cycleRepeat,
    currentTime,
    duration,
    seekTo,
    queue,
    queueIndex,
    liked,
    prefs,
    playTrack,
    togglePlayback,
    playNext,
    playPrev,
    toggleLike,
    clearQueue,
    downloadTrack,
    setActiveView,
    setSettingsOpen,
    triggerVoiceMic,
    toast,
  } = usePlayer();

  const [overlay, setOverlay] = useState('none'); // 'none' | 'lyrics' | 'queue'
  const [lyrics, setLyrics] = useState({ trackId: '', lines: [], plain: '', provider: '', loading: false });
  const activeLineRef = useRef(null);

  const isLiked = currentTrack && liked.some((x) => x.id === currentTrack.id);
  const nextTrack = queue[queueIndex + 1];
  const totalQueueSec = useMemo(() => queue.reduce((s, t) => s + (Number(t.duration) || 0), 0), [queue]);

  const loadLyrics = async (force = false) => {
    if (!currentTrack) return;
    if (!force && lyrics.trackId === currentTrack.id && (lyrics.lines.length || lyrics.plain)) return;
    setLyrics({ trackId: currentTrack.id, lines: [], plain: '', provider: '', loading: true });
    const data = await fetchLyricsData(
      currentTrack.title,
      currentTrack.artist,
      prefs.lyricsProvider || 'auto',
      currentTrack.duration
    );
    setLyrics({ ...data, trackId: currentTrack.id, loading: false });
  };

  useEffect(() => {
    if (playerOpen && overlay === 'lyrics' && currentTrack) {
      loadLyrics(false);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [playerOpen, overlay, currentTrack?.id]);

  const activeLyricIdx = useMemo(() => {
    if (!lyrics.lines.length) return -1;
    const t = currentTime + (prefs.lyricsOffset || 0);
    let idx = -1;
    for (let i = 0; i < lyrics.lines.length; i++) {
      if (t >= lyrics.lines[i].time) idx = i;
      else break;
    }
    return idx;
  }, [lyrics.lines, currentTime, prefs.lyricsOffset]);

  useEffect(() => {
    if (overlay === 'lyrics' && activeLineRef.current) {
      activeLineRef.current.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, [activeLyricIdx, overlay]);

  const handleShare = async () => {
    if (!currentTrack) return;
    const url = currentTrack.id.startsWith('itunes_')
      ? location.href
      : `https://music.youtube.com/watch?v=${currentTrack.id}`;
    try {
      if (navigator.share) await navigator.share({ title: currentTrack.title, text: `${currentTrack.title} - ${currentTrack.artist || ''}`, url });
      else { await navigator.clipboard.writeText(url); toast('Link copied'); }
    } catch {}
  };

  const toggleOverlay = (mode) => setOverlay((prev) => (prev === mode ? 'none' : mode));

  return (
    <AnimatePresence>
      {playerOpen && currentTrack && (
        <motion.div
          key="player-sheet-backdrop"
          className="sheet-backdrop player-sheet-backdrop"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.22 }}
          onClick={(e) => { if (e.target === e.currentTarget) setPlayerOpen(false); }}
        >
          <motion.div
            key="player-card"
            className="sheet-card player-card"
            initial={{ y: '100%' }}
            animate={{ y: 0 }}
            exit={{ y: '100%' }}
            transition={{ type: 'spring', stiffness: 320, damping: 32 }}
            drag="y"
            dragConstraints={{ top: 0, bottom: 0 }}
            dragElastic={{ top: 0, bottom: 0.35 }}
            onDragEnd={(_, info) => {
              if (info.offset.y > 120 || info.velocity.y > 600) setPlayerOpen(false);
            }}
          >
            {/* Dynamic Album-Art Background */}
            <div className="np-bg-layer" aria-hidden="true">
              <ArtImage src={currentTrack.thumbnail} fallback={currentTrack.rawThumbnail} alt="" />
              <div className="np-bg-glow" />
              <div className="np-bg-scrim" />
            </div>

            <div className="np-content">
              <div className="np-drag-handle" />

              {/* Top Bar */}
              <div className="sheet-head">
                <button type="button" className="icon-btn glass-icon" aria-label="Collapse" onClick={() => setPlayerOpen(false)}>
                  <ChevronDown size={22} />
                </button>
                <div className="np-topbar-center">
                  <span className="np-topbar-label">Now Playing</span>
                  <span className="np-topbar-sub">{currentTrack.title}</span>
                </div>
                <button type="button" className="icon-btn glass-icon" aria-label="Download" onClick={() => downloadTrack(currentTrack)}>
                  <Download size={19} />
                </button>
              </div>

              {/* Mutually Exclusive Animated Stage Slot */}
              <div className="np-stage-slot" onPointerDownCapture={(e) => e.stopPropagation()}>
                <AnimatePresence mode="wait">
                  {overlay === 'none' && (
                    <motion.div
                      key="stage-art"
                      className="np-art-stage"
                      initial={{ opacity: 0, scale: 0.9 }}
                      animate={{ opacity: 1, scale: 1 }}
                      exit={{ opacity: 0, scale: 0.92 }}
                      transition={{ duration: 0.24, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-art-glow-halo" aria-hidden="true" />
                      <motion.div
                        animate={{ scale: isPlaying ? 1 : 0.91 }}
                        transition={{ type: 'spring', stiffness: 280, damping: 24 }}
                        style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '100%' }}
                      >
                        <ArtImage
                          src={currentTrack.thumbnail}
                          fallback={currentTrack.rawThumbnail}
                          alt={currentTrack.title}
                          className="np-art"
                          loading="eager"
                        />
                      </motion.div>
                    </motion.div>
                  )}

                  {overlay === 'lyrics' && (
                    <motion.div
                      key="stage-lyrics"
                      className="np-overlay-stage"
                      initial={{ opacity: 0, y: 18 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -14 }}
                      transition={{ duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-overlay-head">
                        <div>
                          <strong>Synced Lyrics</strong>
                          <span className="lyrics-provider-badge">
                            {lyrics.loading
                              ? 'Loading...'
                              : lyrics.provider
                              ? `${lyrics.provider}${lyrics.lines.length ? ' • Synced' : ' • Plain'}`
                              : 'Not found'}
                          </span>
                        </div>
                        <div className="btn-row">
                          <button type="button" className="pill-btn compact-pill" onClick={() => loadLyrics(true)}>Reload</button>
                          <button
                            type="button"
                            className="pill-btn compact-pill"
                            onClick={() => { setPlayerOpen(false); setActiveView('ai'); }}
                          >
                            Translate
                          </button>
                        </div>
                      </div>
                      <div className="np-lyrics-scroll">
                        {lyrics.loading && <div className="muted small" style={{ padding: '12px 0' }}>Fetching synced lyrics...</div>}
                        {!lyrics.loading && lyrics.lines.length > 0 && lyrics.lines.map((line, i) => {
                          const isActive = i === activeLyricIdx;
                          const isPast = activeLyricIdx >= 0 && i < activeLyricIdx;
                          return (
                            <div
                              key={`${line.time}-${i}`}
                              ref={isActive ? activeLineRef : null}
                              className={`lyric-line ${isActive ? 'active' : isPast ? 'past' : ''}`}
                              onClick={() => seekTo(line.time)}
                            >
                              {line.text}
                            </div>
                          );
                        })}
                        {!lyrics.loading && !lyrics.lines.length && lyrics.plain && (
                          <pre className="lyric-plain">{lyrics.plain}</pre>
                        )}
                        {!lyrics.loading && !lyrics.lines.length && !lyrics.plain && (
                          <div className="muted small" style={{ padding: '12px 0' }}>
                            No lyrics found across LRCLIB, NetEase, KuGou, or Lyrics.ovh.
                          </div>
                        )}
                      </div>
                    </motion.div>
                  )}

                  {overlay === 'queue' && (
                    <motion.div
                      key="stage-queue"
                      className="np-overlay-stage"
                      initial={{ opacity: 0, y: 18 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -14 }}
                      transition={{ duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-queue-stats glass-card">
                        <span>{queue.length} songs</span>
                        <span className="muted">{fmtTime(totalQueueSec)}</span>
                      </div>
                      <div className="np-queue-modes">
                        <button type="button" className={`q-mode-btn ${isShuffle ? 'active' : ''}`} onClick={() => setIsShuffle((s) => !s)} aria-label="Shuffle">
                          <Shuffle size={18} />
                        </button>
                        <button type="button" className={`q-mode-btn ${repeatMode !== 'none' ? 'active' : ''}`} onClick={cycleRepeat} aria-label="Repeat">
                          {repeatMode === 'one' ? <Repeat1 size={18} /> : <Repeat size={18} />}
                        </button>
                        <button type="button" className="q-mode-btn" onClick={clearQueue} aria-label="Clear Queue">
                          <Trash2 size={18} />
                        </button>
                      </div>
                      <div className="np-queue-scroll">
                        {queue.length > 0 ? queue.map((t, i) => (
                          <div
                            key={`${t.id}-${i}`}
                            className={`track-row ${i === queueIndex ? 'active-track' : ''}`}
                            onClick={() => playTrack(t, queue, i)}
                          >
                            <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                            <div className="track-info">
                              <div className="track-title">{t.title}</div>
                              <div className="track-sub">{t.artist || ''}{t.duration ? ` • ${fmtTime(t.duration)}` : ''}</div>
                            </div>
                          </div>
                        )) : <div className="muted small">Queue is empty.</div>}
                      </div>
                    </motion.div>
                  )}
                </AnimatePresence>
              </div>

              {/* Track Title + V4 Action Tiles */}
              <div className="np-header-row">
                <div className="np-meta">
                  <h2>{currentTrack.title}</h2>
                  <p>{currentTrack.artist || 'OpenTune'}</p>
                </div>
                <div className="np-top-actions">
                  <motion.button type="button" whileTap={{ scale: 0.88 }} className="v4-action-tile" aria-label="Share" onClick={handleShare}>
                    <Share2 size={19} />
                  </motion.button>
                  <motion.button
                    type="button"
                    whileTap={{ scale: 0.85 }}
                    className={`v4-action-tile ${isLiked ? 'liked' : ''}`}
                    aria-label="Like"
                    onClick={() => toggleLike(currentTrack)}
                  >
                    <Heart size={19} fill={isLiked ? 'currentColor' : 'none'} />
                  </motion.button>
                  <motion.button type="button" whileTap={{ scale: 0.88 }} className="v4-action-tile" aria-label="Appearance" onClick={() => setSettingsOpen(true)}>
                    <MoreHorizontal size={20} />
                  </motion.button>
                </div>
              </div>

              {/* Styled Seekbar */}
              <div onPointerDownCapture={(e) => e.stopPropagation()}>
                <SeekSlider
                  currentTime={currentTime}
                  duration={duration}
                  style={prefs.sliderStyle}
                  isPlaying={isPlaying}
                  onSeek={seekTo}
                />
              </div>
              <div className="time-row">
                <span>{fmtTime(currentTime)}</span>
                <span className="quality-badge">{currentTrack.previewUrl ? 'AAC PREVIEW' : 'OPUS HQ'}</span>
                <span>{fmtTime(duration)}</span>
              </div>

              {/* V8 Up Next Strip */}
              {prefs.playerStyle === 'v8' && nextTrack && (
                <div className="np-upnext-strip" onClick={() => toggleOverlay('queue')}>
                  <ArtImage src={nextTrack.thumbnail} fallback={nextTrack.rawThumbnail} alt="" />
                  <span>Up next: {nextTrack.title}</span>
                </div>
              )}

              {/* Playback Controls */}
              <div className="controls-row">
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className={`ctrl-btn small-sq ${isShuffle ? 'active' : ''}`}
                  aria-label="Shuffle"
                  onClick={() => setIsShuffle((s) => !s)}
                >
                  <Shuffle size={20} />
                </motion.button>
                <motion.button type="button" whileTap={{ scale: 0.88 }} className="ctrl-btn large-sq" aria-label="Previous" onClick={playPrev}>
                  <SkipBack size={25} fill="currentColor" />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.9 }}
                  className={`play-fab ${isPlaying ? 'playing' : ''}`}
                  aria-label={isPlaying ? 'Pause' : 'Play'}
                  onClick={togglePlayback}
                >
                  {isPlaying ? <Pause size={34} fill="currentColor" /> : <Play size={34} fill="currentColor" style={{ marginLeft: 3 }} />}
                </motion.button>
                <motion.button type="button" whileTap={{ scale: 0.88 }} className="ctrl-btn large-sq" aria-label="Next" onClick={playNext}>
                  <SkipForward size={25} fill="currentColor" />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className={`ctrl-btn small-sq ${repeatMode !== 'none' ? 'active' : ''}`}
                  aria-label="Repeat"
                  onClick={cycleRepeat}
                >
                  {repeatMode === 'one' ? <Repeat1 size={20} /> : <Repeat size={20} />}
                </motion.button>
              </div>

              {/* 3 Pill Action Buttons */}
              <div className="player-action-pills">
                <button type="button" className="player-chip" onClick={() => { setPlayerOpen(false); setActiveView('video'); }}>
                  <Video size={16} />
                  <span>Video</span>
                </button>
                <button type="button" className="player-chip" onClick={() => { setPlayerOpen(false); setActiveView('ai'); }}>
                  <Sparkles size={16} />
                  <span>Ask AI</span>
                </button>
                <button type="button" className="player-chip" onClick={() => triggerVoiceMic()}>
                  <Mic size={16} />
                  <span>Voice</span>
                </button>
              </div>

              {/* Bottom Bar: Queue / Download / Lyrics */}
              <div className="player-bottom-bar">
                <button type="button" className={`player-bar-btn ${overlay === 'queue' ? 'active' : ''}`} onClick={() => toggleOverlay('queue')}>
                  <ListMusic size={18} />
                  <span>Queue</span>
                </button>
                <button type="button" className="icon-btn glass-icon" aria-label="Download song" onClick={() => downloadTrack(currentTrack)}>
                  <Download size={19} />
                </button>
                <button type="button" className={`player-bar-btn ${overlay === 'lyrics' ? 'active' : ''}`} onClick={() => toggleOverlay('lyrics')}>
                  <FileText size={18} />
                  <span>Lyrics</span>
                </button>
              </div>
            </div>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
