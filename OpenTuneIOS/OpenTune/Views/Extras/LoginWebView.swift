import SwiftUI
import WebKit

// Mirrors ui/screens/LoginScreen.kt: WebView login to YouTube Music,
// then extract cookies (SAPISID etc.) + visitorData/dataSyncId and store
// them under the same preference keys Android uses. Cookies are only ever
// sent to music.youtube.com by InnerTube.post (with SAPISIDHASH auth).

struct LoginWebView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var status = "Sign in with your Google account"
    @State private var webView = WKWebView()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(status)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                WebViewRepresentable(webView: webView)
            }
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { Task { await extractCookies() } }
                }
            }
            .onAppear {
                webView.load(URLRequest(url: URL(string: "https://music.youtube.com")!))
            }
        }
        // Web sign-in needs full height, especially landscape / with
        // keyboard up; never present as a half sheet.
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func extractCookies() async {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        let relevant = cookies.filter {
            $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
        }
        let header = relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
        guard header.contains("SAPISID") else {
            status = "Login complete nahi hua — pehle sign in karo, phir Done dabao."
            return
        }
        UserDefaults.standard.set(header, forKey: PrefKey.innertubeCookie)
        // visitorData + dataSyncId from the page's ytcfg, like Android LoginScreen.
        let js = """
        JSON.stringify({
          visitorData: (window.ytcfg && ytcfg.get('VISITOR_DATA')) || '',
          dataSyncId: (window.ytcfg && ytcfg.get('DATASYNC_ID')) || ''
        })
        """
        if let result = try? await webView.evaluateJavaScript(js) as? String,
           let data = result.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: String] {
            if let vd = json["visitorData"], !vd.isEmpty {
                UserDefaults.standard.set(vd, forKey: PrefKey.visitorData)
            }
            if let ds = json["dataSyncId"], !ds.isEmpty {
                // Android stores the part before "||"
                UserDefaults.standard.set(ds.components(separatedBy: "||").first ?? ds,
                                          forKey: "dataSyncId")
            }
        }
        if let info = try? await InnerTube.shared.accountInfo() {
            UserDefaults.standard.set(info.name, forKey: PrefKey.accountName)
            UserDefaults.standard.set(info.email, forKey: PrefKey.accountEmail)
            if let thumb = info.thumbnailURL {
                UserDefaults.standard.set(thumb.absoluteString, forKey: PrefKey.accountThumbnail)
            }
        }
        dismiss()
    }
}

private struct WebViewRepresentable: UIViewRepresentable {
    var webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
