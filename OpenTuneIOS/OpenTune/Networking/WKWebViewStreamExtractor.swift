import Foundation
import WebKit

/// Extracts full-length YouTube audio/video streams (HLS .m3u8 or pot-authorized
/// googlevideo.com URLs) via an offscreen WKWebView when unauthenticated InnerTube
/// clients are capped at 1 MB (~59s) or lack muxed video formats.
@MainActor
final class WKWebViewStreamExtractor: NSObject {
    static let shared = WKWebViewStreamExtractor()

    struct ExtractedStream {
        let url: URL
        let userAgent: String
        let isHLS: Bool
    }

    private var activeRunner: Runner?

    func extractAudio(videoId: String) async -> ExtractedStream? {
        await extract(videoId: videoId, wantVideo: false)
    }

    func extractVideo(videoId: String) async -> ExtractedStream? {
        await extract(videoId: videoId, wantVideo: true)
    }

    private func extract(videoId: String, wantVideo: Bool) async -> ExtractedStream? {
        activeRunner?.cancel()
        let runner = Runner(videoId: videoId, wantVideo: wantVideo)
        activeRunner = runner
        let result = await runner.run()
        if activeRunner === runner { activeRunner = nil }
        return result
    }

    @MainActor
    private final class Runner: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        private let videoId: String
        private let wantVideo: Bool
        private var webView: WKWebView?
        private var continuation: CheckedContinuation<ExtractedStream?, Never>?
        private var finished = false
        private var fallbackAudio: ExtractedStream?
        private var fallbackMuxed: ExtractedStream?
        private var timeoutTask: Task<Void, Never>?

        init(videoId: String, wantVideo: Bool) {
            self.videoId = videoId
            self.wantVideo = wantVideo
        }

        func run() async -> ExtractedStream? {
            await withCheckedContinuation { cont in
                self.continuation = cont
                let cfg = WKWebViewConfiguration()
                cfg.allowsInlineMediaPlayback = true
                cfg.mediaTypesRequiringUserActionForPlayback = []
                cfg.websiteDataStore = .default()

                let ucc = WKUserContentController()
                ucc.add(self, name: "otStreamBridge")
                let script = WKUserScript(
                    source: Self.hookJS,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                )
                ucc.addUserScript(script)
                cfg.userContentController = ucc

                let wv = WKWebView(frame: CGRect(x: -2000, y: -2000, width: 320, height: 180), configuration: cfg)
                wv.navigationDelegate = self
                wv.isOpaque = false
                wv.alpha = 0.01
                self.webView = wv

                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let win = scene.windows.first {
                    win.addSubview(wv)
                }

                if let url = URL(string: "https://m.youtube.com/watch?v=\(videoId)") {
                    wv.load(URLRequest(url: url))
                } else {
                    finish(nil)
                    return
                }

                timeoutTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                    guard let self, !self.finished else { return }
                    let best = self.wantVideo
                        ? (self.fallbackMuxed ?? self.fallbackAudio)
                        : (self.fallbackAudio ?? self.fallbackMuxed)
                    self.finish(best)
                }
            }
        }

        func cancel() {
            finish(nil)
        }

        private func finish(_ result: ExtractedStream?) {
            guard !finished else { return }
            finished = true
            timeoutTask?.cancel()
            timeoutTask = nil
            if let wv = webView {
                wv.stopLoading()
                wv.configuration.userContentController.removeScriptMessageHandler(forName: "otStreamBridge")
                wv.loadHTMLString("", baseURL: nil)
                wv.removeFromSuperview()
                webView = nil
            }
            continuation?.resume(returning: result)
            continuation = nil
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard !finished,
                  let dict = message.body as? [String: Any],
                  let type = dict["type"] as? String,
                  let rawUrl = dict["url"] as? String,
                  let ua = dict["ua"] as? String,
                  rawUrl.count > 20 else { return }

            let cleanStr = (type == "hls") ? rawUrl : Self.stripRangeParams(rawUrl)
            guard let url = URL(string: cleanStr) else { return }

            if type == "hls" {
                finish(ExtractedStream(url: url, userAgent: ua, isHLS: true))
                return
            }

            if type == "muxed" {
                let s = ExtractedStream(url: url, userAgent: ua, isHLS: false)
                if wantVideo {
                    finish(s)
                } else {
                    fallbackMuxed = s
                }
                return
            }

            if type == "audio" {
                let s = ExtractedStream(url: url, userAgent: ua, isHLS: false)
                if !wantVideo {
                    // Prefer pot-signed URLs immediately; otherwise hold as fallback while waiting for HLS
                    if cleanStr.contains("pot=") {
                        finish(s)
                    } else if fallbackAudio == nil {
                        fallbackAudio = s
                    }
                } else if fallbackAudio == nil {
                    fallbackAudio = s
                }
            }
        }

        private static func stripRangeParams(_ raw: String) -> String {
            guard var comps = URLComponents(string: raw), let items = comps.queryItems else {
                return raw
            }
            comps.queryItems = items.filter {
                let lower = $0.name.lowercased()
                return lower != "range" && lower != "rn" && lower != "rbuf"
            }
            return comps.string ?? raw
        }

        private static let hookJS = """
        (function() {
            if (window.__otHooked) return;
            window.__otHooked = true;
            const post = (t, u) => {
                try {
                    window.webkit.messageHandlers.otStreamBridge.postMessage({
                        type: t, url: u, ua: navigator.userAgent || ""
                    });
                } catch(e) {}
            };
            const checkUrl = (u) => {
                if (typeof u !== 'string') return;
                if (u.includes('.m3u8')) { post('hls', u); return; }
                if (u.includes('googlevideo.com/videoplayback')) {
                    if (u.includes('itag=18')) post('muxed', u);
                    else if (u.includes('mime=audio%2Fmp4') || u.includes('mime=audio/mp4') || u.includes('itag=140')) post('audio', u);
                }
            };
            const ofetch = window.fetch;
            window.fetch = function(i) {
                try { checkUrl(typeof i === 'string' ? i : (i && i.url)); } catch(e) {}
                return ofetch.apply(this, arguments);
            };
            const oxhr = XMLHttpRequest.prototype.open;
            XMLHttpRequest.prototype.open = function(m, u) {
                try { checkUrl(u); } catch(e) {}
                return oxhr.apply(this, arguments);
            };
            setInterval(() => {
                try {
                    document.querySelectorAll('video,audio').forEach(el => {
                        el.muted = true; el.volume = 0;
                        if (el.src && !el.src.startsWith('blob:')) checkUrl(el.src);
                        if (el.paused) el.play().catch(() => {});
                    });
                    const sd = window.ytInitialPlayerResponse && window.ytInitialPlayerResponse.streamingData;
                    if (sd && sd.hlsManifestUrl) post('hls', sd.hlsManifestUrl);
                    const f18 = sd && Array.isArray(sd.formats) ? sd.formats.find(f => f.itag === 18 && f.url) : null;
                    if (f18 && f18.url) post('muxed', f18.url);
                } catch(e) {}
            }, 350);
        })();
        """
    }
}
