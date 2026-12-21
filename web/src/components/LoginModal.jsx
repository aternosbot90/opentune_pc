import React, { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2, ExternalLink, LogIn, User, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

export default function LoginModal() {
  const {
    loginOpen,
    setLoginOpen,
    loginWithHandle,
    loginWithCookie,
    saveAccount,
    syncYtPlaylists,
    toast,
  } = usePlayer();

  const [mode, setMode] = useState('youtube'); // 'youtube' | 'google'
  const [handle, setHandle] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [email, setEmail] = useState('');
  const [showAdvanced, setShowAdvanced] = useState(false);
  const [cookie, setCookie] = useState('');
  const [loading, setLoading] = useState(false);

  const openGooglePopup = () => {
    const w = 480;
    const h = 640;
    const left = window.screenX + (window.outerWidth - w) / 2;
    const top = window.screenY + (window.outerHeight - h) / 2;
    window.open(
      'https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com',
      'opentune_yt_login',
      `width=${w},height=${h},left=${left},top=${top},noopener,noreferrer`
    );
  };

  const handleYouTubeSignIn = async (e) => {
    e.preventDefault();
    if (!handle.trim() && !cookie.trim()) {
      return toast('Enter your YouTube @handle or name');
    }
    setLoading(true);
    try {
      if (cookie.trim()) {
        const res = await loginWithCookie(cookie);
        if (res?.ok) {
          syncYtPlaylists(res.data?.cookie || '');
          setLoginOpen(false);
        }
      } else {
        const res = await loginWithHandle(handle.trim());
        if (res?.ok) setLoginOpen(false);
      }
    } finally {
      setLoading(false);
    }
  };

  const handleProfileSignIn = (e) => {
    e.preventDefault();
    if (!displayName.trim()) return toast('Enter your name');
    saveAccount(displayName.trim(), '', { email: email.trim(), handle: '', avatar: '' });
    setLoginOpen(false);
  };

  return (
    <AnimatePresence>
      {loginOpen && (
        <motion.div
          className="sheet-backdrop"
          style={{ alignItems: 'center', padding: 16 }}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          onClick={(e) => { if (e.target === e.currentTarget) setLoginOpen(false); }}
        >
          <motion.div
            className="login-dialog"
            initial={{ opacity: 0, scale: 0.92, y: 20 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0, scale: 0.92, y: 20 }}
            transition={{ type: 'spring', stiffness: 360, damping: 28 }}
          >
            <div className="sheet-head">
              <div className="btn-row">
                <div className="brand-tile">
                  <img src="/icon.png" alt="OpenTune" className="brand-icon" />
                </div>
                <div>
                  <h3 style={{ margin: 0, fontSize: '1.12rem' }}>Sign in to OpenTune</h3>
                  <div className="muted small">YouTube Music &amp; Profile Sync</div>
                </div>
              </div>
              <button type="button" className="icon-btn tiny" aria-label="Close" onClick={() => setLoginOpen(false)}>
                <X size={18} />
              </button>
            </div>

            <div className="pill-tab-bar" style={{ gridTemplateColumns: 'repeat(2, 1fr)' }}>
              <button type="button" className={`ai-tab ${mode === 'youtube' ? 'active' : ''}`} onClick={() => setMode('youtube')}>
                {mode === 'youtube' && <motion.span layoutId="loginTabBg" className="ai-tab-bg" />}
                YouTube Music
              </button>
              <button type="button" className={`ai-tab ${mode === 'google' ? 'active' : ''}`} onClick={() => setMode('google')}>
                {mode === 'google' && <motion.span layoutId="loginTabBg" className="ai-tab-bg" />}
                Quick Profile
              </button>
            </div>

            {mode === 'youtube' ? (
              <form className="stack" onSubmit={handleYouTubeSignIn}>
                <button type="button" className="secondary-btn" onClick={openGooglePopup}>
                  <ExternalLink size={16} /> Open Google / YouTube Music Sign-In
                </button>

                <label className="field-group">
                  <span>YouTube @Handle or Channel Name</span>
                  <input
                    type="text"
                    placeholder="e.g. @yourhandle"
                    value={handle}
                    onChange={(e) => setHandle(e.target.value)}
                  />
                </label>

                <div className="muted small" style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                  <CheckCircle2 size={14} style={{ color: 'var(--accent)' }} />
                  <span>Automatically loads your real YouTube name &amp; avatar.</span>
                </div>

                <button
                  type="button"
                  className="link-btn"
                  style={{ alignSelf: 'flex-start', padding: 0 }}
                  onClick={() => setShowAdvanced((s) => !s)}
                >
                  {showAdvanced ? 'Hide private sync option' : 'Sync private liked playlists (optional)'}
                </button>

                {showAdvanced && (
                  <label className="field-group">
                    <span>Session Header / Cookie (Optional)</span>
                    <textarea
                      rows={2}
                      placeholder="Paste YouTube Music session cookie if syncing private playlists..."
                      value={cookie}
                      onChange={(e) => setCookie(e.target.value)}
                    />
                  </label>
                )}

                <button type="submit" className="primary-btn" disabled={loading}>
                  <LogIn size={17} /> {loading ? 'Signing in...' : 'Sign In'}
                </button>
              </form>
            ) : (
              <form className="stack" onSubmit={handleProfileSignIn}>
                <label className="field-group">
                  <span>Display Name</span>
                  <input
                    type="text"
                    placeholder="Your name"
                    value={displayName}
                    onChange={(e) => setDisplayName(e.target.value)}
                  />
                </label>
                <label className="field-group">
                  <span>Email (Optional)</span>
                  <input
                    type="email"
                    placeholder="you@gmail.com"
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                  />
                </label>
                <button type="submit" className="primary-btn">
                  <User size={17} /> Continue
                </button>
              </form>
            )}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
