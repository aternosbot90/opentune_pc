import React, { useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import { AlertCircle, CheckCircle2, Disc3, Download, ExternalLink, HardDriveDownload, History, ListMusic, Music2, Play, RefreshCw, Search, Shuffle, Trash2, User } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { getTrackMenuProps } from '../lib/trackMenuProps';
import ArtImage from '../components/ArtImage';
import PlaylistCollage from '../components/PlaylistCollage';

const FILTERS = [
  { id: 'all', label: 'All', Icon: ListMusic },
  { id: 'playlists', label: 'Playlists', Icon: ListMusic },
  { id: 'downloaded', label: 'Downloaded', Icon: HardDriveDownload },
  { id: 'songs', label: 'Songs', Icon: Music2 },
  { id: 'artists', label: 'Artists', Icon: User },
  { id: 'spotify', label: 'Spotify', Icon: Disc3 },
];

export default function LibraryView() {
  const {
    liked,
    recent,
    playlists,
    offlineTracks,
    removeOfflineTrack,
    activePlaylistId,
    setActivePlaylistId,
    accountName,
    googleToken,
    spotifyToken,
    ytCookie,
    syncing,
    syncError,
    playTrack,
    openCreatePlaylist,
    openTrackMenu,
    openArtist,
    deletePlaylist,
    downloadTrack,
    downloadPlaylist,
    importSpotify,
    syncGoogleLibrary,
    syncSpotifyLibrary,
    syncYtPlaylists,
    setIsShuffle,
    setSettingsOpen,
    setLoginOpen,
    toast,
  } = usePlayer();

  const [filter, setFilter] = useState('all');
  const [libQuery, setLibQuery] = useState('');
  const [spInput, setSpInput] = useState('');
  const detailPl = useMemo(() => {
    if (!activePlaylistId) return null;
    if (activePlaylistId === 'liked') return { id: 'liked', name: 'Liked Songs', tracks: liked };
    if (activePlaylistId === 'recent') return { id: 'recent', name: 'Recent History', tracks: recent };
    if (String(activePlaylistId).startsWith('artist:')) {
      const artistName = String(activePlaylistId).slice(7);
      const allSaved = [...liked, ...recent, ...offlineTracks, ...playlists.flatMap((p) => p.tracks || [])]
        .filter((t, i, a) => t?.id && a.findIndex((x) => x.id === t.id) === i);
      const artistTracks = allSaved.filter((t) => {
        const primary = String(t.artist || '').split(',')[0].trim().toLowerCase();
        return primary === artistName.toLowerCase() || String(t.artist || '').toLowerCase().includes(artistName.toLowerCase());
      });
      return { id: activePlaylistId, name: artistName, tracks: artistTracks, isArtistDetail: true };
    }
    return playlists.find((p) => p.id === activePlaylistId) || null;
  }, [activePlaylistId, playlists, liked, recent, offlineTracks]);
  const setDetailPl = (pl) => setActivePlaylistId(pl ? pl.id : '');
  const offlineIds = useMemo(() => new Set(offlineTracks.map((t) => t.id)), [offlineTracks]);

  const combinedSongs = [...liked, ...recent, ...offlineTracks, ...playlists.flatMap((p) => p.tracks || [])]
    .filter((t, i, a) => t?.id && a.findIndex((x) => x.id === t.id) === i);
  const artistMap = {};
  combinedSongs.forEach((t) => {
    const a = (t.artist || '').split(',')[0].trim();
    if (!a) return;
    if (!artistMap[a]) artistMap[a] = { count: 0, thumb: t.thumbnail, rawThumb: t.rawThumbnail };
    artistMap[a].count += 1;
  });
  const topArtists = Object.entries(artistMap).sort((a, b) => b[1].count - a[1].count);

  const qNorm = libQuery.trim().toLowerCase();
  const filteredPlaylists = qNorm
    ? playlists.filter((p) => String(p.name || '').toLowerCase().includes(qNorm))
    : playlists;
  const filteredOffline = qNorm
    ? offlineTracks.filter((t) => `${t.title || ''} ${t.artist || ''}`.toLowerCase().includes(qNorm))
    : offlineTracks;
  const filteredArtists = qNorm
    ? topArtists.filter(([name]) => name.toLowerCase().includes(qNorm))
    : topArtists;

  return (
    <div className="view-stack">
      <div className="search-bar" style={{ marginBottom: 2 }}>
        <Search size={17} className="muted" />
        <input
          type="search"
          placeholder="Filter playlists, liked songs, artists..."
          value={libQuery}
          onChange={(e) => setLibQuery(e.target.value)}
        />
      </div>
      <div className="chip-strip">
        {FILTERS.map(({ id, label, Icon }) => {
          const active = filter === id;
          return (
            <button
              key={id}
              type="button"
              className={`mood-chip ${active ? 'active' : ''}`}
              onClick={() => { setFilter(id); setDetailPl(null); }}
            >
              {active && (
                <motion.span
                  layoutId="libChipBg"
                  className="chip-bg"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                />
              )}
              <span className="chip-label">
                <Icon size={15} />
                {label}
              </span>
            </button>
          );
        })}
      </div>

      <div className="section-head">
        <h2>{detailPl ? detailPl.name : 'Your Library'}</h2>
        <div className="btn-row">
          <button
            type="button"
            className="pill-btn"
            disabled={syncing}
            onClick={() => {
              if (googleToken) syncGoogleLibrary(googleToken);
              else if (spotifyToken) syncSpotifyLibrary(spotifyToken);
              else if (ytCookie) syncYtPlaylists(ytCookie);
              else setLoginOpen(true);
            }}
          >
            <RefreshCw size={14} className={syncing ? 'spin' : ''} /> {syncing ? 'Syncing...' : 'Sync'}
          </button>
          <button type="button" className="pill-btn" onClick={() => setSettingsOpen(true)}>Import</button>
          <button
            type="button"
            className="pill-btn"
            onClick={() => openCreatePlaylist([])}
          >
            New
          </button>
        </div>
      </div>

      {(syncError || (accountName && !googleToken && !spotifyToken && !ytCookie)) && (
        <div className="glass-card pad stack" style={{ borderColor: 'rgba(250,45,72,0.35)' }}>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: 10 }}>
            <AlertCircle size={18} style={{ color: 'var(--accent)', flexShrink: 0, marginTop: 2 }} />
            <div style={{ flex: 1 }}>
              <strong style={{ display: 'block', marginBottom: 4 }}>YouTube Playlist Sync</strong>
              <span className="muted small">
                {syncError || 'Your session is missing a YouTube sync token. Reconnect Google to fetch your playlists & liked songs.'}
              </span>
            </div>
          </div>
          <div className="btn-row wrap">
            <button type="button" className="primary-btn compact" onClick={() => setLoginOpen(true)}>
              Reconnect Google
            </button>
            {syncError && /not enabled|Google Cloud/i.test(syncError) && (
              <a
                className="secondary-btn compact"
                href="https://console.cloud.google.com/apis/library/youtube.googleapis.com?project=941749544293"
                target="_blank"
                rel="noreferrer"
              >
                <ExternalLink size={14} /> Enable YouTube API v3
              </a>
            )}
          </div>
        </div>
      )}

      {detailPl ? (
        <motion.div className="glass-card stack" initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 14, flexWrap: 'wrap' }}>
            <PlaylistCollage tracks={detailPl.tracks} size={76} />
            <div style={{ flex: 1, minWidth: 160 }}>
              <strong style={{ fontSize: '1.1rem', display: 'block' }}>{detailPl.name}</strong>
              <div className="muted small">{detailPl.tracks.length} songs</div>
            </div>
            <div className="btn-row wrap">
              <button
                type="button"
                className="primary-btn compact"
                onClick={() => detailPl.tracks.length && playTrack(detailPl.tracks[0], detailPl.tracks, 0)}
              >
                <Play size={14} fill="currentColor" /> Play All
              </button>
              <button
                type="button"
                className="secondary-btn compact"
                onClick={() => {
                  if (!detailPl.tracks.length) return;
                  setIsShuffle(true);
                  const rIdx = Math.floor(Math.random() * detailPl.tracks.length);
                  playTrack(detailPl.tracks[rIdx], detailPl.tracks, rIdx);
                }}
              >
                <Shuffle size={14} /> Shuffle
              </button>
              <button
                type="button"
                className="secondary-btn compact"
                onClick={() => detailPl.tracks.length && downloadPlaylist(detailPl.tracks, detailPl.name)}
              >
                <Download size={14} /> Download All
              </button>
              {detailPl.isArtistDetail && (
                <button
                  type="button"
                  className="secondary-btn compact"
                  onClick={() => openArtist(detailPl.name)}
                >
                  <User size={14} /> Artist Page
                </button>
              )}
              <button type="button" className="secondary-btn compact" onClick={() => setDetailPl(null)}>Back</button>
            </div>
          </div>
          <div className="track-list">
            {detailPl.tracks.map((t, ti) => (
              <div key={`${t.id}-${ti}`} className="track-row" {...getTrackMenuProps(t, openTrackMenu)} onClick={() => playTrack(t, detailPl.tracks, ti)}>
                <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                <div className="track-info">
                  <div className="track-title">{t.title}</div>
                  <div className="track-sub">{t.artist || ''}</div>
                </div>
                <button
                  type="button"
                  className="icon-btn"
                  aria-label="Download"
                  onClick={(e) => { e.stopPropagation(); downloadTrack(t); }}
                  style={{ color: offlineIds.has(t.id) ? '#4ade80' : undefined }}
                  title={offlineIds.has(t.id) ? 'Saved offline' : 'Download offline'}
                >
                  {offlineIds.has(t.id) ? <CheckCircle2 size={18} /> : <Download size={18} />}
                </button>
              </div>
            ))}
          </div>
        </motion.div>
      ) : (
        <>
          {(filter === 'all' || filter === 'playlists') && (
            <div className="android-pl-list">
              {filteredPlaylists.map((p, i) => (
                <motion.div
                  key={p.id}
                  className="android-pl-card"
                  whileTap={{ scale: 0.985 }}
                  onClick={() => setDetailPl(p)}
                >
                  <PlaylistCollage tracks={p.tracks} size={62} />
                  <div className="track-info">
                    <div className="android-pl-title">{p.name}</div>
                    <div className="android-pl-sub">{p.tracks.length} songs</div>
                  </div>
                  <button
                    type="button"
                    className="icon-btn"
                    aria-label="Play playlist"
                    onClick={(e) => { e.stopPropagation(); if (p.tracks?.length) playTrack(p.tracks[0], p.tracks, 0); }}
                  >
                    <Play size={18} fill="currentColor" />
                  </button>
                  <button
                    type="button"
                    className="icon-btn"
                    aria-label="Delete playlist"
                    onClick={(e) => { e.stopPropagation(); deletePlaylist(i); }}
                  >
                    <Trash2 size={17} />
                  </button>
                </motion.div>
              ))}

              {/* Liked Songs card matching Android LibraryMixScreen */}
              <motion.div
                className="android-pl-card"
                whileTap={{ scale: 0.985 }}
                onClick={() => (liked.length ? setDetailPl({ id: 'liked', name: 'Liked Songs', tracks: liked }) : toast('Tap the heart icon on any song to like it'))}
              >
                <PlaylistCollage tracks={liked} isLiked size={62} />
                <div className="track-info">
                  <div className="android-pl-title">Liked Songs</div>
                  <div className="android-pl-sub">{liked.length} songs</div>
                </div>
              </motion.div>

              {filter === 'all' && (
                <motion.div
                  className="android-pl-card"
                  whileTap={{ scale: 0.985 }}
                  onClick={() => (recent.length ? setDetailPl({ id: 'recent', name: 'Recent History', tracks: recent }) : toast('No listening history yet'))}
                >
                  {recent.length >= 4 ? (
                    <PlaylistCollage tracks={recent} size={62} />
                  ) : (
                    <div className="pl-collage empty" style={{ width: 62, height: 62 }}>
                      <History size={24} />
                    </div>
                  )}
                  <div className="track-info">
                    <div className="android-pl-title">Recent History</div>
                    <div className="android-pl-sub">{recent.length} songs</div>
                  </div>
                </motion.div>
              )}
            </div>
          )}

          {(filter === 'all' || filter === 'downloaded') && (
            <div className="glass-card stack">
              <div className="section-head">
                <div>
                  <strong>Downloaded Offline</strong>
                  <div className="muted small">{offlineTracks.length} cached songs (plays without internet)</div>
                </div>
                {offlineTracks.length > 0 && (
                  <button
                    type="button"
                    className="primary-btn compact"
                    onClick={() => playTrack(offlineTracks[0], offlineTracks, 0)}
                  >
                    <Play size={14} fill="currentColor" /> Play Offline
                  </button>
                )}
              </div>
              {offlineTracks.length === 0 ? (
                <div className="muted small">Tap the download icon on any song or playlist to cache it in your browser for offline playback.</div>
              ) : (
                <div className="track-list">
                  {filteredOffline.map((t, ti) => (
                    <div key={`off-${t.id}`} className="track-row" onClick={() => playTrack(t, filteredOffline, ti)}>
                      <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                      <div className="track-info">
                        <div className="track-title">{t.title}</div>
                        <div className="track-sub">{t.artist || 'Cached offline'}</div>
                      </div>
                      <button
                        type="button"
                        className="icon-btn"
                        aria-label="Remove offline copy"
                        onClick={(e) => { e.stopPropagation(); removeOfflineTrack(t.id); toast(`Removed ${t.title} from offline cache`); }}
                      >
                        <Trash2 size={16} />
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {filter === 'songs' && (
            <div className="track-list">
              {combinedSongs.length > 0 ? combinedSongs.map((t, i) => (
                <div key={t.id} className="track-row" {...getTrackMenuProps(t, openTrackMenu)} onClick={() => playTrack(t, combinedSongs, i)}>
                  <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                  <div className="track-info">
                    <div className="track-title">{t.title}</div>
                    <div className="track-sub">{t.artist || ''}</div>
                  </div>
                  <button type="button" className="icon-btn" aria-label="Download" onClick={(e) => { e.stopPropagation(); downloadTrack(t); }}>
                    <Download size={18} />
                  </button>
                </div>
              )) : <div className="glass-card muted small">No saved songs yet.</div>}
            </div>
          )}

          {filter === 'artists' && (
            <div className="track-list">
              {filteredArtists.length > 0 ? filteredArtists.map(([name, info]) => (
                <div
                  key={name}
                  className="track-row"
                  style={{ cursor: 'pointer' }}
                  onClick={() => setDetailPl({ id: `artist:${name}`, name })}
                >
                  <ArtImage
                    src={info.thumb}
                    fallback={info.rawThumb}
                    alt={name}
                    style={{ borderRadius: '50%' }}
                  />
                  <div className="track-info">
                    <div className="track-title">{name}</div>
                    <div className="track-sub">{info.count} track{info.count === 1 ? '' : 's'}</div>
                  </div>
                  <button
                    type="button"
                    className="pill-btn compact-pill"
                    onClick={(e) => {
                      e.stopPropagation();
                      openArtist(name);
                    }}
                  >
                    Artist Page
                  </button>
                </div>
              )) : <div className="glass-card muted small">Play or save some tracks to see your artists here.</div>}
            </div>
          )}

          {filter === 'spotify' && (
            <div className="glass-card stack">
              <strong>Import any public Spotify playlist</strong>
              <span className="muted small">Paste a Spotify playlist URL or name to bring its songs into OpenTune.</span>
              <input type="url" placeholder="https://open.spotify.com/playlist/..." value={spInput} onChange={(e) => setSpInput(e.target.value)} />
              <button type="button" className="primary-btn compact" onClick={() => importSpotify(spInput)}>Import Playlist</button>
            </div>
          )}
        </>
      )}
    </div>
  );
}
