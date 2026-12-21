import React from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Sparkles } from 'lucide-react';
import { PlayerProvider, usePlayer } from './context/PlayerContext';
import TopBar from './components/TopBar';
import BottomNav from './components/BottomNav';
import MiniPlayer from './components/MiniPlayer';
import FullPlayer from './components/FullPlayer';
import SettingsModal from './components/SettingsModal';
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
        <main className="main-content">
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
