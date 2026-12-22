const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('api', {
  // Window controls
  minimize: () => ipcRenderer.invoke('window-minimize'),
  maximize: () => ipcRenderer.invoke('window-maximize'),
  close: () => ipcRenderer.invoke('window-close'),
  isMaximized: () => ipcRenderer.invoke('is-window-maximized'),
  onMaximizedChange: (callback) => ipcRenderer.on('window-maximized-state', (_event, state) => callback(state)),
  setMiniPlayer: (enable) => ipcRenderer.invoke('set-mini-player', enable),
  onMiniPlayerChange: (callback) => ipcRenderer.on('mini-player-state', (_event, isMini) => callback(isMini)),

  // System & external links
  openExternalUrl: (url) => ipcRenderer.invoke('open-external-url', url),

  // YouTube Music APIs
  search: (query, filter = 'song') => ipcRenderer.invoke('search', { query, filter }),
  getSearchSuggestions: (query) => ipcRenderer.invoke('get-search-suggestions', query),
  getHomeFeed: () => ipcRenderer.invoke('get-home-feed'),
  getExploreCategories: () => ipcRenderer.invoke('get-explore-categories'),
  getExploreData: () => ipcRenderer.invoke('get-explore-data'),
  getUpNext: (videoId) => ipcRenderer.invoke('get-up-next', videoId),
  getAlbum: (albumId) => ipcRenderer.invoke('get-album', albumId),
  getPlaylist: (playlistId, opts = {}) => ipcRenderer.invoke('get-playlist', playlistId, opts),
  getArtist: (artistId) => ipcRenderer.invoke('get-artist', artistId),
  getLibrary: () => ipcRenderer.invoke('get-library'),
  getTrackDetails: (videoId, meta = {}) => ipcRenderer.invoke('get-track-details', videoId, meta),
  getFastTrackStats: (videoId) => ipcRenderer.invoke('get-fast-track-stats', videoId),
  getAnimatedCover: (track) => ipcRenderer.invoke('get-animated-cover', track),
  getTrackComments: (payload) => ipcRenderer.invoke('get-track-comments', payload),
  getMoreTrackComments: (videoId) => ipcRenderer.invoke('get-more-track-comments', videoId),
  postTrackComment: (videoId, text, meta = {}) => ipcRenderer.invoke('post-track-comment', { videoId, text, ...meta }),
  getSponsorBlockSegments: (videoId) => ipcRenderer.invoke('get-sponsorblock-segments', videoId),

  // Playback & Lyrics
  getStreamUrl: (videoId) => ipcRenderer.invoke('get-stream-url', videoId),
  getVideoStreamUrl: (videoId) => ipcRenderer.invoke('get-video-stream-url', videoId),
  preloadStream: (videoId) => ipcRenderer.invoke('preload-stream', videoId),
  getLyrics: (title, artist, duration, trackId) => {
    if (typeof title === 'object' && title !== null) {
      return ipcRenderer.invoke('get-lyrics', title);
    }
    return ipcRenderer.invoke('get-lyrics', { title, artist, duration, trackId });
  },
  searchLyrics: (query) => ipcRenderer.invoke('search-lyrics', query),
  transliterateLyricsHinglish: (text) => ipcRenderer.invoke('transliterate-lyrics-hinglish', text),

  // Auth / Login methods
  startGoogleDeviceAuth: () => ipcRenderer.invoke('start-google-device-auth'),
  cancelGoogleDeviceAuth: () => ipcRenderer.invoke('cancel-google-device-auth'),
  onAuthDevicePending: (callback) => ipcRenderer.on('auth-device-pending', (_event, data) => callback(data)),
  openLoginWindow: () => ipcRenderer.invoke('open-login-window'),
  saveManualCookie: (cookie) => ipcRenderer.invoke('save-manual-cookie', cookie),
  signOut: () => ipcRenderer.invoke('sign-out'),
  getAccountProfile: () => ipcRenderer.invoke('get-account-profile'),
  onAuthChanged: (callback) => ipcRenderer.on('auth-changed', (_event, profile) => callback(profile)),
  clearCache: () => ipcRenderer.invoke('clear-cache'),

  // Downloads Engine & Sync
  checkLocalTrackFile: (track, downloadDir) => ipcRenderer.invoke('check-local-track-file', { track, downloadDir }),
  downloadPlaylist: (playlist) => ipcRenderer.invoke('download-playlist', playlist),
  cancelPlaylistDownload: () => ipcRenderer.invoke('cancel-playlist-download'),
  onDownloadProgress: (callback) => {
    const listener = (_event, data) => callback(data);
    ipcRenderer.on('download-playlist-progress', listener);
    return () => ipcRenderer.removeListener('download-playlist-progress', listener);
  },
  openDownloadFolder: (folderPath) => ipcRenderer.invoke('open-download-folder', folderPath),
  downloadSingleTrack: (payload) => ipcRenderer.invoke('download-single-track', payload),
  getDownloadConfig: () => ipcRenderer.invoke('get-download-config'),
  setDownloadConfig: (cfg) => ipcRenderer.invoke('set-download-config', cfg),
  chooseDownloadFolder: () => ipcRenderer.invoke('choose-download-folder'),
  syncOfflineTracks: (tracks) => ipcRenderer.invoke('sync-offline-tracks', tracks),
  cacheMissingOfflineAssets: (tracks) => ipcRenderer.invoke('cache-missing-offline-assets', tracks),

  // YouTube Music Playlist Cloud Sync
  createYtPlaylist: (payload) => ipcRenderer.invoke('create-yt-playlist', payload),
  addToYtPlaylist: (payload) => ipcRenderer.invoke('add-to-yt-playlist', payload),
  removeFromYtPlaylist: (payload) => ipcRenderer.invoke('remove-from-yt-playlist', payload),

  // Spotify Import & Sign-In
  spotifyGetSession: () => ipcRenderer.invoke('spotify-get-session'),
  spotifyLoginWindow: () => ipcRenderer.invoke('spotify-login-window'),
  spotifyLoginCookie: (rawCookie) => ipcRenderer.invoke('spotify-login-cookie', rawCookie),
  spotifyLogout: () => ipcRenderer.invoke('spotify-logout'),
  spotifyImportSource: (payload) => ipcRenderer.invoke('spotify-import-source', payload),
  onSpotifyImportProgress: (callback) => {
    const listener = (_event, data) => callback(data);
    ipcRenderer.on('spotify-import-progress', listener);
    return () => ipcRenderer.removeListener('spotify-import-progress', listener);
  },

  // In-App Auto Updates (Windows & macOS)
  checkForUpdates: () => ipcRenderer.invoke('check-for-updates'),
  scrobbleSubmit: (payload) => ipcRenderer.invoke('scrobble-submit', payload),
  scrobbleTestListenBrainz: (cfg) => ipcRenderer.invoke('scrobble-test-lb', cfg),
  scrobbleLastfmLogin: (cfg) => ipcRenderer.invoke('scrobble-lfm-login', cfg),
  cacheTrackAudio: (track) => ipcRenderer.invoke('cache-track-audio', track),
  getCachedTracks: () => ipcRenderer.invoke('get-cached-tracks'),
  scanDownloadedPlaylists: () => ipcRenderer.invoke('scan-downloaded-playlists'),
  markPlaylistDeleted: (pl) => ipcRenderer.invoke('mark-playlist-deleted', pl),
  downloadUpdate: () => ipcRenderer.invoke('download-update'),
  installUpdateNow: () => ipcRenderer.invoke('install-update-now'),
  getAppVersion: () => ipcRenderer.invoke('get-app-version'),
  // OpenTune AI Assistant
  aiGetConfig: () => ipcRenderer.invoke('ai-get-config'),
  aiSaveConfig: (patch) => ipcRenderer.invoke('ai-save-config', patch),
  aiTestConnection: (override) => ipcRenderer.invoke('ai-test-connection', override),
  aiListModels: (override) => ipcRenderer.invoke('ai-list-models', override),
  aiChat: (payload) => ipcRenderer.invoke('ai-chat', payload),
  aiGeneratePlaylist: (payload) => ipcRenderer.invoke('ai-generate-playlist', payload),
  aiAnalyzeLyrics: (payload) => ipcRenderer.invoke('ai-analyze-lyrics', payload),
  aiDjQueue: (payload) => ipcRenderer.invoke('ai-dj-queue', payload),
  aiSpeechPacks: () => ipcRenderer.invoke('ai-speech-packs'),
  aiDownloadSpeechPack: (packId) => ipcRenderer.invoke('ai-download-speech-pack', packId),
  aiDeleteSpeechPack: (packId) => ipcRenderer.invoke('ai-delete-speech-pack', packId),
  aiMiniModelStatus: () => ipcRenderer.invoke('ai-mini-model-status'),
  aiDownloadMiniModel: () => ipcRenderer.invoke('ai-download-mini-model'),
  aiDeleteMiniModel: () => ipcRenderer.invoke('ai-delete-mini-model'),
  aiWebSearch: (query) => ipcRenderer.invoke('ai-web-search', query),
  onAiSpeechProgress: (callback) => {
    const listener = (_event, data) => callback(data);
    ipcRenderer.on('ai-speech-progress', listener);
    return () => ipcRenderer.removeListener('ai-speech-progress', listener);
  },

  onUpdateStatus: (callback) => {
    const listener = (_event, data) => callback(data);
    ipcRenderer.on('update-status', listener);
    return () => ipcRenderer.removeListener('update-status', listener);
  }
});
