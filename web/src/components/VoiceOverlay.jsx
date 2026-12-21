import React from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Mic, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

export default function VoiceOverlay() {
  const { voiceState, setVoiceState, wakeWordActive, toggleWakeWord } = usePlayer();

  return (
    <AnimatePresence>
      {voiceState.open && (
        <motion.div
          className="voice-overlay"
          initial={{ opacity: 0, y: 24, x: '-50%', scale: 0.94 }}
          animate={{ opacity: 1, y: 0, x: '-50%', scale: 1 }}
          exit={{ opacity: 0, y: 24, x: '-50%', scale: 0.94 }}
          transition={{ type: 'spring', stiffness: 380, damping: 28 }}
        >
          <div className="voice-card">
            <div className="voice-orb">
              <Mic size={20} />
            </div>
            <div className="voice-copy">
              <div className="voice-title">{voiceState.title}</div>
              <div className="voice-text">{voiceState.text}</div>
            </div>
            {wakeWordActive && (
              <button
                type="button"
                className="pill-btn compact-pill"
                onClick={toggleWakeWord}
                title="Stop wake word"
              >
                Stop Wake
              </button>
            )}
            <button
              type="button"
              className="icon-btn"
              aria-label="Close voice overlay"
              onClick={() => setVoiceState((v) => ({ ...v, open: false }))}
            >
              <X size={19} />
            </button>
          </div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
