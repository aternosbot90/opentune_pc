import SwiftUI

struct EqualizerView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsStore.shared

    @State private var band60: Double = 0
    @State private var band230: Double = 0
    @State private var band910: Double = 0
    @State private var band3600: Double = 0
    @State private var band14000: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Preset") {
                    Picker("EQ Preset", selection: Binding(
                        get: { settings.eqPreset },
                        set: { next in
                            settings.eqPreset = next
                            applyPreset(next)
                        }
                    )) {
                        ForEach(EqualizerPreset.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                }

                Section("5-Band Equalizer (dB)") {
                    bandSlider("60 Hz (Sub Bass)", value: $band60)
                    bandSlider("230 Hz (Bass)", value: $band230)
                    bandSlider("910 Hz (Mids)", value: $band910)
                    bandSlider("3.6 kHz (Presence)", value: $band3600)
                    bandSlider("14 kHz (Treble)", value: $band14000)
                }
            }
            .navigationTitle("Equalizer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { applyPreset(settings.eqPreset) }
        }
    }

    private func bandSlider(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                Text(String(format: "%+.1f dB", value.wrappedValue))
                    .font(.caption.monospaced())
                    .foregroundColor(palette.primaryAccent)
            }
            Slider(value: value, in: -12...12, step: 0.5)
                .tint(palette.primaryAccent)
        }
    }

    private func applyPreset(_ preset: EqualizerPreset) {
        switch preset {
        case .flat: (band60, band230, band910, band3600, band14000) = (0, 0, 0, 0, 0)
        case .bassBoost: (band60, band230, band910, band3600, band14000) = (6, 4.5, 0, 0, 1)
        case .trebleBoost: (band60, band230, band910, band3600, band14000) = (0, 0, 1, 4.5, 6)
        case .vocal: (band60, band230, band910, band3600, band14000) = (-2, 0, 4.5, 4, 1.5)
        case .rock: (band60, band230, band910, band3600, band14000) = (4.5, 2, -1, 3, 5)
        case .pop: (band60, band230, band910, band3600, band14000) = (-1.5, 2.5, 4, 2, -1)
        case .electronic: (band60, band230, band910, band3600, band14000) = (5.5, 3.5, 0, 2.5, 5)
        }
    }
}
