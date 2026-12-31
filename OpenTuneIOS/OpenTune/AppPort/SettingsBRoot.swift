// SettingsBRoot.swift — Batch 8C line-by-line port (OpenTune Android -> iOS SwiftUI)
// Source files (34 Kotlin files, 15,723 lines):
//   ui/screens/settings/MusicTogetherScreen.kt (2351)
//   ui/screens/settings/PalettePickerScreen.kt (1704)
//   ui/screens/settings/PlayerSettings.kt (565)
//   ui/screens/settings/PoTokenExtractionActivity.kt (337)
//   ui/screens/settings/PoTokenScreen.kt (487)
//   ui/screens/settings/PrivacySettings.kt (212)
//   ui/screens/settings/SettingsComponents.kt (546)
//   ui/screens/settings/SettingsDataBuilders.kt (381)
//   ui/screens/settings/SettingsDimensions.kt (73)
//   ui/screens/settings/SettingsIntegrations.kt (116)
//   ui/screens/settings/SettingsLayout.kt (630)
//   ui/screens/settings/SettingsModels.kt (40)
//   ui/screens/settings/SettingsQuickActions.kt (151)
//   ui/screens/settings/SettingsScreen.kt (295)
//   ui/screens/settings/SettingsSearch.kt (59)
//   ui/screens/settings/StorageSettings.kt (672)
//   ui/screens/settings/ThemeCreatorScreen.kt (1457)
//   ui/screens/settings/UpdateScreen.kt (759)
//   App.kt (369)
//   DebugActivity.kt (428)
//   MainActivity.kt (2259)
//   di/AppModule.kt (161)
//   di/LyricsHelperEntryPoint.kt (21)
//   di/NetworkModule.kt (29)
//   widget/OpenTuneCompactWidget.kt (131)
//   widget/OpenTuneLargeWidget.kt (149)
//   widget/OpenTunePlayerWidget.kt (382)
//   widget/OpenTunePlayerWidgetReceiver.kt (14)
//   widget/OpenTuneVinylWidget.kt (144)
//   widget/PlayerWidgetActions.kt (77)
//   widget/PlayerWidgetState.kt (509)
//   widget/PlayerWidgetUpdater.kt (109)
//   widget/WidgetPreferences.kt (73)
//   widget/WidgetPreferencesSync.kt (33)
// iOS-impossible items are captioned inline at each site (BotGuard/WebView PoToken
// extraction, APK install, FLAG_SECURE, Glance exact sizing, bound MusicService,
// crash-process DebugActivity, hotspot deep link). Widget types need Theme.swift
// in the widget-extension target + App Group group.com.throttlekillz.opentune.pc.
import SwiftUI
import Combine
import Foundation
import UIKit
import CoreImage
import UniformTypeIdentifiers
import WidgetKit
import AppIntents

// MusicTogetherScreen.kt (2351 lines) — literal SwiftUI replica, dp -> pt.
// Host file must import SwiftUI + UIKit + CoreImage (QR). OTTheme/Font.poppins from App/Theme.swift.
// iOS limits are captioned inline where Android has no iOS equivalent.

private enum OTSTMode: String { case nearby, online } // TogetherMode { Nearby, Online }

// TogetherModels.kt mirrors (only what this screen reads).
struct OTSTParticipant: Identifiable, Equatable {
    var id: String; var name: String
    var isHost: Bool = false; var isPending: Bool = false; var isConnected: Bool = true
}
struct OTSTRoomSettings: Equatable {
    var allowGuestsToAddTracks: Bool = true
    var allowGuestsToControlPlayback: Bool = false
    var requireHostApprovalToJoin: Bool = false
}
struct OTSTRoomState: Equatable {
    var sessionId: String; var hostId: String
    var participants: [OTSTParticipant] = []
    var settings: OTSTRoomSettings = OTSTRoomSettings()
}
enum OTSTRole: Equatable { case host, guest } // TogetherRole.Host / .Guest
struct OTSTHosting: Equatable {
    var sessionId: String; var joinLink: String; var localAddressHint: String?
    var port: Int; var settings: OTSTRoomSettings; var roomState: OTSTRoomState?
}
struct OTSTHostingOnline: Equatable {
    var sessionId: String; var code: String
    var settings: OTSTRoomSettings; var roomState: OTSTRoomState?
}
struct OTSTJoined: Equatable {
    var role: OTSTRole; var sessionId: String; var selfParticipantId: String
    var roomState: OTSTRoomState
}
enum OTSTSessionState: Equatable { // TogetherSessionState sealed class, same cases/order
    case idle
    case hosting(OTSTHosting)
    case hostingOnline(OTSTHostingOnline)
    case joining(joinLink: String)
    case joiningOnline(code: String)
    case joined(OTSTJoined)
    case error(message: String, recoverable: Bool = true)
}

// TogetherLink.kt mirror: TogetherJoinInfo + TogetherLink.decode (deep link / ws url / compact).
struct OTSTJoinInfo: Equatable {
    var host: String; var port: Int; var sessionId: String; var sessionKey: String
    var altHosts: [String] = []
    var webSocketUrl: String { "ws://\(host):\(port)/together" }
    var candidateUrls: [String] { ([host] + altHosts).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.map { "ws://\($0):\(port)/together" } }
    func deepLink() -> String {
        var pairs = [("host", host), ("port", String(port)), ("sid", sessionId), ("key", sessionKey)]
        if !altHosts.isEmpty { pairs.append(("alt", altHosts.joined(separator: ","))) }
        let q = pairs.map { "\(OTSTLink.encode($0.0))=\(OTSTLink.encode($0.1))" }.joined(separator: "&")
        return "exhale://together?\(q)" // lowercase scheme, as Android (case-sensitive intent filters)
    }
}
enum OTSTLink {
    static func encode(_ s: String) -> String { // URLEncoder.encode (form encoding)
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-*_")))?
            .replacingOccurrences(of: "%20", with: "+") ?? s
    }
    static func decode(_ raw: String) -> OTSTJoinInfo? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let comps = URLComponents(string: trimmed), comps.scheme != nil {
            if let info = decodeDeepLink(comps) { return info }
            if let info = decodeWsUrl(comps) { return info }
        }
        return decodeCompact(trimmed)
    }
    private static func decodeDeepLink(_ c: URLComponents) -> OTSTJoinInfo? {
        guard c.scheme?.lowercased() == "exhale" else { return nil }
        guard (c.host?.lowercased() ?? "") == "together" else { return nil }
        let params = parseQuery(c.percentEncodedQuery)
        let host = (params["host"] ?? "").trimmingCharacters(in: .whitespaces)
        let port = params["port"].flatMap { Int($0) }
        let sid = (params["sid"] ?? "").trimmingCharacters(in: .whitespaces)
        let key = (params["key"] ?? "").trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, let port, !sid.isEmpty, !key.isEmpty, (1...65535).contains(port) else { return nil }
        let alt = (params["alt"] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != host }
        return OTSTJoinInfo(host: host, port: port, sessionId: sid, sessionKey: key, altHosts: alt)
    }
    private static func decodeWsUrl(_ c: URLComponents) -> OTSTJoinInfo? {
        guard let scheme = c.scheme?.lowercased(),
              ["ws", "wss", "http", "https"].contains(scheme) else { return nil }
        let host = (c.host ?? "").trimmingCharacters(in: .whitespaces)
        let port = c.port ?? ((scheme == "wss" || scheme == "https") ? 443 : 80)
        let params = parseQuery(c.percentEncodedQuery)
        let sid = (params["sid"] ?? "").trimmingCharacters(in: .whitespaces)
        let key = (params["key"] ?? "").trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, !sid.isEmpty, !key.isEmpty, (1...65535).contains(port) else { return nil }
        return OTSTJoinInfo(host: host, port: port, sessionId: sid, sessionKey: key)
    }
    private static func decodeCompact(_ raw: String) -> OTSTJoinInfo? {
        let cleaned = raw.components(separatedBy: .whitespacesAndNewlines).joined()
        let parts = cleaned.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 4, let port = Int(parts[1]) else { return nil }
        let host = parts[0].trimmingCharacters(in: .whitespaces)
        let sid = parts[2].trimmingCharacters(in: .whitespaces)
        let key = parts[3].trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty, !sid.isEmpty, !key.isEmpty, (1...65535).contains(port) else { return nil }
        return OTSTJoinInfo(host: host, port: port, sessionId: sid, sessionKey: key)
    }
    private static func parseQuery(_ rawQuery: String?) -> [String: String] {
        guard let rawQuery, !rawQuery.isEmpty else { return [:] }
        var out: [String: String] = [:]
        for pair in rawQuery.split(separator: "&") {
            guard let idx = pair.firstIndex(of: "="), idx != pair.startIndex else { continue }
            let k = String(pair[..<idx]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String(pair[..<idx])
            let vRaw = String(pair[pair.index(after: idx)...])
            out[k] = vRaw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? vRaw
        }
        return out
    }
    // TogetherOnlineEndpoint.normalizedRelayUrlOrNull, literal.
    static func normalizedRelayUrlOrNull(_ raw: String?) -> String? {
        var text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if text.isEmpty { return nil }
        if !text.contains("://") { text = "https://\(text)" }
        guard let comps = URLComponents(string: text) else { return nil }
        let scheme = comps.scheme?.lowercased()
        guard scheme == "http" || scheme == "https" else { return nil }
        guard let host = comps.host, !host.isEmpty else { return nil }
        return text
    }
}

// Injected Together client / nav / player deps (LocalPlayerConnection.service + NavController).
// Defaults are no-ops / idle so the screen renders standalone; parent wires the real client.
struct OTSTConfig {
    var sessionState: Binding<OTSTSessionState> = .constant(.idle)
    // Android default display name = Build.MODEL ?: app_name. iOS has no public model name:
    // UIDevice.name (user's device name) is the closest equivalent.
    var defaultDisplayName: String = {
        let n = UIDevice.current.name.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? "OpenTune PC" : n
    }()
    var onBack: () -> Void = {}                       // navController.navigateUp
    var onBackToMain: () -> Void = {}                 // navController.backToMain (long-press)
    var onStartHost: (_ port: Int, _ displayName: String, _ settings: OTSTRoomSettings) -> Void = { _, _, _ in }
    var onStartOnlineHost: (_ displayName: String, _ settings: OTSTRoomSettings) -> Void = { _, _ in }
    var onJoin: (_ link: String, _ displayName: String) -> Void = { _, _ in }
    var onJoinOnline: (_ code: String, _ displayName: String) -> Void = { _, _ in }
    var onLeave: () -> Void = {}                      // leaveTogether (also dismisses Error)
    var onUpdateSettings: (_ settings: OTSTRoomSettings) -> Void = { _ in }
    var onApproveParticipant: (_ id: String, _ approved: Bool) -> Void = { _, _ in }
    var onKickParticipant: (_ id: String) -> Void = { _ in }
    var onBanParticipant: (_ id: String) -> Void = { _ in }
    // TogetherOnlineEndpoint.baseUrlOrNull (shared-relay discovery + cache) lives in the
    // client layer; injected here. Default nil -> testRelay reports "No relay is configured".
    var sharedRelayBaseUrl: () async -> String? = { nil }
    // iOS limit: no public deep link to the Personal Hotspot pane (Android TetherSettings);
    // default opens this app's Settings page, the closest reachable screen.
    var onOpenHotspotSettings: () -> Void = {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

// Material3 dark scheme values this screen uses (dynamic seed colours approximated;
// task-fixed OTTheme tokens win where they overlap).
private enum OTSTColor {
    static let primary = OTTheme.accent                       // #ED5564
    static let onPrimary = Color.white
    static let primaryContainer = OTTheme.primaryContainer    // #222228
    static let onPrimaryContainer = Color.white
    static let secondary = Color(red: 0xFA / 255, green: 0x58 / 255, blue: 0x6A / 255)
    static let secondaryContainer = OTTheme.primaryContainer
    static let onSecondaryContainer = Color.white
    static let tertiary = Color(red: 0x2D / 255, green: 0xD4 / 255, blue: 0xBF / 255)
    static let error = Color(red: 0xFF / 255, green: 0xB4 / 255, blue: 0xAB / 255)
    static let errorContainer = Color(red: 0x93 / 255, green: 0x00 / 255, blue: 0x0A / 255)
    static let onErrorContainer = Color(red: 0xFF / 255, green: 0xDA / 255, blue: 0xD6 / 255)
    static let surface = OTTheme.surface                      // #050507
    static let surfaceContainerLow = OTTheme.surfaceContainer // #0D0D10
    static let surfaceContainerHigh = OTTheme.surfaceContainerHigh // #141418
    static let surfaceContainerHighest = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x20 / 255)
    static let surfaceVariant = OTTheme.surfaceContainerHigh
    static let onSurface = Color.white
    static let onSurfaceVariant = OTTheme.onSurfaceVariant
    static let outlineVariant = Color.white.opacity(0.2)      // 0x33FFFFFF
    static let green = Color(red: 0x34 / 255, green: 0xC7 / 255, blue: 0x59 / 255) // 0xFF34C759
}

// Press-scale 0.97, spring(StiffnessMedium) — shared by Start / Join buttons.
private struct OTSTPressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.16, dampingFraction: 1), value: configuration.isPressed)
    }
}
private struct OTSTPressAlphaStyle: ButtonStyle { // SettingsItemRow press alpha 0.7, tween(100)
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}
private struct OTSTShareItem: Identifiable { let id = UUID(); let text: String }
private struct OTSTShareSheet: UIViewControllerRepresentable { // Intent.ACTION_SEND chooser
    let text: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
private func otstLongPressHaptic() { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
private func otstTextHandleHaptic() { UISelectionFeedbackGenerator().selectionChanged() }

// ── MusicTogetherScreen ───────────────────────────────────────────────────────
struct OTSTMusicTogetherScreen: View {
    var config: OTSTConfig = OTSTConfig()

    // rememberPreference(...) — PreferenceKeys.kt keys/defaults, verbatim.
    @AppStorage("together_welcome_shown") private var welcomeShown = false
    @AppStorage("together_display_name") private var displayName: String
    @AppStorage("together_default_port") private var port = 42117
    @AppStorage("together_allow_guests_add_tracks") private var allowAddTracks = true
    @AppStorage("together_allow_guests_control_playback") private var allowControlPlayback = false
    @AppStorage("together_require_host_approval_to_join") private var requireApproval = false
    @AppStorage("together_last_join_link") private var lastJoinLink = ""

    // rememberSaveable -> @State (iOS: not restored across process death, unlike Android).
    @State private var welcomeDismissedThisSession = false
    @State private var showNameDialog = false
    @State private var showPortDialog = false
    @State private var showJoinDialog = false
    @State private var confirmKickParticipantId: String?
    @State private var confirmBanParticipantId: String?
    @State private var mode: OTSTMode = .nearby
    @State private var onlineCode = ""
    @State private var joinInput: String
    @State private var shareItem: OTSTShareItem?
    @State private var showCopiedToast = false

    init(config: OTSTConfig = OTSTConfig()) {
        self.config = config
        _displayName = AppStorage(wrappedValue: config.defaultDisplayName, "together_display_name")
        _joinInput = State(initialValue: UserDefaults.standard.string(forKey: "together_last_join_link") ?? "")
    }

    private var sessionState: OTSTSessionState { config.sessionState.wrappedValue }
    private var showWelcome: Bool { !welcomeShown && !welcomeDismissedThisSession }
    private var isHosting: Bool {
        if case .hosting = sessionState { return true }
        if case .hostingOnline = sessionState { return true }
        return false
    }
    private var isJoining: Bool {
        if case .joining = sessionState { return true }
        if case .joiningOnline = sessionState { return true }
        return false
    }
    private var isHostRole: Bool {
        switch sessionState {
        case .hosting, .hostingOnline: return true
        case .joined(let j): return j.role == .host
        default: return false
        }
    }
    private var isCreatingSessionLoading: Bool {
        if case .hosting(let h) = sessionState { return h.roomState == nil }
        if case .hostingOnline(let h) = sessionState { return h.roomState == nil }
        return false
    }
    private var joinedState: OTSTJoined? {
        if case .joined(let j) = sessionState { return j }
        return nil
    }
    private var isJoinedAsGuest: Bool { joinedState?.role == .guest }
    private var isWaitingApproval: Bool {
        guard let j = joinedState, j.role == .guest else { return false }
        return j.roomState.participants.first(where: { $0.id == j.selfParticipantId })?.isPending == true
    }
    private var isJoinedAsAcceptedGuest: Bool { isJoinedAsGuest && !isWaitingApproval }
    private var disableJoinUi: Bool { isHostRole || isCreatingSessionLoading || isJoinedAsGuest }
    private var hostingLan: OTSTHosting? { if case .hosting(let h) = sessionState { return h }; return nil }
    private var hostingOnline: OTSTHostingOnline? { if case .hostingOnline(let h) = sessionState { return h }; return nil }
    private var hostParticipants: [OTSTParticipant] { (hostingLan?.roomState ?? hostingOnline?.roomState)?.participants ?? [] }
    private var hostSettings: OTSTRoomSettings? { hostingLan?.settings ?? hostingOnline?.settings }
    private var confirmKickName: String? { hostParticipants.first(where: { $0.id == confirmKickParticipantId })?.name }
    private var confirmBanName: String? { hostParticipants.first(where: { $0.id == confirmBanParticipantId })?.name }
    private var canJoinLan: Bool { OTSTLink.decode(joinInput) != nil }
    private var canJoinOnline: Bool { onlineCode.count >= 4 }
    private var idle: Bool {
        if case .idle = sessionState { return true }
        if case .error = sessionState { return true }
        return false
    }
    private var roomPeople: [OTSTParticipant] {
        if isHostRole {
            return hostParticipants.filter { !($0.isPending && hostSettings?.requireHostApprovalToJoin == true) }
        }
        if let j = joinedState { return j.roomState.participants.filter { !$0.isPending } }
        return []
    }

    private func pushSettingsToActiveSession(addTracks: Bool? = nil, controlPlayback: Bool? = nil, approval: Bool? = nil) {
        if isHosting {
            config.onUpdateSettings(OTSTRoomSettings(
                allowGuestsToAddTracks: addTracks ?? allowAddTracks,
                allowGuestsToControlPlayback: controlPlayback ?? allowControlPlayback,
                requireHostApprovalToJoin: approval ?? requireApproval))
        }
    }
    private func setAllowAddTracks(_ v: Bool) { allowAddTracks = v; pushSettingsToActiveSession(addTracks: v) }
    private func setAllowControlPlayback(_ v: Bool) { allowControlPlayback = v; pushSettingsToActiveSession(controlPlayback: v) }
    private func setRequireApproval(_ v: Bool) { requireApproval = v; pushSettingsToActiveSession(approval: v) }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        otstLongPressHaptic()
        showCopiedToast = true // Toast "Copied to clipboard" (SHORT)
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); showCopiedToast = false }
    }
    private func share(_ text: String) { shareItem = OTSTShareItem(text: text) }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topAppBar
                ScrollView {
                    VStack(spacing: 0) {
                        OTSTStatusCard(
                            state: sessionState, isHostRole: isHostRole,
                            busy: isJoining || isCreatingSessionLoading,
                            listeners: roomPeople.filter { !$0.isHost }.count,
                            people: roomPeople.map { $0.name },
                            hostIndex: roomPeople.firstIndex(where: { $0.isHost }),
                            onCopy: copy, onShare: share,
                            onLeave: { config.onLeave() })
                            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 12)

                        // AnimatedContent(idle): fade 260/60 + slide spring(0.85, 380) in,
                        // fade 140 + slide 180 out — approximated with opacity/move.
                        Group {
                            if idle { idleBody } else { roomBody }
                        }
                        .id(idle)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 24)),
                            removal: .opacity.combined(with: .offset(y: -16))))
                        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: idle)

                        Spacer().frame(height: 16)
                    }
                }
            }
            .background(OTTheme.background)
            dialogs
            if showCopiedToast {
                VStack {
                    Spacer()
                    Text("Copied to clipboard")
                        .font(.poppins(14)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.85))
                        .clipShape(Capsule())
                        .padding(.bottom, 32)
                }.transition(.opacity)
            }
        }
        .foregroundStyle(OTSTColor.onSurface)
        .animation(.easeInOut(duration: 0.2), value: showCopiedToast)
        .sheet(item: $shareItem) { OTSTShareSheet(text: $0.text) }
        .onChange(of: disableJoinUi) { _, v in if v { showJoinDialog = false } }
        .onChange(of: isJoining) { _, v in if v { showJoinDialog = false } }
        .onChange(of: isHosting) { _, v in if v { showJoinDialog = false } }
    }

    // TopAppBar(title = music_together, back = navigateUp, long-press = backToMain).
    // iOS limit: no TopAppBarScrollBehavior collapse; bar stays pinned.
    private var topAppBar: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.left")
                .font(.system(size: 20, weight: .medium))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .onTapGesture { config.onBack() }
                .onLongPressGesture { config.onBackToMain() }
            Text("OpenTune Music Together")
                .font(.poppins(22, weight: .regular)) // titleLarge
            Spacer()
        }
        .padding(.horizontal, 4)
        .frame(height: 64)
        .background(OTTheme.background)
    }

    @ViewBuilder private var idleBody: some View {
        VStack(spacing: 0) {
            OTSTModeSwitch(mode: mode, onMode: { mode = $0 })
                .padding(.horizontal, 16).padding(.bottom, 12)
            OTSTHostSectionCard(
                mode: mode, displayName: displayName, port: port,
                allowAddTracks: allowAddTracks, allowControlPlayback: allowControlPlayback,
                requireApproval: requireApproval,
                onShowNameDialog: { showNameDialog = true },
                onShowPortDialog: { showPortDialog = true },
                onAllowAddTracksChange: setAllowAddTracks,
                onAllowControlPlaybackChange: setAllowControlPlayback,
                onRequireApprovalChange: setRequireApproval,
                isStartEnabled: !isCreatingSessionLoading && !isJoining && !isHosting && joinedState == nil,
                isLoading: isCreatingSessionLoading,
                onStartSession: {
                    let settings = OTSTRoomSettings(
                        allowGuestsToAddTracks: allowAddTracks,
                        allowGuestsToControlPlayback: allowControlPlayback,
                        requireHostApprovalToJoin: requireApproval)
                    if mode == .online {
                        config.onStartOnlineHost(displayName, settings)
                    } else {
                        config.onStartHost(port, displayName, settings)
                    }
                })
                .padding(.horizontal, 16).padding(.bottom, 12)
            if mode == .nearby { // AnimatedVisibility fade220/60 + expand spring(0.9,420)
                OTSTHotspotTipCard(onOpen: config.onOpenHotspotSettings)
                    .padding(.horizontal, 16).padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            OTSTJoinSectionCard(
                mode: mode, joinInput: joinInput, onJoinInputChange: { joinInput = $0 },
                onlineCode: onlineCode, onOnlineCodeChange: { onlineCode = $0 },
                canJoin: mode == .online ? canJoinOnline : canJoinLan,
                disableJoinUi: disableJoinUi, isJoined: isJoinedAsAcceptedGuest,
                isWaitingApproval: isWaitingApproval, isJoining: isJoining,
                onShowJoinDialog: { showJoinDialog = true },
                onPasteFromClipboard: {
                    let text = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        otstLongPressHaptic()
                        if mode == .online {
                            onlineCode = String(text.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(8))
                        } else {
                            joinInput = text
                            if OTSTLink.decode(text) != nil { // auto-join valid pasted link
                                lastJoinLink = text
                                config.onJoin(text, displayName)
                            }
                        }
                    }
                },
                onJoin: {
                    if mode == .online {
                        config.onJoinOnline(onlineCode, displayName)
                    } else {
                        let trimmed = joinInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        lastJoinLink = trimmed
                        config.onJoin(trimmed, displayName)
                    }
                })
                .padding(.horizontal, 16).padding(.bottom, 12)
            if mode == .online {
                OTSTRelayCard(sharedRelayBaseUrl: config.sharedRelayBaseUrl)
                    .padding(.horizontal, 16).padding(.bottom, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.31, dampingFraction: 0.9), value: mode)
    }

    @ViewBuilder private var roomBody: some View {
        VStack(spacing: 0) {
            if isHostRole && !hostParticipants.isEmpty {
                OTSTOnlineParticipantsCard(
                    participants: hostParticipants,
                    hostApprovalEnabled: hostSettings?.requireHostApprovalToJoin == true,
                    onApprove: { pid, approved in config.onApproveParticipant(pid, approved) },
                    onKick: { confirmKickParticipantId = $0 },
                    onBan: { confirmBanParticipantId = $0 })
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
            if let j = joinedState, j.role == .guest, !isWaitingApproval {
                OTSTGuestParticipantsCard(participants: j.roomState.participants.filter { !$0.isPending })
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
            if isHostRole {
                OTSTRulesCard(
                    allowAddTracks: hostSettings?.allowGuestsToAddTracks ?? allowAddTracks,
                    allowControlPlayback: hostSettings?.allowGuestsToControlPlayback ?? allowControlPlayback,
                    requireApproval: hostSettings?.requireHostApprovalToJoin ?? requireApproval,
                    onAllowAddTracksChange: setAllowAddTracks,
                    onAllowControlPlaybackChange: setAllowControlPlayback,
                    onRequireApprovalChange: setRequireApproval)
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder private var dialogs: some View {
        if showWelcome {
            OTSTWelcomeDialog(
                onGotIt: { dontShowAgain in
                    welcomeDismissedThisSession = true
                    if dontShowAgain { welcomeShown = true }
                },
                onDismiss: { welcomeDismissedThisSession = true })
        }
        if showNameDialog {
            OTSTTextFieldDialog(
                title: "Display name", placeholder: "Your name",
                isInputValid: { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
                onDone: { displayName = $0.trimmingCharacters(in: .whitespaces) },
                onDismiss: { showNameDialog = false })
        }
        if showPortDialog {
            OTSTTextFieldDialog(
                title: "Session port", placeholder: "42117",
                isInputValid: { Int($0.trimmingCharacters(in: .whitespaces)).map { (1...65535).contains($0) } ?? false },
                onDone: { port = Int($0.trimmingCharacters(in: .whitespaces)) ?? port },
                onDismiss: { showPortDialog = false })
        }
        if showJoinDialog {
            OTSTTextFieldDialog(
                title: "Join session", placeholder: "Paste a join link or code",
                singleLine: false, maxLines: 8,
                isInputValid: { OTSTLink.decode($0) != nil },
                onDone: { raw in
                    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                    joinInput = trimmed
                    lastJoinLink = trimmed
                    config.onJoin(trimmed, displayName)
                },
                onDismiss: { showJoinDialog = false })
        }
        if confirmKickParticipantId != nil {
            OTSTConfirmDialog(
                title: "Kick", message: "Kick \(confirmKickName ?? "Unknown")?",
                confirmText: "Kick",
                onConfirm: {
                    let pid = confirmKickParticipantId
                    confirmKickParticipantId = nil
                    if let pid { config.onKickParticipant(pid) }
                },
                onDismiss: { confirmKickParticipantId = nil })
        }
        if confirmBanParticipantId != nil {
            OTSTConfirmDialog(
                title: "Ban", message: "Ban \(confirmBanName ?? "Unknown")?",
                confirmText: "Ban",
                onConfirm: {
                    let pid = confirmBanParticipantId
                    confirmBanParticipantId = nil
                    if let pid { config.onBanParticipant(pid) }
                },
                onDismiss: { confirmBanParticipantId = nil })
        }
    }
}

// ── Generic building blocks ───────────────────────────────────────────────────
private struct OTSTCard<Content: View>: View { // TogetherCard: radius 28, surfaceContainerLow, v-pad 8
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(OTSTColor.surfaceContainerLow)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            // animateContentSize(spring StiffnessMediumLow): SwiftUI animates card height
            // via the parent .animation on mode/idle; no per-card equivalent needed.
    }
}
private struct OTSTCardHeader<Trailing: View>: View {
    var icon: String; var title: String; var subtitle: String?; var tint: Color
    @ViewBuilder var trailing: Trailing
    init(icon: String, title: String, subtitle: String?, tint: Color,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.icon = icon; self.title = title; self.subtitle = subtitle; self.tint = tint
        self.trailing = trailing()
    }
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [tint.opacity(0.18), tint.opacity(0.08)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 22)).foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.poppins(16, weight: .semibold)) // titleMedium SemiBold
                if let subtitle {
                    Text(subtitle).font(.poppins(12)).foregroundStyle(OTSTColor.onSurfaceVariant) // bodySmall
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }
}
private struct OTSTCardCaption: View {
    var text: String
    var body: some View {
        Text(text).font(.poppins(12)).foregroundStyle(OTSTColor.onSurfaceVariant)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 6)
    }
}

// ── Mode switch (Nearby / Online) ─────────────────────────────────────────────
private struct OTSTModeSwitch: View {
    var mode: OTSTMode; var onMode: (OTSTMode) -> Void
    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let half = (geo.size.width - 8) / 2
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 18).fill(OTSTColor.surfaceContainerHigh)
                    RoundedRectangle(cornerRadius: 14).fill(OTSTColor.primaryContainer)
                        .frame(width: half, height: 40)
                        .offset(x: 4 + (mode == .nearby ? 0 : half))
                        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: mode) // spring(0.78, 520)
                    HStack(spacing: 0) {
                        option(.nearby, icon: "wifi", label: "Nearby")
                        option(.online, icon: "globe", label: "Online")
                    }
                    .padding(4)
                }
            }
            .frame(height: 48)
            // Crossfade(mode, tween 220)
            Text(mode == .nearby
                 ? "Phones on the same Wi-Fi or hotspot. No server, nothing leaves the network."
                 : "Friends anywhere join with a short code, through a relay server.")
                .font(.poppins(12)).foregroundStyle(OTSTColor.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8).padding(.trailing, 8).padding(.top, 8)
                .id(mode)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.22), value: mode)
        }
    }
    private func option(_ value: OTSTMode, icon: String, label: String) -> some View {
        let selected = mode == value
        return HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 18))
            Text(label).font(.poppins(14, weight: selected ? .semibold : .medium)) // labelLarge
        }
        .foregroundStyle(selected ? OTSTColor.onPrimaryContainer : OTSTColor.onSurfaceVariant)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            if !selected { otstTextHandleHaptic() }
            onMode(value)
        }
    }
}

// ── Host section ──────────────────────────────────────────────────────────────
private struct OTSTHostSectionCard: View {
    var mode: OTSTMode; var displayName: String; var port: Int
    var allowAddTracks: Bool; var allowControlPlayback: Bool; var requireApproval: Bool
    var onShowNameDialog: () -> Void; var onShowPortDialog: () -> Void
    var onAllowAddTracksChange: (Bool) -> Void
    var onAllowControlPlaybackChange: (Bool) -> Void
    var onRequireApprovalChange: (Bool) -> Void
    var isStartEnabled: Bool; var isLoading: Bool; var onStartSession: () -> Void
    private var online: Bool { mode == .online }
    var body: some View {
        OTSTCard {
            OTSTCardHeader(
                icon: "flame.fill", title: "Host",
                subtitle: online ? "Online" : "LAN", tint: OTSTColor.primary) {
                HStack(spacing: 4) {
                    Image(systemName: online ? "globe" : "wifi").font(.system(size: 13))
                    Text(online ? "Online" : "LAN").font(.poppins(11, weight: .semibold)) // labelSmall
                }
                .foregroundStyle(OTSTColor.onSecondaryContainer)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(OTSTColor.secondaryContainer)
                .clipShape(Capsule())
            }
            OTSTSettingsItemRow(icon: "person.fill", title: "Display name",
                                subtitle: displayName, onClick: onShowNameDialog)
            if !online {
                OTSTDivider()
                OTSTSettingsItemRow(icon: "link", title: "Session port",
                                    subtitle: String(port), onClick: onShowPortDialog)
            }
            OTSTDivider()
            OTSTRuleToggles(
                allowAddTracks: allowAddTracks, allowControlPlayback: allowControlPlayback,
                requireApproval: requireApproval,
                onAllowAddTracksChange: onAllowAddTracksChange,
                onAllowControlPlaybackChange: onAllowControlPlaybackChange,
                onRequireApprovalChange: onRequireApprovalChange)
            Spacer().frame(height: 8)
            Button(action: onStartSession) {
                HStack(spacing: isLoading ? 10 : 8) {
                    if isLoading {
                        ProgressView().controlSize(.small).tint(OTSTColor.onPrimary)
                            .frame(width: 18, height: 18)
                        Text("Loading").font(.poppins(14, weight: .semibold))
                    } else {
                        Image(systemName: online ? "globe" : "flame.fill").font(.system(size: 18))
                        Text(online ? "Start online session" : "Start session")
                            .font(.poppins(14, weight: .semibold))
                    }
                }
                .foregroundStyle(OTSTColor.onPrimary)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(OTSTColor.primary.opacity(isStartEnabled ? 1 : 0.38))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(OTSTPressScaleStyle())
            .disabled(!isStartEnabled)
            .padding(.horizontal, 18).padding(.bottom, 10)
        }
    }
}
private struct OTSTRuleToggles: View {
    var allowAddTracks: Bool; var allowControlPlayback: Bool; var requireApproval: Bool
    var onAllowAddTracksChange: (Bool) -> Void
    var onAllowControlPlaybackChange: (Bool) -> Void
    var onRequireApprovalChange: (Bool) -> Void
    var body: some View {
        VStack(spacing: 0) {
            OTSTToggleRow(icon: "text.badge.plus", title: "Guests can add songs",
                          checked: allowAddTracks, onCheckedChange: onAllowAddTracksChange)
            OTSTDivider()
            OTSTToggleRow(icon: "play.fill", title: "Guests can control playback",
                          checked: allowControlPlayback, onCheckedChange: onAllowControlPlaybackChange)
            OTSTDivider()
            OTSTToggleRow(icon: "lock.fill", title: "Require approval",
                          checked: requireApproval, onCheckedChange: onRequireApprovalChange)
        }
    }
}
// Guest permissions, editable by the host while the room is running.
private struct OTSTRulesCard: View {
    var allowAddTracks: Bool; var allowControlPlayback: Bool; var requireApproval: Bool
    var onAllowAddTracksChange: (Bool) -> Void
    var onAllowControlPlaybackChange: (Bool) -> Void
    var onRequireApprovalChange: (Bool) -> Void
    var body: some View {
        OTSTCard {
            OTSTCardHeader(icon: "lock.fill", title: "Guests", subtitle: nil, tint: OTSTColor.secondary)
            OTSTRuleToggles(
                allowAddTracks: allowAddTracks, allowControlPlayback: allowControlPlayback,
                requireApproval: requireApproval,
                onAllowAddTracksChange: onAllowAddTracksChange,
                onAllowControlPlaybackChange: onAllowControlPlaybackChange,
                onRequireApprovalChange: onRequireApprovalChange)
            OTSTCardCaption(text: "Changes reach everyone in the room straight away.")
        }
    }
}

// ── Hotspot tip ───────────────────────────────────────────────────────────────
private struct OTSTHotspotTipCard: View {
    var onOpen: () -> Void
    var body: some View {
        OTSTCard {
            OTSTCardHeader(icon: "wifi", title: "No Wi-Fi? Use a hotspot",
                           subtitle: nil, tint: OTSTColor.green)
            OTSTCardCaption(text: "Turn on your hotspot, have the other phone join it, then start the session. Two phones are all it takes.")
            Button(action: onOpen) {
                Text("Open hotspot settings").font(.poppins(14, weight: .semibold))
                    .foregroundStyle(OTSTColor.primary)
                    .padding(.horizontal, 12).frame(height: 40)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
        }
    }
}
// openHotspotSettings: Android tries TetherSettings -> wireless -> settings.
// iOS limit: no hotspot-pane deep link; see OTSTConfig.onOpenHotspotSettings default.

// ── Join section (LAN link / Online code) ─────────────────────────────────────
private struct OTSTJoinSectionCard: View {
    var mode: OTSTMode
    var joinInput: String; var onJoinInputChange: (String) -> Void
    var onlineCode: String; var onOnlineCodeChange: (String) -> Void
    var canJoin: Bool; var disableJoinUi: Bool; var isJoined: Bool
    var isWaitingApproval: Bool; var isJoining: Bool
    var onShowJoinDialog: () -> Void; var onPasteFromClipboard: () -> Void; var onJoin: () -> Void
    private var online: Bool { mode == .online }
    private var parsedLink: OTSTJoinInfo? {
        OTSTLink.decode(joinInput.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private var inputEnabled: Bool { !disableJoinUi && !isJoining && !isJoined && !isWaitingApproval }
    var body: some View {
        OTSTCard {
            OTSTCardHeader(icon: "person.2.fill", title: "Join", subtitle: "Join session",
                           tint: OTSTColor.tertiary)
            HStack(spacing: 8) {
                if online {
                    // Short room code typed (or pasted) directly: titleLarge monospace bold,
                    // letterSpacing 6, centred, placeholder "ABC123" at 35% alpha.
                    ZStack {
                        if onlineCode.isEmpty {
                            Text("ABC123")
                                .font(.system(size: 22, weight: .bold, design: .monospaced))
                                .tracking(6)
                                .foregroundStyle(OTSTColor.onSurfaceVariant.opacity(0.35))
                                .frame(maxWidth: .infinity)
                        }
                        TextField("", text: Binding(
                            get: { onlineCode },
                            set: { raw in
                                onOnlineCodeChange(String(raw.uppercased()
                                    .filter { $0.isLetter || $0.isNumber }.prefix(8)))
                            }))
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(OTSTColor.onSurface)
                            .tint(OTSTColor.primary)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .disabled(!inputEnabled)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(OTSTColor.surfaceVariant.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity)
                } else {
                    // Link display — click to edit
                    HStack(spacing: 10) {
                        Image(systemName: "link").font(.system(size: 18))
                            .foregroundStyle(canJoin ? OTSTColor.primary
                                             : OTSTColor.onSurfaceVariant.opacity(0.5))
                        Text(joinInput.trimmingCharacters(in: .whitespaces).isEmpty
                             ? "Paste a join link or code"
                             : joinInput.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(joinInput.trimmingCharacters(in: .whitespaces).isEmpty
                                  ? .poppins(12)
                                  : .system(size: 12, design: .monospaced)) // bodySmall
                            .foregroundStyle(joinInput.trimmingCharacters(in: .whitespaces).isEmpty
                                             ? OTSTColor.onSurfaceVariant.opacity(0.5)
                                             : OTSTColor.onSurface)
                            .lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !joinInput.trimmingCharacters(in: .whitespaces).isEmpty && !disableJoinUi {
                            Image(systemName: "xmark").font(.system(size: 16))
                                .foregroundStyle(OTSTColor.onSurfaceVariant.opacity(0.5))
                                .clipShape(Circle())
                                .onTapGesture { onJoinInputChange("") }
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(OTSTColor.surfaceVariant.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { if inputEnabled { onShowJoinDialog() } }
                }
                if inputEnabled {
                    Button(action: onPasteFromClipboard) { // FilledTonalButton
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.doc").font(.system(size: 16))
                            Text("Paste").font(.poppins(12, weight: .semibold)) // labelMedium
                        }
                        .foregroundStyle(OTSTColor.onSecondaryContainer)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(OTSTColor.secondaryContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 4)
            if online { OTSTCardCaption(text: "Ask the host for their room code.") }
            // Parsed link preview (LAN only): fade200 + expand250 / fade150 + shrink200.
            if !online, let parsedLink, !isJoined, !isWaitingApproval {
                HStack(spacing: 10) {
                    Text("\(parsedLink.host):\(parsedLink.port)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced)) // labelMedium
                        .foregroundStyle(OTSTColor.primary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(OTSTColor.primary.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("Session: \(String(parsedLink.sessionId.prefix(8)))…")
                        .font(.poppins(12)).foregroundStyle(OTSTColor.onSurfaceVariant)
                    Spacer()
                    Image(systemName: "checkmark").font(.system(size: 16))
                        .foregroundStyle(OTSTColor.primary)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(OTSTColor.primaryContainer.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 18).padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Spacer().frame(height: 10)
            Button(action: onJoin) { // FilledTonalButton, press-scale 0.97
                HStack(spacing: isJoining || isWaitingApproval ? 10 : 8) {
                    if isJoining {
                        ProgressView().controlSize(.small).tint(OTSTColor.onSecondaryContainer)
                            .frame(width: 18, height: 18)
                        Text("Connecting…").font(.poppins(14, weight: .semibold))
                    } else if isWaitingApproval {
                        ProgressView().controlSize(.small).tint(OTSTColor.onSecondaryContainer)
                            .frame(width: 18, height: 18)
                        Text("Waiting Approval").font(.poppins(14, weight: .semibold))
                    } else if isJoined {
                        Image(systemName: "checkmark").font(.system(size: 18))
                        Text("Joined").font(.poppins(14, weight: .semibold))
                    } else {
                        Image(systemName: "person.badge.plus").font(.system(size: 18))
                        Text("Join").font(.poppins(14, weight: .semibold))
                    }
                }
                .foregroundStyle(OTSTColor.onSecondaryContainer
                    .opacity(canJoin && inputEnabled ? 1 : 0.38))
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(OTSTColor.secondaryContainer
                    .opacity(canJoin && inputEnabled ? 1 : 0.38))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(OTSTPressScaleStyle())
            .disabled(!(canJoin && inputEnabled))
            .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .animation(.easeInOut(duration: 0.25), value: parsedLink != nil)
    }
}

// ── Relay server (Online mode) ────────────────────────────────────────────────
// Which relay Online uses, and whether it answers — so a dead server is seen here, not guessed at.
private struct OTSTRelayCard: View {
    var sharedRelayBaseUrl: () async -> String?
    @AppStorage("togetherRelayUrl") private var custom = "" // TogetherRelayUrlKey
    @State private var editing = false
    @State private var result: String?
    @State private var healthy: Bool?
    @State private var testing = false
    var body: some View {
        OTSTCard {
                OTSTCardHeader(icon: "globe", title: "Relay server", subtitle: nil,
                               tint: OTSTColor.primary)
                OTSTSettingsItemRow(
                    icon: "globe",
                    title: custom.trimmingCharacters(in: .whitespaces).isEmpty ? "Shared relay" : custom,
                    subtitle: result ?? "Tap to use your own",
                    tint: healthy == true ? OTSTColor.green
                        : healthy == false ? OTSTColor.error : nil,
                    onClick: { editing = true })
                OTSTDivider()
                OTSTActionRow(icon: "arrow.triangle.2.circlepath", text: "Test connection",
                              loading: testing) {
                    testing = true
                    result = nil
                    Task {
                        let (ok, message) = await otstTestRelay(
                            custom: custom, sharedRelayBaseUrl: sharedRelayBaseUrl)
                        healthy = ok
                        result = message
                        testing = false
                    }
                }
                OTSTCardCaption(text: "Online rooms meet on a small server that relays timing, never music. Run your own from the together-relay folder.")
        }
        .fullScreenCover(isPresented: $editing) {
                OTSTTextFieldDialog(
                    title: "Relay server",
                    placeholder: "relay.example.com — blank for the shared one",
                    initialText: custom,
                    isInputValid: { $0.trimmingCharacters(in: .whitespaces).isEmpty
                        || OTSTLink.normalizedRelayUrlOrNull($0) != nil },
                    onDone: {
                        custom = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                        result = nil
                        healthy = nil
                    },
                    onDismiss: { editing = false })
                .presentationBackground(.clear)
        }
    }
}
// Asks the relay's own health address, and says in words what came back.
// HttpURLConnection 8s/8s -> URLSession timeoutIntervalForRequest/Resource = 8.
private func otstTestRelay(custom: String,
                           sharedRelayBaseUrl: () async -> String?) async -> (Bool, String) {
    var base = OTSTLink.normalizedRelayUrlOrNull(custom)
    if base == nil { base = await sharedRelayBaseUrl() }
    guard let base else { return (false, "No relay is configured") }
    var trimmedBase = base
    while trimmedBase.hasSuffix("/") { trimmedBase.removeLast() }
    guard let url = URL(string: trimmedBase + "/health") else {
        return (false, "Can't be reached (MalformedURLException)")
    }
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 8
    config.timeoutIntervalForResource = 8
    do {
        let (_, response) = try await URLSession(configuration: config).data(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        if (200...299).contains(code) { return (true, "Working") }
        return (false, "Not responding (HTTP \(code))")
    } catch is CancellationError {
        return (false, "Can't be reached (CancellationException)") // Android rethrows; UI task is never cancelled here
    } catch {
        // Android prints e.javaClass.simpleName; URLError has no exact equivalent names.
        return (false, "Can't be reached (\(String(describing: type(of: error))))")
    }
}

// ── Status Card ───────────────────────────────────────────────────────────────
private struct OTSTStatusCard: View {
    var state: OTSTSessionState; var isHostRole: Bool; var busy: Bool
    var listeners: Int; var people: [String]; var hostIndex: Int?
    var onCopy: (String) -> Void; var onShare: (String) -> Void; var onLeave: () -> Void
    @State private var pulsing = false
    private var isActive: Bool { state != .idle }
    private var isError: Bool { if case .error = state { return true }; return false }
    private var isWaitingApproval: Bool {
        guard case .joined(let j) = state, j.role == .guest else { return false }
        return j.roomState.participants.first(where: { $0.id == j.selfParticipantId })?.isPending == true
    }
    private var statusColor: Color {
        isError ? OTSTColor.error : isActive ? OTSTColor.primary : OTSTColor.onSurfaceVariant
    }
    private var subtitle: String? {
        switch state {
        case .hosting, .hostingOnline:
            if listeners <= 0 { return "Waiting for someone to join" }
            if listeners == 1 { return "1 person listening with you" }
            return "\(listeners) people listening with you"
        default: return nil
        }
    }
    private var statusText: String {
        switch state {
        case .idle: return "Not in a session"
        case .hosting, .hostingOnline: return "Hosting session"
        case .joining, .joiningOnline: return "Joining session"
        case .joined: return isWaitingApproval ? "Waiting Approval" : "Connected"
        case .error: return "Error"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(LinearGradient(colors: [statusColor.opacity(0.18), statusColor.opacity(0.08)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 44, height: 44)
                    Image(systemName: isError ? "exclamationmark.triangle.fill" : "flame.fill")
                        .font(.system(size: 24)).foregroundStyle(statusColor)
                }
                // Pulse 1 -> 1.14, tween(800, FastOutSlowIn) reverse-repeat while busy.
                .scaleEffect(busy && pulsing ? 1.14 : 1)
                .animation(busy ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true)
                                 : .default, value: pulsing)
                .onAppear { pulsing = true }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text("Status").font(.poppins(14, weight: .medium)) // labelLarge
                            .foregroundStyle(statusColor)
                        if isActive && !isError {
                            Circle().fill(OTSTColor.primary).frame(width: 8, height: 8)
                        }
                    }
                    Text(statusText).font(.poppins(16, weight: .semibold)) // titleMedium
                    if let subtitle {
                        Text(subtitle).font(.poppins(12))
                            .foregroundStyle(OTSTColor.onSurfaceVariant)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isActive {
                    Button(action: onLeave) { // FilledTonalButton radius 14
                        HStack(spacing: 6) {
                            if !isError {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                    .font(.system(size: 18))
                            }
                            Text(isError ? "Dismiss" : isHostRole ? "End" : "Leave")
                                .font(.poppins(14, weight: .semibold))
                        }
                        .foregroundStyle(OTSTColor.onSecondaryContainer)
                        .padding(.horizontal, 16).frame(height: 40)
                        .background(OTSTColor.secondaryContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !people.isEmpty && !isError {
                OTSTAvatarStack(names: people, hostIndex: hostIndex)
            }
            switch state {
            case .hosting(let h):
                OTSTLanSessionLinkCard(
                    link: h.joinLink, localAddressHint: h.localAddressHint, port: h.port,
                    onCopy: { onCopy(h.joinLink) }, onShare: { onShare(h.joinLink) })
            case .hostingOnline(let h):
                OTSTOnlineCodeCard(
                    code: h.code, onCopy: { onCopy(h.code) },
                    onShare: { onShare("Join my OpenTune session with the code \(h.code)") })
            case .error(let message, _):
                Text(message)
                    .font(.poppins(14)) // bodyMedium
                    .foregroundStyle(OTSTColor.onErrorContainer)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(OTSTColor.errorContainer.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            default:
                EmptyView()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: isActive && !isError
                    ? [OTSTColor.primary.opacity(0.14), OTSTColor.surfaceContainerLow]
                    : isError
                        ? [OTSTColor.error.opacity(0.14), OTSTColor.surfaceContainerLow]
                        : [OTSTColor.surfaceContainerLow, OTSTColor.surfaceContainerLow],
                startPoint: .leading, endPoint: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

// ── Invitation: LAN (QR + link) ───────────────────────────────────────────────
private struct OTSTLanSessionLinkCard: View {
    var link: String; var localAddressHint: String?; var port: Int
    var onCopy: () -> Void; var onShare: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            OTSTQr(link: link)
            Text("Scan with the other phone's camera")
                .font(.poppins(14, weight: .semibold)) // labelLarge
            if let localAddressHint {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "wifi").font(.system(size: 13))
                        Text("\(localAddressHint):\(port)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced)) // labelMedium
                    }
                    .foregroundStyle(OTSTColor.onPrimaryContainer)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(OTSTColor.primaryContainer)
                    .clipShape(Capsule())
                    Text("Session link").font(.poppins(12, weight: .semibold)) // labelMedium
                        .foregroundStyle(OTSTColor.onSurfaceVariant)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Text(link)
                    .font(.system(size: 12, design: .monospaced)) // bodySmall monospace
                    .foregroundStyle(OTSTColor.primary)
                    .lineLimit(2)
                    .padding(.horizontal, 14).padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTSTColor.surface.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            OTSTCopyShareButtons(copyLabel: "Copy link", onCopy: onCopy, onShare: onShare)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(OTSTColor.surfaceContainerHighest.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// ── Invitation: Online (room code) ────────────────────────────────────────────
private struct OTSTOnlineCodeCard: View {
    var code: String; var onCopy: () -> Void; var onShare: () -> Void
    private var chunkedCode: String { // code.chunked(3).joinToString(" ")
        stride(from: 0, to: code.count, by: 3).map { i in
            let start = code.index(code.startIndex, offsetBy: i)
            let end = code.index(start, offsetBy: min(3, code.count - i))
            return String(code[start..<end])
        }.joined(separator: " ")
    }
    var body: some View {
        VStack(spacing: 12) {
            Text("Room code").font(.poppins(12, weight: .semibold)) // labelMedium
                .foregroundStyle(OTSTColor.onSurfaceVariant)
            Text(chunkedCode)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .tracking(6)
                .foregroundStyle(OTSTColor.primary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .onTapGesture { onCopy() }
            Text("Anyone with this code can ask to join.")
                .font(.poppins(12)).foregroundStyle(OTSTColor.onSurfaceVariant)
                .multilineTextAlignment(.center)
            OTSTCopyShareButtons(copyLabel: "Copy code", onCopy: onCopy, onShare: onShare)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(OTSTColor.surfaceContainerHighest.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
private struct OTSTCopyShareButtons: View {
    var copyLabel: String; var onCopy: () -> Void; var onShare: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Button(action: onCopy) {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc").font(.system(size: 16))
                    Text(copyLabel).font(.poppins(14, weight: .semibold))
                }
                .foregroundStyle(OTSTColor.onPrimary)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(OTSTColor.primary)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            Button(action: onShare) { // FilledTonalButton
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16))
                    Text("Share").font(.poppins(14, weight: .semibold))
                }
                .foregroundStyle(OTSTColor.onSecondaryContainer)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(OTSTColor.secondaryContainer)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
    }
}
// The invite as a QR code (always dark on white, so every camera reads it).
// ZXing QRCodeWriter(margin 1, EC level M) -> CoreImage CIQRCodeGenerator (EC M);
// quiet-zone margin differs slightly (CI filter bakes its own), size 184 + pad 12 kept.
private struct OTSTQr: View {
    var link: String
    var body: some View {
        if let image = otstQrImage(link) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .frame(width: 184, height: 184)
                .padding(12)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }
}
private func otstQrImage(_ link: String) -> UIImage? {
    guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
    filter.setValue(Data(link.utf8), forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let output = filter.outputImage else { return nil }
    let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
    guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
    return UIImage(cgImage: cg)
}

// ── Participants ──────────────────────────────────────────────────────────────
private struct OTSTOnlineParticipantsCard: View {
    var participants: [OTSTParticipant]; var hostApprovalEnabled: Bool
    var onApprove: (_ participantId: String, _ approved: Bool) -> Void
    var onKick: (_ participantId: String) -> Void
    var onBan: (_ participantId: String) -> Void
    private var waiting: [OTSTParticipant] { participants.filter { $0.isPending && hostApprovalEnabled } }
    private var inRoom: [OTSTParticipant] { participants.filter { !($0.isPending && hostApprovalEnabled) } }
    var body: some View {
        VStack(spacing: 12) {
            if !waiting.isEmpty {
                OTSTCard {
                    OTSTCardHeader(icon: "lock.fill", title: "Waiting to join",
                                   subtitle: nil, tint: OTSTColor.secondary)
                    ForEach(Array(waiting.enumerated()), id: \.element.id) { index, person in
                        if index != 0 { OTSTDivider() }
                        OTSTParticipantRow(name: person.name, subtitle: "Pending approval",
                                           isHost: false) {
                            HStack(spacing: 8) {
                                OTSTSmallRoundAction(icon: "xmark", description: "Decline",
                                                     tint: OTSTColor.error) {
                                    onApprove(person.id, false)
                                }
                                OTSTSmallRoundAction(icon: "checkmark", description: "Let in",
                                                     tint: OTSTColor.green) {
                                    onApprove(person.id, true)
                                }
                            }
                        }
                    }
                }
            }
            OTSTCard {
                OTSTCardHeader(icon: "list.bullet", title: "Participants",
                               subtitle: "\(inRoom.count) connected", tint: OTSTColor.tertiary)
                ForEach(Array(inRoom.enumerated()), id: \.element.id) { index, person in
                    if index != 0 { OTSTDivider() }
                    OTSTParticipantRow(
                        name: person.name,
                        subtitle: person.isHost ? "Host" : "Guest",
                        isHost: person.isHost) {
                        if !person.isHost {
                            HStack(spacing: 8) {
                                OTSTSmallRoundAction(icon: "person.badge.minus", description: "Kick",
                                                     tint: OTSTColor.onSurfaceVariant) {
                                    onKick(person.id)
                                }
                                OTSTSmallRoundAction(icon: "nosign", description: "Ban",
                                                     tint: OTSTColor.error) {
                                    onBan(person.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
private struct OTSTGuestParticipantsCard: View {
    var participants: [OTSTParticipant]
    var body: some View {
        OTSTCard {
            OTSTCardHeader(icon: "list.bullet", title: "Participants",
                           subtitle: "\(participants.count) connected", tint: OTSTColor.tertiary)
            ForEach(Array(participants.enumerated()), id: \.element.id) { index, person in
                if index != 0 { OTSTDivider() }
                OTSTParticipantRow(name: person.name,
                                   subtitle: person.isHost ? "Host" : "Guest",
                                   isHost: person.isHost)
            }
        }
    }
}
private struct OTSTParticipantRow<Trailing: View>: View {
    var name: String; var subtitle: String; var isHost: Bool
    @ViewBuilder var trailing: Trailing
    init(name: String, subtitle: String, isHost: Bool,
         @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.name = name; self.subtitle = subtitle; self.isHost = isHost
        self.trailing = trailing()
    }
    var body: some View {
        HStack(spacing: 14) {
            OTSTAvatar(name: name, host: isHost)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.poppins(14, weight: .semibold)) // titleSmall
                    .lineLimit(1).truncationMode(.tail)
                Text(subtitle).font(.poppins(12))
                    .foregroundStyle(OTSTColor.onSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }
}
private struct OTSTSmallRoundAction: View {
    var icon: String; var description: String; var tint: Color; var onClick: () -> Void
    var body: some View {
        Image(systemName: icon).font(.system(size: 18)).foregroundStyle(tint)
            .frame(width: 34, height: 34)
            .background(tint.opacity(0.14))
            .clipShape(Circle())
            .contentShape(Circle())
            .onTapGesture { onClick() }
            .accessibilityLabel(description)
    }
}
private struct OTSTAvatar: View {
    var name: String; var host: Bool; var size: CGFloat = 44; var ring: Bool = false
    private var base: Color {
        let palette: [Color] = [
            Color(red: 0x5B / 255, green: 0x8D / 255, blue: 0xEF / 255),
            Color(red: 0xEF / 255, green: 0x6C / 255, blue: 0x5B / 255),
            Color(red: 0x3C / 255, green: 0xB3 / 255, blue: 0x71 / 255),
            Color(red: 0xB4 / 255, green: 0x6C / 255, blue: 0xEF / 255),
            Color(red: 0xE8 / 255, green: 0xA3 / 255, blue: 0x3D / 255),
            Color(red: 0x2F / 255, green: 0xB5 / 255, blue: 0xC7 / 255),
        ]
        if host { return OTSTColor.primary }
        // Kotlin String.hashCode() over UTF-16 units, and 0x7fffffff, % palette.size.
        var hash: Int32 = 0
        for unit in name.utf16 { hash = hash &* 31 &+ Int32(unit) }
        return palette[Int(hash & 0x7fff_ffff) % palette.count]
    }
    var body: some View {
        Text(name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?")
            .font(.poppins(size * 0.4, weight: .bold))
            .foregroundStyle(base)
            .frame(width: size, height: size)
            .background(base.opacity(host ? 0.22 : 0.16))
            .clipShape(Circle())
            .overlay {
                if ring { Circle().stroke(OTSTColor.surfaceContainerLow, lineWidth: 2) }
            }
    }
}
private struct OTSTAvatarStack: View {
    var names: [String]; var hostIndex: Int?; var max: Int = 5
    var body: some View {
        HStack(spacing: -10) {
            ForEach(Array(names.prefix(max).enumerated()), id: \.offset) { index, name in
                OTSTAvatar(name: name, host: index == hostIndex, size: 36, ring: true)
            }
            if names.count > max {
                Text("+\(names.count - max)")
                    .font(.poppins(11, weight: .bold)) // labelSmall
                    .frame(width: 36, height: 36)
                    .background(OTSTColor.surfaceVariant)
                    .clipShape(Circle())
                    .overlay { Circle().stroke(OTSTColor.surfaceContainerLow, lineWidth: 2) }
            }
        }
    }
}

// ── Dialogs ───────────────────────────────────────────────────────────────────
// AlertDialog(shape 28, containerColor surface) -> centred card over dim scrim.
private struct OTSTDialogShell<Content: View>: View {
    var onDismiss: () -> Void
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(24)
                .frame(maxWidth: 420)
                .background(OTSTColor.surface)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, 24)
        }
        .transition(.opacity)
    }
}
private struct OTSTConfirmDialog: View {
    var title: String; var message: String; var confirmText: String
    var onConfirm: () -> Void; var onDismiss: () -> Void
    var body: some View {
        OTSTDialogShell(onDismiss: onDismiss) {
            Text(title).font(.poppins(24, weight: .regular)) // headlineSmall
            Text(message).font(.poppins(14))
                .foregroundStyle(OTSTColor.onSurfaceVariant)
            HStack(spacing: 8) {
                Spacer()
                Button(action: onDismiss) {
                    Text("Dismiss").font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTSTColor.primary)
                        .padding(.horizontal, 12).frame(height: 40)
                }.buttonStyle(.plain)
                Button(action: onConfirm) {
                    Text(confirmText).font(.poppins(14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 40)
                        .background(OTSTColor.error)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
            }
        }
    }
}
private struct OTSTWelcomeDialog: View {
    var onGotIt: (_ dontShowAgain: Bool) -> Void; var onDismiss: () -> Void
    @State private var dontShowAgain = true
    var body: some View {
        OTSTDialogShell(onDismiss: onDismiss) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(LinearGradient(
                            colors: [OTSTColor.tertiary.opacity(0.2), OTSTColor.primary.opacity(0.2)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                    Image(systemName: "flame.fill").font(.system(size: 22))
                        .foregroundStyle(OTSTColor.primary)
                }
                Text("Welcome to OpenTune Music Together")
                    .font(.poppins(24, weight: .semibold)) // headlineSmall
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Music Together lets multiple devices share a live session with a synced queue and playback.")
                        .font(.poppins(14)).foregroundStyle(OTSTColor.onSurfaceVariant)
                    VStack(alignment: .leading, spacing: 14) {
                        OTSTInstructionRow(
                            icon: "flame.fill", accentColor: OTSTColor.primary,
                            title: "Host a session",
                            body: "Tap Start session, then share the session link. Keep OpenTune open in the background while hosting.")
                        OTSTInstructionRow(
                            icon: "link", accentColor: OTSTColor.tertiary,
                            title: "Join from another device",
                            body: "Open the shared link, or enter code and tap Join. Your queue and playback will follow the host.")
                        OTSTInstructionRow(
                            icon: "lock.fill", accentColor: OTSTColor.secondary,
                            title: "Permissions and safety",
                            body: "Hosts can decide whether guests can add songs, control playback, or require approval to join.")
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(OTSTColor.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    OTSTCheckboxRow(checked: dontShowAgain,
                                    onCheckedChange: { dontShowAgain = $0 },
                                    label: "Don't show this again")
                }
            }
            .frame(maxHeight: 440)
            HStack {
                Spacer()
                Button { onGotIt(dontShowAgain) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.system(size: 18))
                        Text("Got it").font(.poppins(14, weight: .semibold))
                    }
                    .foregroundStyle(OTSTColor.onPrimary)
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(OTSTColor.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
            }
        }
    }
}
private struct OTSTInstructionRow: View {
    var icon: String; var accentColor: Color; var title: String
    // Named `body` in Kotlin; SwiftUI reserves it, so text is `bodyText` via init below.
    init(icon: String, accentColor: Color, title: String, body: String) {
        self.icon = icon; self.accentColor = accentColor; self.title = title; self.bodyText = body
    }
    var bodyText: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(accentColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: icon).font(.system(size: 20)).foregroundStyle(accentColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(14, weight: .semibold)) // titleSmall
                Text(bodyText).font(.poppins(12))
                    .foregroundStyle(OTSTColor.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
// ui/component/Dialog.kt TextFieldDialog as used here: title, placeholder, initial value,
// singleLine/maxLines, isInputValid, Cancel / OK (android.R.string), autofocus after 300ms.
private struct OTSTTextFieldDialog: View {
    var title: String; var placeholder: String; var initialText: String = ""
    var singleLine: Bool = true; var maxLines: Int = 1
    var isInputValid: (String) -> Bool
    var onDone: (String) -> Void; var onDismiss: () -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    init(title: String, placeholder: String, initialText: String = "",
         singleLine: Bool = true, maxLines: Int = 1,
         isInputValid: @escaping (String) -> Bool,
         onDone: @escaping (String) -> Void, onDismiss: @escaping () -> Void) {
        self.title = title; self.placeholder = placeholder; self.initialText = initialText
        self.singleLine = singleLine; self.maxLines = maxLines
        self.isInputValid = isInputValid; self.onDone = onDone; self.onDismiss = onDismiss
        _text = State(initialValue: initialText)
    }
    var body: some View {
        OTSTDialogShell(onDismiss: onDismiss) {
            Text(title).font(.poppins(24, weight: .regular))
            TextField(placeholder, text: $text, axis: singleLine ? .horizontal : .vertical)
                .font(.poppins(16))
                .foregroundStyle(OTSTColor.onSurface)
                .tint(OTSTColor.primary)
                .lineLimit(singleLine ? 1 : maxLines)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(OTSTColor.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .onSubmit { if singleLine && isInputValid(text) { onDone(text); onDismiss() } }
            HStack(spacing: 8) {
                Spacer()
                Button(action: onDismiss) {
                    Text("Cancel").font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTSTColor.primary)
                        .padding(.horizontal, 12).frame(height: 40)
                }.buttonStyle(.plain)
                Button {
                    onDone(text); onDismiss()
                } label: {
                    Text("OK").font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTSTColor.primary
                            .opacity(isInputValid(text) ? 1 : 0.38))
                        .padding(.horizontal, 12).frame(height: 40)
                }
                .buttonStyle(.plain)
                .disabled(!isInputValid(text))
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 300_000_000) // Dialog.kt autoFocus delay(300)
            focused = true
        }
    }
}

// ── Shared row primitives ─────────────────────────────────────────────────────
private struct OTSTDivider: View { // HorizontalDivider start 76, end 18, 0.5, outlineVariant 30%
    var body: some View {
        Rectangle().fill(OTSTColor.outlineVariant.opacity(0.3))
            .frame(height: 0.5)
            .padding(.leading, 76).padding(.trailing, 18)
    }
}
private struct OTSTSettingsItemRow: View {
    var icon: String; var title: String; var subtitle: String
    var subtitleMaxLines: Int = 1; var tint: Color? = nil // nil = Color.Unspecified -> primary
    var onClick: (() -> Void)? = nil
    private var accent: Color { tint ?? OTSTColor.primary }
    var body: some View {
        if let onClick {
            Button(action: onClick) { row }.buttonStyle(OTSTPressAlphaStyle())
        } else {
            row
        }
    }
    private var row: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(accent.opacity(0.1))
                    .frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 22))
                    .foregroundStyle(accent.opacity(0.9))
            }
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(14, weight: .semibold)) // titleSmall
                    .lineLimit(1).truncationMode(.tail)
                Text(subtitle).font(.poppins(14)) // bodyMedium
                    .foregroundStyle(OTSTColor.onSurfaceVariant)
                    .lineLimit(subtitleMaxLines).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if onClick != nil {
                Spacer().frame(width: 8)
                Image(systemName: "chevron.right").font(.system(size: 20))
                    .foregroundStyle(OTSTColor.onSurfaceVariant.opacity(0.5))
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
    }
}
// A tappable row whose label is the accent colour; shows a spinner while loading.
private struct OTSTActionRow: View {
    var icon: String; var text: String; var loading: Bool = false; var onClick: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(OTSTColor.primary.opacity(0.1))
                    .frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 22))
                    .foregroundStyle(OTSTColor.primary.opacity(0.9))
            }
            Spacer().frame(width: 16)
            Text(text).font(.poppins(14, weight: .semibold))
                .foregroundStyle(OTSTColor.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if loading {
                ProgressView().controlSize(.small).tint(OTSTColor.primary)
                    .frame(width: 20, height: 20)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .onTapGesture { if !loading { onClick() } }
    }
}
private struct OTSTToggleRow: View {
    var icon: String; var title: String; var checked: Bool
    var onCheckedChange: (Bool) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(OTSTColor.primary.opacity(0.1))
                    .frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 22))
                    .foregroundStyle(OTSTColor.primary.opacity(0.9))
            }
            Spacer().frame(width: 16)
            Text(title).font(.poppins(14, weight: .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            // M3 Switch thumb check/close icon: iOS Toggle has no thumb content (limit).
            Toggle("", isOn: Binding(get: { checked }, set: { onCheckedChange($0) }))
                .labelsHidden()
                .tint(OTSTColor.primary)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .onTapGesture { onCheckedChange(!checked) }
    }
}
private struct OTSTCheckboxRow: View {
    var checked: Bool; var onCheckedChange: (Bool) -> Void; var label: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 22))
                .foregroundStyle(checked ? OTSTColor.primary : OTSTColor.onSurfaceVariant)
            Text(label).font(.poppins(14)).foregroundStyle(OTSTColor.onSurface) // bodyMedium
            Spacer()
        }
        .padding(.horizontal, 4).padding(.vertical, 2)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture { onCheckedChange(!checked) }
    }
}
// PalettePickerScreen.kt (1704 lines) — Batch 8C part 1b, literal dp->pt port.
// Parent adds imports: SwiftUI, Foundation, UniformTypeIdentifiers (UTType, fileImporter).
// Uses OTTheme + Font.poppins(size,weight:) from App/Theme.swift. All types OTSTB-prefixed.
// Pref: CustomThemeColorKey = "customThemeColor", default ThemePalettes.Default.id ("default").
// Material3 type scale -> pt: titleLarge 22, titleSmall 14, labelLarge 14, labelMedium 12, labelSmall 11.
// FastOutSlowInEasing tween -> .easeInOut same duration; Toast -> injected closure or in-screen toast pill.

extension Color {
    /// Kotlin Color(0xAARRGGBB).
    init(otstbArgb hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: Double((hex >> 24) & 0xFF) / 255
        )
    }

    /// androidx.compose.ui.graphics.Color.luminance().
    var otstbLuminance: Double {
        let c = resolve(in: EnvironmentValues())
        func linearize(_ v: Float) -> Double {
            let d = Double(v)
            return d <= 0.03928 ? d / 12.92 : pow((d + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(c.red) + 0.7152 * linearize(c.green) + 0.0722 * linearize(c.blue)
    }

    /// Kotlin private fun Color.toHexString(): "#%02X%02X%02X", channels truncated.
    var otstbHexString: String {
        let c = resolve(in: EnvironmentValues())
        return String(format: "#%02X%02X%02X", UInt32(c.red * 255), UInt32(c.green * 255), UInt32(c.blue * 255))
    }

    /// Kotlin Color.toArgb() for ThemeSeedPaletteCodec "#%08X".
    var otstbArgb: UInt32 {
        let c = resolve(in: EnvironmentValues())
        func byte(_ v: Float) -> UInt32 { UInt32(max(0, min(255, Int((v * 255).rounded())))) }
        return (byte(c.opacity) << 24) | (byte(c.red) << 16) | (byte(c.green) << 8) | byte(c.blue)
    }
}

/// Kotlin: data class ThemePalette(id, nameResId, primary, secondary, tertiary, neutral,
/// onPrimary = if (primary.luminance() > 0.5f) Color.Black else Color.White).
/// name = resolved R.string value (values/strings.xml + opentune_strings.xml); nameKey = resource name.
struct OTSTBThemePalette: Identifiable, Equatable {
    var id: String
    var name: String
    var nameKey: String
    var primary: Color
    var secondary: Color
    var tertiary: Color
    var neutral: Color
    var onPrimaryOverride: Color? = nil

    var onPrimary: Color {
        onPrimaryOverride ?? (primary.otstbLuminance > 0.5 ? Color.black : Color.white)
    }

    init(id: String, name: String, nameKey: String, primary: Color, secondary: Color, tertiary: Color, neutral: Color, onPrimary: Color? = nil) {
        self.id = id
        self.name = name
        self.nameKey = nameKey
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
        self.neutral = neutral
        self.onPrimaryOverride = onPrimary
    }

    init(id: String, name: String, nameKey: String, primaryHex: UInt32, secondaryHex: UInt32, tertiaryHex: UInt32, neutralHex: UInt32) {
        self.init(
            id: id, name: name, nameKey: nameKey,
            primary: Color(otstbArgb: primaryHex),
            secondary: Color(otstbArgb: secondaryHex),
            tertiary: Color(otstbArgb: tertiaryHex),
            neutral: Color(otstbArgb: neutralHex)
        )
    }
}

/// Kotlin: object ThemePalettes. Declaration order preserved (group comments as in source);
/// allPalettes order below is the Kotlin listOf order verbatim (Default, Rustle, Modern, ...).
enum OTSTBThemePalettes {
    // ===== Classic & Default =====
    static let defaultPalette = OTSTBThemePalette(id: "default", name: "Default", nameKey: "palette_default", primaryHex: 0xFFED5564, secondaryHex: 0xFFED5564, tertiaryHex: 0xFFED5564, neutralHex: 0xFFED5564) // Default
    static let oceanBlue = OTSTBThemePalette(id: "ocean_blue", name: "Ocean Blue", nameKey: "palette_ocean_blue", primaryHex: 0xFF4A90D9, secondaryHex: 0xFF4A90D9, tertiaryHex: 0xFF4A90D9, neutralHex: 0xFF4A90D9) // OceanBlue
    static let arcticBlue = OTSTBThemePalette(id: "arctic_blue", name: "Arctic", nameKey: "palette_arctic_blue", primaryHex: 0xFF00BFFF, secondaryHex: 0xFF00BFFF, tertiaryHex: 0xFF00BFFF, neutralHex: 0xFF00BFFF) // ArcticBlue
    static let midnightNavy = OTSTBThemePalette(id: "midnight_navy", name: "Midnight", nameKey: "palette_midnight_navy", primaryHex: 0xFF2C3E50, secondaryHex: 0xFF2C3E50, tertiaryHex: 0xFF2C3E50, neutralHex: 0xFF2C3E50) // MidnightNavy
    static let skyBlue = OTSTBThemePalette(id: "sky_blue", name: "Sky Blue", nameKey: "palette_sky_blue", primaryHex: 0xFF87CEEB, secondaryHex: 0xFF87CEEB, tertiaryHex: 0xFF87CEEB, neutralHex: 0xFF87CEEB) // SkyBlue
    static let cobaltBlue = OTSTBThemePalette(id: "cobalt_blue", name: "Cobalt", nameKey: "palette_cobalt_blue", primaryHex: 0xFF0047AB, secondaryHex: 0xFF0047AB, tertiaryHex: 0xFF0047AB, neutralHex: 0xFF0047AB) // CobaltBlue
    static let electricBlue = OTSTBThemePalette(id: "electric_blue", name: "Electric", nameKey: "palette_electric_blue", primaryHex: 0xFF7DF9FF, secondaryHex: 0xFF7DF9FF, tertiaryHex: 0xFF7DF9FF, neutralHex: 0xFF7DF9FF) // ElectricBlue
    static let emeraldGreen = OTSTBThemePalette(id: "emerald_green", name: "Emerald", nameKey: "palette_emerald_green", primaryHex: 0xFF2ECC71, secondaryHex: 0xFF2ECC71, tertiaryHex: 0xFF2ECC71, neutralHex: 0xFF2ECC71) // EmeraldGreen
    static let tealWave = OTSTBThemePalette(id: "teal_wave", name: "Teal Wave", nameKey: "palette_teal_wave", primaryHex: 0xFF1ABC9C, secondaryHex: 0xFF1ABC9C, tertiaryHex: 0xFF1ABC9C, neutralHex: 0xFF1ABC9C) // TealWave
    static let forestGreen = OTSTBThemePalette(id: "forest_green", name: "Forest", nameKey: "palette_forest_green", primaryHex: 0xFF228B22, secondaryHex: 0xFF228B22, tertiaryHex: 0xFF228B22, neutralHex: 0xFF228B22) // ForestGreen
    static let spotifyGreen = OTSTBThemePalette(id: "spotify_green", name: "Spotify", nameKey: "palette_spotify_green", primaryHex: 0xFF1DB954, secondaryHex: 0xFF1DB954, tertiaryHex: 0xFF1DB954, neutralHex: 0xFF1DB954) // SpotifyGreen
    static let mintFresh = OTSTBThemePalette(id: "mint_fresh", name: "Mint", nameKey: "palette_mint_fresh", primaryHex: 0xFF98FF98, secondaryHex: 0xFF98FF98, tertiaryHex: 0xFF98FF98, neutralHex: 0xFF98FF98) // MintFresh
    static let oliveGarden = OTSTBThemePalette(id: "olive_garden", name: "Olive", nameKey: "palette_olive_garden", primaryHex: 0xFF808000, secondaryHex: 0xFF808000, tertiaryHex: 0xFF808000, neutralHex: 0xFF808000) // OliveGarden
    static let sageGreen = OTSTBThemePalette(id: "sage_green", name: "Sage", nameKey: "palette_sage_green", primaryHex: 0xFF9CAF88, secondaryHex: 0xFF9CAF88, tertiaryHex: 0xFF9CAF88, neutralHex: 0xFF9CAF88) // SageGreen
    static let sunsetOrange = OTSTBThemePalette(id: "sunset_orange", name: "Sunset", nameKey: "palette_sunset_orange", primaryHex: 0xFFE67E22, secondaryHex: 0xFFE67E22, tertiaryHex: 0xFFE67E22, neutralHex: 0xFFE67E22) // SunsetOrange
    static let goldenHour = OTSTBThemePalette(id: "golden_hour", name: "Golden", nameKey: "palette_golden_hour", primaryHex: 0xFFF39C12, secondaryHex: 0xFFF39C12, tertiaryHex: 0xFFF39C12, neutralHex: 0xFFF39C12) // GoldenHour
    static let warmAmber = OTSTBThemePalette(id: "warm_amber", name: "Amber", nameKey: "palette_warm_amber", primaryHex: 0xFFFFBF00, secondaryHex: 0xFFFFBF00, tertiaryHex: 0xFFFFBF00, neutralHex: 0xFFFFBF00) // WarmAmber
    static let tangerineBlast = OTSTBThemePalette(id: "tangerine_blast", name: "Tangerine", nameKey: "palette_tangerine_blast", primaryHex: 0xFFFF9800, secondaryHex: 0xFFFF9800, tertiaryHex: 0xFFFF9800, neutralHex: 0xFFFF9800) // TangerineBlast
    static let peach = OTSTBThemePalette(id: "peach", name: "Peach", nameKey: "palette_peach", primaryHex: 0xFFFFDAB9, secondaryHex: 0xFFFFDAB9, tertiaryHex: 0xFFFFDAB9, neutralHex: 0xFFFFDAB9) // Peach
    static let mango = OTSTBThemePalette(id: "mango", name: "Mango", nameKey: "palette_mango", primaryHex: 0xFFFF8243, secondaryHex: 0xFFFF8243, tertiaryHex: 0xFFFF8243, neutralHex: 0xFFFF8243) // Mango
    static let royalPurple = OTSTBThemePalette(id: "royal_purple", name: "Royal Purple", nameKey: "palette_royal_purple", primaryHex: 0xFF9B59B6, secondaryHex: 0xFF9B59B6, tertiaryHex: 0xFF9B59B6, neutralHex: 0xFF9B59B6) // RoyalPurple
    static let lavenderDream = OTSTBThemePalette(id: "lavender_dream", name: "Lavender", nameKey: "palette_lavender_dream", primaryHex: 0xFFB39DDB, secondaryHex: 0xFFB39DDB, tertiaryHex: 0xFFB39DDB, neutralHex: 0xFFB39DDB) // LavenderDream
    static let grapePurple = OTSTBThemePalette(id: "grape_purple", name: "Grape", nameKey: "palette_grape_purple", primaryHex: 0xFF6B5B95, secondaryHex: 0xFF6B5B95, tertiaryHex: 0xFF6B5B95, neutralHex: 0xFF6B5B95) // GrapePurple
    static let violet = OTSTBThemePalette(id: "violet", name: "Violet", nameKey: "palette_violet", primaryHex: 0xFFEE82EE, secondaryHex: 0xFFEE82EE, tertiaryHex: 0xFFEE82EE, neutralHex: 0xFFEE82EE) // Violet
    static let amethyst = OTSTBThemePalette(id: "amethyst", name: "Amethyst", nameKey: "palette_amethyst", primaryHex: 0xFF9966CC, secondaryHex: 0xFF9966CC, tertiaryHex: 0xFF9966CC, neutralHex: 0xFF9966CC) // Amethyst
    static let ultraViolet = OTSTBThemePalette(id: "ultra_violet", name: "Ultra Violet", nameKey: "palette_ultra_violet", primaryHex: 0xFF645394, secondaryHex: 0xFF645394, tertiaryHex: 0xFF645394, neutralHex: 0xFF645394) // UltraViolet
    static let cherryBlossom = OTSTBThemePalette(id: "cherry_blossom", name: "Sakura", nameKey: "palette_cherry_blossom", primaryHex: 0xFFFFB7C5, secondaryHex: 0xFFFFB7C5, tertiaryHex: 0xFFFFB7C5, neutralHex: 0xFFFFB7C5) // CherryBlossom
    static let roseQuartz = OTSTBThemePalette(id: "rose_quartz", name: "Rose Quartz", nameKey: "palette_rose_quartz", primaryHex: 0xFFF7CAC9, secondaryHex: 0xFFF7CAC9, tertiaryHex: 0xFFF7CAC9, neutralHex: 0xFFF7CAC9) // RoseQuartz
    static let magentaPop = OTSTBThemePalette(id: "magenta_pop", name: "Magenta", nameKey: "palette_magenta_pop", primaryHex: 0xFFFF00FF, secondaryHex: 0xFFFF00FF, tertiaryHex: 0xFFFF00FF, neutralHex: 0xFFFF00FF) // MagentaPop
    static let hotPink = OTSTBThemePalette(id: "hot_pink", name: "Hot Pink", nameKey: "palette_hot_pink", primaryHex: 0xFFFF69B4, secondaryHex: 0xFFFF69B4, tertiaryHex: 0xFFFF69B4, neutralHex: 0xFFFF69B4) // HotPink
    static let blush = OTSTBThemePalette(id: "blush", name: "Blush", nameKey: "palette_blush", primaryHex: 0xFFDE5D83, secondaryHex: 0xFFDE5D83, tertiaryHex: 0xFFDE5D83, neutralHex: 0xFFDE5D83) // Blush
    static let coral = OTSTBThemePalette(id: "coral", name: "Coral", nameKey: "palette_coral", primaryHex: 0xFFFF7F50, secondaryHex: 0xFFFF7F50, tertiaryHex: 0xFFFF7F50, neutralHex: 0xFFFF7F50) // Coral
    static let bubblegum = OTSTBThemePalette(id: "bubblegum", name: "Bubblegum", nameKey: "palette_bubblegum", primaryHex: 0xFFFFC1CC, secondaryHex: 0xFFFFC1CC, tertiaryHex: 0xFFFFC1CC, neutralHex: 0xFFFFC1CC) // Bubblegum
    static let crimsonRed = OTSTBThemePalette(id: "crimson_red", name: "Crimson", nameKey: "palette_crimson_red", primaryHex: 0xFFDC143C, secondaryHex: 0xFFDC143C, tertiaryHex: 0xFFDC143C, neutralHex: 0xFFDC143C) // CrimsonRed
    static let youTubeRed = OTSTBThemePalette(id: "youtube_red", name: "YouTube", nameKey: "palette_youtube_red", primaryHex: 0xFFFF0000, secondaryHex: 0xFFFF0000, tertiaryHex: 0xFFFF0000, neutralHex: 0xFFFF0000) // YouTubeRed
    static let wineRed = OTSTBThemePalette(id: "wine_red", name: "Wine", nameKey: "palette_wine_red", primaryHex: 0xFF722F37, secondaryHex: 0xFF722F37, tertiaryHex: 0xFF722F37, neutralHex: 0xFF722F37) // WineRed
    static let rubyRed = OTSTBThemePalette(id: "ruby_red", name: "Ruby", nameKey: "palette_ruby_red", primaryHex: 0xFFE0115F, secondaryHex: 0xFFE0115F, tertiaryHex: 0xFFE0115F, neutralHex: 0xFFE0115F) // RubyRed
    static let scarlet = OTSTBThemePalette(id: "scarlet", name: "Scarlet", nameKey: "palette_scarlet", primaryHex: 0xFFFF2400, secondaryHex: 0xFFFF2400, tertiaryHex: 0xFFFF2400, neutralHex: 0xFFFF2400) // Scarlet
    static let charcoal = OTSTBThemePalette(id: "charcoal", name: "Charcoal", nameKey: "palette_charcoal", primaryHex: 0xFF36454F, secondaryHex: 0xFF36454F, tertiaryHex: 0xFF36454F, neutralHex: 0xFF36454F) // Charcoal
    static let silver = OTSTBThemePalette(id: "silver", name: "Silver", nameKey: "palette_silver", primaryHex: 0xFFC0C0C0, secondaryHex: 0xFFC0C0C0, tertiaryHex: 0xFFC0C0C0, neutralHex: 0xFFC0C0C0) // Silver
    static let slate = OTSTBThemePalette(id: "slate", name: "Slate", nameKey: "palette_slate", primaryHex: 0xFF708090, secondaryHex: 0xFF708090, tertiaryHex: 0xFF708090, neutralHex: 0xFF708090) // Slate
    static let graphite = OTSTBThemePalette(id: "graphite", name: "Graphite", nameKey: "palette_graphite", primaryHex: 0xFF474747, secondaryHex: 0xFF474747, tertiaryHex: 0xFF474747, neutralHex: 0xFF474747) // Graphite
    static let terracotta = OTSTBThemePalette(id: "terracotta", name: "Terracotta", nameKey: "palette_terracotta", primaryHex: 0xFFE2725B, secondaryHex: 0xFFE2725B, tertiaryHex: 0xFFE2725B, neutralHex: 0xFFE2725B) // Terracotta
    static let coffee = OTSTBThemePalette(id: "coffee", name: "Coffee", nameKey: "palette_coffee", primaryHex: 0xFF6F4E37, secondaryHex: 0xFF6F4E37, tertiaryHex: 0xFF6F4E37, neutralHex: 0xFF6F4E37) // Coffee
    static let mocha = OTSTBThemePalette(id: "mocha", name: "Mocha", nameKey: "palette_mocha", primaryHex: 0xFF967969, secondaryHex: 0xFF967969, tertiaryHex: 0xFF967969, neutralHex: 0xFF967969) // Mocha
    static let sand = OTSTBThemePalette(id: "sand", name: "Sand", nameKey: "palette_sand", primaryHex: 0xFFC2B280, secondaryHex: 0xFFC2B280, tertiaryHex: 0xFFC2B280, neutralHex: 0xFFC2B280) // Sand
    static let clay = OTSTBThemePalette(id: "clay", name: "Clay", nameKey: "palette_clay", primaryHex: 0xFFB66A50, secondaryHex: 0xFFB66A50, tertiaryHex: 0xFFB66A50, neutralHex: 0xFFB66A50) // Clay
    static let pastelPink = OTSTBThemePalette(id: "pastel_pink", name: "Pastel Pink", nameKey: "palette_pastel_pink", primaryHex: 0xFFFFD1DC, secondaryHex: 0xFFFFD1DC, tertiaryHex: 0xFFFFD1DC, neutralHex: 0xFFFFD1DC) // PastelPink
    static let pastelBlue = OTSTBThemePalette(id: "pastel_blue", name: "Pastel Blue", nameKey: "palette_pastel_blue", primaryHex: 0xFFAEC6CF, secondaryHex: 0xFFAEC6CF, tertiaryHex: 0xFFAEC6CF, neutralHex: 0xFFAEC6CF) // PastelBlue
    static let pastelGreen = OTSTBThemePalette(id: "pastel_green", name: "Pastel Green", nameKey: "palette_pastel_green", primaryHex: 0xFF77DD77, secondaryHex: 0xFF77DD77, tertiaryHex: 0xFF77DD77, neutralHex: 0xFF77DD77) // PastelGreen
    static let pastelYellow = OTSTBThemePalette(id: "pastel_yellow", name: "Pastel Yellow", nameKey: "palette_pastel_yellow", primaryHex: 0xFFFDFD96, secondaryHex: 0xFFFDFD96, tertiaryHex: 0xFFFDFD96, neutralHex: 0xFFFDFD96) // PastelYellow
    static let pastelPurple = OTSTBThemePalette(id: "pastel_purple", name: "Pastel Purple", nameKey: "palette_pastel_purple", primaryHex: 0xFFB19CD9, secondaryHex: 0xFFB19CD9, tertiaryHex: 0xFFB19CD9, neutralHex: 0xFFB19CD9) // PastelPurple
    static let neonGreen = OTSTBThemePalette(id: "neon_green", name: "Neon Green", nameKey: "palette_neon_green", primaryHex: 0xFF39FF14, secondaryHex: 0xFF39FF14, tertiaryHex: 0xFF39FF14, neutralHex: 0xFF39FF14) // NeonGreen
    static let neonPink = OTSTBThemePalette(id: "neon_pink", name: "Neon Pink", nameKey: "palette_neon_pink", primaryHex: 0xFFFF10F0, secondaryHex: 0xFFFF10F0, tertiaryHex: 0xFFFF10F0, neutralHex: 0xFFFF10F0) // NeonPink
    static let neonBlue = OTSTBThemePalette(id: "neon_blue", name: "Neon Blue", nameKey: "palette_neon_blue", primaryHex: 0xFF00F5FF, secondaryHex: 0xFF00F5FF, tertiaryHex: 0xFF00F5FF, neutralHex: 0xFF00F5FF) // NeonBlue
    static let neonOrange = OTSTBThemePalette(id: "neon_orange", name: "Neon Orange", nameKey: "palette_neon_orange", primaryHex: 0xFFFF5F1F, secondaryHex: 0xFFFF5F1F, tertiaryHex: 0xFFFF5F1F, neutralHex: 0xFFFF5F1F) // NeonOrange
    static let cyberpunk = OTSTBThemePalette(id: "cyberpunk", name: "Cyberpunk", nameKey: "palette_cyberpunk", primaryHex: 0xFFFF00FF, secondaryHex: 0xFFFF00FF, tertiaryHex: 0xFFFF00FF, neutralHex: 0xFFFF00FF) // Cyberpunk
    static let synthwave = OTSTBThemePalette(id: "synthwave", name: "Synthwave", nameKey: "palette_synthwave", primaryHex: 0xFFFF6EC7, secondaryHex: 0xFFFF6EC7, tertiaryHex: 0xFFFF6EC7, neutralHex: 0xFFFF6EC7) // Synthwave
    static let ocean = OTSTBThemePalette(id: "ocean", name: "Ocean", nameKey: "palette_ocean", primaryHex: 0xFF006994, secondaryHex: 0xFF006994, tertiaryHex: 0xFF006994, neutralHex: 0xFF006994) // Ocean
    static let forest = OTSTBThemePalette(id: "forest", name: "Deep Forest", nameKey: "palette_forest", primaryHex: 0xFF0B3D0B, secondaryHex: 0xFF0B3D0B, tertiaryHex: 0xFF0B3D0B, neutralHex: 0xFF0B3D0B) // Forest
    static let autumn = OTSTBThemePalette(id: "autumn", name: "Autumn", nameKey: "palette_autumn", primaryHex: 0xFFD2691E, secondaryHex: 0xFFD2691E, tertiaryHex: 0xFFD2691E, neutralHex: 0xFFD2691E) // Autumn
    static let winter = OTSTBThemePalette(id: "winter", name: "Winter", nameKey: "palette_winter", primaryHex: 0xFFADD8E6, secondaryHex: 0xFFADD8E6, tertiaryHex: 0xFFADD8E6, neutralHex: 0xFFADD8E6) // Winter
    static let spring = OTSTBThemePalette(id: "spring", name: "Spring", nameKey: "palette_spring", primaryHex: 0xFF98FB98, secondaryHex: 0xFF98FB98, tertiaryHex: 0xFF98FB98, neutralHex: 0xFF98FB98) // Spring
    static let summer = OTSTBThemePalette(id: "summer", name: "Summer", nameKey: "palette_summer", primaryHex: 0xFFFFD700, secondaryHex: 0xFFFFD700, tertiaryHex: 0xFFFFD700, neutralHex: 0xFFFFD700) // Summer
    static let twilight = OTSTBThemePalette(id: "twilight", name: "Twilight", nameKey: "palette_twilight", primaryHex: 0xFF4B0082, secondaryHex: 0xFF4B0082, tertiaryHex: 0xFF4B0082, neutralHex: 0xFF4B0082) // Twilight
    static let aurora = OTSTBThemePalette(id: "aurora", name: "Aurora", nameKey: "palette_aurora", primaryHex: 0xFF00FF7F, secondaryHex: 0xFF00FF7F, tertiaryHex: 0xFF00FF7F, neutralHex: 0xFF00FF7F) // Aurora
    static let candy = OTSTBThemePalette(id: "candy", name: "Candy", nameKey: "palette_candy", primaryHex: 0xFFFF69B4, secondaryHex: 0xFFFF69B4, tertiaryHex: 0xFFFF69B4, neutralHex: 0xFFFF69B4) // Candy
    static let rainbow = OTSTBThemePalette(id: "rainbow", name: "Rainbow", nameKey: "palette_rainbow", primaryHex: 0xFFFF0000, secondaryHex: 0xFFFF0000, tertiaryHex: 0xFFFF0000, neutralHex: 0xFFFF0000) // Rainbow
    static let tokyoNight = OTSTBThemePalette(id: "tokyo_night", name: "Tokyo Night", nameKey: "palette_tokyo_night", primaryHex: 0xFF7AA2F7, secondaryHex: 0xFFBB9AF7, tertiaryHex: 0xFF7DCFFF, neutralHex: 0xFF1A1B26) // TokyoNight
    static let dracula = OTSTBThemePalette(id: "dracula", name: "Dracula", nameKey: "palette_dracula", primaryHex: 0xFFBD93F9, secondaryHex: 0xFFFF79C6, tertiaryHex: 0xFF8BE9FD, neutralHex: 0xFF282A36) // Dracula
    static let nordicFrost = OTSTBThemePalette(id: "nordic_frost", name: "Nordic Frost", nameKey: "palette_nordic_frost", primaryHex: 0xFF88C0D0, secondaryHex: 0xFF81A1C1, tertiaryHex: 0xFF5E81AC, neutralHex: 0xFF2E3440) // NordicFrost
    static let matchaLatte = OTSTBThemePalette(id: "matcha_latte", name: "Matcha", nameKey: "palette_matcha_latte", primaryHex: 0xFF8FBC8F, secondaryHex: 0xFFA9DFBF, tertiaryHex: 0xFFD4EFDF, neutralHex: 0xFF2C3E2C) // MatchaLatte
    static let caramelGold = OTSTBThemePalette(id: "caramel_gold", name: "Caramel Gold", nameKey: "palette_caramel_gold", primaryHex: 0xFFD4AF37, secondaryHex: 0xFFC68B59, tertiaryHex: 0xFFE5C158, neutralHex: 0xFF3D2E1E) // CaramelGold
    static let amoledCrimson = OTSTBThemePalette(id: "amoled_crimson", name: "AMOLED Crimson", nameKey: "palette_amoled_crimson", primaryHex: 0xFFE50914, secondaryHex: 0xFFFF3344, tertiaryHex: 0xFFFF6B7A, neutralHex: 0xFF111111) // AmoledCrimson
    static let deepSpace = OTSTBThemePalette(id: "deep_space", name: "Deep Space", nameKey: "palette_deep_space", primaryHex: 0xFF6366F1, secondaryHex: 0xFF8B5CF6, tertiaryHex: 0xFFA855F7, neutralHex: 0xFF0F172A) // DeepSpace
    static let retroSynth80s = OTSTBThemePalette(id: "retro_synth", name: "Retro 80s", nameKey: "palette_retro_synth", primaryHex: 0xFFFF007F, secondaryHex: 0xFF00F0FF, tertiaryHex: 0xFFFFE600, neutralHex: 0xFF18002E) // RetroSynth80s
    static let rustleLiquidGlass = OTSTBThemePalette(id: "rustle_liquid_glass", name: "Rustle Liquid Glass", nameKey: "palette_rustle_liquid", primaryHex: 0xFFFA2D48, secondaryHex: 0xFFFF4760, tertiaryHex: 0xFFFF8A9B, neutralHex: 0xFF1A1113) // RustleLiquidGlass
    static let rustleBlack = OTSTBThemePalette(id: "rustle_black", name: "Rustle Black", nameKey: "palette_rustle_black", primaryHex: 0xFFFA2D48, secondaryHex: 0xFFFF4760, tertiaryHex: 0xFFD9233D, neutralHex: 0xFF000000) // RustleBlack

    static let allPalettes: [OTSTBThemePalette] = [
        defaultPalette,
        rustleLiquidGlass,
        rustleBlack,
        tokyoNight,
        dracula,
        nordicFrost,
        matchaLatte,
        caramelGold,
        amoledCrimson,
        deepSpace,
        retroSynth80s,
        oceanBlue,
        arcticBlue,
        midnightNavy,
        skyBlue,
        cobaltBlue,
        electricBlue,
        emeraldGreen,
        tealWave,
        forestGreen,
        spotifyGreen,
        mintFresh,
        oliveGarden,
        sageGreen,
        sunsetOrange,
        goldenHour,
        warmAmber,
        tangerineBlast,
        peach,
        mango,
        royalPurple,
        lavenderDream,
        grapePurple,
        violet,
        amethyst,
        ultraViolet,
        cherryBlossom,
        roseQuartz,
        magentaPop,
        hotPink,
        blush,
        coral,
        bubblegum,
        crimsonRed,
        youTubeRed,
        wineRed,
        rubyRed,
        scarlet,
        charcoal,
        silver,
        slate,
        graphite,
        terracotta,
        coffee,
        mocha,
        sand,
        clay,
        pastelPink,
        pastelBlue,
        pastelGreen,
        pastelYellow,
        pastelPurple,
        neonGreen,
        neonPink,
        neonBlue,
        neonOrange,
        cyberpunk,
        synthwave,
        ocean,
        forest,
        autumn,
        winter,
        spring,
        summer,
        twilight,
        aurora,
        candy,
        rainbow
    ]

    static func findByPrimaryColor(_ colorHex: String) -> OTSTBThemePalette? {
        allPalettes.first { $0.primary.otstbHexString == colorHex }
    }

    static func findById(_ id: String) -> OTSTBThemePalette? {
        allPalettes.first { $0.id == id }
    }

    static func getRandomPalette() -> OTSTBThemePalette {
        allPalettes.randomElement()!
    }

    static func generateRandomPalette() -> OTSTBThemePalette {
        // Generate random vibrant colors using HCT color space for better visual quality
        // Generate a random hue for primary color
        let primaryHue = Float.random(in: 0..<1) * 360
        let primarySaturation = 0.5 + Float.random(in: 0..<1) * 0.4 // 50-90% saturation
        let primaryLightness = 0.4 + Float.random(in: 0..<1) * 0.25 // 40-65% lightness

        let primary = hctToColor(hue: primaryHue, saturation: primarySaturation, lightness: primaryLightness)

        // Generate secondary color by shifting hue by 30-90 degrees
        let secondaryHue = (primaryHue + 30 + Float.random(in: 0..<1) * 60).truncatingRemainder(dividingBy: 360)
        let secondary = hctToColor(hue: secondaryHue, saturation: primarySaturation * 0.9, lightness: primaryLightness * 1.1)

        // Generate tertiary color by shifting hue in opposite direction
        let tertiaryHue = (primaryHue - 30 - Float.random(in: 0..<1) * 60 + 360).truncatingRemainder(dividingBy: 360)
        let tertiary = hctToColor(hue: tertiaryHue, saturation: primarySaturation * 0.8, lightness: primaryLightness * 0.95)

        // Generate neutral color with low saturation
        let neutralHue = (primaryHue + Float.random(in: 0..<1) * 20 - 10).truncatingRemainder(dividingBy: 360)
        let neutral = hctToColor(hue: neutralHue, saturation: 0.1, lightness: primaryLightness * 0.8)

        return OTSTBThemePalette(
            id: "random_" + String(Int64(Date().timeIntervalSince1970 * 1000)),
            name: "Custom", // R.string.palette_custom
            nameKey: "palette_custom",
            primary: primary,
            secondary: secondary,
            tertiary: tertiary,
            neutral: neutral
        )
    }

    private static func hctToColor(hue: Float, saturation: Float, lightness: Float) -> Color {
        // Convert HCT-like values to Color; simplified conversion using HSV as approximation.
        // Kotlin: android.graphics.Color.HSVToColor(floatArrayOf(hue, saturation, lightness))
        // i.e. lightness is (mis)used as HSV value — preserved verbatim. Hue normalized for SwiftUI.
        let normalizedHue = ((Double(hue).truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        return Color(hue: normalizedHue / 360, saturation: Double(saturation), brightness: Double(lightness))
    }
}

/// ui/theme/Theme.kt: data class ThemeSeedPalette(primary, secondary, tertiary, neutral).
struct OTSTBThemeSeedPalette: Equatable {
    var primary: Color
    var secondary: Color
    var tertiary: Color
    var neutral: Color
}

extension OTSTBThemeSeedPalette {
    /// Kotlin private fun ThemeSeedPalette.toThemePalette().
    func toThemePalette() -> OTSTBThemePalette {
        OTSTBThemePalette(
            id: "custom_seed",
            name: "Custom", // R.string.palette_custom
            nameKey: "palette_custom",
            primary: primary,
            secondary: secondary,
            tertiary: tertiary,
            neutral: neutral
        )
    }
}

/// ui/theme/Theme.kt: object ThemeSeedPaletteCodec (ThemeExportV1 JSON, "seedPalette:" + base64url).
/// Self-contained replica so this fragment needs no MenuTheme dependency.
enum OTSTBThemeSeedPaletteCodec {
    private static let preferencePrefix = "seedPalette:"

    static func encodeForPreference(_ palette: OTSTBThemeSeedPalette, name: String? = nil) -> String {
        let payload = encodeAsJson(palette, name: name)
        // Base64.URL_SAFE or Base64.NO_WRAP
        let b64 = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return preferencePrefix + b64
    }

    static func decodeFromPreference(_ value: String) -> OTSTBThemeSeedPalette? {
        guard value.hasPrefix(preferencePrefix) else { return nil }
        guard let decoded = decodeBase64Url(String(value.dropFirst(preferencePrefix.count))) else { return nil }
        return decodeFromJson(decoded)
    }

    static func encodeAsJson(_ palette: OTSTBThemeSeedPalette, name: String? = nil) -> String {
        // ThemeExportV1(version=1, name, primary, secondary, tertiary, neutral); Json prettyPrint + encodeDefaults.
        let obj: [String: Any] = [
            "version": 1,
            "name": name ?? NSNull(),
            "primary": hexArgbString(palette.primary),
            "secondary": hexArgbString(palette.secondary),
            "tertiary": hexArgbString(palette.tertiary),
            "neutral": hexArgbString(palette.neutral),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decodeFromJson(_ text: String) -> OTSTBThemeSeedPalette? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let obj = jsonObject(trimmed) {
            let version = (obj["version"] as? NSNumber)?.intValue
                ?? (obj["version"] as? String).flatMap(Int.init) ?? 1
            // Kotlin: version != 1 (or missing primary) returns null from runCatching,
            // which then falls through to decodeFromLegacyObject — preserved.
            if version != 1 { return decodeFromLegacyObject(trimmed) }
            guard let primary = (obj["primary"] as? String).flatMap(colorOrNull) else {
                return decodeFromLegacyObject(trimmed)
            }
            return OTSTBThemeSeedPalette(
                primary: primary,
                secondary: (obj["secondary"] as? String).flatMap(colorOrNull) ?? primary,
                tertiary: (obj["tertiary"] as? String).flatMap(colorOrNull) ?? primary,
                neutral: (obj["neutral"] as? String).flatMap(colorOrNull) ?? primary
            )
        }
        return decodeFromLegacyObject(trimmed)
    }

    static func extractNameFromJsonOrNull(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        guard let name = jsonObject(trimmed)?["name"] as? String,
              !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return name
    }

    static func extractNameFromPreference(_ value: String) -> String? {
        guard value.hasPrefix(preferencePrefix) else { return nil }
        guard let decoded = decodeBase64Url(String(value.dropFirst(preferencePrefix.count))) else { return nil }
        return extractNameFromJsonOrNull(decoded)
    }

    private static func decodeFromLegacyObject(_ text: String) -> OTSTBThemeSeedPalette? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let obj = jsonObject(trimmed) else { return nil }
        func getHex(_ key: String) -> String? {
            guard let s = obj[key] as? String,
                  !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return s
        }
        guard let primary = getHex("primary").flatMap(colorOrNull) else { return nil }
        return OTSTBThemeSeedPalette(
            primary: primary,
            secondary: getHex("secondary").flatMap(colorOrNull) ?? primary,
            tertiary: getHex("tertiary").flatMap(colorOrNull) ?? primary,
            neutral: getHex("neutral").flatMap(colorOrNull) ?? primary
        )
    }

    private static func jsonObject(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj
    }

    private static func decodeBase64Url(_ b64: String) -> String? {
        var s = b64.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let data = Data(base64Encoded: s) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func hexArgbString(_ c: Color) -> String {
        String(format: "#%08X", c.otstbArgb)
    }

    /// Kotlin String.toColorOrNull(): prepend "#" if missing, android.graphics.Color.parseColor.
    /// iOS: #RRGGBB / #AARRGGBB only; Android named colors ("red", ...) unsupported — skipped.
    private static func colorOrNull(_ s: String) -> Color? {
        let normalized = s.trimmingCharacters(in: .whitespaces)
        if normalized.isEmpty { return nil }
        let withHash = normalized.hasPrefix("#") ? normalized : "#" + normalized
        let hexPart = String(withHash.dropFirst())
        guard let value = UInt32(hexPart, radix: 16) else { return nil }
        switch hexPart.count {
        case 6: return Color(otstbArgb: 0xFF000000 | value)
        case 8: return Color(otstbArgb: value)
        default: return nil
        }
    }
}

/// Material3 ExtendedFloatingActionButton: height 56, radius 16, horizontal padding 20,
/// icon 24 + labelLarge 14 medium, shadow elevation 6.
struct OTSTBExtendedFloatingActionButton: View {
    var text: String
    var systemName: String
    var containerColor: Color
    var contentColor: Color
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemName)
                    .font(.system(size: 20, weight: .medium))
                    .frame(width: 24, height: 24)
                Text(text)
                    .font(.poppins(14, weight: .medium))
            }
            .foregroundStyle(contentColor)
            .padding(.horizontal, 20)
            .frame(height: 56)
            .background(containerColor)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}

/// Kotlin: @Composable fun PalettePickerScreen(navController).
/// navController.navigateUp -> onBack; backToMain (long-press) -> onBackToMain;
/// navigate(route) -> onNavigate(route verbatim). CustomThemeColorKey pref via @AppStorage,
/// overridable with externalCustomThemeColor binding. Toast -> onShowToast or internal pill.
struct OTSTBPalettePickerScreen: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onNavigate: (String) -> Void = { _ in }
    var onShowToast: ((String) -> Void)? = nil
    var externalCustomThemeColor: Binding<String>? = nil

    // rememberPreference(CustomThemeColorKey, defaultValue = ThemePalettes.Default.id)
    @AppStorage("customThemeColor") private var storedCustomThemeColor = OTSTBThemePalettes.defaultPalette.id
    @Environment(\.colorScheme) private var colorScheme
    @State private var showImportPicker = false
    @State private var toastMessage: String? = nil

    private var customThemeColor: String {
        externalCustomThemeColor?.wrappedValue ?? storedCustomThemeColor
    }

    private func setCustomThemeColor(_ value: String) {
        if let externalCustomThemeColor {
            externalCustomThemeColor.wrappedValue = value
        } else {
            storedCustomThemeColor = value
        }
    }

    private var selectedPalette: OTSTBThemePalette {
        let custom = OTSTBThemeSeedPaletteCodec.decodeFromPreference(customThemeColor)?.toThemePalette()
        return custom
            ?? OTSTBThemePalettes.findById(customThemeColor)
            ?? OTSTBThemePalettes.findByPrimaryColor(customThemeColor)
            ?? OTSTBThemePalettes.defaultPalette
    }

    private var isDarkTheme: Bool { colorScheme == .dark } // isSystemInDarkTheme()

    var body: some View {
        // Scaffold(topBar transparent, floatingActionButton column End spacedBy 12,
        // windowInsetsPadding bottom+horizontal) over edge-to-edge OTTheme.background.
        ZStack(alignment: .bottomTrailing) {
            OTTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer().frame(height: 16)

                        OTSTBThemePreviewCard(palette: selectedPalette, isDarkTheme: isDarkTheme)
                            .padding(.horizontal, 24)

                        Spacer().frame(height: 24)

                        OTSTBColorPaletteSelector(
                            palettes: OTSTBThemePalettes.allPalettes,
                            selectedPalette: selectedPalette,
                            onPaletteSelected: { palette in
                                setCustomThemeColor(palette.id)
                            }
                        )
                        .frame(maxWidth: .infinity)

                        Spacer().frame(height: 32)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            VStack(alignment: .trailing, spacing: 12) {
                OTSTBExtendedFloatingActionButton(
                    text: "Custom Theme", // R.string.custom_theme
                    systemName: "paintpalette.fill", // R.drawable.palette
                    containerColor: selectedPalette.primary, // MaterialTheme.colorScheme.primary
                    contentColor: selectedPalette.onPrimary // MaterialTheme.colorScheme.onPrimary
                ) {
                    onNavigate("settings/appearance/theme_creator")
                }
                OTSTBExtendedFloatingActionButton(
                    text: "Import Theme", // R.string.import_theme
                    systemName: "arrow.counterclockwise", // R.drawable.restore
                    containerColor: OTTheme.surfaceContainerHigh,
                    contentColor: Color.white // MaterialTheme.colorScheme.onSurface
                ) {
                    // importLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
                    showImportPicker = true
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)

            if let toastMessage {
                Text(toastMessage)
                    .font(.poppins(14))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(OTTheme.primaryContainer)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.bottom, 24)
                    .transition(.opacity)
            }
        }
        .fileImporter(
            isPresented: $showImportPicker,
            allowedContentTypes: [.json, .plainText, .data],
            allowsMultipleSelection: false
        ) { result in
            guard let url = try? result.get().first else { return }
            handleImportedFile(url)
        }
        .animation(.easeInOut(duration: 0.25), value: toastMessage)
    }

    // TopAppBar(title = R.string.color_palette, navigationIcon arrow_back
    // onClick navigateUp / onLongClick backToMain, containerColor Transparent)
    private var topBar: some View {
        HStack(spacing: 4) {
            Image(systemName: "chevron.left") // R.drawable.arrow_back
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .gesture(
                    LongPressGesture(minimumDuration: 0.5)
                        .exclusively(before: TapGesture())
                        .onEnded { value in
                            switch value {
                            case .first(_): onBackToMain()
                            case .second(_): onBack()
                            }
                        }
                )
            Text("Color Palette") // R.string.color_palette
                .font(.poppins(22))
                .foregroundStyle(Color.white)
                .lineLimit(1)
            Spacer()
        }
        .frame(height: 64)
        .padding(.horizontal, 4)
    }

    /// rememberLauncherForActivityResult(OpenDocument) callback: read text on IO,
    /// decodeFromJson, on success store encodeForPreference(imported, name), toast
    /// R.string.theme_import_success, navigate theme_creator; else toast theme_import_failed.
    private func handleImportedFile(_ url: URL) {
        Task {
            let text: String = await Task.detached(priority: .userInitiated) {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            }.value
            if let imported = OTSTBThemeSeedPaletteCodec.decodeFromJson(text) {
                let name = OTSTBThemeSeedPaletteCodec.extractNameFromJsonOrNull(text)
                setCustomThemeColor(OTSTBThemeSeedPaletteCodec.encodeForPreference(imported, name: name))
                showToast("Theme imported") // R.string.theme_import_success, Toast.LENGTH_SHORT
                onNavigate("settings/appearance/theme_creator")
            } else {
                showToast("Import failed") // R.string.theme_import_failed
            }
        }
    }

    private func showToast(_ message: String) {
        if let onShowToast {
            onShowToast(message)
            return
        }
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastMessage == message { toastMessage = nil }
        }
    }
}

/// Kotlin: private fun ThemePreviewCard(palette, isDarkTheme, modifier).
/// animateColorAsState tween(500, FastOutSlowInEasing) x4 -> .animation(.easeInOut(0.5), value: palette).
struct OTSTBThemePreviewCard: View {
    var palette: OTSTBThemePalette
    var isDarkTheme: Bool

    private var backgroundColor: Color {
        isDarkTheme ? Color(otstbArgb: 0xFF1C1C1E) : palette.tertiary.opacity(0.3)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                backgroundColor
                // Canvas: radialGradient(primary 0.3 -> Transparent,
                // center (0.7w, 0.3h), radius 0.8w), drawRect
                RadialGradient(
                    colors: [palette.primary.opacity(0.3), Color.clear],
                    center: UnitPoint(x: 0.7, y: 0.3),
                    startRadius: 0,
                    endRadius: geo.size.width * 0.8
                )

                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 0) {
                        miniCard
                        Spacer()
                        // play button: 56 circle, shadow 8, primary, icon play 28 onPrimary
                        ZStack {
                            Circle().fill(palette.primary)
                            Image(systemName: "play.fill") // R.drawable.play
                                .font(.system(size: 24))
                                .foregroundStyle(palette.onPrimary)
                                .frame(width: 28, height: 28)
                        }
                        .frame(width: 56, height: 56)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                    }

                    Spacer()

                    // overlapping circles 48/36/28, offset x = -12 * index,
                    // shadow 4, border 2 white 0.3
                    HStack(spacing: 0) {
                        ForEach(Array([(palette.primary, CGFloat(48)), (palette.secondary, CGFloat(36)), (palette.tertiary, CGFloat(28))].enumerated()), id: \.offset) { index, item in
                            Circle()
                                .fill(item.0)
                                .frame(width: item.1, height: item.1)
                                .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 2))
                                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                                .offset(x: CGFloat(-12 * index))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)

                    Spacer()

                    // chips row spacedBy 8: 72x32 radius 16, color 0.2 fill,
                    // border 1 color 0.5, center dot 8
                    HStack(spacing: 8) {
                        ForEach(Array([palette.primary, palette.secondary, palette.neutral].enumerated()), id: \.offset) { _, color in
                            ZStack {
                                RoundedRectangle(cornerRadius: 16).fill(color.opacity(0.2))
                                Circle().fill(color).frame(width: 8, height: 8)
                            }
                            .frame(width: 72, height: 32)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(color.opacity(0.5), lineWidth: 1)
                            )
                        }
                        Spacer()
                    }
                }
                .padding(24)

                // Surface BottomEnd padding 16, radius 12, primary, shadow 4:
                // Text(palette name, labelMedium, Bold, onPrimary, padding h12 v6)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text(palette.name)
                            .font(.poppins(12, weight: .bold))
                            .foregroundStyle(palette.onPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    }
                }
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 280)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 8) // shadow 16dp + elevation 8dp
        .animation(.easeInOut(duration: 0.5), value: palette)
    }

    // Card 140x100 radius 16, container primary 0.15, padding 12, SpaceBetween:
    // 40 box radius 8 linearGradient(primary, secondary); progress track h4 radius 2
    // neutral 0.3 with 60% primary fill.
    private var miniCard: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(
                    colors: [palette.primary, palette.secondary],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 40, height: 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            GeometryReader { track in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(palette.neutral.opacity(0.3))
                    RoundedRectangle(cornerRadius: 2).fill(palette.primary)
                        .frame(width: track.size.width * 0.6)
                }
            }
            .frame(height: 4)
        }
        .padding(12)
        .frame(width: 140, height: 100)
        .background(palette.primary.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// Kotlin: private fun ColorPaletteSelector(palettes, selectedPalette, onPaletteSelected, modifier).
/// LazyRow contentPadding horizontal 24, spacedBy 12; totalDots = (size + 3) / 4;
/// currentPage = firstVisibleItemIndex / 4, stable after delay(50);
/// LaunchedEffect(selectedIndex) animateScrollToItem(selectedIndex, scrollOffset = -100).
struct OTSTBColorPaletteSelector: View {
    var palettes: [OTSTBThemePalette]
    var selectedPalette: OTSTBThemePalette
    var onPaletteSelected: (OTSTBThemePalette) -> Void = { _ in }

    @State private var scrolledPaletteId: String? = nil
    @State private var stableCurrentPage = 0 // rememberSaveable mutableIntStateOf(0)
    @State private var pageTask: Task<Void, Never>? = nil

    private var selectedIndex: Int {
        palettes.firstIndex(of: selectedPalette) ?? -1
    }

    private var totalDots: Int { (palettes.count + 3) / 4 }

    private var currentPage: Int {
        guard let scrolledPaletteId,
              let index = palettes.firstIndex(where: { $0.id == scrolledPaletteId })
        else { return 0 }
        return index / 4
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(palettes) { palette in
                            OTSTBPaletteCard(
                                palette: palette,
                                isSelected: palette.id == selectedPalette.id
                            ) {
                                onPaletteSelected(palette)
                            }
                            .id(palette.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 24)
                }
                .scrollPosition(id: $scrolledPaletteId, anchor: .leading)
                .onAppear {
                    scrollToSelected(proxy)
                }
                .onChange(of: selectedIndex) { _, _ in
                    scrollToSelected(proxy)
                }
            }

            Spacer().frame(height: 16)

            OTSTBCarouselDotsIndicator(
                totalDots: totalDots,
                currentPage: stableCurrentPage,
                selectedColor: selectedPalette.primary
            )
            .padding(.horizontal, 24)
        }
        .onChange(of: currentPage) { _, newPage in
            // LaunchedEffect(currentPage) { delay(50); stableCurrentPage = currentPage }
            pageTask?.cancel()
            pageTask = Task {
                try? await Task.sleep(nanoseconds: 50_000_000)
                if !Task.isCancelled { stableCurrentPage = newPage }
            }
        }
    }

    private func scrollToSelected(_ proxy: ScrollViewProxy) {
        guard selectedIndex >= 0 else { return }
        // scrollOffset = -100 approximated by a near-leading anchor.
        withAnimation(.easeInOut(duration: 0.35)) {
            proxy.scrollTo(selectedPalette.id, anchor: UnitPoint(x: 0.12, y: 0.5))
        }
    }
}

/// Kotlin: private fun CarouselDotsIndicator(totalDots, currentPage, selectedColor, modifier).
/// fixedDotContainerSize 10; dot 8 selected / 4 else, tween(200, FastOutSlowInEasing);
/// color tween(200): selectedColor else onSurfaceVariant 0.3; padding horizontal 2.
struct OTSTBCarouselDotsIndicator: View {
    var totalDots: Int
    var currentPage: Int
    var selectedColor: Color

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<totalDots, id: \.self) { index in
                let isSelected = index == currentPage
                ZStack {
                    Circle()
                        .fill(isSelected ? selectedColor : OTTheme.onSurfaceVariant.opacity(0.3))
                        .frame(width: isSelected ? 8 : 4, height: isSelected ? 8 : 4)
                }
                .frame(width: 10, height: 10)
                .padding(.horizontal, 2)
            }
        }
        .frame(height: 10)
        .animation(.easeInOut(duration: 0.2), value: currentPage)
        .animation(.easeInOut(duration: 0.2), value: selectedColor)
    }
}

/// Kotlin: private fun PaletteCard(palette, isSelected, onClick).
/// Card 80, radius 16, surfaceVariant 0.6, elevation 0; scale 1.05 spring
/// (DampingRatioMediumBouncy, StiffnessLow); border 2/0 tween(200), color tween(300);
/// Canvas 56 pie arcs; selected: 24 white circle shadow 2, check icon 16 primary.
struct OTSTBPaletteCard: View {
    var palette: OTSTBThemePalette
    var isSelected: Bool
    var onClick: () -> Void = {}

    var body: some View {
        Button(action: onClick) {
            ZStack {
                OTTheme.surfaceContainerHigh.opacity(0.6) // surfaceVariant 0.6
                Canvas { context, size in
                    // radius = size.minDimension / 2, center = (w/2, h/2)
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2
                    func pie(_ color: Color, _ startAngle: Double, _ sweepAngle: Double) {
                        var path = Path()
                        path.move(to: center)
                        path.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(startAngle),
                            endAngle: .degrees(startAngle + sweepAngle),
                            clockwise: false
                        )
                        path.closeSubpath()
                        context.fill(path, with: .color(color))
                    }
                    pie(palette.primary, -90, 180)
                    pie(palette.primary.opacity(0.4), 90, 90)
                    pie(palette.primary.opacity(0.2), 180, 90)
                }
                .frame(width: 56, height: 56)

                if isSelected {
                    ZStack {
                        Circle().fill(Color.white)
                        Image(systemName: "checkmark") // R.drawable.check
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(palette.primary)
                            .frame(width: 16, height: 16)
                    }
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? palette.primary : Color.clear, lineWidth: isSelected ? 2 : 0)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.05 : 1)
        .animation(.spring(response: 0.55, dampingFraction: 0.55), value: isSelected) // scale spring
        .animation(.easeInOut(duration: 0.2), value: isSelected) // border width tween(200)
    }
}

/// Kotlin: private fun SelectedPaletteDetails(palette, modifier) — defined but not
/// called by PalettePickerScreen in source; ported for completeness.
/// Card radius 20 surfaceVariant 0.5, padding 20, titleSmall SemiBold, Spacer 16,
/// Row SpaceEvenly of 4 swatches; animateColorAsState tween(400) x4.
struct OTSTBSelectedPaletteDetails: View {
    var palette: OTSTBThemePalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Selected Theme Color") // R.string.selected_theme_color
                .font(.poppins(14, weight: .semibold))
                .foregroundStyle(Color.white) // onSurface

            Spacer().frame(height: 16)

            HStack(spacing: 0) {
                OTSTBColorSwatch(color: palette.primary, label: "Primary", hexCode: palette.primary.otstbHexString)
                    .frame(maxWidth: .infinity)
                OTSTBColorSwatch(color: palette.secondary, label: "Secondary", hexCode: palette.secondary.otstbHexString)
                    .frame(maxWidth: .infinity)
                OTSTBColorSwatch(color: palette.tertiary, label: "Tertiary", hexCode: palette.tertiary.otstbHexString)
                    .frame(maxWidth: .infinity)
                OTSTBColorSwatch(color: palette.neutral, label: "Neutral", hexCode: palette.neutral.otstbHexString)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainerHigh.opacity(0.5)) // surfaceVariant 0.5
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .animation(.easeInOut(duration: 0.4), value: palette)
    }
}

/// Kotlin: private fun ColorSwatch(color, label, hexCode).
/// 48 circle shadow 4 border 2 white 0.3, Spacer 8, labelSmall onSurfaceVariant,
/// hex labelSmall 9sp onSurfaceVariant 0.7.
struct OTSTBColorSwatch: View {
    var color: Color
    var label: String
    var hexCode: String

    var body: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(color)
                .frame(width: 48, height: 48)
                .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 2))
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)

            Spacer().frame(height: 8)

            Text(label)
                .font(.poppins(11, weight: .medium))
                .foregroundStyle(OTTheme.onSurfaceVariant)

            Text(hexCode)
                .font(.poppins(9, weight: .medium))
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.7))
        }
    }
}

/// Kotlin: @Composable fun ColorPalettePicker(palettes, selectedPalette,
/// onPaletteSelected, modifier, showPreview = true).
struct OTSTBColorPalettePicker: View {
    var palettes: [OTSTBThemePalette]
    var selectedPalette: OTSTBThemePalette
    var onPaletteSelected: (OTSTBThemePalette) -> Void = { _ in }
    var showPreview: Bool = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            if showPreview {
                OTSTBThemePreviewCard(palette: selectedPalette, isDarkTheme: colorScheme == .dark)
                    .padding(.horizontal, 24)

                Spacer().frame(height: 24)
            }

            OTSTBColorPaletteSelector(
                palettes: palettes,
                selectedPalette: selectedPalette,
                onPaletteSelected: onPaletteSelected
            )
        }
    }
}

// Kotlin @Preview PalettePickerScreenPreview / PaletteCardPreview / ThemePreviewCardPreview.
#Preview("PalettePickerScreen") {
    OTSTBPalettePickerScreen()
}

#Preview("PaletteCard") {
    HStack(spacing: 16) {
        OTSTBPaletteCard(palette: OTSTBThemePalettes.defaultPalette, isSelected: true)
        OTSTBPaletteCard(palette: OTSTBThemePalettes.oceanBlue, isSelected: false)
    }
    .padding(16)
    .background(OTTheme.background)
}

#Preview("ThemePreviewCard") {
    OTSTBThemePreviewCard(palette: OTSTBThemePalettes.emeraldGreen, isDarkTheme: false)
        .padding(24)
        .background(OTTheme.background)
}
// MARK: - settings/PlayerSettings.kt (565 lines)
// Shared OTST2 primitives below mirror ui/component/Preference.kt + Dialog.kt +
// IconButton.kt metrics used by this batch (those files are other batches).
// Material3 dark scheme roles (Theme.kt m3Scheme-derived; OTTheme holds the
// exact surface/accent tokens): primary=accent, secondary/tertiary/error and
// container tones approximated from the default dark scheme.
enum OTST2Colors {
    static let primary = OTTheme.accent
    static let onPrimary = Color.white
    static let secondary = Color(red: 0xFA / 255, green: 0x58 / 255, blue: 0x6A / 255)
    static let tertiary = Color(red: 0x2D / 255, green: 0xD4 / 255, blue: 0xBF / 255)
    static let error = Color(red: 0xF2 / 255, green: 0xB8 / 255, blue: 0xB5 / 255)
    static let onSurface = Color.white
    static let onSurfaceVariant = OTTheme.onSurfaceVariant
    static let surface = OTTheme.surface
    static let surfaceContainer = OTTheme.surfaceContainer
    static let surfaceContainerLow = Color(red: 0x0D / 255, green: 0x0D / 255, blue: 0x0F / 255)
    static let surfaceContainerHigh = OTTheme.surfaceContainerHigh
    static let surfaceContainerHighest = Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255)
    static let surfaceVariant = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let primaryContainer = OTTheme.primaryContainer
    static let onPrimaryContainer = Color.white
    static let secondaryContainer = Color(red: 0x2A / 255, green: 0x2A / 255, blue: 0x32 / 255)
    static let onSecondaryContainer = Color.white
    static let outline = OTTheme.outline
    static let outlineVariant = Color.white.opacity(0.2) // 0x33FFFFFF dark
    static func argb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255, opacity: Double((hex >> 24) & 0xFF) / 255)
    }
}

/// Compose spring(stiffness:) -> SwiftUI spring: response = 2pi/sqrt(stiffness).
/// StiffnessHigh 10000, Medium 1500, MediumLow 400, Low 200.
enum OTST2Anim {
    static let pressSpring = Animation.spring(response: 0.063, dampingFraction: 1.0)
    static let mediumSpring = Animation.spring(response: 0.162, dampingFraction: 1.0)
    static let mediumLowSpring = Animation.spring(response: 0.314, dampingFraction: 1.0)
    static let mediumLowBouncy = Animation.spring(response: 0.314, dampingFraction: 0.75)
    static let lowBouncy = Animation.spring(response: 0.314, dampingFraction: 0.5)
    static let entranceSpring = Animation.spring(response: 0.444, dampingFraction: 0.85)
}

/// IconButton.kt: 48dp touch target, onClick + onLongClick.
struct OTST2IconButton: View {
    var systemName: String
    var size: CGFloat = 24
    var tint: Color = OTST2Colors.onSurface
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            Image(systemName: systemName)
                .font(.system(size: size))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onLongClick() })
    }
}

/// Material3 TopAppBar (64dp, titleLarge 22sp) / LargeTopAppBar collapsed form.
struct OTST2TopBar<Trailing: View>: View {
    var title: String
    var titleBold: Bool = false
    var onBack: () -> Void = {}
    var onBackLongClick: () -> Void = {}
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 0) {
            OTST2IconButton(systemName: "arrow.left", onClick: onBack, onLongClick: onBackLongClick)
            Text(title)
                .font(.poppins(22, weight: titleBold ? .bold : .regular))
                .foregroundStyle(OTST2Colors.onSurface)
                .lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 4)
        .frame(height: 64)
        .background(OTST2Colors.surface.opacity(0.85))
    }
}
extension OTST2TopBar where Trailing == EmptyView {
    init(title: String, titleBold: Bool = false, onBack: @escaping () -> Void = {},
         onBackLongClick: @escaping () -> Void = {}) {
        self.init(title: title, titleBold: titleBold, onBack: onBack,
                  onBackLongClick: onBackLongClick) { EmptyView() }
    }
}

/// Android Toast (SHORT ~2s / LONG ~3.5s) -> bottom pill.
struct OTST2ToastModifier: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message {
                Text(message)
                    .font(.poppins(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.85), in: Capsule())
                    .padding(.bottom, 32)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: message)
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            message = nil
        }
    }
}
extension View {
    func otst2Toast(_ message: Binding<String?>) -> some View { modifier(OTST2ToastModifier(message: message)) }
}

/// PreferenceGroupTitle: uppercase labelLarge SemiBold, letterSpacing 1.2sp,
/// primary, padding horizontal 20 / vertical 10.
struct OTST2PrefGroupTitle: View {
    var title: String
    var body: some View {
        Text(title.uppercased())
            .font(.poppins(14, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(OTST2Colors.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 10)
    }
}

/// IconContainer: 48dp Ghostish shape (approx. rounded 16) primary 0.12 ->
/// tertiary 0.06 linear gradient, 1dp primary 0.08 border.
struct OTST2IconContainer: View {
    var systemName: String
    var tint: Color = OTST2Colors.primary
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 24))
            .foregroundStyle(tint)
            .frame(width: 48, height: 48)
            .background(
                LinearGradient(colors: [OTST2Colors.primary.opacity(0.12), OTST2Colors.tertiary.opacity(0.06)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(OTST2Colors.primary.opacity(0.08), lineWidth: 1))
    }
}

/// PreferenceEntry (not in group): expressiveCardShape (24/24/16/16),
/// surfaceContainer, outer padding h16 v3, inner h16 v14, press scale
/// 0.97 / idle-with-click 0.99, alpha 0.5 disabled, title bodyLarge Medium,
/// description bodySmall onSurfaceVariant, 2dp gaps, 14dp icon gap.
struct OTST2PrefEntry<Trailing: View>: View {
    var title: String
    var description: String? = nil
    var icon: String? = nil
    var isEnabled: Bool = true
    var onClick: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> Trailing
    @State private var pressed = false
    var body: some View {
        Button { onClick?() } label: {
            HStack(spacing: 0) {
                if let icon {
                    OTST2IconContainer(systemName: icon)
                    Spacer().frame(width: 14)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.poppins(16, weight: .medium))
                        .foregroundStyle(OTST2Colors.onSurface)
                        .multilineTextAlignment(.leading)
                    if let description {
                        Spacer().frame(height: 2)
                        Text(description)
                            .font(.poppins(12))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 12)
                trailing()
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(OTST2Colors.surfaceContainer,
                        in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 16,
                                                   bottomTrailingRadius: 16, topTrailingRadius: 24))
            .shadow(color: .black.opacity(0.35), radius: pressed ? 8 : 4, y: 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || onClick == nil)
        .opacity(isEnabled ? 1 : 0.5)
        .scaleEffect(pressed ? 0.97 : (onClick != nil ? 0.99 : 1))
        .animation(OTST2Anim.mediumLowBouncy, value: pressed)
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in pressed = true }
            .onEnded { _ in pressed = false })
        .padding(.horizontal, 16).padding(.vertical, 3)
    }
}
extension OTST2PrefEntry where Trailing == EmptyView {
    init(title: String, description: String? = nil, icon: String? = nil,
         isEnabled: Bool = true, onClick: (() -> Void)? = nil) {
        self.init(title: title, description: description, icon: icon,
                  isEnabled: isEnabled, onClick: onClick) { EmptyView() }
    }
}

/// M3 Switch 52x32, thumb 24 checked / 16 unchecked, check/close thumb icon
/// rotating 180deg, track primary 0.4 / surfaceVariant 0.4 (tween 300).
struct OTST2Switch: View {
    @Binding var isOn: Bool
    var isEnabled: Bool = true
    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? OTST2Colors.primary.opacity(0.4) : OTST2Colors.surfaceVariant.opacity(0.4))
                    .frame(width: 52, height: 32)
                ZStack {
                    Circle().fill(isOn ? OTST2Colors.primary : OTST2Colors.surfaceVariant)
                        .frame(width: isOn ? 24 : 16, height: isOn ? 24 : 16)
                    Image(systemName: isOn ? "checkmark" : "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isOn ? OTST2Colors.onPrimary : OTST2Colors.onSurfaceVariant.opacity(0.5))
                        .rotationEffect(.degrees(isOn ? 0 : 180))
                }
                .padding(.horizontal, 4)
            }
            .animation(.easeInOut(duration: 0.3), value: isOn)
            .animation(OTST2Anim.mediumLowBouncy, value: isOn)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

/// SwitchPreference: row click toggles too.
struct OTST2SwitchPref: View {
    var title: String
    var description: String? = nil
    var icon: String? = nil
    @Binding var checked: Bool
    var isEnabled: Bool = true
    var body: some View {
        OTST2PrefEntry(title: title, description: description, icon: icon,
                       isEnabled: isEnabled, onClick: { checked.toggle() }) {
            OTST2Switch(isOn: $checked, isEnabled: isEnabled)
        }
    }
}

/// Expressive bottom sheet shell: top corners 32, surfaceContainer,
/// drag handle 36x4 top 12, content h24 bottom 32.
struct OTST2Sheet<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(OTST2Colors.onSurfaceVariant.opacity(0.3))
                    .frame(width: 36, height: 4)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                content()
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(OTST2Colors.surfaceContainer)
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(32)
        .presentationDragIndicator(.hidden)
    }
}

/// ExpressiveListBottomSheet + ExpressiveListItem (selected: primaryContainer,
/// scale 1.015, corner 28/20; header "Select", footer "Close").
struct OTST2ListPref<Value: Hashable>: View {
    var title: String
    var icon: String? = nil
    var selectedValue: Value
    var values: [Value]
    var valueText: (Value) -> String
    var onValueSelected: (Value) -> Void
    var isEnabled: Bool = true
    @State private var showSheet = false
    var body: some View {
        OTST2PrefEntry(title: title, description: valueText(selectedValue), icon: icon,
                       isEnabled: isEnabled, onClick: { showSheet = true })
            .sheet(isPresented: $showSheet) {
                OTST2Sheet {
                    Spacer().frame(height: 8)
                    Text("Select")
                        .font(.poppins(24, weight: .semibold))
                        .foregroundStyle(OTST2Colors.primary)
                        .padding(.bottom, 6)
                    VStack(spacing: 10) {
                        ForEach(values, id: \.self) { item in
                            let selected = item == selectedValue
                            Button {
                                showSheet = false
                                onValueSelected(item)
                            } label: {
                                HStack {
                                    Text(valueText(item))
                                        .font(.poppins(16, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? OTST2Colors.onPrimaryContainer : OTST2Colors.onSurface)
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark").foregroundStyle(OTST2Colors.primary)
                                    }
                                }
                                .padding(.horizontal, 18).padding(.vertical, 14)
                                .frame(maxWidth: .infinity)
                                .background(selected ? OTST2Colors.primaryContainer : OTST2Colors.surfaceContainerLow,
                                            in: UnevenRoundedRectangle(
                                                topLeadingRadius: selected ? 28 : 20, bottomLeadingRadius: 20,
                                                bottomTrailingRadius: selected ? 28 : 20, topTrailingRadius: 20))
                                .scaleEffect(selected ? 1.015 : 1)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer().frame(height: 6)
                    HStack {
                        Spacer()
                        Button("Close") { showSheet = false }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                    }
                }
            }
    }
}

/// SliderPreference (history duration): sheet headlineSmall primary title,
/// headlineMedium Bold plural seconds, SquigglySlider 15..60 (plain Slider),
/// Reset->30 / Cancel / Save; row description = rounded value.
struct OTST2SliderPref: View {
    var title: String
    var icon: String? = nil
    @Binding var value: Double
    var isEnabled: Bool = true
    @State private var showSheet = false
    @State private var sliderValue: Double = 30
    var body: some View {
        OTST2PrefEntry(title: title, description: "\(Int(value.rounded()))", icon: icon,
                       isEnabled: isEnabled, onClick: { sliderValue = value; showSheet = true })
            .sheet(isPresented: $showSheet) {
                OTST2Sheet {
                    Spacer().frame(height: 8)
                    Text("History duration")
                        .font(.poppins(24, weight: .semibold))
                        .foregroundStyle(OTST2Colors.primary)
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                    Spacer().frame(height: 24)
                    VStack(spacing: 0) {
                        Text(Int(sliderValue.rounded()) == 1 ? "1 second" : "\(Int(sliderValue.rounded())) seconds")
                            .font(.poppins(28, weight: .bold))
                            .foregroundStyle(OTST2Colors.primary)
                        Spacer().frame(height: 16)
                        Slider(value: $sliderValue, in: 15...60)
                            .tint(OTST2Colors.primary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer().frame(height: 24)
                    HStack {
                        Button("Reset") { sliderValue = 30 }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                        Spacer()
                        Button("Cancel") { sliderValue = value; showSheet = false }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                        Spacer().frame(width: 8)
                        Button("Save") { showSheet = false; value = sliderValue }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTST2Colors.primary)
                    }
                }
            }
    }
}

/// Badge (Preference.kt): expressiveBadgeShape 16/16/8/8, color 0.12 bg,
/// 1dp color 0.2 border, labelSmall 10sp Medium, padding h12 v4.
struct OTST2PrefBadge: View {
    var text: String
    var color: Color = OTST2Colors.primary
    var body: some View {
        Text(text)
            .font(.poppins(10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(color.opacity(0.12),
                        in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 8,
                                                   bottomTrailingRadius: 8, topTrailingRadius: 16))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 8,
                                            bottomTrailingRadius: 8, topTrailingRadius: 16)
                .stroke(color.opacity(0.2), lineWidth: 1))
    }
}

/// EqualPowerMixCurvePreview: surfaceVariant 0.35, radius 16, padding 12,
/// legend dots 8, Canvas height 56, stroke 3, 40 steps equal-power
/// (cos/sin quarter wave), midpoint white dot r4 (-3dB).
struct OTST2EqualPowerPreview: View {
    var crossfadeSeconds: Int
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 4) {
                    Circle().fill(OTST2Colors.primary).frame(width: 8, height: 8)
                    Text("Track 1 (Fade-Out)").font(.poppins(11)).foregroundStyle(OTST2Colors.primary)
                }
                Spacer()
                Text(crossfadeSeconds > 0 ? "\(crossfadeSeconds)s Equal-Power Mix" : "Direct Cut (No Mix)")
                    .font(.poppins(11, weight: .bold))
                    .foregroundStyle(crossfadeSeconds > 0 ? OTST2Colors.primary : OTST2Colors.onSurfaceVariant)
                Spacer()
                HStack(spacing: 4) {
                    Text("Track 2 (Fade-In)").font(.poppins(11)).foregroundStyle(OTST2Colors.tertiary)
                    Circle().fill(OTST2Colors.tertiary).frame(width: 8, height: 8)
                }
            }
            Spacer().frame(height: 8)
            Canvas { context, size in
                let w = size.width, h = size.height
                if crossfadeSeconds == 0 {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w * 0.5, y: h * 0.5))
                    path.move(to: CGPoint(x: w * 0.5, y: 0))
                    path.addLine(to: CGPoint(x: w * 0.5, y: h))
                    path.move(to: CGPoint(x: w * 0.5, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w, y: h * 0.5))
                    context.stroke(path, with: .color(OTST2Colors.onSurfaceVariant.opacity(0.4)), lineWidth: 3)
                } else {
                    var outPath = Path(), inPath = Path()
                    let steps = 40
                    for i in 0...steps {
                        let t = Double(i) / Double(steps)
                        let x = CGFloat(t) * w
                        let outFactor = cos(t * Double.pi / 2)
                        let inFactor = sin(t * Double.pi / 2)
                        let yOut = h - (CGFloat(outFactor) * (h - 8)) - 4
                        let yIn = h - (CGFloat(inFactor) * (h - 8)) - 4
                        if i == 0 {
                            outPath.move(to: CGPoint(x: x, y: yOut))
                            inPath.move(to: CGPoint(x: x, y: yIn))
                        } else {
                            outPath.addLine(to: CGPoint(x: x, y: yOut))
                            inPath.addLine(to: CGPoint(x: x, y: yIn))
                        }
                    }
                    context.stroke(outPath, with: .color(OTST2Colors.primary), lineWidth: 3)
                    context.stroke(inPath, with: .color(OTST2Colors.tertiary), lineWidth: 3)
                    let midY = h - (0.7071 * (h - 8)) - 4
                    context.fill(Path(ellipseIn: CGRect(x: w * 0.5 - 4, y: midY - 4, width: 8, height: 8)),
                                 with: .color(.white))
                }
            }
            .frame(height: 56)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(OTST2Colors.surfaceVariant.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// CrossfadeSliderPreference: 0..12s, lastActiveValue default 4, presets
/// Off/3s Subtle/6s Standard/9s Club/12s Flow, offload warning, row switch.
struct OTST2CrossfadePref: View {
    @Binding var value: Int
    var isEnabled: Bool = true
    var audioOffload: Bool = false
    var onAudioOffloadDisable: (() -> Void)? = nil
    @State private var showSheet = false
    @State private var localValue: Double = 0
    @State private var lastActiveValue: Int = 4
    private var displayValue: Int { min(12, max(0, Int(localValue.rounded()))) }
    private var descriptionText: String {
        let base = value == 0 ? "Crossfade disabled" : (value == 1 ? "1 second" : "\(value) seconds")
        return audioOffload ? "\(base) \u{2022} Audio offload is active (enabling crossfade turns it off)" : base
    }
    var body: some View {
        OTST2PrefEntry(title: "Mixing Mode & Crossfade", description: descriptionText,
                       icon: "waveform", isEnabled: isEnabled,
                       onClick: { if isEnabled { localValue = Double(value); showSheet = true } }) {
            HStack(spacing: 8) {
                if value > 0 { OTST2PrefBadge(text: "\(value)s") }
                OTST2Switch(isOn: Binding(
                    get: { value > 0 },
                    set: { checked in
                        if checked {
                            if audioOffload { onAudioOffloadDisable?() }
                            value = (1...12).contains(lastActiveValue) ? lastActiveValue : 4
                        } else {
                            value = 0
                        }
                    }), isEnabled: isEnabled)
            }
        }
        .onChange(of: value) { _, newValue in
            localValue = Double(newValue)
            if newValue > 0 { lastActiveValue = newValue }
        }
        .sheet(isPresented: $showSheet) {
            OTST2Sheet {
                Spacer().frame(height: 8)
                Text("Mixing Mode & Crossfade")
                    .font(.poppins(24, weight: .semibold))
                    .foregroundStyle(OTST2Colors.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 24)
                VStack(spacing: 0) {
                    OTST2EqualPowerPreview(crossfadeSeconds: displayValue)
                        .padding(.bottom, 16)
                    Text(displayValue == 0 ? "Off" : (displayValue == 1 ? "1 second" : "\(displayValue) seconds"))
                        .font(.poppins(36, weight: .bold))
                        .foregroundStyle(displayValue > 0 ? OTST2Colors.primary : OTST2Colors.onSurfaceVariant)
                        .animation(.easeInOut(duration: 0.3), value: displayValue)
                    if audioOffload {
                        Spacer().frame(height: 8)
                        Text("Enabling crossfade will automatically disable hardware audio offload.")
                            .font(.poppins(12))
                            .foregroundStyle(OTST2Colors.error)
                    }
                    Spacer().frame(height: 16)
                    Slider(value: Binding(get: { localValue },
                                          set: { localValue = Double(min(12, max(0, Int($0.rounded())))) }),
                           in: 0...12)
                        .tint(OTST2Colors.primary)
                    Spacer().frame(height: 12)
                    HStack(spacing: 6) {
                        ForEach(Array([(0, "Off"), (3, "3s Subtle"), (6, "6s Standard"), (9, "9s Club"), (12, "12s Flow")].enumerated()),
                                id: \.offset) { _, preset in
                            let selected = displayValue == preset.0
                            Button { localValue = Double(preset.0) } label: {
                                Text(preset.1)
                                    .font(.poppins(11, weight: selected ? .bold : .regular))
                                    .foregroundStyle(selected ? OTST2Colors.onPrimaryContainer : OTST2Colors.onSurfaceVariant)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(selected ? OTST2Colors.primaryContainer : Color.clear, in: Capsule())
                                    .overlay(Capsule().stroke(selected ? OTST2Colors.primary
                                                              : OTST2Colors.outlineVariant.opacity(0.5), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                Spacer().frame(height: 24)
                HStack {
                    Spacer()
                    Button("Cancel") { localValue = Double(value); showSheet = false }
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTST2Colors.onSurfaceVariant)
                    Spacer().frame(width: 8)
                    Button("Save") {
                        let finalValue = displayValue
                        if finalValue > 0 && audioOffload { onAudioOffloadDisable?() }
                        value = finalValue
                        showSheet = false
                    }
                    .font(.poppins(14, weight: .medium))
                    .foregroundStyle(OTST2Colors.primary)
                }
            }
        }
    }
}

/// DefaultDialog (Dialog.kt): padding 24 card, radius 28 (AlertDialogDefaults),
/// content padding 24, buttons end-aligned. Presented as centered overlay.
struct OTST2DefaultDialog<Content: View, Buttons: View>: View {
    var onDismiss: () -> Void
    @ViewBuilder var content: () -> Content
    @ViewBuilder var buttons: () -> Buttons
    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 0) {
                content()
                Spacer().frame(height: 24)
                HStack(spacing: 8) {
                    Spacer()
                    buttons()
                }
            }
            .padding(24)
            .frame(maxWidth: 560)
            .background(OTST2Colors.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 28))
            .padding(24)
        }
    }
}

/// TextFieldDialog single-line form (Dialog.kt): "Enter Value" headline,
/// Cancel / Save (Save disabled when invalid; default valid = non-empty).
struct OTST2TextFieldDialog: View {
    var initialText: String
    var onDone: (String) -> Void
    var onDismiss: () -> Void
    @State private var text: String = ""
    @FocusState private var focused: Bool
    var body: some View {
        OTST2DefaultDialog(onDismiss: onDismiss) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Enter Value")
                    .font(.poppins(24, weight: .semibold))
                    .foregroundStyle(OTST2Colors.primary)
                    .padding(.bottom, 16)
                TextField("", text: $text)
                    .font(.poppins(16))
                    .foregroundStyle(OTST2Colors.onSurface)
                    .focused($focused)
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .background(OTST2Colors.surfaceContainerLow,
                                in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 16,
                                                           bottomTrailingRadius: 16, topTrailingRadius: 24))
                    .overlay(Rectangle().fill(focused ? OTST2Colors.primary : OTST2Colors.outlineVariant)
                        .frame(height: focused ? 2 : 1), alignment: .bottom)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } buttons: {
            Button("Cancel") { onDismiss() }
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(OTST2Colors.onSurfaceVariant)
            Button("Save") {
                if !text.isEmpty { onDone(text) }
            }
            .font(.poppins(14, weight: .medium))
            .foregroundStyle(!text.isEmpty ? OTST2Colors.primary : OTST2Colors.onSurfaceVariant)
            .disabled(text.isEmpty)
        }
        .onAppear {
            text = initialText
            Task { try? await Task.sleep(nanoseconds: 300_000_000); focused = true }
        }
    }
}

// PlayerSettings(navController, scrollBehavior). Prefs/defaults verbatim:
// audioQuality AUTO, playerStreamClient ANDROID_VR, networkMetered true,
// persistentQueue true, permanentShuffle false, skipSilence false,
// audioNormalization true, audioOffload false, seekExtraSeconds false,
// autoDownloadOnLike true, autoSkipNextOnError false, pauseOnDeviceMute
// false, autoStartOnBluetooth false, autoResumeOnHeadset false,
// audioLoudnessEnhancer false, fastSeekDuration 10, stopMusicOnTaskClear
// false, historyDuration 30f, audioCrossfadeDuration 0,
// audio_crossfade_gapless false, audio_automix_enabled false,
// artistSeparators ",;/&", externalDownloaderEnabled false,
// externalDownloaderPackage "", wakelock false.
struct OTST2PlayerSettings: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    /// TagsManagementDialog(database) dep (other batch); nil = caption sheet.
    var onManageTags: (() -> Void)? = nil

    @AppStorage("audioQuality") private var audioQualityRaw = "AUTO"
    @AppStorage("playerStreamClient") private var playerStreamClientRaw = "ANDROID_VR"
    @AppStorage("networkMetered") private var networkMetered = true
    @AppStorage("persistentQueue") private var persistentQueue = true
    @AppStorage("permanentShuffle") private var permanentShuffle = false
    @AppStorage("skipSilence") private var skipSilence = false
    @AppStorage("audioNormalization") private var audioNormalization = true
    @AppStorage("audioOffload") private var audioOffload = false
    @AppStorage("seekExtraSeconds") private var seekExtraSeconds = false
    @AppStorage("autoDownloadOnLike") private var autoDownloadOnLike = true
    @AppStorage("autoSkipNextOnError") private var autoSkipNextOnError = false
    @AppStorage("pauseOnDeviceMute") private var pauseOnDeviceMute = false
    @AppStorage("autoStartOnBluetooth") private var autoStartOnBluetooth = false
    @AppStorage("autoResumeOnHeadset") private var autoResumeOnHeadset = false
    @AppStorage("audioLoudnessEnhancer") private var audioLoudnessEnhancer = false
    @AppStorage("fastSeekDuration") private var fastSeekDuration = 10
    @AppStorage("stopMusicOnTaskClear") private var stopMusicOnTaskClear = false
    @AppStorage("historyDuration") private var historyDuration = 30.0
    @AppStorage("audioCrossfadeDuration") private var audioCrossfadeSeconds = 0
    @AppStorage("audio_crossfade_gapless") private var audioCrossfadeGapless = false
    @AppStorage("audio_automix_enabled") private var audioAutomix = false
    @AppStorage("artistSeparators") private var artistSeparators = ",;/&"
    @AppStorage("externalDownloaderEnabled") private var externalDownloaderEnabled = false
    @AppStorage("externalDownloaderPackage") private var externalDownloaderPackage = ""
    @AppStorage("wakelock") private var wakelockEnabled = false

    @State private var showArtistSeparatorsDialog = false
    @State private var showTagsManagementDialog = false
    @State private var showPlayerStreamClientDialog = false
    @State private var showExternalDownloaderPackageDialog = false
    @State private var separatorsDraft = ""

    var body: some View {
        ZStack {
            OTST2Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                OTST2TopBar(title: "Player and audio", onBack: onBack, onBackLongClick: onBackToMain)
                ScrollView {
                    VStack(spacing: 0) {
                        OTST2PrefGroupTitle(title: "Player")

                        OTST2ListPref(
                            title: "Audio quality", icon: "waveform",
                            selectedValue: audioQualityRaw,
                            values: ["AUTO", "HIGH", "HIGHEST", "LOW"], // AudioQuality enum order
                            valueText: { value in
                                switch value {
                                case "HIGHEST": return "Max (beta)"
                                case "HIGH": return "High"
                                case "LOW": return "Low"
                                default: return "Auto"
                                }
                            },
                            onValueSelected: { audioQualityRaw = $0 })

                        OTST2PrefEntry(
                            title: "Playback client",
                            description: playerStreamClientRaw == "ANDROID_VR" ? "Android VR" : "Web Remix",
                            icon: "puzzlepiece.extension",
                            onClick: { showPlayerStreamClientDialog = true })

                        OTST2SwitchPref(
                            title: "Treat network as metered",
                            description: "When enabled, the app will prefer lower-quality streams on metered networks",
                            icon: "antenna.radiowaves.left.and.right",
                            checked: $networkMetered)

                        OTST2SliderPref(title: "History duration", icon: "clock.arrow.circlepath",
                                        value: $historyDuration)

                        OTST2PrefGroupTitle(title: "Mixing & Transitions")

                        OTST2SwitchPref(
                            title: "Smart Automix",
                            description: "Intelligently blend tracks with equal-power mixing curve while preserving seamless gapless transitions on full studio albums.",
                            icon: "waveform",
                            checked: Binding(get: { audioAutomix }, set: { enabled in
                                audioAutomix = enabled
                                if enabled {
                                    if audioOffload { audioOffload = false }
                                    if audioCrossfadeSeconds == 0 { audioCrossfadeSeconds = 5 }
                                    audioCrossfadeGapless = true
                                }
                            }))

                        OTST2CrossfadePref(
                            value: Binding(get: { audioCrossfadeSeconds }, set: { seconds in
                                if seconds > 0 && audioOffload { audioOffload = false }
                                audioCrossfadeSeconds = seconds
                                if seconds == 0 && audioAutomix { audioAutomix = false }
                            }),
                            isEnabled: true,
                            audioOffload: audioOffload,
                            onAudioOffloadDisable: { audioOffload = false })

                        if audioCrossfadeSeconds > 0 || audioAutomix {
                            OTST2SwitchPref(
                                title: "Album Gapless Playback",
                                description: "Keep continuous transitions between consecutive album tracks without crossfade.",
                                icon: "square.stack",
                                checked: $audioCrossfadeGapless)
                        }

                        OTST2SwitchPref(title: "Skip silence", icon: "forward.fill",
                                        checked: $skipSilence, isEnabled: !audioOffload)

                        OTST2SwitchPref(title: "Audio normalization", icon: "speaker.wave.2.fill",
                                        checked: $audioNormalization)

                        OTST2SwitchPref(
                            title: "Audio offload",
                            description: "Let supported devices play audio using low-power hardware decoding. Some audio processing features are disabled.",
                            icon: "gauge.medium",
                            checked: Binding(get: { audioOffload }, set: { enabled in
                                audioOffload = enabled
                                if enabled {
                                    skipSilence = false
                                    audioCrossfadeSeconds = 0
                                }
                            }))

                        OTST2SwitchPref(
                            title: "Progressive seek",
                            description: "If enabled,  Adds up 5 extra seconds incrementally on each seek skip",
                            icon: "arrow.right",
                            checked: $seekExtraSeconds)

                        OTST2SwitchPref(
                            title: "Pause when device volume is 0",
                            description: "Automatically pause music when muted and resume when unmuted",
                            icon: "speaker.slash.fill",
                            checked: $pauseOnDeviceMute)

                        OTST2SwitchPref(
                            title: "Auto-start on Bluetooth connect",
                            description: "Automatically resume playback when a Bluetooth audio device connects",
                            icon: "dot.radiowaves.left.and.right",
                            checked: $autoStartOnBluetooth)

                        OTST2SwitchPref(
                            title: "Auto resume on headphones",
                            description: "Automatically resume playing when headphones or Bluetooth reconnects",
                            icon: "headphones",
                            checked: $autoResumeOnHeadset)

                        OTST2SwitchPref(
                            title: "Loudness & Clarity Booster",
                            description: "Boost audio output volume and enhance vocal clarity",
                            icon: "speaker.wave.2.fill",
                            checked: $audioLoudnessEnhancer)

                        OTST2ListPref(
                            title: "Fast seek jump duration", icon: "forward.fill",
                            selectedValue: fastSeekDuration,
                            values: [5, 10, 15, 30],
                            valueText: { "\($0)s" },
                            onValueSelected: { fastSeekDuration = $0 })

                        OTST2PrefGroupTitle(title: "Queue")

                        OTST2SwitchPref(
                            title: "Persistent queue",
                            description: "Restore your last queue when the app starts",
                            icon: "list.bullet",
                            checked: $persistentQueue)

                        OTST2SwitchPref(
                            title: "Permanent shuffle mode",
                            description: "Keep shuffle enabled when you start a new song",
                            icon: "shuffle",
                            checked: $permanentShuffle)

                        OTST2SwitchPref(
                            title: "Auto download on like",
                            description: "Automatically download songs when you like them",
                            icon: "arrow.down.to.line",
                            checked: $autoDownloadOnLike)

                        OTST2SwitchPref(
                            title: "Auto skip to next song when error occurs",
                            description: "Ensure your continuous playback experience",
                            icon: "forward.end.fill",
                            checked: $autoSkipNextOnError)

                        OTST2PrefGroupTitle(title: "Misc")

                        OTST2SwitchPref(title: "Stop music on task clear", icon: "trash",
                                        checked: $stopMusicOnTaskClear)

                        OTST2SwitchPref(
                            title: "Keep CPU awake during playback",
                            description: "Prevents the system from interrupting music by holding a CPU wake lock",
                            icon: "bolt.fill",
                            checked: $wakelockEnabled)

                        OTST2PrefEntry(
                            title: "Symbols to split artists",
                            description: artistSeparators.map { "\"\($0)\"" }.joined(separator: "  "),
                            icon: "person.fill",
                            onClick: { separatorsDraft = artistSeparators; showArtistSeparatorsDialog = true })

                        OTST2PrefEntry(
                            title: "Playlist Tags",
                            description: "Create and manage tags for organizing playlists",
                            icon: "tag.fill",
                            onClick: {
                                if let onManageTags { onManageTags() } else { showTagsManagementDialog = true }
                            })

                        OTST2SwitchPref(
                            title: "External Downloader",
                            description: "Download songs through an external app by package name",
                            icon: "arrow.down.to.line",
                            checked: $externalDownloaderEnabled)

                        OTST2PrefEntry(
                            title: "Downloader App Package",
                            description: externalDownloaderPackage.isEmpty
                                ? "Package name of the external downloader app (e.g. com.deniscerri.ytdl)"
                                : externalDownloaderPackage,
                            icon: "puzzlepiece.extension",
                            isEnabled: externalDownloaderEnabled,
                            onClick: { showExternalDownloaderPackageDialog = true })
                    }
                    .padding(.bottom, 32)
                }
            }

            if showArtistSeparatorsDialog {
                // ArtistSeparatorsDialog dep (other batch): same save contract,
                // separators edited as one string.
                OTST2DefaultDialog(onDismiss: { showArtistSeparatorsDialog = false }) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Symbols to split artists")
                            .font(.poppins(24, weight: .semibold))
                            .foregroundStyle(OTST2Colors.onSurface)
                        Spacer().frame(height: 16)
                        TextField("", text: $separatorsDraft)
                            .font(.poppins(16))
                            .foregroundStyle(OTST2Colors.onSurface)
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .background(OTST2Colors.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } buttons: {
                    Button("Cancel") { showArtistSeparatorsDialog = false }
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTST2Colors.onSurfaceVariant)
                    Button("Save") {
                        artistSeparators = separatorsDraft
                        showArtistSeparatorsDialog = false
                    }
                    .font(.poppins(14, weight: .medium))
                    .foregroundStyle(OTST2Colors.primary)
                }
            }

            if showTagsManagementDialog {
                OTST2DefaultDialog(onDismiss: { showTagsManagementDialog = false }) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Playlist Tags")
                            .font(.poppins(24, weight: .semibold))
                            .foregroundStyle(OTST2Colors.onSurface)
                        Text("Create and manage tags for organizing playlists")
                            .font(.poppins(14))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } buttons: {
                    Button("Close") { showTagsManagementDialog = false }
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTST2Colors.primary)
                }
            }

            if showExternalDownloaderPackageDialog {
                OTST2TextFieldDialog(
                    initialText: externalDownloaderPackage,
                    onDone: { pkg in
                        externalDownloaderPackage = pkg
                        showExternalDownloaderPackageDialog = false
                    },
                    onDismiss: { showExternalDownloaderPackageDialog = false })
            }

            if showPlayerStreamClientDialog {
                // ListDialog: padding 24 card, vertical 24, horizontal 8 modifier.
                ZStack {
                    Color.black.opacity(0.5).ignoresSafeArea()
                        .onTapGesture { showPlayerStreamClientDialog = false }
                    VStack(spacing: 0) {
                        ForEach(["ANDROID_VR", "WEB_REMIX"], id: \.self) { value in
                            Button {
                                playerStreamClientRaw = value
                                showPlayerStreamClientDialog = false
                            } label: {
                                HStack(alignment: .top, spacing: 0) {
                                    Image(systemName: value == playerStreamClientRaw
                                          ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 20))
                                        .foregroundStyle(value == playerStreamClientRaw
                                                         ? OTST2Colors.primary : OTST2Colors.onSurfaceVariant)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(value == "ANDROID_VR" ? "Android VR" : "Web Remix")
                                            .font(.poppins(16))
                                            .foregroundStyle(OTST2Colors.onSurface)
                                        Spacer().frame(height: 4)
                                        Text(value == "ANDROID_VR"
                                             ? "Streams directly without signature decryption, providing maximum speed. Suitable for the majority of users."
                                             : "Extended format support at the cost of speed. JavaScript signature decryption introduces a ~5\u{2013}10 second startup delay.")
                                            .font(.poppins(14))
                                            .foregroundStyle(OTST2Colors.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.leading, 16)
                                    Spacer()
                                }
                                .padding(.horizontal, 16).padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 24)
                    .frame(maxWidth: 560)
                    .background(OTST2Colors.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 28))
                    .padding(24)
                }
            }
        }
    }
}

// MARK: - settings/PoTokenExtractionActivity.kt (337 lines)
// Parent adds UIKit import (UIPasteboard in PoTokenScreen below).
// iOS-impossible: Android WebView + BotGuard/PO_TOKEN JS extraction
// (window.ytcfg VISITOR_DATA / PO_TOKEN, JavascriptInterface "Android",
// CookieManager wipe, PoTokenGenerator cold-start/session tokens) has no
// WKWebView equivalent that YouTube accepts. Same UI shell + same
// normalize/parse/timeout logic kept; extraction is the paste path:
// sign in at the source URL in a browser, paste visitor data + GVS token,
// player token pasted or produced by the injected generator closure.
enum OTST2PoTokenExtraction {
    static let extraSourceUrl = "source_url"
    static let extraGvsToken = "gvs_token"
    static let extraPlayerToken = "player_token"
    static let extraVisitorData = "visitor_data"
    static let extraError = "error"
    static let defaultExtractUrl = "https://youtube.com/account"
    static let visitorDataJs =
        "(function(){try{return window.yt?.config_?.VISITOR_DATA || window.ytcfg?.get?.('VISITOR_DATA') || '';}catch(e){return '';}})();"
    static let poTokenJs =
        "(function(){try{var c=window.ytcfg;if(c&&c.get){var t=c.get('PO_TOKEN');if(t)return t;}var s=document.querySelectorAll('script');for(var i=0;i<s.length;i++){var m=s[i].textContent.match(/\"PO_TOKEN\":\"([^\"]+)\"/);if(m)return m[1];}return '';}catch(e){return '';}})();"

    static func normalizeHost(_ url: String) -> String {
        var host = URLComponents(string: url)?.host ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }
    static func normalizePath(_ url: String) -> String {
        var path = URLComponents(string: url)?.path ?? ""
        while path.hasSuffix("/") { path.removeLast() }
        return path.isEmpty ? "/" : path
    }
    static func isAtDestination(current: String, destination: String) -> Bool {
        if current.trimmingCharacters(in: .whitespaces).isEmpty
            || destination.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        if normalizeHost(current) != normalizeHost(destination) { return false }
        let currentPath = normalizePath(current)
        let destinationPath = normalizePath(destination)
        return currentPath == destinationPath || currentPath.hasPrefix("\(destinationPath)/")
    }
    static func parseJsResult(_ raw: String?) -> String {
        let text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return "" }
        var unwrapped = text
        if text.count >= 2 && text.first == "\"" && text.last == "\"" {
            unwrapped = String(text.dropFirst().dropLast())
        }
        return unwrapped
            .replacingOccurrences(of: "\\\\", with: "\\")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\u003C", with: "<")
            .replacingOccurrences(of: "\\u003E", with: ">")
            .replacingOccurrences(of: "\\u0026", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// PoTokenExtractionContent(targetUrl): TopAppBar "Extracting tokens from
/// URL\u{2026}", back = closeCanceled(), ExtendedFAB bottom-end padding 16
/// ("Regenerate Token" / "Generating tokens\u{2026}" + 16dp spinner),
/// canExtract = !isExtracting && isAtDestination(currentUrl, targetUrl).
struct OTST2PoTokenExtractionView: View {
    var targetUrl: String = OTST2PoTokenExtraction.defaultExtractUrl
    /// RESULT_OK extras: visitor_data / gvs_token / player_token.
    var onResult: (_ visitorData: String, _ gvsToken: String, _ playerToken: String) -> Void = { _, _, _ in }
    /// RESULT_CANCELED (+ optional EXTRA_ERROR).
    var onCancel: (_ error: String?) -> Void = { _ in }
    /// PoTokenGenerator.generateColdStartToken(visitorData, "player") dep.
    var generateColdStartToken: (_ visitorData: String, _ context: String) -> String = { _, _ in "" }
    /// PoTokenGenerator.generateSessionToken(visitor) dep (4s fallback).
    var generateSessionToken: (_ visitorData: String) -> String = { _ in "" }

    @State private var currentUrl: String = ""
    @State private var isExtracting = false
    @State private var extractedVisitorData: String? = nil
    @State private var extractedGvsToken: String? = nil
    @State private var pastedPlayerToken: String = ""
    @State private var toast: String? = nil

    private var canExtract: Bool {
        !isExtracting && OTST2PoTokenExtraction.isAtDestination(current: currentUrl, destination: targetUrl)
    }

    private func closeCanceled(error: String? = nil) {
        isExtracting = false
        onCancel(error)
    }
    private func completeIfReady() {
        guard let visitorData = extractedVisitorData, let gvsToken = extractedGvsToken else { return }
        isExtracting = false
        let playerToken = pastedPlayerToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? generateColdStartToken(visitorData, "player")
            : pastedPlayerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        onResult(visitorData, gvsToken, playerToken)
    }
    private func triggerExtraction() {
        if isExtracting { return }
        if !OTST2PoTokenExtraction.isAtDestination(current: currentUrl, destination: targetUrl) {
            toast = "Open and sign in on youtube.com/account before extracting"
            return
        }
        isExtracting = true
        // Paste path replaces the two evaluateJavascript calls; values are
        // run through the same parseJsResult unwrapping.
        let visitor = OTST2PoTokenExtraction.parseJsResult(extractedVisitorData)
        extractedVisitorData = visitor.isEmpty ? nil : visitor
        let gvs = OTST2PoTokenExtraction.parseJsResult(extractedGvsToken)
        extractedGvsToken = gvs.isEmpty ? nil : gvs
        completeIfReady()
        if !isExtracting { return }
        // postDelayed(4000): session-token fallback, else failure toast.
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if let visitor = extractedVisitorData, !visitor.isEmpty,
               (extractedGvsToken ?? "").isEmpty {
                extractedGvsToken = generateSessionToken(visitor)
                completeIfReady()
                return
            }
            if (extractedVisitorData ?? "").isEmpty || (extractedGvsToken ?? "").isEmpty {
                isExtracting = false
                toast = "Token generation failed"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            OTST2Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                OTST2TopBar(title: "Extracting tokens from URL\u{2026}",
                            onBack: { closeCanceled() }, onBackLongClick: { closeCanceled() })
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Automatic BotGuard/WebView token extraction is not available on iOS. Open the source URL, sign in, then paste the visitor data and PO tokens here.")
                            .font(.poppins(14))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                        Text("Source URL").font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTST2Colors.primary)
                        TextField(OTST2PoTokenExtraction.defaultExtractUrl, text: $currentUrl)
                            .font(.poppins(16)).foregroundStyle(OTST2Colors.onSurface)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .background(OTST2Colors.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 12))
                        pasteField(label: "Visitor Data",
                                   text: Binding(get: { extractedVisitorData ?? "" },
                                                 set: { extractedVisitorData = $0 }))
                        pasteField(label: "PO Token (GVS)",
                                   text: Binding(get: { extractedGvsToken ?? "" },
                                                 set: { extractedGvsToken = $0 }))
                        pasteField(label: "PO Token (Player)", text: $pastedPlayerToken)
                        Spacer().frame(height: 72)
                    }
                    .padding(16)
                }
            }
            Button {
                if canExtract { triggerExtraction() }
            } label: {
                HStack(spacing: 8) {
                    if isExtracting {
                        ProgressView().controlSize(.small).tint(OTST2Colors.onPrimary)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "checkmark").font(.system(size: 18))
                    }
                    Text(isExtracting ? "Generating tokens\u{2026}" : "Regenerate Token")
                        .font(.poppins(14, weight: .medium))
                }
                .foregroundStyle(canExtract ? OTST2Colors.onPrimary : OTST2Colors.onSurfaceVariant)
                .padding(.horizontal, 20).frame(height: 56)
                .background(canExtract ? OTST2Colors.primary : OTST2Colors.surfaceVariant,
                            in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .padding(16)
        }
        .onAppear { if currentUrl.isEmpty { currentUrl = targetUrl } }
        .otst2Toast($toast)
    }

    private func pasteField(label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.poppins(14, weight: .medium)).foregroundStyle(OTST2Colors.primary)
            TextField(label, text: text, axis: .vertical)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(OTST2Colors.onSurface)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .lineLimit(3...6)
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(OTST2Colors.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

// MARK: - settings/PoTokenScreen.kt (487 lines)
// PoTokenViewModel/PoTokenState (viewmodels/, dep): Idle /
// Success(gvsToken, playerToken, visitorData) / Error(message).
enum OTST2PoTokenState: Equatable {
    case idle
    case success(gvsToken: String, playerToken: String, visitorData: String)
    case error(message: String)
}
final class OTST2PoTokenViewModel: ObservableObject {
    @Published private(set) var state: OTST2PoTokenState = .idle
    func onTokensExtracted(visitorData: String, poToken: String, playerToken: String) {
        state = .success(gvsToken: poToken, playerToken: playerToken, visitorData: visitorData)
    }
    func onExtractionError(_ message: String) { state = .error(message: message) }
    func resetState() { state = .idle }
}

/// FlowRow(spacedBy 8 / 4) for the supported-clients AssistChips.
struct OTST2FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 4
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0; y += rowHeight + verticalSpacing; rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + verticalSpacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// PoTokenScreen(navController, scrollBehavior, viewModel).
/// Prefs: webClientPoTokenEnabled false, useVisitorData false,
/// poTokenSourceUrl "", poTokenGvs "", poTokenPlayer "", visitorData "",
/// innerTubeCookie "" (read-only here).
struct OTST2PoTokenScreen: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    @StateObject private var viewModel = OTST2PoTokenViewModel()
    var generateColdStartToken: (_ visitorData: String, _ context: String) -> String = { _, _ in "" }
    var generateSessionToken: (_ visitorData: String) -> String = { _ in "" }

    @AppStorage("webClientPoTokenEnabled") private var webClientPoTokenEnabled = false
    @AppStorage("useVisitorData") private var useVisitorData = false
    @AppStorage("poTokenSourceUrl") private var sourceUrl = ""
    @AppStorage("poTokenGvs") private var storedGvsToken = ""
    @AppStorage("poTokenPlayer") private var storedPlayerToken = ""
    @AppStorage("visitorData") private var storedVisitorData = ""
    @AppStorage("innerTubeCookie") private var innerTubeCookie = ""

    @State private var showRegenerateSheet = false
    @State private var showExtraction = false
    @State private var extractionUrl = OTST2PoTokenExtraction.defaultExtractUrl
    @State private var toast: String? = nil

    private let supportedClients = ["web", "mweb", "web_safari", "web_embedded", "web_creator", "web_music"]

    private var displayGvsToken: String {
        if case .success(let gvs, _, _) = viewModel.state { return gvs }
        return storedGvsToken
    }
    private var displayPlayerToken: String {
        if case .success(_, let player, _) = viewModel.state { return player }
        return storedPlayerToken
    }
    private var displayVisitorData: String {
        if case .success(_, _, let visitor) = viewModel.state { return visitor }
        return storedVisitorData
    }
    private var hasCookie: Bool { !innerTubeCookie.trimmingCharacters(in: .whitespaces).isEmpty }

    private func launchExtraction() {
        viewModel.resetState()
        extractionUrl = sourceUrl.trimmingCharacters(in: .whitespaces).isEmpty
            ? OTST2PoTokenExtraction.defaultExtractUrl : sourceUrl
        showExtraction = true
    }
    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        toast = "Token copied to clipboard"
    }

    var body: some View {
        ZStack {
            OTST2Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                OTST2TopBar(title: "PO Token Generation", onBack: onBack, onBackLongClick: onBackToMain)
                ScrollView {
                    VStack(spacing: 0) {
                        OTST2SwitchPref(
                            title: "Web Client PO Token",
                            description: "Enable PO token generation for web-based player clients",
                            icon: "key.fill",
                            checked: $webClientPoTokenEnabled)

                        if webClientPoTokenEnabled {
                            VStack(spacing: 0) {
                                OTST2PrefGroupTitle(title: "Generated Tokens")

                                OTST2SelectableTokenCard(label: "PO Token (GVS)", token: displayGvsToken,
                                                        onCopy: { copy(displayGvsToken) })
                                    .padding(.horizontal, 16).padding(.vertical, 4)
                                OTST2SelectableTokenCard(label: "PO Token (Player)", token: displayPlayerToken,
                                                        onCopy: { copy(displayPlayerToken) })
                                    .padding(.horizontal, 16).padding(.vertical, 4)
                                OTST2SelectableTokenCard(label: "Visitor Data", token: displayVisitorData,
                                                        onCopy: { copy(displayVisitorData) })
                                    .padding(.horizontal, 16).padding(.vertical, 4)

                                OTST2PrefGroupTitle(title: "Supported Clients")

                                OTST2FlowLayout(horizontalSpacing: 8, verticalSpacing: 4) {
                                    ForEach(supportedClients, id: \.self) { client in
                                        Text(client)
                                            .font(.poppins(12, weight: .medium))
                                            .foregroundStyle(OTST2Colors.onSecondaryContainer)
                                            .padding(.horizontal, 16).frame(height: 32)
                                            .background(OTST2Colors.secondaryContainer, in: Capsule())
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)

                                OTST2PrefGroupTitle(title: "Token Settings")

                                OTST2SwitchPref(
                                    title: "Use Visitor Data",
                                    description: "Use visitor data for token generation. Requires cookies to be disabled.",
                                    icon: "person.fill",
                                    checked: Binding(get: { useVisitorData }, set: { enabled in
                                        if enabled && hasCookie {
                                            toast = "Cookies must be disabled to use visitor data"
                                        } else {
                                            useVisitorData = enabled
                                        }
                                    }))

                                Spacer().frame(height: 12)

                                Button { showRegenerateSheet = true } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(.system(size: 18))
                                        Text("Re-generate").font(.poppins(14, weight: .medium))
                                    }
                                    .foregroundStyle(OTST2Colors.onPrimary)
                                    .frame(maxWidth: .infinity).frame(height: 56)
                                    .background(OTST2Colors.primary, in: RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 16)

                                Spacer().frame(height: 24)
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .animation(OTST2Anim.mediumLowSpring, value: webClientPoTokenEnabled)
                    .padding(.bottom, 32)
                }
            }
        }
        .otst2Toast($toast)
        .onChange(of: viewModel.state) { _, state in
            switch state {
            case .success(let gvs, let player, let visitor):
                storedGvsToken = gvs
                storedPlayerToken = player
                storedVisitorData = visitor
                toast = "Tokens generated successfully"
            case .error(let message):
                toast = message
            case .idle:
                break
            }
        }
        .sheet(isPresented: $showRegenerateSheet) {
            // ModalBottomSheet(skipPartiallyExpanded): padding h16 v12.
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(OTST2Colors.onSurfaceVariant.opacity(0.3))
                    .frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 12)
                Text("Source URL")
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(OTST2Colors.onSurface)
                Spacer().frame(height: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Source URL").font(.poppins(12)).foregroundStyle(OTST2Colors.primary)
                    TextField("https://youtube.com/account", text: $sourceUrl)
                        .font(.poppins(16)).foregroundStyle(OTST2Colors.onSurface)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(OTST2Colors.outline, lineWidth: 1))
                }
                Spacer().frame(height: 16)
                Button {
                    showRegenerateSheet = false
                    launchExtraction()
                } label: {
                    Text("Regenerate Token")
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTST2Colors.onPrimary)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(OTST2Colors.primary, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                Spacer().frame(height: 24)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTST2Colors.surfaceContainer)
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(32)
            .presentationDragIndicator(.hidden)
        }
        .fullScreenCover(isPresented: $showExtraction) {
            OTST2PoTokenExtractionView(
                targetUrl: extractionUrl,
                onResult: { visitorData, gvsToken, playerToken in
                    showExtraction = false
                    if !gvsToken.trimmingCharacters(in: .whitespaces).isEmpty
                        && !playerToken.trimmingCharacters(in: .whitespaces).isEmpty
                        && !visitorData.trimmingCharacters(in: .whitespaces).isEmpty {
                        viewModel.onTokensExtracted(visitorData: visitorData, poToken: gvsToken,
                                                    playerToken: playerToken)
                    } else {
                        viewModel.onExtractionError("Token generation failed")
                    }
                },
                onCancel: { error in
                    showExtraction = false
                    if let error, !error.trimmingCharacters(in: .whitespaces).isEmpty {
                        viewModel.onExtractionError(error)
                    }
                },
                generateColdStartToken: generateColdStartToken,
                generateSessionToken: generateSessionToken)
        }
    }
}

/// SelectableTokenCard: shapes.medium (12), tonalElevation 2,
/// surfaceContainerLow, padding 16, label labelMedium primary, 6dp gap,
/// monospace bodySmall selectable, maxLines 3 ellipsis, blank -> "\u{2014}",
/// copy IconButton 20dp when token non-blank.
struct OTST2SelectableTokenCard: View {
    var label: String
    var token: String
    var onCopy: () -> Void = {}
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.poppins(12, weight: .medium))
                    .foregroundStyle(OTST2Colors.primary)
                Spacer().frame(height: 6)
                Text(token.trimmingCharacters(in: .whitespaces).isEmpty ? "\u{2014}" : token)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(token.trimmingCharacters(in: .whitespaces).isEmpty
                                     ? OTST2Colors.onSurfaceVariant : OTST2Colors.onSurface)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !token.trimmingCharacters(in: .whitespaces).isEmpty {
                Spacer().frame(width: 8)
                OTST2IconButton(systemName: "doc.on.doc", size: 20,
                                tint: OTST2Colors.onSurfaceVariant,
                                onClick: onCopy, onLongClick: onCopy)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(OTST2Colors.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - settings/PrivacySettings.kt (212 lines)
// Prefs: pauseListenHistory false, pauseSearchHistory false,
// disableScreenshot false. database.clearListenHistory()/clearSearchHistory()
// injected. iOS cannot block screenshots system-wide (Android FLAG_SECURE);
// the toggle is stored exactly as Android, enforcement is app-side only.
struct OTST2PrivacySettings: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onClearListenHistory: () -> Void = {}
    var onClearSearchHistory: () -> Void = {}

    @AppStorage("pauseListenHistory") private var pauseListenHistory = false
    @AppStorage("pauseSearchHistory") private var pauseSearchHistory = false
    @AppStorage("disableScreenshot") private var disableScreenshot = false

    @State private var showClearListenHistoryDialog = false
    @State private var showClearSearchHistoryDialog = false

    var body: some View {
        ZStack {
            OTST2Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                OTST2TopBar(title: "Privacy", onBack: onBack, onBackLongClick: onBackToMain)
                ScrollView {
                    VStack(spacing: 0) {
                        OTST2PrefGroupTitle(title: "Listen history")
                        OTST2SwitchPref(title: "Pause listen history", icon: "clock.arrow.circlepath",
                                        checked: $pauseListenHistory)
                        OTST2PrefEntry(title: "Clear listen history", icon: "trash",
                                       onClick: { showClearListenHistoryDialog = true })

                        OTST2PrefGroupTitle(title: "Search history")
                        OTST2SwitchPref(title: "Pause search history", icon: "magnifyingglass",
                                        checked: $pauseSearchHistory)
                        OTST2PrefEntry(title: "Clear search history", icon: "xmark.bin",
                                       onClick: { showClearSearchHistoryDialog = true })

                        OTST2PrefGroupTitle(title: "Misc")
                        OTST2SwitchPref(
                            title: "Disable screenshot",
                            description: "When this option is on, screenshots and the app's view in Recents are disabled.",
                            icon: "camera.viewfinder",
                            checked: $disableScreenshot)
                    }
                    .padding(.bottom, 32)
                }
            }

            if showClearListenHistoryDialog {
                OTST2DefaultDialog(onDismiss: { showClearListenHistoryDialog = false }) {
                    Text("Are you sure you want to clear all listen history?")
                        .font(.poppins(16))
                        .foregroundStyle(OTST2Colors.onSurface)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } buttons: {
                    Button("Cancel") { showClearListenHistoryDialog = false }
                        .font(.poppins(14, weight: .medium)).foregroundStyle(OTST2Colors.primary)
                    Button("OK") {
                        showClearListenHistoryDialog = false
                        onClearListenHistory()
                    }
                    .font(.poppins(14, weight: .medium)).foregroundStyle(OTST2Colors.primary)
                }
            }

            if showClearSearchHistoryDialog {
                OTST2DefaultDialog(onDismiss: { showClearSearchHistoryDialog = false }) {
                    Text("Are you sure you want to clear all search history?")
                        .font(.poppins(16))
                        .foregroundStyle(OTST2Colors.onSurface)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } buttons: {
                    Button("Cancel") { showClearSearchHistoryDialog = false }
                        .font(.poppins(14, weight: .medium)).foregroundStyle(OTST2Colors.primary)
                    Button("OK") {
                        showClearSearchHistoryDialog = false
                        onClearSearchHistory()
                    }
                    .font(.poppins(14, weight: .medium)).foregroundStyle(OTST2Colors.primary)
                }
            }
        }
    }
}

// MARK: - settings/SettingsComponents.kt (546 lines)
// Press scale/bgAlpha via DragGesture(minimumDistance: 0) (collectIsPressed).
struct OTST2PressState: ViewModifier {
    @Binding var pressed: Bool
    func body(content: Content) -> some View {
        content.simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in pressed = true }
            .onEnded { _ in pressed = false })
    }
}

/// SettingsProfileHeader: HeroCardCornerRadius 24, surfaceContainerLow,
/// primary 0.10 -> tertiary 0.06 -> transparent gradient, padding h20 v22,
/// hero icon 56 radius 18 gradient 0.14/0.10 inner 30, gap 16, column gap 4,
/// headlineSmall Bold app name, version pill radius 8 primary 0.10
/// labelSmall Medium padding h8 v3. BuildConfig.VERSION_NAME = 3.1.29.
struct OTST2SettingsProfileHeader: View {
    var versionName: String = "3.1.29"
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 30))
                .foregroundStyle(OTST2Colors.primary)
                .frame(width: OTST2SettingsDimensions.heroIconSize,
                       height: OTST2SettingsDimensions.heroIconSize)
                .background(
                    LinearGradient(colors: [OTST2Colors.primary.opacity(0.14),
                                            OTST2Colors.tertiary.opacity(0.10)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18))
            VStack(alignment: .leading, spacing: 4) {
                Text("OpenTune PC")
                    .font(.poppins(24, weight: .bold))
                    .foregroundStyle(OTST2Colors.onSurface)
                Text("v\(versionName)")
                    .font(.poppins(11, weight: .medium))
                    .foregroundStyle(OTST2Colors.primary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(OTST2Colors.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }
            Spacer()
        }
        .padding(.horizontal, 20).padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                OTST2Colors.surfaceContainerLow
                LinearGradient(colors: [OTST2Colors.primary.opacity(0.10),
                                        OTST2Colors.tertiary.opacity(0.06), Color.clear],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            },
            in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.heroCardCornerRadius))
        .clipShape(RoundedRectangle(cornerRadius: OTST2SettingsDimensions.heroCardCornerRadius))
    }
}

/// SettingsPermissionBanner: BannerCardCornerRadius 20, horizontal gradient
/// primary 0.12 -> transparent, padding 16, banner icon 44 circle primary
/// 0.12 inner 22, spacer 14, column gap 2 titleSmall SemiBold 1 line /
/// bodySmall 2 lines, spacer 12, Allow button radius 12 primary
/// padding h16 v8 labelMedium SemiBold.
struct OTST2SettingsPermissionBanner: View {
    var onRequestPermission: () -> Void = {}
    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: OTST2SettingsDimensions.bannerIconInnerSize))
                .foregroundStyle(OTST2Colors.primary)
                .frame(width: OTST2SettingsDimensions.bannerIconSize,
                       height: OTST2SettingsDimensions.bannerIconSize)
                .background(OTST2Colors.primary.opacity(0.12), in: Circle())
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text("Allow OpenTune to work best")
                    .font(.poppins(14, weight: .semibold))
                    .foregroundStyle(OTST2Colors.onSurface)
                    .lineLimit(1)
                Text("We use a few permissions to play and manage your music reliably. You can change these anytime in system settings.")
                    .font(.poppins(12))
                    .foregroundStyle(OTST2Colors.onSurfaceVariant)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 12)
            Button(action: onRequestPermission) {
                Text("Allow")
                    .font(.poppins(12, weight: .semibold))
                    .foregroundStyle(OTST2Colors.onPrimary)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(OTST2Colors.primary, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                OTST2Colors.surfaceContainerLow
                LinearGradient(colors: [OTST2Colors.primary.opacity(0.12), Color.clear],
                               startPoint: .leading, endPoint: .trailing)
            },
            in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.bannerCardCornerRadius))
        .clipShape(RoundedRectangle(cornerRadius: OTST2SettingsDimensions.bannerCardCornerRadius))
    }
}

/// SettingsUpdateBanner: press scale 0.97, gradient tertiary 0.14 ->
/// primary 0.08 -> transparent diagonal, padding 16, icon 44 circle
/// gradient 0.16/0.12 inner 22, spacer 14, titleSmall SemiBold /
/// bodySmall tertiary Medium "v<latest>", arrow circle 32 primary 0.10
/// icon 18.
struct OTST2SettingsUpdateBanner: View {
    var latestVersion: String
    var onClick: () -> Void = {}
    @State private var pressed = false
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: OTST2SettingsDimensions.bannerIconInnerSize))
                    .foregroundStyle(OTST2Colors.primary)
                    .frame(width: OTST2SettingsDimensions.bannerIconSize,
                           height: OTST2SettingsDimensions.bannerIconSize)
                    .background(
                        LinearGradient(colors: [OTST2Colors.tertiary.opacity(0.16),
                                                OTST2Colors.primary.opacity(0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: Circle())
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 2) {
                    Text("New version available")
                        .font(.poppins(14, weight: .semibold))
                        .foregroundStyle(OTST2Colors.onSurface)
                    Text("v\(latestVersion)")
                        .font(.poppins(12, weight: .medium))
                        .foregroundStyle(OTST2Colors.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.system(size: 18))
                    .foregroundStyle(OTST2Colors.primary)
                    .frame(width: 32, height: 32)
                    .background(OTST2Colors.primary.opacity(0.10), in: Circle())
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(
                ZStack {
                    OTST2Colors.surfaceContainerLow
                    LinearGradient(colors: [OTST2Colors.tertiary.opacity(0.14),
                                            OTST2Colors.primary.opacity(0.08), Color.clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                },
                in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.bannerCardCornerRadius))
            .clipShape(RoundedRectangle(cornerRadius: OTST2SettingsDimensions.bannerCardCornerRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(pressed ? OTST2SettingsAnimations.pressScale : 1)
        .animation(OTST2Anim.pressSpring, value: pressed)
        .modifier(OTST2PressState(pressed: $pressed))
    }
}

/// SettingsSearchEmpty: GroupCardCornerRadius 16, padding 32, gap 12,
/// icon circle 56 surfaceContainerHighest icon 24, titleMedium SemiBold,
/// bodySmall onSurfaceVariant.
struct OTST2SettingsSearchEmpty: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24))
                .foregroundStyle(OTST2Colors.onSurfaceVariant)
                .frame(width: 56, height: 56)
                .background(OTST2Colors.surfaceContainerHighest, in: Circle())
            Text("No results found")
                .font(.poppins(16, weight: .semibold))
                .foregroundStyle(OTST2Colors.onSurface)
            Text("Try a different search term")
                .font(.poppins(12))
                .foregroundStyle(OTST2Colors.onSurfaceVariant)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(OTST2Colors.surfaceContainerLow,
                    in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.groupCardCornerRadius))
    }
}

/// SettingsGroupCard: uppercase labelSmall SemiBold letterSpacing x1.2,
/// onSurfaceVariant, header padding h20 v6; card radius 16
/// surfaceContainerLow, rows with divider except last.
struct OTST2SettingsGroupCard: View {
    var group: OTST2SettingsGroup
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(group.title.uppercased())
                .font(.poppins(11, weight: .semibold))
                .tracking(0.6) // labelSmall letterSpacing 0.5sp * 1.2
                .foregroundStyle(OTST2Colors.onSurfaceVariant)
                .padding(.horizontal, OTST2SettingsDimensions.sectionHeaderHorizontalPadding)
                .padding(.vertical, OTST2SettingsDimensions.sectionHeaderBottomPadding)
            VStack(spacing: 0) {
                ForEach(Array(group.items.enumerated()), id: \.offset) { index, item in
                    OTST2SettingsRow(item: item, showDivider: index < group.items.count - 1)
                }
            }
            .background(OTST2Colors.surfaceContainerLow,
                        in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.groupCardCornerRadius))
            .clipShape(RoundedRectangle(cornerRadius: OTST2SettingsDimensions.groupCardCornerRadius))
        }
    }
}

/// SettingsRow: press scale 0.98 + primary bg alpha 0.06, padding h16 v14,
/// icon box 36 radius 12 accent 0.12 inner 20, update badge 8 error,
/// spacer 14, title bodyLarge Medium, subtitle gap 1 bodySmall 1 line
/// (accent when update), badge pill radius 8 surfaceContainerHighest
/// labelSmall padding h8 v4 spacer 6, spacer 4, chevron 18
/// onSurfaceVariant 0.3; divider 0.5 indent 60 outlineVariant 0.3.
struct OTST2SettingsRow: View {
    var item: OTST2SettingsItem
    var showDivider: Bool
    @State private var pressed = false
    private var effectiveAccent: Color { item.accentColor ?? OTST2Colors.primary }
    var body: some View {
        VStack(spacing: 0) {
            Button(action: item.onClick) {
                HStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: item.icon)
                            .font(.system(size: OTST2SettingsDimensions.rowIconInnerSize))
                            .foregroundStyle(effectiveAccent)
                            .frame(width: OTST2SettingsDimensions.rowIconSize,
                                   height: OTST2SettingsDimensions.rowIconSize)
                            .background(effectiveAccent.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.rowIconCornerRadius))
                        if item.showUpdateIndicator {
                            Circle().fill(OTST2Colors.error).frame(width: 8, height: 8)
                                .offset(x: 2, y: -2)
                        }
                    }
                    Spacer().frame(width: 14)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.title)
                            .font(.poppins(16, weight: .medium))
                            .foregroundStyle(OTST2Colors.onSurface)
                            .multilineTextAlignment(.leading)
                        if let subtitle = item.subtitle {
                            Spacer().frame(height: 1)
                            Text(subtitle)
                                .font(.poppins(12))
                                .foregroundStyle(item.showUpdateIndicator
                                                 ? effectiveAccent : OTST2Colors.onSurfaceVariant)
                                .lineLimit(1)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let badge = item.badge {
                        Spacer().frame(width: 6)
                        Text(badge)
                            .font(.poppins(11))
                            .foregroundStyle(OTST2Colors.onSurfaceVariant)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(OTST2Colors.surfaceContainerHighest,
                                        in: RoundedRectangle(cornerRadius: 8))
                    }
                    Spacer().frame(width: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: OTST2SettingsDimensions.chevronSize))
                        .foregroundStyle(OTST2Colors.onSurfaceVariant.opacity(0.3))
                }
                .padding(.horizontal, OTST2SettingsDimensions.rowHorizontalPadding)
                .padding(.vertical, OTST2SettingsDimensions.rowVerticalPadding)
                .frame(maxWidth: .infinity)
                .background(OTST2Colors.primary.opacity(pressed ? 0.06 : 0))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(OTST2Anim.pressSpring, value: pressed)
            .modifier(OTST2PressState(pressed: $pressed))
            if showDivider {
                Rectangle()
                    .fill(OTST2Colors.outlineVariant.opacity(0.3))
                    .frame(height: OTST2SettingsDimensions.dividerThickness)
                    .padding(.leading, OTST2SettingsDimensions.dividerStartIndent)
            }
        }
    }
}

// MARK: - settings/SettingsDataBuilders.kt (381 lines)
// navController.navigate(route) -> injected onNavigate(route); every click
// first calls resetSearch(). Default-links item: Android
// ACTION_APP_OPEN_BY_DEFAULT_SETTINGS intent -> injected onOpenDefaultLinks
// (iOS: app Settings page), failure Toast "Couldn't open app settings".
enum OTST2SettingsDataBuilders {
    static func buildQuickActions(onNavigate: @escaping (String) -> Void = { _ in },
                                  resetSearch: @escaping () -> Void = {}) -> [OTST2SettingsQuickAction] {
        [
            OTST2SettingsQuickAction(icon: "paintpalette.fill", label: "Appearance",
                                     onClick: { resetSearch(); onNavigate("settings/appearance") },
                                     accentColor: OTST2Colors.primary),
            OTST2SettingsQuickAction(icon: "play.fill", label: "Player and audio",
                                     onClick: { resetSearch(); onNavigate("settings/player") },
                                     accentColor: OTST2Colors.tertiary),
            OTST2SettingsQuickAction(icon: "internaldrive.fill", label: "Storage",
                                     onClick: { resetSearch(); onNavigate("settings/storage") },
                                     accentColor: OTST2Colors.secondary),
            OTST2SettingsQuickAction(icon: "lock.shield.fill", label: "Privacy",
                                     onClick: { resetSearch(); onNavigate("settings/privacy") },
                                     accentColor: OTST2Colors.error),
        ]
    }

    static func buildIntegrationActions(onNavigate: @escaping (String) -> Void = { _ in },
                                        resetSearch: @escaping () -> Void = {}) -> [OTST2SettingsIntegrationAction] {
        [
            OTST2SettingsIntegrationAction(icon: "moon.fill", label: "AOD",
                                           onClick: { resetSearch(); onNavigate("settings/appearance/always_on_display") },
                                           accentColor: OTST2Colors.argb(0xFFE3F2FD)),
            OTST2SettingsIntegrationAction(icon: "bubble.left.and.bubble.right.fill", label: "Discord",
                                           onClick: { resetSearch(); onNavigate("settings/discord") },
                                           accentColor: OTST2Colors.argb(0xFF5865F2)),
            OTST2SettingsIntegrationAction(icon: "puzzlepiece.extension", label: "Integration",
                                           onClick: { resetSearch(); onNavigate("settings/integration") },
                                           accentColor: OTST2Colors.secondary),
            OTST2SettingsIntegrationAction(icon: "flame.fill", label: "OpenTune Music Together",
                                           onClick: { resetSearch(); onNavigate("settings/music_together") },
                                           accentColor: OTST2Colors.tertiary),
            OTST2SettingsIntegrationAction(icon: "sparkles", label: "OpenTune AI",
                                           onClick: { resetSearch(); onNavigate("ai_assistant") },
                                           accentColor: OTST2Colors.primary),
        ]
    }

    static func buildSettingsGroups(onNavigate: @escaping (String) -> Void = { _ in },
                                    isAndroid12OrLater: Bool = true,
                                    hasUpdate: Bool = false,
                                    versionName: String = "3.1.29",
                                    onOpenDefaultLinks: @escaping () -> Bool = { true },
                                    onToast: @escaping (String) -> Void = { _ in },
                                    resetSearch: @escaping () -> Void = {}) -> [OTST2SettingsGroup] {
        var groups: [OTST2SettingsGroup] = []
        groups.append(OTST2SettingsGroup(title: "User Interface", items: [
            OTST2SettingsItem(icon: "paintpalette.fill", title: "Appearance", subtitle: "Dark theme",
                              accentColor: OTST2Colors.primary,
                              keywords: ["theme", "palette", "material you", "dynamic color", "font", "ui"],
                              onClick: { resetSearch(); onNavigate("settings/appearance") }),
        ]))
        groups.append(OTST2SettingsGroup(title: "Player & Content", items: [
            OTST2SettingsItem(icon: "play.fill", title: "Player and audio", subtitle: "Audio quality",
                              accentColor: OTST2Colors.tertiary,
                              keywords: ["audio", "playback", "volume", "quality", "equalizer", "crossfade"],
                              onClick: { resetSearch(); onNavigate("settings/player") }),
            OTST2SettingsItem(icon: "globe", title: "Content", subtitle: "Default content language",
                              accentColor: OTST2Colors.secondary,
                              keywords: ["language", "content", "lyrics", "translation", "region"],
                              onClick: { resetSearch(); onNavigate("settings/content") }),
        ]))
        groups.append(OTST2SettingsGroup(title: "Privacy & Security", items: [
            OTST2SettingsItem(icon: "lock.shield.fill", title: "Privacy", subtitle: "Pause listen history",
                              accentColor: OTST2Colors.error,
                              keywords: ["privacy", "history", "tracking", "security", "permissions"],
                              onClick: { resetSearch(); onNavigate("settings/privacy") }),
        ]))
        groups.append(OTST2SettingsGroup(title: "Storage & Data", items: [
            OTST2SettingsItem(icon: "internaldrive.fill", title: "Storage", subtitle: "Cache",
                              accentColor: OTST2Colors.secondary,
                              keywords: ["storage", "cache", "offline", "downloads", "cleanup"],
                              onClick: { resetSearch(); onNavigate("settings/storage") }),
            OTST2SettingsItem(icon: "arrow.counterclockwise", title: "Backup and restore", subtitle: "Backup",
                              accentColor: OTST2Colors.tertiary,
                              keywords: ["backup", "restore", "import", "export", "migration"],
                              onClick: { resetSearch(); onNavigate("settings/backup_restore") }),
        ]))
        groups.append(OTST2SettingsGroup(title: "Integrations", items: [
            OTST2SettingsItem(icon: "car.fill", title: "Android Auto",
                              subtitle: "Allow OpenTune to appear in Android Auto",
                              accentColor: OTST2Colors.primary,
                              keywords: ["android auto", "car", "automotive", "vehicle", "driving"],
                              onClick: { resetSearch(); onNavigate("settings/android_auto") }),
        ]))
        groups.append(OTST2SettingsGroup(title: "Always On Display", items: [
            OTST2SettingsItem(icon: "moon.fill", title: "Always On Display", subtitle: "Always On Display",
                              accentColor: OTST2Colors.primary,
                              keywords: ["AOD", "Always On Display", "Display"],
                              onClick: { resetSearch(); onNavigate("settings/appearance/always_on_display") }),
        ]))
        var systemItems: [OTST2SettingsItem] = []
        if isAndroid12OrLater {
            systemItems.append(OTST2SettingsItem(
                icon: "link", title: "Open supported links", subtitle: "Open supported link by default",
                accentColor: OTST2Colors.primary,
                keywords: ["links", "deeplink", "default", "supported links"],
                onClick: {
                    resetSearch()
                    if !onOpenDefaultLinks() { onToast("Couldn't open app settings") }
                }))
        }
        systemItems.append(OTST2SettingsItem(
            icon: "flask.fill", title: "Experimental Settings", subtitle: "Misc",
            accentColor: OTST2Colors.tertiary,
            keywords: ["experimental", "debug", "developer", "labs", "internal"],
            onClick: { resetSearch(); onNavigate("settings/misc") }))
        systemItems.append(OTST2SettingsItem(
            icon: "arrow.triangle.2.circlepath", title: "Updates",
            subtitle: hasUpdate ? "New version available" : versionName,
            showUpdateIndicator: hasUpdate,
            accentColor: hasUpdate ? OTST2Colors.tertiary : OTST2Colors.primary,
            keywords: ["update", "version", "release", "changelog"],
            onClick: { resetSearch(); onNavigate("settings/update") }))
        systemItems.append(OTST2SettingsItem(
            icon: "info.circle.fill", title: "About", subtitle: "OpenTune",
            accentColor: OTST2Colors.onSurfaceVariant,
            keywords: ["about", "app info", "license", "contributors"],
            onClick: { resetSearch(); onNavigate("settings/about") }))
        groups.append(OTST2SettingsGroup(title: "System & About", items: systemItems))
        return groups
    }

    static func buildInternalItems(onNavigate: @escaping (String) -> Void = { _ in },
                                   resetSearch: @escaping () -> Void = {}) -> [OTST2SettingsItem] {
        [
            OTST2SettingsItem(icon: "paintpalette.fill", title: "Theme Creator",
                              subtitle: "Tune colors, preview the result, then export or import.",
                              accentColor: OTST2Colors.primary,
                              keywords: ["theme", "creator", "seed", "material", "palette", "import", "export"],
                              onClick: { resetSearch(); onNavigate("settings/appearance/theme_creator") }),
            OTST2SettingsItem(icon: "paintpalette.fill", title: "Customize colors", subtitle: "Appearance",
                              accentColor: OTST2Colors.primary,
                              keywords: ["palette", "color", "accent", "tone", "dynamic color"],
                              onClick: { resetSearch(); onNavigate("settings/appearance/palette_picker") }),
            OTST2SettingsItem(icon: "photo.fill", title: "Customize background", subtitle: "Appearance",
                              accentColor: OTST2Colors.secondary,
                              keywords: ["background", "wallpaper", "image", "blur", "gradient"],
                              onClick: { resetSearch(); onNavigate("customize_background") }),
            OTST2SettingsItem(icon: "bubble.left.and.bubble.right.fill", title: "Discord Integration",
                              subtitle: "Integration",
                              accentColor: OTST2Colors.argb(0xFF5865F2),
                              keywords: ["discord", "rpc", "rich presence", "status", "activity"],
                              onClick: { resetSearch(); onNavigate("settings/discord") }),
            OTST2SettingsItem(icon: "lock.shield.fill", title: "Login with token", subtitle: "Discord",
                              accentColor: OTST2Colors.argb(0xFF5865F2),
                              keywords: ["token", "login", "authentication", "discord login"],
                              onClick: { resetSearch(); onNavigate("settings/discord/login") }),
            OTST2SettingsItem(icon: "flask.fill", title: "Experimental Features",
                              subtitle: "Advanced or experimental Discord options (moved to separate screen)",
                              accentColor: OTST2Colors.tertiary,
                              keywords: ["experimental", "labs", "advanced", "discord experimental", "internal"],
                              onClick: { resetSearch(); onNavigate("settings/discord/experimental") }),
            OTST2SettingsItem(icon: "puzzlepiece.extension", title: "Last.fm Integration", subtitle: "Integration",
                              accentColor: OTST2Colors.secondary,
                              keywords: ["lastfm", "last.fm", "scrobble", "listening history"],
                              onClick: { resetSearch(); onNavigate("settings/lastfm") }),
            OTST2SettingsItem(icon: "flame.fill", title: "OpenTune Music Together", subtitle: "Integration",
                              accentColor: OTST2Colors.tertiary,
                              keywords: ["together", "session", "sync", "party", "join", "host"],
                              onClick: { resetSearch(); onNavigate("settings/music_together") }),
        ]
    }
}

// MARK: - settings/SettingsDimensions.kt (73 lines)
enum OTST2SettingsDimensions {
    static let groupCardCornerRadius: CGFloat = 16
    static let quickActionCardCornerRadius: CGFloat = 20
    static let integrationPillCornerRadius: CGFloat = 14
    static let bannerCardCornerRadius: CGFloat = 20
    static let heroCardCornerRadius: CGFloat = 24
    static let rowIconCornerRadius: CGFloat = 12

    static let screenHorizontalPadding: CGFloat = 16
    static let cardInternalPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 14
    static let rowVerticalPadding: CGFloat = 14
    static let rowHorizontalPadding: CGFloat = 16

    static let rowIconSize: CGFloat = 36
    static let rowIconInnerSize: CGFloat = 20
    static let quickActionIconSize: CGFloat = 40
    static let quickActionIconInnerSize: CGFloat = 22
    static let heroIconSize: CGFloat = 56
    static let heroIconInnerSize: CGFloat = 30
    static let integrationIconSize: CGFloat = 28
    static let integrationIconInnerSize: CGFloat = 16
    static let bannerIconSize: CGFloat = 44
    static let bannerIconInnerSize: CGFloat = 22
    static let chevronSize: CGFloat = 18

    static let dividerThickness: CGFloat = 0.5
    static let dividerStartIndent: CGFloat = 60

    static let sectionHeaderBottomPadding: CGFloat = 6
    static let sectionHeaderHorizontalPadding: CGFloat = 20

    static let quickActionTileAspectRatio: CGFloat = 1.4

    static let compactColumns = 2
    static let mediumColumns = 4
    static let expandedColumns = 4

    static let mediumPaneLeftWeight: CGFloat = 0.42
    static let mediumPaneRightWeight: CGFloat = 0.58
    static let expandedListPaneWidth: CGFloat = 380
}

enum OTST2SettingsAnimations {
    static let pressScale: CGFloat = 0.97
    static let tilePressScale: CGFloat = 0.94
    static let pillPressScale: CGFloat = 0.95
    static let iconPressRotation: Double = 5
    static let pillPressLift: CGFloat = -2

    static let entranceFadeDuration = 300
    static let entranceSlideDuration = 350
    static let staggerDelayPerItem = 80
    static let exitFadeDuration = 200

    /// pressSpring() = spring(stiffness = Spring.StiffnessHigh)
    static let pressSpring = OTST2Anim.pressSpring
    /// entranceSpring() = spring(StiffnessLow, dampingRatio 0.85)
    static let entranceSpring = OTST2Anim.entranceSpring
}

// MARK: - settings/SettingsIntegrations.kt (116 lines)
/// SettingsIntegrationsSection: LazyRow spacedBy 10, key = label.
struct OTST2SettingsIntegrationsSection: View {
    var integrations: [OTST2SettingsIntegrationAction]
    var body: some View {
        if !integrations.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(integrations, id: \.label) { action in
                        OTST2IntegrationPill(action: action)
                    }
                }
            }
        }
    }
}

/// IntegrationPill: press scale 0.95 + lift -2 (StiffnessMedium),
/// radius 14 surfaceContainerLow, padding h14 v10 gap 10, icon box 28
/// radius 8 accent 0.12 inner 16, labelLarge Medium 1 line.
struct OTST2IntegrationPill: View {
    var action: OTST2SettingsIntegrationAction
    @State private var pressed = false
    var body: some View {
        Button(action: action.onClick) {
            HStack(spacing: 10) {
                Image(systemName: action.icon)
                    .font(.system(size: OTST2SettingsDimensions.integrationIconInnerSize))
                    .foregroundStyle(action.accentColor)
                    .frame(width: OTST2SettingsDimensions.integrationIconSize,
                           height: OTST2SettingsDimensions.integrationIconSize)
                    .background(action.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                Text(action.label)
                    .font(.poppins(14, weight: .medium))
                    .foregroundStyle(OTST2Colors.onSurface)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(OTST2Colors.surfaceContainerLow,
                        in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.integrationPillCornerRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(pressed ? OTST2SettingsAnimations.pillPressScale : 1)
        .offset(y: pressed ? OTST2SettingsAnimations.pillPressLift : 0)
        .animation(OTST2Anim.pressSpring, value: pressed)
        .modifier(OTST2PressState(pressed: $pressed))
    }
}

// MARK: - settings/SettingsLayout.kt (630 lines)
enum OTST2SettingsLayoutMode {
    case compact, medium, expanded
    /// WindowSizeClass breakpoints: MEDIUM 600dp, EXPANDED 840dp.
    static func resolve(width: CGFloat) -> OTST2SettingsLayoutMode {
        if width >= 840 { return .expanded }
        if width >= 600 { return .medium }
        return .compact
    }
}

struct OTST2SettingsContentState {
    var quickActions: [OTST2SettingsQuickAction]
    var integrations: [OTST2SettingsIntegrationAction]
    var groups: [OTST2SettingsGroup]
    var internalGroup: OTST2SettingsGroup?
    var showPermissionBanner: Bool
    var showUpdateBanner: Bool
    var latestVersion: String
    var isSearchActive: Bool
    var hasSearchResults: Bool
    var onRequestPermission: () -> Void = {}
    var onUpdateClick: () -> Void = {}
}

/// AdaptiveSettingsLayout: entrance sequence hero(50ms) -> banner(60) ->
/// quickActions(60) -> integrations(70) -> categories(70), entranceSpring;
/// banner exit fadeOut+shrink tween 300; group stagger index*80ms tween 350
/// slide from height/5. LazyColumn contentPadding top=topPadding bottom=32.
struct OTST2AdaptiveSettingsLayout: View {
    var state: OTST2SettingsContentState
    var topPadding: CGFloat = 0
    @State private var heroVisible = false
    @State private var bannerVisible = false
    @State private var quickActionsVisible = false
    @State private var integrationsVisible = false
    @State private var categoriesVisible = false

    var body: some View {
        GeometryReader { geo in
            let layoutMode = OTST2SettingsLayoutMode.resolve(width: geo.size.width)
            let quickActionColumns: Int = {
                switch layoutMode {
                case .compact: return OTST2SettingsDimensions.compactColumns
                case .medium: return OTST2SettingsDimensions.mediumColumns
                case .expanded: return OTST2SettingsDimensions.expandedColumns
                }
            }()
            Group {
                switch layoutMode {
                case .compact:
                    compactLayout(quickActionColumns: quickActionColumns)
                case .medium:
                    twoPaneLayout(leftWidth: (geo.size.width - OTST2SettingsDimensions.screenHorizontalPadding * 3)
                                  * OTST2SettingsDimensions.mediumPaneLeftWeight)
                case .expanded:
                    twoPaneLayout(leftWidth: OTST2SettingsDimensions.expandedListPaneWidth)
                }
            }
        }
        .task {
            func step(_ ms: UInt64, _ apply: () -> Void) async {
                try? await Task.sleep(nanoseconds: ms * 1_000_000)
                withAnimation(OTST2SettingsAnimations.entranceSpring) { apply() }
            }
            await step(50) { heroVisible = true }
            await step(60) { bannerVisible = true }
            await step(60) { quickActionsVisible = true }
            await step(70) { integrationsVisible = true }
            await step(70) { categoriesVisible = true }
        }
    }

    private var pad: CGFloat { OTST2SettingsDimensions.screenHorizontalPadding }
    private var spacing: CGFloat { OTST2SettingsDimensions.sectionSpacing }

    @ViewBuilder private func hero(horizontalPad: Bool) -> some View {
        if heroVisible {
            OTST2SettingsProfileHeader()
                .padding(.horizontal, horizontalPad ? pad : 0)
                .padding(.top, 4).padding(.bottom, spacing)
                .transition(.opacity.combined(with: .offset(y: -20)))
        }
    }
    @ViewBuilder private func banners(horizontalPad: Bool) -> some View {
        if !state.isSearchActive {
            if bannerVisible && state.showPermissionBanner {
                OTST2SettingsPermissionBanner(onRequestPermission: state.onRequestPermission)
                    .padding(.horizontal, horizontalPad ? pad : 0)
                    .padding(.bottom, spacing)
                    .transition(.opacity)
            }
            if bannerVisible && state.showUpdateBanner {
                OTST2SettingsUpdateBanner(latestVersion: state.latestVersion, onClick: state.onUpdateClick)
                    .padding(.horizontal, horizontalPad ? pad : 0)
                    .padding(.bottom, spacing)
                    .transition(.opacity)
            }
        }
    }
    @ViewBuilder private func quickActions(columns: Int, horizontalPad: Bool) -> some View {
        if !state.quickActions.isEmpty && quickActionsVisible {
            OTST2SettingsQuickActionsSection(actions: state.quickActions, columns: columns)
                .padding(.horizontal, horizontalPad ? pad : 0)
                .padding(.bottom, spacing)
                .transition(.opacity.combined(with: .offset(y: 24)))
        }
    }
    @ViewBuilder private func integrations(horizontalPad: Bool) -> some View {
        if !state.integrations.isEmpty && integrationsVisible {
            OTST2SettingsIntegrationsSection(integrations: state.integrations)
                .padding(.horizontal, horizontalPad ? pad : 0)
                .padding(.bottom, spacing)
                .transition(.opacity.combined(with: .offset(y: 24)))
        }
    }
    @ViewBuilder private func groupsList(horizontalPad: Bool) -> some View {
        if state.isSearchActive && !state.hasSearchResults {
            Spacer().frame(height: 24)
            OTST2SettingsSearchEmpty()
                .padding(.horizontal, horizontalPad ? pad : 0)
        } else {
            if let internalGroup = state.internalGroup, !internalGroup.items.isEmpty {
                OTST2SettingsGroupCard(group: internalGroup)
                    .padding(.horizontal, horizontalPad ? pad : 0)
                    .padding(.bottom, spacing)
            }
            ForEach(Array(state.groups.enumerated()), id: \.offset) { index, group in
                if categoriesVisible {
                    OTST2SettingsGroupCard(group: group)
                        .padding(.horizontal, horizontalPad ? pad : 0)
                        .padding(.bottom, spacing)
                        .transition(.opacity.combined(with: .offset(y: 32)))
                        .animation(.easeInOut(duration: Double(OTST2SettingsAnimations.entranceSlideDuration) / 1000)
                            .delay(Double(index * OTST2SettingsAnimations.staggerDelayPerItem) / 1000),
                                   value: categoriesVisible)
                }
            }
        }
    }

    private func compactLayout(quickActionColumns: Int) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero(horizontalPad: true)
                banners(horizontalPad: true)
                quickActions(columns: quickActionColumns, horizontalPad: true)
                integrations(horizontalPad: true)
                groupsList(horizontalPad: true)
            }
            .padding(.top, topPadding).padding(.bottom, 32)
        }
    }

    /// Medium (0.42/0.58 weights) & Expanded (380dp list pane): Row spacedBy
    /// pad, horizontal padding pad; left hero/banners/quick(2 cols)/
    /// integrations, right groups. quickActionColumns param is unused in
    /// both Android panes (hardcoded 2), preserved.
    private func twoPaneLayout(leftWidth: CGFloat) -> some View {
        HStack(alignment: .top, spacing: pad) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    hero(horizontalPad: false)
                    banners(horizontalPad: false)
                    quickActions(columns: 2, horizontalPad: false)
                    integrations(horizontalPad: false)
                }
                .padding(.top, topPadding).padding(.bottom, 32)
            }
            .frame(width: max(0, leftWidth))
            ScrollView {
                LazyVStack(spacing: 0) {
                    groupsList(horizontalPad: false)
                }
                .padding(.top, topPadding).padding(.bottom, 32)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, pad)
    }
}

// MARK: - settings/SettingsModels.kt (40 lines)
// Painter -> SF Symbol name; Color.Unspecified -> nil accentColor.
struct OTST2SettingsQuickAction {
    var icon: String
    var label: String
    var onClick: () -> Void = {}
    var accentColor: Color
}
struct OTST2SettingsGroup {
    var title: String
    var items: [OTST2SettingsItem]
}
struct OTST2SettingsItem {
    var icon: String
    var title: String
    var subtitle: String? = nil
    var badge: String? = nil
    var showUpdateIndicator: Bool = false
    var accentColor: Color? = nil
    var keywords: [String] = []
    var onClick: () -> Void = {}
}
struct OTST2SettingsIntegrationAction {
    var icon: String
    var label: String
    var onClick: () -> Void = {}
    var accentColor: Color
}

// MARK: - settings/SettingsQuickActions.kt (151 lines)
/// SettingsQuickActionsSection: chunked(columns), rows spacedBy 10,
/// tiles weight 1, trailing spacers fill the last row.
struct OTST2SettingsQuickActionsSection: View {
    var actions: [OTST2SettingsQuickAction]
    var columns: Int = OTST2SettingsDimensions.compactColumns
    var body: some View {
        if !actions.isEmpty {
            VStack(spacing: 10) {
                ForEach(Array(stride(from: 0, to: actions.count, by: max(1, columns))), id: \.self) { start in
                    let rowActions = Array(actions[start..<min(start + columns, actions.count)])
                    HStack(spacing: 10) {
                        ForEach(Array(rowActions.enumerated()), id: \.offset) { _, action in
                            OTST2QuickActionCard(action: action)
                                .frame(maxWidth: .infinity)
                        }
                        ForEach(0..<max(0, columns - rowActions.count), id: \.self) { _ in
                            Spacer().frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }
}

/// QuickActionCard: press scale TilePressScale 0.94 pressSpring, icon
/// rotation 5deg StiffnessMedium, radius 20 surfaceContainerLow,
/// aspectRatio 1.4, accent 0.10 -> transparent gradient, padding 14,
/// SpaceBetween column, icon box 40 radius 12 accent 0.14 inner 22,
/// labelLarge SemiBold maxLines 2.
struct OTST2QuickActionCard: View {
    var action: OTST2SettingsQuickAction
    @State private var pressed = false
    var body: some View {
        Button(action: action.onClick) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: action.icon)
                    .font(.system(size: OTST2SettingsDimensions.quickActionIconInnerSize))
                    .foregroundStyle(action.accentColor)
                    .rotationEffect(.degrees(pressed ? OTST2SettingsAnimations.iconPressRotation : 0))
                    .animation(OTST2Anim.mediumSpring, value: pressed)
                    .frame(width: OTST2SettingsDimensions.quickActionIconSize,
                           height: OTST2SettingsDimensions.quickActionIconSize)
                    .background(action.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                Spacer()
                Text(action.label)
                    .font(.poppins(14, weight: .semibold))
                    .foregroundStyle(OTST2Colors.onSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                ZStack {
                    OTST2Colors.surfaceContainerLow
                    LinearGradient(colors: [action.accentColor.opacity(0.10), Color.clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                },
                in: RoundedRectangle(cornerRadius: OTST2SettingsDimensions.quickActionCardCornerRadius))
            .clipShape(RoundedRectangle(cornerRadius: OTST2SettingsDimensions.quickActionCardCornerRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .aspectRatio(OTST2SettingsDimensions.quickActionTileAspectRatio, contentMode: .fit)
        .scaleEffect(pressed ? OTST2SettingsAnimations.tilePressScale : 1)
        .animation(OTST2Anim.pressSpring, value: pressed)
        .modifier(OTST2PressState(pressed: $pressed))
    }
}

// MARK: - settings/SettingsScreen.kt (295 lines)
// SettingsScreen(navController, scrollBehavior, latestVersionName).
// Android permissions (READ_MEDIA_AUDIO/READ_EXTERNAL_STORAGE +
// POST_NOTIFICATIONS) -> injected granted flags + request closure
// (iOS media/notification authorization). hasUpdate = false (hardcoded in
// source). LargeTopAppBar surface 0.85 / scrolled 0.95, bold "Settings",
// search action; TopSearch (SearchBar.kt dep) approximated with the same
// placeholder/leading/trailing behavior, fadeIn 220 / fadeOut 160.
struct OTST2SettingsScreen: View {
    var latestVersionName: String = ""
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onNavigate: (String) -> Void = { _ in }
    var isAndroid12OrLater: Bool = true
    var versionName: String = "3.1.29"
    var onOpenDefaultLinks: () -> Bool = { true }
    /// (storageGranted, notificationGranted) initial check + request.
    var initialStorageGranted: Bool = true
    var initialNotificationGranted: Bool = true
    var onRequestPermissions: (_ needsStorage: Bool, _ needsNotification: Bool,
                               _ completion: @escaping (_ storage: Bool, _ notification: Bool) -> Void) -> Void
        = { _, _, completion in completion(true, true) }

    @State private var isSearching = false
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @State private var isStorageGranted: Bool? = nil
    @State private var isNotificationGranted: Bool? = nil
    @State private var toast: String? = nil

    private var storageGranted: Bool { isStorageGranted ?? initialStorageGranted }
    private var notificationGranted: Bool { isNotificationGranted ?? initialNotificationGranted }
    private var shouldShowPermissionHint: Bool { !storageGranted || !notificationGranted }
    private var hasUpdate: Bool { false }
    private var queryText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var showSearchBar: Bool { isSearching || !queryText.isEmpty }

    private func resetSearch() {
        isSearching = false
        query = ""
        searchFocused = false
    }

    var body: some View {
        let quickActions = OTST2SettingsDataBuilders.buildQuickActions(
            onNavigate: onNavigate, resetSearch: resetSearch)
        let integrationActions = OTST2SettingsDataBuilders.buildIntegrationActions(
            onNavigate: onNavigate, resetSearch: resetSearch)
        let settingsGroups = OTST2SettingsDataBuilders.buildSettingsGroups(
            onNavigate: onNavigate, isAndroid12OrLater: isAndroid12OrLater,
            hasUpdate: hasUpdate, versionName: versionName,
            onOpenDefaultLinks: onOpenDefaultLinks,
            onToast: { toast = $0 }, resetSearch: resetSearch)
        let internalItems = OTST2SettingsDataBuilders.buildInternalItems(
            onNavigate: onNavigate, resetSearch: resetSearch)

        let filteredQuickActions = OTST2SettingsSearch.filterQuickActions(quickActions, query: queryText)
        let filteredIntegrations = OTST2SettingsSearch.filterIntegrations(integrationActions, query: queryText)
        let filteredGroups = OTST2SettingsSearch.filterSettingsGroups(settingsGroups, query: queryText)
        let filteredInternalItems = OTST2SettingsSearch.filterInternalItems(internalItems, query: queryText)
        let hasSearchResults = !filteredQuickActions.isEmpty || !filteredGroups.isEmpty
            || !filteredIntegrations.isEmpty || !filteredInternalItems.isEmpty
        let internalGroup: OTST2SettingsGroup? = filteredInternalItems.isEmpty ? nil
            : OTST2SettingsGroup(title: "Internal & subcategory settings", items: filteredInternalItems)

        let contentState = OTST2SettingsContentState(
            quickActions: queryText.isEmpty ? quickActions : filteredQuickActions,
            integrations: queryText.isEmpty ? integrationActions : filteredIntegrations,
            groups: queryText.isEmpty ? settingsGroups : filteredGroups,
            internalGroup: !queryText.isEmpty ? internalGroup : nil,
            showPermissionBanner: shouldShowPermissionHint,
            showUpdateBanner: hasUpdate,
            latestVersion: latestVersionName,
            isSearchActive: !queryText.isEmpty,
            hasSearchResults: hasSearchResults,
            onRequestPermission: {
                let needsStorage = !storageGranted
                let needsNotification = !notificationGranted
                if needsStorage || needsNotification {
                    onRequestPermissions(needsStorage, needsNotification) { storage, notification in
                        isStorageGranted = storage || storageGranted
                        isNotificationGranted = notification || notificationGranted
                    }
                }
            },
            onUpdateClick: { onNavigate("settings/update") })
        let searchState: OTST2SettingsContentState = {
            var s = contentState
            s.isSearchActive = true
            return s
        }()

        ZStack {
            OTST2Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                if !showSearchBar {
                    OTST2TopBar(title: "Settings", titleBold: true,
                                onBack: onBack, onBackLongClick: onBackToMain) {
                        OTST2IconButton(systemName: "magnifyingglass",
                                        onClick: { isSearching = true }, onLongClick: {})
                    }
                    OTST2AdaptiveSettingsLayout(state: contentState, topPadding: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // TopSearch: surfaceContainerLow bar, placeholder "Search",
                    // leading back (long-press backToMain when query blank),
                    // trailing close clears query when non-blank.
                    HStack(spacing: 0) {
                        OTST2IconButton(systemName: "arrow.left",
                                        onClick: { resetSearch() },
                                        onLongClick: { if queryText.isEmpty { onBackToMain() } })
                        TextField("Search", text: $query)
                            .font(.poppins(16))
                            .foregroundStyle(OTST2Colors.onSurface)
                            .focused($searchFocused)
                            .submitLabel(.search)
                            .onSubmit { searchFocused = false }
                        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                            OTST2IconButton(systemName: "xmark", onClick: { query = "" }, onLongClick: {})
                        }
                    }
                    .padding(.horizontal, 4)
                    .frame(height: 64)
                    .background(OTST2Colors.surfaceContainerLow)
                    OTST2AdaptiveSettingsLayout(state: searchState, topPadding: 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .animation(.easeInOut(duration: showSearchBar ? 0.220 : 0.160), value: showSearchBar)
        }
        .otst2Toast($toast)
        .onChange(of: isSearching) { _, searching in
            if searching { searchFocused = true }
        }
    }
}

// MARK: - settings/SettingsSearch.kt (59 lines)
enum OTST2SettingsSearch {
    static func filterQuickActions(_ actions: [OTST2SettingsQuickAction], query: String) -> [OTST2SettingsQuickAction] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return actions }
        return actions.filter { $0.label.range(of: query, options: .caseInsensitive) != nil }
    }
    static func filterSettingsGroups(_ groups: [OTST2SettingsGroup], query: String) -> [OTST2SettingsGroup] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return groups }
        return groups.compactMap { group in
            if group.title.range(of: query, options: .caseInsensitive) != nil {
                return group
            }
            let filtered = group.items.filter { matchesQuery($0, query: query) }
            return filtered.isEmpty ? nil : OTST2SettingsGroup(title: group.title, items: filtered)
        }
    }
    static func matchesQuery(_ item: OTST2SettingsItem, query: String) -> Bool {
        if item.title.range(of: query, options: .caseInsensitive) != nil { return true }
        if let subtitle = item.subtitle, subtitle.range(of: query, options: .caseInsensitive) != nil { return true }
        if let badge = item.badge, badge.range(of: query, options: .caseInsensitive) != nil { return true }
        return item.keywords.contains { keyword in
            keyword.range(of: query, options: .caseInsensitive) != nil
                || query.range(of: keyword, options: .caseInsensitive) != nil
        }
    }
    static func filterInternalItems(_ items: [OTST2SettingsItem], query: String) -> [OTST2SettingsItem] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return [] }
        return items.filter { matchesQuery($0, query: query) }
    }
    static func filterIntegrations(_ integrations: [OTST2SettingsIntegrationAction],
                                   query: String) -> [OTST2SettingsIntegrationAction] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty { return integrations }
        return integrations.filter { $0.label.range(of: query, options: .caseInsensitive) != nil }
    }
}
// Batch 8C part 3 — line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Parent adds imports (SwiftUI + Foundation); no imports/header in this fragment.
// Uses OTTheme + Font.poppins from App/Theme.swift. All types OTST3-prefixed.
// dp -> pt 1:1. Strings/order/defaults/pref keys literal from strings.xml +
// constants/PreferenceKeys.kt. Nav/player/cache/updater deps injected with defaults.
// LocalPlayerAwareWindowInsets -> safe area + bottom padding 168 (toolbar 72+12,
// mini player 64+8, spacing) at scroll ends. Toast -> bottom toast overlay.
// Material3 colorScheme roles -> OTTheme tokens / seed-derived OTST3Scheme
// (full M3 HCT scheme generation lives in ui/theme/Theme.kt's own batch).

// MARK: - Shared helpers (ui/utils/StringUtils.kt formatFileSize; Color ARGB)

enum OTST3Format {
    /// StringUtils.formatFileSize: DecimalFormat("#.#") == max 1 fraction digit.
    static func fileSize(_ sizeBytes: Int64) -> String {
        let prefix = sizeBytes < 0 ? "-" : ""
        let absBytes = Double(abs(sizeBytes))
        func oneDecimal(_ v: Double) -> String {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = 1
            return f.string(from: NSNumber(value: v)) ?? "\(v)"
        }
        switch absBytes {
        case ..<1024: return "\(prefix)\(Int64(absBytes)) B"
        case ..<(1024 * 1024): return "\(prefix)\(oneDecimal(absBytes / 1024)) KB"
        case ..<(1024 * 1024 * 1024): return "\(prefix)\(oneDecimal(absBytes / (1024 * 1024))) MB"
        case ..<(1024 * 1024 * 1024 * 1024):
            return "\(prefix)\(oneDecimal(absBytes / (1024 * 1024 * 1024))) GB"
        default:
            return "\(prefix)\(oneDecimal(absBytes / (1024 * 1024 * 1024 * 1024))) TB"
        }
    }
}

/// Compose Color stored as ARGB (Color.toArgb()/Color(argb)); hex "#%08X".
struct OTST3Color: Hashable, Equatable {
    var argb: UInt32
    init(argb: UInt32) { self.argb = argb }
    init(r: Int, g: Int, b: Int, a: Int = 0xFF) {
        argb = (UInt32(a & 0xFF) << 24) | (UInt32(r & 0xFF) << 16)
            | (UInt32(g & 0xFF) << 8) | UInt32(b & 0xFF)
    }
    var a: Int { Int((argb >> 24) & 0xFF) }
    var r: Int { Int((argb >> 16) & 0xFF) }
    var g: Int { Int((argb >> 8) & 0xFF) }
    var b: Int { Int(argb & 0xFF) }
    var hexArgb: String { String(format: "#%08X", argb) }
    var color: Color {
        Color(red: Double(r) / 255, green: Double(g) / 255,
              blue: Double(b) / 255, opacity: Double(a) / 255)
    }
    func opacity(_ alpha: Double) -> Color { color.opacity(alpha) }
    /// Compose Color.luminance() (sRGB relative luminance).
    var luminance: Double {
        func lin(_ v: Int) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    /// ThemePalette.onPrimary rule: luminance > 0.5 -> Black else White.
    var onColor: Color { luminance > 0.5 ? .black : .white }
    /// android.graphics.Color.parseColor: #RRGGBB / #AARRGGBB (+ #RGB/#ARGB).
    static func parse(_ raw: String) -> OTST3Color? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if !s.hasPrefix("#") { s = "#" + s }
        let hex = String(s.dropFirst())
        guard let v = UInt32(hex, radix: 16) else { return nil }
        switch hex.count {
        case 6: return OTST3Color(argb: 0xFF00_0000 | v)
        case 8: return OTST3Color(argb: v)
        case 3: // #RGB -> expand nibbles, alpha FF
            let r = (v >> 8) & 0xF, g = (v >> 4) & 0xF, b = v & 0xF
            return OTST3Color(r: Int(r * 17), g: Int(g * 17), b: Int(b * 17))
        case 4: // #ARGB
            let a = (v >> 12) & 0xF, r = (v >> 8) & 0xF, g = (v >> 4) & 0xF, b = v & 0xF
            return OTST3Color(r: Int(r * 17), g: Int(g * 17), b: Int(b * 17), a: Int(a * 17))
        default: return nil
        }
    }
}

struct OTST3Toast: ViewModifier {
    @Binding var message: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message {
                Text(message)
                    .font(.poppins(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.85), in: Capsule())
                    .padding(.bottom, 96)
                    .transition(.opacity)
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: 2_000_000_000) // LENGTH_SHORT
                        withAnimation { self.message = nil }
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: message)
    }
}

extension View {
    func otst3Toast(_ message: Binding<String?>) -> some View {
        modifier(OTST3Toast(message: message))
    }
    /// TopAppBar back button: tap = navigateUp, long-press = backToMain.
    func otst3BackButton(onBack: @escaping () -> Void, onBackToMain: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Image(systemName: "arrow.left") // R.drawable.arrow_back
                    .foregroundStyle(.white)
                    .onTapGesture { onBack() }
                    .onLongPressGesture { onBackToMain() }
            }
        }
        .navigationBarBackButtonHidden(true)
    }
}

/// ui/component/Preference.kt PreferenceGroupTitle (uppercase, primary, ls 1.2).
struct OTST3PreferenceGroupTitle: View {
    var title: String
    var body: some View {
        Text(title.uppercased())
            .font(.poppins(14, weight: .semibold))
            .tracking(1.2)
            .foregroundStyle(OTTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 10)
    }
}

/// ui/component/Preference.kt SwitchPreference (title/description/icon + Switch).
struct OTST3SwitchPreference: View {
    var title: String
    var description: String? = nil
    var icon: String? = nil // SF Symbol for the drawable
    @Binding var checked: Bool
    var isEnabled: Bool = true
    var onCheckedChange: ((Bool) -> Void)? = nil
    var body: some View {
        HStack(spacing: 16) {
            if let icon {
                Image(systemName: icon).font(.system(size: 24)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(16)).foregroundStyle(.white)
                if let description {
                    Text(description).font(.poppins(14))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            Spacer()
            Toggle("", isOn: Binding(get: { checked }, set: { v in
                checked = v
                onCheckedChange?(v)
            }))
            .labelsHidden()
            .tint(OTTheme.accent)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.38)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

/// ui/component/Preference.kt ListPreference / EnumListPreference:
/// row (title + selected value) opening a single-choice dialog.
struct OTST3ListPreference<Value: Hashable>: View {
    var title: String
    var icon: String? = nil
    var selectedValue: Value
    var values: [Value]
    var valueText: (Value) -> String
    var onValueSelected: (Value) -> Void
    @State private var showDialog = false
    var body: some View {
        Button { showDialog = true } label: {
            HStack(spacing: 16) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 24)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.poppins(16)).foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    Text(valueText(selectedValue)).font(.poppins(14))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showDialog) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.poppins(20, weight: .medium)) // headlineSmall
                    .foregroundStyle(.white)
                    .padding(24)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(values, id: \.self) { value in
                            Button {
                                onValueSelected(value)
                                showDialog = false
                            } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: value == selectedValue
                                          ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(value == selectedValue
                                                         ? OTTheme.accent : OTTheme.onSurfaceVariant)
                                    Text(valueText(value)).font(.poppins(16))
                                        .foregroundStyle(.white)
                                    Spacer()
                                }
                                .padding(.horizontal, 24).padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Cancel") { showDialog = false } // android.R.string.cancel
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.accent)
                }.padding(16)
            }
            .background(OTTheme.surfaceContainerHigh)
            .presentationDetents([.medium, .large])
        }
    }
}

/// ui/component/Dialog.kt ActionPromptDialog (title, content, confirm/cancel).
struct OTST3ActionPromptDialog: ViewModifier {
    @Binding var isPresented: Bool
    var title: String
    var message: String
    var onConfirm: () -> Void
    var onCancel: () -> Void
    func body(content: Content) -> some View {
        content.alert(title, isPresented: $isPresented) {
            Button("OK") { onConfirm() } // android.R.string.ok
            Button("Cancel", role: .cancel) { onCancel() }
        } message: {
            Text(message)
        }
    }
}

// MARK: - StorageSettings.kt (672 lines)

/// Injected cache backends. Android: Coil imageDiskCache, ExoPlayer
/// playerCache/downloadCache (SimpleCache), CanvasArtworkPlaybackCache,
/// CanvasCacheManager, ArtworkStorage. Defaults: app-container directories
/// (filesDir/download -> ApplicationSupport/download, filesDir/exoplayer ->
/// ApplicationSupport/exoplayer, cacheDir/coil -> Caches/coil).
struct OTST3StorageDeps {
    var imageCacheSize: () -> Int64 = { OTST3StorageDeps.directorySize(OTST3StorageDeps.coilDir) }
    var imageCacheMaxSize: () -> Int64 = {
        // resolveImageDiskCacheConfig(maxImageCacheSize ?: 512)
        let mb = UserDefaults.standard.object(forKey: "maxImageCacheSize") as? Int ?? 512
        if mb == 0 { return 1 }
        if mb < 0 { return Int64.max }
        return Int64(mb) * 1024 * 1024
    }
    var playerCacheSize: () -> Int64 = { OTST3StorageDeps.directorySize(OTST3StorageDeps.playerDir) }
    var downloadCacheSize: () -> Int64 = { OTST3StorageDeps.directorySize(OTST3StorageDeps.downloadDir) }
    var canvasCacheCount: () -> Int = { OTST3StorageDeps.fileCount(OTST3StorageDeps.canvasDir) }
    var canvasVideoCacheCount: () -> Int = { OTST3StorageDeps.fileCount(OTST3StorageDeps.canvasDir) }
    var canvasVideoCacheSize: () -> Int64 = { OTST3StorageDeps.directorySize(OTST3StorageDeps.canvasDir) }
    var clearDownloads: () -> Void = { OTST3StorageDeps.clearDirectory(OTST3StorageDeps.downloadDir) }
    var clearSongCache: () -> Void = { OTST3StorageDeps.clearDirectory(OTST3StorageDeps.playerDir) }
    var clearImageCache: () -> Void = { // imageDiskCache.clear() + ArtworkStorage.clear()
        OTST3StorageDeps.clearDirectory(OTST3StorageDeps.coilDir)
        OTST3StorageDeps.clearDirectory(OTST3StorageDeps.artworkDir)
    }
    var clearCanvasCache: () -> Void = { // CanvasArtworkPlaybackCache + CanvasCacheManager
        OTST3StorageDeps.clearDirectory(OTST3StorageDeps.canvasDir)
    }
    var setCanvasMaxSize: (Int) -> Void = { _ in } // CanvasArtworkPlaybackCache.setMaxSize

    static var appSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static var caches: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }
    static var downloadDir: URL { appSupport.appendingPathComponent("download") }
    static var playerDir: URL { appSupport.appendingPathComponent("exoplayer") }
    static var coilDir: URL { caches.appendingPathComponent("coil") }
    static var artworkDir: URL { appSupport.appendingPathComponent("artwork") }
    static var canvasDir: URL { caches.appendingPathComponent("canvas") }
    /// extensions.directorySizeBytes()
    static func directorySize(_ dir: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(
            at: dir, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in e {
            let v = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { total += Int64(v?.fileSize ?? 0) }
        }
        return total
    }
    static func fileCount(_ dir: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: dir.path).count) ?? 0
    }
    static func clearDirectory(_ dir: URL) {
        let fm = FileManager.default
        for name in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] {
            try? fm.removeItem(at: dir.appendingPathComponent(name))
        }
    }
}

private struct OTST3CacheItem: Identifiable {
    let id: String
    let icon: String // drawable -> SF Symbol
    let title: String
    let description: String
    let progress: Float?
    let onClear: () -> Void
    let configure: AnyView?
}

struct OTST3StorageSettings: View {
    var deps = OTST3StorageDeps()
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}

    // rememberPreference(key, default) — PreferenceKeys.kt names/defaults.
    @AppStorage("smartTrimmer") private var smartTrimmer = false // SmartTrimmerKey
    @AppStorage(PrefKey.maxImageCacheSize) private var maxImageCacheSize = 512
    @AppStorage(PrefKey.maxSongCacheSize) private var maxSongCacheSize = 1024
    @AppStorage(PrefKey.autoDownloadLyrics) private var autoDownloadLyrics = true
    @AppStorage("autoDownloadArtwork") private var autoDownloadArtwork = true
    @AppStorage("maxCanvasCacheSize") private var maxCanvasCacheSize = 256

    @State private var clearCacheDialog = false
    @State private var clearDownloads = false
    @State private var clearImageCacheDialog = false
    @State private var clearCanvasCacheDialog = false

    @State private var imageCacheSize: Int64 = 0
    @State private var playerCacheSize: Int64 = 0
    @State private var downloadCacheSize: Int64 = 0
    @State private var canvasCacheCount = 0
    @State private var canvasVideoCacheCount = 0
    @State private var canvasVideoCacheSize: Int64 = 0
    @State private var imageCacheMaxSize: Int64 = 0

    private var imageCacheProgress: Float { // animateFloatAsState label imageCacheProgress
        imageCacheMaxSize > 0
            ? min(max(Float(imageCacheSize) / Float(imageCacheMaxSize), 0), 1) : 0
    }
    private var maxSongCacheSizeBytes: Int64 {
        maxSongCacheSize > 0 ? Int64(maxSongCacheSize) * 1024 * 1024 : 0
    }
    private var playerCacheProgress: Float {
        maxSongCacheSizeBytes > 0
            ? min(max(Float(playerCacheSize) / Float(maxSongCacheSizeBytes), 0), 1) : 0
    }
    // canvasCacheProgress (count/max) computed in Android but unused in UI;
    // the card uses canvasVideoCacheProgress. Kept for parity:
    private var canvasCacheProgress: Float {
        maxCanvasCacheSize > 0
            ? min(max(Float(canvasCacheCount) / Float(maxCanvasCacheSize), 0), 1) : 0
    }
    private var canvasVideoCacheProgress: Float {
        maxCanvasCacheSize > 0
            ? min(max(Float(canvasVideoCacheCount) / Float(maxCanvasCacheSize), 0), 1) : 0
    }
    private var isSmartTrimmerAvailable: Bool {
        maxImageCacheSize != 0 || maxSongCacheSize != 0
    }

    private var clearDialogTitle: String {
        if clearDownloads { return "Clear all downloads" } // clear_all_downloads
        if clearCacheDialog { return "Clear song cache" } // clear_song_cache
        if clearImageCacheDialog { return "Clear image cache" } // clear_image_cache
        return "Clear canvas cache" // clear_canvas_cache
    }
    private var clearDialogMessage: String {
        if clearDownloads {
            return "  Are you sure you want to clear all downloads?" // clear_downloads_dialog
        }
        if clearCacheDialog {
            return "  Are you sure you want to clear all cached songs?" // clear_song_cache_dialog
        }
        if clearImageCacheDialog {
            return "  Are you sure you want to clear all cached image?" // clear_image_cache_dialog
        }
        return "Are you sure you want to clear all cached canvas?" // clear_canvas_cache_dialog
    }
    private func confirmClearDialog() { // onConfirm per dialog, then dismiss
        if clearDownloads { Task.detached { deps.clearDownloads() } }
        if clearCacheDialog { Task.detached { deps.clearSongCache() } }
        if clearImageCacheDialog { Task.detached { deps.clearImageCache() } }
        if clearCanvasCacheDialog { Task.detached { deps.clearCanvasCache() } }
        clearDownloads = false; clearCacheDialog = false
        clearImageCacheDialog = false; clearCanvasCacheDialog = false
    }

    private var cacheItems: [OTST3CacheItem] {
        [
            OTST3CacheItem(
                id: "downloads", icon: "arrow.down.circle", // R.drawable.ic_download
                title: "Downloaded songs", // R.string.downloaded_songs
                description: "\(OTST3Format.fileSize(downloadCacheSize)) used", // size_used
                progress: nil,
                onClear: { clearDownloads = true },
                configure: nil),
            OTST3CacheItem(
                id: "songs", icon: "music.note", // R.drawable.ic_music
                title: "Song Cache", // R.string.song_cache
                description: maxSongCacheSize == -1
                    ? "\(OTST3Format.fileSize(playerCacheSize)) used"
                    : "\(OTST3Format.fileSize(playerCacheSize)) / \(OTST3Format.fileSize(Int64(maxSongCacheSize) * 1024 * 1024))",
                progress: maxSongCacheSize > 0 ? playerCacheProgress : nil,
                onClear: { clearCacheDialog = true },
                configure: AnyView(OTST3ListPreference(
                    title: "Max cache size", // R.string.max_cache_size
                    selectedValue: maxSongCacheSize,
                    values: [0, 128, 256, 512, 1024, 2048, 4096, 8192, -1],
                    valueText: { v in
                        switch v {
                        case 0: return "Disable" // R.string.disable
                        case -1: return "Unlimited" // R.string.unlimited
                        default: return OTST3Format.fileSize(Int64(v) * 1024 * 1024)
                        }
                    },
                    onValueSelected: { maxSongCacheSize = $0 }))),
            OTST3CacheItem(
                id: "images", icon: "photo", // R.drawable.image
                title: "Image Cache", // R.string.image_cache
                description: maxImageCacheSize > 0
                    ? "\(OTST3Format.fileSize(imageCacheSize)) / \(OTST3Format.fileSize(imageCacheMaxSize))"
                    : "Disable",
                progress: maxImageCacheSize > 0 ? imageCacheProgress : nil,
                onClear: { clearImageCacheDialog = true },
                configure: AnyView(OTST3ListPreference(
                    title: "Max cache size",
                    selectedValue: maxImageCacheSize,
                    values: [0, 128, 256, 512, 1024, 2048, 4096, 8192],
                    valueText: { v in
                        v == 0 ? "Disable" : OTST3Format.fileSize(Int64(v) * 1024 * 1024)
                    },
                    onValueSelected: { maxImageCacheSize = $0 }))),
            OTST3CacheItem(
                id: "canvas", icon: "photo.on.rectangle.angled", // R.drawable.motion_photos_on
                title: "Canvas Cache", // R.string.canvas_cache
                description: maxCanvasCacheSize > 0
                    // canvas_cache_usage "%1$s / %2$s", canvas_cache_items "%d items"
                    ? "\(OTST3Format.fileSize(canvasVideoCacheSize)) / \(maxCanvasCacheSize) items"
                    : "Disable",
                progress: maxCanvasCacheSize > 0 ? canvasVideoCacheProgress : nil,
                onClear: { clearCanvasCacheDialog = true },
                configure: AnyView(OTST3ListPreference(
                    title: "Max cache size",
                    selectedValue: maxCanvasCacheSize,
                    values: [0, 64, 128, 256, 512, 1024],
                    valueText: { v in v == 0 ? "Disable" : "\(v) items" },
                    onValueSelected: { maxCanvasCacheSize = $0 }))),
        ]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Smart Trimmer (MD3 Expressive SwitchPreference)
                OTST3SwitchPreference(
                    title: "Smart Trimmer", // R.string.smart_trimmer
                    description: "Smart trimmer dynamically manages the image cache and song cache, pruning old entries to save disk space.", // smart_trimmer_description
                    checked: Binding(
                        get: { smartTrimmer && isSmartTrimmerAvailable },
                        set: { smartTrimmer = $0 }),
                    isEnabled: isSmartTrimmerAvailable)

                OTST3PreferenceGroupTitle(title: "Offline & Downloads") // offline_downloads_section

                OTST3SwitchPreference(
                    title: "Download lyrics automatically", // auto_download_lyrics
                    description: "Save synchronized lyrics offline when downloading songs", // auto_download_lyrics_desc
                    checked: $autoDownloadLyrics)
                OTST3SwitchPreference(
                    title: "Download HD artwork", // auto_download_artwork
                    description: "Cache full-resolution album and artist images offline", // auto_download_artwork_desc
                    checked: $autoDownloadArtwork)

                ForEach(cacheItems) { item in
                    OTST3MD3ExpressiveCacheCard(
                        icon: item.icon, title: item.title,
                        description: item.description, progress: item.progress,
                        onClear: item.onClear, configureContent: item.configure)
                }
                Spacer(minLength: 168) // player-aware bottom inset
            }
            .padding(12)
        }
        .otBackground()
        .navigationTitle("Storage") // R.string.storage
        .navigationBarTitleDisplayMode(.inline)
        .otst3BackButton(onBack: onBack, onBackToMain: onBackToMain)
        // LaunchedEffect(isSmartTrimmerAvailable)
        .onChange(of: isSmartTrimmerAvailable) { _, available in
            if !available && smartTrimmer { smartTrimmer = false }
        }
        // LaunchedEffect(maxImageCacheSize): 0 -> clear image cache + artwork
        .onChange(of: maxImageCacheSize) { _, v in
            if v == 0 { Task.detached { deps.clearImageCache() } }
            imageCacheMaxSize = deps.imageCacheMaxSize()
        }
        // LaunchedEffect(maxSongCacheSize): 0 -> remove all player cache keys
        .onChange(of: maxSongCacheSize) { _, v in
            if v == 0 { Task.detached { deps.clearSongCache() } }
        }
        // LaunchedEffect(maxCanvasCacheSize)
        .onChange(of: maxCanvasCacheSize) { _, v in
            deps.setCanvasMaxSize(v)
            if v == 0 { Task.detached { deps.clearCanvasCache() } }
        }
        // 500ms polling loops (image / player / download / canvas x2)
        .task {
            imageCacheMaxSize = deps.imageCacheMaxSize()
            deps.setCanvasMaxSize(maxCanvasCacheSize)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                let d = deps
                let sizes = await Task.detached {
                    (d.imageCacheSize(), d.playerCacheSize(), d.downloadCacheSize(),
                     d.canvasCacheCount(), d.canvasVideoCacheCount(), d.canvasVideoCacheSize())
                }.value
                imageCacheSize = sizes.0
                playerCacheSize = sizes.1
                downloadCacheSize = sizes.2
                canvasCacheCount = sizes.3
                canvasVideoCacheCount = sizes.4
                canvasVideoCacheSize = sizes.5
                _ = canvasCacheProgress // parity, unused by card (see above)
            }
        }
        // Four ActionPromptDialogs -> single alert (SwiftUI multi-alert limit)
        .alert(clearDialogTitle, isPresented: Binding(
            get: { clearDownloads || clearCacheDialog
                || clearImageCacheDialog || clearCanvasCacheDialog },
            set: { if !$0 { clearDownloads = false; clearCacheDialog = false
                            clearImageCacheDialog = false
                            clearCanvasCacheDialog = false } })) {
            Button("OK") { confirmClearDialog() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(clearDialogMessage)
        }
    }
}

/// MD3ExpressiveCacheCard (StorageSettings.kt:505-659)
struct OTST3MD3ExpressiveCacheCard: View {
    var icon: String
    var title: String
    var description: String
    var progress: Float?
    var onClear: () -> Void
    var configureContent: AnyView? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 14) {
                    ZStack { // 48dp circle, primaryContainer
                        Circle().fill(OTTheme.primaryContainer).frame(width: 48, height: 48)
                        Image(systemName: icon).font(.system(size: 24))
                            .foregroundStyle(OTTheme.accent) // onPrimaryContainer
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.poppins(16, weight: .semibold)) // titleMedium
                            .foregroundStyle(.white) // onSurface
                        Text(description).font(.poppins(14)) // bodyMedium
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                Spacer()
                Button(action: onClear) { // FilledTonalButton, radius 12
                    HStack(spacing: 6) {
                        Image(systemName: "trash").font(.system(size: 18)) // R.drawable.delete
                        Text("Clear").font(.poppins(12, weight: .medium)) // labelMedium, R.string.clear
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh,
                                in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            if let progress {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in // LinearProgressIndicator h8, round cap
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.18)) // surfaceVariant
                            Capsule().fill(OTTheme.accent) // primary
                                .frame(width: geo.size.width * CGFloat(progress))
                        }
                    }
                    .frame(height: 8)
                    .animation(.default, value: progress) // animateFloatAsState
                    HStack {
                        Text("\(Int(progress * 100))% utilizado") // literal in source
                            .font(.poppins(11)) // labelSmall
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        Spacer()
                        if progress > 0.8 {
                            HStack(spacing: 6) { // AssistChip errorContainer, r8
                                Image(systemName: "exclamationmark.circle") // R.drawable.error
                                    .font(.system(size: 16))
                                Text("⚠️ Almost full") // storage_almost_full
                                    .font(.poppins(11, weight: .medium))
                            }
                            .foregroundStyle(Color(red: 0xF2 / 255, green: 0xB8 / 255, blue: 0xB5 / 255))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color(red: 0x8C / 255, green: 0x1D / 255, blue: 0x18 / 255),
                                        in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            if let configureContent {
                Spacer(minLength: 4)
                configureContent
                    .padding(.horizontal, -20) // ListPreference own 20dp padding
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(OTTheme.outline.opacity(0.5)))
        .padding(.vertical, 8)
    }
}

// MARK: - ThemeCreatorScreen.kt (1457 lines)
// Deps from ui/theme/Theme.kt (ThemeSeedPalette/Codec/ColorSaver) and
// PalettePickerScreen.kt (ThemePalette/ThemePalettes) replicated here so the
// screen is self-contained; parent may dedupe against those batches.

struct OTST3ThemeSeedPalette: Equatable {
    var primary: OTST3Color
    var secondary: OTST3Color
    var tertiary: OTST3Color
    var neutral: OTST3Color
    init(primary: OTST3Color, secondary: OTST3Color,
         tertiary: OTST3Color, neutral: OTST3Color) {
        self.primary = primary; self.secondary = secondary
        self.tertiary = tertiary; self.neutral = neutral
    }
    init(all c: OTST3Color) { self.init(primary: c, secondary: c, tertiary: c, neutral: c) }
}

struct OTST3ThemePalette: Equatable {
    var id: String
    var primary: OTST3Color
    var secondary: OTST3Color
    var tertiary: OTST3Color
    var neutral: OTST3Color
    func toSeedPalette() -> OTST3ThemeSeedPalette { // ThemePalette.toSeedPalette()
        OTST3ThemeSeedPalette(primary: primary, secondary: secondary,
                              tertiary: tertiary, neutral: neutral)
    }
}

enum OTST3ThemePalettes {
    static let `default` = OTST3ThemePalette( // ThemePalettes.Default
        id: "default",
        primary: OTST3Color(argb: 0xFFED_5564), secondary: OTST3Color(argb: 0xFFED_5564),
        tertiary: OTST3Color(argb: 0xFFED_5564), neutral: OTST3Color(argb: 0xFFED_5564))
    /// ThemePalettes.allPalettes id -> [primary, secondary, tertiary, neutral] ARGB
    /// (PalettePickerScreen.kt; most palettes repeat one color in all 4 roles).
    static let allById: [String: [UInt32]] = [
        "default": [0xFFED5564, 0xFFED5564, 0xFFED5564, 0xFFED5564],
        "ocean_blue": [0xFF4A90D9, 0xFF4A90D9, 0xFF4A90D9, 0xFF4A90D9],
        "arctic_blue": [0xFF00BFFF, 0xFF00BFFF, 0xFF00BFFF, 0xFF00BFFF],
        "midnight_navy": [0xFF2C3E50, 0xFF2C3E50, 0xFF2C3E50, 0xFF2C3E50],
        "sky_blue": [0xFF87CEEB, 0xFF87CEEB, 0xFF87CEEB, 0xFF87CEEB],
        "cobalt_blue": [0xFF0047AB, 0xFF0047AB, 0xFF0047AB, 0xFF0047AB],
        "electric_blue": [0xFF7DF9FF, 0xFF7DF9FF, 0xFF7DF9FF, 0xFF7DF9FF],
        "emerald_green": [0xFF2ECC71, 0xFF2ECC71, 0xFF2ECC71, 0xFF2ECC71],
        "teal_wave": [0xFF1ABC9C, 0xFF1ABC9C, 0xFF1ABC9C, 0xFF1ABC9C],
        "forest_green": [0xFF228B22, 0xFF228B22, 0xFF228B22, 0xFF228B22],
        "spotify_green": [0xFF1DB954, 0xFF1DB954, 0xFF1DB954, 0xFF1DB954],
        "mint_fresh": [0xFF98FF98, 0xFF98FF98, 0xFF98FF98, 0xFF98FF98],
        "olive_garden": [0xFF808000, 0xFF808000, 0xFF808000, 0xFF808000],
        "sage_green": [0xFF9CAF88, 0xFF9CAF88, 0xFF9CAF88, 0xFF9CAF88],
        "sunset_orange": [0xFFE67E22, 0xFFE67E22, 0xFFE67E22, 0xFFE67E22],
        "golden_hour": [0xFFF39C12, 0xFFF39C12, 0xFFF39C12, 0xFFF39C12],
        "warm_amber": [0xFFFFBF00, 0xFFFFBF00, 0xFFFFBF00, 0xFFFFBF00],
        "tangerine_blast": [0xFFFF9800, 0xFFFF9800, 0xFFFF9800, 0xFFFF9800],
        "peach": [0xFFFFDAB9, 0xFFFFDAB9, 0xFFFFDAB9, 0xFFFFDAB9],
        "mango": [0xFFFF8243, 0xFFFF8243, 0xFFFF8243, 0xFFFF8243],
        "royal_purple": [0xFF9B59B6, 0xFF9B59B6, 0xFF9B59B6, 0xFF9B59B6],
        "lavender_dream": [0xFFB39DDB, 0xFFB39DDB, 0xFFB39DDB, 0xFFB39DDB],
        "grape_purple": [0xFF6B5B95, 0xFF6B5B95, 0xFF6B5B95, 0xFF6B5B95],
        "violet": [0xFFEE82EE, 0xFFEE82EE, 0xFFEE82EE, 0xFFEE82EE],
        "amethyst": [0xFF9966CC, 0xFF9966CC, 0xFF9966CC, 0xFF9966CC],
        "ultra_violet": [0xFF645394, 0xFF645394, 0xFF645394, 0xFF645394],
        "cherry_blossom": [0xFFFFB7C5, 0xFFFFB7C5, 0xFFFFB7C5, 0xFFFFB7C5],
        "rose_quartz": [0xFFF7CAC9, 0xFFF7CAC9, 0xFFF7CAC9, 0xFFF7CAC9],
        "magenta_pop": [0xFFFF00FF, 0xFFFF00FF, 0xFFFF00FF, 0xFFFF00FF],
        "hot_pink": [0xFFFF69B4, 0xFFFF69B4, 0xFFFF69B4, 0xFFFF69B4],
        "blush": [0xFFDE5D83, 0xFFDE5D83, 0xFFDE5D83, 0xFFDE5D83],
        "coral": [0xFFFF7F50, 0xFFFF7F50, 0xFFFF7F50, 0xFFFF7F50],
        "bubblegum": [0xFFFFC1CC, 0xFFFFC1CC, 0xFFFFC1CC, 0xFFFFC1CC],
        "crimson_red": [0xFFDC143C, 0xFFDC143C, 0xFFDC143C, 0xFFDC143C],
        "youtube_red": [0xFFFF0000, 0xFFFF0000, 0xFFFF0000, 0xFFFF0000],
        "wine_red": [0xFF722F37, 0xFF722F37, 0xFF722F37, 0xFF722F37],
        "ruby_red": [0xFFE0115F, 0xFFE0115F, 0xFFE0115F, 0xFFE0115F],
        "scarlet": [0xFFFF2400, 0xFFFF2400, 0xFFFF2400, 0xFFFF2400],
        "charcoal": [0xFF36454F, 0xFF36454F, 0xFF36454F, 0xFF36454F],
        "silver": [0xFFC0C0C0, 0xFFC0C0C0, 0xFFC0C0C0, 0xFFC0C0C0],
        "slate": [0xFF708090, 0xFF708090, 0xFF708090, 0xFF708090],
        "graphite": [0xFF474747, 0xFF474747, 0xFF474747, 0xFF474747],
        "terracotta": [0xFFE2725B, 0xFFE2725B, 0xFFE2725B, 0xFFE2725B],
        "coffee": [0xFF6F4E37, 0xFF6F4E37, 0xFF6F4E37, 0xFF6F4E37],
        "mocha": [0xFF967969, 0xFF967969, 0xFF967969, 0xFF967969],
        "sand": [0xFFC2B280, 0xFFC2B280, 0xFFC2B280, 0xFFC2B280],
        "clay": [0xFFB66A50, 0xFFB66A50, 0xFFB66A50, 0xFFB66A50],
        "pastel_pink": [0xFFFFD1DC, 0xFFFFD1DC, 0xFFFFD1DC, 0xFFFFD1DC],
        "pastel_blue": [0xFFAEC6CF, 0xFFAEC6CF, 0xFFAEC6CF, 0xFFAEC6CF],
        "pastel_green": [0xFF77DD77, 0xFF77DD77, 0xFF77DD77, 0xFF77DD77],
        "pastel_yellow": [0xFFFDFD96, 0xFFFDFD96, 0xFFFDFD96, 0xFFFDFD96],
        "pastel_purple": [0xFFB19CD9, 0xFFB19CD9, 0xFFB19CD9, 0xFFB19CD9],
        "neon_green": [0xFF39FF14, 0xFF39FF14, 0xFF39FF14, 0xFF39FF14],
        "neon_pink": [0xFFFF10F0, 0xFFFF10F0, 0xFFFF10F0, 0xFFFF10F0],
        "neon_blue": [0xFF00F5FF, 0xFF00F5FF, 0xFF00F5FF, 0xFF00F5FF],
        "neon_orange": [0xFFFF5F1F, 0xFFFF5F1F, 0xFFFF5F1F, 0xFFFF5F1F],
        "cyberpunk": [0xFFFF00FF, 0xFFFF00FF, 0xFFFF00FF, 0xFFFF00FF],
        "synthwave": [0xFFFF6EC7, 0xFFFF6EC7, 0xFFFF6EC7, 0xFFFF6EC7],
        "ocean": [0xFF006994, 0xFF006994, 0xFF006994, 0xFF006994],
        "forest": [0xFF0B3D0B, 0xFF0B3D0B, 0xFF0B3D0B, 0xFF0B3D0B],
        "autumn": [0xFFD2691E, 0xFFD2691E, 0xFFD2691E, 0xFFD2691E],
        "winter": [0xFFADD8E6, 0xFFADD8E6, 0xFFADD8E6, 0xFFADD8E6],
        "spring": [0xFF98FB98, 0xFF98FB98, 0xFF98FB98, 0xFF98FB98],
        "summer": [0xFFFFD700, 0xFFFFD700, 0xFFFFD700, 0xFFFFD700],
        "twilight": [0xFF4B0082, 0xFF4B0082, 0xFF4B0082, 0xFF4B0082],
        "aurora": [0xFF00FF7F, 0xFF00FF7F, 0xFF00FF7F, 0xFF00FF7F],
        "candy": [0xFFFF69B4, 0xFFFF69B4, 0xFFFF69B4, 0xFFFF69B4],
        "rainbow": [0xFFFF0000, 0xFFFF0000, 0xFFFF0000, 0xFFFF0000],
        "tokyo_night": [0xFF7AA2F7, 0xFFBB9AF7, 0xFF7DCFFF, 0xFF1A1B26],
        "dracula": [0xFFBD93F9, 0xFFFF79C6, 0xFF8BE9FD, 0xFF282A36],
        "nordic_frost": [0xFF88C0D0, 0xFF81A1C1, 0xFF5E81AC, 0xFF2E3440],
        "matcha_latte": [0xFF8FBC8F, 0xFFA9DFBF, 0xFFD4EFDF, 0xFF2C3E2C],
        "caramel_gold": [0xFFD4AF37, 0xFFC68B59, 0xFFE5C158, 0xFF3D2E1E],
        "amoled_crimson": [0xFFE50914, 0xFFFF3344, 0xFFFF6B7A, 0xFF111111],
        "deep_space": [0xFF6366F1, 0xFF8B5CF6, 0xFFA855F7, 0xFF0F172A],
        "retro_synth": [0xFFFF007F, 0xFF00F0FF, 0xFFFFE600, 0xFF18002E],
        "rustle_liquid_glass": [0xFFFA2D48, 0xFFFF4760, 0xFFFF8A9B, 0xFF1A1113],
        "rustle_black": [0xFFFA2D48, 0xFFFF4760, 0xFFD9233D, 0xFF000000],
    ]
    static func findById(_ id: String) -> OTST3ThemePalette? {
        guard let c = allById[id], c.count == 4 else { return nil }
        return OTST3ThemePalette(id: id, primary: OTST3Color(argb: c[0]),
                                 secondary: OTST3Color(argb: c[1]),
                                 tertiary: OTST3Color(argb: c[2]),
                                 neutral: OTST3Color(argb: c[3]))
    }
    /// PresetSwatches: allPalettes.map{primary}.distinctBy{argb}.take(18)
    static let presetPrimaries: [OTST3Color] = ([
        0xFFED_5564, 0xFF4A_90D9, 0xFF00_BFFF, 0xFF2C_3E50, 0xFF87_CE_EB, 0xFF00_47AB,
        0xFF7D_F9FF, 0xFF2E_CC71, 0xFF1A_BC9C, 0xFF22_8B22, 0xFF1D_B954, 0xFF98_FF98,
        0xFF80_8000, 0xFF9C_AF88, 0xFFE6_7E22, 0xFFF3_9C12, 0xFFFF_BF00, 0xFFFF_9800,
    ] as [UInt32]).map { OTST3Color(argb: $0) }
}

/// Theme.kt ThemeSeedPaletteCodec + ThemeExportV1 (version 1, pretty JSON,
/// ignoreUnknownKeys, encodeDefaults; preference = "seedPalette:" + base64url).
enum OTST3ThemeSeedPaletteCodec {
    static let preferencePrefix = "seedPalette:"

    private static func exportObject(_ palette: OTST3ThemeSeedPalette,
                                     _ name: String?) -> [String: Any] {
        var obj: [String: Any] = [
            "version": 1,
            "primary": palette.primary.hexArgb,
            "secondary": palette.secondary.hexArgb,
            "tertiary": palette.tertiary.hexArgb,
            "neutral": palette.neutral.hexArgb,
        ]
        if let name { obj["name"] = name } else { obj["name"] = NSNull() }
        return obj
    }
    static func encodeAsJson(_ palette: OTST3ThemeSeedPalette, name: String? = nil) -> String {
        let data = (try? JSONSerialization.data(
            withJSONObject: exportObject(palette, name),
            options: [.prettyPrinted, .sortedKeys])) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func encodeForPreference(_ palette: OTST3ThemeSeedPalette,
                                    name: String? = nil) -> String {
        let payload = encodeAsJson(palette, name: name)
        let b64 = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_") // Base64.URL_SAFE or NO_WRAP
        return preferencePrefix + b64
    }
    private static func jsonObject(_ text: String) -> [String: Any]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let obj = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)),
              let dict = obj as? [String: Any] else { return nil }
        return dict
    }
    static func decodeFromJson(_ text: String) -> OTST3ThemeSeedPalette? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if let obj = jsonObject(trimmed) {
            let version = (obj["version"] as? NSNumber)?.intValue
                ?? Int(obj["version"] as? String ?? "") ?? 1
            if version != 1 { return decodeFromLegacyObject(trimmed) }
            func color(_ key: String) -> OTST3Color? {
                (obj[key] as? String).flatMap { OTST3Color.parse($0) }
            }
            guard let primary = color("primary") else {
                return decodeFromLegacyObject(trimmed)
            }
            return OTST3ThemeSeedPalette(
                primary: primary,
                secondary: color("secondary") ?? primary,
                tertiary: color("tertiary") ?? primary,
                neutral: color("neutral") ?? primary)
        }
        return decodeFromLegacyObject(trimmed)
    }
    private static func decodeFromLegacyObject(_ text: String) -> OTST3ThemeSeedPalette? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let obj = jsonObject(trimmed) else { return nil }
        func color(_ key: String) -> OTST3Color? {
            guard let s = obj[key] as? String,
                  !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return OTST3Color.parse(s)
        }
        guard let primary = color("primary") else { return nil }
        return OTST3ThemeSeedPalette(
            primary: primary,
            secondary: color("secondary") ?? primary,
            tertiary: color("tertiary") ?? primary,
            neutral: color("neutral") ?? primary)
    }
    static func extractNameFromJsonOrNull(_ text: String) -> String? {
        guard let name = jsonObject(text)?["name"] as? String,
              !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return name
    }
    private static func decodedPreferenceJson(_ value: String) -> String? {
        guard value.hasPrefix(preferencePrefix) else { return nil }
        var b64 = String(value.dropFirst(preferencePrefix.count))
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func decodeFromPreference(_ value: String) -> OTST3ThemeSeedPalette? {
        decodedPreferenceJson(value).flatMap { decodeFromJson($0) }
    }
    static func extractNameFromPreference(_ value: String) -> String? {
        decodedPreferenceJson(value).flatMap { extractNameFromJsonOrNull($0) }
    }
}

/// Derived preview scheme. Android wraps previews in OpenTuneTheme(seedPalette)
/// which generates a full M3 HCT scheme; here seed roles map directly and
/// surfaces use OTTheme dark tokens / light equivalents (captioned limit).
struct OTST3Scheme {
    var palette: OTST3ThemeSeedPalette
    var isDark: Bool
    var primary: Color { palette.primary.color }
    var onPrimary: Color { palette.primary.onColor }
    var secondary: Color { palette.secondary.color }
    var onSecondary: Color { palette.secondary.onColor }
    var tertiary: Color { palette.tertiary.color }
    var onTertiary: Color { palette.tertiary.onColor }
    var primaryContainer: Color { palette.primary.opacity(isDark ? 0.35 : 0.18) }
    var secondaryContainer: Color { palette.secondary.opacity(isDark ? 0.35 : 0.18) }
    var onSecondaryContainer: Color { onSurface }
    var tertiaryContainer: Color { palette.tertiary.opacity(isDark ? 0.35 : 0.18) }
    var onTertiaryContainer: Color { onSurface }
    var surface: Color { isDark ? OTTheme.surface : .white }
    var surfaceContainerLow: Color {
        isDark ? OTTheme.surfaceContainer : Color(red: 0.96, green: 0.96, blue: 0.97)
    }
    var surfaceContainer: Color {
        isDark ? OTTheme.surfaceContainer : Color(red: 0.94, green: 0.94, blue: 0.95)
    }
    var surfaceContainerHigh: Color {
        isDark ? OTTheme.surfaceContainerHigh : Color(red: 0.91, green: 0.91, blue: 0.92)
    }
    var surfaceVariant: Color { isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.12) }
    var onSurface: Color { isDark ? .white : .black }
    var onSurfaceVariant: Color { isDark ? OTTheme.onSurfaceVariant : Color.black.opacity(0.65) }
    var outlineVariant: Color { isDark ? OTTheme.outline : Color.black.opacity(0.2) }
}

private enum OTST3SeedRole: String, CaseIterable { // SeedRole
    case primary = "PRIMARY", secondary = "SECONDARY",
         tertiary = "TERTIARY", neutral = "NEUTRAL"
    var label: String {
        switch self {
        case .primary: return "Primary" // theme_seed_primary
        case .secondary: return "Secondary" // theme_seed_secondary
        case .tertiary: return "Tertiary" // theme_seed_tertiary
        case .neutral: return "Neutral" // theme_seed_neutral
        }
    }
}

/// FileDocument for ActivityResultContracts.CreateDocument("application/json").
struct OTST3ThemeDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String
    init(text: String = "") { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents
            .flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct OTST3ThemeCreatorScreen: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onCopy: (String) -> Void = { _ in } // parent wires UIPasteboard

    @AppStorage(PrefKey.customThemeColor)
    private var customThemeValue: String = OTST3ThemePalettes.default.id
    @AppStorage(PrefKey.dynamicTheme) private var dynamicThemeEnabled = true

    @State private var themeName: String
    @State private var primary: OTST3Color
    @State private var secondary: OTST3Color
    @State private var tertiary: OTST3Color
    @State private var neutral: OTST3Color
    @State private var activeRole: OTST3SeedRole = .primary
    @State private var showImportErrorDialog = false
    @State private var importErrorText = ""
    @State private var toast: String? = nil
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var exportDocument = OTST3ThemeDocument()
    @State private var exportFilename = "OpenTune Theme.json"

    init(onBack: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {},
         onCopy: @escaping (String) -> Void = { _ in }) {
        self.onBack = onBack; self.onBackToMain = onBackToMain; self.onCopy = onCopy
        // seedFromPrefs + rememberSaveable(customThemeValue) initial values
        let stored = UserDefaults.standard.string(forKey: PrefKey.customThemeColor)
            ?? OTST3ThemePalettes.default.id
        let seed = OTST3ThemeSeedPaletteCodec.decodeFromPreference(stored)
            ?? OTST3ThemePalettes.findById(stored)?.toSeedPalette()
            ?? OTST3ThemePalettes.default.toSeedPalette()
        _themeName = State(initialValue:
            OTST3ThemeSeedPaletteCodec.extractNameFromPreference(stored) ?? "")
        _primary = State(initialValue: seed.primary)
        _secondary = State(initialValue: seed.secondary)
        _tertiary = State(initialValue: seed.tertiary)
        _neutral = State(initialValue: seed.neutral)
    }

    private var currentPalette: OTST3ThemeSeedPalette {
        OTST3ThemeSeedPalette(primary: primary, secondary: secondary,
                              tertiary: tertiary, neutral: neutral)
    }
    private var activeColor: OTST3Color {
        switch activeRole {
        case .primary: return primary
        case .secondary: return secondary
        case .tertiary: return tertiary
        case .neutral: return neutral
        }
    }
    private func applyThemeToPrefs() {
        dynamicThemeEnabled = false
        customThemeValue = OTST3ThemeSeedPaletteCodec.encodeForPreference(
            currentPalette,
            name: themeName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : themeName)
        toast = "Theme applied" // R.string.theme_applied
    }
    private func reseed(from value: String) { // rememberSaveable(customThemeValue)
        let seed = OTST3ThemeSeedPaletteCodec.decodeFromPreference(value)
            ?? OTST3ThemePalettes.findById(value)?.toSeedPalette()
            ?? OTST3ThemePalettes.default.toSeedPalette()
        themeName = OTST3ThemeSeedPaletteCodec.extractNameFromPreference(value) ?? ""
        primary = seed.primary; secondary = seed.secondary
        tertiary = seed.tertiary; neutral = seed.neutral
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 0) {
                    OTST3ThemeHeroPreview(palette: currentPalette)
                        .padding(.horizontal, 16).padding(.bottom, 12)
                    OTST3ThemeRichPreview(palette: currentPalette)
                        .padding(.horizontal, 16).padding(.vertical, 12)

                    VStack(alignment: .leading, spacing: 0) { // Card r20 surfaceContainerLow
                        Text("Theme Details") // theme_meta_title, titleSmall
                            .font(.poppins(14, weight: .medium)).foregroundStyle(.white)
                        Spacer(minLength: 10)
                        TextField("Name (optional)", text: Binding( // theme_name_optional
                            get: { themeName },
                            set: { themeName = String($0.prefix(48)) }))
                            .font(.poppins(16)).foregroundStyle(.white)
                            .padding(16)
                            .overlay(RoundedRectangle(cornerRadius: 4)
                                .stroke(OTTheme.outline))
                            .submitLabel(.done) // ImeAction.Done
                        Spacer(minLength: 12)
                        Button { applyThemeToPrefs() } label: {
                            Text("Apply Theme") // theme_apply_button
                                .font(.poppins(14, weight: .medium))
                                .foregroundStyle(primary.onColor)
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(primary.color, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 16).padding(.vertical, 12)

                    OTST3SeedRolePicker(activeRole: activeRole,
                                        onRoleChange: { activeRole = $0 })
                        .padding(.horizontal, 16).padding(.vertical, 8)

                    OTST3SeedColorEditor(
                        role: activeRole, color: activeColor,
                        onColorChange: { newColor in
                            switch activeRole {
                            case .primary: primary = newColor
                            case .secondary: secondary = newColor
                            case .tertiary: tertiary = newColor
                            case .neutral: neutral = newColor
                            }
                        },
                        onCopy: onCopy,
                        onToast: { toast = $0 })
                        .padding(.horizontal, 16).padding(.vertical, 8)

                    Spacer(minLength: 96)
                    Spacer(minLength: 168) // player-aware bottom inset
                }
            }
            // floatingActionButton: Import / Export ExtendedFABs, spacing 12, h16
            HStack(spacing: 12) {
                Button { showImporter = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.counterclockwise") // R.drawable.restore
                        Text("Import Theme").font(.poppins(14, weight: .medium)) // import_theme
                    }
                    .foregroundStyle(.white) // onSurface
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .background(OTTheme.surfaceContainerHigh,
                                in: RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                Button {
                    let trimmed = themeName.trimmingCharacters(in: .whitespaces)
                    let base = trimmed.isEmpty ? "OpenTune Theme" : trimmed
                    let safe = String(base.map { ch -> Character in
                        ch.isLetter || ch.isNumber || ch == " " || ch == "_" || ch == "-"
                            ? ch : "_"
                    }.prefix(64)) // Regex("[^a-zA-Z0-9 _\\-]") -> "_", take(64)
                    exportFilename = "\(safe).json"
                    exportDocument = OTST3ThemeDocument(text:
                        OTST3ThemeSeedPaletteCodec.encodeAsJson(
                            currentPalette,
                            name: trimmed.isEmpty ? nil : themeName))
                    showExporter = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up") // R.drawable.share
                        Text("Export Theme").font(.poppins(14, weight: .medium)) // export_theme
                    }
                    .foregroundStyle(primary.onColor) // onPrimary
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .background(primary.color, in: RoundedRectangle(cornerRadius: 16))
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 168) // above floating toolbar + mini player
        }
        .otBackground()
        .navigationTitle("Theme Creator") // theme_creator_title
        .navigationBarTitleDisplayMode(.inline)
        .otst3BackButton(onBack: onBack, onBackToMain: onBackToMain)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Reset") { // R.string.reset
                    primary = OTST3ThemePalettes.default.primary
                    secondary = OTST3ThemePalettes.default.secondary
                    tertiary = OTST3ThemePalettes.default.tertiary
                    neutral = OTST3ThemePalettes.default.neutral
                    themeName = ""
                }
                .font(.poppins(14, weight: .medium))
                Button("Save") { applyThemeToPrefs() } // R.string.save
                    .font(.poppins(14, weight: .medium))
            }
        }
        .otst3Toast($toast)
        .onChange(of: customThemeValue) { _, v in reseed(from: v) }
        // OpenDocument(arrayOf("application/json", "text/plain", "*/*"))
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.json, .plainText, .data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            if let imported = OTST3ThemeSeedPaletteCodec.decodeFromJson(text) {
                let name = OTST3ThemeSeedPaletteCodec.extractNameFromJsonOrNull(text)
                dynamicThemeEnabled = false
                customThemeValue = OTST3ThemeSeedPaletteCodec.encodeForPreference(
                    imported, name: name)
                toast = "Theme imported" // theme_import_success
            } else {
                importErrorText = String(text.prefix(1200))
                showImportErrorDialog = true
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument,
                      contentType: .json, defaultFilename: exportFilename) { result in
            switch result {
            case .success: toast = "Theme exported" // theme_export_success
            case .failure: toast = "Export failed" // theme_export_failed
            }
        }
        .alert("Can't import theme", isPresented: $showImportErrorDialog) { // theme_import_failed_title
            Button("OK") { showImportErrorDialog = false }
        } message: {
            Text(importErrorText.trimmingCharacters(in: .whitespaces).isEmpty
                 ? "Import failed" : importErrorText) // theme_import_failed, bodySmall
        }
    }
}

/// ThemeHeroPreview (ThemeCreatorScreen.kt:396-561), card h320 r26 shadow 18.
struct OTST3ThemeHeroPreview: View {
    var palette: OTST3ThemeSeedPalette
    @Environment(\.colorScheme) private var systemScheme
    var body: some View {
        let s = OTST3Scheme(palette: palette, isDark: systemScheme == .dark)
        ZStack {
            RadialGradient(colors: [s.primary.opacity(0.45), .clear],
                           center: .center, startRadius: 0, endRadius: 320)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Theme Preview") // theme_preview, titleMedium
                            .font(.poppins(16, weight: .medium)).foregroundStyle(s.onSurface)
                            .lineLimit(1).truncationMode(.tail)
                        Text("Tune colors, preview the result, then export or import.") // theme_creator_subtitle
                            .font(.poppins(12)).foregroundStyle(s.onSurfaceVariant)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    Spacer()
                    ZStack {
                        Circle().fill(s.primary).frame(width: 40, height: 40)
                            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                        Image(systemName: "paintpalette") // R.drawable.palette
                            .font(.system(size: 20)).foregroundStyle(s.onPrimary)
                    }
                }
                VStack(alignment: .leading, spacing: 10) { // inner card r20 surfaceContainerHigh
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(LinearGradient(colors: [s.primary, s.tertiary],
                                                 startPoint: .topLeading,
                                                 endPoint: .bottomTrailing))
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Now Playing").font(.poppins(14, weight: .medium)) // now_playing
                                .foregroundStyle(s.onSurface).lineLimit(1)
                            Text("A premium preview card") // theme_preview_trackline
                                .font(.poppins(12)).foregroundStyle(s.onSurfaceVariant)
                                .lineLimit(1).truncationMode(.tail)
                        }
                        Spacer()
                        ZStack {
                            Circle().fill(s.primary).frame(width: 40, height: 40)
                                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                            Image(systemName: "play.fill") // R.drawable.play
                                .font(.system(size: 20)).foregroundStyle(s.onPrimary)
                        }
                    }
                    Divider().overlay(s.outlineVariant.opacity(0.6))
                    HStack(spacing: 10) {
                        ForEach(Array([s.primary, s.secondary, s.tertiary,
                                       s.surfaceVariant].enumerated()), id: \.offset) { _, c in
                            Capsule().fill(c).frame(maxWidth: .infinity).frame(height: 8)
                        }
                    }
                }
                .padding(14)
                .background(s.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 20))
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "wand.and.stars") // R.drawable.style
                            .font(.system(size: 18)).foregroundStyle(s.onPrimary)
                        Text("Primary Action") // theme_preview_primary_action, labelLarge
                            .font(.poppins(14, weight: .medium)).foregroundStyle(s.onPrimary)
                            .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(s.primary, in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    HStack(spacing: 10) {
                        Image(systemName: "slider.horizontal.3") // R.drawable.tune
                            .font(.system(size: 18)).foregroundStyle(s.onSurface)
                        Text("Secondary Action") // theme_preview_secondary_action
                            .font(.poppins(14, weight: .medium)).foregroundStyle(s.onSurface)
                            .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(s.surfaceContainerHigh, in: Capsule())
                }
                Spacer(minLength: 0)
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity).frame(height: 320)
        .background(s.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 26))
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: palette)
        // animateColorAsState spring StiffnessMediumLow per seed role
    }
}

/// ThemeRichPreview (ThemeCreatorScreen.kt:563-1085), card h560 r26 shadow 18,
/// inner vertical scroll, Light/Dark segment, component gallery.
struct OTST3ThemeRichPreview: View {
    var palette: OTST3ThemeSeedPalette
    @Environment(\.colorScheme) private var systemScheme
    @State private var isDark: Bool? = nil // rememberSaveable(systemDark)
    @State private var navSelected = 0
    @State private var chipSelected = true
    @State private var switchOn = true
    @State private var checkboxOn = true
    @State private var radioSelected = 0
    @State private var sliderValue: Double = 0.62
    @State private var query = "OpenTune"

    var body: some View {
        let dark = isDark ?? (systemScheme == .dark)
        let s = OTST3Scheme(palette: palette, isDark: dark)
        ZStack {
            LinearGradient(colors: [s.primary.opacity(0.22),
                                    s.tertiary.opacity(0.12), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Theme Preview").font(.poppins(16, weight: .medium))
                                .foregroundStyle(s.onSurface).lineLimit(1)
                            Text("Components & surfaces") // theme_preview_components_surfaces
                                .font(.poppins(12)).foregroundStyle(s.onSurfaceVariant)
                                .lineLimit(1).truncationMode(.tail)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            OTST3PreviewSegment(selected: !dark, text: "Light", // theme_preview_light
                                                scheme: s) { isDark = false }
                            OTST3PreviewSegment(selected: dark, text: "Dark", // theme_preview_dark
                                                scheme: s) { isDark = true }
                        }
                        .padding(4)
                        .background(s.surfaceContainerHigh, in: Capsule())
                    }

                    // Premium look card r22 surfaceContainer
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .center) {
                            otst3CircleIcon("arrow.left", scheme: s) // arrow_back
                            Spacer(minLength: 10)
                            Text("Premium look") // theme_preview_premium_look, titleSmall
                                .font(.poppins(14, weight: .medium))
                                .foregroundStyle(s.onSurface).lineLimit(1)
                            Spacer()
                            ZStack(alignment: .topTrailing) { // BadgedBox Badge "3"
                                otst3CircleIcon("sparkles", scheme: s) // new_release
                                Text("3").font(.poppins(10, weight: .medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.red, in: Capsule())
                                    .offset(x: 6, y: -6)
                            }
                            Spacer(minLength: 8)
                            otst3CircleIcon("ellipsis", scheme: s) // more_vert
                        }
                        HStack(spacing: 12) { // inner card r20 surfaceContainerHigh p12
                            RoundedRectangle(cornerRadius: 18)
                                .fill(LinearGradient(colors: [s.primary, s.tertiary],
                                                     startPoint: .topLeading,
                                                     endPoint: .bottomTrailing))
                                .frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Now Playing").font(.poppins(14, weight: .medium))
                                    .foregroundStyle(s.onSurface).lineLimit(1)
                                Text("Hues, contrasts, and elevation") // theme_preview_hues_contrasts
                                    .font(.poppins(12)).foregroundStyle(s.onSurfaceVariant)
                                    .lineLimit(1).truncationMode(.tail)
                            }
                            Spacer()
                            ZStack {
                                Circle().fill(s.primary).frame(width: 40, height: 40)
                                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                                Image(systemName: "play.fill").font(.system(size: 20))
                                    .foregroundStyle(s.onPrimary)
                            }
                        }
                        .padding(12)
                        .background(s.surfaceContainerHigh,
                                    in: RoundedRectangle(cornerRadius: 20))
                    }
                    .padding(14)
                    .background(s.surfaceContainer, in: RoundedRectangle(cornerRadius: 22))

                    // Buttons
                    otst3Section(s) {
                        OTST3PreviewSectionTitle(text: "Buttons", scheme: s) // theme_preview_buttons
                        HStack(spacing: 10) {
                            otst3Button("Primary", bg: s.primary, fg: s.onPrimary) {} // theme_preview_primary_btn
                            otst3Button("Elevated", bg: s.surfaceContainerHigh, fg: s.primary) {} // elevated_btn
                        }
                        HStack(spacing: 10) {
                            Button {} label: {
                                Text("Outlined").font(.poppins(14, weight: .medium)) // outlined_btn
                                    .foregroundStyle(s.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                                    .overlay(Capsule().stroke(s.outlineVariant))
                            }.buttonStyle(.plain)
                            Button { chipSelected.toggle() } label: {
                                Text("Text").font(.poppins(14, weight: .medium)) // text_btn
                                    .foregroundStyle(s.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                            }.buttonStyle(.plain)
                        }
                    }

                    // Chips (horizontal scroll)
                    otst3Section(s) {
                        OTST3PreviewSectionTitle(text: "Chips", scheme: s) // theme_preview_chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                otst3Chip(icon: "slider.horizontal.3", text: "Assist", // assist_chip
                                          bg: s.surfaceContainerHigh, fg: s.onSurface) {}
                                otst3Chip(icon: chipSelected ? "checkmark" : "line.3.horizontal.decrease",
                                          text: chipSelected ? "Selected" : "Filter", // selected/filter chip
                                          bg: chipSelected ? s.secondaryContainer
                                                           : s.surfaceContainerHigh,
                                          fg: chipSelected ? s.onSecondaryContainer : s.onSurface) {
                                    chipSelected.toggle()
                                }
                                otst3Chip(icon: nil, text: "Tertiary", // tertiary_chip
                                          bg: s.tertiaryContainer, fg: s.onTertiaryContainer) {}
                            }
                        }
                    }

                    // Inputs
                    otst3Section(s) {
                        OTST3PreviewSectionTitle(text: "Inputs", scheme: s) // theme_preview_inputs
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass") // R.drawable.search
                                .foregroundStyle(s.onSurfaceVariant)
                            TextField("Search", text: Binding( // R.string.search placeholder
                                get: { query },
                                set: { query = String($0.prefix(32)) }))
                                .font(.poppins(16)).foregroundStyle(s.onSurface)
                            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                                Button { query = "" } label: {
                                    Image(systemName: "xmark") // R.drawable.close
                                        .font(.system(size: 18)).foregroundStyle(s.onSurface)
                                        .padding(8)
                                        .background(s.surfaceContainerHigh, in: Circle())
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(s.surfaceContainerHigh,
                                    in: RoundedRectangle(cornerRadius: 4))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Disabled").font(.poppins(12)) // theme_preview_disabled_label
                                .foregroundStyle(s.onSurfaceVariant.opacity(0.6))
                            Text("Outline").font(.poppins(16))
                                .foregroundStyle(s.onSurface.opacity(0.38))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .overlay(RoundedRectangle(cornerRadius: 4)
                                    .stroke(s.outlineVariant.opacity(0.5)))
                        }
                    }

                    // Toggles
                    otst3Section(s) {
                        OTST3PreviewSectionTitle(text: "Toggles", scheme: s) // theme_preview_toggles
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Switch").font(.poppins(14, weight: .medium)) // theme_preview_switch
                                    .foregroundStyle(s.onSurface)
                                Text("On/off states").font(.poppins(12)) // switch_desc
                                    .foregroundStyle(s.onSurfaceVariant)
                            }
                            Spacer()
                            Toggle("", isOn: $switchOn).labelsHidden().tint(s.primary)
                        }
                        HStack(spacing: 12) {
                            Button { checkboxOn.toggle() } label: {
                                Image(systemName: checkboxOn
                                      ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 24))
                                    .foregroundStyle(checkboxOn ? s.primary : s.onSurfaceVariant)
                            }.buttonStyle(.plain)
                            Text("Checkbox").font(.poppins(14, weight: .medium)) // theme_preview_checkbox
                                .foregroundStyle(s.onSurface)
                            Spacer()
                            otst3Radio(selected: radioSelected == 0, scheme: s) { radioSelected = 0 }
                            otst3Radio(selected: radioSelected == 1, scheme: s) { radioSelected = 1 }
                        }
                        Slider(value: $sliderValue, in: 0...1).tint(s.primary)
                    }

                    // Progress
                    otst3Section(s) {
                        OTST3PreviewSectionTitle(text: "Progress", scheme: s) // theme_preview_progress
                        ProgressView(value: sliderValue).tint(s.primary)
                        HStack(alignment: .center) {
                            Text("Loading").font(.poppins(14, weight: .medium)) // theme_preview_loading
                                .foregroundStyle(s.onSurface)
                            Spacer()
                            ProgressView().tint(s.primary)
                                .frame(width: 22, height: 22) // strokeWidth 3
                        }
                    }

                    // List
                    otst3Section(s, spacing: 10) {
                        OTST3PreviewSectionTitle(text: "List", scheme: s) // theme_preview_list
                        otst3ListItem(icon: "music.note.list", // library_filled
                                      iconBg: s.secondaryContainer, iconFg: s.onSecondaryContainer,
                                      headline: "Playlist", // theme_preview_playlist
                                      supporting: "Curated picks • 24 tracks", // playlist_supporting
                                      trailingChevron: true, scheme: s)
                        Divider().overlay(s.outlineVariant.opacity(0.55))
                        otst3ListItem(icon: "heart.fill", // favorite
                                      iconBg: s.tertiaryContainer, iconFg: s.onTertiaryContainer,
                                      headline: "Liked songs", // liked_songs
                                      supporting: "Smart collection", // liked_supporting
                                      trailingChevron: false, scheme: s)
                    }

                    // NavigationBar (Home / Explore / Library)
                    HStack(spacing: 0) {
                        otst3NavItem(index: 0, icon: navSelected == 0 ? "house.fill" : "house",
                                     label: "Home", scheme: s) // home_filled/outlined, R.string.home
                        otst3NavItem(index: 1, icon: navSelected == 1 ? "safari.fill" : "safari",
                                     label: "Explore", scheme: s) // explore_filled/outlined
                        otst3NavItem(index: 2, icon: "music.note.list",
                                     label: "Library", scheme: s) // library_filled, filter_library
                    }
                    .padding(.vertical, 8)
                    .background(s.surfaceContainer, in: RoundedRectangle(cornerRadius: 22))

                    Spacer(minLength: 10)
                }
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 560)
        .background(s.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 26))
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: palette)
    }

    private func otst3CircleIcon(_ name: String, scheme s: OTST3Scheme) -> some View {
        Image(systemName: name).font(.system(size: 18)).foregroundStyle(s.onSurface)
            .padding(10).background(s.surfaceContainerHigh, in: Circle())
    }
    private func otst3Section<Content: View>(
        _ s: OTST3Scheme, spacing: CGFloat = 12,
        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(s.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 22))
    }
    private func otst3Button(_ text: String, bg: Color, fg: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.poppins(14, weight: .medium)).foregroundStyle(fg)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(bg, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        }.buttonStyle(.plain)
    }
    private func otst3Chip(icon: String?, text: String, bg: Color, fg: Color,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 18)) }
                Text(text).font(.poppins(14, weight: .medium))
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(bg, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.08)))
        }.buttonStyle(.plain)
    }
    private func otst3Radio(selected: Bool, scheme s: OTST3Scheme,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(selected ? s.primary : s.onSurfaceVariant, lineWidth: 2)
                    .frame(width: 20, height: 20)
                if selected { Circle().fill(s.primary).frame(width: 10, height: 10) }
            }
        }.buttonStyle(.plain)
    }
    private func otst3ListItem(icon: String, iconBg: Color, iconFg: Color,
                               headline: String, supporting: String,
                               trailingChevron: Bool, scheme s: OTST3Scheme) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(iconFg)
                .padding(10).background(iconBg, in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.poppins(16)).foregroundStyle(s.onSurface)
                Text(supporting).font(.poppins(14)).foregroundStyle(s.onSurfaceVariant)
            }
            Spacer()
            if trailingChevron {
                Image(systemName: "chevron.right") // navigate_next
                    .foregroundStyle(s.onSurfaceVariant)
            }
        }
    }
    private func otst3NavItem(index: Int, icon: String, label: String,
                              scheme s: OTST3Scheme) -> some View {
        let selected = navSelected == index
        return Button { navSelected = index } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 24))
                    .foregroundStyle(selected ? s.onSecondaryContainer : s.onSurfaceVariant)
                    .padding(.horizontal, 20).padding(.vertical, 4)
                    .background(selected ? s.secondaryContainer : Color.clear, in: Capsule())
                Text(label).font(.poppins(12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? s.onSurface : s.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }
}

/// PreviewSegment (ThemeCreatorScreen.kt:1087-1113)
struct OTST3PreviewSegment: View {
    var selected: Bool
    var text: String
    var scheme: OTST3Scheme
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            Text(text).font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(selected ? scheme.onPrimary : scheme.onSurface)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(selected ? scheme.primary : Color.clear, in: Capsule())
                .shadow(color: .black.opacity(selected ? 0.3 : 0),
                        radius: selected ? 8 : 0, y: 3)
                .lineLimit(1).truncationMode(.tail)
        }.buttonStyle(.plain)
    }
}

/// PreviewSectionTitle (ThemeCreatorScreen.kt:1115-1123), titleSmall
struct OTST3PreviewSectionTitle: View {
    var text: String
    var scheme: OTST3Scheme
    var body: some View {
        Text(text).font(.poppins(14, weight: .medium)).foregroundStyle(scheme.onSurface)
    }
}

/// SeedRolePicker (ThemeCreatorScreen.kt:1125-1174), card r20 p16 spacing 12
struct OTST3SeedRolePicker: View {
    var activeRole: OTST3SeedRole
    var onRoleChange: (OTST3SeedRole) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Seed Colors").font(.poppins(14, weight: .medium)) // theme_seed_colors
                .foregroundStyle(.white)
            HStack(spacing: 10) {
                OTST3SeedChip(label: OTST3SeedRole.primary.label,
                              selected: activeRole == .primary) { onRoleChange(.primary) }
                OTST3SeedChip(label: OTST3SeedRole.secondary.label,
                              selected: activeRole == .secondary) { onRoleChange(.secondary) }
            }
            HStack(spacing: 10) {
                OTST3SeedChip(label: OTST3SeedRole.tertiary.label,
                              selected: activeRole == .tertiary) { onRoleChange(.tertiary) }
                OTST3SeedChip(label: OTST3SeedRole.neutral.label,
                              selected: activeRole == .neutral) { onRoleChange(.neutral) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// SeedChip (ThemeCreatorScreen.kt:1176-1202)
struct OTST3SeedChip: View {
    var label: String
    var selected: Bool
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            Text(label).font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(selected ? OTTheme.accent.onColorForChip : Color.white)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh,
                            in: Capsule())
                .shadow(color: .black.opacity(selected ? 0.3 : 0),
                        radius: selected ? 6 : 0, y: 3)
                .lineLimit(1).truncationMode(.tail)
        }.buttonStyle(.plain)
    }
}

extension Color {
    /// onPrimary for the fixed accent (luminance rule, #ED5564 -> white).
    var onColorForChip: Color { .white }
}

/// SeedColorEditor (ThemeCreatorScreen.kt:1204-1344), card r20 p16 spacing 14
struct OTST3SeedColorEditor: View {
    var role: OTST3SeedRole
    var color: OTST3Color
    var onColorChange: (OTST3Color) -> Void
    var onCopy: (String) -> Void = { _ in }
    var onToast: (String) -> Void = { _ in }

    @State private var r: Double = 0
    @State private var g: Double = 0
    @State private var b: Double = 0
    @State private var hexInput: String = ""
    @State private var hexError = false

    private var hex: String { color.hexArgb } // String.format("#%08X", argb)
    private func commitRgb() {
        hexError = false
        onColorChange(OTST3Color(r: Int(r), g: Int(g), b: Int(b))) // alpha 0xFF
    }
    private func syncFromColor() { // LaunchedEffect(role, color.toArgb())
        r = Double(color.r); g = Double(color.g); b = Double(color.b)
        if !hexError { hexInput = hex } // LaunchedEffect(hex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(role.label) Color") // theme_editor_title "%1$s Color", titleSmall
                .font(.poppins(14, weight: .medium)).foregroundStyle(.white)
            HStack(spacing: 12) {
                Circle().fill(color.color).frame(width: 54, height: 54)
                    .overlay(Circle().stroke(OTTheme.outline, lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Hex").font(.poppins(12, weight: .medium)) // theme_editor_hex
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text(hex).font(.poppins(14, weight: .medium)).foregroundStyle(.white)
                }
                Spacer()
                Button {
                    onCopy(hex)
                    onToast("Copied to clipboard") // R.string.copied
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "link").font(.system(size: 18)) // R.drawable.link
                        Text("Copy").font(.poppins(14, weight: .medium)) // R.string.copy
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh, in: Capsule())
                }.buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Hex value (#RRGGBB or #AARRGGBB)") // theme_editor_hex_input
                    .font(.poppins(12))
                    .foregroundStyle(hexError ? Color.red : OTTheme.onSurfaceVariant)
                TextField("", text: Binding(
                    get: { hexInput },
                    set: { next in
                        hexInput = String(next.prefix(12))
                        if let parsed = OTST3Color.parse(
                            hexInput.trimmingCharacters(in: .whitespaces)) {
                            hexError = false
                            onColorChange(parsed)
                        } else {
                            hexError = true
                        }
                    }))
                    .font(.poppins(16)).foregroundStyle(.white)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.characters) // KeyboardType.Ascii
                    .submitLabel(.done)
                    .padding(16)
                    .overlay(RoundedRectangle(cornerRadius: 4)
                        .stroke(hexError ? Color.red : OTTheme.outline,
                                lineWidth: hexError ? 2 : 1))
            }
            OTST3RgbSlider(label: "R", value: Binding(
                get: { Int(r) }, set: { r = Double($0); commitRgb() }),
                color: OTST3Color(argb: 0xFFE5_3935).color)
            OTST3RgbSlider(label: "G", value: Binding(
                get: { Int(g) }, set: { g = Double($0); commitRgb() }),
                color: OTST3Color(argb: 0xFF43_A047).color)
            OTST3RgbSlider(label: "B", value: Binding(
                get: { Int(b) }, set: { b = Double($0); commitRgb() }),
                color: OTST3Color(argb: 0xFF1E_88E5).color)
            OTST3PresetSwatches(current: color, onPick: onColorChange)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 20))
        .onAppear { syncFromColor() }
        .onChange(of: role) { _, _ in hexError = false; syncFromColor() }
        .onChange(of: color) { _, _ in syncFromColor() }
    }
}

/// RgbSlider (ThemeCreatorScreen.kt:1346-1381), value 0..255, label w44
struct OTST3RgbSlider: View {
    var label: String
    @Binding var value: Int
    var color: Color
    var body: some View {
        HStack(spacing: 12) {
            Text(label).font(.poppins(14, weight: .medium)).foregroundStyle(color)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
            Slider(value: Binding(
                get: { Double(value) },
                set: { value = min(max(Int($0), 0), 255) }), in: 0...255)
                .tint(color)
            Text("\(value)").font(.poppins(14, weight: .medium))
                .foregroundStyle(.white).frame(width: 44, alignment: .leading)
        }
    }
}

/// PresetSwatches (ThemeCreatorScreen.kt:1383-1423): 32dp circles spacing 10.
/// Android Row overflows/clips past screen edge; iOS uses horizontal scroll
/// so all 18 swatches stay reachable (captioned deviation).
struct OTST3PresetSwatches: View {
    var current: OTST3Color
    var onPick: (OTST3Color) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Presets").font(.poppins(14, weight: .medium)) // theme_presets_title
                .foregroundStyle(OTTheme.onSurfaceVariant)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(OTST3ThemePalettes.presetPrimaries, id: \.argb) { c in
                        let selected = c.argb == current.argb
                        Button { onPick(c) } label: {
                            Circle().fill(c.color).frame(width: 32, height: 32)
                                .overlay(Circle().stroke(
                                    selected ? Color.white : OTTheme.outline,
                                    lineWidth: selected ? 2 : 1))
                                .shadow(color: .black.opacity(0.35),
                                        radius: selected ? 8 : 2, y: 2)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - UpdateScreen.kt (759 lines)
// iOS-impossible: downloading + installing an APK (Updater.downloadApk /
// installApk, File(cacheDir,"update.apk"), unknown-sources install intent)
// has no iOS equivalent — apps update via App Store / TestFlight / sideload
// re-sign. The sheet keeps Android layout/progress states; onDownload is
// injected (default opens releasePageUrl) and captioned in the UI flow.

struct OTST3UpdateInfo: Equatable { // utils/Updater.kt UpdateInfo
    var tagName: String
    var versionName: String
    var downloadUrl: String
    var releasePageUrl: String
    var releaseNotes: String?
    var publishedAt: String
}

struct OTST3GitCommit: Identifiable, Equatable { // utils/Updater.kt GitCommit
    var sha: String
    var message: String
    var author: String
    var date: String
    var url: String
    var id: String { sha + url }
}

enum OTST3UpdateChannel: String, CaseIterable { // constants UpdateChannel
    case stable = "STABLE", nightly = "NIGHTLY"
    var label: String { self == .stable ? "Stable" : "Nightly" } // channel_stable/nightly
}

struct OTST3UpdateDeps {
    var currentVersion: String = // BuildConfig.VERSION_NAME (build.gradle 3.1.29)
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.29"
    /// Updater.checkForUpdate(version, forceRefresh: true)
    var checkForUpdate: (String) async throws -> OTST3UpdateInfo? = { _ in nil }
    /// Updater.getLatestVersionName(forceRefresh:)
    var latestVersionName: (Bool) async throws -> String = { _ in
        throw NSError(domain: "OTST3Update", code: -1,
                      userInfo: [NSLocalizedDescriptionKey: "Unknown error"])
    }
    /// Updater.getCommitHistory(30)
    var commitHistory: (Int) async throws -> [OTST3GitCommit] = { _ in [] }
    /// Updater.getLatestReleaseInfo().htmlUrl (nightly install url source)
    var latestReleaseHtmlUrl: () async throws -> String = { "" }
    /// Updater.isSameVersion (semver major/minor/patch/prerelease, else trim eq)
    var isSameVersion: (String, String) -> Bool = OTST3UpdateDeps.defaultIsSameVersion
    /// APK download+install: iOS-impossible (see MARK caption). Default opens
    /// the release page; progress callback mirrors downloadApk flow (0...1).
    var downloadAndInstall: (OTST3UpdateInfo, @escaping (Float) -> Void) async -> Void = { info, _ in
        if let url = URL(string: info.releasePageUrl) {
            await MainActor.run { OTST3UpdateDeps.openURL(url) }
        }
    }
    /// POST_NOTIFICATIONS runtime permission (API 33+); parent wires
    /// UNUserNotificationCenter.requestAuthorization.
    var hasNotificationPermission: () -> Bool = { true }
    var requestNotificationPermission: (@escaping (Bool) -> Void) -> Void = { $0(true) }
    var schedulePeriodicUpdateCheck: () -> Void = {} // UpdateNotificationManager
    var cancelPeriodicUpdateCheck: () -> Void = {}
    var openUri: (String) -> Void = { s in
        if let url = URL(string: s) { OTST3UpdateDeps.openURL(url) }
    }
    var onNavigate: (String) -> Void = { _ in } // navController.navigate(route)

    static func openURL(_ url: URL) {
        // Parent may replace with UIApplication.shared.open (UIKit import there).
        NotificationCenter.default.post(name: Notification.Name("OTST3OpenURL"),
                                        object: url)
    }
    static func defaultIsSameVersion(_ a: String, _ b: String) -> Bool {
        func parse(_ s: String) -> (Int, Int, Int, String)? {
            var t = s.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
            let pre = t.split(separator: "-", maxSplits: 1)
            let core = pre[0].split(separator: ".")
            guard core.count >= 1, let major = Int(core[0]) else { return nil }
            let minor = core.count > 1 ? Int(core[1]) ?? -1 : 0
            let patch = core.count > 2 ? Int(core[2]) ?? -1 : 0
            if minor < 0 || patch < 0 { return nil }
            return (major, minor, patch, pre.count > 1 ? String(pre[1]) : "")
        }
        if let x = parse(a), let y = parse(b) {
            return x.0 == y.0 && x.1 == y.1 && x.2 == y.2 && x.3 == y.3
        }
        return a.trimmingCharacters(in: .whitespaces)
            == b.trimmingCharacters(in: .whitespaces)
    }
}

private enum OTST3UpdateCheckState: Equatable { // UpdateCheckState sealed
    case idle, loading, upToDate
    case updateAvailable(OTST3UpdateInfo)
    case error(String)
}

struct OTST3UpdateScreen: View {
    var deps = OTST3UpdateDeps()
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}

    @State private var nightlyInstallUrl =
        "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/app-universal-release.apk"
    @AppStorage("enableUpdateNotification") private var enableUpdateNotification = true
    @AppStorage("updateChannel") private var updateChannelRaw = OTST3UpdateChannel.stable.rawValue
    private var updateChannel: OTST3UpdateChannel {
        OTST3UpdateChannel(rawValue: updateChannelRaw) ?? .stable
    }

    @State private var commits: [OTST3GitCommit] = []
    @State private var isLoadingCommits = true
    @State private var latestVersion: String? = nil
    @State private var isExpanded = true
    @State private var updateCheckState: OTST3UpdateCheckState = .idle
    @State private var showUpdateBottomSheet = false
    @State private var pendingUpdateInfo: OTST3UpdateInfo? = nil
    @State private var downloadProgress: Float = 0
    @State private var isDownloading = false
    @State private var showNightlyConfirmDialog = false
    @State private var showNotifConfirmDialog = false
    @State private var hasNotificationPermission = true

    private func checkForUpdate() {
        if updateCheckState == .loading { return }
        Task {
            updateCheckState = .loading
            do {
                let info = try await deps.checkForUpdate(deps.currentVersion)
                if let latest = try? await deps.latestVersionName(true) {
                    latestVersion = latest
                }
                if let info {
                    pendingUpdateInfo = info
                    updateCheckState = .updateAvailable(info)
                    showUpdateBottomSheet = true
                } else {
                    updateCheckState = .upToDate
                }
            } catch {
                updateCheckState = .error(
                    (error as NSError).localizedDescription.isEmpty
                        ? "Unknown error" // unknown_error_short
                        : (error as NSError).localizedDescription)
            }
        }
    }

    var body: some View {
        ScrollView { // LazyColumn h16
            LazyVStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 8)
                // Current version card r16 primaryContainer alpha 0.3 p16
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center) {
                        ZStack {
                            Circle().fill(OTTheme.accent.opacity(0.1))
                                .frame(width: 48, height: 48)
                            Image(systemName: "arrow.triangle.2.circlepath") // R.drawable.update
                                .font(.system(size: 24)).foregroundStyle(OTTheme.accent)
                        }
                        Spacer(minLength: 16)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current Version") // current_version, labelMedium
                                .font(.poppins(12, weight: .medium))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                            Text(deps.currentVersion) // titleMedium Bold
                                .font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                            if let latest = latestVersion,
                               !deps.isSameVersion(latest, deps.currentVersion) {
                                Spacer(minLength: 2)
                                Text("Latest: \(latest)") // latest_version_format, bodySmall
                                    .font(.poppins(12)).foregroundStyle(OTTheme.accent)
                            }
                        }
                        Spacer()
                    }
                    Spacer(minLength: 14)
                    OTST3UpdateCheckButton(state: updateCheckState, onClick: checkForUpdate)
                    if updateCheckState == .upToDate || isErrorState {
                        Spacer(minLength: 8)
                        Text(statusMessage) // bodySmall
                            .font(.poppins(12)).foregroundStyle(statusColor)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(OTTheme.primaryContainer.opacity(0.3),
                            in: RoundedRectangle(cornerRadius: 16))
                Spacer(minLength: 16)

                OTST3PreferenceGroupTitle(title: "Notification") // notification_settings
                    .padding(.horizontal, -20)
                OTST3SwitchPreference(
                    title: "Enable Update Notification", // enable_update_notification
                    description: "Get notified when a new stable version is released", // _desc
                    icon: "sparkles", // R.drawable.new_release
                    checked: Binding(
                        get: { enableUpdateNotification },
                        set: { enabled in
                            if enabled {
                                showNotifConfirmDialog = true
                            } else {
                                enableUpdateNotification = false
                                deps.cancelPeriodicUpdateCheck()
                            }
                        }))
                    .padding(.horizontal, -20)

                OTST3ListPreference(
                    title: "Update Channel", // update_channel
                    icon: "slider.horizontal.3", // R.drawable.tune
                    selectedValue: updateChannel,
                    values: OTST3UpdateChannel.allCases,
                    valueText: { $0.label },
                    onValueSelected: { ch in
                        if ch == .nightly && updateChannel != .nightly {
                            showNightlyConfirmDialog = true
                        } else {
                            updateChannelRaw = ch.rawValue
                        }
                    })
                    .padding(.horizontal, -20)

                Spacer(minLength: 8)
                Button { deps.onNavigate("settings/changelog") } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 18))
                        Text("View Changelog").font(.poppins(14, weight: .medium)) // view_changelog
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(OTTheme.accent, in: Capsule())
                }.buttonStyle(.plain)

                if updateChannel == .nightly { // AnimatedVisibility
                    let latestHash = commits.first?.sha ?? "—"
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Nightly Builds").font(.poppins(16, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer(minLength: 6)
                        Text("Latest features and fixes from the development branch. May contain experimental features and occasional bugs")
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        Spacer(minLength: 10)
                        Text(latestHash).font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(OTTheme.accent)
                        Spacer(minLength: 14)
                        Button {
                            pendingUpdateInfo = OTST3UpdateInfo(
                                tagName: "nightly", versionName: latestHash,
                                downloadUrl: nightlyInstallUrl,
                                releasePageUrl: nightlyInstallUrl,
                                releaseNotes: "Nightly Build: \(latestHash)",
                                publishedAt: "")
                            showUpdateBottomSheet = true
                        } label: {
                            Text("Install").font(.poppins(14, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 12)
                                .background(OTTheme.accent, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.09), // surfaceVariant alpha 0.3
                                in: RoundedRectangle(cornerRadius: 16))
                    .padding(.top, 12)
                }

                Spacer(minLength: 16)
                OTST3PreferenceGroupTitle(title: "Development") // commit_history
                    .padding(.horizontal, -20)

                // Recent commits card r16 surfaceVariant alpha 0.3, animateContentSize
                VStack(spacing: 0) {
                    Button {
                        withAnimation { isExpanded.toggle() }
                    } label: {
                        HStack(alignment: .center) {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath") // R.drawable.history
                                    .font(.system(size: 20)).foregroundStyle(OTTheme.accent)
                                Text("Recent Commits") // recent_commits, titleSmall Medium
                                    .font(.poppins(14, weight: .medium))
                                    .foregroundStyle(.white)
                            }
                            Spacer()
                            Image(systemName: "chevron.down") // R.drawable.expand_more
                                .foregroundStyle(.white)
                                .rotationEffect(.degrees(isExpanded ? 180 : 0)) // rotationAngle
                                .animation(.default, value: isExpanded)
                        }
                        .padding(16).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if isExpanded {
                        Divider().overlay(OTTheme.outline.opacity(0.5))
                            .padding(.horizontal, 16)
                        if isLoadingCommits {
                            ProgressView().tint(OTTheme.accent)
                                .frame(width: 24, height: 24) // strokeWidth 2
                                .frame(maxWidth: .infinity).padding(32)
                        }
                    }
                }
                .background(Color.white.opacity(0.09),
                            in: RoundedRectangle(cornerRadius: 16))
                .animation(.default, value: isExpanded)

                if isExpanded && !isLoadingCommits {
                    ForEach(commits) { commit in
                        OTST3CommitItem(commit: commit) { deps.openUri(commit.url) }
                    }
                }
                Spacer(minLength: 16)
                Spacer(minLength: 168) // player-aware bottom inset
            }
            .padding(.horizontal, 16)
        }
        .otBackground()
        .navigationTitle("Updates") // R.string.updates
        .navigationBarTitleDisplayMode(.inline)
        .otst3BackButton(onBack: onBack, onBackToMain: onBackToMain)
        .task { // LaunchedEffect(Unit)
            hasNotificationPermission = deps.hasNotificationPermission()
            if let latest = try? await deps.latestVersionName(false) {
                latestVersion = latest
            }
            commits = (try? await deps.commitHistory(30)) ?? []
            isLoadingCommits = false
        }
        .task(id: updateChannel) { // LaunchedEffect(updateChannel)
            if updateChannel == .nightly {
                if let url = try? await deps.latestReleaseHtmlUrl(), !url.isEmpty {
                    nightlyInstallUrl = url
                }
            } else {
                nightlyInstallUrl =
                    "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/app-universal-release.apk"
            }
        }
        .sheet(isPresented: $showUpdateBottomSheet) {
            if let info = pendingUpdateInfo {
                OTST3UpdateDetailsBottomSheet(
                    info: info, isDownloading: isDownloading,
                    progress: downloadProgress,
                    onDownload: {
                        Task {
                            isDownloading = true
                            // Android: downloadApk -> cacheDir/update.apk -> installApk.
                            // iOS-impossible; injected handler (release page default).
                            await deps.downloadAndInstall(info) { downloadProgress = $0 }
                            isDownloading = false
                        }
                    },
                    onDismiss: { if !isDownloading { showUpdateBottomSheet = false } })
                    .presentationDetents([.large]) // skipPartiallyExpanded
                    .presentationDragIndicator(isDownloading ? .hidden : .visible)
                    .interactiveDismissDisabled(isDownloading)
            }
        }
        // Two BuildChannelInfoDialogs -> single alert (SwiftUI multi-alert limit)
        .alert(showNotifConfirmDialog ? "Enable Update Notification" : "Nightly",
               isPresented: Binding(
                get: { showNotifConfirmDialog || showNightlyConfirmDialog },
                set: { if !$0 { showNotifConfirmDialog = false
                                showNightlyConfirmDialog = false } })) {
            Button("OK") {
                if showNotifConfirmDialog {
                    showNotifConfirmDialog = false
                    if !hasNotificationPermission {
                        deps.requestNotificationPermission { granted in
                            hasNotificationPermission = granted
                            if granted {
                                enableUpdateNotification = true
                                deps.schedulePeriodicUpdateCheck()
                            }
                        }
                    } else {
                        enableUpdateNotification = true
                        deps.schedulePeriodicUpdateCheck()
                    }
                } else {
                    showNightlyConfirmDialog = false
                    updateChannelRaw = OTST3UpdateChannel.nightly.rawValue
                }
            }
            Button("Cancel", role: .cancel) {
                showNotifConfirmDialog = false
                showNightlyConfirmDialog = false
            }
        } message: { Text(OTST3BuildChannelInfoDialog.bodyText) }
    }

    private var isErrorState: Bool {
        if case .error = updateCheckState { return true }
        return false
    }
    private var statusMessage: String {
        switch updateCheckState {
        case .upToDate: return "You already have the latest version." // update_already_latest
        case .error(let m): return "Error: \(m)" // update_error_prefix
        default: return ""
        }
    }
    private var statusColor: Color {
        switch updateCheckState {
        case .upToDate: return Color(red: 0.62, green: 0.85, blue: 0.65) // tertiary
        case .error: return Color(red: 0.96, green: 0.55, blue: 0.52) // error
        default: return .white // onSurface
        }
    }
}

/// UpdateCheckButton (UpdateScreen.kt:533-587)
struct OTST3UpdateCheckButton: View {
    var state: OTST3UpdateCheckState
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) { // AnimatedContent fadeIn/fadeOut
                switch state {
                case .loading:
                    ProgressView().tint(.white).frame(width: 16, height: 16)
                    Text("Checking…") // checking_for_update
                case .upToDate:
                    Image(systemName: "checkmark").font(.system(size: 16)) // R.drawable.done
                    Text("Up to date") // up_to_date
                case .updateAvailable(let info):
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 16))
                    Text("View update (\(info.versionName))") // view_update
                case .error:
                    Text("Retry") // retry
                case .idle:
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 16))
                    Text("Updates") // updates
                }
            }
            .font(.poppins(14, weight: .medium)).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(containerColor, in: Capsule())
            .animation(.easeInOut(duration: 0.25), value: state)
        }
        .buttonStyle(.plain)
        .disabled(state == .loading)
        .opacity(state == .loading ? 0.7 : 1)
    }
    private var containerColor: Color {
        switch state {
        case .upToDate: return Color(red: 0.25, green: 0.55, blue: 0.35) // tertiary
        case .error: return Color(red: 0.72, green: 0.18, blue: 0.16) // error
        default: return OTTheme.accent // primary
        }
    }
}

/// UpdateDetailsBottomSheet (UpdateScreen.kt:589-697): top r28,
/// surfaceContainerHigh, drag handle hidden while downloading.
struct OTST3UpdateDetailsBottomSheet: View {
    var info: OTST3UpdateInfo
    var isDownloading: Bool
    var progress: Float
    var onDownload: () -> Void
    var onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New version available") // update_new_version_available, headlineSmall Bold
                .font(.poppins(24, weight: .bold)).foregroundStyle(.white)
            Spacer(minLength: 8)
            Text("Version \(info.versionName)") // update_version_label, titleMedium
                .font(.poppins(16, weight: .medium)).foregroundStyle(OTTheme.accent)
            Spacer(minLength: 24)
            if isDownloading {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text("Downloading update…") // update_downloading, bodyMedium SemiBold
                            .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                        Spacer()
                        Text("\(Int(progress * 100))%")
                            .font(.poppins(14, weight: .bold))
                            .foregroundStyle(OTTheme.accent)
                    }
                    // LinearWavyProgressIndicator h10 -> linear (no wavy on iOS)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.18)) // surfaceVariant
                            Capsule().fill(OTTheme.accent)
                                .frame(width: geo.size.width * CGFloat(min(max(progress, 0), 1)))
                        }
                    }.frame(height: 10)
                    Text("The app will restart once the download finishes.") // update_restart_notice
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    // iOS caption: APK install impossible; update via App Store/TestFlight.
                    Text("On iOS the update opens the release page — installing an APK directly isn't possible.")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if let notes = info.releaseNotes,
                       !notes.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text("Novedades").font(.poppins(14, weight: .semibold)) // literal
                            .foregroundStyle(OTTheme.accent)
                        Spacer(minLength: 12)
                        ScrollView { // h250 r20 surfaceContainerLow p16, MarkdownText
                            Text(OTST3Markdown.attributed(notes))
                                .font(.poppins(14)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 250)
                        .padding(16)
                        .background(OTTheme.surfaceContainer,
                                    in: RoundedRectangle(cornerRadius: 20))
                    }
                    Spacer(minLength: 28)
                    Button(action: onDownload) {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.circle") // R.drawable.download
                            Text("Actualizar ahora").font(.poppins(16, weight: .bold)) // literal
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(OTTheme.accent,
                                    in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(OTTheme.surfaceContainerHigh)
    }
}

enum OTST3Markdown { // ui/component MarkdownText (basic inline markdown)
    static func attributed(_ md: String) -> AttributedString {
        (try? AttributedString(markdown: md,
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(md)
    }
}

/// BuildChannelInfoDialog (UpdateScreen.kt:699-728) — body text literal,
/// shown via .alert above (title/OK/Cancel same).
enum OTST3BuildChannelInfoDialog {
    static let bodyText = """
    OpenTune provides two download channels for builds:

    • Stable builds
    Distributed via official GitHub Releases.
    These versions are tested and recommended for most users.

    • Nightly builds
    Automatically generated development builds hosted via nightly.link.
    Nightly builds may include experimental features, unfinished changes, or temporary regressions.

    By continuing, you acknowledge that nightly builds may be unstable and use them at your own risk.
    """
}

/// CommitItem (UpdateScreen.kt:730-759): card r12 surface p12, dot 8 primary.
struct OTST3CommitItem: View {
    var commit: OTST3GitCommit
    var onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            HStack(alignment: .top, spacing: 0) {
                Circle().fill(OTTheme.accent).frame(width: 8, height: 8)
                    .padding(.top, 4)
                Spacer(minLength: 12)
                VStack(alignment: .leading, spacing: 4) {
                    Text(commit.message).font(.poppins(14)).foregroundStyle(.white)
                        .lineLimit(2).truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 8) {
                        Text(commit.sha)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(OTTheme.accent)
                        Text("•").font(.poppins(11))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        Text(commit.author).font(.poppins(11))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        if !commit.date.isEmpty {
                            Text("•").font(.poppins(11))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                            Text(OTST3CommitItem.formatCommitDate(commit.date))
                                .font(.poppins(11))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                    }
                }
                Spacer()
                Image(systemName: "arrow.right") // R.drawable.arrow_forward
                    .font(.system(size: 16))
                    .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.5))
                    .padding(.leading, 8)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }
    /// formatCommitDate: "yyyy-MM-dd'T'HH:mm:ss'Z'" UTC -> "MMM d", else take(10)
    static func formatCommitDate(_ isoDate: String) -> String {
        let input = DateFormatter()
        input.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        input.locale = Locale(identifier: "en_US")
        input.timeZone = TimeZone(identifier: "UTC")
        guard let date = input.date(from: isoDate) else {
            return String(isoDate.prefix(10))
        }
        let output = DateFormatter()
        output.dateFormat = "MMM d"
        output.locale = .current
        return output.string(from: date)
    }
}

// MARK: - App.kt (369 lines) -> OTST3AppBootstrap
// Android-only, captioned: @HiltAndroidApp DI, Application subclass,
// PreferenceStore.start, Timber (+GlobalLogTree), Coil SingletonImageLoader,
// ":crash" process check, uncaught-handler launching DebugActivity then
// killProcess/exitProcess(2), Toast. iOS: plain bootstrap object the App
// entry point calls from init(); prefs = UserDefaults (same keys);
// observers = UserDefaults.didChangeNotification re-reads (distinctUntilChanged
// equivalent); crash handler persists stack under "extra_stack_trace" for the
// next launch (iOS cannot present UI after a crash or restart itself).
// NOTE: LastFM apiKey/secret are hardcoded in App.kt — NOT copied here;
// inject via deps (parent supplies from its own config/secrets store).

struct OTST3YouTubeLocale: Equatable { // innertube YouTubeLocale(gl, hl)
    var gl: String
    var hl: String
}

struct OTST3AppBootstrapDeps {
    var canvasArtworkCacheInit: () -> Void = {} // CanvasArtworkPlaybackCache.init
    var setYouTubeLocale: (OTST3YouTubeLocale) -> Void = { _ in }
    var setKuGouTraditionalChinese: (Bool) -> Void = { _ in }
    var lastFmInitialize: (_ apiKey: String, _ secret: String) -> Void = { _, _ in }
    var lastFmApiKey: String = "" // injected, see caption above
    var lastFmSecret: String = ""
    var setLastFmSessionKey: (String?) -> Void = { _ in }
    var setProxy: (_ type: String, _ host: String, _ port: Int) -> Void = { _, _, _ in }
    var setStreamBypassProxy: (Bool) -> Void = { _ in }
    var setUseLoginForBrowse: (Bool) -> Void = { _ in }
    var fetchVisitorData: () async throws -> String = { "" } // YouTube.visitorData()
    var setVisitorData: (String?) -> Void = { _ in }
    var setDataSyncId: (String?) -> Void = { _ in }
    var setCookie: (String?) throws -> Void = { _ in } // may throw parse error
    var setWebClientPoTokenEnabled: (Bool) -> Void = { _ in }
    var setPoToken: (String?) -> Void = { _ in }
    var setPoTokenGvs: (String?) -> Void = { _ in }
    var setPoTokenPlayer: (String?) -> Void = { _ in }
    var schedulePeriodicUpdateCheck: () -> Void = {}
    var toast: (String) -> Void = { _ in }
    var reportException: (Error) -> Void = { _ in }
    var logError: (String) -> Void = { _ in } // Timber.e
    /// ThemePalettes.generateRandomPalette(): HCT random hue/sat/lightness with
    /// secondary +30..90°, tertiary -30..90°, neutral low-sat. Default below
    /// approximates HCT with HSL (same ranges/shifts).
    var generateRandomPalette: () -> OTST3ThemeSeedPalette = OTST3AppBootstrapDeps.defaultRandomPalette

    static func defaultRandomPalette() -> OTST3ThemeSeedPalette {
        func hsl(_ h: Double, _ s: Double, _ l: Double) -> OTST3Color {
            let c = (1 - abs(2 * l - 1)) * s
            let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
            let m = l - c / 2
            let (r, g, b): (Double, Double, Double)
            switch h {
            case ..<60: (r, g, b) = (c, x, 0)
            case ..<120: (r, g, b) = (x, c, 0)
            case ..<180: (r, g, b) = (0, c, x)
            case ..<240: (r, g, b) = (0, x, c)
            case ..<300: (r, g, b) = (x, 0, c)
            default: (r, g, b) = (c, 0, x)
            }
            return OTST3Color(r: Int(((r + m) * 255).rounded()),
                              g: Int(((g + m) * 255).rounded()),
                              b: Int(((b + m) * 255).rounded()))
        }
        let primaryHue = Double.random(in: 0..<360)
        let primarySaturation = 0.5 + Double.random(in: 0..<0.4) // 50-90%
        let primaryLightness = 0.4 + Double.random(in: 0..<0.25) // 40-65%
        let primary = hsl(primaryHue, primarySaturation, primaryLightness)
        let secondaryHue = (primaryHue + 30 + Double.random(in: 0..<60))
            .truncatingRemainder(dividingBy: 360)
        let secondary = hsl(secondaryHue, primarySaturation * 0.9,
                            min(primaryLightness * 1.1, 1))
        let tertiaryHue = (primaryHue - 30 - Double.random(in: 0..<60) + 360)
            .truncatingRemainder(dividingBy: 360)
        let tertiary = hsl(tertiaryHue, primarySaturation * 0.8,
                           primaryLightness * 0.95)
        let neutralHue = (primaryHue + Double.random(in: 0..<20) - 10 + 360)
            .truncatingRemainder(dividingBy: 360)
        let neutral = hsl(neutralHue, 0.1, primaryLightness * 0.8)
        return OTST3ThemeSeedPalette(primary: primary, secondary: secondary,
                                     tertiary: tertiary, neutral: neutral)
    }
}

final class OTST3AppBootstrap: ObservableObject {
    static private(set) var instance: OTST3AppBootstrap? // companion lateinit instance
    var deps: OTST3AppBootstrapDeps
    @Published private(set) var isInitialized = false
    @Published private(set) var locale = OTST3YouTubeLocale(gl: "US", hl: "en")
    private var didRunImageCacheTrim = false // AtomicBoolean(false)
    private var observer: NSObjectProtocol?
    private var lastSeen: [String: String] = [:] // distinctUntilChanged state

    // constants/PreferenceKeys.kt LanguageCodeToName / CountryCodeToName keys
    static let languageCodes: Set<String> = [
        "en", "en-GB", "ja", "ko", "vi", "zh", "zh-CN", "zh-TW", "fr", "de",
        "es", "pt", "pt-BR", "ru", "it", "nl", "pl", "tr", "ar", "hi", "th",
        "id", "ms", "uk", "cs", "el", "he", "hu", "ro", "fi", "da", "no",
        "sv", "sk", "bg", "hr", "sr", "lt", "lv", "et",
    ]
    static let countryCodes: Set<String> = [
        "JP", "KR", "US", "GB", "CN", "TW", "HK", "FR", "DE", "ES", "MX", "BR",
        "RU", "IT", "NL", "PL", "TR", "AU", "CA", "IN", "ID", "TH", "VN", "PH",
        "MY", "SG", "AR", "CL", "CO", "PE", "ZA", "EG", "SA", "AE",
    ]
    static let systemDefault = "SYSTEM_DEFAULT" // SYSTEM_DEFAULT

    init(deps: OTST3AppBootstrapDeps = OTST3AppBootstrapDeps()) {
        self.deps = deps
    }

    /// Application.onCreate(). processName ":crash" early-return is
    /// Android-only; pass nil on iOS.
    func onCreate(processName: String? = nil) {
        OTST3AppBootstrap.instance = self
        if processName?.hasSuffix(":crash") == true { return } // Timber only
        // PreferenceStore.start(this) + Timber.plant(...) — Android-only.
        initializeCriticalSync()
        initializeDeferredAsync()
    }

    private func initializeCriticalSync() {
        deps.canvasArtworkCacheInit()
        let current = Locale.current
        let languageTag = current.identifier
            .replacingOccurrences(of: "_", with: "-")
            .replacingOccurrences(of: "-Hant", with: "")
        let country = current.region?.identifier ?? ""
        let language = current.language.languageCode?.identifier ?? ""
        locale = OTST3YouTubeLocale(
            gl: OTST3AppBootstrap.countryCodes.contains(country) ? country : "US",
            hl: OTST3AppBootstrap.languageCodes.contains(language) ? language
                : (OTST3AppBootstrap.languageCodes.contains(languageTag)
                   ? languageTag : "en"))
        deps.setYouTubeLocale(locale)
        if languageTag == "zh-TW" {
            deps.setKuGouTraditionalChinese(true)
        }
        deps.lastFmInitialize(deps.lastFmApiKey, deps.lastFmSecret)
    }

    private func initializeDeferredAsync() {
        let defaults = UserDefaults.standard
        Task.detached { [weak self] in // applicationScope IO: first prefs read
            guard let self else { return }
            if let country = defaults.string(forKey: "contentCountry"), // ContentCountryKey
               country != OTST3AppBootstrap.systemDefault {
                await MainActor.run {
                    self.locale.gl = country
                    self.deps.setYouTubeLocale(self.locale)
                }
            }
            if let lang = defaults.string(forKey: "contentLanguage"), // ContentLanguageKey
               lang != OTST3AppBootstrap.systemDefault {
                await MainActor.run {
                    self.locale.hl = lang
                    self.deps.setYouTubeLocale(self.locale)
                }
            }
            self.deps.setLastFmSessionKey(defaults.string(forKey: "lastfmSession")) // LastFMSessionKey
            if defaults.bool(forKey: "proxyEnabled") { // ProxyEnabledKey == true
                do {
                    // ProxyTypeKey.toEnum(HTTP) + ProxyUrlKey!!.toInetSocketAddress()
                    let type = defaults.string(forKey: "proxyType") ?? "HTTP"
                    let url = defaults.string(forKey: "proxyUrl") ?? ""
                    let parts = url.split(separator: ":")
                    guard parts.count == 2, let port = Int(parts[1]) else {
                        throw NSError(domain: "OTST3Proxy", code: -1)
                    }
                    self.deps.setProxy(["HTTP", "SOCKS", "DIRECT"].contains(type)
                                       ? type : "HTTP", String(parts[0]), port)
                } catch {
                    await MainActor.run { self.deps.toast("Failed to parse proxy url.") }
                    self.deps.reportException(error)
                }
                self.deps.setStreamBypassProxy(
                    defaults.bool(forKey: "streamBypassProxy")) // StreamBypassProxyKey
            }
            if defaults.object(forKey: "useLoginForBrowse") as? Bool != false {
                self.deps.setUseLoginForBrowse(true) // UseLoginForBrowse != false
            }
            if defaults.bool(forKey: "randomThemeOnStartup") { // RandomThemeOnStartupKey
                let seed = self.deps.generateRandomPalette()
                let encoded = OTST3ThemeSeedPaletteCodec.encodeForPreference(
                    seed, name: "Random")
                defaults.set(encoded, forKey: PrefKey.customThemeColor)
            }
            await MainActor.run { self.isInitialized = true }
        }
        installCrashHandler()
        startPreferenceObservers()
        Task.detached { [weak self] in // EnableUpdateNotificationKey ?: true
            guard let self else { return }
            let enabled = defaults.object(forKey: "enableUpdateNotification")
                as? Bool ?? true
            if enabled { self.deps.schedulePeriodicUpdateCheck() }
        }
    }

    /// Thread.setDefaultUncaughtExceptionHandler -> DebugActivity intent +
    /// sleep(100) + killProcess + exitProcess(2): Android-only. iOS persists
    /// the stack for OTST3DebugActivity on next launch; process still dies.
    private func installCrashHandler() {
        NSSetUncaughtExceptionHandler { exception in
            let stack = ([exception.name.rawValue, exception.reason ?? ""]
                + exception.callStackSymbols).joined(separator: "\n")
            UserDefaults.standard.set(stack, forKey: OTST3DebugActivity.extraStackTrace)
            UserDefaults.standard.synchronize()
        }
    }

    /// dataStore.data.map{key}.distinctUntilChanged().collect{...} x8
    private func startPreferenceObservers() {
        applyObservedPreferences(initial: true)
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.applyObservedPreferences(initial: false)
        }
    }

    private func distinct(_ key: String, _ value: String?) -> Bool {
        let marker = value ?? "\u{0}nil"
        if lastSeen[key] == marker { return false }
        lastSeen[key] = marker
        return true
    }

    private func applyObservedPreferences(initial: Bool) {
        let defaults = UserDefaults.standard
        // VisitorDataKey: "null"/nil -> fetch, persist, apply
        let visitorData = defaults.string(forKey: "visitorData")
        if distinct("visitorData", visitorData) {
            if let visitorData, visitorData != "null" {
                deps.setVisitorData(visitorData)
            } else {
                Task { [weak self] in
                    guard let self else { return }
                    do {
                        let fresh = try await self.deps.fetchVisitorData()
                        if !fresh.isEmpty {
                            defaults.set(fresh, forKey: "visitorData")
                            self.deps.setVisitorData(fresh)
                        }
                    } catch {
                        self.deps.reportException(error)
                    }
                }
            }
        }
        // DataSyncIdKey: strip "||" suffix/prefix forms
        let dataSyncId = defaults.string(forKey: "dataSyncId")
        if distinct("dataSyncId", dataSyncId) {
            deps.setDataSyncId(dataSyncId.map { value in
                if !value.contains("||") { return value }
                if value.hasSuffix("||") {
                    return String(value.dropLast(2))
                        .components(separatedBy: "||").first ?? value
                }
                return value.components(separatedBy: "||").dropFirst()
                    .joined(separator: "||")
            })
        }
        // InnerTubeCookieKey ("innerTubeCookie" in PreferenceKeys.kt; note
        // Preferences.swift PrefKey.innertubeCookie spells it differently)
        let cookie = defaults.string(forKey: "innerTubeCookie")
        if distinct("innerTubeCookie", cookie) {
            do {
                try deps.setCookie(cookie)
            } catch {
                deps.logError("Could not parse cookie. Clearing existing cookie. \(error.localizedDescription)")
                OTST3AppBootstrap.forgetAccount()
            }
        }
        // WebClientPoTokenEnabledKey ?: false
        let poEnabled = defaults.bool(forKey: "webClientPoTokenEnabled")
        if distinct("webClientPoTokenEnabled", "\(poEnabled)") {
            deps.setWebClientPoTokenEnabled(poEnabled)
        }
        // PoTokenKey / PoTokenGvsKey / PoTokenPlayerKey: blank -> nil
        for (key, apply) in [("poToken", deps.setPoToken),
                             ("poTokenGvs", deps.setPoTokenGvs),
                             ("poTokenPlayer", deps.setPoTokenPlayer)] {
            let token = defaults.string(forKey: key)
            if distinct(key, token) {
                apply(token.flatMap {
                    $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
                })
            }
        }
        // LastFMSessionKey
        let session = defaults.string(forKey: "lastfmSession")
        if distinct("lastfmSession", session) {
            deps.setLastFmSessionKey(session)
        }
    }

    /// SingletonImageLoader.Factory.newImageLoader(context): Coil config.
    /// allowHardware(SDK>=P) has no iOS meaning (captioned); memory cache
    /// maxSizePercent 0.25 strongReferences; disk cacheDir/coil.
    func newImageLoaderConfig() -> OTST3ImageLoaderConfig {
        let defaults = UserDefaults.standard
        let smartTrimmer = defaults.object(forKey: "smartTrimmer") as? Bool ?? false
        let config = OTST3AppBootstrap.resolveImageDiskCacheConfig(
            defaults.object(forKey: PrefKey.maxImageCacheSize) as? Int)
        let directory = OTST3StorageDeps.coilDir
        if smartTrimmer && config.policy == .enabled && !didRunImageCacheTrim {
            didRunImageCacheTrim = true // compareAndSet(false, true)
            Task.detached { OTST3AppBootstrap.trimImageDiskCache(
                directory: directory, limitBytes: config.maxSizeBytes) }
        }
        return OTST3ImageLoaderConfig(
            crossfade: true, memoryCacheMaxPercent: 0.25,
            diskCacheDirectory: directory, diskCacheConfig: config)
    }

    /// trimImageDiskCache: oldest-first deletion until under limit.
    static func trimImageDiskCache(directory: URL, limitBytes: Int64) {
        if limitBytes <= 0 || limitBytes == Int64.max { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path),
              let e = fm.enumerator(at: directory, includingPropertiesForKeys:
                [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
        else { return }
        var files: [(url: URL, size: Int64, modified: Date)] = []
        for case let url as URL in e {
            let v = try? url.resourceValues(forKeys:
                [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey])
            if v?.isRegularFile == true {
                files.append((url, Int64(v?.fileSize ?? 0),
                              v?.contentModificationDate ?? .distantPast))
            }
        }
        files.sort { $0.modified < $1.modified }
        var currentSize = files.reduce(Int64(0)) { $0 + $1.size }
        if currentSize <= limitBytes { return }
        for file in files {
            if currentSize <= limitBytes { break }
            if (try? fm.removeItem(at: file.url)) != nil {
                currentSize -= file.size
            }
        }
    }

    /// companion forgetAccount(context): remove 7 keys on IO scope.
    static func forgetAccount() {
        Task.detached {
            let defaults = UserDefaults.standard
            for key in ["innerTubeCookie", // InnerTubeCookieKey
                        "poToken", // PoTokenKey
                        "visitorData", // VisitorDataKey
                        "dataSyncId", // DataSyncIdKey
                        "accountName", // AccountNameKey
                        "accountEmail", // AccountEmailKey
                        "accountChannelHandle"] { // AccountChannelHandleKey
                defaults.removeObject(forKey: key)
            }
        }
    }

    /// resolveImageDiskCacheConfig(maxImageCacheSizeMb: Int?)
    static func resolveImageDiskCacheConfig(
        _ maxImageCacheSizeMb: Int?) -> OTST3ImageDiskCacheConfig {
        let sizeMb = maxImageCacheSizeMb ?? 512
        if sizeMb == 0 {
            return OTST3ImageDiskCacheConfig(policy: .disabled, maxSizeBytes: 1)
        }
        if sizeMb < 0 {
            return OTST3ImageDiskCacheConfig(policy: .enabled, maxSizeBytes: Int64.max)
        }
        let bytesPerMb: Int64 = 1024 * 1024
        let safeSizeMb = min(Int64(sizeMb), Int64.max / bytesPerMb)
        return OTST3ImageDiskCacheConfig(policy: .enabled,
                                         maxSizeBytes: safeSizeMb * bytesPerMb)
    }
}

struct OTST3ImageDiskCacheConfig: Equatable { // ImageDiskCacheConfig
    enum Policy: Equatable { case enabled, disabled } // CachePolicy
    var policy: Policy
    var maxSizeBytes: Int64
}

struct OTST3ImageLoaderConfig: Equatable {
    var crossfade: Bool
    var memoryCacheMaxPercent: Double
    var diskCacheDirectory: URL
    var diskCacheConfig: OTST3ImageDiskCacheConfig
}

// MARK: - DebugActivity.kt (428 lines)
// Android-only: separate crash Activity in ":crash" process, finish(),
// restart via MainActivity intent CLEAR_TASK. iOS: present this screen on
// next launch when "extra_stack_trace" was persisted; Restart/Close injected
// (app cannot restart or finish itself on iOS — caption in deps defaults).

struct OTST3DebugDeps {
    var onRestart: () -> Void = {} // iOS-impossible; parent resets root view
    var onClose: () -> Void = {} // iOS-impossible; parent dismisses sheet
    var onCopy: (String) -> Void = { _ in } // parent wires UIPasteboard
    var deviceInfo: [(String, String)] = OTST3DebugActivity.buildDeviceInfo()
    var packageName: String = Bundle.main.bundleIdentifier ?? "" // context.packageName
    var versionName: String =
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    var versionCode: String =
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
}

struct OTST3DebugActivity: View {
    static let extraStackTrace = "extra_stack_trace" // EXTRA_STACK_TRACE
    var stack: String
    var deps = OTST3DebugDeps()
    @State private var timestampText: String

    init(stack: String? = nil, deps: OTST3DebugDeps = OTST3DebugDeps()) {
        // intent.getStringExtra(EXTRA_STACK_TRACE) ?: "No stack trace available"
        self.stack = stack
            ?? UserDefaults.standard.string(forKey: OTST3DebugActivity.extraStackTrace)
            ?? "No stack trace available"
        self.deps = deps
        let f = DateFormatter() // SimpleDateFormat("yyyy-MM-dd HH:mm:ss")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = .current
        _timestampText = State(initialValue: f.string(from: Date()))
    }

    private var previewText: String { // first line take(100) ?: "Unknown error"
        stack.split(separator: "\n", omittingEmptySubsequences: false)
            .first.map { String($0.prefix(100)) } ?? "Unknown error"
    }
    private var reportText: String {
        OTST3DebugActivity.buildCrashReport(
            timestampText: timestampText, stack: stack, deps: deps)
    }

    var body: some View {
        // OpenTuneTheme { Surface(background) { CrashReportScaffold } }
        OTST3CrashReportScreen(
            previewText: previewText, timestampText: timestampText,
            deviceInfo: deps.deviceInfo, stack: stack, reportText: reportText,
            onCopy: deps.onCopy,
            onRestart: deps.onRestart, onClose: deps.onClose)
            .background(OTTheme.background)
    }

    /// buildCrashReport(context, timestampText, stack)
    static func buildCrashReport(timestampText: String, stack: String,
                                 deps: OTST3DebugDeps) -> String {
        var header = "OpenTune crash report\n"
        if !timestampText.trimmingCharacters(in: .whitespaces).isEmpty {
            header += "Time: \(timestampText)\n"
        }
        if !deps.versionName.isEmpty || !deps.versionCode.isEmpty {
            header += "App: \(deps.versionName) (\(deps.versionCode))\n"
        }
        header += "Package: \(deps.packageName)\n"
        var deviceBlock = "\nDevice\n"
        for (k, v) in deps.deviceInfo { deviceBlock += "\(k): \(v)\n" }
        return header + deviceBlock + "\n\nStack trace\n" + stack + "\n"
    }

    /// buildDeviceInfo(context): same keys/order; Android Build.* fields map
    /// to iOS equivalents (captioned): OS "iOS x.y", manufacturer/brand Apple,
    /// model = hw.machine identifier, product/hardware/fingerprint "-".
    static func buildDeviceInfo() -> [(String, String)] {
        var sys = utsname()
        uname(&sys)
        let machine = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "iOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        let deviceName = ProcessInfo.processInfo.hostName
        func orDash(_ s: String) -> String {
            s.trimmingCharacters(in: .whitespaces).isEmpty ? "-" : s
        }
        return [
            ("OS version", osVersion),
            ("Phone name", deviceName.isEmpty ? machine : deviceName),
            ("Model", orDash(machine)),
            ("Manufacturer", "Apple"),
            ("Brand", "Apple"),
            ("Device", orDash(machine)),
            ("Product", "-"),
            ("Hardware", orDash(machine)),
            ("Fingerprint", "-"),
        ]
    }
}

/// CrashReportScreen + CrashReportScaffold (DebugActivity.kt:98-328)
struct OTST3CrashReportScreen: View {
    var previewText: String
    var timestampText: String
    var deviceInfo: [(String, String)]
    var stack: String
    var reportText: String
    var onCopy: (String) -> Void = { _ in }
    var onRestart: () -> Void = {}
    var onClose: () -> Void = {}

    private let errorContainer = Color(red: 0x8C / 255, green: 0x1D / 255, blue: 0x18 / 255)
    private let onErrorContainer = Color(red: 0xF9 / 255, green: 0xDE / 255, blue: 0xDC / 255)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                // Error card r18 errorContainer p16 spacing 6
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle") // R.drawable.error
                            .font(.system(size: 22)).foregroundStyle(onErrorContainer)
                        Text("Application crashed") // titleMedium SemiBold
                            .font(.poppins(16, weight: .semibold))
                            .foregroundStyle(onErrorContainer)
                    }
                    Text(previewText).font(.poppins(14)) // bodyMedium
                        .foregroundStyle(onErrorContainer.opacity(0.92))
                        .lineLimit(3).truncationMode(.tail)
                    if !timestampText.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(timestampText) // labelMedium
                            .font(.poppins(12, weight: .medium))
                            .foregroundStyle(onErrorContainer.opacity(0.82))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(errorContainer, in: RoundedRectangle(cornerRadius: 18))

                // Device info card r18 surfaceContainer p16 spacing 10
                VStack(alignment: .leading, spacing: 10) {
                    Text("Device info").font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white)
                    ForEach(Array(deviceInfo.enumerated()), id: \.offset) { index, pair in
                        if index != 0 {
                            Divider().overlay(OTTheme.outline.opacity(0.6))
                        }
                        OTST3KeyValueRow(keyText: pair.0, valueText: pair.1)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(OTTheme.surfaceContainer,
                            in: RoundedRectangle(cornerRadius: 18))

                // Stack trace card r18 surfaceContainer p16 spacing 10
                VStack(alignment: .leading, spacing: 10) {
                    Text("Stack trace").font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(stack) // SelectionContainer, bodySmall lineHeight 16
                        .font(.system(size: 12, design: .monospaced))
                        .lineSpacing(4)
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, minHeight: 220,
                               alignment: .topLeading)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(OTTheme.surfaceContainer,
                            in: RoundedRectangle(cornerRadius: 18))

                HStack(spacing: 10) {
                    Button(action: onRestart) {
                        Text("Restart").font(.poppins(14, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(OTTheme.accent,
                                        in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                    Button(action: onClose) {
                        Text("Close").font(.poppins(14, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Color(red: 0.72, green: 0.18, blue: 0.16), // error
                                        in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
                Spacer(minLength: 4)
                Spacer(minLength: 168)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(OTTheme.background)
        .navigationTitle("Crash Report") // titleLarge Bold, maxLines 1
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { onCopy(reportText) } label: {
                    Image(systemName: "doc.on.doc") // R.drawable.select_all
                }
                ShareLink(item: reportText) { // ACTION_SEND text/plain, "Share crash log"
                    Image(systemName: "square.and.arrow.up") // R.drawable.share
                }
                Button(action: onClose) {
                    Image(systemName: "xmark") // R.drawable.close
                }
            }
        }
    }
}

/// KeyValueRow (DebugActivity.kt:330-352): weights 0.42 / 0.58, spacing 12
struct OTST3KeyValueRow: View {
    var keyText: String
    var valueText: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(keyText).font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(0.42)
            Text(valueText).font(.poppins(14)) // bodyMedium
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(0.58)
        }
    }
}
// Batch 8C part 4 — literal dp->pt port. Parent adds imports:
// SwiftUI, Foundation, UIKit, WidgetKit, AppIntents. No imports/header here.
// Uses OTTheme + Font.poppins(size,weight:) from App/Theme.swift (app target).
// NOTE: widget types below also use OTTheme/Font.poppins; if this file is
// compiled into the widget extension, Theme.swift must be in that target too.
// All types OTROOT-prefixed. Destinations are injected AnyView closures with
// placeholder defaults; the parent wires real screens/player/menus.
// Material3 type scale -> pt: headlineSmall 24, headlineSmallEmphasized 24,
// titleLarge 22, bodyMedium 14, labelLarge 14, labelMedium 12, labelSmall 11.
// FastOutSlowInEasing -> .easeInOut, same durations. Spring(dampingRatio:
// 0.85, stiffness: 400) -> .spring(response: 0.31, dampingFraction: 0.85);
// NavigationBarAnimationSpec spring(NoBouncy, StiffnessLow=200) ->
// .spring(response: 0.45, dampingFraction: 1).

// MARK: - MainActivity.kt (2259 lines) — routes, deep links, scaffold

/// MainActivity companion object + LoginScreen.kt constants, exact strings.
enum OTROOTMain {
    static let actionSearch = "com.arturo254.opentune.action.SEARCH"
    static let actionLibrary = "com.arturo254.opentune.action.LIBRARY"
    static let actionDownloadQueue = "com.arturo254.opentune.action.DOWNLOAD_QUEUE"
    static let loginRoute = "login"                 // LOGIN_ROUTE
    static let loginURLArgument = "url"             // LOGIN_URL_ARGUMENT
    static let onboardingDefaultAccent = "default"  // OnboardingDefaultAccent
    static let systemDefault = "SYSTEM_DEFAULT"     // SYSTEM_DEFAULT
    static let versionName = "3.1.29"               // BuildConfig.VERSION_NAME
    static let appName = "OpenTune"                 // R.string.app_name
    // BottomSheet.kt anchors.
    static let dismissedAnchor = 0                  // DISMISSED_ANCHOR
    static let collapsedAnchor = 1                  // COLLAPSED_ANCHOR
    static let expandedAnchor = 2                   // EXPANDED_ANCHOR
    // Dimensions.kt.
    static let appBarHeight: CGFloat = 64           // AppBarHeight
    static let floatingToolbarHeight: CGFloat = 72
    static let slimFloatingToolbarHeight: CGFloat = 64
    static let floatingToolbarHorizontalPadding: CGFloat = 16
    static let floatingToolbarBottomPadding: CGFloat = 12
    static let miniPlayerHeight: CGFloat = 64
    static let miniPlayerBottomSpacing: CGFloat = 8
    /// WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND (useRail breakpoint).
    static let railMinWidth: CGFloat = 600

    /// buildLoginRoute(startUrl): blank -> "login", else "login?url=<encoded>".
    static func buildLoginRoute(_ startURL: String? = nil) -> String {
        let resolved = startURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resolved, !resolved.isEmpty else { return loginRoute }
        let encoded = resolved.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))
        ) ?? resolved
        return "\(loginRoute)?\(loginURLArgument)=\(encoded)"
    }
}

/// Every NavHost route string in NavigationBuilder.kt, exact. Parameterised
/// routes keep their "{arg}" pattern as rawValue; builders fill them in.
enum OTROOTRoute: String, CaseIterable {
    case home = "home"
    case search = "search"
    case moodAndGenres = "mood_and_genres"
    case library = "library"
    case downloadQueue = "download_queue"
    case history = "history"
    case stats = "stats"
    case yearInMusic = "year_in_music"
    case musicRecognition = "music_recognition"    // MusicRecognitionRoute
    case aiAssistant = "ai_assistant"               // AiAssistantRoute
    case musicVideo = "music_video"                 // MusicVideoRoute
    case carMode = "car_mode"                       // CarModeRoute
    case account = "account"
    case newRelease = "new_release"
    case chartsScreen = "charts_screen"
    case browse = "browse/{browseId}"
    case searchQuery = "search/{query}"
    case album = "album/{albumId}"
    case artist = "artist/{artistId}"
    case artistSongs = "artist/{artistId}/songs"
    case artistAlbums = "artist/{artistId}/albums"
    case artistItems = "artist/{artistId}/items?browseId={browseId}&params={params}"
    case onlinePlaylist = "online_playlist/{playlistId}"
    case localPlaylist = "local_playlist/{playlistId}"
    case autoPlaylist = "auto_playlist/{playlist}"
    case cachePlaylist = "cache_playlist/{playlist}"
    case topPlaylist = "top_playlist/{top}"
    case youtubeBrowse = "youtube_browse/{browseId}?params={params}"
    case settings = "settings"
    case settingsAppearance = "settings/appearance"
    case settingsPalettePicker = "settings/appearance/palette_picker"
    case settingsThemeCreator = "settings/appearance/theme_creator"
    case settingsAlwaysOnDisplay = "settings/appearance/always_on_display"
    case spotifyPlaylist = "spotify_playlist/{playlistId}"
    case settingsWidget = "settings/widget"
    case settingsContent = "settings/content"
    case settingsPlayer = "settings/player"
    case settingsStorage = "settings/storage"
    case settingsPrivacy = "settings/privacy"
    case settingsBackupRestore = "settings/backup_restore"
    case settingsDiscord = "settings/discord"
    case settingsIntegration = "settings/integration"
    case settingsMusicTogether = "settings/music_together"
    case settingsLastfm = "settings/lastfm"
    case settingsDiscordExperimental = "settings/discord/experimental"
    case settingsMisc = "settings/misc"
    case settingsUpdate = "settings/update"
    case settingsChangelog = "settings/changelog"
    case settingsDiscordLogin = "settings/discord/login"
    case settingsDiscordSocialLogin = "settings/discord/social_login"
    case settingsAndroidAuto = "settings/android_auto"
    case settingsAbout = "settings/about"
    case settingsPoToken = "settings/po_token"
    case customizeBackground = "customize_background"
    case login = "login?url={url}"
    case alwaysOnDisplay = "always_on_display"

    var route: String { rawValue }

    // Concrete-route builders (navController.navigate("album/$id") etc.).
    static func search(_ query: String) -> String {
        // URLEncoder.encode(it, "UTF-8"): space -> "+", like Java.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: ".-*_")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        return "search/\(encoded.replacingOccurrences(of: "%20", with: "+"))"
    }
    static func album(_ albumId: String) -> String { "album/\(albumId)" }
    static func artist(_ artistId: String) -> String { "artist/\(artistId)" }
    static func onlinePlaylist(_ playlistId: String) -> String { "online_playlist/\(playlistId)" }
    static func browse(_ browseId: String) -> String { "browse/\(browseId)" }

    /// topLevelScreens in MainActivity.
    static let topLevelRoutes: [String] = [
        OTROOTRoute.home.rawValue, OTROOTRoute.search.rawValue,
        OTROOTRoute.moodAndGenres.rawValue, OTROOTRoute.library.rawValue,
        OTROOTRoute.settings.rawValue,
    ]
}

/// Screens.kt sealed class (titleId/iconIdInactive/iconIdActive/route).
/// SF Symbols stand in for R.drawable.*; title = resolved R.string value.
struct OTROOTScreen: Identifiable, Equatable {
    var title: String
    var titleKey: String
    var iconInactive: String
    var iconActive: String
    var route: String
    var id: String { route }

    static let home = OTROOTScreen(title: "Home", titleKey: "home",
        iconInactive: "house", iconActive: "house.fill", route: "home")
    static let search = OTROOTScreen(title: "Search", titleKey: "search",
        iconInactive: "magnifyingglass", iconActive: "magnifyingglass", route: "search")
    static let library = OTROOTScreen(title: "Library", titleKey: "filter_library",
        iconInactive: "music.note.list", iconActive: "music.note.list", route: "library")
    static let downloadQueue = OTROOTScreen(title: "Download queue", titleKey: "download_queue",
        iconInactive: "arrow.down.circle", iconActive: "arrow.down.circle", route: "download_queue")
    static let moodAndGenres = OTROOTScreen(title: "Moods and genres", titleKey: "mood_and_genres",
        iconInactive: "theatermasks", iconActive: "theatermasks.fill", route: "mood_and_genres")
    /// Screens.MainScreens = listOf(Home, Search, MoodAndGenres, Library).
    static let mainScreens: [OTROOTScreen] = [.home, .search, .moodAndGenres, .library]
}

/// settings/AppearanceSettings.kt enums, exact case names as raw values
/// (rememberEnumPreference persists enum name).
enum OTROOTDarkMode: String, CaseIterable { case on = "ON", off = "OFF", auto = "AUTO" }
enum OTROOTNavigationTab: String, CaseIterable {
    case home = "HOME", search = "SEARCH", library = "LIBRARY"
}
/// constants/PreferenceKeys.kt SearchSource { LOCAL, ONLINE }.
enum OTROOTSearchSource: String, CaseIterable { case local = "LOCAL", online = "ONLINE" }

/// Player bottom-sheet anchor (DISMISSED 0 / COLLAPSED 1 / EXPANDED 2).
enum OTROOTPlayerAnchor: Int, Equatable {
    case dismissed = 0, collapsed = 1, expanded = 2
    init(rawAnchor: Int) {
        switch rawAnchor {
        case OTROOTMain.expandedAnchor: self = .expanded
        case OTROOTMain.dismissedAnchor: self = .dismissed
        default: self = .collapsed
        }
    }
}

/// Updater.UpdateInfo fields MainActivity reads.
struct OTROOTUpdateInfo: Equatable {
    var versionName: String
    var releaseNotes: String?
    var downloadURL: String
}

/// Home-shuffle lucky item kinds (Song/Album/Artist/Playlist local,
/// SongItem/AlbumItem/ArtistItem/PlaylistItem online). Parent resolves.
enum OTROOTShuffleSource: Equatable { case local, online }

/// Injected destinations + side-effect callbacks. Every default is a
/// placeholder so the root compiles standalone; parent wires real screens,
/// PlayerConnection/MusicService equivalents, database and Updater.
struct OTROOTConfig {
    /// navigationBuilder(navController, topAppBarScrollBehavior, latestVersionName):
    /// destination for a concrete route string.
    var destination: (String) -> AnyView = { route in
        AnyView(
            ZStack {
                OTTheme.background.ignoresSafeArea()
                Text(route).font(.poppins(15)).foregroundStyle(.white.opacity(0.82))
            }
        )
    }
    /// BottomSheetPlayer collapsed content (mini player, 64pt). Tap/drag
    /// expansion is handled by the root, like the Android bottom sheet.
    var miniPlayer: () -> AnyView = { AnyView(Color.clear.frame(height: OTROOTMain.miniPlayerHeight)) }
    /// BottomSheetPlayer expanded content (full player sheet).
    var expandedPlayer: (_ collapse: @escaping () -> Void) -> AnyView = { _ in
        AnyView(OTTheme.background.ignoresSafeArea())
    }
    /// LocalSearchScreen(query, navController, onDismiss, pureBlack).
    var localSearch: (_ query: String, _ dismiss: @escaping () -> Void) -> AnyView = { _, _ in
        AnyView(Color.clear)
    }
    /// OnlineSearchScreen(query, onQueryChange, navController, onSearch, onDismiss, pureBlack).
    var onlineSearch: (_ query: String, _ onQueryChange: @escaping (String) -> Void,
                       _ onSearch: @escaping (String) -> Void,
                       _ dismiss: @escaping () -> Void) -> AnyView = { _, _, _, _ in AnyView(Color.clear) }
    /// AccountSettingsDialog(navController, onDismiss, latestVersionName).
    var accountDialog: (_ dismiss: @escaping () -> Void, _ latestVersionName: String) -> AnyView = { _, _ in
        AnyView(Text("Account").font(.poppins(17, weight: .semibold)).padding(24))
    }
    /// OnboardingPresentation(onFinish, appearance, onAppearanceChange,
    /// selectedAccent, onAccentSelected).
    var onboarding: (_ finish: @escaping () -> Void) -> AnyView = { finish in
        AnyView(
            ZStack {
                OTTheme.background.ignoresSafeArea()
                Button("Get started") { finish() }.font(.poppins(16, weight: .semibold))
            }
        )
    }
    /// FloatingVoiceOverlay(navController, isPlayerExpanded).
    var voiceOverlay: (_ isPlayerExpanded: Bool) -> AnyView = { _ in AnyView(EmptyView()) }
    /// BottomSheetMenu(state = LocalMenuState.current), aligned bottom-center.
    var bottomSheetMenu: () -> AnyView = { AnyView(EmptyView()) }
    /// BottomSheetPage(state = LocalBottomSheetPageState.current).
    var bottomSheetPage: () -> AnyView = { AnyView(EmptyView()) }
    /// YouTubeSongMenu(song, navController, onDismiss) for a shared song id.
    var sharedSongMenu: (_ songId: String, _ dismiss: @escaping () -> Void) -> AnyView = { _, _ in
        AnyView(EmptyView())
    }
    /// HomeViewModel.accountImageUrl.
    var accountImageURL: URL? = nil
    /// HomeViewModel.allLocalItems / allYtItems non-empty (shuffle button).
    var hasLocalItems = false
    var hasYouTubeItems = false
    /// playerConnection?.player?.currentMediaItem != null.
    var hasCurrentMediaItem = false
    /// playerBottomSheetState.progress (0 collapsed .. 1 expanded) if the
    /// parent drives the sheet itself; nil = root derives it from anchor.
    var playerSheetProgress: Double? = nil
    /// ThemePalettes.findById(id)?.primary / seedPalette decode; nil = default.
    var palettePrimary: (_ customThemeColorValue: String) -> Color? = { _ in nil }
    /// Dynamic theme: extractThemeColor(current song thumbnail). Parent
    /// publishes the extracted colour; nil = DefaultThemeColor (#ED5564).
    var dynamicThemeColor: Color? = nil

    // Lifecycle / service callbacks (MusicService binding has no iOS twin:
    // playback lives in-process; parent maps these to its player engine).
    var onStart: () -> Void = {}            // CanvasCacheManager.init + bindService
    var onStop: () -> Void = {}             // safeUnbindMusicService
    var onFinishing: (_ stopMusicOnTaskClear: Bool) -> Void = { _ in }
    var onSyncLikedSongsDownloads: () -> Void = {}  // downloadUtil.syncLikedSongsDownloads()
    var requestNotificationPermission: (_ granted: @escaping (Bool) -> Void) -> Void = { $0(false) }
    var onNotificationPermissionGranted: () -> Void = {} // refreshPlaybackNotification()
    /// DisableScreenshotKey -> FLAG_SECURE. iOS-impossible: no public API
    /// blocks screenshots; parent may blur on scenePhase .inactive instead.
    var onDisableScreenshotChanged: (Bool) -> Void = { _ in }
    var onInsertSearchHistory: (String) -> Void = { _ in }
    var onShuffle: (OTROOTShuffleSource) -> Void = { _ in }
    /// playLocalAudioUri(uri): scan + play. iOS: security-scoped file URL.
    var onPlayLocalAudio: (URL) -> Void = { _ in }
    /// Deep-link watch/youtu.be: YouTube.queue(listOf(vid), playlistId) + play.
    var onPlayVideo: (_ videoId: String, _ playlistId: String?) -> Void = { _, _ in }
    /// joinTogether(link, displayName).
    var onJoinTogether: (_ link: String, _ displayName: String) -> Void = { _, _ in }
    /// YouTube.albumSongs(OLAK5uy_…).first().album.id, then album/<browseId>.
    var onResolveAlbumBrowseId: (_ playlistId: String, _ completion: @escaping (String?) -> Void) -> Void = { _, done in done(nil) }
    /// Updater.checkForUpdate(VERSION_NAME, forceRefresh = true).
    var onCheckForUpdate: (_ completion: @escaping (OTROOTUpdateInfo?) -> Void) -> Void = { $0(nil) }
    /// Updater.downloadApk(url, cacheDir/update.apk) progress 0...1, then
    /// installApk. iOS-impossible: no sideloaded APK install; parent should
    /// open the release page / App Store instead. Failure -> open downloadURL.
    var onDownloadUpdate: (_ url: String, _ progress: @escaping (Double) -> Void,
                           _ completion: @escaping (Bool) -> Void) -> Void = { _, _, done in done(false) }
    /// Intent action the app was opened with (shortcut actions above).
    var initialAction: String? = nil
    /// Pending intent delivered before navController existed (pendingIntent).
    var initialURL: URL? = nil
    /// Shared song (sharedSong state; set by parent, dialog shown by root).
    var sharedSongId: String? = nil
}

/// NavHostController stand-in: route-string back stack with Android
/// navigate { popUpTo(start) { saveState = true }; launchSingleTop = true;
/// restoreState = true } tab semantics (per-tab saved stacks).
@MainActor
final class OTROOTRouter: ObservableObject {
    @Published private(set) var stack: [String]
    @Published private(set) var previousRoute: String?
    /// savedStateHandle["scrollToTop"] = true signal for re-tapped tab.
    @Published private(set) var scrollToTopCount = 0
    private var savedStacks: [String: [String]] = [:]
    let startRoute: String

    init(startRoute: String = OTROOTRoute.home.rawValue) {
        self.startRoute = startRoute
        self.stack = [startRoute]
    }

    var currentRoute: String { stack.last ?? startRoute }
    var canNavigateUp: Bool { stack.count > 1 }

    func navigate(_ route: String) {
        guard route != currentRoute else { return } // launchSingleTop
        previousRoute = currentRoute
        stack.append(route)
    }

    /// Tab click: popUpTo(graph.startDestinationId) { saveState = true },
    /// launchSingleTop = true, restoreState = true.
    func navigateToTab(_ route: String) {
        if route == currentRoute {
            scrollToTopCount += 1
            return
        }
        savedStacks[tabRoot(of: currentRoute)] = stack
        previousRoute = currentRoute
        stack = savedStacks[route] ?? [route]
        if stack.first != route { stack = [route] }
    }

    func navigateUp() {
        guard stack.count > 1 else { return }
        previousRoute = currentRoute
        stack.removeLast()
    }

    /// ui/utils backToMain(): pop to the start destination.
    func backToMain() {
        previousRoute = currentRoute
        stack = [stack.first ?? startRoute]
    }

    func requestScrollToTop() { scrollToTopCount += 1 }

    private func tabRoot(of route: String) -> String {
        stack.first ?? route
    }

    /// handleDeepLinkIntent(intent, navController), minus Intent plumbing.
    /// `action` = intent.action, `url` = intent.data / EXTRA_STREAM /
    /// EXTRA_TEXT parsed as Uri, `mimeType` = intent.type.
    func handleDeepLink(action: String?, url: URL?, mimeType: String?,
                        config: OTROOTConfig, defaults: UserDefaults = .standard) {
        if action == OTROOTMain.actionDownloadQueue {
            navigate(OTROOTRoute.downloadQueue.rawValue)
            return
        }
        guard let url else { return }

        // (scheme == content || file) && mimeType startsWith "audio/"
        if (url.scheme == "content" || url.scheme == "file"),
           mimeType?.hasPrefix("audio/") == true {
            config.onPlayLocalAudio(url)
            return
        }

        let authority = url.host?.lowercased()
        if url.scheme?.lowercased() == "opentune", authority == "together" {
            // pendingTogetherJoinLink; displayName from TogetherDisplayNameKey,
            // blank -> Build.MODEL (iOS: device model) -> app_name.
            let stored = (defaults.string(forKey: "together_display_name") ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = stored.isEmpty ? UIDevice.current.model : stored
            config.onJoinTogether(url.absoluteString, displayName.isEmpty ? OTROOTMain.appName : displayName)
            return
        }
        if url.scheme?.lowercased() == "opentune", authority == "login" {
            let param = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == OTROOTMain.loginURLArgument }?.value
            navigate(OTROOTMain.buildLoginRoute(param))
            return
        }

        let segments = url.pathComponents.filter { $0 != "/" }
        let path = segments.first
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        func param(_ name: String) -> String? { query?.first { $0.name == name }?.value }

        switch path {
        case "playlist":
            if let playlistId = param("list") {
                if playlistId.hasPrefix("OLAK5uy_") {
                    config.onResolveAlbumBrowseId(playlistId) { [weak self] browseId in
                        if let browseId { self?.navigate(OTROOTRoute.album(browseId)) }
                    }
                } else {
                    navigate(OTROOTRoute.onlinePlaylist(playlistId))
                }
            }
        case "browse":
            if let browseId = segments.last { navigate(OTROOTRoute.album(browseId)) }
        case "channel", "c":
            if let artistId = segments.last { navigate(OTROOTRoute.artist(artistId)) }
        default:
            let videoId: String? = path == "watch" ? param("v")
                : (url.host == "youtu.be" ? segments.first : nil)
            if let videoId {
                config.onPlayVideo(videoId, param("list"))
            }
        }
    }
}

/// CompositionLocals provided by MainActivity (LocalDatabase,
/// LocalPlayerConnection, LocalPlayerAwareWindowInsets, LocalDownloadUtil,
/// LocalSyncUtils, LocalMenuState, LocalBottomSheetPageState, backdrop/haze).
/// Values are opaque parent objects; insets are the computed bottom padding.
struct OTROOTLocals {
    var database: AnyObject?
    var playerConnection: AnyObject?
    var downloadUtil: AnyObject?
    var syncUtils: AnyObject?
    var menuState: AnyObject?
    var bottomSheetPageState: AnyObject?
    var playerAwareBottomInset: CGFloat = 0
}

private struct OTROOTLocalsKey: EnvironmentKey {
    static let defaultValue = OTROOTLocals()
}
extension EnvironmentValues {
    var otrootLocals: OTROOTLocals {
        get { self[OTROOTLocalsKey.self] }
        set { self[OTROOTLocalsKey.self] = newValue }
    }
}

extension Color {
    /// Kotlin Color(0xAARRGGBB) / Color("#RRGGBB".toColorInt()).
    init(otrootArgb hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: Double((hex >> 24) & 0xFF) / 255)
    }
    /// "#RRGGBB" customThemeColorValue; nil on parse failure (catch -> default).
    init?(otrootHexString value: String) {
        var text = value
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let hex = UInt32(text, radix: 16) else { return nil }
        self.init(otrootArgb: 0xFF00_0000 | hex)
    }
}

/// MainActivity.onCreate setContent { ... } — edge-to-edge scaffold:
/// WindowCompat.setDecorFitsSystemWindows(window, false), LTR layout,
/// floating toolbar (72pt) + mini player (64pt) over full-bleed content,
/// player bottom sheet, TopAppBar/TopSearch, dialogs, onboarding overlay.
/// iOS-impossible, captioned: FLAG_SECURE, Discord Social SDK engine
/// activity, APK self-update install, system-bar hide (only status bar via
/// .statusBarHidden; home indicator via .persistentSystemOverlays), locale
/// recreate() (iOS per-app language is system-managed), bound MusicService.
struct OTROOTMainView: View {
    var config = OTROOTConfig()
    var locals = OTROOTLocals()

    // rememberPreference / rememberEnumPreference, exact DataStore keys.
    @AppStorage("dynamicTheme") private var enableDynamicTheme = true
    @AppStorage("customThemeColor") private var customThemeColorValue = "default"
    @AppStorage("darkMode") private var darkModeRaw = OTROOTDarkMode.auto.rawValue
    @AppStorage("onboarding_completed") private var onboardingCompleted = false
    @AppStorage("useSystemFont") private var useSystemFont = false
    @AppStorage("lyrics_sync_offset") private var lyricsSyncOffset = 0
    @AppStorage("enableLiquidGlass") private var enableLiquidGlass = false
    @AppStorage("disableBlur") private var disableBlur = false
    @AppStorage("pureBlack") private var pureBlackEnabled = false
    @AppStorage("slimNavBar") private var slimNav = false
    @AppStorage("useNewMiniPlayerDesign") private var useNewMiniPlayerDesign = true
    @AppStorage("miniPlayerLastAnchor") private var savedMiniPlayerAnchor = OTROOTMain.collapsedAnchor
    @AppStorage("defaultOpenTab") private var defaultOpenTabRaw = OTROOTNavigationTab.home.rawValue
    @AppStorage("pauseSearchHistory") private var pauseSearchHistory = false
    @AppStorage("searchSource") private var searchSourceRaw = OTROOTSearchSource.online.rawValue
    @AppStorage("enableHapticFeedback") private var enableHapticFeedback = true
    @AppStorage("player_fullscreen") private var playerFullscreen = false
    @AppStorage("disableScreenshot") private var disableScreenshot = false
    @AppStorage("stopMusicOnTaskClear") private var stopMusicOnTaskClear = false
    @AppStorage("launch_count") private var launchCount = 0
    @AppStorage("has_pressed_star") private var hasPressedStar = false
    @AppStorage("remind_after") private var remindAfter = 3

    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var router = OTROOTRouter()
    @FocusState private var searchFocused: Bool

    @State private var query = ""
    @State private var active = false
    @State private var openSearchImmediately = false
    @State private var playerAnchor: OTROOTPlayerAnchor = .dismissed
    @State private var restoredMiniPlayerAnchor = false
    @State private var miniPlayerAnchorPersistenceEnabled = false
    @State private var yearInMusicSavedPlayerAnchor = -1
    @State private var latestVersionName = OTROOTMain.versionName
    @State private var latestUpdateInfo: OTROOTUpdateInfo?
    @State private var releaseNotes: String?
    @State private var showUpdateSheet = false
    @State private var isDownloadingUpdate = false
    @State private var updateDownloadProgress: Double = 0
    @State private var showAccountDialog = false
    @State private var showStarDialog = false
    @State private var sharedSongId: String?
    @State private var appContentVisible = false
    @State private var previousTab = "home" // rememberSaveable, never reassigned in Android
    @State private var didInitialDeepLink = false
    @State private var didStartTab = false

    private var darkMode: OTROOTDarkMode { OTROOTDarkMode(rawValue: darkModeRaw) ?? .auto }
    private var searchSource: OTROOTSearchSource { OTROOTSearchSource(rawValue: searchSourceRaw) ?? .online }
    private var currentRoute: String { router.currentRoute }
    private var isYearInMusicScreen: Bool { currentRoute == OTROOTRoute.yearInMusic.rawValue }
    private var isAlwaysOnDisplayScreen: Bool { currentRoute == OTROOTRoute.alwaysOnDisplay.rawValue }
    private var isCarModeScreen: Bool { currentRoute == OTROOTRoute.carMode.rawValue }
    private var isPlayerExpanded: Bool { playerAnchor == .expanded }
    private var navigationItems: [OTROOTScreen] { OTROOTScreen.mainScreens }
    private var topLevelScreens: [String] { OTROOTRoute.topLevelRoutes }

    private var useDarkTheme: Bool {
        if enableLiquidGlass { return true }
        if darkMode == .auto { return systemColorScheme == .dark }
        return darkMode == .on
    }
    private var pureBlack: Bool { pureBlackEnabled && useDarkTheme && !enableLiquidGlass }

    /// customThemeColor: "#hex" parse, else seedPalette:/palette primary,
    /// else DefaultThemeColor #ED5564 (= OTTheme.accent).
    private var customThemeColor: Color {
        if customThemeColorValue.hasPrefix("#") {
            return Color(otrootHexString: customThemeColorValue) ?? OTTheme.accent
        }
        return config.palettePrimary(customThemeColorValue) ?? OTTheme.accent
    }
    /// themeColor state: dynamic extraction when enabled + song playing,
    /// custom colour when dynamic off, default otherwise.
    private var themeColor: Color {
        if !enableDynamicTheme { return customThemeColor }
        return config.dynamicThemeColor ?? OTTheme.accent
    }

    private var shouldShowSearchBar: Bool {
        active || navigationItems.contains { $0.route == currentRoute }
            || currentRoute.hasPrefix("search/")
    }
    private var shouldShowNavigationBar: Bool {
        navigationItems.contains { $0.route == currentRoute } && !active
    }
    private var shouldShowTopBar: Bool {
        !active && topLevelScreens.contains(currentRoute)
            && currentRoute != OTROOTRoute.settings.rawValue
    }
    private var shouldShowHomeShuffleButton: Bool {
        currentRoute == OTROOTRoute.home.rawValue && (config.hasLocalItems || config.hasYouTubeItems)
    }
    private var navVisibleHeight: CGFloat {
        slimNav ? OTROOTMain.slimFloatingToolbarHeight : OTROOTMain.floatingToolbarHeight
    }
    private var playerProgress: Double {
        if let progress = config.playerSheetProgress { return min(max(progress, 0), 1) }
        return isPlayerExpanded ? 1 : 0
    }
    /// playerAwareWindowInsets bottom: systemBars + nav + mini player.
    private func playerAwareBottomInset(bottomInset: CGFloat, useRail: Bool) -> CGFloat {
        var bottom = bottomInset
        if shouldShowNavigationBar && !useRail { bottom += navVisibleHeight }
        if playerAnchor != .dismissed { bottom += OTROOTMain.miniPlayerHeight }
        return OTROOTMain.appBarHeight + bottom
    }

    var body: some View {
        GeometryReader { geo in
            let bottomInset = geo.safeAreaInsets.bottom
            let topInset = geo.safeAreaInsets.top
            // currentWindowAdaptiveInfo().windowSizeClass.isWidthAtLeastBreakpoint(600)
            let useRail = geo.size.width >= OTROOTMain.railMinWidth
            ZStack(alignment: .bottom) {
                (pureBlack ? Color.black : OTTheme.background).ignoresSafeArea()

                HStack(spacing: 0) {
                    if useRail && shouldShowNavigationBar {
                        navigationRail
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    }
                    scaffold(bottomInset: bottomInset, topInset: topInset,
                             useRail: useRail, size: geo.size)
                }
                // app enter: alpha 0->1 tween 520, scale 0.97->1 tween 620.
                .opacity(appContentVisible ? 1 : 0)
                .scaleEffect(appContentVisible ? 1 : 0.97)

                // BottomSheetMenu / BottomSheetPage, align BottomCenter.
                config.bottomSheetMenu()
                config.bottomSheetPage()

                if isPlayerExpanded {
                    config.expandedPlayer { collapsePlayer() }
                        .ignoresSafeArea()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(5)
                }

                // FloatingVoiceOverlay(navController, isPlayerExpanded).
                config.voiceOverlay(isPlayerExpanded).zIndex(6)

                if let sharedSongId {
                    sharedSongDialog(songId: sharedSongId).zIndex(7)
                }

                // OnboardingPresentation above everything, first launch only.
                if !onboardingCompleted {
                    config.onboarding { onboardingCompleted = true }
                        .ignoresSafeArea()
                        .zIndex(8)
                }
            }
            .ignoresSafeArea() // edge-to-edge; geo insets above stay valid
            .environment(\.otrootLocals, OTROOTLocals(
                database: locals.database, playerConnection: locals.playerConnection,
                downloadUtil: locals.downloadUtil, syncUtils: locals.syncUtils,
                menuState: locals.menuState, bottomSheetPageState: locals.bottomSheetPageState,
                playerAwareBottomInset: playerAwareBottomInset(bottomInset: bottomInset, useRail: useRail)))
        }
        .environment(\.layoutDirection, .leftToRight) // LAYOUT_DIRECTION_LTR
        .tint(themeColor)
        .font(useSystemFont ? .system(size: 15) : .poppins(15))
        .preferredColorScheme(useDarkTheme ? .dark : .light)
        // AOD / expanded+fullscreen hide system bars; year_in_music hides
        // status bar only. iOS: statusBarHidden + persistentSystemOverlays.
        .statusBarHidden(isAlwaysOnDisplayScreen || isYearInMusicScreen
            || (isPlayerExpanded && playerFullscreen))
        .persistentSystemOverlays(
            (isAlwaysOnDisplayScreen || (isPlayerExpanded && playerFullscreen)) ? .hidden : .automatic)
        .sheet(isPresented: $showUpdateSheet) { updateSheet }
        .sheet(isPresented: $showAccountDialog) {
            config.accountDialog({ showAccountDialog = false }, latestVersionName)
                .presentationDetents([.medium, .large])
        }
        .onAppear { onCreate() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: config.onStart()       // onStart: bindService
            case .background: config.onStop()    // onStop: safeUnbind
            default: break
            }
        }
        .onChange(of: disableScreenshot) { _, value in
            config.onDisableScreenshotChanged(value)
        }
        .onChange(of: currentRoute) { _, route in onRouteChanged(route) }
        .onChange(of: active) { _, isActive in
            if isActive { searchFocused = true }
        }
        .onChange(of: playerAnchor) { _, anchor in
            // Persist anchor except on year_in_music / always_on_display.
            if !isYearInMusicScreen && !isAlwaysOnDisplayScreen
                && miniPlayerAnchorPersistenceEnabled {
                savedMiniPlayerAnchor = anchor.rawValue
            }
        }
        .onChange(of: config.sharedSongId) { _, value in sharedSongId = value }
        .onOpenURL { url in
            // onNewIntent: navController ready here, handle immediately.
            router.handleDeepLink(action: nil, url: url, mimeType: nil, config: config)
        }
    }

    // MARK: Scaffold (topBar / content / bottomBar)

    @ViewBuilder
    private func scaffold(bottomInset: CGFloat, topInset: CGFloat,
                          useRail: Bool, size: CGSize) -> some View {
        ZStack(alignment: .top) {
            // NavHost content, edge-to-edge under top bar + floating bars.
            config.destination(currentRoute)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(currentRoute)
                // enter: top-level fade 250; else fade 300 + scaleIn 0.95
                // spring(0.85, 400). exit fade 200 + scaleOut 0.98.
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.95)),
                    removal: .opacity.combined(with: .scale(scale: 0.98))))
                .animation(.spring(response: 0.31, dampingFraction: 0.85), value: currentRoute)

            VStack(spacing: 0) {
                if shouldShowTopBar {
                    topAppBar(topInset: topInset)
                }
                if active || currentRoute.hasPrefix("search/") {
                    topSearch(topInset: topInset)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .animation(.easeInOut(duration: 0.3), value: active)

            // bottomBar: BottomSheetPlayer + FloatingNavigationToolbar,
            // hidden entirely on car_mode.
            if !isCarModeScreen {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    bottomBars(bottomInset: bottomInset, useRail: useRail)
                }
            }
        }
    }

    @ViewBuilder
    private func bottomBars(bottomInset: CGFloat, useRail: Bool) -> some View {
        let floatingBarsBottomPadding = OTROOTMain.floatingToolbarBottomPadding
        // collapsedBound = bottomInset + floatingBarsBottomPadding (nav
        // visible) + nav height + MiniPlayerBottomSpacing (new design) + 64.
        VStack(spacing: useNewMiniPlayerDesign ? OTROOTMain.miniPlayerBottomSpacing : 0) {
            if playerAnchor == .collapsed {
                config.miniPlayer()
                    .frame(height: OTROOTMain.miniPlayerHeight)
                    .padding(.horizontal, OTROOTMain.floatingToolbarHorizontalPadding)
                    .simultaneousGesture(TapGesture().onEnded { expandPlayer() })
                    .gesture(DragGesture(minimumDistance: 24).onEnded { value in
                        if value.translation.height < -24 { expandPlayer() }
                        if value.translation.height > 24 { dismissPlayer() }
                    })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !useRail {
                // Toolbar slides down with player progress / nav hiding:
                // offset y = navSlideDistance * progress + hideOffset.
                let navSlideDistance = bottomInset + floatingBarsBottomPadding + navVisibleHeight
                let hideOffset = shouldShowNavigationBar ? 0 : navSlideDistance
                floatingToolbar
                    .padding(.horizontal, OTROOTMain.floatingToolbarHorizontalPadding)
                    .padding(.bottom, bottomInset + floatingBarsBottomPadding)
                    .frame(height: shouldShowNavigationBar
                        ? navVisibleHeight + bottomInset + floatingBarsBottomPadding : 0,
                           alignment: .bottom)
                    .offset(y: navSlideDistance * CGFloat(playerProgress) + hideOffset)
                    .animation(.spring(response: 0.45, dampingFraction: 1),
                               value: shouldShowNavigationBar)
            } else {
                Color.clear.frame(height: bottomInset)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 1), value: playerAnchor)
    }

    /// FloatingNavigationToolbar(items, pureBlack, shuffle/recognition
    /// 40pt circles, isSelected, onItemClick), height 72 / slim 64.
    private var floatingToolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(navigationItems) { screen in
                    let selected = currentRoute == screen.route
                    Button { onTabClick(screen, isSelected: selected) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: selected ? screen.iconActive : screen.iconInactive)
                                .font(.system(size: 20))
                            if !slimNav {
                                Text(screen.title)
                                    .font(.poppins(11, weight: .medium))
                                    .lineLimit(1)
                            }
                        }
                        .foregroundStyle(selected ? themeColor : Color.white.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .frame(height: slimNav ? 48 : 56)
                        .background(selected
                            ? (pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer)
                            : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(height: navVisibleHeight)
            .frame(maxWidth: 480)
            .background(.ultraThinMaterial.opacity(disableBlur ? 0 : 0.85))
            .background(OTTheme.surfaceContainer.opacity(enableLiquidGlass ? 0.55 : 0.72))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 6)

            if shouldShowHomeShuffleButton {
                toolbarCircleButton(icon: "shuffle", label: "Shuffle") { shuffle() }
                toolbarCircleButton(icon: "waveform", label: "Music recognition") {
                    router.navigate(OTROOTRoute.musicRecognition.rawValue)
                }
            }
        }
    }

    private func toolbarCircleButton(icon: String, label: String,
                                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40) // 40.dp CircleShape, tonalElevation 6
                .background(OTTheme.surfaceContainerHigh.opacity(0.85))
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// NavigationRail (width >= 600dp): header Spacer 24, items, slim hides label.
    private var navigationRail: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 24)
            ForEach(navigationItems) { screen in
                let selected = currentRoute == screen.route
                Button {
                    let wasPlayerActive = isPlayerExpanded
                    if wasPlayerActive { collapsePlayer() }
                    if screen.route == OTROOTRoute.search.rawValue {
                        onActiveChange(true)
                    } else if selected {
                        if !wasPlayerActive { router.requestScrollToTop() }
                    } else {
                        router.navigateToTab(screen.route)
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: selected ? screen.iconActive : screen.iconInactive)
                            .font(.system(size: 22))
                        if !slimNav {
                            Text(screen.title).font(.poppins(11, weight: .medium)).lineLimit(1)
                        }
                    }
                    .foregroundStyle(selected ? themeColor : Color.white.opacity(0.82))
                    .frame(width: 64, height: slimNav ? 48 : 60)
                    .background(selected ? OTTheme.primaryContainer : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(pureBlack ? Color.black : OTTheme.surfaceContainer.opacity(0.72))
    }

    // MARK: TopAppBar (64pt + safe top, gradient / frosted background)

    private var shouldUseFloatingTopBar: Bool {
        currentRoute == OTROOTRoute.home.rawValue
            || currentRoute == OTROOTRoute.moodAndGenres.rawValue
            || currentRoute == OTROOTRoute.library.rawValue
    }

    @ViewBuilder
    private func topAppBar(topInset: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if shouldUseFloatingTopBar || enableLiquidGlass {
                if enableLiquidGlass && !disableBlur {
                    Rectangle().fill(.ultraThinMaterial)
                        .frame(height: OTROOTMain.appBarHeight + topInset)
                } else {
                    // Brush.verticalGradient(surface .95, .85, .6, Transparent)
                    LinearGradient(
                        colors: [OTTheme.surface.opacity(0.95), OTTheme.surface.opacity(0.85),
                                 OTTheme.surface.opacity(0.6), Color.clear],
                        startPoint: .top, endPoint: .bottom)
                        .frame(height: OTROOTMain.appBarHeight + topInset)
                }
            } else {
                (pureBlack ? Color.black : OTTheme.surface)
                    .frame(height: OTROOTMain.appBarHeight + topInset)
            }
            HStack(spacing: 6) {
                // 40dp box, RoundedCornerShape 14, secondaryContainer 0.5, icon 28.
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(OTTheme.primaryContainer.opacity(0.5))
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(themeColor)
                        .frame(width: 28, height: 28)
                }
                .frame(width: 40, height: 40)
                // headlineSmallEmphasized, Anybody ExtraBold (font not bundled:
                // Poppins ExtraBold stand-in), maxLines 1 ellipsis.
                Text(OTROOTMain.appName)
                    .font(.poppins(24, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                topBarAction(icon: "car.fill", label: "Car Auto Mode") {
                    router.navigate(OTROOTRoute.carMode.rawValue)
                }
                topBarAction(icon: "clock.arrow.circlepath", label: "History") {
                    router.navigate(OTROOTRoute.history.rawValue)
                }
                topBarAction(icon: "chart.bar.fill", label: "Stats") {
                    router.navigate(OTROOTRoute.stats.rawValue)
                }
                topBarAction(icon: "bell.fill", label: "New release albums") {
                    router.navigate(OTROOTRoute.newRelease.rawValue)
                }
                // Account 40dp, BadgedBox dot when update available, avatar 30 circle.
                Button { showAccountDialog = true } label: {
                    ZStack(alignment: .topTrailing) {
                        if let accountImageURL = config.accountImageURL {
                            AsyncImage(url: accountImageURL) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Image(systemName: "person.crop.circle").font(.system(size: 24))
                            }
                            .frame(width: 30, height: 30)
                            .clipShape(Circle())
                        } else {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 24))
                                .frame(width: 30, height: 30)
                        }
                        if latestVersionName != OTROOTMain.versionName {
                            Circle().fill(themeColor).frame(width: 8, height: 8)
                                .offset(x: 2, y: -2)
                        }
                    }
                    .foregroundStyle(Color.white.opacity(0.82))
                    .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Account")
            }
            .padding(.horizontal, 16)
            .frame(height: OTROOTMain.appBarHeight)
            .padding(.top, topInset)
        }
    }

    private func topBarAction(icon: String, label: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(Color.white.opacity(0.82))
                .frame(width: 40, height: 40) // IconButton 40.dp, icon 22.dp
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: TopSearch (active || route startsWith "search/")

    @ViewBuilder
    private func topSearch(topInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    if active {
                        onActiveChange(false)
                    } else if !navigationItems.contains(where: { $0.route == currentRoute }) {
                        router.navigateUp()
                    } else {
                        onActiveChange(true)
                    }
                } label: {
                    Image(systemName: (active
                        || !navigationItems.contains { $0.route == currentRoute })
                        ? "arrow.left" : "magnifyingglass")
                        .font(.system(size: 18))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(LongPressGesture().onEnded { _ in
                    // onLongClick: backToMain() from non-main route.
                    if !active && !navigationItems.contains(where: { $0.route == currentRoute }) {
                        router.backToMain()
                    }
                })

                TextField(searchSource == .local ? "Search library" : "Search YouTube Music",
                          text: $query)
                    .font(.poppins(16))
                    .foregroundStyle(.white)
                    .focused($searchFocused)
                    .submitLabel(.search)
                    .onSubmit { onSearch(query) }
                    .onTapGesture { if !active { onActiveChange(true) } }

                if active && !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark").font(.system(size: 16))
                            .foregroundStyle(.white).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                }
                if active {
                    Button {
                        searchSourceRaw = (searchSource == .online
                            ? OTROOTSearchSource.local : .online).rawValue
                    } label: {
                        Image(systemName: searchSource == .local
                            ? "music.note.list" : "globe")
                            .font(.system(size: 18))
                            .foregroundStyle(.white).frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 56)
            .background(pureBlack && active ? Color.black : OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 16)
            .padding(.top, topInset + 8)

            if active {
                // Crossfade(searchSource) content, bottom padding mini player.
                Group {
                    if searchSource == .local {
                        config.localSearch(query) { onActiveChange(false) }
                    } else {
                        config.onlineSearch(query, { query = $0 }, { text in
                            router.navigate(OTROOTRoute.search(text))
                            if !pauseSearchHistory { config.onInsertSearchHistory(text) }
                        }, { onActiveChange(false) })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, playerAnchor != .dismissed ? OTROOTMain.miniPlayerHeight : 0)
                .background(pureBlack ? Color.black : OTTheme.background)
                .transition(.opacity)
            }
        }
    }

    // MARK: Dialogs / sheets

    /// updateSheetContent ColumnScope: headlineSmall Bold top 16, version
    /// pill (CircleShape, padding 5/5, labelLarge), markdown notes scroll
    /// (weight 1, end 8), progress + percent, full-width Update button.
    private var updateSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New update available")
                .font(.poppins(24, weight: .bold))
                .padding(.top, 16)
            Spacer().frame(height: 8)
            Text(latestVersionName)
                .font(.poppins(14, weight: .medium))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
            Spacer().frame(height: 12)
            ScrollView {
                if let releaseNotes, !releaseNotes.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text((try? AttributedString(markdown: releaseNotes))
                        ?? AttributedString(releaseNotes))
                        .font(.poppins(14))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.trailing, 8)
                } else {
                    Text("Release notes unavailable").font(.poppins(14))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer().frame(height: 12)
            if isDownloadingUpdate {
                VStack(spacing: 8) {
                    if updateDownloadProgress >= 0 {
                        ProgressView(value: min(max(updateDownloadProgress, 0), 1))
                        Text("\(Int(updateDownloadProgress * 100))%")
                            .font(.poppins(12, weight: .medium))
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity)
            } else {
                Button {
                    isDownloadingUpdate = true
                    let downloadURL = latestUpdateInfo?.downloadURL ?? ""
                    config.onDownloadUpdate(downloadURL, { progress in
                        updateDownloadProgress = progress
                    }, { success in
                        isDownloadingUpdate = false
                        if success {
                            showUpdateSheet = false
                        } else if let url = URL(string: downloadURL) {
                            UIApplication.shared.open(url) // uriHandler.openUri fallback
                        }
                    })
                } label: {
                    Text("Update").font(.poppins(15, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(themeColor)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .presentationDetents([.medium, .large])
    }

    /// sharedSong Dialog(usePlatformDefaultWidth = false): Surface padding
    /// 24, RoundedCornerShape 16, AlertDialogDefaults container/tonal.
    private func sharedSongDialog(songId: String) -> some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { sharedSongId = nil }
            config.sharedSongMenu(songId) { sharedSongId = nil }
                .background(OTTheme.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                .padding(24)
        }
    }

    // MARK: Behaviour (LaunchedEffects, callbacks)

    private func onCreate() {
        if !didStartTab {
            didStartTab = true
            // startDestination: shortcut tab ?: defaultOpenTab (HOME/LIBRARY,
            // else Home); openSearchImmediately = action == ACTION_SEARCH.
            let shortcutTab: OTROOTNavigationTab? = config.initialAction == OTROOTMain.actionLibrary
                ? .library : (config.initialAction == OTROOTMain.actionSearch ? .search : nil)
            let tab = shortcutTab ?? OTROOTNavigationTab(rawValue: defaultOpenTabRaw) ?? .home
            let start = tab == .library ? OTROOTRoute.library.rawValue : OTROOTRoute.home.rawValue
            if start != router.currentRoute { router.navigateToTab(start) }
            openSearchImmediately = config.initialAction == OTROOTMain.actionSearch
            sharedSongId = config.sharedSongId
        }
        // LaunchedEffect(Unit): notification permission + sync liked downloads.
        config.requestNotificationPermission { granted in
            if granted { config.onNotificationPermissionGranted() }
        }
        config.onSyncLikedSongsDownloads()
        config.onDisableScreenshotChanged(disableScreenshot)

        withAnimation(.easeInOut(duration: 0.62)) { appContentVisible = true }

        // Update check LaunchedEffect(Unit), forceRefresh = true.
        config.onCheckForUpdate { info in
            guard let info else { return }
            latestVersionName = info.versionName
            latestUpdateInfo = info
            releaseNotes = info.releaseNotes
            showUpdateSheet = true
        }

        // Restore mini-player anchor once queue restore completes: no media
        // -> dismiss; else saved anchor (unless year_in_music).
        if !restoredMiniPlayerAnchor {
            if !config.hasCurrentMediaItem {
                playerAnchor = .dismissed
            } else if !isYearInMusicScreen {
                playerAnchor = OTROOTPlayerAnchor(rawAnchor: savedMiniPlayerAnchor)
            }
            restoredMiniPlayerAnchor = true
            miniPlayerAnchorPersistenceEnabled = true
        }

        // pendingIntent ?: intent deep link, once.
        if !didInitialDeepLink {
            didInitialDeepLink = true
            router.handleDeepLink(action: config.initialAction, url: config.initialURL,
                                  mimeType: nil, config: config)
            if shouldShowSearchBar && openSearchImmediately {
                onActiveChange(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    searchFocused = true
                }
                openSearchImmediately = false
            }
        }

        // Star dialog LaunchedEffect: delay 3000, launch_count++, show when
        // !has_pressed_star && count >= remind_after (default 3), waiting up
        // to 30s for bottom sheet. NOTE: Android sets showStarDialog but
        // never renders it in MainActivity; replicated as state only.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            launchCount += 1
            if !hasPressedStar && launchCount >= remindAfter {
                showStarDialog = true
            }
        }
    }

    private func onRouteChanged(_ route: String) {
        // year_in_music: save anchor, dismiss player; leaving restores it
        // (dismiss if no current media item).
        if isYearInMusicScreen {
            if yearInMusicSavedPlayerAnchor == -1 {
                yearInMusicSavedPlayerAnchor = playerAnchor.rawValue
            }
            if playerAnchor != .dismissed { playerAnchor = .dismissed }
        } else if yearInMusicSavedPlayerAnchor != -1 {
            let restore = yearInMusicSavedPlayerAnchor
            yearInMusicSavedPlayerAnchor = -1
            playerAnchor = config.hasCurrentMediaItem
                ? OTROOTPlayerAnchor(rawAnchor: restore) : .dismissed
        }
        // Search query sync: search/{query} decodes (% kept as-is), top-level
        // routes clear the query.
        if route.hasPrefix("search/") {
            let raw = String(route.dropFirst("search/".count))
            query = raw.contains("%") ? raw
                : (raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? raw)
        } else if navigationItems.contains(where: { $0.route == route })
            || topLevelScreens.contains(route) {
            query = ""
        }
        if enableHapticFeedback {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func onActiveChange(_ newActive: Bool) {
        active = newActive
        if !newActive {
            searchFocused = false // focusManager.clearFocus()
            if navigationItems.contains(where: { $0.route == currentRoute }) {
                query = ""
            }
        }
    }

    private func onSearch(_ text: String) {
        guard !text.isEmpty else { return }
        onActiveChange(false)
        router.navigate(OTROOTRoute.search(text))
        if !pauseSearchHistory { config.onInsertSearchHistory(text) }
    }

    private func onTabClick(_ screen: OTROOTScreen, isSelected: Bool) {
        if screen.route == OTROOTRoute.search.rawValue {
            onActiveChange(true)
        } else if isSelected {
            router.requestScrollToTop() // savedStateHandle["scrollToTop"] = true
        } else {
            router.navigateToTab(screen.route)
        }
    }

    /// Home shuffle: local vs YouTube source, 50/50 when both non-empty.
    private func shuffle() {
        let useLocal: Bool
        if config.hasLocalItems && config.hasYouTubeItems {
            useLocal = Double.random(in: 0..<1) < 0.5
        } else {
            useLocal = config.hasLocalItems
        }
        config.onShuffle(useLocal ? .local : .online)
    }

    private func expandPlayer() {
        withAnimation(.spring(response: 0.45, dampingFraction: 1)) { playerAnchor = .expanded }
    }
    private func collapsePlayer() {
        withAnimation(.spring(response: 0.45, dampingFraction: 1)) { playerAnchor = .collapsed }
    }
    private func dismissPlayer() {
        withAnimation(.spring(response: 0.45, dampingFraction: 1)) { playerAnchor = .dismissed }
    }

    /// onMediaItemTransition(PLAYLIST_CHANGED, item != null): dismissed
    /// player collapses back to mini (unless year_in_music). Parent calls
    /// via config change / binding; exposed for the parent player engine.
    func onMediaItemTransitionPlaylistChanged() {
        if playerAnchor == .dismissed && !isYearInMusicScreen {
            collapsePlayer()
        }
    }
}

// MARK: - di/AppModule.kt (161 lines) — Hilt module -> container/factories

/// @PlayerCache / @DownloadCache qualifiers.
enum OTROOTCacheQualifier: String { case player, download }

/// media3 Cache surface LazyCache delegates to (spans simplified to files).
protocol OTROOTCache: AnyObject {
    var keys: Set<String> { get }
    var cacheSpace: Int64 { get }
    var uid: Int64 { get }
    func cachedLength(key: String, position: Int64, length: Int64) -> Int64
    func cachedBytes(key: String, position: Int64, length: Int64) -> Int64
    func isCached(key: String, position: Int64, length: Int64) -> Bool
    func startFile(key: String, position: Int64, maxLength: Int64) -> URL
    func commitFile(_ file: URL, length: Int64)
    func removeResource(key: String)
    func release()
}

/// private class LazyCache(create): double-checked locking delegate,
/// release() clears it so the next access recreates.
final class OTROOTLazyCache: OTROOTCache {
    private let create: () -> OTROOTCache
    private let lock = NSLock()
    private var cache: OTROOTCache?

    init(create: @escaping () -> OTROOTCache) { self.create = create }

    private func delegate() -> OTROOTCache {
        if let cache { return cache }
        lock.lock()
        defer { lock.unlock() }
        if let cache { return cache }
        let made = create()
        cache = made
        return made
    }

    var keys: Set<String> { delegate().keys }
    var cacheSpace: Int64 { delegate().cacheSpace }
    var uid: Int64 { delegate().uid }
    func cachedLength(key: String, position: Int64, length: Int64) -> Int64 {
        delegate().cachedLength(key: key, position: position, length: length)
    }
    func cachedBytes(key: String, position: Int64, length: Int64) -> Int64 {
        delegate().cachedBytes(key: key, position: position, length: length)
    }
    func isCached(key: String, position: Int64, length: Int64) -> Bool {
        delegate().isCached(key: key, position: position, length: length)
    }
    func startFile(key: String, position: Int64, maxLength: Int64) -> URL {
        delegate().startFile(key: key, position: position, maxLength: maxLength)
    }
    func commitFile(_ file: URL, length: Int64) { delegate().commitFile(file, length: length) }
    func removeResource(key: String) { delegate().removeResource(key: key) }
    func release() {
        lock.lock()
        cache?.release()
        cache = nil
        lock.unlock()
    }
}

/// SimpleCache(dir, evictor, databaseProvider) stand-in: one file per key
/// under Application Support/<dirName>; LeastRecentlyUsedCacheEvictor when
/// maxBytes != nil, NoOpCacheEvictor when nil (cacheSize == -1 / downloads).
final class OTROOTSimpleCache: OTROOTCache {
    let directory: URL
    let maxBytes: Int64?
    private(set) var uid: Int64

    init(directoryName: String, maxBytes: Int64?) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = base.appendingPathComponent(directoryName, isDirectory: true)
        self.maxBytes = maxBytes
        self.uid = Int64(bitPattern: UInt64(directoryName.hashValue & Int.max))
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func fileURL(key: String) -> URL {
        let safe = key.addingPercentEncoding(
            withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_."))) ?? key
        return directory.appendingPathComponent(safe)
    }
    private func fileSize(_ url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    var keys: Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return Set(names.map { $0.removingPercentEncoding ?? $0 })
    }
    var cacheSpace: Int64 {
        keys.reduce(0) { $0 + fileSize(fileURL(key: $1)) }
    }
    func cachedLength(key: String, position: Int64, length: Int64) -> Int64 {
        let size = fileSize(fileURL(key: key))
        guard size > position else { return 0 }
        return length < 0 ? size - position : min(length, size - position)
    }
    func cachedBytes(key: String, position: Int64, length: Int64) -> Int64 {
        cachedLength(key: key, position: position, length: length)
    }
    func isCached(key: String, position: Int64, length: Int64) -> Bool {
        cachedLength(key: key, position: position, length: length) >= length
    }
    func startFile(key: String, position: Int64, maxLength: Int64) -> URL {
        fileURL(key: key)
    }
    func commitFile(_ file: URL, length: Int64) { evictIfNeeded() }
    func removeResource(key: String) {
        try? FileManager.default.removeItem(at: fileURL(key: key))
    }
    func release() {} // files persist, like SimpleCache.release()

    /// LeastRecentlyUsedCacheEvictor: drop oldest-modified until under cap.
    private func evictIfNeeded() {
        guard let maxBytes else { return }
        var entries = keys.map { key -> (key: String, size: Int64, modified: Date) in
            let url = fileURL(key: key)
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            return (key, fileSize(url), (attrs?[.modificationDate] as? Date) ?? .distantPast)
        }.sorted { $0.modified < $1.modified }
        var total = entries.reduce(0) { $0 + $1.size }
        while total > maxBytes, let oldest = entries.first {
            removeResource(key: oldest.key)
            total -= oldest.size
            entries.removeFirst()
        }
    }
}

/// StandaloneDatabaseProvider(context): cache index database location.
struct OTROOTDatabaseProvider {
    var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("cache-index", isDirectory: true)
    }
}

/// MusicDatabase placeholder: parent injects its SwiftData-backed database
/// object through OTROOTAppContainer.makeDatabase.
protocol OTROOTMusicDatabase: AnyObject {}
final class OTROOTPlaceholderMusicDatabase: OTROOTMusicDatabase {}

/// @Module @InstallIn(SingletonComponent) object AppModule.
/// Each @Singleton @Provides becomes a lazy singleton on the container;
/// factories are injectable so the parent supplies real implementations.
final class OTROOTAppContainer {
    static let shared = OTROOTAppContainer()

    var makeDatabase: () -> OTROOTMusicDatabase = { OTROOTPlaceholderMusicDatabase() }
    var defaults: UserDefaults = .standard

    /// provideDatabase(@ApplicationContext): InternalDatabase.newInstance.
    private(set) lazy var database: OTROOTMusicDatabase = self.makeDatabase()
    /// provideDatabaseProvider: StandaloneDatabaseProvider(context).
    private(set) lazy var databaseProvider = OTROOTDatabaseProvider()

    /// providePlayerCache: MaxSongCacheSizeKey default 1024 (MB);
    /// -1 -> NoOpCacheEvictor, else LRU(cacheSize * 1024 * 1024);
    /// LazyCache { SimpleCache(filesDir/"exoplayer", evictor, provider) }.
    private(set) lazy var playerCache: OTROOTCache = {
        let cacheSize = self.defaults.object(forKey: "maxSongCacheSize") as? Int ?? 1024
        let maxBytes: Int64? = cacheSize == -1 ? nil : Int64(cacheSize) * 1024 * 1024
        return OTROOTLazyCache {
            OTROOTSimpleCache(directoryName: "exoplayer", maxBytes: maxBytes)
        }
    }()

    /// provideDownloadCache: LazyCache { SimpleCache(filesDir/"download",
    /// NoOpCacheEvictor(), provider) }.
    private(set) lazy var downloadCache: OTROOTCache = OTROOTLazyCache {
        OTROOTSimpleCache(directoryName: "download", maxBytes: nil)
    }

    func cache(_ qualifier: OTROOTCacheQualifier) -> OTROOTCache {
        qualifier == .player ? playerCache : downloadCache
    }
}

// MARK: - di/LyricsHelperEntryPoint.kt (21 lines)

/// LyricsHelper / LyricsPreloadManager placeholders (real types live in
/// the lyrics batch); parent injects factories on the entry point.
protocol OTROOTLyricsHelper: AnyObject {}
protocol OTROOTLyricsPreloadManager: AnyObject {}
final class OTROOTPlaceholderLyricsHelper: OTROOTLyricsHelper {}
final class OTROOTPlaceholderLyricsPreloadManager: OTROOTLyricsPreloadManager {}

/// @EntryPoint @InstallIn(SingletonComponent) interface
/// LyricsHelperEntryPoint { lyricsHelper(); lyricsPreloadManager() }.
/// Hilt EntryPoints.get(context, ...) -> shared container accessors.
final class OTROOTLyricsHelperEntryPoint {
    static let shared = OTROOTLyricsHelperEntryPoint()
    var makeLyricsHelper: () -> OTROOTLyricsHelper = { OTROOTPlaceholderLyricsHelper() }
    var makeLyricsPreloadManager: () -> OTROOTLyricsPreloadManager = {
        OTROOTPlaceholderLyricsPreloadManager()
    }
    private(set) lazy var lyricsHelperInstance: OTROOTLyricsHelper = self.makeLyricsHelper()
    private(set) lazy var lyricsPreloadManagerInstance: OTROOTLyricsPreloadManager =
        self.makeLyricsPreloadManager()
    func lyricsHelper() -> OTROOTLyricsHelper { lyricsHelperInstance }
    func lyricsPreloadManager() -> OTROOTLyricsPreloadManager { lyricsPreloadManagerInstance }
}

// MARK: - di/NetworkModule.kt (29 lines)

/// NetworkConnectivityObserver(context). iOS twin would use NWPathMonitor
/// (Network framework, not in parent's import list), so reachability is an
/// injected checker + change callback; parent wires NWPathMonitor there.
@MainActor
final class OTROOTNetworkConnectivityObserver: ObservableObject {
    @Published private(set) var isConnected: Bool
    var checkConnected: () -> Bool
    private var timer: Timer?

    init(checkConnected: @escaping () -> Bool = { true }) {
        self.checkConnected = checkConnected
        self.isConnected = checkConnected()
    }

    func start(pollInterval: TimeInterval = 5) {
        stop()
        isConnected = checkConnected()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let now = self.checkConnected()
                if now != self.isConnected { self.isConnected = now }
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}

/// @Module @InstallIn(SingletonComponent) object NetworkModule:
/// @Provides @Singleton provideNetworkConnectivityObserver(context).
enum OTROOTNetworkModule {
    @MainActor
    static func provideNetworkConnectivityObserver(
        checkConnected: @escaping () -> Bool = { true }
    ) -> OTROOTNetworkConnectivityObserver {
        OTROOTNetworkConnectivityObserver(checkConnected: checkConnected)
    }
}

// MARK: - widget/PlayerWidgetState.kt (509 lines)

/// constants/PreferenceKeys.kt WidgetBackgroundMode { BLUR, DOMINANT_COLOR, SOLID }.
enum OTROOTWidgetBackgroundMode: String, CaseIterable {
    case blur = "BLUR"
    case dominantColor = "DOMINANT_COLOR"
    case solid = "SOLID"
}

/// PlayerWidgetStateKeys, exact DataStore key names. On iOS these live in
/// the App Group suite shared by app + widget extension.
enum OTROOTPlayerWidgetStateKeys {
    static let title = "title"
    static let artist = "artist"
    static let thumbnailURL = "thumbnail_url"
    static let isPlaying = "is_playing"
    static let hasPrevious = "has_previous"
    static let hasNext = "has_next"
    static let durationMs = "duration_ms"
    static let positionMs = "position_ms"
    static let artworkBytes = "artwork_bytes"
    static let backgroundBlurBytes = "background_blur_bytes"
    static let dominantColor = "dominant_color"
    /// App Group (task-specified).
    static let appGroup = "group.com.throttlekillz.opentune.pc"
    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }
}

/// data class PlayerWidgetState(...). Bitmap -> UIImage, dominantColor Int
/// is ARGB. progress/positionText/durationText/formatTime literal.
struct OTROOTPlayerWidgetState {
    var title: String = ""
    var artist: String = ""
    var thumbnailURL: String? = nil
    var artworkBitmap: UIImage? = nil
    var backgroundBlurBitmap: UIImage? = nil
    var dominantColor: Int? = nil
    var isPlaying: Bool = false
    var hasPrevious: Bool = false
    var hasNext: Bool = false
    var durationMs: Int64 = 0
    var positionMs: Int64 = 0

    var hasMedia: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            || !artist.trimmingCharacters(in: .whitespaces).isEmpty
    }
    var progress: Double {
        durationMs > 0
            ? min(max(Double(positionMs) / Double(durationMs), 0), 1) : 0
    }
    var positionText: String { Self.formatTime(positionMs) }
    var durationText: String { Self.formatTime(durationMs) }

    static func formatTime(_ ms: Int64) -> String {
        if ms <= 0 { return "0:00" }
        let totalSeconds = ms / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes >= 60 {
            return String(format: "%d:%02d:%02d", Int(minutes / 60), Int(minutes % 60), Int(seconds))
        }
        return String(format: "%d:%02d", Int(minutes), Int(seconds))
    }

    /// fromPreferences(preferences): decode artwork/blur bytes, defaults
    /// ""/false/0. Reads the App Group suite on iOS.
    static func fromPreferences(
        _ defaults: UserDefaults = OTROOTPlayerWidgetStateKeys.sharedDefaults
    ) -> OTROOTPlayerWidgetState {
        let artwork = defaults.data(forKey: OTROOTPlayerWidgetStateKeys.artworkBytes)
            .flatMap { UIImage(data: $0) }
        let blur = defaults.data(forKey: OTROOTPlayerWidgetStateKeys.backgroundBlurBytes)
            .flatMap { UIImage(data: $0) }
        return OTROOTPlayerWidgetState(
            title: defaults.string(forKey: OTROOTPlayerWidgetStateKeys.title) ?? "",
            artist: defaults.string(forKey: OTROOTPlayerWidgetStateKeys.artist) ?? "",
            thumbnailURL: defaults.string(forKey: OTROOTPlayerWidgetStateKeys.thumbnailURL),
            artworkBitmap: artwork,
            backgroundBlurBitmap: blur,
            dominantColor: defaults.object(forKey: OTROOTPlayerWidgetStateKeys.dominantColor) as? Int,
            isPlaying: defaults.bool(forKey: OTROOTPlayerWidgetStateKeys.isPlaying),
            hasPrevious: defaults.bool(forKey: OTROOTPlayerWidgetStateKeys.hasPrevious),
            hasNext: defaults.bool(forKey: OTROOTPlayerWidgetStateKeys.hasNext),
            durationMs: Int64(defaults.integer(forKey: OTROOTPlayerWidgetStateKeys.durationMs)),
            positionMs: Int64(defaults.integer(forKey: OTROOTPlayerWidgetStateKeys.positionMs)))
    }

    /// Player snapshot input for fromPlayer (media3 Player + currentMetadata).
    struct OTROOTPlayerSnapshot {
        var title: String = ""
        var artists: [String] = []
        var thumbnailURL: String? = nil
        var isPlaying = false
        var hasPrevious = false
        var hasNext = false
        var durationMs: Int64 = 0
        var positionMs: Int64 = 0
    }

    private struct OTROOTCachedArtwork {
        var url: String
        var artworkBitmap: UIImage?
        var blurBitmap: UIImage?
        var dominantColor: Int?
    }
    // @Volatile cachedArtwork, guarded by lock on iOS.
    private static let cacheLock = NSLock()
    private static var cachedArtwork: OTROOTCachedArtwork?

    /// suspend fun fromPlayer(player, context): cached artwork by URL, else
    /// load 200x200, compute blur + dominant colour, cache when loaded.
    static func fromPlayer(_ player: OTROOTPlayerSnapshot) async -> OTROOTPlayerWidgetState {
        let thumbURL = player.thumbnailURL
        var artwork: UIImage?
        var blur: UIImage?
        var dominant: Int?
        if let thumbURL, !thumbURL.isEmpty {
            cacheLock.lock()
            let cached = cachedArtwork
            cacheLock.unlock()
            if let cached, cached.url == thumbURL, cached.artworkBitmap != nil {
                artwork = cached.artworkBitmap
                blur = cached.blurBitmap
                dominant = cached.dominantColor
            } else {
                artwork = await loadArtworkFromURL(thumbURL)
                if let artwork {
                    blur = computeBackgroundBlur(artwork)
                    dominant = computeDominantColor(artwork)
                    cacheLock.lock()
                    cachedArtwork = OTROOTCachedArtwork(
                        url: thumbURL, artworkBitmap: artwork,
                        blurBitmap: blur, dominantColor: dominant)
                    cacheLock.unlock()
                }
            }
        }
        return OTROOTPlayerWidgetState(
            title: player.title,
            artist: player.artists.joined(separator: ", "),
            thumbnailURL: player.thumbnailURL,
            artworkBitmap: artwork,
            backgroundBlurBitmap: blur,
            dominantColor: dominant,
            isPlaying: player.isPlaying,
            hasPrevious: player.hasPrevious,
            hasNext: player.hasNext,
            durationMs: player.durationMs > 0 ? player.durationMs : 0,
            positionMs: max(player.positionMs, 0))
    }

    /// loadArtworkFromUrl: Coil size(200, 200), allowHardware(false).
    static func loadArtworkFromURL(_ urlString: String) async -> UIImage? {
        guard !urlString.trimmingCharacters(in: .whitespaces).isEmpty,
              let url = URL(string: urlString) else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        return downscale(image, toMaxDimension: 200)
    }

    static func downscale(_ image: UIImage, toMaxDimension maxDimension: CGFloat) -> UIImage {
        let size = image.size
        guard max(size.width, size.height) > maxDimension, size.width > 0, size.height > 0
        else { return image }
        let scale = maxDimension / max(size.width, size.height)
        let target = CGSize(width: max(1, size.width * scale),
                            height: max(1, size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }

    /// computeBackgroundBlur: API31 RenderEffect radius 28 downscale 64,
    /// fallback fastBlur radius 16 downscale 64. iOS: literal StackBlur
    /// port (fastBlur) — same downscale/radius, no CoreImage needed.
    static func computeBackgroundBlur(_ source: UIImage) -> UIImage? {
        fastBlur(source, radius: 16, downscaleTo: 64)
    }

    static func fastBlur(_ source: UIImage, radius: Int = 16, downscaleTo: Int = 64) -> UIImage? {
        let size = source.size
        guard size.width > 0, size.height > 0 else { return nil }
        let ratio = size.width / size.height
        let width = ratio >= 1 ? downscaleTo : max(1, Int(CGFloat(downscaleTo) * ratio))
        let height = ratio >= 1 ? max(1, Int(CGFloat(downscaleTo) / ratio)) : downscaleTo
        let target = CGSize(width: width, height: height)
        let small = UIGraphicsImageRenderer(size: target).image { _ in
            source.draw(in: CGRect(origin: .zero, size: target))
        }
        return stackBlur(small, radius: max(radius, 1)) ?? small
    }

    /// stackBlur(src, radius): line-by-line port of the Kotlin algorithm
    /// over an ARGB pixel buffer (alpha preserved from source pixel).
    static func stackBlur(_ src: UIImage, radius: Int) -> UIImage? {
        guard let cgImage = src.cgImage else { return nil }
        let w = cgImage.width
        let h = cgImage.height
        guard w > 0, h > 0 else { return nil }
        var pix = [UInt32](repeating: 0, count: w * h)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pix, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Buffer is BGRA little-endian premultiplied; repack to ARGB ints
        // matching Android getPixels (0xAARRGGBB) for the algorithm below.
        for i in pix.indices {
            let p = pix[i]
            let b = p & 0xFF, g = (p >> 8) & 0xFF, r = (p >> 16) & 0xFF, a = (p >> 24) & 0xFF
            pix[i] = (a << 24) | (r << 16) | (g << 8) | b
        }

        let wm = w - 1
        let hm = h - 1
        let wh = w * h
        let div = radius + radius + 1
        var r = [Int](repeating: 0, count: wh)
        var g = [Int](repeating: 0, count: wh)
        var b = [Int](repeating: 0, count: wh)
        var rsum = 0, gsum = 0, bsum = 0, p = 0, yp = 0, yi = 0, yw = 0
        var vmin = [Int](repeating: 0, count: max(w, h))
        var divsum = (div + 1) >> 1
        divsum *= divsum
        var dv = [Int](repeating: 0, count: 256 * divsum)
        for j in 0..<(256 * divsum) { dv[j] = j / divsum }
        yw = 0
        yi = 0
        var stack = [[Int]](repeating: [0, 0, 0], count: div)
        var stackpointer = 0, stackstart = 0, rbs = 0
        let r1 = radius + 1
        var routsum = 0, goutsum = 0, boutsum = 0
        var rinsum = 0, ginsum = 0, binsum = 0

        for y in 0..<h {
            rinsum = 0; ginsum = 0; binsum = 0
            routsum = 0; goutsum = 0; boutsum = 0
            rsum = 0; gsum = 0; bsum = 0
            for i in -radius...radius {
                p = Int(pix[yi + min(wm, max(i, 0))])
                var sir = stack[i + radius]
                sir[0] = (p & 0xFF0000) >> 16
                sir[1] = (p & 0x00FF00) >> 8
                sir[2] = p & 0x0000FF
                stack[i + radius] = sir
                rbs = r1 - abs(i)
                rsum += sir[0] * rbs
                gsum += sir[1] * rbs
                bsum += sir[2] * rbs
                if i > 0 {
                    rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                } else {
                    routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                }
            }
            stackpointer = radius
            for x in 0..<w {
                r[yi] = dv[rsum]; g[yi] = dv[gsum]; b[yi] = dv[bsum]
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if y == 0 { vmin[x] = min(x + radius + 1, wm) }
                p = Int(pix[yw + vmin[x]])
                sir[0] = (p & 0xFF0000) >> 16
                sir[1] = (p & 0x00FF00) >> 8
                sir[2] = p & 0x0000FF
                stack[stackstart % div] = sir
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer % div]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi += 1
            }
            yw += w
        }
        for x in 0..<w {
            rinsum = 0; ginsum = 0; binsum = 0
            routsum = 0; goutsum = 0; boutsum = 0
            rsum = 0; gsum = 0; bsum = 0
            yp = -radius * w
            for i in -radius...radius {
                yi = max(0, yp) + x
                var sir = stack[i + radius]
                sir[0] = r[yi]; sir[1] = g[yi]; sir[2] = b[yi]
                stack[i + radius] = sir
                rbs = r1 - abs(i)
                rsum += r[yi] * rbs
                gsum += g[yi] * rbs
                bsum += b[yi] * rbs
                if i > 0 {
                    rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                } else {
                    routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                }
                if i < hm { yp += w }
            }
            yi = x
            stackpointer = radius
            for _ in 0..<h {
                pix[yi] = (0xFF00_0000 & pix[yi])
                    | UInt32(dv[rsum]) << 16 | UInt32(dv[gsum]) << 8 | UInt32(dv[bsum])
                rsum -= routsum; gsum -= goutsum; bsum -= boutsum
                stackstart = stackpointer - radius + div
                var sir = stack[stackstart % div]
                routsum -= sir[0]; goutsum -= sir[1]; boutsum -= sir[2]
                if x == 0 { vmin[yi / w] = min(yi / w + r1, hm) * w }
                // Kotlin uses vmin[y] with y = row; row = yi / w here.
                p = x + vmin[yi / w]
                sir[0] = r[p]; sir[1] = g[p]; sir[2] = b[p]
                stack[stackstart % div] = sir
                rinsum += sir[0]; ginsum += sir[1]; binsum += sir[2]
                rsum += rinsum; gsum += ginsum; bsum += binsum
                stackpointer = (stackpointer + 1) % div
                sir = stack[stackpointer]
                routsum += sir[0]; goutsum += sir[1]; boutsum += sir[2]
                rinsum -= sir[0]; ginsum -= sir[1]; binsum -= sir[2]
                yi += w
            }
        }

        // Repack ARGB -> BGRA premultiplied-first little-endian for CGContext.
        for i in pix.indices {
            let px = pix[i]
            let bb = px & 0xFF, gg = (px >> 8) & 0xFF
            let rr = (px >> 16) & 0xFF, aa = (px >> 24) & 0xFF
            pix[i] = (aa << 24) | (rr << 16) | (gg << 8) | bb
            // byteOrder32Little + premultipliedFirst expects B,G,R,A bytes;
            // the word above already places them little-endian correctly.
            _ = pix[i]
        }
        guard let outContext = CGContext(
            data: &pix, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue),
              let outImage = outContext.makeImage()
        else { return nil }
        return UIImage(cgImage: outImage)
    }

    /// computeDominantColor: Palette vibrant ?: dominant ?: muted.
    /// iOS-impossible exactly (no Palette); sampled most-saturated average
    /// of a 32x32 downscale, returned as ARGB Int like Swatch.rgb.
    static func computeDominantColor(_ bitmap: UIImage) -> Int? {
        let small = downscale(bitmap, toMaxDimension: 32)
        guard let cgImage = small.cgImage else { return nil }
        let w = cgImage.width, h = cgImage.height
        guard w > 0, h > 0 else { return nil }
        var pix = [UInt32](repeating: 0, count: w * h)
        guard let context = CGContext(
            data: &pix, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        var best: (score: Double, r: Int, g: Int, b: Int)?
        var sumR = 0, sumG = 0, sumB = 0, count = 0
        for px in pix {
            let b = Int(px & 0xFF), g = Int((px >> 8) & 0xFF), r = Int((px >> 16) & 0xFF)
            sumR += r; sumG += g; sumB += b; count += 1
            let mx = Double(max(r, g, b)), mn = Double(min(r, g, b))
            let saturation = mx == 0 ? 0 : (mx - mn) / mx
            let score = saturation * mx
            if best == nil || score > best!.score { best = (score, r, g, b) }
        }
        guard count > 0 else { return nil }
        let chosen = (best?.score ?? 0) > 0
            ? (best!.r, best!.g, best!.b)
            : (sumR / count, sumG / count, sumB / count)
        return Int(0xFF00_0000) | (chosen.0 << 16) | (chosen.1 << 8) | chosen.2
    }
}

// MARK: - widget/WidgetPreferences.kt (73 lines) + WidgetPreferencesSync.kt (33 lines)

/// Dedicated "widget_settings" store, separate from app prefs. iOS: same
/// keys in the App Group suite so the extension can read them.
enum OTROOTWidgetPreferences {
    static let storeName = "widget_settings"
    static let backgroundModeKey = "widget_background_mode"
    static let scrimOpacityKey = "widget_scrim_opacity"
    static let cornerRadiusKey = "widget_corner_radius"
    static let showProgressBarKey = "widget_show_progress_bar"

    private static var defaults: UserDefaults { OTROOTPlayerWidgetStateKeys.sharedDefaults }

    static func backgroundMode() -> OTROOTWidgetBackgroundMode {
        defaults.string(forKey: backgroundModeKey)
            .flatMap { OTROOTWidgetBackgroundMode(rawValue: $0) } ?? .blur
    }
    static func scrimOpacity() -> Double {
        defaults.object(forKey: scrimOpacityKey) as? Double ?? 0.32
    }
    static func cornerRadius() -> Double {
        defaults.object(forKey: cornerRadiusKey) as? Double ?? 24
    }
    static func showProgressBar() -> Bool {
        defaults.object(forKey: showProgressBarKey) as? Bool ?? true
    }

    static func setBackgroundMode(_ mode: OTROOTWidgetBackgroundMode) {
        defaults.set(mode.rawValue, forKey: backgroundModeKey)
        OTROOTWidgetPreferencesSync.notifyChanged()
    }
    static func setScrimOpacity(_ value: Double) {
        defaults.set(value, forKey: scrimOpacityKey)
        OTROOTWidgetPreferencesSync.notifyChanged()
    }
    static func setCornerRadius(_ value: Double) {
        defaults.set(value, forKey: cornerRadiusKey)
        OTROOTWidgetPreferencesSync.notifyChanged()
    }
    static func setShowProgressBar(_ value: Bool) {
        defaults.set(value, forKey: showProgressBarKey)
        OTROOTWidgetPreferencesSync.notifyChanged()
    }
}

/// Force widget refresh after a preference edit. Android refreshes ONLY
/// OpenTunePlayerWidget instances (literal); iOS reloads that kind only.
enum OTROOTWidgetPreferencesSync {
    static func notifyChanged() {
        WidgetCenter.shared.reloadTimelines(ofKind: OTROOTWidgetKind.player)
    }
}

// MARK: - widget/PlayerWidgetActions.kt (77 lines)

/// Action strings exact. sendServiceAction starts MusicService on Android;
/// iOS-impossible from a widget: intents enqueue a command in the App
/// Group defaults for the app to drain, and flip is_playing optimistically.
enum OTROOTPlayerWidgetActions {
    static let actionPlayPause = "com.arturo254.opentune.widget.action.PLAY_PAUSE"
    static let actionNext = "com.arturo254.opentune.widget.action.NEXT"
    static let actionPrevious = "com.arturo254.opentune.widget.action.PREVIOUS"
    static let actionRefresh = "com.arturo254.opentune.widget.action.REFRESH"
    /// Pending-command key (iOS addition, drained by the app).
    static let pendingCommandKey = "pending_widget_command"
    /// openAppIntent: ACTION_MAIN + CATEGORY_LAUNCHER, SINGLE_TOP|CLEAR_TOP.
    static let openAppURL = URL(string: "opentune://")!

    static func sendServiceAction(_ action: String) {
        let defaults = OTROOTPlayerWidgetStateKeys.sharedDefaults
        defaults.set(action, forKey: pendingCommandKey)
        if action == actionPlayPause {
            let playing = defaults.bool(forKey: OTROOTPlayerWidgetStateKeys.isPlaying)
            defaults.set(!playing, forKey: OTROOTPlayerWidgetStateKeys.isPlaying)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// App side: consume the queued widget command, if any.
    static func consumePendingCommand() -> String? {
        let defaults = OTROOTPlayerWidgetStateKeys.sharedDefaults
        let command = defaults.string(forKey: pendingCommandKey)
        if command != nil { defaults.removeObject(forKey: pendingCommandKey) }
        return command
    }
}

/// PlayPauseWidgetAction : ActionCallback -> AppIntent (Button(intent:)).
struct OTROOTPlayPauseWidgetAction: AppIntent {
    static var title: LocalizedStringResource = "Play or pause"
    func perform() async throws -> some IntentResult {
        OTROOTPlayerWidgetActions.sendServiceAction(OTROOTPlayerWidgetActions.actionPlayPause)
        return .result()
    }
}
/// NextWidgetAction : ActionCallback.
struct OTROOTNextWidgetAction: AppIntent {
    static var title: LocalizedStringResource = "Next"
    func perform() async throws -> some IntentResult {
        OTROOTPlayerWidgetActions.sendServiceAction(OTROOTPlayerWidgetActions.actionNext)
        return .result()
    }
}
/// PreviousWidgetAction : ActionCallback.
struct OTROOTPreviousWidgetAction: AppIntent {
    static var title: LocalizedStringResource = "Previous"
    func perform() async throws -> some IntentResult {
        OTROOTPlayerWidgetActions.sendServiceAction(OTROOTPlayerWidgetActions.actionPrevious)
        return .result()
    }
}

// MARK: - widget/PlayerWidgetUpdater.kt (109 lines)

/// Writes state into every placed widget (all 4 classes) and updates it.
/// iOS: write App Group keys once, reload all 4 timeline kinds. Artwork /
/// blur JPEG quality 70, cached by bitmap identity like lastArtworkBitmap.
enum OTROOTPlayerWidgetUpdater {
    private static let lock = NSLock()
    private static var lastArtworkBitmap: UIImage?
    private static var lastArtworkBytes: Data?
    private static var lastBlurBitmap: UIImage?
    private static var lastBlurBytes: Data?

    static func update(_ state: OTROOTPlayerWidgetState) {
        let defaults = OTROOTPlayerWidgetStateKeys.sharedDefaults
        let artworkBytes = jpegBytes(state.artworkBitmap, isBlur: false)
        let blurBytes = jpegBytes(state.backgroundBlurBitmap, isBlur: true)

        defaults.set(state.title, forKey: OTROOTPlayerWidgetStateKeys.title)
        defaults.set(state.artist, forKey: OTROOTPlayerWidgetStateKeys.artist)
        if let thumbnailURL = state.thumbnailURL {
            defaults.set(thumbnailURL, forKey: OTROOTPlayerWidgetStateKeys.thumbnailURL)
        } else {
            defaults.removeObject(forKey: OTROOTPlayerWidgetStateKeys.thumbnailURL)
        }
        defaults.set(state.isPlaying, forKey: OTROOTPlayerWidgetStateKeys.isPlaying)
        defaults.set(state.hasPrevious, forKey: OTROOTPlayerWidgetStateKeys.hasPrevious)
        defaults.set(state.hasNext, forKey: OTROOTPlayerWidgetStateKeys.hasNext)
        defaults.set(Int(state.durationMs), forKey: OTROOTPlayerWidgetStateKeys.durationMs)
        defaults.set(Int(state.positionMs), forKey: OTROOTPlayerWidgetStateKeys.positionMs)
        if let artworkBytes {
            defaults.set(artworkBytes, forKey: OTROOTPlayerWidgetStateKeys.artworkBytes)
        } else {
            defaults.removeObject(forKey: OTROOTPlayerWidgetStateKeys.artworkBytes)
        }
        if let blurBytes {
            defaults.set(blurBytes, forKey: OTROOTPlayerWidgetStateKeys.backgroundBlurBytes)
        } else {
            defaults.removeObject(forKey: OTROOTPlayerWidgetStateKeys.backgroundBlurBytes)
        }
        if let dominantColor = state.dominantColor {
            defaults.set(dominantColor, forKey: OTROOTPlayerWidgetStateKeys.dominantColor)
        } else {
            defaults.removeObject(forKey: OTROOTPlayerWidgetStateKeys.dominantColor)
        }

        for kind in OTROOTWidgetKind.all {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }

    /// bitmapToByteArray: JPEG compress quality 70, identity-cached.
    private static func jpegBytes(_ bitmap: UIImage?, isBlur: Bool) -> Data? {
        guard let bitmap else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if isBlur {
            if bitmap === lastBlurBitmap, let lastBlurBytes { return lastBlurBytes }
            let bytes = bitmap.jpegData(compressionQuality: 0.7)
            lastBlurBitmap = bitmap
            lastBlurBytes = bytes
            return bytes
        }
        if bitmap === lastArtworkBitmap, let lastArtworkBytes { return lastArtworkBytes }
        let bytes = bitmap.jpegData(compressionQuality: 0.7)
        lastArtworkBitmap = bitmap
        lastArtworkBytes = bytes
        return bytes
    }
}

// MARK: - widget/OpenTunePlayerWidget.kt (382 lines) — shared pieces

/// Widget kinds (GlanceAppWidget classes). Families are the iOS mapping:
/// Glance SizeMode.Exact free-resize has no WidgetKit equivalent.
enum OTROOTWidgetKind {
    static let player = "OpenTunePlayerWidget"
    static let compact = "OpenTuneCompactWidget"
    static let vinyl = "OpenTuneVinylWidget"
    static let large = "OpenTuneLargeWidget"
    static let all = [player, compact, vinyl, large]
}

/// WidgetUiPrefs snapshot + readWidgetUiPrefs(context).
struct OTROOTWidgetUiPrefs {
    var backgroundMode: OTROOTWidgetBackgroundMode
    var scrimOpacity: Double
    var cornerRadius: CGFloat
    var showProgressBar: Bool

    static func read() -> OTROOTWidgetUiPrefs {
        OTROOTWidgetUiPrefs(
            backgroundMode: OTROOTWidgetPreferences.backgroundMode(),
            scrimOpacity: OTROOTWidgetPreferences.scrimOpacity(),
            cornerRadius: CGFloat(OTROOTWidgetPreferences.cornerRadius()),
            showProgressBar: OTROOTWidgetPreferences.showProgressBar())
    }
}

/// OpenTuneWidgetColors light/dark schemes, exact hex.
enum OTROOTWidgetColors {
    static let lightPrimary = Color(otrootArgb: 0xFF00_6A6A)
    static let lightSurface = Color(otrootArgb: 0xFFF7_FAFA)
    static let lightOnSurface = Color(otrootArgb: 0xFF17_1D1D)
    static let darkPrimary = Color(otrootArgb: 0xFF76_D1D0)
    static let darkOnPrimary = Color(otrootArgb: 0xFF00_3737)
    static let darkSurface = Color(otrootArgb: 0xFF10_1414)
    static let darkOnSurface = Color(otrootArgb: 0xFFE0_E3E2)
    static func surface(dark: Bool) -> Color { dark ? darkSurface : lightSurface }
}

/// WidgetBackground(state, mode): BLUR -> blur ?: dominant ?: surface;
/// DOMINANT_COLOR -> dominant ?: surface; SOLID -> surface. Crop fill.
struct OTROOTWidgetBackground: View {
    var state: OTROOTPlayerWidgetState
    var mode: OTROOTWidgetBackgroundMode
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let surface = OTROOTWidgetColors.surface(dark: colorScheme == .dark)
        switch mode {
        case .blur:
            if let blur = state.backgroundBlurBitmap {
                Image(uiImage: blur).resizable().scaledToFill()
            } else if let dominant = state.dominantColor {
                Color(otrootArgb: UInt32(bitPattern: Int32(truncatingIfNeeded: dominant)))
            } else {
                surface
            }
        case .dominantColor:
            if let dominant = state.dominantColor {
                Color(otrootArgb: UInt32(bitPattern: Int32(truncatingIfNeeded: dominant)))
            } else {
                surface
            }
        case .solid:
            surface
        }
    }
}

/// ProgressBar(progress): height 4, track white 0.28, fill white, radius 2;
/// fill width from real widget width minus 28 (fallback 220). Non-interactive.
struct OTROOTWidgetProgressBar: View {
    var progress: Double
    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0), 1)
            let effectiveWidth = geo.size.width > 28 ? geo.size.width - 28 : 220
            let fillWidth = effectiveWidth * CGFloat(clamped)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.28))
                if fillWidth > 0 {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white)
                        .frame(width: fillWidth)
                }
            }
        }
        .frame(height: 4)
    }
}

/// ArtworkBox(bitmap): 64pt, white 0.16, radius 18; placeholder icon 46.
struct OTROOTWidgetArtworkBox: View {
    var bitmap: UIImage?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.16))
            if let bitmap {
                Image(uiImage: bitmap).resizable().scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 24))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 46, height: 46)
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityLabel("Album art")
    }
}

/// PlayPauseButton(isPlaying): 52pt white circle radius 26, icon 28 black.
struct OTROOTWidgetPlayPauseButton: View {
    var isPlaying: Bool
    var body: some View {
        Button(intent: OTROOTPlayPauseWidgetAction()) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 22))
                .foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .frame(width: 52, height: 52)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "Pause" : "Play")
    }
}

/// ControlButton(icon, description, enabled, action): 44pt, white 0.16,
/// radius 22, icon 24 white / white 0.35 disabled (not clickable).
struct OTROOTWidgetControlButton: View {
    var icon: String
    var label: String
    var enabled: Bool
    var isNext: Bool
    var body: some View {
        Group {
            if enabled {
                if isNext {
                    Button(intent: OTROOTNextWidgetAction()) { content }
                        .buttonStyle(.plain)
                } else {
                    Button(intent: OTROOTPreviousWidgetAction()) { content }
                        .buttonStyle(.plain)
                }
            } else {
                content
            }
        }
        .accessibilityLabel(label)
    }
    private var content: some View {
        Image(systemName: icon)
            .font(.system(size: 18))
            .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.35))
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44)
            .background(Color.white.opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

/// Shared widget shell: background layer, scrim layer, content layer;
/// cornerRadius(uiPrefs.cornerRadius), whole-widget tap opens the app
/// (actionStartActivity(openAppIntent) -> widgetURL).
struct OTROOTWidgetShell<Content: View>: View {
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
    var scrimOpacity: Double? = nil
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            OTROOTWidgetBackground(state: state, mode: uiPrefs.backgroundMode)
            Color.black.opacity(scrimOpacity ?? uiPrefs.scrimOpacity)
            content
        }
        .clipShape(RoundedRectangle(cornerRadius: uiPrefs.cornerRadius))
        .widgetURL(OTROOTPlayerWidgetActions.openAppURL)
    }

    var title: String {
        state.title.trimmingCharacters(in: .whitespaces).isEmpty
            ? OTROOTMain.appName : state.title
    }
    var artist: String {
        state.artist.trimmingCharacters(in: .whitespaces).isEmpty
            ? "OpenTune" : state.artist
    }
}

private func otrootWidgetTitle(_ state: OTROOTPlayerWidgetState) -> String {
    state.title.trimmingCharacters(in: .whitespaces).isEmpty ? OTROOTMain.appName : state.title
}
private func otrootWidgetArtist(_ state: OTROOTPlayerWidgetState) -> String {
    state.artist.trimmingCharacters(in: .whitespaces).isEmpty ? "OpenTune" : state.artist
}

/// PlayerWidgetContent: padding 14, artwork + 12 + title(1)/4/artist,
/// progress (10), controls row spacing 18.
struct OTROOTPlayerWidgetContent: View {
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
    var body: some View {
        OTROOTWidgetShell(state: state, uiPrefs: uiPrefs) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    OTROOTWidgetArtworkBox(bitmap: state.artworkBitmap)
                    Spacer().frame(width: 12)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(otrootWidgetTitle(state))
                            .font(.poppins(15, weight: .bold))
                            .foregroundStyle(.white).lineLimit(1)
                        Spacer().frame(height: 4)
                        Text(otrootWidgetArtist(state))
                            .font(.poppins(13))
                            .foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                if uiPrefs.showProgressBar {
                    Spacer().frame(height: 10)
                    OTROOTWidgetProgressBar(progress: state.progress)
                }
                Spacer().frame(height: 10)
                HStack(spacing: 0) {
                    Spacer()
                    OTROOTWidgetControlButton(icon: "backward.fill", label: "Previous",
                                              enabled: state.hasPrevious, isNext: false)
                    Spacer().frame(width: 18)
                    OTROOTWidgetPlayPauseButton(isPlaying: state.isPlaying)
                    Spacer().frame(width: 18)
                    OTROOTWidgetControlButton(icon: "forward.fill", label: "Next",
                                              enabled: state.hasNext, isNext: true)
                    Spacer()
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

// MARK: - widget/OpenTuneCompactWidget.kt (131 lines)

/// CompactWidgetContent: Row padding h12/v8, artwork, 10, title/artist
/// (2 spacer), 8, controls spacing 8. Receiver = widget kind below.
struct OTROOTCompactWidgetContent: View {
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
    var body: some View {
        OTROOTWidgetShell(state: state, uiPrefs: uiPrefs) {
            HStack(spacing: 0) {
                OTROOTWidgetArtworkBox(bitmap: state.artworkBitmap)
                Spacer().frame(width: 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(otrootWidgetTitle(state))
                        .font(.poppins(15, weight: .bold))
                        .foregroundStyle(.white).lineLimit(1)
                    Spacer().frame(height: 2)
                    Text(otrootWidgetArtist(state))
                        .font(.poppins(13))
                        .foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                }
                Spacer().frame(width: 8)
                HStack(spacing: 0) {
                    OTROOTWidgetControlButton(icon: "backward.fill", label: "Previous",
                                              enabled: state.hasPrevious, isNext: false)
                    Spacer().frame(width: 8)
                    OTROOTWidgetPlayPauseButton(isPlaying: state.isPlaying)
                    Spacer().frame(width: 8)
                    OTROOTWidgetControlButton(icon: "forward.fill", label: "Next",
                                              enabled: state.hasNext, isNext: true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

// MARK: - widget/OpenTuneLargeWidget.kt (149 lines)

/// LargeWidgetContent: padding 16, artwork + 14 + title(2)/4/artist,
/// progress (12), controls spacing 20.
struct OTROOTLargeWidgetContent: View {
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
    var body: some View {
        OTROOTWidgetShell(state: state, uiPrefs: uiPrefs) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    OTROOTWidgetArtworkBox(bitmap: state.artworkBitmap)
                    Spacer().frame(width: 14)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(otrootWidgetTitle(state))
                            .font(.poppins(16, weight: .bold))
                            .foregroundStyle(.white).lineLimit(2)
                        Spacer().frame(height: 4)
                        Text(otrootWidgetArtist(state))
                            .font(.poppins(13))
                            .foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                if uiPrefs.showProgressBar {
                    Spacer().frame(height: 12)
                    OTROOTWidgetProgressBar(progress: state.progress)
                }
                Spacer().frame(height: 12)
                HStack(spacing: 0) {
                    Spacer()
                    OTROOTWidgetControlButton(icon: "backward.fill", label: "Previous",
                                              enabled: state.hasPrevious, isNext: false)
                    Spacer().frame(width: 20)
                    OTROOTWidgetPlayPauseButton(isPlaying: state.isPlaying)
                    Spacer().frame(width: 20)
                    OTROOTWidgetControlButton(icon: "forward.fill", label: "Next",
                                              enabled: state.hasNext, isNext: true)
                    Spacer()
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

// MARK: - widget/OpenTuneVinylWidget.kt (144 lines)

/// VinylWidgetContent: scrim max(opacity, 0.4), Column padding 12 centered,
/// 64pt circle artwork (radius 32), 8, title/artist, 8, controls spacing 14.
/// Android artwork is not actually clipped circular beyond the 32 radius
/// box; replicated with circular clip on the 64pt box.
struct OTROOTVinylWidgetContent: View {
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
    var body: some View {
        OTROOTWidgetShell(state: state, uiPrefs: uiPrefs,
                          scrimOpacity: max(uiPrefs.scrimOpacity, 0.4)) {
            VStack(spacing: 0) {
                OTROOTWidgetArtworkBox(bitmap: state.artworkBitmap)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 32))
                Spacer().frame(height: 8)
                Text(otrootWidgetTitle(state))
                    .font(.poppins(15, weight: .bold))
                    .foregroundStyle(.white).lineLimit(1)
                Text(otrootWidgetArtist(state))
                    .font(.poppins(13))
                    .foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                Spacer().frame(height: 8)
                HStack(spacing: 0) {
                    OTROOTWidgetControlButton(icon: "backward.fill", label: "Previous",
                                              enabled: state.hasPrevious, isNext: false)
                    Spacer().frame(width: 14)
                    OTROOTWidgetPlayPauseButton(isPlaying: state.isPlaying)
                    Spacer().frame(width: 14)
                    OTROOTWidgetControlButton(icon: "forward.fill", label: "Next",
                                              enabled: state.hasNext, isNext: true)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

// MARK: - widget/OpenTunePlayerWidgetReceiver.kt (14 lines) + receivers
// GlanceAppWidgetReceiver subclasses (Player/Compact/Large/Vinyl) become
// Widget configurations; provideGlance reads uiPrefs + state from prefs,
// GlanceTheme(OpenTuneWidgetColors) -> colour-scheme surfaces above.
// Timeline policy .never: the app pushes updates via PlayerWidgetUpdater,
// like Glance update() calls. Parent adds @main to the bundle in the
// widget extension target (App Group entitlement required on both targets).

struct OTROOTWidgetEntry: TimelineEntry {
    var date: Date
    var state: OTROOTPlayerWidgetState
    var uiPrefs: OTROOTWidgetUiPrefs
}

struct OTROOTWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> OTROOTWidgetEntry {
        OTROOTWidgetEntry(date: Date(), state: OTROOTPlayerWidgetState(),
                          uiPrefs: OTROOTWidgetUiPrefs.read())
    }
    func getSnapshot(in context: Context,
                     completion: @escaping (OTROOTWidgetEntry) -> Void) {
        completion(OTROOTWidgetEntry(
            date: Date(),
            state: OTROOTPlayerWidgetState.fromPreferences(),
            uiPrefs: OTROOTWidgetUiPrefs.read()))
    }
    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<OTROOTWidgetEntry>) -> Void) {
        let entry = OTROOTWidgetEntry(
            date: Date(),
            state: OTROOTPlayerWidgetState.fromPreferences(),
            uiPrefs: OTROOTWidgetUiPrefs.read())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

/// OpenTunePlayerWidget (SizeMode.Exact) -> systemMedium.
struct OTROOTOpenTunePlayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: OTROOTWidgetKind.player,
                            provider: OTROOTWidgetProvider()) { entry in
            OTROOTPlayerWidgetContent(state: entry.state, uiPrefs: entry.uiPrefs)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("OpenTune Player")
        .description("Now playing with playback controls.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

/// OpenTuneCompactWidget + OpenTuneCompactWidgetReceiver -> systemMedium
/// (row of artwork + 3 controls does not fit systemSmall legibly).
struct OTROOTOpenTuneCompactWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: OTROOTWidgetKind.compact,
                            provider: OTROOTWidgetProvider()) { entry in
            OTROOTCompactWidgetContent(state: entry.state, uiPrefs: entry.uiPrefs)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("OpenTune Compact")
        .description("Compact now playing controls.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// OpenTuneLargeWidget + OpenTuneLargeWidgetReceiver -> systemLarge.
struct OTROOTOpenTuneLargeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: OTROOTWidgetKind.large,
                            provider: OTROOTWidgetProvider()) { entry in
            OTROOTLargeWidgetContent(state: entry.state, uiPrefs: entry.uiPrefs)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("OpenTune Large")
        .description("Large now playing with progress.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

/// OpenTuneVinylWidget + OpenTuneVinylWidgetReceiver -> systemSmall/Medium.
struct OTROOTOpenTuneVinylWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: OTROOTWidgetKind.vinyl,
                            provider: OTROOTWidgetProvider()) { entry in
            OTROOTVinylWidgetContent(state: entry.state, uiPrefs: entry.uiPrefs)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("OpenTune Vinyl")
        .description("Vinyl-style now playing.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

/// All four receivers in one bundle; parent marks @main in the extension.
struct OTROOTWidgetBundle: WidgetBundle {
    var body: some Widget {
        OTROOTOpenTunePlayerWidget()
        OTROOTOpenTuneCompactWidget()
        OTROOTOpenTuneLargeWidget()
        OTROOTOpenTuneVinylWidget()
    }
}
