import React from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Heart, Pause, Play } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import ArtImage from './ArtImage';

export default function MiniPlayer() {
  const {
    currentTrack,
    isPlaying,
    currentTime,
    duration,
    liked,
    togglePlayback,
    toggleLike,
    playNext,
    playPrev,
    setPlayerOpen,
  } = usePlayer();

  const isLiked = currentTrack && liked.some((x) => x.id === currentTrack.id);
  const pct = duration > 0 ? Math.min(100, (currentTime / duration) * 100) : 0;

  return (
    <AnimatePresence>
      {currentTrack && (
        <motion.div
          key="mini-player"
          className="mini-player"
          initial={{ opacity: 0, y: 36, x: '-50%', scale: 0.96 }}
          animate={{ opacity: 1, y: 0, x: '-50%', scale: 1 }}
          exit={{ opacity: 0, y: 36, x: '-50%', scale: 0.96 }}
          transition={{ type: 'spring', stiffness: 360, damping: 30 }}
          drag="x"
          dragConstraints={{ left: 0, right: 0 }}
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
            <div className="mini-artist">{currentTrack.artist || 'OpenTune'}</div>
          </div>
          <motion.button
            type="button"
            className="icon-btn"
            aria-label="Like"
            whileTap={{ scale: 0.8 }}
            onClick={() => toggleLike(currentTrack)}
            style={{ color: isLiked ? '#ff5c72' : undefined }}
          >
            <Heart size={20} fill={isLiked ? 'currentColor' : 'none'} />
          </motion.button>
          <motion.button
            type="button"
            className={`mini-cookie-play ${isPlaying ? 'playing' : ''}`}
            aria-label={isPlaying ? 'Pause' : 'Play'}
            whileTap={{ scale: 0.88 }}
            onClick={togglePlayback}
          >
            {isPlaying ? <Pause size={20} fill="currentColor" /> : <Play size={20} fill="currentColor" style={{ marginLeft: 2 }} />}
          </motion.button>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
