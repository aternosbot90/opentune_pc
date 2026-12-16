const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const http = require('http');
const { Readable } = require('stream');

let electronApp = null;
try {
  const electron = require('electron');
  electronApp = electron.app || null;
} catch (_) {}

let innertubeProvider = null;
let guestInnertubeProvider = null;
function setInnertubeProvider(fn, guestFn = null) {
  innertubeProvider = typeof fn === 'function' ? fn : null;
  guestInnertubeProvider = typeof guestFn === 'function' ? guestFn : null;
}

function getUserDataBinDir() {
  if (electronApp) {
    try {
      return path.join(electronApp.getPath('userData'), 'bin');
    } catch (_) {}
  }
  return null;
}

function getAudioCacheDir() {
  if (electronApp) {
    try {
      const p = path.join(electronApp.getPath('userData'), 'audio_cache');
      if (!fs.existsSync(p)) fs.mkdirSync(p, { recursive: true });
      return p;
    } catch (_) {}
  }
  return null;
}

function findCachedAudioFile(videoId) {
  if (!videoId) return null;
  const cacheDir = getAudioCacheDir();
  if (cacheDir && fs.existsSync(cacheDir)) {
    for (const ext of ['.m4a', '.opus', '.webm', '.mp3']) {
      const p = path.join(cacheDir, `${videoId}${ext}`);
      try {
        if (fs.existsSync(p) && fs.statSync(p).size > 15000) return p;
      } catch (_) {}
    }
  }
  return null;
}

const streamCache = new Map(); // cacheKey -> { url, expireAt }
const inflightExtractions = new Map(); // cacheKey -> Promise<string>
let proxyServer = null;
let proxyPort = 0;
let proxyInitPromise = null;
let ytDlpProvisionPromise = null;

function clearStreamCache() {
  streamCache.clear();
  inflightExtractions.clear();
}

function getYtDlpPath() {
  const candidates = process.platform === 'win32'
    ? ['yt-dlp.exe', 'yt-dlp']
    : (process.platform === 'darwin' ? ['yt-dlp_macos', 'yt-dlp'] : ['yt-dlp']);

  // 1. Check user-data bin directory (auto-provisioned or updated binaries)
  const userBinDir = getUserDataBinDir();
  if (userBinDir) {
    for (const binName of candidates) {
      const userBin = path.join(userBinDir, binName);
      if (fs.existsSync(userBin)) {
        try { fs.chmodSync(userBin, 0o755); } catch (_) {}
        return userBin;
      }
    }
  }

  // 2. Check packaged application resources (e.g. OpenTune.app/Contents/Resources/bin)
  if (process.resourcesPath) {
    for (const binName of candidates) {
      const packagedBin = path.join(process.resourcesPath, 'bin', binName);
      if (fs.existsSync(packagedBin)) {
        try { fs.chmodSync(packagedBin, 0o755); } catch (_) {}
        return packagedBin;
      }
    }
  }

  // 3. Check local source bin directory
  for (const binName of candidates) {
    const localBin = path.join(__dirname, 'bin', binName);
    if (fs.existsSync(localBin)) {
      try { fs.chmodSync(localBin, 0o755); } catch (_) {}
      return localBin;
    }
  }

  // 4. Check standard macOS & Linux system installation paths
  if (process.platform === 'darwin') {
    const home = process.env.HOME || '';
    const macPaths = [
      '/opt/homebrew/bin/yt-dlp',
      '/opt/homebrew/sbin/yt-dlp',
      '/usr/local/bin/yt-dlp',
      '/usr/bin/yt-dlp',
      path.join(home, '.local', 'bin', 'yt-dlp'),
      path.join(home, 'bin', 'yt-dlp')
    ];
    for (const macPath of macPaths) {
      if (fs.existsSync(macPath)) {
        try { fs.chmodSync(macPath, 0o755); } catch (_) {}
        return macPath;
      }
    }
  } else if (process.platform === 'linux') {
    const home = process.env.HOME || '';
    const linuxPaths = [
      '/usr/local/bin/yt-dlp',
      '/usr/bin/yt-dlp',
      path.join(home, '.local', 'bin', 'yt-dlp'),
      path.join(home, 'bin', 'yt-dlp')
    ];
    for (const linuxPath of linuxPaths) {
      if (fs.existsSync(linuxPath)) {
        try { fs.chmodSync(linuxPath, 0o755); } catch (_) {}
        return linuxPath;
      }
    }
  }

  return 'yt-dlp';
}

function testBinaryExecutable(binPath) {
  return new Promise((resolve) => {
    try {
      const child = spawn(binPath, ['--version'], { windowsHide: true, env: process.env });
      let done = false;
      const timer = setTimeout(() => {
        if (!done) { done = true; try { child.kill('SIGKILL'); } catch (_) {} resolve(false); }
      }, 3500);
      child.on('error', () => {
        if (!done) { done = true; clearTimeout(timer); resolve(false); }
      });
      child.on('close', (code) => {
        if (!done) { done = true; clearTimeout(timer); resolve(code === 0); }
      });
    } catch (_) {
      resolve(false);
    }
  });
}

/**
 * Ensures a working yt-dlp binary is available on the machine.
 * If missing, automatically downloads the official standalone executable into userData/bin.
 */
async function ensureYtDlpBinary() {
  const current = getYtDlpPath();
  if (fs.existsSync(current)) {
    try { fs.chmodSync(current, 0o755); } catch (_) {}
    return current;
  }

  const isWorking = await testBinaryExecutable(current);
  if (isWorking) return current;

  if (ytDlpProvisionPromise) return ytDlpProvisionPromise;

  ytDlpProvisionPromise = (async () => {
    const userBinDir = getUserDataBinDir();
    if (!userBinDir) return current;

    try {
      fs.mkdirSync(userBinDir, { recursive: true });
    } catch (_) {}

    let binName = 'yt-dlp';
    let dlUrl = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp';
    if (process.platform === 'win32') {
      binName = 'yt-dlp.exe';
      dlUrl = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe';
    } else if (process.platform === 'darwin') {
      binName = 'yt-dlp_macos';
      dlUrl = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos';
    }

    const targetPath = path.join(userBinDir, binName);
    if (fs.existsSync(targetPath)) {
      try { fs.chmodSync(targetPath, 0o755); } catch (_) {}
      return targetPath;
    }

    console.log(`[OpenTune] yt-dlp binary not found. Auto-provisioning ${binName} from ${dlUrl}...`);
    try {
      const resp = await fetch(dlUrl, {
        headers: { 'User-Agent': 'OpenTune-Desktop/3.1.1' }
      });
      if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
      const arrayBuf = await resp.arrayBuffer();
      const buf = Buffer.from(arrayBuf);
      if (buf.length < 50000) throw new Error(`Incomplete binary download (${buf.length} bytes)`);

      const tempFile = `${targetPath}.tmp-${Date.now()}`;
      await fs.promises.writeFile(tempFile, buf);
      try { fs.chmodSync(tempFile, 0o755); } catch (_) {}
      await fs.promises.rename(tempFile, targetPath);
      try { fs.chmodSync(targetPath, 0o755); } catch (_) {}
      console.log(`[OpenTune] Successfully installed yt-dlp binary at ${targetPath}`);
      return targetPath;
    } catch (dlErr) {
      console.warn('[OpenTune] Could not auto-download yt-dlp binary:', dlErr.message);
      return current;
    }
  })().finally(() => {
    ytDlpProvisionPromise = null;
  });

  return ytDlpProvisionPromise;
}

// Background auto-provision check on startup
ensureYtDlpBinary().catch(() => {});

/**
 * Resolves raw stream URL using yt-dlp with caching
 */
function getNetscapeCookiesFile() {
  const userBinDir = getUserDataBinDir();
  if (userBinDir) {
    const p = path.join(userBinDir, 'yt_cookies.txt');
    if (fs.existsSync(p) && fs.statSync(p).size > 10) return p;
  }
  const localCookie = path.join(__dirname, '.session', 'yt_cookies.txt');
  if (fs.existsSync(localCookie) && fs.statSync(localCookie).size > 10) return localCookie;
  return null;
}

function syncNetscapeCookies(cookieString) {
  if (!cookieString || typeof cookieString !== 'string') return null;
  const targetDir = getUserDataBinDir() || path.join(__dirname, '.session');
  try { fs.mkdirSync(targetDir, { recursive: true }); } catch (_) {}
  const targetFile = path.join(targetDir, 'yt_cookies.txt');
  try {
    const lines = ['# Netscape HTTP Cookie File', '# https://curl.haxx.se/rfc/cookie_spec.html'];
    const parts = cookieString.split(';');
    for (const part of parts) {
      const trimmed = part.trim();
      if (!trimmed) continue;
      const eqIdx = trimmed.indexOf('=');
      if (eqIdx <= 0) continue;
      const name = trimmed.substring(0, eqIdx).trim();
      const val = trimmed.substring(eqIdx + 1).trim();
      if (!name) continue;
      lines.push(`.youtube.com\tTRUE\t/\tTRUE\t2147483647\t${name}\t${val}`);
    }
    fs.writeFileSync(targetFile, lines.join('\n'), 'utf8');
    return targetFile;
  } catch (e) {
    return null;
  }
}

function normalizeAudioQuality(q) {
  const val = String(q || '').trim().toLowerCase();
  if (val === 'max' || val === 'high' || val === 'standard' || val === 'low') return val;
  return 'standard';
}

function getFormatConfigForQuality(quality) {
  const q = normalizeAudioQuality(quality);
  if (q === 'max') {
    return {
      selector: 'bestaudio/best',
      sortArg: 'abr,asr'
    };
  }
  if (q === 'high') {
    return {
      selector: 'bestaudio[ext=m4a][abr<=270]/bestaudio[ext=m4a]/bestaudio/best',
      sortArg: 'abr,ext:m4a'
    };
  }
  if (q === 'low') {
    return {
      selector: 'worstaudio[abr>=45]/bestaudio[abr<=80]/worstaudio/best[height<=240]',
      sortArg: '+abr'
    };
  }
  return {
    selector: 'bestaudio[ext=webm][abr<=175]/bestaudio[abr<=175]/bestaudio/best[height<=480]/best',
    sortArg: ''
  };
}

async function getInnertubeVisitorData() {
  try {
    if (guestInnertubeProvider) {
      const g = await guestInnertubeProvider();
      const vd = g?.session?.context?.client?.visitorData;
      if (vd) return vd;
    }
  } catch (_) {}
  try {
    if (innertubeProvider) {
      const yt = await innertubeProvider();
      const vd = yt?.session?.context?.client?.visitorData;
      if (vd) return vd;
    }
  } catch (_) {}
  return '';
}

async function extractAudioViaVisionOS(videoId, quality = 'standard') {
  if (!videoId) return null;
  const q = normalizeAudioQuality(quality);
  const vd = await getInnertubeVisitorData();
  const body = JSON.stringify({
    context: {
      client: {
        clientName: 'VISIONOS',
        clientVersion: '1.02',
        deviceMake: 'Apple',
        deviceModel: 'RealityDevice17,1',
        userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
        osName: 'visionOS',
        osVersion: '26.5.23O471',
        hl: 'en',
        gl: 'US',
        ...(vd ? { visitorData: vd } : {})
      }
    },
    videoId,
    contentCheckOk: true,
    racyCheckOk: true
  });
  const headers = {
    'Content-Type': 'application/json',
    'X-YouTube-Client-Name': '101',
    'X-YouTube-Client-Version': '1.02',
    'Origin': 'https://www.youtube.com',
    'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)'
  };
  if (vd) headers['X-Goog-Visitor-Id'] = vd;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 3500);
  try {
    const res = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
      method: 'POST',
      headers,
      body,
      signal: controller.signal
    });
    if (!res.ok) return null;
    const data = await res.json();
    if (data?.playabilityStatus?.status && data.playabilityStatus.status !== 'OK') return null;
    const allFormats = [
      ...(data?.streamingData?.adaptiveFormats || []),
      ...(data?.streamingData?.formats || [])
    ].filter(f => {
      if (!f || !f.url || typeof f.mimeType !== 'string' || !f.mimeType.startsWith('audio/')) return false;
      const mime = f.mimeType.toLowerCase();
      if (mime.includes('ac-3') || mime.includes('ec-3')) return false;
      return true;
    });
    if (allFormats.length === 0) return null;
    allFormats.sort((a, b) => {
      const aBr = Number(a.bitrate) || 0;
      const bBr = Number(b.bitrate) || 0;
      if (q === 'low') {
        const aScore = aBr >= 45000 ? aBr : 9999999;
        const bScore = bBr >= 45000 ? bBr : 9999999;
        return aScore - bScore;
      }
      if (q === 'high') {
        const aM4a = String(a.mimeType || '').includes('mp4a') && aBr <= 280000 ? 1 : 0;
        const bM4a = String(b.mimeType || '').includes('mp4a') && bBr <= 280000 ? 1 : 0;
        if (bM4a !== aM4a) return bM4a - aM4a;
      } else if (q === 'standard') {
        const aStd = aBr <= 180000 ? 1 : 0;
        const bStd = bBr <= 180000 ? 1 : 0;
        if (bStd !== aStd) return bStd - aStd;
      }
      return bBr - aBr;
    });
    const picked = allFormats[0];
    if (picked?.url && !picked.url.includes('.m3u8')) {
      console.log(`[OpenTune] Resolved ${q} stream via VISIONOS for ${videoId}`);
      return picked.url;
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function extractStreamViaInnertube(videoId, quality = 'standard') {
  try {
    const visionUrl = await extractAudioViaVisionOS(videoId, quality);
    if (visionUrl) return visionUrl;
  } catch (_) {}
  if ((!innertubeProvider && !guestInnertubeProvider) || !videoId) return null;
  const instances = [];
  if (guestInnertubeProvider) {
    try { const g = await guestInnertubeProvider(); if (g) instances.push({ yt: g, isGuest: true }); } catch (_) {}
  }
  if (innertubeProvider) {
    try { const yt = await innertubeProvider(); if (yt && !instances.some(x => x.yt === yt)) instances.push({ yt, isGuest: false }); } catch (_) {}
  }
  if (instances.length === 0) return null;

  const q = normalizeAudioQuality(quality);
  for (const { yt, isGuest } of instances) {
    const clientsToTry = isGuest ? ['ANDROID_VR', 'TV', 'IOS', 'ANDROID'] : ['ANDROID_VR', 'TV', undefined];
    for (const client of clientsToTry) {
      try {
        const infoPromise = client
          ? yt.getBasicInfo(videoId, { client })
          : yt.getBasicInfo(videoId);
        const info = await Promise.race([
          infoPromise,
          new Promise((_, rej) => setTimeout(() => rej(new Error('Innertube timeout')), 4500))
        ]);
        if (info?.playability_status?.status && info.playability_status.status !== 'OK') continue;
        const allFormats = [
          ...(info?.streaming_data?.adaptive_formats || []),
          ...(info?.streaming_data?.formats || [])
        ].filter(f => {
          if (!f || !f.has_audio) return false;
          const mime = String(f.mime_type || '').toLowerCase();
          if (mime.includes('ac-3') || mime.includes('ec-3')) return false;
          return true;
        });

        if (allFormats.length === 0) continue;

        allFormats.sort((a, b) => {
          const aAudioOnly = a.has_video ? 0 : 1;
          const bAudioOnly = b.has_video ? 0 : 1;
          if (bAudioOnly !== aAudioOnly) return bAudioOnly - aAudioOnly;
          const aBr = a.bitrate || 0;
          const bBr = b.bitrate || 0;
          if (q === 'low') {
            const aScore = aBr >= 45000 ? aBr : 9999999;
            const bScore = bBr >= 45000 ? bBr : 9999999;
            return aScore - bScore;
          }
          if (q === 'high') {
            const aM4a = String(a.mime_type || '').includes('mp4a') && aBr <= 280000 ? 1 : 0;
            const bM4a = String(b.mime_type || '').includes('mp4a') && bBr <= 280000 ? 1 : 0;
            if (bM4a !== aM4a) return bM4a - aM4a;
          } else if (q === 'standard') {
            const aStd = aBr <= 180000 ? 1 : 0;
            const bStd = bBr <= 180000 ? 1 : 0;
            if (bStd !== aStd) return bStd - aStd;
          }
          return bBr - aBr;
        });

        for (const fmt of allFormats) {
          let url = fmt.url || '';
          if (!url && typeof fmt.decipher === 'function') {
            try {
              url = await fmt.decipher(yt.session?.player);
            } catch (_) {}
          }
          if (url && url.startsWith('http') && !url.includes('.m3u8')) {
            if (client === 'IOS') {
              try {
                const probe = await fetch(url, {
                  headers: {
                    'Range': 'bytes=0-0',
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36'
                  },
                  signal: AbortSignal.timeout(1500)
                });
                if (probe.status === 403 || probe.status === 410) continue;
              } catch (_) {}
            }
            console.log(`[OpenTune] Resolved ${q} stream via Innertube (${client || 'default'}) for ${videoId}`);
            return url;
          }
        }
      } catch (_) {}
    }
  }
  return null;
}

async function extractVideoViaInnertube(videoId, resolution = '720') {
  if ((!innertubeProvider && !guestInnertubeProvider) || !videoId) return null;
  const instances = [];
  if (guestInnertubeProvider) {
    try { const g = await guestInnertubeProvider(); if (g) instances.push({ yt: g, isGuest: true }); } catch (_) {}
  }
  if (innertubeProvider) {
    try { const yt = await innertubeProvider(); if (yt && !instances.some(x => x.yt === yt)) instances.push({ yt, isGuest: false }); } catch (_) {}
  }
  if (instances.length === 0) return null;

  const targetHeight = parseInt(String(resolution || '720').replace(/p$/i, ''), 10) || 720;
  for (const { yt, isGuest } of instances) {
    const clientsToTry = isGuest ? ['ANDROID_VR', 'TV', 'IOS', 'ANDROID'] : ['ANDROID_VR', 'TV', undefined];
    for (const client of clientsToTry) {
      try {
        const infoPromise = client
          ? yt.getBasicInfo(videoId, { client })
          : yt.getBasicInfo(videoId);
        const info = await Promise.race([
          infoPromise,
          new Promise((_, rej) => setTimeout(() => rej(new Error('Innertube timeout')), 4500))
        ]);
        if (info?.playability_status?.status && info.playability_status.status !== 'OK') continue;
        const allFormats = [
          ...(info?.streaming_data?.adaptive_formats || []),
          ...(info?.streaming_data?.formats || [])
        ].filter(f => f && f.has_video && (f.height || 0) <= targetHeight);

        if (allFormats.length === 0) continue;

        allFormats.sort((a, b) => {
          const aH = a.height || 0;
          const bH = b.height || 0;
          if (bH !== aH) return bH - aH;
          const codecRank = (m) => {
            const s = String(m || '').toLowerCase();
            if (s.includes('avc1')) return 3;
            if (s.includes('vp9') || s.includes('vp09')) return 2;
            if (s.includes('mp4')) return 2;
            return 1;
          };
          const cDiff = codecRank(b.mime_type) - codecRank(a.mime_type);
          if (cDiff !== 0) return cDiff;
          return (b.bitrate || 0) - (a.bitrate || 0);
        });

        for (const fmt of allFormats) {
          let url = fmt.url || '';
          if (!url && typeof fmt.decipher === 'function') {
            try {
              url = await fmt.decipher(yt.session?.player);
            } catch (_) {}
          }
          if (url && url.startsWith('http') && !url.includes('.m3u8')) {
            console.log(`[OpenTune] Fast video resolved (${fmt.height || targetHeight}p via ${client}) for ${videoId}`);
            return url;
          }
        }
      } catch (_) {}
    }
  }
  return null;
}

async function extractStreamUrlWithFormat(rawTarget, formatSelector = 'bestaudio/best[height<=480]/best', cachePrefix = 'play', sortArg = '', quality = 'standard', skipInnertube = false) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  if (!videoId) throw new Error('Video ID is required for stream extraction');
  const now = Date.now();
  const cacheKey = `${cachePrefix}:${videoId}`;
  if (!skipInnertube && streamCache.has(cacheKey)) {
    const cached = streamCache.get(cacheKey);
    if (cached.expireAt > now) {
      return cached.url;
    }
  }

  if (!skipInnertube && inflightExtractions.has(cacheKey)) {
    return inflightExtractions.get(cacheKey);
  }

  const job = (async () => {
    // Fast-path: in-process Innertube extraction (~250-400ms vs 3-4s yt-dlp subprocess)
    if (!skipInnertube) {
      try {
        const isVideo = cachePrefix.startsWith('vid_');
        const fastUrl = isVideo
          ? await extractVideoViaInnertube(videoId, cachePrefix.replace('vid_', ''))
          : await extractStreamViaInnertube(videoId, quality);
        if (fastUrl && fastUrl.startsWith('http')) {
          streamCache.set(cacheKey, { url: fastUrl, expireAt: Date.now() + 90 * 60 * 1000 });
          return fastUrl;
        }
      } catch (_) {}
    }

    const ytDlpPath = await ensureYtDlpBinary();
    return new Promise((resolve, reject) => {
      const videoUrl = `https://www.youtube.com/watch?v=${videoId}`;
      const effectiveFormat = formatSelector || 'bestaudio/best[height<=480]/best';
      const args = [
        '-g',
        '-f', effectiveFormat,
        ...(sortArg ? ['-S', sortArg] : []),
        '--no-playlist',
        '--no-warnings',
        '--no-check-certificates',
        '--force-ipv4',
        '--socket-timeout', '10'
      ];

      const cookieFile = getNetscapeCookiesFile();
      if (cookieFile && fs.existsSync(cookieFile)) {
        args.push('--cookies', cookieFile);
      }
      args.push(videoUrl);

      const child = spawn(ytDlpPath, args, { windowsHide: true, env: process.env });
      let stdout = '';
      let stderr = '';
      let settled = false;

      const timeout = setTimeout(() => {
        if (settled) return;
        settled = true;
        try { child.kill('SIGKILL'); } catch (_) {}
        reject(new Error(`Stream extraction timed out for ${videoId}`));
      }, 25000);

      child.stdout.on('data', (d) => { stdout += d.toString(); });
      child.stderr.on('data', (d) => { stderr += d.toString(); });

      child.on('close', async (code) => {
        clearTimeout(timeout);
        if (settled) return;
        if (code === 0) {
          const url = stdout.trim().split('\n')[0].trim();
          if (url && url.startsWith('http')) {
            settled = true;
            streamCache.set(cacheKey, { url, expireAt: Date.now() + 4 * 3600 * 1000 });
            resolve(url);
            return;
          }
        }
        try {
          const itUrl = await extractStreamViaInnertube(videoId, quality);
          if (!settled && itUrl && itUrl.startsWith('http')) {
            settled = true;
            streamCache.set(cacheKey, { url: itUrl, expireAt: Date.now() + 4 * 3600 * 1000 });
            resolve(itUrl);
            return;
          }
        } catch (_) {}
        if (!settled) {
          settled = true;
          reject(new Error(`Failed to extract audio stream for ${videoId}: ${stderr || 'Unknown error'}`));
        }
      });

      child.on('error', (err) => {
        clearTimeout(timeout);
        if (settled) return;
        settled = true;
        reject(new Error(`Error launching yt-dlp (${ytDlpPath}): ${err.message}`));
      });
    });
  })().finally(() => {
    if (inflightExtractions.get(cacheKey) === job) {
      inflightExtractions.delete(cacheKey);
    }
  });

  inflightExtractions.set(cacheKey, job);
  return job;
}

const rangeChunkCache = new Map();

function setRangeChunkCache(key, buf) {
  if (!buf || buf.length === 0 || buf.length > 600 * 1024) return;
  if (rangeChunkCache.size >= 96) {
    const oldest = rangeChunkCache.keys().next().value;
    if (oldest) rangeChunkCache.delete(oldest);
  }
  rangeChunkCache.set(key, buf);
}

async function fetchBoundedChunk(rawUrl, start, end, refreshFn, abortSignal = null) {
  const mkHeaders = (s, e) => ({
    'Range': `bytes=${s}-${e}`,
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
    'Referer': 'https://music.youtube.com/'
  });
  let url = rawUrl;
  let reqEnd = end;
  let gvRes;
  for (let attempt = 0; attempt < 3; attempt++) {
    const sig = abortSignal
      ? AbortSignal.any([abortSignal, AbortSignal.timeout(18000)])
      : AbortSignal.timeout(18000);
    try {
      gvRes = await fetch(url, { headers: mkHeaders(start, reqEnd), signal: sig });
      if (gvRes.status === 403 || gvRes.status === 410) {
        if (attempt === 0 && (reqEnd - start + 1) > 262144) {
          reqEnd = Math.min(reqEnd, start + 262144 - 1);
          continue;
        }
        url = await refreshFn(attempt >= 2);
        continue;
      }
      return { gvRes, url, actualEnd: reqEnd };
    } catch (err) {
      if (abortSignal?.aborted) throw err;
      if (attempt >= 2) throw err;
      url = await refreshFn(attempt >= 1);
    }
  }
  return { gvRes, url, actualEnd: reqEnd };
}

async function pipeWebBodyToRes(body, res, isAbortedFn, cacheKeyPrefix = null, rangeStart = 0, rangeEnd = 0) {
  if (!body) return;
  const parts = cacheKeyPrefix ? [] : null;
  for await (const chunk of body) {
    if (isAbortedFn() || res.destroyed || res.writableEnded) return;
    const buf = Buffer.from(chunk);
    if (parts) parts.push(buf);
    const ok = res.write(buf);
    if (!ok && !isAbortedFn() && !res.destroyed) {
      await new Promise((r) => {
        const done = () => {
          res.removeListener('close', done);
          res.removeListener('drain', done);
          r();
        };
        res.once('drain', done);
        res.once('close', done);
      });
    }
  }
  if (parts && !isAbortedFn()) {
    const full = Buffer.concat(parts);
    if (full.length === (rangeEnd - rangeStart + 1)) {
      setRangeChunkCache(`${cacheKeyPrefix}:${rangeStart}-${rangeEnd}`, full);
    }
  }
}

const fullAudioCache = new Map();
const inflightFullAudio = new Map();

function setFullAudioCache(key, entry) {
  if (fullAudioCache.size >= 10) {
    const oldest = fullAudioCache.keys().next().value;
    if (oldest) fullAudioCache.delete(oldest);
  }
  fullAudioCache.set(key, entry);
}

function bufferFullAudioInBackground(cacheKey, rawUrl, totalBytes, contentType, firstBuf, startOffset, refreshRawUrl) {
  if (!totalBytes || totalBytes > 24 * 1024 * 1024 || fullAudioCache.has(cacheKey)) return null;
  if (inflightFullAudio.has(cacheKey)) return inflightFullAudio.get(cacheKey);
  const job = (async () => {
    try {
      const fullBuf = Buffer.allocUnsafe(totalBytes);
      firstBuf.copy(fullBuf, 0);
      const chunkSize = 524288; // 512 KB bounded chunks (googlevideo ANDROID_VR rejects >1MB ranges with 403)
      const ranges = [];
      for (let off = startOffset; off < totalBytes; off += chunkSize) {
        ranges.push([off, Math.min(totalBytes - 1, off + chunkSize - 1)]);
      }
      let currentUrl = rawUrl;
      const concurrency = 6;
      for (let i = 0; i < ranges.length; i += concurrency) {
        const batch = ranges.slice(i, i + concurrency);
        const parts = await Promise.all(batch.map(async ([s, e]) => {
          const { gvRes, url } = await fetchBoundedChunk(currentUrl, s, e, refreshRawUrl);
          currentUrl = url;
          if (!gvRes || (!gvRes.ok && gvRes.status !== 206)) throw new Error(`HTTP ${gvRes?.status || 0}`);
          return { s, buf: Buffer.from(await gvRes.arrayBuffer()) };
        }));
        for (const { s, buf } of parts) {
          if (!buf || buf.length === 0) throw new Error('Empty audio chunk');
          buf.copy(fullBuf, s);
        }
      }
      const entry = {
        buf: fullBuf,
        contentType,
        expireAt: Date.now() + 30 * 60 * 1000
      };
      setFullAudioCache(cacheKey, entry);
      return entry;
    } catch (err) {
      console.warn(`[OpenTune Proxy] Full audio buffer notice for ${cacheKey}:`, err?.message || err);
      return null;
    } finally {
      inflightFullAudio.delete(cacheKey);
    }
  })();
  inflightFullAudio.set(cacheKey, job);
  return job;
}

async function streamRemainingChunks(rawUrl, startOffset, finalEnd, isVideoReq, res, isAbortedFn, refreshRawUrl, abortSignal = null, cacheKeyPrefix = null) {
  const chunkSize = 524288; // <= 512 KB bounded chunks for ANDROID_VR
  let currentUrl = rawUrl;
  let offset = startOffset;

  while (offset <= finalEnd && !isAbortedFn() && !res.destroyed && !res.writableEnded) {
    const end = Math.min(finalEnd, offset + chunkSize - 1);
    const cachedBuf = cacheKeyPrefix ? rangeChunkCache.get(`${cacheKeyPrefix}:${offset}-${end}`) : null;
    if (cachedBuf && cachedBuf.length === (end - offset + 1)) {
      const ok = res.write(cachedBuf);
      if (!ok && !isAbortedFn() && !res.destroyed) {
        await new Promise((r) => {
          const done = () => {
            res.removeListener('close', done);
            res.removeListener('drain', done);
            r();
          };
          res.once('drain', done);
          res.once('close', done);
        });
      }
      offset = end + 1;
      continue;
    }

    try {
      const { gvRes: chunkRes, url: updatedUrl, actualEnd } = await fetchBoundedChunk(currentUrl, offset, end, refreshRawUrl, abortSignal);
      currentUrl = updatedUrl;
      if (!chunkRes || (!chunkRes.ok && chunkRes.status !== 206)) {
        console.warn(`[OpenTune Proxy] Upstream chunk failed (${chunkRes?.status || 0}) at bytes=${offset}-${end}`);
        break;
      }
      const servedEnd = Math.min(end, actualEnd || end);
      await pipeWebBodyToRes(chunkRes.body, res, isAbortedFn, cacheKeyPrefix, offset, servedEnd);
      offset = servedEnd + 1;
    } catch (err) {
      if (!isAbortedFn()) {
        console.warn(`[OpenTune Proxy] Chunk stream notice at bytes=${offset}-${end}:`, err?.message || err);
      }
      break;
    }
  }
}

function ensureStreamProxy() {
  if (proxyPort > 0) return Promise.resolve(proxyPort);
  if (proxyInitPromise) return proxyInitPromise;

  proxyInitPromise = new Promise((resolve) => {
    proxyServer = http.createServer(async (req, res) => {
      try {
        if (req.method === 'OPTIONS') {
          res.writeHead(204, {
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
            'Access-Control-Allow-Headers': 'Range, Content-Type',
            'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
          });
          return res.end();
        }

        if (req.url.startsWith('/local-file')) {
          const u = new URL(req.url, `http://127.0.0.1:${proxyPort || 60000}`);
          const targetPath = decodeURIComponent(u.searchParams.get('path') || '');
          if (!targetPath || !fs.existsSync(targetPath)) {
            res.writeHead(404, { 'Access-Control-Allow-Origin': '*' });
            return res.end('File not found');
          }
          const stat = fs.statSync(targetPath);
          const totalSize = stat.size;
          const rangeHeader = req.headers.range;

          const ext = path.extname(targetPath).toLowerCase();
          const mimeTypes = {
            '.m4a': 'audio/mp4',
            '.mp3': 'audio/mpeg',
            '.webm': 'audio/webm',
            '.opus': 'audio/ogg',
            '.ogg': 'audio/ogg',
            '.mp4': 'video/mp4',
            '.wav': 'audio/wav',
            '.flac': 'audio/flac'
          };
          const contentType = mimeTypes[ext] || 'audio/mp4';

          const baseHeaders = {
            'Content-Type': contentType,
            'Accept-Ranges': 'bytes',
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
            'Access-Control-Allow-Headers': 'Range, Content-Type',
            'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
          };

          if (rangeHeader) {
            const parts = rangeHeader.replace(/bytes=/, '').split('-');
            const start = parseInt(parts[0], 10);
            const end = parts[1] ? parseInt(parts[1], 10) : totalSize - 1;
            const chunkSize = (end - start) + 1;

            res.writeHead(206, {
              ...baseHeaders,
              'Content-Range': `bytes ${start}-${end}/${totalSize}`,
              'Content-Length': chunkSize
            });

            const stream = fs.createReadStream(targetPath, { start, end });
            stream.on('error', () => { try { res.destroy(); } catch (_) {} });
            req.on('close', () => { try { stream.destroy(); } catch (_) {} });
            stream.pipe(res);
          } else {
            res.writeHead(200, {
              ...baseHeaders,
              'Content-Length': totalSize
            });
            const stream = fs.createReadStream(targetPath);
            stream.on('error', () => { try { res.destroy(); } catch (_) {} });
            req.on('close', () => { try { stream.destroy(); } catch (_) {} });
            stream.pipe(res);
          }
          return;
        }

        const videoMatch = req.url.match(/\/video-stream\/([a-zA-Z0-9_-]+)/);
        const match = videoMatch || req.url.match(/\/stream\/([a-zA-Z0-9_-]+)/);
        if (!match) {
          res.writeHead(404);
          return res.end('Not found');
        }

        const isVideoReq = Boolean(videoMatch);
        const videoId = match[1];
        const reqUrlObj = new URL(req.url, `http://127.0.0.1:${proxyPort || 80}`);
        const reqQuality = normalizeAudioQuality(reqUrlObj.searchParams.get('q'));
        const reqRes = normalizeVideoResolution(reqUrlObj.searchParams.get('res'));
        const isForceRefresh = Number(reqUrlObj.searchParams.get('r') || 0) > 0;
        let rawUrl = isVideoReq ? await getRawVideoStreamUrl(videoId, reqRes) : await getRawStreamUrl(videoId, reqQuality, isForceRefresh);
        const hasRange = Boolean(req.headers.range);
        const rangeMatch = String(req.headers.range || '').match(/bytes=(\d+)-(\d*)/i);
        const reqStart = rangeMatch ? parseInt(rangeMatch[1], 10) : 0;
        const reqEnd = (rangeMatch && rangeMatch[2]) ? parseInt(rangeMatch[2], 10) : null;

        let aborted = false;
        const clientAbort = new AbortController();
        res.on('close', () => {
          if (!res.writableFinished) {
            aborted = true;
            try { clientAbort.abort(); } catch (_) {}
          }
        });
        res.on('error', () => {
          aborted = true;
          try { clientAbort.abort(); } catch (_) {}
        });

        const audioCacheKey = `play_${reqQuality}:${videoId}`;
        if (!isVideoReq && !isForceRefresh) {
          const fullEntry = fullAudioCache.get(audioCacheKey);
          if (fullEntry && fullEntry.expireAt > Date.now() && fullEntry.buf?.length > 0) {
            const totalBytes = fullEntry.buf.length;
            const safeStart = Math.max(0, Math.min(reqStart, totalBytes - 1));
            const safeEnd = reqEnd !== null ? Math.min(reqEnd, totalBytes - 1) : totalBytes - 1;
            const slice = fullEntry.buf.subarray(safeStart, safeEnd + 1);
            const headers = {
              'Content-Type': fullEntry.contentType || 'audio/webm',
              'Content-Length': String(slice.length),
              'Accept-Ranges': 'bytes',
              'Access-Control-Allow-Origin': '*',
              'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
            };
            if (hasRange) headers['Content-Range'] = `bytes ${safeStart}-${safeEnd}/${totalBytes}`;
            res.writeHead(hasRange ? 206 : 200, headers);
            res.end(slice);
            return;
          }
        }

        const refreshRawUrl = async (forceYtDlp = false) => {
          streamCache.delete(isVideoReq ? `vid_${reqRes}:${videoId}` : `play_${reqQuality}:${videoId}`);
          rawUrl = isVideoReq
            ? await getRawVideoStreamUrl(videoId, reqRes, forceYtDlp)
            : await getRawStreamUrl(videoId, reqQuality, forceYtDlp);
          return rawUrl;
        };

        // Instant 0ms head-chunk serve from prewarmStreamHead cache + bounded chunk tail loop
        if (!isVideoReq && !isForceRefresh && reqStart === 0 && reqEnd === null) {
          const cachedHead = streamHeadCache.get(`play_${reqQuality}:${videoId}`);
          const crMatch = cachedHead?.contentRange?.match(/bytes\s+0-\d+\/(\d+)/i);
          const totalBytes = crMatch ? parseInt(crMatch[1], 10) : 0;
          if (cachedHead && cachedHead.expireAt > Date.now() && cachedHead.buf?.length > 0 && totalBytes > cachedHead.buf.length) {
            const headHeaders = {
              'Content-Type': cachedHead.contentType,
              'Content-Length': String(totalBytes),
              'Accept-Ranges': 'bytes',
              'Access-Control-Allow-Origin': '*',
              'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
            };
            if (hasRange) headHeaders['Content-Range'] = `bytes 0-${totalBytes - 1}/${totalBytes}`;
            res.writeHead(hasRange ? 206 : 200, headHeaders);
            res.write(cachedHead.buf);
            bufferFullAudioInBackground(audioCacheKey, rawUrl, totalBytes, cachedHead.contentType, cachedHead.buf, cachedHead.buf.length, refreshRawUrl);
            await streamRemainingChunks(rawUrl, cachedHead.buf.length, totalBytes - 1, isVideoReq, res, () => aborted, refreshRawUrl, clientAbort.signal, audioCacheKey);
            if (!res.writableEnded) {
              try { res.end(); } catch (_) {}
            }
            return;
          }
        }

        // First bounded chunk (<= 512KB) — googlevideo ANDROID_VR requires bounded ranges and rejects open-ended bytes=0- with 403
        const firstChunkSize = 524288;
        const firstEnd = reqEnd !== null ? Math.min(reqEnd, reqStart + firstChunkSize - 1) : (reqStart + firstChunkSize - 1);
        const firstFetch = await fetchBoundedChunk(rawUrl, reqStart, firstEnd, refreshRawUrl, clientAbort.signal);
        rawUrl = firstFetch.url;
        const gvRes = firstFetch.gvRes;
        const actualFirstEnd = firstFetch.actualEnd || firstEnd;

        if (!isVideoReq) {
          console.log(`[OpenTune Proxy] REQ ${videoId} client=${req.headers.range || 'none'} -> yt=bytes=${reqStart}-${actualFirstEnd} status=${gvRes?.status || 0}`);
        }
        if (!gvRes || (!gvRes.ok && gvRes.status !== 206)) {
          if (!res.headersSent) res.writeHead(gvRes?.status || 502);
          if (!res.writableEnded) res.end();
          return;
        }

        const crHeader = gvRes.headers.get('content-range') || '';
        const crTotalMatch = crHeader.match(/bytes\s+\d+-\d+\/(\d+)/i);
        const totalBytes = crTotalMatch ? parseInt(crTotalMatch[1], 10) : 0;
        const finalEnd = reqEnd !== null
          ? (totalBytes > 0 ? Math.min(reqEnd, totalBytes - 1) : reqEnd)
          : (totalBytes > 0 ? totalBytes - 1 : actualFirstEnd);

        const headers = {
          'Content-Type': gvRes.headers.get('content-type') || (isVideoReq ? 'video/mp4' : 'audio/webm'),
          'Accept-Ranges': 'bytes',
          'Access-Control-Allow-Origin': '*',
          'Access-Control-Expose-Headers': 'Content-Length, Content-Range, Accept-Ranges'
        };

        if (totalBytes > 0 && gvRes.status === 206) {
          headers['Content-Length'] = String(Math.max(0, finalEnd - reqStart + 1));
          if (hasRange) {
            headers['Content-Range'] = `bytes ${reqStart}-${finalEnd}/${totalBytes}`;
          }
          res.writeHead(hasRange ? 206 : 200, headers);
        } else {
          if (gvRes.headers.has('content-length')) headers['Content-Length'] = gvRes.headers.get('content-length');
          if (crHeader) headers['Content-Range'] = crHeader;
          res.writeHead(gvRes.status, headers);
        }

        await pipeWebBodyToRes(gvRes.body, res, () => aborted, isVideoReq ? null : audioCacheKey, reqStart, actualFirstEnd);

        if (!aborted && totalBytes > 0 && actualFirstEnd + 1 <= finalEnd && !res.destroyed && !res.writableEnded) {
          await streamRemainingChunks(rawUrl, actualFirstEnd + 1, finalEnd, isVideoReq, res, () => aborted, refreshRawUrl, clientAbort.signal, isVideoReq ? null : audioCacheKey);
        }
        if (!res.writableEnded) {
          try { res.end(); } catch (_) {}
        }
      } catch (err) {
        console.error('Audio proxy stream error (handled):', err.message);
        if (!res.headersSent) {
          try { res.writeHead(500); } catch (_) {}
        }
        if (!res.writableEnded) res.end();
      }
    });

    proxyServer.on('error', (err) => {
      console.warn('Audio proxy server notice (handled):', err.message);
    });

    proxyServer.on('clientError', (err, socket) => {
      console.warn('Audio proxy client connection notice (handled):', err.message);
      try { socket.destroy(); } catch (_) {}
    });

    proxyServer.listen(0, '127.0.0.1', () => {
      proxyPort = proxyServer.address().port;
      resolve(proxyPort);
    });
  });

  return proxyInitPromise;
}

// Start proxy server
ensureStreamProxy();

async function getRawStreamUrl(rawTarget, qualityOverride = null, skipInnertube = false) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const q = normalizeAudioQuality(qualityOverride || (typeof rawTarget === 'object' && rawTarget !== null ? rawTarget.quality : ''));
  const cfg = getFormatConfigForQuality(q);
  return extractStreamUrlWithFormat(videoId, cfg.selector, `play_${q}`, cfg.sortArg, q, skipInnertube);
}

async function getDownloadStreamUrl(rawTarget) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const now = Date.now();
  for (const qKey of ['play_max', 'play_high', 'play_standard']) {
    const cachedPlay = streamCache.get(`${qKey}:${videoId}`);
    if (cachedPlay && cachedPlay.expireAt > now) {
      return cachedPlay.url;
    }
  }
  return extractStreamUrlWithFormat(videoId, 'bestaudio[ext=m4a]/bestaudio[ext=mp4]/bestaudio', 'dl', 'abr,ext:m4a', 'max');
}

async function getStreamUrl(rawTarget) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const q = normalizeAudioQuality(typeof rawTarget === 'object' && rawTarget !== null ? rawTarget.quality : '');
  const forceRefresh = Boolean(typeof rawTarget === 'object' && rawTarget !== null && rawTarget.forceRefresh);
  if (!videoId) throw new Error('Video ID is required');

  const cachedFile = findCachedAudioFile(videoId);
  if (cachedFile) {
    return await getLocalFileStreamUrl(cachedFile);
  }

  const [port, rawUrl] = await Promise.all([
    ensureStreamProxy(),
    getRawStreamUrl(videoId, q, forceRefresh)
  ]);

  if (port > 0) {
    return `http://127.0.0.1:${port}/stream/${videoId}?q=${encodeURIComponent(q)}&r=${forceRefresh ? Date.now() : 0}`;
  }

  return rawUrl;
}

function normalizeVideoResolution(res) {
  const raw = String(res || '').toLowerCase().replace(/p$/, '').trim();
  if (raw === '1080' || raw === '720' || raw === '480' || raw === '360') return raw;
  return '1080';
}

async function extractVideoViaVisionOS(videoId, maxHeight = 720) {
  const cacheKey = `vid_${maxHeight}:${videoId}`;
  const now = Date.now();
  const cached = streamCache.get(cacheKey);
  if (cached && cached.expireAt > now && cached.url) {
    return cached.url;
  }
  const vd = await getInnertubeVisitorData();
  const body = JSON.stringify({
    context: {
      client: {
        clientName: 'VISIONOS',
        clientVersion: '1.02',
        deviceMake: 'Apple',
        deviceModel: 'RealityDevice17,1',
        userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)',
        osName: 'visionOS',
        osVersion: '26.5.23O471',
        hl: 'en',
        gl: 'US',
        ...(vd ? { visitorData: vd } : {})
      }
    },
    videoId,
    contentCheckOk: true,
    racyCheckOk: true
  });
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 3500);
  try {
    const headers = {
      'Content-Type': 'application/json',
      'X-YouTube-Client-Name': '101',
      'X-YouTube-Client-Version': '1.02',
      'Origin': 'https://www.youtube.com',
      'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko)'
    };
    if (vd) headers['X-Goog-Visitor-Id'] = vd;
    const res = await fetch('https://www.youtube.com/youtubei/v1/player?prettyPrint=false', {
      method: 'POST',
      headers,
      body,
      signal: controller.signal,
    });
    if (!res.ok) throw new Error(`VISIONOS player HTTP ${res.status}`);
    const data = await res.json();
    const formats = Array.isArray(data?.streamingData?.adaptiveFormats) ? data.streamingData.adaptiveFormats : [];
    const candidates = formats
      .filter((f) => f && f.url && typeof f.mimeType === 'string' && f.mimeType.startsWith('video/mp4') && f.mimeType.includes('avc1'))
      .filter((f) => Number(f.height) > 0 && Number(f.height) <= maxHeight && (Number(f.height) <= 720 || !f.fps || Number(f.fps) <= 30))
      .sort((a, b) => (Number(b.height) - Number(a.height)) || ((Number(a.fps) || 30) - (Number(b.fps) || 30)));
    const picked = candidates[0];
    if (!picked?.url) throw new Error('No H.264 stream in VISIONOS response');
    streamCache.set(cacheKey, { url: picked.url, expireAt: now + 45 * 60 * 1000 });

    // Also cache the paired audio stream from the same VISIONOS response so videoAudioUrl resolves in 0ms
    const audioPick = formats
      .filter((f) => f && f.url && typeof f.mimeType === 'string' && (f.mimeType.startsWith('audio/mp4') || f.mimeType.startsWith('audio/webm')))
      .sort((a, b) => (Number(b.bitrate) || 0) - (Number(a.bitrate) || 0))[0];
    if (audioPick?.url) {
      streamCache.set(`play_high:${videoId}`, { url: audioPick.url, expireAt: now + 45 * 60 * 1000 });
    }
    return picked.url;
  } finally {
    clearTimeout(timer);
  }
}

async function getRawVideoStreamUrl(rawTarget, resolution = '720', skipInnertube = false) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const resNum = normalizeVideoResolution(
    typeof rawTarget === 'object' && rawTarget !== null && rawTarget.resolution ? rawTarget.resolution : resolution
  );
  if (!skipInnertube) {
    try {
      return await extractVideoViaVisionOS(videoId, Number(resNum) || 1080);
    } catch (_) {}
    try {
      const fastVid = await extractVideoViaInnertube(videoId, resNum);
      if (fastVid && fastVid.startsWith('http')) {
        streamCache.set(`vid_${resNum}:${videoId}`, { url: fastVid, expireAt: Date.now() + 90 * 60 * 1000 });
        return fastVid;
      }
    } catch (_) {}
  }
  const formatSelector = `bestvideo[height<=${resNum}][vcodec^=avc1][protocol^=http]/bestvideo[height<=${resNum}][ext=mp4][protocol^=http]/best[height<=${resNum}][ext=mp4][protocol^=http]/bestvideo[height<=${resNum}][protocol^=http]/best[height<=${resNum}][protocol^=http]/bestvideo[height<=${resNum}]/best[height<=${resNum}]/best`;
  return extractStreamUrlWithFormat(videoId, formatSelector, `vid_${resNum}`, `res:${resNum}`, 'high', skipInnertube);
}

async function getVideoStreamUrl(rawTarget) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const resNum = normalizeVideoResolution(typeof rawTarget === 'object' && rawTarget !== null ? rawTarget.resolution : '720');
  if (!videoId) throw new Error('Video ID is required');
  const [port, rawUrl] = await Promise.all([
    ensureStreamProxy(),
    getRawVideoStreamUrl(videoId, resNum)
  ]);
  if (port > 0) {
    return `http://127.0.0.1:${port}/video-stream/${videoId}?res=${encodeURIComponent(resNum)}`;
  }
  return rawUrl;
}

async function getLocalFileStreamUrl(filePath) {
  const port = await ensureStreamProxy();
  return `http://127.0.0.1:${port}/local-file?path=${encodeURIComponent(filePath)}`;
}

async function resolveStreamBySearch(query) {
  if (!query || typeof query !== 'string') throw new Error('Missing search query');
  const cleanQuery = query.trim();
  const cacheKey = `search:${cleanQuery.toLowerCase()}`;
  const now = Date.now();
  if (streamCache.has(cacheKey)) {
    const cached = streamCache.get(cacheKey);
    if (cached.expireAt > now && cached.id) {
      const port = await ensureStreamProxy();
      return {
        url: port > 0 ? `http://127.0.0.1:${port}/stream/${cached.id}` : cached.url,
        alternativeId: cached.id
      };
    }
  }

  const ytDlpPath = await ensureYtDlpBinary();
  return new Promise((resolve, reject) => {
    const args = [
      '-g',
      '--print', '%(id)s',
      '-f', 'bestaudio/best[height<=480]/best',
      `ytsearch1:${cleanQuery}`,
      '--no-playlist',
      '--no-warnings',
      '--no-check-certificates',
      '--socket-timeout', '12'
    ];

    const cookieFile = getNetscapeCookiesFile();
    if (cookieFile && fs.existsSync(cookieFile)) {
      args.push('--cookies', cookieFile);
    }

    const child = spawn(ytDlpPath, args, { windowsHide: true, env: process.env });
    let stdout = '';
    let stderr = '';
    let settled = false;

    const timeout = setTimeout(() => {
      if (settled) return;
      settled = true;
      try { child.kill('SIGKILL'); } catch (_) {}
      reject(new Error(`Stream search timed out for "${cleanQuery}"`));
    }, 25000);

    child.stdout.on('data', (d) => { stdout += d.toString(); });
    child.stderr.on('data', (d) => { stderr += d.toString(); });

    child.on('close', async (code) => {
      clearTimeout(timeout);
      if (settled) return;
      settled = true;
      if (code === 0) {
        const parts = stdout.trim().split('\n').map(s => s.trim()).filter(Boolean);
        if (parts.length >= 2 && parts[1].startsWith('http')) {
          const resolvedId = parts[0];
          const rawUrl = parts[1];
          streamCache.set(`play:${resolvedId}`, { url: rawUrl, expireAt: Date.now() + 4 * 3600 * 1000 });
          streamCache.set(cacheKey, { id: resolvedId, url: rawUrl, expireAt: Date.now() + 4 * 3600 * 1000 });
          const port = await ensureStreamProxy();
          resolve({
            url: port > 0 ? `http://127.0.0.1:${port}/stream/${resolvedId}` : rawUrl,
            alternativeId: resolvedId
          });
          return;
        }
      }
      reject(new Error(`Failed to resolve stream by search for "${cleanQuery}": ${stderr || 'Unknown error'}`));
    });

    child.on('error', (err) => {
      clearTimeout(timeout);
      if (settled) return;
      settled = true;
      reject(new Error(`Error launching yt-dlp search: ${err.message}`));
    });
  });
}

const streamHeadCache = new Map();

async function prewarmStreamHead(rawTarget) {
  const videoId = typeof rawTarget === 'object' && rawTarget !== null && rawTarget.id ? String(rawTarget.id).trim() : String(rawTarget || '').trim();
  const q = normalizeAudioQuality(typeof rawTarget === 'object' && rawTarget !== null ? rawTarget.quality : '');
  if (!videoId) return false;
  const headKey = `play_${q}:${videoId}`;
  const now = Date.now();
  if (streamHeadCache.has(headKey) && streamHeadCache.get(headKey).expireAt > now) return true;
  try {
    const rawUrl = await getRawStreamUrl(videoId, q);
    const res = await fetch(rawUrl, {
      signal: AbortSignal.timeout(5000),
      headers: {
        'Range': 'bytes=0-262143',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36',
        'Referer': 'https://music.youtube.com/'
      }
    });
    if (res.ok || res.status === 206) {
      const ab = await res.arrayBuffer();
      const buf = Buffer.from(ab);
      if (buf.length > 0) {
        if (streamHeadCache.size >= 10) {
          const oldest = streamHeadCache.keys().next().value;
          if (oldest) streamHeadCache.delete(oldest);
        }
        streamHeadCache.set(headKey, {
          buf,
          status: res.status,
          contentType: res.headers.get('content-type') || 'audio/mp4',
          contentRange: res.headers.get('content-range') || '',
          expireAt: Date.now() + 10 * 60 * 1000
        });
        const crMatch = String(res.headers.get('content-range') || '').match(/bytes\s+0-\d+\/(\d+)/i);
        const totalBytes = crMatch ? parseInt(crMatch[1], 10) : 0;
        if (totalBytes > buf.length) {
          bufferFullAudioInBackground(
            headKey,
            rawUrl,
            totalBytes,
            res.headers.get('content-type') || 'audio/mp4',
            buf,
            buf.length,
            async (forceYtDlp = false) => {
              streamCache.delete(headKey);
              return await getRawStreamUrl(videoId, q, forceYtDlp);
            }
          );
        }
        return true;
      }
    }
  } catch (_) {}
  return false;
}

module.exports = {
  getStreamUrl,
  getVideoStreamUrl,
  getAudioStreamUrl: getStreamUrl,
  getRawStreamUrl,
  getRawVideoStreamUrl,
  getDownloadStreamUrl,
  getLocalFileStreamUrl,
  resolveStreamBySearch,
  ensureStreamProxy,
  clearStreamCache,
  getYtDlpPath,
  ensureYtDlpBinary,
  syncNetscapeCookies,
  getNetscapeCookiesFile,
  getAudioCacheDir,
  findCachedAudioFile,
  prewarmStreamHead,
  setInnertubeProvider
};
