import React, { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2, ListPlus, LogIn, X } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';

const PRIVACY_OPTIONS = [
  { id: 'private', label: 'Private' },
  { id: 'unlisted', label: 'Unlisted' },
  { id: 'public', label: 'Public' },
];

export default function CreatePlaylistModal() {
  const {
    createPlaylistModal,
    closeCreatePlaylist,
    createPlaylistWithSync,
    googleToken,
    accountName,
    accountEmail,
    setLoginOpen,
  } = usePlayer();

  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [privacy, setPrivacy] = useState('private');
  const [syncToAccount, setSyncToAccount] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const inputRef = useRef(null);

  const open = Boolean(createPlaylistModal?.open);
  const initialTracks = createPlaylistModal?.initialTracks || [];

  useEffect(() => {
    if (!open) return;
    setName('');
    setDescription('');
    setPrivacy('private');
    setSyncToAccount(Boolean(googleToken));
    setSubmitting(false);
    const t = setTimeout(() => inputRef.current?.focus(), 60);
    return () => clearTimeout(t);
  }, [open, googleToken]);

  const handleSubmit = async (e) => {
    e.preventDefault();
    const clean = name.trim();
    if (!clean || submitting) return;
    setSubmitting(true);
    try {
      await createPlaylistWithSync({
        name: clean,
        description: description.trim(),
        privacy,
        syncToAccount: Boolean(googleToken && syncToAccount),
        tracks: initialTracks,
      });
      closeCreatePlaylist();
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="sheet-backdrop"
          style={{ alignItems: 'center', padding: 16 }}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.16 }}
          onClick={(e) => {
            if (e.target === e.currentTarget && !submitting) closeCreatePlaylist();
          }}
        >
          <motion.div
            className="login-dialog"
            initial={{ opacity: 0, scale: 0.94, y: 14 }}
            animate={{ opacity: 1, scale: 1, y: 0 }}
            exit={{ opacity: 0, scale: 0.94, y: 10 }}
            transition={{ duration: 0.18, ease: [0.22, 1, 0.36, 1] }}
            onClick={(e) => e.stopPropagation()}
          >
            <div className="sheet-head">
              <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                <ListPlus size={19} />
                <h3>New Playlist</h3>
              </div>
              <button
                type="button"
                className="icon-btn tiny"
                aria-label="Close"
                onClick={closeCreatePlaylist}
                disabled={submitting}
              >
                <X size={18} />
              </button>
            </div>

            <form className="stack" style={{ gap: 14 }} onSubmit={handleSubmit}>
              <label className="field-group">
                <span>Playlist Name</span>
                <input
                  ref={inputRef}
                  type="text"
                  className="text-input"
                  placeholder="e.g. Late Night Vibes"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  maxLength={120}
                  required
                />
              </label>

              <label className="field-group">
                <span>Description (optional)</span>
                <input
                  type="text"
                  className="text-input"
                  placeholder="Add a short description..."
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  maxLength={300}
                />
              </label>

              {initialTracks.length > 0 && (
                <div className="muted small">
                  Adding {initialTracks.length} selected {initialTracks.length === 1 ? 'song' : 'songs'} to this playlist.
                </div>
              )}

              {googleToken ? (
                <div className="glass-card pad stack" style={{ gap: 10 }}>
                  <label className="toggle-row">
                    <span style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                      <CheckCircle2 size={15} style={{ color: 'var(--accent)' }} />
                      Sync to YouTube Account ({accountName || accountEmail || 'Connected'})
                    </span>
                    <input
                      type="checkbox"
                      checked={syncToAccount}
                      onChange={(e) => setSyncToAccount(e.target.checked)}
                    />
                  </label>

                  {syncToAccount && (
                    <div className="chip-strip">
                      {PRIVACY_OPTIONS.map((opt) => (
                        <button
                          key={opt.id}
                          type="button"
                          className={`mood-chip ${privacy === opt.id ? 'active' : ''}`}
                          onClick={() => setPrivacy(opt.id)}
                        >
                          <span className="chip-label">{opt.label}</span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              ) : (
                <div
                  className="glass-card pad"
                  style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}
                >
                  <span className="muted small">
                    Sign in with Google to sync new playlists to your real YouTube account.
                  </span>
                  <button
                    type="button"
                    className="pill-btn compact-pill"
                    onClick={() => {
                      closeCreatePlaylist();
                      setLoginOpen(true);
                    }}
                  >
                    <LogIn size={13} /> Sign in
                  </button>
                </div>
              )}

              <div className="btn-row" style={{ justifyContent: 'flex-end', marginTop: 4 }}>
                <button
                  type="button"
                  className="secondary-btn compact"
                  onClick={closeCreatePlaylist}
                  disabled={submitting}
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="primary-btn compact"
                  disabled={!name.trim() || submitting}
                >
                  {submitting ? 'Creating...' : 'Create Playlist'}
                </button>
              </div>
            </form>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
