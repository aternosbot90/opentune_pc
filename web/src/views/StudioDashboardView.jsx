import React, { useEffect, useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import {
  FileAudio,
  FileImage,
  FileText,
} from 'lucide-react';
import {
  BellIcon,
  PauseIcon,
  PlayIcon,
  SearchIcon,
  SendIcon,
  SkipBackIcon,
  SkipForwardIcon,
} from '@animateicons/react/lucide';
import { usePlayer } from '../context/PlayerContext';
import '../styles/studio-dashboard.css';

const GENRES = ['All', 'Indie', 'Electronic', 'Hip Hop', 'Pop', 'Rock', 'R&B'];
const SESSION_TABS = ['All', 'In Progress', 'Scheduled', 'Upcoming', 'Completed'];

const ARTISTS = [
  {
    id: 'luna-vale',
    name: 'Luna Vale',
    genres: ['Pop', 'R&B'],
    avatar: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=240&q=80',
    track: 'Midnight Echoes',
  },
  {
    id: 'riff-stanton',
    name: 'Riff Stanton',
    genres: ['Electronic', 'House'],
    avatar: 'https://images.unsplash.com/photo-1506794778202-cad84cf45f1d?w=240&q=80',
    track: 'Pulse Protocol',
  },
  {
    id: 'zara-bloom',
    name: 'Zara Bloom',
    genres: ['Indie', 'Pop'],
    avatar: 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=240&q=80',
    track: 'Paper Lanterns',
  },
  {
    id: 'kairo-west',
    name: 'Kairo West',
    genres: ['Hip Hop'],
    avatar: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=240&q=80',
    track: '808 Skyline',
  },
  {
    id: 'jax-merd',
    name: 'Jax Merd',
    genres: ['Rock', 'Lo-fi'],
    avatar: 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?w=240&q=80',
    track: 'Tape Static',
  },
];

const INITIAL_NOTES = [
  { id: 1, sender: 'Jax', time: '2:11 pm', text: 'Pushed the vocal up +1.5 dB on the chorus — check the low end on verse 2.' },
  { id: 2, sender: 'You', time: '2:13 pm', text: 'Sounds cleaner. Can we tighten the sub around 55 Hz before the master?' },
  { id: 3, sender: 'Jax', time: '2:14 pm', text: 'Master is hitting -9 LUFS with plenty of headroom. Sending Mix v4 in ten.' },
  { id: 4, sender: 'You', time: '2:16 pm', text: 'Great, let’s lock it in for the album launch.' },
];

const DOCUMENTS = [
  { name: 'Mix_v3.wav', meta: '12.4 MB • 24-bit WAV', kind: 'audio' },
  { name: 'Contract.pdf', meta: '2.1 MB • Signed Split Sheet', kind: 'pdf' },
  { name: 'Artwork.png', meta: '4.8 MB • 3000×3000 Cover', kind: 'image' },
];

const SESSIONS = [
  {
    id: 's1',
    artist: 'Jax Merd',
    role: 'Producer / Mixer',
    type: 'Mix Review',
    datetime: '28 Mar 2025 • 2:15 pm',
    status: 'In Progress',
    badgeClass: 'progress',
    desc: 'Finalize the mix and master for the album launch.',
  },
  {
    id: 's2',
    artist: 'Zara Bloom',
    role: 'Artist / Singer',
    type: 'Contract Sign',
    datetime: '28 Mar 2025 • 4:00 pm',
    status: 'Scheduled',
    badgeClass: 'scheduled',
    desc: 'Review distribution splits and publishing terms for the EP.',
  },
  {
    id: 's3',
    artist: 'Kairo West',
    role: 'Producer / Beatmaker',
    type: 'Mastering Session',
    datetime: '28 Mar 2025 • 6:30 pm',
    status: 'Upcoming',
    badgeClass: 'upcoming',
    desc: 'Check -9 LUFS loudness target across streaming & vinyl masters.',
  },
  {
    id: 's4',
    artist: 'Luna Vale',
    role: 'Singer / Songwriter',
    type: 'Vocal Comp',
    datetime: '28 Mar 2025 • 10:00 am',
    status: 'Completed',
    badgeClass: 'completed',
    desc: 'Locked lead vocal takes and harmonies for Midnight Echoes.',
  },
];

export default function StudioDashboardView() {
  const {
    currentTrack,
    isPlaying,
    currentTime,
    duration,
    togglePlayback,
    playNext,
    playPrev,
    setActiveView,
    setSettingsOpen,
    accountName,
    toast,
  } = usePlayer();

  const [genre, setGenre] = useState('All');
  const [sessionTab, setSessionTab] = useState('All');
  const [selectedArtist, setSelectedArtist] = useState(ARTISTS[0]);
  const [notes, setNotes] = useState(INITIAL_NOTES);
  const [draft, setDraft] = useState('');
  const [demoPlaying, setDemoPlaying] = useState(true);
  const [nowStr, setNowStr] = useState(() =>
    new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }).toLowerCase()
  );

  useEffect(() => {
    const id = setInterval(() => {
      setNowStr(new Date().toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }).toLowerCase());
    }, 30000);
    return () => clearInterval(id);
  }, []);

  const filteredArtists = useMemo(() => {
    if (genre === 'All') return ARTISTS;
    return ARTISTS.filter((a) => a.genres.some((g) => g.toLowerCase() === genre.toLowerCase()));
  }, [genre]);

  const filteredSessions = useMemo(() => {
    if (sessionTab === 'All') return SESSIONS;
    return SESSIONS.filter((s) => s.status === sessionTab);
  }, [sessionTab]);

  const sendNote = (e) => {
    e.preventDefault();
    const text = draft.trim();
    if (!text) return;
    setNotes((prev) => [...prev, { id: Date.now(), sender: 'You', time: nowStr, text }]);
    setDraft('');
  };

  const activeTitle = currentTrack?.title || `${selectedArtist.name} — ${selectedArtist.track}`;
  const activeSub = currentTrack?.artist || selectedArtist.genres.join(' • ');
  const activeArt = currentTrack?.thumbnail || selectedArtist.avatar;
  const playingNow = currentTrack ? isPlaying : demoPlaying;
  const progressPct = currentTrack && duration > 0 ? Math.min(100, (currentTime / duration) * 100) : 42;

  return (
    <div className="sd-root">
      {/* 1. Top Bar */}
      <header className="sd-topbar">
        <span className="sd-time">{nowStr}</span>
        <h1 className="sd-wordmark">STUDIO</h1>
        <div className="sd-top-actions">
          <button type="button" className="sd-icon-btn" aria-label="Search" onClick={() => setActiveView('search')}>
            <SearchIcon size={16} animateOnHover animateOnTap />
          </button>
          <button
            type="button"
            className="sd-icon-btn"
            aria-label="Notifications"
            onClick={() => toast('Studio mix Mix_v4 ready for review')}
          >
            <BellIcon size={16} animateOnHover animateOnTap />
          </button>
          <button type="button" className="sd-avatar" aria-label="Account" onClick={() => setSettingsOpen(true)}>
            {(accountName?.trim()[0] || 'S').toUpperCase()}
          </button>
        </div>
      </header>

      {/* 2. Genre Filter Bar */}
      <div className="sd-pill-row" role="tablist" aria-label="Genre filter">
        {GENRES.map((g) => (
          <button
            key={g}
            type="button"
            className={`sd-pill ${genre === g ? 'active' : ''}`}
            onClick={() => setGenre(g)}
          >
            {g}
          </button>
        ))}
      </div>

      {/* 3. Artists Section */}
      <section>
        <div className="sd-section-head">
          <h2 className="sd-section-title">Artists</h2>
          <span className="sd-section-meta">{filteredArtists.length} artists</span>
        </div>
        <div className="sd-hscroll">
          {filteredArtists.map((artist, idx) => (
            <motion.div
              key={artist.id}
              className={`sd-artist-card ${selectedArtist.id === artist.id ? 'active' : ''}`}
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.25, delay: idx * 0.05 }}
              onClick={() => setSelectedArtist(artist)}
            >
              <img src={artist.avatar} alt={artist.name} className="sd-artist-avatar" />
              <div className="sd-artist-name">{artist.name}</div>
              <div className="sd-tag-row">
                {artist.genres.map((tg) => (
                  <span key={tg} className="sd-tag">{tg}</span>
                ))}
              </div>
            </motion.div>
          ))}
        </div>
      </section>

      {/* 4 & 5. Session Notes + Documents */}
      <div className="sd-middle-grid">
        <section className="sd-panel">
          <div className="sd-section-head" style={{ marginBottom: 0 }}>
            <h2 className="sd-section-title">Session Notes</h2>
            <span className="sd-section-meta">Jax • Mix Thread</span>
          </div>
          <div className="sd-chat-list">
            {notes.map((m, idx) => (
              <motion.div
                key={m.id}
                className={`sd-msg ${m.sender === 'You' ? 'you' : 'other'}`}
                initial={{ opacity: 0, y: 6 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ duration: 0.22, delay: Math.min(idx, 5) * 0.07 }}
              >
                <div className="sd-msg-meta">
                  <span>{m.sender}</span>
                  <span>{m.time}</span>
                </div>
                <div>{m.text}</div>
              </motion.div>
            ))}
          </div>
          <form className="sd-chat-input-row" onSubmit={sendNote}>
            <input
              type="text"
              className="sd-chat-input"
              placeholder="Write a mix note to Jax..."
              value={draft}
              onChange={(e) => setDraft(e.target.value)}
            />
            <button type="submit" className="sd-icon-btn" aria-label="Send note">
              <SendIcon size={15} animateOnHover animateOnTap />
            </button>
          </form>
        </section>

        <section className="sd-panel">
          <div className="sd-section-head" style={{ marginBottom: 0 }}>
            <h2 className="sd-section-title">Documents</h2>
            <span className="sd-section-meta">{DOCUMENTS.length} files</span>
          </div>
          <div className="sd-doc-list">
            {DOCUMENTS.map((doc) => {
              const Icon = doc.kind === 'audio' ? FileAudio : doc.kind === 'image' ? FileImage : FileText;
              return (
                <div
                  key={doc.name}
                  className="sd-doc-item"
                  onClick={() => toast(`Opened ${doc.name}`)}
                >
                  <span className="sd-doc-icon">
                    <Icon size={17} />
                  </span>
                  <div>
                    <div className="sd-doc-name">{doc.name}</div>
                    <div className="sd-doc-size">{doc.meta}</div>
                  </div>
                </div>
              );
            })}
          </div>
        </section>
      </div>

      {/* 6. Today's Sessions */}
      <section>
        <div className="sd-section-head">
          <h2 className="sd-section-title">Today’s Sessions</h2>
          <div className="sd-pill-row">
            {SESSION_TABS.map((tab) => (
              <button
                key={tab}
                type="button"
                className={`sd-pill ${sessionTab === tab ? 'active' : ''}`}
                onClick={() => setSessionTab(tab)}
              >
                {tab}
              </button>
            ))}
          </div>
        </div>
        <div className="sd-hscroll">
          {filteredSessions.map((ses, idx) => (
            <motion.div
              key={ses.id}
              className="sd-session-card"
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.25, delay: idx * 0.05 }}
            >
              <div className="sd-session-top">
                <div>
                  <div className="sd-session-artist">{ses.artist}</div>
                  <div className="sd-session-role">{ses.role}</div>
                </div>
                <motion.span
                  className={`sd-badge ${ses.badgeClass}`}
                  initial={{ scale: 0.9, opacity: 0 }}
                  animate={{ scale: 1, opacity: 1 }}
                  transition={{ duration: 0.2, delay: idx * 0.05 + 0.08 }}
                >
                  {ses.status}
                </motion.span>
              </div>
              <div className="sd-session-title">{ses.type}</div>
              <div className="sd-session-time">{ses.datetime}</div>
              <div className="sd-session-desc">{ses.desc}</div>
            </motion.div>
          ))}
        </div>
      </section>

      {/* 7. Fixed Bottom Now Playing Bar */}
      <motion.div
        className="sd-now-bar"
        initial={{ y: 24, opacity: 0 }}
        animate={{ y: 0, opacity: 1 }}
        transition={{ duration: 0.28, ease: [0.22, 1, 0.36, 1] }}
      >
        <img src={activeArt} alt={activeTitle} className="sd-now-art" />
        <div className="sd-now-progress-wrap">
          <div className="sd-now-track">{activeTitle}</div>
          <div className="sd-now-sub">{activeSub}</div>
          <div className="sd-progress-rail">
            <div className="sd-progress-fill" style={{ width: `${progressPct}%` }} />
          </div>
        </div>
        <button type="button" className="sd-icon-btn" aria-label="Previous" onClick={playPrev}>
          <SkipBackIcon size={16} animateOnHover animateOnTap />
        </button>
        <button
          type="button"
          className="sd-play-btn"
          aria-label={playingNow ? 'Pause' : 'Play'}
          onClick={() => (currentTrack ? togglePlayback() : setDemoPlaying((p) => !p))}
        >
          {playingNow ? <PauseIcon size={16} animateOnHover animateOnTap /> : <PlayIcon size={16} animateOnHover animateOnTap />}
        </button>
        <button type="button" className="sd-icon-btn" aria-label="Next" onClick={playNext}>
          <SkipForwardIcon size={16} animateOnHover animateOnTap />
        </button>
      </motion.div>
    </div>
  );
}
