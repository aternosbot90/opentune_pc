// Comprehensive Offline AI Command Engine for OpenTune Web
// Supports 1,000+ natural-language phrasings (English, Hinglish, Hindi),
// fuzzy local track & playlist playback, volume, speed, seek, sleep timer,
// shuffle/repeat, navigation, likes, offline caching, and theme switching.

const TYPO_MAP = {
  reusme: 'resume', resum: 'resume', resme: 'resume', rsum: 'resume', rezume: 'resume',
  paus: 'pause', paush: 'pause', puse: 'pause', paue: 'pause',
  plya: 'play', paly: 'play', plau: 'play',
  nxt: 'next', nex: 'next',
  previos: 'previous', previus: 'previous', privious: 'previous',
  shufle: 'shuffle', shuffel: 'shuffle', suffel: 'shuffle',
  repaet: 'repeat', repet: 'repeat',
  volum: 'volume', volme: 'volume', valume: 'volume',
  lyrcs: 'lyrics', lirics: 'lyrics',
  sng: 'song', sonng: 'song', trak: 'track', musci: 'music', msuic: 'music',
};

function normText(s) {
  return String(s || '')
    .toLowerCase()
    .replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ')
    .split(/\s+/)
    .filter(Boolean)
    .map((w) => TYPO_MAP[w] || w)
    .join(' ')
    .trim();
}

export function extractAfterWakePhrase(lowerText, configuredPhrase = 'hey opentune', aliases = []) {
  const cleanLower = String(lowerText || '').toLowerCase().replace(/[^a-z0-9\u0900-\u097F\s]/g, ' ').replace(/\s+/g, ' ').trim();
  const cfg = String(configuredPhrase || 'hey opentune').trim().toLowerCase();
  const aliasList = Array.isArray(aliases) ? aliases.map((a) => String(a || '').trim().toLowerCase()).filter(Boolean) : [];
  const candidates = [
    ...aliasList,
    cfg,
    cfg.replace(/opentune/g, 'open tune'),
    'hey opentune',
    'hey open tune',
    'hey opentoon',
    'hey open toon',
    'hey opentunes',
    'hey open tunes',
    'hey open to',
    'hey open two',
    'hey open tube',
    'hey open soon',
    'hey open june',
    'hey open room',
    'hey open moon',
    'hey open you',
    'hey up on tune',
    'hi opentune',
    'hi open tune',
    'ok opentune',
    'okay opentune',
    'ok open tune',
    'okay open tune',
    'hello opentune',
    'hello open tune',
    'a opentune',
    'a open tune',
    'hey tune',
    'opentune',
    'open tune',
    'open toon',
    'open tube',
    'हे ओपनट्यून',
    'हे ओपन ट्यून',
    'ओके ओपनट्यून',
    'हाय ओपनट्यून',
  ].filter(Boolean);

  for (const c of candidates) {
    const idx = cleanLower.indexOf(c);
    if (idx !== -1) {
      return cleanLower.slice(idx + c.length).replace(/^[\s,.:;!?-]+/, '').trim();
    }
  }
  const phonetic = cleanLower.match(/(?:^|\s)(?:hey|hi|ok|okay|a)\s+open\s+(?:t[a-z]{1,4}|j[a-z]{2,4}|s[a-z]{2,4})(?=\s|$)/);
  if (phonetic && typeof phonetic.index === 'number') {
    return cleanLower.slice(phonetic.index + phonetic[0].length).replace(/^[\s,.:;!?-]+/, '').trim();
  }
  return null;
}

export function stripFillerWords(raw) {
  return String(raw || '')
    .trim()
    .toLowerCase()
    .replace(/[.!?]+$/, '')
    .replace(/^(?:please|pls|plz|can you|could you|would you|will you|hey|hi|ok|okay|just|bhai|yaar|bro|please yaar|zara|ek baar)\s+/gi, '')
    .replace(/\s+(?:please|pls|for me|right now|now|yaar|bhai|karo|kar do|kardo|lagao|laga do)$/gi, '')
    .trim();
}

function scoreMatch(query, target) {
  const nq = normText(query);
  const nt = normText(target);
  if (!nq || !nt) return 0;
  if (nt === nq) return 100;
  if (nt.startsWith(nq)) return 92;
  if (nt.includes(nq)) return 85;
  const qWords = nq.split(' ').filter((w) => w.length >= 2);
  if (!qWords.length) return 0;
  const tWords = nt.split(' ');
  const hits = qWords.filter((w) => tWords.some((tw) => tw.includes(w) || (tw.length >= 3 && w.includes(tw)))).length;
  return Math.round((hits / qWords.length) * 78);
}

export function findLocalTrackMatch(query, ctx) {
  const isOffline = !ctx.online || ctx.offlineMode;
  const pool = isOffline
    ? [...(ctx.offlineTracks || [])]
    : [
        ...(ctx.offlineTracks || []),
        ...(ctx.liked || []),
        ...(ctx.recent || []),
        ...(ctx.queue || []),
        ...(ctx.playlists || []).flatMap((p) => p.tracks || []),
      ];
  const seen = new Set();
  const unique = [];
  for (const t of pool) {
    if (t?.id && !seen.has(t.id)) {
      seen.add(t.id);
      unique.push(t);
    }
  }
  let best = null;
  let bestScore = 0;
  for (const t of unique) {
    const s = Math.max(
      scoreMatch(query, t.title),
      scoreMatch(query, `${t.title} ${t.artist || ''}`),
      scoreMatch(query, t.artist || '') * 0.85
    );
    if (s > bestScore) {
      bestScore = s;
      best = t;
    }
  }
  const minThreshold = isOffline ? 64 : 74;
  return bestScore >= minThreshold ? { track: best, pool: unique, score: bestScore } : null;
}

export function findLocalPlaylistMatch(query, ctx) {
  const q = normText(query);
  if (!q) return null;
  if (/^(?:liked|favorite|favourite|favorites|favourites|my liked|pasand|dil wale)(?:\s+songs?)?$/.test(q)) {
    return { name: 'Liked Songs', tracks: ctx.liked || [] };
  }
  if (/^(?:downloaded|offline|cached|saved)(?:\s+(?:songs?|tracks?|music))?$/.test(q)) {
    return { name: 'Downloaded Offline', tracks: ctx.offlineTracks || [] };
  }
  if (/^(?:recent|history|recently played|last played)$/.test(q)) {
    return { name: 'Recent History', tracks: ctx.recent || [] };
  }
  let best = null;
  let bestScore = 0;
  for (const pl of (ctx.playlists || [])) {
    const s = scoreMatch(q, pl.name);
    if (s > bestScore) {
      bestScore = s;
      best = pl;
    }
  }
  return bestScore >= 45 ? best : null;
}

export function parsePlayIntent(rawClean) {
  const m = rawClean.match(
    /^(?:play|start|put on|listen to|stream|open|chalao|bajao|sunao|lagao|laga do|चलाओ|बजाओ|सुनाओ)\s+(.+)$/i
  );
  if (!m) return null;
  let rest = m[1].trim();
  if (/^(?:the\s+)?(?:next|previous|prev|last|pause|resume|again|music|song|songs|track|video|from start|from beginning|something|anything)(?:\s+(?:song|track|one))?$/.test(rest)) {
    return null;
  }
  const wantsPlaylist = /\b(?:playlist|mix|album|collection)\b/i.test(rest);
  const preferLibrary = /\b(?:my|library|offline|downloaded|saved|liked|favorite|favourite)\b/i.test(rest);
  rest = rest
    .replace(/^(?:my|the|our|this)\s+/i, '')
    .replace(/^(?:playlist|mix|song|track|music)\s+(?:called|named)?\s*/i, '')
    .replace(/\s+(?:playlist|song|track|music|on opentune|from my library|from library|offline)$/i, '')
    .trim();
  if (!rest) return null;
  return { query: rest, wantsPlaylist, preferLibrary };
}

export function matchOfflineCommand(rawText, ctx) {
  const raw = String(rawText || '').trim();
  if (!raw) return null;
  const c = stripFillerWords(raw);

  // 1. End / Dismiss conversation
  if (/^(?:bye|goodbye|bye bye|see you|stop listening|never mind|nevermind|close|dismiss|exit|cancel|nothing|that'?s all|that is all|thanks bye|ok bye|okay bye|chalo bye|theek hai|bas|अलविदा)$/.test(c)) {
    return { handled: true, reply: 'Okay, catch you later!', keepListening: false, dismiss: true };
  }

  // 2. Greetings / Help / App Knowledge (100% offline)
  if (/^(?:hi|hello|hey|heyy|hii|namaste|namaskar|salam|salaam|ram ram|sat sri akal|good morning|good afternoon|good evening|good night|yo|sup|hey buddy|hi opentune|hello opentune)$/.test(c)) {
    const cur = ctx.currentTrack?.title ? ` Now playing ${ctx.currentTrack.title}.` : '';
    return {
      handled: true,
      reply: `Hey! I'm OpenTune Mini, ready to help.${cur} Say a song, mood, or command!`,
      keepListening: true,
    };
  }
  if (/^(?:what can you do|help|commands|how to use opentune|app features|features)$/.test(c)) {
    return {
      handled: true,
      reply: 'I know all of OpenTune: say play <song>, pause/next/volume/speed/shuffle/repeat, download this song, offline mode, video mode, or auto fix!',
      keepListening: true,
    };
  }
  if (/how (?:to |do i )?(?:download|save offline)/.test(c)) {
    return {
      handled: true,
      reply: 'Tap the download icon on any song or Download All inside a playlist to cache it in your browser for offline playback.',
      keepListening: true,
    };
  }
  if (/how (?:to |do i )?(?:sync|connect).*(?:youtube|playlist|google)/.test(c)) {
    return {
      handled: true,
      reply: 'Sign in with Google from Settings or the top-right avatar, then tap Sync in Library to fetch all your YouTube playlists and liked songs.',
      keepListening: true,
    };
  }
  if (/(?:monet|theme|pure black|amoled|appearance|seekbar)/.test(c) && /how|what|change|theme/.test(c)) {
    return {
      handled: true,
      reply: 'Open Settings → Appearance to switch Theme Palette, Monet Dynamic Song Theme, Pure Black AMOLED, Player Style (V4/V8/V7/Spotify), and Wavy Seekbar.',
      keepListening: true,
    };
  }
  if (/how (?:to |do i )?(?:switch|watch).*video/.test(c)) {
    return {
      handled: true,
      reply: 'Tap the Song | Video pill above the cover in the full player (or say "video mode") to watch synced video.',
      keepListening: true,
    };
  }
  if (/how (?:to |do i )?(?:edit|hinglish).*lyrics/.test(c)) {
    return {
      handled: true,
      reply: 'Open Lyrics in the full player, tap Edit, then tap Convert to Hinglish and Save Lyrics — it updates the mini player too!',
      keepListening: true,
    };
  }

  // 2b. Auto-Fix / Repair Engine (100% offline + online diagnostics)
  if (/^(?:auto\s*fix|fix\s*(?:app|all|everything|audio|sound|playback|player|download|downloads|sync|playlists|lyrics|home|mic|wake\s*word)|repair|troubleshoot|reload\s*home)$/.test(c)) {
    const summary = ctx.runAutoFix ? ctx.runAutoFix(c) : 'Reset player state.';
    return {
      handled: true,
      reply: `Auto-Fix complete: ${summary}`,
      keepListening: false,
    };
  }

  // 3. Pause / Stop
  if (/^(?:pause|stop|hold|wait|freeze|silence)(?:\s+(?:the|this|my|current))?(?:\s+(?:song|track|music|audio|playback|playing))?$/.test(c) ||
      /^(?:ruko|rok|rok do|band|band karo|gaana roko|gana roko|pause karo|stop karo|रुको|गाना रोको|बंद करो)$/.test(c)) {
    if (ctx.isPlaying) ctx.togglePlayback();
    return { handled: true, reply: 'Paused.' };
  }

  // 4. Resume / Play
  if ((/^(?:resume|unpause|continue|start|play)(?:\s+(?:the|this|my|current))?(?:\s+(?:song|track|music|audio|playback|playing))?$/.test(c) &&
       c !== 'play song' && c !== 'play track') ||
      /^(?:chalu|chalu karo|resume karo|gaana chalao|gana chalao|chalao|wapas chalao|चालू करो|गाना चलाओ)$/.test(c)) {
    if (!ctx.isPlaying) ctx.togglePlayback();
    return { handled: true, reply: 'Resumed playback.' };
  }

  // 5. Next / Skip
  if (/^(?:play\s+|go\s+to\s+|switch\s+to\s+)?(?:the\s+)?(?:next|skip|forward|change)(?:\s+(?:the|this))?(?:\s+(?:song|track|music|one))?$/.test(c) ||
      /^skip\s+(?:to\s+)?(?:the\s+)?next(?:\s+(?:song|track))?$/.test(c) ||
      /^(?:agla|agla gaana|agla gana|next lagao|gaana badlo|gana badlo|badlo|aage badho|अगला|अगला गाना|गाना बदलो)$/.test(c)) {
    ctx.playNext();
    return { handled: true, reply: 'Skipping to next song.' };
  }

  // 6. Previous / Back
  if (/^(?:play\s+|go\s+to\s+|go\s+)?(?:the\s+)?(?:previous|prev|last|back)(?:\s+(?:the|this))?(?:\s+(?:song|track|music|one))?$/.test(c) ||
      /^(?:pichla|pichla gaana|pichla gana|peeche|wapas|पिछला|पिछला गाना)$/.test(c)) {
    ctx.playPrev();
    return { handled: true, reply: 'Playing previous song.' };
  }

  // 7. Restart / Replay
  if (/^(?:restart|replay|start over|play again|repeat this)(?:\s+(?:the|this|current))?(?:\s+(?:song|track|music))?$/.test(c) ||
      /^play\s+(?:from\s+)?(?:the\s+)?(?:start|beginning)$/.test(c) ||
      /^(?:shuru se|phir se chalao|dubara chalao)$/.test(c)) {
    ctx.seekTo(0);
    if (!ctx.isPlaying) ctx.togglePlayback();
    return { handled: true, reply: 'Restarted the song.' };
  }

  // 8. Shuffle On / Off
  if (/^(?:turn off|disable|stop|no)\s+shuffle$|^shuffle\s+off$|^unshuffle$/.test(c)) {
    ctx.setIsShuffle(false);
    return { handled: true, reply: 'Shuffle turned off.' };
  }
  if (/^(?:turn on\s+|enable\s+)?shuffle(?:\s+(?:the|this|my))?(?:\s+(?:playlist|queue|songs|music|on))?$/.test(c) ||
      /^mix\s+(?:it up|the queue|the playlist)$/.test(c)) {
    ctx.setIsShuffle(true);
    return { handled: true, reply: 'Shuffle turned on.' };
  }

  // 9. Repeat Off / One / All
  if (/^(?:turn off|disable|stop|no)\s+(?:repeat|loop|repeating|looping)$|^repeat\s+off$|^loop\s+off$/.test(c)) {
    ctx.setRepeatMode?.('none');
    return { handled: true, reply: 'Repeat turned off.' };
  }
  if (/^(?:repeat|loop)(?:\s+(?:one|this|the|current|single))?(?:\s+(?:song|track|one))?$/.test(c) &&
      !c.includes('all') && !c.includes('playlist') && !c.includes('queue')) {
    ctx.setRepeatMode?.('one');
    return { handled: true, reply: 'Repeating current song.' };
  }
  if (/^(?:repeat|loop)\s+(?:all|playlist|the playlist|queue|the queue|everything)$/.test(c)) {
    ctx.setRepeatMode?.('all');
    return { handled: true, reply: 'Repeating all songs.' };
  }

  // 10. Volume exact / up / down / mute / unmute
  const volMatch = c.match(/^(?:set\s+)?(?:the\s+)?(?:volume|sound|audio|awaaz|awaz)(?:\s+(?:to|at|level))?\s+(\d{1,3})\s*%?$/);
  if (volMatch) {
    const pct = Math.max(0, Math.min(100, Number(volMatch[1])));
    ctx.setVolume(pct / 100);
    return { handled: true, reply: `Volume set to ${pct}%.` };
  }
  if (/^(?:mute|silent|silence|awaaz band|awaz band)(?:\s+(?:the\s+)?(?:volume|audio|sound|music|song))?$/.test(c)) {
    ctx.setVolume(0);
    return { handled: true, reply: 'Muted.' };
  }
  if (/^(?:unmute|restore volume|sound on|audio on)$/.test(c)) {
    ctx.setVolume(0.8);
    return { handled: true, reply: 'Unmuted (80%).' };
  }
  if (/^(?:full volume|max volume|maximum volume)$/.test(c)) {
    ctx.setVolume(1);
    return { handled: true, reply: 'Volume set to 100%.' };
  }
  if (/^(?:volume up|turn (?:it |the volume )?up|increase (?:the )?volume|louder|awaaz badhao|awaz badhao|tez karo|आवाज बढ़ाओ)$/.test(c)) {
    const next = Math.min(1, (ctx.volume ?? 1) + 0.15);
    ctx.setVolume(next);
    return { handled: true, reply: `Volume ${Math.round(next * 100)}%.` };
  }
  if (/^(?:volume down|turn (?:it |the volume )?down|decrease (?:the )?volume|quieter|softer|lower (?:the )?volume|awaaz kam karo|awaz kam karo|dheere karo|आवाज कम करो)$/.test(c)) {
    const next = Math.max(0, (ctx.volume ?? 1) - 0.15);
    ctx.setVolume(next);
    return { handled: true, reply: `Volume ${Math.round(next * 100)}%.` };
  }

  // 11. Seek forward / backward / jump to time
  const fwdMatch = c.match(/^(?:skip|seek|jump|go|fast)?\s*(?:forward|ahead)\s+(?:by\s+)?(\d+)\s*(?:s|sec|secs|seconds|m|min|mins|minutes)?$/);
  if (fwdMatch) {
    const rawN = Number(fwdMatch[1]);
    const sec = /\b(m|min|mins|minutes)\b/.test(c) ? rawN * 60 : rawN;
    ctx.seekTo(Math.min(ctx.duration || ctx.currentTime + sec, ctx.currentTime + sec));
    return { handled: true, reply: `Skipped forward ${sec} seconds.` };
  }
  const bwdMatch = c.match(/^(?:skip|seek|jump|go)?\s*(?:back|backward|rewind)\s+(?:by\s+)?(\d+)\s*(?:s|sec|secs|seconds|m|min|mins|minutes)?$/);
  if (bwdMatch) {
    const rawN = Number(bwdMatch[1]);
    const sec = /\b(m|min|mins|minutes)\b/.test(c) ? rawN * 60 : rawN;
    ctx.seekTo(Math.max(0, ctx.currentTime - sec));
    return { handled: true, reply: `Rewound ${sec} seconds.` };
  }

  // 12. Playback Speed
  const spdMatch = c.match(/^(?:set\s+)?(?:playback\s+)?speed\s+(?:to\s+)?(\d+(?:\.\d+)?)x?$/);
  if (spdMatch) {
    const spd = Math.max(0.5, Math.min(2.0, Number(spdMatch[1])));
    ctx.updatePref('speed', spd);
    return { handled: true, reply: `Playback speed set to ${spd}x.` };
  }
  if (/^(?:normal speed|reset speed|1x speed)$/.test(c)) {
    ctx.updatePref('speed', 1);
    return { handled: true, reply: 'Playback speed reset to 1x.' };
  }
  if (/^(?:faster|speed up|increase speed)$/.test(c)) {
    const next = Math.min(2, Number(((ctx.speed || 1) + 0.15).toFixed(2)));
    ctx.updatePref('speed', next);
    return { handled: true, reply: `Speed set to ${next}x.` };
  }
  if (/^(?:slower|slow down|decrease speed)$/.test(c)) {
    const next = Math.max(0.5, Number(((ctx.speed || 1) - 0.15).toFixed(2)));
    ctx.updatePref('speed', next);
    return { handled: true, reply: `Speed set to ${next}x.` };
  }

  // 13. Sleep Timer
  const sleepMatch = c.match(/^(?:set\s+)?(?:a\s+)?sleep\s*timer\s*(?:for|to)?\s*(\d+)\s*(?:m|min|mins|minutes)?$/);
  if (sleepMatch) {
    const mins = Math.max(1, Math.min(240, Number(sleepMatch[1])));
    ctx.startSleepTimer(mins);
    return { handled: true, reply: `Sleep timer set for ${mins} minutes.` };
  }
  if (/^(?:cancel|stop|turn off|clear)\s+sleep\s*timer$/.test(c)) {
    ctx.startSleepTimer(0);
    return { handled: true, reply: 'Sleep timer cancelled.' };
  }

  // 14. Like / Unlike / Download current song
  if (/^(?:like|heart|love|favorite|favourite|save)(?:\s+(?:this|the|current))?(?:\s+(?:song|track|music))?$/.test(c)) {
    if (ctx.currentTrack) {
      ctx.toggleLike(ctx.currentTrack);
      return { handled: true, reply: `Updated favorites for ${ctx.currentTrack.title}.` };
    }
    return { handled: true, reply: 'No song is playing right now.' };
  }
  if (/^(?:download|cache|save offline)(?:\s+(?:this|the|current))?(?:\s+(?:song|track|music))?$/.test(c)) {
    if (ctx.currentTrack) {
      ctx.downloadTrack(ctx.currentTrack);
      return { handled: true, reply: `Added ${ctx.currentTrack.title} to downloads.` };
    }
    return { handled: true, reply: 'No song is playing right now.' };
  }

  // 15. Offline Mode & Theme toggles
  if (/^(?:enable|turn on|switch to|open)\s+offline\s*mode$/.test(c)) {
    ctx.setOfflineMode(true);
    return { handled: true, reply: 'Offline mode enabled.' };
  }
  if (/^(?:disable|turn off|exit)\s+offline\s*mode$|^(?:go|switch to)\s+online$/.test(c)) {
    ctx.setOfflineMode(false);
    return { handled: true, reply: 'Online mode enabled.' };
  }
  if (/^(?:enable|turn on)\s+(?:pure\s*black|amoled)(?:\s+mode)?$/.test(c)) {
    ctx.updatePref('pureBlack', true);
    return { handled: true, reply: 'Pure Black AMOLED theme enabled.' };
  }
  if (/^(?:disable|turn off)\s+(?:pure\s*black|amoled)(?:\s+mode)?$/.test(c)) {
    ctx.updatePref('pureBlack', false);
    return { handled: true, reply: 'Pure Black AMOLED theme disabled.' };
  }

  // 16. Navigation & Player Sheet
  if (/^(?:open|show|go to|switch to)\s+(?:the\s+)?home(?:\s+(?:page|screen|tab))?$/.test(c)) {
    ctx.setActiveView('home');
    return { handled: true, reply: 'Opened Home.' };
  }
  if (/^(?:open|show|go to|switch to)\s+(?:the\s+)?search(?:\s+(?:page|screen|tab))?$/.test(c)) {
    ctx.setActiveView('search');
    return { handled: true, reply: 'Opened Search.' };
  }
  if (/^(?:open|show|go to|switch to)\s+(?:the\s+)?(?:library|playlists|saved|downloads?)(?:\s+(?:page|screen|tab))?$/.test(c)) {
    ctx.setActiveView('library');
    return { handled: true, reply: 'Opened Library.' };
  }
  if (/^(?:open|show|go to|switch to|watch)\s+(?:the\s+)?(?:music\s+)?video(?:\s+mode)?$|^video\s+mode$/.test(c)) {
    ctx.setActiveView('video');
    return { handled: true, reply: 'Opened Video player.' };
  }
  if (/^(?:open|show|go to)\s+(?:the\s+)?history$/.test(c)) {
    ctx.setActiveView('history');
    return { handled: true, reply: 'Opened History.' };
  }
  if (/^(?:open|show|go to)\s+(?:the\s+)?stats$/.test(c)) {
    ctx.setActiveView('stats');
    return { handled: true, reply: 'Opened Stats.' };
  }
  if (/^(?:open|show|go to)\s+(?:the\s+)?settings$/.test(c)) {
    ctx.setSettingsOpen(true);
    return { handled: true, reply: 'Opened Settings.' };
  }
  if (/^(?:open|show|expand)\s+(?:the\s+)?(?:full\s+)?player$/.test(c)) {
    ctx.setPlayerOpen(true);
    return { handled: true, reply: 'Opened full player.' };
  }
  if (/^(?:close|minimize|hide)\s+(?:the\s+)?(?:full\s+)?player$/.test(c)) {
    ctx.setPlayerOpen(false);
    return { handled: true, reply: 'Minimized player.' };
  }
  if (/^(?:go\s+back|back)$/.test(c)) {
    ctx.goBack();
    return { handled: true, reply: 'Going back.' };
  }

  // 17. Track / Library Info Queries (100% offline)
  if (/^(?:what'?s|what is|which)\s+(?:song\s+is\s+)?(?:playing|this)$|^current\s+song$|^song\s+name$/.test(c)) {
    if (ctx.currentTrack) {
      return { handled: true, reply: `Now playing ${ctx.currentTrack.title} by ${ctx.currentTrack.artist || 'Unknown'}.` };
    }
    return { handled: true, reply: 'Nothing is playing right now.' };
  }
  if (/^(?:what'?s|what is|which)\s+(?:song\s+is\s+)?next(?:\s+in\s+queue)?$/.test(c)) {
    const next = ctx.queue?.[ctx.queueIndex + 1];
    return {
      handled: true,
      reply: next ? `Up next: ${next.title} by ${next.artist || 'Unknown'}.` : 'Nothing queued next.',
    };
  }
  if (/^(?:how many|count)\s+(?:offline|downloaded|saved)\s+songs?$/.test(c)) {
    return {
      handled: true,
      reply: `You have ${(ctx.offlineTracks || []).length} downloaded songs cached offline.`,
    };
  }

  // 18b. Song Search & Internet Web Search
  const songSearchMatch = c.match(/^(?:search|find|lookup|look up|khojo|dhundo)\s+(?:the\s+)?(?:song|track|music|video|artist)\s+(.+)$/)
    || c.match(/^(.+?)\s+(?:gaana|song)\s+(?:dhundo|search karo|khojo)$/);
  if (songSearchMatch && songSearchMatch[1]) {
    return { handled: false, songSearchQuery: songSearchMatch[1].trim() };
  }

  const webSearchMatch = c.match(/^(?:search\s+(?:the\s+)?(?:internet|web|google|online)\s+(?:for|about)?\s*|google\s+|internet\s+pe\s+(?:search|dhundo)\s+)(.+)$/)
    || c.match(/^(?:who is|what is|tell me about|define|kaun hai|kya hai)\s+(.+)$/);
  if (webSearchMatch && webSearchMatch[1]) {
    return { handled: false, webSearchQuery: webSearchMatch[1].trim() };
  }

  // 18. Play downloaded / offline / local playlist or song (works with ZERO internet!)
  if (/^(?:play|start)\s+(?:my\s+)?(?:downloaded|offline|cached)\s*(?:songs?|tracks?|music|playlist)?$/.test(c)) {
    const off = ctx.offlineTracks || [];
    if (off.length) {
      ctx.playTrack(off[0], off, 0);
      return { handled: true, reply: `Playing ${off.length} downloaded songs offline.` };
    }
    return { handled: true, reply: 'No downloaded songs cached yet.' };
  }
  if (/^(?:play|start)\s+(?:my\s+)?(?:liked|favorite|favourite)\s*(?:songs?|tracks?|playlist)?$/.test(c)) {
    const lk = ctx.liked || [];
    if (lk.length) {
      ctx.playTrack(lk[0], lk, 0);
      return { handled: true, reply: `Playing your ${lk.length} liked songs.` };
    }
    return { handled: true, reply: 'Your Liked Songs list is empty.' };
  }

  const playIntent = parsePlayIntent(c);
  if (playIntent) {
    if (playIntent.wantsPlaylist || playIntent.preferLibrary) {
      const pl = findLocalPlaylistMatch(playIntent.query, ctx);
      if (pl?.tracks?.length) {
        ctx.playTrack(pl.tracks[0], pl.tracks, 0);
        return { handled: true, reply: `Playing ${pl.name} (${pl.tracks.length} songs).` };
      }
    }
    const localHit = findLocalTrackMatch(playIntent.query, ctx);
    if (localHit && (!ctx.online || ctx.offlineMode || localHit.score >= 76)) {
      const idx = Math.max(0, localHit.pool.findIndex((t) => t.id === localHit.track.id));
      ctx.playTrack(localHit.track, localHit.pool, idx);
      return { handled: true, reply: `Playing ${localHit.track.title}.` };
    }
    return { handled: false, playQuery: playIntent.query, playIntent };
  }

  return null;
}

const MOOD_BUCKETS = [
  {
    keys: ['sad', 'lonely', 'heartbreak', 'breakup', 'cry', 'udaas', 'dukh', 'mood kharab', 'dard', 'alone'],
    reply: 'Sending good vibes your way. Playing something soothing from your library.',
    query: 'sad emotional acoustic',
  },
  {
    keys: ['happy', 'good', 'great', 'awesome', 'excited', 'khush', 'mast', 'badiya', 'party', 'dance', 'nach'],
    reply: 'Love that energy! Let’s keep the vibe upbeat.',
    query: 'upbeat dance party hits',
  },
  {
    keys: ['chill', 'relax', 'calm', 'sleep', 'night', 'lofi', 'peace', 'shaant', 'neend', 'raat', 'aaram'],
    reply: 'Time to unwind. Putting on a chill vibe for you.',
    query: 'chill lofi relax',
  },
  {
    keys: ['drive', 'driving', 'car', 'bike', 'ride', 'helmet', 'road', 'gaadi', 'safar', 'highway'],
    reply: 'Eyes on the road! Queuing up a smooth driving mix.',
    query: 'road trip driving hits',
  },
  {
    keys: ['gym', 'workout', 'run', 'running', 'exercise', 'fitness', 'hype', 'pump', 'energy'],
    reply: 'Let’s push hard! Starting high-energy tracks.',
    query: 'workout gym motivation',
  },
  {
    keys: ['love', 'romantic', 'romance', 'pyaar', 'ishq', 'mohabbat', 'date'],
    reply: 'Setting a romantic mood for you.',
    query: 'romantic love songs',
  },
  {
    keys: ['study', 'focus', 'work', 'coding', 'read', 'padhai', 'kaam'],
    reply: 'Locking in focus mode with smooth background tracks.',
    query: 'focus study instrumental',
  },
];

let trainedMiniModel = null;
let trainedMiniModelPromise = null;

export function loadTrainedMiniModel() {
  if (trainedMiniModel) return Promise.resolve(trainedMiniModel);
  if (trainedMiniModelPromise) return trainedMiniModelPromise;
  if (typeof fetch === 'undefined') return Promise.resolve(null);
  trainedMiniModelPromise = fetch('/models/opentune-mini-v2.json')
    .then((r) => (r.ok ? r.json() : null))
    .then((data) => {
      if (data?.idf && data?.centroids) trainedMiniModel = data;
      return trainedMiniModel;
    })
    .catch(() => null);
  return trainedMiniModelPromise;
}

if (typeof window !== 'undefined') {
  setTimeout(() => { loadTrainedMiniModel(); }, 1000);
}

function tokenizeForClassifier(text) {
  const clean = normText(text);
  const words = clean.split(' ').filter(Boolean);
  const grams = [...words];
  for (let i = 0; i < words.length - 1; i++) {
    grams.push(`${words[i]}_${words[i + 1]}`);
  }
  const joined = words.join(' ');
  for (let i = 0; i <= joined.length - 3; i++) {
    grams.push(`c:${joined.slice(i, i + 3)}`);
  }
  return grams;
}

export function predictTrainedIntent(text) {
  const model = trainedMiniModel;
  if (!model?.idf || !model?.centroids) return null;
  const tokens = tokenizeForClassifier(text);
  if (!tokens.length) return null;
  const tf = {};
  for (const tok of tokens) tf[tok] = (tf[tok] || 0) + 1;
  const qVec = {};
  let qSq = 0;
  for (const [tok, cnt] of Object.entries(tf)) {
    const idf = model.idf[tok];
    if (idf) {
      const w = (1 + Math.log(cnt)) * idf;
      qVec[tok] = w;
      qSq += w * w;
    }
  }
  const qNorm = Math.sqrt(qSq) || 1;
  let bestIntent = null;
  let bestScore = -1;
  for (const [intent, cVec] of Object.entries(model.centroids)) {
    let dot = 0;
    for (const [k, v] of Object.entries(qVec)) {
      if (cVec[k]) dot += v * cVec[k];
    }
    const score = dot / qNorm;
    if (score > bestScore) {
      bestScore = score;
      bestIntent = intent;
    }
  }
  if (!bestIntent || bestScore < 0.22) return null;
  const meta = model.intentMeta?.[bestIntent] || {};
  return { intent: bestIntent, score: Number(bestScore.toFixed(3)), action: meta.action || null, reply: meta.reply || '' };
}

function executeTrainedAction(action, ctx) {
  if (!action?.type) return;
  switch (action.type) {
    case 'pause': if (ctx.isPlaying) ctx.togglePlayback?.(); break;
    case 'resume': if (!ctx.isPlaying) ctx.togglePlayback?.(); break;
    case 'next': ctx.playNext?.(); break;
    case 'previous': ctx.playPrev?.(); break;
    case 'restart': ctx.seekTo?.(0); if (!ctx.isPlaying) ctx.togglePlayback?.(); break;
    case 'shuffle': ctx.setShuffle?.(Boolean(action.value)); break;
    case 'repeat': ctx.setRepeat?.(action.value || 'none'); break;
    case 'volume_up': ctx.setVolume?.(Math.min(1, (ctx.volume ?? 0.8) + 0.15)); break;
    case 'volume_down': ctx.setVolume?.(Math.max(0, (ctx.volume ?? 0.8) - 0.15)); break;
    case 'mute': ctx.setVolume?.(0); break;
    case 'unmute': ctx.setVolume?.(ctx.volume > 0 ? ctx.volume : 0.8); break;
    case 'like_current': if (ctx.currentTrack) ctx.toggleLike?.(ctx.currentTrack); break;
    case 'download_current': if (ctx.currentTrack) ctx.downloadTrack?.(ctx.currentTrack); break;
    case 'seek_forward': ctx.seekTo?.((ctx.progress || 0) + (action.seconds || 15)); break;
    case 'seek_backward': ctx.seekTo?.(Math.max(0, (ctx.progress || 0) - (action.seconds || 15))); break;
    case 'auto_fix': ctx.runAutoFix?.('auto fix'); break;
    case 'navigate':
      if (action.view === 'video') ctx.setPlayerMode?.('video');
      else if (action.view) ctx.navigate?.(action.view);
      break;
    default: break;
  }
}

export function runOpenTuneMiniTalk(rawText, ctx = {}) {
  const cmd = matchOfflineCommand(rawText, ctx);
  if (cmd?.handled) return cmd;

  const c = stripFillerWords(rawText);
  if (!c) {
    return { handled: true, reply: "I'm listening! Tell me a song, mood, or command.", keepListening: true };
  }

  // Trained TF-IDF + Char 3-gram Intent Classifier (<1ms local inference)
  const pred = predictTrainedIntent(rawText);
  if (pred && !['play_song', 'song_search', 'web_search'].includes(pred.intent)) {
    if (pred.action?.type === 'mood') {
      const bucket = MOOD_BUCKETS.find((b) => b.keys.some((k) => k.includes(pred.action.mood)));
      const pool = [...(ctx.offlineTracks || []), ...(ctx.liked || []), ...(ctx.recent || [])];
      if (pool.length) {
        const idx = Math.floor(Math.random() * Math.min(pool.length, 12));
        ctx.playTrack?.(pool[idx], pool, idx);
        return { handled: true, reply: `${pred.reply || bucket?.reply || 'Playing a mix.'} Starting with ${pool[idx].title}.`, keepListening: false };
      }
      if (bucket) return { handled: true, reply: pred.reply || bucket.reply, playQuery: bucket.query };
    }
    executeTrainedAction(pred.action, ctx);
    if (pred.reply) {
      return { handled: true, reply: pred.reply, keepListening: !pred.action };
    }
  }
  if (pred?.intent === 'web_search') {
    return { handled: false, webSearchQuery: rawText };
  }

  // Conversational Hinglish / Hindi / English small talk
  if (/^(?:kya haal|kya hal|kaise ho|kaisa hai|how are you|how r u|whats up|what's up|sab badiya|aur batao)$/.test(c)) {
    const cur = ctx.currentTrack?.title ? ` Currently jamming to ${ctx.currentTrack.title}.` : '';
    return { handled: true, reply: `I'm doing great and ready to DJ for you!${cur} What should we play?`, keepListening: true };
  }
  if (/^(?:thank you|thanks|thx|shukriya|dhanyavaad|dhanyawad|tysm)$/.test(c)) {
    return { handled: true, reply: 'Anytime! Just call me whenever you want to switch tracks or vibe.', keepListening: false };
  }
  if (/^(?:love you|i love you|you are awesome|good job|nice|cool|mast hai|badhiya)$/.test(c)) {
    return { handled: true, reply: 'Right back at you! Enjoy the music.', keepListening: false };
  }
  if (/^(?:who made you|who created you|tum kaun ho|aap kaun ho|what is your name|tumhara naam)$/.test(c)) {
    return { handled: true, reply: "I'm OpenTune Mini, your inbuilt offline AI music buddy. I can control playback, switch songs, and chat even without internet!", keepListening: true };
  }
  if (/^(?:what time is it|time|abhi kya time hai|samay)$/.test(c)) {
    const now = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    return { handled: true, reply: `It's ${now}.`, keepListening: true };
  }
  if (/^(?:tell me a joke|joke|chutkula|make me laugh)$/.test(c)) {
    const jokes = [
      'Why did the musician get locked out? Because he forgot his keys — C major and A minor!',
      'What is a DJ’s favorite vegetable? Turnip the beat!',
      'Why did the headphone break up with the phone? Too many mixed signals!',
    ];
    return { handled: true, reply: jokes[Math.floor(Math.random() * jokes.length)], keepListening: true };
  }
  if (/^(?:suggest|recommend|what should i listen|kuch achha sunao|koi gaana sunao|bored|bore ho raha)/.test(c)) {
    const pool = [...(ctx.offlineTracks || []), ...(ctx.liked || []), ...(ctx.recent || [])];
    if (pool.length) {
      const pick = pool[Math.floor(Math.random() * Math.min(pool.length, 15))];
      ctx.playTrack?.(pick, pool, pool.indexOf(pick));
      return { handled: true, reply: `How about "${pick.title}"${pick.artist ? ` by ${pick.artist}` : ''}? Playing it now!`, keepListening: false };
    }
    return { handled: true, reply: 'Tell me a song name or mood like chill, workout, romantic, or party!', keepListening: true };
  }

  // Mood / Vibe detection -> plays from local/offline library or returns vibe reply
  for (const bucket of MOOD_BUCKETS) {
    if (bucket.keys.some((k) => c.includes(k))) {
      const pool = [...(ctx.offlineTracks || []), ...(ctx.liked || []), ...(ctx.recent || [])];
      if (pool.length) {
        const idx = Math.floor(Math.random() * Math.min(pool.length, 12));
        ctx.playTrack?.(pool[idx], pool, idx);
        return { handled: true, reply: `${bucket.reply} Starting with ${pool[idx].title}.`, keepListening: false };
      }
      return { handled: true, reply: bucket.reply, playQuery: bucket.query };
    }
  }

  if (cmd?.playQuery) return cmd;

  // Direct downloaded/cached song name match even without saying "play"
  const directHit = findLocalTrackMatch(c, ctx);
  if (directHit && directHit.score >= 72) {
    const idx = Math.max(0, directHit.pool.findIndex((t) => t.id === directHit.track.id));
    ctx.playTrack?.(directHit.track, directHit.pool, idx);
    return {
      handled: true,
      reply: `Playing ${directHit.track.title}${directHit.track.artist ? ` by ${directHit.track.artist}` : ''} from offline cache.`,
      keepListening: false,
    };
  }

  return {
    handled: false,
    reply: "I didn't quite catch that offline. Try saying pause, next, volume 70, shuffle on, or play a song!",
  };
}
