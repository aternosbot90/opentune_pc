import React, { useEffect, useMemo, useRef, useState } from 'react';
import { AnimatePresence, motion, useDragControls } from 'framer-motion';
import {
  ArrowDown,
  ArrowUp,
  ChevronDown,
  Download,
  FileText,
  Gauge,
  Heart,
  Info,
  Languages,
  ListMusic,
  ListPlus,
  Maximize2,
  MessageSquare,
  Mic,
  Moon,
  MoreHorizontal,
  Palette,
  Pause,
  Pencil,
  Play,
  Radio,
  Repeat,
  Repeat1,
  Search,
  Share2,
  Shuffle,
  SkipBack,
  SkipForward,
  Sliders,
  Sparkles,
  ThumbsUp,
  Trash2,
  Video,
  X,
} from 'lucide-react';
import {
  ChevronDownIcon,
  DownloadIcon,
  HeartIcon,
  MicIcon,
  ShareIcon,
  SparklesIcon,
  VideoIcon,
} from '@animateicons/react/lucide';
import { usePlayer } from '../context/PlayerContext';
import { callAi } from '../lib/ai';
import { EQ_PRESETS, LYRICS_FONTS } from '../lib/constants';
import { fetchLyricsData, fmtTime, resolveVideoStreamClient, searchAllLyricsProviders, searchSongs } from '../lib/media';
import AiBotIcon from './AiBotIcon';
import ArtImage from './ArtImage';
import CustomVideoPlayer from './CustomVideoPlayer';
import {
  AnimatedIcon,
  BcBackwardIcon,
  BcForwardIcon,
  BcPlayPauseIcon,
  BcRepeatIcon,
  BcShuffleIcon,
} from './AnimatedTransportIcons';
import SeekSlider from './SeekSlider';
import StyledSelect from './StyledSelect';

export default function FullPlayer() {
  const {
    playerOpen,
    setPlayerOpen,
    currentTrack,
    isPlaying,
    isShuffle,
    setIsShuffle,
    repeatMode,
    cycleRepeat,
    currentTime,
    duration,
    seekTo,
    queue,
    queueIndex,
    nextUpIndex,
    liked,
    playlists,
    prefs,
    aiConfig,
    updatePref,
    sleepEndAt,
    sleepMinutesLeft,
    startSleepTimer,
    playTrack,
    startRadio,
    togglePlayback,
    playNext,
    playPrev,
    toggleLike,
    addTrackToPlaylist,
    openCreatePlaylist,
    clearQueue,
    moveQueueItem,
    removeFromQueue,
    downloadTrack,
    setActiveView,
    openArtist,
    pauseAll,
    registerInlineVideo,
    syncInlineVideo,
    resumeAudioAt,
    setSettingsOpen,
    setLoginOpen,
    googleToken,
    accountName,
    accountAvatar,
    triggerVoiceMic,
    toast,
  } = usePlayer();

  const [overlay, setOverlay] = useState('none'); // 'none' | 'lyrics' | 'queue' | 'video'
  const [npVideo, setNpVideo] = useState({ trackId: '', videoId: '', stream: null, loading: false, embed: false });
  const [vidTime, setVidTime] = useState(0);
  const [vidDuration, setVidDuration] = useState(0);
  const [vidPlaying, setVidPlaying] = useState(false);
  const [shufflePulse, setShufflePulse] = useState(0);
  const [prevPulse, setPrevPulse] = useState(0);
  const [nextPulse, setNextPulse] = useState(0);
  const [repeatPulse, setRepeatPulse] = useState(0);
  const [trackMeta, setTrackMeta] = useState({ trackId: '', views: 0, likes: 0, comments: [], loadingComments: false, loadingMoreComments: false, hasMore: false, sort: 'top' });
  const [commentDraft, setCommentDraft] = useState('');
  const [postingComment, setPostingComment] = useState(false);
  const [bestPartSec, setBestPartSec] = useState(null);
  const [showBestPart, setShowBestPart] = useState(false);
  const bestPartTimerRef = useRef(null);
  const dragControls = useDragControls();
  const customVideoRef = useRef(null);
  const prevOverlayRef = useRef('none');
  const videoTrackIdRef = useRef('');
  const latestVidRef = useRef({ time: 0, playing: false });
  latestVidRef.current = { time: vidTime, playing: vidPlaying };

  useEffect(() => {
    const prev = prevOverlayRef.current;
    prevOverlayRef.current = overlay;
    if (overlay === 'video') {
      videoTrackIdRef.current = currentTrack?.id || '';
      registerInlineVideo({
        togglePlay: () => customVideoRef.current?.togglePlay?.(),
        seekTo: (s) => customVideoRef.current?.seekTo?.(s),
      });
    } else if (prev === 'video') {
      registerInlineVideo(null);
      if (videoTrackIdRef.current && videoTrackIdRef.current === (currentTrack?.id || '')) {
        resumeAudioAt(latestVidRef.current.time, latestVidRef.current.playing);
      }
      videoTrackIdRef.current = '';
    }
    return () => {
      if (overlay === 'video') registerInlineVideo(null);
    };
  }, [overlay, currentTrack?.id, registerInlineVideo, resumeAudioAt]);

  const [menuOpen, setMenuOpen] = useState(false);
  const [editQueue, setEditQueue] = useState(false);
  const [menuSub, setMenuSub] = useState('root'); // 'root' | 'sleep' | 'playlist' | 'speed' | 'details'
  const [lyrics, setLyrics] = useState({ trackId: '', lines: [], plain: '', provider: '', loading: false });
  const [findLyricsOpen, setFindLyricsOpen] = useState(false);
  const [findTitle, setFindTitle] = useState('');
  const [findArtist, setFindArtist] = useState('');
  const [findResults, setFindResults] = useState([]);
  const [findSearching, setFindSearching] = useState(false);
  const [findProviderFilter, setFindProviderFilter] = useState('All');

  const runFindLyricsSearch = async (titleVal, artistVal) => {
    const t = String(titleVal || '').trim();
    if (!t || !currentTrack) return;
    setFindProviderFilter('All');
    setFindSearching(true);
    setFindResults([]);
    const items = await searchAllLyricsProviders(t, String(artistVal || '').trim(), duration || currentTrack.duration || 0, currentTrack.id || '');
    setFindResults(items);
    setFindSearching(false);
    if (items.length === 0) toast('No lyrics found from any provider');
  };
  const [editLyricsOpen, setEditLyricsOpen] = useState(false);
  const [editLyricsText, setEditLyricsText] = useState('');
  const [hinglishLoading, setHinglishLoading] = useState(false);
  const [animatedCover, setAnimatedCover] = useState({ trackId: '', url: '', ready: false });
  const animVideoRef = useRef(null);
  const activeLineRef = useRef(null);

  // Compute Best Part (chorus jump) from synced lyrics and show for 5 seconds
  useEffect(() => {
    clearTimeout(bestPartTimerRef.current);
    const lines = lyrics.lines || [];
    if (lines.length < 6) {
      setBestPartSec(null);
      setShowBestPart(false);
      return;
    }
    const counts = new Map();
    lines.forEach((l) => {
      const norm = String(l.text || '').toLowerCase().replace(/[^a-z0-9\s]/g, '').trim();
      if (norm.length >= 6) counts.set(norm, (counts.get(norm) || 0) + 1);
    });
    const chorusLine = lines.find((l, i) => {
      if (i < 2 || l.time < 15) return false;
      const norm = String(l.text || '').toLowerCase().replace(/[^a-z0-9\s]/g, '').trim();
      return (counts.get(norm) || 0) >= 2;
    });
    const targetSec = chorusLine ? Math.max(0, chorusLine.time - 0.3) : Math.max(0, lines[Math.floor(lines.length * 0.32)].time - 0.3);
    setBestPartSec(targetSec);
    setShowBestPart(true);
    bestPartTimerRef.current = setTimeout(() => setShowBestPart(false), 5000);
    return () => clearTimeout(bestPartTimerRef.current);
  }, [lyrics.trackId, lyrics.lines]);

  useEffect(() => {
    setNpVideo({ trackId: '', videoId: '', stream: null, loading: false, embed: false });
    setVidTime(0);
    setVidDuration(0);
    setVidPlaying(false);
    if (overlay === 'video') setOverlay('none');
    if (!currentTrack?.id || String(currentTrack.id).startsWith('itunes_')) {
      setTrackMeta({ trackId: '', views: 0, likes: 0, comments: [], loadingComments: false, loadingMoreComments: false, hasMore: false, sort: 'top' });
      return;
    }
    let cancelled = false;
    setTrackMeta({ trackId: currentTrack.id, views: 0, likes: 0, comments: [], loadingComments: false, loadingMoreComments: false, hasMore: false, sort: 'top' });
    fetch(`/api/comments?id=${encodeURIComponent(currentTrack.id)}&statsOnly=1`, { signal: AbortSignal.timeout(5000) })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (cancelled || !d?.ok) return;
        setTrackMeta((prev) => (prev.trackId === currentTrack.id ? { ...prev, views: d.views || 0, likes: d.likes || 0 } : prev));
      })
      .catch(() => {});
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentTrack?.id]);

  useEffect(() => {
    if (playerOpen && overlay === 'none' && animatedCover.url && animVideoRef.current) {
      animVideoRef.current.play?.().catch(() => {});
    }
  }, [playerOpen, overlay, animatedCover.url, animatedCover.ready]);

  const loadComments = async (sortOrder = trackMeta.sort) => {
    if (!currentTrack?.id || String(currentTrack.id).startsWith('itunes_')) return;
    const tid = currentTrack.id;
    setTrackMeta((prev) => ({ ...prev, sort: sortOrder, loadingComments: true }));
    try {
      const r = await fetch(`/api/comments?id=${encodeURIComponent(tid)}&sort=${encodeURIComponent(sortOrder)}`, {
        signal: AbortSignal.timeout(10000),
      });
      const d = r.ok ? await r.json() : null;
      setTrackMeta((prev) => (
        prev.trackId === tid
          ? {
              ...prev,
              views: d?.views || prev.views,
              likes: d?.likes || prev.likes,
              comments: Array.isArray(d?.comments) ? d.comments : [],
              hasMore: Boolean(d?.hasMore),
              loadingComments: false,
            }
          : prev
      ));
    } catch {
      setTrackMeta((prev) => ({ ...prev, loadingComments: false }));
    }
  };

  const loadMoreComments = async () => {
    if (!currentTrack?.id || trackMeta.loadingMoreComments || !trackMeta.hasMore) return;
    const tid = currentTrack.id;
    setTrackMeta((prev) => ({ ...prev, loadingMoreComments: true }));
    try {
      const r = await fetch(`/api/comments?id=${encodeURIComponent(tid)}&sort=${encodeURIComponent(trackMeta.sort)}&more=1`, {
        signal: AbortSignal.timeout(9000),
      });
      const d = r.ok ? await r.json() : null;
      setTrackMeta((prev) => {
        if (prev.trackId !== tid) return prev;
        const extra = Array.isArray(d?.comments) ? d.comments : [];
        const seen = new Set(prev.comments.map((c) => c.id));
        const merged = [...prev.comments, ...extra.filter((c) => !seen.has(c.id))];
        return {
          ...prev,
          comments: merged,
          hasMore: Boolean(d?.hasMore),
          loadingMoreComments: false,
        };
      });
    } catch {
      setTrackMeta((prev) => ({ ...prev, loadingMoreComments: false }));
    }
  };

  const postComment = async (e) => {
    e.preventDefault();
    const text = commentDraft.trim();
    if (!text || !currentTrack?.id || postingComment) return;
    if (!googleToken) {
      setLoginOpen(true);
      return;
    }
    setPostingComment(true);
    try {
      const r = await fetch(
        `https://www.googleapis.com/youtube/v3/commentThreads?part=snippet&access_token=${encodeURIComponent(googleToken)}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            snippet: {
              videoId: currentTrack.id,
              topLevelComment: {
                snippet: { textOriginal: text },
              },
            },
          }),
        }
      );
      const d = await r.json().catch(() => ({}));
      if (!r.ok || !d?.id) {
        const msg = d?.error?.message || `HTTP ${r.status}`;
        if (r.status === 401 || r.status === 403 || /permission|scope|insufficient/i.test(msg)) {
          toast('Reconnect Google to grant YouTube comment permission');
          setLoginOpen(true);
        } else {
          toast(`Could not post comment: ${msg}`);
        }
        return;
      }
      const sn = d?.snippet?.topLevelComment?.snippet || {};
      const newItem = {
        id: d.id,
        author: sn.authorDisplayName || accountName || 'You',
        authorAvatar: sn.authorProfileImageUrl || accountAvatar || '',
        text: sn.textOriginal || text,
        publishedTime: 'Just now',
        likeCount: '0',
        isPinned: false,
        isHearted: false,
      };
      setTrackMeta((prev) => ({ ...prev, comments: [newItem, ...prev.comments] }));
      setCommentDraft('');
      toast('Comment posted to YouTube!');
    } catch (err) {
      toast(`Comment failed: ${err.message}`);
    } finally {
      setPostingComment(false);
    }
  };

  const fmtCompact = (n) => {
    const num = Number(n || 0);
    if (!num) return '';
    if (num >= 1_000_000_000) return `${(num / 1_000_000_000).toFixed(1).replace(/\.0$/, '')}B`;
    if (num >= 1_000_000) return `${(num / 1_000_000).toFixed(1).replace(/\.0$/, '')}M`;
    if (num >= 1_000) return `${(num / 1_000).toFixed(1).replace(/\.0$/, '')}K`;
    return String(num);
  };

  const toggleInlineVideo = async () => {
    if (overlay === 'video') {
      setOverlay('none');
      return;
    }
    if (!currentTrack) return;
    setVidTime(currentTime || 0);
    setVidDuration(duration || 0);
    setOverlay('video');
    pauseAll();

    if (npVideo.trackId === currentTrack.id && (npVideo.stream?.videoUrl || npVideo.videoId)) {
      return;
    }

    setNpVideo({ trackId: currentTrack.id, videoId: '', stream: null, loading: true, embed: false, candidates: [], candidateIdx: 0, startTime: currentTime || 0 });
    try {
      const q = `${currentTrack.title} ${currentTrack.artist || ''} official video`.trim();
      const vids = await searchSongs(q, 'video', {
        gl: prefs?.contentCountry || 'IN',
        hl: prefs?.contentLang || 'en',
      });
      const cleanCoreTitle = String(currentTrack.title || '')
        .toLowerCase()
        .replace(/\([^)]*\)|\[[^\]]*\]/g, ' ')
        .replace(/\b(?:feat|ft|official|video|audio|lyrics|full|song)\b/g, ' ')
        .replace(/[^a-z0-9\s]/g, ' ')
        .trim();
      const titleWords = cleanCoreTitle.split(/\s+/).filter((w) => w.length >= 2);
      const matchingVids = (Array.isArray(vids) ? vids : []).filter((v) => {
        if (!v?.id) return false;
        if (!titleWords.length) return true;
        const vt = String(v.title || '').toLowerCase();
        const hits = titleWords.filter((w) => vt.includes(w)).length;
        return hits >= Math.max(1, Math.ceil(titleWords.length * 0.6));
      });
      const candidateIds = currentTrack.itemType === 'video' && currentTrack.id && !String(currentTrack.id).startsWith('itunes_')
        ? [currentTrack.id, ...matchingVids.map((v) => v.id).filter((id) => id !== currentTrack.id)]
        : matchingVids.map((v) => v.id);
      if (!String(currentTrack.id || '').startsWith('itunes_') && currentTrack.id && !candidateIds.includes(currentTrack.id)) {
        candidateIds.push(currentTrack.id);
      }
      const vidId = candidateIds[0] || '';
      if (!vidId) {
        setNpVideo({ trackId: currentTrack.id, videoId: '', stream: null, loading: false, embed: false, candidates: [], candidateIdx: 0, startTime: currentTime || 0 });
        toast('Official video not found');
        return;
      }
      const res = await resolveVideoStreamClient(vidId);

      if (res?.ok && res.videoUrl) {
        setNpVideo((prev) => ({ ...prev, trackId: currentTrack.id, videoId: vidId, stream: res, loading: false, embed: false, candidates: candidateIds, candidateIdx: 0 }));
      } else {
        setNpVideo((prev) => ({ ...prev, trackId: currentTrack.id, videoId: vidId, stream: null, loading: false, embed: true, candidates: candidateIds, candidateIdx: 0 }));
      }
    } catch {
      setNpVideo({ trackId: currentTrack.id, videoId: '', stream: null, loading: false, embed: false, candidates: [], candidateIdx: 0, startTime: 0 });
    }
  };

  const tryNextVideoCandidate = async () => {
    const candidates = npVideo.candidates || [];
    const nextIdx = (npVideo.candidateIdx || 0) + 1;
    if (nextIdx >= candidates.length || nextIdx >= 5) {
      toast('Video unavailable in your selected region — try Search Videos or switch Region in Settings');
      return;
    }
    const nextId = candidates[nextIdx];
    setNpVideo((prev) => ({ ...prev, videoId: nextId, stream: null, loading: true, embed: false, candidateIdx: nextIdx }));
    try {
      const res = await resolveVideoStreamClient(nextId);
      if (res?.ok && res.videoUrl) {
        setNpVideo((prev) => ({ ...prev, videoId: nextId, stream: res, loading: false, embed: false, candidateIdx: nextIdx }));
      } else {
        setNpVideo((prev) => ({ ...prev, videoId: nextId, stream: null, loading: false, embed: true, candidateIdx: nextIdx }));
      }
    } catch {
      setNpVideo((prev) => ({ ...prev, videoId: nextId, stream: null, loading: false, embed: true, candidateIdx: nextIdx }));
    }
  };

  useEffect(() => {
    const trackId = currentTrack?.id || '';
    const title = currentTrack?.title || '';
    const artist = currentTrack?.artist || '';
    const album = currentTrack?.album || '';
    if (!title && !album) {
      setAnimatedCover({ trackId: '', url: '', ready: false });
      return;
    }
    let cancelled = false;
    const ac = new AbortController();
    setAnimatedCover({ trackId, url: '', ready: false });
    const params = new URLSearchParams({ title, artist, album });
    fetch(`/api/animated-cover?${params.toString()}`, { signal: ac.signal })
      .then((r) => (r.ok ? r.json() : null))
      .then((data) => {
        if (cancelled) return;
        if (data?.url) {
          setAnimatedCover({ trackId, url: data.url, ready: false });
        }
      })
      .catch(() => {});
    return () => {
      cancelled = true;
      ac.abort();
    };
  }, [currentTrack?.id, currentTrack?.title, currentTrack?.artist, currentTrack?.album]);

  useEffect(() => {
    const v = animVideoRef.current;
    if (!v || !animatedCover.url) return;
    if (isPlaying) {
      v.play().catch(() => {});
    } else {
      v.pause();
    }
  }, [isPlaying, animatedCover.url, overlay]);

  const devanagariToHinglish = (str) => {
    const map = {
      'अ':'a','आ':'aa','इ':'i','ई':'ee','उ':'u','ऊ':'oo','ऋ':'ri','ए':'e','ऐ':'ai','ओ':'o','औ':'au','अं':'an','अः':'ah',
      'क':'k','ख':'kh','ग':'g','घ':'gh','ङ':'ng','च':'ch','छ':'chh','ज':'j','झ':'jh','ञ':'ny',
      'ट':'t','ठ':'th','ड':'d','ढ':'dh','ण':'n','त':'t','थ':'th','द':'d','ध':'dh','न':'n',
      'प':'p','फ':'ph','ब':'b','भ':'bh','म':'m','य':'y','र':'r','ल':'l','व':'v','श':'sh','ष':'sh','स':'s','ह':'h',
      'ा':'aa','ि':'i','ी':'ee','ु':'u','ू':'oo','े':'e','ै':'ai','ो':'o','ौ':'au','ं':'n','ः':'h','ँ':'n','्':'','\u093C':'',
      '०':'0','१':'1','२':'2','३':'3','४':'4','५':'5','६':'6','७':'7','८':'8','९':'9','।':'.',
      'ਅ':'a','ਆ':'aa','ਇ':'i','ਈ':'ee','ਉ':'u','ਊ':'oo','ਏ':'e','ਐ':'ai','ਓ':'o','ਔ':'au',
      'ਕ':'k','ਖ':'kh','ਗ':'g','ਘ':'gh','ਚ':'ch','ਛ':'chh','ਜ':'j','ਝ':'jh','ਟ':'t','ਠ':'th','ਡ':'d','ਢ':'dh','ਣ':'n',
      'ਤ':'t','ਥ':'th','ਦ':'d','ਧ':'dh','ਨ':'n','ਪ':'p','ਫ':'ph','ਬ':'b','ਭ':'bh','ਮ':'m','ਯ':'y','ਰ':'r','ਲ':'l','ਵ':'v','ਸ':'s','ਹ':'h','ਸ਼':'sh',
      'ਾ':'aa','ਿ':'i','ੀ':'ee','ੁ':'u','ੂ':'oo','ੇ':'e','ੈ':'ai','ੋ':'o','ੌ':'au','ੰ':'n','ੱ':'','\u0A3C':'',
    };
    return String(str || '').split('').map((ch) => map[ch] ?? ch).join('');
  };

  const handleConvertHinglish = async () => {
    const src = editLyricsText.trim();
    if (!src) return toast('No lyrics to convert');
    setHinglishLoading(true);
    const parsedRows = src.split(/\r?\n/).map((line) => {
      const m = line.match(/^(\s*(?:\[\d{1,2}:\d{2}(?:\.\d{1,3})?\]\s*)+)(.*)$/);
      return m ? { ts: m[1], text: m[2] } : { ts: '', text: line };
    });
    const textOnly = parsedRows.map((r) => r.text).join('\n');
    const reattachTimestamps = (converted) => {
      const outLines = String(converted || '').split(/\r?\n/);
      return parsedRows
        .map((r, idx) => `${r.ts}${(outLines[idx] ?? r.text).replace(/^(\s*\[\d{1,2}:\d{2}(?:\.\d{1,3})?\]\s*)+/, '')}`)
        .join('\n');
    };
    try {
      const effectiveCfg = aiConfig?.provider === 'opentune_mini'
        ? { ...aiConfig, provider: 'pollinations', model: 'openai-fast' }
        : aiConfig;
      const reply = await callAi(
        effectiveCfg,
        [
          {
            role: 'system',
            content: 'Convert each line of the given song lyrics into natural Hinglish (Roman script). Keep the exact same number of lines and line order. Output ONLY the converted lines, no commentary.',
          },
          { role: 'user', content: textOnly },
        ],
        0.3
      );
      const clean = String(reply || '').trim();
      const cleanLines = clean.split(/\r?\n/);
      if (clean && !clean.includes('OpenTune Mini') && cleanLines.length >= Math.max(1, Math.floor(parsedRows.length * 0.7))) {
        setEditLyricsText(reattachTimestamps(clean));
        toast('Converted to Hinglish (timestamps preserved)');
        return;
      }
      throw new Error('Fallback to offline Hinglish');
    } catch {
      const local = reattachTimestamps(devanagariToHinglish(textOnly));
      setEditLyricsText(local);
      toast('Converted using offline Hinglish transliterator (timestamps preserved)');
    } finally {
      setHinglishLoading(false);
    }
  };

  const isLiked = currentTrack && liked.some((x) => x.id === currentTrack.id);
  const nextTrack = queue[queueIndex + 1];
  const totalQueueSec = useMemo(() => queue.reduce((s, t) => s + (Number(t.duration) || 0), 0), [queue]);

  const parseCustomLyrics = (raw) => {
    const lines = [];
    String(raw || '').split(/\r?\n/).forEach((row) => {
      const m = row.match(/^\s*\[(\d{1,2}):(\d{2}(?:\.\d{1,3})?)\]\s*(.*)$/);
      if (m) {
        const time = Number(m[1]) * 60 + Number(m[2]);
        const text = m[3].trim();
        if (text) lines.push({ time, text });
      }
    });
    return lines.length
      ? { lines: lines.sort((a, b) => a.time - b.time), plain: '', provider: 'Custom' }
      : { lines: [], plain: String(raw || '').trim(), provider: 'Custom' };
  };

  const loadLyrics = async (force = false, customTitle = '', customArtist = '') => {
    if (!currentTrack) return;
    if (!force && !customTitle && lyrics.trackId === currentTrack.id && (lyrics.lines.length || lyrics.plain)) return;
    if (!force && !customTitle) {
      const saved = localStorage.getItem(`opentune_web_custom_lyrics_${currentTrack.id}`);
      if (saved) {
        const parsed = parseCustomLyrics(saved);
        setLyrics({ ...parsed, trackId: currentTrack.id, loading: false });
        return;
      }
    }
    setLyrics({ trackId: currentTrack.id, lines: [], plain: '', provider: '', loading: true });
    const data = await fetchLyricsData(
      customTitle || currentTrack.title,
      customArtist !== '' ? customArtist : currentTrack.artist,
      prefs.lyricsProvider || 'auto',
      currentTrack.duration,
      currentTrack.id || ''
    );
    setLyrics({ ...data, trackId: currentTrack.id, loading: false });
  };

  useEffect(() => {
    if (currentTrack) {
      setFindTitle(currentTrack.title || '');
      setFindArtist(currentTrack.artist || '');
      setFindLyricsOpen(false);
      setEditLyricsOpen(false);
    }
  }, [currentTrack?.id]);

  useEffect(() => {
    if (playerOpen && overlay === 'lyrics' && currentTrack) {
      loadLyrics(false);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [playerOpen, overlay, currentTrack?.id]);

  const activeLyricIdx = useMemo(() => {
    if (!lyrics.lines.length) return -1;
    const t = currentTime + (prefs.lyricsOffset || 0);
    let idx = -1;
    for (let i = 0; i < lyrics.lines.length; i++) {
      if (t >= lyrics.lines[i].time) idx = i;
      else break;
    }
    return idx;
  }, [lyrics.lines, currentTime, prefs.lyricsOffset]);

  useEffect(() => {
    if (overlay === 'lyrics' && activeLineRef.current) {
      activeLineRef.current.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, [activeLyricIdx, overlay]);

  const handleShare = async () => {
    if (!currentTrack) return;
    const url = currentTrack.id.startsWith('itunes_')
      ? location.href
      : `https://music.youtube.com/watch?v=${currentTrack.id}`;
    try {
      if (navigator.share) await navigator.share({ title: currentTrack.title, text: `${currentTrack.title} - ${currentTrack.artist || ''}`, url });
      else { await navigator.clipboard.writeText(url); toast('Link copied'); }
    } catch {}
  };

  const toggleOverlay = (mode) => setOverlay((prev) => (prev === mode ? 'none' : mode));
  const openMenu = () => { setMenuSub('root'); setMenuOpen(true); };

  return (
    <AnimatePresence>
      {currentTrack && (playerOpen || overlay === 'video') && (
        <motion.div
          key="player-sheet-backdrop"
          className="sheet-backdrop player-sheet-backdrop"
          initial={{ opacity: 0 }}
          animate={{ opacity: playerOpen ? 1 : 0 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.22 }}
          style={{ pointerEvents: playerOpen ? 'auto' : 'none' }}
          aria-hidden={!playerOpen}
          onClick={(e) => { if (e.target === e.currentTarget) setPlayerOpen(false); }}
        >
          <motion.div
            key="player-card"
            className="sheet-card player-card"
            initial={{ y: '100%' }}
            animate={{ y: playerOpen ? 0 : '100%' }}
            exit={{ y: '100%' }}
            transition={{ type: 'spring', stiffness: 320, damping: 32 }}
            style={{ pointerEvents: playerOpen ? 'auto' : 'none' }}
            drag={playerOpen ? 'y' : false}
            dragControls={dragControls}
            dragListener={false}
            dragConstraints={{ top: 0, bottom: 0 }}
            dragElastic={{ top: 0, bottom: 0.35 }}
            onDragEnd={(_, info) => {
              if (info.offset.y > 120 || info.velocity.y > 600) setPlayerOpen(false);
            }}
          >
            {/* Dynamic Album-Art Background */}
            <div className="np-bg-layer" aria-hidden="true">
              <ArtImage src={currentTrack.thumbnail} fallback={currentTrack.rawThumbnail} alt="" />
              <div className="np-bg-glow" />
              <div className="np-bg-scrim" />
            </div>

            <div className="np-content">
              <div className="np-drag-handle" onPointerDown={(e) => dragControls.start(e)} style={{ touchAction: 'none', cursor: 'grab' }} />

              {/* Top Bar */}
              <div className="sheet-head">
                <button type="button" className="icon-btn glass-icon" aria-label="Collapse" onClick={() => setPlayerOpen(false)}>
                  <ChevronDownIcon size={22} animateOnHover animateOnTap />
                </button>
                <div className="np-topbar-center" onPointerDown={(e) => dragControls.start(e)} style={{ touchAction: 'none' }}>
                  <span className="np-topbar-label">
                    {sleepEndAt === -1
                      ? 'Sleep: End of song'
                      : sleepMinutesLeft > 0
                      ? `Sleep: ${sleepMinutesLeft}m`
                      : 'Now Playing'}
                  </span>
                  <span className="np-topbar-sub">{currentTrack.title}</span>
                </div>
                <button type="button" className="icon-btn glass-icon" aria-label="Download" onClick={() => downloadTrack(currentTrack)}>
                  <DownloadIcon size={19} animateOnHover animateOnTap />
                </button>
              </div>

              {/* Mutually Exclusive Animated Stage Slot */}
              <div className="np-stage-slot" onPointerDownCapture={(e) => e.stopPropagation()}>
                <AnimatePresence mode="wait">
                  {overlay === 'none' && (
                    <motion.div
                      key="stage-art"
                      className="np-art-stage"
                      initial={{ opacity: 0, scale: 0.9 }}
                      animate={{ opacity: 1, scale: 1 }}
                      exit={{ opacity: 0, scale: 0.92 }}
                      transition={{ duration: 0.24, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-art-glow-halo" aria-hidden="true" />
                      <motion.div
                        animate={{ scale: isPlaying ? 1 : 0.91 }}
                        transition={{ type: 'spring', stiffness: 280, damping: 24 }}
                        className="np-art-frame"
                        onDoubleClick={(e) => {
                          const rect = e.currentTarget.getBoundingClientRect();
                          const isRight = (e.clientX - rect.left) >= rect.width / 2;
                          const target = isRight
                            ? Math.min(duration || currentTime + 5, currentTime + 5)
                            : Math.max(0, currentTime - 5);
                          seekTo(target);
                          toast(isRight ? 'Forward +5s' : 'Backward -5s');
                        }}
                      >
                        <ArtImage
                          src={currentTrack.thumbnail}
                          fallback={currentTrack.rawThumbnail}
                          alt={currentTrack.title}
                          className="np-art"
                          loading="eager"
                        />
                        {animatedCover.url && animatedCover.trackId === currentTrack.id && (
                          <video
                            ref={animVideoRef}
                            src={animatedCover.url}
                            className={`np-art np-animated-cover${animatedCover.ready ? ' ready' : ''}`}
                            autoPlay
                            loop
                            muted
                            playsInline
                            preload="auto"
                            onLoadedData={() => {
                              setAnimatedCover((prev) => ({ ...prev, ready: true }));
                              animVideoRef.current?.play?.().catch(() => {});
                            }}
                            onCanPlay={() => {
                              setAnimatedCover((prev) => ({ ...prev, ready: true }));
                              animVideoRef.current?.play?.().catch(() => {});
                            }}
                            onError={() => setAnimatedCover({ trackId: currentTrack.id, url: '', ready: false })}
                          />
                        )}
                      </motion.div>
                    </motion.div>
                  )}

                  {overlay === 'lyrics' && (
                    <motion.div
                      key="stage-lyrics"
                      className="np-overlay-stage"
                      initial={{ opacity: 0, y: 18 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -14 }}
                      transition={{ duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-overlay-head">
                        <div>
                          <strong>Synced Lyrics</strong>
                          <span className="lyrics-provider-badge">
                            {lyrics.loading
                              ? 'Loading...'
                              : lyrics.provider
                              ? `${lyrics.provider}${lyrics.lines.length ? ' • Synced' : ' • Plain'}`
                              : 'Not found'}
                          </span>
                        </div>
                        <div className="btn-row wrap">
                          {showBestPart && bestPartSec !== null && (
                            <button
                              type="button"
                              className="pill-btn compact-pill active"
                              onClick={() => {
                                seekTo(bestPartSec);
                                setShowBestPart(false);
                                toast(`Jumped to Best Part (${fmtTime(bestPartSec)})`);
                              }}
                            >
                              <Sparkles size={12} /> Best Part
                            </button>
                          )}
                          <button
                            type="button"
                            className={`pill-btn compact-pill ${findLyricsOpen ? 'active' : ''}`}
                            onClick={() => {
                              const nextOpen = !findLyricsOpen;
                              setFindLyricsOpen(nextOpen);
                              setEditLyricsOpen(false);
                              const t = currentTrack.title || '';
                              const a = currentTrack.artist || '';
                              setFindTitle(t);
                              setFindArtist(a);
                              if (nextOpen && t.trim()) {
                                runFindLyricsSearch(t, a);
                              } else {
                                setFindResults([]);
                              }
                            }}
                          >
                            <Search size={12} /> Find
                          </button>
                          <button
                            type="button"
                            className={`pill-btn compact-pill ${editLyricsOpen ? 'active' : ''}`}
                            onClick={() => {
                              setEditLyricsOpen((v) => !v);
                              setFindLyricsOpen(false);
                              const existing = localStorage.getItem(`opentune_web_custom_lyrics_${currentTrack.id}`)
                                || (lyrics.lines.length
                                  ? lyrics.lines.map((l) => `[${String(Math.floor(l.time / 60)).padStart(2, '0')}:${(l.time % 60).toFixed(2).padStart(5, '0')}] ${l.text}`).join('\n')
                                  : lyrics.plain || '');
                              setEditLyricsText(existing);
                            }}
                          >
                            <Pencil size={12} /> Edit
                          </button>
                          <button type="button" className="pill-btn compact-pill" onClick={() => loadLyrics(true)}>Reload</button>
                          <button
                            type="button"
                            className="pill-btn compact-pill"
                            title="Switch Lyrics Font"
                            onClick={() => {
                              const idx = LYRICS_FONTS.findIndex((f) => f.id === (prefs.lyricsFont || 'default'));
                              const next = LYRICS_FONTS[(idx + 1) % LYRICS_FONTS.length];
                              updatePref('lyricsFont', next.id);
                              toast(`Lyrics Font: ${next.label}`);
                            }}
                          >
                            Aa {(LYRICS_FONTS.find((f) => f.id === (prefs.lyricsFont || 'default')) || LYRICS_FONTS[0]).label.split(' ')[0]}
                          </button>
                          <button
                            type="button"
                            className="pill-btn compact-pill"
                            onClick={() => { setPlayerOpen(false); setActiveView('ai'); }}
                          >
                            Translate
                          </button>
                        </div>
                      </div>
                      {findLyricsOpen && (
                        <form
                          className="glass-card pad stack"
                          style={{ marginBottom: 10, padding: 10, gap: 8 }}
                          onSubmit={async (e) => {
                            e.preventDefault();
                            await runFindLyricsSearch(findTitle, findArtist);
                          }}
                        >
                          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                            <input
                              type="text"
                              placeholder="Song title"
                              value={findTitle}
                              onChange={(e) => setFindTitle(e.target.value)}
                              style={{ flex: 1, minWidth: 120 }}
                            />
                            <input
                              type="text"
                              placeholder="Artist"
                              value={findArtist}
                              onChange={(e) => setFindArtist(e.target.value)}
                              style={{ flex: 1, minWidth: 100 }}
                            />
                            <button type="submit" className="primary-btn compact" disabled={findSearching}>
                              {findSearching ? 'Searching...' : 'Search'}
                            </button>
                          </div>
                          {findSearching && (
                            <div className="muted" style={{ fontSize: '0.74rem' }}>
                              Searching YouTube Music, BetterLyrics, LRCLIB, NetEase, KuGou &amp; Lyrics.ovh...
                            </div>
                          )}
                          {!findSearching && (
                            <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                              {['All', 'YouTube Music', 'BetterLyrics', 'LRCLIB', 'NetEase', 'KuGou', 'Lyrics.ovh'].map((prov) => {
                                const cnt = prov === 'All'
                                  ? findResults.length
                                  : findResults.filter((r) => (r.provider || 'LRCLIB') === prov).length;
                                const active = findProviderFilter === prov;
                                return (
                                  <button
                                    key={prov}
                                    type="button"
                                    className={`pill-btn compact-pill ${active ? 'active' : ''}`}
                                    style={{ opacity: prov !== 'All' && cnt === 0 ? 0.55 : 1, fontSize: '0.72rem', padding: '3px 9px' }}
                                    onClick={() => setFindProviderFilter(prov)}
                                  >
                                    {prov} ({cnt})
                                  </button>
                                );
                              })}
                            </div>
                          )}
                          {findResults.length > 0 && (
                            <div style={{ display: 'flex', flexDirection: 'column', gap: 6, maxHeight: 200, overflowY: 'auto', marginTop: 4 }}>
                              {findResults
                                .filter((r) => findProviderFilter === 'All' || (r.provider || 'LRCLIB') === findProviderFilter)
                                .map((resItem, idx) => (
                                <button
                                  key={`${resItem.provider}-${idx}`}
                                  type="button"
                                  className="android-srow"
                                  style={{
                                    padding: '8px 10px',
                                    borderRadius: 10,
                                    background: 'rgba(255,255,255,0.06)',
                                    display: 'flex',
                                    flexDirection: 'column',
                                    alignItems: 'flex-start',
                                    gap: 3,
                                    textAlign: 'left',
                                  }}
                                  onClick={() => {
                                    const rawToSave = resItem.syncedLyrics || resItem.plainLyrics || '';
                                    if (rawToSave) {
                                      try {
                                        localStorage.setItem(`opentune_web_custom_lyrics_${currentTrack.id}`, rawToSave);
                                      } catch {}
                                    }
                                    const nextLines = resItem.lines || [];
                                    setLyrics({
                                      trackId: currentTrack.id,
                                      lines: nextLines,
                                      plain: resItem.plainLyrics || '',
                                      provider: resItem.provider || 'Selected',
                                      loading: false,
                                    });
                                    window.dispatchEvent(new CustomEvent('opentune:lyrics-updated', { detail: { trackId: currentTrack.id, lines: nextLines } }));
                                    setFindLyricsOpen(false);
                                    toast(`Applied lyrics from ${resItem.provider}`);
                                  }}
                                >
                                  <div style={{ display: 'flex', alignItems: 'center', gap: 6, width: '100%' }}>
                                    <span className="lyrics-provider-badge">{resItem.provider} • {resItem.isSynced ? 'Synced' : 'Plain'}</span>
                                    <span style={{ fontSize: '0.82rem', fontWeight: 600, flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                                      {resItem.title}{resItem.artist ? ` — ${resItem.artist}` : ''}
                                    </span>
                                    <span style={{ fontSize: '0.72rem', fontWeight: 700, color: 'var(--accent, #8ab4f8)' }}>Use</span>
                                  </div>
                                  {resItem.preview && (
                                    <div className="muted" style={{ fontSize: '0.74rem', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', width: '100%' }}>
                                      {resItem.preview}
                                    </div>
                                  )}
                                </button>
                              ))}
                            </div>
                          )}
                        </form>
                      )}
                      {editLyricsOpen && (
                        <div className="glass-card pad stack" style={{ marginBottom: 10, padding: 10 }}>
                          <textarea
                            rows={6}
                            placeholder="Paste LRC ([00:12.34] line) or plain lyrics..."
                            value={editLyricsText}
                            onChange={(e) => setEditLyricsText(e.target.value)}
                            style={{ width: '100%', resize: 'vertical' }}
                          />
                          <div className="btn-row wrap">
                            <button
                              type="button"
                              className="primary-btn compact"
                              onClick={(e) => {
                                e.stopPropagation();
                                const txt = editLyricsText.trim();
                                if (!txt) return toast('Enter lyrics first');
                                try {
                                  localStorage.setItem(`opentune_web_custom_lyrics_${currentTrack.id}`, txt);
                                } catch {}
                                const parsed = parseCustomLyrics(txt);
                                setLyrics({ ...parsed, trackId: currentTrack.id, loading: false });
                                window.dispatchEvent(new CustomEvent('opentune:lyrics-updated', { detail: { trackId: currentTrack.id, lines: parsed.lines } }));
                                setEditLyricsOpen(false);
                                toast('Custom lyrics saved');
                              }}
                            >
                              Save Lyrics
                            </button>
                            <button
                              type="button"
                              className="secondary-btn compact"
                              disabled={hinglishLoading}
                              onClick={handleConvertHinglish}
                            >
                              <Languages size={13} /> {hinglishLoading ? 'Converting...' : 'Convert to Hinglish'}
                            </button>
                            <button
                              type="button"
                              className="secondary-btn compact"
                              onClick={() => {
                                localStorage.removeItem(`opentune_web_custom_lyrics_${currentTrack.id}`);
                                setEditLyricsOpen(false);
                                loadLyrics(true);
                                window.dispatchEvent(new CustomEvent('opentune:lyrics-updated', { detail: { trackId: currentTrack.id, lines: null } }));
                                toast('Reverted to fetched lyrics');
                              }}
                            >
                              Reset
                            </button>
                          </div>
                        </div>
                      )}
                      <div
                        className={`np-lyrics-scroll anim-${prefs.lyricsAnimStyle || 'apple'}`}
                        style={{
                          '--lyric-size': `${prefs.lyricsFontSize || 20}px`,
                          fontFamily: (LYRICS_FONTS.find((f) => f.id === (prefs.lyricsFont || 'default')) || LYRICS_FONTS[0]).css,
                        }}
                      >
                        {lyrics.loading && <div className="muted small" style={{ padding: '12px 0' }}>Fetching synced lyrics...</div>}
                        {!lyrics.loading && lyrics.lines.length > 0 && lyrics.lines.map((line, i) => {
                          const isActive = i === activeLyricIdx;
                          const isPast = activeLyricIdx >= 0 && i < activeLyricIdx;
                          return (
                            <div
                              key={`${line.time}-${i}`}
                              ref={isActive ? activeLineRef : null}
                              className={`lyric-line ${isActive ? 'active' : isPast ? 'past' : ''}`}
                              onClick={() => seekTo(line.time)}
                            >
                              {line.text}
                            </div>
                          );
                        })}
                        {!lyrics.loading && !lyrics.lines.length && lyrics.plain && (
                          <pre className="lyric-plain">{lyrics.plain}</pre>
                        )}
                        {!lyrics.loading && !lyrics.lines.length && !lyrics.plain && (
                          <div className="muted small" style={{ padding: '12px 0' }}>
                            No lyrics found across LRCLIB, NetEase, KuGou, or Lyrics.ovh.
                          </div>
                        )}
                      </div>
                    </motion.div>
                  )}

                  {overlay === 'video' && (
                    <motion.div
                      key="stage-video"
                      className="np-overlay-stage"
                      initial={{ opacity: 0 }}
                      animate={{ opacity: 1 }}
                      exit={{ opacity: 0 }}
                      transition={{ duration: 0.18 }}
                      style={{ display: 'flex', flexDirection: 'column', gap: 8 }}
                    >
                      <div className="np-overlay-head">
                        <strong>Official Music Video</strong>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                          <select
                            aria-label="Video Quality"
                            defaultValue="720"
                            onChange={(e) => customVideoRef.current?.setQuality?.(e.target.value)}
                            className="pill-btn compact-pill"
                            style={{ cursor: 'pointer', background: 'rgba(255,255,255,0.1)', color: '#fff', border: '1px solid rgba(255,255,255,0.14)' }}
                          >
                            {(Array.isArray(npVideo.stream?.qualities) && npVideo.stream.qualities.length > 0
                              ? npVideo.stream.qualities
                              : [
                                  { height: 1080, label: '1080p' },
                                  { height: 720, label: '720p' },
                                  { height: 480, label: '480p' },
                                  { height: 360, label: '360p' },
                                ]
                            ).map((q) => (
                              <option key={q.height} value={q.height} style={{ background: '#14161c', color: '#fff' }}>
                                {q.label || `${q.height}p`}
                              </option>
                            ))}
                          </select>
                          <button
                            type="button"
                            className="pill-btn compact-pill"
                            title="Fullscreen video"
                            onClick={() => customVideoRef.current?.toggleFullscreen?.()}
                          >
                            <Maximize2 size={12} /> Fullscreen
                          </button>
                          <button
                            type="button"
                            className="pill-btn compact-pill"
                            onClick={() => { setPlayerOpen(false); setActiveView('video'); }}
                          >
                            <Search size={12} /> Search Videos
                          </button>
                        </div>
                      </div>
                      <div style={{ flex: 1, minHeight: 0, width: '100%', borderRadius: 14, overflow: 'hidden', background: '#000', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                        {npVideo.loading ? (
                          <div className="muted small">Fetching official video...</div>
                        ) : (npVideo.stream?.videoUrl || npVideo.videoId) ? (
                          <CustomVideoPlayer
                            ref={customVideoRef}
                            videoId={npVideo.videoId}
                            stream={npVideo.stream}
                            embedFallback={npVideo.embed}
                            initialTime={npVideo.startTime || 0}
                            hideControls
                            onTimeUpdate={(t) => {
                              setVidTime(t);
                              syncInlineVideo({ currentTime: t });
                            }}
                            onDurationChange={(d) => {
                              setVidDuration(d);
                              syncInlineVideo({ duration: d });
                            }}
                            onPlayingChange={(p) => {
                              setVidPlaying(p);
                              syncInlineVideo({ isPlaying: p });
                            }}
                            onEmbedFallback={() => setNpVideo((prev) => ({ ...prev, embed: true }))}
                            onVideoError={() => tryNextVideoCandidate()}
                          />
                        ) : (
                          <div className="muted small">Video unavailable for this track.</div>
                        )}
                      </div>
                    </motion.div>
                  )}

                  {overlay === 'comments' && (
                    <motion.div
                      key="stage-comments"
                      className="np-overlay-stage"
                      initial={{ opacity: 0, y: 18 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -14 }}
                      transition={{ duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-overlay-head">
                        <div>
                          <strong>Comments</strong>
                          {trackMeta.comments.length > 0 && (
                            <span className="lyrics-provider-badge">{trackMeta.comments.length}</span>
                          )}
                        </div>
                        <div className="btn-row wrap">
                          {['top', 'newest'].map((s) => (
                            <button
                              key={s}
                              type="button"
                              className={`pill-btn compact-pill ${trackMeta.sort === s ? 'active' : ''}`}
                              onClick={() => loadComments(s)}
                            >
                              {s === 'top' ? 'Top' : 'Newest'}
                            </button>
                          ))}
                        </div>
                      </div>
                      <div className="np-queue-scroll" style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                        {googleToken ? (
                          <form
                            onSubmit={postComment}
                            style={{ display: 'flex', gap: 8, alignItems: 'center' }}
                          >
                            <input
                              type="text"
                              className="text-input"
                              placeholder={`Comment as ${accountName || 'You'}...`}
                              value={commentDraft}
                              onChange={(e) => setCommentDraft(e.target.value)}
                              maxLength={1000}
                              style={{ flex: 1, minWidth: 0 }}
                            />
                            <button
                              type="submit"
                              className="primary-btn compact"
                              disabled={!commentDraft.trim() || postingComment}
                            >
                              {postingComment ? 'Posting...' : 'Post'}
                            </button>
                          </form>
                        ) : (
                          <div
                            className="glass-card"
                            style={{ padding: '8px 12px', display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}
                          >
                            <span className="muted small">Sign in with Google to post comments</span>
                            <button type="button" className="pill-btn compact-pill" onClick={() => setLoginOpen(true)}>
                              Sign in
                            </button>
                          </div>
                        )}
                        {trackMeta.loadingComments ? (
                          <div className="muted small">Loading comments...</div>
                        ) : trackMeta.comments.length > 0 ? (
                          <>
                            {trackMeta.comments.map((c, idx) => (
                              <div
                                key={`${c.id}-${idx}`}
                                className="glass-card"
                                style={{ padding: '10px 12px', display: 'flex', gap: 10, alignItems: 'flex-start' }}
                              >
                                <img
                                  src={c.authorAvatar || '/icon.png'}
                                  alt=""
                                  style={{ width: 32, height: 32, borderRadius: '50%', objectFit: 'cover', flexShrink: 0 }}
                                />
                                <div style={{ flex: 1, minWidth: 0 }}>
                                  <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap', fontSize: '0.78rem' }}>
                                    <strong style={{ color: 'var(--text-primary)' }}>{c.author}</strong>
                                    {c.publishedTime && <span className="muted">{c.publishedTime}</span>}
                                    {c.isPinned && <span className="lyrics-provider-badge">Pinned</span>}
                                  </div>
                                  <div style={{ fontSize: '0.84rem', marginTop: 3, lineHeight: 1.4, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>
                                    {c.text}
                                  </div>
                                  {c.likeCount && c.likeCount !== '0' && (
                                    <div className="muted" style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: '0.72rem', marginTop: 5 }}>
                                      <ThumbsUp size={11} /> {c.likeCount}
                                    </div>
                                  )}
                                </div>
                              </div>
                            ))}
                            {trackMeta.hasMore && (
                              <button
                                type="button"
                                className="pill-btn"
                                style={{ alignSelf: 'center', marginTop: 4 }}
                                disabled={trackMeta.loadingMoreComments}
                                onClick={loadMoreComments}
                              >
                                {trackMeta.loadingMoreComments ? 'Loading more...' : 'Load more comments'}
                              </button>
                            )}
                          </>
                        ) : (
                          <div className="muted small">No comments available for this track.</div>
                        )}
                      </div>
                    </motion.div>
                  )}

                  {overlay === 'queue' && (
                    <motion.div
                      key="stage-queue"
                      className="np-overlay-stage"
                      initial={{ opacity: 0, y: 18 }}
                      animate={{ opacity: 1, y: 0 }}
                      exit={{ opacity: 0, y: -14 }}
                      transition={{ duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                    >
                      <div className="np-queue-stats glass-card" style={{ gap: 8 }}>
                        <span>{queue.length} songs</span>
                        {nextUpIndex >= 0 && queue[nextUpIndex] && (
                          <span className="muted" style={{ flex: 1, textAlign: 'center', fontSize: '0.76rem', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                            Next: {queue[nextUpIndex].title}
                          </span>
                        )}
                        <span className="muted">{fmtTime(totalQueueSec)}</span>
                      </div>
                      <div className="np-queue-modes" style={{ gridTemplateColumns: 'repeat(4, minmax(0, 1fr))' }}>
                        <button type="button" className={`q-mode-btn ${isShuffle ? 'active' : ''}`} onClick={() => setIsShuffle((s) => !s)} aria-label="Shuffle">
                          <Shuffle size={18} />
                        </button>
                        <button type="button" className={`q-mode-btn ${repeatMode !== 'none' ? 'active' : ''}`} onClick={cycleRepeat} aria-label="Repeat">
                          {repeatMode === 'one' ? <Repeat1 size={18} /> : <Repeat size={18} />}
                        </button>
                        <button
                          type="button"
                          className={`q-mode-btn ${editQueue ? 'active' : ''}`}
                          onClick={() => setEditQueue((e) => !e)}
                          aria-label="Edit Queue"
                          title="Edit Queue"
                        >
                          <Pencil size={17} />
                        </button>
                        <button type="button" className="q-mode-btn" onClick={clearQueue} aria-label="Clear Queue">
                          <Trash2 size={18} />
                        </button>
                      </div>
                      <div className="np-queue-scroll">
                        {queue.length > 0 ? queue.map((t, i) => {
                          const isNow = i === queueIndex;
                          const isNext = !isNow && i === nextUpIndex;
                          return (
                            <div
                              key={`${t.id}-${i}`}
                              className={`track-row ${isNow ? 'active-track' : ''}`}
                              style={isNow ? { border: '1px solid var(--accent)', background: 'var(--accent-soft)' } : undefined}
                              onClick={() => !editQueue && playTrack(t, null, i)}
                            >
                              <ArtImage src={t.thumbnail} fallback={t.rawThumbnail} alt={t.title} />
                              <div className="track-info">
                                <div className="track-title" style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                                  <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{t.title}</span>
                                  {isNow && <span className="lyrics-provider-badge" style={{ flexShrink: 0 }}>Playing</span>}
                                  {isNext && <span className="lyrics-provider-badge" style={{ flexShrink: 0 }}>Up Next</span>}
                                </div>
                                <div className="track-sub">{t.artist || ''}{t.duration ? ` • ${fmtTime(t.duration)}` : ''}</div>
                              </div>
                              {editQueue && (
                                <div className="btn-row" style={{ gap: 2, flexShrink: 0 }} onClick={(e) => e.stopPropagation()}>
                                  <button
                                    type="button"
                                    className="icon-btn tiny"
                                    aria-label="Move up"
                                    disabled={i === 0}
                                    onClick={() => moveQueueItem(i, i - 1)}
                                  >
                                    <ArrowUp size={15} />
                                  </button>
                                  <button
                                    type="button"
                                    className="icon-btn tiny"
                                    aria-label="Move down"
                                    disabled={i === queue.length - 1}
                                    onClick={() => moveQueueItem(i, i + 1)}
                                  >
                                    <ArrowDown size={15} />
                                  </button>
                                  <button
                                    type="button"
                                    className="icon-btn tiny"
                                    aria-label="Remove from queue"
                                    onClick={() => removeFromQueue(i)}
                                  >
                                    <X size={15} />
                                  </button>
                                </div>
                              )}
                            </div>
                          );
                        }) : <div className="muted small">Queue is empty.</div>}
                      </div>
                    </motion.div>
                  )}
                </AnimatePresence>
              </div>

              {/* Track Title + V4 Action Tiles */}
              <div className="np-header-row">
                <div className="np-meta">
                  <h2>{currentTrack.title}</h2>
                  <p
                    style={{ cursor: currentTrack.artist ? 'pointer' : 'default' }}
                    title={currentTrack.artist ? `Open ${currentTrack.artist}` : undefined}
                    onClick={() => {
                      if (currentTrack.artist || currentTrack.artistId) {
                        openArtist(currentTrack.artist, currentTrack.artistId);
                      }
                    }}
                  >
                    {currentTrack.artist || 'OpenTune'}
                  </p>
                </div>
                <div className="np-top-actions">
                  <motion.button type="button" whileHover={{ scale: 1.08 }} whileTap={{ scale: 0.88 }} className="v4-action-tile" aria-label="Share" onClick={handleShare}>
                    <ShareIcon size={19} animateOnHover animateOnTap />
                  </motion.button>
                  <motion.button
                    type="button"
                    whileHover={{ scale: 1.1 }}
                    whileTap={{ scale: 0.82 }}
                    animate={isLiked ? { scale: [1, 1.32, 1] } : { scale: 1 }}
                    transition={{ type: 'spring', stiffness: 420, damping: 18 }}
                    className={`v4-action-tile ${isLiked ? 'liked' : ''}`}
                    aria-label="Like"
                    onClick={() => toggleLike(currentTrack)}
                  >
                    <HeartIcon size={19} fill={isLiked ? 'currentColor' : 'none'} animate={isLiked} animateOnHover animateOnTap />
                  </motion.button>
                  <motion.button type="button" whileHover={{ scale: 1.08 }} whileTap={{ scale: 0.88 }} className="v4-action-tile" aria-label="Player menu" onClick={openMenu}>
                    <MoreHorizontal size={20} />
                  </motion.button>
                </div>
              </div>

              {/* Styled Seekbar */}
              <div onPointerDownCapture={(e) => e.stopPropagation()}>
                <SeekSlider
                  currentTime={overlay === 'video' ? vidTime : currentTime}
                  duration={overlay === 'video' ? (vidDuration || duration) : duration}
                  style={prefs.sliderStyle}
                  isPlaying={overlay === 'video' ? vidPlaying : isPlaying}
                  onSeek={(sec) => {
                    if (overlay === 'video' && customVideoRef.current) {
                      customVideoRef.current.seekTo(sec);
                    } else {
                      seekTo(sec);
                    }
                  }}
                />
              </div>
              <div className="time-row">
                <span>{fmtTime(overlay === 'video' ? vidTime : currentTime)}</span>
                <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap', justifyContent: 'center' }}>
                  {prefs.showCodecOnPlayer && (
                    <span className="quality-badge">
                      {overlay === 'video' ? 'VIDEO' : String(currentTrack.id).startsWith('itunes_') ? 'AAC PREVIEW' : 'OPUS HQ'}
                    </span>
                  )}
                  {trackMeta.views > 0 && (
                    <span className="quality-badge">{fmtCompact(trackMeta.views)} views</span>
                  )}
                  {trackMeta.likes > 0 && (
                    <span className="quality-badge">{fmtCompact(trackMeta.likes)} likes</span>
                  )}
                </div>
                <span>{fmtTime(overlay === 'video' ? (vidDuration || duration) : duration)}</span>
              </div>

              {/* V8 Up Next Strip */}
              {prefs.playerStyle === 'v8' && nextTrack && (
                <div className="np-upnext-strip" onClick={() => toggleOverlay('queue')}>
                  <ArtImage src={nextTrack.thumbnail} fallback={nextTrack.rawThumbnail} alt="" />
                  <span>Up next: {nextTrack.title}</span>
                </div>
              )}

              {/* Playback Controls */}
              <div className="controls-row">
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className={`ctrl-btn small-sq ${isShuffle ? 'active' : ''}`}
                  aria-label="Shuffle"
                  onClick={() => { setShufflePulse((p) => p + 1); setIsShuffle((s) => !s); }}
                >
                  <BcShuffleIcon size={22} pulse={shufflePulse} />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className="ctrl-btn large-sq"
                  aria-label="Previous"
                  onClick={() => { setPrevPulse((p) => p + 1); playPrev(); }}
                >
                  <BcBackwardIcon size={26} pulse={prevPulse} />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.9 }}
                  className={`play-fab ${(overlay === 'video' ? vidPlaying : isPlaying) ? 'playing' : ''}`}
                  aria-label={(overlay === 'video' ? vidPlaying : isPlaying) ? 'Pause' : 'Play'}
                  onClick={() => {
                    if (overlay === 'video' && customVideoRef.current) {
                      customVideoRef.current.togglePlay();
                    } else {
                      togglePlayback();
                    }
                  }}
                >
                  <BcPlayPauseIcon playing={overlay === 'video' ? vidPlaying : isPlaying} size={32} />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className="ctrl-btn large-sq"
                  aria-label="Next"
                  onClick={() => { setNextPulse((p) => p + 1); playNext(); }}
                >
                  <BcForwardIcon size={26} pulse={nextPulse} />
                </motion.button>
                <motion.button
                  type="button" whileTap={{ scale: 0.88 }}
                  className={`ctrl-btn small-sq ${repeatMode !== 'none' ? 'active' : ''}`}
                  aria-label="Repeat"
                  onClick={() => { setRepeatPulse((p) => p + 1); cycleRepeat(); }}
                >
                  <BcRepeatIcon size={22} mode={repeatMode} pulse={repeatPulse} />
                </motion.button>
              </div>

              {/* 3 Pill Action Buttons */}
              <div className="player-action-pills">
                <button type="button" className={`player-chip ${overlay === 'video' ? 'active' : ''}`} onClick={toggleInlineVideo}>
                  <Video size={16} />
                  <span>{overlay === 'video' ? 'Song' : 'Video'}</span>
                </button>
                <button type="button" className="player-chip" onClick={() => { setPlayerOpen(false); setActiveView('ai'); }}>
                  <AiBotIcon size={17} />
                  <span>Ask AI</span>
                </button>
                <button type="button" className="player-chip" onClick={() => triggerVoiceMic()}>
                  <Mic size={16} />
                  <span>Voice</span>
                </button>
              </div>

              {/* Bottom Bar: Queue / Download / Comments / Lyrics */}
              <div className="player-bottom-bar">
                <button type="button" className={`player-bar-btn ${overlay === 'queue' ? 'active' : ''}`} onClick={() => toggleOverlay('queue')}>
                  <ListMusic size={18} />
                  <span>Queue</span>
                </button>
                <button type="button" className="icon-btn glass-icon" aria-label="Download song" onClick={() => downloadTrack(currentTrack)}>
                  <Download size={19} />
                </button>
                <button
                  type="button"
                  className={`player-bar-btn ${overlay === 'comments' ? 'active' : ''}`}
                  onClick={() => {
                    const opening = overlay !== 'comments';
                    toggleOverlay('comments');
                    if (opening && trackMeta.comments.length === 0) {
                      loadComments(trackMeta.sort);
                    }
                  }}
                >
                  <MessageSquare size={18} />
                  <span>Comments</span>
                </button>
                <button type="button" className={`player-bar-btn ${overlay === 'lyrics' ? 'active' : ''}`} onClick={() => toggleOverlay('lyrics')}>
                  <FileText size={18} />
                  <span>Lyrics</span>
                </button>
              </div>
            </div>

            {/* Android PlayerMenu Modal Sheet */}
            <AnimatePresence>
              {menuOpen && (
                <motion.div
                  className="player-menu-overlay"
                  initial={{ opacity: 0 }}
                  animate={{ opacity: 1 }}
                  exit={{ opacity: 0 }}
                  onClick={(e) => { if (e.target === e.currentTarget) setMenuOpen(false); }}
                >
                  <motion.div
                    className="player-menu-sheet"
                    initial={{ y: '100%' }}
                    animate={{ y: 0 }}
                    exit={{ y: '100%' }}
                    transition={{ type: 'spring', stiffness: 380, damping: 32 }}
                  >
                    <div className="sheet-head">
                      <strong>
                        {menuSub === 'root' ? currentTrack.title
                          : menuSub === 'sleep' ? 'Sleep Timer'
                          : menuSub === 'playlist' ? 'Add to Playlist'
                          : menuSub === 'speed' ? 'Playback & Equalizer'
                          : 'Media Details'}
                      </strong>
                      <button type="button" className="icon-btn tiny" onClick={() => (menuSub === 'root' ? setMenuOpen(false) : setMenuSub('root'))}>
                        <X size={18} />
                      </button>
                    </div>

                    {menuSub === 'root' && (
                      <div className="player-menu-grid">
                        <button type="button" className="pmenu-item" onClick={() => setMenuSub('playlist')}>
                          <ListPlus size={20} /><span>Add to playlist</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => { startRadio(currentTrack); setMenuOpen(false); }}>
                          <Radio size={20} /><span>Start radio</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => setMenuSub('sleep')}>
                          <Moon size={20} /><span>{sleepMinutesLeft > 0 ? `Sleep (${sleepMinutesLeft}m)` : sleepEndAt === -1 ? 'Sleep (End)' : 'Sleep timer'}</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => setMenuSub('speed')}>
                          <Sliders size={20} /><span>Speed &amp; EQ</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => { downloadTrack(currentTrack); setMenuOpen(false); }}>
                          <Download size={20} /><span>Download</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => { handleShare(); setMenuOpen(false); }}>
                          <Share2 size={20} /><span>Share</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => setMenuSub('details')}>
                          <Info size={20} /><span>Song info</span>
                        </button>
                        <button type="button" className="pmenu-item" onClick={() => { setMenuOpen(false); setSettingsOpen(true); }}>
                          <Palette size={20} /><span>Appearance</span>
                        </button>
                      </div>
                    )}

                    {menuSub === 'sleep' && (
                      <div className="stack">
                        <div className="btn-row wrap">
                          {[5, 15, 30, 45, 60].map((m) => (
                            <button key={m} type="button" className="pill-btn" onClick={() => { startSleepTimer(m); setMenuOpen(false); }}>
                              {m} min
                            </button>
                          ))}
                          <button type="button" className="pill-btn" onClick={() => { startSleepTimer(-1); setMenuOpen(false); }}>
                            End of song
                          </button>
                          {(sleepEndAt !== 0) && (
                            <button type="button" className="pill-btn active" onClick={() => { startSleepTimer(0); setMenuOpen(false); }}>
                              Turn off
                            </button>
                          )}
                        </div>
                      </div>
                    )}

                    {menuSub === 'playlist' && (
                      <div className="stack" style={{ maxHeight: '42vh', overflowY: 'auto' }}>
                        <button
                          type="button"
                          className="primary-btn compact"
                          onClick={() => {
                            setMenuOpen(false);
                            openCreatePlaylist(currentTrack ? [currentTrack] : []);
                          }}
                        >
                          + Create new playlist
                        </button>
                        {playlists.map((p) => (
                          <button
                            key={p.id}
                            type="button"
                            className="android-srow"
                            onClick={() => { addTrackToPlaylist(p.id, currentTrack); setMenuOpen(false); }}
                          >
                            <ListMusic size={18} />
                            <span className="android-srow-text">
                              <strong>{p.name}</strong>
                              <span>{p.tracks.length} songs</span>
                            </span>
                          </button>
                        ))}
                      </div>
                    )}

                    {menuSub === 'speed' && (
                      <div className="stack">
                        <div className="field-group">
                          <span>Playback Speed ({prefs.speed}x)</span>
                          <div className="btn-row wrap">
                            {[0.75, 1, 1.25, 1.5, 2].map((sp) => (
                              <button
                                key={sp}
                                type="button"
                                className={`pill-btn ${prefs.speed === sp ? 'active' : ''}`}
                                onClick={() => updatePref('speed', sp)}
                              >
                                <Gauge size={14} /> {sp}x
                              </button>
                            ))}
                          </div>
                        </div>
                        <label className="field-group">
                          <span>Equalizer Preset</span>
                          <StyledSelect
                            value={prefs.eqPreset}
                            options={EQ_PRESETS}
                            onChange={(val) => { updatePref('eqPreset', val); toast(`EQ: ${val}`); }}
                          />
                        </label>
                      </div>
                    )}

                    {menuSub === 'details' && (
                      <div className="stack small muted">
                        <div><strong>Title:</strong> {currentTrack.title}</div>
                        <div><strong>Artist:</strong> {currentTrack.artist || 'Unknown'}</div>
                        <div><strong>Track ID:</strong> {currentTrack.id}</div>
                        <div><strong>Duration:</strong> {fmtTime(duration)}</div>
                        <div><strong>Stream:</strong> {String(currentTrack.id).startsWith('itunes_') ? 'Preview Fallback' : 'YouTube Full Audio'}</div>
                      </div>
                    )}
                  </motion.div>
                </motion.div>
              )}
            </AnimatePresence>
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}
