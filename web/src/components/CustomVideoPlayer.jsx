import React, { useEffect, useImperativeHandle, useRef, useState } from 'react';
import { Maximize, Minimize, Pause, Play, Volume2, VolumeX } from 'lucide-react';
import { loadYtIframeApi } from '../lib/media';

const SPEEDS = [0.5, 0.75, 1, 1.25, 1.5, 2];

const CustomVideoPlayer = React.forwardRef(function CustomVideoPlayer(
  {
    videoId,
    stream,
    embedFallback = false,
    initialTime = 0,
    onTimeUpdate,
    onDurationChange,
    onPlayingChange,
    onEmbedFallback,
  },
  ref
) {
  const wrapRef = useRef(null);
  const videoRef = useRef(null);
  const audioRef = useRef(null);
  const ytHostRef = useRef(null);
  const ytPlayerRef = useRef(null);

  const qualities = Array.isArray(stream?.qualities) && stream.qualities.length > 0
    ? stream.qualities
    : stream?.videoUrl
    ? [{ height: 720, label: 'Auto', videoUrl: stream.videoUrl, audioUrl: stream.audioUrl || '' }]
    : [];

  const [selectedHeight, setSelectedHeight] = useState(null);
  const [ytQuality, setYtQuality] = useState('hd720');
  const [speed, setSpeed] = useState(1);
  const [muted, setMuted] = useState(false);
  const [playing, setPlaying] = useState(true);
  const [isFs, setIsFs] = useState(false);
  const [showHud, setShowHud] = useState(true);
  const hudTimerRef = useRef(null);

  const activeQuality = qualities.find((q) => q.height === selectedHeight)
    || qualities.find((q) => q.height <= 720)
    || qualities[0]
    || null;

  const isDirect = Boolean(activeQuality?.videoUrl && !embedFallback);

  const bumpHud = () => {
    setShowHud(true);
    clearTimeout(hudTimerRef.current);
    hudTimerRef.current = setTimeout(() => setShowHud(false), 3200);
  };

  useEffect(() => {
    bumpHud();
    return () => clearTimeout(hudTimerRef.current);
  }, [videoId]);

  useEffect(() => {
    const onFsChange = () => setIsFs(Boolean(document.fullscreenElement));
    document.addEventListener('fullscreenchange', onFsChange);
    return () => document.removeEventListener('fullscreenchange', onFsChange);
  }, []);

  // Sync adaptive audio element to <video>
  useEffect(() => {
    const v = videoRef.current;
    const a = audioRef.current;
    if (!v || !isDirect) return;

    const syncAudioPlay = () => {
      setPlaying(true);
      onPlayingChange?.(true);
      if (a && activeQuality?.audioUrl) {
        if (Math.abs(a.currentTime - v.currentTime) > 0.25) a.currentTime = v.currentTime;
        a.playbackRate = v.playbackRate;
        a.muted = v.muted;
        a.play().catch(() => {});
      }
    };
    const syncAudioPause = () => {
      setPlaying(false);
      onPlayingChange?.(false);
      a?.pause();
    };
    const syncSeek = () => {
      if (a) a.currentTime = v.currentTime;
    };
    const syncRate = () => {
      if (a) a.playbackRate = v.playbackRate;
    };
    const syncVol = () => {
      if (a) {
        a.volume = v.volume;
        a.muted = v.muted;
      }
    };
    const handleTime = () => {
      onTimeUpdate?.(v.currentTime || 0);
      if (a && activeQuality?.audioUrl && !v.paused && Math.abs(a.currentTime - v.currentTime) > 0.35) {
        a.currentTime = v.currentTime;
      }
    };
    const handleDur = () => {
      if (Number.isFinite(v.duration) && v.duration > 0) onDurationChange?.(v.duration);
    };

    v.addEventListener('play', syncAudioPlay);
    v.addEventListener('pause', syncAudioPause);
    v.addEventListener('seeked', syncSeek);
    v.addEventListener('ratechange', syncRate);
    v.addEventListener('volumechange', syncVol);
    v.addEventListener('timeupdate', handleTime);
    v.addEventListener('durationchange', handleDur);
    v.addEventListener('loadedmetadata', handleDur);

    return () => {
      v.removeEventListener('play', syncAudioPlay);
      v.removeEventListener('pause', syncAudioPause);
      v.removeEventListener('seeked', syncSeek);
      v.removeEventListener('ratechange', syncRate);
      v.removeEventListener('volumechange', syncVol);
      v.removeEventListener('timeupdate', handleTime);
      v.removeEventListener('durationchange', handleDur);
      v.removeEventListener('loadedmetadata', handleDur);
    };
  }, [isDirect, activeQuality?.audioUrl, onTimeUpdate, onDurationChange, onPlayingChange]);

  // Auto-fallback to YouTube player if direct <video> stalls for >3.5s without playing
  useEffect(() => {
    if (!isDirect) return;
    let started = false;
    const v = videoRef.current;
    if (!v) return;
    const markStarted = () => { started = true; };
    v.addEventListener('playing', markStarted);
    v.addEventListener('canplay', markStarted);
    const timer = setTimeout(() => {
      if (!started && (!v.readyState || v.readyState < 2)) {
        onEmbedFallback?.();
      }
    }, 3500);
    return () => {
      clearTimeout(timer);
      v.removeEventListener('playing', markStarted);
      v.removeEventListener('canplay', markStarted);
    };
  }, [isDirect, activeQuality?.videoUrl, onEmbedFallback]);

  // YouTube IFrame API (controls: 0) when direct stream is unavailable
  useEffect(() => {
    if (isDirect || !videoId || !embedFallback) return;
    let cancelled = false;
    let pollId = null;

    loadYtIframeApi()
      .then((YT) => {
        if (cancelled || !ytHostRef.current) return;
        ytHostRef.current.innerHTML = '';
        const div = document.createElement('div');
        div.style.width = '100%';
        div.style.height = '100%';
        ytHostRef.current.appendChild(div);
        ytPlayerRef.current = new YT.Player(div, {
          width: '100%',
          height: '100%',
          videoId,
          playerVars: {
            autoplay: 1,
            controls: 0,
            modestbranding: 1,
            rel: 0,
            iv_load_policy: 3,
            playsinline: 1,
            origin: window.location.origin,
            start: Math.floor(initialTime || 0),
          },
          events: {
            onReady: (e) => {
              if (cancelled) return;
              try {
                e.target.setPlaybackRate(speed);
                e.target.setPlaybackQuality?.(ytQuality);
                if (muted) e.target.mute();
                e.target.playVideo?.();
                const d = e.target.getDuration?.() || 0;
                if (d > 0) onDurationChange?.(d);
                setTimeout(() => {
                  if (cancelled) return;
                  try {
                    const st = e.target.getPlayerState?.();
                    if (st !== 1 && st !== 3) {
                      e.target.mute();
                      setMuted(true);
                      e.target.playVideo?.();
                    }
                  } catch {}
                }, 600);
              } catch {}
            },
            onStateChange: (e) => {
              const st = e.data;
              const isNowPlaying = st === 1;
              setPlaying(isNowPlaying);
              onPlayingChange?.(isNowPlaying);
            },
          },
        });
        pollId = setInterval(() => {
          const p = ytPlayerRef.current;
          if (!p?.getCurrentTime) return;
          try {
            const t = p.getCurrentTime();
            const d = p.getDuration?.() || 0;
            if (Number.isFinite(t)) onTimeUpdate?.(t);
            if (d > 0) onDurationChange?.(d);
          } catch {}
        }, 400);
      })
      .catch(() => {});

    return () => {
      cancelled = true;
      clearInterval(pollId);
      try { ytPlayerRef.current?.destroy?.(); } catch {}
      ytPlayerRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isDirect, embedFallback, videoId]);

  const togglePlay = () => {
    bumpHud();
    if (isDirect && videoRef.current) {
      if (videoRef.current.paused) videoRef.current.play().catch(() => {});
      else videoRef.current.pause();
    } else if (ytPlayerRef.current) {
      try {
        const st = ytPlayerRef.current.getPlayerState?.();
        if (st === 1) ytPlayerRef.current.pauseVideo();
        else ytPlayerRef.current.playVideo();
      } catch {}
    }
  };

  const seekTo = (sec) => {
    if (isDirect && videoRef.current) {
      videoRef.current.currentTime = sec;
      if (audioRef.current) audioRef.current.currentTime = sec;
    } else if (ytPlayerRef.current?.seekTo) {
      try { ytPlayerRef.current.seekTo(sec, true); } catch {}
    }
    onTimeUpdate?.(sec);
  };

  useImperativeHandle(ref, () => ({
    togglePlay,
    seekTo,
  }));

  const handleSpeedChange = (nextSpeed) => {
    setSpeed(nextSpeed);
    bumpHud();
    if (isDirect && videoRef.current) {
      videoRef.current.playbackRate = nextSpeed;
      if (audioRef.current) audioRef.current.playbackRate = nextSpeed;
    } else if (ytPlayerRef.current?.setPlaybackRate) {
      try { ytPlayerRef.current.setPlaybackRate(nextSpeed); } catch {}
    }
  };

  const handleQualityChange = (qObj) => {
    bumpHud();
    if (isDirect && videoRef.current) {
      const prevTime = videoRef.current.currentTime || 0;
      const wasPlaying = !videoRef.current.paused;
      setSelectedHeight(qObj.height);
      requestAnimationFrame(() => {
        const v = videoRef.current;
        if (!v) return;
        const restore = () => {
          try { v.currentTime = prevTime; } catch {}
          if (audioRef.current) try { audioRef.current.currentTime = prevTime; } catch {}
          v.playbackRate = speed;
          if (wasPlaying) v.play().catch(() => {});
        };
        v.addEventListener('loadedmetadata', restore, { once: true });
      });
    } else {
      setSelectedHeight(qObj.height);
    }
  };

  const toggleMute = () => {
    const next = !muted;
    setMuted(next);
    bumpHud();
    if (isDirect && videoRef.current) {
      videoRef.current.muted = next;
      if (audioRef.current) audioRef.current.muted = next;
    } else if (ytPlayerRef.current) {
      try { next ? ytPlayerRef.current.mute() : ytPlayerRef.current.unMute(); } catch {}
    }
  };

  const toggleFullscreen = () => {
    bumpHud();
    const el = wrapRef.current;
    if (!el) return;
    if (document.fullscreenElement) {
      document.exitFullscreen().catch(() => {});
    } else {
      el.requestFullscreen?.().catch(() => {});
    }
  };

  return (
    <div
      ref={wrapRef}
      onMouseMove={bumpHud}
      onClick={togglePlay}
      style={{
        position: 'relative',
        width: '100%',
        aspectRatio: isFs ? undefined : '16 / 9',
        height: isFs ? '100%' : 'auto',
        minHeight: 200,
        maxHeight: isFs ? '100%' : 360,
        background: '#000',
        borderRadius: isFs ? 0 : 14,
        overflow: 'hidden',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        userSelect: 'none',
      }}
    >
      {isDirect ? (
        <>
          <video
            ref={videoRef}
            src={activeQuality.videoUrl}
            autoPlay
            playsInline
            muted={muted}
            style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', objectFit: 'contain' }}
            onLoadedMetadata={(e) => {
              e.currentTarget.playbackRate = speed;
              if (initialTime > 1 && initialTime < (e.currentTarget.duration || 9999)) {
                try { e.currentTarget.currentTime = initialTime; } catch {}
              }
            }}
            onError={() => onEmbedFallback?.()}
          />
          {activeQuality.audioUrl && (
            <audio ref={audioRef} src={activeQuality.audioUrl} preload="auto" />
          )}
        </>
      ) : (
        <div
          ref={ytHostRef}
          className="custom-yt-host"
          style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', pointerEvents: 'none' }}
        />
      )}

      {/* Custom Top/Bottom HUD (Speed, Quality, Mute, Fullscreen — no duplicate seekbar) */}
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          position: 'absolute',
          inset: 0,
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'space-between',
          padding: '8px 10px',
          background: showHud
            ? 'linear-gradient(180deg, rgba(0,0,0,0.45) 0%, transparent 32%, transparent 66%, rgba(0,0,0,0.58) 100%)'
            : 'transparent',
          opacity: showHud ? 1 : 0,
          transition: 'opacity 0.2s ease',
          pointerEvents: showHud ? 'auto' : 'none',
        }}
      >
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
            <select
              aria-label="Playback speed"
              value={speed}
              onChange={(e) => handleSpeedChange(Number(e.target.value))}
              style={{
                background: 'rgba(20, 22, 28, 0.78)',
                color: '#fff',
                border: '1px solid rgba(255,255,255,0.16)',
                borderRadius: 999,
                padding: '3px 8px',
                fontSize: '0.72rem',
                fontWeight: 600,
                backdropFilter: 'blur(10px)',
              }}
            >
              {SPEEDS.map((s) => (
                <option key={s} value={s} style={{ background: '#14161c', color: '#fff' }}>
                  {s}x
                </option>
              ))}
            </select>

            {isDirect && qualities.length > 0 ? (
              <select
                aria-label="Video quality"
                value={activeQuality?.height || ''}
                onChange={(e) => {
                  const found = qualities.find((q) => q.height === Number(e.target.value));
                  if (found) handleQualityChange(found);
                }}
                style={{
                  background: 'rgba(20, 22, 28, 0.78)',
                  color: '#fff',
                  border: '1px solid rgba(255,255,255,0.16)',
                  borderRadius: 999,
                  padding: '3px 8px',
                  fontSize: '0.72rem',
                  fontWeight: 600,
                  backdropFilter: 'blur(10px)',
                }}
              >
                {qualities.map((q) => (
                  <option key={q.height} value={q.height} style={{ background: '#14161c', color: '#fff' }}>
                    {q.label}
                  </option>
                ))}
              </select>
            ) : (
              <select
                aria-label="Video quality"
                value={ytQuality}
                onChange={(e) => {
                  const nextQ = e.target.value;
                  setYtQuality(nextQ);
                  bumpHud();
                  try { ytPlayerRef.current?.setPlaybackQuality?.(nextQ); } catch {}
                }}
                style={{
                  background: 'rgba(20, 22, 28, 0.78)',
                  color: '#fff',
                  border: '1px solid rgba(255,255,255,0.16)',
                  borderRadius: 999,
                  padding: '3px 8px',
                  fontSize: '0.72rem',
                  fontWeight: 600,
                  backdropFilter: 'blur(10px)',
                }}
              >
                {[
                  { id: 'hd1080', label: '1080p' },
                  { id: 'hd720', label: '720p' },
                  { id: 'large', label: '480p' },
                  { id: 'medium', label: '360p' },
                ].map((q) => (
                  <option key={q.id} value={q.id} style={{ background: '#14161c', color: '#fff' }}>
                    {q.label}
                  </option>
                ))}
              </select>
            )}
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <button
              type="button"
              onClick={toggleMute}
              aria-label={muted ? 'Unmute' : 'Mute'}
              style={{
                background: 'rgba(20, 22, 28, 0.78)',
                color: '#fff',
                border: '1px solid rgba(255,255,255,0.16)',
                borderRadius: 999,
                width: 28,
                height: 28,
                display: 'grid',
                placeItems: 'center',
              }}
            >
              {muted ? <VolumeX size={14} /> : <Volume2 size={14} />}
            </button>
            <button
              type="button"
              onClick={toggleFullscreen}
              aria-label="Fullscreen"
              style={{
                background: 'rgba(20, 22, 28, 0.78)',
                color: '#fff',
                border: '1px solid rgba(255,255,255,0.16)',
                borderRadius: 999,
                width: 28,
                height: 28,
                display: 'grid',
                placeItems: 'center',
              }}
            >
              {isFs ? <Minimize size={14} /> : <Maximize size={14} />}
            </button>
          </div>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <button
            type="button"
            onClick={togglePlay}
            aria-label={playing ? 'Pause video' : 'Play video'}
            style={{
              background: 'rgba(20, 22, 28, 0.72)',
              color: '#fff',
              border: '1px solid rgba(255,255,255,0.18)',
              borderRadius: '50%',
              width: 42,
              height: 42,
              display: 'grid',
              placeItems: 'center',
              backdropFilter: 'blur(10px)',
            }}
          >
            {playing ? <Pause size={18} fill="currentColor" /> : <Play size={18} fill="currentColor" style={{ marginLeft: 2 }} />}
          </button>
        </div>

        <div style={{ height: 4 }} />
      </div>
    </div>
  );
});

export default CustomVideoPlayer;
