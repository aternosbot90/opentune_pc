export function getTrackMenuProps(track, openTrackMenu) {
  if (!track || typeof openTrackMenu !== 'function') return {};
  let pressTimer = null;
  let startX = 0;
  let startY = 0;

  return {
    onContextMenu: (e) => {
      e.preventDefault();
      e.stopPropagation();
      openTrackMenu(track, e.clientX, e.clientY);
    },
    onTouchStart: (e) => {
      const t = e.touches?.[0];
      if (!t) return;
      startX = t.clientX;
      startY = t.clientY;
      clearTimeout(pressTimer);
      pressTimer = setTimeout(() => {
        pressTimer = null;
        openTrackMenu(track, startX, startY);
      }, 460);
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
    onTouchEnd: () => {
      if (pressTimer) {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
    },
    onTouchCancel: () => {
      if (pressTimer) {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
    },
  };
}
