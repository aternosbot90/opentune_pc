import React, { Suspense, lazy, useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { playMotion } from '@icons-d2/animated';
import { PlayerProvider, usePlayer } from './context/PlayerContext';
import AiBotIcon from './components/AiBotIcon';
import TopBar from './components/TopBar';
import BottomNav from './components/BottomNav';
import MiniPlayer from './components/MiniPlayer';
import DownloadQueuePill from './components/DownloadQueuePill';
import TrackContextMenu from './components/TrackContextMenu';
import HomeView from './views/HomeView';

const FullPlayer = lazy(() => import('./components/FullPlayer'));
const SettingsModal = lazy(() => import('./components/SettingsModal'));
const LoginModal = lazy(() => import('./components/LoginModal'));
const CreatePlaylistModal = lazy(() => import('./components/CreatePlaylistModal'));
const VoiceOverlay = lazy(() => import('./components/VoiceOverlay'));
const SearchView = lazy(() => import('./views/SearchView'));
const LibraryView = lazy(() => import('./views/LibraryView'));
const VideoView = lazy(() => import('./views/VideoView'));
const AiView = lazy(() => import('./views/AiView'));
const HistoryView = lazy(() => import('./views/HistoryView'));
const StatsView = lazy(() => import('./views/StatsView'));
const ArtistView = lazy(() => import('./views/ArtistView'));
const BrowseView = lazy(() => import('./views/BrowseView'));
const StudioDashboardView = lazy(() => import('./views/StudioDashboardView'));

const VIEWS = {
  home: HomeView,
  studio: StudioDashboardView,
  search: SearchView,
  library: LibraryView,
  video: VideoView,
  ai: AiView,
  history: HistoryView,
  stats: StatsView,
  artist: ArtistView,
  browse: BrowseView,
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

  useEffect(() => {
    const animateChildIcons = (e, isClick = false) => {
      const target = e.target?.closest?.('button, [role="button"], a, .track-row, .android-srow, .ctx-item');
      if (!target) return;
      const svgs = target.querySelectorAll('svg');
      if (!svgs.length) return;
      const label = `${target.getAttribute('aria-label') || ''} ${target.title || ''}`.toLowerCase();
      const motionName = label.includes('repeat')
        ? 'spin'
        : label.includes('notification') || label.includes('update') || label.includes('bell')
          ? 'ring'
          : isClick
            ? 'beat'
            : 'pulse';
      svgs.forEach((svg) => {
        try {
          playMotion(svg, motionName);
        } catch {
          try {
            svg.animate(
              [{ transform: 'scale(1)' }, { transform: 'scale(1.18)' }, { transform: 'scale(1)' }],
              { duration: 280, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' }
            );
          } catch {}
        }
      });
    };
    document.addEventListener('pointerenter', (e) => animateChildIcons(e, false), true);
    document.addEventListener('click', (e) => animateChildIcons(e, true), true);
  }, []);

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
            <motion.div
              key={activeView}
              initial={{ opacity: 0, y: 6 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.16, ease: [0.22, 1, 0.36, 1] }}
            >
              <Suspense fallback={<div className="muted small" style={{ padding: '24px 8px' }}>Loading...</div>}>
                <ActiveComponent />
              </Suspense>
            </motion.div>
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
              <AiBotIcon size={22} />
            </motion.button>
          )}
        </AnimatePresence>

        <MiniPlayer />
        <BottomNav />
      </div>

      <Suspense fallback={null}>
        <FullPlayer />
        <SettingsModal />
        <LoginModal />
        <CreatePlaylistModal />
        <VoiceOverlay />
      </Suspense>
      <DownloadQueuePill />
      <TrackContextMenu />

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
