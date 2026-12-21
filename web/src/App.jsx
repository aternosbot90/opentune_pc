import React, { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Sparkles } from 'lucide-react';
import { PlayerProvider, usePlayer } from './context/PlayerContext';
import TopBar from './components/TopBar';
import BottomNav from './components/BottomNav';
import MiniPlayer from './components/MiniPlayer';
import FullPlayer from './components/FullPlayer';
import SettingsModal from './components/SettingsModal';
import LoginModal from './components/LoginModal';
import VoiceOverlay from './components/VoiceOverlay';
import HomeView from './views/HomeView';
import SearchView from './views/SearchView';
import LibraryView from './views/LibraryView';
import VideoView from './views/VideoView';
import AiView from './views/AiView';
import HistoryView from './views/HistoryView';
import StatsView from './views/StatsView';

const VIEWS = {
  home: HomeView,
  search: SearchView,
  library: LibraryView,
  video: VideoView,
  ai: AiView,
  history: HistoryView,
  stats: StatsView,
};

function AppShell() {
  const { activeView, setActiveView, toastMsg } = usePlayer();
  const ActiveComponent = VIEWS[activeView] || HomeView;
  const mainRef = useRef(null);
  const [scrollThumb, setScrollThumb] = useState({ top: 0, height: 42, visible: false });
  const scrollHideRef = useRef(null);

  const handleScroll = () => {
    const el = mainRef.current;
    if (!el) return;
    const { scrollTop, scrollHeight, clientHeight } = el;
    if (scrollHeight <= clientHeight + 4) {
      setScrollThumb((s) => ({ ...s, visible: false }));
      return;
    }
    const trackH = Math.max(80, clientHeight - 170);
    const thumbH = Math.max(36, Math.min(84, (clientHeight / scrollHeight) * trackH));
    const maxTop = Math.max(0, trackH - thumbH);
    const pct = scrollTop / Math.max(1, scrollHeight - clientHeight);
    setScrollThumb({ top: pct * maxTop, height: thumbH, visible: true });
    clearTimeout(scrollHideRef.current);
    scrollHideRef.current = setTimeout(() => {
      setScrollThumb((s) => ({ ...s, visible: false }));
    }, 1000);
  };

  useEffect(() => {
    if (mainRef.current) mainRef.current.scrollTop = 0;
  }, [activeView]);

  return (
    <>
      <div className="ambient-bg" aria-hidden="true">
        <div className="ambient-blob b1" />
        <div className="ambient-blob b2" />
        <div className="ambient-blob b3" />
        <div className="ambient-blob b4" />
        <div className="ambient-blob b5" />
        <div className="ambient-fade" />
      </div>

      <div className="app-shell">
        <TopBar />
        <div className="main-wrap">
          <main className="main-content" ref={mainRef} onScroll={handleScroll}>
            <AnimatePresence mode="wait">
              <motion.div
                key={activeView}
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -6 }}
                transition={{ duration: 0.16, ease: [0.22, 1, 0.36, 1] }}
              >
                <ActiveComponent />
              </motion.div>
            </AnimatePresence>
          </main>
          <div className="custom-scroll-track" aria-hidden="true">
            <div
              className="custom-scroll-thumb"
              style={{
                transform: `translateY(${scrollThumb.top}px)`,
                height: `${scrollThumb.height}px`,
                opacity: scrollThumb.visible ? 0.92 : 0,
              }}
            />
          </div>
        </div>

        <AnimatePresence>
          {activeView !== 'ai' && activeView !== 'video' && (
            <motion.button
              type="button"
              className="fab-ai"
              aria-label="OpenTune AI"
              initial={{ opacity: 0, scale: 0.7 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={{ opacity: 0, scale: 0.7 }}
              whileTap={{ scale: 0.9 }}
              onClick={() => setActiveView('ai')}
            >
              <Sparkles size={21} />
            </motion.button>
          )}
        </AnimatePresence>

        <MiniPlayer />
        <BottomNav />
      </div>

      <FullPlayer />
      <SettingsModal />
      <LoginModal />
      <VoiceOverlay />

      <AnimatePresence>
        {toastMsg && (
          <motion.div
            key="toast"
            className="toast"
            initial={{ opacity: 0, y: -16, x: '-50%', scale: 0.94 }}
            animate={{ opacity: 1, y: 0, x: '-50%', scale: 1 }}
            exit={{ opacity: 0, y: -16, x: '-50%', scale: 0.94 }}
            transition={{ type: 'spring', stiffness: 400, damping: 28 }}
          >
            {toastMsg}
          </motion.div>
        )}
      </AnimatePresence>
    </>
  );
}

export default function App() {
  return (
    <PlayerProvider>
      <AppShell />
    </PlayerProvider>
  );
}
