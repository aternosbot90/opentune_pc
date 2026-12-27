import React, { useEffect, useState } from 'react';

export default function SeekSlider({ currentTime, duration, style = 'wavy', isPlaying, onSeek }) {
  const [phase, setPhase] = useState(0);
  const [dragValue, setDragValue] = useState(null);
  const activeTime = dragValue !== null ? dragValue : currentTime;
  const pct = duration > 0 ? Math.max(0, Math.min(100, (activeTime / duration) * 100)) : 0;

  useEffect(() => {
    if (style !== 'wavy' || !isPlaying) return undefined;
    let raf;
    let last = performance.now();
    const tick = (now) => {
      const dt = (now - last) / 1000;
      if (dt >= 0.04) {
        last = now;
        setPhase((p) => (p + dt * 6.5) % (Math.PI * 200));
      }
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [style, isPlaying]);

  const W = 320;
  const xEnd = (pct / 100) * W;
  const strokeW = style === 'thick' ? 10 : style === 'simple' ? 2.5 : style === 'wavy' ? 4.5 : 4;

  let activePath = `M 0 10 L ${xEnd.toFixed(1)} 10`;
  if (style === 'wavy' && isPlaying && xEnd > 2) {
    activePath = 'M 0 10';
    for (let x = 4; x <= xEnd; x += 4) {
      const y = 10 + Math.sin(x * 0.22 - phase) * 3.4;
      activePath += ` L ${x.toFixed(1)} ${y.toFixed(2)}`;
    }
  }

  return (
    <div className="seek-wrap">
      <div className="wavy-track" aria-hidden="true">
        <svg viewBox="0 0 320 20" preserveAspectRatio="none">
          <path
            d={`M 0 10 L ${W} 10`}
            fill="none"
            stroke="rgba(255,255,255,0.22)"
            strokeWidth={strokeW}
            strokeLinecap="round"
          />
          <path
            d={activePath}
            fill="none"
            stroke={style === 'thick' ? 'rgba(255,255,255,0.95)' : '#ffffff'}
            strokeWidth={strokeW}
            strokeLinecap="round"
          />
        </svg>
        {style !== 'thick' && (
          <div
            className="wavy-thumb"
            style={{
              left: `${pct}%`,
              width: style === 'simple' ? 10 : 14,
              height: style === 'simple' ? 10 : 14,
            }}
          />
        )}
      </div>
      <input
        type="range"
        min="0"
        max={duration > 0 ? duration : 100}
        step="0.1"
        value={duration > 0 ? Math.min(duration, activeTime) : 0}
        onPointerDown={() => setDragValue(currentTime)}
        onChange={(e) => setDragValue(Number(e.target.value))}
        onPointerUp={(e) => {
          const val = Number(e.target.value);
          setDragValue(null);
          onSeek(val);
        }}
        onTouchEnd={(e) => {
          const val = Number(e.target.value);
          setDragValue(null);
          onSeek(val);
        }}
        onPointerCancel={() => setDragValue(null)}
        onBlur={() => setDragValue(null)}
        style={{ touchAction: 'none' }}
        className="seek-hit-input"
        aria-label="Seek"
      />
    </div>
  );
}
