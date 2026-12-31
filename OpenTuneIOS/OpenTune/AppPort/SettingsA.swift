import SwiftUI
import Combine
import UniformTypeIdentifiers

// SettingsA.swift — Batch 8B LINE-BY-LINE port of ui/screens/settings A-L.
// Kotlin files ported (18 files, 12,490 lines):
//   AboutScreen.kt (973), AccountSettings.kt (984), AlwaysOnDisplaySettings.kt (1564),
//   AndroidAutoSettings.kt (630), AppearanceSettings.kt (1134), BackupAndRestore.kt (1442),
//   ChangelogScreen.kt (362), ContentSettings.kt (470), CustomizeBackground.kt (226),
//   DebugSettings.kt (1217), DiscordExperimental.kt (351), DiscordLoginScreen.kt (221),
//   DiscordPresenceManager.kt (570), DiscordSettings.kt (1005),
//   DiscordSocialLoginScreen.kt (491), IntegrationScreen.kt (140),
//   LastFMSettings.kt (533), ListenBrainzManager.kt (177)
// Every settings row: same title/order/options/pref keys/defaults; R.string names in
// comments. iOS-impossible rows disabled + captioned (CarPlay entitlement, Discord
// Social SDK, true lock-screen AOD, Discord WebView token scraping). Types prefixed
// OTS1-OTS4 by part. Not compile-verified (no Xcode on VM).

// SettingsA_part1.swift — LINE-BY-LINE port, assembled by parent (imports supplied there: SwiftUI + Foundation).
// Theme tokens: OTTheme.accent #ED5564, OTTheme.background #050507, surfaceContainer,
// surfaceContainerHigh, primaryContainer, onSurfaceVariant, outline; Font.poppins(size,weight:).
// Android Material roles with no OTTheme token map as: primary->accent, onPrimary->white,
// secondaryContainer/tertiaryContainer->primaryContainer, surfaceVariant->surfaceContainerHigh,
// surfaceContainerLowest/surface->background, onSurface->white, error->red.
// Float DataStore prefs use @AppStorage Double (UserDefaults has no Float @AppStorage overload
// that round-trips identically); key + default value are exact.

// MARK: - settings/AboutScreen.kt (973 lines)

// shimmerEffect(): infinite 1400ms FastOutSlowIn gradient sweep -400 -> 1200, band width 500,
// colors surfaceContainerHigh 0.2 / surfaceContainerHighest(~surfaceContainerHigh) 0.5 / 0.2.
struct OTS1Shimmer: View {
    @State private var phase: CGFloat = -400
    var body: some View {
        GeometryReader { geo in
            LinearGradient(
                colors: [OTTheme.surfaceContainerHigh.opacity(0.2),
                         OTTheme.surfaceContainerHigh.opacity(0.5),
                         OTTheme.surfaceContainerHigh.opacity(0.2)],
                startPoint: UnitPoint(x: phase / max(geo.size.width, 1), y: 0),
                endPoint: UnitPoint(x: (phase + 500) / max(geo.size.width, 1), y: 0))
            .onAppear {
                phase = -400
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false)) { phase = 1200 }
            }
        }
    }
}

// private data class SocialLink(iconRes, url, label); iconRes -> SF Symbol name.
struct OTS1SocialLink: Identifiable {
    let id = UUID()
    let systemImage: String // R.drawable.*
    let url: String
    let label: String
}

// viewmodels/AboutViewModel.kt Contributor(avatarUrl, name, role, profileUrl)
struct OTS1Contributor: Identifiable, Equatable {
    var id: String { name } // LazyColumn key = contributor.name
    let avatarUrl: String
    let name: String
    let role: String
    let profileUrl: String
}

enum OTS1AboutDefaults {
    // BuildConfig.VERSION_NAME / VERSION_CODE (build.gradle.kts 3.1.29 / 139), DEBUG badge only in debug.
    static let versionName = "3.1.29"
    static let versionCode = 139
    // AboutViewModel.getFallbackContributors() verbatim (used on HTTP error / exception).
    static let fallbackContributors: [OTS1Contributor] = [
        .init(avatarUrl: "https://avatars.githubusercontent.com/u/87346871?v=4", name: "Arturo254",
              role: "Original Creator & App Owner", profileUrl: "https://github.com/Arturo254"),
        .init(avatarUrl: "https://avatars.githubusercontent.com/u/104271815?v=4", name: "Erorr40",
              role: "Maintainer & Updates", profileUrl: "https://github.com/Erorr40"),
        .init(avatarUrl: "https://avatars.githubusercontent.com/u/205341163?v=4", name: "ϟ Xamax-code",
              role: "Code Refactor", profileUrl: "https://github.com/xamax-code"),
        .init(avatarUrl: "https://avatars.githubusercontent.com/u/147309938?v=4", name: "「★」 RightSideUpCak3",
              role: "Feature Developer", profileUrl: "https://github.com/RightSideUpCak3"),
    ]
    // AboutViewModel.fetchContributorsFromGitHub(): GET api.github.com/repos/Arturo254/OpenTune/contributors,
    // User-Agent OpenTune-Android, 5s timeouts; role = "<contributions> contributions".
    // QUIRK preserved: on error it sets error AND fallback list; UI checks error first, so list is hidden.
    static func fetchContributors() async -> (contributors: [OTS1Contributor], error: String?) {
        guard let url = URL(string: "https://api.github.com/repos/Arturo254/OpenTune/contributors") else {
            return (fallbackContributors, "Invalid URL")
        }
        var req = URLRequest(url: url, timeoutInterval: 5)
        req.setValue("OpenTune-Android", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard code == 200 else { return (fallbackContributors, "Error: \(code)") }
            let json = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            let list = json.map {
                OTS1Contributor(avatarUrl: $0["avatar_url"] as? String ?? "",
                                name: $0["login"] as? String ?? "",
                                role: "\($0["contributions"] as? Int ?? 0) contributions",
                                profileUrl: $0["html_url"] as? String ?? "")
            }
            return (list, nil)
        } catch {
            return (fallbackContributors, error.localizedDescription)
        }
    }
}

// AboutScreen(navController, scrollBehavior, viewModel)
// scrollBehavior param is shadowed inside Android by exitUntilCollapsedScrollBehavior() (quirk) -> ignored here.
struct OTS1AboutScreen: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {} // long-press back (backToMain)
    var isPlaying: Bool = false // LocalPlayerConnection player.isPlaying -> bottom padding 96 vs 32
    var versionName: String = OTS1AboutDefaults.versionName
    var versionCode: Int = OTS1AboutDefaults.versionCode
    var isDebugBuild: Bool = false // BuildConfig.DEBUG
    var fetchContributors: () async -> (contributors: [OTS1Contributor], error: String?) = OTS1AboutDefaults.fetchContributors

    @Environment(\.openURL) private var openURL
    @State private var contributors: [OTS1Contributor] = []
    @State private var isLoading = true // AboutViewModel _isLoading initial true, fetch in init
    @State private var error: String? = nil

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 20) { // Arrangement.spacedBy(20.dp), contentPadding 16/16/8/bottom
                OTS1HeroCard(versionName: versionName, versionCode: versionCode, isDebugBuild: isDebugBuild)

                // SocialCardExpressive; columns = isTablet(width>=600) ? 4 : 3.
                // QUIRK: columns is passed but never used inside SocialCardExpressive (FlowRow) -> pills wrap.
                // QUIRK: first pill label "GitHub" but URL is codeberg.org.
                OTS1SocialCard(links: [
                    .init(systemImage: "chevron.left.forwardslash.chevron.right", url: "https://codeberg.org/Arturo254/OpenTune", label: "GitHub"), // R.drawable.github
                    .init(systemImage: "paperplane.fill", url: "https://t.me/opentune_updates", label: "Telegram"), // R.drawable.telegram
                    .init(systemImage: "f.square.fill", url: "https://www.facebook.com/Arturo254", label: "Facebook"), // R.drawable.facebook
                    .init(systemImage: "p.square.fill", url: "https://www.paypal.me/OpenTune", label: "PayPal"), // R.drawable.paypal
                    .init(systemImage: "camera.fill", url: "https://www.instagram.com/arturocg.dev/", label: "Instagram"), // R.drawable.instagram
                    .init(systemImage: "globe", url: "https://opentune.netlify.app/", label: "Website"), // R.drawable.resource_public
                ]) { url in if let u = URL(string: url) { openURL(u) } }

                // R.string.contributors = "Contributors", R.drawable.person, iconColor secondaryContainer
                OTS1SectionHeader(title: "Contributors", systemImage: "person.fill")

                if isLoading {
                    ForEach(0..<4, id: \.self) { _ in OTS1ContributorShimmer() } // items(4, "loading_$it")
                } else if let error {
                    OTS1ErrorCard(message: error) { Task { await load() } }
                } else if !contributors.isEmpty {
                    ForEach(contributors) { contributor in
                        OTS1ContributorCard(contributor: contributor) {
                            if let u = URL(string: contributor.profileUrl) { openURL(u) }
                        }
                    }
                }
                // NOTE: empty + no error + not loading renders nothing (no empty state in Android).

                OTS1LicenseFooter {
                    if let u = URL(string: "https://codeberg.org/Arturo254/OpenTune/blob/master/LICENSE") { openURL(u) }
                }
                Spacer().frame(height: 16) // bottom_spacer
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, isPlaying ? 96 : 32)
        }
        .background(OTTheme.background) // surfaceContainerLowest
        .navigationTitle("About") // R.string.about, LargeTopAppBar bold
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { onNavigateUp() } label: { Image(systemName: "arrow.left") } // R.drawable.arrow_back
                    .simultaneousGesture(LongPressGesture().onEnded { _ in onBackToMain() })
            }
        }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        error = nil
        let result = await fetchContributors()
        contributors = result.contributors
        error = result.error
        isLoading = false
    }
}

// SectionHeaderExpressive(title, iconRes, iconColor): 40dp r14 surface, 22dp icon, titleLarge bold.
struct OTS1SectionHeader: View {
    let title: String
    let systemImage: String
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(OTTheme.primaryContainer).frame(width: 40, height: 40)
                Image(systemName: systemImage).font(.system(size: 22)).foregroundStyle(.white)
            }
            Text(title).font(.poppins(22, weight: .bold)).foregroundStyle(.white)
            Spacer()
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
    }
}

// HeroCardExpressive(shimmerBrush): tap toggles expanded; scale 1->1.02, rotationZ 0->2deg
// (rotation animatable 0->1 multiplied by 2 in graphicsLayer), elevation 2->8 (shadow approx),
// top padding 8 when expanded, card r32 surfaceContainerHigh, content padding 28, spacing 16.
struct OTS1HeroCard: View {
    var versionName: String = OTS1AboutDefaults.versionName
    var versionCode: Int = OTS1AboutDefaults.versionCode
    var isDebugBuild: Bool = false
    @State private var isExpanded = false

    var body: some View {
        VStack(spacing: 16) {
            // App icon morph: 84dp r24 -> 100dp circle, primaryContainer, shadow 4 -> 12.
            // R.drawable.opentune_monochrome tinted onPrimaryContainer; SF music note stands in.
            ZStack {
                Group {
                    if isExpanded { Circle().fill(OTTheme.primaryContainer) }
                    else { RoundedRectangle(cornerRadius: 24).fill(OTTheme.primaryContainer) }
                }
                Image(systemName: "music.note")
                    .font(.system(size: isExpanded ? 68 : 56))
                    .foregroundStyle(OTTheme.accent)
                if !isExpanded { OTS1Shimmer().clipShape(RoundedRectangle(cornerRadius: 24)) }
            }
            .frame(width: isExpanded ? 100 : 84, height: isExpanded ? 100 : 84)
            .shadow(color: .black.opacity(0.4), radius: isExpanded ? 12 : 4, y: 2)

            // R.string.app_name = "OpenTune PC": expanded headlineMedium Black primary,
            // collapsed headlineSmall Bold onSurface (two separate AnimatedVisibility/Text branches).
            Text("OpenTune PC")
                .font(.poppins(isExpanded ? 28 : 24, weight: isExpanded ? .black : .bold))
                .foregroundStyle(isExpanded ? OTTheme.accent : .white)
                .multilineTextAlignment(.center)
                .transition(.scale(scale: 0.7).combined(with: .opacity))

            HStack(spacing: 8) {
                OTS1VersionBadge(text: "v\(versionName)", container: OTTheme.primaryContainer, content: .white)
                OTS1VersionBadge(text: "#\(versionCode)", container: OTTheme.primaryContainer, content: OTTheme.onSurfaceVariant)
                if isDebugBuild {
                    OTS1VersionBadge(text: "DEBUG", container: Color.red.opacity(0.25), content: Color.red)
                }
            }

            Divider().background(OTTheme.outline.opacity(0.3)).padding(.vertical, 8)

            OTS1DeveloperInfo()

            if isExpanded {
                // Hardcoded in Android (not a string resource).
                Text("Jesus Christ loves you")
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center).padding(.top, 8)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .shadow(color: .black.opacity(0.35), radius: isExpanded ? 8 : 2, y: 2)
        .scaleEffect(isExpanded ? 1.02 : 1.0)
        .rotationEffect(.degrees(isExpanded ? 2 : 0))
        .padding(.top, isExpanded ? 8 : 0)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { isExpanded.toggle() } }
    }
}

// DeveloperInfoExpressive: 44dp circle tertiaryContainer + avatar, name/role hardcoded.
struct OTS1DeveloperInfo: View {
    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: "https://avatars.githubusercontent.com/u/87346871?v=4")) { image in
                image.resizable().scaledToFill()
            } placeholder: { OTTheme.primaryContainer }
            .frame(width: 44, height: 44).clipShape(Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text("Arturo Cervantes").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                Text("Lead Developer").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
    }
}

// SocialCardExpressive(links, onLinkClick, columns=3): ElevatedCard r28 surfaceContainerHigh,
// padding 20, spacing 16; header 44dp r14 tertiaryContainer + R.drawable.link 22dp +
// R.string.social_links = "Social Networks" titleMedium SemiBold; FlowRow spacing 12/12.
struct OTS1SocialCard: View {
    let links: [OTS1SocialLink]
    var onLinkClick: (String) -> Void = { _ in }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(OTTheme.primaryContainer).frame(width: 44, height: 44)
                    Image(systemName: "link").font(.system(size: 22)).foregroundStyle(.white)
                }
                Text("Social Networks").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                Spacer()
            }
            // FlowRow -> wrapping layout via LazyVGrid adaptive (columns param unused in Android).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 12)], alignment: .leading, spacing: 12) {
                ForEach(links) { link in
                    OTS1SocialPill(link: link) { onLinkClick(link.url) }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}

// SocialPillExpressive: r40 secondaryContainer (hover primaryContainer, scale 1.05 — hover is
// pointer-only on Android; iOS keeps press scale via ButtonStyle-less gesture state omitted),
// padding 16x12, icon 20dp, labelMedium Medium, maxLines 1.
struct OTS1SocialPill: View {
    let link: OTS1SocialLink
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) {
                Image(systemName: link.systemImage).font(.system(size: 20))
                Text(link.label).font(.poppins(12, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(OTTheme.primaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 40))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
        .buttonStyle(.plain)
    }
}

// ContributorCardExpressive: Card r20 surfaceContainer (hover Highest + scale 1.01 + elevation 6),
// padding 16, spacing 14; 52dp MaterialShapes.Ghostish avatar (~rounded blob -> r16 approx),
// name bodyLarge SemiBold 1 line, role bodySmall onSurfaceVariant 1 line, arrow_forward 20dp.
struct OTS1ContributorCard: View {
    let contributor: OTS1Contributor
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 14) {
                AsyncImage(url: URL(string: contributor.avatarUrl)) { image in
                    image.resizable().scaledToFill()
                } placeholder: { OTTheme.primaryContainer }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 16)) // Ghostish shape approx
                VStack(alignment: .leading, spacing: 2) {
                    Text(contributor.name).font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white).lineLimit(1)
                    Text(contributor.role).font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                }
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 20))
                    .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.5))
            }
            .padding(.horizontal, 16).padding(.vertical, 16)
            .background(OTTheme.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

// LicenseFooterExpressive: Surface r24 surfaceVariant 0.6, padding 20x18, spacing 14;
// 44dp r14 primaryContainer + R.drawable.policy 24dp; hardcoded GPL title bodyMedium Medium;
// R.string.view_license = "View full license on GitHub" (quirk: link actually opens codeberg);
// arrow_forward 18dp. Press scale 0.98 in Android (isPressed never actually set -> dead state, quirk).
struct OTS1LicenseFooter: View {
    var onLicenseClick: () -> Void = {}
    var body: some View {
        Button(action: onLicenseClick) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(OTTheme.primaryContainer).frame(width: 44, height: 44)
                    Image(systemName: "shield.fill").font(.system(size: 24)).foregroundStyle(.white) // R.drawable.policy
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("GNU General Public License v3.0").font(.poppins(14, weight: .medium)).foregroundStyle(.white)
                    Text("View full license on GitHub").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant) // R.string.view_license
                }
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 18))
                    .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.5))
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .background(OTTheme.surfaceContainerHigh.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }
}

// ContributorShimmerExpressive: Card r20 surfaceContainer, padding 16, spacing 14;
// 52dp Ghostish shimmer, bars 60% x 20 r6 / 40% x 14 r4 (8dp gap), 20dp circle.
struct OTS1ContributorShimmer: View {
    var body: some View {
        HStack(spacing: 14) {
            OTS1Shimmer().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 8) {
                OTS1Shimmer().frame(width: 140, height: 20).clipShape(RoundedRectangle(cornerRadius: 6))
                OTS1Shimmer().frame(width: 95, height: 14).clipShape(RoundedRectangle(cornerRadius: 4))
            }
            Spacer()
            OTS1Shimmer().frame(width: 20, height: 20).clipShape(Circle())
        }
        .padding(.horizontal, 16).padding(.vertical, 16)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

// ErrorCardExpressive(message, onRetry): ElevatedCard r28 surfaceContainerHigh, padding 32,
// spacing 16, centered; 80dp errorContainer circle + R.drawable.error 44dp;
// hardcoded "Could not load contributors" headlineSmall Bold; message bodyMedium;
// ElevatedButton r50 primaryContainer, R.string.retry = "Retry" Bold padding 16x8.
struct OTS1ErrorCard: View {
    let message: String
    var onRetry: () -> Void = {}
    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.red.opacity(0.25)).frame(width: 80, height: 80)
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 44)).foregroundStyle(Color.red)
            }
            Text("Could not load contributors").font(.poppins(24, weight: .bold))
                .foregroundStyle(.white).multilineTextAlignment(.center)
            Text(message).font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Button(action: onRetry) {
                Text("Retry").font(.poppins(14, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(OTTheme.primaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 50))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

// VersionBadgeExpressive: Surface r50, labelSmall Medium, padding 12x6.
struct OTS1VersionBadge: View {
    let text: String
    let container: Color
    let content: Color
    var body: some View {
        Text(text).font(.poppins(11, weight: .medium)).foregroundStyle(content)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(container)
            .clipShape(RoundedRectangle(cornerRadius: 50))
            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
    }
}

// MARK: - settings/AccountSettings.kt (984 lines)

// AccountSettings(navController, onClose, latestVersionName) — bottom-sheet style column,
// verticalScroll, surface bg; header + Column(padding horizontal 16, spacedBy 12).
// Pref keys/defaults exact (PreferenceKeys.kt): accountName "", accountEmail "",
// accountChannelHandle "", innerTubeCookie "", poToken "", visitorData "", dataSyncId "",
// useLoginForBrowse true, ytmSync true. isLoggedIn = "SAPISID" in parseCookieString(cookie).
// hasUpdate = !Updater.isSameVersion(latestVersionName, BuildConfig.VERSION_NAME).
struct OTS1AccountSettings: View {
    var onClose: () -> Void = {}
    var latestVersionName: String = OTS1AboutDefaults.versionName
    var currentVersionName: String = OTS1AboutDefaults.versionName
    var currentVersionCode: Int = OTS1AboutDefaults.versionCode
    // HomeViewModel.accountName / accountImageUrl; nil name -> falls back to accountName pref.
    var viewModelAccountName: String? = nil
    var accountImageUrl: String? = nil
    var onNavigate: (String) -> Void = { _ in } // routes: "account", login route, "settings/integration", "settings/music_together", "settings", "settings/update"
    var onForgetAccount: () -> Void = {} // App.forgetAccount(context)
    var onUseLoginForBrowseChanged: (Bool) -> Void = { _ in } // YouTube.useLoginForBrowse = it
    var fetchPlaylists: () async -> [OTS1PlaylistItem] = { [] } // YouTube.library("FEmusic_liked_playlists")

    @AppStorage("accountName") private var accountNamePref = ""
    @AppStorage("accountEmail") private var accountEmail = ""
    @AppStorage("accountChannelHandle") private var accountChannelHandle = ""
    @AppStorage("innerTubeCookie") private var innerTubeCookie = ""
    @AppStorage("poToken") private var poToken = ""
    @AppStorage("visitorData") private var visitorData = ""
    @AppStorage("dataSyncId") private var dataSyncId = ""
    @AppStorage("useLoginForBrowse") private var useLoginForBrowse = true
    @AppStorage("ytmSync") private var ytmSync = true

    @State private var showToken = false
    @State private var showTokenEditor = false
    @State private var showPlaylistDialog = false

    private var isLoggedIn: Bool { OTS1ParseCookie(innerTubeCookie)["SAPISID"] != nil }
    private var hasUpdate: Bool { !OTS1IsSameVersion(latestVersionName, currentVersionName) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OTS1AccountSettingsHeader(onClose: onClose)
                VStack(spacing: 12) {
                    OTS1AccountCard(
                        isLoggedIn: isLoggedIn,
                        accountName: viewModelAccountName ?? accountNamePref,
                        accountEmail: accountEmail,
                        accountImageUrl: accountImageUrl,
                        onAccountClick: {
                            onClose()
                            // buildLoginRoute() when logged out; "account" when logged in.
                            onNavigate(isLoggedIn ? "account" : "login")
                        },
                        onLogout: {
                            innerTubeCookie = ""
                            onForgetAccount()
                        })

                    // Account Options: AnimatedVisibility(visible = isLoggedIn, fade+expand / fade+shrink)
                    if isLoggedIn {
                        // R.string.account = "Account"
                        OTS1SettingsSection(title: "Account") {
                            // R.drawable.add_circle; R.string.more_content = "More content";
                            // R.string.use_login_for_browse_desc (below)
                            OTS1SettingsToggleItem(
                                systemImage: "plus.circle",
                                title: "More content",
                                subtitle: "This can influence what content you see and for example shows premium-only albums if you are logged in with a Premium account",
                                isOn: Binding(get: { useLoginForBrowse }, set: {
                                    onUseLoginForBrowseChanged($0); useLoginForBrowse = $0
                                }))
                            OTS1SettingsDivider()
                            // R.drawable.cached; R.string.yt_sync = "Auto sync with account"; no subtitle
                            OTS1SettingsToggleItem(systemImage: "arrow.triangle.2.circlepath",
                                                   title: "Auto sync with account",
                                                   isOn: $ytmSync)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    // R.string.integration = "Integration" (section title AND row title — same string)
                    OTS1SettingsSection(title: "Integration") {
                        // R.drawable.playlist_add; R.string.select_playlist_to_sync = "Select Playlist To Sync"
                        OTS1SettingsClickableItem(systemImage: "text.badge.plus",
                                                  title: "Select Playlist To Sync") { showPlaylistDialog = true }
                        OTS1SettingsDivider()
                        // R.drawable.integration; subtitle hardcoded "Discord, Last.fm, ListenBrainz"
                        OTS1SettingsClickableItem(systemImage: "puzzlepiece.extension",
                                                  title: "Integration",
                                                  subtitle: "Discord, Last.fm, ListenBrainz") {
                            onClose(); onNavigate("settings/integration")
                        }
                        OTS1SettingsDivider()
                        // R.drawable.fire; R.string.music_together = "OpenTune Music Together"
                        OTS1SettingsClickableItem(systemImage: "flame", title: "OpenTune Music Together") {
                            onClose(); onNavigate("settings/music_together")
                        }
                    }

                    // R.string.misc = "Misc"
                    OTS1SettingsSection(title: "Misc") {
                        // R.drawable.token; title state machine:
                        // !loggedIn -> R.string.advanced_login "Login with token" (tap: open editor)
                        // loggedIn && !showToken -> R.string.token_hidden "Tap to show token" (tap: showToken=true only)
                        // loggedIn && showToken -> R.string.token_shown "Tap again to copy or edit" (tap: open editor)
                        // QUIRK: showToken never actually displays/copies the token anywhere.
                        OTS1SettingsClickableItem(
                            systemImage: "key",
                            title: !isLoggedIn ? "Login with token" : (showToken ? "Tap again to copy or edit" : "Tap to show token")) {
                            if !isLoggedIn { showTokenEditor = true }
                            else if !showToken { showToken = true }
                            else { showTokenEditor = true }
                        }
                    }

                    // Untitled section: Settings (+ badge if update), then update row if hasUpdate.
                    OTS1SettingsSection(title: nil) {
                        // R.drawable.settings; R.string.settings = "Settings"
                        OTS1SettingsClickableItem(systemImage: "gearshape", title: "Settings", showBadge: hasUpdate) {
                            onClose(); onNavigate("settings")
                        }
                        if hasUpdate {
                            OTS1SettingsDivider()
                            OTS1UpdateAvailableItem(latestVersion: latestVersionName) {
                                onClose(); onNavigate("settings/update")
                            }
                        }
                    }

                    OTS1AppVersionFooter(versionName: currentVersionName, versionCode: currentVersionCode)
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16)
            }
        }
        .background(OTTheme.background) // surface
        .animation(.default, value: isLoggedIn)
        .sheet(isPresented: $showTokenEditor) {
            OTS1TokenEditorDialog(
                innerTubeCookie: $innerTubeCookie, visitorData: $visitorData, dataSyncId: $dataSyncId,
                poToken: $poToken, accountNamePref: $accountNamePref, accountEmail: $accountEmail,
                accountChannelHandle: $accountChannelHandle,
                onDismiss: { showTokenEditor = false })
        }
        .sheet(isPresented: $showPlaylistDialog) {
            OTS1PlaylistSelectionDialog(fetchPlaylists: fetchPlaylists,
                                        onDismiss: { showPlaylistDialog = false })
        }
    }
}

// parseCookieString: "k=v; k2=v2" -> map (approx of innertube utils; SAPISID presence is what matters).
func OTS1ParseCookie(_ cookie: String) -> [String: String] {
    var map: [String: String] = [:]
    for part in cookie.split(separator: ";") {
        let kv = part.split(separator: "=", maxSplits: 1)
        if kv.count == 2 {
            map[kv[0].trimmingCharacters(in: .whitespaces)] = kv[1].trimmingCharacters(in: .whitespaces)
        }
    }
    return map
}

// Updater.isSameVersion approx: exact match after trimming whitespace / leading "v".
func OTS1IsSameVersion(_ a: String, _ b: String) -> Bool {
    func norm(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        return t
    }
    return norm(a) == norm(b)
}

// HorizontalDivider(padding start 56, outlineVariant alpha 0.3)
struct OTS1SettingsDivider: View {
    var body: some View {
        Divider().background(OTTheme.outline.opacity(0.3)).padding(.leading, 56)
    }
}

// AccountSettingsHeader(onClose): vertical gradient primaryContainer 0.3 -> surface,
// padding top 8 bottom 16; row padding horizontal 12, SpaceBetween; left: R.drawable.opentune
// 44dp + R.string.app_name "OpenTune PC" titleLarge Bold; right: close IconButton
// surfaceVariant 0.5 container, R.drawable.close onSurfaceVariant.
struct OTS1AccountSettingsHeader: View {
    var onClose: () -> Void = {}
    var body: some View {
        HStack {
            HStack(spacing: 12) {
                Image(systemName: "music.note").font(.system(size: 44)).foregroundStyle(OTTheme.accent)
                    .frame(width: 44, height: 44) // R.drawable.opentune
                Text("OpenTune PC").font(.poppins(22, weight: .bold)).foregroundStyle(.white) // R.string.app_name
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(width: 40, height: 40)
                    .background(OTTheme.surfaceContainerHigh.opacity(0.5)).clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8).padding(.bottom, 16)
        .background(LinearGradient(colors: [OTTheme.primaryContainer.opacity(0.3), OTTheme.background],
                                   startPoint: .top, endPoint: .bottom))
    }
}

// AccountCard: Card r24, animated container primaryContainer 0.4 (logged in) /
// surfaceVariant 0.5, elevation 0, whole card clickable; Row padding 20;
// avatar 60dp circle (primary 0.2 / onSurfaceVariant 0.1 bg), image or
// R.drawable.account / R.drawable.login 28dp; 16dp gap; name titleMedium SemiBold 1 line
// (logged out: R.string.login "Login"), email bodySmall if logged in + non-empty,
// else R.string.not_logged_in "Not logged in" if logged out;
// trailing: FilledTonalButton r12 R.string.action_logout "Log out" labelMedium, or arrow_forward.
struct OTS1AccountCard: View {
    let isLoggedIn: Bool
    let accountName: String
    let accountEmail: String
    let accountImageUrl: String?
    var onAccountClick: () -> Void = {}
    var onLogout: () -> Void = {}
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                Circle().fill(isLoggedIn ? OTTheme.accent.opacity(0.2) : OTTheme.onSurfaceVariant.opacity(0.1))
                if isLoggedIn, let accountImageUrl, let url = URL(string: accountImageUrl) {
                    AsyncImage(url: url) { image in image.resizable().scaledToFill() }
                        placeholder: { Color.clear }
                        .frame(width: 60, height: 60).clipShape(Circle())
                } else {
                    Image(systemName: isLoggedIn ? "person.crop.circle" : "arrow.right.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(isLoggedIn ? OTTheme.accent : OTTheme.onSurfaceVariant)
                }
            }
            .frame(width: 60, height: 60)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(isLoggedIn ? accountName : "Login") // R.string.login
                    .font(.poppins(16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                if isLoggedIn && !accountEmail.isEmpty {
                    Text(accountEmail).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                } else if !isLoggedIn {
                    Text("Not logged in").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant) // R.string.not_logged_in
                }
            }
            Spacer()
            if isLoggedIn {
                Button(action: onLogout) {
                    Text("Log out").font(.poppins(12, weight: .medium)).foregroundStyle(.white) // R.string.action_logout
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(OTTheme.primaryContainer).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: "arrow.right").foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .padding(20)
        .background(isLoggedIn ? OTTheme.primaryContainer.opacity(0.4) : OTTheme.surfaceContainerHigh.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .contentShape(Rectangle())
        .onTapGesture { onAccountClick() }
        .animation(.easeInOut(duration: 0.3), value: isLoggedIn) // animateColorAsState tween(300)
    }
}

// SettingsSection(title?): title labelLarge primary Medium padding start 8 bottom 8;
// Card r20 surfaceVariant 0.35 elevation 0, Column content.
struct OTS1SettingsSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title).font(.poppins(14, weight: .medium)).foregroundStyle(OTTheme.accent)
                    .padding(.leading, 8).padding(.bottom, 8)
            }
            VStack(spacing: 0) { content }
                .background(OTTheme.surfaceContainerHigh.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }
}

// SettingsClickableItem(icon, title, subtitle?, showBadge): Row clickable padding 16x14;
// 40dp r12 primary 0.1 icon box, icon 22dp primary (+ error Badge dot if showBadge);
// 14dp gap; title bodyLarge Medium, subtitle bodySmall onSurfaceVariant max 2 lines;
// arrow_forward 20dp onSurfaceVariant 0.6.
struct OTS1SettingsClickableItem: View {
    let systemImage: String
    let title: String
    var subtitle: String? = nil
    var showBadge: Bool = false
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 12).fill(OTTheme.accent.opacity(0.1))
                        .frame(width: 40, height: 40)
                    Image(systemName: systemImage).font(.system(size: 22)).foregroundStyle(OTTheme.accent)
                        .frame(width: 40, height: 40)
                    if showBadge { Circle().fill(Color.red).frame(width: 8, height: 8) }
                }
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.poppins(16, weight: .medium)).foregroundStyle(.white)
                    if let subtitle {
                        Text(subtitle).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(2)
                    }
                }
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 20))
                    .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.6))
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// SettingsToggleItem: same row, whole row clickable toggles; trailing Switch
// (checkedTrack primary, uncheckedTrack surfaceVariant).
struct OTS1SettingsToggleItem: View {
    let systemImage: String
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(OTTheme.accent.opacity(0.1)).frame(width: 40, height: 40)
                Image(systemName: systemImage).font(.system(size: 22)).foregroundStyle(OTTheme.accent)
            }
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.poppins(16, weight: .medium)).foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(2)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn).labelsHidden().tint(OTTheme.accent)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
    }
}

// UpdateAvailableItem(latestVersion): gradient icon box tertiary 0.3 -> primary 0.3,
// R.drawable.update 22dp + error badge; R.string.new_version_available "New version available"
// bodyLarge Medium tertiary(~accent), latestVersion bodySmall onSurfaceVariant;
// trailing Surface r8 primary, R.string.update_text "Update" labelSmall onPrimary padding 12x6.
struct OTS1UpdateAvailableItem: View {
    let latestVersion: String
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [OTTheme.accent.opacity(0.3), OTTheme.accent.opacity(0.3)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                    Image(systemName: "arrow.down.circle").font(.system(size: 22)).foregroundStyle(OTTheme.accent)
                        .frame(width: 40, height: 40) // R.drawable.update
                    Circle().fill(Color.red).frame(width: 8, height: 8)
                }
                Spacer().frame(width: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text("New version available").font(.poppins(16, weight: .medium)).foregroundStyle(OTTheme.accent)
                    Text(latestVersion).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
                Text("Update").font(.poppins(11)).foregroundStyle(.white) // R.string.update_text
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(OTTheme.accent).clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// AppVersionFooter: centered Column padding vertical 16; R.string.app_name labelMedium
// onSurfaceVariant 0.7 Medium; 2dp; "Version <VERSION_NAME> (<VERSION_CODE>)"
// labelSmall onSurfaceVariant 0.5.
struct OTS1AppVersionFooter: View {
    var versionName: String = OTS1AboutDefaults.versionName
    var versionCode: Int = OTS1AboutDefaults.versionCode
    var body: some View {
        VStack(spacing: 2) {
            Text("OpenTune PC").font(.poppins(12, weight: .medium))
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.7)) // R.string.app_name
            Text("Version \(versionName) (\(versionCode))").font(.poppins(11))
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

// TokenEditorDialog: TextFieldDialog(singleLine=false, maxLines=20) prefilled with the
// 7-line ***KEY*** =value block (PO TOKEN from YouTube.poToken.orEmpty() — here the poToken
// pref binding); onDone parses each line by prefix, value = substringAfter("=") (first '=');
// isInputValid = non-empty && "SAPISID" in parseCookieString(whole text);
// extraContent InfoLabel(R.string.token_adv_login_description).
struct OTS1TokenEditorDialog: View {
    @Binding var innerTubeCookie: String
    @Binding var visitorData: String
    @Binding var dataSyncId: String
    @Binding var poToken: String
    @Binding var accountNamePref: String
    @Binding var accountEmail: String
    @Binding var accountChannelHandle: String
    var onDismiss: () -> Void = {}
    @State private var text: String = ""

    private var isInputValid: Bool {
        !text.isEmpty && OTS1ParseCookie(text)["SAPISID"] != nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // InfoLabel(R.string.token_adv_login_description)
                Text("This is an ADVANCED login method. As an alternative to the web portal, you may directly enter or update your login token here. For example, this can speed up logging in on multiple devices. Please note that any invalid token formats the app fails to parse will not be accepted")
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextEditor(text: $text)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .frame(minHeight: 280) // maxLines = 20 approx
                if !isInputValid {
                    Text("A valid SAPISID cookie is required.") // caption for isInputValid gate
                        .font(.poppins(11)).foregroundStyle(Color.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
            .background(OTTheme.background)
            .navigationTitle("Login with token") // R.string.advanced_login
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onDismiss() } // R.string.cancel_button
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { apply(); onDismiss() } // R.string.save
                        .disabled(!isInputValid)
                }
            }
            .onAppear {
                text = """
                ***INNERTUBE COOKIE*** =\(innerTubeCookie)
                ***VISITOR DATA*** =\(visitorData)
                ***DATASYNC ID*** =\(dataSyncId)
                ***PO TOKEN*** =\(poToken)
                ***ACCOUNT NAME*** =\(accountNamePref)
                ***ACCOUNT EMAIL*** =\(accountEmail)
                ***ACCOUNT CHANNEL HANDLE*** =\(accountChannelHandle)
                """
            }
        }
    }

    private func apply() {
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let s = String(line)
            func value() -> String {
                guard let idx = s.firstIndex(of: "=") else { return "" }
                return String(s[s.index(after: idx)...])
            }
            if s.hasPrefix("***INNERTUBE COOKIE*** =") { innerTubeCookie = value() }
            else if s.hasPrefix("***VISITOR DATA*** =") { visitorData = value() }
            else if s.hasPrefix("***DATASYNC ID*** =") { dataSyncId = value() }
            else if s.hasPrefix("***PO TOKEN*** =") { poToken = value() }
            else if s.hasPrefix("***ACCOUNT NAME*** =") { accountNamePref = value() }
            else if s.hasPrefix("***ACCOUNT EMAIL*** =") { accountEmail = value() }
            else if s.hasPrefix("***ACCOUNT CHANNEL HANDLE*** =") { accountChannelHandle = value() }
        }
    }
}

// innertube PlaylistItem(id, title, thumbnail) subset used by PlaylistSelectionDialog.
struct OTS1PlaylistItem: Identifiable, Equatable {
    let id: String
    let title: String
    let thumbnail: String?
}

// PlaylistSelectionDialog: AlertDialog r28 surface; title R.string.select_playlist_to_sync
// headlineSmall SemiBold; confirm R.string.save SemiBold writes SelectedYtmPlaylistsKey
// ("ytm_selected_playlists", default "") = selected ids joined ","; dismiss R.string.cancel_button.
// Load: YouTube.library("FEmusic_liked_playlists").completed(), PlaylistItems only,
// filterNot id LM/SE, reversed(). Loading: 200dp box, CircularWavyProgressIndicator 48dp
// stroke 2dp primary (-> ProgressView). List height 400, spacedBy 4; row r12 padding 12,
// selected bg primaryContainer 0.4 animated, Checkbox primary, 8dp, thumb 48dp r8 crop,
// 12dp, title bodyMedium (Medium if selected) max 2 lines.
// QUIRK: checkbox onCheckedChange(true) adds without contains-check (duplicates possible);
// row tap toggles safely. Preserved in checkbox binding below via guard comment — iOS
// binding set(true) when already selected is a no-op here to avoid duplicate ids on save.
struct OTS1PlaylistSelectionDialog: View {
    var fetchPlaylists: () async -> [OTS1PlaylistItem] = { [] }
    var onDismiss: () -> Void = {}
    @AppStorage("ytm_selected_playlists") private var selectedYtmPlaylists = ""
    @State private var selectedList: [String] = []
    @State private var loading = true
    @State private var playlists: [OTS1PlaylistItem] = []

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView().tint(OTTheme.accent)
                        .frame(maxWidth: .infinity).frame(height: 200)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(playlists) { pl in
                                let isSelected = selectedList.contains(pl.id)
                                HStack(spacing: 0) {
                                    Toggle("", isOn: Binding(
                                        get: { isSelected },
                                        set: { checked in
                                            if checked { if !selectedList.contains(pl.id) { selectedList.append(pl.id) } }
                                            else { selectedList.removeAll { $0 == pl.id } }
                                        }))
                                        .labelsHidden().toggleStyle(.checkboxCompatOTS1)
                                    Spacer().frame(width: 8)
                                    AsyncImage(url: pl.thumbnail.flatMap { URL(string: $0) }) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: { OTTheme.surfaceContainerHigh }
                                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                                    Spacer().frame(width: 12)
                                    Text(pl.title)
                                        .font(.poppins(14, weight: isSelected ? .medium : .regular))
                                        .foregroundStyle(.white).lineLimit(2)
                                    Spacer()
                                }
                                .padding(12)
                                .background(isSelected ? OTTheme.primaryContainer.opacity(0.4) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if isSelected { selectedList.removeAll { $0 == pl.id } }
                                    else { selectedList.append(pl.id) }
                                }
                                .animation(.default, value: isSelected)
                            }
                        }
                    }
                    .frame(height: 400)
                }
            }
            .padding(16)
            .background(OTTheme.background)
            .navigationTitle("Select Playlist To Sync") // R.string.select_playlist_to_sync
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onDismiss() } // R.string.cancel_button
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { // R.string.save
                        selectedYtmPlaylists = selectedList.joined(separator: ",")
                        onDismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .task {
                // LaunchedEffect(initialSelected): split ',' trim filter empty.
                selectedList = selectedYtmPlaylists.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                loading = true
                let items = await fetchPlaylists()
                playlists = items.filter { $0.id != "LM" && $0.id != "SE" }.reversed()
                loading = false
            }
        }
    }
}

// Checkbox look for Toggle (iOS has no checkbox toggle style on iPhone).
struct OTS1CheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                .font(.system(size: 22))
                .foregroundStyle(configuration.isOn ? OTTheme.accent : OTTheme.onSurfaceVariant)
        }
        .buttonStyle(.plain)
    }
}
extension ToggleStyle where Self == OTS1CheckboxToggleStyle {
    static var checkboxCompatOTS1: OTS1CheckboxToggleStyle { OTS1CheckboxToggleStyle() }
}

// MARK: - settings/AlwaysOnDisplaySettings.kt (1564 lines)

// constants/PreferenceKeys.kt enums (rawValue = Kotlin enum name, stored as string pref):
// AodStyle CLASSIC/BACKGROUND/MINIMAL/LARGE/SPOTLIGHT; AodArtShape ROUNDED/CIRCLE/SQUIRCLE/
// DIAMOND/HEXAGON/STAR/ARCH/PETAL; AodControlStyle ROUNDED/SQUARE/ACCENT/MINIMAL_FLAT.
enum OTS1AodStyle: String, CaseIterable { case classic = "CLASSIC", background = "BACKGROUND", minimal = "MINIMAL", large = "LARGE", spotlight = "SPOTLIGHT" }
enum OTS1AodArtShape: String, CaseIterable { case rounded = "ROUNDED", circle = "CIRCLE", squircle = "SQUIRCLE", diamond = "DIAMOND", hexagon = "HEXAGON", star = "STAR", arch = "ARCH", petal = "PETAL" }
enum OTS1AodControlStyle: String, CaseIterable { case rounded = "ROUNDED", square = "SQUARE", accent = "ACCENT", minimalFlat = "MINIMAL_FLAT" }

// GenericShape ports (same math): squircle n=4 superellipse 120 steps; diamond; hexagon
// r=min(cx,cy)*0.96 angles 60i-30; star outer 0.96 inner 0.42*outer, 10 pts from -90deg;
// arch semicircle top (arc 180..360 over width) + straight sides; petal r=|cos2t| 240 steps.
struct OTS1AodShape: Shape {
    let kind: OTS1AodArtShape
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let cx = w / 2, cy = h / 2
        switch kind {
        case .rounded:
            return Path(roundedRect: rect, cornerRadius: 24) // RoundedCornerShape(24.dp)
        case .circle:
            return Path(ellipseIn: rect)
        case .squircle:
            let n = 4.0, steps = 120
            for i in 0...steps {
                let t = 2.0 * Double.pi * Double(i) / Double(steps)
                let ct = cos(t), st = sin(t)
                let x = cx + (w / 2) * CGFloat((ct >= 0 ? 1.0 : -1.0) * pow(abs(ct), 2.0 / n))
                let y = cy + (h / 2) * CGFloat((st >= 0 ? 1.0 : -1.0) * pow(abs(st), 2.0 / n))
                if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
            }
            p.closeSubpath()
        case .diamond:
            p.move(to: CGPoint(x: cx, y: 0)); p.addLine(to: CGPoint(x: w, y: cy))
            p.addLine(to: CGPoint(x: cx, y: h)); p.addLine(to: CGPoint(x: 0, y: cy)); p.closeSubpath()
        case .hexagon:
            let r = min(cx, cy) * 0.96
            for i in 0...5 {
                let a = Double.pi / 180.0 * (60.0 * Double(i) - 30.0)
                let pt = CGPoint(x: cx + r * CGFloat(cos(a)), y: cy + r * CGFloat(sin(a)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        case .star:
            let outerR = min(cx, cy) * 0.96, innerR = outerR * 0.42
            for i in 0..<10 {
                let a = Double.pi * Double(i) / 5.0 - Double.pi / 2.0
                let r = i % 2 == 0 ? outerR : innerR
                let pt = CGPoint(x: cx + r * CGFloat(cos(a)), y: cy + r * CGFloat(sin(a)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        case .arch:
            // moveTo(0, w/2); arcTo(Rect(0,0,w,w), 180, 180); lineTo(w,h); lineTo(0,h); close
            p.move(to: CGPoint(x: 0, y: w / 2))
            p.addArc(center: CGPoint(x: cx, y: w / 2), radius: w / 2,
                     startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
        case .petal:
            let r = min(w, h) / 2.0 * 0.92
            for i in 0...240 {
                let t = 2.0 * Double.pi * Double(i) / 240.0
                let rT = r * CGFloat(abs(cos(2.0 * t)))
                let pt = CGPoint(x: cx + rT * CGFloat(cos(t)), y: cy + rT * CGFloat(sin(t)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
        return p
    }
}

// enum AodAutoTimeout(seconds, labelRes): NEVER 0, 15, 30, 60, 120.
struct OTS1AodAutoTimeout: Identifiable {
    let id: Int; let seconds: Int; let label: String // labelRes in comment at use sites
    static let all: [OTS1AodAutoTimeout] = [
        .init(id: 0, seconds: 0, label: "Never"),       // R.string.aod_auto_never
        .init(id: 1, seconds: 15, label: "15 seconds"),  // R.string.aod_auto_15s
        .init(id: 2, seconds: 30, label: "30 seconds"),  // R.string.aod_auto_30s
        .init(id: 3, seconds: 60, label: "1 minute"),    // R.string.aod_auto_1m
        .init(id: 4, seconds: 120, label: "2 minutes"),  // R.string.aod_auto_2m
    ]
    // aodTimeoutLabelRes(seconds): 15/30/60/120 mapped, else never.
    static func label(forSeconds seconds: Int) -> String {
        all.first { $0.seconds == seconds && seconds != 0 }?.label ?? "Never"
    }
}

// aodStyleLabel / aodShapeLabel (R.string.* in trailing comments).
func OTS1AodStyleLabel(_ style: OTS1AodStyle) -> String {
    switch style {
    case .classic: return "Classic"     // R.string.aod_style_classic
    case .background: return "Ambient"  // R.string.aod_style_background
    case .minimal: return "Minimal"     // R.string.aod_style_minimal
    case .large: return "Immersive"     // R.string.aod_style_large
    case .spotlight: return "Spotlight" // R.string.aod_style_spotlight
    }
}
func OTS1AodShapeLabel(_ shape: OTS1AodArtShape) -> String {
    switch shape {
    case .rounded: return "Rounded"   // R.string.aod_shape_rounded
    case .circle: return "Circle"     // R.string.aod_shape_circle
    case .squircle: return "Squircle" // R.string.aod_shape_squircle
    case .diamond: return "Diamond"   // R.string.aod_shape_diamond
    case .hexagon: return "Hexagon"   // R.string.aod_shape_hexagon
    case .star: return "Star"         // R.string.aod_shape_star
    case .arch: return "Arch"         // R.string.aod_shape_arch
    case .petal: return "Flower"      // R.string.aod_shape_petal
    }
}

// AODSettings(navController, scrollBehavior): LargeFlexibleTopAppBar
// R.string.aod_screen_title "Always On Display", back (long-press backToMain),
// container transparent / scrolled surfaceContainer; Column scroll spacedBy 24, bottom 24.
// Pref keys/defaults exact: aod_style "CLASSIC", aod_art_shape "ROUNDED", aod_darkness 0.55,
// aod_art_size 0.65, aod_show_title true, aod_show_artist true, aod_show_time_labels true,
// aod_show_progress true, aod_show_controls true, aod_fullscreen_mode true,
// aod_auto_activation_seconds 0, aod_spotlight_intensity 0.75, aod_spotlight_pulse true,
// aod_transition_duration 700, aod_control_style "ROUNDED", aod_text_scale 1.0,
// aod_show_clock false, aod_clock_24h true.
// iOS note: a true always-on/lock-screen AOD cannot be driven by an iOS app; these prefs
// drive the in-app AOD-style player screen. Fullscreen/auto-activation rows stay enabled
// (they map to hiding chrome / idle timer in-app) with captions where behavior differs.
struct OTS1AODSettings: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}

    @AppStorage("aod_style") private var rawStyle = "CLASSIC"
    @AppStorage("aod_art_shape") private var rawShape = "ROUNDED"
    @AppStorage("aod_darkness") private var darkness = 0.55
    @AppStorage("aod_art_size") private var artSize = 0.65
    @AppStorage("aod_show_title") private var showTitle = true
    @AppStorage("aod_show_artist") private var showArtist = true
    @AppStorage("aod_show_time_labels") private var showTime = true
    @AppStorage("aod_show_progress") private var showProgress = true
    @AppStorage("aod_show_controls") private var showControls = true
    @AppStorage("aod_fullscreen_mode") private var fullscreen = true
    @AppStorage("aod_auto_activation_seconds") private var autoTimeoutSecs = 0
    @AppStorage("aod_spotlight_intensity") private var spotlightInt = 0.75
    @AppStorage("aod_spotlight_pulse") private var spotlightPulse = true
    @AppStorage("aod_transition_duration") private var transitionDur = 700
    @AppStorage("aod_control_style") private var rawControlStyle = "ROUNDED"
    @AppStorage("aod_text_scale") private var textScale = 1.0
    @AppStorage("aod_show_clock") private var showClock = false
    @AppStorage("aod_clock_24h") private var clockFormat24h = true

    // runCatching valueOf getOrDefault(CLASSIC/ROUNDED/ROUNDED)
    private var currentStyle: OTS1AodStyle { OTS1AodStyle(rawValue: rawStyle) ?? .classic }
    private var currentShape: OTS1AodArtShape { OTS1AodArtShape(rawValue: rawShape) ?? .rounded }
    private var currentControlStyle: OTS1AodControlStyle { OTS1AodControlStyle(rawValue: rawControlStyle) ?? .rounded }
    // autoTimeoutIndex: 0->0, 15->1, 30->2, 60->3, 120->4, else 2 (quirk default index 2)
    private var autoTimeoutIndex: Int {
        switch autoTimeoutSecs { case 0: return 0; case 15: return 1; case 30: return 2; case 60: return 3; case 120: return 4; default: return 2 }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                OTS1AodOverviewCard(currentStyle: currentStyle, currentShape: currentShape,
                                    autoTimeoutSecs: autoTimeoutSecs,
                                    fullscreen: $fullscreen, showClock: $showClock)

                // R.string.aod_fullscreen_title "Full Screen"
                OTS1AodSettingsSection(title: "Full Screen") {
                    // R.drawable.fullscreen; R.string.aod_fullscreen_label "Immersive Mode";
                    // R.string.aod_fullscreen_description "Hides the system status bar, navigation, and clock"
                    OTS1AodSwitchRow(systemImage: "arrow.up.left.and.arrow.down.right",
                                     title: "Immersive Mode",
                                     description: "Hides the system status bar, navigation, and clock",
                                     isOn: $fullscreen)
                    Text("On iOS this hides the in-app chrome only; the system status bar and lock screen cannot be controlled.")
                        .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .padding(.horizontal, 16).padding(.bottom, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                // R.string.aod_auto_activation_title "Automatic Activation"
                OTS1AodSettingsSection(title: "Automatic Activation") {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            // R.string.aod_auto_activation_label "Inactivity Time" bodyLarge
                            Text("Inactivity Time").font(.poppins(16)).foregroundStyle(.white)
                            Spacer()
                            OTS1ExpressivePill(text: OTS1AodAutoTimeout.all[autoTimeoutIndex].label)
                        }
                        Spacer().frame(height: 10)
                        HStack {
                            // QUIRK: start label is a single space " " width 32dp.
                            Text(" ").font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant).frame(width: 32)
                            // SquigglySlider value index 0..4, snaps (v+0.5).toInt coerce 0..4,
                            // writes seconds. iOS Slider step 1 = same snap.
                            Slider(value: Binding(
                                get: { Double(autoTimeoutIndex) },
                                set: { v in
                                    let idx = min(max(Int(v + 0.5), 0), 4)
                                    autoTimeoutSecs = OTS1AodAutoTimeout.all[idx].seconds
                                }), in: 0...4, step: 1)
                                .tint(OTTheme.accent).padding(.horizontal, 8)
                            // R.string.aod_auto_2m_short = "2 minutes" (quirk: not abbreviated)
                            Text("2 minutes").font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        Spacer().frame(height: 4)
                        // R.string.aod_auto_activation_description
                        Text("Automatically activate AOD after the selected inactivity time")
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        Text("On iOS this applies while the app is in the foreground; iOS does not allow apps to wake the lock screen.")
                            .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant).padding(.top, 2)
                    }
                    .padding(.horizontal, 16)
                }

                // R.string.aod_style_title "AOD Style"; LazyRow height 176, padding h16, spaced 12
                OTS1AodSettingsSection(title: "AOD Style") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(OTS1AodStyle.allCases, id: \.rawValue) { style in
                                OTS1AodStyleCard(style: style, selected: style == currentStyle) {
                                    rawStyle = style.rawValue
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .frame(height: 176)
                    // Spotlight-only extras: AnimatedVisibility(style == SPOTLIGHT)
                    if currentStyle == .spotlight {
                        VStack(spacing: 8) {
                            // R.string.aod_spotlight_intensity_label "Spotlight intensity",
                            // valueLabel "<int%>%", range 0.15..1.0,
                            // R.string.aod_spotlight_intensity_low "Dim" / _high "Max"
                            OTS1AodSliderRow(label: "Spotlight intensity",
                                             valueLabel: "\(Int(spotlightInt * 100))%",
                                             value: $spotlightInt, range: 0.15...1.0,
                                             startLabel: "Dim", endLabel: "Max")
                            // R.drawable.timer; R.string.aod_spotlight_pulse_label "Pulse effect"
                            OTS1AodSwitchRow(systemImage: "timer", title: "Pulse effect", isOn: $spotlightPulse)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                // R.string.aod_shape_title "Artwork shape"; LazyVerticalGrid 4 cols,
                // padding 16x12, spacing 10/10, height 240 (8 shapes = 2 rows)
                OTS1AodSettingsSection(title: "Artwork shape") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(OTS1AodArtShape.allCases, id: \.rawValue) { shape in
                            OTS1AodShapeCard(artShape: shape, selected: shape == currentShape) {
                                rawShape = shape.rawValue
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(height: 240)
                }

                // R.string.aod_controls_title "Control buttons"
                OTS1AodSettingsSection(title: "Control buttons") {
                    VStack(alignment: .leading, spacing: 10) {
                        // R.string.aod_controls_style_label "Button style" bodyLarge
                        Text("Button style").font(.poppins(16)).foregroundStyle(.white)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(OTS1AodControlStyle.allCases, id: \.rawValue) { cs in
                                    OTS1ControlStyleChip(style: cs, selected: cs == currentControlStyle) {
                                        rawControlStyle = cs.rawValue
                                    }
                                }
                            }
                            .padding(.trailing, 4)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // R.string.aod_typography_title "Typography" (quirk: also contains art size)
                OTS1AodSettingsSection(title: "Typography") {
                    VStack(spacing: 12) {
                        // R.string.aod_art_size_label "Relative size", int%, 0.40..1.0, "40%"/"100%",
                        // R.string.aod_art_size_description "Fraction of screen width occupied by artwork"
                        OTS1AodSliderRow(label: "Relative size", valueLabel: "\(Int(artSize * 100))%",
                                         value: $artSize, range: 0.40...1.0,
                                         startLabel: "40%", endLabel: "100%",
                                         description: "Fraction of screen width occupied by artwork")
                        // R.string.aod_text_size_label "Text size", roundToInt%, 0.75..1.40, "75%"/"140%",
                        // R.string.aod_text_size_description "Global scale for title, artist and timers"
                        OTS1AodSliderRow(label: "Text size", valueLabel: "\(Int((textScale * 100).rounded()))%",
                                         value: $textScale, range: 0.75...1.40,
                                         startLabel: "75%", endLabel: "140%",
                                         description: "Global scale for title, artist and timers")
                    }
                    .padding(.horizontal, 16)
                }

                // R.string.aod_darkness_title "Background darkness"
                OTS1AodSettingsSection(title: "Background darkness") {
                    // R.string.aod_darkness_label "Darkness level", int%, 0..1, "0%"/"100%",
                    // R.string.aod_darkness_description "Overlay opacity for Ambient and Spotlight styles"
                    OTS1AodSliderRow(label: "Darkness level", valueLabel: "\(Int(darkness * 100))%",
                                     value: $darkness, range: 0...1,
                                     startLabel: "0%", endLabel: "100%",
                                     description: "Overlay opacity for Ambient and Spotlight styles")
                        .padding(.horizontal, 16)
                }

                // R.string.aod_transitions_title "Transitions"
                OTS1AodSettingsSection(title: "Transitions") {
                    // R.string.aod_transition_duration_label "Transition duration", "<ms>ms",
                    // 200..1500 roundToInt, R.string.aod_transition_duration_fast "Fast" /
                    // _slow "Slow", R.string.aod_transition_duration_description
                    // "Crossfade speed between tracks"
                    OTS1AodSliderRow(label: "Transition duration", valueLabel: "\(transitionDur)ms",
                                     value: Binding(get: { Double(transitionDur) },
                                                    set: { transitionDur = Int($0.rounded()) }),
                                     range: 200...1500, startLabel: "Fast", endLabel: "Slow",
                                     description: "Crossfade speed between tracks")
                        .padding(.horizontal, 16)
                }

                // R.string.aod_system_clock_title "System clock"
                OTS1AodSettingsSection(title: "System clock") {
                    // R.drawable.timer; R.string.aod_show_clock_label "Show clock";
                    // R.string.aod_show_clock_description "Shows the system time on AOD"
                    OTS1AodSwitchRow(systemImage: "timer", title: "Show clock",
                                     description: "Shows the system time on AOD", isOn: $showClock)
                    if showClock {
                        // R.string.aod_clock_format_24h_label "24-hour format";
                        // R.string.aod_clock_format_24h_description "Toggle between 24h and 12h AM/PM"
                        OTS1AodSwitchRow(systemImage: "timer", title: "24-hour format",
                                         description: "Toggle between 24h and 12h AM/PM", isOn: $clockFormat24h)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                // R.string.aod_visible_elements_title "Visible elements"
                OTS1AodSettingsSection(title: "Visible elements") {
                    // R.drawable.text_fields; R.string.aod_show_title "Show title"
                    OTS1AodSwitchRow(systemImage: "textformat", title: "Show title", isOn: $showTitle)
                    // R.drawable.artist; R.string.aod_show_artist "Show artist"
                    OTS1AodSwitchRow(systemImage: "person", title: "Show artist", isOn: $showArtist)
                    // R.drawable.timer; R.string.aod_show_time "Show time";
                    // R.string.aod_show_time_description "Position and duration labels"
                    OTS1AodSwitchRow(systemImage: "timer", title: "Show time",
                                     description: "Position and duration labels", isOn: $showTime)
                    // R.drawable.sliders; R.string.aod_show_progress "Show progress bar"
                    OTS1AodSwitchRow(systemImage: "slider.horizontal.3", title: "Show progress bar", isOn: $showProgress)
                    // R.drawable.queue_music; R.string.aod_show_controls "Show controls";
                    // R.string.aod_show_controls_description "Previous, Play/Pause, Next"
                    OTS1AodSwitchRow(systemImage: "music.note.list", title: "Show controls",
                                     description: "Previous, Play/Pause, Next", isOn: $showControls)
                }
            }
            .padding(.bottom, 24)
            .animation(.default, value: currentStyle)
            .animation(.default, value: showClock)
        }
        .background(OTTheme.background) // surfaceContainerLowest
        .navigationTitle("Always On Display") // R.string.aod_screen_title
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { onNavigateUp() } label: { Image(systemName: "arrow.left") } // R.drawable.arrow_back
                    .simultaneousGesture(LongPressGesture().onEnded { _ in onBackToMain() })
            }
        }
    }
}

// AodOverviewCard: Surface r32 surfaceContainerHigh tonal 6, margin h16; hero gradient
// primary 0.18 -> tertiary 0.12 -> surfaceContainerHigh; padding 20, spaced 18.
// Row spaced 16: 92dp r28 #070707 preview box (padding 12, clipped to current shape,
// AodStylePreview) + Column spaced 4: R.string.aod_screen_title headlineSmall SemiBold,
// style label titleMedium primary, R.string.aod_auto_activation_description bodySmall
// onSurfaceVariant (quirk: auto-activation text reused as overview subtitle).
// Pills row spaced 8: shape label, timeout label, R.string.aod_controls_title "Control buttons"
// (quirk: static pill). Connected ToggleButton pair (leading fullscreen primary-checked,
// trailing showClock tertiaryContainer-checked; unchecked surface 0.72), weight 1 each.
struct OTS1AodOverviewCard: View {
    let currentStyle: OTS1AodStyle
    let currentShape: OTS1AodArtShape
    let autoTimeoutSecs: Int
    @Binding var fullscreen: Bool
    @Binding var showClock: Bool
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 28).fill(Color(red: 7/255, green: 7/255, blue: 7/255))
                    OTS1AodStylePreview(style: currentStyle)
                        .padding(12)
                        .clipShape(OTS1AodShape(kind: currentShape))
                }
                .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Always On Display").font(.poppins(24, weight: .semibold)).foregroundStyle(.white)
                    Text(OTS1AodStyleLabel(currentStyle)).font(.poppins(16)).foregroundStyle(OTTheme.accent)
                    Text("Automatically activate AOD after the selected inactivity time")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                OTS1ExpressivePill(text: OTS1AodShapeLabel(currentShape))
                OTS1ExpressivePill(text: OTS1AodAutoTimeout.label(forSeconds: autoTimeoutSecs))
                OTS1ExpressivePill(text: "Control buttons") // R.string.aod_controls_title
                Spacer()
            }
            HStack(spacing: 2) { // ButtonGroupDefaults.ConnectedSpaceBetween
                OTS1AodHeroToggle(systemImage: "arrow.up.left.and.arrow.down.right",
                                  text: "Immersive Mode", // R.string.aod_fullscreen_label, R.drawable.fullscreen
                                  isOn: $fullscreen, checkedColor: OTTheme.accent, leading: true)
                OTS1AodHeroToggle(systemImage: "timer",
                                  text: "Show clock", // R.string.aod_show_clock_label, R.drawable.timer
                                  isOn: $showClock, checkedColor: OTTheme.primaryContainer, leading: false)
            }
        }
        .padding(20)
        .background(LinearGradient(colors: [OTTheme.accent.opacity(0.18), OTTheme.accent.opacity(0.12), OTTheme.surfaceContainerHigh],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .padding(.horizontal, 16)
    }
}

// AodHeroToggleLabel: Column padding 8x12 centered spaced 8, icon + labelLarge centered.
struct OTS1AodHeroToggle: View {
    let systemImage: String
    let text: String
    @Binding var isOn: Bool
    let checkedColor: Color
    let leading: Bool
    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                Text(text).font(.poppins(14, weight: .medium)).multilineTextAlignment(.center)
            }
            .foregroundStyle(isOn ? .white : .white)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8).padding(.vertical, 12)
            .background(isOn ? checkedColor : OTTheme.background.opacity(0.72))
            .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: leading ? 24 : 6, bottomLeadingRadius: leading ? 24 : 6,
                bottomTrailingRadius: leading ? 6 : 24, topTrailingRadius: leading ? 6 : 24))
        }
        .buttonStyle(.plain)
    }
}

// AodSettingsSection(title): Column padding h16 v6; title labelLarge primary SemiBold
// padding bottom 10 start 4; Surface r24 surfaceContainer, Column padding vertical 8;
// trailing Spacer 8 (inside the 24dp-spaced parent column — extra gap, quirk kept).
struct OTS1AodSettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.poppins(14, weight: .semibold)).foregroundStyle(OTTheme.accent)
                .padding(.bottom, 10).padding(.leading, 4)
            VStack(spacing: 0) { content }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 24))
            Spacer().frame(height: 8)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
    }
}

// AodSwitchRow(icon, title, description?, checked): Row clickable(no ripple) padding 16x12;
// 40dp r12 secondaryContainer icon box, icon 20dp onSecondaryContainer; 14dp;
// title bodyLarge, description bodySmall onSurfaceVariant; 8dp; Switch.
struct OTS1AodSwitchRow: View {
    let systemImage: String
    let title: String
    var description: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(OTTheme.primaryContainer).frame(width: 40, height: 40)
                Image(systemName: systemImage).font(.system(size: 20)).foregroundStyle(.white)
            }
            Spacer().frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.poppins(16)).foregroundStyle(.white)
                if let description {
                    Text(description).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            Spacer().frame(width: 8)
            Toggle("", isOn: $isOn).labelsHidden().tint(OTTheme.accent)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
    }
}

// AodSliderRow(label, valueLabel, value, range, startLabel, endLabel, description?):
// Row: label bodyLarge weight1 + ExpressivePill(valueLabel); description bodySmall
// onSurfaceVariant (2dp gap); 6dp; Row: startLabel labelSmall width 40, Slider weight1,
// endLabel labelSmall End width 40. NOTE: not a Column in Android — callers place it in
// Columns, so the three rows stack via the caller's arrangement.
struct OTS1AodSliderRow: View {
    let label: String
    let valueLabel: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let startLabel: String
    let endLabel: String
    var description: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(label).font(.poppins(16)).foregroundStyle(.white)
                Spacer()
                OTS1ExpressivePill(text: valueLabel)
            }
            if let description {
                Spacer().frame(height: 2)
                Text(description).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Spacer().frame(height: 6)
            HStack {
                Text(startLabel).font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(width: 40, alignment: .leading)
                Slider(value: $value, in: range).tint(OTTheme.accent)
                Text(endLabel).font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.trailing).frame(width: 40, alignment: .trailing)
            }
        }
    }
}

// ExpressivePill(text): r50 primaryContainer, padding 10x3, labelMedium SemiBold onPrimaryContainer.
struct OTS1ExpressivePill: View {
    let text: String
    var body: some View {
        Text(text).font(.poppins(12, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(OTTheme.primaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 50))
    }
}

// ControlStyleChip(style, selected): Column width 72, padding 12x10, r16 border
// selected primary 2dp / outlineVariant 1dp (animated 200ms), bg primaryContainer /
// surfaceVariant; 36dp preview: ROUNDED/ACCENT circle (selected primary / onSurface 0.18),
// SQUARE r10 same fills, MINIMAL_FLAT circle onSurface 0.06; R.drawable.play 18dp tint
// selected ? (MINIMAL_FLAT primary else onPrimary) : onSurface 0.55; 6dp; label labelSmall
// SemiBold-if-selected primary/onSurfaceVariant centered.
// Labels: R.string.aod_control_style_rounded "Rounded", _square "Square",
// _accent "Accent", _minimal_flat "Flat".
struct OTS1ControlStyleChip: View {
    let style: OTS1AodControlStyle
    let selected: Bool
    var onClick: () -> Void = {}
    private var label: String {
        switch style {
        case .rounded: return "Rounded"
        case .square: return "Square"
        case .accent: return "Accent"
        case .minimalFlat: return "Flat"
        }
    }
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 6) {
                ZStack {
                    Group {
                        if style == .square { RoundedRectangle(cornerRadius: 10).fill(previewFill) }
                        else { Circle().fill(previewFill) }
                    }
                    Image(systemName: "play.fill").font(.system(size: 18)).foregroundStyle(iconTint)
                }
                .frame(width: 36, height: 36)
                Text(label).font(.poppins(11, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .frame(width: 72)
            .background(selected ? OTTheme.primaryContainer : OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(selected ? OTTheme.accent : OTTheme.outline.opacity(0.5), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: selected)
    }
    private var previewFill: Color {
        if style == .minimalFlat { return Color.white.opacity(0.06) }
        return selected ? OTTheme.accent : Color.white.opacity(0.18)
    }
    private var iconTint: Color {
        if selected { return style == .minimalFlat ? OTTheme.accent : .white }
        return Color.white.opacity(0.55)
    }
}

// AodStyleCard(style, selected): Column width 120, scale selected 1.04 (spring), r20 border
// primary 2 / outlineVariant 1 (250ms), bg primaryContainer 0.25 / surfaceContainerHigh;
// preview Box height 106 top r18 #070707 + AodStylePreview; label labelMedium
// SemiBold-if-selected primary/onSurface centered; description labelSmall 9sp/11lh
// onSurfaceVariant centered; text padding 8x8.
// Descriptions: classic R.string.aod_style_classic_desc "Centered artwork",
// background _desc "Blurred background art", minimal "Only essentials",
// large "Fullscreen artwork", spotlight "Light halo effect".
struct OTS1AodStyleCard: View {
    let style: OTS1AodStyle
    let selected: Bool
    var onClick: () -> Void = {}
    private var description: String {
        switch style {
        case .classic: return "Centered artwork"
        case .background: return "Blurred background art"
        case .minimal: return "Only essentials"
        case .large: return "Fullscreen artwork"
        case .spotlight: return "Light halo effect"
        }
    }
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 0) {
                OTS1AodStylePreview(style: style)
                    .frame(maxWidth: .infinity).frame(height: 106)
                    .background(Color(red: 7/255, green: 7/255, blue: 7/255))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))
                VStack(spacing: 0) {
                    Text(OTS1AodStyleLabel(style))
                        .font(.poppins(12, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? OTTheme.accent : .white)
                        .multilineTextAlignment(.center)
                    Text(description).font(.poppins(9)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center).lineSpacing(2)
                }
                .padding(.horizontal, 8).padding(.vertical, 8)
            }
            .frame(width: 120)
            .background(selected ? OTTheme.primaryContainer.opacity(0.25) : OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20)
                .stroke(selected ? OTTheme.accent : OTTheme.outline.opacity(0.5), lineWidth: selected ? 2 : 1))
            .scaleEffect(selected ? 1.04 : 1.0)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: selected)
    }
}

// AodStylePreview(style): skeleton mock per style, exact sizes/alphas/colors from Android.
struct OTS1AodStylePreview: View {
    let style: OTS1AodStyle
    var body: some View {
        switch style {
        case .classic:
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [Color(red: 0x66/255, green: 0x50/255, blue: 0xA4/255).opacity(0.22), .clear],
                                                 center: .center, startRadius: 0, endRadius: 24))
                        .frame(width: 48, height: 48)
                    RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.18)).frame(width: 36, height: 36)
                }
                Spacer().frame(height: 7)
                bar(0.72, 4, 0.70); Spacer().frame(height: 3); bar(0.48, 3, 0.30)
                Spacer().frame(height: 8)
                ZStack(alignment: .leading) { bar(1.0, 1.5, 0.15); bar(0.55, 1.5, 0.80) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 12)
        case .background:
            ZStack {
                RadialGradient(colors: [Color(red: 0x6A/255, green: 0x4C/255, blue: 0x93/255).opacity(0.8),
                                        Color(red: 0x1A/255, green: 0x23/255, blue: 0x7E/255).opacity(0.5), .black],
                               center: .center, startRadius: 0, endRadius: 90)
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 32)
                    Spacer()
                    VStack(spacing: 0) {
                        bar(0.65, 3, 0.85); Spacer().frame(height: 3); bar(0.45, 2, 0.40)
                        Spacer().frame(height: 5)
                        HStack(spacing: 6) {
                            Circle().fill(Color.white.opacity(0.25)).frame(width: 8, height: 8)
                            Circle().fill(Color.white.opacity(0.90)).frame(width: 12, height: 12)
                            Circle().fill(Color.white.opacity(0.25)).frame(width: 8, height: 8)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16).padding(.bottom, 8).padding(.horizontal, 10)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                }
            }
        case .minimal:
            VStack(spacing: 0) {
                bar(0.5, 2, 0.30); Spacer().frame(height: 5)
                Rectangle().fill(Color.white.opacity(0.15)).frame(maxWidth: .infinity).frame(height: 0.5)
                    .padding(.horizontal, 8)
                Spacer().frame(height: 5)
                bar(0.78, 4, 0.75); Spacer().frame(height: 12)
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                    bar(0.40, 1, 0.65)
                }
                Spacer().frame(height: 10)
                HStack(spacing: 10) {
                    Circle().fill(Color.white.opacity(0.20)).frame(width: 7, height: 7)
                    Circle().fill(Color.white.opacity(0.80)).frame(width: 11, height: 11)
                    Circle().fill(Color.white.opacity(0.20)).frame(width: 7, height: 7)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 10)
        case .large:
            ZStack {
                VStack(spacing: 0) {
                    LinearGradient(colors: [Color(red: 0x8B/255, green: 0xC3/255, blue: 0x4A/255).opacity(0.6),
                                            Color(red: 0x38/255, green: 0x8E/255, blue: 0x3C/255).opacity(0.4),
                                            Color(red: 0x1B/255, green: 0x5E/255, blue: 0x20/255).opacity(0.2)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(maxHeight: .infinity)
                    Spacer().frame(height: 40) // fillMaxSize(0.62) art approx
                }
                LinearGradient(colors: [.clear, .black], startPoint: .center, endPoint: .bottom)
                VStack(spacing: 0) {
                    Spacer()
                    bar(0.65, 3, 0.85); Spacer().frame(height: 2); bar(0.45, 2, 0.35)
                    Spacer().frame(height: 5)
                    HStack(spacing: 6) {
                        Circle().fill(Color.white.opacity(0.20)).frame(width: 8, height: 8)
                        Circle().fill(Color.white.opacity(0.90)).frame(width: 12, height: 12)
                        Circle().fill(Color.white.opacity(0.20)).frame(width: 8, height: 8)
                    }
                }
                .padding(.bottom, 8).padding(.horizontal, 10)
            }
        case .spotlight:
            ZStack {
                // Canvas glows centered (w/2, h*0.40): outer violet/blue r 0.60*min,
                // inner white/violet r 0.30*min, ring #7C4DFF 0.40 stroke 1 r 0.34*min.
                GeometryReader { geo in
                    let m = min(geo.size.width, geo.size.height)
                    let c = CGPoint(x: geo.size.width / 2, y: geo.size.height * 0.40)
                    ZStack {
                        Circle().fill(RadialGradient(
                            colors: [Color(red: 0x7C/255, green: 0x4D/255, blue: 1).opacity(0.35),
                                     Color(red: 0x44/255, green: 0x8A/255, blue: 1).opacity(0.12), .clear],
                            center: .center, startRadius: 0, endRadius: m * 0.60))
                            .frame(width: m * 1.2, height: m * 1.2).position(c)
                        Circle().fill(RadialGradient(
                            colors: [Color.white.opacity(0.40),
                                     Color(red: 0x7C/255, green: 0x4D/255, blue: 1).opacity(0.55), .clear],
                            center: .center, startRadius: 0, endRadius: m * 0.30))
                            .frame(width: m * 0.6, height: m * 0.6).position(c)
                        Circle().stroke(Color(red: 0x7C/255, green: 0x4D/255, blue: 1).opacity(0.40), lineWidth: 1)
                            .frame(width: m * 0.68, height: m * 0.68).position(c)
                    }
                }
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.30)).frame(width: 24, height: 24)
                VStack(spacing: 0) {
                    Spacer()
                    bar(0.60, 3, 0.80); Spacer().frame(height: 2); bar(0.42, 2, 0.32)
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
        }
    }
    // Skeleton bar: fillMaxWidth(fraction), height, r = height/2-ish (2dp/1dp in Android), white alpha.
    private func bar(_ fraction: CGFloat, _ height: CGFloat, _ alpha: Double) -> some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: height >= 3 ? 2 : 1)
                    .fill(Color.white.opacity(alpha))
                    .frame(width: geo.size.width * fraction, height: height)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(height: height)
    }
}

// AodShapeCard(artShape, selected): Column spaced 6, scale selected 1.06, r14 border
// primary 2 / outlineVariant 1 (250ms), bg primaryContainer 0.30 / surfaceContainerHigh,
// padding 12x4; 54dp shape-clipped box (selected primary 0.20 / surfaceVariant) with inner
// 55% same-shape (selected primary 0.50 / onSurface 0.12); label labelSmall 10sp
// SemiBold-if-selected primary/onSurfaceVariant centered.
struct OTS1AodShapeCard: View {
    let artShape: OTS1AodArtShape
    let selected: Bool
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 6) {
                ZStack {
                    OTS1AodShape(kind: artShape)
                        .fill(selected ? OTTheme.accent.opacity(0.20) : OTTheme.surfaceContainerHigh)
                    OTS1AodShape(kind: artShape)
                        .fill(selected ? OTTheme.accent.opacity(0.50) : Color.white.opacity(0.12))
                        .frame(width: 54 * 0.55, height: 54 * 0.55)
                }
                .frame(width: 54, height: 54)
                Text(OTS1AodShapeLabel(artShape))
                    .font(.poppins(10, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            }
            .padding(.vertical, 12).padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .background(selected ? OTTheme.primaryContainer.opacity(0.30) : OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(selected ? OTTheme.accent : OTTheme.outline.opacity(0.5), lineWidth: selected ? 2 : 1))
            .scaleEffect(selected ? 1.06 : 1.0)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: selected)
    }
}

// SettingsA_part2.swift — line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Parent assembles: adds `import SwiftUI` (NO imports in this fragment, per task).
// Uses existing OTTheme (accent/background/surfaceContainer/surfaceContainerHigh/
// primaryContainer/onSurfaceVariant/outline) + Font.poppins from App/Theme.swift.
// Every type is OTS2-prefixed. All nav/VM/file/Spotify/Updater deps are injected
// closures/bindings with defaults. Pref keys are the EXACT Android DataStore keys
// (constants/PreferenceKeys.kt + AndroidAutoConstants.kt) with EXACT defaults;
// enum prefs store the Kotlin enum name verbatim (rememberEnumPreference).
// Resolved R.string values are inlined; the resource name is kept in a comment.
// LocalPlayerAwareWindowInsets -> bottom padding 168 (toolbar 72+12+mini 64+20).
// Back icon: tap = navigateUp, long-press = backToMain (IconButton onLongClick).

// MARK: - Shared OTS2 settings components (Preference.kt / PreferenceGroup replicas)

/// PreferenceGroupTitle replica.
struct OTS2GroupTitle: View {
    var title: String
    var body: some View {
        Text(title) // R.string.* (see call site)
            .font(.poppins(14, weight: .semibold))
            .foregroundStyle(OTTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 8)
    }
}

/// PreferenceGroup replica (rounded surfaceContainer card, rows + dividers inside).
struct OTS2PreferenceGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(OTTheme.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 16)
    }
}

/// PreferenceGroupDivider replica.
struct OTS2GroupDivider: View {
    var body: some View {
        Divider().overlay(OTTheme.outline.opacity(0.35)).padding(.leading, 64)
    }
}

struct OTS2RowIcon: View {
    var systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 20))
            .foregroundStyle(OTTheme.onSurfaceVariant)
            .frame(width: 32, alignment: .center)
    }
}

struct OTS2RowTexts: View {
    var title: String
    var description: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.poppins(16)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            if let description {
                Text(description).font(.poppins(13))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// SwitchPreference replica.
struct OTS2SwitchRow: View {
    var title: String
    var description: String? = nil
    var icon: String
    @Binding var isOn: Bool
    var isEnabled: Bool = true
    var body: some View {
        HStack(spacing: 16) {
            OTS2RowIcon(systemName: icon)
            OTS2RowTexts(title: title, description: description)
            Toggle("", isOn: $isOn).labelsHidden().tint(OTTheme.accent)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .opacity(isEnabled ? 1 : 0.45)
        .disabled(!isEnabled)
    }
}

/// PreferenceEntry replica (tap row, optional chevron).
struct OTS2EntryRow: View {
    var title: String
    var description: String? = nil
    var icon: String
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                OTS2RowIcon(systemName: icon)
                OTS2RowTexts(title: title, description: description)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct OTS2EnumOption: Identifiable, Hashable {
    var raw: String   // Kotlin enum name, stored verbatim
    var label: String // resolved R.string value (name in comment at call site)
    var id: String { raw }
}

/// EnumListPreference / ListPreference replica: row shows selected label,
/// tap opens a radio-list sheet (Android dialog) in the SAME option order.
struct OTS2EnumRow: View {
    var title: String
    var icon: String
    @Binding var selectedRaw: String
    var options: [OTS2EnumOption]
    var isEnabled: Bool = true
    /// Quirk support: Android valueText may ignore the value (liquid-glass dark mode).
    var displayOverride: String? = nil
    @State private var showSheet = false
    private var selectedLabel: String {
        displayOverride ?? options.first(where: { $0.raw == selectedRaw })?.label ?? selectedRaw
    }
    var body: some View {
        Button { showSheet = true } label: {
            HStack(spacing: 16) {
                OTS2RowIcon(systemName: icon)
                OTS2RowTexts(title: title, description: selectedLabel)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .disabled(!isEnabled)
        .sheet(isPresented: $showSheet) {
            NavigationStack {
                List(options) { option in
                    Button {
                        selectedRaw = option.raw
                        showSheet = false
                    } label: {
                        HStack {
                            Text(option.label).font(.poppins(16)).foregroundStyle(.white)
                            Spacer()
                            if option.raw == selectedRaw {
                                Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                            }
                        }
                    }
                    .listRowBackground(OTTheme.surfaceContainer)
                }
                .scrollContentBackground(.hidden)
                .background(OTTheme.background)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showSheet = false } // android.R.string.cancel
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// TopAppBar replica: back tap = navigateUp, long-press = backToMain.
struct OTS2TopBar: View {
    var title: String
    var large: Bool = false // LargeFlexibleTopAppBar (AndroidAutoSettings)
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.left") // R.drawable.arrow_back
                .font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .onTapGesture { onBack() }
                .onLongPressGesture { onBackToMain() }
            Text(title)
                .font(.poppins(large ? 28 : 20, weight: .semibold))
                .foregroundStyle(.white).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 8).padding(.vertical, large ? 12 : 4)
        .background(OTTheme.background)
    }
}

/// DefaultDialog float-slider replica (swipe sensitivity / lyrics size / spacing):
/// temp value, Reset sets resetValue WITHOUT committing, Cancel discards, OK commits.
struct OTS2FloatSliderDialog: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double? = nil
    var resetValue: Double
    var valueText: (Double) -> String
    @Environment(\.dismiss) private var dismiss
    @State private var temp: Double = 0
    var body: some View {
        VStack(spacing: 16) {
            Text(title).font(.poppins(20, weight: .semibold)).foregroundStyle(.white)
            Text(valueText(temp)).font(.poppins(16)).foregroundStyle(OTTheme.onSurfaceVariant)
            if let step {
                Slider(value: $temp, in: range, step: step).tint(OTTheme.accent)
            } else {
                Slider(value: $temp, in: range).tint(OTTheme.accent)
            }
            HStack {
                Button("Reset") { temp = resetValue } // R.string.reset
                    .font(.poppins(15)).foregroundStyle(OTTheme.accent)
                Spacer()
                Button("Cancel") { temp = value; dismiss() } // android.R.string.cancel
                    .font(.poppins(15)).foregroundStyle(OTTheme.onSurfaceVariant)
                Button("OK") { value = temp; dismiss() } // android.R.string.ok
                    .font(.poppins(15, weight: .semibold)).foregroundStyle(OTTheme.accent)
            }
        }
        .padding(24)
        .background(OTTheme.surfaceContainerHigh)
        .onAppear { temp = value }
        .presentationDetents([.height(280)])
    }
}

/// MarkdownText replica (inline markdown, whitespace preserved; plain fallback).
struct OTS2MarkdownText: View {
    var markdown: String
    var body: some View {
        Text(attributed).font(.poppins(14)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }
    private var attributed: AttributedString {
        (try? AttributedString(
            markdown: markdown,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
    }
}

// MARK: - AndroidAutoSettings.kt (630 lines)

/// AndroidAutoSettings(navController, scrollBehavior, context).
/// iOS: prefs map to the CarPlay library; CarPlay itself needs an Apple
/// entitlement (com.apple.developer.carplay-audio) — caption shown, prefs kept.
struct OTS2AndroidAutoSettingsView: View {
    var onBack: () -> Void = {}       // navController.navigateUp
    var onBackToMain: () -> Void = {} // navController.backToMain
    var onLaunchCarMode: () -> Void = {} // navigate(CarModeRoute)

    // rememberPreference(AndroidAutoConstants.*, default) — exact keys/defaults:
    @AppStorage("android_auto_enabled") private var androidAutoEnabled = true
    @AppStorage("android_auto_show_liked_songs") private var showLikedSongs = true
    @AppStorage("android_auto_show_downloaded") private var showDownloaded = true
    @AppStorage("android_auto_show_youtube_playlists") private var showYouTubePlaylists = true
    @AppStorage("android_auto_show_history") private var showHistory = true
    @AppStorage("android_auto_simplified_mode") private var simplifiedMode = false
    @AppStorage("android_auto_song_sort_type") private var songSortType = "CREATE_DATE" // SongSortType.CREATE_DATE
    @AppStorage("android_auto_album_sort_type") private var albumSortType = "CREATE_DATE" // AlbumSortType.CREATE_DATE
    @AppStorage("android_auto_artist_sort_type") private var artistSortType = "CREATE_DATE" // ArtistSortType.CREATE_DATE
    @AppStorage("android_auto_item_limit") private var itemLimit = 500
    @State private var showItemLimit = false
    @State private var hapticTick = 0

    var body: some View {
        VStack(spacing: 0) {
            // LargeFlexibleTopAppBar, R.string.android_auto
            OTS2TopBar(title: "Android Auto", large: true,
                       onBack: onBack, onBackToMain: onBackToMain)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    heroCard
                    // Hardcoded (no R.string) in Android:
                    Button(action: onLaunchCarMode) {
                        HStack(spacing: 8) {
                            Image(systemName: "car.fill") // R.drawable.directions_car
                                .font(.system(size: 20))
                            Text("Launch Car Auto Screen")
                                .font(.poppins(16, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(OTTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain).padding(.horizontal, 16)
                    Text("On iOS this is CarPlay: the preferences below apply to the CarPlay library, which requires Apple's CarPlay audio entitlement to appear in the car.")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .padding(.horizontal, 20)

                    // SettingsSectionHeader: description REUSES the playlists desc (quirk)
                    OTS2SectionHeader(title: "Library", // R.string.android_auto_library
                                      description: "Display your YouTube Music playlists in Android Auto", // R.string.android_auto_show_youtube_playlists_desc
                                      icon: "music.note.list") // R.drawable.playlist_play
                    OTS2PreferenceGroup {
                        OTS2SwitchRow(title: "Show History", // R.string.android_auto_show_history
                                      icon: "clock.arrow.circlepath", // R.drawable.history
                                      isOn: $showHistory)
                        OTS2GroupDivider()
                        OTS2SwitchRow(title: "Show Liked Songs", // R.string.android_auto_show_liked_songs
                                      icon: "heart.fill", // R.drawable.favorite
                                      isOn: $showLikedSongs)
                        OTS2GroupDivider()
                        OTS2SwitchRow(title: "Show Downloaded Songs", // R.string.android_auto_show_downloaded
                                      icon: "arrow.down.circle", // R.drawable.offline
                                      isOn: $showDownloaded)
                        OTS2GroupDivider()
                        OTS2SwitchRow(title: "Show YouTube Playlists", // R.string.android_auto_show_youtube_playlists
                                      description: "Display your YouTube Music playlists in Android Auto", // R.string.android_auto_show_youtube_playlists_desc
                                      icon: "music.note.list", // R.drawable.playlist_play
                                      isOn: $showYouTubePlaylists)
                    }

                    // description = R.string.sort_by_create_date (quirk)
                    OTS2SectionHeader(title: "Sorting", // R.string.android_auto_sorting
                                      description: "Date added", // R.string.sort_by_create_date
                                      icon: "list.bullet") // R.drawable.list
                    OTS2PreferenceGroup {
                        OTS2EnumRow(title: "Song Sort Order", // R.string.android_auto_song_sort
                                    icon: "music.note", // R.drawable.music_note
                                    selectedRaw: $songSortType,
                                    options: [ // SongSortType order
                                        .init(raw: "CREATE_DATE", label: "Date added"), // R.string.sort_by_create_date
                                        .init(raw: "NAME", label: "Name"), // R.string.sort_by_name
                                        .init(raw: "ARTIST", label: "Artist"), // R.string.sort_by_artist
                                        .init(raw: "PLAY_TIME", label: "Play time"), // R.string.sort_by_play_time
                                    ])
                        OTS2GroupDivider()
                        OTS2EnumRow(title: "Album Sort Order", // R.string.android_auto_album_sort
                                    icon: "opticaldisc", // R.drawable.album
                                    selectedRaw: $albumSortType,
                                    options: [ // AlbumSortType order
                                        .init(raw: "CREATE_DATE", label: "Date added"),
                                        .init(raw: "NAME", label: "Name"),
                                        .init(raw: "ARTIST", label: "Artist"),
                                        .init(raw: "YEAR", label: "Year"), // R.string.sort_by_year
                                        .init(raw: "SONG_COUNT", label: "Song count"), // R.string.sort_by_song_count
                                        .init(raw: "LENGTH", label: "Length"), // R.string.sort_by_length
                                        .init(raw: "PLAY_TIME", label: "Play time"),
                                    ])
                        OTS2GroupDivider()
                        OTS2EnumRow(title: "Artist Sort Order", // R.string.android_auto_artist_sort
                                    icon: "person.crop.circle", // R.drawable.artist
                                    selectedRaw: $artistSortType,
                                    options: [ // ArtistSortType order
                                        .init(raw: "CREATE_DATE", label: "Date added"),
                                        .init(raw: "NAME", label: "Name"),
                                        .init(raw: "SONG_COUNT", label: "Song count"),
                                        .init(raw: "PLAY_TIME", label: "Play time"),
                                    ])
                    }

                    OTS2SectionHeader(title: "Performance", // R.string.android_auto_performance
                                      description: "Maximum number of items to display in lists", // R.string.android_auto_item_limit_desc
                                      icon: "gauge.medium") // R.drawable.speed
                    OTS2PreferenceGroup {
                        // NumberPickerPreference(min 100, max 2000, valueText "$it items")
                        OTS2EntryRow(title: "Item Limit", // R.string.android_auto_item_limit
                                     description: "\(itemLimit) items",
                                     icon: "list.bullet") { showItemLimit = true }
                    }

                    tutorialCard
                }
                .padding(.bottom, 168) // Android 24 + player-aware insets
            }
        }
        .background(OTTheme.background)
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTick) // CONTEXT_CLICK
        .sheet(isPresented: $showItemLimit) {
            OTS2ItemLimitSheet(itemLimit: $itemLimit)
        }
    }

    /// AndroidAutoHeroCard
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Image(systemName: "car.fill") // R.drawable.android_auto
                    .font(.system(size: 26)).foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(OTTheme.primaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Enable Android Auto") // R.string.android_auto_enable
                        .font(.poppins(22, weight: .semibold)).foregroundStyle(.white)
                    Text("Allow OpenTune to appear in Android Auto") // R.string.android_auto_enable_desc
                        .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                // Quirk: simplified-mode chip is ALWAYS shown, even when off.
                Text("Simplified Mode") // R.string.android_auto_simplified_mode
                    .font(.poppins(13, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(OTTheme.primaryContainer).clipShape(Capsule())
                Text("\(itemLimit) items")
                    .font(.poppins(13, weight: .medium))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(OTTheme.background).clipShape(Capsule())
                Spacer()
            }
            // Connected ToggleButton pair (leading/trailing shapes)
            HStack(spacing: 2) {
                toggleButton(checked: androidAutoEnabled,
                             icon: androidAutoEnabled ? "checkmark" : "xmark", // R.drawable.check / close
                             text: "Enable Android Auto") { // R.string.android_auto_enable
                    hapticTick += 1; androidAutoEnabled.toggle()
                }
                toggleButton(checked: simplifiedMode,
                             icon: "eye.slash", // R.drawable.visibility_off
                             text: "Simplified Mode") { // R.string.android_auto_simplified_mode
                    hapticTick += 1; simplifiedMode.toggle()
                }
            }
            Text("Simplify the Android Auto interface for safer driving") // R.string.android_auto_simplified_mode_desc
                .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
        }
        .padding(20)
        .background(
            LinearGradient(colors: [OTTheme.accent.opacity(0.20),
                                    OTTheme.accent.opacity(0.08),
                                    OTTheme.surfaceContainerHigh],
                           startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .padding(.horizontal, 16)
    }

    private func toggleButton(checked: Bool, icon: String, text: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) { // ToggleButtonLabel
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 20))
                Text(text).font(.poppins(13, weight: .medium))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(checked ? .white : OTTheme.onSurfaceVariant)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8).padding(.vertical, 12)
            .background(checked ? OTTheme.accent : OTTheme.background.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    /// AndroidAutoTutorialCard (steps already numbered in strings AND badged: quirk)
    private var tutorialCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            OTS2SectionHeader(title: "How to activate OpenTune in Android Auto", // R.string.android_auto_tutorial_title
                              description: "Allow OpenTune to appear in Android Auto", // R.string.android_auto_enable_desc
                              icon: "info.circle") // R.drawable.info
            VStack(spacing: 14) {
                tutorialStep(1, "1. Open Android Auto app on your phone", "car.fill") // R.string.android_auto_tutorial_step1 / R.drawable.android_auto
                tutorialStep(2, "2. Scroll to the bottom and tap on the version number", "gearshape") // step2 / R.drawable.settings
                tutorialStep(3, "3. Tap repeatedly on \"Version information and permissions\" until you see \"You are now in developer mode\"", "chevron.left.forwardslash.chevron.right") // step3 / R.drawable.code
                tutorialStep(4, "4. Tap the 3 dots at the top and go to \"Developer settings\", then enable \"Unknown sources\"", "arrow.counterclockwise") // step4 / R.drawable.replay
                tutorialStep(5, "5. Restart Android Auto and OpenTune will appear in the media apps list", "checkmark") // step5 / R.drawable.check
            }
            .padding(20)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 16)
            Text("iOS note: there is no developer-mode/unknown-sources path for CarPlay; the app must ship with Apple's CarPlay entitlement.")
                .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                .padding(.horizontal, 20)
        }
    }

    private func tutorialStep(_ number: Int, _ text: String, _ icon: String) -> some View {
        HStack(spacing: 12) {
            Text("\(number)").font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(OTTheme.primaryContainer)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(OTTheme.accent)
                .frame(width: 40, height: 40)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Text(text).font(.poppins(14)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(OTTheme.background)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

/// SettingsSectionHeader (AndroidAutoSettings.kt private)
struct OTS2SectionHeader: View {
    var title: String
    var description: String
    var icon: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 20))
                .foregroundStyle(OTTheme.accent)
                .frame(width: 40, height: 40)
                .background(OTTheme.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(20, weight: .semibold)).foregroundStyle(.white)
                Text(description).font(.poppins(14))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
    }
}

/// NumberPickerPreference replica: 100...2000, "$it items".
struct OTS2ItemLimitSheet: View {
    @Binding var itemLimit: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 16) {
            Text("Item Limit").font(.poppins(20, weight: .semibold)).foregroundStyle(.white) // R.string.android_auto_item_limit
            Text("\(itemLimit) items").font(.poppins(16))
                .foregroundStyle(OTTheme.onSurfaceVariant)
            Slider(value: Binding(get: { Double(itemLimit) },
                                  set: { itemLimit = Int($0.rounded()) }),
                   in: 100...2000, step: 1).tint(OTTheme.accent)
            Stepper(value: $itemLimit, in: 100...2000) {
                Text("\(itemLimit) items").font(.poppins(15)).foregroundStyle(.white)
            }
            Button("OK") { dismiss() } // android.R.string.ok
                .font(.poppins(15, weight: .semibold)).foregroundStyle(OTTheme.accent)
        }
        .padding(24).background(OTTheme.surfaceContainerHigh)
        .presentationDetents([.height(300)])
    }
}

// MARK: - AppearanceSettings.kt (1134 lines)

/// AppearanceSettings(navController, scrollBehavior).
/// Flat row list (NO PreferenceGroup cards in Android) under group titles.
/// Android TopAppBar is emitted AFTER the Column; iOS pins it on top (title
/// R.string.appearance). Enum prefs store Kotlin names; see defaults inline.
struct OTS2AppearanceSettingsView: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onNavigate: (String) -> Void = { _ in } // navController.navigate(route)
    @Environment(\.colorScheme) private var colorScheme // isSystemInDarkTheme()

    // rememberPreference / rememberEnumPreference — exact keys + defaults:
    @AppStorage("dynamicTheme") private var dynamicTheme = true
    @AppStorage("randomThemeOnStartup") private var randomThemeOnStartup = false
    @AppStorage("darkMode") private var darkMode = "AUTO" // DarkMode.AUTO
    @AppStorage("enableLiquidGlass") private var enableLiquidGlass = false
    @AppStorage("playerDesignStyle") private var playerDesignStyle = "V4" // PlayerDesignStyle.V4
    @AppStorage("uiDesignStyle") private var uiDesignStyle = "DEFAULT" // UiDesignStyle.DEFAULT
    @AppStorage("useNewMiniPlayerDesign") private var useNewMiniPlayerDesign = true
    @AppStorage("useNewLibraryDesign") private var useNewLibraryDesign = false
    @AppStorage("hidePlayerThumbnail") private var hidePlayerThumbnail = false
    @AppStorage("canvasSource") private var canvasSource = "AUTO" // CanvasSource.AUTO
    @AppStorage("thumbnailCornerRadius") private var thumbnailCornerRadius: Double = 16 // 16f; selector owns it (below)
    @AppStorage("cropThumbnailToSquare") private var cropThumbnailToSquare = false
    @AppStorage("playerBackgroundStyle") private var playerBackground = "DEFAULT" // PlayerBackgroundStyle.DEFAULT
    @AppStorage("pureBlack") private var pureBlack = false
    @AppStorage("disableBlur") private var disableBlur = true
    @AppStorage("useSystemFont") private var useSystemFont = false
    @AppStorage("defaultOpenTab") private var defaultOpenTab = "HOME" // NavigationTab.HOME
    @AppStorage("player_buttons_style") private var playerButtonsStyle = "DEFAULT" // PlayerButtonsStyle.DEFAULT (snake_case key quirk)
    @AppStorage("lyricsTextPosition") private var lyricsPosition = "LEFT" // LyricsPosition.LEFT
    @AppStorage("lyricsAnimationStyle") private var lyricsAnimation = "APPLE" // LyricsAnimationStyle.APPLE
    @AppStorage("lyricsFont") private var lyricsFont = "DEFAULT" // LyricsFont.DEFAULT
    @AppStorage("lyricsClick") private var lyricsClick = true
    @AppStorage("lyricsScrollKey") private var lyricsScroll = true // key literally ends in "Key" (quirk)
    @AppStorage("lyricsTextSize") private var lyricsTextSize: Double = 26 // 26f
    @AppStorage("lyricsLineSpacing") private var lyricsLineSpacing: Double = 1.3 // 1.3f
    @AppStorage("useLyricsV2") private var useLyricsV2 = false
    @AppStorage("sliderStyle") private var sliderStyle = "Standard" // SliderStyle.Standard (capitalised names)
    @AppStorage("swipeThumbnail") private var swipeThumbnail = true
    @AppStorage("swipeSensitivity") private var swipeSensitivity: Double = 0.73 // 0.73f
    @AppStorage("gridItemSize") private var gridItemSize = "SMALL" // GridItemSize.SMALL (key GridItemsSizeKey)
    @AppStorage("slimNavBar") private var slimNav = false
    @AppStorage("SwipeToSong") private var swipeToSong = false // capitalised key (quirk)
    @AppStorage("show_liked_playlist") private var showLikedPlaylist = true
    @AppStorage("show_downloaded_playlist") private var showDownloadedPlaylist = true
    @AppStorage("show_top_playlist") private var showTopPlaylist = true
    @AppStorage("show_cached_playlist") private var showCachedPlaylist = true
    @AppStorage("show_local_playlist") private var showLocalPlaylist = true
    @AppStorage("showTagsInLibrary") private var showTagsInLibrary = true
    @AppStorage("showHomeCategoryChips") private var showHomeCategoryChips = true
    @AppStorage("player_fullscreen") private var playerFullscreen = false
    @AppStorage("enableHapticFeedback") private var hapticEnabled = true
    @AppStorage("chipSortType") private var defaultChip = "LIBRARY" // LibraryFilter.LIBRARY

    @State private var showSliderOptionDialog = false
    @State private var showSensitivityDialog = false
    @State private var showLyricsTextSizeDialog = false
    @State private var showLyricsLineSpacingDialog = false
    @State private var showRadiusSelector = false

    // useDarkTheme = darkMode==AUTO ? system : darkMode==ON
    private var useDarkTheme: Bool {
        darkMode == "AUTO" ? colorScheme == .dark : darkMode == "ON"
    }
    // Android: availableBackgroundStyles filters BLUR below SDK S but is then
    // UNUSED — EnumListPreference still offers every style incl. BLUR (quirk kept).

    var body: some View {
        VStack(spacing: 0) {
            OTS2TopBar(title: "Appearance", onBack: onBack, onBackToMain: onBackToMain) // R.string.appearance
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    themeSection
                    playerSection
                    lyricsSection
                    miscSection
                    autoPlaylistsSection
                }
                .padding(.bottom, 168)
            }
        }
        .background(OTTheme.background)
        .sheet(isPresented: $showSliderOptionDialog) { sliderStyleDialog }
        .sheet(isPresented: $showSensitivityDialog) {
            // Reset 0.73f; R.string.swipe_sensitivity / sensitivity_percentage "%1$d%%"
            OTS2FloatSliderDialog(title: "Mini player swipe sensitivity",
                                  value: $swipeSensitivity, range: 0...1,
                                  resetValue: 0.73,
                                  valueText: { "\(Int(($0 * 100).rounded()))%" })
        }
        .sheet(isPresented: $showLyricsTextSizeDialog) {
            // Reset is 24f although the pref default is 26f (quirk). 16..36, steps 19.
            OTS2FloatSliderDialog(title: "Lyrics text size", // R.string.lyrics_text_size
                                  value: $lyricsTextSize, range: 16...36, step: 1,
                                  resetValue: 24,
                                  valueText: { "\(Int($0.rounded())) sp" })
        }
        .sheet(isPresented: $showLyricsLineSpacingDialog) {
            // 1.0..2.0, steps 19 (=0.05); display "%.1fx" rounds (quirk).
            OTS2FloatSliderDialog(title: "Lyrics line spacing", // R.string.lyrics_line_spacing
                                  value: $lyricsLineSpacing, range: 1.0...2.0, step: 0.05,
                                  resetValue: 1.3,
                                  valueText: { String(format: "%.1fx", $0) })
        }
        .sheet(isPresented: $showRadiusSelector) {
            OTS2ThumbnailCornerRadiusSheet(radius: $thumbnailCornerRadius)
        }
    }

    // PreferenceGroupTitle(R.string.theme)
    private var themeSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Theme")
            OTS2SwitchRow(title: "Enable dynamic theme", // R.string.enable_dynamic_theme
                          icon: "paintpalette", isOn: $dynamicTheme) // R.drawable.palette
            OTS2SwitchRow(title: "Player fullscreen", // R.string.player_fullscreen
                          icon: "arrow.up.left.and.arrow.down.right", // R.drawable.fullscreen
                          isOn: $playerFullscreen)
            OTS2SwitchRow(title: "Haptic feedback", // R.string.haptic_feedback
                          icon: "waveform", isOn: $hapticEnabled) // R.drawable.haptic
            // AnimatedVisibility(!dynamicTheme || SDK < S); iOS has no SDK gate.
            if !dynamicTheme {
                OTS2SwitchRow(title: "Random theme on startup", // R.string.random_theme_on_startup
                              description: "Apply a random color palette every time the app starts", // R.string.random_theme_on_startup_desc
                              icon: "shuffle", isOn: $randomThemeOnStartup) // R.drawable.shuffle
                OTS2EntryRow(title: "Color Palette", // R.string.color_palette
                             description: "Choose your app theme colors", // R.string.customize_theme_colors
                             icon: "paintbrush") { // R.drawable.format_paint
                    onNavigate("settings/appearance/palette_picker")
                }
            }
            OTS2SwitchRow(title: "Liquid Frosted Glass", // R.string.frosted_glass_theme
                          description: "Experience next-generation translucent frosted glass aesthetics with real-time backdrop blur, light refraction, and sleek specular borders across the entire app.", // R.string.frosted_glass_theme_desc
                          icon: "paintpalette", // R.drawable.palette
                          isOn: Binding(get: { enableLiquidGlass },
                                        set: { newValue in
                                            enableLiquidGlass = newValue
                                            if newValue { darkMode = "ON" } // forces DarkMode.ON
                                        }))
            // Disabled + forced ON while liquid glass (selectedValue/valueText quirks)
            OTS2EnumRow(title: "Dark theme", // R.string.dark_theme
                        icon: "moon", // R.drawable.dark_mode
                        selectedRaw: $darkMode,
                        options: [ // DarkMode order ON, OFF, AUTO
                            .init(raw: "ON", label: "On"), // R.string.dark_theme_on
                            .init(raw: "OFF", label: "Off"), // R.string.dark_theme_off
                            .init(raw: "AUTO", label: "Follow system"), // R.string.dark_theme_follow_system
                        ],
                        isEnabled: !enableLiquidGlass,
                        displayOverride: enableLiquidGlass ? "On" : nil)
            // AnimatedVisibility(useDarkTheme); checked forced off under liquid glass
            if useDarkTheme {
                OTS2SwitchRow(title: "Pure black", // R.string.pure_black
                              icon: "circle.lefthalf.filled", // R.drawable.contrast
                              isOn: Binding(
                                get: { pureBlack && useDarkTheme && !enableLiquidGlass },
                                set: { newValue in
                                    if useDarkTheme && !enableLiquidGlass { pureBlack = newValue }
                                }),
                              isEnabled: useDarkTheme && !enableLiquidGlass)
            }
            OTS2SwitchRow(title: "Disable blur effects", // R.string.disable_blur
                          description: "Disable blur effects throughout the app", // R.string.disable_blur_desc
                          icon: "eye.slash", isOn: $disableBlur) // R.drawable.blur_off
            OTS2SwitchRow(title: "Use system font", // R.string.use_system_font
                          description: "Use the device font instead of the app font", // R.string.use_system_font_desc
                          icon: "textformat", isOn: $useSystemFont) // R.drawable.text_fields
        }
    }

    // PreferenceGroupTitle(R.string.player)
    private var playerSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Player")
            // Hardcoded English title + labels in Android (no R.string):
            OTS2EnumRow(title: "UI Visual Style", icon: "paintpalette",
                        selectedRaw: $uiDesignStyle,
                        options: [ // UiDesignStyle order
                            .init(raw: "DEFAULT", label: "Default (Material 3)"),
                            .init(raw: "LIQUID_GLASS", label: "Liquid Glass (Refractive Blur)"),
                            .init(raw: "HAIRLINE", label: "Hairline Minimal (1px Crisp)"),
                            .init(raw: "SPECTRAL", label: "Spectral Glow (Perceptual Aura)"),
                            .init(raw: "IMPECCABLE", label: "Impeccable Editorial"),
                            .init(raw: "BITCHORD", label: "BitChord (Apple Music)"),
                            .init(raw: "STUDIO", label: "Studio Label (Dashboard)"),
                        ])
            OTS2EnumRow(title: "Player Design & Aesthetic", // R.string.player_design_style
                        icon: "paintpalette",
                        selectedRaw: $playerDesignStyle,
                        options: [ // PlayerDesignStyle order
                            .init(raw: "V1", label: "Classic Studio"), // R.string.player_design_v1
                            .init(raw: "V2", label: "Modern Flow"), // v2
                            .init(raw: "V3", label: "Pure Minimal"), // v3
                            .init(raw: "V4", label: "Cinematic Immersion"), // v4
                            .init(raw: "V5", label: "Compact Essential"), // v5
                            .init(raw: "V6", label: "Expressive Dynamic"), // v6
                            .init(raw: "V7", label: "Immersive"), // v7
                            .init(raw: "V8", label: "Apple Music"), // R.string.Apple_Music
                            .init(raw: "SPOTIFY", label: "Spotify Aesthetic"), // R.string.player_design_spotify
                        ])
            OTS2SwitchRow(title: "New mini player design", // R.string.new_mini_player_design
                          icon: "rectangle.bottomthird.inset.filled", // R.drawable.nav_bar
                          isOn: $useNewMiniPlayerDesign)
            OTS2SwitchRow(title: "New library design", // R.string.new_library_design
                          description: "Enable the new library design (may be unstable)", // R.string.new_library_design_description
                          icon: "square.grid.2x2", isOn: $useNewLibraryDesign) // R.drawable.grid_view
            OTS2EnumRow(title: "Player Background & Atmosphere", // R.string.player_background_style
                        icon: "paintpalette", // R.drawable.gradient
                        selectedRaw: $playerBackground,
                        options: [ // PlayerBackgroundStyle order, BLUR included (see quirk above)
                            .init(raw: "DEFAULT", label: "Adaptive Theme"), // R.string.follow_theme
                            .init(raw: "GRADIENT", label: "Vibrant Gradient"), // R.string.gradient
                            .init(raw: "CUSTOM", label: "Custom"), // R.string.custom
                            .init(raw: "BLUR", label: "Atmospheric Blur"), // R.string.player_background_blur
                            .init(raw: "COLORING", label: "Artwork Chroma"), // R.string.coloring
                            .init(raw: "BLUR_GRADIENT", label: "Aurora Blur Gradient"), // R.string.blur_gradient
                            .init(raw: "GLOW", label: "Luminous Glow"), // R.string.glow
                            .init(raw: "GLOW_ANIMATED", label: "Dynamic Ambient Glow"), // R.string.glow_animated
                            .init(raw: "SPOTIFY", label: "Spotify Atmosphere"), // R.string.player_background_spotify
                        ])
            if playerBackground == "CUSTOM" {
                OTS2EntryRow(title: "Customized background", // R.string.customized_background
                             icon: "photo") { onNavigate("customize_background") } // R.drawable.image
            }
            OTS2SwitchRow(title: "Hide Player Thumbnail", // R.string.hide_player_thumbnail
                          description: "Replace album artwork with app logo in player", // R.string.hide_player_thumbnail_desc
                          icon: "eye.slash", isOn: $hidePlayerThumbnail) // R.drawable.hide_image
            // ListPreference(values = CanvasSource.entries: AUTO, APPLE_MUSIC, TIDAL, CUSTOM)
            OTS2EnumRow(title: "Canvas source", // R.string.canvas_source
                        icon: "livephoto", // R.drawable.motion_photos_on
                        selectedRaw: $canvasSource,
                        options: [
                            .init(raw: "AUTO", label: "Auto"), // R.string.canvas_source_auto
                            .init(raw: "APPLE_MUSIC", label: "Apple Music"), // R.string.canvas_source_apple_music
                            .init(raw: "TIDAL", label: "Tidal"), // R.string.canvas_source_tidal
                            .init(raw: "CUSTOM", label: "Custom by OpenTune"), // R.string.canvas_source_custom
                        ])
            // ThumbnailCornerRadiusSelectorButton(padding 16); onRadiusSelected only
            // Timber-logs in Android — the selector itself writes the pref.
            Button { showRadiusSelector = true } label: {
                HStack(spacing: 16) {
                    OTS2RowIcon(systemName: "photo") // R.drawable.image
                    // R.string.custom_radius (Android passes the radius as an arg the
                    // string has no placeholder for — quirk; title shown verbatim)
                    OTS2RowTexts(title: "Customize thumbnail corner radius",
                                 description: "\(Int(thumbnailCornerRadius.rounded()))dp")
                    Image(systemName: "arrow.right") // R.drawable.arrow_forward
                        .foregroundStyle(OTTheme.accent)
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            OTS2SwitchRow(title: "Crop thumbnails to 1:1", // R.string.crop_thumbnail_to_square
                          description: "Display YouTube thumbnails in square format instead of 16:9", // R.string.crop_thumbnail_to_square_desc
                          icon: "photo", isOn: $cropThumbnailToSquare)
            OTS2EnumRow(title: "Player button colors", // R.string.player_buttons_style
                        icon: "paintpalette",
                        selectedRaw: $playerButtonsStyle,
                        options: [
                            .init(raw: "DEFAULT", label: "Default"), // R.string.default_style
                            .init(raw: "SECONDARY", label: "Secondary"), // R.string.secondary_color_style
                        ])
            OTS2EntryRow(title: "Player slider style", // R.string.player_slider_style
                         description: OTS2SliderStyleLabel.label(sliderStyle),
                         icon: "slider.horizontal.3") { showSliderOptionDialog = true } // R.drawable.sliders
            OTS2SwitchRow(title: "Enable swipe to change song", // R.string.enable_swipe_thumbnail
                          icon: "hand.draw", isOn: $swipeThumbnail) // R.drawable.swipe
            if swipeThumbnail { // AnimatedVisibility(swipeThumbnail)
                OTS2EntryRow(title: "Mini player swipe sensitivity", // R.string.swipe_sensitivity
                             description: "\(Int((swipeSensitivity * 100).rounded()))%", // R.string.sensitivity_percentage
                             icon: "slider.horizontal.3") { showSensitivityDialog = true } // R.drawable.tune
            }
        }
    }

    // PreferenceGroupTitle(R.string.lyrics)
    private var lyricsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Lyrics")
            OTS2SwitchRow(title: "Lyrics V2 (Experimental)", // R.string.lyrics_v2_title
                          description: "Use the new fluid word-synced lyrics engine", // R.string.lyrics_v2_desc
                          icon: "text.quote", isOn: $useLyricsV2) // R.drawable.lyrics
            OTS2EnumRow(title: "Lyrics text position", // R.string.lyrics_text_position
                        icon: "text.quote",
                        selectedRaw: $lyricsPosition,
                        options: [ // LyricsPosition order
                            .init(raw: "LEFT", label: "Left"), // R.string.left
                            .init(raw: "CENTER", label: "Center"), // R.string.center
                            .init(raw: "RIGHT", label: "Right"), // R.string.right
                        ])
            OTS2EnumRow(title: "Lyrics animation style", // R.string.lyrics_animation_style
                        icon: "wand.and.stars", // R.drawable.animation
                        selectedRaw: $lyricsAnimation,
                        options: [ // LyricsAnimationStyle order
                            .init(raw: "NONE", label: "None"), // R.string.none
                            .init(raw: "FADE", label: "Fade"), // R.string.fade
                            .init(raw: "GLOW", label: "Glow"), // R.string.glow
                            .init(raw: "SLIDE", label: "Slide"), // R.string.slide
                            .init(raw: "KARAOKE", label: "Karaoke"), // R.string.karaoke
                            .init(raw: "APPLE", label: "Apple Music"), // R.string.apple_music_style
                        ])
            // Hardcoded English in Android:
            OTS2EnumRow(title: "Lyrics Font", icon: "text.quote",
                        selectedRaw: $lyricsFont,
                        options: [ // LyricsFont order
                            .init(raw: "DEFAULT", label: "Default (SF Pro)"),
                            .init(raw: "SANS_SERIF", label: "Clean Sans-Serif"),
                            .init(raw: "SERIF", label: "Editorial Serif"),
                            .init(raw: "MONOSPACE", label: "Monospace"),
                            .init(raw: "CURSIVE", label: "Cursive"),
                        ])
            OTS2SwitchRow(title: "Change lyrics on click", // R.string.lyrics_click_change
                          icon: "text.quote", isOn: $lyricsClick)
            OTS2SwitchRow(title: "Auto scroll lyrics", // R.string.lyrics_auto_scroll
                          icon: "text.quote", isOn: $lyricsScroll)
            OTS2EntryRow(title: "Lyrics text size", // R.string.lyrics_text_size
                         description: "\(Int(lyricsTextSize.rounded())) sp",
                         icon: "textformat") { showLyricsTextSizeDialog = true } // R.drawable.text_fields
            OTS2EntryRow(title: "Lyrics line spacing", // R.string.lyrics_line_spacing
                         description: String(format: "%.1fx", lyricsLineSpacing),
                         icon: "textformat") { showLyricsLineSpacingDialog = true }
        }
    }

    // PreferenceGroupTitle(R.string.misc)
    private var miscSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Misc")
            OTS2EnumRow(title: "Default open tab", // R.string.default_open_tab
                        icon: "rectangle.bottomthird.inset.filled", // R.drawable.nav_bar
                        selectedRaw: $defaultOpenTab,
                        options: [ // NavigationTab order (no MOOD tab here: quirk)
                            .init(raw: "HOME", label: "Home"), // R.string.home
                            .init(raw: "SEARCH", label: "Search"), // R.string.search
                            .init(raw: "LIBRARY", label: "Library"), // R.string.filter_library
                        ])
            // ListPreference values order is LIBRARY, PLAYLISTS, SONGS, ALBUMS,
            // ARTISTS (NOT LibraryFilter enum order); SPOTIFY/ON_DEVICE labels
            // exist in valueText but are unreachable (quirk).
            OTS2EnumRow(title: "Change default library chip", // R.string.default_lib_chips
                        icon: "rectangle.on.rectangle", // R.drawable.tab
                        selectedRaw: $defaultChip,
                        options: [
                            .init(raw: "LIBRARY", label: "Library"), // R.string.filter_library
                            .init(raw: "PLAYLISTS", label: "Playlists"), // R.string.playlists
                            .init(raw: "SONGS", label: "Songs"), // R.string.songs
                            .init(raw: "ALBUMS", label: "Albums"), // R.string.albums
                            .init(raw: "ARTISTS", label: "Artists"), // R.string.artists
                        ])
            OTS2EntryRow(title: "Always On Display", // R.string.aod_screen_title
                         description: "Styles, shapes, and customization options", // R.string.always_on_display_description
                         icon: "moon") { // R.drawable.dark_mode
                onNavigate("settings/appearance/always_on_display")
            }
            OTS2EntryRow(title: "Widget Settings", // R.string.widget_settings
                         description: "Customize widget appearance", // R.string.widget_settings_desc
                         icon: "square.grid.2x2") { onNavigate("settings/widget") } // R.drawable.buttons
            OTS2SwitchRow(title: "Show home category chips", // R.string.show_home_category_chips
                          description: "Show category filter chips on the home screen", // R.string.show_home_category_chips_desc
                          icon: "house", isOn: $showHomeCategoryChips) // R.drawable.home_outlined
            OTS2SwitchRow(title: "Show tags in library", // R.string.show_tags_in_library
                          description: "Show tag filter chips in the library", // R.string.show_tags_in_library_desc
                          icon: "tag", isOn: $showTagsInLibrary) // R.drawable.filter_alt
            OTS2SwitchRow(title: "Swipe song to the left to add it to the queue or to the right to play it next", // R.string.swipe_song_to_add
                          icon: "hand.draw", isOn: $swipeToSong) // R.drawable.swipe
            OTS2SwitchRow(title: "Slim bottom navigation bar", // R.string.slim_navbar
                          icon: "rectangle.bottomthird.inset.filled", isOn: $slimNav)
            OTS2EnumRow(title: "Grid cell size", // R.string.grid_cell_size
                        icon: "square.grid.2x2", // R.drawable.grid_view
                        selectedRaw: $gridItemSize,
                        options: [ // GridItemSize order BIG, SMALL
                            .init(raw: "BIG", label: "Big"), // R.string.big
                            .init(raw: "SMALL", label: "Small"), // R.string.small
                        ])
        }
    }

    // PreferenceGroupTitle(R.string.auto_playlists)
    private var autoPlaylistsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Auto playlists")
            OTS2SwitchRow(title: "Show \"Liked\" playlist", // R.string.show_liked_playlist
                          icon: "heart.fill", isOn: $showLikedPlaylist) // R.drawable.favorite
            OTS2SwitchRow(title: "Show \"Downloaded\" playlist", // R.string.show_downloaded_playlist
                          icon: "arrow.down.circle", isOn: $showDownloadedPlaylist) // R.drawable.offline
            OTS2SwitchRow(title: "Show \"Top\" playlist", // R.string.show_top_playlist
                          icon: "chart.line.uptrend.xyaxis", isOn: $showTopPlaylist) // R.drawable.trending_up
            OTS2SwitchRow(title: "Show \"Cached\" playlist", // R.string.show_cached_playlist
                          icon: "arrow.triangle.2.circlepath", isOn: $showCachedPlaylist) // R.drawable.cached
            // Title reuses R.string.filter_on_device (quirk), pref show_local_playlist
            OTS2SwitchRow(title: "On device",
                          icon: "folder", isOn: $showLocalPlaylist) // R.drawable.folder
        }
    }

    /// Slider-style DefaultDialog: styles chunked(3), tap selects AND dismisses,
    /// only a Cancel button (android.R.string.cancel).
    private var sliderStyleDialog: some View {
        let styles = ["Standard", "Wavy", "Thick", "Circular", "Simple"] // SliderStyle list order in dialog
        return VStack(spacing: 16) {
            ForEach(Array(stride(from: 0, to: styles.count, by: 3)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(styles[start..<min(start + 3, styles.count)], id: \.self) { style in
                        OTS2SliderStyleOptionCard(style: style, selected: sliderStyle == style) {
                            sliderStyle = style
                            showSliderOptionDialog = false
                        }
                    }
                    ForEach(0..<(3 - min(3, styles.count - start)), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
            Button("Cancel") { showSliderOptionDialog = false }
                .font(.poppins(15)).foregroundStyle(OTTheme.accent)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20).background(OTTheme.surfaceContainerHigh)
        .presentationDetents([.height(430)])
    }
}

/// sliderStyleLabel() (AppearanceSettings.kt private)
enum OTS2SliderStyleLabel {
    static func label(_ style: String) -> String {
        switch style {
        case "Wavy": return "Wavy" // R.string.slider_style_wavy
        case "Thick": return "Thick" // R.string.slider_style_thick
        case "Circular": return "Circular" // R.string.slider_style_circular
        case "Simple": return "Simple" // R.string.slider_style_simple
        default: return "Standard" // R.string.slider_style_standard
        }
    }
}

/// SliderStyleOptionCard: square card, interactive preview slider at 0.5,
/// accent border when selected. StyledPlaybackSlider approximated per style.
struct OTS2SliderStyleOptionCard: View {
    var style: String
    var selected: Bool
    var onClick: () -> Void = {}
    @State private var sliderValue: Double = 0.5
    var body: some View {
        VStack(spacing: 8) {
            preview.frame(maxHeight: .infinity)
            Text(OTS2SliderStyleLabel.label(style))
                .font(.poppins(13, weight: .medium)).foregroundStyle(.white)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(selected ? OTTheme.accent : OTTheme.outline, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { onClick() }
    }
    @ViewBuilder private var preview: some View {
        switch style {
        case "Circular":
            Gauge(value: sliderValue, in: 0...1) { EmptyView() }
                .gaugeStyle(.accessoryCircular).tint(OTTheme.accent)
        case "Thick":
            Slider(value: $sliderValue, in: 0...1).tint(OTTheme.accent)
                .scaleEffect(y: 2.2)
        case "Wavy":
            VStack(spacing: 2) {
                Slider(value: $sliderValue, in: 0...1).tint(OTTheme.accent)
                HStack(spacing: 3) {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule().fill(OTTheme.accent.opacity(0.7))
                            .frame(width: 4, height: i % 2 == 0 ? 8 : 4)
                    }
                }
            }
        case "Simple":
            ProgressView(value: sliderValue).tint(OTTheme.accent)
        default: // Standard
            Slider(value: $sliderValue, in: 0...1).tint(OTTheme.accent)
        }
    }
}

/// ThumbnailCornerRadiusModal replica (ui/component/ThumbnailCornerRadiusSelector.kt):
/// presets 0/8/16/24/32/40 chunked(3), Custom chip + digits-only field capped at
/// 45, slider 0..45, 160dp preview, Cancel / OK (check icon). Writes pref on OK.
struct OTS2ThumbnailCornerRadiusSheet: View {
    @Binding var radius: Double
    @Environment(\.dismiss) private var dismiss
    @State private var temp: Double = 16
    @State private var customValue: String = ""
    @State private var isCustomSelected = false
    private let presets: [Double] = [0, 8, 16, 24, 32, 40]
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: temp)
                        .fill(OTTheme.surfaceContainer)
                        .overlay(RoundedRectangle(cornerRadius: temp)
                            .stroke(OTTheme.outline.opacity(0.5), lineWidth: 1))
                    Image(systemName: "music.note") // R.drawable.ic_music_placeholder
                        .font(.system(size: 56)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(maxHeight: .infinity)
                    Text("\(Int(temp.rounded()))dp")
                        .font(.poppins(16, weight: .bold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(OTTheme.surfaceContainerHigh.opacity(0.7))
                }
                .frame(width: 160, height: 160)
                .clipShape(RoundedRectangle(cornerRadius: temp))
                // ChipsGrid chunked(3)
                ForEach(Array(stride(from: 0, to: presets.count, by: 3)), id: \.self) { start in
                    HStack(spacing: 8) {
                        ForEach(presets[start..<min(start + 3, presets.count)], id: \.self) { value in
                            chip(label: "\(Int(value))",
                                 selected: !isCustomSelected && temp == value) {
                                temp = value; isCustomSelected = false
                            }
                        }
                    }
                }
                HStack(spacing: 12) {
                    chip(label: "Custom", selected: isCustomSelected) { // R.string.custom
                        isCustomSelected = true
                        if customValue.isEmpty { customValue = "\(Int(temp.rounded()))" }
                    }
                    TextField("Custom value", text: $customValue) // R.string.custom_value
                        .keyboardType(.numberPad)
                        .font(.poppins(15)).foregroundStyle(.white)
                        .padding(12)
                        .background(OTTheme.surfaceContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .disabled(!isCustomSelected)
                        .onChange(of: customValue) { _, newValue in
                            let digits = newValue.filter(\.isNumber)
                            if digits != newValue { customValue = digits }
                            if let intValue = Int(digits) {
                                temp = Double(min(intValue, 45))
                                isCustomSelected = true
                            }
                        }
                    Text("dp").font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Adjust corner radius") // R.string.adjust_radius
                        .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                    HStack {
                        Text("0").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        Slider(value: $temp, in: 0...45).tint(OTTheme.accent)
                            .onChange(of: temp) { _, newValue in
                                customValue = "\(Int(newValue.rounded()))"
                                isCustomSelected = !presets.contains(newValue)
                            }
                        Text("45").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    Text("Corner radius: \(Int(temp.rounded()))") // R.string.corner_radius
                        .font(.poppins(14)).foregroundStyle(OTTheme.accent)
                        .frame(maxWidth: .infinity)
                }
                Divider().overlay(OTTheme.outline.opacity(0.35))
                HStack(spacing: 16) {
                    Spacer()
                    Button("Cancel") { dismiss() } // R.string.cancel_button
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(minHeight: 48)
                    Button {
                        radius = temp // onThumbnailCornerRadiusChange + log callback
                        dismiss()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark") // R.drawable.check
                                .font(.system(size: 18))
                            Text("OK") // R.string.ok_button
                                .font(.poppins(14, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).frame(minHeight: 48)
                        .background(OTTheme.accent)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .background(OTTheme.background)
        .onAppear {
            temp = radius
            isCustomSelected = !presets.contains(radius)
            if isCustomSelected { customValue = "\(Int(radius.rounded()))" }
        }
        .presentationDetents([.large])
    }
    private func chip(label: String, selected: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.poppins(14))
                .foregroundStyle(selected ? .white : OTTheme.onSurfaceVariant)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(selected ? OTTheme.primaryContainer : OTTheme.surfaceContainer)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(OTTheme.outline.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// Enums declared at the end of AppearanceSettings.kt (raw = Kotlin name):
enum OTS2DarkMode: String, CaseIterable { case on = "ON", off = "OFF", auto = "AUTO" }
enum OTS2NavigationTab: String, CaseIterable { case home = "HOME", search = "SEARCH", library = "LIBRARY" }
enum OTS2LyricsPosition: String, CaseIterable { case left = "LEFT", center = "CENTER", right = "RIGHT" }
enum OTS2PlayerTextAlignment: String, CaseIterable { case sided = "SIDED", center = "CENTER" } // unused in this screen

// MARK: - BackupAndRestore.kt (1442 lines)

/// viewmodels/FilebinUploader.kt CloudUploadState
struct OTS2CloudUploadState: Equatable {
    var isEnabled = false
    var isUploading = false
    var lastUploadUrl: String? = nil
    var lastError: String? = nil
    var uploadProgress = 0
}

/// spotify/SpotifyAccountViewModel.kt SpotifyAccountUiState
struct OTS2SpotifyAccountState: Equatable {
    var isAuthenticated = false
    var accountName = ""
    var accountAvatarUrl: String? = nil
    var playlistCount = 0
    var isLoading = false
    var errorMessage: String? = nil
}

/// BackupRestoreViewModel.backupRestoreProgress (BackupRestoreProgressUi)
struct OTS2BackupRestoreProgress: Equatable {
    var percent: Int
    var title: String? = nil
    var step: String = ""
    var indeterminate = false
}

/// db.entities.Song flattened for the import dialog (id/title/artist).
struct OTS2ImportedSong: Identifiable, Hashable {
    var id: String
    var title: String
    var artist: String = ""
}

/// FileDocument for CreateDocument("application/octet-stream") backup export.
struct OTS2BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// BackupAndRestore(navController, scrollBehavior, viewModel, spotifyAccountViewModel).
/// File pickers -> .fileExporter/.fileImporter (iOS equivalents of CreateDocument/
/// OpenDocument). Spotify login WebView -> injected content (parent supplies a
/// WKWebView capturing sp_dc/sp_key cookies; no WebKit import in this fragment).
struct OTS2BackupAndRestoreView: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    // BackupRestoreViewModel deps:
    var onMakeBackupData: () -> Data = { Data() } // viewModel.backup(context, uri)
    var onBackupExported: (URL) -> Void = { _ in }
    var onRestore: (URL) -> Void = { _ in } // viewModel.restore(context, uri)
    var onImportCsv: (URL) async -> [OTS2ImportedSong] = { _ in [] } // importPlaylistFromCsv
    var onImportM3u: (URL) async -> [OTS2ImportedSong] = { _ in [] } // loadM3UOnline
    var onUploadExistingBackupToCloud: (URL) -> Void = { _ in }
    var onCloudBackupEnabledChange: (Bool) -> Void = { _ in } // setCloudBackupEnabled
    var backupRestoreProgress: OTS2BackupRestoreProgress? = nil
    // AddToPlaylistDialogOnline confirm (allowSyncing = false):
    var onAddImportedSongs: (_ title: String, _ songs: [OTS2ImportedSong],
                             _ onProgressStart: @escaping (Bool) -> Void,
                             _ onPercentageChange: @escaping (Int) -> Void,
                             _ onStatusChange: @escaping (String) -> Void) -> Void =
        { _, _, _, _, _ in }
    // SpotifyAccountViewModel deps:
    var spotifyState = OTS2SpotifyAccountState()
    var onSpotifyReloadPlaylists: () -> Void = {}
    var onSpotifyLogout: () -> Void = {}
    var onSpotifyDismissError: () -> Void = {}
    var onSpotifyCookiesCaptured: (_ spDc: String, _ spKey: String) -> Void = { _, _ in }
    var spotifyLoginContent: () -> AnyView = {
        AnyView(Text("Spotify login needs a WKWebView (parent-supplied) that captures the sp_dc / sp_key cookies from open.spotify.com / accounts.spotify.com.")
            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant))
    }
    var cloudState = OTS2CloudUploadState() // viewModel.cloudUploadState (parent re-renders on change)

    @AppStorage("show_spotify_playlists") private var showSpotifyPlaylists = false // ShowSpotifyPlaylistsKey, default false
    @AppStorage("cloud_backup_enabled") private var cloudBackupEnabled = false // CLOUD_BACKUP_ENABLED_KEY (BackupRestoreViewModel)
    @State private var cloudEnabledOverride: Bool? = nil
    private var cloudEnabled: Bool { cloudEnabledOverride ?? cloudBackupEnabled }
    @State private var importedTitle = "" // never assigned in Android (quirk)
    @State private var importedSongs: [OTS2ImportedSong] = []
    @State private var showChoosePlaylistDialogOnline = false
    @State private var isProgressStarted = false
    @State private var progressStatus = ""
    @State private var progressPercentage = 0
    @State private var showSpotifyLogin = false
    @State private var showBackupExporter = false
    @State private var backupDocument = OTS2BackupDocument()
    @State private var backupFilename = "OpenTune PC.backup"
    @State private var showRestoreImporter = false
    @State private var showCsvImporter = false
    @State private var showM3uImporter = false
    @State private var copiedToast = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                OTS2TopBar(title: "Backup and restore", // R.string.backup_restore
                           onBack: onBack, onBackToMain: onBackToMain)
                ScrollView {
                    VStack(spacing: 16) {
                        backupRestoreCard
                        cloudBackupCard
                        importPlaylistGroup
                        spotifyCard
                    }
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 168)
                }
            }
            // LoadingScreen(isVisible = progress != nil || isProgressStarted, ...)
            if backupRestoreProgress != nil || isProgressStarted {
                OTS2LoadingOverlay(
                    percent: backupRestoreProgress?.percent ?? progressPercentage,
                    title: backupRestoreProgress?.title,
                    stepText: backupRestoreProgress?.step ?? progressStatus,
                    indeterminate: backupRestoreProgress?.indeterminate ?? false)
            }
            if copiedToast { // Toast R.string.link_copied
                Text("Link copied to clipboard")
                    .font(.poppins(13)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 180)
            }
        }
        .background(OTTheme.background)
        .onAppear {
            // LaunchedEffect(Unit): loadCloudBackupEnabled then set it back (quirk)
            onCloudBackupEnabledChange(cloudBackupEnabled)
        }
        .onChange(of: spotifyState.isAuthenticated) { _, authenticated in
            if authenticated { showSpotifyLogin = false } // auto-close login sheet
        }
        // 99%-stuck quirk: after 10s at 99, progress auto-dismisses/resets.
        .task(id: "\(isProgressStarted)-\(progressPercentage)") {
            if isProgressStarted && progressPercentage == 99 {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                if progressPercentage == 99 {
                    isProgressStarted = false
                    progressPercentage = 0
                }
            }
        }
        .fileExporter(isPresented: $showBackupExporter, document: backupDocument,
                      contentType: .data, defaultFilename: backupFilename) { result in
            if case .success(let url) = result {
                onBackupExported(url)
                if cloudEnabled { // upload after backup, delay(2000)
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        onUploadExistingBackupToCloud(url)
                    }
                }
            }
        }
        .fileImporter(isPresented: $showRestoreImporter, allowedContentTypes: [.data]) { result in
            if case .success(let url) = result { onRestore(url) }
        }
        // CSV_MIME_TYPES (text/csv, x-csv, comma-separated, vnd.ms-excel,
        // text/plain, text/*, octet-stream) -> csv/plainText/data:
        .fileImporter(isPresented: $showCsvImporter,
                      allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            if case .success(let url) = result {
                Task {
                    let songs = await onImportCsv(url)
                    importedSongs = songs
                    if !importedSongs.isEmpty { showChoosePlaylistDialogOnline = true }
                }
            }
        }
        // Android launches this with arrayOf("audio/*") despite it being m3u (quirk):
        .fileImporter(isPresented: $showM3uImporter,
                      allowedContentTypes: [.audio, UTType(filenameExtension: "m3u") ?? .data]) { result in
            if case .success(let url) = result {
                Task {
                    let songs = await onImportM3u(url)
                    importedSongs = songs
                    if !importedSongs.isEmpty { showChoosePlaylistDialogOnline = true }
                }
            }
        }
        .sheet(isPresented: $showChoosePlaylistDialogOnline) {
            OTS2AddToPlaylistOnlineSheet(
                title: $importedTitle, songs: importedSongs,
                onConfirm: { title in
                    showChoosePlaylistDialogOnline = false
                    onAddImportedSongs(title, importedSongs,
                                       { isProgressStarted = $0 },
                                       { progressPercentage = $0 },
                                       { progressStatus = $0 })
                },
                onDismiss: { showChoosePlaylistDialogOnline = false })
        }
        .sheet(isPresented: $showSpotifyLogin) {
            OTS2SpotifyLoginSheet(content: spotifyLoginContent,
                                  onDismiss: { showSpotifyLogin = false })
        }
    }

    // ── Backup / Restore card ──
    private var backupRestoreCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "tray.and.arrow.up") // R.drawable.backup
                    .font(.system(size: 26)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(OTTheme.primaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Backup and restore") // R.string.backup_restore
                        .font(.poppins(20)).foregroundStyle(.white)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            // AssistChips with empty onClick (quirk)
                            ForEach([".backup", ".m3u", ".csv"], id: \.self) { label in
                                Text(label).font(.poppins(13))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(OTTheme.surfaceContainerHigh)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
                Spacer()
            }
            HStack(spacing: 12) {
                // NewActionButton R.string.action_backup; filename
                // "${app_name}_yyyyMMddHHmmss.backup", app_name = "OpenTune PC"
                actionButton(icon: "tray.and.arrow.up", text: "Backup",
                             background: OTTheme.primaryContainer) {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyyMMddHHmmss"
                    backupFilename = "OpenTune PC_\(formatter.string(from: Date())).backup"
                    backupDocument = OTS2BackupDocument(data: onMakeBackupData())
                    showBackupExporter = true
                }
                actionButton(icon: "tray.and.arrow.down", // R.drawable.restore
                             text: "Restore", // R.string.action_restore
                             background: OTTheme.surfaceContainerHigh) {
                    showRestoreImporter = true // OpenDocument octet-stream
                }
            }
        }
        .padding(16).background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func actionButton(icon: String, text: String, background: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 20))
                Text(text).font(.poppins(15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    // ── Cloud Backup card ──
    private var cloudBackupCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "icloud.and.arrow.up") // R.drawable.cloud_upload
                    .font(.system(size: 26)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cloud Backup") // R.string.cloud_backup
                        .font(.poppins(20)).foregroundStyle(.white)
                    Text("Automatically upload your backups to Filebin") // R.string.cloud_backup_desc
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { cloudEnabled },
                    set: { enabled in
                        cloudEnabledOverride = enabled
                        cloudBackupEnabled = enabled
                        onCloudBackupEnabledChange(enabled)
                    })).labelsHidden().tint(OTTheme.accent)
            }
            if cloudState.isUploading {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: Double(cloudState.uploadProgress) / 100)
                        .tint(OTTheme.accent)
                    Text("Uploading to the cloud: \(cloudState.uploadProgress)%") // R.string.cloud_uploading
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            if !cloudState.isUploading, let url = cloudState.lastUploadUrl {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "link") // R.drawable.link
                            .font(.system(size: 16)).foregroundStyle(.white)
                        Text("Last link") // R.string.last_cloud_url
                            .font(.poppins(12, weight: .medium)).foregroundStyle(.white)
                    }
                    HStack(spacing: 8) {
                        Text(url).font(.poppins(12)).foregroundStyle(.white)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onTapGesture { copyLink(url) }
                        Button { copyLink(url) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc") // R.drawable.content_copy
                                    .font(.system(size: 16))
                                Text("Copy link") // R.string.copy_link
                                    .font(.poppins(13))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.white.opacity(0.1)).clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12).background(OTTheme.primaryContainer)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if let error = cloudState.lastError, !cloudState.isUploading {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle") // R.drawable.error
                        .font(.system(size: 18)).foregroundStyle(.white)
                    Text("Error: \(error)") // R.string.cloud_upload_error_detail
                        .font(.poppins(12)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12).background(Color.red.opacity(0.35)) // errorContainer
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16).background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func copyLink(_ url: String) {
        UIPasteboard.general.string = url
        copiedToast = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copiedToast = false
        }
    }

    // ── Import playlist (Material3SettingsGroup) ──
    private var importPlaylistGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS2GroupTitle(title: "Import playlist") // R.string.import_playlist
            OTS2PreferenceGroup {
                // Description is the literal MIME type (quirk)
                OTS2EntryRow(title: "Import a \"m3u\" playlists", // R.string.import_online
                             description: "audio/*",
                             icon: "music.note.list") { showM3uImporter = true } // R.drawable.playlist_add
                OTS2GroupDivider()
                OTS2EntryRow(title: "Import a \"csv\" playlists", // R.string.import_csv
                             description: "text/csv",
                             icon: "music.note.list") { showCsvImporter = true }
            }
        }
    }

    // ── Spotify Account card ──
    private var spotifyCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header (tertiaryContainer gradient in Android)
            HStack(spacing: 16) {
                Image(systemName: "music.note.circle.fill") // R.drawable.spotify_icon
                    .font(.system(size: 32)).foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(OTTheme.primaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Spotify account") // R.string.spotify_account
                        .font(.poppins(22, weight: .bold)).foregroundStyle(.white)
                    Text(spotifyState.isAuthenticated
                         ? (spotifyState.accountName.isEmpty
                            ? "Connected to Spotify" // R.string.spotify_connected
                            : spotifyState.accountName)
                         : "Spotify is not connected") // R.string.spotify_not_connected
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
                if spotifyState.isLoading {
                    ProgressView().tint(.white) // CircularWavyProgressIndicator 36dp
                        .frame(width: 36, height: 36)
                }
            }
            .padding(20)
            .background(LinearGradient(
                colors: [OTTheme.primaryContainer.opacity(0.7),
                         OTTheme.primaryContainer.opacity(0.3)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 24))

            if spotifyState.isAuthenticated {
                // Avatar + info (Cookie6Sided surface, 44dp circular icon inside)
                HStack(spacing: 14) {
                    OTS2SpotifyAccountIcon(avatarUrl: spotifyState.accountAvatarUrl)
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spotifyState.accountName.isEmpty
                             ? "Spotify account" : spotifyState.accountName)
                            .font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                        Text(spotifyState.playlistCount > 0
                             ? "\(spotifyState.playlistCount) playlists available" // R.string.spotify_available_count
                             : "No Spotify playlists found") // R.string.spotify_no_sources
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    Spacer()
                }
                .padding(16)
                .background(OTTheme.surfaceContainerHigh.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 20))

                // Show-playlist toggle
                HStack(spacing: 12) {
                    Image(systemName: "music.note.circle.fill")
                        .font(.system(size: 20)).foregroundStyle(OTTheme.accent)
                        .frame(width: 40, height: 40)
                        .background(OTTheme.accent.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("Show Playlist") // R.string.spotify_show_playlist
                        .font(.poppins(14, weight: .medium)).foregroundStyle(.white)
                    Spacer()
                    Toggle("", isOn: $showSpotifyPlaylists).labelsHidden()
                        .tint(OTTheme.accent).disabled(spotifyState.isLoading)
                }
                .padding(16)
                .background(OTTheme.primaryContainer.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 20))

                VStack(spacing: 10) {
                    OTS2SpotifyActionButton(
                        icon: "arrow.triangle.2.circlepath", // R.drawable.sync
                        label: "Reload Playlist", // R.string.spotify_reload_playlist
                        background: OTTheme.surfaceContainerHigh,
                        enabled: !spotifyState.isLoading,
                        isLoading: spotifyState.isLoading,
                        action: onSpotifyReloadPlaylists)
                    OTS2SpotifyActionButton(
                        icon: "rectangle.portrait.and.arrow.right", // R.drawable.logout
                        label: "Log out", // R.string.action_logout
                        background: Color.red.opacity(0.35), // errorContainer
                        enabled: !spotifyState.isLoading,
                        action: onSpotifyLogout)
                }
            } else {
                OTS2SpotifyActionButton(
                    icon: "music.note.circle.fill", // R.drawable.spotify_icon
                    label: "Connect Spotify", // R.string.spotify_connect
                    background: OTTheme.primaryContainer,
                    enabled: !spotifyState.isLoading,
                    action: { showSpotifyLogin = true })
            }

            if let error = spotifyState.errorMessage {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle") // R.drawable.error
                        .font(.system(size: 20)).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text(error).font(.poppins(12)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: onSpotifyDismissError) {
                        Image(systemName: "xmark") // R.drawable.close
                            .font(.system(size: 18)).foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(16).background(Color.red.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
        }
        .padding(24).background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .animation(.spring(response: 0.4, dampingFraction: 0.8),
                   value: spotifyState.isAuthenticated)
    }
}

/// SpotifyAccountIcon: 44dp (SpotifyAccountIconSize) circle, AsyncImage crop,
/// spotify_icon placeholder/error.
struct OTS2SpotifyAccountIcon: View {
    var avatarUrl: String? = nil
    var body: some View {
        ZStack {
            Circle().fill(OTTheme.primaryContainer)
            if let avatarUrl, !avatarUrl.isEmpty, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "music.note.circle.fill")
                        .font(.system(size: 24)).foregroundStyle(.white)
                }
            } else {
                Image(systemName: "music.note.circle.fill")
                    .font(.system(size: 24)).foregroundStyle(.white)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(Circle())
    }
}

/// SpotifyActionButton: 56dp, radius 20, spinner replaces icon while loading,
/// disabled container = background at 50% alpha.
struct OTS2SpotifyActionButton: View {
    var icon: String
    var label: String
    var background: Color
    var enabled: Bool = true
    var isLoading: Bool = false
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(.white).frame(width: 20, height: 20)
                } else {
                    Image(systemName: icon).font(.system(size: 20))
                }
                Text(label).font(.poppins(14, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(background.opacity(enabled ? 1 : 0.5))
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain).disabled(!enabled)
    }
}

/// SpotifyLoginSheet shell: full-height sheet, title + waiting text, injected
/// WKWebView content. Android details preserved as contract for the parent:
/// UA "Mozilla/5.0 (Linux; Android 10; K) ... Chrome/131.0.0.0 Mobile Safari/537.36",
/// JS/DOM storage/multi-window/zoom on, session reset then SpotifyAuth.LOGIN_URL,
/// cookie capture (sp_dc required, sp_key optional) on page start/finish and on
/// every navigation override, popup WebViews for window.open, back = web back ->
/// close popup -> dismiss, non-http(s)/js/data/blob URLs blocked with
/// intent browser_fallback_url handling, cookie origins open/accounts/spotify.com.
struct OTS2SpotifyLoginSheet: View {
    var content: () -> AnyView
    var onDismiss: () -> Void = {}
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spotify login") // R.string.spotify_login_title
                .font(.poppins(20, weight: .bold)).foregroundStyle(.white)
            Text("Waiting for Spotify login") // R.string.spotify_waiting_for_login
                .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .padding(.horizontal, 20).padding(.bottom, 20).padding(.top, 24)
        .background(OTTheme.background)
        .presentationDetents([.large])
    }
}

/// AddToPlaylistDialogOnline replica (allowSyncing=false): name field seeded
/// with importedTitle (always "" from this screen), imported song list, confirm
/// drives the progress callbacks. Exact dialog chrome lives in ui/menu.
struct OTS2AddToPlaylistOnlineSheet: View {
    @Binding var title: String
    var songs: [OTS2ImportedSong]
    var onConfirm: (String) -> Void = { _ in }
    var onDismiss: () -> Void = {}
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TextField("Playlist name", text: $title)
                    .font(.poppins(16)).foregroundStyle(.white)
                    .padding(12).background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                List(songs) { song in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.poppins(15)).foregroundStyle(.white)
                        if !song.artist.isEmpty {
                            Text(song.artist).font(.poppins(12))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                    }
                    .listRowBackground(OTTheme.surfaceContainer)
                }
                .scrollContentBackground(.hidden)
                Button { onConfirm(title) } label: {
                    Text("OK").font(.poppins(15, weight: .semibold)) // android.R.string.ok
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(OTTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
            .padding(16).background(OTTheme.background)
            .navigationTitle("Import playlist") // R.string.import_playlist
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss) // android.R.string.cancel
                }
            }
        }
        .presentationDetents([.large])
    }
}

/// LoadingScreen replica (ui/menu): percent, optional title, step text.
struct OTS2LoadingOverlay: View {
    var percent: Int
    var title: String? = nil
    var stepText: String = ""
    var indeterminate: Bool = false
    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 16) {
                if indeterminate {
                    ProgressView().tint(OTTheme.accent).scaleEffect(1.4)
                } else {
                    ProgressView(value: Double(percent) / 100).tint(OTTheme.accent)
                    Text("\(percent)%").font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white)
                }
                if let title {
                    Text(title).font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                }
                if !stepText.isEmpty {
                    Text(stepText).font(.poppins(13))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 40)
        }
    }
}

// MARK: - ChangelogScreen.kt (362 lines)

/// utils/Updater.kt ReleaseInfo
struct OTS2ReleaseInfo: Identifiable, Equatable {
    var tagName: String
    var name: String
    var body: String? = nil
    var publishedAt: String
    var htmlUrl: String = ""
    var id: String { tagName + publishedAt }
}

/// utils/Updater.kt NightlyInfo
struct OTS2NightlyInfo: Equatable {
    var versionName: String
    var apkUrl: String
    var changelog: String? = nil
    var publishedAt: String
}

/// ChangelogScreen(navController, scrollBehavior).
/// Channel read from pref "updateChannel" (UpdateChannelKey), default STABLE,
/// invalid value -> STABLE; there is NO channel picker on this screen.
/// STABLE: cache first (Updater.getCachedReleases), then getAllReleases(true).
/// NIGHTLY: getLatestReleaseInfo only, mapped to NightlyInfo(apkUrl="").
/// Errors surface only when there is nothing cached to show (quirk).
struct OTS2ChangelogScreenView: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var loadCachedReleases: () async -> [OTS2ReleaseInfo] = { [] }
    var loadAllReleases: (_ forceRefresh: Bool) async throws -> [OTS2ReleaseInfo] = { _ in [] }
    var loadLatestRelease: () async throws -> OTS2ReleaseInfo = {
        throw NSError(domain: "OTS2Changelog", code: 0,
                      userInfo: [NSLocalizedDescriptionKey: "Error loading nightly info"])
    }

    @AppStorage("updateChannel") private var updateChannelRaw = "STABLE" // UpdateChannel.STABLE
    @State private var releases: [OTS2ReleaseInfo] = []
    @State private var nightlyInfo: OTS2NightlyInfo? = nil
    @State private var isLoading = true
    @State private var error: String? = nil

    private var isNightly: Bool { updateChannelRaw == "NIGHTLY" } // else STABLE (incl. invalid)

    var body: some View {
        VStack(spacing: 0) {
            // Hardcoded "Nightly Changelog" vs R.string.changelog
            OTS2TopBar(title: isNightly ? "Nightly Changelog" : "Changelog",
                       onBack: onBack, onBackToMain: onBackToMain)
            content
        }
        .background(OTTheme.background)
        .task(id: updateChannelRaw) { await loadForChannel() } // LaunchedEffect(updateChannel)
    }

    @ViewBuilder private var content: some View {
        if isLoading {
            ProgressView().tint(OTTheme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error,
                  (!isNightly && releases.isEmpty) || (isNightly && nightlyInfo == nil) {
            VStack(spacing: 8) {
                Text("Error loading changelog: \(error)")
                    .font(.poppins(16)).foregroundStyle(.red) // colorScheme.error
                    .multilineTextAlignment(.center)
                Button("Retry") { // R.string.retry
                    isLoading = true
                    self.error = nil
                    Task { await loadContent() }
                }
                .font(.poppins(15, weight: .medium)).foregroundStyle(OTTheme.accent)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isNightly, let nightlyInfo {
            ScrollView {
                VStack(spacing: 12) {
                    Spacer().frame(height: 8)
                    OTS2NightlyChangelogCard(nightlyInfo: nightlyInfo)
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16).padding(.bottom, 168)
            }
        } else if !isNightly && releases.isEmpty {
            Text("No releases found") // R.string.no_releases
                .font(.poppins(16)).foregroundStyle(.white)
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    Spacer().frame(height: 8)
                    ForEach(releases) { release in
                        OTS2ReleaseCard(release: release)
                    }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 16).padding(.bottom, 168)
            }
        }
    }

    private func loadForChannel() async {
        isLoading = true
        error = nil
        if !isNightly {
            let cached = await loadCachedReleases()
            if !cached.isEmpty {
                releases = cached
                isLoading = false // cache shown while refresh still runs
            }
        }
        await loadContent()
    }

    private func loadContent() async {
        if isNightly {
            do {
                let releaseInfo = try await loadLatestRelease()
                nightlyInfo = OTS2NightlyInfo(
                    versionName: releaseInfo.tagName,
                    apkUrl: "",
                    changelog: releaseInfo.body,
                    publishedAt: releaseInfo.publishedAt)
                error = nil
            } catch {
                if nightlyInfo == nil {
                    self.error = error.localizedDescription.isEmpty
                        ? "Error loading nightly info" : error.localizedDescription
                }
            }
            isLoading = false
        } else {
            do {
                releases = try await loadAllReleases(true) // forceRefresh = true
                error = nil
                isLoading = false
            } catch {
                if releases.isEmpty {
                    self.error = error.localizedDescription.isEmpty
                        ? "Error loading releases" : error.localizedDescription
                }
                isLoading = false
            }
        }
    }
}

/// NightlyChangelogCard: date tried as dd-MM-yyyy first, then yyyy-MM-dd,
/// displayed "MMMM d, yyyy"; unparseable -> raw string.
struct OTS2NightlyChangelogCard: View {
    var nightlyInfo: OTS2NightlyInfo
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Nightly \(nightlyInfo.versionName)")
                    .font(.poppins(16, weight: .bold)).foregroundStyle(OTTheme.accent)
                Spacer()
                Text(formattedDate).font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            if let changelog = nightlyInfo.changelog,
               !changelog.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                OTS2MarkdownText(markdown: changelog)
            } else {
                Text("No changelog available for this nightly build.")
                    .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .padding(16)
        .background(OTTheme.surfaceContainer.opacity(0.3)) // surfaceVariant 30%
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
    private var formattedDate: String {
        OTS2ChangelogDate.format(nightlyInfo.publishedAt,
                                 inputFormats: ["dd-MM-yyyy", "yyyy-MM-dd"])
    }
}

/// ReleaseCard: title name.ifBlank { tagName }, date = publishedAt.substring(0,10)
/// parsed yyyy-MM-dd (Android crashes if shorter; iOS falls back to raw),
/// blank body renders nothing (unlike nightly card).
struct OTS2ReleaseCard: View {
    var release: OTS2ReleaseInfo
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(release.name.isEmpty ? release.tagName : release.name)
                    .font(.poppins(16, weight: .bold)).foregroundStyle(OTTheme.accent)
                Spacer()
                Text(formattedDate).font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            if let body = release.body,
               !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                OTS2MarkdownText(markdown: body)
            }
        }
        .padding(16)
        .background(OTTheme.surfaceContainer.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
    private var formattedDate: String {
        let prefix = String(release.publishedAt.prefix(10))
        return OTS2ChangelogDate.format(prefix, inputFormats: ["yyyy-MM-dd"],
                                        fallback: release.publishedAt)
    }
}

enum OTS2ChangelogDate {
    static func format(_ raw: String, inputFormats: [String],
                       fallback: String? = nil) -> String {
        for pattern in inputFormats {
            let parser = DateFormatter()
            parser.locale = Locale.current
            parser.dateFormat = pattern
            if let date = parser.date(from: raw) {
                let display = DateFormatter()
                display.locale = Locale.current
                display.dateFormat = "MMMM d, yyyy"
                return display.string(from: date)
            }
        }
        return fallback ?? raw
    }
}

// SettingsA_part3.swift — line-by-line port, NO imports (parent assembles:
// SwiftUI + Combine assumed). All types prefixed OTS3.
// Kotlin: ui/screens/settings/{ContentSettings,CustomizeBackground,DebugSettings,
//   DiscordExperimental,DiscordLoginScreen,DiscordPresenceManager}.kt
// Strings resolved from res/values/strings.xml + opentune_strings.xml; the
// R.string.* name is kept in a comment on every row. Preference keys/defaults
// are byte-identical to constants/PreferenceKeys.kt.
// iOS-impossible pieces are shown disabled with a caption, never dropped.

// MARK: - Shared OTS3 preference rows (ui/component/Preference.kt equivalents)

struct OTS3GroupTitle: View { // PreferenceGroupTitle
    var title: String
    var body: some View {
        Text(title).font(.poppins(14, weight: .semibold))
            .foregroundStyle(OTTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 8)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}

struct OTS3RowLabel: View {
    var title: String; var subtitle: String? = nil; var icon: String? = nil
    var body: some View {
        HStack(spacing: 16) {
            if let icon {
                Image(systemName: icon).font(.system(size: 22))
                    .foregroundStyle(OTTheme.onSurfaceVariant).frame(width: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(16)).foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle).font(.poppins(13))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
        }
    }
}

struct OTS3SwitchRow: View { // SwitchPreference
    var title: String; var description: String? = nil; var icon: String? = nil
    @Binding var isOn: Bool
    var onChange: ((Bool) -> Void)? = nil
    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { isOn = $0; onChange?($0) })) {
            OTS3RowLabel(title: title, subtitle: description, icon: icon)
        }
        .tint(OTTheme.accent).listRowBackground(OTTheme.surfaceContainer)
    }
}

struct OTS3EntryRow: View { // PreferenceEntry
    var title: String; var subtitle: String? = nil; var icon: String? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                OTS3RowLabel(title: title, subtitle: subtitle, icon: icon)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).listRowBackground(OTTheme.surfaceContainer)
    }
}

struct OTS3SettingsListRow: View { // ListPreference (dialog -> iOS Menu picker, same values/order)
    var title: String; var icon: String? = nil
    @Binding var selection: String
    var options: [(value: String, label: String)]
    var onSelect: ((String) -> Void)? = nil
    var body: some View {
        HStack {
            OTS3RowLabel(title: title, icon: icon)
            Spacer()
            Picker(title, selection: Binding(
                get: { selection },
                set: { selection = $0; onSelect?($0) })) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
            .pickerStyle(.menu).tint(OTTheme.accent).labelsHidden()
            .font(.poppins(14))
        }
        .listRowBackground(OTTheme.surfaceContainer)
    }
}

struct OTS3EditRow: View { // EditTextPreference (inline field; invalid input not committed)
    var title: String; var icon: String? = nil
    @Binding var value: String
    var isInputValid: (String) -> Bool = { _ in true }
    var onCommit: ((String) -> Void)? = nil
    @State private var draft: String = ""
    @State private var editing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            OTS3RowLabel(title: title, icon: icon)
            TextField(title, text: $draft)
                .font(.poppins(15)).foregroundStyle(.white)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .padding(10).background(OTTheme.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .onSubmit { commit() }
                .onChange(of: draft) { _, _ in editing = true }
            if editing && !isInputValid(draft) {
                Text("Invalid value").font(.poppins(12)).foregroundStyle(.red)
            }
        }
        .onAppear { draft = value }
        .onChange(of: value) { _, new in if !editing { draft = new } }
        .listRowBackground(OTTheme.surfaceContainer)
    }
    private func commit() {
        guard isInputValid(draft) else { return }
        value = draft; editing = false; onCommit?(draft)
    }
}

struct OTS3NumberRow: View { // NumberPickerPreference
    var title: String; var icon: String? = nil
    @Binding var value: Int
    var minValue: Int; var maxValue: Int
    var valueText: (Int) -> String = { "\($0)" }
    var body: some View {
        Stepper(value: $value, in: minValue...maxValue) {
            HStack {
                OTS3RowLabel(title: title, icon: icon)
                Spacer()
                Text(valueText(value)).font(.poppins(14))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .listRowBackground(OTTheme.surfaceContainer)
    }
}

struct OTS3DisabledRow: View { // iOS-impossible: shown, disabled, captioned
    var title: String; var caption: String; var icon: String? = nil
    var body: some View {
        OTS3RowLabel(title: title, subtitle: caption, icon: icon)
            .opacity(0.55).disabled(true)
            .listRowBackground(OTTheme.surfaceContainer)
    }
}

struct OTS3Screen<Content: View>: View {
    var title: String
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {} // Android long-press back -> backToMain()
    @ViewBuilder var content: () -> Content
    var body: some View {
        List { content() }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onNavigateUp) {
                        Image(systemName: "arrow.left").foregroundStyle(.white)
                    }
                    .simultaneousGesture(LongPressGesture().onEnded { _ in onBackToMain() })
                }
            }
    }
}

// MARK: - ContentSettings.kt

enum OTS3ContentConstants {
    static let systemDefault = "SYSTEM_DEFAULT" // SYSTEM_DEFAULT
    // LanguageCodeToName (PreferenceKeys.kt, order preserved)
    static let languageCodeToName: [(String, String)] = [
        ("en", "English (US)"), ("en-GB", "English (UK)"), ("ja", "日本語"),
        ("ko", "한국어"), ("vi", "Tiếng Việt"), ("zh", "中文"),
        ("zh-CN", "简体中文"), ("zh-TW", "繁體中文"), ("fr", "Français"),
        ("de", "Deutsch"), ("es", "Español"), ("pt", "Português"),
        ("pt-BR", "Português (Brasil)"), ("ru", "Русский"), ("it", "Italiano"),
        ("nl", "Nederlands"), ("pl", "Polski"), ("tr", "Türkçe"),
        ("ar", "العربية"), ("hi", "हिन्दी"), ("th", "ไทย"),
        ("id", "Bahasa Indonesia"), ("ms", "Bahasa Melayu"), ("uk", "Українська"),
        ("cs", "Čeština"), ("el", "Ελληνικά"), ("he", "עברית"),
        ("hu", "Magyar"), ("ro", "Română"), ("fi", "Suomi"), ("da", "Dansk"),
        ("no", "Norsk"), ("sv", "Svenska"), ("sk", "Slovenčina"),
        ("bg", "Български"), ("hr", "Hrvatski"), ("sr", "Срpsки"),
        ("lt", "Lietuvių"), ("lv", "Latviešu"), ("et", "Eesti"),
    ]
    // CountryCodeToName (PreferenceKeys.kt, order preserved)
    static let countryCodeToName: [(String, String)] = [
        ("JP", "Japan"), ("KR", "South Korea"), ("US", "United States"),
        ("GB", "United Kingdom"), ("CN", "China"), ("TW", "Taiwan"),
        ("HK", "Hong Kong"), ("FR", "France"), ("DE", "Germany"),
        ("ES", "Spain"), ("MX", "Mexico"), ("BR", "Brazil"), ("RU", "Russia"),
        ("IT", "Italy"), ("NL", "Netherlands"), ("PL", "Poland"),
        ("TR", "Turkey"), ("AU", "Australia"), ("CA", "Canada"),
        ("IN", "India"), ("ID", "Indonesia"), ("TH", "Thailand"),
        ("VN", "Vietnam"), ("PH", "Philippines"), ("MY", "Malaysia"),
        ("SG", "Singapore"), ("AR", "Argentina"), ("CL", "Chile"),
        ("CO", "Colombia"), ("PE", "Peru"), ("ZA", "South Africa"),
        ("EG", "Egypt"), ("SA", "Saudi Arabia"), ("AE", "United Arab Emirates"),
    ]
    // PreferredLyricsProvider + DefaultProviderOrder + displayName()
    static let defaultProviderOrder = ["LRCLIB", "KUGOU", "BETTER_LYRICS", "SIMPMUSIC"]
    static func providerDisplayName(_ name: String) -> String {
        switch name {
        case "LRCLIB": return "LrcLib"
        case "KUGOU": return "KuGou"
        case "BETTER_LYRICS": return "BetterLyrics"
        case "SIMPMUSIC": return "SimpMusic"
        default: return name
        }
    }
    static func languageDisplayName(_ code: String) -> String { // getLanguageDisplayName
        if code == systemDefault { return "System Default" }
        return languageCodeToName.first { $0.0 == code }?.1 ?? code
    }
}

struct OTS3ContentSettingsView: View {
    // Injected deps (Android: YouTube.locale / YouTube.streamBypassProxy /
    // Settings.ACTION_APP_LOCALE_SETTINGS / setAppLocale).
    var onContentLanguageResolved: (String) -> Void = { _ in } // hl
    var onContentCountryResolved: (String) -> Void = { _ in }  // gl
    var onStreamBypassProxyChange: (Bool) -> Void = { _ in }
    var onOpenSystemAppLanguageSettings: (() -> Void)? = nil // nil -> in-app selector (pre-Tiramisu branch)
    var onAppLanguageChange: (String) -> Void = { _ in }
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}

    @AppStorage("appLanguage") private var appLanguage = OTS3ContentConstants.systemDefault // AppLanguageKey
    // QUIRK preserved: defaults are "system", not SYSTEM_DEFAULT, so no option
    // is pre-selected until the user picks one.
    @AppStorage("contentLanguage") private var contentLanguage = "system" // ContentLanguageKey
    @AppStorage("contentCountry") private var contentCountry = "system"   // ContentCountryKey
    @AppStorage("hideExplicit") private var hideExplicit = false           // HideExplicitKey
    @AppStorage("hideVideo") private var hideVideo = false                 // HideVideoKey
    @AppStorage("proxyEnabled") private var proxyEnabled = false           // ProxyEnabledKey
    @AppStorage("proxyType") private var proxyType = "HTTP"                // ProxyTypeKey, Proxy.Type.HTTP
    @AppStorage("proxyUrl") private var proxyUrl = "host:port"             // ProxyUrlKey
    @AppStorage("streamBypassProxy") private var streamBypassProxy = false // StreamBypassProxyKey
    @AppStorage("enableKugou") private var enableKugou = true              // EnableKugouKey
    @AppStorage("enableLrclib") private var enableLrclib = true            // EnableLrcLibKey
    @AppStorage("enableBetterLyrics") private var enableBetterLyrics = true // EnableBetterLyricsKey
    @AppStorage("enableSimpMusicLyrics") private var enableSimpMusicLyrics = true // EnableSimpMusicLyricsKey
    @AppStorage("lyricsProvider") private var preferredProvider = "LRCLIB" // PreferredLyricsProviderKey
    @AppStorage("lyricsRomanizeJapanese") private var lyricsRomanizeJapanese = true // LyricsRomanizeJapaneseKey
    @AppStorage("lyricsRomanizeKorean") private var lyricsRomanizeKorean = true     // LyricsRomanizeKoreanKey
    @AppStorage("preload_queue_lyrics_enabled") private var preloadQueueLyricsEnabled = true // PreloadQueueLyricsEnabledKey
    @AppStorage("queue_lyrics_preload_count") private var queueLyricsPreloadCount = 1         // QueueLyricsPreloadCountKey
    @AppStorage("topSize") private var lengthTop = "50"                    // TopSize
    @AppStorage("discover") private var quickPicks = "QUICK_PICKS"         // QuickPicksKey, QuickPicks.QUICK_PICKS
    @AppStorage("JossRedMultimedia") private var jossRedEnabled = true     // JossRedMultimediaKey
    @AppStorage("lyrics_provider_order") private var providerOrder =
        OTS3ContentConstants.defaultProviderOrder.joined(separator: ",")   // ProviderOrderKey

    @State private var showLanguageSelector = false
    @State private var showProviderOrderDialog = false

    private var savedOrder: [String] { // remember(providerOrder) parse + append missing
        let parsed = providerOrder.split(separator: ",").map(String.init)
            .filter { OTS3ContentConstants.defaultProviderOrder.contains($0) }
        let missing = OTS3ContentConstants.defaultProviderOrder.filter { !parsed.contains($0) }
        let merged = parsed + missing
        return merged.isEmpty ? OTS3ContentConstants.defaultProviderOrder : merged
    }

    var body: some View {
        OTS3Screen(title: "Content", // R.string.content
                   onNavigateUp: onNavigateUp, onBackToMain: onBackToMain) {
            OTS3GroupTitle(title: "General") // R.string.general

            OTS3SettingsListRow(title: "Default content language", icon: "globe", // R.string.content_language, R.drawable.language
                        selection: $contentLanguage,
                        options: [(OTS3ContentConstants.systemDefault, "System default")] // R.string.system_default
                            + OTS3ContentConstants.languageCodeToName.map { ($0.0, $0.1) }) { newValue in
                // YouTube.locale = locale.copy(hl = ...) resolution, verbatim logic
                let locale = Locale.current
                let languageTag = locale.identifier.replacingOccurrences(of: "_", with: "-")
                    .replacingOccurrences(of: "-Hant", with: "")
                let codes = OTS3ContentConstants.languageCodeToName.map(\.0)
                let lang = locale.language.languageCode?.identifier ?? ""
                onContentLanguageResolved(
                    newValue != OTS3ContentConstants.systemDefault ? newValue
                    : codes.contains(lang) ? lang
                    : codes.contains(languageTag) ? languageTag : "en")
            }
            OTS3SettingsListRow(title: "Default content country", icon: "location", // R.string.content_country, R.drawable.location_on
                        selection: $contentCountry,
                        options: [(OTS3ContentConstants.systemDefault, "System default")] // R.string.system_default
                            + OTS3ContentConstants.countryCodeToName.map { ($0.0, $0.1) }) { newValue in
                let country = Locale.current.region?.identifier ?? ""
                let codes = OTS3ContentConstants.countryCodeToName.map(\.0)
                onContentCountryResolved(
                    newValue != OTS3ContentConstants.systemDefault ? newValue
                    : codes.contains(country) ? country : "US")
            }
            OTS3SwitchRow(title: "Hide explicit content", icon: "exclamationmark.square", // R.string.hide_explicit, R.drawable.explicit
                          isOn: $hideExplicit)
            OTS3SwitchRow(title: "Hide music videos", icon: "video.slash", // R.string.hide_video, R.drawable.slow_motion_video
                          isOn: $hideVideo)

            OTS3GroupTitle(title: "App language") // R.string.app_language
            // Android 13+: ACTION_APP_LOCALE_SETTINGS; older: in-app selector.
            // iOS: system per-app language if closure injected, else selector.
            OTS3EntryRow(title: "App language", // R.string.app_language
                         subtitle: OTS3ContentConstants.languageDisplayName(appLanguage),
                         icon: "character.bubble") { // R.drawable.translate / language
                if let onOpenSystemAppLanguageSettings { onOpenSystemAppLanguageSettings() }
                else { showLanguageSelector = true }
            }

            OTS3GroupTitle(title: "Proxy") // R.string.proxy
            OTS3SwitchRow(title: "Enable proxy", icon: "wifi", // R.string.enable_proxy, R.drawable.wifi_proxy
                          isOn: $proxyEnabled)
            if proxyEnabled {
                OTS3SettingsListRow(title: "Proxy type", selection: $proxyType, // R.string.proxy_type; Proxy.Type.HTTP/SOCKS, valueText = name
                            options: [("HTTP", "HTTP"), ("SOCKS", "SOCKS")])
                OTS3EditRow(title: "Proxy URL", value: $proxyUrl) // R.string.proxy_url
                OTS3SwitchRow(title: "Bypass proxy for streams", // R.string.stream_bypass_proxy
                              description: "Use your direct IP for stream playback to avoid IP mismatch", // R.string.stream_bypass_proxy_desc
                              icon: "wifi", isOn: $streamBypassProxy) { onStreamBypassProxyChange($0) }
            }

            OTS3GroupTitle(title: "Lyrics") // R.string.lyrics
            OTS3SwitchRow(title: "Enable LrcLib lyrics provider", icon: "text.quote", // R.string.enable_lrclib
                          isOn: $enableLrclib)
            OTS3SwitchRow(title: "Enable KuGou lyrics provider", icon: "text.quote", // R.string.enable_kugou
                          isOn: $enableKugou)
            OTS3SwitchRow(title: "Enable BetterLyrics", icon: "text.quote", // R.string.enable_betterlyrics
                          isOn: $enableBetterLyrics)
            OTS3SwitchRow(title: "Enable SimpMusic lyrics", icon: "text.quote", // R.string.enable_simpmusic_lyrics
                          isOn: $enableSimpMusicLyrics)
            OTS3EntryRow(title: "Lyrics Provider Order", // R.string.lyrics_provider_order
                         subtitle: "Priority: " + savedOrder // R.string.lyrics_provider_priority (%1$s)
                            .map(OTS3ContentConstants.providerDisplayName).joined(separator: " → "),
                         icon: "text.quote") { showProviderOrderDialog = true }
            OTS3SwitchRow(title: "Romanize japanese lyrics", icon: "text.quote", // R.string.lyrics_romanize_japanese
                          isOn: $lyricsRomanizeJapanese)
            OTS3SwitchRow(title: "Romanize korean lyrics", icon: "text.quote", // R.string.lyrics_romanize_korean
                          isOn: $lyricsRomanizeKorean)
            OTS3SwitchRow(title: "Preload queue lyrics", icon: "text.quote", // R.string.preload_queue_lyrics
                          isOn: $preloadQueueLyricsEnabled)
            if preloadQueueLyricsEnabled {
                OTS3NumberRow(title: "Number of songs to preload", icon: "text.quote", // R.string.queue_lyrics_preload_count
                              value: $queueLyricsPreloadCount, minValue: 0, maxValue: 10,
                              valueText: { $0 == 0 ? "Off" : "\($0)" })
            }

            OTS3GroupTitle(title: "Playback") // R.string.playback
            OTS3SwitchRow(title: "Use alternative source", // R.string.jossred_fallback_label
                          description: "Attempt to play from JossRed if YouTube fails", // R.string.jossred_fallback_description
                          icon: "cloud.slash", isOn: $jossRedEnabled) // R.drawable.cloud_off

            OTS3GroupTitle(title: "Misc") // R.string.misc
            OTS3EditRow(title: "My Top list length", icon: "chart.line.uptrend.xyaxis", // R.string.top_length, R.drawable.trending_up
                        value: $lengthTop,
                        isInputValid: { Int($0).map { $0 > 0 } ?? false })
            OTS3SettingsListRow(title: "Set quick picks", icon: "house", // R.string.set_quick_picks, R.drawable.home_outlined
                        selection: $quickPicks,
                        options: [("QUICK_PICKS", "Quick picks"),            // R.string.quick_picks
                                  ("LAST_LISTEN", "Based on last song listened")]) // R.string.last_song_listened
        }
        .sheet(isPresented: $showLanguageSelector) {
            OTS3LanguageSelectorSheet(selectedCode: appLanguage) { selectedCode in
                appLanguage = selectedCode
                onAppLanguageChange(selectedCode) // setAppLocale() on Android < 13
                showLanguageSelector = false
            }
        }
        .sheet(isPresented: $showProviderOrderDialog) {
            OTS3ProviderOrderSheet(providers: savedOrder, selectedProvider: preferredProvider) { newOrder in
                providerOrder = newOrder.joined(separator: ",")
                let newPreferred = newOrder.first ?? "LRCLIB"
                if newPreferred != preferredProvider { preferredProvider = newPreferred }
                showProviderOrderDialog = false
            }
        }
    }
}

// LanguageSelectorBottomSheet(show, "Select App Language", languages,
//   selectedCode, SYSTEM_DEFAULT, "System Default", "Search language...")
struct OTS3LanguageSelectorSheet: View {
    var selectedCode: String
    var onLanguageSelected: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    private var filtered: [(String, String)] {
        let all = [(OTS3ContentConstants.systemDefault, "System Default")]
            + OTS3ContentConstants.languageCodeToName
        return search.isEmpty ? all
            : all.filter { $0.1.localizedCaseInsensitiveContains(search)
                        || $0.0.localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        NavigationStack {
            List(filtered, id: \.0) { code, name in
                Button { onLanguageSelected(code) } label: {
                    HStack {
                        Text(name).font(.poppins(16)).foregroundStyle(.white)
                        Spacer()
                        if code == selectedCode {
                            Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                        }
                    }
                }
                .listRowBackground(OTTheme.surfaceContainer)
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .searchable(text: $search, prompt: "Search language...")
            .navigationTitle("Select App Language").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() } } } // R.string.close_dialog
        }
    }
}

// DragDropLyricsProviderDialog -> iOS Edit-mode reorder, same confirm semantics
struct OTS3ProviderOrderSheet: View {
    var selectedProvider: String
    var onOrderConfirmed: ([String]) -> Void
    @State private var order: [String]
    @Environment(\.dismiss) private var dismiss
    init(providers: [String], selectedProvider: String,
         onOrderConfirmed: @escaping ([String]) -> Void) {
        self.selectedProvider = selectedProvider
        self.onOrderConfirmed = onOrderConfirmed
        _order = State(initialValue: providers)
    }
    var body: some View {
        NavigationStack {
            List {
                ForEach(order, id: \.self) { provider in
                    HStack {
                        Text(OTS3ContentConstants.providerDisplayName(provider))
                            .font(.poppins(16)).foregroundStyle(.white)
                        Spacer()
                        if provider == selectedProvider {
                            Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                        }
                    }
                    .listRowBackground(OTTheme.surfaceContainer)
                }
                .onMove { order.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Lyrics Provider Order") // R.string.lyrics_provider_order
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() } } // R.string.close_dialog
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onOrderConfirmed(order) } } // R.string.save
            }
        }
    }
}

// MARK: - CustomizeBackground.kt

struct OTS3CustomizeBackgroundView: View {
    var onNavigateUp: () -> Void = {}
    // Android: OpenDocument("image/*") + takePersistableUriPermission, stores
    // content URI. iOS: fileImporter; parent may copy to app container and
    // return the stored string. Default stores the picked URL string.
    var onRequestPickImage: ((@escaping (String) -> Void) -> Void)? = nil

    @AppStorage("playerCustomImageUri") private var imageUri = ""   // PlayerCustomImageUriKey
    @AppStorage("playerCustomBlur") private var blur: Double = 0    // PlayerCustomBlurKey, 0f
    @AppStorage("playerCustomContrast") private var contrast: Double = 1   // PlayerCustomContrastKey, 1f
    @AppStorage("playerCustomBrightness") private var brightness: Double = 1 // PlayerCustomBrightnessKey, 1f

    @State private var showSavedToast = false

    var body: some View {
        GeometryReader { geo in
            // heightScale = 1.4; heights from 1518/2400 and 1386/2400 of screen height
            let screenHeight = geo.size.height
            let playerPreviewHeight = screenHeight * (1518.0 / 2400.0) * 1.4
            let lyricsPreviewHeight = screenHeight * (1386.0 / 2400.0) * 1.4
            ScrollView {
                VStack(spacing: 16) {
                    preview(height: playerPreviewHeight, isLyrics: false) // R.drawable.player_preview
                    preview(height: lyricsPreviewHeight, isLyrics: true)  // R.drawable.lyrics_preview
                    Button {
                        onRequestPickImage? { imageUri = $0 }
                    } label: {
                        Text("Add image").font(.poppins(15, weight: .semibold)) // R.string.add_image
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent).tint(OTTheme.accent)
                    .disabled(onRequestPickImage == nil)
                    if onRequestPickImage == nil {
                        Text("Image picking needs a Photos picker injected by the parent (no PhotosUI import in this part).")
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    sliderRow(title: "Blur", value: $blur, range: 0...50)          // R.string.blur
                    sliderRow(title: "Contrast", value: $contrast, range: 0.5...2) // R.string.contrast
                    sliderRow(title: "Brightness", value: $brightness, range: 0.5...2) // R.string.brightness
                    Button { // FilledTonalButton: Toast(R.string.save) + navigateUp()
                        showSavedToast = true
                        onNavigateUp()
                    } label: {
                        Text("Save").font(.poppins(15, weight: .semibold)) // R.string.save
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered).tint(OTTheme.accent)
                    if showSavedToast {
                        Text("Save").font(.poppins(13)) // R.string.save (Toast.LENGTH_SHORT)
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                .padding(16)
            }
            .background(OTTheme.background)
        }
        .navigationTitle("Customize background") // R.string.customize_background_title
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) {
            Button(action: onNavigateUp) {
                Image(systemName: "arrow.left").foregroundStyle(.white) } } }
    }

    private func sliderRow(title: String, value: Binding<Double>,
                           range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.poppins(15)).foregroundStyle(.white)
            Slider(value: value, in: range).tint(OTTheme.accent)
        }
    }

    @ViewBuilder
    private func preview(height: CGFloat, isLyrics: Bool) -> some View {
        ZStack {
            OTTheme.surfaceContainerHigh // surfaceVariant
            if !imageUri.isBlankOTS3 {
                // ColorMatrix(contrast, t=(1-contrast)*128+(brightness-1)*255)
                // == SwiftUI .contrast(contrast).brightness(brightness-1)
                AsyncImage(url: URL(string: imageUri)) { image in
                    image.resizable().scaledToFill()
                } placeholder: { Color.clear }
                .blur(radius: blur) // Modifier.blur(blur.dp)
                .contrast(contrast)
                .brightness(brightness - 1)
                Color.black.opacity(0.35)
                // R.drawable.player_preview / lyrics_preview overlay mock
                // (bundled Android preview artwork has no iOS equivalent asset).
                VStack(spacing: 10) {
                    if isLyrics {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(Color.white.opacity(i == 2 ? 0.95 : 0.45))
                                .frame(width: i == 2 ? 220 : 170, height: i == 2 ? 16 : 12)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white.opacity(0.25))
                            .frame(width: 180, height: 180)
                        Capsule().fill(Color.white.opacity(0.8)).frame(width: 200, height: 14)
                        Capsule().fill(Color.white.opacity(0.45)).frame(width: 140, height: 12)
                        HStack(spacing: 28) {
                            Image(systemName: "backward.fill")
                            Image(systemName: "play.fill").font(.system(size: 34))
                            Image(systemName: "forward.fill")
                        }
                        .foregroundStyle(.white).font(.system(size: 22))
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo").font(.system(size: 28)) // R.drawable.image
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text("Add image").font(.poppins(15)) // R.string.add_image
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
        }
        .frame(maxWidth: .infinity).frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension String {
    var isBlankOTS3: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - DiscordExperimental.kt

struct OTS3TranslatorLang: Identifiable {
    var name: String; var code: String
    var id: String { code }
}

enum OTS3TranslatorLanguages {
    // assets/translator_languages.json (110 entries, order preserved).
    // Android fallback list (load failure): English/Japanese/Spanish/Chinese/
    // Korean/French/German — not needed on iOS, list is embedded.
    static let all: [OTS3TranslatorLang] = [
        OTS3TranslatorLang(name: "Afrikaans", code: "AFRIKAANS"), OTS3TranslatorLang(name: "Albanian", code: "ALBANIAN"), OTS3TranslatorLang(name: "Amharic", code: "AMHARIC"),
        OTS3TranslatorLang(name: "Arabic", code: "ARABIC"), OTS3TranslatorLang(name: "Armenian", code: "ARMENIAN"), OTS3TranslatorLang(name: "Assamese", code: "ASSAMESE"),
        OTS3TranslatorLang(name: "Azerbaijani", code: "AZERBAIJANI"), OTS3TranslatorLang(name: "Basque", code: "BASQUE"), OTS3TranslatorLang(name: "Belarusian", code: "BELARUSIAN"),
        OTS3TranslatorLang(name: "Bengali", code: "BENGALI"), OTS3TranslatorLang(name: "Bosnian", code: "BOSNIAN"), OTS3TranslatorLang(name: "Bulgarian", code: "BULGARIAN"),
        OTS3TranslatorLang(name: "Burmese", code: "BURMESE"), OTS3TranslatorLang(name: "Catalan", code: "CATALAN"), OTS3TranslatorLang(name: "Cebuano", code: "CEBUANO"),
        OTS3TranslatorLang(name: "Chinese (Simplified)", code: "CHINESE_SIMPLIFIED"), OTS3TranslatorLang(name: "Chinese (Traditional)", code: "CHINESE_TRADITIONAL"), OTS3TranslatorLang(name: "Corsican", code: "CORSICAN"),
        OTS3TranslatorLang(name: "Croatian", code: "CROATIAN"), OTS3TranslatorLang(name: "Czech", code: "CZECH"), OTS3TranslatorLang(name: "Danish", code: "DANISH"),
        OTS3TranslatorLang(name: "Dutch", code: "DUTCH"), OTS3TranslatorLang(name: "English", code: "ENGLISH"), OTS3TranslatorLang(name: "Esperanto", code: "ESPERANTO"),
        OTS3TranslatorLang(name: "Estonian", code: "ESTONIAN"), OTS3TranslatorLang(name: "Filipino", code: "FILIPINO"), OTS3TranslatorLang(name: "Finnish", code: "FINNISH"),
        OTS3TranslatorLang(name: "French", code: "FRENCH"), OTS3TranslatorLang(name: "Frisian", code: "FRISIAN"), OTS3TranslatorLang(name: "Galician", code: "GALICIAN"),
        OTS3TranslatorLang(name: "Georgian", code: "GEORGIAN"), OTS3TranslatorLang(name: "German", code: "GERMAN"), OTS3TranslatorLang(name: "Greek", code: "GREEK"),
        OTS3TranslatorLang(name: "Gujarati", code: "GUJARATI"), OTS3TranslatorLang(name: "Haitian Creole", code: "HAITIAN_CREOLE"), OTS3TranslatorLang(name: "Hausa", code: "HAUSA"),
        OTS3TranslatorLang(name: "Hawaiian", code: "HAWAIIAN"), OTS3TranslatorLang(name: "Hebrew", code: "HEBREW"), OTS3TranslatorLang(name: "Hindi", code: "HINDI"),
        OTS3TranslatorLang(name: "Hmong", code: "HMONG"), OTS3TranslatorLang(name: "Hungarian", code: "HUNGARIAN"), OTS3TranslatorLang(name: "Icelandic", code: "ICELANDIC"),
        OTS3TranslatorLang(name: "Igbo", code: "IGBO"), OTS3TranslatorLang(name: "Indonesian", code: "INDONESIAN"), OTS3TranslatorLang(name: "Irish", code: "IRISH"),
        OTS3TranslatorLang(name: "Italian", code: "ITALIAN"), OTS3TranslatorLang(name: "Japanese", code: "JAPANESE"), OTS3TranslatorLang(name: "Javanese", code: "JAVANESE"),
        OTS3TranslatorLang(name: "Kannada", code: "KANNADA"), OTS3TranslatorLang(name: "Kazakh", code: "KAZAKH"), OTS3TranslatorLang(name: "Khmer", code: "KHMER"),
        OTS3TranslatorLang(name: "Kinyarwanda", code: "KINYARWANDA"), OTS3TranslatorLang(name: "Korean", code: "KOREAN"), OTS3TranslatorLang(name: "Kurdish (Kurmanji)", code: "KURDISH_KURMANJI"),
        OTS3TranslatorLang(name: "Kyrgyz", code: "KYRGYZ"), OTS3TranslatorLang(name: "Lao", code: "LAO"), OTS3TranslatorLang(name: "Latin", code: "LATIN"),
        OTS3TranslatorLang(name: "Latvian", code: "LATVIAN"), OTS3TranslatorLang(name: "Lithuanian", code: "LITHUANIAN"), OTS3TranslatorLang(name: "Luxembourgish", code: "LUXEMBOURGISH"),
        OTS3TranslatorLang(name: "Macedonian", code: "MACEDONIAN"), OTS3TranslatorLang(name: "Malagasy", code: "MALAGASY"), OTS3TranslatorLang(name: "Malay", code: "MALAY"),
        OTS3TranslatorLang(name: "Malayalam", code: "MALAYALAM"), OTS3TranslatorLang(name: "Maltese", code: "MALTESE"), OTS3TranslatorLang(name: "Maori", code: "MAORI"),
        OTS3TranslatorLang(name: "Marathi", code: "MARATHI"), OTS3TranslatorLang(name: "Mongolian", code: "MONGOLIAN"), OTS3TranslatorLang(name: "Nepali", code: "NEPALI"),
        OTS3TranslatorLang(name: "Norwegian", code: "NORWEGIAN"), OTS3TranslatorLang(name: "Nyanja (Chichewa)", code: "NYANJA_CHICHEWA"), OTS3TranslatorLang(name: "Odia (Oriya)", code: "ODIA_ORIYA"),
        OTS3TranslatorLang(name: "Pashto", code: "PASHTO"), OTS3TranslatorLang(name: "Persian (Farsi)", code: "PERSIAN"), OTS3TranslatorLang(name: "Polish", code: "POLISH"),
        OTS3TranslatorLang(name: "Portuguese", code: "PORTUGUESE"), OTS3TranslatorLang(name: "Punjabi", code: "PUNJABI"), OTS3TranslatorLang(name: "Romanian", code: "ROMANIAN"),
        OTS3TranslatorLang(name: "Russian", code: "RUSSIAN"), OTS3TranslatorLang(name: "Samoan", code: "SAMOAN"), OTS3TranslatorLang(name: "Scots Gaelic", code: "SCOTS_GAELIC"),
        OTS3TranslatorLang(name: "Serbian", code: "SERBIAN"), OTS3TranslatorLang(name: "Sesotho", code: "SESOTHO"), OTS3TranslatorLang(name: "Shona", code: "SHONA"),
        OTS3TranslatorLang(name: "Sindhi", code: "SINDHI"), OTS3TranslatorLang(name: "Sinhala", code: "SINHALA"), OTS3TranslatorLang(name: "Slovak", code: "SLOVAK"),
        OTS3TranslatorLang(name: "Slovenian", code: "SLOVENIAN"), OTS3TranslatorLang(name: "Somali", code: "SOMALI"), OTS3TranslatorLang(name: "Spanish", code: "SPANISH"),
        OTS3TranslatorLang(name: "Sundanese", code: "SUNDANESE"), OTS3TranslatorLang(name: "Swahili", code: "SWAHILI"), OTS3TranslatorLang(name: "Swedish", code: "SWEDISH"),
        OTS3TranslatorLang(name: "Tajik", code: "TAJIK"), OTS3TranslatorLang(name: "Tamil", code: "TAMIL"), OTS3TranslatorLang(name: "Tatar", code: "TATAR"),
        OTS3TranslatorLang(name: "Telugu", code: "TELUGU"), OTS3TranslatorLang(name: "Thai", code: "THAI"), OTS3TranslatorLang(name: "Turkish", code: "TURKISH"),
        OTS3TranslatorLang(name: "Turkmen", code: "TURKMEN"), OTS3TranslatorLang(name: "Ukrainian", code: "UKRAINIAN"), OTS3TranslatorLang(name: "Urdu", code: "URDU"),
        OTS3TranslatorLang(name: "Uyghur", code: "UIGHUR"), OTS3TranslatorLang(name: "Uzbek", code: "UZBEK"), OTS3TranslatorLang(name: "Vietnamese", code: "VIETNAMESE"),
        OTS3TranslatorLang(name: "Welsh", code: "WELSH"), OTS3TranslatorLang(name: "Xhosa", code: "XHOSA"), OTS3TranslatorLang(name: "Yiddish", code: "YIDDISH"),
        OTS3TranslatorLang(name: "Yoruba", code: "YORUBA"), OTS3TranslatorLang(name: "Zulu", code: "ZULU"),
    ]
}

struct OTS3DiscordExperimentalView: View {
    var onNavigateUp: () -> Void = {}
    var languages: [OTS3TranslatorLang] = OTS3TranslatorLanguages.all // TranslatorLanguages.load(context)

    @AppStorage("enableTranslator") private var translatorEnabled = false // EnableTranslatorKey
    @AppStorage("translatorContexts") private var translatorContexts = "{song}, {artist}, {album}" // TranslatorContextsKey
    @AppStorage("translatorTargetLang") private var translatorTargetLang = "ENGLISH" // TranslatorTargetLangKey

    @AppStorage("discordActivityButton1Label") private var button1Label = "Listen on YouTube Music" // DiscordActivityButton1LabelKey
    @AppStorage("discordActivityButton1Enabled") private var button1Enabled = true  // DiscordActivityButton1EnabledKey
    @AppStorage("discordActivityButton2Label") private var button2Label = "Go to OpenTune" // DiscordActivityButton2LabelKey
    @AppStorage("discordActivityButton2Enabled") private var button2Enabled = true  // DiscordActivityButton2EnabledKey
    @AppStorage("discordActivityButton1UrlSource") private var button1UrlSource = "songurl" // DiscordActivityButton1UrlSourceKey
    @AppStorage("discordActivityButton1CustomUrl") private var button1CustomUrl = ""        // DiscordActivityButton1CustomUrlKey
    @AppStorage("discordActivityButton2UrlSource") private var button2UrlSource = "custom"  // DiscordActivityButton2UrlSourceKey
    @AppStorage("discordActivityButton2CustomUrl") private var button2CustomUrl =
        "https://codeberg.org/Arturo254/OpenTune" // DiscordActivityButton2CustomUrlKey

    @State private var showLangDialog = false
    private let urlOptions = ["songurl", "artisturl", "albumurl", "custom"]
    private func urlDisplay(_ opt: String) -> String {
        switch opt {
        case "songurl": return "Song URL"
        case "artisturl": return "Artist URL"
        case "albumurl": return "Album URL"
        case "custom": return "Custom URL"
        default: return opt
        }
    }
    private var currentLangName: String {
        languages.first { $0.code == translatorTargetLang }?.name ?? translatorTargetLang
    }

    var body: some View {
        OTS3Screen(title: "Experimental Settings", // R.string.experiment_settings
                   onNavigateUp: onNavigateUp) {
            Text("Translator Options") // R.string.translator_options, headlineSmall
                .font(.poppins(24)).foregroundStyle(.white)
                .padding(.vertical, 8).listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            OTS3SwitchRow(title: "Enable Translator", // R.string.enable_translator
                          description: "Translate selected fields before sending to Discord RPC", // R.string.enable_translator_desc
                          icon: "character.bubble", isOn: $translatorEnabled) // R.drawable.translate
            if translatorEnabled { // AnimatedVisibility
                VStack(alignment: .leading, spacing: 6) {
                    Text("Contexts (comma-separated)").font(.poppins(13)) // R.string.context_info
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    TextField("Contexts (comma-separated)", text: $translatorContexts)
                        .font(.poppins(15)).foregroundStyle(.white)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .padding(10).background(OTTheme.surfaceContainerHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Text("Use Example: {song}, {artist}, {album}") // R.string.translator_info_usage
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .padding(.vertical, 8).listRowBackground(OTTheme.surfaceContainer)
                HStack {
                    OTS3RowLabel(title: "Target Language", subtitle: currentLangName, // R.string.target_language
                                 icon: "character.bubble")
                    Spacer()
                    Button("Select") { showLangDialog = true } // R.string.select_dialog
                        .font(.poppins(14, weight: .semibold)).foregroundStyle(OTTheme.accent)
                }
                .listRowBackground(OTTheme.surfaceContainer)
            }

            Spacer().frame(height: 16).listRowBackground(Color.clear).listRowSeparator(.hidden)
            Text("Button Options") // R.string.discord_button_options, headlineSmall
                .font(.poppins(24)).foregroundStyle(.white)
                .padding(.vertical, 8).listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            // Button 1
            OTS3SwitchRow(title: "Show button", // R.string.show_button
                          description: "Toggle visibility of button 1 in Discord Rich Presence", // R.string.show_button1_description
                          icon: "rectangle.on.rectangle", isOn: $button1Enabled) // R.drawable.buttons
            if button1Enabled {
                // ExposedDropdownMenuBox: field shows the RAW source value (quirk:
                // "songurl", not "Song URL"); menu items show display names.
                OTS3SettingsListRow(title: "Button 1 URL Source", icon: "link", // R.string.discord_activity_button_1_url, R.drawable.link
                            selection: $button1UrlSource,
                            options: urlOptions.map { ($0, urlDisplay($0)) })
                // EditablePreference -> EditTextPreference (defaultValue unused, quirk)
                OTS3EditRow(title: "Button 1 label", icon: "rectangle.on.rectangle", // R.string.discord_activity_button1_label
                            value: $button1Label)
                if button1UrlSource == "custom" {
                    OTS3EditRow(title: "Button 1 Custom URL", icon: "link", // R.string.discord_activity_button1_url
                                value: $button1CustomUrl)
                }
            }
            // Button 2
            OTS3SwitchRow(title: "Show button", // R.string.show_button
                          description: "Toggle visibility of button 2 in Discord Rich Presence", // R.string.show_button2_description
                          icon: "rectangle.on.rectangle", isOn: $button2Enabled)
            if button2Enabled {
                OTS3SettingsListRow(title: "Button 2 URL Source", icon: "link", // R.string.discord_activity_button_2_url
                            selection: $button2UrlSource,
                            options: urlOptions.map { ($0, urlDisplay($0)) })
                OTS3EditRow(title: "Button 2 label", icon: "rectangle.on.rectangle", // R.string.discord_activity_button2_label
                            value: $button2Label)
                if button2UrlSource == "custom" {
                    // QUIRK: EditablePreference defaultValue="" here even though the
                    // pref default is the Codeberg URL (defaultValue is unused anyway).
                    OTS3EditRow(title: "Button 2 Custom URL", icon: "link", // R.string.discord_activity_button2_url
                                value: $button2CustomUrl)
                }
            }
            // LazyColumn bottom padding 80dp for mini player
            Spacer().frame(height: 80).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .sheet(isPresented: $showLangDialog) { languageSheet }
    }

    private var languageSheet: some View {
        NavigationStack {
            List(languages) { lang in
                Button {
                    translatorTargetLang = lang.code
                    showLangDialog = false
                } label: {
                    HStack {
                        Text(lang.name).font(.poppins(16))
                            .foregroundStyle(lang.code == translatorTargetLang ? OTTheme.accent : .white)
                        Spacer()
                        if lang.code == translatorTargetLang {
                            Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                        }
                    }
                }
                .listRowBackground(OTTheme.surfaceContainer)
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Select Language") // R.string.select_language
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("Close") { showLangDialog = false } } } // R.string.close_dialog
        }
    }
}

// MARK: - DiscordPresenceManager.kt (logic)
//
// Android object -> ObservableObject singleton. The two transports have no
// bundled iOS equivalent: kizzy DiscordRPC (user-token gateway) and the native
// discordpp Social SDK. Both are injected protocols; with none injected,
// updatePresence fails gracefully exactly like a failed updateSong (failure
// counter increments, returns false) instead of crashing. No embedded
// secrets: token/client-id come from UserDefaults/injection only.

struct OTS3DiscordArtist {
    var id: String? = nil; var name: String; var thumbnailUrl: String? = nil
}
struct OTS3DiscordSong { // db.entities.Song (fields used by this file)
    var id: String; var title: String; var duration: Int // seconds
    var thumbnailUrl: String? = nil; var albumName: String? = nil
    var albumTitle: String? = nil; var albumPlaylistId: String? = nil
    var artists: [OTS3DiscordArtist] = []
}

protocol OTS3DiscordRPC: AnyObject { // utils.DiscordRPC
    func updateSong(_ song: OTS3DiscordSong, positionMs: Int64, isPaused: Bool) async -> Bool
    func stopActivity() async
    func closeRPC() async
}

enum OTS3DiscordActivityType { case playing, streaming, listening, watching, competing }

struct OTS3DiscordPresencePayload {
    var activityType: OTS3DiscordActivityType
    var details: String; var detailsUrl: String; var state: String
    var largeImageUrl: String?; var largeImageText: String?
    var smallImageUrl: String?; var smallImageText: String?
    var startTimestampMs: Int64; var endTimestampMs: Int64
    var button1Label: String?; var button1Url: String?
    var button2Label: String?; var button2Url: String?
}

struct OTS3DiscordBridgeResult {
    var success: Bool; var error: String = ""
    var accessToken: String = ""; var refreshToken: String = ""
}

protocol OTS3DiscordSocialSdkBridge: AnyObject { // utils.DiscordSocialSdkBridge
    var isClientCreated: Bool { get }
    func createClient() -> Bool
    func updateToken(_ token: String) -> OTS3DiscordBridgeResult
    func connect()
    func clearRichPresence()
    func updateRichPresence(_ payload: OTS3DiscordPresencePayload) -> OTS3DiscordBridgeResult
    func refreshToken(appId: Int64, refreshToken: String) async -> OTS3DiscordBridgeResult
    func setStatusChangedListener(_ listener: @escaping (Int) -> Void) // error code
}

/// utils.GlobalLog + LogEntry (used by DebugSettings.kt); Android Log levels.
struct OTS3LogEntry: Identifiable {
    var time: Int64; var level: Int; var tag: String?; var message: String
    var id: String { "\(time)-\(level)-\(tag ?? "")-\(message)" }
}
enum OTS3LogLevel {
    static let verbose = 2, debug = 3, info = 4, warn = 5, error = 6 // Log.VERBOSE..ERROR
}
final class OTS3GlobalLog: ObservableObject {
    static let shared = OTS3GlobalLog()
    @Published private(set) var logs: [OTS3LogEntry] = []
    private let maxEntries = 500 // MAX_ENTRIES
    func append(level: Int, tag: String?, message: String) {
        let entry = OTS3LogEntry(
            time: Int64(Date().timeIntervalSince1970 * 1000),
            level: level, tag: tag, message: message)
        logs = Array((logs + [entry]).suffix(maxEntries))
    }
    func clear() { logs = [] }
    func format(_ entry: OTS3LogEntry) -> String { // "[HH:mm:ss.SSS] L/tag: message"
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        let ts = f.string(from: Date(timeIntervalSince1970: Double(entry.time) / 1000))
        let lvl: String
        switch entry.level {
        case OTS3LogLevel.verbose: lvl = "V"
        case OTS3LogLevel.debug: lvl = "D"
        case OTS3LogLevel.info: lvl = "I"
        case OTS3LogLevel.warn: lvl = "W"
        case OTS3LogLevel.error: lvl = "E"
        default: lvl = "?"
        }
        return "[\(ts)] \(lvl)/\(entry.tag ?? ""): \(entry.message)"
    }
}

/// utils.makeTimeString (heuristic epoch-millis vs duration), verbatim.
func OTS3MakeTimeString(_ duration: Int64?) -> String {
    guard let duration, duration >= 0 else { return "" }
    if duration > 1_000_000_000_000 {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: Double(duration) / 1000))
    }
    var sec = duration / 1000
    let day = sec / 86400; sec %= 86400
    let hour = sec / 3600; sec %= 3600
    let minute = sec / 60; sec %= 60
    if day > 0 { return "\(day)d \(hour)h \(minute)m \(sec)s" }
    if hour > 0 { return "\(hour)h \(minute)m \(sec)s" }
    return String(format: "%d:%02d", minute, sec) // minute>0 and else branches identical
}

/// Minimal async mutex (kotlinx Mutex.withLock).
actor OTS3AsyncMutex {
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func lock() async {
        if !locked { locked = true; return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func unlock() {
        if waiters.isEmpty { locked = false }
        else { waiters.removeFirst().resume() }
    }
}

final class OTS3DiscordPresenceManager: ObservableObject {
    static let shared = OTS3DiscordPresenceManager()

    // Injected transports/deps (nil = unavailable on iOS, graceful failure).
    var rpcFactory: ((String) -> OTS3DiscordRPC?)? = nil // (token) -> DiscordRPC
    var socialSdkBridge: OTS3DiscordSocialSdkBridge? = nil
    var resolveImagesForSong: ((OTS3DiscordSong) async -> Void)? = nil // DiscordImageResolver
    var socialSdkClientId: String = "" // BuildConfig.DISCORD_SOCIAL_SDK_CLIENT_ID (placeholder, never embedded)
    var engineContextReady: () -> Bool = { true } // DiscordSocialSdkInitCompat check

    private var started = false
    private var job: Task<Void, Never>? = nil
    private var rpcInstance: OTS3DiscordRPC? = nil
    private var rpcToken: String? = nil
    private let logTag = "DiscordPresenceManager"

    private var lastToken: String? = nil
    private var lastSongProvider: (() -> OTS3DiscordSong?)? = nil
    private var lastPositionProvider: (() -> Int64)? = nil
    private var lastIsPausedProvider: (() -> Bool)? = nil
    private var lastIntervalProvider: (() -> Int64)? = nil
    // QUIRK: declared on Android but never read/written elsewhere.
    private var lastPresenceUpdateTime: Int64 = 0
    private let minPresenceUpdateInterval: Int64 = 20_000 // MIN_PRESENCE_UPDATE_INTERVAL (unused)
    private(set) var consecutiveFailures = 0
    private let maxConsecutiveFailures = 3   // MAX_CONSECUTIVE_FAILURES
    private var lastRestartTime: Int64 = 0
    private let minRestartInterval: Int64 = 30_000 // MIN_RESTART_INTERVAL
    private var lastFailedRestartDueToParams: Int64 = 0
    private let failedRestartLockout: Int64 = 60_000 // FAILED_RESTART_LOCKOUT

    @Published private(set) var lastRpcStartTime: Int64? = nil // lastRpcStartTimeFlow
    @Published private(set) var lastRpcEndTime: Int64? = nil   // lastRpcEndTimeFlow
    @Published private(set) var running = false
    private let rpcMutex = OTS3AsyncMutex()
    private var socialSdkStatusListenerRegistered = false
    private let clientErrorUnexpectedClose = 2 // CLIENT_ERROR_UNEXPECTED_CLOSE

    private func log(_ level: Int, _ message: String) {
        OTS3GlobalLog.shared.append(level: level, tag: logTag, message: message)
    }
    private var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    private func prefBool(_ key: String) -> Bool? {
        UserDefaults.standard.object(forKey: key) as? Bool
    }
    private func prefString(_ key: String) -> String? {
        UserDefaults.standard.string(forKey: key)
    }

    func setLastRpcTimestamps(start: Int64?, end: Int64?) {
        lastRpcStartTime = start; lastRpcEndTime = end
    }

    func getOrCreateRpc(token: String) -> OTS3DiscordRPC? {
        if rpcInstance == nil || rpcToken != token {
            let old = rpcInstance
            rpcInstance = nil; rpcToken = nil
            if let old { Task { await old.stopActivity(); await old.closeRPC() } }
            rpcInstance = rpcFactory?(token)
            rpcToken = token
        }
        return rpcInstance
    }

    /// Core updater: update or clear Discord presence.
    func updatePresence(token: String, song: OTS3DiscordSong?,
                        positionMs: Int64, isPaused: Bool) async -> Bool {
        await rpcMutex.lock()
        let result = await updatePresenceLocked(token: token, song: song,
                                                positionMs: positionMs, isPaused: isPaused)
        await rpcMutex.unlock()
        return result
    }

    private func updatePresenceLocked(token: String, song: OTS3DiscordSong?,
                                      positionMs: Int64, isPaused: Bool) async -> Bool {
        let useSocialSdk = prefBool("discordSocialSdkEnabled") == true // DiscordSocialSdkEnabledKey
            && prefBool("discordSocialSdkLinked") == true               // DiscordSocialSdkLinkedKey
        if useSocialSdk {
            return await updatePresenceViaSocialSdk(song: song, positionMs: positionMs, isPaused: isPaused)
        }
        if token.isBlankOTS3 {
            log(OTS3LogLevel.warn, "updatePresence skipped (token missing)")
            return false
        }
        if song == nil {
            await getOrCreateRpc(token: token)?.stopActivity()
            log(OTS3LogLevel.debug, "cleared presence (no song)")
            consecutiveFailures = 0
            return true
        }
        let song = song!
        if let resolveImagesForSong { // withTimeout(8_000)
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await resolveImagesForSong(song) }
                group.addTask { try? await Task.sleep(nanoseconds: 8_000_000_000) }
                _ = await group.next(); group.cancelAll()
            }
        }
        guard let rpc = getOrCreateRpc(token: token) else {
            consecutiveFailures += 1
            log(OTS3LogLevel.warn,
                "updatePresence failed silently — updateSong returned failure (consecutive=\(consecutiveFailures))")
            return false
        }
        let ok = await rpc.updateSong(song, positionMs: positionMs, isPaused: isPaused)
        if ok {
            consecutiveFailures = 0
            log(OTS3LogLevel.debug, "updatePresence success (song=\(song.title), paused=\(isPaused))")
            if !isPaused {
                let start = nowMs - positionMs
                setLastRpcTimestamps(start: start, end: start + Int64(song.duration) * 1000)
            }
            return true
        }
        consecutiveFailures += 1
        log(OTS3LogLevel.warn,
            "updatePresence failed silently — updateSong returned failure (consecutive=\(consecutiveFailures))")
        return false
    }

    private func registerSocialSdkStatusListener() {
        if socialSdkStatusListenerRegistered { return }
        socialSdkStatusListenerRegistered = true
        socialSdkBridge?.setStatusChangedListener { [weak self] error in
            if error == self?.clientErrorUnexpectedClose {
                Task { await self?.handleUnexpectedClose() }
            }
        }
    }

    private func handleUnexpectedClose() async {
        let appId = Int64(socialSdkClientId)
        let refresh = prefString("discordSocialSdkRefreshToken") // DiscordSocialSdkTokenStore
        guard let appId, let refresh, !refresh.isBlankOTS3, let bridge = socialSdkBridge else {
            log(OTS3LogLevel.warn, "social sdk: UnexpectedClose with no refresh token available, unlinking")
            UserDefaults.standard.set(false, forKey: "discordSocialSdkLinked")
            return
        }
        let result = await bridge.refreshToken(appId: appId, refreshToken: refresh)
        if result.success {
            UserDefaults.standard.set(result.accessToken, forKey: "discordSocialSdkAccessToken")
            UserDefaults.standard.set(result.refreshToken, forKey: "discordSocialSdkRefreshToken")
            _ = bridge.updateToken(result.accessToken)
            bridge.connect()
            log(OTS3LogLevel.debug, "social sdk: token refreshed after UnexpectedClose")
        } else {
            log(OTS3LogLevel.warn, "social sdk: refresh failed after UnexpectedClose (\(result.error)), unlinking")
            UserDefaults.standard.set(false, forKey: "discordSocialSdkLinked")
        }
    }

    private func ensureSocialSdkClientReady() -> Bool {
        guard let bridge = socialSdkBridge else { return false }
        if bridge.isClientCreated {
            registerSocialSdkStatusListener()
            return true
        }
        if !engineContextReady() {
            log(OTS3LogLevel.verbose, "social sdk: engine context not ready yet, skipping")
            return false
        }
        if !bridge.createClient() {
            log(OTS3LogLevel.warn, "social sdk: createClient failed on lazy re-init")
            return false
        }
        registerSocialSdkStatusListener()
        guard let accessToken = prefString("discordSocialSdkAccessToken"),
              !accessToken.isBlankOTS3 else {
            log(OTS3LogLevel.warn, "social sdk: no stored access token for lazy re-init")
            return false
        }
        let updateResult = bridge.updateToken(accessToken)
        if !updateResult.success {
            log(OTS3LogLevel.warn, "social sdk: token refresh failed on lazy re-init: \(updateResult.error)")
            return false
        }
        bridge.connect()
        return true
    }

    private func pickSourceValue(pref: String, song: OTS3DiscordSong, default def: String) -> String {
        switch pref.uppercased() {
        case "ARTIST": return song.artists.first?.name ?? def
        case "ALBUM": return song.albumName ?? song.albumTitle ?? def
        case "SONG": return song.title
        default: return def
        }
    }

    private func resolveButtonUrl(source: String, song: OTS3DiscordSong, custom: String) -> String? {
        switch source.lowercased() {
        case "songurl": return "https://music.youtube.com/watch?v=\(song.id)"
        case "artisturl": return song.artists.first?.id.map { "https://music.youtube.com/channel/\($0)" }
        case "albumurl": return song.albumPlaylistId.map { "https://music.youtube.com/playlist?list=\($0)" }
        case "custom": return custom.isBlankOTS3 ? nil : custom
        default: return nil
        }
    }

    private func updatePresenceViaSocialSdk(song: OTS3DiscordSong?,
                                            positionMs: Int64, isPaused: Bool) async -> Bool {
        guard ensureSocialSdkClientReady(), let bridge = socialSdkBridge else { return false }
        let showWhenPaused = prefBool("discordShowWhenPaused") ?? false // DiscordShowWhenPausedKey
        if song == nil || (isPaused && !showWhenPaused) {
            bridge.clearRichPresence()
            log(OTS3LogLevel.debug, "cleared presence via social sdk (song=\(String(describing: song)), paused=\(isPaused))")
            consecutiveFailures = 0
            return true
        }
        let song = song!
        let detailsPref = prefString("discordActivityDetails") ?? "SONG"       // DiscordActivityDetailsKey
        let statePref = prefString("discordActivityState") ?? "ARTIST"         // DiscordActivityStateKey
        let activityTypePref = prefString("discordActivityType") ?? "LISTENING" // DiscordActivityTypeKey
        let largeImageTypePref = prefString("discordLargeImageType") ?? "thumbnail" // DiscordLargeImageTypeKey
        let largeImageCustomPref = prefString("discordLargeImageCustomUrl") ?? ""   // DiscordLargeImageCustomUrlKey
        let smallImageTypePref = prefString("discordSmallImageType") ?? "artist"   // DiscordSmallImageTypeKey
        let smallImageCustomPref = prefString("discordSmallImageCustomUrl") ?? ""   // DiscordSmallImageCustomUrlKey
        let largeTextSourcePref = (prefString("discordLargeTextSource") ?? "album").lowercased() // DiscordLargeTextSourceKey
        let largeTextCustomPref = prefString("discordLargeTextCustom") ?? ""        // DiscordLargeTextCustomKey

        let artistName = song.artists.map(\.name).joined(separator: ", ")
        var details = pickSourceValue(pref: detailsPref, song: song, default: song.title)
        if details.isBlankOTS3 { details = song.title }
        var state = pickSourceValue(pref: statePref, song: song, default: artistName)
        if state.isBlankOTS3 { state = artistName }

        let activityType: OTS3DiscordActivityType
        switch activityTypePref.uppercased() {
        case "PLAYING": activityType = .playing
        case "STREAMING": activityType = .streaming
        case "WATCHING": activityType = .watching
        case "COMPETING": activityType = .competing
        default: activityType = .listening
        }

        func resolveImageUrl(typePref: String, customUrl: String) -> String? {
            switch typePref.lowercased() {
            case "thumbnail", "song", "album": return song.thumbnailUrl
            case "artist": return song.artists.first?.thumbnailUrl
            case "appicon": return "https://raw.githubusercontent.com/Arturo254/OpenTune/refs/heads/master/assets/icon.png"
            case "custom": return customUrl.isBlankOTS3 ? song.thumbnailUrl : customUrl
            case "none", "dontshow": return nil
            default: return song.thumbnailUrl
            }
        }
        let largeText: String?
        switch largeTextSourcePref {
        case "song": largeText = song.title
        case "artist": largeText = song.artists.first?.name
        case "album": largeText = song.albumName ?? song.albumTitle ?? song.title
        case "custom": largeText = largeTextCustomPref.isBlankOTS3 ? nil : largeTextCustomPref
        case "dontshow": largeText = nil
        default: largeText = song.albumName ?? song.albumTitle
        }

        let button1Label = prefString("discordActivityButton1Label") ?? "Listen on YouTube Music"
        let button1Enabled = prefBool("discordActivityButton1Enabled") ?? true
        let button1UrlSource = prefString("discordActivityButton1UrlSource") ?? "songurl"
        let button1CustomUrl = prefString("discordActivityButton1CustomUrl") ?? ""
        let button2Label = prefString("discordActivityButton2Label") ?? "Go to OpenTune"
        let button2Enabled = prefBool("discordActivityButton2Enabled") ?? true
        let button2UrlSource = prefString("discordActivityButton2UrlSource") ?? "custom"
        let button2CustomUrl = prefString("discordActivityButton2CustomUrl")
            ?? "https://codeberg.org/Arturo254/OpenTune"

        let button1Url = (button1Enabled && !button1Label.isBlankOTS3)
            ? resolveButtonUrl(source: button1UrlSource, song: song, custom: button1CustomUrl) : nil
        let button2Url = (button2Enabled && !button2Label.isBlankOTS3)
            ? resolveButtonUrl(source: button2UrlSource, song: song, custom: button2CustomUrl) : nil

        let hasValidDuration = song.duration > 0
        let now = nowMs
        let startTimestampMs: Int64 = (!isPaused && hasValidDuration) ? now - positionMs : 0
        let endTimestampMs: Int64 = (!isPaused && hasValidDuration)
            ? (now - positionMs) + Int64(song.duration) * 1000 : 0

        let result = bridge.updateRichPresence(OTS3DiscordPresencePayload(
            activityType: activityType,
            details: details,
            detailsUrl: "https://music.youtube.com/watch?v=\(song.id)",
            state: state,
            largeImageUrl: resolveImageUrl(typePref: largeImageTypePref, customUrl: largeImageCustomPref),
            largeImageText: largeText,
            smallImageUrl: resolveImageUrl(typePref: smallImageTypePref, customUrl: smallImageCustomPref),
            smallImageText: isPaused ? "Paused" : artistName, // R.string.discord_paused
            startTimestampMs: startTimestampMs,
            endTimestampMs: endTimestampMs,
            button1Label: button1Url != nil ? button1Label : nil,
            button1Url: button1Url,
            button2Label: button2Url != nil ? button2Label : nil,
            button2Url: button2Url))
        if result.success {
            consecutiveFailures = 0
            if !isPaused { setLastRpcTimestamps(start: startTimestampMs, end: endTimestampMs) }
            log(OTS3LogLevel.debug, "updatePresence (social sdk) success (song=\(song.title))")
            return true
        }
        consecutiveFailures += 1
        log(OTS3LogLevel.warn,
            "updatePresence (social sdk) failed: \(result.error) (consecutive=\(consecutiveFailures))")
        return false
    }

    /// Start background updater. (Android also registers a ProcessLifecycle
    /// ON_DESTROY observer -> stop(); iOS has no equivalent, call stop().)
    func start(token: String,
               songProvider: @escaping () -> OTS3DiscordSong?,
               positionProvider: @escaping () -> Int64,
               isPausedProvider: @escaping () -> Bool,
               intervalProvider: @escaping () -> Int64) {
        lastToken = token
        lastSongProvider = songProvider
        lastPositionProvider = positionProvider
        lastIsPausedProvider = isPausedProvider
        lastIntervalProvider = intervalProvider
        if started { return }
        started = true; running = true
        resetFailureCount()
        job = Task { [weak self] in
            guard let self else { return }
            // Immediate first update.
            let firstSong = songProvider()
            let firstPosition = positionProvider()
            let firstIsPaused = isPausedProvider()
            if let firstSong, let resolve = self.resolveImagesForSong {
                await resolve(firstSong)
            }
            let firstResult = await self.updatePresence(
                token: token, song: firstSong,
                positionMs: firstPosition, isPaused: firstIsPaused)
            self.log(OTS3LogLevel.debug,
                     "initial updatePresence result=\(firstResult) songId=\(firstSong?.id ?? "nil")")
            // QUIRK preserved: loop updates again immediately, delay after.
            while !Task.isCancelled {
                let song = songProvider()
                let position = positionProvider()
                let isPaused = isPausedProvider()
                _ = await self.updatePresence(token: token, song: song,
                                              positionMs: position, isPaused: isPaused)
                let delayMs = intervalProvider()
                if delayMs <= 0 { break }
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
            }
            if Task.isCancelled { self.log(OTS3LogLevel.debug, "updater cancelled") }
        }
    }

    /// Restart using the most recent start() parameters.
    @discardableResult
    func restart() -> Bool {
        let now = nowMs
        if now - lastRestartTime < minRestartInterval {
            log(OTS3LogLevel.warn,
                "restart skipped (too soon since last restart, wait \(minRestartInterval - (now - lastRestartTime))ms)")
            return false
        }
        if consecutiveFailures >= maxConsecutiveFailures {
            log(OTS3LogLevel.warn, "restart skipped (too many consecutive failures: \(consecutiveFailures))")
            return false
        }
        guard let token = lastToken, let songProv = lastSongProvider,
              let posProv = lastPositionProvider, let pausedProv = lastIsPausedProvider,
              let intervalProv = lastIntervalProvider else {
            if now - lastFailedRestartDueToParams < failedRestartLockout {
                log(OTS3LogLevel.warn,
                    "restart skipped (lockout after missing params, wait \(failedRestartLockout - (now - lastFailedRestartDueToParams))ms)")
                return false
            }
            lastFailedRestartDueToParams = now
            log(OTS3LogLevel.warn, "restart skipped (missing previous start parameters)")
            return false
        }
        lastRestartTime = now
        lastFailedRestartDueToParams = 0
        stop()
        start(token: token, songProvider: songProv, positionProvider: posProv,
              isPausedProvider: pausedProv, intervalProvider: intervalProv)
        log(OTS3LogLevel.debug, "restarted")
        return true
    }

    func resetFailureCount() { consecutiveFailures = 0 }

    func updateNow(token: String, song: OTS3DiscordSong?,
                   positionMs: Int64, isPaused: Bool) async -> Bool {
        await updatePresence(token: token, song: song, positionMs: positionMs, isPaused: isPaused)
    }

    func stop() {
        if !started { return }
        started = false; running = false
        let rpcToClose = rpcInstance
        rpcInstance = nil; rpcToken = nil
        job?.cancel(); job = nil
        if let rpcToClose {
            Task { await rpcToClose.stopActivity(); await rpcToClose.closeRPC() }
        }
        log(OTS3LogLevel.debug, "stopped")
    }

    func isRunning() -> Bool { started }
}

// MARK: - DebugSettings.kt

struct OTS3NerdSnapshot { // PlayerConnection + ExoPlayer fields read by NerdStatsSection
    var hasTrack: Bool = false
    var trackTitle: String? = nil
    var mediaId: String? = nil
    var hasFormat: Bool = false
    var mimeType: String? = nil
    var bitrate: Int? = nil      // bps
    var sampleRate: Int? = nil   // Hz
    var contentLength: Int64? = nil
    var bufferPercentage: Int = 0
    var bufferedPosition: Int64 = 0
    var currentPosition: Int64 = 0
    var playbackSpeed: Float = 1.0
    var playbackState: Int = 1   // Player.STATE_IDLE=1 BUFFERING=2 READY=3 ENDED=4
}

struct OTS3DebugSettingsView: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onOpenPoToken: () -> Void = {} // navController.navigate("settings/po_token")
    var nerdStatsProvider: (() -> OTS3NerdSnapshot?)? = nil // LocalPlayerConnection.current
    var onCopyLog: ((String) -> Void)? = nil // LocalClipboardManager (UIKit not assumed)
    @ObservedObject var presenceManager: OTS3DiscordPresenceManager = .shared
    @ObservedObject var globalLog: OTS3GlobalLog = .shared

    @AppStorage("dev_show_discord_debug") private var showDevDebug = false
    @AppStorage("dev_show_nerd_stats") private var showNerdStats = false
    @AppStorage("show_codec_on_player") private var showCodecOnPlayer = false

    var body: some View {
        OTS3Screen(title: "Experimental Settings", // R.string.experiment_settings (titleLarge)
                   onNavigateUp: onNavigateUp, onBackToMain: onBackToMain) {
            OTS3GroupTitle(title: "Experimental Features") // R.string.experimental_features
            OTS3EntryRow(title: "PO Token Generation", // R.string.po_token_generation
                         subtitle: "Generate and manage web client PO tokens", // R.string.po_token_generation_subtitle
                         icon: "key", action: onOpenPoToken) // R.drawable.token
            OTS3SwitchRow(title: "Show Debug UI", // R.string.show_discord_debug_ui
                          description: "Enable debug settings lines", // R.string.enable_discord_debug_lines
                          icon: "bubble.left.and.bubble.right", isOn: $showDevDebug) // R.drawable.discord
            OTS3SwitchRow(title: "Show nerd stats", // R.string.show_nerd_stats
                          description: "Display real-time playback statistics (codec, bitrate, buffer)", // R.string.description_show_nerd_stats
                          icon: "chart.bar", isOn: $showNerdStats) // R.drawable.stats
            OTS3SwitchRow(title: "Display Codec on Player", // R.string.display_codec_on_player
                          description: "Show current audio codec information on the player", // R.string.description_display_codec_on_player
                          icon: "waveform", isOn: $showCodecOnPlayer) // R.drawable.graphic_eq
            if showDevDebug { // AnimatedVisibility expandVertically+fadeIn
                OTS3DiscordDebugSection(manager: presenceManager, globalLog: globalLog,
                                        onCopyLog: onCopyLog)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .padding(.horizontal, 16).padding(.top, 8)
            }
            if showNerdStats {
                if let nerdStatsProvider {
                    OTS3NerdStatsSection(provider: nerdStatsProvider)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        .padding(.horizontal, 16).padding(.top, 8)
                } else {
                    // Android: section hidden while playerConnection == null.
                    OTS3DisabledRow(title: "Nerd Stats", // R.string.nerd_stats
                                    caption: "No player connection", icon: "waveform")
                }
            }
            Spacer().frame(height: 24).listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .animation(.default, value: showDevDebug)
        .animation(.default, value: showNerdStats)
    }
}

struct OTS3DiscordDebugSection: View {
    @ObservedObject var manager: OTS3DiscordPresenceManager
    @ObservedObject var globalLog: OTS3GlobalLog
    var onCopyLog: ((String) -> Void)? = nil
    var body: some View {
        let isRunning = manager.isRunning()
        let lastStart = manager.lastRpcStartTime.map(OTS3MakeTimeString) ?? "—"
        let lastEnd = manager.lastRpcEndTime.map(OTS3MakeTimeString) ?? "—"
        VStack(spacing: 16) {
            VStack(spacing: 16) {
                HStack {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(isRunning ? OTTheme.primaryContainer
                                                    : Color.red.opacity(0.25))
                            Image(systemName: "bubble.left.and.bubble.right")
                                .foregroundStyle(isRunning ? .white : .red)
                        }.frame(width: 48, height: 48)
                        VStack(alignment: .leading) {
                            Text("Discord Integration") // R.string.discord_integration
                                .font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                            Text(isRunning ? "Presence manager: running"   // R.string.presence_manager_running
                                           : "Presence manager: stopped")  // R.string.presence_manager_stopped
                                .font(.poppins(12))
                                .foregroundStyle(isRunning ? OTTheme.accent : .red)
                        }
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(isRunning ? Color(red: 0x43/255, green: 0xB5/255, blue: 0x81/255) : .red)
                            .frame(width: 8, height: 8)
                        Text(isRunning ? "ACTIVE" : "INACTIVE") // R.string.status_active / status_inactive
                            .font(.poppins(11, weight: .bold))
                            .foregroundStyle(isRunning ? Color(red: 0x43/255, green: 0xB5/255, blue: 0x81/255) : .red)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background((isRunning ? Color(red: 0x43/255, green: 0xB5/255, blue: 0x81/255) : .red).opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Divider().overlay(OTTheme.outline)
                HStack {
                    Spacer()
                    OTS3DebugTimestampItem(label: "Last Start", value: lastStart, icon: "play.fill") // R.string.last_start, R.drawable.play
                    Spacer()
                    OTS3DebugTimestampItem(label: "Last End", value: lastEnd, icon: "pause.fill") // R.string.last_end, R.drawable.pause
                    Spacer()
                }
            }
            .padding(20).background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            OTS3LogViewerPanel(globalLog: globalLog, onCopyLog: onCopyLog)
        }
    }
}

struct OTS3DebugTimestampItem: View {
    var label: String; var value: String; var icon: String
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().fill(OTTheme.primaryContainer)
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(.white)
            }.frame(width: 36, height: 36)
            Text(label).font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
            Text(value).font(.system(size: 14, design: .monospaced).weight(.medium))
                .foregroundStyle(.white)
        }
    }
}

struct OTS3LogViewerPanel: View {
    @ObservedObject var globalLog: OTS3GlobalLog
    var onCopyLog: ((String) -> Void)? = nil
    @State private var filterMode = 0 // 0 = Discord only, 1 = all
    @State private var selectedLevels: Set<Int> = [OTS3LogLevel.info, OTS3LogLevel.warn, OTS3LogLevel.error]
    @State private var levelsMenuExpanded = false

    private var filtered: [OTS3LogEntry] {
        globalLog.logs.filter { entry in
            let tagMatch = filterMode == 0
                ? (entry.tag?.localizedCaseInsensitiveContains("DiscordRPC") == true
                   || entry.tag?.localizedCaseInsensitiveContains("DiscordPresenceManager") == true
                   || entry.message.contains("DiscordPresenceManager")
                   || entry.message.contains("DiscordRPC"))
                : true
            return tagMatch && selectedLevels.contains(entry.level)
        }
    }
    private var shareText: String {
        filtered.map { globalLog.format($0) }.joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(OTTheme.accent) // R.drawable.manage_search
                Text("Debug Logs").font(.poppins(16, weight: .semibold)) // R.string.debug_logs
                    .foregroundStyle(.white)
                Text("\(filtered.count)").font(.poppins(11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(OTTheme.primaryContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Spacer()
                Menu {
                    levelItem("Verbose", OTS3LogLevel.verbose) // R.string.log_level_verbose
                    levelItem("Debug", OTS3LogLevel.debug)     // R.string.log_level_debug
                    levelItem("Info", OTS3LogLevel.info)       // R.string.log_level_info
                    levelItem("Warning", OTS3LogLevel.warn)    // R.string.log_level_warning
                    levelItem("Error", OTS3LogLevel.error)     // R.string.log_level_error
                    Divider()
                    Button { // R.string.reset_to_default_levels, R.drawable.restore
                        selectedLevels = [OTS3LogLevel.info, OTS3LogLevel.warn, OTS3LogLevel.error]
                    } label: { Label("Reset to default", systemImage: "arrow.counterclockwise") }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle.fill") // R.drawable.filter_alt
                        .font(.system(size: 24)).foregroundStyle(OTTheme.accent)
                        .accessibilityLabel("Filter levels") // R.string.filter_levels
                }
            }
            Picker("", selection: $filterMode) {
                Text("Discord").tag(0) // R.string.filter_discord_only
                Text("All").tag(1)     // R.string.filter_all_logs
            }
            .pickerStyle(.segmented)
            ZStack {
                OTTheme.surfaceContainerHigh
                if filtered.isEmpty {
                    OTS3EmptyLogPlaceholder()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(Array(filtered.enumerated()), id: \.offset) { index, entry in
                                    OTS3LogEntryItem(entry: entry, onCopyLog: onCopyLog)
                                        .id(index)
                                }
                            }.padding(8)
                        }
                        .onChange(of: filtered.count) { _, count in
                            if count > 0 { // LaunchedEffect: animateScrollToItem(last)
                                withAnimation { proxy.scrollTo(count - 1, anchor: .bottom) }
                            }
                        }
                    }
                }
            }
            .frame(minHeight: 200, maxHeight: 400)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 8) {
                Button { globalLog.clear() } label: { // GlobalLog.clear()
                    Label("Clear", systemImage: "trash") // R.string.clear, R.drawable.clear_all
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(OTTheme.accent)
                .disabled(filtered.isEmpty)
                ShareLink(item: shareText) { // ACTION_SEND chooser, R.string.share_logs
                    Label("Share", systemImage: "square.and.arrow.up") // R.string.share, R.drawable.share
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(OTTheme.accent)
                .disabled(filtered.isEmpty)
            }
        }
        .padding(16).background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private func levelItem(_ label: String, _ level: Int) -> some View {
        Button {
            if selectedLevels.contains(level) { selectedLevels.remove(level) }
            else { selectedLevels.insert(level) }
        } label: {
            HStack {
                OTS3LogLevelBadge(level: level, compact: true)
                Text(label)
                if selectedLevels.contains(level) { Image(systemName: "checkmark") }
            }
        }
    }
}

struct OTS3EmptyLogPlaceholder: View {
    @State private var visible = false
    var body: some View {
        VStack(spacing: 0) {
            // R.drawable.anime_blank (no iOS asset) -> SF Symbol stand-in
            Image(systemName: "tray").font(.system(size: 72))
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.6))
                .frame(width: 120, height: 120)
            Spacer().frame(height: 16)
            Text("No Logs").font(.poppins(16, weight: .semibold)) // R.string.no_logs
                .foregroundStyle(OTTheme.onSurfaceVariant)
            Text("Logs will appear here when available") // R.string.logs_empty_message
                .font(.poppins(12)).multilineTextAlignment(.center)
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.7))
        }
        .padding(32).opacity(visible ? 1 : 0)
        .onAppear { withAnimation(.easeIn(duration: 0.4)) { visible = true } }
    }
}

struct OTS3LogEntryItem: View {
    var entry: OTS3LogEntry
    var onCopyLog: ((String) -> Void)? = nil
    @State private var isExpanded = false
    private var levelColor: Color {
        switch entry.level {
        case OTS3LogLevel.error: return .red
        case OTS3LogLevel.warn: return .orange // tertiary
        case OTS3LogLevel.info: return OTTheme.accent // primary
        case OTS3LogLevel.debug: return .teal // secondary
        default: return OTTheme.outline
        }
    }
    private var timeString: String { // DateFormat.format("HH:mm:ss", entry.time)
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: Double(entry.time) / 1000))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 8) {
                    OTS3LogLevelBadge(level: entry.level)
                    Text(timeString).font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
                if let tag = entry.tag, !tag.isBlankOTS3 {
                    Text(tag).font(.poppins(11)).lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(OTTheme.surfaceContainerHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            Text(isExpanded ? entry.message
                             : entry.message.components(separatedBy: "\n").first ?? "")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(levelColor)
                .lineLimit(isExpanded ? nil : 2)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(levelColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture { isExpanded.toggle() } // combinedClickable onClick
        .onLongPressGesture { // onLongClick: copy + log "Copied log to clipboard"
            onCopyLog?(entry.message)
            OTS3GlobalLog.shared.append(level: OTS3LogLevel.info, tag: "DebugSettings",
                                        message: "Copied log to clipboard") // R.string.copied_to_clipboard
        }
    }
}

struct OTS3LogLevelBadge: View {
    var level: Int; var compact: Bool = false
    var body: some View {
        let (color, label): (Color, String) =
            switch level {
            case OTS3LogLevel.verbose: (OTTheme.outline, "V")
            case OTS3LogLevel.debug: (.teal, "D")
            case OTS3LogLevel.info: (OTTheme.accent, "I")
            case OTS3LogLevel.warn: (.orange, "W")
            case OTS3LogLevel.error: (.red, "E")
            default: (OTTheme.outline, "?")
            }
        Text(label).font(.poppins(compact ? 10 : 12, weight: .bold))
            .foregroundStyle(OTTheme.background)
            .frame(width: compact ? 20 : 24, height: compact ? 20 : 24)
            .background(color).clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct OTS3NerdStatsSection: View {
    var provider: () -> OTS3NerdSnapshot?
    @State private var snapshot: OTS3NerdSnapshot? = nil
    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(OTTheme.primaryContainer)
                    Image(systemName: "waveform").foregroundStyle(.white) // R.drawable.graphic_eq
                }.frame(width: 48, height: 48)
                VStack(alignment: .leading) {
                    Text("Nerd Stats").font(.poppins(16, weight: .semibold)) // R.string.nerd_stats
                        .foregroundStyle(.white)
                    Text("Real-time playback statistics") // R.string.real_time_playback_stats
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer()
            }
            Divider().overlay(OTTheme.outline)
            if let snap = snapshot, snap.hasTrack {
                OTS3NerdStatCard(icon: "music.note", label: "Track", // R.string.track_label, R.drawable.music_note
                                 value: snap.trackTitle ?? "No track playing", // R.string.no_track_playing
                                 accentColor: OTTheme.accent)
                if snap.hasFormat {
                    HStack(spacing: 12) {
                        OTS3NerdStatChip(icon: "waveform", label: "Codec", // R.string.codec_label
                            value: snap.mimeType?.components(separatedBy: "/").last?.uppercased()
                                ?? "Unknown codec") // R.string.unknown_codec
                        let bitrateKbps = (snap.bitrate ?? 0) / 1000
                        OTS3NerdStatChip(icon: "gauge.with.needle", label: "Bitrate", // R.string.bitrate_label, R.drawable.speed
                            value: bitrateKbps > 0 ? "\(bitrateKbps) kbps" : "Unknown bitrate") // R.string.unknown_bitrate
                    }
                    HStack(spacing: 12) {
                        let sampleRateKhz = Int((Double(snap.sampleRate ?? 0) / 1000.0).rounded())
                        OTS3NerdStatChip(icon: "waveform.path", label: "Sample Rate", // R.string.sample_rate_label, R.drawable.waves
                            value: sampleRateKhz > 0 ? "\(sampleRateKhz) kHz" : "Unknown sample rate") // R.string.unknown_sample_rate
                        OTS3NerdStatChip(icon: "internaldrive", label: "Content Length", // R.string.content_length_label, R.drawable.storage
                            value: snap.contentLength.map {
                                $0 > 0 ? String(format: "%.2f MB", Double($0) / 1024.0 / 1024.0)
                                       : "Unknown content length" // R.string.unknown_content_length
                            } ?? "Unknown content length")
                    }
                } else {
                    HStack(spacing: 12) {
                        ProgressView().tint(OTTheme.accent)
                        Text("Loading format…").font(.poppins(14)) // R.string.loading_format
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        Spacer()
                    }
                    .padding(16).background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Divider().overlay(OTTheme.outline)
                bufferHealth(snap)
                HStack(spacing: 12) {
                    let stateText: String = switch snap.playbackState {
                        case 1: "IDLE"      // R.string.playback_state_idle
                        case 2: "BUFFERING" // R.string.playback_state_buffering
                        case 3: "READY"     // R.string.playback_state_ready
                        case 4: "ENDED"     // R.string.playback_state_ended
                        default: "UNKNOWN"  // R.string.playback_state_unknown
                    }
                    let stateColor: Color = switch snap.playbackState {
                        case 3: Color(red: 0x43/255, green: 0xB5/255, blue: 0x81/255)
                        case 2: .orange
                        case 1: OTTheme.outline
                        default: .red
                    }
                    OTS3NerdStatChip(icon: "dot.radiowaves.left.and.right", label: "State", // R.string.state_label, R.drawable.status
                                     value: stateText, valueColor: stateColor)
                    OTS3NerdStatChip(icon: "video.slash", label: "Playback Speed", // R.string.playback_speed_label, R.drawable.slow_motion_video
                                     value: "\(snap.playbackSpeed)x")
                }
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "key").font(.system(size: 16)) // R.drawable.token
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        Text("Media ID").font(.poppins(13)) // R.string.media_id_label
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    Spacer()
                    Text(snap.mediaId.map { String($0.prefix(16)) + "..." } ?? "N/A")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.8))
                }
                .padding(12)
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(OTTheme.outline.opacity(0.5), lineWidth: 1))
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "music.note").font(.system(size: 44)) // R.drawable.music_note
                        .foregroundStyle(OTTheme.onSurfaceVariant).opacity(0.5)
                    Text("No track playing").font(.poppins(14)) // R.string.no_track_playing
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity).padding(32)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .padding(20).background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .task { // LaunchedEffect poll every 500ms
            while !Task.isCancelled {
                snapshot = provider()
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    private func bufferHealth(_ snap: OTS3NerdSnapshot) -> some View {
        let bufferDuration = Int((Double(snap.bufferedPosition - snap.currentPosition) / 1000.0).rounded())
        return VStack(spacing: 8) {
            HStack {
                Text("Buffer Health").font(.poppins(13)) // R.string.buffer_health_label
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                Spacer()
                Text("\(snap.bufferPercentage)% (\(bufferDuration) sec ahead)")
                    .font(.system(size: 12, design: .monospaced).weight(.medium))
                    .foregroundStyle(.white)
            }
            ProgressView(value: Double(snap.bufferPercentage) / 100.0) // animateFloatAsState tween(300)
                .tint(snap.bufferPercentage > 70
                      ? Color(red: 0x43/255, green: 0xB5/255, blue: 0x81/255)
                      : snap.bufferPercentage > 30 ? .orange : .red)
                .scaleEffect(y: 2, anchor: .center)
                .animation(.easeInOut(duration: 0.3), value: snap.bufferPercentage)
        }
    }
}

struct OTS3NerdStatCard: View {
    var icon: String; var label: String; var value: String; var accentColor: Color
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(accentColor.opacity(0.2))
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(accentColor)
            }.frame(width: 36, height: 36)
            VStack(alignment: .leading) {
                Text(label).font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                Text(value).font(.poppins(14, weight: .medium)).foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(12).background(accentColor.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct OTS3NerdStatChip: View {
    var icon: String; var label: String; var value: String
    var valueColor: Color = .white
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                Text(label).font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Text(value).font(.system(size: 12, design: .monospaced).weight(.medium))
                .foregroundStyle(valueColor).lineLimit(1)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - DiscordLoginScreen.kt
//
// Android: full-screen WebView -> https://discord.com/login, cookies/storage
// wiped first, JS enabled + DOM storage + zoom; on every non-/login
// discord.com page finish it injects JS that extracts the user token from
// localStorage / webpackChunkdiscord_app getToken() / hidden iframe, retried
// at +1200ms and +3000ms, delivered via the "Android" JS bridge or a JS
// alert; completeLogin() guards re-entry, trims, rejects ""/"null"/"error",
// saves DiscordTokenKey, stops the WebView, loads about:blank, navigateUp().
// BackHandler goes back in WebView history when possible.
// iOS: no WebKit assumed in the assembled imports, and Discord blocks
// embedded-webview token scraping inconsistently — so the login page opens
// via openURL and the token is pasted, run through the identical
// completeLogin validation. Parent can inject onRequestWebLogin to present
// a WKWebView wrapper and feed tokens into completeLogin(token:).

struct OTS3DiscordLoginView: View {
    var onNavigateUp: () -> Void = {}
    var onBackToMain: () -> Void = {}
    var onRequestWebLogin: ((@escaping (String) -> Void) -> Void)? = nil
    @Environment(\.openURL) private var openURL
    @AppStorage("discordToken") private var discordToken = "" // DiscordTokenKey
    @State private var isCompleting = false
    @State private var pastedToken = ""

    /// JS cleanToken(): strip one pair of surrounding double quotes.
    static func cleanToken(_ t: String?) -> String? {
        guard let t else { return nil }
        var s = t
        if s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") {
            s = String(s.dropFirst().dropLast())
        }
        return s
    }
    /// JS send(): accept only non-empty, non-"null", non-"error".
    static func isAcceptableToken(_ t: String?) -> Bool {
        guard let s = cleanToken(t) else { return false }
        return !s.isEmpty && s != "null" && s != "error"
    }

    func completeLogin(token: String) {
        if isCompleting { return }
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "null" || trimmed == "error" { return }
        isCompleting = true
        discordToken = trimmed
        pastedToken = ""
        onNavigateUp() // webView.stopLoading(); loadUrl("about:blank"); navigateUp()
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right.fill") // R.drawable.discord
                .font(.system(size: 56)).foregroundStyle(OTTheme.accent)
            Text("Log in").font(.poppins(22, weight: .semibold)) // R.string.action_login
                .foregroundStyle(.white)
            Text("Discord login opens in your browser on iOS. After logging in, paste your token below — it is stored only on this device.")
                .font(.poppins(13)).multilineTextAlignment(.center)
                .foregroundStyle(OTTheme.onSurfaceVariant)
            Button {
                if let onRequestWebLogin {
                    onRequestWebLogin { token in completeLogin(token: token) }
                } else if let url = URL(string: "https://discord.com/login") {
                    openURL(url) // loadUrl("https://discord.com/login")
                }
            } label: {
                Text("Log in").font(.poppins(15, weight: .semibold)) // R.string.action_login
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent).tint(OTTheme.accent)
            .disabled(isCompleting)
            SecureField("Token", text: $pastedToken)
                .font(.poppins(15)).foregroundStyle(.white)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .padding(12).background(OTTheme.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Button {
                if let cleaned = Self.cleanToken(pastedToken) {
                    completeLogin(token: cleaned)
                }
            } label: {
                Text("Save").font(.poppins(15, weight: .semibold)) // R.string.save
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.bordered).tint(OTTheme.accent)
            .disabled(isCompleting || !Self.isAcceptableToken(pastedToken))
            if !discordToken.isEmpty {
                Text("Token saved").font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background)
        .navigationTitle("Log in") // R.string.action_login
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) {
            Button(action: onNavigateUp) {
                Image(systemName: "arrow.left").foregroundStyle(.white) }
                .simultaneousGesture(LongPressGesture().onEnded { _ in onBackToMain() })
        } }
    }
}

// SettingsA_part4.swift — LINE-BY-LINE Android (Compose) -> iOS 17 SwiftUI port.
// Parent assembles: adds imports (SwiftUI; Combine for ObservableObject/@Published).
// Sources (read fully): ui/screens/settings/DiscordSettings.kt (1005),
//   DiscordSocialLoginScreen.kt (491), IntegrationScreen.kt (140),
//   LastFMSettings.kt (533), ListenBrainzManager.kt (177).
// Every row: same title/order/options/@AppStorage key/default as Android.
// R.string.* resolved from res/values/{strings,opentune_strings,app_name}.xml;
// the resource name is kept in a comment beside each literal.
// OTTheme tokens + Font.poppins (Theme.swift). All types prefixed OTS4.
// Nav/player/KizzyRPC/DiscordPresenceManager/LastFM deps are injected closures
// with defaults; routes passed verbatim ("settings/discord", ...).
// iOS-impossible: Discord Social SDK (no iOS partner SDK in this build) ->
// isSdkConfigured/isSdkAvailable default false, sign-in disabled + caption,
// mirroring Android's own unavailable branch. No embedded secrets copied:
// tokens/session keys are only read from @AppStorage at runtime.
// LocalPlayerAwareWindowInsets -> bottom padding 168 (toolbar 72+12, mini
// player 64+spacing) + safe area; TopAppBar back long-press -> backToMain.

// MARK: - Shared OTS4 models & rows (ui/component Preference* replicas)

/// db/entities/Song flattened for preview + ListenBrainz (song.song.*,
/// song.artists[], song.album?.*). duration = SongEntity.duration (seconds).
struct OTS4Song: Identifiable, Hashable {
    var id: String
    var title: String
    var artistNames: [String] = []
    var artistIds: [String?] = []
    var artistThumbnailUrls: [String?] = []
    var albumTitle: String? = nil        // album?.title
    var albumName: String? = nil         // song.albumName
    var albumPlaylistId: String? = nil   // album?.playlistId
    var thumbnailUrl: String? = nil      // song.thumbnailUrl
    var durationSeconds: Int = 0         // song.duration
}

/// DiscordSettings.kt: enum class ActivitySource { ARTIST, ALBUM, SONG, APP }
/// Stored via rememberEnumPreference as the enum name string.
enum OTS4ActivitySource: String, CaseIterable, Hashable {
    case artist = "ARTIST"
    case album = "ALBUM"
    case song = "SONG"
    case app = "APP"
    /// valueText = { it.name.lowercase().replaceFirstChar(Char::titlecase) }
    var label: String { rawValue.lowercased().capitalized }
}

/// utils/makeTimeString: m:ss, h:mm:ss past an hour.
func ots4MakeTimeString(_ millis: Int64) -> String {
    let totalSeconds = max(0, millis / 1000)
    let h = totalSeconds / 3600, m = (totalSeconds % 3600) / 60, s = totalSeconds % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%d:%02d", m, s)
}

/// ui/component/PreferenceGroupTitle.kt
struct OTS4GroupTitle: View {
    var title: String
    var body: some View {
        Text(title)
            .font(.poppins(14, weight: .semibold))
            .foregroundStyle(OTTheme.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 6)
    }
}

/// ui/component/IconContainer.kt: icon in a tinted rounded container.
struct OTS4IconContainer: View {
    var systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 18))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// ui/component/PreferenceEntry.kt (title/description/icon/trailing/onClick).
struct OTS4Entry<Trailing: View>: View {
    var title: String
    var description: String? = nil
    var icon: String? = nil
    var titleAlpha: Double = 1
    var isEnabled: Bool = true
    var action: (() -> Void)? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        Group {
            if let action {
                Button { action() } label: { rowContent }
                    .buttonStyle(.plain)
            } else {
                rowContent
            }
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
    }

    private var rowContent: some View {
            HStack(spacing: 16) {
                if let icon { OTS4IconContainer(systemName: icon) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.poppins(16))
                        .foregroundStyle(.white)
                        .opacity(titleAlpha)
                        .multilineTextAlignment(.leading)
                    if let description {
                        Text(description)
                            .font(.poppins(13))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
    }
}

extension OTS4Entry where Trailing == EmptyView {
    init(title: String, description: String? = nil, icon: String? = nil,
         titleAlpha: Double = 1, isEnabled: Bool = true,
         action: (() -> Void)? = nil) {
        self.init(title: title, description: description, icon: icon,
                  titleAlpha: titleAlpha, isEnabled: isEnabled,
                  action: action, trailing: { EmptyView() })
    }
}

/// ui/component/SwitchPreference.kt
struct OTS4SwitchPreference: View {
    var title: String
    var description: String? = nil
    var icon: String? = nil
    @Binding var checked: Bool
    var isEnabled: Bool = true

    var body: some View {
        HStack(spacing: 16) {
            if let icon { OTS4IconContainer(systemName: icon) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(16)).foregroundStyle(.white)
                if let description {
                    Text(description)
                        .font(.poppins(13))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $checked)
                .labelsHidden()
                .tint(OTTheme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

/// ui/component/ListPreference.kt + EnumListPreference.kt: row showing the
/// selected value's text; tap opens the option list (Android: dialog/sheet).
struct OTS4ListPreference: View {
    var title: String
    var icon: String? = nil
    @Binding var selectedValue: String
    var values: [String]
    var valueText: (String) -> String
    @State private var showOptions = false

    var body: some View {
        OTS4Entry(title: title, description: valueText(selectedValue), icon: icon) {
            showOptions = true
        }
        .sheet(isPresented: $showOptions) {
            NavigationStack {
                List(values, id: \.self) { value in
                    Button {
                        selectedValue = value
                        showOptions = false
                    } label: {
                        HStack {
                            Text(valueText(value))
                                .font(.poppins(16))
                                .foregroundStyle(.white)
                            Spacer()
                            if value == selectedValue {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(OTTheme.accent)
                            }
                        }
                    }
                }
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // R.string.cancel = "Cancel"
                        Button("Cancel") { showOptions = false }
                    }
                }
                .otBackground()
            }
            .presentationDetents([.medium, .large])
        }
    }
}

/// ui/component/EditTextPreference.kt / TextFieldDialog.kt: row showing the
/// current value; tap opens a single-line editor validated by isInputValid.
struct OTS4EditTextPreference: View {
    var title: String
    var icon: String? = nil
    @Binding var value: String
    var isInputValid: (String) -> Bool = { _ in true }
    var extraInfo: String? = nil  // TextFieldDialog extraContent InfoLabel
    @State private var showEditor = false
    @State private var draft = ""

    var body: some View {
        OTS4Entry(title: title,
                  description: value.isEmpty ? nil : value,
                  icon: icon) {
            draft = value
            showEditor = true
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                Form {
                    TextField(title, text: $draft)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if let extraInfo {
                        // ui/component/InfoLabel.kt
                        Label(extraInfo, systemImage: "info.circle")
                            .font(.poppins(13))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showEditor = false } // R.string.cancel
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("OK") {  // android.R.string.ok
                            value = draft
                            showEditor = false
                        }
                        .disabled(!isInputValid(draft))
                    }
                }
                .otBackground()
            }
            .presentationDetents([.medium])
        }
    }
}

/// TopAppBar: back (tap = navigateUp, long-press = backToMain) + title +
/// optional trailing actions (DiscordSettings overflow menu).
struct OTS4TopBar<Trailing: View>: View {
    var title: String
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "chevron.left")  // R.drawable.arrow_back
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .onTapGesture { onBack() }
                .onLongPressGesture { onBackToMain() }
            Text(title)
                .font(.poppins(20, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}

extension OTS4TopBar where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void = {},
         onBackToMain: @escaping () -> Void = {}) {
        self.init(title: title, onBack: onBack, onBackToMain: onBackToMain,
                  trailing: { EmptyView() })
    }
}

// MARK: - DiscordSettings.kt

/// DiscordSettings(navController, scrollBehavior). LocalPlayerConnection ->
/// injected song/position/isPlaying; playerConnection == null early-return
/// has no iOS equivalent (preview simply shows placeholders).
struct OTS4DiscordSettingsView: View {
    /// Which backend actually sends presence updates — mirrors
    /// [DiscordSocialSdkEnabledKey]. private enum class DiscordAuthMethod
    enum OTS4AuthMethod: String { case official = "OFFICIAL", legacy = "LEGACY" }

    var song: OTS4Song? = nil                       // currentSong
    var positionMs: Int64 = 0                       // player.currentPosition
    var isPlaying: Bool = false                     // player.isPlaying
    var playbackReady: Bool = false                 // playbackState == STATE_READY
    var playWhenReady: Bool = false
    /// DiscordSocialSdkBridge.isConfigured — false on iOS (SDK unavailable).
    var isSdkConfigured: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    /// KizzyRPC.getUserInfo(token) -> (username, name); nil on failure.
    var fetchUserInfo: ((String) async -> (username: String, name: String)?)? = nil
    /// DiscordPresenceManager.updatePresence(...) -> success (snackbar).
    var refreshPresence: (() async -> Bool)? = nil
    /// DiscordPresenceManager.stop()
    var stopPresence: () -> Void = {}
    /// ArtworkStorage.removeBySongId(context, songId)
    var removeArtwork: (String) -> Void = { _ in }

    @AppStorage("discordToken") private var discordToken = ""              // DiscordTokenKey
    @AppStorage("discordUsername") private var discordUsername = ""        // DiscordUsernameKey
    @AppStorage("discordName") private var discordName = ""                // DiscordNameKey
    @AppStorage("discordInfoDismissed") private var infoDismissed = false   // DiscordInfoDismissedKey
    @AppStorage("discordSocialSdkEnabled") private var socialSdkEnabled = false // DiscordSocialSdkEnabledKey
    @AppStorage("discordSocialSdkLinked") private var socialSdkLinked = false   // DiscordSocialSdkLinkedKey
    @AppStorage("discordRPCEnable") private var discordRPC = true           // EnableDiscordRPCKey, default true
    @AppStorage("discordLargeImageType") private var largeImageType = "thumbnail"   // DiscordLargeImageTypeKey
    @AppStorage("discordLargeImageCustomUrl") private var largeImageCustomUrl = ""   // DiscordLargeImageCustomUrlKey
    @AppStorage("discordSmallImageType") private var smallImageType = "artist"       // DiscordSmallImageTypeKey
    @AppStorage("discordSmallImageCustomUrl") private var smallImageCustomUrl = ""   // DiscordSmallImageCustomUrlKey
    @AppStorage("discordActivityType") private var activityType = "LISTENING"        // DiscordActivityTypeKey
    @AppStorage("discordShowWhenPaused") private var showWhenPaused = false          // DiscordShowWhenPausedKey
    @AppStorage("discordPresenceStatus") private var activityStatus = "online"       // DiscordPresenceStatusKey
    @AppStorage("discordActivityPlatform") private var platform = "desktop"          // DiscordActivityPlatformKey
    // Inline stringPreferencesKey("discordPresenceIntervalPreset"), default "20s"
    @AppStorage("discordPresenceIntervalPreset") private var intervalPreset = "20s"
    @AppStorage("discordPresenceIntervalValue") private var intervalValue = 30       // DiscordPresenceIntervalValueKey
    @AppStorage("discordPresenceIntervalUnit") private var intervalUnit = "S"        // DiscordPresenceIntervalUnitKey
    @AppStorage("discordActivityName") private var nameSourceRaw = "APP"            // DiscordActivityNameKey, ActivitySource.APP
    @AppStorage("discordActivityDetails") private var detailsSourceRaw = "SONG"      // DiscordActivityDetailsKey, ActivitySource.SONG
    @AppStorage("discordActivityState") private var stateSourceRaw = "ARTIST"        // DiscordActivityStateKey, ActivitySource.ARTIST
    @AppStorage("discordLargeTextSource") private var largeTextSource = "album"      // DiscordLargeTextSourceKey
    @AppStorage("discordLargeTextCustom") private var largeTextCustom = ""           // DiscordLargeTextCustomKey
    @AppStorage("discordActivityButton1Label") private var button1Label = "Listen on YouTube Music" // DiscordActivityButton1LabelKey
    @AppStorage("discordActivityButton1Enabled") private var button1Enabled = true   // DiscordActivityButton1EnabledKey
    @AppStorage("discordActivityButton2Label") private var button2Label = "Go to OpenTune"           // DiscordActivityButton2LabelKey
    @AppStorage("discordActivityButton2Enabled") private var button2Enabled = true   // DiscordActivityButton2EnabledKey
    // Read in Android's Preview section but only used inside RichPresence
    // (which re-reads them); kept here for key parity:
    // discordActivityButton1UrlSource="songurl", discordActivityButton1CustomUrl="",
    // discordActivityButton2UrlSource="custom",
    // discordActivityButton2CustomUrl="https://codeberg.org/Arturo254/OpenTune"

    @State private var authMethodOverride: OTS4AuthMethod? = nil
    @State private var showLogoutConfirm = false
    @State private var isRefreshing = false
    @State private var snackbarMessage: String? = nil

    private var isLegacyLoggedIn: Bool { !discordToken.isEmpty }
    /// remember(socialSdkEnabled, isSdkConfigured) initial authMethod.
    private var authMethod: OTS4AuthMethod {
        authMethodOverride ?? ((socialSdkEnabled && isSdkConfigured) ? .official : .legacy)
    }
    private var isLoggedIn: Bool {
        authMethod == .official ? socialSdkLinked : isLegacyLoggedIn
    }
    private var nameSource: OTS4ActivitySource { OTS4ActivitySource(rawValue: nameSourceRaw) ?? .app }
    private var detailsSource: OTS4ActivitySource { OTS4ActivitySource(rawValue: detailsSourceRaw) ?? .song }
    private var stateSource: OTS4ActivitySource { OTS4ActivitySource(rawValue: stateSourceRaw) ?? .artist }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // TopAppBar title R.string.discord_integration = "Discord Integration"
                OTS4TopBar(title: "Discord Integration", onBack: onBack, onBackToMain: onBackToMain) {
                    Menu {
                        Button {
                            onNavigate("settings/discord/experimental")
                        } label: {
                            // R.string.experiment_settings / R.drawable.experiment
                            Label("Experimental Settings", systemImage: "testtube.2")
                        }
                    } label: {
                        Image(systemName: "ellipsis")  // R.drawable.more_vert
                            .font(.system(size: 20))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                }
                ScrollView {
                    VStack(spacing: 0) {
                        infoCard
                        accountSection
                        optionsSection
                        contentSection
                        imageOptionsSection
                        buttonsSection
                        previewSection
                    }
                    .padding(.bottom, 168)
                }
            }
            if let snackbarMessage {
                Text(snackbarMessage)  // SnackbarHost: "Refreshed!" / "Refresh failed"
                    .font(.poppins(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 180)
                    .transition(.opacity)
            }
        }
        .otBackground()
        // LaunchedEffect(discordToken): KizzyRPC.getUserInfo -> username/name
        .task(id: discordToken) {
            guard !discordToken.isEmpty, let fetchUserInfo else { return }
            if let info = await fetchUserInfo(discordToken) {
                discordUsername = info.username
                discordName = info.name
            }
        }
        // LaunchedEffect(discordToken, discordRPC, socialSdkEnabled,
        // socialSdkLinked): RPC on + logged in -> MusicService handles start;
        // otherwise DiscordPresenceManager.stop()
        .task(id: "\(discordToken)|\(discordRPC)|\(socialSdkEnabled)|\(socialSdkLinked)|\(isLoggedIn)") {
            if !(discordRPC && isLoggedIn) { stopPresence() }
        }
        // LaunchedEffect(largeImageType, smallImageType):
        // ArtworkStorage.removeBySongId(context, song?.song?.id ?: return)
        .task(id: "\(largeImageType)|\(smallImageType)") {
            if let id = song?.id { removeArtwork(id) }
        }
    }

    // AnimatedVisibility(visible = !infoDismissed) info Card
    @ViewBuilder private var infoCard: some View {
        if !infoDismissed {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "info.circle")  // R.drawable.info
                    .foregroundStyle(.white)
                    .padding(16)
                // R.string.discord_information
                Text("OpenTune uses the KizzyRPC library to set your Discord account's status. This involves using the Discord Gateway connection, which may be considered a violation of Discord's TOS. However, there are no known cases of user accounts being suspended for this reason. Use at your own risk.\nOpenTune will only extract your token, and everything else is stored locally.")
                    .font(.poppins(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                HStack {
                    Spacer()
                    Button("Dismiss") { infoDismissed = true }  // R.string.dismiss
                        .font(.poppins(14, weight: .semibold))
                        .foregroundStyle(OTTheme.accent)
                        .padding(16)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surfaceContainerHigh)  // surfaceVariant
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(16)
        }
    }

    // ── Sign-in ── PreferenceGroupTitle R.string.account = "Account"
    @ViewBuilder private var accountSection: some View {
        OTS4GroupTitle(title: "Account")
        OTS4ListPreference(
            title: "Sign-in method",  // R.string.discord_sign_in_method
            icon: "message.fill",     // R.drawable.discord
            selectedValue: Binding(
                get: { authMethod.rawValue },
                set: { raw in
                    let method = OTS4AuthMethod(rawValue: raw) ?? .legacy
                    authMethodOverride = method
                    socialSdkEnabled = method == .official
                }),
            values: [OTS4AuthMethod.official.rawValue, OTS4AuthMethod.legacy.rawValue],
            valueText: { raw in
                switch OTS4AuthMethod(rawValue: raw) ?? .legacy {
                case .official:
                    // R.string.discord_sign_in_method_official /
                    // R.string.discord_social_sdk_unavailable
                    return isSdkConfigured ? "Official (recommended)" : "Official SDK (Unavailable)"
                case .legacy:
                    return "Legacy (account token)"  // R.string.discord_sign_in_method_legacy
                }
            })
        if !isSdkConfigured && authMethod == .official {
            VStack(alignment: .leading, spacing: 4) {
                Text("Official SDK (Unavailable)")  // R.string.discord_social_sdk_unavailable
                    .font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                // R.string.discord_social_sdk_unavailable_desc
                Text("The official Discord Social SDK is not included or configured in this build. Please use the Legacy sign-in method, or build OpenTune from source with discord_partner_sdk.aar and DISCORD_SOCIAL_SDK_CLIENT_ID.")
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                Text("Not available on iOS.")  // iOS-impossible caption
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                Button {
                    authMethodOverride = .legacy
                    socialSdkEnabled = false
                } label: {
                    // R.string.discord_social_sdk_switch_to_legacy
                    Text("Use Legacy Sign-In").font(.poppins(14, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.red.opacity(0.18))  // errorContainer
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
        if authMethod == .legacy {
            // R.string.discord_sign_in_method_legacy_warning
            Text("Uses your Discord account token directly — against Discord's ToS and carries a ban risk. Prefer Official above unless you need it.")
                .font(.poppins(12))
                .foregroundStyle(Color.red)  // colorScheme.error
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 4)
        }
        if authMethod == .official {
            OTS4Entry(
                // R.string.discord_social_sdk_linked / _unavailable / not_logged_in
                title: socialSdkLinked ? "Signed in with Discord."
                    : (!isSdkConfigured ? "Official SDK (Unavailable)" : "Not logged in"),
                icon: "message.fill",
                titleAlpha: socialSdkLinked ? 1 : 0.5) {
                Button {
                    onNavigate("settings/discord/social_login")
                } label: {
                    // R.string.action_logout / R.string.action_login
                    Text(socialSdkLinked ? "Log out" : "Log in")
                        .font(.poppins(14, weight: .semibold))
                }
                .buttonStyle(.bordered)
            }
        } else {
            OTS4Entry(
                title: isLegacyLoggedIn ? discordName : "Not logged in",  // R.string.not_logged_in
                description: discordUsername.isEmpty ? nil : "@\(discordUsername)",
                icon: "message.fill",
                titleAlpha: isLegacyLoggedIn ? 1 : 0.5) {
                if isLegacyLoggedIn {
                    Button { showLogoutConfirm = true } label: {
                        Text("Log out").font(.poppins(14, weight: .semibold))  // R.string.action_logout
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button { onNavigate("settings/discord/login") } label: {
                        Text("Log in").font(.poppins(14, weight: .semibold))  // R.string.action_login
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        // Logout AlertDialog
        Color.clear.frame(height: 0)
            .alert("Confirm logout", isPresented: $showLogoutConfirm) {  // R.string.logout_confirm_title
                Button("Log out", role: .destructive) {  // R.string.logout_confirm_yes
                    discordName = ""
                    discordToken = ""
                    discordUsername = ""
                }
                Button("Cancel", role: .cancel) {}  // R.string.logout_confirm_no
            } message: {
                Text("Are you sure you want to log out of Discord?.")  // R.string.logout_confirm_message
            }
    }

    // ── Rich Presence ── PreferenceGroupTitle R.string.options = "Options"
    @ViewBuilder private var optionsSection: some View {
        OTS4GroupTitle(title: "Options")
        OTS4SwitchPreference(
            title: "Enable Rich Presence",  // R.string.enable_discord_rpc
            checked: $discordRPC,
            isEnabled: isLoggedIn)
        OTS4Entry(
            title: "Refresh",  // R.string.refresh
            description: "Manually refresh Discord Rich Presence",  // R.string.description_refresh
            icon: "arrow.triangle.2.circlepath",  // R.drawable.update
            isEnabled: discordRPC) {
            if isRefreshing {
                ProgressView().frame(width: 28, height: 28)
            } else {
                Button {
                    Task {
                        isRefreshing = true
                        let success = await refreshPresence?() ?? false
                        isRefreshing = false
                        withAnimation { snackbarMessage = success ? "Refreshed!" : "Refresh failed" }
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        withAnimation { snackbarMessage = nil }
                    }
                } label: {
                    Text("Refresh").font(.poppins(14, weight: .semibold))  // R.string.refresh
                }
                .buttonStyle(.bordered)
                .disabled(!discordRPC)
            }
        }
        OTS4ListPreference(
            title: "Activity type",  // R.string.discord_activity_type
            icon: "message.fill",
            selectedValue: $activityType,
            values: ["PLAYING", "STREAMING", "LISTENING", "WATCHING", "COMPETING"],
            valueText: { $0.lowercased().capitalized })
        OTS4SwitchPreference(
            title: "Show RPC when paused",  // R.string.discord_show_when_paused
            // R.string.discord_show_when_paused_desc
            description: "If enabled, Rich Presence will remain visible while paused with a pause icon. If disabled, RPC will disappear when paused.",
            icon: "pause.fill",  // R.drawable.ic_pause_white
            checked: $showWhenPaused)
        // Legacy-only knobs (AnimatedVisibility authMethod == LEGACY): the
        // official SDK path doesn't spoof online status / client platform.
        if authMethod == .legacy {
            OTS4ListPreference(
                title: "Activity Status",  // R.string.activity_status
                icon: "circle.fill",       // R.drawable.status
                selectedValue: $activityStatus,
                values: ["online", "dnd", "idle", "streaming"],
                valueText: { $0 == "dnd" ? "Do Not Disturb" : $0.capitalized })
            OTS4ListPreference(
                title: "Platform",  // R.string.platform_status
                icon: "desktopcomputer",  // R.drawable.desktop_windows
                selectedValue: $platform,
                values: ["android", "desktop", "web"],
                valueText: { $0.capitalized })
        }
        OTS4ListPreference(
            title: "Presence Update Interval",  // R.string.update_interval
            icon: "timer",                     // R.drawable.timer
            selectedValue: $intervalPreset,
            values: ["20s", "50s", "1m", "5m", "Custom", "Disabled"],
            valueText: { $0 })
        if intervalPreset == "Custom" {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Value").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    TextField("Value", text: Binding(
                        get: { String(intervalValue) },
                        set: { text in
                            if let number = Int(text) {
                                intervalValue = (intervalUnit == "S" && number < 30) ? 30 : number
                            }
                        }))
                        .keyboardType(.numberPad)
                        .font(.poppins(16)).foregroundStyle(.white)
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(OTTheme.outline, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Unit").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Menu {
                        ForEach([("S", "Seconds"), ("M", "Minutes"), ("H", "Hours")], id: \.0) { code, label in
                            Button(label) {
                                if code == "S" && intervalValue < 30 { intervalValue = 30 }
                                intervalUnit = code
                            }
                        }
                    } label: {
                        HStack {
                            Text(intervalUnit == "M" ? "Minutes" : intervalUnit == "H" ? "Hours" : "Seconds")
                                .font(.poppins(16)).foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        .padding(12)
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(OTTheme.outline, lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    // ── Content ── R.string.discord_section_content = "Content"
    @ViewBuilder private var contentSection: some View {
        OTS4GroupTitle(title: "Content")
        // EnumListPreference over ActivitySource.entries (ARTIST, ALBUM, SONG, APP)
        OTS4ListPreference(
            title: "Activity name",  // R.string.discord_activity_name
            icon: "textformat",      // R.drawable.text_fields
            selectedValue: $nameSourceRaw,
            values: OTS4ActivitySource.allCases.map(\.rawValue),
            valueText: { OTS4ActivitySource(rawValue: $0)?.label ?? $0 })
        OTS4ListPreference(
            title: "Activity details",  // R.string.discord_activity_details
            icon: "textformat",
            selectedValue: $detailsSourceRaw,
            values: OTS4ActivitySource.allCases.map(\.rawValue),
            valueText: { OTS4ActivitySource(rawValue: $0)?.label ?? $0 })
        OTS4ListPreference(
            title: "Activity state",  // R.string.discord_activity_state
            icon: "textformat",
            selectedValue: $stateSourceRaw,
            values: OTS4ActivitySource.allCases.map(\.rawValue),
            valueText: { OTS4ActivitySource(rawValue: $0)?.label ?? $0 })
    }

    // R.string.discord_image_options = "Image Options"
    @ViewBuilder private var imageOptionsSection: some View {
        OTS4GroupTitle(title: "Image Options")
        OTS4ListPreference(
            title: "Large Image",  // R.string.large_image
            icon: "photo",         // R.drawable.image
            selectedValue: $largeImageType,
            values: ["thumbnail", "artist", "appicon", "custom"],
            valueText: { $0 == "appicon" ? "App Icon" : $0.capitalized })
        if largeImageType == "custom" {
            OTS4EditTextPreference(
                title: "Large image custom URL",  // R.string.large_image_custom_url
                icon: "link",                     // R.drawable.link
                value: $largeImageCustomUrl)
        }
        OTS4ListPreference(
            title: "Large Text",  // R.string.large_text
            icon: "textformat",
            selectedValue: $largeTextSource,
            values: ["song", "artist", "album", "app", "custom", "dontshow"],
            valueText: {
                switch $0 {
                case "song": return "Song name"
                case "artist": return "Artist name"
                case "album": return "Album name"
                case "app": return "App name"
                case "custom": return "Custom text"
                case "dontshow": return "Don't show"
                default: return $0
                }
            })
        if largeTextSource == "custom" {
            OTS4EditTextPreference(
                title: "Custom Large Text",  // R.string.custom_large_text
                icon: "textformat",
                value: $largeTextCustom)
        }
        OTS4ListPreference(
            title: "Small Image",  // R.string.small_image
            icon: "photo",
            selectedValue: $smallImageType,
            values: ["thumbnail", "artist", "appicon", "custom", "dontshow"],
            valueText: {
                switch $0 {
                case "appicon": return "App Icon"
                case "dontshow": return "Don't show"
                default: return $0.capitalized
                }
            })
        if smallImageType == "custom" {
            OTS4EditTextPreference(
                title: "Small image custom URL",  // R.string.small_image_custom_url
                icon: "link",
                value: $smallImageCustomUrl)
        }
    }

    // ── Buttons ── R.string.discord_section_buttons = "Buttons"
    @ViewBuilder private var buttonsSection: some View {
        OTS4GroupTitle(title: "Buttons")
        OTS4SwitchPreference(
            title: button1Label.isEmpty ? "Button 1" : button1Label,
            checked: $button1Enabled)
        if button1Enabled {
            OTS4EditTextPreference(
                title: "Button 1 label",  // R.string.discord_activity_button1_label
                value: $button1Label)
        }
        OTS4SwitchPreference(
            title: button2Label.isEmpty ? "Button 2" : button2Label,
            checked: $button2Enabled)
        if button2Enabled {
            OTS4EditTextPreference(
                title: "Button 2 label",  // R.string.discord_activity_button2_label
                value: $button2Label)
        }
    }

    // ── Preview ── R.string.preview = "Preview"
    // Android also computes playerIsPlayingForPreview (playWhenReady &&
    // STATE_READY) but passes player.isPlaying to RichPresence; same here.
    @ViewBuilder private var previewSection: some View {
        OTS4GroupTitle(title: "Preview")
        OTS4RichPresenceView(
            song: song,
            currentPlaybackTimeMillis: positionMs,
            nameSource: nameSource,
            detailsSource: detailsSource,
            stateSource: stateSource,
            activityType: activityType,
            largeImageType: largeImageType,
            largeImageCustomUrl: largeImageCustomUrl,
            smallImageType: smallImageType,
            smallImageCustomUrl: smallImageCustomUrl,
            button1Enabled: button1Enabled,
            button2Enabled: button2Enabled,
            isPlaying: isPlaying)
    }
}

/// EditablePreference(title, iconRes, value, defaultValue, onValueChange,
/// description): thin EditTextPreference wrapper used by DiscordExperimental.
/// iconRes (Android drawable id) -> SF Symbol name; defaultValue/description
/// are unused by the Android body, kept for signature parity.
struct OTS4EditablePreference: View {
    var title: String
    var iconSystemName: String
    @Binding var value: String
    var defaultValue: String = ""
    var description: String? = nil

    var body: some View {
        OTS4EditTextPreference(title: title, icon: iconSystemName, value: $value)
    }
}

/// RichPresence(song, currentPlaybackTimeMillis, nameSource, detailsSource,
/// stateSource, activityType, largeImageType, largeImageCustomUrl,
/// smallImageType, smallImageCustomUrl, button1Enabled, button2Enabled,
/// isPlaying). Button labels/URL sources + large-text prefs are re-read here
/// exactly as Android does (shadowing the parameters for the enabled flags).
/// detailsSource is accepted but unused by the Android preview body.
struct OTS4RichPresenceView: View {
    var song: OTS4Song? = nil
    var currentPlaybackTimeMillis: Int64 = 0
    var nameSource: OTS4ActivitySource = .app
    var detailsSource: OTS4ActivitySource = .song
    var stateSource: OTS4ActivitySource = .artist
    var activityType: String = "LISTENING"
    var largeImageType: String = "thumbnail"
    var largeImageCustomUrl: String = ""
    var smallImageType: String = "artist"
    var smallImageCustomUrl: String = ""
    var button1EnabledParam: Bool = true
    var button2EnabledParam: Bool = true
    var isPlaying: Bool = false

    init(song: OTS4Song? = nil, currentPlaybackTimeMillis: Int64 = 0,
         nameSource: OTS4ActivitySource = .app,
         detailsSource: OTS4ActivitySource = .song,
         stateSource: OTS4ActivitySource = .artist,
         activityType: String = "LISTENING",
         largeImageType: String = "thumbnail", largeImageCustomUrl: String = "",
         smallImageType: String = "artist", smallImageCustomUrl: String = "",
         button1Enabled: Bool = true, button2Enabled: Bool = true,
         isPlaying: Bool = false) {
        self.song = song
        self.currentPlaybackTimeMillis = currentPlaybackTimeMillis
        self.nameSource = nameSource
        self.detailsSource = detailsSource
        self.stateSource = stateSource
        self.activityType = activityType
        self.largeImageType = largeImageType
        self.largeImageCustomUrl = largeImageCustomUrl
        self.smallImageType = smallImageType
        self.smallImageCustomUrl = smallImageCustomUrl
        self.button1EnabledParam = button1Enabled
        self.button2EnabledParam = button2Enabled
        self.isPlaying = isPlaying
    }

    @Environment(\.openURL) private var openURL
    @AppStorage("discordActivityButton1Label") private var button1Label = "Listen on YouTube Music"
    @AppStorage("discordActivityButton1Enabled") private var button1Enabled = true
    @AppStorage("discordActivityButton2Label") private var button2Label = "Go to OpenTune"
    @AppStorage("discordActivityButton2Enabled") private var button2Enabled = true
    @AppStorage("discordActivityButton1UrlSource") private var button1UrlSource = "songurl"
    @AppStorage("discordActivityButton1CustomUrl") private var button1CustomUrl = ""
    @AppStorage("discordActivityButton2UrlSource") private var button2UrlSource = "custom"
    @AppStorage("discordActivityButton2CustomUrl") private var button2CustomUrl = "https://codeberg.org/Arturo254/OpenTune"
    @AppStorage("discordLargeTextSource") private var largeTextSource = "album"
    @AppStorage("discordLargeTextCustom") private var largeTextCustom = ""

    private func resolveUrl(source: String, song: OTS4Song?, custom: String) -> String? {
        switch source.lowercased() {
        case "songurl": return song.map { "https://music.youtube.com/watch?v=\($0.id)" }
        case "artisturl":
            guard let id = song?.artistIds.first ?? nil else { return nil }
            return "https://music.youtube.com/channel/\(id)"
        case "albumurl":
            guard let id = song?.albumPlaylistId else { return nil }
            return "https://music.youtube.com/playlist?list=\(id)"
        case "custom": return custom.isEmpty ? nil : custom
        default: return nil
        }
    }

    private var previewLargeText: String? {
        switch largeTextSource {
        case "song": return song?.title ?? "Song name"
        case "artist": return song?.artistNames.first ?? "Artist"
        case "album": return song?.albumName ?? song?.albumTitle ?? "Album"
        case "app": return "OpenTune PC"  // R.string.app_name
        case "custom": return largeTextCustom.isEmpty ? "Custom text" : largeTextCustom
        case "dontshow": return nil
        default: return song?.albumName ?? song?.albumTitle
        }
    }

    private var activityVerb: String {
        switch activityType.uppercased() {
        case "PLAYING": return "Playing"
        case "LISTENING": return "Listening to"
        case "WATCHING": return "Watching"
        case "STREAMING": return "Streaming"
        case "COMPETING": return "Competing in"
        default: return activityType.capitalized
        }
    }

    private var previewTitle: String {
        switch nameSource {
        case .artist: return "\(activityVerb) \(song?.artistNames.first ?? "Artist")"
        case .album: return "\(activityVerb) \(song?.albumTitle ?? song?.albumName ?? "Album")"
        case .song: return "\(activityVerb) \(song?.title ?? "Song")"
        case .app: return "\(activityVerb) OpenTune"
        }
    }

    private var previewState: String {
        switch stateSource {
        case .artist:
            return song.map { $0.artistNames.joined(separator: ", ") } ?? "Artist"
        case .album:
            return song?.albumName ?? song?.albumTitle ?? song?.title ?? "Unknown Album"
        case .song: return song?.title ?? "Song"
        case .app: return "OpenTune PC"  // R.string.app_name
        }
    }

    private var largeImageModel: String? {
        let appIcon = "https://raw.githubusercontent.com/Arturo254/OpenTune/refs/heads/master/assets/icon.png"
        switch largeImageType {
        case "thumbnail": return song?.thumbnailUrl
        case "artist": return song?.artistThumbnailUrls.first ?? nil
        case "appicon": return appIcon
        case "custom": return largeImageCustomUrl.isEmpty ? song?.thumbnailUrl : largeImageCustomUrl
        default: return song?.thumbnailUrl
        }
    }

    private var smallImageModel: String? {
        let appIcon = "https://raw.githubusercontent.com/Arturo254/OpenTune/refs/heads/master/assets/icon.png"
        switch smallImageType.lowercased() {
        case "thumbnail": return song?.thumbnailUrl
        case "artist": return song?.artistThumbnailUrls.first ?? nil
        case "appicon": return appIcon
        case "custom": return smallImageCustomUrl.isEmpty ? song?.thumbnailUrl : smallImageCustomUrl
        case "dontshow", "none": return nil
        default: return song?.artistThumbnailUrls.first ?? nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Preview")  // R.string.preview, headlineSmall
                .font(.poppins(24))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            VStack(spacing: 0) {
                Text(previewTitle)
                    .font(.poppins(14, weight: .heavy))  // labelLarge ExtraBold
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(height: 16)
                HStack(alignment: .top, spacing: 6) {
                    ZStack(alignment: .bottomTrailing) {
                        AsyncImage(url: largeImageModel.flatMap(URL.init(string:))) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            OTTheme.surfaceContainerHigh
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(song == nil ? Color.white : Color.clear, lineWidth: 2))
                        .frame(width: 108, height: 108, alignment: .topLeading)
                        if let small = smallImageModel {
                            AsyncImage(url: URL(string: small)) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                OTTheme.surfaceContainerHigh
                            }
                            .frame(width: 32, height: 32)
                            .clipShape(Circle())
                            .padding(2)
                            .overlay(Circle().stroke(OTTheme.surfaceContainer, lineWidth: 2))
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(song?.title ?? "Song Title")
                            .font(.poppins(20, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(previewState)
                            .font(.poppins(16))
                            .foregroundStyle(OTTheme.onSurfaceVariant)  // secondary
                            .lineLimit(1)
                        if let previewLargeText {
                            Text(previewLargeText)
                                .font(.poppins(16))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        if let song {
                            OTS4SongProgressBar(
                                currentTimeMillis: currentPlaybackTimeMillis,
                                durationMillis: Int64(song.durationSeconds) * 1000,
                                isPlaying: isPlaying)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer().frame(height: 16)
                let resolvedButton1Url = resolveUrl(source: button1UrlSource, song: song, custom: button1CustomUrl)
                let resolvedButton2Url = resolveUrl(source: button2UrlSource, song: song, custom: button2CustomUrl)
                if button1Enabled && !button1Label.isEmpty {
                    Button {
                        if let url = resolvedButton1Url.flatMap(URL.init(string:)) { openURL(url) }
                    } label: {
                        Text(button1Label.isEmpty ? "Listen on YouTube Music" : button1Label)
                            .font(.poppins(14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OTTheme.accent)
                    .disabled(resolvedButton1Url?.isEmpty ?? true)
                }
                if button2Enabled && !button2Label.isEmpty {
                    Button {
                        if let url = resolvedButton2Url.flatMap(URL.init(string:)) { openURL(url) }
                    } label: {
                        Text(button2Label.isEmpty ? "View Album" : button2Label)
                            .font(.poppins(14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OTTheme.accent)
                    .disabled(resolvedButton2Url?.isEmpty ?? true)
                    .padding(.top, 8)
                }
            }
            .padding(16)
            .background(OTTheme.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 12))  // shapes.medium
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
            .padding(.horizontal, 16)
        }
    }
}

/// SongProgressBar(currentTimeMillis, durationMillis, isPlaying): while
/// playing, displayedTime advances 500ms every 500ms up to the duration.
struct OTS4SongProgressBar: View {
    var currentTimeMillis: Int64
    var durationMillis: Int64
    var isPlaying: Bool = false
    @State private var displayedTime: Int64 = 0

    var body: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 8)
            ProgressView(value: durationMillis > 0
                         ? min(1, max(0, Double(displayedTime) / Double(durationMillis))) : 0)
                .tint(OTTheme.accent)
                .frame(height: 6)
            HStack {
                Text(ots4MakeTimeString(displayedTime))
                    .font(.poppins(12)).foregroundStyle(.white)
                Spacer()
                Text(ots4MakeTimeString(durationMillis))
                    .font(.poppins(12)).foregroundStyle(.white)
            }
        }
        .onAppear { displayedTime = currentTimeMillis }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                displayedTime += 500
                if displayedTime >= durationMillis {
                    displayedTime = durationMillis
                    break
                }
            }
        }
    }
}

// MARK: - DiscordSocialLoginScreen.kt

/// DiscordSocialSdkBridge.CurrentUser (displayName/username/avatarUrl).
struct OTS4DiscordSocialUser: Hashable {
    var displayName: String
    var username: String
    var avatarUrl: String? = nil
}

/// Press scale 0.97 spring (animateFloatAsState + collectIsPressedAsState).
struct OTS4PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8),
                       value: configuration.isPressed)
    }
}

/// Account-linking screen for the official Discord Social SDK (OAuth2 +
/// PKCE). iOS-impossible in this build: isSdkConfigured/isSdkAvailable
/// default false -> unavailable card shown, sign-in button disabled with
/// caption, exactly Android's unconfigured branch. The full sign-in state
/// machine is kept behind injected closures for a future SDK build; no
/// client ID / token values are embedded (Android reads BuildConfig).
struct OTS4DiscordSocialLoginView: View {
    var isSdkConfigured: Bool = false   // DiscordSocialSdkBridge.isConfigured
    var isSdkAvailable: Bool = false    // DiscordSocialSdkBridge.isAvailable
    var onNavigate: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    /// DiscordSocialSdkBridge.currentUser()
    var fetchCurrentUser: (() async -> OTS4DiscordSocialUser?)? = nil
    /// createClient -> authorize -> getToken -> tokenStore.save ->
    /// updateToken -> connect. Report progress via the status callback
    /// (waiting_for_browser / exchanging_token strings); throw with a
    /// user-facing message on failure.
    var performSignIn: ((@escaping (String) -> Void) async throws -> Void)? = nil
    /// clearRichPresence + disconnect + tokenStore.clear
    var performSignOut: () -> Void = {}

    @AppStorage("discordSocialSdkLinked") private var isLinked = false  // DiscordSocialSdkLinkedKey
    @State private var statusMessage: String? = nil
    @State private var isWorking = false
    @State private var isError = false
    @State private var currentUser: OTS4DiscordSocialUser? = nil

    private let discordBlurple = Color(red: 0x58 / 255, green: 0x65 / 255, blue: 0xF2 / 255)  // 0xFF5865F2

    /// The client's websocket only reaches Ready a little after connect(),
    /// so poll briefly: repeat(15) { delay(300) }.
    private func refreshCurrentUser() async {
        guard let fetchCurrentUser else { return }
        for _ in 0..<15 {
            if let user = await fetchCurrentUser() {
                currentUser = user
                return
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    private func signIn() {
        if !isSdkAvailable {
            isError = true
            // R.string.discord_social_sdk_missing_aar
            statusMessage = "Missing discord_partner_sdk.aar native library."
            return
        }
        guard isSdkConfigured, let performSignIn else {
            isError = true
            // R.string.discord_social_sdk_missing_client_id
            statusMessage = "Missing Discord client ID — set DISCORD_SOCIAL_SDK_CLIENT_ID in local.properties."
            return
        }
        isWorking = true
        isError = false
        statusMessage = nil
        Task {
            do {
                try await performSignIn { message in
                    Task { @MainActor in statusMessage = message }
                }
                isLinked = true
                statusMessage = nil
                await refreshCurrentUser()
            } catch {
                isError = true
                let message = (error as NSError).localizedDescription
                // R.string.discord_social_sdk_authorization_failed
                statusMessage = message.isEmpty
                    ? "Authorization failed or was cancelled." : message
            }
            isWorking = false
        }
    }

    private func signOut() {
        performSignOut()
        isLinked = false
        isError = false
        statusMessage = nil
        currentUser = nil
    }

    var body: some View {
        VStack(spacing: 0) {
            // TopAppBar R.string.discord_social_sdk_title = "Discord (official)"
            OTS4TopBar(title: "Discord (official)", onBack: onBack, onBackToMain: onBackToMain)
            Spacer()
            card
                .padding(24)
            Spacer()
        }
        .padding(.bottom, 168)
        .otBackground()
        .task(id: isLinked) {
            if isLinked { await refreshCurrentUser() }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle().fill(LinearGradient(
                        colors: [discordBlurple.opacity(isLinked ? 0.9 : 0.75),
                                 discordBlurple.opacity(isLinked ? 0.6 : 0.4)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    if let avatarUrl = currentUser?.avatarUrl {
                        AsyncImage(url: URL(string: avatarUrl)) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Color.clear }
                        .frame(width: 88, height: 88)
                        .clipShape(Circle())
                    } else {
                        Image(systemName: "message.fill")  // R.drawable.discord
                            .font(.system(size: 40))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 88, height: 88)
                if isLinked {
                    ZStack {
                        Circle().fill(OTTheme.surfaceContainer)
                            .frame(width: 28, height: 28)
                        Circle().fill(OTTheme.accent)  // primary
                            .frame(width: 22, height: 22)
                        Image(systemName: "checkmark")  // R.drawable.check
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)  // onPrimary
                    }
                }
            }
            Spacer().frame(height: 20)
            Text(isLinked && currentUser != nil ? currentUser!.displayName
                 : isLinked ? "Signed in with Discord."   // R.string.discord_social_sdk_linked
                 : "Discord (official)")                  // R.string.discord_social_sdk_title
                .font(.poppins(22, weight: .bold))  // titleLarge
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 8)
            Text(isLinked && currentUser != nil ? "@\(currentUser!.username)"
                 // R.string.discord_social_sdk_ready
                 : "Sign in with Discord to enable Rich Presence via the official SDK — no account token required.")
                .font(.poppins(14))  // bodyMedium
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .multilineTextAlignment(.center)
            Spacer().frame(height: 20)
            statusChip
            Spacer().frame(height: 24)
            if !isSdkConfigured && !isLinked {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Official SDK (Unavailable)")  // R.string.discord_social_sdk_unavailable
                        .font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                    Text(!isSdkAvailable
                         // R.string.discord_social_sdk_missing_aar
                         ? "Missing discord_partner_sdk.aar native library."
                         // R.string.discord_social_sdk_missing_client_id
                         : "Missing Discord client ID — set DISCORD_SOCIAL_SDK_CLIENT_ID in local.properties.")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Spacer().frame(height: 4)
                    // R.string.discord_social_sdk_unavailable_desc
                    Text("The official Discord Social SDK is not included or configured in this build. Please use the Legacy sign-in method, or build OpenTune from source with discord_partner_sdk.aar and DISCORD_SOCIAL_SDK_CLIENT_ID.")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Text("Not available on iOS.")  // iOS-impossible caption
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Spacer().frame(height: 8)
                    Button {
                        // navigate("settings/discord/login") { popUpTo("settings/discord") }
                        onNavigate("settings/discord/login")
                    } label: {
                        // R.string.discord_social_sdk_switch_to_legacy
                        Text("Use Legacy Sign-In")
                            .font(.poppins(14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OTTheme.accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.red.opacity(0.18))  // errorContainer
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 16)
            }
            if isLinked {
                Button { signOut() } label: {
                    Text("Log out")  // R.string.action_logout
                        .font(.poppins(14, weight: .semibold))
                        .foregroundStyle(Color.red)  // error
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay(RoundedRectangle(cornerRadius: 18)
                            .stroke(Color.red.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(OTS4PressScaleStyle())
                .disabled(isWorking)
            } else {
                Button { signIn() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "message.fill")  // R.drawable.discord
                            .font(.system(size: 18))
                        // R.string.discord_social_sdk_sign_in
                        Text("Sign in with Discord")
                            .font(.poppins(14, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(discordBlurple)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(OTS4PressScaleStyle())
                .disabled(isWorking || !isSdkConfigured)
                .opacity(isWorking || !isSdkConfigured ? 0.5 : 1)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainer)  // surfaceContainerLow
        .clipShape(RoundedRectangle(cornerRadius: 32))
    }

    // Status chip: AnimatedContent(Triple(isWorking, isError, statusMessage))
    private var statusChip: some View {
        let chipColor: Color = isError ? Color.red.opacity(0.25)       // errorContainer
            : isWorking ? OTTheme.primaryContainer                     // secondaryContainer
            : isLinked ? OTTheme.primaryContainer                      // primaryContainer
            : OTTheme.surfaceContainerHigh                             // surfaceContainerHighest
        let chipText: String = statusMessage
            ?? (isWorking ? "Waiting for authorization in Discord…"  // R.string.discord_social_sdk_waiting_for_browser
                : isLinked ? "Signed in with Discord."               // R.string.discord_social_sdk_linked
                : "Ready to connect")                                // R.string.discord_social_sdk_status_idle
        return HStack(spacing: 8) {
            if isWorking {
                ProgressView().frame(width: 14, height: 14)
            } else {
                Circle().fill(.white).frame(width: 8, height: 8)
            }
            Text(chipText)
                .font(.poppins(12, weight: .semibold))  // labelMedium
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(chipColor)
        .clipShape(RoundedRectangle(cornerRadius: 50))
        .animation(.default, value: chipText)
    }
}

// MARK: - IntegrationScreen.kt

/// IntegrationScreen(navController, scrollBehavior)
struct OTS4IntegrationView: View {
    var onNavigate: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}

    @AppStorage("listenbrainz_enabled") private var listenBrainzEnabled = false  // ListenBrainzEnabledKey
    @AppStorage("listenbrainz_token") private var listenBrainzToken = ""         // ListenBrainzTokenKey

    var body: some View {
        VStack(spacing: 0) {
            // TopAppBar R.string.integration = "Integration"
            OTS4TopBar(title: "Integration", onBack: onBack, onBackToMain: onBackToMain)
            ScrollView {
                VStack(spacing: 0) {
                    OTS4GroupTitle(title: "General")  // R.string.general
                    OTS4Entry(
                        title: "Discord Integration",  // R.string.discord_integration
                        icon: "message.fill") {        // R.drawable.discord (no IconContainer here)
                        onNavigate("settings/discord")
                    }
                    OTS4GroupTitle(title: "Scrobbling")  // R.string.scrobbling
                    OTS4Entry(
                        title: "Last.fm Integration",  // R.string.lastfm_integration
                        icon: "key.fill") {            // R.drawable.token
                        onNavigate("settings/lastfm")
                    }
                    OTS4SwitchPreference(
                        title: "ListenBrainz scrobbling",  // R.string.listenbrainz_scrobbling
                        // R.string.listenbrainz_scrobbling_description
                        description: "Enable submitting now-playing and finished listens to ListenBrainz",
                        icon: "key.fill",
                        checked: $listenBrainzEnabled)
                    // TextFieldDialog: singleLine, isInputValid = isNotEmpty,
                    // extraContent InfoLabel(listenbrainz_scrobbling_description)
                    OTS4EditTextPreference(
                        // R.string.set_listenbrainz_token / edit_listenbrainz_token
                        title: listenBrainzToken.isEmpty
                            ? "Set ListenBrainz token" : "Edit ListenBrainz token",
                        icon: "key.fill",
                        value: $listenBrainzToken,
                        isInputValid: { !$0.isEmpty },
                        extraInfo: "Enable submitting now-playing and finished listens to ListenBrainz")
                }
                .padding(.bottom, 168)
            }
        }
        .otBackground()
    }
}

// MARK: - LastFMSettings.kt

/// lastfm/LastFM.LastFmException(code, message) + generic failure.
struct OTS4LastFMError: Error {
    var code: Int? = nil
    var message: String? = nil
}

/// LastFMSettings(navController, scrollBehavior). Defaults from
/// lastfm/LastFM.kt: DEFAULT_SCROBBLE_DELAY_PERCENT 0.5f,
/// DEFAULT_SCROBBLE_MIN_SONG_DURATION 30, DEFAULT_SCROBBLE_DELAY_SECONDS 180.
struct OTS4LastFMSettingsView: View {
    var onBack: () -> Void = {}
    var onBackToMain: () -> Void = {}
    /// LastFM.isInitialized() (API key configured in build)
    var isLastFMInitialized: () -> Bool = { false }
    /// LastFM.getMobileSession(username, password) -> (session.name, session.key);
    /// throw OTS4LastFMError on failure. Password is used transiently only.
    var loginAction: ((String, String) async throws -> (name: String, sessionKey: String))? = nil
    /// LastFM.sessionKey = key / nil (logout)
    var onSessionKeyChange: (String?) -> Void = { _ in }
    /// utils/reportException
    var reportException: (Error) -> Void = { _ in }

    @AppStorage("lastfmUsername") private var lastfmUsername = ""          // LastFMUsernameKey
    @AppStorage("lastfmSession") private var lastfmSession = ""            // LastFMSessionKey
    @AppStorage("lastfmUseNowPlaying") private var useNowPlaying = false   // LastFMUseNowPlaying
    @AppStorage("lastfmScrobblingEnable") private var lastfmScrobbling = false  // EnableLastFMScrobblingKey
    // floatPreferencesKey in Android; @AppStorage stores Double under same key
    @AppStorage("scrobbleDelayPercent") private var scrobbleDelayPercent = 0.5  // ScrobbleDelayPercentKey
    @AppStorage("scrobbleMinSongDuration") private var minTrackDuration = 30    // ScrobbleMinSongDurationKey
    @AppStorage("scrobbleDelaySeconds") private var scrobbleDelaySeconds = 180  // ScrobbleDelaySecondsKey

    @State private var showLoginDialog = false
    @State private var isLoggingIn = false
    @State private var loginError: String? = nil
    @State private var tempUsername = ""
    @State private var tempPassword = ""
    @State private var showMinTrackDurationDialog = false
    @State private var tempMinTrackDuration = 30
    @State private var showScrobbleDelayPercentDialog = false
    @State private var tempScrobbleDelayPercent = 0.5
    @State private var showScrobbleDelaySecondsDialog = false
    @State private var tempScrobbleDelaySeconds = 180

    private var isLoggedIn: Bool { !lastfmSession.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            // TopAppBar R.string.lastfm_integration = "Last.fm Integration"
            OTS4TopBar(title: "Last.fm Integration", onBack: onBack, onBackToMain: onBackToMain)
            ScrollView {
                VStack(spacing: 0) {
                    OTS4GroupTitle(title: "Account")  // R.string.account
                    OTS4Entry(
                        title: isLoggedIn ? lastfmUsername : "Not logged in",  // R.string.not_logged_in
                        icon: "key.fill",  // R.drawable.token
                        titleAlpha: isLoggedIn ? 1 : 0.5) {
                        if isLoggedIn {
                            Button {
                                lastfmSession = ""
                                lastfmUsername = ""
                                onSessionKeyChange(nil)
                            } label: {
                                Text("Log out").font(.poppins(14, weight: .semibold))  // R.string.action_logout
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button { showLoginDialog = true } label: {
                                Text("Log in").font(.poppins(14, weight: .semibold))  // R.string.action_login
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    OTS4GroupTitle(title: "Options")  // R.string.options
                    OTS4SwitchPreference(
                        title: "Enable Scrobbling",  // R.string.enable_scrobbling
                        checked: $lastfmScrobbling,
                        isEnabled: isLoggedIn)
                    OTS4SwitchPreference(
                        title: "Update Now Playing",  // R.string.lastfm_now_playing
                        checked: $useNowPlaying,
                        isEnabled: isLoggedIn && lastfmScrobbling)
                    // R.string.scrobbling_configuration = "Scrobbling Configuration"
                    OTS4GroupTitle(title: "Scrobbling Configuration")
                    OTS4Entry(
                        title: "Minimum Track Duration",  // R.string.scrobble_min_track_duration
                        description: "\(minTrackDuration)s") {
                        tempMinTrackDuration = minTrackDuration
                        showMinTrackDurationDialog = true
                    }
                    OTS4Entry(
                        title: "Scrobble Delay Percent",  // R.string.scrobble_delay_percent
                        description: "\(Int((scrobbleDelayPercent * 100).rounded()))%") {
                        tempScrobbleDelayPercent = scrobbleDelayPercent
                        showScrobbleDelayPercentDialog = true
                    }
                    OTS4Entry(
                        title: "Scrobble Delay (Seconds)",  // R.string.scrobble_delay_minutes
                        description: "\(scrobbleDelaySeconds)s") {
                        tempScrobbleDelaySeconds = scrobbleDelaySeconds
                        showScrobbleDelaySecondsDialog = true
                    }
                }
                .padding(.bottom, 168)
            }
        }
        .otBackground()
        .sheet(isPresented: $showLoginDialog) { loginDialog }
        .sheet(isPresented: $showMinTrackDurationDialog) {
            sliderDialog(
                title: "Minimum Track Duration",  // R.string.scrobble_min_track_duration
                valueText: "\(tempMinTrackDuration)s",
                value: Binding(get: { Double(tempMinTrackDuration) },
                               set: { tempMinTrackDuration = Int($0) }),
                range: 10...60,
                onConfirm: { minTrackDuration = tempMinTrackDuration },
                onDismiss: { tempMinTrackDuration = minTrackDuration },
                isPresented: $showMinTrackDurationDialog)
        }
        .sheet(isPresented: $showScrobbleDelayPercentDialog) {
            sliderDialog(
                title: "Scrobble Delay Percent",  // R.string.scrobble_delay_percent
                valueText: "\(Int((tempScrobbleDelayPercent * 100).rounded()))%",
                value: $tempScrobbleDelayPercent,
                range: 0.3...0.95,
                onConfirm: { scrobbleDelayPercent = tempScrobbleDelayPercent },
                onDismiss: { tempScrobbleDelayPercent = scrobbleDelayPercent },
                isPresented: $showScrobbleDelayPercentDialog)
        }
        .sheet(isPresented: $showScrobbleDelaySecondsDialog) {
            sliderDialog(
                title: "Scrobble Delay (Seconds)",  // R.string.scrobble_delay_minutes
                valueText: "\(tempScrobbleDelaySeconds)s",
                value: Binding(get: { Double(tempScrobbleDelaySeconds) },
                               set: { tempScrobbleDelaySeconds = Int($0) }),
                range: 30...360,
                onConfirm: { scrobbleDelaySeconds = tempScrobbleDelaySeconds },
                onDismiss: { tempScrobbleDelaySeconds = scrobbleDelaySeconds },
                isPresented: $showScrobbleDelaySecondsDialog)
        }
    }

    /// Slider AlertDialogs: centered value text + Slider, OK / Cancel
    /// (android.R.string.ok / android.R.string.cancel). Dismiss resets temp.
    private func sliderDialog(title: String, valueText: String,
                              value: Binding<Double>,
                              range: ClosedRange<Double>,
                              onConfirm: @escaping () -> Void,
                              onDismiss: @escaping () -> Void,
                              isPresented: Binding<Bool>) -> some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(valueText)
                    .font(.poppins(16))  // bodyLarge
                    .foregroundStyle(.white)
                Slider(value: value, in: range)
                    .tint(OTTheme.accent)
                Spacer()
            }
            .padding(16)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onDismiss(); isPresented.wrappedValue = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { onConfirm(); isPresented.wrappedValue = false }
                }
            }
            .otBackground()
        }
        .presentationDetents([.medium])
    }

    /// Login AlertDialog (title R.string.login). Non-dismissable while
    /// logging in (onDismissRequest guarded by !isLoggingIn).
    private var loginDialog: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Username", text: $tempUsername)  // R.string.username
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .disabled(isLoggingIn)
                    .font(.poppins(16)).foregroundStyle(.white)
                    .padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .stroke(OTTheme.outline, lineWidth: 1))
                    .onChange(of: tempUsername) { loginError = nil }
                SecureField("Password", text: $tempPassword)  // R.string.password
                    .disabled(isLoggingIn)
                    .font(.poppins(16)).foregroundStyle(.white)
                    .padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 8)
                        .stroke(OTTheme.outline, lineWidth: 1))
                    .onChange(of: tempPassword) { loginError = nil }
                if let loginError {
                    Text(loginError)
                        .font(.poppins(12))  // bodySmall
                        .foregroundStyle(Color.red)  // colorScheme.error
                        .padding(.top, 4)
                }
                if isLoggingIn {
                    HStack(spacing: 8) {
                        ProgressView().frame(width: 24, height: 24)
                        Text("Logging in…")  // R.string.logging_in
                            .font(.poppins(14)).foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
                Spacer()
            }
            .padding(16)
            .navigationTitle("Login")  // R.string.login
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {  // R.string.cancel
                        showLoginDialog = false
                        loginError = nil
                    }
                    .disabled(isLoggingIn)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Login") { performLogin() }  // R.string.login
                        .disabled(isLoggingIn
                                  || tempUsername.trimmingCharacters(in: .whitespaces).isEmpty
                                  || tempPassword.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .otBackground()
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isLoggingIn)
    }

    private func performLogin() {
        if tempUsername.trimmingCharacters(in: .whitespaces).isEmpty
            || tempPassword.trimmingCharacters(in: .whitespaces).isEmpty {
            loginError = "Please enter username and password"
            return
        }
        guard isLastFMInitialized(), let loginAction else {
            loginError = "Last.fm API key not configured"
            return
        }
        isLoggingIn = true
        loginError = nil
        let username = tempUsername, password = tempPassword
        Task {
            do {
                let auth = try await loginAction(username, password)
                lastfmUsername = auth.name
                lastfmSession = auth.sessionKey
                onSessionKeyChange(auth.sessionKey)
                isLoggingIn = false
                showLoginDialog = false
                loginError = nil
                tempPassword = ""
            } catch {
                isLoggingIn = false
                loginError = Self.loginErrorMessage(for: error)
                reportException(error)
            }
        }
    }

    /// Last.fm API error codes: 4 invalid auth, 10 invalid API key,
    /// 13 invalid method signature, 26 API key suspended.
    static func loginErrorMessage(for error: Error) -> String {
        if let lastFmError = error as? OTS4LastFMError, let code = lastFmError.code {
            switch code {
            case 4: return "Invalid username or password"
            case 10: return "Invalid API key. Please contact the developer."
            case 13: return "Authentication error. Please try again."
            case 26: return "API key suspended. Please contact the developer."
            default: return lastFmError.message ?? "Login failed. Please try again."
            }
        }
        let message = (error as? OTS4LastFMError)?.message
            ?? (error as NSError).localizedDescription
        if message.range(of: "network", options: .caseInsensitive) != nil
            || message.range(of: "connect", options: .caseInsensitive) != nil {
            return "Network error. Check your connection."
        }
        return message.isEmpty ? "Login failed. Please try again." : message
    }
}

// MARK: - ListenBrainzManager.kt

/// object ListenBrainzManager. OkHttp -> URLSession; MutableStateFlow<Long?>
/// lastSubmitTimeFlow -> @Published lastSubmitTime (epoch ms). The Android
/// started/scope/job/lifecycleObserver fields are declared but never used
/// beyond isRunning(); kept as started + isRunning() only.
final class OTS4ListenBrainzManager: ObservableObject {
    static let shared = OTS4ListenBrainzManager()

    private var started = false  // AtomicBoolean(false)
    var urlSession: URLSession = .shared  // OkHttpClient()
    @Published private(set) var lastSubmitTime: Int64? = nil  // _lastSubmitTime

    func isRunning() -> Bool { started }

    /// extractArtistName(artist: Any): reflection getName/getArtistName/name,
    /// then fields name/artistName, then Regex name\s*=\s*([^,)\]]+) over
    /// toString(), else toString(). Swift Mirror covers the property/field
    /// probes; plain Strings (the normal iOS artistNames path) pass through.
    static func extractArtistName(_ artist: Any) -> String {
        if let string = artist as? String, !string.isEmpty { return string }
        let mirror = Mirror(reflecting: artist)
        for label in ["name", "artistName"] {
            if let child = mirror.children.first(where: { $0.label == label }),
               let value = child.value as? String,
               !value.trimmingCharacters(in: .whitespaces).isEmpty {
                return value
            }
        }
        let str = String(describing: artist)
        if let regex = try? NSRegularExpression(pattern: #"name\s*=\s*([^,)\]]+)"#),
           let match = regex.firstMatch(in: str, range: NSRange(str.startIndex..., in: str)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: str) {
            let extracted = String(str[range]).trimmingCharacters(in: .whitespaces)
            if !extracted.isEmpty { return extracted }
        }
        return str
    }

    /// escapeJson: backslash, quote, newline only (faithful to Android).
    static func escapeJson(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// submitPlayingNow(context, token, song, positionMs): listen_type
    /// "playing_now", no listened_at in payload (Android computes it unused).
    func submitPlayingNow(token: String, song: OTS4Song?, positionMs: Int64) async -> Bool {
        if token.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        guard let song else { return false }
        let durationMs = Int64(song.durationSeconds) * 1000
        let artistNames = song.artistNames
            .map { Self.extractArtistName($0) }
            .joined(separator: " & ")
        let releaseName = song.albumTitle ?? ""
        let releasePart = releaseName.isEmpty ? ""
            : "\"release_name\":\"\(Self.escapeJson(releaseName))\","
        let trackMetadata = "{\"track_metadata\":{\"artist_name\":\"\(Self.escapeJson(artistNames))\",\"track_name\":\"\(Self.escapeJson(song.title))\",\(releasePart)\"additional_info\":{\"duration_ms\":\(durationMs),\"position_ms\":\(positionMs),\"submission_client\":\"OpenTune\"}}}"
        let bodyJson = "{\"listen_type\":\"playing_now\",\"payload\":[\(trackMetadata)]}"
        return await submit(bodyJson: bodyJson, token: token)
    }

    /// submitFinished(context, token, song, startMs, endMs): listen_type
    /// "single" with listened_at = startMs/1000, clamped up to now when
    /// below MIN_LISTEN_TS (1033430400 = 2002-10-01). Android's listenedAt
    /// (endMs/1000) is computed but unused in the payload.
    func submitFinished(token: String, song: OTS4Song?, startMs: Int64, endMs: Int64) async -> Bool {
        if token.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        guard let song else { return false }
        let durationMs = Int64(song.durationSeconds) * 1000
        let artistNames = song.artistNames
            .map { Self.extractArtistName($0) }
            .joined(separator: " & ")
        let releaseName = song.albumTitle ?? ""
        let releasePart = releaseName.isEmpty ? ""
            : "\"release_name\":\"\(Self.escapeJson(releaseName))\","
        var listenedAtStart = startMs / 1000
        let minListenTs: Int64 = 1_033_430_400
        if listenedAtStart < minListenTs {
            listenedAtStart = Int64(Date().timeIntervalSince1970 * 1000) / 1000
        }
        let trackMetadata = "{\"listened_at\":\(listenedAtStart),\"track_metadata\":{\"artist_name\":\"\(Self.escapeJson(artistNames))\",\"track_name\":\"\(Self.escapeJson(song.title))\",\(releasePart)\"additional_info\":{\"duration_ms\":\(durationMs),\"start_ms\":\(startMs),\"end_ms\":\(endMs),\"submission_client\":\"OpenTune\"}}}"
        let bodyJson = "{\"listen_type\":\"single\",\"payload\":[\(trackMetadata)]}"
        return await submit(bodyJson: bodyJson, token: token)
    }

    /// POST https://api.listenbrainz.org/1/submit-listens with
    /// Content-Type application/json + Authorization: Token <token>.
    /// Success (2xx) stamps lastSubmitTime = currentTimeMillis.
    private func submit(bodyJson: String, token: String) async -> Bool {
        guard let url = URL(string: "https://api.listenbrainz.org/1/submit-listens") else {
            return false
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data(bodyJson.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await urlSession.data(for: request)
            let success = (response as? HTTPURLResponse)
                .map { (200..<300).contains($0.statusCode) } ?? false
            if success {
                let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
                await MainActor.run { self.lastSubmitTime = nowMs }
            }
            return success
        } catch {
            return false
        }
    }
}

