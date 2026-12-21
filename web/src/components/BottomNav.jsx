import React from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { Compass, LayoutGrid, Search, Video } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import AiBotIcon from './AiBotIcon';

const NAV_ITEMS = [
  { id: 'home', label: 'Home', Icon: Compass },
  { id: 'search', label: 'Search', Icon: Search },
  { id: 'library', label: 'Library', Icon: LayoutGrid },
  { id: 'video', label: 'Video', Icon: Video },
  { id: 'ai', label: 'AI', Icon: AiBotIcon },
];

export default function BottomNav() {
  const { activeView, setActiveView } = usePlayer();

  return (
    <nav className="bottom-nav" aria-label="Main navigation">
      {NAV_ITEMS.map(({ id, label, Icon }) => {
        const active = activeView === id;
        return (
          <motion.button
            key={id}
            type="button"
            layout
            className={`nav-btn ${active ? 'active' : ''}`}
            onClick={() => setActiveView(id)}
            transition={{ type: 'spring', stiffness: 420, damping: 32 }}
          >
            {active && (
              <motion.span
                layoutId="activeNavPill"
                className="nav-active-pill"
                transition={{ type: 'spring', stiffness: 420, damping: 32 }}
              />
            )}
            <Icon size={20} strokeWidth={active ? 2.3 : 1.9} />
            <AnimatePresence initial={false}>
              {active && (
                <motion.span
                  key="label"
                  className="nav-label"
                  initial={{ opacity: 0, width: 0 }}
                  animate={{ opacity: 1, width: 'auto' }}
                  exit={{ opacity: 0, width: 0 }}
                  transition={{ duration: 0.18 }}
                >
                  {label}
                </motion.span>
              )}
            </AnimatePresence>
          </motion.button>
        );
      })}
    </nav>
  );
}
