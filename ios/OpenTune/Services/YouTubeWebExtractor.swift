import Foundation
import UIKit
import WebKit

@MainActor
final class YouTubeWebExtractor: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = YouTubeWebExtractor()

    private var webView: WKWebView?
    private var continuation: CheckedContinuation<(url: URL, userAgent: String)?, Never>?
    private var wantVideo = false
    private var timeoutTask: Task<Void, Never>?
    private var fallbackCandidate: (url: URL, userAgent: String)?
    private var capturedUA: String = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1"

    private override init() {
        super.init()
    }

    func extractStream(videoId: String, wantVideo: Bool = false) async -> (url: URL, userAgent: String)? {
        cancelPending()
        self.wantVideo = wantVideo
        self.fallbackCandidate = nil

        return await withCheckedContinuation { (cont: CheckedContinuation<(url: URL, userAgent: String)?, Never>) in
            self.continuation = cont
            let wv = ensureWebView()
            attachToWindowIfNeeded(wv)
            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 9_000_000_000)
                guard let self else { return }
                if let fb = self.fallbackCandidate {
                    self.finish(with: fb)
                } else {
                    self.finish(with: nil)
                }
            }
            if let url = URL(string: "https://m.youtube.com/watch?v=\(videoId)") {
                wv.load(URLRequest(url: url))
            } else {
                finish(with: nil)
            }
        }
    }

    private func attachToWindowIfNeeded(_ wv: WKWebView) {
        guard wv.superview == nil else { return }
        if let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
           let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
            wv.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            wv.alpha = 0.01
            wv.isUserInteractionEnabled = false
            window.addSubview(wv)
        }
    }

    private func ensureWebView() -> WKWebView {
        if let existing = webView { return existing }

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let js = """
        (function() {
            if (window.__otHooked) return;
            window.__otHooked = true;
            const post = (type, url) => {
                try {
                    if (url && typeof url === 'string' && url.length > 20) {
                        window.webkit.messageHandlers.ytStream.postMessage({ type, url, ua: navigator.userAgent });
                    }
                } catch (e) {}
            };
            const checkUrl = (u) => {
                if (typeof u !== 'string') return;
                if (u.includes('.m3u8')) {
                    post('hls', u);
                    return;
                }
                if (u.includes('googlevideo.com/videoplayback')) {
                    if (u.includes('mime=audio%2Fmp4') || u.includes('mime=audio/mp4') || u.includes('itag=140') || u.includes('itag=139')) {
                        post('audio', u);
                    } else if (u.includes('itag=18')) {
                        post('muxed', u);
                    } else if (u.includes('mime=video%2Fmp4') || u.includes('mime=video/mp4')) {
                        post('video', u);
                    }
                }
            };
            const origFetch = window.fetch;
            window.fetch = function(input, init) {
                try { checkUrl(typeof input === 'string' ? input : input?.url); } catch (e) {}
                return origFetch.apply(this, arguments);
            };
            const origOpen = XMLHttpRequest.prototype.open;
            XMLHttpRequest.prototype.open = function(method, url) {
                try { checkUrl(url); } catch (e) {}
                return origOpen.apply(this, arguments);
            };
            setInterval(() => {
                try {
                    document.querySelectorAll('video,audio').forEach(el => {
                        el.muted = true;
                        el.volume = 0;
                        if (el.src && !el.src.startsWith('blob:')) checkUrl(el.src);
                        if (el.currentSrc && !el.currentSrc.startsWith('blob:')) checkUrl(el.currentSrc);
                        if (el.paused) el.play().catch(() => {});
                    });
                    const sd = window.ytInitialPlayerResponse?.streamingData;
                    if (sd?.hlsManifestUrl) post('hls', sd.hlsManifestUrl);
                    const f18 = (sd?.formats || []).find(f => f.itag === 18 && f.url);
                    if (f18?.url) post('muxed', f18.url);
                } catch (e) {}
            }, 300);
        })();
        """

        let userScript = WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        config.userContentController.addUserScript(userScript)
        config.userContentController.add(self, name: "ytStream")

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
        wv.alpha = 0.01
        wv.isUserInteractionEnabled = false
        wv.navigationDelegate = self
        self.webView = wv
        return wv
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: Any],
              let type = dict["type"] as? String,
              let rawUrl = dict["url"] as? String else { return }
        if let ua = dict["ua"] as? String, !ua.isEmpty {
            capturedUA = ua
        }

        if wantVideo {
            if type == "hls", let parsed = URL(string: rawUrl) {
                finish(with: (parsed, capturedUA))
            } else if type == "muxed", let cleaned = stripTransientRangeParams(rawUrl) {
                fallbackCandidate = (cleaned, capturedUA)
            }
        } else {
            if type == "audio", let cleaned = stripTransientRangeParams(rawUrl) {
                finish(with: (cleaned, capturedUA))
            } else if type == "hls", let parsed = URL(string: rawUrl) {
                fallbackCandidate = (parsed, capturedUA)
            } else if type == "muxed", let cleaned = stripTransientRangeParams(rawUrl), fallbackCandidate == nil {
                fallbackCandidate = (cleaned, capturedUA)
            }
        }
    }

    private func stripTransientRangeParams(_ raw: String) -> URL? {
        guard var comps = URLComponents(string: raw) else { return nil }
        let dropKeys: Set<String> = ["range", "rn", "rbuf"]
        if let items = comps.queryItems {
            comps.queryItems = items.filter { !dropKeys.contains($0.name.lowercased()) }
        }
        return comps.url
    }

    private func cancelPending() {
        timeoutTask?.cancel()
        timeoutTask = nil
        if let cont = continuation {
            continuation = nil
            cont.resume(returning: nil)
        }
    }

    private func finish(with result: (url: URL, userAgent: String)?) {
        timeoutTask?.cancel()
        timeoutTask = nil
        webView?.stopLoading()
        webView?.loadHTMLString("", baseURL: nil)
        guard let cont = continuation else { return }
        continuation = nil
        cont.resume(returning: result)
    }
}
