import React from 'react';
import { BarChart3, Bell, History } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

export default function TopBar() {
  const { setActiveView, setSettingsOpen, online, accountName, accountAvatar, toast } = usePlayer();
  const initial = (accountName?.trim()[0] || 'O').toUpperCase();

  return (
    <header className="topbar">
      <div className="brand" onClick={() => setActiveView('home')} role="button" tabIndex={0}>
        <div className="brand-tile">
          <img src="/icon.png" alt="OpenTune" className="brand-icon" />
        </div>
        <span className="brand-name">OpenTune</span>
      </div>
      <div className="topbar-actions">
        <span className={`net-pill ${online ? '' : 'offline'}`}>{online ? 'Online' : 'Offline'}</span>
        <button type="button" className="icon-btn" onClick={() => setActiveView('history')} aria-label="History">
          <History size={20} />
        </button>
        <button type="button" className="icon-btn" onClick={() => setActiveView('stats')} aria-label="Stats">
          <BarChart3 size={20} />
        </button>
        <button
          type="button"
          className="icon-btn"
          onClick={() => toast('OpenTune React — Fluid Motion, Synced Lyrics & AI')}
          aria-label="Updates"
        >
          <Bell size={20} />
        </button>
        <button type="button" className="avatar-btn" onClick={() => setSettingsOpen(true)} aria-label="Settings and Account">
          {accountAvatar ? (
            <img src={accountAvatar} alt={accountName || 'Account'} className="avatar-img" />
          ) : (
            initial
          )}
        </button>
      </div>
    </header>
  );
}
