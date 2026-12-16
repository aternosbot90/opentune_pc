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
    onUpdateChecking: () => {},
    onUpdateAvailable: () => {},
    onUpdateNotAvailable: () => {},
    onUpdateProgress: () => {},
    onUpdateDownloaded: () => {},
    onUpdateError: () => {},
    checkLocalTrackFile: () => Promise.resolve({ exists: false }),
    cacheTrackAudio: () => Promise.resolve({ ok: false }),
    getLocalPlaylists: () => Promise.resolve([]),
    saveLocalPlaylists: () => Promise.resolve({ ok: true }),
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

    // Native-style Bottom Navigation Bar synced with desktop sidebar routes
    const navBar = document.createElement('nav');
    navBar.className = 'mobile-bottom-nav';
    navBar.setAttribute('aria-label', 'Mobile Navigation');
    const navItems = [
      { view: 'home', label: 'Home', svg: '<svg viewBox="0 0 24 24"><path d="M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"/></svg>' },
      { view: 'search', label: 'Search', svg: '<svg viewBox="0 0 24 24"><path d="M15.5 14h-.79l-.28-.27A6.471 6.471 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/></svg>' },
      { view: 'playlists', label: 'Library', svg: '<svg viewBox="0 0 24 24"><path d="M15 6H3v2h12V6zm0 4H3v2h12v-2zM3 16h8v-2H3v2zM17 6v8.18c-.31-.11-.65-.18-1-.18-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3V8h3V6h-5z"/></svg>' },
      { view: 'settings', label: 'Settings', svg: '<svg viewBox="0 0 24 24"><path d="M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58c.18-.14.23-.41.12-.61l-1.92-3.32c-.12-.22-.37-.29-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54c-.04-.24-.24-.41-.48-.41h-3.84c-.24 0-.43.17-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96c-.22-.08-.47 0-.59.22L2.74 8.87c-.12.21-.08.47.12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58c-.18.14-.23.41-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32c.12-.22.07-.47-.12-.61l-2.01-1.58zM12 15.6c-1.98 0-3.6-1.62-3.6-3.6s1.62-3.6 3.6-3.6 3.6 1.62 3.6 3.6-1.62 3.6-3.6 3.6z"/></svg>' }
    ];
    const syncBottomNav = () => {
      const activeView = document.querySelector('.view.active')?.id?.replace(/^view-/, '') || 'home';
      const mapped = (activeView === 'liked' || activeView === 'history' || activeView === 'stats' || activeView === 'playlist-detail') ? 'playlists' : activeView;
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
    document.querySelectorAll('.view').forEach((v) => {
      viewObserver.observe(v, { attributes: true, attributeFilter: ['class'] });
    });

    const npEl = document.getElementById('now-playing-fullscreen');
    if (npEl) {
      const syncNpClass = () => document.body.classList.toggle('np-fullscreen-open', npEl.classList.contains('open'));
      new MutationObserver(syncNpClass).observe(npEl, { attributes: true, attributeFilter: ['class'] });
      syncNpClass();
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
