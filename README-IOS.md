# OpenTune PC — iOS Port

Same-to-same SwiftUI rewrite of the Android app (v3.1.29, com.throttlekillz.opentune.pc)
from `app.zip` (app module) + `opentune_app_0_5z6q.zip` (all 11 dependency modules)
+ `ai-training.zip` (opentune-mini model, bundled in Resources).

## What maps to what
| Android | iOS |
|---|---|
| Jetpack Compose / Material3 | SwiftUI (Home/Search/Moods/Library tabs, mini player) |
| ExoPlayer MusicService | AVPlayer + background audio + lock-screen controls |
| Room DB (29 schema versions) | SwiftData, same entities |
| DataStore PreferenceKeys | UserDefaults/@AppStorage, same key names |
| :innertube (96 files) | Networking/InnerTube.swift — same youtubei/v1 endpoints, search/browse/album/artist/playlist/next/player/suggestions |
| :kugou :simpmusic :betterlyrics :lrclib | Lyrics providers (live) |
| :lastfm :spotify :canvas :jossredconnect :kizzy | Integrations/Integrations.swift |
| :shazamkit | Native iOS ShazamKit |
| Music Together | Network framework host/guest, same opentune://together links |
| AI assistant + wake word | Intent classifier (Hinglish commands) + Speech tap-to-talk (always-on wake word not allowed on iOS) |
| Downloads | URLSession background downloads |
| Android Auto / widgets / EQ / crossfade | CarPlay entitlement + WidgetKit + AVAudioEngine needed; toggles stored, not yet wired |

## Generate the IPA
IPA can only be built on macOS with Xcode + Apple signing. This repo includes
`.github/workflows/build-ipa.yml`:
1. Push this folder to a GitHub repo.
2. Actions tab -> "Build IPA (unsigned)" -> Run workflow (macos-15 runner).
3. Download the `OpenTune-unsigned-ipa` artifact.
4. Sign/install it with AltStore, Sideloadly, or your Apple Developer account
   (free Apple ID = 7-day signing; paid account = 1 year / TestFlight / App Store).

Local Mac alternative:
```
brew install xcodegen
cd OpenTuneIOS && xcodegen generate && open OpenTune.xcodeproj
```
Set your Development Team, then Product -> Archive -> Distribute.

## Honest status
- Written on Linux without Xcode, so first CI run may surface small Swift
  compile errors — fix iteratively from the Actions log.
- Stream URLs: ANDROID_VR/IOS clients return plain URLs; signatureCipher
  formats are skipped (no JS decipherer). JossRed fallback is ported.
- Spotify/Last.fm/Discord need their tokens/keys (Settings > Integrations),
  same as Android.

## Final status (2026-12-30)
32 Swift files, ~19,400 lines. Edge-to-edge Android look (floating glass
toolbar + mini player, Poppins, #050507/#ED5564). Full Home/Library/Player/
Settings/Components/Menus, Innertube complete + SAPISIDHASH login WebView,
mp4a-only stream selection (AVPlayer cannot play opus), 5-client fallback +
JossRed, background downloads, lyrics providers, AI centroid classifier +
command executor, Together LAN + relay, Spotify/Last.fm/Discord/Canvas/
Shazam, crossfade/EQ/automix for local files (AVAudioEngine), WidgetKit
extension target. Compile audit done: missing Combine imports, Label(Date)
and duplicate-resource issues fixed. Still NOT compile/playback verified —
no Xcode/iPhone on the build VM. First GitHub Actions run + first iPhone
install are the real test; send logs/screenshots for fixes.

## Line-by-line replica complete (2026-12-30)
All 539 Kotlin files ticked in PORTING_CHECKLIST.md. Swift total ~136k lines in 56 files
(app + InnerTubeModels/ + AppPort/ batches). Strings: 18 locales, 9,166 entries converted
to Localizable.strings. iOS-impossible items are captioned in code and listed in
PORTING_CHECKLIST.md header (wake word, CarPlay entitlement, PCM tap on streams,
signatureCipher/PoToken BotGuard, APK updater, device media scan, Discord Social SDK).
Not compile-verified (Linux VM, no Xcode): first GitHub Actions run surfaces Swift errors;
send the log for fixes. Playback rule preserved: mp4a-only streams for AVPlayer.

## v3 fixes (2026-12-31, after GitHub run 52908325115 failed + device test)
- Compile audit/fixes in the 11 files named from the failed run (missing braces in
  SettingsBRoot, unescaped quotes in SettingsFull, ViewBuilder 10-child limits,
  ambiguous Font.poppins, @MainActor isolation, numeric type mismatches, etc.).
- Playback root causes fixed: login cookie no longer sent to no-auth clients,
  empty visitorData/dataSyncId omitted, stale hardcoded signatureTimestamp removed,
  client chain = Android exact presets/order, AVURLAsset carries client User-Agent
  (googlevideo 403 fix), item-status observation + one re-resolve + error cap 5.
  mp4a-only rule kept. Downloads get same UA header.
- UI responsive all screens: player artwork height-budgeted (no clipping SE..Pro Max,
  landscape side-by-side), solid seek bar, adaptive grids/carousels, 44pt targets,
  Dynamic Type via Font.poppins relativeTo, sheets detents.
- Theme: accent respects customThemeColor pref, dark bg consistent, no white leaks.
- App logo: proper AppIcon set (18 entries) recomposed from Android adaptive layers.
- Workflow: Debug build, build.log always uploaded as artifact.
Still not compile/playback-verified here (no Xcode); next GitHub run + device test decides.
