/* OpenTune Web & iOS PWA Controller */
(() => {
  const STORAGE_KEYS = {
    ai: 'opentune_web_ai_cfg',
    playlists: 'opentune_web_playlists',
    liked: 'opentune_web_liked',
    recent: 'opentune_web_recent',
    theme: 'opentune_web_theme',
    installDismissed: 'opentune_web_ios_dismissed'
  };

  const PROVIDERS = {
    pollinations: { label: 'Pollinations AI', endpoint: 'https://text.pollinations.ai/openai', defaultModel: 'openai-fast' },
    gemini: { label: 'Google Gemini', endpoint: 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', defaultModel: 'gemini-3.1-flash-lite-preview' },
    groq: { label: 'Groq', endpoint: 'https://api.groq.com/openai/v1/chat/completions', defaultModel: 'llama-3.3-70b-versatile' },
    openrouter: { label: 'OpenRouter', endpoint: 'https://openrouter.ai/api/v1/chat/completions', defaultModel: 'meta-llama/llama-3.3-70b-instruct:free' },
    custom: { label: 'Custom', endpoint: '', defaultModel: '' }
  };

  const PIPED_INSTANCES = [
    'https://pipedapi.kavin.rocks',
    'https://pipedapi.adminforge.de',
    'https://api.piped.yt'
  ];

  const state = {
    queue: [],
    queueIndex: -1,
    currentTrack: null,
    isShuffle: false,
    repeatMode: 'none',
    messages: [],
    liked: loadJson(STORAGE_KEYS.liked, []),
    playlists: loadJson(STORAGE_KEYS.playlists, []),
    recent: loadJson(STORAGE_KEYS.recent, []),
    aiConfig: {
      provider: 'pollinations',
      model: 'openai-fast',
      apiKey: '',
      customEndpoint: '',
      translateLanguage: 'English',
      wakePhrase: 'hey opentune',
      wakeEnabled: true,
      voiceReplies: true,
      ...loadJson(STORAGE_KEYS.ai, {})
    }
  };

  const audio = document.getElementById('audio-el');
  let ytPlayer = null;
  let ytReady = false;
  let ytReadyPromise = null;
  let activeEngine = 'audio'; // 'audio' | 'yt'
  let ytPlaying = false;
  let ytTimer = null;

  function loadYtIframeApi() {
    if (window.YT && window.YT.Player) return Promise.resolve();
    if (ytReadyPromise) return ytReadyPromise;
    ytReadyPromise = new Promise((resolve) => {
      const prev = window.onYouTubeIframeAPIReady;
      window.onYouTubeIframeAPIReady = () => {
        if (typeof prev === 'function') prev();
        resolve();
      };
      const tag = document.createElement('script');
      tag.src = 'https://www.youtube.com/iframe_api';
      tag.async = true;
      document.head.appendChild(tag);
      setTimeout(resolve, 6000);
    });
    return ytReadyPromise;
  }

  async function ensureYtPlayer(initialVideoId) {
    await loadYtIframeApi();
    if (ytPlayer && ytReady) return ytPlayer;
    if (!window.YT || !window.YT.Player) throw new Error('YouTube Player API unavailable');
    return new Promise((resolve, reject) => {
      const host = document.getElementById('yt-audio-host');
      if (!host) return reject(new Error('Missing audio host'));
      host.innerHTML = '<div id="yt-audio-player"></div>';
      ytPlayer = new window.YT.Player('yt-audio-player', {
        height: '2',
        width: '2',
        videoId: initialVideoId || '',
        playerVars: {
          autoplay: 1,
          playsinline: 1,
          controls: 0,
          rel: 0,
          modestbranding: 1,
          origin: location.origin
        },
        events: {
          onReady: () => {
            ytReady = true;
            resolve(ytPlayer);
          },
          onStateChange: (ev) => {
            if (activeEngine !== 'yt') return;
            const s = ev.data;
            ytPlaying = (s === 1 || s === 3);
            updatePlayerUi();
            if (s === 0) playNext();
          },
          onError: () => {
            if (activeEngine === 'yt') {
              ytPlaying = false;
              updatePlayerUi();
              toast('Stream unavailable for this song.');
            }
          }
        }
      });
    });
  }

  function startYtProgressTimer() {
    clearInterval(ytTimer);
    ytTimer = setInterval(() => {
      if (activeEngine !== 'yt' || !ytPlayer || !ytReady) return;
      try {
        const cur = ytPlayer.getCurrentTime?.() || 0;
        const dur = ytPlayer.getDuration?.() || 0;
        document.getElementById('np-cur').textContent = fmtTime(cur);
        document.getElementById('np-dur').textContent = fmtTime(dur);
        if (dur > 0) document.getElementById('np-seek').value = (cur / dur) * 100;
      } catch {}
    }, 500);
  }

  function isPlaybackActive() {
    return activeEngine === 'yt' ? ytPlaying : !audio.paused;
  }

  function togglePlayback() {
    if (activeEngine === 'yt' && ytPlayer && ytReady) {
      if (ytPlaying) ytPlayer.pauseVideo();
      else ytPlayer.playVideo();
      return;
    }
    if (audio.paused) audio.play().catch(() => {});
    else audio.pause();
  }

  function pauseAllPlayback() {
    audio.pause();
    if (ytPlayer && ytReady) {
      try { ytPlayer.pauseVideo(); } catch {}
    }
    ytPlaying = false;
  }

  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  let wakeRec = null;
  let awaitUntil = 0;
  let savedVol = null;
  let overlayTimer = null;

  function loadJson(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch { return fallback; }
  }
  function saveJson(key, val) {
    try { localStorage.setItem(key, JSON.stringify(val)); } catch {}
  }
  function esc(s) {
    return String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }
  function fmtTime(sec) {
    if (!Number.isFinite(sec) || sec < 0) return '0:00';
    const m = Math.floor(sec / 60);
    const s = Math.floor(sec % 60).toString().padStart(2, '0');
    return `${m}:${s}`;
  }
  let toastTimer = null;
  function toast(msg) {
    const el = document.getElementById('toast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2600);
  }

  // ---------- NAVIGATION ----------
  function navigate(view) {
    document.querySelectorAll('.view').forEach(v => v.classList.toggle('active', v.id === `view-${view}`));
    document.querySelectorAll('.bottom-nav .nav-btn').forEach(b => b.classList.toggle('active', b.dataset.nav === view));
    const fab = document.getElementById('fab-ai-btn');
    if (fab) fab.hidden = (view === 'ai' || view === 'video');
    if (view === 'library') renderLibrary();
    if (view === 'home') renderHome();
    if (view === 'history') renderHistory();
    if (view === 'stats') renderStats();
    if (view === 'video') {
      const input = document.getElementById('video-search-input');
      if (state.currentTrack && !input.value) {
        input.value = `${state.currentTrack.title} ${state.currentTrack.artist || ''} official video`.trim();
        searchVideo(input.value);
      }
    }
    if (view === 'ai') syncLyricsNowBanner();
  }

  function renderHistory() {
    const el = document.getElementById('history-list');
    if (!el) return;
    el.innerHTML = state.recent.length
      ? state.recent.map((t, i) => `
        <div class="track-row" data-hist="${i}">
          <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
          <button type="button" class="primary-btn compact">Play</button>
        </div>`).join('')
      : `<div class="muted small">No listening history yet.</div>`;
    el.querySelectorAll('[data-hist]').forEach(row => row.addEventListener('click', () => {
      const i = Number(row.dataset.hist);
      playTrack(state.recent[i], state.recent, i);
    }));
  }

  function renderStats() {
    const plays = Number(localStorage.getItem('opentune_web_play_count') || state.recent.length || 0);
    document.getElementById('stat-total-plays').textContent = String(plays);
    document.getElementById('stat-liked-count').textContent = String(state.liked.length);
    document.getElementById('stat-pl-count').textContent = String(state.playlists.length);
    const counts = {};
    state.recent.forEach(t => {
      const a = (t.artist || '').trim();
      if (a) counts[a] = (counts[a] || 0) + 1;
    });
    const top = Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, 8);
    document.getElementById('stats-artists').innerHTML = top.length
      ? top.map(([name, c]) => `<div class="track-row"><div class="track-info"><div class="track-title">${esc(name)}</div><div class="track-sub">${c} play${c === 1 ? '' : 's'}</div></div></div>`).join('')
      : `<div class="muted small">Listen to more songs to see your top artists.</div>`;
  }

  function syncAccountUi() {
    const name = localStorage.getItem('opentune_web_account_name') || '';
    const hasCookie = Boolean(localStorage.getItem('opentune_web_yt_cookie'));
    const initial = (name.trim()[0] || 'T').toUpperCase();
    const av = document.getElementById('avatar-initial');
    if (av) av.textContent = initial;
    const badge = document.getElementById('account-status-badge');
    if (badge) badge.textContent = name ? `Signed in: ${name}` : (hasCookie ? 'Synced' : 'Guest');
    const nameInp = document.getElementById('set-account-name');
    if (nameInp && !nameInp.value) nameInp.value = name;
  }

  // ---------- PIPED SEARCH & STREAM ----------
  async function pipedFetch(path) {
    let lastErr;
    for (const base of PIPED_INSTANCES) {
      try {
        const res = await fetch(`${base}${path}`, { signal: AbortSignal.timeout(7500) });
        if (res.ok) return await res.json();
        lastErr = new Error(`HTTP ${res.status}`);
      } catch (e) { lastErr = e; }
    }
    throw lastErr || new Error('Music API unreachable');
  }

  function hiResThumb(url) { if (!url) return 'icon.png'; return String(url).replace(/=w\\d+-h\\d+[^&]*/g, '=w1000-h1000').replace(/w\\d+-h\\d+/g, 'w1000-h1000').replace(/s\\d+(-c)?/g, 's1000$1'); }

  function normalizeTrack(t) { return t ? { ...t, thumbnail: hiResThumb(t.thumbnail) } : t; }

  async function searchSongs(query, filter = 'music_songs') {
    const type = filter === 'videos' ? 'video' : 'song';
    // 1. Primary: Vercel Serverless YouTube Music InnerTube API (zero CORS, real YT Music!)
    try {
      const apiRes = await fetch(`./api/search?q=${encodeURIComponent(query)}&type=${type}`, {
        signal: AbortSignal.timeout(9000)
      });
      if (apiRes.ok) {
        const apiData = await apiRes.json();
        if (apiData?.ok && Array.isArray(apiData.items) && apiData.items.length > 0) {
          return apiData.items.map(normalizeTrack);
        }
      }
    } catch {}

    // 2. Fallback: Public Piped instances
    try {
      const data = await pipedFetch(`/search?q=${encodeURIComponent(query)}&filter=${filter}`);
      const items = Array.isArray(data?.items) ? data.items : [];
      const mapped = items
        .filter(it => it && it.url && (it.type === 'stream' || !it.type))
        .map(it => {
          const idMatch = String(it.url).match(/[?&]v=([^&]+)/);
          const id = idMatch ? idMatch[1] : String(it.url).split('/').pop();
          return {
            id,
            title: it.title || 'Unknown',
            artist: it.uploaderName || '',
            duration: it.duration || 0,
            thumbnail: it.thumbnail || 'icon.png'
          };
        })
        .filter(t => t.id);
      if (mapped.length > 0) return mapped.map(normalizeTrack);
    } catch {}

    // 3. Always-online CORS-free fallback: iTunes Search API (works even locally without Vercel!)
    const itRes = await fetch(`https://itunes.apple.com/search?media=music&limit=15&term=${encodeURIComponent(query)}`);
    if (!itRes.ok) throw new Error('Search unavailable');
    const itData = await itRes.json();
    return (itData.results || []).map(r => ({
      id: `itunes_${r.trackId}`,
      previewUrl: r.previewUrl || '',
      title: r.trackName || 'Unknown',
      artist: r.artistName || '',
      duration: Math.round((r.trackTimeMillis || 0) / 1000),
      thumbnail: String(r.artworkUrl100 || 'icon.png').replace('100x100', '512x512')
    }));
  }

  async function getAudioStreamUrl(videoId) {
    if (state.currentTrack?.id === videoId && state.currentTrack?.previewUrl) {
      return state.currentTrack.previewUrl;
    }
    const data = await pipedFetch(`/streams/${encodeURIComponent(videoId)}`);
    const streams = Array.isArray(data?.audioStreams) ? data.audioStreams : [];
    if (streams.length === 0) throw new Error('No audio stream available');
    streams.sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
    return streams[0].url;
  }

  async function playTrack(track, queue = null, idx = 0) {
    if (!track?.id) return;
    if (Array.isArray(queue)) {
      state.queue = queue;
      state.queueIndex = idx;
    }
    state.currentTrack = track;
    state.recent = [track, ...state.recent.filter(t => t.id !== track.id)].slice(0, 20);
    saveJson(STORAGE_KEYS.recent, state.recent);
    const totalPlays = Number(localStorage.getItem('opentune_web_play_count') || 0) + 1;
    localStorage.setItem('opentune_web_play_count', String(totalPlays));
    updatePlayerUi();
    syncLyricsNowBanner();

    if ('mediaSession' in navigator) {
      try {
        navigator.mediaSession.metadata = new MediaMetadata({
          title: track.title,
          artist: track.artist || 'OpenTune',
          artwork: [{ src: track.thumbnail || 'icon.png', sizes: '512x512', type: 'image/png' }]
        });
      } catch {}
    }

    // 1. Direct previewUrl (iTunes fallback) -> HTML5 <audio>
    if (track.previewUrl) {
      if (ytPlayer && ytReady) { try { ytPlayer.pauseVideo(); } catch {} }
      activeEngine = 'audio';
      ytPlaying = false;
      audio.src = track.previewUrl;
      audio.play().then(updatePlayerUi).catch(() => toast('Tap Play to start audio.'));
      return;
    }

    // 2. YouTube Music song -> Full-length embedded YT IFrame Audio Player (no Piped CORS errors!)
    toast(`Playing ${track.title}...`);
    try {
      audio.pause();
      activeEngine = 'yt';
      const player = await ensureYtPlayer(track.id);
      if (player.loadVideoById) player.loadVideoById(track.id);
      player.setPlaybackRate?.(Number(document.getElementById('set-speed')?.value || 1));
      player.playVideo?.();
      ytPlaying = true;
      startYtProgressTimer();
      updatePlayerUi();
      return;
    } catch {}

    // 3. Fallback: Piped direct audio stream
    try {
      activeEngine = 'audio';
      const url = await getAudioStreamUrl(track.id);
      audio.src = url;
      await audio.play();
      updatePlayerUi();
    } catch {
      toast('Opening Video Player...');
      openVideoId(track.id);
      navigate('video');
    }
  }

  function updatePlayerUi() {
    const t = state.currentTrack;
    const mini = document.getElementById('mini-player');
    if (mini) mini.hidden = !t;
    document.body.classList.toggle('has-mini-player', Boolean(t));
    if (!t) return;
    document.getElementById('mini-art').src = t.thumbnail || 'icon.png';
    document.getElementById('mini-title').textContent = t.title;
    document.getElementById('mini-artist').textContent = t.artist || 'OpenTune';
    document.getElementById('np-art').src = t.thumbnail || 'icon.png';
    document.getElementById('np-title').textContent = t.title;
    document.getElementById('np-artist').textContent = t.artist || 'OpenTune';
    const playing = isPlaybackActive();
    const playSvg = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z"/></svg>';
    const pauseSvg = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z"/></svg>';
    document.getElementById('mini-play-btn').innerHTML = playing ? pauseSvg : playSvg;
    document.getElementById('np-play').innerHTML = playing ? pauseSvg : playSvg;
    const isLiked = state.liked.some(x => x.id === t.id);
    document.getElementById('player-like-btn').innerHTML = isLiked
      ? '<svg viewBox="0 0 24 24" fill="currentColor" style="color:#fa2d48;"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>'
      : '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>';
    document.getElementById('np-shuffle').classList.toggle('active', state.isShuffle);
    document.getElementById('np-repeat').classList.toggle('active', state.repeatMode !== 'none');
  }

  function playNext() {
    if (!state.queue.length) return;
    if (state.repeatMode === 'one') { audio.currentTime = 0; audio.play(); return; }
    let nextIdx = state.isShuffle
      ? Math.floor(Math.random() * state.queue.length)
      : state.queueIndex + 1;
    if (nextIdx >= state.queue.length) {
      if (state.repeatMode === 'all') nextIdx = 0;
      else return;
    }
    playTrack(state.queue[nextIdx], state.queue, nextIdx);
  }
  function playPrev() {
    if (audio.currentTime > 4) { audio.currentTime = 0; return; }
    if (!state.queue.length) return;
    const prevIdx = Math.max(0, state.queueIndex - 1);
    playTrack(state.queue[prevIdx], state.queue, prevIdx);
  }

  // ---------- VIDEO ----------
  function openVideoId(id) {
    pauseAllPlayback();
    updatePlayerUi();
    document.getElementById('video-iframe').src = `https://www.youtube.com/embed/${encodeURIComponent(id)}?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1`;
  }
  async function searchVideo(q) {
    const out = document.getElementById('video-results');
    out.innerHTML = `<div class="muted small">Searching videos...</div>`;
    try {
      const items = await searchSongs(q, 'videos');
      if (items[0]) openVideoId(items[0].id);
      out.innerHTML = items.slice(0, 8).map((t, i) => `
        <div class="track-row" data-vid-idx="${i}">
          <img src="${esc(t.thumbnail)}" alt="">
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist)}</div></div>
          <button type="button" class="primary-btn compact">Watch</button>
        </div>`).join('');
      out.querySelectorAll('[data-vid-idx]').forEach(el => {
        el.addEventListener('click', () => openVideoId(items[Number(el.dataset.vidIdx)].id));
      });
    } catch (e) {
      out.innerHTML = `<div class="muted small">Video search error: ${esc(e.message)}</div>`;
    }
  }

  // ---------- LYRICS ----------
  async function fetchLyrics(title, artist) {
    if (!title) return '';
    try {
      const res = await fetch(`https://lrclib.net/api/get?track_name=${encodeURIComponent(title)}&artist_name=${encodeURIComponent(artist || '')}`);
      if (res.ok) {
        const d = await res.json();
        const txt = (d.syncedLyrics || d.plainLyrics || '').replace(/\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]/g, '').trim();
        if (txt) return txt;
      }
    } catch {}
    try {
      const res = await fetch(`https://api.lyrics.ovh/v1/${encodeURIComponent(artist || '')}/${encodeURIComponent(title)}`);
      if (res.ok) {
        const d = await res.json();
        if (d.lyrics) return d.lyrics.trim();
      }
    } catch {}
    return '';
  }

  // ---------- HOME & LIBRARY ----------
  let homeFeed = [];
  let homeFeedLoading = false;

  async function loadHomeFeed(query = 'trending hindi english songs') {
    if (homeFeedLoading) return;
    homeFeedLoading = true;
    const heroEl = document.getElementById('home-hero-strip');
    const trendEl = document.getElementById('home-trending');
    if (heroEl && !heroEl.children.length) {
      heroEl.innerHTML = `<div class="muted small" style="padding:12px 0;">Loading songs...</div>`;
    }
    try {
      const items = await searchSongs(query, 'music_songs');
      if (items.length) {
        homeFeed = items;
        renderHome();
      }
    } catch {
      if (trendEl && !homeFeed.length) {
        trendEl.innerHTML = `<div class="muted small">Could not load feed. Try searching or tapping Refresh.</div>`;
      }
    } finally {
      homeFeedLoading = false;
    }
  }

  function renderHome() {
    const heroEl = document.getElementById('home-hero-strip');
    const picksEl = document.getElementById('home-quick-picks');
    const trendEl = document.getElementById('home-trending');
    const playSvg = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z"/></svg>';
    const dlSvg = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M5 20h14v-2H5v2zM19 9h-4V3H9v6H5l7 7 7-7z"/></svg>';

    const heroItems = homeFeed.slice(0, 5);
    if (heroEl) {
      heroEl.innerHTML = heroItems.length
        ? heroItems.map((t, i) => `
          <div class="hero-slide" data-hero="${i}">
            <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
            <div class="hero-slide-overlay">
              <div class="hero-slide-title">${esc(t.title)}</div>
              <div class="hero-slide-artist">${esc(t.artist || '')}</div>
            </div>
          </div>`).join('')
        : `<div class="muted small" style="padding:12px 0;">Loading featured songs...</div>`;
      heroEl.querySelectorAll('[data-hero]').forEach(el => {
        el.addEventListener('click', () => {
          const i = Number(el.dataset.hero);
          playTrack(heroItems[i], homeFeed, i);
        });
      });
    }

    const items = state.recent.length ? state.recent.slice(0, 6) : homeFeed.slice(0, 6);
    picksEl.innerHTML = items.length
      ? items.map((t, i) => `
        <div class="pick-card" data-pick="${i}">
          <div class="pick-art-wrap">
            <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
            <span class="pick-play-badge">${playSvg}</span>
          </div>
          <div class="pick-title">${esc(t.title)}</div>
          <div class="pick-artist">${esc(t.artist || '')}</div>
        </div>`).join('')
      : `<div class="muted small" style="grid-column:1/-1;">Fetching songs...</div>`;
    picksEl.querySelectorAll('[data-pick]').forEach(el => {
      el.addEventListener('click', () => {
        const i = Number(el.dataset.pick);
        playTrack(items[i], items, i);
      });
    });

    if (trendEl) {
      const trendItems = homeFeed.slice(0, 10);
      trendEl.innerHTML = trendItems.length
        ? trendItems.map((t, i) => `
          <div class="track-row" data-trend="${i}">
            <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
            <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
            <button type="button" class="icon-btn" data-trend-dl="${i}" aria-label="Download">${dlSvg}</button>
          </div>`).join('')
        : `<div class="muted small">Tap Refresh to load trending songs.</div>`;
      trendEl.querySelectorAll('[data-trend-dl]').forEach(btn => {
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          downloadTrackWeb(trendItems[Number(btn.dataset.trendDl)]);
        });
      });
      trendEl.querySelectorAll('[data-trend]').forEach(el => {
        el.addEventListener('click', () => {
          const i = Number(el.dataset.trend);
          playTrack(trendItems[i], trendItems, i);
        });
      });
    }

    const plEl = document.getElementById('home-playlists');
    plEl.innerHTML = state.playlists.length
      ? state.playlists.map((p, i) => `
        <div class="track-row" data-home-pl="${i}">
          <div class="track-info"><div class="track-title">${esc(p.name)}</div><div class="track-sub">${p.tracks.length} songs</div></div>
          <button type="button" class="primary-btn compact">Play</button>
        </div>`).join('')
      : `<div class="muted small">Create or generate a playlist with OpenTune AI.</div>`;
    plEl.querySelectorAll('[data-home-pl]').forEach(el => {
      el.addEventListener('click', () => {
        const pl = state.playlists[Number(el.dataset.homePl)];
        if (pl?.tracks?.length) playTrack(pl.tracks[0], pl.tracks, 0);
      });
    });
  }

  function renderLibrary() {
    document.getElementById('liked-count-label').textContent = `${state.liked.length} songs`;
    const list = document.getElementById('library-playlists');
    list.innerHTML = state.playlists.map((p, i) => `
      <div class="track-row">
        <div class="track-info" data-open-pl="${i}">
          <div class="track-title">${esc(p.name)}</div>
          <div class="track-sub">${p.tracks.length} songs</div>
        </div>
        <button type="button" class="primary-btn compact" data-play-pl="${i}">Play</button>
        <button type="button" class="icon-btn" data-del-pl="${i}" aria-label="Delete"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg></button>
      </div>`).join('');
    list.querySelectorAll('[data-play-pl]').forEach(b => b.addEventListener('click', () => {
      const pl = state.playlists[Number(b.dataset.playPl)];
      if (pl?.tracks?.length) playTrack(pl.tracks[0], pl.tracks, 0);
    }));
    list.querySelectorAll('[data-del-pl]').forEach(b => b.addEventListener('click', () => {
      state.playlists.splice(Number(b.dataset.delPl), 1);
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      renderLibrary();
    }));
    list.querySelectorAll('[data-open-pl]').forEach(el => el.addEventListener('click', () => {
      const pl = state.playlists[Number(el.dataset.openPl)];
      if (!pl) return;
      const box = document.getElementById('library-playlist-detail');
      document.getElementById('pl-detail-title').textContent = pl.name;
      document.getElementById('pl-detail-tracks').innerHTML = pl.tracks.map((t, ti) => `
        <div class="track-row" data-pl-t="${ti}">
          <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
          <button type="button" class="icon-btn" data-dl-t="${ti}" aria-label="Download"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M5 20h14v-2H5v2zM19 9h-4V3H9v6H5l7 7 7-7z"/></svg></button>
        </div>`).join('');
      document.getElementById('pl-detail-play').onclick = () => { if (pl.tracks.length) playTrack(pl.tracks[0], pl.tracks, 0); };
      document.getElementById('pl-detail-tracks').querySelectorAll('[data-dl-t]').forEach(btn => {
        btn.addEventListener('click', (e) => {
          e.stopPropagation();
          const ti = Number(btn.dataset.dlT);
          downloadTrackWeb(pl.tracks[ti]);
        });
      });
      document.getElementById('pl-detail-tracks').querySelectorAll('[data-pl-t]').forEach(row => {
        row.addEventListener('click', () => {
          const ti = Number(row.dataset.plT);
          playTrack(pl.tracks[ti], pl.tracks, ti);
        });
      });
      box.hidden = false;
    }));
  }

  async function downloadTrackWeb(track) {
    if (!track?.id) return;
    try {
      toast(`Downloading ${track.title}...`);
      const url = await getAudioStreamUrl(track.id);
      const res = await fetch(url);
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const blob = await res.blob();
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      const safeName = `${track.title}${track.artist ? ' - ' + track.artist : ''}`.replace(/[\\/:*?"<>|]/g, '_');
      a.download = `${safeName}.m4a`;
      document.body.appendChild(a);
      a.click();
      setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1500);
      toast(`Saved ${track.title}!`);
    } catch {
      toast(`Direct download blocked for ${track.title}`);
    }
  }

  function savePlaylist(name, tracks) {
    state.playlists.unshift({ id: `pl_${Date.now()}`, name: name || 'OpenTune AI Mix', tracks });
    saveJson(STORAGE_KEYS.playlists, state.playlists);
    toast(`Saved "${name}" (${tracks.length} songs)`);
    renderHome();
  }

  // ---------- AI ENGINE ----------
  function extractJson(raw) {
    let s = String(raw || '').trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
    try { return JSON.parse(s); } catch {}
    const a = s.indexOf('{'), b = s.lastIndexOf('}');
    if (a !== -1 && b > a) { try { return JSON.parse(s.slice(a, b + 1)); } catch {} }
    return null;
  }

  async function callAi(messages, temp = 0.7) {
    const c = state.aiConfig;
    const p = PROVIDERS[c.provider] || PROVIDERS.pollinations;
    const endpoint = c.provider === 'custom' ? c.customEndpoint : p.endpoint;
    const model = c.model || p.defaultModel;
    const headers = { 'Content-Type': 'application/json' };
    if (c.apiKey && c.provider !== 'pollinations') headers.Authorization = `Bearer ${c.apiKey}`;
    if (endpoint.includes('openrouter.ai')) { headers['HTTP-Referer'] = location.href; headers['X-Title'] = 'OpenTune Web'; }
    const res = await fetch(endpoint, { method: 'POST', headers, body: JSON.stringify({ model, messages, temperature: temp }) });
    if (!res.ok) {
      const txt = await res.text().catch(() => '');
      throw new Error(`HTTP ${res.status}: ${txt.slice(0, 140)}`);
    }
    const data = await res.json();
    return data?.choices?.[0]?.message?.content?.trim() || '';
  }

  async function fetchModels() {
    const c = state.aiConfig;
    const provider = document.getElementById('set-provider').value;
    const apiKey = document.getElementById('set-key').value.trim() || c.apiKey;
    if (provider === 'pollinations') {
      const d = await (await fetch('https://text.pollinations.ai/models')).json();
      return (Array.isArray(d) ? d : [d]).filter(m => m?.name).map(m => ({ id: m.name, label: m.name }));
    }
    if (provider === 'gemini') {
      if (!apiKey) throw new Error('Paste your Google AI Studio key first.');
      const d = await (await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}`)).json();
      return (d.models || []).filter(m => (m.supportedGenerationMethods || []).includes('generateContent'))
        .map(m => ({ id: m.name.replace(/^models\//, ''), label: `${m.displayName || m.name} (${m.name.replace(/^models\//, '')})` }))
        .filter(m => !/embedding|imagen|veo|tts/i.test(m.id));
    }
    if (provider === 'groq') {
      const d = await (await fetch('https://api.groq.com/openai/v1/models', { headers: { Authorization: `Bearer ${apiKey}` } })).json();
      return (d.data || []).map(m => ({ id: m.id, label: m.id }));
    }
    if (provider === 'openrouter') {
      const d = await (await fetch('https://openrouter.ai/api/v1/models')).json();
      const free = (d.data || []).filter(m => String(m.id || '').endsWith(':free'));
      return (free.length ? free : (d.data || []).slice(0, 40)).map(m => ({ id: m.id, label: m.name || m.id }));
    }
    return [];
  }

  // ---------- VOICE + NATURAL ENGLISH / HINDI / HINGLISH COMMANDS ----------
  function showVoice(title, text, hideMs = 0) {
    const ov = document.getElementById('voice-overlay');
    document.getElementById('voice-title').textContent = title;
    document.getElementById('voice-text').textContent = text;
    ov.hidden = false;
    clearTimeout(overlayTimer);
    if (hideMs > 0) overlayTimer = setTimeout(() => { ov.hidden = true; restoreDuck(); }, hideMs);
  }
  function duck() { if (savedVol === null) savedVol = audio.volume; audio.volume = Math.max(0.05, savedVol * 0.22); }
  function restoreDuck() { if (savedVol !== null) { audio.volume = savedVol; savedVol = null; } }
  function speak(text) {
    if (!state.aiConfig.voiceReplies || !('speechSynthesis' in window) || !text) return;
    try {
      speechSynthesis.cancel();
      const u = new SpeechSynthesisUtterance(String(text).slice(0, 220));
      u.onend = restoreDuck;
      speechSynthesis.speak(u);
    } catch {}
  }

  async function runLocalCommand(raw) {
    const c = String(raw || '').toLowerCase().trim().replace(/[.,!?]+$/g, '')
      .replace(/^(?:please|can you|could you|hey|ok|okay|just)\s+/, '').trim();
    if (/^(?:pause|stop|hold)(?:\s+(?:the|this|my))?(?:\s+(?:song|track|music))?$/.test(c) || /^(?:ruko|gaana roko|gana roko|band karo|pause karo)$/.test(c)) {
      audio.pause(); updatePlayerUi(); return 'Paused.';
    }
    if (/^(?:resume|unpause|continue|play)(?:\s+(?:the|this|my))?(?:\s+(?:song|track|music))?$/.test(c) || /^(?:chalu karo|resume karo|gaana chalao)$/.test(c)) {
      await audio.play().catch(() => {}); updatePlayerUi(); return 'Resumed.';
    }
    if (/^(?:play\s+)?(?:the\s+)?(?:next|skip|change)(?:\s+(?:the|this))?(?:\s+(?:song|track))?$/.test(c) || /^(?:agla|agla gaana|next lagao|badlo)$/.test(c)) {
      playNext(); return 'Skipping to next song.';
    }
    if (/^(?:play\s+)?(?:the\s+)?(?:previous|prev|last|back)(?:\s+(?:the|this))?(?:\s+(?:song|track))?$/.test(c) || /^(?:pichla|pichla gaana)$/.test(c)) {
      playPrev(); return 'Going to previous song.';
    }
    if (/^(?:turn on )?shuffle(?:\s+(?:the|this|my))?(?:\s+(?:playlist|queue|songs))?$/.test(c)) {
      state.isShuffle = true; updatePlayerUi(); return 'Shuffle turned on.';
    }
    if (/^volume up$|awaaz badhao/.test(c)) { audio.volume = Math.min(1, audio.volume + 0.15); return 'Turned volume up.'; }
    if (/^volume down$|awaaz kam karo/.test(c)) { audio.volume = Math.max(0, audio.volume - 0.15); return 'Turned volume down.'; }
    const vm = c.match(/^(?:set )?volume (?:to )?(\d{1,3})/);
    if (vm) { audio.volume = Math.min(100, Number(vm[1])) / 100; return `Volume set to ${Math.min(100, Number(vm[1]))}%.`; }
    if (/^mute/.test(c)) { audio.muted = true; return 'Muted.'; }
    if (/^unmute/.test(c)) { audio.muted = false; return 'Unmuted.'; }
    if (/^(?:open|watch|show)\s+(?:music\s+)?video/.test(c)) { navigate('video'); return 'Opening video player.'; }
    if (c.startsWith('play ')) {
      const rest = c.slice(5).trim();
      const cleaned = rest.replace(/^(?:my|the)\s+/, '').replace(/^playlist\s+/, '').replace(/\s+playlist$/, '').trim();
      const localPl = state.playlists.find(p => p.name.toLowerCase().includes(cleaned));
      if (localPl && localPl.tracks.length) {
        playTrack(localPl.tracks[0], localPl.tracks, 0);
        return `Playing your playlist ${localPl.name}.`;
      }
      if (navigator.onLine !== false) {
        const hits = await searchSongs(cleaned).catch(() => []);
        if (hits[0]) { playTrack(hits[0], hits.slice(0, 12), 0); return `Playing ${hits[0].title}.`; }
      }
      return `Could not find "${cleaned}".`;
    }
    return null;
  }

  async function handleChat(text) {
    const clean = String(text || '').trim();
    if (!clean) return;
    const lowClean = clean.toLowerCase().replace(/[.,!?]+$/g, '');
    if (/^(?:bye|goodbye|stop listening|close|dismiss|never mind|exit|that's all|ok bye|okay bye|chalo bye)$/.test(lowClean)) {
      awaitUntil = 0;
      showVoice('OpenTune AI', 'Okay, catch you later!', 2200);
      speak('Okay, catch you later!');
      return;
    }
    state.messages.push({ role: 'user', content: clean });
    renderChat();
    const local = await runLocalCommand(clean);
    if (local) {
      awaitUntil = 0;
      state.messages.push({ role: 'assistant', content: local });
      renderChat();
      showVoice('OpenTune AI', local, 2400);
      speak(local);
      return;
    }
    if (navigator.onLine === false) {
      const msg = 'Offline mode â€” try pause, resume, next, volume 50, shuffle, or play my playlist.';
      state.messages.push({ role: 'assistant', content: msg });
      renderChat();
      showVoice('OpenTune AI â€¢ Offline', msg, 3000);
      return;
    }
    try {
      const raw = await callAi([
        { role: 'system', content: 'You are OpenTune AI. Reply JSON only: {"reply":"1-2 short sentences","playlistTitle":"optional","tracks":[{"title":"Song","artist":"Artist","reason":"short vibe"}]}' },
        ...state.messages.slice(-8).map(m => ({ role: m.role, content: m.content }))
      ]);
      const p = extractJson(raw);
      const reply = p?.reply || raw;
      state.messages.push({ role: 'assistant', content: reply, playlistTitle: p?.playlistTitle || '', tracks: p?.tracks || [] });
      // Keep listening after conversational replies so user can talk back-and-forth without saying wake phrase!
      awaitUntil = Date.now() + 20000;
      showVoice('OpenTune AI â€¢ Listening...', reply, 21000);
      speak(reply);
    } catch (e) {
      awaitUntil = 0;
      state.messages.push({ role: 'assistant', content: `AI error: ${e.message}` });
      showVoice('OpenTune AI', e.message, 3000);
    }
    renderChat();
  }

  function renderChat() {
    const el = document.getElementById('ai-chat-list');
    if (!state.messages.length) {
      el.innerHTML = `<div class="glass-card stack"><strong>Ask or say &ldquo;Hey OpenTune&rdquo;</strong><div class="btn-row wrap">
        ${['Late night drive lo-fi', 'pause the song', 'play next song', 'shuffle the playlist', 'Bollywood monsoon vibe']
          .map(x => `<button type="button" class="mood-chip" data-chip="${esc(x)}">${esc(x)}</button>`).join('')}
      </div></div>`;
      el.querySelectorAll('[data-chip]').forEach(b => b.addEventListener('click', () => handleChat(b.dataset.chip)));
      return;
    }
    el.innerHTML = state.messages.map((m, idx) => `
      <div class="msg-bubble ${m.role}">
        <div>${esc(m.content)}</div>
        ${m.tracks?.length ? `<div class="stack">
          <div class="section-head"><span class="small muted">${esc(m.playlistTitle || 'Suggested Tracks')}</span><button type="button" class="pill-btn" data-save-msg="${idx}">Save Playlist</button></div>
          ${m.tracks.map((t, ti) => `<div class="track-row"><div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist)}${t.reason ? ' â€¢ ' + esc(t.reason) : ''}</div></div><button type="button" class="primary-btn compact" data-play-msg="${idx}:${ti}">Play</button></div>`).join('')}
        </div>` : ''}
      </div>`).join('');
    el.querySelectorAll('[data-play-msg]').forEach(b => b.addEventListener('click', async () => {
      const [mi, ti] = b.dataset.playMsg.split(':').map(Number);
      const t = state.messages[mi]?.tracks?.[ti];
      if (!t) return;
      const hits = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
      if (hits[0]) playTrack(hits[0], [hits[0]], 0);
    }));
    el.querySelectorAll('[data-save-msg]').forEach(b => b.addEventListener('click', async () => {
      const msg = state.messages[Number(b.dataset.saveMsg)];
      if (!msg?.tracks?.length) return;
      b.textContent = 'Saving...';
      const resolved = [];
      for (const t of msg.tracks) {
        const hits = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (hits[0]) resolved.push(hits[0]);
      }
      if (resolved.length) savePlaylist(msg.playlistTitle || 'OpenTune AI Mix', resolved);
      b.textContent = 'Save Playlist';
    }));
    el.scrollTop = el.scrollHeight;
  }

  function syncLyricsNowBanner() {
    const t = state.currentTrack;
    if (!t) return;
    document.getElementById('ai-lyrics-now').textContent = `Now Playing: ${t.title} â€” ${t.artist || ''}`;
    document.getElementById('ai-dj-now').textContent = `Mixing from: ${t.title} â€” ${t.artist || ''}`;
    if (!document.getElementById('ai-lyrics-title').value) document.getElementById('ai-lyrics-title').value = t.title;
    if (!document.getElementById('ai-lyrics-artist').value) document.getElementById('ai-lyrics-artist').value = t.artist || '';
  }

  function startWakeWord() {
    if (!SpeechRec || !state.aiConfig.wakeEnabled || wakeRec) return;
    const rec = new SpeechRec();
    rec.continuous = true;
    rec.interimResults = true;
    rec.lang = 'en-IN';
    wakeRec = rec;
    rec.onresult = (ev) => {
      const phrase = (state.aiConfig.wakePhrase || 'hey opentune').toLowerCase();
      for (let i = ev.resultIndex; i < ev.results.length; i++) {
        const txt = String(ev.results[i][0]?.transcript || '').trim();
        const low = txt.toLowerCase();
        if (!txt) continue;
        if (!ev.results[i].isFinal) {
          if (Date.now() < awaitUntil) showVoice('OpenTune AI â€¢ Listening...', txt, 9000);
          else if (low.includes(phrase) || low.includes('hey open tune')) { duck(); showVoice('OpenTune AI â€¢ Listening...', "Yes? I'm listening...", 9500); }
          continue;
        }
        if (Date.now() < awaitUntil) { awaitUntil = 0; showVoice('OpenTune AI â€¢ Thinking...', txt, 3000); handleChat(txt); continue; }
        const matched = low.includes(phrase) ? phrase : (low.includes('hey open tune') ? 'hey open tune' : '');
        if (matched) {
          const after = low.slice(low.indexOf(matched) + matched.length).replace(/^[,.\s!?]+/, '').trim();
          if (after) { duck(); showVoice('OpenTune AI â€¢ Thinking...', after, 3000); handleChat(after); }
          else { awaitUntil = Date.now() + 9000; duck(); showVoice('OpenTune AI â€¢ Listening...', "Yes? I'm listening...", 9500); speak('Yes?'); }
        }
      }
    };
    rec.onend = () => { wakeRec = null; if (state.aiConfig.wakeEnabled) setTimeout(startWakeWord, 180); };
    try { rec.start(); } catch { wakeRec = null; }
  }

  function singleMic() {
    if (!SpeechRec) return toast('Voice recognition not supported in this browser.');
    const rec = new SpeechRec();
    rec.lang = 'en-IN';
    duck();
    showVoice('OpenTune AI â€¢ Listening...', 'Speak your command...', 9000);
    rec.onresult = (ev) => {
      const txt = String(ev.results[0]?.[0]?.transcript || '').trim();
      if (txt) { showVoice('OpenTune AI â€¢ Thinking...', txt, 2500); handleChat(txt); }
    };
    rec.onend = restoreDuck;
    try { rec.start(); } catch { restoreDuck(); }
  }

  function syncSettingsUi() {
    const c = state.aiConfig;
    const theme = localStorage.getItem(STORAGE_KEYS.theme) || 'rustle';
    document.body.dataset.theme = theme;
    document.getElementById('set-theme').value = theme;
    document.getElementById('set-provider').value = c.provider;
    document.getElementById('set-model').value = c.model || '';
    document.getElementById('set-key').value = c.apiKey || '';
    document.getElementById('set-endpoint').value = c.customEndpoint || '';
    document.getElementById('set-lang').value = c.translateLanguage || 'English';
    document.getElementById('set-wake-phrase').value = c.wakePhrase || 'hey opentune';
    document.getElementById('set-key-wrap').hidden = c.provider === 'pollinations';
    document.getElementById('set-endpoint-wrap').hidden = c.provider !== 'custom';
    document.getElementById('ai-badge').textContent = c.provider === 'pollinations' ? 'Free Cloud â€¢ No Key' : `${c.provider.toUpperCase()} â€¢ ${c.model}`;
    document.getElementById('wake-toggle-btn').textContent = c.wakeEnabled ? 'Wake On' : 'Wake Off';
    document.getElementById('wake-toggle-btn').classList.toggle('active', c.wakeEnabled);
    document.getElementById('tts-toggle-btn').textContent = c.voiceReplies ? 'Voice On' : 'Voice Off';
    document.getElementById('tts-toggle-btn').classList.toggle('active', c.voiceReplies);
  }

  // ---------- INIT EVENTS ----------
  document.querySelectorAll('[data-nav]').forEach(el => el.addEventListener('click', () => navigate(el.dataset.nav)));
  document.querySelectorAll('[data-mood-query]').forEach(el => el.addEventListener('click', () => {
    navigate('search');
    document.getElementById('search-input').value = el.dataset.moodQuery;
    document.getElementById('search-form').dispatchEvent(new Event('submit'));
  }));
  document.getElementById('hero-open-ai')?.addEventListener('click', () => navigate('ai'));
  document.getElementById('hero-voice-btn')?.addEventListener('click', singleMic);

  document.getElementById('search-form').addEventListener('submit', async (e) => {
    e.preventDefault();
    const q = document.getElementById('search-input').value.trim();
    if (!q) return;
    document.getElementById('search-status').textContent = 'Searching...';
    try {
      const items = await searchSongs(q);
      document.getElementById('search-status').textContent = `${items.length} results`;
      const out = document.getElementById('search-results');
      out.innerHTML = items.map((t, i) => `
        <div class="track-row" data-sr="${i}">
          <img src="${esc(t.thumbnail)}" alt="">
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist)} â€¢ ${fmtTime(t.duration)}</div></div>
          <button type="button" class="primary-btn compact">Play</button>
        </div>`).join('');
      out.querySelectorAll('[data-sr]').forEach(row => row.addEventListener('click', () => {
        const i = Number(row.dataset.sr);
        playTrack(items[i], items, i);
      }));
    } catch (err) {
      document.getElementById('search-status').textContent = `Search failed: ${err.message}`;
    }
  });

  document.getElementById('video-search-form').addEventListener('submit', (e) => {
    e.preventDefault();
    searchVideo(document.getElementById('video-search-input').value.trim());
  });

  document.getElementById('new-playlist-btn').addEventListener('click', () => {
    const name = prompt('New playlist name:');
    if (name && name.trim()) savePlaylist(name.trim(), []);
  });
  document.getElementById('play-liked-btn').addEventListener('click', () => {
    if (state.liked.length) playTrack(state.liked[0], state.liked, 0);
    else toast('No liked songs yet');
  });
  document.getElementById('pl-detail-close').addEventListener('click', () => { document.getElementById('library-playlist-detail').hidden = true; });

  // Player controls
  document.getElementById('mini-expand-area').addEventListener('click', () => { document.getElementById('player-sheet').hidden = false; });
  document.getElementById('player-close-btn').addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; });
  document.getElementById('mini-play-btn').addEventListener('click', togglePlayback);
  document.getElementById('np-play').addEventListener('click', togglePlayback);
  document.getElementById('mini-next-btn').addEventListener('click', playNext);
  document.getElementById('np-next').addEventListener('click', playNext);
  document.getElementById('np-prev').addEventListener('click', playPrev);
  document.getElementById('np-shuffle').addEventListener('click', () => { state.isShuffle = !state.isShuffle; updatePlayerUi(); });
  document.getElementById('np-repeat').addEventListener('click', () => {
    state.repeatMode = state.repeatMode === 'none' ? 'all' : (state.repeatMode === 'all' ? 'one' : 'none');
    updatePlayerUi();
  });
  document.getElementById('player-like-btn').addEventListener('click', () => {
    const t = state.currentTrack;
    if (!t) return;
    const i = state.liked.findIndex(x => x.id === t.id);
    if (i >= 0) state.liked.splice(i, 1); else state.liked.unshift(t);
    saveJson(STORAGE_KEYS.liked, state.liked);
    updatePlayerUi();
  });
  document.getElementById('np-seek').addEventListener('input', (e) => {
    const pct = Number(e.target.value) / 100;
    if (activeEngine === 'yt' && ytPlayer && ytReady) {
      const dur = ytPlayer.getDuration?.() || 0;
      if (dur > 0) ytPlayer.seekTo(pct * dur, true);
      return;
    }
    if (audio.duration) audio.currentTime = pct * audio.duration;
  });
  audio.addEventListener('timeupdate', () => {
    document.getElementById('np-cur').textContent = fmtTime(audio.currentTime);
    document.getElementById('np-dur').textContent = fmtTime(audio.duration);
    if (audio.duration) document.getElementById('np-seek').value = (audio.currentTime / audio.duration) * 100;
  });
  audio.addEventListener('play', updatePlayerUi);
  audio.addEventListener('pause', updatePlayerUi);
  audio.addEventListener('ended', playNext);

  document.getElementById('np-to-video').addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; navigate('video'); });
  document.getElementById('np-to-ai').addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; navigate('ai'); });
  document.getElementById('np-voice-btn').addEventListener('click', singleMic);
  document.getElementById('player-download-btn')?.addEventListener('click', () => { if (state.currentTrack) downloadTrackWeb(state.currentTrack); });
  document.getElementById('np-dl-circle')?.addEventListener('click', () => { if (state.currentTrack) downloadTrackWeb(state.currentTrack); });
  document.getElementById('player-share-btn')?.addEventListener('click', async () => {
    const t = state.currentTrack;
    if (!t) return;
    const url = t.id.startsWith('itunes_') ? location.href : `https://music.youtube.com/watch?v=${t.id}`;
    try {
      if (navigator.share) await navigator.share({ title: t.title, text: `${t.title} - ${t.artist || ''}`, url });
      else { await navigator.clipboard.writeText(url); toast('Link copied!'); }
    } catch {}
  });
  document.getElementById('np-to-queue')?.addEventListener('click', () => {
    const qBox = document.getElementById('np-queue-box');
    const lBox = document.getElementById('np-lyrics-box');
    if (lBox) lBox.hidden = true;
    qBox.hidden = !qBox.hidden;
    if (!qBox.hidden) {
      qBox.innerHTML = state.queue.length
        ? state.queue.map((t, i) => `
          <div class="track-row" data-q-idx="${i}" style="${i === state.queueIndex ? 'border-color:var(--accent);' : ''}">
            <img src="${esc(hiResThumb(t.thumbnail))}" alt="">
            <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
          </div>`).join('')
        : `<div class="muted small">Queue is empty.</div>`;
      qBox.querySelectorAll('[data-q-idx]').forEach(row => {
        row.addEventListener('click', () => {
          const i = Number(row.dataset.qIdx);
          playTrack(state.queue[i], state.queue, i);
        });
      });
    }
  });
  document.getElementById('np-to-lyrics').addEventListener('click', async () => {
    const box = document.getElementById('np-lyrics-box');
    const qBox = document.getElementById('np-queue-box');
    if (qBox) qBox.hidden = true;
    box.hidden = !box.hidden;
    if (!box.hidden && state.currentTrack) {
      box.textContent = 'Fetching lyrics...';
      const txt = await fetchLyrics(state.currentTrack.title, state.currentTrack.artist);
      box.textContent = txt || 'No lyrics found for this track.';
    }
  });
  document.getElementById('home-refresh-btn')?.addEventListener('click', () => loadHomeFeed('top viral hits india global'));

  // AI Tabs & Tools
  document.querySelectorAll('.ai-tab').forEach(tab => tab.addEventListener('click', () => {
    document.querySelectorAll('.ai-tab').forEach(t => t.classList.toggle('active', t === tab));
    document.querySelectorAll('.ai-panel').forEach(p => p.classList.toggle('active', p.id === `ai-panel-${tab.dataset.aiTab}`));
  }));
  document.getElementById('ai-chat-send').addEventListener('click', () => {
    const inp = document.getElementById('ai-chat-input');
    const v = inp.value; inp.value = ''; handleChat(v);
  });
  document.getElementById('ai-chat-input').addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { const v = e.target.value; e.target.value = ''; handleChat(v); }
  });
  document.getElementById('ai-mic-btn').addEventListener('click', singleMic);
  document.getElementById('wake-toggle-btn').addEventListener('click', () => {
    state.aiConfig.wakeEnabled = !state.aiConfig.wakeEnabled;
    saveJson(STORAGE_KEYS.ai, state.aiConfig);
    syncSettingsUi();
    if (state.aiConfig.wakeEnabled) startWakeWord();
    else if (wakeRec) { try { wakeRec.stop(); } catch {} wakeRec = null; }
  });
  document.getElementById('tts-toggle-btn').addEventListener('click', () => {
    state.aiConfig.voiceReplies = !state.aiConfig.voiceReplies;
    saveJson(STORAGE_KEYS.ai, state.aiConfig);
    syncSettingsUi();
  });

  document.getElementById('ai-pl-gen').addEventListener('click', async () => {
    const promptText = document.getElementById('ai-pl-prompt').value.trim();
    const count = Number(document.getElementById('ai-pl-count').value || 12);
    const out = document.getElementById('ai-pl-result');
    if (!promptText) return;
    out.innerHTML = `<div class="muted small">Curating ${count} songs...</div>`;
    try {
      const raw = await callAi([
        { role: 'system', content: `Create a playlist of ${count} real songs. Reply JSON only: {"title":"Title","description":"short","tracks":[{"title":"Song","artist":"Artist"}]}` },
        { role: 'user', content: promptText }
      ], 0.75);
      const p = extractJson(raw);
      if (!p?.tracks?.length) throw new Error('Unexpected AI output');
      out.innerHTML = `<div class="glass-card stack">
        <div class="section-head"><div><strong>${esc(p.title)}</strong><div class="muted small">${esc(p.description || '')}</div></div><button type="button" class="primary-btn compact" id="ai-pl-save-now">Save</button></div>
        ${p.tracks.map((t, i) => `<div class="track-row" data-gp="${i}"><div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist)}</div></div><button type="button" class="secondary-btn compact">Play</button></div>`).join('')}
      </div>`;
      out.querySelector('#ai-pl-save-now').onclick = async () => {
        const res = [];
        for (const t of p.tracks) { const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []); if (h[0]) res.push(h[0]); }
        if (res.length) savePlaylist(p.title, res);
      };
      out.querySelectorAll('[data-gp]').forEach(r => r.addEventListener('click', async () => {
        const t = p.tracks[Number(r.dataset.gp)];
        const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (h[0]) playTrack(h[0], [h[0]], 0);
      }));
    } catch (e) { out.innerHTML = `<div class="muted small">Error: ${esc(e.message)}</div>`; }
  });

  document.querySelectorAll('[data-lyrics-mode]').forEach(btn => btn.addEventListener('click', async () => {
    const mode = btn.dataset.lyricsMode;
    const title = document.getElementById('ai-lyrics-title').value.trim() || state.currentTrack?.title || '';
    const artist = document.getElementById('ai-lyrics-artist').value.trim() || state.currentTrack?.artist || '';
    let body = document.getElementById('ai-lyrics-body').value.trim();
    const out = document.getElementById('ai-lyrics-result');
    out.innerHTML = `<div class="muted small">Fetching &amp; analyzing lyrics...</div>`;
    if (!body && title) {
      body = await fetchLyrics(title, artist);
      document.getElementById('ai-lyrics-body').value = body;
    }
    if (!body) { out.innerHTML = `<div class="muted small">No lyrics found â€” paste lyrics above.</div>`; return; }
    try {
      const lang = state.aiConfig.translateLanguage || 'English';
      const raw = await callAi([
        { role: 'system', content: `You are a lyrics expert. Mode: ${mode}. Translate to ${lang} if requested. Reply plain readable text.` },
        { role: 'user', content: `Song: ${title} by ${artist}\n\n${body.slice(0, 5000)}` }
      ], 0.45);
      out.innerHTML = `<div class="glass-card lyrics-box">${esc(raw)}</div>`;
    } catch (e) { out.innerHTML = `<div class="muted small">Error: ${esc(e.message)}</div>`; }
  }));

  document.getElementById('ai-dj-run').addEventListener('click', async () => {
    const mood = document.getElementById('ai-dj-mood').value.trim();
    const out = document.getElementById('ai-dj-result');
    out.innerHTML = `<div class="muted small">Mixing your next set...</div>`;
    try {
      const raw = await callAi([
        { role: 'system', content: 'You are an AI DJ. Reply JSON only: {"intro":"1 short line","tracks":[{"title":"Song","artist":"Artist"}]}' },
        { role: 'user', content: `Now playing: ${state.currentTrack?.title || 'none'}. Vibe: ${mood || 'smooth flow'}. Pick 6 songs.` }
      ], 0.8);
      const p = extractJson(raw);
      out.innerHTML = `<div class="glass-card stack"><strong>${esc(p?.intro || 'AI DJ Set')}</strong>
        ${(p?.tracks || []).map((t, i) => `<div class="track-row" data-dj="${i}"><div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist)}</div></div><button type="button" class="primary-btn compact">Play</button></div>`).join('')}
      </div>`;
      out.querySelectorAll('[data-dj]').forEach(r => r.addEventListener('click', async () => {
        const t = p.tracks[Number(r.dataset.dj)];
        const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (h[0]) playTrack(h[0], [h[0]], 0);
      }));
    } catch (e) { out.innerHTML = `<div class="muted small">Error: ${esc(e.message)}</div>`; }
  });

  async function refreshWebMics() {
    const sel = document.getElementById('set-mic');
    if (!sel || !navigator.mediaDevices?.enumerateDevices) return;
    try {
      const devices = await navigator.mediaDevices.enumerateDevices();
      const inputs = devices.filter(d => d.kind === 'audioinput');
      const saved = localStorage.getItem('opentune_web_mic_id') || '';
      sel.innerHTML = `<option value="">Auto (System Default)</option>` +
        inputs.map((d, i) => `<option value="${esc(d.deviceId)}">${esc(d.label || `Microphone ${i + 1}`)}</option>`).join('');
      if (saved && inputs.some(d => d.deviceId === saved)) sel.value = saved;
    } catch {}
  }
  document.getElementById('set-mic')?.addEventListener('change', (e) => {
    localStorage.setItem('opentune_web_mic_id', e.target.value || '');
    toast(`Mic: ${e.target.selectedOptions?.[0]?.textContent || 'Default'}`);
  });
  navigator.mediaDevices?.addEventListener?.('devicechange', refreshWebMics);
  refreshWebMics();

  // Settings Modal
  document.getElementById('open-settings-btn').addEventListener('click', () => { syncSettingsUi(); refreshWebMics(); document.getElementById('settings-modal').hidden = false; });
  document.getElementById('settings-close-btn').addEventListener('click', () => { document.getElementById('settings-modal').hidden = true; });
  document.getElementById('set-theme').addEventListener('change', (e) => {
    localStorage.setItem(STORAGE_KEYS.theme, e.target.value);
    document.body.dataset.theme = e.target.value;
  });
  document.getElementById('set-provider').addEventListener('change', (e) => {
    const p = e.target.value;
    document.getElementById('set-model').value = PROVIDERS[p]?.defaultModel || '';
    document.getElementById('set-key-wrap').hidden = p === 'pollinations';
    document.getElementById('set-endpoint-wrap').hidden = p !== 'custom';
  });
  document.getElementById('set-model-select').addEventListener('change', (e) => {
    if (e.target.value) document.getElementById('set-model').value = e.target.value;
  });
  document.getElementById('set-fetch-models').addEventListener('click', async () => {
    const st = document.getElementById('set-status');
    st.textContent = 'Fetching models...';
    try {
      const models = await fetchModels();
      const sel = document.getElementById('set-model-select');
      sel.innerHTML = models.map(m => `<option value="${esc(m.id)}">${esc(m.label)}</option>`).join('');
      document.getElementById('set-model-pick-wrap').hidden = !models.length;
      if (models[0]) { sel.value = models[0].id; document.getElementById('set-model').value = models[0].id; }
      st.textContent = `Loaded ${models.length} models!`;
    } catch (e) { st.textContent = `Fetch failed: ${e.message}`; }
  });
  document.getElementById('set-save-ai').addEventListener('click', () => {
    state.aiConfig = {
      ...state.aiConfig,
      provider: document.getElementById('set-provider').value,
      model: document.getElementById('set-model').value.trim(),
      apiKey: document.getElementById('set-key').value.trim(),
      customEndpoint: document.getElementById('set-endpoint').value.trim(),
      translateLanguage: document.getElementById('set-lang').value,
      wakePhrase: document.getElementById('set-wake-phrase').value.trim().toLowerCase() || 'hey opentune'
    };
    saveJson(STORAGE_KEYS.ai, state.aiConfig);
    syncSettingsUi();
    toast('Settings saved!');
  });
  document.getElementById('set-test-ai').addEventListener('click', async () => {
    const st = document.getElementById('set-status');
    st.textContent = 'Testing...';
    try {
      const r = await callAi([{ role: 'user', content: 'Reply with just: OK' }], 0);
      st.textContent = `Connected! Reply: ${r.slice(0, 40)}`;
    } catch (e) { st.textContent = `Failed: ${e.message}`; }
  });

  document.getElementById('voice-close').addEventListener('click', () => { document.getElementById('voice-overlay').hidden = true; restoreDuck(); });

  // Account, Spotify Import, Speed, Backup & History Events
  document.getElementById('open-notif-btn')?.addEventListener('click', () => toast('OpenTune Web v3 â€” Rustle UI, AI & Direct Videos!'));
  document.getElementById('spotify-import-open-btn')?.addEventListener('click', () => {
    syncSettingsUi();
    document.getElementById('settings-modal').hidden = false;
  });
  document.getElementById('set-account-save')?.addEventListener('click', () => {
    const name = document.getElementById('set-account-name').value.trim();
    const cookie = document.getElementById('set-yt-cookie').value.trim();
    localStorage.setItem('opentune_web_account_name', name);
    if (cookie) localStorage.setItem('opentune_web_yt_cookie', cookie);
    syncAccountUi();
    toast('Account saved!');
  });
  document.getElementById('set-yt-sync-btn')?.addEventListener('click', async () => {
    const cookie = document.getElementById('set-yt-cookie').value.trim() || localStorage.getItem('opentune_web_yt_cookie') || '';
    toast('Syncing YouTube Music playlists...');
    try {
      const res = await fetch('./api/playlists', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ cookie })
      });
      const data = await res.json();
      if (!data?.ok || !Array.isArray(data.playlists) || data.playlists.length === 0) {
        return toast(cookie ? 'No playlists returned â€” check cookie.' : 'Paste your YT Music cookie first.');
      }
      let added = 0;
      for (const pl of data.playlists.slice(0, 8)) {
        const plRes = await fetch('./api/playlists', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ playlistId: pl.id, cookie })
        });
        const plData = await plRes.json();
        if (plData?.ok && plData.tracks?.length) {
          if (!state.playlists.some(p => p.id === pl.id)) {
            state.playlists.push({ id: pl.id, name: plData.title || pl.title, tracks: plData.tracks });
            added++;
          }
        }
      }
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      renderHome(); renderLibrary();
      toast(added ? `Synced ${added} YouTube Music playlists!` : 'Already up to date.');
    } catch (e) {
      toast(`Sync failed: ${e.message}`);
    }
  });
  document.getElementById('set-yt-pl-import-btn')?.addEventListener('click', async () => {
    const raw = document.getElementById('set-yt-pl-url').value.trim();
    const m = raw.match(/[?&]list=([^&]+)/);
    const plId = m ? m[1] : raw;
    if (!plId) return toast('Paste a YouTube Music playlist URL first.');
    toast('Importing YT Music playlist...');
    try {
      const cookie = localStorage.getItem('opentune_web_yt_cookie') || '';
      const res = await fetch('./api/playlists', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ playlistId: plId, cookie })
      });
      const data = await res.json();
      if (!data?.ok || !data.tracks?.length) return toast('Could not load playlist tracks.');
      savePlaylist(data.title || 'YT Music Playlist', data.tracks);
      document.getElementById('settings-modal').hidden = true;
      navigate('library');
    } catch (e) {
      toast(`Import failed: ${e.message}`);
    }
  });
  document.getElementById('set-account-logout')?.addEventListener('click', () => {
    localStorage.removeItem('opentune_web_account_name');
    localStorage.removeItem('opentune_web_yt_cookie');
    document.getElementById('set-account-name').value = '';
    document.getElementById('set-yt-cookie').value = '';
    syncAccountUi();
    toast('Signed out');
  });
  document.getElementById('set-speed')?.addEventListener('change', (e) => {
    const rate = Number(e.target.value) || 1;
    audio.playbackRate = rate;
    if (ytPlayer && ytReady) { try { ytPlayer.setPlaybackRate(rate); } catch {} }
    toast(`Speed: ${rate}x`);
  });
  document.getElementById('set-spotify-import-btn')?.addEventListener('click', async () => {
    const raw = document.getElementById('set-spotify-url').value.trim();
    if (!raw) return toast('Paste a Spotify playlist URL first');
    toast('Importing playlist via OpenTune AI...');
    try {
      const reply = await callAi([
        { role: 'system', content: 'Return JSON only: {"title":"Playlist Name","tracks":[{"title":"Song","artist":"Artist"}]}' },
        { role: 'user', content: `Suggest 10 matching real songs for this Spotify playlist link/name: ${raw}` }
      ], 0.7);
      const parsed = extractJson(reply);
      if (!parsed?.tracks?.length) throw new Error('Could not parse playlist');
      const resolved = [];
      for (const t of parsed.tracks.slice(0, 10)) {
        const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (h[0]) resolved.push(h[0]);
      }
      if (resolved.length) {
        savePlaylist(parsed.title || 'Spotify Import', resolved);
        document.getElementById('settings-modal').hidden = true;
        navigate('library');
      } else {
        toast('Could not match songs');
      }
    } catch (e) {
      toast(`Import failed: ${e.message}`);
    }
  });
  document.getElementById('clear-history-btn')?.addEventListener('click', () => {
    state.recent = []; saveJson(STORAGE_KEYS.recent, state.recent); renderHistory(); toast('History cleared');
  });
  document.getElementById('clear-all-data-btn')?.addEventListener('click', () => {
    state.recent = []; saveJson(STORAGE_KEYS.recent, state.recent); toast('History cleared');
  });
  document.getElementById('backup-export-btn')?.addEventListener('click', () => {
    const data = { liked: state.liked, playlists: state.playlists, recent: state.recent, theme: localStorage.getItem(STORAGE_KEYS.theme) || 'rustle' };
    const blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'opentune-web-backup.json';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
    toast('Backup downloaded!');
  });
  document.getElementById('backup-import-input')?.addEventListener('change', async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    try {
      const parsed = JSON.parse(await file.text());
      if (Array.isArray(parsed.liked)) { state.liked = parsed.liked; saveJson(STORAGE_KEYS.liked, state.liked); }
      if (Array.isArray(parsed.playlists)) { state.playlists = parsed.playlists; saveJson(STORAGE_KEYS.playlists, state.playlists); }
      if (Array.isArray(parsed.recent)) { state.recent = parsed.recent; saveJson(STORAGE_KEYS.recent, state.recent); }
      renderHome(); renderLibrary();
      toast('Backup restored!');
    } catch { toast('Invalid backup file'); }
  });

  // Network indicator
  const updateNet = () => {
    const pill = document.getElementById('net-status-pill');
    if (pill) pill.textContent = navigator.onLine !== false ? 'Online' : 'Offline';
  };
  window.addEventListener('online', updateNet);
  window.addEventListener('offline', updateNet);
  updateNet();

  // iOS Add to Home Screen banner
  const isIos = /iphone|ipad|ipod/i.test(navigator.userAgent);
  const isStandalone = window.navigator.standalone === true || window.matchMedia('(display-mode: standalone)').matches;
  if (isIos && !isStandalone && !localStorage.getItem(STORAGE_KEYS.installDismissed)) {
    document.getElementById('ios-install-banner').hidden = false;
  }
  document.getElementById('dismiss-install-btn').addEventListener('click', () => {
    localStorage.setItem(STORAGE_KEYS.installDismissed, '1');
    document.getElementById('ios-install-banner').hidden = true;
  });

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }

  syncSettingsUi();
  syncAccountUi();
  renderHome();
  loadHomeFeed('trending hindi english songs');
  renderChat();
  if (state.aiConfig.wakeEnabled) startWakeWord();
})();




