import React, { useEffect, useImperativeHandle, useRef, useState } from 'react';
import { Maximize, Minimize, Pause, Play, Volume2, VolumeX } from 'lucide-react';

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
    onVideoError,
    hideControls = false,
  },
  ref
) {
  const wrapRef = useRef(null);
  const videoRef = useRef(null);
  const audioRef = useRef(null);
  const ytIframeRef = useRef(null);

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
  const [curTime, setCurTime] = useState(initialTime || 0);
  const [durTime, setDurTime] = useState(0);
  const [isFs, setIsFs] = useState(false);
  const [showHud, setShowHud] = useState(true);
  const [useProxyVideo, setUseProxyVideo] = useState(false);
  const [buffering, setBuffering] = useState(true);
  const [bufferSpeed, setBufferSpeed] = useState('');
  const [embedError, setEmbedError] = useState('');
  const hudTimerRef = useRef(null);
  const lastBufSampleRef = useRef({ time: 0, bufferedEnd: 0 });
  const startTimeForVideoRef = useRef({ id: '', start: 0 });
  if (startTimeForVideoRef.current.id !== videoId) {
    startTimeForVideoRef.current = { id: videoId, start: initialTime >= 3 ? Math.floor(initialTime) : 0 };
  }
  const embedStartSec = startTimeForVideoRef.current.start;

  const activeQuality = qualities.find((q) => q.height === selectedHeight)
    || qualities.find((q) => q.height <= 720)
    || qualities[0]
    || null;

  const isDirect = Boolean(activeQuality?.videoUrl && !embedFallback);
  const resolvedVideoSrc = isDirect
    ? (useProxyVideo && activeQuality.videoUrl.includes('googlevideo.com')
        ? `/api/audio?videoProxy=1&directUrl=${encodeURIComponent(activeQuality.videoUrl)}`
        : activeQuality.videoUrl)
    : '';
  const resolvedAudioSrc = isDirect && activeQuality?.audioUrl
    ? (useProxyVideo && activeQuality.audioUrl.includes('googlevideo.com')
        ? `/api/audio?id=${encodeURIComponent(videoId)}&directUrl=${encodeURIComponent(activeQuality.audioUrl)}&proxy=1`
        : activeQuality.audioUrl)
    : '';

  const bumpHud = () => {
    setShowHud(true);
    clearTimeout(hudTimerRef.current);
    hudTimerRef.current = setTimeout(() => setShowHud(false), 3200);
  };

  useEffect(() => {
    bumpHud();
    setUseProxyVideo(false);
    setBuffering(true);
    setBufferSpeed('');
    setEmbedError('');
    lastBufSampleRef.current = { time: Date.now(), bufferedEnd: 0 };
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
      const t = v.currentTime || 0;
      setCurTime(t);
      onTimeUpdate?.(t);
      if (a && activeQuality?.audioUrl && !v.paused && Math.abs(a.currentTime - t) > 0.35) {
        a.currentTime = t;
      }
    };
    const handleDur = () => {
      if (Number.isFinite(v.duration) && v.duration > 0) {
        setDurTime(v.duration);
        onDurationChange?.(v.duration);
      }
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

  // Auto-fallback: direct <video> -> /api/audio?videoProxy=1 -> YT.Player
  useEffect(() => {
    if (!isDirect) return;
    let started = false;
    const v = videoRef.current;
    if (!v) return;
    const markStarted = () => {
      started = true;
      setBuffering(false);
    };
    const onWaiting = () => setBuffering(true);
    const onProgress = () => {
      try {
        if (!v.buffered || v.buffered.length === 0) return;
        const bufEnd = v.buffered.end(v.buffered.length - 1);
        const now = Date.now();
        const prev = lastBufSampleRef.current;
        const dtSec = (now - prev.time) / 1000;
        const dBuf = bufEnd - prev.bufferedEnd;
        if (dtSec >= 0.4 && dBuf > 0.05) {
          // Estimate ~1.4 Mbps per 720p stream if bitrate unknown
          const estMbps = Math.max(0.2, Math.min(25, (dBuf / dtSec) * 1.4));
          const speedLabel = estMbps >= 1
            ? `${(estMbps / 8).toFixed(1)} MB/s`
            : `${Math.round((estMbps * 1024) / 8)} KB/s`;
          const pct = v.duration > 0 ? Math.min(100, Math.round((bufEnd / v.duration) * 100)) : 0;
          setBufferSpeed(pct > 0 ? `${speedLabel} • ${pct}%` : speedLabel);
          lastBufSampleRef.current = { time: now, bufferedEnd: bufEnd };
        }
      } catch {}
    };
    v.addEventListener('playing', markStarted);
    v.addEventListener('canplay', markStarted);
    v.addEventListener('waiting', onWaiting);
    v.addEventListener('progress', onProgress);
    const timer = setTimeout(() => {
      if (!started && (!v.readyState || v.readyState < 2)) {
        if (!useProxyVideo && activeQuality?.videoUrl?.includes('googlevideo.com')) {
          setUseProxyVideo(true);
        } else {
          onEmbedFallback?.();
        }
      }
    }, 6000);
    return () => {
      clearTimeout(timer);
      v.removeEventListener('playing', markStarted);
      v.removeEventListener('canplay', markStarted);
      v.removeEventListener('waiting', onWaiting);
      v.removeEventListener('progress', onProgress);
    };
  }, [isDirect, useProxyVideo, activeQuality?.videoUrl, onEmbedFallback]);

  const sendYtCmd = (func, args = []) => {
    try {
      ytIframeRef.current?.contentWindow?.postMessage(
        JSON.stringify({ event: 'command', func, args }),
        '*'
      );
    } catch {}
  };

  // Direct YouTube iframe postMessage listener (always renders cleanly without YT.Player DOM replacement)
  useEffect(() => {
    if (isDirect || !videoId) return;
    setBuffering(false);
    setMuted(false);

    const onMessage = (e) => {
      if (!String(e.origin || '').includes('youtube.com')) return;
      try {
        const msg = typeof e.data === 'string' ? JSON.parse(e.data) : e.data;
        if (msg?.event === 'onError') {
          const code = Number(msg?.info);
          if ([2, 5, 100, 101, 150].includes(code)) {
            if (onVideoError) {
              onVideoError(code);
            } else {
              setEmbedError(
                code === 101 || code === 150
                  ? 'This video is unavailable in your region or embed-restricted.'
                  : 'Video playback failed.'
              );
            }
          }
          return;
        }
        if (msg?.event === 'infoDelivery' && msg?.info) {
          if (typeof msg.info.currentTime === 'number') {
            setCurTime(msg.info.currentTime);
            onTimeUpdate?.(msg.info.currentTime);
          }
          if (typeof msg.info.duration === 'number' && msg.info.duration > 0) {
            setDurTime(msg.info.duration);
            onDurationChange?.(msg.info.duration);
          }
          if (typeof msg.info.playerState === 'number') {
            const isNowPlaying = msg.info.playerState === 1;
            setPlaying(isNowPlaying);
            onPlayingChange?.(isNowPlaying);
          }
        }
      } catch {}
    };
    window.addEventListener('message', onMessage);

    const listenTimer = setInterval(() => {
      try {
        ytIframeRef.current?.contentWindow?.postMessage(JSON.stringify({ event: 'listening' }), '*');
      } catch {}
    }, 1000);

    return () => {
      window.removeEventListener('message', onMessage);
      clearInterval(listenTimer);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isDirect, videoId]);

  const togglePlay = () => {
    bumpHud();
    if (isDirect && videoRef.current) {
      if (videoRef.current.paused) videoRef.current.play().catch(() => {});
      else videoRef.current.pause();
    } else {
      if (playing) {
        sendYtCmd('pauseVideo');
        setPlaying(false);
        onPlayingChange?.(false);
      } else {
        sendYtCmd('playVideo');
        setPlaying(true);
        onPlayingChange?.(true);
      }
    }
  };

  const seekTo = (sec) => {
    if (isDirect && videoRef.current) {
      videoRef.current.currentTime = sec;
      if (audioRef.current) audioRef.current.currentTime = sec;
    } else {
      sendYtCmd('seekTo', [sec, true]);
    }
    onTimeUpdate?.(sec);
  };

  const setQuality = (val) => {
    if (isDirect && qualities.length > 0) {
      const h = Number(val);
      const found = qualities.find((q) => q.height === h) || qualities[0];
      if (found) handleQualityChange(found);
    } else {
      const map = { 1080: 'hd1080', 720: 'hd720', 480: 'large', 360: 'medium', 240: 'small' };
      const qCode = map[Number(val)] || String(val || 'hd720');
      setYtQuality(qCode);
      sendYtCmd('setPlaybackQuality', [qCode]);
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

  useImperativeHandle(ref, () => ({
    togglePlay,
    seekTo,
    setQuality,
    toggleFullscreen,
  }));

  const handleSpeedChange = (nextSpeed) => {
    setSpeed(nextSpeed);
    bumpHud();
    if (isDirect && videoRef.current) {
      videoRef.current.playbackRate = nextSpeed;
      if (audioRef.current) audioRef.current.playbackRate = nextSpeed;
    } else {
      sendYtCmd('setPlaybackRate', [nextSpeed]);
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
    } else {
      sendYtCmd(next ? 'mute' : 'unMute');
      if (!next) sendYtCmd('playVideo');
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
        maxWidth: '100%',
        aspectRatio: isFs ? undefined : '16 / 9',
        height: isFs ? '100%' : 'auto',
        minHeight: isFs ? '100%' : 170,
        maxHeight: isFs ? '100%' : '100%',
        margin: '0 auto',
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
            src={resolvedVideoSrc}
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
            onError={() => {
              if (!useProxyVideo && activeQuality?.videoUrl?.includes('googlevideo.com')) {
                setUseProxyVideo(true);
              } else {
                onEmbedFallback?.();
              }
            }}
          />
          {resolvedAudioSrc && (
            <audio ref={audioRef} src={resolvedAudioSrc} preload="auto" />
          )}
        </>
      ) : (
        <iframe
          ref={ytIframeRef}
          title="Official Music Video"
          src={`https://www.youtube.com/embed/${encodeURIComponent(videoId)}?autoplay=1&mute=0&controls=0&modestbranding=1&rel=0&iv_load_policy=3&playsinline=1&enablejsapi=1&origin=${encodeURIComponent(typeof window !== 'undefined' ? window.location.origin : '')}${embedStartSec >= 3 ? `&start=${embedStartSec}` : ''}`}
          style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', border: 0 }}
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          allowFullScreen
          onLoad={() => {
            setBuffering(false);
            setPlaying(true);
            onPlayingChange?.(true);
            sendYtCmd('unMute');
            sendYtCmd('playVideo');
          }}
        />
      )}

      {(buffering || embedError) && (
        <div
          style={{
            position: 'absolute',
            inset: 0,
            display: 'flex',
            flexDirection: 'column',
            alignItems: 'center',
            justifyContent: 'center',
            gap: 8,
            pointerEvents: embedError ? 'auto' : 'none',
            background: embedError ? 'rgba(0,0,0,0.68)' : 'transparent',
            zIndex: 2,
          }}
        >
          {embedError ? (
            <>
              <div style={{ fontSize: '0.82rem', color: '#fff', fontWeight: 600 }}>{embedError}</div>
              <a
                href={`https://www.youtube.com/watch?v=${encodeURIComponent(videoId)}`}
                target="_blank"
                rel="noopener noreferrer"
                className="pill-btn compact-pill active"
                onClick={(e) => e.stopPropagation()}
              >
                Watch on YouTube
              </a>
            </>
          ) : (
            <div
              style={{
                background: 'rgba(14, 16, 22, 0.78)',
                color: '#fff',
                border: '1px solid rgba(255,255,255,0.16)',
                borderRadius: 999,
                padding: '5px 12px',
                fontSize: '0.75rem',
                fontWeight: 600,
                backdropFilter: 'blur(10px)',
              }}
            >
              {bufferSpeed
                ? `Buffering • ${bufferSpeed}`
                : useProxyVideo
                ? 'Buffering via proxy...'
                : 'Loading video stream...'}
            </div>
          )}
        </div>
      )}

      {/* Custom HUD (Speed, Quality, Mute, Fullscreen + Bottom Seekbar — shown in VideoView & Fullscreen, hidden inline in FullPlayer) */}
      {(!hideControls || isFs) && (
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          position: 'absolute',
          inset: 0,
          display: 'flex',
          flexDirection: 'column',
          justifyContent: 'space-between',
          padding: '10px 12px',
          background: (showHud || !playing)
            ? 'linear-gradient(180deg, rgba(0,0,0,0.52) 0%, transparent 28%, transparent 62%, rgba(0,0,0,0.72) 100%)'
            : 'transparent',
          opacity: (showHud || !playing) ? 1 : 0,
          transition: 'opacity 0.2s ease',
          pointerEvents: (showHud || !playing) ? 'auto' : 'none',
          zIndex: 3,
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
                  sendYtCmd('setPlaybackQuality', [nextQ]);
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

        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            background: 'rgba(14, 16, 22, 0.72)',
            border: '1px solid rgba(255,255,255,0.14)',
            borderRadius: 999,
            padding: '5px 12px',
            backdropFilter: 'blur(10px)',
          }}
        >
          <button
            type="button"
            onClick={togglePlay}
            aria-label={playing ? 'Pause video' : 'Play video'}
            style={{
              background: 'transparent',
              border: 'none',
              color: '#fff',
              display: 'grid',
              placeItems: 'center',
              padding: 2,
              cursor: 'pointer',
            }}
          >
            {playing ? <Pause size={16} fill="currentColor" /> : <Play size={16} fill="currentColor" />}
          </button>
          <span style={{ fontSize: '0.72rem', color: 'rgba(255,255,255,0.85)', fontVariantNumeric: 'tabular-nums', minWidth: 34 }}>
            {Math.floor(curTime / 60)}:{String(Math.floor(curTime % 60)).padStart(2, '0')}
          </span>
          <input
            type="range"
            min={0}
            max={Math.max(1, Math.floor(durTime || 100))}
            value={Math.min(Math.floor(curTime), Math.max(1, Math.floor(durTime || 100)))}
            onChange={(e) => {
              const sec = Number(e.target.value);
              setCurTime(sec);
              seekTo(sec);
              bumpHud();
            }}
            style={{ flex: 1, accentColor: 'var(--accent, #fa2d48)', cursor: 'pointer', height: 4 }}
          />
          <span style={{ fontSize: '0.72rem', color: 'rgba(255,255,255,0.72)', fontVariantNumeric: 'tabular-nums', minWidth: 34, textAlign: 'right' }}>
            {Math.floor(durTime / 60)}:{String(Math.floor(durTime % 60)).padStart(2, '0')}
          </span>
        </div>
      </div>
      )}
    </div>
  );
});

export default CustomVideoPlayer;
