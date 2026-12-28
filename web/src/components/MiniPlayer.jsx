import React, { useEffect, useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { HeartIcon, Music2Icon } from '@animateicons/react/lucide';
import { BcBackwardIcon, BcForwardIcon, BcPlayPauseIcon } from './AnimatedTransportIcons';
import { usePlayer } from '../context/PlayerContext';
import { fetchLyricsData } from '../lib/media';
import ArtImage from './ArtImage';

function parseCustomLrc(raw) {
  const lines = [];
  String(raw || '').split(/\r?\n/).forEach((row) => {
    const m = row.match(/^\s*\[(\d{1,2}):(\d{2}(?:\.\d{1,3})?)\]\s*(.*)$/);
    if (m) {
      const time = Number(m[1]) * 60 + Number(m[2]);
      const text = m[3].trim();
      if (text) lines.push({ time, text });
    }
  });
  return lines.sort((a, b) => a.time - b.time);
}

export default function MiniPlayer() {
  const {
    currentTrack,
    isPlaying,
    currentTime,
    duration,
    liked,
    prefs,
    togglePlayback,
    toggleLike,
    playNext,
    playPrev,
    setPlayerOpen,
  } = usePlayer();

  const [lyricLines, setLyricLines] = useState([]);
  const [prevPulse, setPrevPulse] = useState(0);
  const [nextPulse, setNextPulse] = useState(0);

  useEffect(() => {
    if (!currentTrack?.id) { setLyricLines([]); return; }
    let cancelled = false;
    const loadForMini = () => {
      const saved = localStorage.getItem(`opentune_web_custom_lyrics_${currentTrack.id}`);
      if (saved) {
        setLyricLines(parseCustomLrc(saved));
        return;
      }
      setLyricLines([]);
      fetchLyricsData(
        currentTrack.title,
        currentTrack.artist,
        prefs?.lyricsProvider || 'auto',
        currentTrack.duration
      ).then((res) => {
        if (!cancelled && Array.isArray(res?.lines)) {
          setLyricLines(res.lines);
        }
      }).catch(() => {});
    };
    loadForMini();

    const onLyricsUpdated = (e) => {
      if (e?.detail?.trackId !== currentTrack.id) return;
      if (Array.isArray(e.detail.lines)) {
        setLyricLines(e.detail.lines);
      } else {
        loadForMini();
      }
    };
    window.addEventListener('opentune:lyrics-updated', onLyricsUpdated);
    return () => {
      cancelled = true;
      window.removeEventListener('opentune:lyrics-updated', onLyricsUpdated);
    };
  }, [currentTrack?.id, currentTrack?.title, currentTrack?.artist, currentTrack?.duration, prefs?.lyricsProvider]);

  const activeLyric = useMemo(() => {
    if (!lyricLines.length) return '';
    const t = currentTime + (prefs?.lyricsOffset || 0);
    let idx = 0;
    for (let i = 0; i < lyricLines.length; i++) {
      if (t >= lyricLines[i].time) idx = i;
      else break;
    }
    return lyricLines[idx]?.text || '';
  }, [lyricLines, currentTime, prefs?.lyricsOffset]);

  const isLiked = currentTrack && liked.some((x) => x.id === currentTrack.id);
  const pct = duration > 0 ? Math.min(100, (currentTime / duration) * 100) : 0;

  return (
    <AnimatePresence>
      {currentTrack && (
        <div className="mini-player-anchor">
          <motion.div
            key="mini-player"
            className="mini-player"
            initial={{ opacity: 0, y: 36, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, x: 0, scale: 1 }}
            exit={{ opacity: 0, y: 36, scale: 0.96 }}
            transition={{ type: 'spring', stiffness: 360, damping: 30 }}
            drag="x"
            dragConstraints={{ left: 0, right: 0 }}
            dragSnapToOrigin
            dragElastic={0.22}
            onDragEnd={(_, info) => {
              if (info.offset.x < -70) playNext();
              else if (info.offset.x > 70) playPrev();
            }}
          >
          <div className="mini-progress-track">
            <div className="mini-progress-fill" style={{ width: `${pct}%` }} />
          </div>
          <div className="mini-art-ring" onClick={() => setPlayerOpen(true)}>
            <ArtImage src={currentTrack.thumbnail} fallback={currentTrack.rawThumbnail} alt={currentTrack.title} />
          </div>
          <div className="mini-meta" onClick={() => setPlayerOpen(true)}>
            <div className="mini-title">{currentTrack.title}</div>
            <div className="mini-artist">
              <span className="mini-artist-name">{currentTrack.artist || 'OpenTune'}</span>
              {activeLyric && <span className="mini-lyric-mobile"> • {activeLyric}</span>}
            </div>
          </div>

          {activeLyric && (
            <div className="mini-lyric-center" onClick={() => setPlayerOpen(true)} title={activeLyric}>
              <Music2Icon size={13} className="mini-lyric-icon" animate={isPlaying} />
              <AnimatePresence mode="wait">
                <motion.span
                  key={activeLyric}
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -6 }}
                  transition={{ duration: 0.2 }}
                  className="mini-lyric-text"
                >
                  {activeLyric}
                </motion.span>
              </AnimatePresence>
            </div>
          )}

          <div className="mini-controls">
            <motion.button
              type="button"
              className="icon-btn mini-ctrl-btn"
              aria-label="Previous song"
              whileTap={{ scale: 0.85 }}
              onClick={() => { setPrevPulse((p) => p + 1); playPrev(); }}
            >
              <BcBackwardIcon size={18} pulse={prevPulse} />
            </motion.button>
            <motion.button
              type="button"
              className={`mini-cookie-play ${isPlaying ? 'playing' : ''}`}
              aria-label={isPlaying ? 'Pause' : 'Play'}
              whileTap={{ scale: 0.88 }}
              onClick={togglePlayback}
            >
              <BcPlayPauseIcon playing={isPlaying} size={19} />
            </motion.button>
            <motion.button
              type="button"
              className="icon-btn mini-ctrl-btn"
              aria-label="Next song"
              whileTap={{ scale: 0.85 }}
              onClick={() => { setNextPulse((p) => p + 1); playNext(); }}
            >
              <BcForwardIcon size={18} pulse={nextPulse} />
            </motion.button>
            <motion.button
              type="button"
              className="icon-btn mini-ctrl-btn mini-like-btn"
              aria-label="Like"
              whileHover={{ scale: 1.15 }}
              whileTap={{ scale: 0.8 }}
              animate={isLiked ? { scale: [1, 1.32, 1] } : { scale: 1 }}
              transition={{ type: 'spring', stiffness: 420, damping: 18 }}
              onClick={() => toggleLike(currentTrack)}
              style={{ color: isLiked ? '#ff5c72' : undefined }}
            >
              <HeartIcon size={18} fill={isLiked ? 'currentColor' : 'none'} animate={isLiked} animateOnHover animateOnTap />
            </motion.button>
          </div>
          </motion.div>
        </div>
      )}
    </AnimatePresence>
  );
}
