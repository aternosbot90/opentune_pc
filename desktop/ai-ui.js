/* global state, playTrack, showToast, navigateTo, renderQueue, renderNpQueue, updateQueueUI, saveLocalPlaylists, loadLocalPlaylists, renderPlaylistsView */
// OpenTune Desktop AI UI Controller
// Provides: AI Music Chat Assistant, Smart Playlist Generator, Lyrics Translator & Explainer,
// AI DJ Smart Queue, and AI Provider Settings.

(() => {
  const aiState = {
    activeTab: 'chat',
    messages: [],
    isSending: false,
    generatedPlaylist: null,
    resolvedPlaylistTracks: [],
    config: null,
    initialized: false
  };

  function esc(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function getHistorySample() {
    try {
      const raw = localStorage.getItem('opentune_history');
      const parsed = raw ? JSON.parse(raw) : [];
      return Array.isArray(parsed) ? parsed.slice(0, 10) : [];
    } catch {
      return [];
    }
  }

  function getListeningContext() {
    const s = typeof state !== 'undefined' ? state : {};
    return {
      currentTrack: s.currentTrack
        ? {
            id: s.currentTrack.id,
            title: s.currentTrack.title,
            artist: s.currentTrack.artist
          }
        : null,
      recentTracks: getHistorySample().map(t => ({
        title: t.title,
        artist: t.artist
      })),
      likedSample: Array.isArray(s.likedSongsData)
        ? s.likedSongsData.slice(0, 8).map(t => ({ title: t.title, artist: t.artist }))
        : []
    };
  }

  function getActiveLyricsText() {
    const s = typeof state !== 'undefined' ? state : {};
    if (s.rawLyricsText && s.rawLyricsText.trim()) {
      return s.rawLyricsText.replace(/\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]/g, '').trim();
    }
    if (Array.isArray(s.currentLyrics) && s.currentLyrics.length > 0) {
      return s.currentLyrics.map(l => l.text || '').filter(Boolean).join('\n').trim();
    }
    return '';
  }

  async function resolveTrackOnYtMusic(suggestion) {
    const q = `${suggestion.title} ${suggestion.artist || ''}`.trim();
    try {
      // Check 'all' (YouTube Music Top Result + Songs) first so movie/character queries match Top Result songs (e.g. FA9LA)
      const resAll = await window.api.search(q, 'all').catch(() => null);
      const allSongs = Array.isArray(resAll?.songs) ? resAll.songs : (Array.isArray(resAll) ? resAll : (Array.isArray(resAll?.items) ? resAll.items : []));
      const topHit = allSongs.find(it => it && (it.id || it.videoId) && it.type !== 'artist');
      if (topHit) {
        return {
          ...topHit,
          id: topHit.id || topHit.videoId,
          aiReason: suggestion.reason || ''
        };
      }
      const res = await window.api.search(q, 'song');
      const items = Array.isArray(res) ? res : (Array.isArray(res?.items) ? res.items : []);
      if (items.length > 0) {
        const hit = items[0];
        return {
          ...hit,
          aiReason: suggestion.reason || ''
        };
      }
    } catch (err) {
      console.warn('[AI-UI] Search resolve failed for:', q, err.message);
    }
    return null;
  }

  async function resolveTracksBatch(suggestions, onProgress = null) {
    const resolved = [];
    for (let i = 0; i < suggestions.length; i++) {
      const item = await resolveTrackOnYtMusic(suggestions[i]);
      if (item) resolved.push(item);
      if (onProgress) onProgress(i + 1, suggestions.length, resolved.length);
    }
    return resolved;
  }

  function refreshQueueViews() {
    try {
      if (typeof renderNpQueue === 'function') renderNpQueue();
      if (typeof renderQueue === 'function') renderQueue();
      if (typeof updateQueueUI === 'function') updateQueueUI();
    } catch {
      // ignore optional renderer helpers
    }
  }

  function saveTracksAsLocalPlaylist(title, tracks, description = '') {
    try {
      const key = 'opentune_local_playlists';
      const raw = localStorage.getItem(key);
      const list = raw ? JSON.parse(raw) : [];
      const arr = Array.isArray(list) ? list : [];
      const newPl = {
        id: `ai_pl_${Date.now()}`,
        name: title || 'AI Curated Playlist',
        title: title || 'AI Curated Playlist',
        description: description || 'Created with OpenTune AI',
        tracks: tracks.map(t => ({
          id: t.id,
          title: t.title,
          artist: t.artist || '',
          album: t.album || '',
          duration: t.duration || '',
          thumbnail: t.thumbnail || ''
        })),
        createdAt: Date.now(),
        isAiGenerated: true
      };
      arr.unshift(newPl);
      localStorage.setItem(key, JSON.stringify(arr));
      if (typeof window.dispatchEvent === 'function') {
        window.dispatchEvent(new CustomEvent('opentune-playlists-updated'));
      }
      if (typeof renderPlaylistsView === 'function') {
        try { renderPlaylistsView(); } catch {}
      }
      if (typeof showToast === 'function') {
        showToast(`Saved "${newPl.name}" (${newPl.tracks.length} songs) to Playlists!`, 'success');
      }
      return newPl;
    } catch (err) {
      if (typeof showToast === 'function') showToast(`Could not save playlist: ${err.message}`, 'error');
      return null;
    }
  }

  function appendTracksToQueue(tracks, playNext = true) {
    if (typeof state === 'undefined' || !Array.isArray(tracks) || tracks.length === 0) return;
    if (!Array.isArray(state.queue)) state.queue = [];
    const existingIds = new Set(state.queue.map(t => t?.id).filter(Boolean));
    const fresh = tracks.filter(t => t && t.id && !existingIds.has(t.id));
    if (fresh.length === 0) {
      if (typeof showToast === 'function') showToast('All suggested tracks are already in your queue.', 'info');
      return;
    }
    if (playNext && state.queueIndex >= 0) {
      state.queue.splice(state.queueIndex + 1, 0, ...fresh);
    } else {
      state.queue.push(...fresh);
    }
    refreshQueueViews();
    if (typeof showToast === 'function') {
      showToast(`AI DJ queued ${fresh.length} track${fresh.length === 1 ? '' : 's'}!`, 'success');
    }
  }

  function updateProviderBadge() {
    const badge = document.getElementById('ai-provider-badge');
    if (!badge || !aiState.config) return;
    const p = (aiState.config.providers || []).find(x => x.id === aiState.config.provider);
    const label = p ? (p.id === 'pollinations' ? 'Free Cloud • No Key' : `${p.id.toUpperCase()} • ${aiState.config.model}`) : 'Free Cloud';
    badge.textContent = label;
  }

  function switchAiTab(tabName) {
    aiState.activeTab = tabName;
    document.querySelectorAll('.ai-tab-btn').forEach(btn => {
      btn.classList.toggle('active', btn.dataset.aiTab === tabName);
    });
    document.querySelectorAll('.ai-tab-panel').forEach(panel => {
      panel.classList.toggle('active', panel.id === `ai-panel-${tabName}`);
    });
    if (tabName === 'lyrics') {
      updateLyricsContextBanner();
    } else if (tabName === 'dj') {
      updateDjContextBanner();
    }
  }

  function updateLyricsContextBanner() {
    const el = document.getElementById('ai-lyrics-track-banner');
    if (!el) return;
    const s = typeof state !== 'undefined' ? state : {};
    if (s.currentTrack?.title) {
      const hasLyrics = Boolean(getActiveLyricsText());
      el.innerHTML = `<strong>${esc(s.currentTrack.title)}</strong> <span>by ${esc(s.currentTrack.artist || 'Unknown')}</span>` +
        ` <span class="ai-pill-tag">${hasLyrics ? 'Lyrics Ready' : 'Will Fetch Lyrics'}</span>`;
    } else {
      el.innerHTML = '<span>Play any song to explain or translate its lyrics.</span>';
    }
  }

  function updateDjContextBanner() {
    const el = document.getElementById('ai-dj-track-banner');
    if (!el) return;
    const s = typeof state !== 'undefined' ? state : {};
    if (s.currentTrack?.title) {
      el.innerHTML = `Mixing from: <strong>${esc(s.currentTrack.title)}</strong> <span>by ${esc(s.currentTrack.artist || 'Unknown')}</span>`;
    } else {
      el.innerHTML = '<span>No track playing yet — pick a vibe below and AI DJ will build your set!</span>';
    }
  }

  // ---------------- CHAT ----------------
  function renderChatMessages() {
    const container = document.getElementById('ai-chat-messages');
    if (!container) return;

    if (aiState.messages.length === 0) {
      container.innerHTML = `
        <div class="ai-welcome-card">
          <div class="ai-welcome-title">What are you in the mood for?</div>
          <p class="ai-welcome-sub">Powered by free cloud AI — no API key or PC server required. Ask for songs, playlists, vibes, or music facts.</p>
          <div class="ai-chip-row">
            <button type="button" class="ai-prompt-chip" data-prompt="Late night rainy drive lo-fi &amp; chill R&amp;B">Late night rainy drive</button>
            <button type="button" class="ai-prompt-chip" data-prompt="High energy gym workout hip-hop &amp; phonk">Gym workout hype</button>
            <button type="button" class="ai-prompt-chip" data-prompt="Recommend 6 songs similar to what I am playing right now">Similar to Now Playing</button>
            <button type="button" class="ai-prompt-chip" data-prompt="Soulful Bollywood monsoon evening songs">Bollywood monsoon vibe</button>
            <button type="button" class="ai-prompt-chip" data-prompt="Calm acoustic indie songs for studying and focus">Acoustic focus</button>
          </div>
        </div>`;
      container.querySelectorAll('.ai-prompt-chip').forEach(chip => {
        chip.addEventListener('click', () => {
          const input = document.getElementById('ai-chat-input');
          if (input) input.value = chip.dataset.prompt;
          handleChatSend();
        });
      });
      return;
    }

    container.innerHTML = aiState.messages.map((m, idx) => {
      if (m.role === 'user') {
        return `<div class="ai-msg ai-msg-user"><div class="ai-msg-bubble">${esc(m.content)}</div></div>`;
      }
      const tracksHtml = Array.isArray(m.tracks) && m.tracks.length > 0
        ? `<div class="ai-track-cards">
            ${m.playlistTitle ? `<div class="ai-rec-header"><span>${esc(m.playlistTitle)}</span><button type="button" class="ai-mini-action" data-save-msg="${idx}">Save as Playlist</button></div>` : `<div class="ai-rec-header"><span>Suggested Tracks</span><button type="button" class="ai-mini-action" data-save-msg="${idx}">Save as Playlist</button></div>`}
            ${m.tracks.map((t, tIdx) => `
              <div class="ai-track-card">
                <div class="ai-track-info">
                  <div class="ai-track-title">${esc(t.title)}</div>
                  <div class="ai-track-artist">${esc(t.artist)}${t.reason ? ` • <span class="ai-track-reason">${esc(t.reason)}</span>` : ''}</div>
                </div>
                <div class="ai-track-btns">
                  <button type="button" class="ai-icon-pill" data-play-msg="${idx}" data-track-idx="${tIdx}" title="Play Now">Play</button>
                  <button type="button" class="ai-icon-pill subtle" data-queue-msg="${idx}" data-track-idx="${tIdx}" title="Add to Queue">+ Queue</button>
                </div>
              </div>`).join('')}
          </div>`
        : '';

      const meta = m.provider ? `<div class="ai-msg-meta">${esc(m.provider)} • ${esc(m.model || '')}</div>` : '';
      return `
        <div class="ai-msg ai-msg-assistant">
          <div class="ai-msg-bubble">
            <div class="ai-msg-text">${esc(m.content).replace(/\n/g, '<br>')}</div>
            ${tracksHtml}
            ${meta}
          </div>
        </div>`;
    }).join('');

    container.querySelectorAll('[data-play-msg]').forEach(btn => {
      btn.addEventListener('click', async () => {
        const msg = aiState.messages[Number(btn.dataset.playMsg)];
        const track = msg?.tracks?.[Number(btn.dataset.trackIdx)];
        if (!track) return;
        btn.disabled = true;
        btn.textContent = '...';
        const hit = await resolveTrackOnYtMusic(track);
        btn.disabled = false;
        btn.textContent = 'Play';
        if (hit && typeof playTrack === 'function') {
          playTrack(hit, [hit], 0);
        } else if (typeof showToast === 'function') {
          showToast(`Could not find "${track.title}" on YouTube Music.`, 'error');
        }
      });
    });

    container.querySelectorAll('[data-queue-msg]').forEach(btn => {
      btn.addEventListener('click', async () => {
        const msg = aiState.messages[Number(btn.dataset.queueMsg)];
        const track = msg?.tracks?.[Number(btn.dataset.trackIdx)];
        if (!track) return;
        btn.disabled = true;
        btn.textContent = '...';
        const hit = await resolveTrackOnYtMusic(track);
        btn.disabled = false;
        btn.textContent = '+ Queue';
        if (hit) appendTracksToQueue([hit], true);
      });
    });

    container.querySelectorAll('[data-save-msg]').forEach(btn => {
      btn.addEventListener('click', async () => {
        const msg = aiState.messages[Number(btn.dataset.saveMsg)];
        if (!msg?.tracks?.length) return;
        btn.disabled = true;
        btn.textContent = 'Resolving...';
        const hits = await resolveTracksBatch(msg.tracks);
        btn.disabled = false;
        btn.textContent = 'Save as Playlist';
        if (hits.length > 0) {
          saveTracksAsLocalPlaylist(msg.playlistTitle || 'OpenTune AI Mix', hits, msg.content.slice(0, 120));
        }
      });
    });

    container.scrollTop = container.scrollHeight;
  }

  // ---------------- VOICE & APP CONTROL ENGINE ----------------
  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  let wakeRecognition = null;
  let activeMicRecognition = null;
  let wakeWordActive = false;
  let voiceRepliesEnabled = true;
  let awaitCommandUntil = 0;

  let floatingOverlayTimer = null;
  function showFloatingVoice(title, text, autoHideMs = 0) {
    const ov = document.getElementById('ai-floating-voice-overlay');
    const tEl = document.getElementById('ai-floating-voice-title');
    const mEl = document.getElementById('ai-floating-voice-text');
    if (!ov) return;
    if (floatingOverlayTimer) {
      clearTimeout(floatingOverlayTimer);
      floatingOverlayTimer = null;
    }
    if (tEl) tEl.textContent = title || 'OpenTune AI • Listening...';
    if (mEl) mEl.textContent = text || "I'm listening...";
    ov.hidden = false;
    if (autoHideMs > 0) {
      floatingOverlayTimer = setTimeout(() => { ov.hidden = true; }, autoHideMs);
    }
  }

  function hideFloatingVoice() {
    const ov = document.getElementById('ai-floating-voice-overlay');
    if (ov) ov.hidden = true;
    if (floatingOverlayTimer) {
      clearTimeout(floatingOverlayTimer);
      floatingOverlayTimer = null;
    }
  }

  function setVoiceStatus(text, autoHideMs = 0) {
    const el = document.getElementById('ai-voice-status');
    if (!el) return;
    if (!text) {
      el.hidden = true;
      el.textContent = '';
      return;
    }
    el.hidden = false;
    el.textContent = text;
    if (autoHideMs > 0) {
      setTimeout(() => {
        if (el.textContent === text) {
          el.hidden = true;
          el.textContent = '';
        }
      }, autoHideMs);
    }
  }

  function getAudioEl() {
    return document.getElementById('audio-player');
  }

  let savedPreDuckVolume = null;
  let duckRestoreTimer = null;

  function duckMusicVolume(durationMs = 0) {
    const audio = getAudioEl();
    if (!audio) return;
    if (savedPreDuckVolume === null) {
      savedPreDuckVolume = audio.volume;
    }
    audio.volume = Math.min(savedPreDuckVolume, Math.max(0.05, savedPreDuckVolume * 0.22));
    if (duckRestoreTimer) clearTimeout(duckRestoreTimer);
    if (durationMs > 0) {
      duckRestoreTimer = setTimeout(restoreMusicVolume, durationMs);
    }
  }

  function restoreMusicVolume() {
    if (duckRestoreTimer) {
      clearTimeout(duckRestoreTimer);
      duckRestoreTimer = null;
    }
    const audio = getAudioEl();
    if (audio && savedPreDuckVolume !== null) {
      audio.volume = savedPreDuckVolume;
    }
    savedPreDuckVolume = null;
  }

  function speakText(text) {
    if (!voiceRepliesEnabled || !('speechSynthesis' in window) || !text) return;
    try {
      window.speechSynthesis.cancel();
      const utter = new SpeechSynthesisUtterance(String(text).slice(0, 260));
      utter.rate = 1.05;
      utter.pitch = 1.0;
      duckMusicVolume(8000);
      utter.onend = () => restoreMusicVolume();
      utter.onerror = () => restoreMusicVolume();
      window.speechSynthesis.speak(utter);
    } catch {
      restoreMusicVolume();
    }
  }

  function getSavedLocalPlaylists() {
    try {
      const raw = localStorage.getItem('opentune_local_playlists');
      const arr = raw ? JSON.parse(raw) : [];
      return Array.isArray(arr) ? arr : [];
    } catch {
      return [];
    }
  }

  async function executeAppAction(action) {
    if (!action || typeof action !== 'object') return null;
    const type = String(action.type || '').toLowerCase();
    const audio = getAudioEl();

    if (type === 'pause') {
      audio?.pause();
      return 'Paused playback.';
    }
    if (type === 'resume') {
      await audio?.play().catch(() => {});
      return 'Resumed playback.';
    }
    if (type === 'next') {
      document.getElementById('btn-next')?.click();
      return 'Skipped to the next song.';
    }
    if (type === 'previous') {
      document.getElementById('btn-prev')?.click();
      return 'Went back to the previous song.';
    }
    if (type === 'toggle_mute') {
      if (audio) {
        audio.muted = !audio.muted;
        return audio.muted ? 'Muted.' : 'Unmuted.';
      }
      return null;
    }
    if (type === 'set_volume' && Number.isFinite(Number(action.value))) {
      const v = Math.min(100, Math.max(0, Number(action.value)));
      if (audio) {
        audio.volume = v / 100;
        audio.muted = false;
      }
      return `Volume set to ${v}%.`;
    }
    if (type === 'toggle_shuffle') {
      document.getElementById('btn-shuffle')?.click();
      return 'Toggled shuffle.';
    }
    if (type === 'like_current') {
      document.getElementById('player-like-btn')?.click();
      return 'Liked the current song.';
    }
    if (type === 'navigate' && action.view) {
      const view = String(action.view).toLowerCase();
      if (view === 'lyrics') {
        document.getElementById('header-lyrics-btn')?.click();
        return 'Opened lyrics.';
      }
      if (view === 'queue') {
        document.getElementById('header-queue-btn')?.click();
        return 'Opened the queue.';
      }
      if (typeof navigateTo === 'function') {
        navigateTo(view);
        return `Opened ${view}.`;
      }
    }
    if (type === 'play_playlist' && action.name) {
      const query = String(action.name).toLowerCase().trim();
      const playlists = getSavedLocalPlaylists();
      const match = playlists.find(p => String(p.name || p.title || '').toLowerCase().includes(query));
      if (match && Array.isArray(match.tracks) && match.tracks.length > 0 && typeof playTrack === 'function') {
        playTrack(match.tracks[0], match.tracks, 0);
        return `Playing playlist "${match.name || match.title}" (${match.tracks.length} songs).`;
      }
      // Fallback: search YouTube Music for a matching song/mix
      const res = await window.api.search(action.name, 'song').catch(() => null);
      const hits = Array.isArray(res) ? res : (Array.isArray(res?.items) ? res.items : []);
      if (hits.length > 0 && typeof playTrack === 'function') {
        playTrack(hits[0], hits.slice(0, 15), 0);
        return `Playing "${action.name}" mix starting with ${hits[0].title}.`;
      }
      return `Couldn't find a playlist named "${action.name}".`;
    }
    if (type === 'play_song' && action.query) {
      const nq = String(action.query).toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
      let cached = [];
      try {
        if (typeof window.api?.getCachedTracks === 'function') {
          cached = (await window.api.getCachedTracks()) || [];
        }
      } catch {}
      if (cached.length > 0 && nq) {
        const qWords = nq.split(' ').filter(w => w.length >= 2);
        let best = null;
        let bestScore = 0;
        for (const t of cached) {
          const nt = String(t.title || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
          const na = String(t.artist || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
          const full = `${nt} ${na}`.trim();
          let s = 0;
          if (nt === nq) s = 100;
          else if (nt.startsWith(nq)) s = 92;
          else if (full.includes(nq)) s = 84;
          else if (qWords.length) {
            const hits = qWords.filter(w => full.includes(w)).length;
            s = Math.round((hits / qWords.length) * 76);
          }
          if (s > bestScore) { bestScore = s; best = t; }
        }
        if (best && (navigator.onLine === false ? bestScore >= 48 : bestScore >= 76)) {
          const idx = Math.max(0, cached.findIndex(t => t.id === best.id));
          if (typeof playTrack === 'function') playTrack(best, cached, idx);
          return `Playing "${best.title}"${best.artist ? ` by ${best.artist}` : ''} from offline cache.`;
        }
      }
      if (navigator.onLine === false) {
        return `"${action.query}" is not downloaded offline. Download it first or connect to the internet.`;
      }
      const rawQ = String(action.query || '').trim();
      const wantsNext = /\b(?:next|up next|in queue|to queue|in the queue)\b/i.test(rawQ);
      const wantsShuffle = /\b(?:in shuffle|shuffled|on shuffle|with shuffle|shuffle)\b/i.test(rawQ);
      const cleanQ = rawQ
        .replace(/\b(?:up\s+next|next\s+in\s+shuffle|in\s+shuffle|on\s+shuffle|with\s+shuffle|shuffled|shuffle|in\s+the\s+queue|in\s+queue|to\s+queue|next)\b/gi, ' ')
        .replace(/^(?:the|some|a|an)\s+/i, '')
        .replace(/\s+/g, ' ')
        .trim() || rawQ;
      const wantsCollection = /\b(?:movie|film|soundtrack|ost|album|songs|gaane|jukebox|playlist|mix)\b/i.test(cleanQ);

      if (wantsCollection) {
        const resAll = await window.api.search(cleanQ, 'all').catch(() => null);
        let list = Array.isArray(resAll?.songs) ? resAll.songs.slice(0, 15) : [];
        if (!list.length) {
          const resSong = await window.api.search(cleanQ, 'song').catch(() => null);
          list = Array.isArray(resSong) ? resSong.slice(0, 15) : (Array.isArray(resSong?.items) ? resSong.items.slice(0, 15) : []);
        }
        if (list.length > 0) {
          if (wantsShuffle) {
            list = [...list];
            for (let i = list.length - 1; i > 0; i--) {
              const j = Math.floor(Math.random() * (i + 1));
              [list[i], list[j]] = [list[j], list[i]];
            }
          }
          if (wantsNext && typeof state !== 'undefined' && Array.isArray(state?.queue) && state.queue.length > 0 && state.queueIndex >= 0) {
            state.queue.splice(state.queueIndex + 1, 0, ...list);
            if (typeof rebuildShuffleBag === 'function') rebuildShuffleBag(state.queueIndex);
            if (typeof renderQueue === 'function') renderQueue();
            if (wantsShuffle && !state.isShuffle) document.getElementById('btn-shuffle')?.click();
            return `Queued ${list.length} songs for "${cleanQ}" next${wantsShuffle ? ' (shuffled)' : ''}.`;
          }
          if (typeof playTrack === 'function') {
            playTrack(list[0], list, 0);
            if (wantsShuffle && typeof state !== 'undefined' && !state.isShuffle) {
              document.getElementById('btn-shuffle')?.click();
            }
            return `Playing "${list[0].title}" and ${Math.max(0, list.length - 1)} more songs for "${cleanQ}"${wantsShuffle ? ' (shuffled)' : ''}.`;
          }
        }
      }

      const hit = await resolveTrackOnYtMusic({ title: cleanQ, artist: '' });
      if (hit) {
        if (wantsNext && typeof state !== 'undefined' && Array.isArray(state?.queue) && state.queue.length > 0 && state.queueIndex >= 0) {
          state.queue.splice(state.queueIndex + 1, 0, hit);
          if (typeof rebuildShuffleBag === 'function') rebuildShuffleBag(state.queueIndex);
          if (typeof renderQueue === 'function') renderQueue();
          return `Queued "${hit.title}" next.`;
        }
        if (typeof playTrack === 'function') {
          playTrack(hit, [hit], 0);
          if (wantsShuffle && typeof state !== 'undefined' && !state.isShuffle) {
            document.getElementById('btn-shuffle')?.click();
          }
          return `Playing "${hit.title}"${hit.artist ? ` by ${hit.artist}` : ''}.`;
        }
      }
      return `Couldn't find "${cleanQ}" on YouTube Music.`;
    }
    return null;
  }

  const AI_TYPO_MAP = {
    reusme: 'resume', resum: 'resume', resme: 'resume', rsum: 'resume', rezume: 'resume',
    paus: 'pause', paush: 'pause', puse: 'pause', paue: 'pause',
    plya: 'play', paly: 'play', plau: 'play',
    nxt: 'next', nex: 'next',
    previos: 'previous', previus: 'previous', privious: 'previous',
    shufle: 'shuffle', shuffel: 'shuffle', suffel: 'shuffle',
    repaet: 'repeat', repet: 'repeat',
    volum: 'volume', volme: 'volume', valume: 'volume',
    lyrcs: 'lyrics', lirics: 'lyrics',
    sng: 'song', sonng: 'song', trak: 'track', musci: 'music', msuic: 'music',
  };

  async function tryLocalCommand(rawText) {
    const t = String(rawText || '').trim().toLowerCase()
      .replace(/[.,!?]+$/g, '')
      .split(/\s+/)
      .map(w => AI_TYPO_MAP[w] || w)
      .join(' ')
      .replace(/^(?:please|pls|plz|can you|could you|would you|will you|hey|hi|ok|okay|just|bhai|yaar|bro|zara|ek baar)\s+/g, '')
      .replace(/\s+(?:please|pls|for me|right now|now|yaar|bhai|karo|kar do|kardo|lagao|laga do)$/g, '')
      .trim();
    if (!t) return null;

    if (/^(?:hi|hello|hey|heyy|hii|namaste|namaskar|salam|salaam|ram ram|sat sri akal|good morning|good afternoon|good evening|good night|yo|sup)$/.test(t)) {
      return "Hey! I'm OpenTune Mini, ready to DJ. Say a song, mood, or command!";
    }
    if (/^(?:what can you do|help|commands|how to use opentune|app features|features)$/.test(t)) {
      return 'I know all of OpenTune: play <song>, pause/next/volume/speed/shuffle/repeat, video mode, lyrics AI, or auto fix!';
    }
    if (/^(?:auto\s*fix|fix\s*(?:app|all|everything|audio|sound|playback|player|sync|home|video)|repair)$/.test(t)) {
      try {
        const a = getAudioEl();
        if (a && a.paused && a.src) a.play().catch(() => {});
        if (typeof loadHome === 'function') loadHome();
      } catch {}
      return 'Auto-Fix complete: refreshed audio state and home feed!';
    }
    if (/^(?:pause|stop|hold|wait|freeze|silence)(?:\s+(?:the|this|my|current))?(?:\s+(?:song|track|music|audio|playback|playing))?$/.test(t) ||
        /^(?:ruko|rok|rok do|band|band karo|gaana roko|gana roko|pause karo|stop karo|रुको|गाना रोको|बंद करो)$/.test(t)) return await executeAppAction({ type: 'pause' });
    if ((/^(?:resume|continue|unpause|start|play)(?:\s+(?:the|this|my|current))?(?:\s+(?:song|track|music|audio|playback|playing))?$/.test(t) && t !== 'play song' && t !== 'play track') ||
        /^(?:chalu|chalu karo|resume karo|gaana chalao|gana chalao|chalao|wapas chalao|चालू करो|गाना चलाओ)$/.test(t)) return await executeAppAction({ type: 'resume' });
    if (/^(?:play\s+|go\s+to\s+|switch\s+to\s+)?(?:the\s+)?(?:next|skip|change)(?:\s+(?:the|this))?(?:\s+(?:song|track|music|one))?$/.test(t) ||
        /^(?:agla|agla gaana|agla gana|next lagao|gaana badlo|gana badlo|badlo|अगला|अगला गाना|गाना बदलो)$/.test(t)) return await executeAppAction({ type: 'next' });
    if (/^(?:play\s+|go\s+to\s+|go\s+)?(?:the\s+)?(?:previous|prev|last|back)(?:\s+(?:the|this))?(?:\s+(?:song|track|music|one))?$/.test(t) ||
        /^(?:pichla|pichla gaana|pichla gana|peeche|wapas|पिछला|पिछला गाना)$/.test(t)) return await executeAppAction({ type: 'previous' });
    if (/^mute(?:\s+(?:the\s+)?(?:volume|audio|sound|music|song))?$|^(?:awaaz band|awaz band)$/.test(t)) return await executeAppAction({ type: 'toggle_mute' });
    if (/^(?:unmute|restore volume|sound on|audio on)(?:\s+(?:the\s+)?(?:volume|audio|sound|music|song))?$/.test(t)) {
      const audio = getAudioEl();
      if (audio) audio.muted = false;
      return 'Unmuted.';
    }
    if (/^(?:full volume|max volume|maximum volume|volume full|awaaz full)$/.test(t)) {
      return await executeAppAction({ type: 'set_volume', value: 100 });
    }
    if (/^(?:like|heart|love|favorite|favourite)(?:\s+(?:the|this|current))?(?:\s+(?:song|track))?$/.test(t)) return await executeAppAction({ type: 'like_current' });
    if (/^(?:turn\s+on\s+|enable\s+)?shuffle(?:\s+(?:the|this|my))?(?:\s+(?:playlist|queue|songs|music|on))?$|^mix\s+(?:it\s+up|the\s+queue|the\s+playlist)$/.test(t)) return await executeAppAction({ type: 'toggle_shuffle' });
    if (/^(?:volume\s+up|turn\s+(?:it\s+|the\s+volume\s+)?up|increase\s+(?:the\s+)?volume|louder|awaaz badhao|awaz badhao|tez karo|आवाज बढ़ाओ)$/.test(t)) {
      const audio = getAudioEl();
      const next = Math.min(100, Math.round(((audio?.volume ?? 0.8) * 100) + 15));
      return await executeAppAction({ type: 'set_volume', value: next });
    }
    if (/^(?:volume\s+down|turn\s+(?:it\s+|the\s+volume\s+)?down|decrease\s+(?:the\s+)?volume|quieter|softer|lower\s+(?:the\s+)?volume|awaaz kam karo|awaz kam karo|dheere karo|आवाज कम करो)$/.test(t)) {
      const audio = getAudioEl();
      const next = Math.max(0, Math.round(((audio?.volume ?? 0.8) * 100) - 15));
      return await executeAppAction({ type: 'set_volume', value: next });
    }
    if (/^(?:faster|speed up|increase speed)$/.test(t)) {
      const audio = getAudioEl();
      const next = Math.min(2.5, Number(((audio?.playbackRate || 1) + 0.15).toFixed(2)));
      if (audio) audio.playbackRate = next;
      return `Playback speed set to ${next}x.`;
    }
    if (/^(?:slower|slow down|decrease speed)$/.test(t)) {
      const audio = getAudioEl();
      const next = Math.max(0.5, Number(((audio?.playbackRate || 1) - 0.15).toFixed(2)));
      if (audio) audio.playbackRate = next;
      return `Playback speed set to ${next}x.`;
    }
    const volMatch = t.match(/^(?:set )?volume (?:to )?(\d{1,3})\s*%?$/);
    if (volMatch) return await executeAppAction({ type: 'set_volume', value: Number(volMatch[1]) });

    // Offline-ready seek, speed, restart, queue, repeat & info commands
    if (/^(restart|start over|play from start|beginning)$/.test(t)) {
      const audio = getAudioEl();
      if (audio) audio.currentTime = 0;
      return 'Restarted the current song.';
    }
    const fwdMatch = t.match(/^(?:skip |seek |jump )?(?:forward|ahead)\s+(\d+)(?:\s*s|\s*sec|\s*seconds)?$/);
    if (fwdMatch) {
      const audio = getAudioEl();
      const sec = Math.min(300, Number(fwdMatch[1]) || 15);
      if (audio) audio.currentTime = Math.min(audio.duration || audio.currentTime + sec, audio.currentTime + sec);
      return `Skipped forward ${sec} seconds.`;
    }
    const backMatch = t.match(/^(?:skip |seek |jump |go )?(?:back|backward|rewind)\s+(\d+)(?:\s*s|\s*sec|\s*seconds)?$/);
    if (backMatch) {
      const audio = getAudioEl();
      const sec = Math.min(300, Number(backMatch[1]) || 15);
      if (audio) audio.currentTime = Math.max(0, audio.currentTime - sec);
      return `Rewound ${sec} seconds.`;
    }
    const speedMatch = t.match(/^(?:set )?(?:speed|playback speed) (?:to )?(\d+(?:\.\d+)?)x?$/);
    if (speedMatch) {
      const audio = getAudioEl();
      const spd = Math.min(2.5, Math.max(0.5, Number(speedMatch[1]) || 1));
      if (audio) audio.playbackRate = spd;
      return `Playback speed set to ${spd}x.`;
    }
    if (/^(normal speed|reset speed|speed normal)$/.test(t)) {
      const audio = getAudioEl();
      if (audio) audio.playbackRate = 1;
      return 'Playback speed reset to 1x.';
    }
    if (/^(shuffle queue|mix queue)$/.test(t)) {
      document.getElementById('np-btn-shuffle-queue')?.click();
      return 'Shuffled the upcoming queue.';
    }
    if (/^(clear queue|empty queue)$/.test(t)) {
      if (typeof state !== 'undefined' && Array.isArray(state.queue)) {
        const cur = state.queue[state.queueIndex];
        state.queue = cur ? [cur] : [];
        state.queueIndex = cur ? 0 : -1;
        refreshQueueViews();
      }
      return 'Cleared the upcoming queue.';
    }
    if (/^(repeat one|loop song|loop this)$/.test(t)) {
      if (typeof state !== 'undefined') state.repeatMode = 'one';
      return 'Repeat set to current song.';
    }
    if (/^(repeat all|loop queue|loop playlist)$/.test(t)) {
      if (typeof state !== 'undefined') state.repeatMode = 'all';
      return 'Repeat set to all songs.';
    }
    if (/^(repeat off|no repeat|stop looping)$/.test(t)) {
      if (typeof state !== 'undefined') state.repeatMode = 'none';
      return 'Repeat turned off.';
    }
    if (/^(what song is this|what'?s playing|current song)$/.test(t)) {
      const c = typeof state !== 'undefined' ? state.currentTrack : null;
      return c?.title ? `Now playing "${c.title}"${c.artist ? ` by ${c.artist}` : ''}.` : 'Nothing is playing right now.';
    }
    if (/^(what'?s next|what is next|next in queue|show queue)$/.test(t)) {
      const next = typeof state !== 'undefined' && Array.isArray(state.queue) ? state.queue[state.queueIndex + 1] : null;
      return next?.title ? `Up next: "${next.title}"${next.artist ? ` by ${next.artist}` : ''}.` : 'Nothing queued up next yet.';
    }

    const navMatch = t.match(/^(?:open|go to|show) (home|search|explore|charts|liked|liked songs|playlists|history|stats|settings|lyrics|queue|ai|assistant)$/);
    if (navMatch) {
      const vMap = { 'liked songs': 'liked', assistant: 'ai' };
      return await executeAppAction({ type: 'navigate', view: vMap[navMatch[1]] || navMatch[1] });
    }

    const plMatch = t.match(/^play (?:my |the )?playlist (?:called |named )?(.+)$/)
      || t.match(/^play (?:my |the )?(.+?) playlist$/);
    if (plMatch && plMatch[1]) {
      return await executeAppAction({ type: 'play_playlist', name: plMatch[1].trim() });
    }

    const songSearch = t.match(/^(?:search|find|lookup|look up|khojo|dhundo)\s+(?:the\s+)?(?:song|track|music|video|artist)\s+(.+)$/)
      || t.match(/^(.+?)\s+(?:gaana|song)\s+(?:dhundo|search karo|khojo)$/);
    if (songSearch && songSearch[1]) {
      return await executeAppAction({ type: 'play_song', query: songSearch[1].trim() });
    }

    const webSearch = t.match(/^(?:search\s+(?:the\s+)?(?:internet|web|google|online)\s+(?:for|about)?\s*|google\s+|internet\s+pe\s+(?:search|dhundo)\s+)(.+)$/)
      || t.match(/^(?:who is|what is|tell me about|define|kaun hai|kya hai)\s+(.+)$/);
    if (webSearch && webSearch[1] && window.api?.aiWebSearch) {
      const ws = await window.api.aiWebSearch(webSearch[1].trim()).catch(() => null);
      if (ws?.answer) return ws.answer;
      return `Couldn't reach internet for "${webSearch[1].trim()}".`;
    }

    const queueMatch = t.match(/^(?:queue|add to queue|play next|up next)\s+(.+)$/)
      || t.match(/^add\s+(.+?)\s+(?:to|in)\s+(?:the\s+)?queue$/);
    if (queueMatch?.[1]) {
      return await executeAppAction({ type: 'play_song', query: `${queueMatch[1].trim()} next` });
    }

    const songMatch = t.match(/^play (.+)$/);
    if (songMatch && songMatch[1] && !/^(something|music|songs|ai dj)$/i.test(songMatch[1])) {
      return await executeAppAction({ type: 'play_song', query: songMatch[1].trim() });
    }

    // OpenTune Mini inbuilt conversational & mood talking skills (100% offline)
    if (/^(?:kya haal|kya hal|kaise ho|kaisa hai|how are you|whats up|what's up|sab badiya)$/.test(t)) {
      return "I'm doing great and ready to DJ for you! What should we play?";
    }
    if (/^(?:thank you|thanks|thx|shukriya|dhanyavaad|dhanyawad)$/.test(t)) {
      return 'Anytime! Just call me whenever you want to switch tracks or vibe.';
    }
    if (/^(?:who made you|tum kaun ho|aap kaun ho|what is your name|tumhara naam)$/.test(t)) {
      return "I'm OpenTune Mini, your inbuilt offline AI music buddy.";
    }
    if (/^(?:what time is it|time|abhi kya time hai)$/.test(t)) {
      return `It's ${new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}.`;
    }
    if (/^(?:tell me a joke|joke|chutkula)$/.test(t)) {
      return 'Why did the musician get locked out? Because he forgot his keys — C major and A minor!';
    }
    const moodList = [
      { keys: ['sad', 'lonely', 'udaas', 'dukh', 'mood kharab'], msg: 'Sending good vibes your way. Playing something soothing from your library.' },
      { keys: ['happy', 'khush', 'mast', 'party', 'dance'], msg: 'Love that energy! Keeping the vibe upbeat.' },
      { keys: ['chill', 'relax', 'lofi', 'sleep', 'neend'], msg: 'Time to unwind with a chill vibe.' },
      { keys: ['drive', 'car', 'bike', 'ride', 'gaadi', 'safar'], msg: 'Eyes on the road! Queuing up a smooth driving mix.' },
      { keys: ['gym', 'workout', 'run', 'hype', 'energy'], msg: 'Let’s push hard! Starting high-energy tracks.' },
      { keys: ['love', 'romantic', 'pyaar', 'ishq'], msg: 'Setting a romantic mood for you.' },
    ];
    for (const m of moodList) {
      if (m.keys.some((k) => t.includes(k))) {
        const pls = getSavedLocalPlaylists();
        const tracks = pls.flatMap((p) => Array.isArray(p.tracks) ? p.tracks : []);
        if (tracks.length && typeof playTrack === 'function') {
          const idx = Math.floor(Math.random() * Math.min(tracks.length, 15));
          playTrack(tracks[idx], tracks, idx);
          return `${m.msg} Starting with "${tracks[idx].title}".`;
        }
        return m.msg;
      }
    }

    return null;
  }

  function updateVoiceToggleButtons() {
    const wakeBtn = document.getElementById('ai-wake-toggle-btn');
    const wakeLabel = document.getElementById('ai-wake-toggle-label');
    if (wakeBtn) {
      wakeBtn.classList.toggle('active', wakeWordActive);
      wakeBtn.classList.toggle('listening', wakeWordActive);
    }
    if (wakeLabel) wakeLabel.textContent = wakeWordActive ? 'Wake Word On' : 'Wake Word Off';

    const ttsBtn = document.getElementById('ai-tts-toggle-btn');
    const ttsLabel = document.getElementById('ai-tts-toggle-label');
    if (ttsBtn) ttsBtn.classList.toggle('active', voiceRepliesEnabled);
    if (ttsLabel) ttsLabel.textContent = voiceRepliesEnabled ? 'Voice Reply On' : 'Voice Reply Off';
  }

  function startWakeWordListener() {
    if (!SpeechRec) {
      if (typeof showToast === 'function') showToast('Voice recognition is not supported on this device.', 'error');
      wakeWordActive = false;
      updateVoiceToggleButtons();
      return;
    }
    if (wakeRecognition) return;
    const rec = new SpeechRec();
    rec.continuous = true;
    rec.interimResults = true;
    rec.lang = 'en-US';
    wakeRecognition = rec;

    function getSavedWakeAliases() {
      try {
        const raw = JSON.parse(localStorage.getItem('opentune_wake_aliases') || '[]');
        return Array.isArray(raw) ? raw.map(s => String(s || '').trim().toLowerCase()).filter(Boolean) : [];
      } catch { return []; }
    }

    function extractAfterWakePhraseDesktop(lowerText, configured) {
      const cleanLower = String(lowerText || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
      const candidates = [
        ...getSavedWakeAliases(),
        configured,
        configured.replace(/opentune/g, 'open tune'),
        'hey opentune', 'hey open tune', 'hey opentoon', 'hey open toon',
        'hey opentunes', 'hey open tunes', 'hey open to', 'hey open two',
        'hey open tube', 'hey open soon', 'hey open june', 'hey open room',
        'hey open moon', 'hey open you', 'hey up on tune',
        'hi opentune', 'hi open tune', 'ok opentune', 'okay opentune',
        'ok open tune', 'okay open tune', 'hello opentune', 'hello open tune',
        'hey tune', 'open toon', 'open tube',
        'हे ओपनट्यून', 'हे ओपन ट्यून', 'ओके ओपनट्यून'
      ].filter(Boolean);
      for (const c of candidates) {
        const idx = cleanLower.indexOf(c);
        if (idx !== -1) {
          return cleanLower.slice(idx + c.length).replace(/^[,.\s!?]+/, '').trim();
        }
      }
      const phonetic = cleanLower.match(/(?:^|\s)(?:hey|hi|ok|okay|a)\s+open\s+(?:t[a-z]{1,4}|j[a-z]{2,4}|s[a-z]{2,4})(?=\s|$)/);
      if (phonetic && typeof phonetic.index === 'number') {
        return cleanLower.slice(phonetic.index + phonetic[0].length).replace(/^[,.\s!?]+/, '').trim();
      }
      return null;
    }

    rec.onresult = (event) => {
      const phrase = String(aiState.config?.wakePhrase || 'hey opentune').toLowerCase().trim();
      for (let i = event.resultIndex; i < event.results.length; i++) {
        const spoken = String(event.results[i][0]?.transcript || '').trim();
        const lower = spoken.toLowerCase();
        if (!spoken) continue;
        const isFinal = Boolean(event.results[i].isFinal);

        if (!isFinal) {
          // Instant wake feedback as soon as the wake word is heard
          if (Date.now() < awaitCommandUntil) {
            showFloatingVoice('OpenTune AI • Listening...', spoken, 9000);
          } else {
            const afterInterim = extractAfterWakePhraseDesktop(lower, phrase);
            if (afterInterim !== null) {
              duckMusicVolume(9500);
              showFloatingVoice('OpenTune AI • Listening...', afterInterim || "I'm listening...", 9500);
            }
          }
          continue;
        }

        if (Date.now() < awaitCommandUntil) {
          awaitCommandUntil = 0;
          restoreMusicVolume();
          showFloatingVoice('OpenTune AI • Thinking...', spoken, 3500);
          setVoiceStatus(`Heard: "${spoken}"`, 2500);
          handleChatSend(spoken);
          continue;
        }

        const after = extractAfterWakePhraseDesktop(lower, phrase);
        if (after !== null) {
          if (after) {
            duckMusicVolume(4000);
            showFloatingVoice('OpenTune AI • Thinking...', after, 3500);
            setVoiceStatus(`Heard: "${after}"`, 2500);
            handleChatSend(after);
          } else {
            awaitCommandUntil = Date.now() + 9000;
            duckMusicVolume(9500);
            showFloatingVoice('OpenTune AI • Listening...', "Yes? I'm listening...", 9500);
            setVoiceStatus(`Listening for your command...`, 9000);
            speakText('Yes?');
          }
        }
      }
    };

    rec.onerror = (e) => {
      if (e.error === 'not-allowed' || e.error === 'service-not-allowed') {
        wakeWordActive = false;
        updateVoiceToggleButtons();
        setVoiceStatus('Microphone permission denied.', 4000);
      }
    };

    rec.onend = () => {
      wakeRecognition = null;
      if (wakeWordActive) {
        setTimeout(startWakeWordListener, 100);
      }
    };

    try {
      rec.start();
      setVoiceStatus(`Wake word active — say "${aiState.config?.wakePhrase || 'hey opentune'}"`, 3500);
    } catch {
      wakeRecognition = null;
    }
  }

  function stopWakeWordListener() {
    wakeWordActive = false;
    if (wakeRecognition) {
      try { wakeRecognition.stop(); } catch {}
      wakeRecognition = null;
    }
    setVoiceStatus('');
    updateVoiceToggleButtons();
  }

  function triggerSingleVoiceCapture() {
    if (!SpeechRec) {
      if (typeof showToast === 'function') showToast('Voice recognition is not supported on this device.', 'error');
      return;
    }
    const micBtn = document.getElementById('ai-mic-btn');
    if (activeMicRecognition) {
      try { activeMicRecognition.stop(); } catch {}
      activeMicRecognition = null;
      micBtn?.classList.remove('listening');
      return;
    }
    const rec = new SpeechRec();
    rec.lang = 'en-US';
    rec.interimResults = false;
    rec.maxAlternatives = 1;
    activeMicRecognition = rec;
    micBtn?.classList.add('listening');
    duckMusicVolume(10000);
    setVoiceStatus('Listening... speak your command or question.');

    rec.onresult = (event) => {
      const spoken = String(event.results[0]?.[0]?.transcript || '').trim();
      restoreMusicVolume();
      if (spoken) {
        setVoiceStatus(`Heard: "${spoken}"`, 2500);
        handleChatSend(spoken);
      }
    };
    rec.onerror = (e) => {
      restoreMusicVolume();
      setVoiceStatus(`Mic error: ${e.error}`, 3000);
    };
    rec.onend = () => {
      activeMicRecognition = null;
      micBtn?.classList.remove('listening');
      restoreMusicVolume();
    };
    try { rec.start(); } catch {
      activeMicRecognition = null;
      micBtn?.classList.remove('listening');
    }
  }

  async function handleChatSend(overrideText = null) {
    if (aiState.isSending) return;
    const input = document.getElementById('ai-chat-input');
    const sendBtn = document.getElementById('ai-chat-send-btn');
    const text = (typeof overrideText === 'string' ? overrideText : (input?.value || '')).trim();
    if (!text) return;

    aiState.messages.push({ role: 'user', content: text });
    if (input && typeof overrideText !== 'string') input.value = '';
    renderChatMessages();

    // Explicit dismiss / end conversation phrases
    const lowClean = text.toLowerCase().replace(/[.,!?]+$/g, '').trim();
    if (/^(?:bye|goodbye|stop listening|close|dismiss|never mind|exit|that'?s all|ok bye|okay bye|chalo bye)$/.test(lowClean)) {
      awaitCommandUntil = 0;
      showFloatingVoice('OpenTune AI', 'Okay, catch you later!', 2200);
      speakText('Okay, catch you later!');
      return;
    }

    // Instant local app-control commands (zero AI API call, never hits rate limits!)
    const localReply = await tryLocalCommand(text);
    if (localReply) {
      awaitCommandUntil = 0;
      showFloatingVoice('OpenTune AI', localReply, 2400);
      aiState.messages.push({
        role: 'assistant',
        content: localReply,
        provider: 'local-control',
        model: 'instant'
      });
      renderChatMessages();
      speakText(localReply);
      return;
    }

    aiState.isSending = true;
    if (sendBtn) {
      sendBtn.disabled = true;
      sendBtn.textContent = 'Thinking...';
    }

    try {
      const payloadMessages = aiState.messages
        .filter(m => m.role === 'user' || m.role === 'assistant')
        .map(m => ({ role: m.role, content: m.content }));
      const res = await window.api.aiChat({
        messages: payloadMessages,
        context: getListeningContext()
      });
      if (!res?.ok) throw new Error(res?.error || 'AI request failed');
      let finalReply = String(res.reply || '').trim();
      let resolvedAction = res.action || null;
      const tagPlay = finalReply.match(/\[ACTION:PLAY\|([^\]]+)\]/i);
      const tagQueue = finalReply.match(/\[ACTION:QUEUE\|([^\]]+)\]/i);
      const tagCmd = finalReply.match(/\[ACTION:CMD\|([^\]]+)\]/i);
      finalReply = finalReply.replace(/\[ACTION:[^\]]+\]/gi, '').trim();

      if (!resolvedAction) {
        if (tagPlay?.[1]) resolvedAction = { type: 'play_song', query: tagPlay[1].trim() };
        else if (tagQueue?.[1]) resolvedAction = { type: 'play_song', query: tagQueue[1].trim() };
        else if (tagCmd?.[1]) {
          await tryLocalCommand(tagCmd[1].trim());
        } else {
          const quotedPlay = finalReply.match(/(?:now\s+)?playing\s+"([^"]+)"(?:\s+by\s+([^\n.!?]+))?/i);
          if (quotedPlay?.[1]) {
            resolvedAction = { type: 'play_song', query: `${quotedPlay[1]} ${quotedPlay[2] || ''}`.trim() };
          }
        }
      }

      if (resolvedAction) {
        await executeAppAction(resolvedAction);
        awaitCommandUntil = 0;
        showFloatingVoice('OpenTune AI', finalReply, 2400);
      } else if (overrideText !== null) {
        // Keep voice conversation open for follow-ups until a command or "bye" is spoken
        awaitCommandUntil = Date.now() + 20000;
        showFloatingVoice('OpenTune AI • Listening...', finalReply, 21000);
      }
      aiState.messages.push({
        role: 'assistant',
        content: finalReply,
        playlistTitle: res.playlistTitle || '',
        tracks: res.tracks || [],
        provider: res.provider,
        model: res.model
      });
      speakText(finalReply);
    } catch (err) {
      const msg = `${err.message}`;
      aiState.messages.push({
        role: 'assistant',
        content: msg
      });
    } finally {
      aiState.isSending = false;
      if (sendBtn) {
        sendBtn.disabled = false;
        sendBtn.textContent = 'Send';
      }
      renderChatMessages();
    }
  }

  // ---------------- PLAYLIST GENERATOR ----------------
  async function handleGeneratePlaylist() {
    const promptInput = document.getElementById('ai-pl-prompt');
    const countSelect = document.getElementById('ai-pl-count');
    const genBtn = document.getElementById('ai-pl-generate-btn');
    const resultEl = document.getElementById('ai-pl-result');
    const prompt = (promptInput?.value || '').trim();
    if (!prompt) {
      if (typeof showToast === 'function') showToast('Describe the playlist vibe first!', 'info');
      return;
    }

    const count = Number(countSelect?.value || 12);
    genBtn.disabled = true;
    genBtn.textContent = 'Curating...';
    resultEl.innerHTML = `<div class="ai-status-box">Asking OpenTune AI to curate ${count} songs...</div>`;

    try {
      const ctx = getListeningContext();
      const seedTracks = [];
      if (ctx.currentTrack) seedTracks.push(ctx.currentTrack);
      const res = await window.api.aiGeneratePlaylist({ prompt, count, seedTracks });
      if (!res?.ok) throw new Error(res?.error || 'Playlist generation failed');

      aiState.generatedPlaylist = res;
      aiState.resolvedPlaylistTracks = [];

      resultEl.innerHTML = `<div class="ai-status-box">Finding playable tracks on YouTube Music (0/${res.tracks.length})...</div>`;
      const resolved = await resolveTracksBatch(res.tracks, (done, total, found) => {
        const box = resultEl.querySelector('.ai-status-box');
        if (box) box.textContent = `Finding playable tracks on YouTube Music (${done}/${total}, ${found} matched)...`;
      });
      aiState.resolvedPlaylistTracks = resolved;

      if (resolved.length === 0) {
        throw new Error('Could not match those songs on YouTube Music. Try a different prompt.');
      }

      resultEl.innerHTML = `
        <div class="ai-pl-card">
          <div class="ai-pl-card-head">
            <div>
              <h3>${esc(res.title)}</h3>
              <p>${esc(res.description)}</p>
              <span class="ai-pill-tag">${resolved.length} playable tracks • ${esc(res.provider)}</span>
            </div>
            <div class="ai-pl-actions">
              <button type="button" id="ai-pl-play-all" class="ai-primary-btn">Play All</button>
              <button type="button" id="ai-pl-save-btn" class="ai-secondary-btn">Save Playlist</button>
            </div>
          </div>
          <div class="ai-track-cards">
            ${resolved.map((t, i) => `
              <div class="ai-track-card">
                <span class="ai-track-num">${i + 1}</span>
                <div class="ai-track-info">
                  <div class="ai-track-title">${esc(t.title)}</div>
                  <div class="ai-track-artist">${esc(t.artist || '')}${t.aiReason ? ` • <span class="ai-track-reason">${esc(t.aiReason)}</span>` : ''}</div>
                </div>
                <button type="button" class="ai-icon-pill" data-pl-play="${i}">Play</button>
              </div>`).join('')}
          </div>
        </div>`;

      document.getElementById('ai-pl-play-all')?.addEventListener('click', () => {
        if (resolved.length > 0 && typeof playTrack === 'function') {
          playTrack(resolved[0], resolved, 0);
        }
      });
      document.getElementById('ai-pl-save-btn')?.addEventListener('click', () => {
        saveTracksAsLocalPlaylist(res.title, resolved, res.description);
      });
      resultEl.querySelectorAll('[data-pl-play]').forEach(btn => {
        btn.addEventListener('click', () => {
          const i = Number(btn.dataset.plPlay);
          if (resolved[i] && typeof playTrack === 'function') {
            playTrack(resolved[i], resolved, i);
          }
        });
      });
    } catch (err) {
      resultEl.innerHTML = `<div class="ai-error-box">${esc(err.message)}</div>`;
    } finally {
      genBtn.disabled = false;
      genBtn.textContent = 'Generate Playlist';
    }
  }

  // ---------------- LYRICS AI ----------------
  async function handleAnalyzeLyrics(mode = 'both') {
    const out = document.getElementById('ai-lyrics-result');
    const lang = document.getElementById('ai-lyrics-lang')?.value || 'English';
    const s = typeof state !== 'undefined' ? state : {};
    if (!s.currentTrack?.title) {
      out.innerHTML = `<div class="ai-error-box">Play a song first to analyze its lyrics.</div>`;
      return;
    }

    out.innerHTML = `<div class="ai-status-box">Analyzing "${esc(s.currentTrack.title)}"...</div>`;
    let lyricsText = getActiveLyricsText();

    if (!lyricsText && window.api?.getLyrics) {
      try {
        const fetched = await window.api.getLyrics({
          title: s.currentTrack.title,
          artist: s.currentTrack.artist,
          duration: s.currentTrack.duration,
          trackId: s.currentTrack.id
        });
        lyricsText = (fetched?.synced || fetched?.plain || '').replace(/\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]/g, '').trim();
      } catch {
        // handled below
      }
    }

    if (!lyricsText) {
      out.innerHTML = `<div class="ai-error-box">No lyrics found for this track yet.</div>`;
      return;
    }

    try {
      const res = await window.api.aiAnalyzeLyrics({
        title: s.currentTrack.title,
        artist: s.currentTrack.artist,
        lyrics: lyricsText,
        mode,
        targetLanguage: lang
      });
      if (!res?.ok) throw new Error(res?.error || 'Lyrics analysis failed');

      const blocks = [];
      if (res.mood) blocks.push(`<div class="ai-pill-tag">Mood: ${esc(res.mood)}</div>`);
      if (res.meaning) {
        blocks.push(`<div class="ai-lyrics-block"><h4>Song Meaning &amp; Themes</h4><p>${esc(res.meaning).replace(/\n/g, '<br>')}</p></div>`);
      }
      if (Array.isArray(res.keyLines) && res.keyLines.length > 0) {
        blocks.push(`<div class="ai-lyrics-block"><h4>Key Lines</h4><ul>${res.keyLines.map(k => `<li><strong>“${esc(k.line || '')}”</strong> — ${esc(k.note || '')}</li>`).join('')}</ul></div>`);
      }
      if (res.translation) {
        blocks.push(`<div class="ai-lyrics-block"><h4>Translation (${esc(lang)})</h4><pre class="ai-translation-pre">${esc(res.translation)}</pre></div>`);
      }
      blocks.push(`<div class="ai-msg-meta">Powered by ${esc(res.provider)} • ${esc(res.model || '')}</div>`);
      out.innerHTML = `<div class="ai-pl-card">${blocks.join('')}</div>`;
    } catch (err) {
      out.innerHTML = `<div class="ai-error-box">${esc(err.message)}</div>`;
    }
  }

  // ---------------- AI DJ ----------------
  async function handleRunAiDj(autoQueue = false) {
    const moodInput = document.getElementById('ai-dj-mood');
    const out = document.getElementById('ai-dj-result');
    const btn = document.getElementById('ai-dj-run-btn');
    const mood = (moodInput?.value || '').trim();
    const ctx = getListeningContext();

    if (btn) {
      btn.disabled = true;
      btn.textContent = 'Mixing...';
    }
    if (out) out.innerHTML = `<div class="ai-status-box">AI DJ is picking your next tracks...</div>`;

    try {
      const res = await window.api.aiDjQueue({
        currentTrack: ctx.currentTrack,
        recentTracks: ctx.recentTracks,
        mood,
        count: 6
      });
      if (!res?.ok) throw new Error(res?.error || 'AI DJ failed');
      const resolved = await resolveTracksBatch(res.tracks);
      if (resolved.length === 0) throw new Error('Could not match AI DJ picks on YouTube Music.');

      if (autoQueue) {
        appendTracksToQueue(resolved, true);
      }

      if (out) {
        out.innerHTML = `
          <div class="ai-pl-card">
            <div class="ai-pl-card-head">
              <div>
                <h3>AI DJ Set</h3>
                <p>${esc(res.djIntro)}</p>
              </div>
              <div class="ai-pl-actions">
                <button type="button" id="ai-dj-queue-all" class="ai-primary-btn">Add All to Up Next</button>
              </div>
            </div>
            <div class="ai-track-cards">
              ${resolved.map((t, i) => `
                <div class="ai-track-card">
                  <div class="ai-track-info">
                    <div class="ai-track-title">${esc(t.title)}</div>
                    <div class="ai-track-artist">${esc(t.artist || '')}${t.aiReason ? ` • <span class="ai-track-reason">${esc(t.aiReason)}</span>` : ''}</div>
                  </div>
                  <div class="ai-track-btns">
                    <button type="button" class="ai-icon-pill" data-dj-play="${i}">Play</button>
                  </div>
                </div>`).join('')}
            </div>
          </div>`;
        document.getElementById('ai-dj-queue-all')?.addEventListener('click', () => appendTracksToQueue(resolved, true));
        out.querySelectorAll('[data-dj-play]').forEach(b => {
          b.addEventListener('click', () => {
            const idx = Number(b.dataset.djPlay);
            if (resolved[idx] && typeof playTrack === 'function') {
              playTrack(resolved[idx], resolved, idx);
            }
          });
        });
      }
    } catch (err) {
      if (out) out.innerHTML = `<div class="ai-error-box">${esc(err.message)}</div>`;
      else if (typeof showToast === 'function') showToast(`AI DJ: ${err.message}`, 'error');
    } finally {
      if (btn) {
        btn.disabled = false;
        btn.textContent = 'Mix Next Queue';
      }
    }
  }

  // ---------------- SETTINGS ----------------
  function syncSettingsUi(cfg) {
    if (!cfg) return;
    const providerEl = document.getElementById('ai-setting-provider');
    const modelEl = document.getElementById('ai-setting-model');
    const keyEl = document.getElementById('ai-setting-key');
    const endpointEl = document.getElementById('ai-setting-endpoint');
    const langEl = document.getElementById('ai-setting-lang');
    const wakeEl = document.getElementById('ai-setting-wake-phrase');
    const endpointRow = document.getElementById('ai-setting-endpoint-row');
    const keyRow = document.getElementById('ai-setting-key-row');
    const statusEl = document.getElementById('ai-setting-hint');

    if (providerEl) providerEl.value = cfg.provider;
    if (modelEl) modelEl.value = cfg.model || '';
    if (keyEl) keyEl.value = cfg.hasApiKey ? cfg.apiKeyMasked : '';
    if (endpointEl) endpointEl.value = cfg.customEndpoint || '';
    if (langEl) langEl.value = cfg.translateLanguage || 'English';
    if (wakeEl) wakeEl.value = cfg.wakePhrase || 'hey opentune';
    const speechLangEl = document.getElementById('ai-setting-speech-lang');
    if (speechLangEl) speechLangEl.value = cfg.speechLanguage || 'auto';
    voiceRepliesEnabled = cfg.voiceReplies !== false;
    if (cfg.wakeWordEnabled && !wakeWordActive) {
      wakeWordActive = true;
      startWakeWordListener();
    }
    updateVoiceToggleButtons();
    renderWakeEnrollCard();
    renderMiniModelCard();
    renderSpeechPacks();

    const pMeta = (cfg.providers || []).find(p => p.id === cfg.provider);
    if (endpointRow) endpointRow.style.display = cfg.provider === 'custom' ? 'flex' : 'none';
    if (keyRow) keyRow.style.display = (cfg.provider === 'pollinations' || cfg.provider === 'opentune_mini') ? 'none' : 'flex';
    if (statusEl) {
      if (cfg.provider === 'opentune_mini') {
        statusEl.textContent = 'Inbuilt 100% offline AI model — instant app control, mood matching & talking skills with zero internet or API key.';
      } else if (cfg.provider === 'pollinations') {
        statusEl.textContent = 'Free cloud AI — works immediately with no API key and does not require your PC to stay on.';
      } else if (pMeta?.requiresKey) {
        statusEl.textContent = `Optional free-tier key for ${pMeta.label}. Automatically falls back to Pollinations AI if unavailable.`;
      } else {
        statusEl.textContent = 'Enter any OpenAI-compatible chat completions URL.';
      }
    }
    updateProviderBadge();
  }

  function renderWakeEnrollCard() {
    const btn = document.getElementById('ai-wake-enroll-btn');
    const statusEl = document.getElementById('ai-wake-enroll-status');
    const listEl = document.getElementById('ai-wake-aliases-list');
    if (!btn || !listEl) return;

    function loadAliases() {
      try {
        const arr = JSON.parse(localStorage.getItem('opentune_wake_aliases') || '[]');
        return Array.isArray(arr) ? arr.filter(Boolean) : [];
      } catch { return []; }
    }
    function drawChips() {
      const aliases = loadAliases();
      listEl.innerHTML = aliases.map((a) =>
        `<button type="button" class="ai-secondary-btn" data-remove-alias="${esc(a)}" style="padding:4px 10px;font-size:11.5px;">${esc(a)} ×</button>`
      ).join('');
      listEl.querySelectorAll('[data-remove-alias]').forEach((el) => {
        el.onclick = () => {
          const val = el.getAttribute('data-remove-alias');
          const next = loadAliases().filter((x) => x !== val);
          localStorage.setItem('opentune_wake_aliases', JSON.stringify(next));
          drawChips();
        };
      });
    }
    drawChips();

    btn.onclick = () => {
      const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
      if (!SR) {
        if (statusEl) statusEl.textContent = 'Speech recognition unavailable in this environment.';
        return;
      }
      const wasActive = Boolean(wakeRecognition);
      if (wasActive) {
        try { wakeRecognition.onend = null; wakeRecognition.stop(); } catch {}
        wakeRecognition = null;
      }
      btn.disabled = true;
      btn.textContent = 'Listening...';
      const phrase = document.getElementById('ai-setting-wake-phrase')?.value || aiState.config?.wakePhrase || 'hey opentune';
      if (statusEl) statusEl.textContent = `Listening (3.5s) — say "${phrase}"...`;

      const rec = new SR();
      rec.lang = 'en-IN';
      rec.interimResults = true;
      let best = '';
      let done = false;
      const finish = (msg, ok) => {
        if (done) return;
        done = true;
        try { rec.stop(); } catch {}
        btn.disabled = false;
        btn.textContent = 'Record Voice';
        if (statusEl) statusEl.textContent = msg;
        if (ok) drawChips();
        if (wasActive) setTimeout(() => { try { startWakeListener(); } catch {} }, 250);
      };
      const timer = setTimeout(() => {
        if (best.length >= 3) {
          const next = Array.from(new Set([...loadAliases(), best]));
          localStorage.setItem('opentune_wake_aliases', JSON.stringify(next));
          finish(`Added "${best}" to your voice aliases!`, true);
        } else {
          finish('No clear speech heard. Speak closer to mic.', false);
        }
      }, 3600);
      rec.onresult = (ev) => {
        let txt = '';
        for (let i = 0; i < ev.results.length; i++) txt += ' ' + (ev.results[i][0]?.transcript || '');
        best = txt.trim().toLowerCase();
        if (ev.results[ev.results.length - 1]?.isFinal && best.length >= 3) {
          clearTimeout(timer);
          const next = Array.from(new Set([...loadAliases(), best]));
          localStorage.setItem('opentune_wake_aliases', JSON.stringify(next));
          finish(`Added "${best}" to your voice aliases!`, true);
        }
      };
      rec.onerror = (e) => { clearTimeout(timer); finish(`Mic error: ${e?.error || 'failed'}`, false); };
      try { rec.start(); } catch (e) { clearTimeout(timer); finish(`Mic error: ${e.message}`, false); }
    };
  }

  async function renderMiniModelCard() {
    const statusEl = document.getElementById('ai-mini-model-status');
    const btn = document.getElementById('ai-mini-model-btn');
    if (!statusEl || !btn || !window.api?.aiMiniModelStatus) return;
    const st = await window.api.aiMiniModelStatus().catch(() => ({ installed: false }));
    statusEl.textContent = st.installed ? 'OpenTune Mini Instant Engine ready offline' : 'Instant offline command & web search engine';
    btn.textContent = st.installed ? 'Remove' : 'Enable Offline';
    btn.className = st.installed ? 'ai-secondary-btn' : 'ai-primary-btn';
    btn.onclick = async () => {
      btn.disabled = true;
      if (st.installed) {
        await window.api.aiDeleteMiniModel();
      } else {
        const r = await window.api.aiDownloadMiniModel();
        if (typeof showToast === 'function') showToast(r?.ok ? 'OpenTune Mini Instant Engine enabled!' : `Failed: ${r?.error || 'Error'}`, r?.ok ? 'success' : 'error');
      }
      btn.disabled = false;
      renderWakeEnrollCard();
    renderMiniModelCard();
    };
  }

  async function initSettings() {
    if (!window.api?.aiGetConfig) return;
    aiState.config = await window.api.aiGetConfig();
    syncSettingsUi(aiState.config);

    // Populate available microphones (headsets / buds / built-in)
    async function refreshDesktopMics() {
      const micSel = document.getElementById('ai-setting-mic');
      if (!micSel || !navigator.mediaDevices?.enumerateDevices) return;
      try {
        const devices = await navigator.mediaDevices.enumerateDevices();
        const inputs = devices.filter(d => d.kind === 'audioinput');
        const savedId = localStorage.getItem('opentune_preferred_mic_id') || '';
        micSel.innerHTML = `<option value="">Auto (System Default)</option>` +
          inputs.map((d, i) => `<option value="${esc(d.deviceId)}">${esc(d.label || `Microphone ${i + 1}`)}</option>`).join('');
        if (savedId && inputs.some(d => d.deviceId === savedId)) micSel.value = savedId;
      } catch {}
    }
    refreshDesktopMics();
    navigator.mediaDevices?.addEventListener?.('devicechange', refreshDesktopMics);
    document.getElementById('ai-setting-mic')?.addEventListener('change', (e) => {
      localStorage.setItem('opentune_preferred_mic_id', e.target.value || '');
      if (typeof showToast === 'function') {
        const label = e.target.selectedOptions?.[0]?.textContent || 'System Default';
        showToast(`Microphone set to: ${label}`, 'info');
      }
    });

    document.getElementById('ai-setting-provider')?.addEventListener('change', (e) => {
      const nextId = e.target.value;
      const pMeta = (aiState.config?.providers || []).find(p => p.id === nextId);
      const tempCfg = {
        ...aiState.config,
        provider: nextId,
        model: pMeta?.defaultModel || ''
      };
      syncSettingsUi(tempCfg);
    });

  let speechPacksCache = [];
  let speechProgressState = null;

  async function renderSpeechPacks() {
    const host = document.getElementById('ai-speech-packs-list');
    if (!host || !window.api?.aiSpeechPacks) return;
    if (!speechPacksCache.length) {
      try { speechPacksCache = await window.api.aiSpeechPacks(); } catch {}
    }
    host.innerHTML = '';
    speechPacksCache.forEach((p) => {
      const row = document.createElement('div');
      row.style.cssText = 'display:flex;align-items:center;justify-content:space-between;gap:10px;padding:8px 10px;border-radius:10px;background:rgba(255,255,255,0.04);border:1px solid rgba(255,255,255,0.08);';
      const info = document.createElement('div');
      info.style.cssText = 'flex:1;min-width:0;';
      const prog = speechProgressState && speechProgressState.packId === p.id ? speechProgressState : null;
      info.innerHTML = `<div style="font-weight:600;font-size:13px;">${p.label} <span style="opacity:0.6;font-weight:400;">(${p.approxSizeMb} MB)</span></div>
        <div style="font-size:11.5px;opacity:0.7;">${prog ? `${prog.status} (${prog.progress}%)` : (p.installed ? 'Installed offline' : p.subtitle)}</div>`;
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = p.installed ? 'ai-secondary-btn' : 'ai-primary-btn';
      btn.style.cssText = 'padding:6px 12px;font-size:12px;';
      btn.disabled = Boolean(prog && prog.progress < 100);
      btn.textContent = prog && prog.progress < 100 ? `${prog.progress}%` : (p.installed ? 'Delete' : 'Download');
      btn.addEventListener('click', async () => {
        if (p.installed) {
          const r = await window.api.aiDeleteSpeechPack(p.id);
          if (r?.packs) speechPacksCache = r.packs;
          renderSpeechPacks();
        } else {
          speechProgressState = { packId: p.id, progress: 1, status: 'Starting...' };
          renderSpeechPacks();
          const r = await window.api.aiDownloadSpeechPack(p.id);
          speechProgressState = null;
          if (r?.packs) speechPacksCache = r.packs;
          renderSpeechPacks();
          if (typeof showToast === 'function') showToast(r?.ok ? `${p.label} installed offline!` : `Download failed: ${r?.error || 'Error'}`, r?.ok ? 'success' : 'error');
        }
      });
      row.appendChild(info);
      row.appendChild(btn);
      host.appendChild(row);
    });
  }

  if (window.api?.onAiSpeechProgress) {
    window.api.onAiSpeechProgress((prog) => {
      speechProgressState = prog;
      renderSpeechPacks();
    });
  }

    document.getElementById('ai-setting-save-btn')?.addEventListener('click', async () => {
      const patch = {
        provider: document.getElementById('ai-setting-provider')?.value,
        model: document.getElementById('ai-setting-model')?.value,
        apiKey: document.getElementById('ai-setting-key')?.value,
        customEndpoint: document.getElementById('ai-setting-endpoint')?.value,
        translateLanguage: document.getElementById('ai-setting-lang')?.value,
        wakePhrase: document.getElementById('ai-setting-wake-phrase')?.value,
        speechLanguage: document.getElementById('ai-setting-speech-lang')?.value
      };
      aiState.config = await window.api.aiSaveConfig(patch);
      syncSettingsUi(aiState.config);
      if (typeof showToast === 'function') showToast('AI settings saved!', 'success');
    });

    document.getElementById('ai-setting-model-select')?.addEventListener('change', (e) => {
      const modelInput = document.getElementById('ai-setting-model');
      if (modelInput && e.target.value) modelInput.value = e.target.value;
    });

    document.getElementById('ai-setting-fetch-models-btn')?.addEventListener('click', async () => {
      const out = document.getElementById('ai-setting-test-status');
      const btn = document.getElementById('ai-setting-fetch-models-btn');
      const pickerRow = document.getElementById('ai-setting-model-picker-row');
      const selectEl = document.getElementById('ai-setting-model-select');
      const modelInput = document.getElementById('ai-setting-model');
      if (btn) {
        btn.disabled = true;
        btn.textContent = 'Fetching...';
      }
      if (out) out.textContent = 'Fetching available models from provider API...';
      const override = {
        provider: document.getElementById('ai-setting-provider')?.value,
        apiKey: document.getElementById('ai-setting-key')?.value,
        customEndpoint: document.getElementById('ai-setting-endpoint')?.value
      };
      if (override.apiKey?.includes('••••')) delete override.apiKey;
      const res = await window.api.aiListModels(override);
      if (btn) {
        btn.disabled = false;
        btn.textContent = 'Fetch Models';
      }
      if (res?.ok && Array.isArray(res.models) && res.models.length > 0 && selectEl && pickerRow) {
        selectEl.innerHTML = res.models
          .map(m => `<option value="${esc(m.id)}">${esc(m.label || m.id)}</option>`)
          .join('');
        pickerRow.style.display = 'flex';
        const preferred = res.models.find(m => m.id === modelInput?.value) || res.models[0];
        if (preferred) {
          selectEl.value = preferred.id;
          if (modelInput) modelInput.value = preferred.id;
        }
        if (out) out.textContent = `Loaded ${res.models.length} live model${res.models.length === 1 ? '' : 's'}! Pick one above, then click Save AI Settings.`;
      } else if (out) {
        out.textContent = `Failed to fetch models: ${res?.error || 'No models returned'}`;
      }
    });

    document.getElementById('ai-setting-test-btn')?.addEventListener('click', async () => {
      const out = document.getElementById('ai-setting-test-status');
      const btn = document.getElementById('ai-setting-test-btn');
      if (btn) btn.disabled = true;
      if (out) out.textContent = 'Testing connection...';
      const override = {
        provider: document.getElementById('ai-setting-provider')?.value,
        model: document.getElementById('ai-setting-model')?.value,
        apiKey: document.getElementById('ai-setting-key')?.value,
        customEndpoint: document.getElementById('ai-setting-endpoint')?.value
      };
      if (override.apiKey?.includes('••••')) delete override.apiKey;
      const res = await window.api.aiTestConnection(override);
      if (btn) btn.disabled = false;
      if (out) {
        out.textContent = res?.ok
          ? `Connected: ${res.provider}/${res.model} (${res.latencyMs}ms)`
          : `Failed: ${res?.error || 'Unknown error'}`;
      }
    });
  }

  function bindEvents() {
    if (aiState.initialized) return;
    aiState.initialized = true;

    document.querySelectorAll('.ai-tab-btn').forEach(btn => {
      btn.addEventListener('click', () => switchAiTab(btn.dataset.aiTab));
    });

    document.getElementById('ai-chat-send-btn')?.addEventListener('click', () => handleChatSend());
    document.getElementById('ai-mic-btn')?.addEventListener('click', triggerSingleVoiceCapture);
    document.getElementById('ai-wake-toggle-btn')?.addEventListener('click', async () => {
      if (wakeWordActive) {
        stopWakeWordListener();
      } else {
        wakeWordActive = true;
        updateVoiceToggleButtons();
        startWakeWordListener();
      }
      if (window.api?.aiSaveConfig) {
        aiState.config = await window.api.aiSaveConfig({ wakeWordEnabled: wakeWordActive });
      }
    });
    document.getElementById('ai-tts-toggle-btn')?.addEventListener('click', async () => {
      voiceRepliesEnabled = !voiceRepliesEnabled;
      updateVoiceToggleButtons();
      if (window.api?.aiSaveConfig) {
        aiState.config = await window.api.aiSaveConfig({ voiceReplies: voiceRepliesEnabled });
      }
    });
    document.getElementById('ai-chat-input')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        handleChatSend();
      }
    });
    document.getElementById('ai-chat-clear-btn')?.addEventListener('click', () => {
      aiState.messages = [];
      renderChatMessages();
    });

    document.getElementById('ai-pl-generate-btn')?.addEventListener('click', handleGeneratePlaylist);
    document.getElementById('ai-lyrics-explain-btn')?.addEventListener('click', () => handleAnalyzeLyrics('explain'));
    document.getElementById('ai-lyrics-translate-btn')?.addEventListener('click', () => handleAnalyzeLyrics('translate'));
    document.getElementById('ai-lyrics-both-btn')?.addEventListener('click', () => handleAnalyzeLyrics('both'));
    document.getElementById('ai-dj-run-btn')?.addEventListener('click', () => handleRunAiDj(false));

    document.getElementById('ai-quick-switch-btn')?.addEventListener('click', async () => {
      if (!window.api?.aiSaveConfig) return;
      const isMini = aiState.config?.provider === 'opentune_mini';
      const nextProvider = isMini ? 'pollinations' : 'opentune_mini';
      const nextModel = isMini ? 'openai-fast' : 'opentune-mini-v1';
      aiState.config = await window.api.aiSaveConfig({ provider: nextProvider, model: nextModel });
      syncSettingsUi(aiState.config);
      if (typeof showToast === 'function') {
        showToast(isMini ? 'Switched to Cloud AI (Pollinations)' : 'Switched to OpenTune Mini (Inbuilt Offline)', 'success');
      }
    });

    document.getElementById('ai-open-settings-btn')?.addEventListener('click', () => {
      if (typeof navigateTo === 'function') navigateTo('settings');
      setTimeout(() => {
        document.getElementById('ai-settings-group')?.scrollIntoView({ behavior: 'smooth', block: 'center' });
      }, 150);
    });

    // Quick trigger from Now Playing Queue Header
    document.getElementById('np-btn-ai-dj')?.addEventListener('click', () => {
      handleRunAiDj(true);
    });

    // Quick trigger from Now Playing Lyrics Panel (auto-hides after 10s)
    const npLyricsAiBtn = document.getElementById('np-lyrics-ai-btn');
    let npLyricsAiHideTimer = null;
    function showNpLyricsAiBtnTemporarily() {
      if (!npLyricsAiBtn) return;
      npLyricsAiBtn.classList.remove('is-hidden');
      clearTimeout(npLyricsAiHideTimer);
      npLyricsAiHideTimer = setTimeout(() => {
        npLyricsAiBtn.classList.add('is-hidden');
      }, 10000);
    }
    if (npLyricsAiBtn) {
      showNpLyricsAiBtnTemporarily();
      npLyricsAiBtn.addEventListener('click', () => {
        if (typeof navigateTo === 'function') navigateTo('ai');
        switchAiTab('lyrics');
        handleAnalyzeLyrics('both');
      });
      const bodyObs = new MutationObserver(() => {
        if (document.body.classList.contains('now-playing-open')) {
          showNpLyricsAiBtnTemporarily();
        }
      });
      bodyObs.observe(document.body, { attributes: true, attributeFilter: ['class'] });
    }

    // Now Playing inline Quick AI Control bar (works offline for local commands!)
    const npBar = document.getElementById('np-ai-bar');
    const npInput = document.getElementById('np-ai-bar-input');
    const npReply = document.getElementById('np-ai-bar-reply');
    const npNetPill = document.getElementById('np-ai-net-pill');

    function updateNetPill() {
      if (!npNetPill) return;
      const online = navigator.onLine !== false;
      npNetPill.textContent = online ? 'Online' : 'Offline • Local Mode';
    }
    window.addEventListener('online', updateNetPill);
    window.addEventListener('offline', updateNetPill);
    updateNetPill();

    async function runNpCommand(rawText) {
      const text = String(rawText || '').trim();
      if (!text) return;
      if (npBar) npBar.hidden = false;
      if (npReply) {
        npReply.hidden = false;
        npReply.textContent = 'Running...';
      }
      const localRes = await tryLocalCommand(text);
      if (localRes) {
        if (npReply) npReply.textContent = localRes;
        speakText(localRes);
        return;
      }
      if (navigator.onLine === false) {
        const offlineMsg = 'Offline mode: try "next song", "pause", "resume", "volume 40", "shuffle queue", "repeat one", "seek forward 30", or "what\'s next".';
        if (npReply) npReply.textContent = offlineMsg;
        speakText(offlineMsg);
        return;
      }
      try {
        const res = await window.api.aiChat({
          messages: [{ role: 'user', content: text }],
          context: getListeningContext()
        });
        if (!res?.ok) throw new Error(res?.error || 'AI request failed');
        let npCleanReply = String(res.reply || '').trim();
        let npAct = res.action || null;
        const npTagPlay = npCleanReply.match(/\[ACTION:PLAY\|([^\]]+)\]/i);
        const npTagCmd = npCleanReply.match(/\[ACTION:CMD\|([^\]]+)\]/i);
        npCleanReply = npCleanReply.replace(/\[ACTION:[^\]]+\]/gi, '').trim();
        if (!npAct) {
          if (npTagPlay?.[1]) npAct = { type: 'play_song', query: npTagPlay[1].trim() };
          else if (npTagCmd?.[1]) await tryLocalCommand(npTagCmd[1].trim());
          else {
            const npQuoted = npCleanReply.match(/(?:now\s+)?playing\s+"([^"]+)"(?:\s+by\s+([^\n.!?]+))?/i);
            if (npQuoted?.[1]) npAct = { type: 'play_song', query: `${npQuoted[1]} ${npQuoted[2] || ''}`.trim() };
          }
        }
        if (npAct) await executeAppAction(npAct);
        if (npReply) npReply.textContent = npCleanReply;
        speakText(npCleanReply);
      } catch (err) {
        if (npReply) npReply.textContent = err.message;
      }
    }

    document.getElementById('np-btn-ask-ai')?.addEventListener('click', () => {
      if (!npBar) return;
      npBar.hidden = !npBar.hidden;
      updateNetPill();
      if (!npBar.hidden) npInput?.focus();
    });
    document.getElementById('np-ai-bar-close')?.addEventListener('click', () => {
      if (npBar) npBar.hidden = true;
    });
    document.getElementById('np-ai-bar-send')?.addEventListener('click', () => {
      const v = npInput?.value || '';
      if (npInput) npInput.value = '';
      runNpCommand(v);
    });
    npInput?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        const v = npInput.value || '';
        npInput.value = '';
        runNpCommand(v);
      }
    });
    document.querySelectorAll('[data-np-cmd]').forEach(chip => {
      chip.addEventListener('click', () => runNpCommand(chip.dataset.npCmd));
    });

    function captureForNp() {
      if (!SpeechRec) {
        if (npBar) npBar.hidden = false;
        if (npReply) { npReply.hidden = false; npReply.textContent = 'Voice recognition unavailable on this device.'; }
        return;
      }
      const rec = new SpeechRec();
      rec.lang = 'en-US';
      rec.interimResults = false;
      const micBtn = document.getElementById('np-ai-bar-mic');
      micBtn?.classList.add('listening');
      duckMusicVolume(10000);
      if (npBar) npBar.hidden = false;
      if (npReply) { npReply.hidden = false; npReply.textContent = 'Listening...'; }
      rec.onresult = (ev) => {
        const spoken = String(ev.results[0]?.[0]?.transcript || '').trim();
        restoreMusicVolume();
        if (spoken) runNpCommand(spoken);
      };
      rec.onerror = (e) => {
        restoreMusicVolume();
        if (npReply) npReply.textContent = `Mic error: ${e.error}`;
      };
      rec.onend = () => {
        micBtn?.classList.remove('listening');
        restoreMusicVolume();
      };
      try { rec.start(); } catch { micBtn?.classList.remove('listening'); restoreMusicVolume(); }
    }
    document.getElementById('np-btn-voice-cmd')?.addEventListener('click', captureForNp);
    document.getElementById('np-ai-bar-mic')?.addEventListener('click', captureForNp);

    // Global Ctrl+Shift+A shortcut to open OpenTune AI from anywhere
    document.getElementById('ai-floating-voice-close')?.addEventListener('click', () => {
      hideFloatingVoice();
      restoreMusicVolume();
    });
    document.addEventListener('keydown', (e) => {
      if (e.ctrlKey && e.shiftKey && e.key.toLowerCase() === 'a') {
        e.preventDefault();
        if (typeof navigateTo === 'function') navigateTo('ai');
        switchAiTab('chat');
        document.getElementById('ai-chat-input')?.focus();
      }
    });

    renderChatMessages();
    initSettings();
  }

  window.openTuneAi = {
    switchTab: switchAiTab,
    runAiDj: handleRunAiDj,
    analyzeCurrentLyrics: handleAnalyzeLyrics
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', bindEvents);
  } else {
    bindEvents();
  }
})();
