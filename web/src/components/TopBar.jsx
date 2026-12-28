import React from 'react';
import { BarChart3 } from 'lucide-react';
import { BellIcon, ChevronLeftIcon, ChevronRightIcon, HistoryIcon, MoonIcon, SunIcon } from '@animateicons/react/lucide';
import { usePlayer } from '../context/PlayerContext';

export default function TopBar() {
  const {
    setActiveView,
    setSettingsOpen,
    online,
    offlineMode,
    setOfflineMode,
    goBack,
    goForward,
    canGoBack,
    canGoForward,
    accountName,
    accountAvatar,
    prefs,
    updatePref,
    toast,
  } = usePlayer();
  const initial = (accountName?.trim()[0] || 'O').toUpperCase();
  const isOffline = !online || offlineMode;
  const isStudioLight = prefs.theme === 'studio-light';
  const isStudio = prefs.uiThemeStyle === 'studio' || prefs.theme === 'studio-light' || prefs.theme === 'studio-dark';

  return (
    <header className="topbar">
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, minWidth: 0 }}>
        <button
          type="button"
          className="icon-btn tiny"
          onClick={goBack}
          disabled={!canGoBack}
          aria-label="Back"
          title="Back"
          style={{ opacity: canGoBack ? 1 : 0.35 }}
        >
          <ChevronLeftIcon size={19} animateOnHover animateOnTap />
        </button>
        <button
          type="button"
          className="icon-btn tiny"
          onClick={goForward}
          disabled={!canGoForward}
          aria-label="Forward"
          title="Forward"
          style={{ opacity: canGoForward ? 1 : 0.35 }}
        >
          <ChevronRightIcon size={19} animateOnHover animateOnTap />
        </button>
        <div className="brand" onClick={() => setActiveView('home')} role="button" tabIndex={0}>
          <div className="brand-tile">
            <img src="/icon.png" alt="OpenTune" className="brand-icon" />
          </div>
          <span className="brand-name">OpenTune</span>
        </div>
      </div>
      <div className="topbar-actions">
        <button
          type="button"
          className={`net-pill ${isOffline ? 'offline' : ''}`}
          onClick={() => {
            const next = !offlineMode;
            setOfflineMode(next);
            toast(next ? 'Offline Mode enabled — playing cached songs' : 'Online Mode enabled');
          }}
          title="Toggle Offline Mode"
          style={{ cursor: 'pointer' }}
        >
          {!online ? 'No Net' : offlineMode ? 'Offline Mode' : 'Online'}
        </button>
        <button type="button" className="icon-btn" onClick={() => setActiveView('history')} aria-label="History">
          <HistoryIcon size={20} animateOnHover animateOnTap />
        </button>
        <button type="button" className="icon-btn" onClick={() => setActiveView('stats')} aria-label="Stats">
          <BarChart3 size={20} />
        </button>
        {isStudio && (
          <button
            type="button"
            className="icon-btn"
            onClick={() => {
              const nextTheme = isStudioLight ? 'studio-dark' : 'studio-light';
              updatePref('theme', nextTheme);
              toast(nextTheme === 'studio-light' ? 'Studio Light enabled' : 'Studio Dark enabled');
            }}
            aria-label="Toggle Studio Light/Dark"
            title={isStudioLight ? 'Switch to Studio Dark' : 'Switch to Studio Light'}
          >
            {isStudioLight ? <MoonIcon size={19} animateOnHover animateOnTap /> : <SunIcon size={19} animateOnHover animateOnTap />}
          </button>
        )}
        <button
          type="button"
          className="icon-btn"
          onClick={() => toast('OpenTune React — Fluid Motion, Synced Lyrics & AI')}
          aria-label="Updates"
        >
          <BellIcon size={20} animateOnHover animateOnTap />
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
