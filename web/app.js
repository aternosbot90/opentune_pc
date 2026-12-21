/* OpenTune Web v12 — Android-Matched Controller */
(() => {
  const STORAGE_KEYS = {
    ai: 'opentune_web_ai_cfg',
    playlists: 'opentune_web_playlists',
    liked: 'opentune_web_liked',
    recent: 'opentune_web_recent',
    theme: 'opentune_web_theme',
    installDismissed: 'opentune_web_ios_dismissed',
    speed: 'opentune_web_speed',
    playerStyle: 'opentune_web_player_style',
    playerBg: 'opentune_web_player_bg',
    sliderStyle: 'opentune_web_slider_style',
    cornerRadius: 'opentune_web_corner_radius',
    coverAnim: 'opentune_web_cover_anim',
    liquidGlass: 'opentune_web_liquid_glass',
    lyricsProvider: 'opentune_web_lyrics_provider',
    lyricsOffset: 'opentune_web_lyrics_offset',
    pauseHistory: 'opentune_web_pause_history',
    playCount: 'opentune_web_play_count',
    accountName: 'opentune_web_account_name',
    ytCookie: 'opentune_web_yt_cookie',
    micId: 'opentune_web_mic_id',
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

  const PLAY_SVG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z"/></svg>';
  const PAUSE_SVG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z"/></svg>';
  const HEART_FILLED = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>';
  const HEART_OUTLINE = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/></svg>';
  const DL_SVG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M5 20h14v-2H5v2zM19 9h-4V3H9v6H5l7 7 7-7z"/></svg>';
  const EQ_SVG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M3 9v6h4l5 5V4L7 9H3zm13.5 3c0-1.77-1.02-3.29-2.5-4.03v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z"/></svg>';
  const CLOSE_SVG = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z"/></svg>';

  const loadJson = (key, fallback) => {
    try { const raw = localStorage.getItem(key); return raw ? JSON.parse(raw) : fallback; } catch { return fallback; }
  };
  const saveJson = (key, val) => { try { localStorage.setItem(key, JSON.stringify(val)); } catch {} };

  const state = {
    queue: [],
    queueIndex: -1,
    currentTrack: null,
    isShuffle: false,
    repeatMode: 'none',
    searchType: 'song',
    libraryFilter: 'all',
    playerOverlay: 'none', // 'none' | 'lyrics' | 'queue'
    messages: [],
    liked: loadJson(STORAGE_KEYS.liked, []),
    playlists: loadJson(STORAGE_KEYS.playlists, []),
    recent: loadJson(STORAGE_KEYS.recent, []),
    prefs: {
      theme: localStorage.getItem(STORAGE_KEYS.theme) || 'rustle',
      playerStyle: localStorage.getItem(STORAGE_KEYS.playerStyle) || 'v4',
      playerBg: localStorage.getItem(STORAGE_KEYS.playerBg) || 'glow-animated',
      sliderStyle: localStorage.getItem(STORAGE_KEYS.sliderStyle) || 'wavy',
      cornerRadius: Number(localStorage.getItem(STORAGE_KEYS.cornerRadius) || 24),
      coverAnim: localStorage.getItem(STORAGE_KEYS.coverAnim) !== '0',
      liquidGlass: localStorage.getItem(STORAGE_KEYS.liquidGlass) !== '0',
      speed: Number(localStorage.getItem(STORAGE_KEYS.speed) || 1),
      lyricsProvider: localStorage.getItem(STORAGE_KEYS.lyricsProvider) || 'auto',
      lyricsOffset: Number(localStorage.getItem(STORAGE_KEYS.lyricsOffset) || 0),
      pauseHistory: localStorage.getItem(STORAGE_KEYS.pauseHistory) === '1',
    },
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
  let activeEngine = 'audio';
  let ytPlaying = false;
  let ytTimer = null;
  let currentVideoId = '';
  let activeLyrics = { trackId: '', lines: [], plain: '', provider: '' };
  let activeLyricIdx = -1;
  let homeFeed = [];
  let homeFeedLoading = false;
  let wavePhase = 0;
  let waveRaf = null;
  let toastTimer = null;

  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  let wakeRec = null;

  function esc(s) {
    return String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function fmtTime(sec) {
    if (!Number.isFinite(sec) || sec < 0) return '0:00';
    const m = Math.floor(sec / 60);
    const s = Math.floor(sec % 60).toString().padStart(2, '0');
    return `${m}:${s}`;
  }

  function toast(msg) {
    const el = document.getElementById('toast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2600);
  }

  // Exact port of Android YouTubeUtils.kt highRes() — never corrupts unrelated URLs
  function hiResThumb(url) {
    if (!url) return 'icon.png';
    const s = String(url);
    if (s.includes('googleusercontent.com') || s.includes('ggpht.com')) {
      if (/=w\d+-h\d+/.test(s)) return `${s.split('=w')[0]}=w1080-h1080-p-l90-rj`;
      if (/w\d+-h\d+/.test(s)) return s.replace(/w\d+-h\d+/g, 'w1080-h1080');
      if (/^https:\/\/yt3\.ggpht\.com\/.*=s\d+/.test(s)) return `${s.split('=s')[0]}=s1080`;
      return s;
    }
    if (s.includes('i.ytimg.com')) {
      const tokens = ['sddefault', 'hqdefault', 'mqdefault', 'default', 'sd1', 'sd2', 'sd3', 'hq1', 'hq2', 'hq3', 'mq1', 'mq2', 'mq3'];
      for (const tok of tokens) {
        if (s.includes(`${tok}.jpg`)) return s.replace(`${tok}.jpg`, 'hq720.jpg');
      }
      return s;
    }
    if (s.includes('mzstatic.com')) {
      return s.replace(/\/\d+x\d+bb\./, '/1000x1000bb.');
    }
    return s;
  }

  function imgWithFallback(highUrl, rawUrl, alt = '', cls = '') {
    const hi = esc(highUrl || 'icon.png');
    const fb = esc(rawUrl || 'icon.png');
    const clsAttr = cls ? ` class="${cls}"` : '';
    return `<img src="${hi}" data-fb="${fb}" alt="${esc(alt)}" loading="lazy" onerror="if(this.dataset.tried!=='1'){this.dataset.tried='1';this.src=this.dataset.fb;}else{this.src='icon.png';}"${clsAttr}>`;
  }

  function normalizeTrack(t) {
    if (!t) return t;
    const rawThumb = t.rawThumbnail || t.thumbnail || 'icon.png';
    return { ...t, rawThumbnail: rawThumb, thumbnail: hiResThumb(rawThumb) };
  }

  // Extract dominant accent colors from album art using offscreen canvas
  function applyArtColors(url) {
    if (!url || url === 'icon.png') {
      document.documentElement.style.setProperty('--art-c1', '#fa2d48');
      document.documentElement.style.setProperty('--art-c2', '#6c5ce7');
      return;
    }
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      try {
        const c = document.createElement('canvas');
        c.width = 24; c.height = 24;
        const ctx = c.getContext('2d');
        ctx.drawImage(img, 0, 0, 24, 24);
        const data = ctx.getImageData(0, 0, 24, 24).data;
        let r1 = 0, g1 = 0, b1 = 0, n1 = 0;
        let r2 = 0, g2 = 0, b2 = 0, n2 = 0;
        for (let i = 0; i < data.length; i += 4) {
          const r = data[i], g = data[i + 1], b = data[i + 2];
          const max = Math.max(r, g, b), min = Math.min(r, g, b);
          const sat = max === 0 ? 0 : (max - min) / max;
          if (i < data.length / 2) {
            if (sat > 0.18 || n1 < 10) { r1 += r; g1 += g; b1 += b; n1++; }
          } else {
            if (sat > 0.18 || n2 < 10) { r2 += r; g2 += g; b2 += b; n2++; }
          }
        }
        if (n1) document.documentElement.style.setProperty('--art-c1', `rgb(${Math.round(r1/n1)},${Math.round(g1/n1)},${Math.round(b1/n1)})`);
        if (n2) document.documentElement.style.setProperty('--art-c2', `rgb(${Math.round(r2/n2)},${Math.round(g2/n2)},${Math.round(b2/n2)})`);
      } catch {}
    };
    img.src = url;
  }

  // ---------- PREFERENCES APPLICATION ----------
  function applyPreferences() {
    const p = state.prefs;
    document.body.dataset.theme = p.theme;
    document.body.dataset.playerStyle = p.playerStyle;
    document.body.dataset.playerBg = p.playerBg;
    document.body.dataset.sliderStyle = p.sliderStyle;
    document.body.classList.toggle('cover-anim', Boolean(p.coverAnim));
    document.body.classList.toggle('no-glass', !p.liquidGlass);
    document.documentElement.style.setProperty('--art-radius', `${p.cornerRadius}px`);
    audio.playbackRate = p.speed || 1;
    if (ytPlayer && ytReady) { try { ytPlayer.setPlaybackRate(p.speed || 1); } catch {} }
    renderSeekVisual();
  }

  // ---------- SEEKBAR RENDERER (Standard / Wavy Squiggly / Thick / Simple) ----------
  function getCurrentTimeSec() {
    if (activeEngine === 'yt' && ytPlayer && ytReady) {
      try { return Number(ytPlayer.getCurrentTime?.() || 0); } catch { return 0; }
    }
    return Number(audio.currentTime || 0);
  }
  function getDurationSec() {
    if (activeEngine === 'yt' && ytPlayer && ytReady) {
      try { return Number(ytPlayer.getDuration?.() || 0) || Number(state.currentTrack?.duration || 0); } catch { return 0; }
    }
    return Number(audio.duration || 0) || Number(state.currentTrack?.duration || 0);
  }

  function renderSeekVisual() {
    const seek = document.getElementById('np-seek');
    const bgPath = document.getElementById('wavy-bg-path');
    const activePath = document.getElementById('wavy-active-path');
    const thumb = document.getElementById('wavy-thumb');
    if (!seek || !bgPath || !activePath || !thumb) return;

    const pct = Math.max(0, Math.min(100, Number(seek.value || 0)));
    const W = 320;
    const xEnd = (pct / 100) * W;
    const style = state.prefs.sliderStyle;
    const playing = isPlaybackActive();

    const strokeW = style === 'thick' ? 10 : (style === 'simple' ? 2.5 : (style === 'wavy' ? 4.5 : 4));
    bgPath.setAttribute('stroke-width', String(strokeW));
    activePath.setAttribute('stroke-width', String(strokeW));
    bgPath.setAttribute('stroke', style === 'thick' ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.2)');
    activePath.setAttribute('stroke', style === 'thick' ? 'rgba(255,255,255,0.94)' : '#ffffff');
    bgPath.setAttribute('d', `M 0 10 L ${W} 10`);

    if (style === 'wavy' && playing && xEnd > 2) {
      let d = `M 0 10`;
      const step = 4;
      const amp = 3.2;
      const freq = 0.24;
      for (let x = step; x <= xEnd; x += step) {
        const y = 10 + Math.sin(x * freq - wavePhase) * amp;
        d += ` L ${x.toFixed(1)} ${y.toFixed(2)}`;
      }
      activePath.setAttribute('d', d);
    } else {
      activePath.setAttribute('d', `M 0 10 L ${xEnd.toFixed(1)} 10`);
    }
    thumb.style.left = `${pct}%`;

    const miniFill = document.getElementById('mini-progress-fill');
    if (miniFill) miniFill.style.width = `${pct}%`;
  }

  function startWaveLoop() {
    if (waveRaf) return;
    const tick = () => {
      if (!isPlaybackActive() || state.prefs.sliderStyle !== 'wavy' || document.getElementById('player-sheet').hidden) {
        waveRaf = null;
        renderSeekVisual();
        return;
      }
      wavePhase += 0.14;
      renderSeekVisual();
      waveRaf = requestAnimationFrame(tick);
    };
    waveRaf = requestAnimationFrame(tick);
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
    const mc = document.querySelector('.main-content');
    if (mc) mc.scrollTop = 0;
  }

  // ---------- SEARCH ----------
  async function pipedFetch(path) {
    let lastErr;
    for (const base of PIPED_INSTANCES) {
      try {
        const res = await fetch(`${base}${path}`, { signal: AbortSignal.timeout(7000) });
        if (res.ok) return await res.json();
        lastErr = new Error(`HTTP ${res.status}`);
      } catch (e) { lastErr = e; }
    }
    throw lastErr || new Error('Music API unreachable');
  }

  async function searchSongs(query, filter = 'music_songs') {
    const q = String(query || '').trim();
    if (!q) return [];
    const type = (filter === 'videos' || filter === 'video') ? 'video' : 'song';
    try {
      const apiRes = await fetch(`./api/search?q=${encodeURIComponent(q)}&type=${type}`, {
        signal: AbortSignal.timeout(9000)
      });
      if (apiRes.ok) {
        const apiData = await apiRes.json();
        if (apiData?.ok && Array.isArray(apiData.items) && apiData.items.length > 0) {
          return apiData.items.map(normalizeTrack);
        }
      }
    } catch {}

    try {
      const data = await pipedFetch(`/search?q=${encodeURIComponent(q)}&filter=${type === 'video' ? 'videos' : 'music_songs'}`);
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
        .filter(t => t.id)
        .map(normalizeTrack);
      if (mapped.length > 0) return mapped;
    } catch {}

    const itRes = await fetch(`https://itunes.apple.com/search?media=music&limit=18&term=${encodeURIComponent(q)}`);
    if (!itRes.ok) throw new Error('Search unavailable');
    const itData = await itRes.json();
    return (itData.results || []).map(r => normalizeTrack({
      id: `itunes_${r.trackId}`,
      previewUrl: r.previewUrl || '',
      title: r.trackName || 'Unknown',
      artist: r.artistName || '',
      duration: Math.round((r.trackTimeMillis || 0) / 1000),
      thumbnail: String(r.artworkUrl100 || 'icon.png').replace('100x100bb', '1000x1000bb')
    }));
  }

  async function loadHomeFeed(query = 'trending hindi english songs') {
    if (homeFeedLoading) return;
    homeFeedLoading = true;
    const heroEl = document.getElementById('home-hero-strip');
    if (heroEl && !heroEl.children.length) {
      heroEl.innerHTML = `<div class="muted small" style="padding:12px 0;">Loading songs...</div>`;
    }
    try {
      const items = await searchSongs(query, 'song');
      if (items.length) {
        homeFeed = items;
        renderHome();
      }
    } catch {
      const trendEl = document.getElementById('home-trending');
      if (trendEl && !homeFeed.length) {
        trendEl.innerHTML = `<div class="muted small">Could not load feed. Tap Refresh.</div>`;
      }
    } finally {
      homeFeedLoading = false;
    }
  }

  // ---------- RENDER ----------
  function renderHome() {
    const heroEl = document.getElementById('home-hero-strip');
    const sdEl = document.getElementById('home-speed-dial');
    const picksEl = document.getElementById('home-quick-picks');
    const trendEl = document.getElementById('home-trending');
    const plEl = document.getElementById('home-playlists');

    const heroItems = homeFeed.slice(0, 6);
    if (heroEl) {
      heroEl.innerHTML = heroItems.length
        ? heroItems.map((t, i) => {
            const active = state.currentTrack?.id === t.id && isPlaybackActive();
            return `<div class="hero-slide" data-hero="${i}">
              ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
              ${active ? `<span class="hero-playing-pill">${EQ_SVG}</span>` : ''}
              <div class="hero-slide-overlay">
                <div class="hero-slide-title">${esc(t.title)}</div>
                <div class="hero-slide-artist">${esc(t.artist || '')}</div>
              </div>
            </div>`;
          }).join('')
        : `<div class="muted small" style="padding:12px 0;">Loading featured songs...</div>`;
      heroEl.querySelectorAll('[data-hero]').forEach(el => {
        el.addEventListener('click', () => {
          const i = Number(el.dataset.hero);
          playTrack(heroItems[i], homeFeed, i);
        });
      });
    }

    const sdItems = (state.recent.length >= 6 ? [...state.recent, ...homeFeed] : homeFeed)
      .filter((t, i, arr) => arr.findIndex(x => x.id === t.id) === i)
      .slice(0, 12);
    if (sdEl) {
      sdEl.innerHTML = sdItems.length
        ? sdItems.map((t, i) => `
          <div class="sd-tile" data-sd="${i}">
            ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
            <div class="sd-tile-grad"><div class="sd-tile-title">${esc(t.title)}</div></div>
          </div>`).join('')
        : `<div class="muted small">Loading quick tiles...</div>`;
      sdEl.querySelectorAll('[data-sd]').forEach(el => {
        el.addEventListener('click', () => {
          const i = Number(el.dataset.sd);
          playTrack(sdItems[i], sdItems, i);
        });
      });
    }

    const keepItems = state.recent.length ? state.recent.slice(0, 10) : homeFeed.slice(6, 16);
    if (picksEl) {
      picksEl.innerHTML = keepItems.length
        ? keepItems.map((t, i) => `
          <div class="pick-card" data-pick="${i}">
            <div class="pick-art-wrap">
              ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
              <span class="pick-play-badge">${PLAY_SVG}</span>
            </div>
            <div class="pick-title">${esc(t.title)}</div>
            <div class="pick-artist">${esc(t.artist || '')}</div>
          </div>`).join('')
        : `<div class="muted small">Play a song to build your listening shelf.</div>`;
      picksEl.querySelectorAll('[data-pick]').forEach(el => {
        el.addEventListener('click', () => {
          const i = Number(el.dataset.pick);
          playTrack(keepItems[i], keepItems, i);
        });
      });
    }

    if (trendEl) {
      const trendItems = homeFeed.slice(0, 12);
      trendEl.innerHTML = trendItems.length
        ? trendItems.map((t, i) => `
          <div class="track-row ${state.currentTrack?.id === t.id ? 'active-track' : ''}" data-trend="${i}">
            ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
            <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}${t.duration ? ' • ' + fmtTime(t.duration) : ''}</div></div>
            <button type="button" class="icon-btn" data-trend-dl="${i}" aria-label="Download">${DL_SVG}</button>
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

    if (plEl) {
      plEl.innerHTML = state.playlists.length
        ? state.playlists.map((p, i) => `
          <div class="track-row" data-home-pl="${i}">
            ${p.tracks?.[0] ? imgWithFallback(p.tracks[0].thumbnail, p.tracks[0].rawThumbnail, p.name) : ''}
            <div class="track-info"><div class="track-title">${esc(p.name)}</div><div class="track-sub">${p.tracks.length} songs</div></div>
            <button type="button" class="primary-btn compact">Play</button>
          </div>`).join('')
        : `<div class="muted small">Create or import a playlist to see it here.</div>`;
      plEl.querySelectorAll('[data-home-pl]').forEach(el => {
        el.addEventListener('click', () => {
          const pl = state.playlists[Number(el.dataset.homePl)];
          if (pl?.tracks?.length) playTrack(pl.tracks[0], pl.tracks, 0);
        });
      });
    }
  }

  function renderLibrary() {
    document.getElementById('liked-count-label').textContent = `${state.liked.length} songs`;
    document.getElementById('recent-count-label').textContent = `${state.recent.length} songs`;
    const mixGrid = document.getElementById('library-mix-grid');
    const out = document.getElementById('library-dynamic-content');
    const heading = document.getElementById('library-heading');
    const f = state.libraryFilter;

    mixGrid.hidden = (f !== 'all');
    if (f === 'all' || f === 'playlists') {
      heading.textContent = f === 'all' ? 'Your Library' : 'Playlists';
      out.innerHTML = state.playlists.length
        ? state.playlists.map((p, i) => `
          <div class="track-row">
            ${p.tracks?.[0] ? imgWithFallback(p.tracks[0].thumbnail, p.tracks[0].rawThumbnail, p.name) : ''}
            <div class="track-info" data-open-pl="${i}">
              <div class="track-title">${esc(p.name)}</div>
              <div class="track-sub">${p.tracks.length} songs</div>
            </div>
            <button type="button" class="primary-btn compact" data-play-pl="${i}">Play</button>
            <button type="button" class="icon-btn" data-del-pl="${i}" aria-label="Delete">${CLOSE_SVG}</button>
          </div>`).join('')
        : `<div class="glass-card muted small">No playlists yet. Create one or import from YouTube Music / Spotify.</div>`;
      out.querySelectorAll('[data-play-pl]').forEach(b => b.addEventListener('click', (e) => {
        e.stopPropagation();
        const pl = state.playlists[Number(b.dataset.playPl)];
        if (pl?.tracks?.length) playTrack(pl.tracks[0], pl.tracks, 0);
      }));
      out.querySelectorAll('[data-del-pl]').forEach(b => b.addEventListener('click', (e) => {
        e.stopPropagation();
        state.playlists.splice(Number(b.dataset.delPl), 1);
        saveJson(STORAGE_KEYS.playlists, state.playlists);
        renderLibrary();
      }));
      out.querySelectorAll('[data-open-pl]').forEach(el => el.addEventListener('click', () => openPlaylistDetail(state.playlists[Number(el.dataset.openPl)])));
      return;
    }

    if (f === 'songs') {
      heading.textContent = 'Songs';
      const combined = [...state.liked, ...state.recent].filter((t, i, a) => a.findIndex(x => x.id === t.id) === i);
      out.innerHTML = combined.length
        ? combined.map((t, i) => `
          <div class="track-row" data-lib-song="${i}">
            ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
            <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
            <button type="button" class="icon-btn" data-lib-dl="${i}" aria-label="Download">${DL_SVG}</button>
          </div>`).join('')
        : `<div class="glass-card muted small">No saved songs yet.</div>`;
      out.querySelectorAll('[data-lib-dl]').forEach(b => b.addEventListener('click', (e) => { e.stopPropagation(); downloadTrackWeb(combined[Number(b.dataset.libDl)]); }));
      out.querySelectorAll('[data-lib-song]').forEach(r => r.addEventListener('click', () => {
        const i = Number(r.dataset.libSong);
        playTrack(combined[i], combined, i);
      }));
      return;
    }

    if (f === 'artists') {
      heading.textContent = 'Artists';
      const counts = {};
      [...state.liked, ...state.recent].forEach(t => {
        const a = (t.artist || '').split(',')[0].trim();
        if (a) counts[a] = (counts[a] || 0) + 1;
      });
      const list = Object.entries(counts).sort((a, b) => b[1] - a[1]);
      out.innerHTML = list.length
        ? list.map(([name, c]) => `
          <div class="track-row" data-lib-artist="${esc(name)}">
            <div class="track-info"><div class="track-title">${esc(name)}</div><div class="track-sub">${c} track${c === 1 ? '' : 's'}</div></div>
            <button type="button" class="secondary-btn compact">Search</button>
          </div>`).join('')
        : `<div class="glass-card muted small">Play some tracks to see your artists here.</div>`;
      out.querySelectorAll('[data-lib-artist]').forEach(r => r.addEventListener('click', () => {
        document.getElementById('search-input').value = r.dataset.libArtist;
        navigate('search');
        document.getElementById('search-form').dispatchEvent(new Event('submit'));
      }));
      return;
    }

    if (f === 'spotify') {
      heading.textContent = 'Spotify Import';
      out.innerHTML = `<div class="glass-card stack">
        <strong>Import any public Spotify playlist</strong>
        <span class="muted small">Paste a Spotify playlist URL or name to bring its songs into OpenTune.</span>
        <input id="lib-spotify-inline" type="url" placeholder="https://open.spotify.com/playlist/...">
        <button type="button" id="lib-spotify-go" class="primary-btn compact">Import Playlist</button>
      </div>`;
      document.getElementById('lib-spotify-go')?.addEventListener('click', () => {
        const v = document.getElementById('lib-spotify-inline').value.trim();
        if (v) importSpotifyUrl(v);
      });
    }
  }

  function openPlaylistDetail(pl) {
    if (!pl) return;
    const box = document.getElementById('library-playlist-detail');
    document.getElementById('pl-detail-title').textContent = pl.name;
    document.getElementById('pl-detail-meta').textContent = `${pl.tracks.length} songs`;
    document.getElementById('pl-detail-tracks').innerHTML = pl.tracks.map((t, ti) => `
      <div class="track-row" data-pl-t="${ti}">
        ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
        <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}</div></div>
        <button type="button" class="icon-btn" data-dl-t="${ti}" aria-label="Download">${DL_SVG}</button>
      </div>`).join('');
    document.getElementById('pl-detail-play').onclick = () => { if (pl.tracks.length) playTrack(pl.tracks[0], pl.tracks, 0); };
    document.getElementById('pl-detail-tracks').querySelectorAll('[data-dl-t]').forEach(btn => {
      btn.addEventListener('click', (e) => { e.stopPropagation(); downloadTrackWeb(pl.tracks[Number(btn.dataset.dlT)]); });
    });
    document.getElementById('pl-detail-tracks').querySelectorAll('[data-pl-t]').forEach(row => {
      row.addEventListener('click', () => { const ti = Number(row.dataset.plT); playTrack(pl.tracks[ti], pl.tracks, ti); });
    });
    box.hidden = false;
  }

  function renderHistory() {
    const el = document.getElementById('history-list');
    if (!el) return;
    el.innerHTML = state.recent.length
      ? state.recent.map((t, i) => `
        <div class="track-row" data-hist="${i}">
          ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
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
    const plays = Number(localStorage.getItem(STORAGE_KEYS.playCount) || state.recent.length || 0);
    document.getElementById('stat-total-plays').textContent = String(plays);
    document.getElementById('stat-liked-count').textContent = String(state.liked.length);
    document.getElementById('stat-pl-count').textContent = String(state.playlists.length);
    const counts = {};
    state.recent.forEach(t => {
      const a = (t.artist || '').split(',')[0].trim();
      if (a) counts[a] = (counts[a] || 0) + 1;
    });
    const top = Object.entries(counts).sort((a, b) => b[1] - a[1]).slice(0, 8);
    document.getElementById('stats-artists').innerHTML = top.length
      ? top.map(([name, c]) => `<div class="track-row"><div class="track-info"><div class="track-title">${esc(name)}</div><div class="track-sub">${c} play${c === 1 ? '' : 's'}</div></div></div>`).join('')
      : `<div class="muted small">Listen to more songs to see your top artists.</div>`;
  }

  function syncAccountUi() {
    const name = localStorage.getItem(STORAGE_KEYS.accountName) || '';
    const hasCookie = Boolean(localStorage.getItem(STORAGE_KEYS.ytCookie));
    const initial = (name.trim()[0] || 'O').toUpperCase();
    const av = document.getElementById('avatar-initial');
    if (av) av.textContent = initial;
    const badge = document.getElementById('account-status-badge');
    if (badge) badge.textContent = name ? `Signed in: ${name}` : (hasCookie ? 'Synced via Cookie' : 'Guest');
    const nameInp = document.getElementById('set-account-name');
    if (nameInp && !nameInp.value) nameInp.value = name;
  }

  function renderQueueOverlay() {
    const box = document.getElementById('np-queue-box');
    const countEl = document.getElementById('np-queue-count');
    const durEl = document.getElementById('np-queue-dur');
    if (!box) return;
    const totalSec = state.queue.reduce((s, t) => s + (Number(t.duration) || 0), 0);
    if (countEl) countEl.textContent = `${state.queue.length} songs`;
    if (durEl) durEl.textContent = fmtTime(totalSec);
    document.getElementById('q-shuffle-btn')?.classList.toggle('active', state.isShuffle);
    document.getElementById('q-repeat-btn')?.classList.toggle('active', state.repeatMode !== 'none');

    box.innerHTML = state.queue.length
      ? state.queue.map((t, i) => `
        <div class="track-row ${i === state.queueIndex ? 'active-track' : ''}" data-q-idx="${i}">
          ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}${t.duration ? ' • ' + fmtTime(t.duration) : ''}</div></div>
        </div>`).join('')
      : `<div class="muted small">Queue is empty.</div>`;
    box.querySelectorAll('[data-q-idx]').forEach(row => {
      row.addEventListener('click', () => {
        const i = Number(row.dataset.qIdx);
        playTrack(state.queue[i], state.queue, i);
      });
    });
  }

  function setPlayerOverlay(mode) {
    state.playerOverlay = (state.playerOverlay === mode) ? 'none' : mode;
    const artStage = document.getElementById('np-art-stage');
    const lyrStage = document.getElementById('np-lyrics-stage');
    const qStage = document.getElementById('np-queue-stage');
    artStage.hidden = (state.playerOverlay !== 'none');
    lyrStage.hidden = (state.playerOverlay !== 'lyrics');
    qStage.hidden = (state.playerOverlay !== 'queue');
    document.getElementById('np-to-lyrics').classList.toggle('active', state.playerOverlay === 'lyrics');
    document.getElementById('np-to-queue').classList.toggle('active', state.playerOverlay === 'queue');
    if (state.playerOverlay === 'queue') renderQueueOverlay();
    if (state.playerOverlay === 'lyrics') loadAndRenderPlayerLyrics(false);
  }

  // ---------- PLAYBACK ----------
  async function getAudioStreamUrl(videoId) {
    if (state.currentTrack?.id === videoId && state.currentTrack?.previewUrl) return state.currentTrack.previewUrl;
    const data = await pipedFetch(`/streams/${encodeURIComponent(videoId)}`);
    const streams = Array.isArray(data?.audioStreams) ? data.audioStreams : [];
    if (!streams.length) throw new Error('No audio stream available');
    streams.sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
    return streams[0].url;
  }

  function loadYtIframeApi() {
    if (window.YT && window.YT.Player) return Promise.resolve();
    if (ytReadyPromise) return ytReadyPromise;
    ytReadyPromise = new Promise((resolve) => {
      const prev = window.onYouTubeIframeAPIReady;
      window.onYouTubeIframeAPIReady = () => { if (typeof prev === 'function') prev(); resolve(); };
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
        height: '2', width: '2', videoId: initialVideoId || '',
        playerVars: { autoplay: 1, playsinline: 1, controls: 0, rel: 0, modestbranding: 1, origin: location.origin },
        events: {
          onReady: () => { ytReady = true; resolve(ytPlayer); },
          onStateChange: (ev) => {
            if (activeEngine !== 'yt') return;
            ytPlaying = (ev.data === 1 || ev.data === 3);
            updatePlayerUi();
            if (ev.data === 1) startWaveLoop();
            if (ev.data === 0) playNext();
          },
          onError: () => {
            if (activeEngine === 'yt') {
              ytPlaying = false;
              updatePlayerUi();
              toast('Stream unavailable — try another track.');
            }
          }
        }
      });
    });
  }

  function onPlaybackTick(cur, dur) {
    document.getElementById('np-cur').textContent = fmtTime(cur);
    document.getElementById('np-dur').textContent = fmtTime(dur);
    if (dur > 0) document.getElementById('np-seek').value = String((cur / dur) * 100);
    renderSeekVisual();
    updateSyncedLyricsHighlight(cur);
  }

  function startYtProgressTimer() {
    clearInterval(ytTimer);
    ytTimer = setInterval(() => {
      if (activeEngine !== 'yt' || !ytPlayer || !ytReady) return;
      try { onPlaybackTick(ytPlayer.getCurrentTime?.() || 0, ytPlayer.getDuration?.() || 0); } catch {}
    }, 250);
  }

  function isPlaybackActive() { return activeEngine === 'yt' ? ytPlaying : !audio.paused; }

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
    if (ytPlayer && ytReady) { try { ytPlayer.pauseVideo(); } catch {} }
    ytPlaying = false;
  }

  async function playTrack(track, queue = null, idx = 0) {
    if (!track?.id) return;
    track = normalizeTrack(track);
    if (Array.isArray(queue)) {
      state.queue = queue.map(normalizeTrack);
      state.queueIndex = idx;
    }
    state.currentTrack = track;
    activeLyricIdx = -1;
    if (!state.prefs.pauseHistory) {
      state.recent = [track, ...state.recent.filter(t => t.id !== track.id)].slice(0, 30);
      saveJson(STORAGE_KEYS.recent, state.recent);
      const totalPlays = Number(localStorage.getItem(STORAGE_KEYS.playCount) || 0) + 1;
      localStorage.setItem(STORAGE_KEYS.playCount, String(totalPlays));
    }
    applyArtColors(track.thumbnail);
    updatePlayerUi();
    syncLyricsNowBanner();
    if (state.playerOverlay === 'lyrics') loadAndRenderPlayerLyrics(true);
    if (state.playerOverlay === 'queue') renderQueueOverlay();

    if ('mediaSession' in navigator) {
      try {
        navigator.mediaSession.metadata = new MediaMetadata({
          title: track.title,
          artist: track.artist || 'OpenTune',
          artwork: [{ src: track.thumbnail || 'icon.png', sizes: '512x512', type: 'image/png' }]
        });
        navigator.mediaSession.setActionHandler('play', togglePlayback);
        navigator.mediaSession.setActionHandler('pause', togglePlayback);
        navigator.mediaSession.setActionHandler('nexttrack', playNext);
        navigator.mediaSession.setActionHandler('previoustrack', playPrev);
      } catch {}
    }

    if (track.previewUrl) {
      if (ytPlayer && ytReady) { try { ytPlayer.pauseVideo(); } catch {} }
      activeEngine = 'audio';
      ytPlaying = false;
      audio.src = track.previewUrl;
      audio.playbackRate = state.prefs.speed || 1;
      audio.play().then(() => { updatePlayerUi(); startWaveLoop(); }).catch(() => toast('Tap Play to start audio.'));
      return;
    }

    toast(`Playing ${track.title}...`);
    try {
      audio.pause();
      activeEngine = 'yt';
      const player = await ensureYtPlayer(track.id);
      if (player.loadVideoById) player.loadVideoById(track.id);
      player.setPlaybackRate?.(state.prefs.speed || 1);
      player.playVideo?.();
      ytPlaying = true;
      startYtProgressTimer();
      startWaveLoop();
      updatePlayerUi();
      return;
    } catch {}

    try {
      activeEngine = 'audio';
      const url = await getAudioStreamUrl(track.id);
      audio.src = url;
      audio.playbackRate = state.prefs.speed || 1;
      await audio.play();
      updatePlayerUi();
      startWaveLoop();
    } catch {
      toast('Opening Video Player...');
      openVideoId(track.id);
      navigate('video');
    }
  }

  function updatePlayerUi() {
    const t = state.currentTrack;
    const playing = isPlaybackActive();
    document.body.classList.toggle('is-playing', playing);
    document.body.classList.toggle('has-mini-player', Boolean(t));
    const mini = document.getElementById('mini-player');
    if (mini) mini.hidden = !t;
    if (!t) return;

    const art = t.thumbnail || 'icon.png';
    const fb = t.rawThumbnail || 'icon.png';
    const setImg = (el) => {
      if (!el) return;
      el.onerror = () => { if (el.src !== fb) el.src = fb; else el.src = 'icon.png'; };
      el.src = art;
    };
    setImg(document.getElementById('mini-art'));
    setImg(document.getElementById('np-art'));
    setImg(document.getElementById('np-bg-img'));

    document.getElementById('mini-title').textContent = t.title;
    document.getElementById('mini-artist').textContent = t.artist || 'OpenTune';
    document.getElementById('np-title').textContent = t.title;
    document.getElementById('np-artist').textContent = t.artist || 'OpenTune';
    document.getElementById('np-topbar-song').textContent = t.title;
    document.getElementById('np-quality-badge').textContent = t.previewUrl ? 'AAC PREVIEW' : 'OPUS HQ';

    document.getElementById('mini-play-btn').innerHTML = playing ? PAUSE_SVG : PLAY_SVG;
    document.getElementById('np-play').innerHTML = playing ? PAUSE_SVG : PLAY_SVG;

    const isLiked = state.liked.some(x => x.id === t.id);
    const likeBtn = document.getElementById('player-like-btn');
    if (likeBtn) { likeBtn.innerHTML = isLiked ? HEART_FILLED : HEART_OUTLINE; likeBtn.classList.toggle('liked', isLiked); }
    const miniLike = document.getElementById('mini-like-btn');
    if (miniLike) { miniLike.innerHTML = isLiked ? HEART_FILLED : HEART_OUTLINE; miniLike.style.color = isLiked ? '#ff5c72' : ''; }

    document.getElementById('np-shuffle').classList.toggle('active', state.isShuffle);
    document.getElementById('np-repeat').classList.toggle('active', state.repeatMode !== 'none');

    // Up next strip (visible on V8)
    const upEl = document.getElementById('np-upnext-strip');
    const nextTrack = state.queue[state.queueIndex + 1];
    if (upEl) {
      if (state.prefs.playerStyle === 'v8' && nextTrack) {
        upEl.hidden = false;
        const upArt = document.getElementById('np-upnext-art');
        if (upArt) {
          upArt.onerror = () => { if (upArt.src !== (nextTrack.rawThumbnail || 'icon.png')) upArt.src = nextTrack.rawThumbnail || 'icon.png'; else upArt.src = 'icon.png'; };
          upArt.src = nextTrack.thumbnail || 'icon.png';
        }
        document.getElementById('np-upnext-text').textContent = `Up next: ${nextTrack.title}`;
      } else {
        upEl.hidden = true;
      }
    }
  }

  function playNext() {
    if (!state.queue.length) return;
    if (state.repeatMode === 'one') {
      if (activeEngine === 'yt' && ytPlayer?.seekTo) { ytPlayer.seekTo(0, true); ytPlayer.playVideo?.(); }
      else { audio.currentTime = 0; audio.play().catch(() => {}); }
      return;
    }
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
    if (getCurrentTimeSec() > 4) {
      if (activeEngine === 'yt' && ytPlayer?.seekTo) ytPlayer.seekTo(0, true);
      else audio.currentTime = 0;
      return;
    }
    if (!state.queue.length) return;
    const prevIdx = Math.max(0, state.queueIndex - 1);
    playTrack(state.queue[prevIdx], state.queue, prevIdx);
  }

  // ---------- VIDEO ----------
  function openVideoId(id) {
    currentVideoId = id;
    pauseAllPlayback();
    updatePlayerUi();
    document.getElementById('video-iframe').src = `https://www.youtube.com/embed/${encodeURIComponent(id)}?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1`;
  }
  async function searchVideo(q) {
    const out = document.getElementById('video-results');
    out.innerHTML = `<div class="muted small">Searching official videos...</div>`;
    try {
      const items = await searchSongs(q, 'videos');
      if (items[0]) openVideoId(items[0].id);
      out.innerHTML = items.slice(0, 10).map((t, i) => `
        <div class="track-row" data-vid-idx="${i}">
          ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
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

  // ---------- SYNCED LYRICS (Server /api/lyrics + direct fallback) ----------
  function parseLrc(raw) {
    if (!raw) return [];
    const out = [];
    for (const row of String(raw).split(/\r?\n/)) {
      const ms = [...row.matchAll(/\[(\d+):(\d{2}(?:\.\d+)?)\]/g)];
      if (!ms.length) continue;
      const text = row.replace(/\[\d+:\d{2}(?:\.\d+)?\]/g, '').trim();
      for (const m of ms) {
        const time = Number(m[1]) * 60 + Number(m[2]);
        if (Number.isFinite(time) && text) out.push({ time, text });
      }
    }
    return out.sort((a, b) => a.time - b.time);
  }

  async function fetchLyricsData(title, artist, provider = 'auto', duration = 0) {
    if (!title) return { lines: [], plain: '', provider: '' };
    const pref = provider === 'auto' ? (state.prefs.lyricsProvider || 'auto') : provider;
    // 1. Try serverless proxy first (zero CORS, supports LRCLIB, NetEase, KuGou, Lyrics.ovh)
    try {
      const r = await fetch(`./api/lyrics?title=${encodeURIComponent(title)}&artist=${encodeURIComponent(artist || '')}&duration=${Math.round(duration || 0)}&provider=${encodeURIComponent(pref)}`, {
        signal: AbortSignal.timeout(10000)
      });
      if (r.ok) {
        const d = await r.json();
        if (d?.ok && (d.lines?.length || d.plainLyrics)) {
          return { lines: d.lines || [], plain: d.plainLyrics || '', provider: d.provider || 'Synced' };
        }
      }
    } catch {}

    // 2. Client-side CORS fallback (LRCLIB + Lyrics.ovh)
    const order = pref === 'auto' ? ['lrclib', 'lyricsovh'] : [pref];
    for (const p of order) {
      try {
        if (p === 'lrclib') {
          const r = await fetch(`https://lrclib.net/api/get?track_name=${encodeURIComponent(title)}&artist_name=${encodeURIComponent(artist || '')}`);
          if (r.ok) {
            const d = await r.json();
            const lines = parseLrc(d.syncedLyrics || '');
            const plain = String(d.plainLyrics || lines.map(x => x.text).join('\n')).trim();
            if (lines.length || plain) return { lines, plain, provider: 'LRCLIB' };
          }
        }
        if (p === 'lyricsovh') {
          const r = await fetch(`https://api.lyrics.ovh/v1/${encodeURIComponent(artist || '')}/${encodeURIComponent(title)}`);
          if (r.ok) {
            const d = await r.json();
            if (d.lyrics) return { lines: [], plain: String(d.lyrics).trim(), provider: 'Lyrics.ovh' };
          }
        }
      } catch {}
    }
    return { lines: [], plain: '', provider: '' };
  }

  async function loadAndRenderPlayerLyrics(force = false) {
    const box = document.getElementById('np-lyrics-box');
    const badge = document.getElementById('np-lyrics-provider-label');
    if (!box || !state.currentTrack) return;
    if (!force && activeLyrics.trackId === state.currentTrack.id && (activeLyrics.lines.length || activeLyrics.plain)) {
      renderPlayerLyricsDom();
      return;
    }
    box.innerHTML = `<div class="muted small" style="padding:12px 0;">Fetching synced lyrics...</div>`;
    if (badge) badge.textContent = 'Loading...';
    const data = await fetchLyricsData(state.currentTrack.title, state.currentTrack.artist, 'auto', state.currentTrack.duration);
    activeLyrics = { ...data, trackId: state.currentTrack.id };
    activeLyricIdx = -1;
    renderPlayerLyricsDom();
  }

  function renderPlayerLyricsDom() {
    const box = document.getElementById('np-lyrics-box');
    const badge = document.getElementById('np-lyrics-provider-label');
    if (!box) return;
    if (badge) badge.textContent = activeLyrics.provider ? `${activeLyrics.provider}${activeLyrics.lines.length ? ' • Synced' : ' • Plain'}` : 'Not found';
    if (activeLyrics.lines.length) {
      box.innerHTML = activeLyrics.lines.map((x, i) => `<div class="lyric-line" data-lidx="${i}" data-ltime="${x.time}">${esc(x.text)}</div>`).join('');
      box.querySelectorAll('.lyric-line').forEach(el => {
        el.addEventListener('click', () => {
          const sec = Number(el.dataset.ltime);
          if (activeEngine === 'yt' && ytPlayer?.seekTo) ytPlayer.seekTo(sec, true);
          else audio.currentTime = sec;
          updateSyncedLyricsHighlight(sec);
        });
      });
      updateSyncedLyricsHighlight(getCurrentTimeSec());
    } else if (activeLyrics.plain) {
      box.innerHTML = `<pre class="lyric-plain">${esc(activeLyrics.plain)}</pre>`;
    } else {
      box.innerHTML = `<div class="muted small" style="padding:12px 0;">No lyrics found for this track across LRCLIB, NetEase, KuGou, or Lyrics.ovh.</div>`;
    }
  }

  function updateSyncedLyricsHighlight(currentSec) {
    if (!activeLyrics.lines.length || state.playerOverlay !== 'lyrics') return;
    const t = currentSec + (state.prefs.lyricsOffset || 0);
    let idx = -1;
    for (let i = 0; i < activeLyrics.lines.length; i++) {
      if (t >= activeLyrics.lines[i].time) idx = i;
      else break;
    }
    if (idx === activeLyricIdx) return;
    activeLyricIdx = idx;
    const box = document.getElementById('np-lyrics-box');
    if (!box) return;
    const rows = box.querySelectorAll('.lyric-line');
    rows.forEach((el, i) => {
      el.classList.toggle('active', i === idx);
      el.classList.toggle('past', idx >= 0 && i < idx);
    });
    if (idx >= 0 && rows[idx]) {
      rows[idx].scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }

  function syncLyricsNowBanner() {
    const box = document.getElementById('ai-lyrics-now');
    if (!box || !state.currentTrack) return;
    box.textContent = `Current song: ${state.currentTrack.title}${state.currentTrack.artist ? ' — ' + state.currentTrack.artist : ''}`;
    const tInp = document.getElementById('ai-lyrics-title');
    const aInp = document.getElementById('ai-lyrics-artist');
    if (tInp && !tInp.value) tInp.value = state.currentTrack.title;
    if (aInp && !aInp.value) aInp.value = state.currentTrack.artist || '';
  }

  // ---------- DOWNLOAD ----------
  function downloadTrackWeb(track) {
    if (!track?.id) return;
    toast(`Preparing ${track.title}...`);
    const p = track.previewUrl ? Promise.resolve(track.previewUrl) : getAudioStreamUrl(track.id);
    p.then(async (url) => {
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
    }).catch(() => toast(`Direct download unavailable for ${track.title}`));
  }

  function savePlaylist(name, tracks) {
    state.playlists.unshift({ id: `pl_${Date.now()}`, name: name || 'OpenTune Mix', tracks: (tracks || []).map(normalizeTrack) });
    saveJson(STORAGE_KEYS.playlists, state.playlists);
    toast(`Saved "${name}" (${tracks.length} songs)`);
    renderHome();
    renderLibrary();
  }

  // ---------- AI ENGINE ----------
  function extractJson(raw) {
    const s = String(raw || '').trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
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
    const c = {
      provider: document.getElementById('set-provider')?.value || state.aiConfig.provider,
      apiKey: document.getElementById('set-key')?.value.trim() || state.aiConfig.apiKey,
      customEndpoint: document.getElementById('set-endpoint')?.value.trim() || state.aiConfig.customEndpoint
    };
    if (c.provider === 'pollinations') {
      return [{ id: 'openai-fast', label: 'openai-fast (Free)' }, { id: 'openai', label: 'openai (Free)' }, { id: 'mistral', label: 'mistral (Free)' }];
    }
    if (c.provider === 'gemini') {
      if (!c.apiKey) throw new Error('Enter your Gemini API key first');
      const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(c.apiKey)}`);
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      const d = await r.json();
      return (d.models || [])
        .filter(m => (m.supportedGenerationMethods || []).includes('generateContent'))
        .map(m => ({ id: m.name.replace('models/', ''), label: m.displayName || m.name.replace('models/', '') }));
    }
    const base = c.provider === 'groq' ? 'https://api.groq.com/openai/v1/models'
      : c.provider === 'openrouter' ? 'https://openrouter.ai/api/v1/models'
      : c.customEndpoint.replace(/\/chat\/completions\/?$/, '/models');
    if (!base) throw new Error('Enter a custom endpoint URL first');
    const headers = c.apiKey ? { Authorization: `Bearer ${c.apiKey}` } : {};
    const r = await fetch(base, { headers });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const d = await r.json();
    return (d.data || []).slice(0, 60).map(m => ({ id: m.id, label: m.name || m.id }));
  }

  function renderChat() {
    const el = document.getElementById('ai-chat-list');
    if (!el) return;
    el.innerHTML = state.messages.length
      ? state.messages.map(m => `
        <div class="msg-bubble ${m.role === 'user' ? 'user' : ''}">
          <div style="font-size:0.72rem;color:var(--muted);margin-bottom:4px;">${m.role === 'user' ? 'You' : 'OpenTune AI'}</div>
          ${esc(m.content)}
        </div>`).join('')
      : `<div class="glass-card muted small">Start a conversation with OpenTune AI — ask for recommendations, explain lyrics, or say "play ...".</div>`;
    el.scrollTop = el.scrollHeight;
  }

  async function handleChat(text) {
    const clean = String(text || '').trim();
    if (!clean) return;
    state.messages.push({ role: 'user', content: clean });
    renderChat();
    const playMatch = clean.match(/^play\s+(.+)/i);
    if (playMatch) {
      const q = playMatch[1].trim();
      try {
        const hits = await searchSongs(q, 'song');
        if (hits[0]) {
          playTrack(hits[0], hits, 0);
          state.messages.push({ role: 'assistant', content: `Playing "${hits[0].title}" by ${hits[0].artist}.` });
          renderChat();
          return;
        }
      } catch {}
    }
    try {
      const reply = await callAi([
        { role: 'system', content: 'You are OpenTune AI, a concise music assistant. Keep replies short and helpful.' },
        { role: 'user', content: clean }
      ], 0.7);
      state.messages.push({ role: 'assistant', content: reply });
      renderChat();
      if (state.aiConfig.voiceReplies && 'speechSynthesis' in window) {
        try { speechSynthesis.cancel(); speechSynthesis.speak(new SpeechSynthesisUtterance(reply.slice(0, 220))); } catch {}
      }
    } catch (e) {
      toast(`AI error: ${e.message}`);
    }
  }

  async function importSpotifyUrl(raw) {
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
      } else toast('Could not match songs');
    } catch (e) { toast(`Import failed: ${e.message}`); }
  }

  // ---------- MICROPHONE & WAKE ----------
  async function refreshWebMics() {
    const sel = document.getElementById('set-mic');
    if (!sel || !navigator.mediaDevices?.enumerateDevices) return;
    try {
      const devices = await navigator.mediaDevices.enumerateDevices();
      const inputs = devices.filter(d => d.kind === 'audioinput');
      const saved = localStorage.getItem(STORAGE_KEYS.micId) || '';
      sel.innerHTML = `<option value="">Auto (System Default)</option>` +
        inputs.map((d, i) => `<option value="${esc(d.deviceId)}">${esc(d.label || `Microphone ${i + 1}`)}</option>`).join('');
      if (saved && inputs.some(d => d.deviceId === saved)) sel.value = saved;
    } catch {}
  }

  function singleMic() {
    if (!SpeechRec) { toast('Speech recognition not available'); return; }
    try {
      const overlay = document.getElementById('voice-overlay');
      const textEl = document.getElementById('voice-text');
      if (overlay) overlay.hidden = false;
      if (textEl) textEl.textContent = 'Listening...';
      const rec = new SpeechRec();
      rec.continuous = false;
      rec.interimResults = false;
      rec.lang = 'en-US';
      rec.onresult = (ev) => {
        const v = ev.results[0][0].transcript;
        if (textEl) textEl.textContent = v;
        const inp = document.getElementById('ai-chat-input');
        if (inp) inp.value = v;
        handleChat(v);
        setTimeout(() => { if (overlay) overlay.hidden = true; }, 1200);
      };
      rec.onerror = () => { if (overlay) overlay.hidden = true; };
      rec.onend = () => { setTimeout(() => { if (overlay) overlay.hidden = true; }, 1200); };
      rec.start();
    } catch { toast('Microphone unavailable'); }
  }

  function startWakeWord() {
    if (!SpeechRec || !state.aiConfig.wakeEnabled) return;
    try {
      if (wakeRec) { try { wakeRec.stop(); } catch {} }
      wakeRec = new SpeechRec();
      wakeRec.continuous = true;
      wakeRec.interimResults = true;
      wakeRec.lang = 'en-US';
      wakeRec.onresult = (ev) => {
        let transcript = '';
        for (let i = ev.resultIndex; i < ev.results.length; i++) transcript += ev.results[i][0].transcript;
        if (transcript.toLowerCase().includes(state.aiConfig.wakePhrase || 'hey opentune')) {
          try { wakeRec.stop(); } catch {}
          singleMic();
        }
      };
      wakeRec.onerror = () => {};
      wakeRec.start();
    } catch {}
  }

  // ---------- SETTINGS UI SYNC ----------
  function syncSettingsUi() {
    const p = state.prefs;
    const c = state.aiConfig;
    const val = (id, v) => { const el = document.getElementById(id); if (el) el.value = v; };
    const chk = (id, v) => { const el = document.getElementById(id); if (el) el.checked = Boolean(v); };

    val('set-theme', p.theme);
    val('set-player-bg', p.playerBg);
    val('set-corner-radius', String(p.cornerRadius));
    const rv = document.getElementById('set-radius-val'); if (rv) rv.textContent = String(p.cornerRadius);
    chk('set-cover-anim', p.coverAnim);
    chk('set-liquid-glass', p.liquidGlass);
    val('set-speed', String(p.speed));
    val('set-lyrics-provider', p.lyricsProvider);
    val('set-lyrics-offset', String(p.lyricsOffset));
    const ov = document.getElementById('set-lyrics-offset-val'); if (ov) ov.textContent = Number(p.lyricsOffset).toFixed(1);
    chk('set-pause-history', p.pauseHistory);

    document.querySelectorAll('#set-player-style-grid .style-option').forEach(b => b.classList.toggle('active', b.dataset.pstyle === p.playerStyle));
    document.querySelectorAll('#set-slider-style-grid .style-option').forEach(b => b.classList.toggle('active', b.dataset.sstyle === p.sliderStyle));

    val('set-provider', c.provider);
    val('set-model', c.model || '');
    val('set-key', c.apiKey || '');
    val('set-endpoint', c.customEndpoint || '');
    val('set-lang', c.translateLanguage || 'English');
    val('set-wake-phrase', c.wakePhrase || 'hey opentune');
    document.getElementById('set-key-wrap').hidden = c.provider === 'pollinations';
    document.getElementById('set-endpoint-wrap').hidden = c.provider !== 'custom';
    document.getElementById('ai-badge').textContent = `${PROVIDERS[c.provider]?.label || c.provider} • ${c.model || 'Default'}`;
    document.getElementById('wake-toggle-btn')?.classList.toggle('active', c.wakeEnabled);
    document.getElementById('wake-toggle-btn').textContent = c.wakeEnabled ? 'Wake On' : 'Wake Off';
    document.getElementById('tts-toggle-btn')?.classList.toggle('active', c.voiceReplies);
    document.getElementById('tts-toggle-btn').textContent = c.voiceReplies ? 'Voice On' : 'Voice Off';
    syncAccountUi();
    refreshWebMics();
  }

  // ---------- WIRE ALL EVENTS ----------
  // Global navigation ([data-nav])
  document.querySelectorAll('[data-nav]').forEach(el => {
    el.addEventListener('click', () => navigate(el.dataset.nav));
  });

  // Home mood chips
  document.querySelectorAll('#home-chips .mood-chip').forEach(chip => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('#home-chips .mood-chip').forEach(c => c.classList.toggle('active', c === chip));
      loadHomeFeed(chip.dataset.chipQuery || 'trending hindi english songs');
    });
  });

  // Library filter chips
  document.querySelectorAll('#library-filter-chips .mood-chip').forEach(chip => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('#library-filter-chips .mood-chip').forEach(c => c.classList.toggle('active', c === chip));
      state.libraryFilter = chip.dataset.libFilter || 'all';
      document.getElementById('library-playlist-detail').hidden = true;
      renderLibrary();
    });
  });

  // Search type chips + clear button + submit
  document.querySelectorAll('[data-search-type]').forEach(chip => {
    chip.addEventListener('click', () => {
      document.querySelectorAll('[data-search-type]').forEach(c => c.classList.toggle('active', c === chip));
      state.searchType = chip.dataset.searchType;
      if (document.getElementById('search-input').value.trim()) {
        document.getElementById('search-form').dispatchEvent(new Event('submit'));
      }
    });
  });
  const searchInput = document.getElementById('search-input');
  const searchClearBtn = document.getElementById('search-clear-btn');
  searchInput?.addEventListener('input', () => { searchClearBtn.hidden = !searchInput.value; });
  searchClearBtn?.addEventListener('click', () => {
    searchInput.value = '';
    searchClearBtn.hidden = true;
    document.getElementById('search-results').innerHTML = '';
    document.getElementById('search-status').textContent = '';
    searchInput.focus();
  });

  document.getElementById('search-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const q = searchInput.value.trim();
    if (!q) return;
    const out = document.getElementById('search-results');
    const status = document.getElementById('search-status');
    out.innerHTML = `<div class="muted small">Searching YouTube Music...</div>`;
    status.textContent = '';
    try {
      const items = await searchSongs(q, state.searchType === 'video' ? 'videos' : 'song');
      status.textContent = `${items.length} results for "${q}"`;
      out.innerHTML = items.length ? items.map((t, i) => `
        <div class="track-row" data-sr="${i}">
          ${imgWithFallback(t.thumbnail, t.rawThumbnail, t.title)}
          <div class="track-info"><div class="track-title">${esc(t.title)}</div><div class="track-sub">${esc(t.artist || '')}${t.duration ? ' • ' + fmtTime(t.duration) : ''}</div></div>
          <button type="button" class="icon-btn" data-sr-dl="${i}" aria-label="Download">${DL_SVG}</button>
        </div>`).join('') : `<div class="muted small">No results found.</div>`;
      out.querySelectorAll('[data-sr-dl]').forEach(btn => btn.addEventListener('click', (ev) => {
        ev.stopPropagation();
        downloadTrackWeb(items[Number(btn.dataset.srDl)]);
      }));
      out.querySelectorAll('[data-sr]').forEach(row => row.addEventListener('click', () => {
        const i = Number(row.dataset.sr);
        if (state.searchType === 'video') { openVideoId(items[i].id); navigate('video'); }
        else playTrack(items[i], items, i);
      }));
    } catch (err) {
      status.textContent = `Search failed: ${err.message}`;
      out.innerHTML = '';
    }
  });

  document.getElementById('video-search-form')?.addEventListener('submit', (e) => {
    e.preventDefault();
    searchVideo(document.getElementById('video-search-input').value.trim());
  });
  document.getElementById('video-open-yt-btn')?.addEventListener('click', () => {
    const id = currentVideoId || state.currentTrack?.id;
    if (id && !id.startsWith('itunes_')) window.open(`https://www.youtube.com/watch?v=${id}`, '_blank', 'noopener');
  });

  // Playlists & Liked
  const createPlaylistPrompt = () => {
    const name = prompt('New playlist name:');
    if (name && name.trim()) savePlaylist(name.trim(), []);
  };
  document.getElementById('new-playlist-btn')?.addEventListener('click', createPlaylistPrompt);
  document.getElementById('new-playlist-lib-btn')?.addEventListener('click', createPlaylistPrompt);
  document.getElementById('open-liked-card')?.addEventListener('click', () => {
    if (state.liked.length) openPlaylistDetail({ name: 'Liked Music', tracks: state.liked });
    else toast('Tap the heart icon on any song to like it.');
  });
  document.getElementById('pl-detail-close')?.addEventListener('click', () => { document.getElementById('library-playlist-detail').hidden = true; });
  document.getElementById('home-refresh-btn')?.addEventListener('click', () => {
    const activeChip = document.querySelector('#home-chips .mood-chip.active');
    loadHomeFeed(activeChip?.dataset.chipQuery || 'top viral hits india global');
  });

  // Mini Player + Swipe Left/Right to skip
  const miniEl = document.getElementById('mini-player');
  let touchX0 = null;
  miniEl?.addEventListener('touchstart', (e) => { touchX0 = e.touches[0].clientX; }, { passive: true });
  miniEl?.addEventListener('touchend', (e) => {
    if (touchX0 === null) return;
    const dx = e.changedTouches[0].clientX - touchX0;
    touchX0 = null;
    if (dx < -60) playNext();
    else if (dx > 60) playPrev();
  }, { passive: true });

  document.getElementById('mini-expand-area')?.addEventListener('click', () => {
    document.getElementById('player-sheet').hidden = false;
    startWaveLoop();
  });
  document.getElementById('player-close-btn')?.addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; });
  document.getElementById('mini-play-btn')?.addEventListener('click', togglePlayback);
  document.getElementById('np-play')?.addEventListener('click', togglePlayback);
  document.getElementById('np-next')?.addEventListener('click', playNext);
  document.getElementById('np-prev')?.addEventListener('click', playPrev);
  document.getElementById('np-shuffle')?.addEventListener('click', () => { state.isShuffle = !state.isShuffle; updatePlayerUi(); renderQueueOverlay(); });
  document.getElementById('np-repeat')?.addEventListener('click', () => {
    state.repeatMode = state.repeatMode === 'none' ? 'all' : (state.repeatMode === 'all' ? 'one' : 'none');
    toast(`Repeat: ${state.repeatMode}`);
    updatePlayerUi(); renderQueueOverlay();
  });
  document.getElementById('q-shuffle-btn')?.addEventListener('click', () => { state.isShuffle = !state.isShuffle; updatePlayerUi(); renderQueueOverlay(); });
  document.getElementById('q-repeat-btn')?.addEventListener('click', () => {
    state.repeatMode = state.repeatMode === 'none' ? 'all' : (state.repeatMode === 'all' ? 'one' : 'none');
    updatePlayerUi(); renderQueueOverlay();
  });
  document.getElementById('q-clear-btn')?.addEventListener('click', () => {
    state.queue = state.currentTrack ? [state.currentTrack] : [];
    state.queueIndex = state.currentTrack ? 0 : -1;
    renderQueueOverlay();
    toast('Queue cleared');
  });

  const toggleLikeCurrent = () => {
    const t = state.currentTrack;
    if (!t) return;
    const i = state.liked.findIndex(x => x.id === t.id);
    if (i >= 0) { state.liked.splice(i, 1); toast('Removed from Liked'); }
    else { state.liked.unshift(t); toast('Added to Liked Music'); }
    saveJson(STORAGE_KEYS.liked, state.liked);
    updatePlayerUi();
  };
  document.getElementById('player-like-btn')?.addEventListener('click', toggleLikeCurrent);
  document.getElementById('mini-like-btn')?.addEventListener('click', toggleLikeCurrent);
  document.getElementById('player-more-btn')?.addEventListener('click', () => { syncSettingsUi(); document.getElementById('settings-modal').hidden = false; });

  document.getElementById('np-seek')?.addEventListener('input', (e) => {
    const pct = Number(e.target.value) / 100;
    const dur = getDurationSec();
    if (dur > 0) {
      if (activeEngine === 'yt' && ytPlayer?.seekTo) ytPlayer.seekTo(pct * dur, true);
      else audio.currentTime = pct * dur;
      document.getElementById('np-cur').textContent = fmtTime(pct * dur);
    }
    renderSeekVisual();
  });
  audio.addEventListener('timeupdate', () => onPlaybackTick(audio.currentTime, audio.duration));
  audio.addEventListener('play', () => { updatePlayerUi(); startWaveLoop(); });
  audio.addEventListener('pause', updatePlayerUi);
  audio.addEventListener('ended', playNext);

  document.getElementById('np-to-video')?.addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; navigate('video'); });
  document.getElementById('np-to-ai')?.addEventListener('click', () => { document.getElementById('player-sheet').hidden = true; navigate('ai'); });
  document.getElementById('np-voice-btn')?.addEventListener('click', singleMic);
  document.getElementById('np-upnext-strip')?.addEventListener('click', () => setPlayerOverlay('queue'));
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
  document.getElementById('np-to-queue')?.addEventListener('click', () => setPlayerOverlay('queue'));
  document.getElementById('np-to-lyrics')?.addEventListener('click', () => setPlayerOverlay('lyrics'));
  document.getElementById('np-lyrics-refresh-btn')?.addEventListener('click', () => loadAndRenderPlayerLyrics(true));
  document.getElementById('np-lyrics-translate-btn')?.addEventListener('click', () => {
    document.getElementById('player-sheet').hidden = true;
    navigate('ai');
    document.querySelector('[data-ai-tab="lyrics"]')?.click();
    syncLyricsNowBanner();
  });

  // AI Tabs & Actions
  document.querySelectorAll('.ai-tab').forEach(tab => tab.addEventListener('click', () => {
    document.querySelectorAll('.ai-tab').forEach(t => t.classList.toggle('active', t === tab));
    document.querySelectorAll('.ai-panel').forEach(p => p.classList.toggle('active', p.id === `ai-panel-${tab.dataset.aiTab}`));
  }));
  document.getElementById('ai-chat-send')?.addEventListener('click', () => {
    const inp = document.getElementById('ai-chat-input');
    const v = inp.value; inp.value = ''; handleChat(v);
  });
  document.getElementById('ai-chat-input')?.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { const v = e.target.value; e.target.value = ''; handleChat(v); }
  });
  document.getElementById('ai-mic-btn')?.addEventListener('click', singleMic);
  document.getElementById('wake-toggle-btn')?.addEventListener('click', () => {
    state.aiConfig.wakeEnabled = !state.aiConfig.wakeEnabled;
    saveJson(STORAGE_KEYS.ai, state.aiConfig);
    syncSettingsUi();
    if (state.aiConfig.wakeEnabled) startWakeWord();
    else if (wakeRec) { try { wakeRec.stop(); } catch {} wakeRec = null; }
  });
  document.getElementById('tts-toggle-btn')?.addEventListener('click', () => {
    state.aiConfig.voiceReplies = !state.aiConfig.voiceReplies;
    saveJson(STORAGE_KEYS.ai, state.aiConfig);
    syncSettingsUi();
  });

  document.getElementById('ai-pl-gen')?.addEventListener('click', async () => {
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
      out.querySelector('#ai-pl-save-now')?.addEventListener('click', async () => {
        const res = [];
        for (const t of p.tracks) { const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []); if (h[0]) res.push(h[0]); }
        if (res.length) savePlaylist(p.title, res);
      });
      out.querySelectorAll('[data-gp]').forEach(r => r.addEventListener('click', async () => {
        const t = p.tracks[Number(r.dataset.gp)];
        const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
        if (h[0]) playTrack(h[0], [h[0]], 0);
      }));
    } catch (e) { out.innerHTML = `<div class="muted small">Error: ${esc(e.message)}</div>`; }
  });

  document.getElementById('ai-lyrics-fetch-btn')?.addEventListener('click', async () => {
    const title = document.getElementById('ai-lyrics-title').value.trim() || state.currentTrack?.title || '';
    const artist = document.getElementById('ai-lyrics-artist').value.trim() || state.currentTrack?.artist || '';
    const prov = document.getElementById('lyrics-provider').value;
    document.getElementById('lyrics-sync-status').textContent = 'Fetching...';
    const data = await fetchLyricsData(title, artist, prov, state.currentTrack?.duration);
    document.getElementById('ai-lyrics-body').value = data.plain;
    document.getElementById('lyrics-sync-status').textContent = data.provider ? `Provider: ${data.provider}${data.lines.length ? ` (${data.lines.length} synced lines)` : ' (plain)'}` : 'No lyrics found';
  });

  document.querySelectorAll('[data-lyrics-mode]').forEach(btn => btn.addEventListener('click', async () => {
    const mode = btn.dataset.lyricsMode;
    const title = document.getElementById('ai-lyrics-title').value.trim() || state.currentTrack?.title || '';
    const artist = document.getElementById('ai-lyrics-artist').value.trim() || state.currentTrack?.artist || '';
    const out = document.getElementById('ai-lyrics-result');
    out.innerHTML = `<div class="muted small">Fetching &amp; analyzing lyrics...</div>`;
    let body = document.getElementById('ai-lyrics-body').value.trim();
    if (!body) {
      const data = await fetchLyricsData(title, artist, document.getElementById('lyrics-provider').value, state.currentTrack?.duration);
      body = data.plain;
      document.getElementById('ai-lyrics-body').value = body;
      document.getElementById('lyrics-sync-status').textContent = `Provider: ${data.provider || 'none'}`;
    }
    if (!body) { out.innerHTML = `<div class="muted small">No lyrics found — paste lyrics above.</div>`; return; }
    try {
      const lang = state.aiConfig.translateLanguage || 'English';
      const raw = await callAi([
        { role: 'system', content: `You are a lyrics expert. Mode: ${mode}. Translate to ${lang} if requested. Reply plain readable text.` },
        { role: 'user', content: `Song: ${title} by ${artist}\n\n${body.slice(0, 5000)}` }
      ], 0.45);
      out.innerHTML = `<div class="glass-card"><pre class="lyric-plain">${esc(raw)}</pre></div>`;
    } catch (e) { out.innerHTML = `<div class="muted small">Error: ${esc(e.message)}</div>`; }
  }));

  document.getElementById('ai-dj-run')?.addEventListener('click', async () => {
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

  // Settings modal & controls
  document.getElementById('open-settings-btn')?.addEventListener('click', () => { syncSettingsUi(); document.getElementById('settings-modal').hidden = false; });
  document.getElementById('settings-close-btn')?.addEventListener('click', () => { document.getElementById('settings-modal').hidden = true; });
  document.getElementById('open-notif-btn')?.addEventListener('click', () => toast('OpenTune Web v12 — Android UI, Wavy Seekbar & Synced Lyrics!'));
  document.getElementById('spotify-import-open-btn')?.addEventListener('click', () => { syncSettingsUi(); document.getElementById('settings-modal').hidden = false; });
  document.getElementById('spotify-import-library-btn')?.addEventListener('click', () => { syncSettingsUi(); document.getElementById('settings-modal').hidden = false; });

  // Settings search filter
  document.getElementById('settings-search-input')?.addEventListener('input', (e) => {
    const q = e.target.value.trim().toLowerCase();
    document.querySelectorAll('#settings-groups-wrap [data-sgroup]').forEach(el => {
      el.hidden = Boolean(q && !el.textContent.toLowerCase().includes(q));
    });
  });

  // Appearance settings listeners
  document.getElementById('set-theme')?.addEventListener('change', (e) => {
    state.prefs.theme = e.target.value; localStorage.setItem(STORAGE_KEYS.theme, e.target.value); applyPreferences();
  });
  document.getElementById('set-player-bg')?.addEventListener('change', (e) => {
    state.prefs.playerBg = e.target.value; localStorage.setItem(STORAGE_KEYS.playerBg, e.target.value); applyPreferences();
  });
  document.querySelectorAll('#set-player-style-grid .style-option').forEach(btn => {
    btn.addEventListener('click', () => {
      state.prefs.playerStyle = btn.dataset.pstyle;
      localStorage.setItem(STORAGE_KEYS.playerStyle, state.prefs.playerStyle);
      document.querySelectorAll('#set-player-style-grid .style-option').forEach(b => b.classList.toggle('active', b === btn));
      applyPreferences(); updatePlayerUi();
    });
  });
  document.querySelectorAll('#set-slider-style-grid .style-option').forEach(btn => {
    btn.addEventListener('click', () => {
      state.prefs.sliderStyle = btn.dataset.sstyle;
      localStorage.setItem(STORAGE_KEYS.sliderStyle, state.prefs.sliderStyle);
      document.querySelectorAll('#set-slider-style-grid .style-option').forEach(b => b.classList.toggle('active', b === btn));
      applyPreferences();
    });
  });
  document.getElementById('set-corner-radius')?.addEventListener('input', (e) => {
    state.prefs.cornerRadius = Number(e.target.value);
    localStorage.setItem(STORAGE_KEYS.cornerRadius, String(state.prefs.cornerRadius));
    document.getElementById('set-radius-val').textContent = String(state.prefs.cornerRadius);
    applyPreferences();
  });
  document.getElementById('set-cover-anim')?.addEventListener('change', (e) => {
    state.prefs.coverAnim = e.target.checked; localStorage.setItem(STORAGE_KEYS.coverAnim, e.target.checked ? '1' : '0'); applyPreferences();
  });
  document.getElementById('set-liquid-glass')?.addEventListener('change', (e) => {
    state.prefs.liquidGlass = e.target.checked; localStorage.setItem(STORAGE_KEYS.liquidGlass, e.target.checked ? '1' : '0'); applyPreferences();
  });
  document.getElementById('set-speed')?.addEventListener('change', (e) => {
    state.prefs.speed = Number(e.target.value) || 1;
    localStorage.setItem(STORAGE_KEYS.speed, String(state.prefs.speed));
    applyPreferences();
    toast(`Speed: ${state.prefs.speed}x`);
  });
  document.getElementById('set-lyrics-provider')?.addEventListener('change', (e) => {
    state.prefs.lyricsProvider = e.target.value; localStorage.setItem(STORAGE_KEYS.lyricsProvider, e.target.value);
    toast(`Lyrics provider: ${e.target.value}`);
  });
  document.getElementById('set-lyrics-offset')?.addEventListener('input', (e) => {
    state.prefs.lyricsOffset = Number(e.target.value) || 0;
    localStorage.setItem(STORAGE_KEYS.lyricsOffset, String(state.prefs.lyricsOffset));
    document.getElementById('set-lyrics-offset-val').textContent = state.prefs.lyricsOffset.toFixed(1);
  });
  document.getElementById('set-pause-history')?.addEventListener('change', (e) => {
    state.prefs.pauseHistory = e.target.checked; localStorage.setItem(STORAGE_KEYS.pauseHistory, e.target.checked ? '1' : '0');
  });

  // AI settings
  document.getElementById('set-provider')?.addEventListener('change', (e) => {
    const p = e.target.value;
    document.getElementById('set-model').value = PROVIDERS[p]?.defaultModel || '';
    document.getElementById('set-key-wrap').hidden = p === 'pollinations';
    document.getElementById('set-endpoint-wrap').hidden = p !== 'custom';
  });
  document.getElementById('set-model-select')?.addEventListener('change', (e) => {
    if (e.target.value) document.getElementById('set-model').value = e.target.value;
  });
  document.getElementById('set-fetch-models')?.addEventListener('click', async () => {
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
  document.getElementById('set-save-ai')?.addEventListener('click', () => {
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
    toast('AI settings saved!');
  });
  document.getElementById('set-test-ai')?.addEventListener('click', async () => {
    const st = document.getElementById('set-status');
    st.textContent = 'Testing...';
    try {
      const r = await callAi([{ role: 'user', content: 'Reply with just: OK' }], 0);
      st.textContent = `Connected! Reply: ${r.slice(0, 40)}`;
    } catch (e) { st.textContent = `Failed: ${e.message}`; }
  });
  document.getElementById('set-mic')?.addEventListener('change', (e) => {
    localStorage.setItem(STORAGE_KEYS.micId, e.target.value || '');
    toast(`Mic: ${e.target.selectedOptions?.[0]?.textContent || 'Default'}`);
  });
  navigator.mediaDevices?.addEventListener?.('devicechange', refreshWebMics);
  document.getElementById('voice-close')?.addEventListener('click', () => { document.getElementById('voice-overlay').hidden = true; });

  // Account & Imports
  document.getElementById('set-account-save')?.addEventListener('click', () => {
    localStorage.setItem(STORAGE_KEYS.accountName, document.getElementById('set-account-name').value.trim());
    const cookie = document.getElementById('set-yt-cookie').value.trim();
    if (cookie) localStorage.setItem(STORAGE_KEYS.ytCookie, cookie);
    syncAccountUi(); toast('Account saved!');
  });
  document.getElementById('set-yt-sync-btn')?.addEventListener('click', async () => {
    const cookie = document.getElementById('set-yt-cookie').value.trim() || localStorage.getItem(STORAGE_KEYS.ytCookie) || '';
    toast('Syncing YouTube Music playlists...');
    try {
      const res = await fetch('./api/playlists', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ cookie }) });
      const data = await res.json();
      if (!data?.ok || !Array.isArray(data.playlists) || !data.playlists.length) {
        return toast(cookie ? 'No playlists returned — check cookie.' : 'Paste your YT Music cookie first.');
      }
      let added = 0;
      for (const pl of data.playlists.slice(0, 8)) {
        const plRes = await fetch('./api/playlists', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ playlistId: pl.id, cookie }) });
        const plData = await plRes.json();
        if (plData?.ok && plData.tracks?.length && !state.playlists.some(p => p.id === pl.id)) {
          state.playlists.push({ id: pl.id, name: plData.title || pl.title, tracks: plData.tracks.map(normalizeTrack) });
          added++;
        }
      }
      saveJson(STORAGE_KEYS.playlists, state.playlists);
      renderHome(); renderLibrary();
      toast(added ? `Synced ${added} playlists!` : 'Already up to date.');
    } catch (e) { toast(`Sync failed: ${e.message}`); }
  });
  document.getElementById('set-yt-pl-import-btn')?.addEventListener('click', async () => {
    const raw = document.getElementById('set-yt-pl-url').value.trim();
    const m = raw.match(/[?&]list=([^&]+)/);
    const plId = m ? m[1] : raw;
    if (!plId) return toast('Paste a YouTube Music playlist URL first.');
    toast('Importing YT Music playlist...');
    try {
      const cookie = localStorage.getItem(STORAGE_KEYS.ytCookie) || '';
      const res = await fetch('./api/playlists', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ playlistId: plId, cookie }) });
      const data = await res.json();
      if (!data?.ok || !data.tracks?.length) return toast('Could not load playlist tracks.');
      savePlaylist(data.title || 'YT Music Playlist', data.tracks);
      document.getElementById('settings-modal').hidden = true;
      navigate('library');
    } catch (e) { toast(`Import failed: ${e.message}`); }
  });
  document.getElementById('set-account-logout')?.addEventListener('click', () => {
    localStorage.removeItem(STORAGE_KEYS.accountName);
    localStorage.removeItem(STORAGE_KEYS.ytCookie);
    document.getElementById('set-account-name').value = '';
    document.getElementById('set-yt-cookie').value = '';
    syncAccountUi(); toast('Signed out');
  });
  document.getElementById('set-spotify-import-btn')?.addEventListener('click', () => {
    importSpotifyUrl(document.getElementById('set-spotify-url').value.trim());
  });

  // History & Backup
  document.getElementById('clear-history-btn')?.addEventListener('click', () => { state.recent = []; saveJson(STORAGE_KEYS.recent, state.recent); renderHistory(); toast('History cleared'); });
  document.getElementById('clear-all-data-btn')?.addEventListener('click', () => { state.recent = []; saveJson(STORAGE_KEYS.recent, state.recent); toast('History cleared'); });
  document.getElementById('backup-export-btn')?.addEventListener('click', () => {
    const data = { liked: state.liked, playlists: state.playlists, recent: state.recent, prefs: state.prefs };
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
      if (parsed.prefs && typeof parsed.prefs === 'object') {
        state.prefs = { ...state.prefs, ...parsed.prefs };
        applyPreferences();
      }
      renderHome(); renderLibrary();
      toast('Backup restored!');
    } catch { toast('Invalid backup file'); }
  });

  // Online/Offline indicator
  const updateNet = () => {
    const pill = document.getElementById('net-status-pill');
    const online = navigator.onLine !== false;
    if (pill) { pill.textContent = online ? 'Online' : 'Offline'; pill.classList.toggle('offline', !online); }
  };
  window.addEventListener('online', updateNet);
  window.addEventListener('offline', updateNet);
  updateNet();

  // iOS install banner
  const isIos = /iphone|ipad|ipod/i.test(navigator.userAgent);
  const isStandalone = window.navigator.standalone === true || window.matchMedia('(display-mode: standalone)').matches;
  if (isIos && !isStandalone && !localStorage.getItem(STORAGE_KEYS.installDismissed)) {
    document.getElementById('ios-install-banner').hidden = false;
  }
  document.getElementById('dismiss-install-btn')?.addEventListener('click', () => {
    localStorage.setItem(STORAGE_KEYS.installDismissed, '1');
    document.getElementById('ios-install-banner').hidden = true;
  });

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  }

  // Boot
  applyPreferences();
  syncSettingsUi();
  renderHome();
  loadHomeFeed('trending hindi english songs');
  renderChat();
  if (state.aiConfig.wakeEnabled) startWakeWord();
})();
