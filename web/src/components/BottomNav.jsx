import React from 'react';
import { motion } from 'framer-motion';
import { Home, ListMusic, Search, Sparkles, Video } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

const NAV_ITEMS = [
  { id: 'home', label: 'Home', Icon: Home },
  { id: 'search', label: 'Search', Icon: Search },
  { id: 'library', label: 'Library', Icon: ListMusic },
  { id: 'video', label: 'Video', Icon: Video },
  { id: 'ai', label: 'AI', Icon: Sparkles },
];

export default function BottomNav() {
  const { activeView, setActiveView } = usePlayer();

  return (
    <nav className="bottom-nav" aria-label="Main navigation">
      {NAV_ITEMS.map(({ id, label, Icon }) => {
        const active = activeView === id;
        return (
          <button
            key={id}
            type="button"
            className={`nav-btn ${active ? 'active' : ''}`}
            onClick={() => setActiveView(id)}
          >
            {active && (
              <motion.span
                layoutId="activeNavPill"
                className="nav-active-pill"
                transition={{ type: 'spring', stiffness: 420, damping: 32 }}
              />
            )}
            <Icon size={20} strokeWidth={active ? 2.4 : 2} />
            <span>{label}</span>
          </button>
        );
      })}
    </nav>
  );
}
