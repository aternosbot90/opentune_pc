import React, { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2, ExternalLink, LogIn, User, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

function loadGsiScript() {
  if (window.google?.accounts?.oauth2) return Promise.resolve();
  return new Promise((resolve, reject) => {
    const existing = document.querySelector('script[src="https://accounts.google.com/gsi/client"]');
    if (existing) {
      const check = setInterval(() => {
        if (window.google?.accounts?.oauth2) {
          clearInterval(check);
          resolve();
        }
      }, 50);
      setTimeout(() => {
        clearInterval(check);
        if (window.google?.accounts?.oauth2) resolve();
        else reject(new Error('Google Sign-In SDK timed out'));
      }, 6000);
      return;
    }
    const s = document.createElement('script');
    s.src = 'https://accounts.google.com/gsi/client';
    s.async = true;
    s.onload = resolve;
    s.onerror = () => reject(new Error('Could not load Google Sign-In SDK'));
    document.head.appendChild(s);
  });
}

export default function LoginModal() {
  const {
    loginOpen,
    setLoginOpen,
    loginWithGoogleToken,
    loginWithSpotifyCookie,
    loginWithHandle,
    loginWithCookie,
    saveAccount,
    syncYtPlaylists,
    toast,
  } = usePlayer();

  const [mode, setMode] = useState('youtube'); // 'youtube' | 'spotify' | 'google'
  const [handle, setHandle] = useState('');
  const [clientId, setClientId] = useState(
    () =>
      import.meta.env.VITE_GOOGLE_CLIENT_ID ||
      localStorage.getItem('opentune_web_google_client_id') ||
      '941749544293-d0ck8s8ma9tuqcs4ac7qaclflgeuc21q.apps.googleusercontent.com'
  );
  const [spotifyClientId, setSpotifyClientId] = useState(() => {
    const saved = localStorage.getItem('opentune_web_spotify_client_id') || '';
    const cleanSaved = saved === 'b2031379052d4bbe9e68d19057cd0fe8' ? '' : saved;
    return import.meta.env.VITE_SPOTIFY_CLIENT_ID || cleanSaved || '4f128d3c495f4e508fc6c5c74f14cfea';
  });
  const [spotifyCookie, setSpotifyCookie] = useState('');
  const [showSpotifyOauth, setShowSpotifyOauth] = useState(false);
  const [showOauthConfig, setShowOauthConfig] = useState(false);
  const [displayName, setDisplayName] = useState('');
  const [email, setEmail] = useState('');
  const [showAdvanced, setShowAdvanced] = useState(false);
  const [cookie, setCookie] = useState('');
  const [loading, setLoading] = useState(false);
  const tokenClientRef = useRef(null);

  const redirectGoogleOAuth = (cid) => {
    const redirectUri = window.location.origin;
    const params = new URLSearchParams({
      client_id: cid,
      redirect_uri: redirectUri,
      response_type: 'token',
      scope: 'openid profile email https://www.googleapis.com/auth/youtube.force-ssl',
      prompt: 'select_account',
      include_granted_scopes: 'true',
    });
    window.location.assign(`https://accounts.google.com/o/oauth2/v2/auth?${params.toString()}`);
  };

  useEffect(() => {
    if (!loginOpen) return;
    const cid = clientId.trim();
    let cancelled = false;
    loadGsiScript()
      .then(() => {
        if (cancelled || !cid || !window.google?.accounts?.oauth2) return;
        tokenClientRef.current = window.google.accounts.oauth2.initTokenClient({
          client_id: cid,
          scope: 'openid profile email https://www.googleapis.com/auth/youtube.force-ssl',
          callback: async (resp) => {
            setLoading(false);
            if (resp?.access_token) {
              const r = await loginWithGoogleToken(resp.access_token);
              if (r?.ok) setLoginOpen(false);
            } else {
              toast(resp?.error_description || 'Google sign in cancelled');
            }
          },
          error_callback: (err) => {
            setLoading(false);
            if (err?.type === 'popup_failed_to_open') {
              toast('Opening Google Sign-In...');
              redirectGoogleOAuth(cid);
            } else if (err?.type === 'popup_closed') {
              toast('Google sign-in popup closed');
            } else {
              toast(err?.message || 'Google sign-in popup failed');
            }
          },
        });
      })
      .catch(() => {});
    return () => { cancelled = true; };
  }, [loginOpen, clientId, loginWithGoogleToken, setLoginOpen, toast]);

  const triggerRealGoogleLogin = () => {
    const cid = clientId.trim();
    if (!cid) {
      setShowOauthConfig(true);
      toast('Enter your Google OAuth Client ID once to enable 1-tap Google Login');
      return;
    }
    localStorage.setItem('opentune_web_google_client_id', cid);
    setLoading(true);

    if (tokenClientRef.current) {
      try {
        tokenClientRef.current.requestAccessToken({ prompt: 'select_account' });
        return;
      } catch {}
    }

    if (window.google?.accounts?.oauth2) {
      try {
        const tc = window.google.accounts.oauth2.initTokenClient({
          client_id: cid,
          scope: 'openid profile email https://www.googleapis.com/auth/youtube.force-ssl',
          callback: async (resp) => {
            setLoading(false);
            if (resp?.access_token) {
              const r = await loginWithGoogleToken(resp.access_token);
              if (r?.ok) setLoginOpen(false);
            } else {
              toast(resp?.error_description || 'Google sign in cancelled');
            }
          },
          error_callback: (err) => {
            setLoading(false);
            if (err?.type === 'popup_failed_to_open') {
              toast('Opening Google Sign-In...');
              redirectGoogleOAuth(cid);
            } else if (err?.type === 'popup_closed') {
              toast('Google sign-in popup closed');
            } else {
              toast(err?.message || 'Google sign-in popup failed');
            }
          },
        });
        tokenClientRef.current = tc;
        tc.requestAccessToken({ prompt: 'select_account' });
      } catch {
        redirectGoogleOAuth(cid);
      }
    } else {
      redirectGoogleOAuth(cid);
    }
  };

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
      return toast('Enter your YouTube @handle or use Google Sign-In');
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

  const triggerSpotifyLogin = async () => {
    const cid = spotifyClientId.trim();
    if (!cid) {
      setMode('spotify');
      setShowSpotifyOauth(true);
      toast('Enter your Spotify Client ID or sign in with your Spotify sp_dc cookie');
      return;
    }
    try {
      localStorage.setItem('opentune_web_spotify_client_id', cid);
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
      const arr = new Uint8Array(64);
      crypto.getRandomValues(arr);
      const verifier = Array.from(arr, (b) => chars[b % chars.length]).join('');
      const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier));
      const challenge = btoa(String.fromCharCode(...new Uint8Array(digest)))
        .replace(/\+/g, '-')
        .replace(/\//g, '_')
        .replace(/=+$/, '');
      sessionStorage.setItem('opentune_sp_verifier', verifier);
      sessionStorage.setItem('opentune_sp_client_id', cid);
      const params = new URLSearchParams({
        client_id: cid,
        response_type: 'code',
        redirect_uri: `${window.location.origin}/`,
        state: 'spotify_pkce',
        scope: 'user-read-private user-read-email playlist-read-private playlist-read-collaborative user-library-read',
        code_challenge_method: 'S256',
        code_challenge: challenge,
      });
      window.location.assign(`https://accounts.spotify.com/authorize?${params.toString()}`);
    } catch (e) {
      toast(`Spotify sign in failed: ${e.message}`);
    }
  };

  const handleSpotifyCookieSignIn = async (e) => {
    e.preventDefault();
    if (!spotifyCookie.trim()) return toast('Paste your Spotify sp_dc cookie first');
    setLoading(true);
    try {
      const res = await loginWithSpotifyCookie(spotifyCookie);
      if (res?.ok) setLoginOpen(false);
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
                  <div className="muted small">Google &amp; YouTube Music</div>
                </div>
              </div>
              <button type="button" className="icon-btn tiny" aria-label="Close" onClick={() => setLoginOpen(false)}>
                <X size={18} />
              </button>
            </div>

            <div className="pill-tab-bar" style={{ gridTemplateColumns: 'repeat(3, 1fr)' }}>
              <button type="button" className={`ai-tab ${mode === 'youtube' ? 'active' : ''}`} onClick={() => setMode('youtube')}>
                {mode === 'youtube' && <motion.span layoutId="loginTabBg" className="ai-tab-bg" />}
                Google / YT
              </button>
              <button type="button" className={`ai-tab ${mode === 'spotify' ? 'active' : ''}`} onClick={() => setMode('spotify')}>
                {mode === 'spotify' && <motion.span layoutId="loginTabBg" className="ai-tab-bg" />}
                Spotify
              </button>
              <button type="button" className={`ai-tab ${mode === 'google' ? 'active' : ''}`} onClick={() => setMode('google')}>
                {mode === 'google' && <motion.span layoutId="loginTabBg" className="ai-tab-bg" />}
                Quick Profile
              </button>
            </div>

            {mode === 'youtube' ? (
              <form className="stack" onSubmit={handleYouTubeSignIn}>
                <button type="button" className="google-btn" onClick={triggerRealGoogleLogin} disabled={loading}>
                  <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">
                    <path fill="#4285F4" d="M23.745 12.27c0-.7-.06-1.4-.19-2.07H12v4.51h6.6c-.29 1.52-1.14 2.82-2.4 3.68v3.05h3.88c2.27-2.09 3.665-5.17 3.665-9.17z"/>
                    <path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.88-3.05c-1.08.72-2.45 1.16-4.05 1.16-3.12 0-5.77-2.11-6.72-4.96H1.29v3.14C3.26 21.3 7.31 24 12 24z"/>
                    <path fill="#FBBC05" d="M5.28 14.24c-.24-.72-.38-1.49-.38-2.24s.14-1.52.38-2.24V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.99-3.14z"/>
                    <path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.99 3.14c.95-2.85 3.6-4.96 6.72-4.96z"/>
                  </svg>
                  <span>Continue with Google</span>
                </button>
                <button type="button" className="spotify-btn" onClick={triggerSpotifyLogin} disabled={loading}>
                  <svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor" aria-hidden="true">
                    <path d="M12 0C5.4 0 0 5.4 0 12s5.4 12 12 12 12-5.4 12-12S18.66 0 12 0zm5.521 17.34c-.24.359-.66.48-1.021.24-2.82-1.74-6.36-2.101-10.561-1.141-.418.122-.779-.179-.899-.539-.12-.421.18-.78.54-.9 4.56-1.021 8.52-.6 11.64 1.32.42.18.479.659.301 1.02zm1.44-3.3c-.301.42-.841.6-1.262.3-3.239-1.98-8.159-2.58-11.939-1.38-.479.12-1.02-.12-1.14-.6-.12-.48.12-1.021.6-1.141C9.6 9.9 15 10.561 18.72 12.84c.361.181.54.78.241 1.2zm.12-3.36C15.24 8.4 8.82 8.16 5.16 9.301c-.6.179-1.2-.181-1.38-.721-.18-.601.18-1.2.72-1.381 4.26-1.26 11.28-1.02 15.721 1.621.539.3.719 1.02.419 1.56-.299.421-1.02.599-1.559.3z"/>
                  </svg>
                  <span>Continue with Spotify</span>
                </button>

                {showOauthConfig && (
                  <label className="field-group">
                    <span>Google OAuth Client ID (from Google Cloud Console)</span>
                    <input
                      type="text"
                      placeholder="1234567890-xxxx.apps.googleusercontent.com"
                      value={clientId}
                      onChange={(e) => setClientId(e.target.value)}
                    />
                  </label>
                )}

                <div className="muted small" style={{ textAlign: 'center' }}>— or sign in with YouTube @handle —</div>

                <label className="field-group">
                  <span>YouTube @Handle or Channel Name</span>
                  <input
                    type="text"
                    placeholder="e.g. @throttlelive"
                    value={handle}
                    onChange={(e) => setHandle(e.target.value)}
                  />
                </label>

                <div className="muted small" style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                  <CheckCircle2 size={14} style={{ color: 'var(--accent)' }} />
                  <span>Loads your real YouTube name &amp; profile photo.</span>
                </div>

                <div className="btn-row wrap" style={{ justifyContent: 'space-between' }}>
                  <button type="button" className="link-btn" onClick={openGooglePopup}>
                    <ExternalLink size={12} style={{ verticalAlign: 'middle', marginRight: 4 }} />
                    Open YT Music
                  </button>
                  <button type="button" className="link-btn" onClick={() => setShowAdvanced((s) => !s)}>
                    {showAdvanced ? 'Hide cookie sync' : 'Private cookie sync'}
                  </button>
                </div>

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
            ) : mode === 'spotify' ? (
              <form className="stack" onSubmit={handleSpotifyCookieSignIn}>
                <button type="button" className="spotify-btn" onClick={triggerSpotifyLogin} disabled={loading}>
                  <svg viewBox="0 0 24 24" width="18" height="18" fill="currentColor" aria-hidden="true">
                    <path d="M12 0C5.4 0 0 5.4 0 12s5.4 12 12 12 12-5.4 12-12S18.66 0 12 0zm5.521 17.34c-.24.359-.66.48-1.021.24-2.82-1.74-6.36-2.101-10.561-1.141-.418.122-.779-.179-.899-.539-.12-.421.18-.78.54-.9 4.56-1.021 8.52-.6 11.64 1.32.42.18.479.659.301 1.02zm1.44-3.3c-.301.42-.841.6-1.262.3-3.239-1.98-8.159-2.58-11.939-1.38-.479.12-1.02-.12-1.14-.6-.12-.48.12-1.021.6-1.141C9.6 9.9 15 10.561 18.72 12.84c.361.181.54.78.241 1.2zm.12-3.36C15.24 8.4 8.82 8.16 5.16 9.301c-.6.179-1.2-.181-1.38-.721-.18-.601.18-1.2.72-1.381 4.26-1.26 11.28-1.02 15.721 1.621.539.3.719 1.02.419 1.56-.299.421-1.02.599-1.559.3z"/>
                  </svg>
                  <span>Continue with Spotify (OAuth)</span>
                </button>

                <div className="btn-row wrap" style={{ justifyContent: 'space-between' }}>
                  <button type="button" className="link-btn" onClick={() => setShowSpotifyOauth((s) => !s)}>
                    {showSpotifyOauth ? 'Hide Client ID' : 'Configure Spotify Client ID'}
                  </button>
                  <a className="link-btn" href="https://open.spotify.com" target="_blank" rel="noopener noreferrer">
                    <ExternalLink size={12} style={{ verticalAlign: 'middle', marginRight: 4 }} />
                    Open Spotify
                  </a>
                </div>

                {showSpotifyOauth && (
                  <label className="field-group">
                    <span>Spotify Client ID (Redirect URI: {typeof window !== 'undefined' ? `${window.location.origin}/` : '/'})</span>
                    <input
                      type="text"
                      placeholder="Paste Spotify Developer App Client ID"
                      value={spotifyClientId}
                      onChange={(e) => setSpotifyClientId(e.target.value)}
                    />
                  </label>
                )}

                <div className="muted small" style={{ textAlign: 'center' }}>— or sign in instantly with Spotify sp_dc cookie —</div>

                <label className="field-group">
                  <span>Spotify sp_dc Cookie</span>
                  <textarea
                    rows={2}
                    placeholder="Paste sp_dc=... cookie from open.spotify.com"
                    value={spotifyCookie}
                    onChange={(e) => setSpotifyCookie(e.target.value)}
                  />
                </label>

                <button type="submit" className="primary-btn" disabled={loading}>
                  <LogIn size={17} /> {loading ? 'Connecting Spotify...' : 'Sign in with Spotify Cookie'}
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
