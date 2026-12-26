import React, { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Mic } from 'lucide-react';
import { usePlayer } from '../context/PlayerContext';
import { LYRICS_PROVIDERS, PROVIDERS } from '../lib/constants';
import { callAi, extractJson } from '../lib/ai';
import { fetchLyricsData, searchSongs } from '../lib/media';
import StyledSelect from '../components/StyledSelect';

const TABS = [
  { id: 'chat', label: 'Chat' },
  { id: 'playlist', label: 'Playlist' },
  { id: 'lyrics', label: 'Lyrics AI' },
  { id: 'dj', label: 'AI DJ' },
];

export default function AiView() {
  const {
    aiConfig,
    saveAiConfig,
    currentTrack,
    prefs,
    playTrack,
    addToQueue,
    savePlaylist,
    triggerVoiceMic,
    runOfflineCommand,
    online,
    offlineMode,
    offlineTracks,
    miniModelInstalled,
    toast,
  } = usePlayer();

  const [tab, setTab] = useState('chat');
  const [messages, setMessages] = useState([]);
  const [chatInput, setChatInput] = useState('');

  const [plPrompt, setPlPrompt] = useState('');
  const [plCount, setPlCount] = useState(12);
  const [plResult, setPlResult] = useState(null);
  const [plLoading, setPlLoading] = useState(false);

  const [lyrProvider, setLyrProvider] = useState(prefs.lyricsProvider || 'auto');
  const [lyrTitle, setLyrTitle] = useState('');
  const [lyrArtist, setLyrArtist] = useState('');
  const [lyrBody, setLyrBody] = useState('');
  const [lyrStatus, setLyrStatus] = useState('');
  const [lyrResult, setLyrResult] = useState('');

  const [djMood, setDjMood] = useState('');
  const [djResult, setDjResult] = useState(null);
  const [djLoading, setDjLoading] = useState(false);

  useEffect(() => {
    if (currentTrack && !lyrTitle) {
      setLyrTitle(currentTrack.title);
      setLyrArtist(currentTrack.artist || '');
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [currentTrack?.id]);

  const sendChat = async (text) => {
    const clean = String(text || '').trim();
    if (!clean) return;
    setMessages((m) => [...m, { role: 'user', content: clean }]);
    const local = runOfflineCommand(clean);
    if (local?.handled) {
      setMessages((m) => [...m, { role: 'assistant', content: local.reply }]);
      if (aiConfig.voiceReplies && 'speechSynthesis' in window) {
        try { speechSynthesis.cancel(); speechSynthesis.speak(new SpeechSynthesisUtterance(local.reply.slice(0, 220))); } catch {}
      }
      return;
    }
    if (local?.songSearchQuery) {
      if (offlineMode || !online) {
        const offHits = (offlineTracks || []).filter((t) =>
          `${t.title} ${t.artist || ''}`.toLowerCase().includes(local.songSearchQuery.toLowerCase())
        );
        const msg = offHits.length
          ? `Found offline: playing "${offHits[0].title}".`
          : `Offline mode — "${local.songSearchQuery}" is not cached locally.`;
        if (offHits[0]) playTrack(offHits[0], offHits, 0);
        setMessages((m) => [...m, { role: 'assistant', content: msg }]);
        return;
      }
      const hits = await searchSongs(local.songSearchQuery, 'song').catch(() => []);
      if (hits[0]) {
        playTrack(hits[0], hits, 0);
        setMessages((m) => [...m, { role: 'assistant', content: `Found ${hits.length} results. Playing "${hits[0].title}" by ${hits[0].artist}.` }]);
        return;
      }
    }
    if (local?.webSearchQuery) {
      if (offlineMode || !online) {
        setMessages((m) => [...m, { role: 'assistant', content: `Offline mode — cannot search the internet for "${local.webSearchQuery}".` }]);
        return;
      }
      try {
        const r = await fetch(`/api/search?web=1&q=${encodeURIComponent(local.webSearchQuery)}`);
        const d = await r.json();
        const ans = d?.answer || `No instant web summary found for "${local.webSearchQuery}".`;
        setMessages((m) => [...m, { role: 'assistant', content: ans }]);
        return;
      } catch {}
    }
    const playMatch = clean.match(/^play\s+(.+)/i);
    if (playMatch) {
      const rawInput = playMatch[1].trim();
      const wantsNext = /\b(?:next|up next|in queue|to queue|in the queue)\b/i.test(rawInput);
      const wantsShuffle = /\b(?:in shuffle|shuffled|on shuffle|with shuffle|shuffle)\b/i.test(rawInput);
      const rawQ = rawInput
        .replace(/\b(?:up\s+next|next\s+in\s+shuffle|in\s+shuffle|on\s+shuffle|with\s+shuffle|shuffled|shuffle|in\s+the\s+queue|in\s+queue|to\s+queue|next)\b/gi, ' ')
        .replace(/^(?:the|some|a|an)\s+/i, '')
        .replace(/\s+/g, ' ')
        .trim() || rawInput;
      if (offlineMode || !online) {
        setMessages((m) => [
          ...m,
          { role: 'assistant', content: `Offline mode — "${rawQ}" is not downloaded offline. Download it first or connect to the internet.` },
        ]);
        return;
      }
      const wantsCollection = /\b(?:movie|film|soundtrack|ost|album|songs|gaane|jukebox|playlist|mix)\b/i.test(rawQ);
      const searchOpts = { gl: prefs?.contentCountry || 'IN', hl: prefs?.contentLang || 'en' };
      const allHits = await searchSongs(rawQ, 'all', searchOpts).catch(() => []);
      const songHits = allHits.filter((h) => h && (!h.itemType || h.itemType === 'song' || h.itemType === 'video'));
      const hits = songHits.length ? songHits : await searchSongs(rawQ, 'song', searchOpts).catch(() => []);
      if (hits[0]) {
        let queue = wantsCollection ? hits.slice(0, 15) : [hits[0]];
        if (wantsShuffle && queue.length > 1) {
          queue = [...queue];
          for (let i = queue.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            [queue[i], queue[j]] = [queue[j], queue[i]];
          }
        }
        if (wantsNext && currentTrack) {
          queue.forEach((t) => addToQueue(t));
          const msg = queue.length > 1
            ? `Queued ${queue.length} songs for "${rawQ}" next${wantsShuffle ? ' (shuffled)' : ''}.`
            : `Queued "${queue[0].title}" next.`;
          setMessages((m) => [...m, { role: 'assistant', content: msg }]);
          return;
        }
        playTrack(queue[0], wantsCollection ? queue : hits, 0);
        const msg = wantsCollection && queue.length > 1
          ? `Playing "${queue[0].title}" and ${queue.length - 1} more songs for "${rawQ}"${wantsShuffle ? ' (shuffled)' : ''}.`
          : `Playing "${queue[0].title}" by ${queue[0].artist}.`;
        setMessages((m) => [...m, { role: 'assistant', content: msg }]);
        return;
      }
      setMessages((m) => [...m, { role: 'assistant', content: `Could not find "${rawQ}" on YouTube Music.` }]);
      return;
    }
    try {
      const rawReply = await callAi(aiConfig, [
        {
          role: 'system',
          content:
            'You are OpenTune AI, a concise music assistant that can control the OpenTune player. ' +
            'When the user asks to play a song, reply briefly and append [ACTION:PLAY|<song title and artist>] at the end. ' +
            'When the user asks to play a playlist/movie songs, append [ACTION:PLAYLIST|<playlist or movie name>]. ' +
            'When the user asks to queue/add a song next, append [ACTION:QUEUE|<song title and artist>]. ' +
            'When the user asks to pause, resume, skip/next, previous, shuffle, repeat, or like the song, append [ACTION:CMD|<command>]. ' +
            'Keep replies short and helpful.',
        },
        { role: 'user', content: clean },
      ], 0.7);

      let displayReply = String(rawReply || '').trim();
      const actionPlay = displayReply.match(/\[ACTION:PLAY\|([^\]]+)\]/i);
      const actionPlaylist = displayReply.match(/\[ACTION:PLAYLIST\|([^\]]+)\]/i);
      const actionQueue = displayReply.match(/\[ACTION:QUEUE\|([^\]]+)\]/i);
      const actionCmd = displayReply.match(/\[ACTION:CMD\|([^\]]+)\]/i);
      displayReply = displayReply.replace(/\[ACTION:[^\]]+\]/gi, '').trim();

      if (actionCmd?.[1]) {
        runOfflineCommand(actionCmd[1].trim());
      } else if (actionPlaylist?.[1]) {
        const plQ = actionPlaylist[1].trim();
        const hits = (offlineMode || !online)
          ? (offlineTracks || []).filter((t) => `${t.title} ${t.artist || ''}`.toLowerCase().includes(plQ.toLowerCase()))
          : await searchSongs(plQ, 'song', { gl: prefs?.contentCountry || 'IN', hl: prefs?.contentLang || 'en' }).catch(() => []);
        if (hits[0]) {
          playTrack(hits[0], hits.slice(0, 15), 0);
        } else {
          displayReply += ` (Could not find "${plQ}" to play)`;
        }
      } else if (actionPlay?.[1] || actionQueue?.[1]) {
        const songQ = (actionPlay?.[1] || actionQueue?.[1]).trim();
        const hits = (offlineMode || !online)
          ? (offlineTracks || []).filter((t) => `${t.title} ${t.artist || ''}`.toLowerCase().includes(songQ.toLowerCase()))
          : await searchSongs(songQ, 'song', { gl: prefs?.contentCountry || 'IN', hl: prefs?.contentLang || 'en' }).catch(() => []);
        if (hits[0]) {
          if (actionQueue?.[1]) addToQueue(hits[0]);
          else playTrack(hits[0], hits, 0);
        } else {
          displayReply += ` (Could not find "${songQ}" to play)`;
        }
      } else {
        // Fallback: if LLM wrote `Playing "Song Title" by Artist` without an ACTION tag, still execute it!
        const quotedPlay = displayReply.match(/(?:now\s+)?playing\s+"([^"]+)"(?:\s+by\s+([^\n.!?]+))?/i);
        if (quotedPlay?.[1]) {
          const songQ = `${quotedPlay[1]} ${quotedPlay[2] || ''}`.trim();
          const hits = (offlineMode || !online)
            ? (offlineTracks || []).filter((t) => `${t.title} ${t.artist || ''}`.toLowerCase().includes(quotedPlay[1].toLowerCase()))
            : await searchSongs(songQ, 'song', { gl: prefs?.contentCountry || 'IN', hl: prefs?.contentLang || 'en' }).catch(() => []);
          if (hits[0]) {
            playTrack(hits[0], hits, 0);
          }
        }
      }

      setMessages((m) => [...m, { role: 'assistant', content: displayReply || 'Done!' }]);
      if (aiConfig.voiceReplies && 'speechSynthesis' in window && displayReply) {
        try { speechSynthesis.cancel(); speechSynthesis.speak(new SpeechSynthesisUtterance(displayReply.slice(0, 220))); } catch {}
      }
    } catch (e) {
      toast(`AI error: ${e.message}`);
    }
  };

  const genPlaylist = async () => {
    if (!plPrompt.trim()) return;
    setPlLoading(true);
    setPlResult(null);
    try {
      const raw = await callAi(aiConfig, [
        { role: 'system', content: `Create a playlist of ${plCount} real songs. Reply JSON only: {"title":"Title","description":"short","tracks":[{"title":"Song","artist":"Artist"}]}` },
        { role: 'user', content: plPrompt.trim() },
      ], 0.75);
      const parsed = extractJson(raw);
      if (!parsed?.tracks?.length) throw new Error('Unexpected AI output');
      setPlResult(parsed);
    } catch (e) {
      toast(`Playlist error: ${e.message}`);
    } finally {
      setPlLoading(false);
    }
  };

  const fetchLyricsForAi = async () => {
    const t = lyrTitle.trim() || currentTrack?.title || '';
    const a = lyrArtist.trim() || currentTrack?.artist || '';
    setLyrStatus('Fetching...');
    const data = await fetchLyricsData(t, a, lyrProvider, currentTrack?.duration);
    setLyrBody(data.plain);
    setLyrStatus(data.provider ? `Provider: ${data.provider}${data.lines.length ? ` (${data.lines.length} synced lines)` : ' (plain)'}` : 'No lyrics found');
    return data.plain;
  };

  const runLyricsAi = async (mode) => {
    const t = lyrTitle.trim() || currentTrack?.title || '';
    const a = lyrArtist.trim() || currentTrack?.artist || '';
    let body = lyrBody.trim();
    if (!body) body = await fetchLyricsForAi();
    if (!body) return setLyrResult('No lyrics found — paste lyrics above.');
    setLyrResult('Analyzing lyrics...');
    try {
      const raw = await callAi(aiConfig, [
        { role: 'system', content: `You are a lyrics expert. Mode: ${mode}. Translate to ${aiConfig.translateLanguage || 'English'} if requested. Reply plain readable text.` },
        { role: 'user', content: `Song: ${t} by ${a}\n\n${body.slice(0, 5000)}` },
      ], 0.45);
      setLyrResult(raw);
    } catch (e) {
      setLyrResult(`Error: ${e.message}`);
    }
  };

  const runDj = async () => {
    setDjLoading(true);
    setDjResult(null);
    try {
      const raw = await callAi(aiConfig, [
        { role: 'system', content: 'You are an AI DJ. Reply JSON only: {"intro":"1 short line","tracks":[{"title":"Song","artist":"Artist"}]}' },
        { role: 'user', content: `Now playing: ${currentTrack?.title || 'none'}. Vibe: ${djMood.trim() || 'smooth flow'}. Pick 6 songs.` },
      ], 0.8);
      setDjResult(extractJson(raw));
    } catch (e) {
      toast(`AI DJ error: ${e.message}`);
    } finally {
      setDjLoading(false);
    }
  };

  return (
    <div className="view-stack">
      <div className="ai-top-row">
        <div>
          <h2 style={{ margin: 0 }}>OpenTune AI</h2>
          <span className="muted small">{PROVIDERS[aiConfig.provider]?.label || aiConfig.provider} • {aiConfig.model || 'Default'}</span>
        </div>
        <div className="btn-row wrap">
          <button
            type="button"
            className={`pill-btn ${aiConfig.provider === 'opentune_mini' ? 'active' : ''}`}
            onClick={() => {
              const isMini = aiConfig.provider === 'opentune_mini';
              const nextProvider = isMini ? 'pollinations' : 'opentune_mini';
              const nextModel = isMini ? 'openai-fast' : 'opentune-mini-v1';
              saveAiConfig({ ...aiConfig, provider: nextProvider, model: nextModel });
              toast(isMini ? 'Switched to Cloud AI (Pollinations)' : 'Switched to OpenTune Mini (Inbuilt Offline)');
            }}
            title="1-Tap Switch: Inbuilt Offline Mini vs Cloud AI"
          >
            {aiConfig.provider === 'opentune_mini' ? 'Mini (Offline)' : 'Switch to Mini'}
          </button>
          <button
            type="button"
            className={`pill-btn ${aiConfig.wakeEnabled ? 'active' : ''}`}
            onClick={() => saveAiConfig({ ...aiConfig, wakeEnabled: !aiConfig.wakeEnabled })}
          >
            {aiConfig.wakeEnabled ? 'Wake On' : 'Wake Off'}
          </button>
          <button
            type="button"
            className={`pill-btn ${aiConfig.voiceReplies ? 'active' : ''}`}
            onClick={() => saveAiConfig({ ...aiConfig, voiceReplies: !aiConfig.voiceReplies })}
          >
            {aiConfig.voiceReplies ? 'Voice On' : 'Voice Off'}
          </button>
        </div>
      </div>

      <div className="pill-tab-bar">
        {TABS.map((t) => {
          const active = tab === t.id;
          return (
            <button key={t.id} type="button" className={`ai-tab ${active ? 'active' : ''}`} onClick={() => setTab(t.id)}>
              {active && <motion.span layoutId="aiTabBg" className="ai-tab-bg" transition={{ type: 'spring', stiffness: 420, damping: 32 }} />}
              {t.label}
            </button>
          );
        })}
      </div>

      {tab === 'chat' && (
        <div className="stack">
          <div className="chat-list">
            {messages.length > 0 ? messages.map((m, i) => (
              <div key={i} className={`msg-bubble ${m.role === 'user' ? 'user' : ''}`}>
                <div className="muted" style={{ fontSize: '0.72rem', marginBottom: 4 }}>{m.role === 'user' ? 'You' : 'OpenTune AI'}</div>
                {m.content}
              </div>
            )) : (
              <div className="glass-card muted small">Start a conversation with OpenTune AI — ask for recommendations, explain lyrics, or say &quot;play ...&quot;.</div>
            )}
          </div>
          <div className="composer">
            <button
              type="button"
              className="mic-circle"
              aria-label="Speak"
              onClick={() => triggerVoiceMic((t) => { setChatInput(''); sendChat(t); })}
            >
              <Mic size={19} />
            </button>
            <input
              type="text"
              placeholder='Ask or say "play my playlist"...'
              value={chatInput}
              onChange={(e) => setChatInput(e.target.value)}
              onKeyDown={(e) => { if (e.key === 'Enter') { const v = chatInput; setChatInput(''); sendChat(v); } }}
            />
            <button type="button" className="primary-btn compact" onClick={() => { const v = chatInput; setChatInput(''); sendChat(v); }}>Send</button>
          </div>
        </div>
      )}

      {tab === 'playlist' && (
        <div className="stack">
          <div className="glass-card stack">
            <textarea rows={3} placeholder="Describe your playlist vibe... e.g. Late night Bollywood drive" value={plPrompt} onChange={(e) => setPlPrompt(e.target.value)} />
            <div className="btn-row wrap">
              <StyledSelect
                style={{ flex: 1 }}
                value={plCount}
                options={[8, 12, 16, 20].map((n) => ({ id: n, label: `${n} songs` }))}
                onChange={(val) => setPlCount(Number(val))}
              />
              <button type="button" className="primary-btn" onClick={genPlaylist}>{plLoading ? 'Curating...' : 'Generate Playlist'}</button>
            </div>
          </div>
          {plResult && (
            <div className="glass-card stack">
              <div className="section-head">
                <div>
                  <strong>{plResult.title}</strong>
                  <div className="muted small">{plResult.description || ''}</div>
                </div>
                <button
                  type="button"
                  className="primary-btn compact"
                  onClick={async () => {
                    const resolved = [];
                    for (const t of plResult.tracks) {
                      const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
                      if (h[0]) resolved.push(h[0]);
                    }
                    if (resolved.length) savePlaylist(plResult.title, resolved);
                  }}
                >
                  Save
                </button>
              </div>
              {plResult.tracks.map((t, i) => (
                <div
                  key={i}
                  className="track-row"
                  onClick={async () => {
                    const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
                    if (h[0]) playTrack(h[0], [h[0]], 0);
                  }}
                >
                  <div className="track-info">
                    <div className="track-title">{t.title}</div>
                    <div className="track-sub">{t.artist}</div>
                  </div>
                  <button type="button" className="secondary-btn compact">Play</button>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {tab === 'lyrics' && (
        <div className="stack">
          <div className="glass-card stack">
            <div className="muted small">
              {currentTrack ? `Current song: ${currentTrack.title}${currentTrack.artist ? ` — ${currentTrack.artist}` : ''}` : 'Auto-detects the currently playing song.'}
            </div>
            <div className="btn-row wrap">
              <StyledSelect
                style={{ flex: 1 }}
                value={lyrProvider}
                options={LYRICS_PROVIDERS}
                onChange={(val) => setLyrProvider(val)}
              />
              <button type="button" className="secondary-btn compact" onClick={fetchLyricsForAi}>Fetch</button>
            </div>
            <input type="text" placeholder="Song title (auto-detected)" value={lyrTitle} onChange={(e) => setLyrTitle(e.target.value)} />
            <input type="text" placeholder="Artist" value={lyrArtist} onChange={(e) => setLyrArtist(e.target.value)} />
            <textarea rows={5} placeholder="Lyrics auto-fetched from providers" value={lyrBody} onChange={(e) => setLyrBody(e.target.value)} />
            {lyrStatus && <div className="muted small">{lyrStatus}</div>}
            <div className="btn-row wrap">
              <button type="button" className="secondary-btn compact" onClick={() => runLyricsAi('explain')}>Explain</button>
              <button type="button" className="secondary-btn compact" onClick={() => runLyricsAi('translate')}>Translate</button>
              <button type="button" className="primary-btn compact" onClick={() => runLyricsAi('both')}>Both</button>
            </div>
          </div>
          {lyrResult && <div className="glass-card"><pre className="lyric-plain">{lyrResult}</pre></div>}
        </div>
      )}

      {tab === 'dj' && (
        <div className="stack">
          <div className="glass-card stack">
            <div className="muted small">Picks cohesive next tracks to keep the vibe flowing.</div>
            <input type="text" placeholder="e.g., build energy, chill acoustic, Punjabi party..." value={djMood} onChange={(e) => setDjMood(e.target.value)} />
            <button type="button" className="primary-btn" onClick={runDj}>{djLoading ? 'Mixing...' : 'Mix Next Set'}</button>
          </div>
          {djResult && (
            <div className="glass-card stack">
              <strong>{djResult.intro || 'AI DJ Set'}</strong>
              {(djResult.tracks || []).map((t, i) => (
                <div
                  key={i}
                  className="track-row"
                  onClick={async () => {
                    const h = await searchSongs(`${t.title} ${t.artist}`).catch(() => []);
                    if (h[0]) playTrack(h[0], [h[0]], 0);
                  }}
                >
                  <div className="track-info">
                    <div className="track-title">{t.title}</div>
                    <div className="track-sub">{t.artist}</div>
                  </div>
                  <button type="button" className="primary-btn compact">Play</button>
                </div>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  );
}
