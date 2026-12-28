import SwiftUI

struct SettingsView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme Mode", selection: Binding(
                        get: { settings.themeMode },
                        set: { settings.themeMode = $0 }
                    )) {
                        ForEach(AppThemeMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    Picker("UI Design Style", selection: Binding(
                        get: { settings.designStyle },
                        set: { settings.designStyle = $0 }
                    )) {
                        ForEach(UiDesignStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                }

                Section("Audio & Lyrics") {
                    Picker("Audio Quality", selection: Binding(
                        get: { settings.audioQuality },
                        set: { settings.audioQuality = $0 }
                    )) {
                        ForEach(AudioQualityOption.allCases) { q in
                            Text(q.label).tag(q)
                        }
                    }

                    Picker("Lyrics Font", selection: Binding(
                        get: { settings.lyricsFont },
                        set: { settings.lyricsFont = $0 }
                    )) {
                        ForEach(LyricsFontStyle.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }

                    Toggle("Hinglish Lyrics", isOn: $settings.hinglishLyrics)
                }

                Section("About") {
                    HStack {
                        Text("App")
                        Spacer()
                        Text("OpenTune iOS")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("3.1.29 (139)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Bundle ID")
                        Spacer()
                        Text("com.throttlekillz.opentune.ios")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
