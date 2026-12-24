// Module-level long-press state so React re-renders never lose the active timer or click-suppression flag
const activePress = {
  timer: null,
  trackId: null,
  startX: 0,
  startY: 0,
  didLongPress: false,
  suppressClickUntil: 0,
};

function clearPressTimer() {
  if (activePress.timer) {
    clearTimeout(activePress.timer);
    activePress.timer = null;
  }
}

export function getTrackMenuProps(track, openTrackMenu) {
  if (!track || typeof openTrackMenu !== 'function') return {};

  return {
    onContextMenu: (e) => {
      e.preventDefault();
      e.stopPropagation();
      // Ignore native mobile touch contextmenu if our long-press already handled/suppressed it
      if (Date.now() < activePress.suppressClickUntil || activePress.didLongPress) {
        return;
      }
      openTrackMenu(track, e.clientX, e.clientY);
    },
    onTouchStart: (e) => {
      const t = e.touches?.[0];
      if (!t) return;
      clearPressTimer();
      activePress.didLongPress = false;
      activePress.trackId = track.id;
      activePress.startX = t.clientX;
      activePress.startY = t.clientY;
      activePress.timer = setTimeout(() => {
        activePress.timer = null;
        activePress.didLongPress = true;
        activePress.suppressClickUntil = Date.now() + 2000;
        window.__opentuneMenuTouchActive = true;
        try { navigator.vibrate?.(15); } catch {}
        openTrackMenu(track, activePress.startX, activePress.startY);
      }, 420);
    },
    onTouchMove: (e) => {
      if (!activePress.timer) return;
      const t = e.touches?.[0];
      if (!t) return;
      if (Math.abs(t.clientX - activePress.startX) > 12 || Math.abs(t.clientY - activePress.startY) > 12) {
        clearPressTimer();
      }
    },
    onTouchEnd: () => {
      clearPressTimer();
      if (activePress.didLongPress) {
        activePress.suppressClickUntil = Date.now() + 450;
        setTimeout(() => {
          window.__opentuneMenuTouchActive = false;
          activePress.didLongPress = false;
        }, 250);
      }
    },
    onTouchCancel: () => {
      clearPressTimer();
      if (!activePress.didLongPress) {
        window.__opentuneMenuTouchActive = false;
      }
    },
    onClickCapture: (e) => {
      if (activePress.didLongPress || Date.now() < activePress.suppressClickUntil) {
        e.preventDefault();
        e.stopPropagation();
        activePress.didLongPress = false;
        activePress.suppressClickUntil = 0;
      }
    },
  };
}
