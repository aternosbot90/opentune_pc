export function getTrackMenuProps(track, openTrackMenu) {
  if (!track || typeof openTrackMenu !== 'function') return {};
  let pressTimer = null;
  let startX = 0;
  let startY = 0;
  let didLongPress = false;

  return {
    onContextMenu: (e) => {
      e.preventDefault();
      e.stopPropagation();
      openTrackMenu(track, e.clientX, e.clientY);
    },
    onTouchStart: (e) => {
      const t = e.touches?.[0];
      if (!t) return;
      didLongPress = false;
      startX = t.clientX;
      startY = t.clientY;
      clearTimeout(pressTimer);
      pressTimer = setTimeout(() => {
        pressTimer = null;
        didLongPress = true;
        try { navigator.vibrate?.(15); } catch {}
        openTrackMenu(track, startX, startY);
      }, 420);
    },
    onTouchMove: (e) => {
      if (!pressTimer) return;
      const t = e.touches?.[0];
      if (!t) return;
      if (Math.abs(t.clientX - startX) > 12 || Math.abs(t.clientY - startY) > 12) {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
    },
    onTouchEnd: (e) => {
      if (pressTimer) {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
      if (didLongPress) {
        e.preventDefault();
      }
    },
    onTouchCancel: () => {
      if (pressTimer) {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
      didLongPress = false;
    },
    onClickCapture: (e) => {
      if (didLongPress) {
        didLongPress = false;
        e.preventDefault();
        e.stopPropagation();
      }
    },
  };
}
