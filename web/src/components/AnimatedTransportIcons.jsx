import React, { useEffect, useRef } from 'react';
import {
  PauseIcon,
  PlayIcon,
  Repeat1Icon,
  RepeatIcon,
  ShuffleIcon,
  SkipBackIcon,
  SkipForwardIcon,
} from '@animateicons/react/lucide';
import { playMotion } from '@icons-d2/animated';

export function AnimatedIcon({ children, active = false, pulse = 0, motionName = 'beat', className = '' }) {
  const wrapRef = useRef(null);
  useEffect(() => {
    if (!pulse && !active) return;
    const svg = wrapRef.current?.querySelector('svg');
    if (svg) {
      try { playMotion(svg, motionName); } catch {}
    }
  }, [pulse, active, motionName]);
  return (
    <span ref={wrapRef} className={className} style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>
      {children}
    </span>
  );
}

export function BcPlayPauseIcon({ playing, size = 28 }) {
  return playing ? (
    <PauseIcon size={size} animateOnTap animateOnHover />
  ) : (
    <PlayIcon size={size} animateOnTap animateOnHover />
  );
}

export function BcForwardIcon({ size = 24, pulse = 0 }) {
  return (
    <SkipForwardIcon key={`fwd-${pulse}`} size={size} animate={pulse > 0} animateOnTap animateOnHover />
  );
}

export function BcBackwardIcon({ size = 24, pulse = 0 }) {
  return (
    <SkipBackIcon key={`bwd-${pulse}`} size={size} animate={pulse > 0} animateOnTap animateOnHover />
  );
}

export function BcShuffleIcon({ size = 22, pulse = 0 }) {
  return (
    <ShuffleIcon key={`shuf-${pulse}`} size={size} animate={pulse > 0} animateOnTap animateOnHover />
  );
}

export function BcRepeatIcon({ size = 22, mode = 'none', pulse = 0 }) {
  return mode === 'one' ? (
    <Repeat1Icon key={`rep1-${pulse}`} size={size} animate={pulse > 0} animateOnTap animateOnHover />
  ) : (
    <RepeatIcon key={`rep-${pulse}`} size={size} animate={pulse > 0} animateOnTap animateOnHover />
  );
}
