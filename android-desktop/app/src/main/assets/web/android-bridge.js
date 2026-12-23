(function () {
  if (!window.AndroidBridge) return;

  let nextCallId = 1;
  const pendingCalls = new Map();

  window.__resolveAndroidCall = function (callId, resultJsonStr, errMsg) {
    const entry = pendingCalls.get(callId);
    if (!entry) return;
    pendingCalls.delete(callId);
    if (errMsg) {
      entry.reject(new Error(errMsg));
      return;
    }
    try {
      const parsed = typeof resultJsonStr === 'string' ? JSON.parse(resultJsonStr) : resultJsonStr;
      entry.resolve(parsed);
    } catch (_) {
      entry.resolve(resultJsonStr);
    }
  };

  function callNative(method, ...args) {
    return new Promise((resolve, reject) => {
      const id = 'ac_' + (nextCallId++);
      pendingCalls.set(id, { resolve, reject });
      try {
        window.AndroidBridge.invoke(id, method, JSON.stringify(args));
      } catch (e) {
        pendingCalls.delete(id);
        reject(e);
      }
    });
  }

  const eventListeners = new Map();
  function emitLocalEvent(channel, payload) {
    const list = eventListeners.get(channel) || [];
    list.forEach((cb) => {
      try { cb(payload); } catch (_) {}
    });
  }

  window.__emitAndroidEvent = function (channel, payloadJsonStr) {
    try {
      const parsed = typeof payloadJsonStr === 'string' ? JSON.parse(payloadJsonStr) : payloadJsonStr;
      emitLocalEvent(channel, parsed);
    } catch (_) {
      emitLocalEvent(channel, payloadJsonStr);
    }
  };

  const explicitHandlers = {
    getAppVersion: () => Promise.resolve(window.AndroidBridge.getAppVersion()),
    getHomeFeed: async () => {
      const res = await callNative('getHomeFeed');
      if (Array.isArray(res)) return res;
      if (res && Array.isArray(res.shelves)) return res.shelves;
      return [];
    },
    postTrackComment: (videoId, text, meta = {}) => callNative('postTrackComment', { videoId, text, ...meta }),
    openLoginWindow: async () => {
      const res = await callNative('openLoginWindow');
      if (res && res.success && res.profile) {
        emitLocalEvent('auth-changed', res.profile);
      }
      return res;
    },
    logout: async () => {
      const res = await callNative('logout');
      emitLocalEvent('auth-changed', { isLoggedIn: false });
      return res;
    },
    onAuthChanged: (cb) => {
      const arr = eventListeners.get('auth-changed') || [];
      arr.push(cb);
      eventListeners.set('auth-changed', arr);
    },
    onBatchDownloadProgress: (cb) => {
      const arr = eventListeners.get('batch-download-progress') || [];
      arr.push(cb);
      eventListeners.set('batch-download-progress', arr);
      return () => {
        const cur = eventListeners.get('batch-download-progress') || [];
        eventListeners.set('batch-download-progress', cur.filter((fn) => fn !== cb));
      };
    },
    onUpdateChecking: () => {},
    onUpdateAvailable: () => {},
    onUpdateNotAvailable: () => {},
    onUpdateProgress: () => {},
    onUpdateDownloaded: () => {},
    onUpdateError: () => {},
    getLocalPlaylists: () => Promise.resolve([]),
    saveLocalPlaylists: () => Promise.resolve({ ok: true }),
    transliterateLyricsHinglish: async (rawText) => {
      if (!rawText || typeof rawText !== 'string') return { success: false, text: rawText || '' };
      const devaRe = /[\u0900-\u097F]/;
      const urduRe = /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/;
      const gurRe = /[\u0A00-\u0A7F]/;
      const hasScript = (s) => devaRe.test(s) || urduRe.test(s) || gurRe.test(s);
      if (!hasScript(rawText)) return { success: true, text: rawText, convertedCount: 0 };

      const lines = rawText.split('\n').map((rawLine) => {
        const m = rawLine.match(/^((?:\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]\s*)+)(.*)$/);
        if (m) return { prefix: m[1], body: m[2], isMeta: false };
        if (/^\[[a-z]{1,4}:.*\]$/i.test(rawLine.trim())) return { prefix: rawLine, body: '', isMeta: true };
        return { prefix: '', body: rawLine, isMeta: false };
      });

      const targetIdx = [];
      let sl = 'hi';
      lines.forEach((p, idx) => {
        if (!p.isMeta && p.body && hasScript(p.body)) {
          if (gurRe.test(p.body)) sl = 'pa';
          else if (urduRe.test(p.body) && !devaRe.test(p.body)) sl = 'ur';
          targetIdx.push(idx);
        }
      });

      const devaCons = { क:'k',ख:'kh',ग:'g',घ:'gh',ङ:'ng',च:'ch',छ:'chh',ज:'j',झ:'jh',ञ:'ny',ट:'t',ठ:'th',ड:'d',ढ:'dh',ण:'n',त:'t',थ:'th',द:'d',ध:'dh',न:'n',प:'p',फ:'ph',ब:'b',भ:'bh',म:'m',य:'y',र:'r',ल:'l',व:'v',श:'sh',ष:'sh',स:'s',ह:'h',ळ:'l',क़:'q',ख़:'kh',ग़:'gh',ज़:'z',ड़:'r',ढ़:'rh',फ़:'f' };
      const devaVow = { अ:'a',आ:'aa',इ:'i',ई:'ee',उ:'u',ऊ:'oo',ऋ:'ri',ए:'e',ऐ:'ai',ओ:'o',औ:'au',ऑ:'o',ऍ:'e' };
      const devaMat = { ा:'aa',ि:'i',ी:'ee',ु:'u',ू:'oo',ृ:'ri',े:'e',ै:'ai',ो:'o',ौ:'au',ॉ:'o',ॅ:'e' };
      const offlineDeva = (s) => {
        let out = '';
        for (let i = 0; i < s.length; i++) {
          const ch = s[i], nx = s[i + 1];
          if (devaVow[ch]) out += devaVow[ch];
          else if (devaCons[ch]) {
            out += devaCons[ch];
            if (nx === '्') { i++; }
            else if (devaMat[nx]) { out += devaMat[nx]; i++; }
            else if (nx && (devaCons[nx] || devaVow[nx])) { out += 'a'; }
          } else if (ch === 'ं' || ch === 'ँ') out += 'n';
          else if (ch === 'ः') out += 'h';
          else out += ch;
        }
        return out;
      };
      const cleanLine = (s) => {
        const t = String(s || '')
          .replace(/[āĀ]/g, m => m === 'Ā' ? 'A' : 'a')
          .replace(/[īĪ]/g, m => m === 'Ī' ? 'I' : 'i')
          .replace(/[ūŪ]/g, m => m === 'Ū' ? 'U' : 'u')
          .replace(/[śṣŚṢ]/g, m => (m === 'Ś' || m === 'Ṣ') ? 'Sh' : 'sh')
          .replace(/[ṭṬ]/g, m => m === 'Ṭ' ? 'T' : 't')
          .replace(/[ḍḌ]/g, m => m === 'Ḍ' ? 'D' : 'd')
          .replace(/[ṇṅñṁṃṆṄÑṀṂ]/g, m => m === m.toUpperCase() ? 'N' : 'n')
          .normalize('NFKD').replace(/[\u0300-\u036F]/g, '')
          .replace(/\s+/g, ' ').trim();
        return t ? t.charAt(0).toUpperCase() + t.slice(1) : '';
      };

      for (let i = 0; i < targetIdx.length; i += 25) {
        const batch = targetIdx.slice(i, i + 25);
        const bodies = batch.map((idx) => lines[idx].body.replace(/<\d{1,2}:\d{2}(?:[.:]\d{1,3})?>/g, '').trim());
        let remote = null;
        try {
          const url = `https://translate.googleapis.com/translate_a/single?client=gtx&sl=${sl}&tl=en&dt=rm&q=${encodeURIComponent(bodies.join('\n'))}`;
          const resp = await fetch(url);
          if (resp.ok) {
            const data = await resp.json();
            const segs = Array.isArray(data?.[0]) ? data[0] : [];
            const joined = segs.map((s) => s?.[3] || s?.[2] || s?.[0] || '').join('');
            const split = joined.split('\n');
            if (split.length === bodies.length) remote = split;
          }
        } catch (_) {}
        batch.forEach((lineIdx, pos) => {
          let rom = remote?.[pos];
          if (!rom || hasScript(rom)) rom = offlineDeva(lines[lineIdx].body);
          lines[lineIdx].body = cleanLine(rom);
        });
      }
      return {
        success: true,
        text: lines.map((p) => (p.isMeta ? p.prefix : `${p.prefix}${p.body}`)).join('\n'),
        convertedCount: targetIdx.length
      };
    },
    minimizeWindow: () => Promise.resolve(),
    maximizeWindow: () => Promise.resolve(),
    closeWindow: () => Promise.resolve(),
    openExternalUrl: (url) => {
      try { window.open(url, '_blank'); } catch (_) {}
      return Promise.resolve();
    },
    checkForUpdates: async () => {
      const info = await callNative('checkForUpdates');
      if (info && info.updateAvailable && info.apkUrl) {
        const ok = window.confirm(
          `OpenTune PC v${info.latestVersion} is available (current: v${info.currentVersion}).\n\nDownload and install update now?`
        );
        if (ok) {
          await callNative('downloadUpdate', { apkUrl: info.apkUrl, apkName: info.apkName });
        }
      }
      return info;
    }
  };

  window.api = new Proxy(explicitHandlers, {
    get(target, prop) {
      if (prop in target) return target[prop];
      return (...args) => callNative(String(prop), ...args);
    }
  });

  window.__handleAndroidBack = function () {
    const np = document.getElementById('now-playing-fullscreen');
    if (np && np.classList.contains('open')) {
      document.getElementById('btn-collapse-now-playing')?.click();
      return true;
    }
    const openDialog = document.querySelector('m3e-dialog[open]');
    if (openDialog) {
      openDialog.removeAttribute('open');
      if (typeof openDialog.close === 'function') openDialog.close();
      return true;
    }
    const backBtn = document.getElementById('nav-back');
    if (backBtn && !backBtn.disabled) {
      backBtn.click();
      return true;
    }
    return false;
  };

  window.addEventListener('DOMContentLoaded', () => {
    document.body.classList.add('android-mobile');

    // Mobile slide-over drawer toggle & backdrop (placed inside .main-wrapper so z-index sits cleanly behind .sidebar)
    const backdrop = document.createElement('div');
    backdrop.className = 'mobile-drawer-backdrop';
    const mainWrapper = document.querySelector('.main-wrapper');
    const sidebarEl = document.querySelector('.sidebar');
    if (mainWrapper && sidebarEl) {
      mainWrapper.insertBefore(backdrop, sidebarEl);
    } else {
      document.body.appendChild(backdrop);
    }

    const closeDrawer = () => document.body.classList.remove('mobile-drawer-open');
    backdrop.addEventListener('click', closeDrawer);

    const toggleBtn = document.getElementById('mobile-nav-toggle') || document.getElementById('sidebar-collapse-btn');
    if (toggleBtn) {
      toggleBtn.addEventListener('click', (e) => {
        if (window.innerWidth <= 960) {
          e.preventDefault();
          e.stopPropagation();
          document.body.classList.toggle('mobile-drawer-open');
        }
      }, true);
    }

    document.querySelectorAll('.sidebar .nav-item, .sidebar .nav-btn, #rustle-sidebar-playlists').forEach((el) => {
      el.addEventListener('click', () => {
        if (window.innerWidth <= 960) closeDrawer();
      });
    });

    // Native-style Floating Bottom Navigation Toolbar synced with app/ Screens.MainScreens
    const navBar = document.createElement('nav');
    navBar.className = 'mobile-bottom-nav';
    navBar.setAttribute('aria-label', 'Mobile Navigation');
    const navItems = [
      { view: 'home', label: 'Home', svg: '<svg viewBox="0 0 24 24"><path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/></svg>' },
      { view: 'search', label: 'Search', svg: '<svg viewBox="0 0 24 24"><path d="M15.5 14h-.79l-.28-.27A6.471 6.471 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/></svg>' },
      { view: 'explore', label: 'Explore', svg: '<svg viewBox="0 0 24 24"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 17.93c-3.95-.49-7-3.85-7-7.93 0-.62.08-1.21.21-1.79L9 15v1c0 1.1.9 2 2 2v1.93zm6.9-2.54c-.26-.81-1-1.39-1.9-1.39h-1v-3c0-.55-.45-1-1-1H8v-2h2c.55 0 1-.45 1-1V7h2c1.1 0 2-.9 2-2v-.41c2.93 1.19 5 4.06 5 7.41 0 2.08-.8 3.97-2.1 5.39z"/></svg>' },
      { view: 'playlists', label: 'Library', svg: '<svg viewBox="0 0 24 24"><path d="M15 6H3v2h12V6zm0 4H3v2h12v-2zM3 16h8v-2H3v2zM17 6v8.18c-.31-.11-.65-.18-1-.18-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3V8h3V6h-5z"/></svg>' }
    ];
    // Native Android TopAppBar Search Action (switches to Search view and focuses input)
    const titlebarRight = document.querySelector('.titlebar-right');
    const notifBtn = document.getElementById('header-notif-btn');
    if (titlebarRight && !document.getElementById('mobile-header-search-btn')) {
      const searchActionBtn = document.createElement('m3e-icon-button');
      searchActionBtn.id = 'mobile-header-search-btn';
      searchActionBtn.className = 'header-action-btn mobile-only-btn';
      searchActionBtn.title = 'Search';
      searchActionBtn.setAttribute('aria-label', 'Search');
      searchActionBtn.innerHTML = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M15.5 14h-.79l-.28-.27A6.471 6.471 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/></svg>';
      searchActionBtn.addEventListener('click', () => {
        const searchNav = document.querySelector('.sidebar .nav-item[data-view="search"]');
        if (searchNav) searchNav.click();
        else if (typeof window.navigateTo === 'function') window.navigateTo('search');
        setTimeout(() => document.getElementById('search-input')?.focus(), 80);
      });
      titlebarRight.insertBefore(searchActionBtn, notifBtn || titlebarRight.firstChild);
    }

    const syncBottomNav = () => {
      const activeView = document.querySelector('.view-section.active')?.id?.replace(/^view-/, '') || 'home';
      document.body.classList.toggle('mobile-search-active', activeView === 'search');
      let mapped = activeView;
      if (activeView === 'charts') mapped = 'explore';
      else if (['liked', 'history', 'stats', 'playlist-detail', 'album-detail', 'artist-detail'].includes(activeView)) {
        mapped = 'playlists';
      }
      navBar.querySelectorAll('.mobile-bottom-nav-btn').forEach((b) => {
        b.classList.toggle('active', b.dataset.targetView === mapped);
      });
    };
    navItems.forEach((item, idx) => {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'mobile-bottom-nav-btn' + (idx === 0 ? ' active' : '');
      btn.dataset.targetView = item.view;
      btn.innerHTML = `${item.svg}<span>${item.label}</span>`;
      btn.addEventListener('click', () => {
        closeDrawer();
        const sidebarItem = document.querySelector(`.sidebar .nav-item[data-view="${item.view}"]`);
        if (sidebarItem) {
          sidebarItem.click();
        } else if (typeof window.navigateTo === 'function') {
          window.navigateTo(item.view);
        }
        syncBottomNav();
      });
      navBar.appendChild(btn);
    });
    document.body.appendChild(navBar);

    const viewObserver = new MutationObserver(() => syncBottomNav());
    document.querySelectorAll('.view-section').forEach((v) => {
      viewObserver.observe(v, { attributes: true, attributeFilter: ['class'] });
    });
    syncBottomNav();

    // Tap anywhere on MiniPlayer (outside buttons) to open Now Playing + swipe left/right to skip
    const playerBar = document.querySelector('.player-bar');
    if (playerBar) {
      let mpStartX = 0;
      let mpStartY = 0;
      let mpSwiped = false;
      playerBar.addEventListener('touchstart', (e) => {
        if (e.touches.length !== 1) return;
        mpStartX = e.touches[0].clientX;
        mpStartY = e.touches[0].clientY;
        mpSwiped = false;
      }, { passive: true });
      playerBar.addEventListener('touchend', (e) => {
        if (e.changedTouches.length !== 1) return;
        const dx = e.changedTouches[0].clientX - mpStartX;
        const dy = e.changedTouches[0].clientY - mpStartY;
        if (Math.abs(dx) > 56 && Math.abs(dx) > Math.abs(dy) * 1.4) {
          mpSwiped = true;
          if (dx < 0) {
            document.getElementById('btn-next')?.click();
          } else {
            document.getElementById('btn-prev')?.click();
          }
        }
      }, { passive: true });
      playerBar.addEventListener('click', (e) => {
        if (mpSwiped) { mpSwiped = false; return; }
        if (e.target.closest('button, m3e-icon-button, .ctrl-btn, .player-like-btn')) return;
        document.getElementById('player-thumb-trigger')?.click();
      });
    }

    const npEl = document.getElementById('now-playing-fullscreen');
    if (npEl) {
      const syncNpClass = () => document.body.classList.toggle('np-fullscreen-open', npEl.classList.contains('open'));
      new MutationObserver(syncNpClass).observe(npEl, { attributes: true, attributeFilter: ['class'] });
      syncNpClass();

      // Swipe down from topbar/grabber to collapse Now Playing
      let npStartY = 0;
      let npStartX = 0;
      npEl.addEventListener('touchstart', (e) => {
        if (e.touches.length !== 1) return;
        npStartY = e.touches[0].clientY;
        npStartX = e.touches[0].clientX;
      }, { passive: true });
      npEl.addEventListener('touchend', (e) => {
        if (e.changedTouches.length !== 1 || npEl.scrollTop > 10) return;
        const dy = e.changedTouches[0].clientY - npStartY;
        const dx = e.changedTouches[0].clientX - npStartX;
        if (dy > 90 && Math.abs(dy) > Math.abs(dx) * 1.5 && npStartY < 180) {
          document.getElementById('btn-collapse-now-playing')?.click();
        }
      }, { passive: true });
    }

    const audioEl = document.getElementById('audio-player');
    if (audioEl) {
      audioEl.addEventListener('play', () => {
        const title = document.getElementById('player-title')?.textContent || 'OpenTune PC';
        const artist = document.getElementById('player-artist')?.textContent || 'Playing music';
        callNative('setPlaybackNotification', { playing: true, title, artist }).catch(() => {});
      });
      audioEl.addEventListener('pause', () => {
        callNative('setPlaybackNotification', { playing: false }).catch(() => {});
      });
    }
    setTimeout(() => {
      callNative('checkForUpdates').then((info) => {
        if (info && info.updateAvailable && info.apkUrl) {
          if (window.confirm(`OpenTune PC v${info.latestVersion} is available! Download and install APK now?`)) {
            callNative('downloadUpdate', { apkUrl: info.apkUrl, apkName: info.apkName }).catch(() => {});
          }
        }
      }).catch(() => {});
    }, 3500);
  });
})();
