// ComponentsA.swift — Batch 6A line-by-line port of ui/component A-L + shimmer/
// Android (Jetpack Compose) -> iOS SwiftUI. dp->pt 1:1, Poppins, OTTheme tokens,
// SF Symbols closest to Android drawables. All types OT-prefixed.
// iOS-impossible/adapted bits are captioned inline (route switching, ripple,
// nested-scroll hooks, BackHandler, DB/player deps as closure parameters).
//
// Source files ported:
//   ui/component/AnimatedAiBotIcon.kt (105 lines)
//   ui/component/AppleDeviceSelector.kt (323 lines)
//   ui/component/ArtistSeparatorsDialog.kt (230 lines)
//   ui/component/AssignTagsDialog.kt (327 lines)
//   ui/component/AutoResizeText.kt (105 lines)
//   ui/component/BigSeekBar.kt (54 lines)
//   ui/component/BottomSheet.kt (376 lines)
//   ui/component/BottomSheetMenu.kt (109 lines)
//   ui/component/BottomSheetPage.kt (185 lines)
//   ui/component/ChipsRow.kt (224 lines)
//   ui/component/CreatePlaylistDialog.kt (164 lines)
//   ui/component/DebugPanel.kt (34 lines)
//   ui/component/Dialog.kt (644 lines)
//   ui/component/DragDrop.kt (404 lines)
//   ui/component/DraggableScrollBarOverlay.kt (235 lines)
//   ui/component/EmptyPlaceholder.kt (77 lines)
//   ui/component/ExpressivePullToRefreshBox.kt (55 lines)
//   ui/component/FloatingNavigationToolbar.kt (577 lines)
//   ui/component/GridMenu.kt (207 lines)
//   ui/component/HideOnScrollFAB.kt (124 lines)
//   ui/component/IconButton.kt (120 lines)
//   ui/component/Items.kt (2241 lines)
//   ui/component/LanguageSelector.kt (316 lines)
//   ui/component/Library.kt (257 lines)
//   ui/component/shimmer/ButtonPlaceholder.kt (29 lines)
//   ui/component/shimmer/GridItemPlaceholder.kt (64 lines)
//   ui/component/shimmer/ListItemPlaceholder.kt (61 lines)
//   ui/component/shimmer/ShimmerHost.kt (72 lines)
//   ui/component/shimmer/TextPlaceholder.kt (41 lines)
// Total: 29 Kotlin files, 7760 lines.

import SwiftUI
import Foundation
import AVFoundation
import Combine // ObservableObject/@Published, NotificationCenter.publisher

// Batch 6A Part 1 — line-by-line port of ui/component:
// AnimatedAiBotIcon, AppleDeviceSelector, ArtistSeparatorsDialog,
// AssignTagsDialog, AutoResizeText, BigSeekBar, BottomSheet,
// BottomSheetMenu, BottomSheetPage, ChipsRow. (2037 Kotlin lines)
// Parent: imports needed = SwiftUI, Foundation, AVFoundation (AppleDeviceSelector).
// Conventions: dp -> pt 1:1, sp -> pt, Material3 type scale mapped to Poppins
// (headlineSmall 24, titleLarge 22, bodyLarge 16, bodyMedium 14,
//  labelLarge 14 medium, labelSmall 11 medium), surfaceVariant ->
// OTTheme.surfaceContainerHigh, secondaryContainer -> OTTheme.primaryContainer,
// primary -> OTTheme.accent, onSurface -> white.
// String resources absent from android-src values/strings.xml in this snapshot
// (select_device, device_*, assign_tags, weeks, close, ...) use the English
// text implied by the resource key; keys present in strings.xml are exact.

// MARK: - AnimatedAiBotIcon.kt (105 lines)

/// AnimatedAiBotIcon: infinite bob (0 -> -1.6, 1200ms, FastOutSlowIn, reverse)
/// + waving right arm (-24deg -> 16deg, 800ms, FastOutSlowIn, reverse),
/// drawn on a 24x24 grid scaled to `size`, stroke 1.8 grid units, round caps.
struct OTAnimatedAiBotIcon: View {
    var size: CGFloat = 18
    var tint: Color = .primary // LocalContentColor.current

    @State private var bobY: CGFloat = 0
    @State private var waveDeg: CGFloat = -24

    var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height) / 24
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * s, y: (y + bobY) * s) // translate(top = bobY * s)
            }
            let stroke = StrokeStyle(lineWidth: 1.8 * s, lineCap: .round)
            func line(_ a: CGPoint, _ b: CGPoint) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(tint), style: stroke)
            }
            func circle(_ center: CGPoint, _ radius: CGFloat) {
                let rect = CGRect(x: center.x - radius * s, y: center.y - radius * s,
                                  width: radius * 2 * s, height: radius * 2 * s)
                context.fill(Path(ellipseIn: rect), with: .color(tint))
            }
            func roundRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
                let rect = CGRect(x: x * s, y: (y + bobY) * s, width: w * s, height: h * s)
                let path = Path(roundedRect: rect, cornerSize: CGSize(width: r * s, height: r * s))
                context.fill(path, with: .color(tint.opacity(0.16)))
                context.stroke(path, with: .color(tint), style: stroke)
            }

            // Antenna
            line(p(12, 2.5), p(12, 5.5))
            circle(p(12, 2), 1.1)
            // Head
            roundRect(5.5, 5.5, 13, 9, 3.5)
            // Eyes + smile
            circle(p(9.5, 10), 1.15)
            circle(p(14.5, 10), 1.15)
            var smile = Path()
            smile.move(to: p(9.5, 12.6))
            smile.addQuadCurve(to: p(14.5, 12.6), control: p(12, 13.6))
            context.stroke(smile, with: .color(tint), style: stroke)
            // Torso
            roundRect(7.5, 15.5, 9, 5.5, 2.2)
            // Left arm
            line(p(7.5, 17.2), p(4.7, 15.7))
            // Waving puppet right arm: rotate(waveDeg, pivot = (16.5, 17))
            let pivot = p(16.5, 17)
            let radians = waveDeg * .pi / 180
            func rotated(_ point: CGPoint) -> CGPoint {
                let dx = point.x - pivot.x
                let dy = point.y - pivot.y
                return CGPoint(x: pivot.x + dx * cos(radians) - dy * sin(radians),
                               y: pivot.y + dx * sin(radians) + dy * cos(radians))
            }
            line(pivot, rotated(p(19.7, 14.4)))
            circle(rotated(p(20.2, 14)), 1.05)
        }
        .frame(width: size, height: size)
        .onAppear {
            // FastOutSlowInEasing ~= easeInOut; RepeatMode.Reverse = autoreverses.
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                bobY = -1.6
            }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                waveDeg = 16
            }
        }
    }
}

// MARK: - AppleDeviceSelector.kt (322 lines)

/// AudioDeviceInfo type subset the Android file filters on.
enum OTAudioDeviceType: Hashable {
    case builtinSpeaker      // TYPE_BUILTIN_SPEAKER
    case bluetoothA2DP       // TYPE_BLUETOOTH_A2DP
    case bluetoothSCO        // TYPE_BLUETOOTH_SCO
    case bleHeadset          // TYPE_BLE_HEADSET
    case wiredHeadphones     // TYPE_WIRED_HEADPHONES
    case wiredHeadset        // TYPE_WIRED_HEADSET
    case other(String)

    var isBluetooth: Bool {
        self == .bluetoothA2DP || self == .bluetoothSCO || self == .bleHeadset
    }
    var isWired: Bool { self == .wiredHeadphones || self == .wiredHeadset }

    /// Fallback name when productName is null (R.string.device_*).
    var fallbackName: String {
        switch self {
        case .builtinSpeaker: return "Speaker"
        case .wiredHeadphones: return "Wired headphones"
        case .wiredHeadset: return "Wired headset"
        case .bluetoothA2DP: return "Bluetooth"
        case .bluetoothSCO: return "Bluetooth SCO"
        case .bleHeadset: return "BLE headset"
        case .other: return "Device"
        }
    }

    /// R.drawable.bluetooth for Bluetooth types, R.drawable.airplay otherwise.
    /// SF Symbols has no Bluetooth glyph; antenna.radiowaves is the closest.
    var iconName: String { isBluetooth ? "antenna.radiowaves.left.and.right" : "airplayaudio" }
}

/// AudioDeviceInfo stand-in (id + productName + type).
struct OTAudioOutputDevice: Identifiable, Hashable {
    var id: String
    var productName: String?
    var type: OTAudioDeviceType

    var displayName: String { productName ?? type.fallbackName }
}

enum OTAudioDevices {
    /// getAvailableDevices(context): output devices filtered to
    /// speaker/Bluetooth/wired, sorted Bluetooth(0) < wired(1) < speaker(2) < other(3).
    /// iOS adaptation: AVAudioSession only exposes the *current route* outputs,
    /// not every paired device (that needs the system AVRoutePickerView), and
    /// output switching is limited to overrideOutputAudioPort. The built-in
    /// speaker is always listed, mirroring Android where it always exists.
    static func availableDevices() -> [OTAudioOutputDevice] {
        var devices = AVAudioSession.sharedInstance().currentRoute.outputs.map { port in
            OTAudioOutputDevice(id: port.uid, productName: port.portName,
                                type: deviceType(for: port.portType))
        }
        if !devices.contains(where: { $0.type == .builtinSpeaker }) {
            devices.append(OTAudioOutputDevice(id: "builtin-speaker", productName: nil,
                                               type: .builtinSpeaker))
        }
        return devices
            .filter { device in
                switch device.type {
                case .builtinSpeaker, .bluetoothA2DP, .bluetoothSCO, .bleHeadset,
                     .wiredHeadphones, .wiredHeadset:
                    return true
                case .other:
                    return false
                }
            }
            .sorted { sortPriority($0.type) < sortPriority($1.type) }
    }

    private static func sortPriority(_ type: OTAudioDeviceType) -> Int {
        if type.isBluetooth { return 0 }
        if type.isWired { return 1 }
        if type == .builtinSpeaker { return 2 }
        return 3
    }

    private static func deviceType(for portType: AVAudioSession.Port) -> OTAudioDeviceType {
        switch portType {
        case .builtInSpeaker: return .builtinSpeaker
        case .bluetoothA2DP: return .bluetoothA2DP
        case .bluetoothHFP: return .bluetoothSCO
        case .bluetoothLE: return .bleHeadset
        case .headphones: return .wiredHeadphones
        case .headsetMic: return .wiredHeadset
        default: return .other(portType.rawValue)
        }
    }

    /// getActiveDevice(context, devices): priority Bluetooth > Wired > Speaker.
    static func activeDevice(in devices: [OTAudioOutputDevice]) -> OTAudioOutputDevice? {
        let bluetoothDevices = devices.filter { $0.type.isBluetooth }
        if !bluetoothDevices.isEmpty { return bluetoothDevices.first }
        let wiredDevices = devices.filter { $0.type.isWired }
        if !wiredDevices.isEmpty { return wiredDevices.first }
        return devices.first { $0.type == .builtinSpeaker }
    }

    /// Android's onDeviceSelected was an unimplemented comment + close.
    /// iOS best effort: force speaker, or clear the override so the system
    /// route (Bluetooth/wired) takes over.
    static func select(_ device: OTAudioOutputDevice) {
        let session = AVAudioSession.sharedInstance()
        if device.type == .builtinSpeaker {
            try? session.overrideOutputAudioPort(.speaker)
        } else {
            try? session.overrideOutputAudioPort(.none)
        }
    }
}

/// V8DeviceSelector (@RequiresApi S): 36pt circular AirPlay/Bluetooth button
/// opening the device bottom sheet. textBackgroundColor is used as the
/// foreground/tint color throughout (Android naming kept).
struct OTV8DeviceSelector: View {
    var textBackgroundColor: Color

    @State private var showDeviceSheet = false
    @State private var availableDevices: [OTAudioOutputDevice] = OTAudioDevices.availableDevices()
    @State private var activeDevice: OTAudioOutputDevice?

    private var isBluetooth: Bool { activeDevice?.type.isBluetooth ?? false }
    private var deviceIcon: String {
        isBluetooth ? "antenna.radiowaves.left.and.right" : "airplayaudio"
    }

    var body: some View {
        Button {
            showDeviceSheet = true
        } label: {
            Image(systemName: deviceIcon)
                .font(.system(size: 22))
                .foregroundStyle(textBackgroundColor.opacity(isBluetooth ? 1 : 0.7))
                .frame(width: 36, height: 36)
                .background(isBluetooth ? textBackgroundColor.opacity(0.15) : Color.clear)
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("AirPlay")
        .onAppear { refreshDevices() }
        // Android remembered the device list once; iOS route can change while
        // the player is open, so refresh on route-change notifications.
        .onReceive(NotificationCenter.default.publisher(
            for: AVAudioSession.routeChangeNotification)) { _ in
            refreshDevices()
        }
        .fullScreenCover(isPresented: $showDeviceSheet) {
            OTDeviceSelectionBottomSheet(
                onDismiss: { showDeviceSheet = false },
                availableDevices: availableDevices,
                activeDevice: activeDevice,
                textBackgroundColor: textBackgroundColor,
                onDeviceSelected: { device in
                    OTAudioDevices.select(device)
                    showDeviceSheet = false
                }
            )
            .presentationBackground(.clear)
        }
    }

    private func refreshDevices() {
        availableDevices = OTAudioDevices.availableDevices()
        activeDevice = OTAudioDevices.activeDevice(in: availableDevices)
    }
}

/// DeviceSelectionBottomSheet: full-width sheet, top corners 20, padding 16,
/// handle 40x4, "Select device" titleLarge bold, device rows radius 12,
/// "Activo" label under the active device, Close button secondaryContainer.
struct OTDeviceSelectionBottomSheet: View {
    var onDismiss: () -> Void
    var availableDevices: [OTAudioOutputDevice]
    var activeDevice: OTAudioOutputDevice?
    var textBackgroundColor: Color
    var onDeviceSelected: (OTAudioOutputDevice) -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 0) {
                // Handle indicator
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.3)) // onSurface @ 0.3
                    .frame(width: 40, height: 4)
                    .frame(maxWidth: .infinity)

                Spacer().frame(height: 16)

                Text("Select device") // R.string.select_device
                    .font(.poppins(22, weight: .bold)) // titleLarge + Bold
                    .foregroundStyle(textBackgroundColor)
                    .padding(.bottom, 8)

                ForEach(availableDevices) { device in
                    let isActive = device == activeDevice
                    Button {
                        onDeviceSelected(device)
                        onDismiss()
                    } label: {
                        HStack(spacing: 0) {
                            Image(systemName: device.type.iconName)
                                .font(.system(size: 24))
                                .foregroundStyle(isActive ? textBackgroundColor
                                                 : textBackgroundColor.opacity(0.6))
                                .frame(width: 24, height: 24)

                            Spacer().frame(width: 12)

                            VStack(alignment: .leading, spacing: 0) {
                                Text(device.displayName)
                                    .font(.poppins(16, weight: .regular)) // bodyLarge
                                    .foregroundStyle(isActive ? textBackgroundColor
                                                     : textBackgroundColor.opacity(0.7))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                if isActive {
                                    Text("Activo")
                                        .font(.poppins(12, weight: .medium)) // labelSmall, 12sp override
                                        .foregroundStyle(textBackgroundColor.opacity(0.5))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            if isActive {
                                Image(systemName: "checkmark") // R.drawable.check
                                    .font(.system(size: 20))
                                    .foregroundStyle(textBackgroundColor)
                                    .frame(width: 20, height: 20)
                            }
                        }
                        .padding(12)
                        .background(isActive ? textBackgroundColor.opacity(0.15) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }

                Spacer().frame(height: 8)

                // Close button
                Button {
                    onDismiss()
                } label: {
                    Text("Close") // R.string.close
                        .font(.poppins(16, weight: .regular)) // bodyLarge
                        .foregroundStyle(Color.white) // onSecondaryContainer
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .background(OTTheme.primaryContainer) // secondaryContainer
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .padding(.vertical, 4)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(OTTheme.surface)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
            .transition(.move(edge: .bottom))
        }
    }
}

// MARK: - ArtistSeparatorsDialog.kt (230 lines)

/// FlowRow(horizontalArrangement = spacedBy(h), verticalArrangement = spacedBy(v)).
struct OTFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                widest = max(widest, x - horizontalSpacing)
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
        widest = max(widest, x > 0 ? x - horizontalSpacing : 0)
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout Void) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Material3 Button: filled primary, height 40, horizontal padding 24,
/// labelLarge, fully rounded; disabled = onSurface @ 0.12 container.
struct OTDialogFilledButton: View {
    var title: String
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.38))
                .padding(.horizontal, 24)
                .frame(height: 40)
                .background(enabled ? OTTheme.accent : Color.white.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Material3 TextButton: primary labelLarge, height 40, horizontal padding 12.
struct OTDialogTextButton: View {
    var title: String
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(enabled ? OTTheme.accent : Color.white.opacity(0.38))
                .padding(.horizontal, 12)
                .frame(height: 40)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// Dialog(usePlatformDefaultWidth = false) + Surface(AlertDialogDefaults.shape
/// = 28 radius, containerColor = surfaceContainerHigh, padding 24 around,
/// content padding 24). Scrim tap = onDismissRequest.
struct OTComponentDialogCard<Content: View>: View {
    var onDismiss: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .padding(24)
        }
    }
}

/// ArtistSeparatorsDialog: editable FlowRow of separator symbol chips plus a
/// circular add chip; nested AlertDialog to add one symbol (max 1 char,
/// duplicates ignored); Save joins the symbols back into one string and does
/// NOT dismiss itself (Android leaves dismissal to the caller).
struct OTArtistSeparatorsDialog: View {
    var currentSeparators: String
    var onDismiss: () -> Void
    var onSave: (String) -> Void

    @State private var separatorsList: [String] = []
    @State private var showAddSymbolDialog = false
    @State private var newSymbolInput = ""
    @FocusState private var symbolFieldFocused: Bool

    var body: some View {
        ZStack {
            OTComponentDialogCard(onDismiss: onDismiss) {
                Text("Symbols to split artists") // R.string.artist_separators
                    .font(.poppins(24, weight: .regular)) // headlineSmall
                    .foregroundStyle(Color.white)

                Spacer().frame(height: 16)

                OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(Array(separatorsList.enumerated()), id: \.offset) { _, symbol in
                        OTSeparatorChip(symbol: symbol) {
                            // separatorsList.remove(symbol): first occurrence only
                            if let index = separatorsList.firstIndex(of: symbol) {
                                separatorsList.remove(at: index)
                            }
                        }
                    }

                    // Add button chip: 40 circle, surfaceVariant, 1 outline border
                    Button {
                        showAddSymbolDialog = true
                    } label: {
                        Image(systemName: "plus") // R.drawable.add
                            .font(.system(size: 20))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .frame(width: 40, height: 40)
                            .background(OTTheme.surfaceContainerHigh)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(OTTheme.outline, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add symbol")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(height: 24)

                HStack(spacing: 0) {
                    Spacer()
                    OTDialogTextButton(title: "Cancel") { onDismiss() }
                    Spacer().frame(width: 8)
                    OTDialogFilledButton(title: "Save") {
                        onSave(separatorsList.joined())
                    }
                }
            }

            if showAddSymbolDialog {
                // AlertDialog(title = add_symbol, OutlinedTextField(enter_symbol))
                OTComponentDialogCard(onDismiss: { showAddSymbolDialog = false }) {
                    Text("Add symbol") // R.string.add_symbol
                        .font(.poppins(24, weight: .regular)) // headlineSmall
                        .foregroundStyle(Color.white)

                    Spacer().frame(height: 16)

                    // OutlinedTextField, singleLine, input capped at 1 char
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enter symbol") // R.string.enter_symbol (field label)
                            .font(.poppins(12, weight: .regular))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        TextField("", text: $newSymbolInput)
                            .font(.poppins(16, weight: .regular))
                            .foregroundStyle(Color.white)
                            .focused($symbolFieldFocused)
                            .autocorrectionDisabled()
                            .onChange(of: newSymbolInput) { _, newValue in
                                if newValue.count > 1 {
                                    newSymbolInput = String(newValue.prefix(1))
                                }
                            }
                            .padding(.horizontal, 16)
                            .frame(height: 56)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(symbolFieldFocused ? OTTheme.accent : OTTheme.outline,
                                            lineWidth: symbolFieldFocused ? 2 : 1)
                            )
                    }

                    Spacer().frame(height: 24)

                    HStack(spacing: 8) {
                        Spacer()
                        OTDialogTextButton(title: "Cancel") {
                            newSymbolInput = ""
                            showAddSymbolDialog = false
                        }
                        OTDialogFilledButton(title: "Add symbol",
                                             enabled: !newSymbolInput.isEmpty) {
                            if !newSymbolInput.isEmpty && !separatorsList.contains(newSymbolInput) {
                                separatorsList.append(newSymbolInput)
                            }
                            newSymbolInput = ""
                            showAddSymbolDialog = false
                        }
                    }
                }
            }
        }
        .onAppear {
            // remember(currentSeparators) { currentSeparators.toList()... }
            separatorsList = currentSeparators.map { String($0) }
        }
        .onChange(of: currentSeparators) { _, newValue in
            separatorsList = newValue.map { String($0) }
        }
    }
}

/// SeparatorChip: radius 20, surfaceVariant, 1 outline border, padding
/// start 12 / end 4 / vertical 6, "\"symbol\"" bodyMedium, 24 close circle
/// (surface @ 0.5) with 14 close icon.
struct OTSeparatorChip: View {
    var symbol: String
    var onRemove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Text("\"\(symbol)\"")
                .font(.poppins(14, weight: .regular)) // bodyMedium
                .foregroundStyle(OTTheme.onSurfaceVariant)

            Spacer().frame(width: 4)

            Button(action: onRemove) {
                Image(systemName: "xmark") // R.drawable.close
                    .font(.system(size: 14))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(width: 24, height: 24)
                    .background(OTTheme.surface.opacity(0.5))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 6)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(OTTheme.outline, lineWidth: 1))
    }
}

// MARK: - AssignTagsDialog.kt (327 lines)

/// TagEntity(id, name, color = "#FF6B6B") as a value type; the Android dialog
/// reads database.allTags() / playlistTags(playlistId) flows and writes via
/// database.transaction { } — here the caller passes values in and receives
/// the selected ids back through the save closures.
struct OTTagItem: Identifiable, Hashable {
    var id: String
    var name: String
    var colorHex: String = "#FF6B6B"

    /// Color(tag.color.toColorInt())
    var color: Color {
        var hex = colorHex.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        var value: UInt64 = 0
        guard Scanner(string: hex).scanHexInt64(&value) else { return OTTheme.accent }
        switch hex.count {
        case 8: // AARRGGBB
            return Color(red: Double((value >> 16) & 0xFF) / 255,
                         green: Double((value >> 8) & 0xFF) / 255,
                         blue: Double(value & 0xFF) / 255,
                         opacity: Double((value >> 24) & 0xFF) / 255)
        case 6: // RRGGBB
            return Color(red: Double((value >> 16) & 0xFF) / 255,
                         green: Double((value >> 8) & 0xFF) / 255,
                         blue: Double(value & 0xFF) / 255)
        default:
            return OTTheme.accent
        }
    }
}

/// TagChip.kt as used by this dialog (selected state only): radius 20,
/// background tag color @ 0.35 selected / 0.12 unselected (animated),
/// border 2.5 selected / 1.5 unselected in tag color, 16 color circle with
/// 12 white check when selected, name bodyMedium in tag color,
/// padding start 8 / end 12 / vertical 6, spacing 6.
struct OTTagAssignChip: View {
    var tag: OTTagItem
    var selected: Bool = false
    var onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 6) {
                ZStack {
                    Circle().fill(tag.color).frame(width: 16, height: 16)
                    if selected {
                        Image(systemName: "checkmark") // R.drawable.check
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white)
                    }
                }
                Text(tag.name)
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(tag.color)
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .background(tag.color.opacity(selected ? 0.35 : 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(tag.color, lineWidth: selected ? 2.5 : 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20))
            .animation(.default, value: selected) // animateColorAsState
        }
        .buttonStyle(.plain)
    }
}

/// AssignTagsDialog: FlowRow of toggleable tag chips for one playlist,
/// Manage tags / Assign tags to playlists text buttons, Cancel / Save.
/// Save = removeAllPlaylistTags + addTagToPlaylist per selected id, then dismiss.
struct OTAssignTagsDialog: View {
    var allTags: [OTTagItem]
    var currentTagIds: Set<String>
    var playlistId: String
    var playlists: [PlaylistItem] = [] // editablePlaylistsByCreateDateAsc()
    var onDismiss: () -> Void
    /// database.transaction { removeAllPlaylistTags; addTagToPlaylist... }
    var onSave: (Set<String>) -> Void = { _ in }
    /// database.transaction { addTagsToPlaylists(playlistIds, tagIds) }
    var onSaveToPlaylists: ([String], [String]) -> Void = { _, _ in }
    /// TagsManagementDialog.kt lives in another batch; parent wires it here.
    var manageTagsDialog: (() -> AnyView)? = nil

    @State private var selectedTagIds: Set<String> = []
    @State private var showManageTagsDialog = false
    @State private var showAssignToPlaylistsDialog = false

    var body: some View {
        ZStack {
            OTComponentDialogCard(onDismiss: onDismiss) {
                Text("Assign tags") // R.string.assign_tags
                    .font(.poppins(24, weight: .regular)) // headlineSmall
                    .foregroundStyle(Color.white)

                Spacer().frame(height: 16)

                if allTags.isEmpty {
                    Text("No tags available") // R.string.no_tags_available
                        .font(.poppins(14, weight: .regular)) // bodyMedium
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .padding(.vertical, 16)
                } else {
                    // FlowRow weight(1f, fill = false) + verticalScroll:
                    // iOS caps the scroll area instead of a weighted column.
                    ScrollView(.vertical, showsIndicators: false) {
                        OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(allTags) { tag in
                                OTTagAssignChip(tag: tag,
                                                selected: selectedTagIds.contains(tag.id)) {
                                    if selectedTagIds.contains(tag.id) {
                                        selectedTagIds.remove(tag.id)
                                    } else {
                                        selectedTagIds.insert(tag.id)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 360)
                }

                Spacer().frame(height: 24)

                VStack(alignment: .leading, spacing: 8) {
                    OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        OTDialogTextButton(title: "Manage tags") { // R.string.manage_tags
                            showManageTagsDialog = true
                        }
                        OTDialogTextButton(title: "Assign tags to playlists", // R.string.assign_tags_to_playlists
                                           enabled: !allTags.isEmpty) {
                            showAssignToPlaylistsDialog = true
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 8) {
                        Spacer()
                        OTDialogTextButton(title: "Cancel") { onDismiss() }
                        OTDialogFilledButton(title: "Save") {
                            onSave(selectedTagIds)
                            onDismiss()
                        }
                    }
                }
            }

            if showManageTagsDialog, let manageTagsDialog {
                manageTagsDialog()
            }

            if showAssignToPlaylistsDialog {
                OTAssignTagsToPlaylistsDialog(
                    allTags: allTags,
                    playlists: playlists,
                    initialSelectedTagIds: selectedTagIds,
                    initialSelectedPlaylistIds: [playlistId],
                    onDismiss: { showAssignToPlaylistsDialog = false },
                    onSave: onSaveToPlaylists
                )
            }
        }
        .onAppear {
            // remember(currentTagIds) { mutableStateOf(currentTagIds) }
            selectedTagIds = currentTagIds
        }
        .onChange(of: currentTagIds) { _, newValue in
            selectedTagIds = newValue
        }
    }
}

/// AssignTagsToPlaylistsDialog (private in Kotlin): tag FlowRow capped at
/// 200 height, reversed playlist LazyColumn capped at 360 with checkboxes,
/// Save enabled only when both selections are non-empty.
struct OTAssignTagsToPlaylistsDialog: View {
    var allTags: [OTTagItem]
    var playlists: [PlaylistItem]
    var initialSelectedTagIds: Set<String>
    var initialSelectedPlaylistIds: Set<String>
    var onDismiss: () -> Void
    var onSave: ([String], [String]) -> Void = { _, _ in }

    @State private var selectedTagIds: Set<String> = []
    @State private var selectedPlaylistIds: Set<String> = []

    var body: some View {
        OTComponentDialogCard(onDismiss: onDismiss) {
            Text("Assign tags to playlists") // R.string.assign_tags_to_playlists
                .font(.poppins(24, weight: .regular)) // headlineSmall
                .foregroundStyle(Color.white)

            Spacer().frame(height: 16)

            if allTags.isEmpty {
                Text("No tags available")
                    .font(.poppins(14, weight: .regular))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .padding(.vertical, 16)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(allTags) { tag in
                            OTTagAssignChip(tag: tag,
                                            selected: selectedTagIds.contains(tag.id)) {
                                if selectedTagIds.contains(tag.id) {
                                    selectedTagIds.remove(tag.id)
                                } else {
                                    selectedTagIds.insert(tag.id)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 200) // heightIn(max = 200.dp)
            }

            if !playlists.isEmpty {
                Spacer().frame(height: 16)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        // items(playlists.asReversed(), key = { it.id })
                        ForEach(Array(playlists.reversed())) { playlist in
                            let isSelected = selectedPlaylistIds.contains(playlist.id)
                            HStack(spacing: 0) {
                                // PlaylistListItem(playlist, weight(1f)):
                                // 48 thumbnail radius 10, title + subtitle, 64 row.
                                HStack(spacing: 12) {
                                    ArtworkView(url: playlist.thumbnailURL,
                                                size: OTTheme.listThumbnailSize,
                                                cornerRadius: OTTheme.thumbnailCornerRadius)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.title)
                                            .font(.poppins(16, weight: .regular))
                                            .foregroundStyle(Color.white)
                                            .lineLimit(1)
                                        let subtitle = [playlist.author?.name, playlist.songCountText]
                                            .compactMap { $0 }
                                            .joined(separator: " • ")
                                        if !subtitle.isEmpty {
                                            Text(subtitle)
                                                .font(.poppins(14, weight: .regular))
                                                .foregroundStyle(OTTheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: OTTheme.listItemHeight)

                                // Checkbox(checked = isSelected)
                                Button {
                                    togglePlaylist(playlist.id, checked: !isSelected)
                                } label: {
                                    Image(systemName: isSelected
                                          ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 20))
                                        .foregroundStyle(isSelected ? OTTheme.accent
                                                         : OTTheme.onSurfaceVariant)
                                        .frame(width: 40, height: 40)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                togglePlaylist(playlist.id, checked: !isSelected)
                            }
                        }
                    }
                }
                .frame(maxHeight: 360) // heightIn(max = 360.dp)
            }

            Spacer().frame(height: 24)

            HStack(spacing: 0) {
                OTDialogTextButton(title: "Cancel") { onDismiss() }
                Spacer()
                OTDialogFilledButton(
                    title: "Save",
                    enabled: !selectedPlaylistIds.isEmpty && !selectedTagIds.isEmpty
                ) {
                    onSave(Array(selectedPlaylistIds), Array(selectedTagIds))
                    onDismiss()
                }
            }
        }
        .onAppear {
            selectedTagIds = initialSelectedTagIds
            selectedPlaylistIds = initialSelectedPlaylistIds
        }
    }

    private func togglePlaylist(_ id: String, checked: Bool) {
        if checked {
            selectedPlaylistIds.insert(id)
        } else {
            selectedPlaylistIds.remove(id)
        }
    }
}

// MARK: - AutoResizeText.kt (105 lines)

/// FontSizeRange(min, max, step = 1.sp) with the same init requirements.
struct OTFontSizeRange: Hashable {
    var min: CGFloat
    var max: CGFloat
    var step: CGFloat = 1 // DEFAULT_TEXT_STEP = 1.sp

    init(min: CGFloat, max: CGFloat, step: CGFloat = 1) {
        precondition(min < max, "min should be less than max")
        precondition(step > 0, "step should be greater than 0")
        self.min = min
        self.max = max
        self.step = step
    }

    /// max, max-step, ... down to min (the sizes the Android loop walks).
    var candidateSizes: [CGFloat] {
        var sizes: [CGFloat] = []
        var value = max
        while value > min && sizes.count < 512 {
            sizes.append(value)
            value -= step
        }
        sizes.append(min)
        return sizes
    }
}

enum OTTextDecoration {
    case none, underline, lineThrough // TextDecoration.Underline / LineThrough
}

/// AutoResizeText: starts at fontSizeRange.max and steps the font down until
/// the text no longer overflows its height (or hits min), hiding the text
/// until readyToDraw. iOS equivalent: ViewThatFits(in: .vertical) over the
/// same candidate sizes picks the first that fits — same result, no flash
/// frame, so readyToDraw is implicit.
struct OTAutoResizeText: View {
    var text: String
    var fontSizeRange: OTFontSizeRange
    var color: Color = .primary // Color.Unspecified -> LocalContentColor
    var italic: Bool = false // fontStyle = FontStyle.Italic
    var fontWeight: Font.Weight = .regular
    var letterSpacing: CGFloat = 0
    var textDecoration: OTTextDecoration = .none
    var textAlign: TextAlignment = .leading
    var lineHeight: CGFloat? = nil // TextUnit.Unspecified when nil
    var truncationMode: Text.TruncationMode = .clip // TextOverflow.Clip default
    var softWrap: Bool = true
    var maxLines: Int = Int.max

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(fontSizeRange.candidateSizes, id: \.self) { fontSize in
                styledText(fontSize: fontSize)
            }
        }
    }

    private func styledText(fontSize: CGFloat) -> some View {
        Text(text)
            .font(.poppins(fontSize, weight: fontWeight))
            .italic(italic)
            .tracking(letterSpacing)
            .underline(textDecoration == .underline)
            .strikethrough(textDecoration == .lineThrough)
            .foregroundStyle(color)
            .multilineTextAlignment(textAlign)
            .lineSpacing(lineHeight.map { max(0, $0 - fontSize) } ?? 0)
            .truncationMode(truncationMode)
            .lineLimit(maxLines == Int.max ? nil : maxLines)
            .fixedSize(horizontal: !softWrap, vertical: false)
    }
}

// MARK: - BigSeekBar.kt (54 lines)

/// BigSeekBar: Material3 Slider, valueRange 0..1, steps = 19, thumb = 0dp
/// spacer (invisible), custom PlayerSliderTrack height 10, overall height 50,
/// full width. Colors from PlayerSliderColors.standardSliderColors(color):
/// active track/tick = color, inactive track = white @ 0.15
/// (Config.INACTIVE_TRACK_ALPHA), inactive tick = onSurfaceVariant default.
/// NOTE: the Android `background` parameter (surfaceTint @ 0.13) is declared
/// but never used in the body — kept here for API parity, also unused.
struct OTBigSeekBar: View {
    var progressProvider: () -> Float
    var onProgressChange: (Float) -> Void
    var background: Color = Color.white.opacity(0.13)
    var color: Color = OTTheme.accent // MaterialTheme.colorScheme.primary
    var steps: Int = 19

    @Environment(\.layoutDirection) private var layoutDirection
    @State private var dragFraction: CGFloat?

    private var fraction: CGFloat {
        if let dragFraction { return dragFraction }
        return CGFloat(min(max(progressProvider(), 0), 1))
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let isRtl = layoutDirection == .rightToLeft
            ZStack(alignment: .leading) {
                // PlayerSliderTrack.drawTrack: inactive line, round cap, 10 thick
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: width, height: 10)
                // Active line from start to fraction
                Capsule()
                    .fill(color)
                    .frame(width: max(10, width * fraction), height: 10)
                    .offset(x: isRtl ? width - max(10, width * fraction) : 0)
                // Ticks: stepsToTickFractions = (steps + 2) fractions i/(steps+1),
                // tickSize 2dp diameter, active when tick <= activeRangeEnd.
                ForEach(tickFractions, id: \.self) { tick in
                    Circle()
                        .fill(tick > fraction ? OTTheme.onSurfaceVariant : color)
                        .frame(width: 2, height: 2)
                        .offset(x: (isRtl ? width * (1 - tick) : width * tick) - 1)
                }
            }
            .frame(width: width, height: 50)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        updateProgress(locationX: value.location.x, width: width, isRtl: isRtl)
                    }
                    .onEnded { _ in
                        dragFraction = nil
                    }
            )
        }
        .frame(height: 50)
        .frame(maxWidth: .infinity)
    }

    private var tickFractions: [CGFloat] {
        guard steps > 0 else { return [] }
        return (0...(steps + 1)).map { CGFloat($0) / CGFloat(steps + 1) }
    }

    private func updateProgress(locationX: CGFloat, width: CGFloat, isRtl: Bool) {
        guard width > 0 else { return }
        var raw = min(max(locationX / width, 0), 1)
        if isRtl { raw = 1 - raw }
        // Material3 Slider with steps snaps to 1/(steps+1) increments.
        let snapped = steps > 0
            ? (raw * CGFloat(steps + 1)).rounded() / CGFloat(steps + 1)
            : raw
        dragFraction = snapped
        onProgressChange(Float(snapped))
    }
}

// MARK: - BottomSheet.kt (376 lines)

/// EXPANDED_ANCHOR = 2, COLLAPSED_ANCHOR = 1, DISMISSED_ANCHOR = 0.
enum OTBottomSheetAnchor: Int {
    case dismissed = 0
    case collapsed = 1
    case expanded = 2
}

/// BottomSheetState: Animatable<Dp> value between dismissedBound (lower) and
/// expandedBound (upper), collapsedBound in between. Animation specs from
/// constants/Dimensions.kt: BottomSheetAnimationSpec = spring(dampingRatio =
/// NoBouncy 1.0, stiffness = MediumLow 400) -> response 2pi/sqrt(400) ~= 0.31;
/// BottomSheetSoftAnimationSpec = spring(NoBouncy, StiffnessLow 200) -> ~0.44.
/// SwiftUI animates the presentation while the model value jumps to target,
/// so isExpanded/isCollapsed flip at animation start (Android flips at end).
final class OTBottomSheetState: ObservableObject {
    let dismissedBound: CGFloat
    let expandedBound: CGFloat
    let collapsedBound: CGFloat
    private let onAnchorChanged: (Int) -> Void

    @Published private(set) var value: CGFloat
    @Published private(set) var anchor: OTBottomSheetAnchor

    static let animationSpec = Animation.spring(response: 0.31, dampingFraction: 1.0)
    static let softAnimationSpec = Animation.spring(response: 0.44, dampingFraction: 1.0)

    init(dismissedBound: CGFloat,
         expandedBound: CGFloat,
         collapsedBound: CGFloat? = nil,
         initialAnchor: OTBottomSheetAnchor = .dismissed,
         onAnchorChanged: @escaping (Int) -> Void = { _ in }) {
        self.dismissedBound = min(dismissedBound, expandedBound)
        self.expandedBound = expandedBound
        self.collapsedBound = collapsedBound ?? dismissedBound
        self.onAnchorChanged = onAnchorChanged
        self.anchor = initialAnchor
        switch initialAnchor {
        case .expanded: self.value = expandedBound
        case .collapsed: self.value = collapsedBound ?? dismissedBound
        case .dismissed: self.value = min(dismissedBound, expandedBound)
        }
    }

    var isDismissed: Bool { value == dismissedBound }
    var isCollapsed: Bool { value == collapsedBound }
    var isExpanded: Bool { value == expandedBound }

    /// 1 - (upperBound - value) / (upperBound - collapsedBound)
    var progress: CGFloat {
        let range = expandedBound - collapsedBound
        guard range != 0 else { return 1 }
        return 1 - (expandedBound - value) / range
    }

    func collapse(animationSpec: Animation) {
        onAnchorChanged(OTBottomSheetAnchor.collapsed.rawValue)
        anchor = .collapsed
        withAnimation(animationSpec) { value = collapsedBound }
    }

    func expand(animationSpec: Animation) {
        onAnchorChanged(OTBottomSheetAnchor.expanded.rawValue)
        anchor = .expanded
        withAnimation(animationSpec) { value = expandedBound }
    }

    private func collapse() { collapse(animationSpec: Self.animationSpec) }
    private func expand() { expand(animationSpec: Self.animationSpec) }

    func collapseSoft() { collapse(animationSpec: Self.softAnimationSpec) }
    func expandSoft() { expand(animationSpec: Self.softAnimationSpec) }

    func dismiss() {
        onAnchorChanged(OTBottomSheetAnchor.dismissed.rawValue)
        anchor = .dismissed
        withAnimation(Self.animationSpec) { value = dismissedBound }
    }

    func snapTo(_ newValue: CGFloat) {
        value = min(max(newValue, dismissedBound), expandedBound)
    }

    /// DraggableState dispatchRawDelta: snapTo(value - delta) (drag down =
    /// positive delta = value decreases). Returns the consumed delta.
    @discardableResult
    func dispatchRawDelta(_ delta: CGFloat) -> CGFloat {
        let old = value
        snapTo(value - delta)
        return old - value
    }

    /// performFling(velocity, onDismiss): velocity > 250 expand,
    /// < -250 dismiss (if below collapsed and onDismiss set) else collapse,
    /// otherwise snap to nearest anchor range. The l1/l2 half-ranges are
    /// reproduced literally ((collapsed - dismissed) / 2, not midpoints).
    func performFling(velocity: CGFloat, onDismiss: (() -> Void)?) {
        if velocity > 250 {
            expand()
        } else if velocity < -250 {
            if value < collapsedBound && onDismiss != nil {
                dismiss()
                onDismiss?()
            } else {
                collapse()
            }
        } else {
            let l0 = dismissedBound
            let l1 = (collapsedBound - dismissedBound) / 2
            let l2 = (expandedBound - collapsedBound) / 2
            let l3 = expandedBound

            // Kotlin `in l0..l1` is an empty range when l0 > l1; Swift
            // ClosedRange would trap, so compare bounds explicitly.
            if value >= l0 && value <= l1 {
                if onDismiss != nil {
                    dismiss()
                    onDismiss?()
                } else {
                    collapse()
                }
            } else if value >= l1 && value <= l2 {
                collapse()
            } else if value >= l2 && value <= l3 {
                expand()
            }
        }
    }

    // preUpPostDownNestedScrollConnection. SwiftUI ScrollView has no
    // pre/post-scroll interception API, so this logic is exposed for a
    // custom scroll container / gesture coordinator to call; the sheet's own
    // drag gesture below covers direct dragging. Returns consumed delta.
    private var nestedScrollIsTopReached = false

    func nestedScrollOnPreScroll(availableY: CGFloat, isUserInput: Bool) -> CGFloat {
        if isExpanded && availableY < 0 {
            nestedScrollIsTopReached = false
        }
        if nestedScrollIsTopReached && availableY < 0 && isUserInput {
            dispatchRawDelta(availableY)
            return availableY
        }
        return 0
    }

    func nestedScrollOnPostScroll(consumedY: CGFloat, availableY: CGFloat,
                                  isUserInput: Bool) -> CGFloat {
        if !nestedScrollIsTopReached {
            nestedScrollIsTopReached = consumedY == 0 && availableY > 0
        }
        if nestedScrollIsTopReached && isUserInput {
            dispatchRawDelta(availableY)
            return availableY
        }
        return 0
    }

    /// onPreFling: returns consumed velocity.
    func nestedScrollOnPreFling(availableY: CGFloat) -> CGFloat {
        if nestedScrollIsTopReached {
            performFling(velocity: -availableY, onDismiss: nil)
            return availableY
        }
        return 0
    }

    func nestedScrollOnPostFling() {
        nestedScrollIsTopReached = false
    }
}

/// rememberBottomSheetState(dismissedBound, expandedBound, collapsedBound =
/// dismissedBound, initialAnchor = DISMISSED_ANCHOR): previousAnchor is
/// rememberSaveable — persisted here in @AppStorage by the owning view via
/// onAnchorChanged; this factory mirrors the initial-value resolution.
enum OTBottomSheetStateFactory {
    static func make(dismissedBound: CGFloat,
                     expandedBound: CGFloat,
                     collapsedBound: CGFloat? = nil,
                     previousAnchor: Int = OTBottomSheetAnchor.dismissed.rawValue,
                     onAnchorChanged: @escaping (Int) -> Void = { _ in }) -> OTBottomSheetState {
        // else -> error("Unknown BottomSheet anchor")
        guard let anchor = OTBottomSheetAnchor(rawValue: previousAnchor) else {
            preconditionFailure("Unknown BottomSheet anchor")
        }
        return OTBottomSheetState(dismissedBound: dismissedBound,
                                  expandedBound: expandedBound,
                                  collapsedBound: collapsedBound,
                                  initialAnchor: anchor,
                                  onAnchorChanged: onAnchorChanged)
    }
}

/// BottomSheet(state, backgroundColor, onDismiss, collapsedContent, content):
/// full-size box offset down by (expandedBound - value), top corners 16
/// unless expanded, background alpha scaled by clamped progress, expanded
/// content alpha = clamp((progress - 0.25) * 4), collapsed content alpha =
/// 1 - min(progress * 4, 1), height = collapsedBound, tap expands softly.
/// Android BackHandler(collapseSoft) when not collapsed/dismissed has no iOS
/// equivalent (no system back button); callers wire their own back/close UI
/// to state.collapseSoft().
struct OTBottomSheet<CollapsedContent: View, Content: View>: View {
    @ObservedObject var state: OTBottomSheetState
    var backgroundColor: Color
    var onDismiss: (() -> Void)? = nil
    @ViewBuilder var collapsedContent: () -> CollapsedContent
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            if !state.isCollapsed {
                content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(Double(min(max((state.progress - 0.25) * 4, 0), 1)))
            }

            if !state.isExpanded && (onDismiss == nil || !state.isDismissed) {
                collapsedContent()
                    .frame(maxWidth: .infinity)
                    .frame(height: state.collapsedBound, alignment: .top)
                    .opacity(Double(1 - min(state.progress * 4, 1)))
                    .contentShape(Rectangle())
                    .onTapGesture { state.expandSoft() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(backgroundColor.opacity(Double(min(max(state.progress, 0), 1))))
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: state.isExpanded ? 0 : 16,
            topTrailingRadius: state.isExpanded ? 0 : 16))
        .offset(y: max(0, state.expandedBound - state.value))
        .otBottomSheetDraggable(state: state, onDismiss: onDismiss)
    }
}

/// Modifier.bottomSheetDraggable(state, onDismiss): vertical drag with
/// VelocityTracker; onDragCancel snaps to collapsed (SwiftUI DragGesture has
/// no cancel callback, so cancellation is not observable — noted, not faked);
/// onDragEnd velocity = -trackerVelocity.y, then performFling.
struct OTBottomSheetDraggableModifier: ViewModifier {
    @ObservedObject var state: OTBottomSheetState
    var onDismiss: (() -> Void)?

    @State private var lastTranslation: CGFloat = 0
    @State private var samples: [(time: Date, translation: CGFloat)] = []

    func body(content: Content) -> some View {
        content.gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { gesture in
                    let delta = gesture.translation.height - lastTranslation
                    lastTranslation = gesture.translation.height
                    samples.append((Date(), gesture.translation.height))
                    if samples.count > 8 { samples.removeFirst(samples.count - 8) }
                    state.dispatchRawDelta(delta)
                }
                .onEnded { gesture in
                    let velocityY = trackerVelocityY(endTranslation: gesture.translation.height)
                    lastTranslation = 0
                    samples = []
                    state.performFling(velocity: -velocityY, onDismiss: onDismiss)
                }
        )
    }

    /// VelocityTracker.calculateVelocity().y in pt/sec from recent samples.
    private func trackerVelocityY(endTranslation: CGFloat) -> CGFloat {
        guard let first = samples.first, let last = samples.last else { return 0 }
        let dt = last.time.timeIntervalSince(first.time)
        guard dt > 0.001 else { return 0 }
        return (endTranslation - first.translation) / CGFloat(dt)
    }
}

extension View {
    func otBottomSheetDraggable(state: OTBottomSheetState,
                                onDismiss: (() -> Void)? = nil) -> some View {
        modifier(OTBottomSheetDraggableModifier(state: state, onDismiss: onDismiss))
    }
}

// MARK: - BottomSheetMenu.kt (109 lines)

/// LocalFrostedGlass / FrostedGlassTokens (ui/theme/Theme.kt) as used by
/// BottomSheetMenu.kt and BottomSheetPage.kt: surfaceAlpha 0.82, border 1dp
/// vertical gradient white 0.22 -> 0.05, fallbackSurfaceColor 0xFF121212.
/// isBlurSupported on Android = SDK >= O && !disableBlur; on iOS blur is
/// always available, so it tracks isEnabled unless the caller disables it.
struct OTFrostedGlassTokens {
    var isEnabled: Bool = false
    var isBlurSupported: Bool = false
    var surfaceAlpha: CGFloat = 0.82
    var borderStrokeWidth: CGFloat = 1
    var borderTopAlpha: CGFloat = 0.22
    var borderBottomAlpha: CGFloat = 0.05
    var fallbackSurfaceColor: Color = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)

    var borderGradient: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(Double(borderTopAlpha)),
                                Color.white.opacity(Double(borderBottomAlpha))],
                       startPoint: .top, endPoint: .bottom)
    }
}

struct OTFrostedGlassKey: EnvironmentKey {
    static let defaultValue = OTFrostedGlassTokens()
}

/// MenuState: isVisible + content, show(content) / dismiss().
/// LocalMenuState = compositionLocalOf { MenuState() } -> environment value.
final class OTBottomSheetMenuState: ObservableObject {
    @Published var isVisible: Bool
    @Published var content: AnyView

    init(isVisible: Bool = false, content: AnyView = AnyView(EmptyView())) {
        self.isVisible = isVisible
        self.content = content
    }

    func show<Content: View>(@ViewBuilder content: () -> Content) {
        isVisible = true
        self.content = AnyView(content())
    }

    func dismiss() {
        isVisible = false
    }
}

struct OTBottomSheetMenuStateKey: EnvironmentKey {
    static let defaultValue = OTBottomSheetMenuState()
}

extension EnvironmentValues {
    var otComponentFrostedGlass: OTFrostedGlassTokens {
        get { self[OTFrostedGlassKey.self] }
        set { self[OTFrostedGlassKey.self] = newValue }
    }
    var otMenuState: OTBottomSheetMenuState {
        get { self[OTBottomSheetMenuStateKey.self] }
        set { self[OTBottomSheetMenuStateKey.self] = newValue }
    }
}

/// BottomSheetMenu(state, background = surface): ModalBottomSheet filling the
/// height, drag handle 40x4 radius 2 onSurfaceVariant @ 0.4 with 12 vertical
/// padding, content column horizontal padding 20. Frosted glass: container
/// 0xD91E1E1E when blur supported, else fallback @ 0.90, plus the 1dp
/// gradient border in BottomSheetDefaults.ExpandedShape (top radius 28).
/// Dismiss clears focus on Android (LocalFocusManager.clearFocus); SwiftUI
/// focus belongs to the content, so dismissal just flips state.isVisible.
struct OTBottomSheetMenuHost: View {
    @ObservedObject var state: OTBottomSheetMenuState
    var background: Color = OTTheme.surface

    @Environment(\.otComponentFrostedGlass) private var frostedGlass

    private var effectiveBackground: Color {
        if frostedGlass.isEnabled {
            return frostedGlass.isBlurSupported
                ? Color(red: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255, opacity: 0xD9 / 255)
                : frostedGlass.fallbackSurfaceColor.opacity(0.90)
        }
        return background
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .sheet(isPresented: $state.isVisible) {
                VStack(spacing: 0) {
                    // dragHandle
                    RoundedRectangle(cornerRadius: 2)
                        .fill(OTTheme.onSurfaceVariant.opacity(0.4))
                        .frame(width: 40, height: 4)
                        .padding(.vertical, 12)

                    VStack(alignment: .leading, spacing: 0) {
                        state.content
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background {
                    if frostedGlass.isEnabled && frostedGlass.isBlurSupported {
                        Rectangle().fill(.ultraThinMaterial)
                        effectiveBackground
                    } else {
                        effectiveBackground
                    }
                }
                .overlay {
                    if frostedGlass.isEnabled {
                        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                            .stroke(frostedGlass.borderGradient,
                                    lineWidth: frostedGlass.borderStrokeWidth)
                            .ignoresSafeArea()
                    }
                }
                .presentationDetents([.large]) // fillMaxHeight
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(28)
            }
    }
}

// MARK: - BottomSheetPage.kt (185 lines)

/// BottomSheetPageState: isVisible + content, show(content) / dismiss().
/// LocalBottomSheetPageState = compositionLocalOf { BottomSheetPageState() }.
final class OTBottomSheetPageState: ObservableObject {
    @Published var isVisible: Bool
    @Published var content: AnyView

    init(isVisible: Bool = false, content: AnyView = AnyView(EmptyView())) {
        self.isVisible = isVisible
        self.content = content
    }

    func show<Content: View>(@ViewBuilder content: () -> Content) {
        isVisible = true
        self.content = AnyView(content())
    }

    func dismiss() {
        isVisible = false
    }
}

struct OTBottomSheetPageStateKey: EnvironmentKey {
    static let defaultValue = OTBottomSheetPageState()
}

extension EnvironmentValues {
    var otBottomSheetPageState: OTBottomSheetPageState {
        get { self[OTBottomSheetPageStateKey.self] }
        set { self[OTBottomSheetPageStateKey.self] = newValue }
    }
}

/// BottomSheetPage(state, background = surfaceColorAtElevation(
/// NavigationBarDefaults.Elevation)): scrim (scrim @ 0.5, tap dismisses,
/// fade 300ms) + sheet sliding in vertically (300ms), top padding 100 below
/// the status bar, ShapeDefaults.Large (16 radius) clip, drag handle 32x4
/// radius 2 onSurfaceVariant @ 0.4 with 12 vertical padding, content
/// horizontal padding 16 / bottom 32. Vertical drag accumulates dragOffset
/// (sheet itself does not move, as on Android); drag end > 100 dismisses,
/// then dragOffset resets to 0. BackHandler(dismiss) and LaunchedEffect
/// clearFocus have no direct iOS equivalent — dismissal is via scrim tap /
/// drag / state.dismiss().
struct OTBottomSheetPageView: View {
    @ObservedObject var state: OTBottomSheetPageState
    var background: Color = OTTheme.surfaceContainer // surfaceColorAtElevation(3dp)

    @Environment(\.otComponentFrostedGlass) private var frostedGlass
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if state.isVisible {
                // AnimatedVisibility fadeIn/fadeOut tween(300) scrim
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture { state.dismiss() }
                    .transition(.opacity)

                // AnimatedVisibility slideInVertically/slideOutVertically tween(300)
                VStack(spacing: 0) {
                    Spacer(minLength: 100) // padding(top = 100.dp) + status bar inset

                    VStack(spacing: 0) {
                        // Drag handle at the top center
                        RoundedRectangle(cornerRadius: 2)
                            .fill(OTTheme.onSurfaceVariant.opacity(0.4))
                            .frame(width: 32, height: 4)
                            .padding(.vertical, 12)

                        VStack(alignment: .leading, spacing: 0) {
                            state.content
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity)
                    .background {
                        if frostedGlass.isEnabled {
                            // frostedGlassSurface(ShapeDefaults.Large)
                            RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: 16)
                                .fill(frostedGlass.fallbackSurfaceColor
                                    .opacity(Double(frostedGlass.surfaceAlpha)))
                        } else {
                            RoundedRectangle(cornerRadius: 16).fill(background)
                        }
                    }
                    .overlay {
                        if frostedGlass.isEnabled {
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(frostedGlass.borderGradient,
                                        lineWidth: frostedGlass.borderStrokeWidth)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { gesture in
                                dragOffset = gesture.translation.height
                            }
                            .onEnded { _ in
                                if dragOffset > 100 {
                                    state.dismiss()
                                }
                                dragOffset = 0
                            }
                    )
                }
                .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: state.isVisible) // tween(300)
    }
}

// MARK: - ChipsRow.kt (224 lines)

/// Material3 FilterChip as configured in ChipsRow.kt: shape radius 16,
/// border = null, container = containerColor unselected /
/// secondaryContainer selected, label labelLarge (onSurfaceVariant
/// unselected, onSecondaryContainer selected), leading icon 18
/// (FilterChipDefaults.IconSize), height 32, padding start 8 with icon
/// else 16, end 16, icon-label spacing 8.
struct OTFilterChip: View {
    var label: String
    var selected: Bool
    var containerColor: Color = OTTheme.surfaceContainer
    var leadingIconName: String? = nil // SF Symbol name; nil = no leading icon
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let leadingIconName {
                    Image(systemName: leadingIconName)
                        .font(.system(size: 18))
                        .foregroundStyle(selected ? OTTheme.accent : OTTheme.onSurfaceVariant)
                        .frame(width: 18, height: 18)
                }
                Text(label)
                    .font(.poppins(14, weight: .medium)) // labelLarge
                    .foregroundStyle(selected ? Color.white : OTTheme.onSurfaceVariant)
                    .lineLimit(1)
            }
            .padding(.leading, leadingIconName == nil ? 16 : 8)
            .padding(.trailing, 16)
            .frame(height: 32)
            .background(selected ? OTTheme.primaryContainer : containerColor)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// ChipsRow<E>(chips, currentValue, onValueUpdate, containerColor =
/// surfaceContainer, icons): horizontally scrolling row, vertical padding 8,
/// leading spacer 12, spacer 8 after every chip. Selected chip shows the
/// done/check icon; unselected shows icons[value] if present. Android icons
/// are drawable resource ids (Map<E, Int>); here SF Symbol names.
struct OTChipsRow<E: Hashable>: View {
    var chips: [(E, String)]
    var currentValue: E
    var onValueUpdate: (E) -> Void
    var containerColor: Color = OTTheme.surfaceContainer
    var icons: [E: String] = [:]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                Spacer().frame(width: 12)

                ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                    let (value, label) = chip
                    let isSelected = currentValue == value
                    OTFilterChip(
                        label: label,
                        selected: isSelected,
                        containerColor: containerColor,
                        leadingIconName: isSelected ? "checkmark" : icons[value] // R.drawable.done
                    ) {
                        onValueUpdate(value)
                    }
                    Spacer().frame(width: 8)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
    }
}

/// ChoiceChipsRow: AssistChip (selected OptionStats label + expand_more icon
/// rotating -180deg per toggle, 400ms tween) opening a DropdownMenu of
/// options, beside an AnimatedContent (slide horizontally + fade) row of
/// FilterChips for the current option. Kotlin's generic is literally named
/// `Int` (shadowing kotlin.Int); ported as generic V.
/// OptionStats (StatsScreen.kt) = existing OTOptionStats
/// (.weeks/.months/.years/.continuous).
struct OTChoiceChipsRow<V: Hashable>: View {
    var chips: [(V, String)]
    var options: [(OTOptionStats, String)]
    var selectedOption: OTOptionStats
    var onSelectionChange: (OTOptionStats) -> Void
    var currentValue: V
    var onValueUpdate: (V) -> Void
    var containerColor: Color = OTTheme.surfaceContainer

    @State private var expandIconDegree: CGFloat = 0
    @State private var expanded = false

    private var selectedOptionLabel: String {
        switch selectedOption {
        case .weeks: return "Weeks"         // R.string.weeks
        case .months: return "Months"       // R.string.months
        case .years: return "Years"         // R.string.years
        case .continuous: return "Continuous" // R.string.continuous
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Column { AssistChip; AnimatedVisibility { DropdownMenu } }
            assistChip
                .overlay(alignment: .topLeading) {
                    if expanded {
                        dropdownMenu
                            .offset(y: 32) // below the 32-high AssistChip
                            // expandIn + fadeIn / shrinkOut + fadeOut
                            .transition(.scale(scale: 0.8, anchor: .topLeading)
                                .combined(with: .opacity))
                    }
                }
                .zIndex(1)

            // AnimatedContent(targetState = selectedOption,
            //   slideInHorizontally + fadeIn togetherWith
            //   slideOutHorizontally + fadeOut)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                        let (value, label) = chip
                        Spacer().frame(width: 8)
                        OTFilterChip(
                            label: label,
                            selected: currentValue == value,
                            containerColor: containerColor,
                            leadingIconName: nil
                        ) {
                            onValueUpdate(value)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .id(selectedOption)
            .transition(.asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)))
            .animation(.easeInOut(duration: 0.3), value: selectedOption)
        }
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if expanded {
                // DropdownMenu onDismissRequest (tap outside)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        expanded = false
                        withAnimation(.easeInOut(duration: 0.4)) { expandIconDegree -= 180 }
                    }
            }
        }
    }

    /// AssistChip: shape radius 16, border = null, container = containerColor,
    /// label onSurface labelLarge, trailing expand_more icon 18 rotating by
    /// rotationAnimation (animateFloatAsState, tween 400).
    private var assistChip: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) { expanded.toggle() }
            withAnimation(.easeInOut(duration: 0.4)) { expandIconDegree -= 180 }
        } label: {
            HStack(spacing: 8) {
                Text(selectedOptionLabel)
                    .font(.poppins(14, weight: .medium))
                    .foregroundStyle(Color.white) // onSurface
                    .lineLimit(1)
                Image(systemName: "chevron.down") // R.drawable.expand_more
                    .font(.system(size: 18))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(width: 18, height: 18)
                    .rotationEffect(.degrees(Double(expandIconDegree)))
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .frame(height: 32)
            .background(containerColor)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    /// DropdownMenu(modifier = padding(start = 12.dp)): surfaceContainer
    /// container, radius 4 (extraSmall), items 48 high, horizontal padding
    /// 12, labelLarge. The 12 start padding is relative to the AssistChip
    /// column in Compose; kept as a leading inset here.
    private var dropdownMenu: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Button {
                    onSelectionChange(option.0)
                    withAnimation(.easeInOut(duration: 0.4)) { expandIconDegree -= 180 }
                    withAnimation(.easeInOut(duration: 0.25)) { expanded = false }
                } label: {
                    Text(option.1)
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .frame(minWidth: 112, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
        .padding(.leading, 12)
    }
}

// Batch 6A part 2 — line-by-line SwiftUI port of ui/component (18 files).
// dp -> pt 1:1. Material3 typography mapped: headlineSmall 24, titleLarge 22,
// titleMedium 16 medium, bodyLarge 16, bodyMedium 14, bodySmall 12,
// labelLarge 14 medium, labelSmall 11 medium. primary = OTTheme.accent,
// secondaryContainer/tertiaryContainer = OTTheme.primaryContainer,
// surfaceVariant = OTTheme.surfaceContainerHigh, onSurface = white.

// MARK: - CreatePlaylistDialog.kt (164 lines)

/// Port of `CreatePlaylistDialog`. Android dependencies (LocalDatabase,
/// YouTube.createPlaylist, InnerTubeCookieKey preference, isSyncEnabled,
/// Toast) become closure parameters with defaults.
struct OTCreatePlaylistDialog: View {
    var onDismiss: () -> Void
    var initialTextFieldValue: String? = nil
    var allowSyncing: Bool = true
    /// innerTubeCookie.isNotEmpty()
    var isSignedIn: Bool = false
    /// context.isSyncEnabled()
    var isYtmSyncEnabled: Bool = false
    /// YouTube.createPlaylist(name).getOrNull() -> browseId
    var createRemotePlaylist: (String) async -> String? = { _ in nil }
    /// database.withTransaction { insert(PlaylistEntity(name, browseId,
    /// bookmarkedAt = now, isEditable = true)) }
    var insertPlaylist: (_ name: String, _ browseId: String?) async -> Void = { _, _ in }
    /// Toast.makeText(...).show()
    var showToast: (String) -> Void = { _ in }

    @State private var syncedPlaylist = false

    var body: some View {
        OTTextFieldDialog(
            icon: {
                Image(systemName: "text.badge.plus") // R.drawable.playlist_add
                    .font(.system(size: 24))
            },
            title: {
                Text("Create playlist") // R.string.create_playlist
                    .font(.poppins(24, weight: .regular))
            },
            placeholder: "Playlist name", // R.string.playlist_name
            isInputValid: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
            initialTextFieldValue: initialTextFieldValue ?? "",
            onDone: { playlistName in
                // coroutineScope.launch(Dispatchers.IO)
                Task {
                    let browseId: String?
                    if syncedPlaylist && isSignedIn {
                        browseId = await createRemotePlaylist(playlistName)
                    } else if syncedPlaylist {
                        // Logger.warning("Not signed in"); return@launch
                        print("[CreatePlaylistDialog] Not signed in")
                        return
                    } else {
                        browseId = nil
                    }
                    await insertPlaylist(playlistName, browseId)
                }
            },
            onDismiss: onDismiss,
            extraContent: {
                if allowSyncing {
                    syncCard
                }
            }
        )
    }

    private var syncDescription: String {
        if !isSignedIn {
            return "Not logged in to YouTube" // R.string.not_logged_in_youtube
        } else if !isYtmSyncEnabled {
            return "Sync disabled" // R.string.sync_disabled
        } else {
            // R.string.allows_for_sync_witch_youtube (sic)
            return "Note: This allows for syncing with YouTube Music. This is NOT changeable later."
        }
    }

    private var syncCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath") // R.drawable.sync
                .font(.system(size: 24))
                .foregroundStyle(syncedPlaylist ? OTTheme.accent : OTTheme.onSurfaceVariant)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 0) {
                Text("Sync playlist") // R.string.sync_playlist
                    .font(.poppins(16, weight: .medium))
                    .foregroundStyle(.white)
                Text(syncDescription)
                    .font(.poppins(12, weight: .regular))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: Binding(
                get: { syncedPlaylist },
                set: { _ in
                    // Switch onCheckedChange: guards run before toggling on.
                    if syncedPlaylist {
                        syncedPlaylist = false
                        return
                    }
                    if !isSignedIn {
                        showToast("Not logged in to YouTube")
                        return
                    }
                    if !isYtmSyncEnabled {
                        showToast("Sync disabled")
                        return
                    }
                    syncedPlaylist = true
                }
            ))
            .labelsHidden()
            .tint(OTTheme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(
            OTTheme.surfaceContainerHigh.opacity(0.5), // surfaceVariant 0.5
            in: RoundedRectangle(cornerRadius: 16) // shapes.large
        )
        .padding(.top, 16)
    }
}

// MARK: - DebugPanel.kt (34 lines)

/// Port of `DebugPanelItem`: returns a settings item (Android:
/// Material3SettingsItem, icon R.drawable.info, isHighlighted = true) that
/// can be placed inside a settings group. Rendered here as a highlighted row.
struct OTDebugPanelItem: View {
    var iconSystemName: String = "info.circle" // R.drawable.info
    var isHighlighted: Bool = true
    let title: AnyView
    let description: AnyView?
    let trailingContent: AnyView?

    init<Title: View, Description: View, Trailing: View>(
        @ViewBuilder title: () -> Title,
        @ViewBuilder description: () -> Description,
        @ViewBuilder trailingContent: () -> Trailing
    ) {
        self.title = AnyView(title())
        self.description = AnyView(description())
        self.trailingContent = AnyView(trailingContent())
    }

    init<Title: View>(@ViewBuilder title: () -> Title) {
        self.title = AnyView(title())
        self.description = nil
        self.trailingContent = nil
    }

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: iconSystemName)
                .font(.system(size: 24))
                .foregroundStyle(isHighlighted ? OTTheme.accent : OTTheme.onSurfaceVariant)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.poppins(16, weight: .regular))
                    .foregroundStyle(.white)
                if let description {
                    description
                        .font(.poppins(14, weight: .regular))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailingContent {
                trailingContent
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            isHighlighted ? OTTheme.primaryContainer : Color.clear,
            in: RoundedRectangle(cornerRadius: 20)
        )
    }
}

// MARK: - Dialog.kt (644 lines)

/// LocalFrostedGlass state (Dialog.kt reads it in DefaultDialog).
struct OTDialogFrostedGlass {
    var isEnabled: Bool = false
    var isBlurSupported: Bool = true
    var fallbackSurfaceColor: Color = OTTheme.surfaceContainerHigh
}

/// Material3 AlertDialogDefaults: shape = extraLarge (28), containerColor =
/// surfaceContainerHigh, tonalElevation 6, icon/title content colors.
enum OTAlertDialogDefaults {
    static let cornerRadius: CGFloat = 28
    static let containerColor = OTTheme.surfaceContainerHigh
    static let iconContentColor = OTTheme.accent // colorScheme.secondary approx
    static let titleContentColor = Color.white // onSurface
}

/// M3 TextButton (labelLarge, primary) used by every dialog button row.
struct OTDialogTextButtonM3: View {
    var text: String
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(enabled ? OTTheme.accent : OTTheme.accent.opacity(0.38))
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// M3 TextField with OutlinedTextFieldDefaults.colors() (filled surface
/// container look, underline indicator) as used in Dialog.kt.
struct OTDialogTextField: View {
    @Binding var text: String
    var placeholder: String = ""
    var singleLine: Bool = true
    var maxLines: Int = 1
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        TextField(placeholder, text: $text, axis: singleLine ? .horizontal : .vertical)
            .font(.poppins(16, weight: .regular))
            .foregroundStyle(.white)
            .tint(OTTheme.accent)
            .lineLimit(singleLine ? 1 : maxLines)
            .submitLabel(.done) // ImeAction.Done
            .focused($focused)
            .onSubmit(onSubmit)
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(focused ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .frame(height: focused ? 2 : 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

/// Port of `DefaultDialog`. Android `Dialog(usePlatformDefaultWidth=false)`
/// window -> full-screen scrim + centered card, padding 24, ime/navigation
/// insets handled by SwiftUI safe area + keyboard avoidance.
struct OTDefaultDialog<Icon: View, Title: View, Buttons: View, Content: View>: View {
    var onDismiss: () -> Void
    var frostedGlass = OTDialogFrostedGlass()
    var horizontalAlignment: HorizontalAlignment = .center
    var contentScrollable: Bool = false
    // Presence flags mirror Android nullable icon/title/buttons slots.
    var hasIcon: Bool = true
    var hasTitle: Bool = true
    var hasButtons: Bool = true
    @ViewBuilder var icon: () -> Icon
    @ViewBuilder var title: () -> Title
    @ViewBuilder var buttons: () -> Buttons
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.32) // Dialog window dim
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            card
                .padding(24)
        }
    }

    private var containerColor: Color {
        if frostedGlass.isEnabled {
            return frostedGlass.isBlurSupported
                ? Color(red: 0x1E / 255, green: 0x1E / 255, blue: 0x1E / 255).opacity(0.8) // 0xCC1E1E1E
                : frostedGlass.fallbackSurfaceColor.opacity(0.90)
        }
        return OTAlertDialogDefaults.containerColor
    }

    private var card: some View {
        VStack(spacing: 0) {
            if contentScrollable {
                ScrollView {
                    bodyColumn
                }
                .frame(maxHeight: 520)
            } else {
                bodyColumn
            }
            if hasButtons {
                Spacer().frame(height: 24)
                // FlowRow(Arrangement.End, spacedBy 8)
                HStack(spacing: 8) {
                    Spacer()
                    buttons()
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.accent)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(24)
        .background {
            ZStack {
                if frostedGlass.isEnabled {
                    RoundedRectangle(cornerRadius: OTAlertDialogDefaults.cornerRadius)
                        .fill(.ultraThinMaterial) // frostedGlassSurface blur
                }
                RoundedRectangle(cornerRadius: OTAlertDialogDefaults.cornerRadius)
                    .fill(containerColor)
            }
        }
        .overlay {
            if frostedGlass.isEnabled {
                RoundedRectangle(cornerRadius: OTAlertDialogDefaults.cornerRadius)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1) // borderStroke
            }
        }
        .shadow(color: .black.opacity(frostedGlass.isEnabled ? 0 : 0.35), radius: 12, y: 6)
    }

    private var bodyColumn: some View {
        VStack(alignment: horizontalAlignment, spacing: 0) {
            if hasIcon {
                icon()
                    .foregroundStyle(OTAlertDialogDefaults.iconContentColor)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer().frame(height: 16)
            }
            if hasTitle {
                title()
                    .font(.poppins(24, weight: .regular)) // headlineSmall
                    .foregroundStyle(OTAlertDialogDefaults.titleContentColor)
                    .frame(maxWidth: .infinity,
                           alignment: hasIcon ? .center : .leading)
                Spacer().frame(height: 16)
            }
            content()
        }
    }
}

extension OTDefaultDialog where Icon == EmptyView, Title == EmptyView, Buttons == EmptyView {
    init(onDismiss: @escaping () -> Void,
         frostedGlass: OTDialogFrostedGlass = OTDialogFrostedGlass(),
         horizontalAlignment: HorizontalAlignment = .center,
         contentScrollable: Bool = false,
         @ViewBuilder content: @escaping () -> Content) {
        self.onDismiss = onDismiss
        self.frostedGlass = frostedGlass
        self.horizontalAlignment = horizontalAlignment
        self.contentScrollable = contentScrollable
        self.icon = { EmptyView() }
        self.title = { EmptyView() }
        self.buttons = { EmptyView() }
        self.content = content
        self.hasIcon = false
        self.hasTitle = false
        self.hasButtons = false
    }
}

/// Port of `AccountSettingsDialog`: full-screen tap-to-dismiss, card pinned
/// top (padding top 72, horizontal 16), radius 28, surface, elevation 8.
/// AccountSettings(navController, onClose, latestVersionName) is the content
/// closure; NavController has no iOS equivalent here.
struct OTAccountSettingsDialog<Content: View>: View {
    var onDismiss: () -> Void
    var latestVersionName: String
    @ViewBuilder var content: (_ onClose: @escaping () -> Void, _ latestVersionName: String) -> Content

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() } // dismissOnClickOutside
            content(onDismiss, latestVersionName)
                .frame(maxWidth: .infinity)
                .background(OTTheme.surface, in: RoundedRectangle(cornerRadius: 28))
                .clipShape(RoundedRectangle(cornerRadius: 28)) // shapes.large clip
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4) // tonalElevation 8
                .padding(.top, 72)
                .padding(.horizontal, 16)
        }
    }
}

/// Port of `ActionPromptDialog`.
struct OTActionPromptDialog<TitleBar: View, ConfirmButton: View, Content: View>: View {
    var title: String? = nil
    var hasTitleBar: Bool = false
    var hasConfirmButton: Bool = false
    var onDismiss: () -> Void
    var onConfirm: () -> Void
    var onReset: (() -> Void)? = nil
    var onCancel: (() -> Void)? = nil
    @ViewBuilder var titleBar: () -> TitleBar
    @ViewBuilder var confirmButton: () -> ConfirmButton
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    if hasTitleBar {
                        HStack(spacing: 0) { titleBar() }
                    } else if let title {
                        Text(title)
                            .font(.poppins(24, weight: .regular)) // headlineSmall
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer().frame(height: 16)
                    }
                    content()
                }
                .padding(12)
                if hasConfirmButton {
                    confirmButton()
                } else {
                    HStack(spacing: 8) { // FlowRow End, spacedBy 8
                        Spacer()
                        if let onReset {
                            OTDialogTextButtonM3(text: "Reset", action: onReset) // R.string.reset
                        }
                        if let onCancel {
                            OTDialogTextButtonM3(text: "Cancel", action: onCancel)
                        }
                        OTDialogTextButtonM3(text: "OK", action: onConfirm)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(24)
            .background(OTAlertDialogDefaults.containerColor,
                        in: RoundedRectangle(cornerRadius: OTAlertDialogDefaults.cornerRadius))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            .padding(24)
        }
    }
}

extension OTActionPromptDialog where TitleBar == EmptyView, ConfirmButton == EmptyView {
    init(title: String? = nil,
         onDismiss: @escaping () -> Void,
         onConfirm: @escaping () -> Void,
         onReset: (() -> Void)? = nil,
         onCancel: (() -> Void)? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        self.onReset = onReset
        self.onCancel = onCancel
        self.titleBar = { EmptyView() }
        self.confirmButton = { EmptyView() }
        self.content = content
    }
}

/// Port of `ListDialog`: LazyColumn content inside the alert surface,
/// vertical padding 24, centered horizontally.
struct OTListDialog<Content: View>: View {
    var onDismiss: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            ScrollView { // LazyColumn
                LazyVStack(alignment: .center, spacing: 0) {
                    content()
                }
            }
            .padding(.vertical, 24)
            .background(OTAlertDialogDefaults.containerColor,
                        in: RoundedRectangle(cornerRadius: OTAlertDialogDefaults.cornerRadius))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
            .padding(24)
        }
    }
}

/// Port of `InfoLabel`.
struct OTInfoLabel: View {
    var text: String

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "info.circle") // R.drawable.info
                .font(.system(size: 24))
                .foregroundStyle(OTTheme.onSurfaceVariant) // colorScheme.secondary approx
                .padding(4)
            Text(text)
                .font(.poppins(12, weight: .regular)) // bodySmall
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 8)
    }
}

/// Port of `TextFieldDialog` (legacy single-field + multi-field support).
/// TextFieldValue -> String; FocusRequester + delay(300) -> @FocusState
/// after 0.3s. Placeholder composable -> String (Android callers pass Text).
struct OTTextFieldDialog<Icon: View, Title: View, ExtraContent: View>: View {
    var hasIcon: Bool = true
    var hasTitle: Bool = true
    var hasExtraContent: Bool = true
    @ViewBuilder var icon: () -> Icon
    @ViewBuilder var title: () -> Title
    var placeholder: String = ""
    var singleLine: Bool = true
    var autoFocus: Bool = true
    var maxLines: Int? = nil // default: singleLine ? 1 : 10
    var isInputValid: (String) -> Bool = { !$0.isEmpty }
    var onDone: (String) -> Void = { _ in }
    // new multi-field support: List<Pair<String, TextFieldValue>>
    var textFields: [(label: String, value: String)]? = nil
    var onTextFieldsChange: ((Int, String) -> Void)? = nil
    var onDoneMultiple: (([String]) -> Void)? = nil
    var onDismiss: () -> Void
    @ViewBuilder var extraContent: () -> ExtraContent

    @State private var legacyText: String
    @FocusState private var fieldFocused: Bool

    init(hasIcon: Bool = true, hasTitle: Bool = true, hasExtraContent: Bool = true,
         @ViewBuilder icon: @escaping () -> Icon,
         @ViewBuilder title: @escaping () -> Title,
         placeholder: String = "",
         isInputValid: @escaping (String) -> Bool = { !$0.isEmpty },
         initialTextFieldValue: String = "",
         singleLine: Bool = true,
         autoFocus: Bool = true,
         maxLines: Int? = nil,
         onDone: @escaping (String) -> Void = { _ in },
         textFields: [(label: String, value: String)]? = nil,
         onTextFieldsChange: ((Int, String) -> Void)? = nil,
         onDoneMultiple: (([String]) -> Void)? = nil,
         onDismiss: @escaping () -> Void,
         @ViewBuilder extraContent: @escaping () -> ExtraContent) {
        self.hasIcon = hasIcon
        self.hasTitle = hasTitle
        self.hasExtraContent = hasExtraContent
        self.icon = icon
        self.title = title
        self.placeholder = placeholder
        self.isInputValid = isInputValid
        self.singleLine = singleLine
        self.autoFocus = autoFocus
        self.maxLines = maxLines
        self.onDone = onDone
        self.textFields = textFields
        self.onTextFieldsChange = onTextFieldsChange
        self.onDoneMultiple = onDoneMultiple
        self.onDismiss = onDismiss
        self.extraContent = extraContent
        _legacyText = State(initialValue: initialTextFieldValue)
    }

    private var effectiveMaxLines: Int { maxLines ?? (singleLine ? 1 : 10) }

    private var isValid: Bool {
        if let textFields {
            return textFields.allSatisfy { isInputValid($0.value) }
        }
        return isInputValid(legacyText)
    }

    var body: some View {
        OTDefaultDialog(
            onDismiss: onDismiss,
            contentScrollable: true,
            hasIcon: hasIcon,
            hasTitle: hasTitle,
            hasButtons: true,
            icon: icon,
            title: title,
            buttons: {
                OTDialogTextButtonM3(text: "Cancel", action: onDismiss)
                OTDialogTextButtonM3(text: "OK", enabled: isValid) {
                    if let textFields, let onDoneMultiple {
                        onDoneMultiple(textFields.map { $0.value })
                    } else {
                        onDone(legacyText)
                    }
                    onDismiss()
                }
            },
            content: {
                VStack(spacing: 0) {
                    if let textFields {
                        ForEach(Array(textFields.enumerated()), id: \.offset) { index, field in
                            OTDialogTextField(
                                text: Binding(
                                    get: { field.value },
                                    set: { onTextFieldsChange?(index, $0) }
                                ),
                                placeholder: field.label,
                                singleLine: singleLine,
                                maxLines: effectiveMaxLines,
                                onSubmit: {
                                    if let onDoneMultiple {
                                        onDoneMultiple(textFields.map { $0.value })
                                        onDismiss()
                                    }
                                }
                            )
                            .focused($fieldFocused, equals: index == 0)
                            .padding(.bottom, 12)
                        }
                    } else {
                        OTDialogTextField(
                            text: $legacyText,
                            placeholder: placeholder,
                            singleLine: singleLine,
                            maxLines: effectiveMaxLines,
                            onSubmit: {
                                onDone(legacyText)
                                onDismiss()
                            }
                        )
                        .focused($fieldFocused)
                    }
                    if hasExtraContent {
                        extraContent()
                    }
                }
            }
        )
        .task {
            if autoFocus {
                try? await Task.sleep(nanoseconds: 300_000_000) // delay(300)
                fieldFocused = true
            }
        }
    }
}

/// PlaylistThumbnail (Items.kt) as used by EditPlaylistDialog: single image,
/// or 2x2 collage for multiple thumbnails; placeholder when empty.
struct OTPlaylistThumbnailView<Placeholder: View>: View {
    var thumbnails: [String]
    var size: CGFloat
    var cornerRadius: CGFloat = 16
    @ViewBuilder var placeholder: () -> Placeholder

    var body: some View {
        Group {
            if thumbnails.isEmpty {
                placeholder()
                    .frame(width: size, height: size)
                    .background(OTTheme.surfaceContainerHigh)
            } else if thumbnails.count == 1 {
                thumb(thumbnails[0], width: size, height: size)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        thumb(thumbnails[0], width: size / 2, height: size / 2)
                        thumb(thumbnails.count > 1 ? thumbnails[1] : thumbnails[0],
                              width: size / 2, height: size / 2)
                    }
                    HStack(spacing: 0) {
                        thumb(thumbnails.count > 2 ? thumbnails[2] : thumbnails[0],
                              width: size / 2, height: size / 2)
                        thumb(thumbnails.count > 3 ? thumbnails[3] : thumbnails[0],
                              width: size / 2, height: size / 2)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private func thumb(_ urlString: String, width: CGFloat, height: CGFloat) -> some View {
        AsyncImage(url: URL(string: urlString)) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                OTTheme.surfaceContainerHigh
            }
        }
        .frame(width: width, height: height)
        .clipped()
    }
}

/// Port of `EditPlaylistDialog`. Android OpenDocument launcher + persistable
/// URI permission -> `pickCover` closure returning a URL string (iOS: file
/// importer / PhotosPicker in the caller); releasePersistablePermission is a
/// no-op hook. rememberSaveable -> @State (scene-storage equivalent omitted).
struct OTEditPlaylistDialog: View {
    var initialName: String
    var initialThumbnailUrl: String?
    var fallbackThumbnails: [String]
    var onDismiss: () -> Void
    var onSave: (_ name: String, _ thumbnailUrl: String?) -> Void
    var pickCover: () async -> String? = { nil }
    var releaseCoverPermission: (String?) -> Void = { _ in }

    @State private var nameField: String
    @State private var thumbnailUrl: String?
    @FocusState private var nameFocused: Bool

    init(initialName: String, initialThumbnailUrl: String?,
         fallbackThumbnails: [String],
         onDismiss: @escaping () -> Void,
         onSave: @escaping (String, String?) -> Void,
         pickCover: @escaping () async -> String? = { nil },
         releaseCoverPermission: @escaping (String?) -> Void = { _ in }) {
        self.initialName = initialName
        self.initialThumbnailUrl = initialThumbnailUrl
        self.fallbackThumbnails = fallbackThumbnails
        self.onDismiss = onDismiss
        self.onSave = onSave
        self.pickCover = pickCover
        self.releaseCoverPermission = releaseCoverPermission
        _nameField = State(initialValue: initialName) // cursor at end on iOS focus
        _thumbnailUrl = State(initialValue: initialThumbnailUrl)
    }

    private var previewThumbnails: [String] {
        if let custom = thumbnailUrl, !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            return [custom]
        }
        return fallbackThumbnails
    }

    private var canSave: Bool {
        !nameField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        nameFocused = false // keyboardController.hide()
        let trimmed = nameField.trimmingCharacters(in: .whitespacesAndNewlines)
        let cover = (thumbnailUrl?.trimmingCharacters(in: .whitespaces).isEmpty == true)
            ? nil : thumbnailUrl
        onSave(trimmed, cover)
        onDismiss()
    }

    var body: some View {
        OTDefaultDialog(
            onDismiss: onDismiss,
            contentScrollable: true,
            hasIcon: true,
            hasTitle: true,
            hasButtons: true,
            icon: {
                Image(systemName: "pencil") // R.drawable.edit
                    .font(.system(size: 24))
            },
            title: {
                Text("Edit playlist") // R.string.edit_playlist
                    .font(.poppins(24, weight: .regular))
            },
            buttons: {
                OTDialogTextButtonM3(text: "Cancel", action: onDismiss)
                OTDialogTextButtonM3(text: "Save", enabled: canSave, action: save) // R.string.save
            },
            content: {
                VStack(alignment: .center, spacing: 0) {
                    coverBox
                    Spacer().frame(height: 16)
                    if let url = thumbnailUrl,
                       !url.trimmingCharacters(in: .whitespaces).isEmpty {
                        Button { // M3 Button
                            releaseCoverPermission(thumbnailUrl)
                            thumbnailUrl = nil
                        } label: {
                            Text("Remove Cover") // R.string.remove_playlist_cover
                                .font(.poppins(14, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 24)
                                .frame(minHeight: 40)
                                .background(OTTheme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer().frame(height: 16)
                    }
                    OTDialogTextField(
                        text: $nameField,
                        placeholder: "Playlist name", // R.string.playlist_name
                        singleLine: true,
                        onSubmit: { if canSave { save() } }
                    )
                    .focused($nameFocused)
                }
                .frame(maxWidth: .infinity)
            }
        )
    }

    private var coverBox: some View {
        // BoxWithConstraints(size 140): badge = 0.34x coerce 36...48,
        // badgePadding = 0.06x coerce 4...10, icon = 0.46*badge coerce 18...24
        let thumbnailSize: CGFloat = 140
        let badgeSize = min(max(thumbnailSize * 0.34, 36), 48)
        let badgePadding = min(max(thumbnailSize * 0.06, 4), 10)
        let iconSize = min(max(badgeSize * 0.46, 18), 24)
        return ZStack(alignment: .topTrailing) {
            OTPlaylistThumbnailView(
                thumbnails: previewThumbnails,
                size: thumbnailSize,
                cornerRadius: 16,
                placeholder: {
                    ZStack {
                        OTTheme.surfaceContainerHigh
                        Image(systemName: "music.note.list") // R.drawable.queue_music
                            .font(.system(size: thumbnailSize / 2))
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                }
            )
            Button {
                Task {
                    guard let uri = await pickCover() else { return }
                    let old = thumbnailUrl
                    if let old, old != uri {
                        releaseCoverPermission(old)
                    }
                    thumbnailUrl = uri
                }
            } label: {
                Image(systemName: "pencil") // R.drawable.edit
                    .font(.system(size: iconSize))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(OTTheme.surfaceContainerHigh, in: Circle()) // surfaceVariant
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 3) // shadowElevation 6
            }
            .buttonStyle(.plain)
            .padding(badgePadding)
            .accessibilityLabel("Change playlist cover") // R.string.change_playlist_cover
        }
        .frame(width: thumbnailSize, height: thumbnailSize)
    }
}

// MARK: - DragDrop.kt (403 lines)

/// constants.PreferredLyricsProvider
enum OTPreferredLyricsProvider: String, CaseIterable, Identifiable {
    case lrclib = "LRCLIB"
    case kugou = "KUGOU"
    case betterLyrics = "BETTER_LYRICS"
    case simpmusic = "SIMPMUSIC"
    var id: String { rawValue }
    /// PreferredLyricsProvider.displayName()
    var displayName: String {
        switch self {
        case .lrclib: return "LrcLib"
        case .kugou: return "KuGou"
        case .betterLyrics: return "BetterLyrics"
        case .simpmusic: return "SimpMusic"
        }
    }
}

/// One visible row's frame (LazyListItemInfo: index/offset/size).
struct OTDragDropItemFrame: Equatable {
    var index: Int
    var offset: CGFloat // top, in list coordinates
    var size: CGFloat // height
}

/// Port of private `DragDropListState`: drag state based on the REAL
/// positions of items (Android: LazyListState.layoutInfo; iOS: measured
/// row frames fed in by the view) instead of per-item saved indices.
final class OTDragDropListState: ObservableObject {
    @Published private(set) var draggingItemIndex: Int?
    /// displacement is derived state; published so the view re-renders.
    @Published private(set) var elementDisplacement: CGFloat = 0

    private var draggingItemInitialOffset: CGFloat = 0
    private var draggedDistance: CGFloat = 0
    private var frames: [OTDragDropItemFrame] = []
    private let onMove: (Int, Int) -> Void

    init(onMove: @escaping (Int, Int) -> Void) {
        self.onMove = onMove
    }

    func updateFrames(_ newFrames: [OTDragDropItemFrame]) {
        frames = newFrames.sorted { $0.index < $1.index }
        recomputeDisplacement()
    }

    private var currentElement: OTDragDropItemFrame? {
        guard let index = draggingItemIndex else { return nil }
        return frames.first { $0.index == index }
    }

    private func recomputeDisplacement() {
        if let item = currentElement {
            elementDisplacement = (draggingItemInitialOffset + draggedDistance) - item.offset
        } else {
            elementDisplacement = 0
        }
    }

    func onDragStart(offsetY: CGFloat) {
        if let item = frames.first(where: { offsetY >= $0.offset && offsetY <= $0.offset + $0.size }) {
            draggingItemIndex = item.index
            draggingItemInitialOffset = item.offset
            draggedDistance = 0
            recomputeDisplacement()
        }
    }

    func onDrag(dragAmountY: CGFloat) {
        guard let current = currentElement, let first = frames.first, let last = frames.last else { return }

        // Real list bounds: the dragged item cannot visually move above the
        // first item or below the last (Android comment, condensed).
        let minTop = first.offset
        let maxTop = last.offset + last.size - current.size

        let proposedTop = min(max(draggingItemInitialOffset + draggedDistance + dragAmountY,
                                  min(minTop, maxTop)),
                              max(maxTop, minTop))
        draggedDistance = proposedTop - draggingItemInitialOffset
        recomputeDisplacement()

        let startOffset = current.offset + elementDisplacement
        let middle = startOffset + current.size / 2

        let target = frames.first {
            middle >= $0.offset && middle <= $0.offset + $0.size && $0.index != current.index
        }

        if let target {
            onMove(current.index, target.index)
            // Adjust the initial offset to the new index so the visual
            // displacement stays continuous (no jumps).
            draggingItemInitialOffset = target.offset
            draggedDistance = startOffset - target.offset
            draggingItemIndex = target.index
            recomputeDisplacement()
        }
    }

    func onDragEnd() {
        draggingItemIndex = nil
        draggedDistance = 0
        draggingItemInitialOffset = 0
        elementDisplacement = 0
    }
}

/// PreferenceKey collecting row frames in the list coordinate space.
struct OTDragDropFramePreferenceKey: PreferenceKey {
    static var defaultValue: [OTDragDropItemFrame] = []
    static func reduce(value: inout [OTDragDropItemFrame], nextValue: () -> [OTDragDropItemFrame]) {
        value.append(contentsOf: nextValue())
    }
}

/// Port of `DragDropLyricsProviderDialog`.
struct OTDragDropLyricsProviderDialog: View {
    var providers: [OTPreferredLyricsProvider]
    var selectedProvider: OTPreferredLyricsProvider
    var onDismiss: () -> Void
    var onOrderConfirmed: ([OTPreferredLyricsProvider]) -> Void
    var valueText: (OTPreferredLyricsProvider) -> String = { $0.displayName }

    @State private var items: [OTPreferredLyricsProvider]
    @StateObject private var dragDropState: OTDragDropListState
    @State private var hapticTrigger = 0
    @State private var lastDragTranslation: CGFloat = 0

    init(providers: [OTPreferredLyricsProvider],
         selectedProvider: OTPreferredLyricsProvider,
         onDismiss: @escaping () -> Void,
         onOrderConfirmed: @escaping ([OTPreferredLyricsProvider]) -> Void,
         valueText: @escaping (OTPreferredLyricsProvider) -> String = { $0.displayName }) {
        self.providers = providers
        self.selectedProvider = selectedProvider
        self.onDismiss = onDismiss
        self.onOrderConfirmed = onOrderConfirmed
        self.valueText = valueText
        _items = State(initialValue: providers)
        // onMove closure captures a box so it can mutate `items` state.
        let box = OTDragDropItemsBox()
        _dragDropState = StateObject(wrappedValue: OTDragDropListState(onMove: { from, to in
            box.move?(from, to)
        }))
        box.pendingProviders = providers
        self.itemsBox = box
    }

    private let itemsBox: OTDragDropItemsBox

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }
            card
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12) // fillMaxWidth(0.94f) approx
                .padding(.vertical, 24)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticTrigger) // HapticFeedbackType.LongPress
        .onAppear {
            itemsBox.move = { from, to in
                var updated = items
                let moved = updated.remove(at: from)
                updated.insert(moved, at: to)
                items = updated
            }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Handle superior estilo bottom-sheet expressive
            Capsule()
                .fill(OTTheme.onSurfaceVariant.opacity(0.3))
                .frame(width: 32, height: 4)
                .frame(maxWidth: .infinity, alignment: .center)

            Spacer().frame(height: 20)

            Text("Reorder Lyrics Providers") // R.string.reorder_lyrics_providers
                .font(.poppins(24, weight: .bold)) // headlineSmall + Bold
                .foregroundStyle(.white)

            Spacer().frame(height: 4)

            Text("Press and hold, then drag to change the priority order")
                // R.string.reorder_lyrics_providers_description
                .font(.poppins(14, weight: .regular)) // bodyMedium
                .foregroundStyle(OTTheme.onSurfaceVariant)

            Spacer().frame(height: 20)

            providerList

            Spacer().frame(height: 24)

            HStack(spacing: 12) {
                Button(action: onDismiss) { // OutlinedButton, shape 20
                    Text("Cancel") // R.string.cancel
                        .font(.poppins(14, weight: .medium))
                        .foregroundStyle(OTTheme.accent)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .overlay {
                            RoundedRectangle(cornerRadius: 20)
                                .strokeBorder(OTTheme.outline, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                Button { // Button, shape 20
                    onOrderConfirmed(items)
                    onDismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark") // R.drawable.check
                            .font(.system(size: 18))
                        Text("Save") // R.string.save
                            .font(.poppins(14, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
        .background(OTTheme.surfaceContainerHigh,
                    in: RoundedRectangle(cornerRadius: 32)) // Forma expresiva M3
        .shadow(color: .black.opacity(0.4), radius: 8, y: 4) // shadowElevation 8
    }

    private var providerList: some View {
        // LazyColumn(heightIn max 360, spacedBy 10) +
        // detectDragGesturesAfterLongPress on the whole list.
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, provider in
                    let isDragging = dragDropState.draggingItemIndex == index
                    let isSelected = provider == selectedProvider
                    OTProviderRow(
                        index: index,
                        displayName: valueText(provider),
                        isSelected: isSelected,
                        isDragging: isDragging
                    )
                    .scaleEffect(isDragging ? 1.03 : 1) // animateFloatAsState spring mediumBouncy
                    .shadow(color: .black.opacity(isDragging ? 0.35 : 0),
                            radius: isDragging ? 12 : 0, y: isDragging ? 6 : 0) // elevation 12
                    .offset(y: isDragging ? dragDropState.elementDisplacement : 0)
                    .zIndex(isDragging ? 1 : 0)
                    .animation(.spring(response: 0.45, dampingFraction: 0.65), value: isDragging)
                    // NOTE (Android): while a drag is active NO item animates
                    // its position (animateItem only when not dragging), or
                    // layoutInfo offsets go transitional and hit-testing
                    // makes the item jump. SwiftUI: reorder is unanimated
                    // during drag; .animation above only covers scale/shadow.
                    .background {
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: OTDragDropFramePreferenceKey.self,
                                value: [OTDragDropItemFrame(
                                    index: index,
                                    offset: geo.frame(in: .named("OTDragDropList")).minY,
                                    size: geo.size.height
                                )]
                            )
                        }
                    }
                }
            }
            .coordinateSpace(name: "OTDragDropList")
            .onPreferenceChange(OTDragDropFramePreferenceKey.self) { frames in
                dragDropState.updateFrames(frames)
            }
        }
        .frame(maxHeight: 360)
        .scrollDisabled(dragDropState.draggingItemIndex != nil)
        .gesture(
            LongPressGesture(minimumDuration: 0.4)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("OTDragDropList")))
                .onChanged { value in
                    switch value {
                    case .second(true, let drag):
                        if dragDropState.draggingItemIndex == nil {
                            if let drag {
                                dragDropState.onDragStart(offsetY: drag.startLocation.y)
                                hapticTrigger += 1
                                lastDragTranslation = 0
                            }
                        } else if let drag {
                            let delta = drag.translation.height - lastDragTranslation
                            lastDragTranslation = drag.translation.height
                            dragDropState.onDrag(dragAmountY: delta) // change.consume()
                        }
                    default:
                        break
                    }
                }
                .onEnded { _ in
                    lastDragTranslation = 0
                    dragDropState.onDragEnd() // onDragEnd / onDragCancel
                }
        )
    }
}

/// Mutable box bridging OTDragDropListState.onMove into SwiftUI @State.
final class OTDragDropItemsBox {
    var move: ((Int, Int) -> Void)?
    var pendingProviders: [OTPreferredLyricsProvider] = []
}

/// Port of private `ProviderRow`.
struct OTProviderRow: View {
    var index: Int
    var displayName: String
    var isSelected: Bool
    var isDragging: Bool

    private var containerColor: Color {
        if isDragging { return OTTheme.primaryContainer }
        if isSelected { return OTTheme.primaryContainer.opacity(0.5) } // secondaryContainer 0.5
        return OTTheme.surfaceContainer // surfaceContainerLow approx
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(isSelected || isDragging
                              ? OTTheme.accent
                              : OTTheme.onSurfaceVariant.opacity(0.1))
                    Text("\(index + 1)")
                        .font(.poppins(14, weight: .bold)) // labelLarge Bold
                        .foregroundStyle(isSelected || isDragging
                                         ? Color.white // onPrimary
                                         : OTTheme.onSurfaceVariant)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 0) {
                    Text(displayName)
                        .font(.poppins(16, weight: isSelected ? .semibold : .regular)) // bodyLarge
                        .foregroundStyle(.white)
                    if isSelected {
                        Text("Proveedor preferido")
                            .font(.poppins(11, weight: .medium)) // labelSmall
                            .foregroundStyle(OTTheme.accent)
                    }
                }
            }
            Spacer()
            Image(systemName: "line.3.horizontal") // R.drawable.drag_handle
                .font(.system(size: 24))
                .foregroundStyle(isDragging
                                 ? OTTheme.accent
                                 : OTTheme.onSurfaceVariant.opacity(0.5))
                .accessibilityLabel("Arrastrar")
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .frame(maxWidth: .infinity)
        .background(containerColor, in: RoundedRectangle(cornerRadius: 20))
        .animation(.default, value: containerColor) // animateColorAsState
    }
}

// MARK: - DraggableScrollBarOverlay.kt (235 lines)

/// Port of `DraggableScrollbar`. Android reads LazyListState.layoutInfo;
/// iOS has no equivalent, so the caller feeds total/visible/first-visible
/// counts and receives scrollToItem(index) via `onScrollToIndex`.
struct OTDraggableScrollbar: View {
    var totalItemsCount: Int
    var visibleItemsCount: Int
    var firstVisibleItemIndex: Int
    var onScrollToIndex: (Int) -> Void = { _ in }
    var thumbColor: Color = Color.white.opacity(0.8) // LocalContentColor 0.8
    var thumbColorActive: Color = OTTheme.onSurfaceVariant // colorScheme.secondary approx
    var thumbHeight: CGFloat = 72
    var thumbWidth: CGFloat = 8
    var thumbCornerRadius: CGFloat = 4
    var trackWidth: CGFloat = 24
    var minItemCountForScroll: Int = 15
    var minScrollRangeForDrag: Int = 5
    var headerItems: Int = 0
    var isUserScrolling: Bool = false // scrollState.isScrollInProgress

    @State private var isDragging = false
    @State private var smoothedY: CGFloat = 0
    @State private var smoothedThumbY: CGFloat = 0
    @State private var lastThumbPosition: CGFloat = 0
    @State private var animatedThumbY: CGFloat = 0 // Animatable(0f)
    @State private var lastTargetIndex = -1

    private var isScrollable: Bool {
        let contentCount = totalItemsCount - headerItems
        return contentCount > minItemCountForScroll && contentCount > visibleItemsCount
    }

    var body: some View {
        if isScrollable {
            GeometryReader { geo in
                let viewportHeight = geo.size.height
                Canvas { context, size in
                    let color = isDragging ? thumbColorActive : thumbColor
                    let rect = CGRect(x: size.width - thumbWidth, // align CenterEnd
                                      y: animatedThumbY,
                                      width: thumbWidth,
                                      height: thumbHeight)
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: thumbCornerRadius),
                        with: .color(color)
                    )
                }
                .frame(width: trackWidth, height: viewportHeight)
                .contentShape(Rectangle())
                .gesture(dragGesture(viewportHeight: viewportHeight))
                .onChange(of: targetThumbY(viewportHeight: viewportHeight)) { _, _ in
                    updateAnimatedThumbY(viewportHeight: viewportHeight)
                }
                .onChange(of: isDragging) { _, _ in
                    updateAnimatedThumbY(viewportHeight: viewportHeight)
                }
                .onChange(of: isUserScrolling) { _, _ in
                    updateAnimatedThumbY(viewportHeight: viewportHeight)
                }
                .onChange(of: smoothedThumbY) { _, _ in
                    updateAnimatedThumbY(viewportHeight: viewportHeight)
                }
                .onAppear { updateAnimatedThumbY(viewportHeight: viewportHeight) }
            }
            .frame(width: trackWidth)
            .frame(maxHeight: .infinity)
        }
    }

    private func targetThumbY(viewportHeight: CGFloat) -> CGFloat {
        // derivedStateOf block; lastThumbPosition side-effect moved to
        // updateAnimatedThumbY (SwiftUI state cannot mutate in a getter).
        if visibleItemsCount == 0 { return lastThumbPosition }
        let totalContentItems = totalItemsCount - headerItems
        if totalContentItems <= 0 { return lastThumbPosition }
        let maxScrollIndex = max(1, totalContentItems - visibleItemsCount)
        if maxScrollIndex <= minScrollRangeForDrag { return lastThumbPosition }
        let rawIndex = max(firstVisibleItemIndex - headerItems, 0)
        let scrollProgress = CGFloat(rawIndex) / CGFloat(maxScrollIndex)
        let maxThumbY = viewportHeight - thumbHeight
        return min(max(scrollProgress * maxThumbY, 0), maxThumbY)
    }

    private func updateAnimatedThumbY(viewportHeight: CGFloat) {
        // LaunchedEffect(targetThumbY, isDragging, isUserScrolling, smoothedThumbY)
        let totalContentItems = totalItemsCount - headerItems
        let target = targetThumbY(viewportHeight: viewportHeight)
        lastThumbPosition = target
        if isDragging {
            // snapTo(targetThumbY) if < 50 items else snapTo(smoothedThumbY)
            animatedThumbY = totalContentItems < 50 ? target : smoothedThumbY
        } else if isUserScrolling {
            animatedThumbY = target // snapTo in both Android branches
        } else {
            // spring(stiffness 80/150, dampingRatio 1.5/0.9) approx
            let stiffness: Double = totalContentItems < 30 ? 80 : 150
            let damping: Double = totalContentItems < 30 ? 1.5 : 0.9
            withAnimation(.interpolatingSpring(stiffness: stiffness, damping: damping)) {
                animatedThumbY = target
            }
        }
    }

    private func dragGesture(viewportHeight: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let maxThumbY = viewportHeight - thumbHeight
                if !isDragging {
                    // onDragStart
                    isDragging = true
                    lastTargetIndex = -1
                    smoothedThumbY = min(max(value.startLocation.y - thumbHeight / 2, 0), maxThumbY)
                }
                let targetThumbY = min(max(value.location.y - thumbHeight / 2, 0), maxThumbY)
                let totalContentItems = totalItemsCount - headerItems

                let thumbSmoothingFactor: CGFloat = totalContentItems < 20 ? 0.4
                    : totalContentItems < 50 ? 0.6 : 0.8
                smoothedThumbY = smoothedThumbY * (1 - thumbSmoothingFactor)
                    + targetThumbY * thumbSmoothingFactor

                if visibleItemsCount == 0 { return }
                let maxScrollIndex = max(1, totalContentItems - visibleItemsCount)

                if maxScrollIndex > minScrollRangeForDrag {
                    let touchProgress = min(max(value.location.y / viewportHeight, 0), 1)
                    let listSmoothingFactor: CGFloat = totalContentItems < 20 ? 0.2
                        : totalContentItems < 50 ? 0.5 : 0.8
                    smoothedY = smoothedY * (1 - listSmoothingFactor)
                        + touchProgress * listSmoothingFactor

                    let targetFractionalIndex = smoothedY * CGFloat(maxScrollIndex)
                    let targetIndex = min(max(headerItems + Int(targetFractionalIndex), headerItems),
                                          totalItemsCount - 1)

                    if abs(targetIndex - lastTargetIndex) >= 1 {
                        lastTargetIndex = targetIndex
                        onScrollToIndex(targetIndex) // scrollState.scrollToItem(index, 0)
                    }
                }
            }
            .onEnded { _ in isDragging = false } // onDragEnd / onDragCancel
    }
}

// MARK: - EmptyPlaceholder.kt (77 lines)

/// Port of `EmptyPlaceholder` (@DrawableRes icon -> SF Symbol name).
struct OTEmptyPlaceholder: View {
    var iconSystemName: String
    var text: String

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(OTTheme.accent.opacity(0.06)) // primary 0.06
                Image(systemName: iconSystemName)
                    .font(.system(size: 48))
                    .foregroundStyle(OTTheme.accent.opacity(0.5)) // primary 0.5 tint
            }
            .frame(width: 96, height: 96)

            Spacer().frame(height: 20)

            Text(text)
                .font(.poppins(16, weight: .medium)) // titleMedium Medium
                .foregroundStyle(OTTheme.onSurfaceVariant.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 24)
        .padding(.vertical, 48)
    }
}

// MARK: - ExpressivePullToRefreshBox.kt (55 lines)

/// Port of `ExpressivePullToRefreshBox`. Android PullToRefreshBox +
/// expressive LoadingIndicator (primaryContainer container, onPrimaryContainer
/// color, top-center + player-aware insets padding). iOS: `.refreshable`
/// drives the pull on scrollable content; the indicator overlays top-center.
/// indicatorPadding = player-aware insets -> `indicatorTopPadding`.
struct OTExpressivePullToRefreshBox<Content: View>: View {
    var isRefreshing: Bool
    var onRefresh: () -> Void
    var indicatorTopPadding: CGFloat = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            content()
                .refreshable {
                    onRefresh()
                }
            if isRefreshing {
                ZStack {
                    Circle()
                        .fill(OTTheme.primaryContainer)
                        .frame(width: 40, height: 40)
                        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white) // onPrimaryContainer
                }
                .padding(.top, indicatorTopPadding + 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: isRefreshing)
    }
}

// MARK: - GridMenu.kt (207 lines)

enum OTGridMenuMetrics {
    static let itemHeight: CGFloat = 108 // GridMenuItemHeight
}

/// Port of `GridMenu`: LazyVerticalGrid(GridCells.Adaptive(minSize 120)).
struct OTGridMenuContainer<Content: View>: View {
    var contentPadding: EdgeInsets = EdgeInsets()
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), spacing: 0)],
                spacing: 0
            ) {
                content()
            }
            .padding(contentPadding)
        }
    }
}

/// Port of `GridMenuItem` (icon-composable overload; the @DrawableRes
/// overload is the convenience init below).
struct OTGridMenuItem<Icon: View>: View {
    var enabled: Bool = true
    var title: String
    var onClick: () -> Void
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                icon()
                    .foregroundStyle(.white) // LocalContentColor
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity) // weight(1f), Center
            Text(title)
                .font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
                .frame(height: 40) // labelLarge.lineHeight (20) * 2
        }
        .padding(12)
        .frame(height: OTGridMenuMetrics.itemHeight)
        .clipShape(RoundedRectangle(cornerRadius: 16)) // ShapeDefaults.Large
        .opacity(enabled ? 1 : 0.5)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onClick() } }
    }
}

extension OTGridMenuItem where Icon == AnyView {
    /// @DrawableRes icon overload (tint = LocalContentColor default).
    init(iconSystemName: String, title: String, enabled: Bool = true,
         tint: Color = .white, onClick: @escaping () -> Void) {
        self.enabled = enabled
        self.title = title
        self.onClick = onClick
        self.icon = {
            AnyView(
                Image(systemName: iconSystemName)
                    .font(.system(size: 24))
                    .foregroundStyle(tint)
            )
        }
    }
}

/// androidx.media3 Download.State subset used by DownloadGridMenu.
enum OTGridMenuDownloadState {
    case queued // STATE_QUEUED
    case downloading // STATE_DOWNLOADING
    case completed // STATE_COMPLETED
    case stopped // STATE_STOPPED / else
}

/// Port of `DownloadGridMenu` (LazyGridScope receiver -> plain View).
struct OTDownloadGridMenu: View {
    var state: OTGridMenuDownloadState?
    var onRemoveDownload: () -> Void
    var onDownload: () -> Void

    var body: some View {
        switch state {
        case .completed:
            OTGridMenuItem(iconSystemName: "arrow.down.circle.fill", // R.drawable.offline
                           title: "Remove download", // R.string.remove_download
                           onClick: onRemoveDownload)
        case .queued, .downloading:
            OTGridMenuItem(
                title: "Downloading", // R.string.downloading
                onClick: onRemoveDownload,
                icon: {
                    // CircularWavyProgressIndicator(size 24, stroke 2)
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(OTTheme.accent)
                        .frame(width: 24, height: 24)
                }
            )
        default:
            OTGridMenuItem(iconSystemName: "arrow.down.to.line", // R.drawable.download
                           title: "Download", // R.string.action_download
                           onClick: onDownload)
        }
    }
}

/// Port of `SleepTimerGridMenu`. Note Android: clickable ignores `enabled`
/// (only icon alpha + label change) — replicated.
struct OTSleepTimerGridMenu: View {
    var sleepTimerTimeLeft: Int64 // ms, as Android Long
    var enabled: Bool = true
    var onClick: () -> Void

    /// utils.makeTimeString(ms)
    static func makeTimeString(_ millis: Int64) -> String {
        let totalSeconds = max(millis / 1000, 0)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Image(systemName: "moon.zzz.fill") // R.drawable.bedtime
                    .font(.system(size: 24))
                    .foregroundStyle(.white)
                    .opacity(enabled ? 1 : 0.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(enabled ? Self.makeTimeString(sleepTimerTimeLeft) : "Sleep timer")
                // R.string.sleep_timer
                .font(.poppins(14, weight: .medium)) // labelLarge
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(height: OTGridMenuMetrics.itemHeight)
        .clipShape(RoundedRectangle(cornerRadius: 16)) // ShapeDefaults.Large
        .contentShape(Rectangle())
        .onTapGesture { onClick() }
    }
}

// MARK: - HideOnScrollFAB.kt (124 lines)

/// Port of the three `BoxScope.HideOnScrollFAB` overloads (LazyListState /
/// LazyGridState / ScrollState). iOS has one scroll model: caller passes
/// `isScrollingUp` (ui.utils.isScrollingUp) or a live `scrollOffset` and
/// the direction is derived the same way. Place inside a ZStack
/// (align BottomEnd + player-aware window insets -> bottom/trailing padding).
struct OTHideOnScrollFAB: View {
    var visible: Bool = true
    var isScrollingUp: Bool
    var iconSystemName: String
    var bottomInset: CGFloat = 0 // LocalPlayerAwareWindowInsets bottom
    var onClick: () -> Void

    init(visible: Bool = true, isScrollingUp: Bool, iconSystemName: String,
         bottomInset: CGFloat = 0, onClick: @escaping () -> Void) {
        self.visible = visible
        self.isScrollingUp = isScrollingUp
        self.iconSystemName = iconSystemName
        self.bottomInset = bottomInset
        self.onClick = onClick
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            if visible && isScrollingUp {
                Button(action: onClick) { // FloatingActionButton
                    Image(systemName: iconSystemName)
                        .font(.system(size: 24))
                        .foregroundStyle(.white) // onPrimaryContainer approx
                        .frame(width: 56, height: 56)
                        .background(OTTheme.primaryContainer,
                                    in: RoundedRectangle(cornerRadius: 16)) // FAB shape
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                }
                .buttonStyle(.plain)
                .padding(16)
                .padding(.bottom, bottomInset)
                // enter slideInVertically { it } / exit slideOutVertically { it }
                .transition(.move(edge: .bottom))
            }
        }
        .animation(.default, value: visible && isScrollingUp)
    }
}

/// Scroll-offset-tracking variant (ScrollState.isScrollingUp equivalent):
/// visible while scrolling up / at top, hidden while scrolling down.
struct OTHideOnScrollFABWithOffset: View {
    var visible: Bool = true
    var scrollOffset: CGFloat
    var iconSystemName: String
    var bottomInset: CGFloat = 0
    var onClick: () -> Void

    @State private var previousOffset: CGFloat = 0
    @State private var scrollingUp = true

    var body: some View {
        OTHideOnScrollFAB(visible: visible, isScrollingUp: scrollingUp,
                          iconSystemName: iconSystemName,
                          bottomInset: bottomInset, onClick: onClick)
            .onChange(of: scrollOffset) { _, newValue in
                if newValue != previousOffset {
                    scrollingUp = newValue < previousOffset || newValue <= 0
                    previousOffset = newValue
                }
            }
    }
}

// MARK: - IconButton.kt (120 lines)

/// Port of `ResizableIconButton`: press scale 0.84, spring
/// (DampingRatioMediumBouncy 0.5, StiffnessMedium 1500), alpha 0.5 disabled,
/// ripple(bounded=false) -> no iOS equivalent, omitted.
struct OTResizableIconButton: View {
    var iconSystemName: String
    var iconSize: CGFloat = 24
    var color: Color = .white // colorScheme.onSurface
    var enabled: Bool = true
    var onClick: () -> Void = {}

    @State private var isPressed = false

    var body: some View {
        Image(systemName: iconSystemName)
            .font(.system(size: iconSize))
            .foregroundStyle(color)
            .scaleEffect(isPressed ? 0.84 : 1)
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if enabled { isPressed = true } }
                    .onEnded { value in
                        isPressed = false
                        if enabled, abs(value.translation.width) < 24,
                           abs(value.translation.height) < 24 {
                            onClick()
                        }
                    }
            )
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: isPressed)
            .accessibilityAddTraits(.isButton)
    }
}

/// Port of `IconButton` (combinedClickable): min 48x48, CircleShape,
/// containerColor background, ripple radius 24 unbounded (omitted on iOS),
/// Role.Button. colors = IconButtonDefaults.iconButtonColors() default:
/// transparent container, onSurface content.
struct OTIconButton<Content: View>: View {
    var onClick: () -> Void
    var onLongClick: () -> Void
    var enabled: Bool = true
    var containerColor: Color = .clear
    var contentColor: Color = .white
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            content()
                .foregroundStyle(contentColor) // LocalContentColor provider
        }
        .frame(minWidth: 48, minHeight: 48) // minimumInteractiveComponentSize + sizeIn
        .background(containerColor, in: Circle())
        .clipShape(Circle())
        .contentShape(Circle())
        .opacity(enabled ? 1 : 0.38)
        .onTapGesture { if enabled { onClick() } }
        .onLongPressGesture { if enabled { onLongClick() } }
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - FloatingNavigationToolbar.kt (576 lines)

/// ui.screens.Screens sealed class (titleId/iconIdInactive/iconIdActive/route).
enum OTScreen: String, CaseIterable, Identifiable {
    case home
    case search
    case library
    case downloadQueue = "download_queue"
    case moodAndGenres = "mood_and_genres"

    var id: String { rawValue }
    var route: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home" // R.string.home
        case .search: return "Search" // R.string.search
        case .library: return "Library" // R.string.filter_library
        case .downloadQueue: return "Download queue" // R.string.download_queue
        case .moodAndGenres: return "Mood and genres" // R.string.mood_and_genres
        }
    }

    var iconInactive: String {
        switch self {
        case .home: return "house" // home_outlined
        case .search: return "magnifyingglass" // search
        case .library: return "music.note.list" // library_outlined
        case .downloadQueue: return "arrow.down.circle" // downloading
        case .moodAndGenres: return "paintpalette" // style
        }
    }

    var iconActive: String {
        switch self {
        case .home: return "house.fill" // home_filled
        case .search: return "magnifyingglass" // search
        case .library: return "music.note.list" // library_filled
        case .downloadQueue: return "arrow.down.circle.fill" // downloading
        case .moodAndGenres: return "paintpalette.fill" // style
        }
    }

    /// Screens.MainScreens
    static let mainScreens: [OTScreen] = [.home, .search, .moodAndGenres, .library]
}

/// Private color helpers at the bottom of FloatingNavigationToolbar.kt.
/// Non-pureBlack branch reads MaterialTheme colorScheme; mapped to OTTheme
/// (surfaceContainer, secondaryContainer/tertiaryContainer ->
/// primaryContainer, onSecondaryContainer/onTertiaryContainer -> white,
/// onSurfaceVariant -> OTTheme.onSurfaceVariant).
enum OTFloatingToolbarColors {
    static func container(pureBlack: Bool) -> Color {
        pureBlack ? .black : OTTheme.surfaceContainer
    }
    static func fabContainer(pureBlack: Bool) -> Color {
        pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer
    }
    static func fabContent(pureBlack: Bool) -> Color {
        pureBlack ? .white : .white
    }
    static func selectedItemContainer(pureBlack: Bool) -> Color {
        pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer
    }
    static func selectedItemContent(pureBlack: Bool) -> Color {
        pureBlack ? .white : .white
    }
    static func itemContent(pureBlack: Bool) -> Color {
        pureBlack ? Color.white.opacity(0.82) : OTTheme.onSurfaceVariant
    }
    static func menuIconContainer(pureBlack: Bool) -> Color {
        pureBlack ? Color.white.opacity(0.12) : OTTheme.primaryContainer
    }
    static func menuIconContent(pureBlack: Bool) -> Color {
        pureBlack ? .white : .white
    }
}

/// Item frame (width + positionInParent.x) for the sliding pill.
struct OTToolbarItemFrame: Equatable {
    var screen: OTScreen
    var width: CGFloat
    var x: CGFloat
}

struct OTToolbarFramePreferenceKey: PreferenceKey {
    static var defaultValue: [OTToolbarItemFrame] = []
    static func reduce(value: inout [OTToolbarItemFrame], nextValue: () -> [OTToolbarItemFrame]) {
        value.append(contentsOf: nextValue())
    }
}

/// Port of `FloatingNavigationToolbar` (renamed OTFloatingNavigationToolbar:
/// an unprefixed FloatingNavigationToolbar already exists in App/Theme.swift).
/// HorizontalFloatingToolbar(expanded=true) -> capsule bar; liquid glass
/// (frostedGlassSurface CircleShape, transparent container, no shadow) ->
/// ultraThinMaterial. scrollBehavior (hide-on-scroll) -> `isHidden`.
struct OTFloatingNavigationToolbar: View {
    var items: [OTScreen]
    var pureBlack: Bool
    var onFabClick: (() -> Void)? = nil
    var fabIconSystemName: String? = nil // fabIconRes
    var fabContentDescription: String = ""
    var onShuffleClick: (() -> Void)? = nil
    var shuffleIconSystemName: String? = nil // shuffleIconRes
    var shuffleContentDescription: String = ""
    var onMusicRecognitionClick: (() -> Void)? = nil
    var musicRecognitionContentDescription: String = ""
    var enableLiquidGlass: Bool = false // LocalFrostedGlass.isEnabled
    var isHidden: Bool = false // FloatingToolbarScrollBehavior
    var isSelected: (OTScreen) -> Bool
    var onItemClick: (OTScreen, Bool) -> Void

    private var hasOverflowAction: Bool { onShuffleClick != nil && shuffleIconSystemName != nil }
    private var hasFabAction: Bool { onFabClick != nil && fabIconSystemName != nil }

    var body: some View {
        GeometryReader { geo in
            let showSelectedLabels = geo.size.width >= 360
            HStack(spacing: 8) {
                OTToolbarItemsContainer(
                    items: items,
                    pureBlack: pureBlack,
                    showSelectedLabels: showSelectedLabels,
                    enableLiquidGlass: enableLiquidGlass,
                    isSelected: isSelected,
                    onItemClick: onItemClick
                )
                if hasOverflowAction {
                    OTFloatingToolbarOverflowAction(
                        pureBlack: pureBlack,
                        onShuffleClick: onShuffleClick,
                        shuffleIconSystemName: shuffleIconSystemName,
                        shuffleContentDescription: shuffleContentDescription,
                        onMusicRecognitionClick: onMusicRecognitionClick,
                        musicRecognitionContentDescription: musicRecognitionContentDescription
                    )
                } else if hasFabAction {
                    OTFloatingToolbarFabAction(
                        pureBlack: pureBlack,
                        onClick: onFabClick,
                        iconSystemName: fabIconSystemName,
                        contentDescription: fabContentDescription
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: (hasOverflowAction || hasFabAction) ? 480 : 420)
            .background {
                if enableLiquidGlass {
                    Capsule().fill(.ultraThinMaterial)
                } else {
                    Capsule().fill(OTFloatingToolbarColors.container(pureBlack: pureBlack))
                }
            }
            .overlay {
                if enableLiquidGlass {
                    Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                }
            }
            .shadow(color: enableLiquidGlass ? .clear : .black.opacity(0.35),
                    radius: 10, y: 4)
            .frame(maxWidth: .infinity, alignment: .center) // BoxWithConstraints Center
            .offset(y: isHidden ? 120 : 0)
            .opacity(isHidden ? 0 : 1)
            .animation(.spring(response: 0.45, dampingFraction: 0.9), value: isHidden)
        }
        .frame(height: OTTheme.floatingToolbarHeight)
        .frame(maxWidth: .infinity)
    }
}

/// Port of private `ToolbarItemsContainer`: sliding pill behind the selected
/// item, width/offset animated with spring(NoBouncy, StiffnessMediumLow).
/// (Android also creates an unused graphicsLayer + luminance Animatable(0.3)
/// for liquid glass; no visual effect, omitted.)
struct OTToolbarItemsContainer: View {
    var items: [OTScreen]
    var pureBlack: Bool
    var showSelectedLabels: Bool
    var enableLiquidGlass: Bool = false
    var isSelected: (OTScreen) -> Bool
    var onItemClick: (OTScreen, Bool) -> Void

    @State private var itemFrames: [OTScreen: OTToolbarItemFrame] = [:]

    private var activeScreen: OTScreen? { items.first { isSelected($0) } }
    private var targetWidth: CGFloat {
        guard let activeScreen else { return 0 }
        return itemFrames[activeScreen]?.width ?? 0
    }
    private var targetPosition: CGFloat {
        guard let activeScreen else { return 0 }
        return itemFrames[activeScreen]?.x ?? 0
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if targetWidth > 0 {
                Capsule()
                    .fill(OTFloatingToolbarColors.selectedItemContainer(pureBlack: pureBlack))
                    .frame(width: targetWidth)
                    .frame(maxHeight: .infinity)
                    .offset(x: targetPosition)
                    // animateDpAsState spring(NoBouncy, MediumLow)
                    .animation(.spring(response: 0.5, dampingFraction: 1), value: targetWidth)
                    .animation(.spring(response: 0.5, dampingFraction: 1), value: targetPosition)
            }
            HStack(spacing: 0) {
                ForEach(items) { screen in
                    let selected = isSelected(screen)
                    OTFloatingNavigationToolbarItem(
                        screen: screen,
                        selected: selected,
                        showSelectedLabel: showSelectedLabels,
                        pureBlack: pureBlack,
                        onClick: { onItemClick(screen, selected) }
                    )
                    .background {
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: OTToolbarFramePreferenceKey.self,
                                value: [OTToolbarItemFrame(
                                    screen: screen,
                                    width: geo.size.width,
                                    x: geo.frame(in: .named("OTToolbarItems")).minX
                                )]
                            )
                        }
                    }
                }
            }
            .coordinateSpace(name: "OTToolbarItems")
            .onPreferenceChange(OTToolbarFramePreferenceKey.self) { frames in
                for frame in frames {
                    itemFrames[frame.screen] = frame
                }
            }
        }
        .padding(.horizontal, enableLiquidGlass ? 8 : 0)
        .padding(.vertical, enableLiquidGlass ? 4 : 0)
        .fixedSize(horizontal: true, vertical: false) // height IntrinsicSize.Min
    }
}

/// Port of private `FloatingToolbarOverflowAction`: vibrant FAB (more_horiz)
/// + DropdownMenu(shape 24, surfaceContainerHigh/black, tonalElevation 6)
/// with Music Recognition + Shuffle items (40pt circle leading icons).
/// iOS Menu cannot style item rows; custom popover card replicates it.
struct OTFloatingToolbarOverflowAction: View {
    var pureBlack: Bool
    var onShuffleClick: (() -> Void)?
    var shuffleIconSystemName: String?
    var shuffleContentDescription: String
    var onMusicRecognitionClick: (() -> Void)?
    var musicRecognitionContentDescription: String

    @State private var fabMenuExpanded = false // rememberSaveable

    var body: some View {
        Button {
            fabMenuExpanded.toggle()
        } label: {
            Image(systemName: "ellipsis") // R.drawable.more_horiz
                .font(.system(size: 24))
                .foregroundStyle(OTFloatingToolbarColors.fabContent(pureBlack: pureBlack))
                .frame(width: 56, height: 56)
                .background(OTFloatingToolbarColors.fabContainer(pureBlack: pureBlack),
                            in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shuffleContentDescription.isEmpty ? "more" : shuffleContentDescription)
        // R.string.more
        .popover(isPresented: $fabMenuExpanded, arrowEdge: .bottom) {
            VStack(spacing: 0) {
                menuItem(
                    text: "Music Recognition", // R.string.music_recognition
                    iconSystemName: "mic.fill", // R.drawable.mic
                    iconDescription: musicRecognitionContentDescription.isEmpty
                        ? "Music Recognition" : musicRecognitionContentDescription,
                    enabled: onMusicRecognitionClick != nil
                ) {
                    fabMenuExpanded = false
                    onMusicRecognitionClick?()
                }
                if onShuffleClick != nil, let shuffleIconSystemName {
                    menuItem(
                        text: "Shuffle", // R.string.shuffle
                        iconSystemName: shuffleIconSystemName,
                        iconDescription: shuffleContentDescription.isEmpty
                            ? "Shuffle" : shuffleContentDescription,
                        enabled: true
                    ) {
                        fabMenuExpanded = false
                        onShuffleClick?()
                    }
                }
            }
            .padding(.vertical, 8)
            .frame(minWidth: 240)
            .background(pureBlack ? Color.black : OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .presentationCompactAdaptation(.popover)
        }
    }

    private func menuItem(text: String, iconSystemName: String,
                          iconDescription: String, enabled: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(OTFloatingToolbarColors.menuIconContainer(pureBlack: pureBlack))
                    Image(systemName: iconSystemName)
                        .font(.system(size: 20))
                        .foregroundStyle(OTFloatingToolbarColors.menuIconContent(pureBlack: pureBlack))
                        .opacity(enabled ? 1 : 0.38)
                }
                .frame(width: 40, height: 40)
                Text(text)
                    .font(.poppins(16, weight: .regular))
                    .foregroundStyle(
                        enabled
                            ? (pureBlack ? Color.white : Color.white)
                            : Color.white.opacity(0.38) // disabledTextColor
                    )
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(iconDescription)
    }
}

/// Port of private `FloatingToolbarFabAction` (VibrantFloatingActionButton).
struct OTFloatingToolbarFabAction: View {
    var pureBlack: Bool
    var onClick: (() -> Void)?
    var iconSystemName: String?
    var contentDescription: String

    var body: some View {
        if let onClick, let iconSystemName {
            Button(action: onClick) {
                Image(systemName: iconSystemName)
                    .font(.system(size: 24))
                    .foregroundStyle(OTFloatingToolbarColors.fabContent(pureBlack: pureBlack))
                    .frame(width: 56, height: 56)
                    .background(OTFloatingToolbarColors.fabContainer(pureBlack: pureBlack),
                                in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(contentDescription.isEmpty
                                ? "Create playlist" : contentDescription) // R.string.create_playlist
        }
    }
}

/// Press-scale ButtonStyle: 0.91, spring(MediumBouncy, StiffnessMedium).
struct OTNavItemPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.91 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5),
                       value: configuration.isPressed)
    }
}

/// Port of private `FloatingNavigationToolbarItem`.
struct OTFloatingNavigationToolbarItem: View {
    var screen: OTScreen
    var selected: Bool
    var showSelectedLabel: Bool
    var pureBlack: Bool
    var onClick: () -> Void

    private var showLabel: Bool {
        selected && showSelectedLabel && screen.route != OTScreen.search.route
    }

    private var contentColor: Color {
        selected
            ? OTFloatingToolbarColors.selectedItemContent(pureBlack: pureBlack)
            : OTFloatingToolbarColors.itemContent(pureBlack: pureBlack)
    }

    private var horizontalPadding: CGFloat {
        // animateDp spring(LowBouncy, StiffnessMedium): 16 selected+label else 12
        (selected && showSelectedLabel && screen.route != OTScreen.search.route) ? 16 : 12
    }

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                // Crossfade(selected, spring NoBouncy/MediumLow) + iconScale
                // 1.12 selected (spring MediumBouncy/MediumLow)
                Image(systemName: selected ? screen.iconActive : screen.iconInactive)
                    .font(.system(size: 24))
                    .foregroundStyle(contentColor)
                    .scaleEffect(selected ? 1.12 : 1)
                    .animation(.spring(response: 0.45, dampingFraction: 0.65), value: selected)
                    .accessibilityLabel(screen.title)

                // AnimatedVisibility: fade + expandHorizontally from Start /
                // fade + shrinkHorizontally towards Start
                if showLabel {
                    HStack(spacing: 0) {
                        Spacer().frame(width: 8)
                        Text(screen.title)
                            .font(.poppins(14, weight: .medium)) // labelLarge
                            .foregroundStyle(contentColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .transition(.opacity.combined(with: .move(edge: .leading)))
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 12)
            .frame(minWidth: 48)
            .clipShape(Capsule()) // CircleShape
            .contentShape(Capsule())
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: showLabel)
            .animation(.spring(response: 0.35, dampingFraction: 1), value: contentColor)
        }
        .buttonStyle(OTNavItemPressStyle())
        .accessibilityAddTraits(.isButton) // Role.Tab approx
    }
}

// MARK: - LanguageSelector.kt (315 lines)

/// Port of `LanguageOption` data class.
struct OTLanguageOption: Identifiable, Equatable {
    var code: String
    var displayName: String
    var id: String { code }
}

/// Port of `LanguageSelectorBottomSheet`: ModalBottomSheet (skipPartially-
/// Expanded, drag handle, top radius 32, surfaceContainer). Present this as
/// sheet content; `show == false` renders nothing (Android early return).
/// dismiss() = sheetState.hide() then onDismiss -> animated onDismiss here.
struct OTLanguageSelectorBottomSheet: View {
    var show: Bool
    var title: String
    var languages: [OTLanguageOption]
    var selectedCode: String
    var systemDefaultCode: String? = nil
    var systemDefaultLabel: String = ""
    var searchPlaceholder: String = "Search language" // R.string.search_language
    var onDismiss: () -> Void
    var onLanguageSelected: (String) -> Void

    @State private var query = "" // rememberSaveable

    private func dismiss() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
            onDismiss()
        }
    }

    private var filteredLanguages: [OTLanguageOption] {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            return languages
        }
        return languages.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.code.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        if show {
            VStack(spacing: 0) {
                // BottomSheetDefaults.DragHandle()
                Capsule()
                    .fill(OTTheme.onSurfaceVariant.opacity(0.4))
                    .frame(width: 32, height: 4)
                    .padding(.top, 12)
                    .padding(.bottom, 12)

                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.poppins(24, weight: .semibold)) // headlineSmall SemiBold
                        .foregroundStyle(.white)
                        .padding(.bottom, 16)

                    searchField
                        .padding(.bottom, 12)

                    languageList

                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity)
            .background(OTTheme.surfaceContainer)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32))
        }
    }

    private var searchField: some View {
        // OutlinedTextField shape 28, focusedBorder primary,
        // unfocusedBorder outlineVariant, ImeAction.Search
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass") // R.drawable.search
                .font(.system(size: 24))
                .foregroundStyle(OTTheme.onSurfaceVariant)
            TextField(searchPlaceholder, text: $query)
                .font(.poppins(16, weight: .regular))
                .foregroundStyle(.white)
                .tint(OTTheme.accent)
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark") // R.drawable.close
                        .font(.system(size: 20))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .transition(.opacity) // AnimatedVisibility fadeIn/fadeOut
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1) // outlineVariant
        }
        .animation(.default, value: query.isEmpty)
    }

    private var languageList: some View {
        let showSystemDefault = query.trimmingCharacters(in: .whitespaces).isEmpty
            && systemDefaultCode != nil
        return ScrollView { // LazyColumn heightIn max 480, spacedBy 4, padding v4
            LazyVStack(spacing: 4) {
                if showSystemDefault, let systemDefaultCode {
                    OTLanguageRow(
                        displayName: systemDefaultLabel,
                        selected: selectedCode == systemDefaultCode,
                        onClick: {
                            onLanguageSelected(systemDefaultCode)
                            dismiss()
                        }
                    )
                }
                ForEach(filteredLanguages) { language in
                    OTLanguageRow(
                        displayName: language.displayName,
                        selected: selectedCode == language.code,
                        onClick: {
                            onLanguageSelected(language.code)
                            dismiss()
                        }
                    )
                }
                if filteredLanguages.isEmpty
                    && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("Sin resultados")
                        .font(.poppins(14, weight: .regular)) // bodyMedium
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                }
            }
            .padding(.vertical, 4)
        }
        .frame(maxHeight: 480)
    }
}

/// Port of private `LanguageRow`.
struct OTLanguageRow: View {
    var displayName: String
    var selected: Bool
    var onClick: () -> Void

    private var backgroundColor: Color {
        selected ? OTTheme.primaryContainer : OTTheme.surfaceContainer
        // secondaryContainer / surfaceContainer
    }
    private var contentColor: Color {
        selected ? .white : .white // onSecondaryContainer / onSurface
    }

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Text(displayName)
                    .font(.poppins(16, weight: selected ? .semibold : .regular)) // bodyLarge
                    .foregroundStyle(contentColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark") // R.drawable.check
                        .font(.system(size: 24))
                        .foregroundStyle(.white) // onSecondaryContainer
                        // AnimatedVisibility scaleIn(MediumBouncy/Medium)+fadeIn,
                        // scaleOut+fadeOut
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 20))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        // animateColorAsState spring(NoBouncy, StiffnessMediumLow)
        .animation(.spring(response: 0.5, dampingFraction: 1), value: selected)
    }
}

// MARK: - Library.kt (257 lines)

/// db.entities Playlist wrapper fields Library.kt reads (Playlist.playlist +
/// songCount + thumbnails). NavController.navigate(route) and
/// MenuState.show { Menu } become closures.
struct OTLocalPlaylistInfo: Identifiable {
    var id: Int64 // playlist.id (local)
    var name: String
    var browseId: String?
    var isEditable: Bool
    var songCount: Int
    var remoteSongCount: Int?
    var thumbnails: [String] = []
    var playEndpointParams: String?
    var shuffleEndpointParams: String?
    var radioEndpointParams: String?
}

/// Remote playlist built for YouTubePlaylistMenu in LibraryPlaylistListItem:
/// PlaylistItem(id=browseId, title=name, author=nil, songCountText=nil,
/// thumbnail=first or "", play/shuffle/radio WatchEndpoints
/// (radio playlistId "RDAMPL"+browseId), isEditable=false).
struct OTYouTubePlaylistMenuTarget {
    var playlist: PlaylistItem
    var playParams: String?
    var shuffleParams: String?
    var radioParams: String?
    var radioPlaylistId: String
}

/// Shared thumbnail (Items.kt ItemThumbnail/AsyncImage) for Library rows.
struct OTLibraryThumbnail: View {
    var url: URL?
    var size: CGFloat = OTTheme.listThumbnailSize
    var cornerRadius: CGFloat = OTTheme.thumbnailCornerRadius
    var isCircle: Bool = false
    var placeholderSystemName: String = "music.note"
    var isActive: Bool = false
    var isPlaying: Bool = false

    var body: some View {
        ZStack {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    ZStack {
                        OTTheme.surfaceContainerHigh
                        Image(systemName: placeholderSystemName)
                            .font(.system(size: size / 2))
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                }
            }
            .frame(width: size, height: size)
            .clipped()
            if isActive {
                Color.black.opacity(0.45)
                Image(systemName: isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: size / 2.4))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(isCircle
                   ? AnyShape(Circle())
                   : AnyShape(RoundedRectangle(cornerRadius: cornerRadius)))
    }
}

/// ListItem (Items.kt) shape used by Library list rows: height 64,
/// thumbnail 48, title/subtitle, trailing content.
struct OTLibraryListRow<Trailing: View>: View {
    var title: String
    var subtitle: String
    var thumbnailURL: URL?
    var isCircleThumbnail: Bool = false
    var placeholderSystemName: String = "music.note"
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isBookmarked: Bool = false
    var explicit: Bool = false
    @ViewBuilder var trailingContent: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            OTLibraryThumbnail(url: thumbnailURL, isCircle: isCircleThumbnail,
                               placeholderSystemName: placeholderSystemName,
                               isActive: isActive, isPlaying: isPlaying)
                .padding(6)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.poppins(16, weight: .medium))
                        .foregroundStyle(isActive ? OTTheme.accent : .white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if isBookmarked {
                        Image(systemName: "heart.fill") // R.drawable.favorite, error tint
                            .font(.system(size: 18))
                            .foregroundStyle(Color(red: 1, green: 0.71, blue: 0.67))
                            .padding(.trailing, 2)
                    }
                    if explicit {
                        Image(systemName: "e.square.fill") // Icon.Explicit
                            .font(.system(size: 18))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.poppins(14, weight: .regular))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailingContent()
        }
        .frame(height: OTTheme.listItemHeight)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// GridItem (Items.kt) shape used by Library grid rows: padding 12,
/// thumbnail height 128 (fillMaxWidth -> square), title + subtitle.
struct OTLibraryGridCell: View {
    var title: String
    var subtitle: String
    var thumbnailURL: URL?
    var isCircleThumbnail: Bool = false
    var placeholderSystemName: String = "music.note"
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isBookmarked: Bool = false
    var explicit: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geo in
                OTLibraryThumbnail(
                    url: thumbnailURL,
                    size: geo.size.width,
                    cornerRadius: OTTheme.gridThumbnailCornerRadius,
                    isCircle: isCircleThumbnail,
                    placeholderSystemName: placeholderSystemName,
                    isActive: isActive,
                    isPlaying: isPlaying
                )
            }
            .aspectRatio(1, contentMode: .fit)
            Spacer().frame(height: 6)
            HStack(spacing: 4) {
                Text(title)
                    .font(.poppins(16, weight: .bold)) // bodyLarge Bold
                    .foregroundStyle(isActive ? OTTheme.accent : .white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if isBookmarked {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color(red: 1, green: 0.71, blue: 0.67))
                }
                if explicit {
                    Image(systemName: "e.square.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            Text(subtitle)
                .font(.poppins(14, weight: .regular)) // bodyMedium, secondary
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .lineLimit(2)
                .truncationMode(.tail)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// more_vert IconButton trailing content shared by Library rows.
struct OTLibraryMoreButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "ellipsis") // R.drawable.more_vert (vertical)
                .font(.system(size: 24))
                .foregroundStyle(.white)
                .rotationEffect(.degrees(90))
                .frame(width: 48, height: 48)
        }
        .buttonStyle(.plain)
    }
}

/// R.plurals.n_song
func otSongCountText(_ count: Int) -> String {
    count == 1 ? "1 song" : "\(count) songs"
}

/// Port of `LibraryArtistListItem`: ArtistListItem + more_vert ->
/// ArtistMenu, click -> navigate("artist/${artist.id}").
struct OTLibraryArtistListItem: View {
    var artist: ArtistItem
    var songCount: Int = 0
    var isBookmarked: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onShowArtistMenu: (ArtistItem) -> Void = { _ in }

    var body: some View {
        OTLibraryListRow(
            title: artist.name,
            subtitle: otSongCountText(songCount),
            thumbnailURL: artist.thumbnailURL,
            isCircleThumbnail: true,
            placeholderSystemName: "person.fill",
            isBookmarked: isBookmarked,
            trailingContent: {
                OTLibraryMoreButton { onShowArtistMenu(artist) }
            }
        )
        .onTapGesture { onNavigate("artist/\(artist.id)") }
    }
}

/// Port of `LibraryArtistGridItem`: ArtistGridItem(fillMaxWidth=true),
/// combinedClickable click/long-click.
struct OTLibraryArtistGridItem: View {
    var artist: ArtistItem
    var songCount: Int = 0
    var isBookmarked: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onShowArtistMenu: (ArtistItem) -> Void = { _ in }

    var body: some View {
        OTLibraryGridCell(
            title: artist.name,
            subtitle: otSongCountText(songCount),
            thumbnailURL: artist.thumbnailURL,
            isCircleThumbnail: true,
            placeholderSystemName: "person.fill",
            isBookmarked: isBookmarked
        )
        .onTapGesture { onNavigate("artist/\(artist.id)") }
        .onLongPressGesture { onShowArtistMenu(artist) }
    }
}

/// Port of `LibraryAlbumListItem`: AlbumListItem + more_vert -> AlbumMenu,
/// click -> navigate("album/${album.id}"). Subtitle joinByBullet(artists,
/// n_song, year); download badge needs DB/download state -> closure flag.
struct OTLibraryAlbumListItem: View {
    var album: AlbumItem
    var songCount: Int = 0
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isBookmarked: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onShowAlbumMenu: (AlbumItem) -> Void = { _ in }

    private var subtitle: String {
        var parts = [album.artists.map { $0.name }.joined(separator: ", "),
                     otSongCountText(songCount)]
        if let year = album.year { parts.append("\(year)") }
        return parts.filter { !$0.isEmpty }.joined(separator: " • ")
    }

    var body: some View {
        OTLibraryListRow(
            title: album.title,
            subtitle: subtitle,
            thumbnailURL: album.thumbnailURL,
            placeholderSystemName: "opticaldisc.fill",
            isActive: isActive,
            isPlaying: isPlaying,
            isBookmarked: isBookmarked,
            explicit: album.explicit,
            trailingContent: {
                OTLibraryMoreButton { onShowAlbumMenu(album) }
            }
        )
        .onTapGesture { onNavigate("album/\(album.id)") }
    }
}

/// Port of `LibraryAlbumGridItem`: AlbumGridItem(fillMaxWidth=true),
/// combinedClickable. Grid subtitle is artists only (Items.kt).
struct OTLibraryAlbumGridItem: View {
    var album: AlbumItem
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isBookmarked: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onShowAlbumMenu: (AlbumItem) -> Void = { _ in }

    var body: some View {
        OTLibraryGridCell(
            title: album.title,
            subtitle: album.artists.map { $0.name }.joined(separator: ", "),
            thumbnailURL: album.thumbnailURL,
            placeholderSystemName: "opticaldisc.fill",
            isActive: isActive,
            isPlaying: isPlaying,
            isBookmarked: isBookmarked,
            explicit: album.explicit
        )
        .onTapGesture { onNavigate("album/\(album.id)") }
        .onLongPressGesture { onShowAlbumMenu(album) }
    }
}

/// Port of `LibraryPlaylistListItem` -> LibraryPlaylistFeatureCard
/// (Items.kt: Card surfaceContainerLow, shape 26, padding 12, thumbnail 72
/// radius 18, title titleMedium Bold maxLines 2, subtitle bodyMedium
/// onSurfaceVariant maxLines 2, trailing start padding 12).
/// NOTE: Android builds `trailing` but never passes it to the card, so the
/// menu/drag handle are unreachable there; iOS passes it (intended UI).
struct OTLibraryPlaylistListItem: View {
    var playlist: OTLocalPlaylistInfo
    var showDragHandle: Bool = false
    var onNavigate: (String) -> Void = { _ in }
    var onShowPlaylistMenu: (OTLocalPlaylistInfo) -> Void = { _ in }
    var onShowYouTubePlaylistMenu: (OTYouTubePlaylistMenuTarget) -> Void = { _ in }

    /// playlistCountText(playlist, autoPlaylist=false)
    private var subtitleText: String {
        if playlist.songCount == 0, let remote = playlist.remoteSongCount {
            return otSongCountText(remote)
        }
        return otSongCountText(playlist.songCount)
    }

    private func openPlaylist() {
        if !playlist.isEditable && playlist.songCount == 0
            && (playlist.remoteSongCount ?? 0) != 0 {
            onNavigate("online_playlist/\(playlist.browseId ?? "")")
        } else {
            onNavigate("local_playlist/\(playlist.id)")
        }
    }

    private func showMenu() {
        if playlist.isEditable || playlist.songCount != 0 {
            onShowPlaylistMenu(playlist)
        } else if let browseId = playlist.browseId {
            onShowYouTubePlaylistMenu(OTYouTubePlaylistMenuTarget(
                playlist: PlaylistItem(
                    id: browseId,
                    title: playlist.name,
                    author: nil,
                    songCountText: nil,
                    thumbnailURL: playlist.thumbnails.first.flatMap { URL(string: $0) },
                    isEditable: false
                ),
                playParams: playlist.playEndpointParams,
                shuffleParams: playlist.shuffleEndpointParams,
                radioParams: playlist.radioEndpointParams,
                radioPlaylistId: "RDAMPL\(browseId)"
            ))
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            OTPlaylistThumbnailView(
                thumbnails: playlist.thumbnails,
                size: 72, // LibraryCardThumbnailSize
                cornerRadius: 18,
                placeholder: {
                    ZStack {
                        OTTheme.surfaceContainerHigh
                        Image(systemName: "music.note.list") // playlistPlaceholderIcon
                            .font(.system(size: 36))
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                }
            )
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.name)
                    .font(.poppins(16, weight: .bold)) // titleMedium Bold
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .truncationMode(.tail)
                Text(subtitleText)
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                if showDragHandle {
                    Button(action: {}) {
                        Image(systemName: "line.3.horizontal") // R.drawable.drag_handle
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                }
                OTLibraryMoreButton { showMenu() }
            }
            .padding(.leading, 12)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainer, // surfaceContainerLow approx
                    in: RoundedRectangle(cornerRadius: 26))
        .contentShape(Rectangle())
        .onTapGesture { openPlaylist() }
    }
}

// MARK: - shimmer/ButtonPlaceholder.kt (29 lines)

/// Port of `ButtonPlaceholder`: height ButtonDefaults.MinHeight (40),
/// RoundedCornerShape(50) percent -> capsule, onSurface background.
struct OTButtonPlaceholder: View {
    var body: some View {
        Color.white // colorScheme.onSurface
            .frame(height: 40)
            .clipShape(Capsule())
    }
}

// MARK: - shimmer/GridItemPlaceholder.kt (64 lines)

/// Port of `GridItemPlaceHolder`: padding 12, width GridThumbnailHeight
/// (128) unless fillMaxWidth, square thumbnail, spacer 6, two text lines.
struct OTGridItemPlaceholder: View {
    var thumbnailCornerRadius: CGFloat = OTTheme.gridThumbnailCornerRadius
    var fillMaxWidth: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.white // onSurface
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: fillMaxWidth ? .infinity : OTTheme.gridThumbnailHeight)
                .clipShape(RoundedRectangle(cornerRadius: thumbnailCornerRadius))
            Spacer().frame(height: 6)
            OTTextPlaceholder()
            OTTextPlaceholder()
        }
        .padding(12)
        .frame(width: fillMaxWidth ? nil : OTTheme.gridThumbnailHeight + 24,
               alignment: .leading)
        .frame(maxWidth: fillMaxWidth ? .infinity : nil, alignment: .leading)
    }
}

// MARK: - shimmer/ListItemPlaceholder.kt (61 lines)

/// Port of `ListItemPlaceHolder`: height ListItemHeight (64), horizontal
/// padding 6, thumbnail ListThumbnailSize (48) padding 6, two text lines.
struct OTListItemPlaceholder: View {
    var thumbnailCornerRadius: CGFloat = OTTheme.thumbnailCornerRadius

    var body: some View {
        HStack(spacing: 0) {
            Color.white // onSurface
                .frame(width: OTTheme.listThumbnailSize,
                       height: OTTheme.listThumbnailSize)
                .clipShape(RoundedRectangle(cornerRadius: thumbnailCornerRadius))
                .padding(6)
            VStack(alignment: .leading, spacing: 0) {
                OTTextPlaceholder()
                OTTextPlaceholder()
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: OTTheme.listItemHeight)
        .padding(.horizontal, 6)
    }
}

// MARK: - shimmer/ShimmerHost.kt (72 lines)

/// Port of `ShimmerTheme` values: infiniteRepeatable tween(800ms,
/// LinearEasing, delay 250ms, Restart), shader alphas 0.25 / 0.50 / 0.25.
enum OTShimmerTheme {
    static let duration: Double = 0.8
    static let delay: Double = 0.25
    static let shaderAlphas: [Double] = [0.25, 0.50, 0.25]
}

/// Port of `ShimmerHost`: Column + shimmer() + graphicsLayer(alpha 0.99) +
/// drawWithContent vertical gradient (Black -> Transparent, BlendMode.DstIn)
/// fading the bottom out. iOS: animated alpha-band mask (0.25/0.5/0.25)
/// sweeping left-to-right, then a vertical fade mask.
struct OTShimmerHost<Content: View>: View {
    var horizontalAlignment: HorizontalAlignment = .leading
    var verticalSpacing: CGFloat = 0 // Arrangement.Top
    @ViewBuilder var content: () -> Content

    @State private var phase: CGFloat = -1

    var body: some View {
        VStack(alignment: horizontalAlignment, spacing: verticalSpacing) {
            content()
        }
        .opacity(0.99)
        .mask {
            GeometryReader { geo in
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(OTShimmerTheme.shaderAlphas[0]), location: 0),
                        .init(color: .white.opacity(OTShimmerTheme.shaderAlphas[1]), location: 0.5),
                        .init(color: .white.opacity(OTShimmerTheme.shaderAlphas[2]), location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: geo.size.width * 2, height: geo.size.height)
                .offset(x: phase * geo.size.width)
            }
        }
        .mask {
            // Brush.verticalGradient(Black, Transparent) with DstIn
            LinearGradient(colors: [.black, .clear],
                           startPoint: .top, endPoint: .bottom)
        }
        .onAppear {
            phase = -1
            withAnimation(
                .linear(duration: OTShimmerTheme.duration)
                    .delay(OTShimmerTheme.delay)
                    .repeatForever(autoreverses: false) // RepeatMode.Restart
            ) {
                phase = 1
            }
        }
    }
}

// MARK: - shimmer/TextPlaceholder.kt (41 lines)

/// Port of `TextPlaceholder`: vertical padding 4, height 16, random width
/// fraction 0.25 + Random*0.5 (remembered), shape RoundedCornerShape(0),
/// onSurface background.
struct OTTextPlaceholder: View {
    var height: CGFloat = 16
    var cornerRadius: CGFloat = 0

    @State private var widthFraction: CGFloat = 0.25 + CGFloat.random(in: 0..<1) * 0.5

    var body: some View {
        GeometryReader { geo in
            Color.white // onSurface
                .frame(width: geo.size.width * widthFraction, height: height)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .frame(height: height)
        .padding(.vertical, 4)
    }
}

// MARK: - Items.kt part 1 (lines 1-1120 of 2240)
// AlbumGridItem (1069-1161) crosses line 1120 and is included wholly.
// Imports (lines 1-140) are file-level in the merged target; no imports here.
// Adaptations: dp->pt 1:1; MaterialTheme typography -> Poppins sizes
// (bodyLarge 16, bodyMedium 14, bodySmall 12, titleLarge 22, titleMedium 16,
// labelLarge 14, labelSmall 11); colorScheme tokens not in OTTheme are
// approximated in OTItemsTokens; DrawableRes -> SF Symbol name String;
// LocalDatabase/LocalDownloadUtil/LocalPlayerConnection/preferences ->
// closure/value params with defaults; ItemThumbnail/LocalThumbnail/
// PlaylistThumbnail/OverlayPlayButton/AlbumPlayButton/SwipeToSongBox
// (Items.kt part 2) -> closure params whose defaults render ArtworkView
// with the ActiveBoxAlpha overlay; basicMarquee -> single-line truncation.

enum OTItemsTokens {
    static let activeBoxAlpha: Double = 0.6 // const val ActiveBoxAlpha (141)
    static let libraryCardThumbnailSize: CGFloat = 72 // LibraryCardThumbnailSize (282)
    // colorScheme approximations (dark M3 scheme around OTTheme tokens)
    static let secondaryContainer = OTTheme.primaryContainer // #222228
    static let secondary = OTTheme.onSurfaceVariant
    static let onSurface = Color.white
    static let surfaceContainerLow = Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x0C / 255)
    static let surfaceContainerHighest = Color(red: 0x1B / 255, green: 0x1B / 255, blue: 0x20 / 255)
    static let outlineVariant = Color.white.opacity(0.15)
    static let error = Color(red: 1, green: 0.71, blue: 0.67) // M3 dark error

    /// utils.joinByBullet: non-empty parts joined by " • ".
    static func joinByBullet(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{2022} ")
    }

    /// utils.makeTimeString(duration * 1000L): seconds -> m:ss / h:mm:ss.
    static func makeTimeString(seconds: Int) -> String {
        guard seconds > 0 else { return "" }
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// R.plurals.n_song: "%d song" / "%d songs".
    static func songCountText(_ count: Int) -> String {
        count == 1 ? "\(count) song" : "\(count) songs"
    }
}

/// private object Icon (2187-2240, part 2) badge defaults used by part 1:
/// 18pt icon + 2pt end padding; download queued/downloading = 16pt spinner.
enum OTItemsBadgeIcons {
    @ViewBuilder static func favorite() -> some View {
        Image(systemName: "heart.fill") // R.drawable.favorite, tint error
            .font(.system(size: 18)).foregroundStyle(OTItemsTokens.error)
            .padding(.trailing, 2)
    }
    @ViewBuilder static func library() -> some View {
        Image(systemName: "checkmark.rectangle.stack.fill") // library_add_check
            .font(.system(size: 18)).padding(.trailing, 2)
    }
    @ViewBuilder static func explicit() -> some View {
        Text("E") // R.drawable.explicit
            .font(.poppins(11, weight: .bold))
            .frame(width: 18, height: 18)
            .background(Color.white.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .padding(.trailing, 2)
    }
    @ViewBuilder static func download(state: Int?) -> some View {
        // Media3 Download states: QUEUED 0, DOWNLOADING 2, COMPLETED 3.
        switch state {
        case 3:
            Image(systemName: "arrow.down.circle.fill") // R.drawable.offline
                .font(.system(size: 18)).padding(.trailing, 2)
        case 0, 2:
            ProgressView().controlSize(.small) // CircularProgressIndicator 16dp/2dp
                .frame(width: 16, height: 16).padding(.trailing, 2)
        default:
            EmptyView()
        }
    }
}

/// Default ItemThumbnail/LocalThumbnail stand-in (real ones in part 2):
/// artwork + ActiveBoxAlpha scrim + playing indicator / album index / check.
struct OTItemsDefaultThumbnail: View {
    var thumbnailUrl: String?
    var size: CGFloat
    var cornerRadius: CGFloat
    var albumIndex: Int? = nil
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var body: some View {
        ZStack {
            ArtworkView(url: thumbnailUrl.flatMap(URL.init(string:)),
                        size: size, cornerRadius: cornerRadius)
            if isActive {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.black.opacity(OTItemsTokens.activeBoxAlpha))
                    .frame(width: size, height: size)
                Image(systemName: isPlaying ? "waveform" : "pause.fill")
                    .foregroundStyle(.white)
            } else if let albumIndex {
                Text("\(albumIndex + 1)").font(.poppins(14, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2)
            }
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(OTTheme.accent)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Default OverlayPlayButton/AlbumPlayButton stand-in (real ones in part 2).
struct OTItemsDefaultPlayButton: View {
    var visible: Bool = true
    var onClick: (() -> Void)? = nil
    var body: some View {
        if visible {
            Button { onClick?() } label: {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 36)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4)
            }
            .buttonStyle(.plain)
            .disabled(onClick == nil)
        }
    }
}

// MARK: - ListItem (143-200)

struct OTItemsListItem<Subtitle: View, Thumbnail: View, Trailing: View>: View {
    var title: String
    var isActive: Bool = false
    @ViewBuilder var subtitle: () -> Subtitle
    @ViewBuilder var thumbnailContent: () -> Thumbnail
    @ViewBuilder var trailingContent: () -> Trailing
    var hasSubtitle: Bool = true

    var body: some View {
        HStack(spacing: 0) {
            thumbnailContent().padding(6)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .lineLimit(1).truncationMode(.tail)
                if hasSubtitle {
                    HStack(spacing: 0) { subtitle() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            trailingContent()
        }
        .frame(minHeight: OTTheme.listItemHeight) // heightIn(min = 64)
        .padding(.horizontal, 8)
        .background {
            if isActive {
                RoundedRectangle(cornerRadius: 8)
                    .fill(OTItemsTokens.secondaryContainer)
            }
        }
    }
}

extension OTItemsListItem where Subtitle == EmptyView, Trailing == EmptyView {
    init(title: String, isActive: Bool = false,
         @ViewBuilder thumbnailContent: @escaping () -> Thumbnail) {
        self.init(title: title, isActive: isActive, subtitle: { EmptyView() },
                  thumbnailContent: thumbnailContent,
                  trailingContent: { EmptyView() }, hasSubtitle: false)
    }
}

/// ListItem overload (180-200): subtitle String? + badges row.
struct OTItemsListItemText<Badges: View, Thumbnail: View, Trailing: View>: View {
    var title: String
    var subtitle: String?
    var isActive: Bool = false
    @ViewBuilder var badges: () -> Badges
    @ViewBuilder var thumbnailContent: () -> Thumbnail
    @ViewBuilder var trailingContent: () -> Trailing

    var body: some View {
        OTItemsListItem(title: title, isActive: isActive, subtitle: {
            badges()
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.poppins(12, weight: .regular)) // bodySmall
                    .foregroundStyle(OTItemsTokens.secondary)
                    .lineLimit(1).truncationMode(.tail)
            }
        }, thumbnailContent: thumbnailContent, trailingContent: trailingContent)
    }
}

// MARK: - GridItem (202-245)

struct OTItemsGridItem<Title: View, Subtitle: View, Badges: View, Thumbnail: View>: View {
    var thumbnailRatio: CGFloat = 1
    var fillMaxWidth: Bool = false
    @ViewBuilder var title: () -> Title
    @ViewBuilder var subtitle: () -> Subtitle
    @ViewBuilder var badges: () -> Badges
    @ViewBuilder var thumbnailContent: () -> Thumbnail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack { thumbnailContent() }
                .frame(maxWidth: fillMaxWidth ? .infinity : nil)
                .frame(height: fillMaxWidth ? nil : OTTheme.gridThumbnailHeight)
                .aspectRatio(thumbnailRatio, contentMode: .fit)
            Spacer().frame(height: 6)
            title()
            HStack(spacing: 0) {
                badges()
                subtitle()
            }
        }
        .padding(12)
        .frame(width: fillMaxWidth ? nil
               : OTTheme.gridThumbnailHeight * thumbnailRatio + 24,
               alignment: .leading)
        .frame(maxWidth: fillMaxWidth ? .infinity : nil, alignment: .leading)
    }
}

/// GridItem overload (733-766): title/subtitle Strings.
struct OTItemsGridItemText<Badges: View, Thumbnail: View>: View {
    var title: String
    var subtitle: String
    var thumbnailRatio: CGFloat = 1
    var fillMaxWidth: Bool = false
    @ViewBuilder var badges: () -> Badges
    @ViewBuilder var thumbnailContent: () -> Thumbnail

    var body: some View {
        OTItemsGridItem(thumbnailRatio: thumbnailRatio, fillMaxWidth: fillMaxWidth,
            title: {
                Text(title)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            },
            subtitle: {
                Text(subtitle)
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(OTItemsTokens.secondary)
                    .lineLimit(1).truncationMode(.tail)
            },
            badges: badges, thumbnailContent: thumbnailContent)
    }
}

// MARK: - playlistCountText / playlistPlaceholderIcon (247-280)

enum OTItemsPlaylistText {
    static func countText(playlist: OTPlaylist, autoPlaylist: Bool) -> String {
        if autoPlaylist { return "" }
        if playlist.songCount == 0, let remote = playlist.playlist.remoteSongCount {
            return OTItemsTokens.songCountText(remote)
        }
        return OTItemsTokens.songCountText(playlist.songCount)
    }

    /// Returns SF Symbol for the placeholder drawable, matched by playlist
    /// name against R.string.liked/offline/cached_playlist.
    static func placeholderIconName(playlist: OTPlaylist, autoPlaylist: Bool) -> String {
        switch playlist.playlist.name {
        case "Liked": return "heart" // favorite_border
        case "Downloaded": return "arrow.down.circle" // offline
        case "Cached": return "arrow.triangle.2.circlepath" // cached
        default: return autoPlaylist ? "chart.line.uptrend.xyaxis" // trending_up
                                     : "music.note.list" // queue_music
        }
    }
}

// MARK: - LibraryPlaylistFeatureCard (283-389)

struct OTItemsLibraryPlaylistFeatureCard<Trailing: View>: View {
    var playlist: OTPlaylist
    var cornerRadius: CGFloat = 26
    var autoPlaylist: Bool = false
    /// PlaylistThumbnail (part 2) stand-in: thumbnails, size, placeholder icon.
    var thumbnail: (_ thumbnails: [String], _ size: CGFloat,
                    _ placeholderIconName: String) -> AnyView = { thumbnails, size, icon in
        AnyView(ZStack {
            ArtworkView(url: thumbnails.first.flatMap(URL.init(string:)),
                        size: size, cornerRadius: 18)
            if thumbnails.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: size / 2))
                    .foregroundStyle(Color.white.opacity(0.8))
            }
        })
    }
    /// extractThemeColor(bitmap) stand-in; glowColor is computed but unused
    /// in the Android body, kept for parity.
    var extractGlowColor: (URL) async -> Color = { _ in .clear }
    @ViewBuilder var trailingContent: () -> Trailing

    @State private var extractedGlowColor: Color = .clear

    var body: some View {
        let thumbnailSize = OTItemsTokens.libraryCardThumbnailSize
        HStack(spacing: 0) {
            thumbnail(playlist.thumbnails, thumbnailSize,
                      OTItemsPlaylistText.placeholderIconName(
                        playlist: playlist, autoPlaylist: autoPlaylist))
                .frame(width: thumbnailSize, height: thumbnailSize)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text(playlist.playlist.name)
                    .font(.poppins(16, weight: .bold)) // titleMedium + Bold
                    .lineLimit(2).truncationMode(.tail)
                Text(OTItemsPlaylistText.countText(playlist: playlist,
                                                   autoPlaylist: autoPlaylist))
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(2).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) { trailingContent() }
                .padding(.leading, 12)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(OTItemsTokens.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .animation(.easeInOut(duration: 0.4), value: extractedGlowColor) // tween(400)
        .task(id: playlist.thumbnails.first) {
            guard let first = playlist.thumbnails.first,
                  let url = URL(string: first) else { return }
            extractedGlowColor = await extractGlowColor(url)
        }
    }
}

extension OTItemsLibraryPlaylistFeatureCard where Trailing == EmptyView {
    init(playlist: OTPlaylist, cornerRadius: CGFloat = 26, autoPlaylist: Bool = false) {
        self.init(playlist: playlist, cornerRadius: cornerRadius,
                  autoPlaylist: autoPlaylist, trailingContent: { EmptyView() })
    }
}

// MARK: - LibraryAlbumSpotlightCard (391-469)

struct OTItemsLibraryAlbumSpotlightCard: View {
    var album: OTDBAlbum
    var isActive: Bool = false
    var isPlaying: Bool = false
    var onPlay: (() -> Void)? = nil
    /// LocalThumbnail (part 2) stand-in.
    var thumbnail: (_ url: String?, _ isActive: Bool, _ isPlaying: Bool) -> AnyView = { url, active, playing in
        AnyView(OTItemsDefaultThumbnail(thumbnailUrl: url, size: 106, cornerRadius: 24,
                                        isActive: active, isPlaying: playing))
    }
    /// AlbumPlayButton (part 2) stand-in.
    var playButton: (_ visible: Bool, _ onClick: @escaping () -> Void) -> AnyView = { visible, onClick in
        AnyView(OTItemsDefaultPlayButton(visible: visible, onClick: onClick))
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                thumbnail(album.album.thumbnailUrl, isActive, isPlaying)
                    .frame(width: 106, height: 106)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                if let onPlay {
                    playButton(!isActive, onPlay)
                }
            }
            VStack(spacing: 2) {
                Text(album.album.title)
                    .font(.poppins(14, weight: .bold)) // labelLarge + Bold
                    .lineLimit(1).truncationMode(.tail)
                    .multilineTextAlignment(.center)
                Text(OTItemsTokens.songCountText(album.album.songCount))
                    .font(.poppins(12, weight: .regular)) // bodySmall
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(12)
        .frame(width: 130)
        .background(isActive ? OTItemsTokens.secondaryContainer
                             : OTItemsTokens.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .animation(.spring(), value: isActive) // animateColorAsState(spring())
    }
}

// MARK: - LibraryArtistSpotlightCard (471-522)

struct OTItemsLibraryArtistSpotlightCard<Trailing: View>: View {
    var artist: OTDBArtist
    /// LocalThumbnail (part 2) stand-in, CircleShape 80pt.
    var thumbnail: (_ url: String?) -> AnyView = { url in
        AnyView(ArtworkView(url: url.flatMap(URL.init(string:)),
                            size: 80, cornerRadius: 40))
    }
    @ViewBuilder var trailingContent: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            thumbnail(artist.artist.thumbnailUrl)
                .frame(width: 80, height: 80)
            Spacer().frame(width: 16)
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.artist.name)
                    .font(.poppins(16, weight: .medium)) // titleMedium
                    .lineLimit(2).truncationMode(.tail)
                Text(OTItemsTokens.songCountText(artist.songCount))
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) { trailingContent() }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(OTItemsTokens.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28)
            .stroke(OTItemsTokens.outlineVariant, lineWidth: 1))
    }
}

extension OTItemsLibraryArtistSpotlightCard where Trailing == EmptyView {
    init(artist: OTDBArtist) {
        self.init(artist: artist, trailingContent: { EmptyView() })
    }
}

// MARK: - GridPosition (524-526)
// OTGridPosition already exists (HomeFull, no .middle); distinct name here.
enum OTItemsGridPosition {
    case left, right, middle, single // LEFT, RIGHT, MIDDLE, SINGLE
}

// MARK: - LibraryHeroFavoriteTile (528-636)

struct OTItemsLibraryHeroFavoriteTile: View {
    var title: String
    var iconSystemName: String // @DrawableRes iconRes -> SF Symbol
    var badgeText: String
    var subtitle: String? = nil
    var accentColor: Color = OTTheme.accent // colorScheme.primary

    var body: some View {
        // expressiveHeroShape: TL 38, TR 12, BR 38, BL 38
        let heroShape = UnevenRoundedRectangle(cornerRadii: .init(
            topLeading: 38, bottomLeading: 38, bottomTrailing: 38, topTrailing: 12))
        // expressiveIconShape: TL 24, TR 12, BR 24, BL 12
        let iconShape = UnevenRoundedRectangle(cornerRadii: .init(
            topLeading: 24, bottomLeading: 12, bottomTrailing: 24, topTrailing: 12))
        VStack(spacing: 20) {
            HStack(spacing: 16) {
                ZStack {
                    iconShape.fill(accentColor.opacity(0.16))
                    Image(systemName: iconSystemName)
                        .font(.system(size: 32)).foregroundStyle(accentColor)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    // SuggestionChip, CircleShape, height 24, no border
                    Text(badgeText.uppercased())
                        .font(.poppins(11, weight: .bold)) // labelSmall + Bold
                        .tracking(0.75) // letterSpacing * 1.5
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background(OTItemsTokens.surfaceContainerHighest)
                        .clipShape(Capsule())
                    Text(title)
                        .font(.poppins(22, weight: .black)) // titleLarge + Black
                        .foregroundStyle(OTItemsTokens.onSurface)
                        .lineLimit(1).truncationMode(.tail)
                    if let subtitle, !subtitle.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(subtitle)
                            .font(.poppins(14, weight: .medium)) // bodyMedium + Medium
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(heroShape)
        .overlay(heroShape.stroke(OTItemsTokens.outlineVariant.opacity(0.3),
                                  lineWidth: 1))
        .animation(.spring(), value: accentColor) // animateColorAsState(spring())
    }
}

// MARK: - LibraryPinnedCollectionTile (638-730)

struct OTItemsLibraryPinnedCollectionTile: View {
    var title: String
    var iconSystemName: String // @DrawableRes iconRes -> SF Symbol
    var gridPosition: OTItemsGridPosition
    var subtitle: String? = nil
    var accentColor: Color = OTTheme.accent // colorScheme.primary

    private var cardShape: UnevenRoundedRectangle {
        switch gridPosition {
        case .left: // TL/BL 28, TR/BR 6
            return UnevenRoundedRectangle(cornerRadii: .init(
                topLeading: 28, bottomLeading: 28, bottomTrailing: 6, topTrailing: 6))
        case .right: // TL/BL 6, TR/BR 28
            return UnevenRoundedRectangle(cornerRadii: .init(
                topLeading: 6, bottomLeading: 6, bottomTrailing: 28, topTrailing: 28))
        case .middle: // all 6
            return UnevenRoundedRectangle(cornerRadii: .init(
                topLeading: 6, bottomLeading: 6, bottomTrailing: 6, topTrailing: 6))
        case .single: // all 28
            return UnevenRoundedRectangle(cornerRadii: .init(
                topLeading: 28, bottomLeading: 28, bottomTrailing: 28, topTrailing: 28))
        }
    }

    var body: some View {
        // expressiveIconShape: TL 16, TR 8, BR 16, BL 8
        let iconShape = UnevenRoundedRectangle(cornerRadii: .init(
            topLeading: 16, bottomLeading: 8, bottomTrailing: 16, topTrailing: 8))
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: iconSystemName)
                .font(.system(size: 24)).foregroundStyle(accentColor)
                .padding(10)
                .background(accentColor.opacity(0.10))
                .clipShape(iconShape)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.poppins(16, weight: .heavy)) // titleMedium + ExtraBold
                    .foregroundStyle(OTItemsTokens.onSurface)
                    .lineLimit(1).truncationMode(.tail)
                if let subtitle, !subtitle.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(subtitle)
                        .font(.poppins(14, weight: .medium)) // bodyMedium + Medium
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTItemsTokens.surfaceContainerLow)
        .clipShape(cardShape)
        .overlay(cardShape.stroke(OTItemsTokens.outlineVariant.opacity(0.4),
                                  lineWidth: 1))
        .animation(.spring(), value: accentColor)
    }
}

// MARK: - SongListItem (768-853)

struct OTItemsSongListItem: View {
    var song: OTDBSong
    var albumIndex: Int? = nil
    var viewCountText: String? = nil
    var metadata: OTItemMetadata? = nil
    var showLikedIcon: Bool = true
    var showInLibraryIcon: Bool = false
    var showDownloadIcon: Bool = true
    /// LocalDownloadUtil.getDownload(song.id).state when metadata == nil.
    var downloadState: Int? = nil
    var badges: (() -> AnyView)? = nil
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSwipeable: Bool = true
    var swipeContentBackgroundColor: Color? = nil
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }
    var swipeEnabled: Bool = false // rememberPreference(SwipeToSongKey, false)
    var cropThumbnailToSquare: Bool = false // CropThumbnailToSquareKey, false
    /// ItemThumbnail (part 2) stand-in; thumbnailUrl.resize(200,200) omitted.
    var thumbnail: ((_ url: String?, _ albumIndex: Int?, _ isSelected: Bool,
                     _ isActive: Bool, _ isPlaying: Bool,
                     _ cropToSquare: Bool) -> AnyView)? = nil
    /// SwipeToSongBox (part 2) stand-in wrapping the row content.
    var swipeBox: ((AnyView) -> AnyView)? = nil

    private var formattedSubtitle: String {
        OTItemsTokens.joinByBullet([
            song.artists.map(\.name).joined(separator: ", "),
            OTItemsTokens.makeTimeString(seconds: song.song.duration),
            viewCountText,
        ])
    }

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if showLikedIcon && metadata.isLiked { OTItemsBadgeIcons.favorite() }
            if song.song.explicit { OTItemsBadgeIcons.explicit() }
            if showInLibraryIcon && metadata.isInLibrary { OTItemsBadgeIcons.library() }
            if showDownloadIcon { OTItemsBadgeIcons.download(state: metadata.downloadState) }
        } else {
            if showLikedIcon && song.song.liked { OTItemsBadgeIcons.favorite() }
            if song.song.explicit { OTItemsBadgeIcons.explicit() }
            if showInLibraryIcon && song.song.inLibrary != nil { OTItemsBadgeIcons.library() }
            if showDownloadIcon { OTItemsBadgeIcons.download(state: downloadState) }
        }
    }

    private var content: some View {
        // resolvedSwipeContentBackgroundColor (unused in Android body beyond
        // resolution; SwipeToSongBox receives only mediaItem + modifier)
        let _ = swipeContentBackgroundColor ?? OTTheme.background
        return OTItemsListItemText(
            title: song.song.title, subtitle: formattedSubtitle,
            isActive: isActive,
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                if let thumbnail {
                    thumbnail(song.song.thumbnailUrl, albumIndex, isSelected,
                              isActive, isPlaying, cropThumbnailToSquare)
                } else {
                    OTItemsDefaultThumbnail(
                        thumbnailUrl: song.song.thumbnailUrl,
                        size: OTTheme.listThumbnailSize,
                        cornerRadius: OTTheme.thumbnailCornerRadius,
                        albumIndex: albumIndex, isSelected: isSelected,
                        isActive: isActive, isPlaying: isPlaying)
                }
            },
            trailingContent: { trailingContent() })
    }

    var body: some View {
        if isSwipeable && swipeEnabled, let swipeBox {
            swipeBox(AnyView(content.frame(maxWidth: .infinity)))
        } else {
            content
        }
    }
}

// MARK: - SongGridItem (855-926)

struct OTItemsSongGridItem: View {
    var song: OTDBSong
    var metadata: OTItemMetadata? = nil
    var showLikedIcon: Bool = true
    var showInLibraryIcon: Bool = false
    var showDownloadIcon: Bool = true
    var downloadState: Int? = nil // LocalDownloadUtil state, metadata == nil
    var badges: (() -> AnyView)? = nil
    var isActive: Bool = false
    var isPlaying: Bool = false
    var fillMaxWidth: Bool = false
    var thumbnail: ((_ url: String?, _ isActive: Bool, _ isPlaying: Bool) -> AnyView)? = nil
    var overlayPlayButton: ((_ visible: Bool) -> AnyView)? = nil

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if showLikedIcon && metadata.isLiked { OTItemsBadgeIcons.favorite() }
            if showInLibraryIcon && metadata.isInLibrary { OTItemsBadgeIcons.library() }
            if showDownloadIcon { OTItemsBadgeIcons.download(state: metadata.downloadState) }
        } else {
            if showLikedIcon && song.song.liked { OTItemsBadgeIcons.favorite() }
            if showInLibraryIcon && song.song.inLibrary != nil { OTItemsBadgeIcons.library() }
            if showDownloadIcon { OTItemsBadgeIcons.download(state: downloadState) }
        }
    }

    var body: some View {
        OTItemsGridItem(fillMaxWidth: fillMaxWidth,
            title: {
                Text(song.song.title) // basicMarquee -> truncation
                    .font(.poppins(16, weight: .bold))
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            },
            subtitle: {
                Text(OTItemsTokens.joinByBullet([
                    song.artists.map(\.name).joined(separator: ", "),
                    OTItemsTokens.makeTimeString(seconds: song.song.duration),
                ]))
                .font(.poppins(14, weight: .regular))
                .foregroundStyle(OTItemsTokens.secondary)
                .lineLimit(2).truncationMode(.tail)
            },
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                ZStack {
                    if let thumbnail {
                        thumbnail(song.song.thumbnailUrl, isActive, isPlaying)
                    } else {
                        OTItemsDefaultThumbnail(
                            thumbnailUrl: song.song.thumbnailUrl,
                            size: OTTheme.gridThumbnailHeight,
                            cornerRadius: OTTheme.gridThumbnailCornerRadius,
                            isActive: isActive, isPlaying: isPlaying)
                    }
                    if !isActive {
                        if let overlayPlayButton {
                            overlayPlayButton(true)
                        } else {
                            OTItemsDefaultPlayButton(visible: true)
                        }
                    }
                }
            })
    }
}

// MARK: - ArtistListItem (928-963)

struct OTItemsArtistListItem: View {
    var artist: OTDBArtist
    var metadata: OTItemMetadata? = nil
    var badges: (() -> AnyView)? = nil
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if metadata.isLiked { OTItemsBadgeIcons.favorite() }
        } else if artist.artist.bookmarkedAt != nil {
            // favorite drawable, tint error, 18dp, end padding 2 (same as Icon.Favorite)
            OTItemsBadgeIcons.favorite()
        }
    }

    var body: some View {
        OTItemsListItemText(
            title: artist.artist.name,
            subtitle: OTItemsTokens.songCountText(artist.songCount),
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                ArtworkView(url: artist.artist.thumbnailUrl.flatMap(URL.init(string:)),
                            size: OTTheme.listThumbnailSize,
                            cornerRadius: OTTheme.listThumbnailSize / 2) // CircleShape
            },
            trailingContent: { trailingContent() })
    }
}

// MARK: - ArtistGridItem (965-994)

struct OTItemsArtistGridItem: View {
    var artist: OTDBArtist
    var metadata: OTItemMetadata? = nil
    var badges: (() -> AnyView)? = nil
    var fillMaxWidth: Bool = false

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if metadata.isLiked { OTItemsBadgeIcons.favorite() }
        } else if artist.artist.bookmarkedAt != nil {
            OTItemsBadgeIcons.favorite()
        }
    }

    var body: some View {
        OTItemsGridItemText(
            title: artist.artist.name,
            subtitle: OTItemsTokens.songCountText(artist.songCount),
            fillMaxWidth: fillMaxWidth,
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                // AsyncImage fillMaxSize + CircleShape + ContentScale.Crop
                ArtworkView(url: artist.artist.thumbnailUrl.flatMap(URL.init(string:)),
                            size: OTTheme.gridThumbnailHeight,
                            cornerRadius: OTTheme.gridThumbnailHeight / 2)
            })
    }
}

// MARK: - AlbumListItem (996-1066) / AlbumGridItem (1068-1161, crosses 1120)

/// Shared album download-state aggregation: LocalDatabase.albumSongs +
/// LocalDownloadUtil.downloads flows -> injected per-song states.
enum OTItemsAlbumDownload {
    static func aggregateState(songDownloadStates: [Int?]?) -> Int {
        // Download.STATE_STOPPED = 1, QUEUED 0, DOWNLOADING 2, COMPLETED 3
        guard let states = songDownloadStates, !states.isEmpty else { return 1 }
        if states.allSatisfy({ $0 == 3 }) { return 3 }
        if states.allSatisfy({ $0 == 0 || $0 == 2 || $0 == 3 }) { return 2 }
        return 1
    }
}

struct OTItemsAlbumListItem: View {
    var album: OTDBAlbum
    var metadata: OTItemMetadata? = nil
    var showLikedIcon: Bool = true
    /// Per-song download states for albumSongs(album.id); nil = no songs yet.
    var songDownloadStates: [Int?]? = nil
    var badges: (() -> AnyView)? = nil
    var isActive: Bool = false
    var isPlaying: Bool = false
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnail: ((_ url: String?, _ isActive: Bool, _ isPlaying: Bool) -> AnyView)? = nil

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if showLikedIcon && metadata.isLiked { OTItemsBadgeIcons.favorite() }
            if album.album.explicit { OTItemsBadgeIcons.explicit() }
            OTItemsBadgeIcons.download(state: metadata.downloadState)
        } else {
            if showLikedIcon && album.album.bookmarkedAt != nil {
                OTItemsBadgeIcons.favorite()
            }
            if album.album.explicit { OTItemsBadgeIcons.explicit() }
            OTItemsBadgeIcons.download(
                state: OTItemsAlbumDownload.aggregateState(
                    songDownloadStates: songDownloadStates))
        }
    }

    var body: some View {
        OTItemsListItemText(
            title: album.album.title,
            subtitle: OTItemsTokens.joinByBullet([
                album.artists.map(\.name).joined(separator: ", "),
                OTItemsTokens.songCountText(album.album.songCount),
                album.album.year.map { String($0) },
            ]),
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                if let thumbnail {
                    thumbnail(album.album.thumbnailUrl, isActive, isPlaying)
                } else {
                    OTItemsDefaultThumbnail(
                        thumbnailUrl: album.album.thumbnailUrl,
                        size: OTTheme.listThumbnailSize,
                        cornerRadius: OTTheme.thumbnailCornerRadius,
                        isActive: isActive, isPlaying: isPlaying)
                }
            },
            trailingContent: { trailingContent() })
    }
}

struct OTItemsAlbumGridItem: View {
    var album: OTDBAlbum
    var metadata: OTItemMetadata? = nil
    var songDownloadStates: [Int?]? = nil
    var badges: (() -> AnyView)? = nil
    var isActive: Bool = false
    var isPlaying: Bool = false
    var fillMaxWidth: Bool = false
    /// coroutineScope.launch { albumWithSongs -> playQueue(LocalAlbumRadio) };
    /// nil mirrors LocalPlayerConnection.current == null (thumbnail omitted).
    var onPlayAlbum: (() -> Void)? = nil
    var thumbnail: ((_ url: String?, _ isActive: Bool, _ isPlaying: Bool) -> AnyView)? = nil
    var playButton: ((_ visible: Bool, _ onClick: @escaping () -> Void) -> AnyView)? = nil

    @ViewBuilder private var defaultBadges: some View {
        if let metadata {
            if metadata.isLiked { OTItemsBadgeIcons.favorite() }
            if album.album.explicit { OTItemsBadgeIcons.explicit() }
            OTItemsBadgeIcons.download(state: metadata.downloadState)
        } else {
            if album.album.bookmarkedAt != nil { OTItemsBadgeIcons.favorite() }
            if album.album.explicit { OTItemsBadgeIcons.explicit() }
            OTItemsBadgeIcons.download(
                state: OTItemsAlbumDownload.aggregateState(
                    songDownloadStates: songDownloadStates))
        }
    }

    var body: some View {
        OTItemsGridItem(fillMaxWidth: fillMaxWidth,
            title: {
                Text(album.album.title) // basicMarquee -> truncation
                    .font(.poppins(16, weight: .bold))
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            },
            subtitle: {
                Text(album.artists.map(\.name).joined(separator: ", "))
                    .font(.poppins(14, weight: .regular))
                    .foregroundStyle(OTItemsTokens.secondary)
                    .lineLimit(2).truncationMode(.tail)
            },
            badges: { if let badges { badges() } else { defaultBadges } },
            thumbnailContent: {
                ZStack {
                    if let onPlayAlbum {
                        if let thumbnail {
                            thumbnail(album.album.thumbnailUrl, isActive, isPlaying)
                        } else {
                            OTItemsDefaultThumbnail(
                                thumbnailUrl: album.album.thumbnailUrl,
                                size: OTTheme.gridThumbnailHeight,
                                cornerRadius: OTTheme.gridThumbnailCornerRadius,
                                isActive: isActive, isPlaying: isPlaying)
                        }
                        if let playButton {
                            playButton(!isActive, onPlayAlbum)
                        } else {
                            OTItemsDefaultPlayButton(visible: !isActive,
                                                     onClick: onPlayAlbum)
                        }
                    }
                }
            })
    }
}

// MARK: - Items.kt part 2 (lines 1121-2240 of 2240)
//
// SKIPPED (crosses the 1121 boundary, covered by part 3a): AlbumGridItem
// (starts line 1069, ends line 1160); only its tail (1121-1160) is in range.
// Also defined in part 3a range: ActiveBoxAlpha (0.6, line 141), ListItem,
// GridItem. To stay compile-safe without depending on part 3a's exact
// signatures, faithful local scaffolds are used below with distinct names:
// OTItemsListItemScaffold / OTItemsGridItemScaffold (replicating ListItem lines 143-199 and
// GridItem lines 202-245) and OTItemsPlayingIndicator(Box) (replicating
// PlayingIndicator.kt). dp -> pt 1:1. Material3: bodyLarge 16, bodyMedium 14,
// bodySmall 12, titleMedium 16 medium, labelLarge 14 medium;
// colorScheme.secondary -> OTTheme.onSurfaceVariant, surface ->
// OTTheme.background, surfaceVariant -> OTTheme.surfaceContainerHigh,
// secondaryContainer -> OTTheme.primaryContainer, primary -> OTTheme.accent,
// onPrimary/onSecondary/onBackground -> white, error -> red. Modifier
// parameters are omitted (callers apply SwiftUI modifiers); basicMarquee ->
// single line + truncation (SwiftUI has no marquee); Coil AsyncImage ->
// SwiftUI AsyncImage; rememberPreference defaults become Bool parameters
// with the same defaults; LocalDatabase / LocalPlayerConnection /
// LocalDownloadUtil / Toast become closure parameters with defaults.

/// ActiveBoxAlpha = 0.6f (Items.kt line 141, part 3a range).
private let OTItemsActiveBoxAlpha: Double = 0.6

// MARK: Scaffolds for part-3a ListItem / GridItem / PlayingIndicator.kt

/// ListItem (title/subtitle/badges overload, lines 180-199) on top of the
/// inline ListItem (lines 143-178): min height ListItemHeight (64),
/// horizontal padding 8, active = secondaryContainer rounded 8, thumbnail
/// box padding 6, text column weight 1 + horizontal padding 6, title
/// bodyLarge bold 1 line, subtitle row = badges + bodySmall secondary text.
struct OTItemsListItemScaffold: View {
    var title: String
    var subtitle: String?
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnailContent: () -> AnyView
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }
    var isActive: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            thumbnailContent()
                .padding(6)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(alignment: .center, spacing: 0) {
                    badges()
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.poppins(12, weight: .regular)) // bodySmall
                            .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            trailingContent()
        }
        .frame(minHeight: OTTheme.listItemHeight)
        .padding(.horizontal, 8)
        .background(
            isActive ? OTTheme.primaryContainer : Color.clear, // secondaryContainer
            in: RoundedRectangle(cornerRadius: 8)
        )
    }
}

/// GridItem (lines 202-245): padding 12; width GridThumbnailHeight (128) *
/// thumbnailRatio unless fillMaxWidth; thumbnail box height 128 with
/// aspectRatio(thumbnailRatio) (BoxWithConstraints maxWidth is passed to
/// thumbnailContent); Spacer 6; title; Row(badges, subtitle).
struct OTItemsGridItemScaffold: View {
    var title: () -> AnyView
    var subtitle: () -> AnyView
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnailContent: (CGFloat) -> AnyView // BoxWithConstraintsScope.maxWidth
    var thumbnailRatio: CGFloat = 1
    var fillMaxWidth: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .aspectRatio(thumbnailRatio, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        thumbnailContent(geo.size.width)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
            Spacer().frame(height: 6)
            title()
            HStack(alignment: .center, spacing: 0) {
                badges()
                subtitle()
            }
        }
        .frame(
            width: fillMaxWidth ? nil : OTTheme.gridThumbnailHeight * thumbnailRatio,
            alignment: .leading
        )
        .frame(maxWidth: fillMaxWidth ? .infinity : nil, alignment: .leading)
        .padding(12)
    }
}

/// PlayingIndicator (PlayingIndicator.kt): 3 bars, width 4, spacing 6,
/// bottom-aligned, random heights (0.1...1.0) re-rolled continuously after
/// a 300ms delay. Canvas drawRoundRect -> rounded-rectangle bars.
struct OTItemsPlayingIndicator: View {
    var color: Color
    var bars: Int = 3
    var barWidth: CGFloat = 4
    var cornerRadius: CGFloat = OTTheme.thumbnailCornerRadius

    @State private var fractions: [CGFloat] = [0.1, 0.1, 0.1]

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<bars, id: \.self) { index in
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(color)
                        .frame(
                            width: barWidth,
                            height: geo.size.height * fraction(at: index)
                        )
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .frame(width: barWidth)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 300_000_000) // delay(300)
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.3)) {
                    fractions = (0..<bars).map { _ in
                        CGFloat.random(in: 0.1...1.0) // Random.nextFloat()*0.9+0.1
                    }
                }
                try? await Task.sleep(nanoseconds: 350_000_000) // animate + delay(50)
            }
        }
    }

    private func fraction(at index: Int) -> CGFloat {
        index < fractions.count ? fractions[index] : 0.1
    }
}

/// PlayingIndicatorBox (PlayingIndicator.kt): AnimatedVisibility(isActive,
/// fade tween 500) over a centered box; PlayingIndicator height 24 when
/// playWhenReady, else R.drawable.play icon tinted `color`.
struct OTItemsPlayingIndicatorBox: View {
    var isActive: Bool
    var playWhenReady: Bool
    var color: Color = .white
    var backgroundColor: Color = .clear
    var shape: AnyShape = AnyShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius))

    var body: some View {
        ZStack {
            if isActive {
                ZStack {
                    backgroundColor
                    if playWhenReady {
                        OTItemsPlayingIndicator(color: color)
                            .frame(height: 24)
                    } else {
                        Image(systemName: "play.fill") // R.drawable.play
                            .font(.system(size: 24))
                            .foregroundStyle(color)
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .animation(.easeInOut(duration: 0.5), value: isActive) // tween(500)
    }
}

/// Coil AsyncImage equivalent. contentScale Crop -> scaledToFill,
/// Fit -> scaledToFit; no placeholder (transparent while loading / nil URL).
struct OTItemsAsyncImage: View {
    var urlString: String?
    var crop: Bool

    var body: some View {
        AsyncImage(url: urlString.flatMap { URL(string: $0) }) { image in
            if crop {
                image.resizable().scaledToFill()
            } else {
                image.resizable().scaledToFit()
            }
        } placeholder: {
            Color.clear
        }
    }
}

// MARK: Playlist helpers (subtitle / placeholder icon, shared by the three
// playlist items below; Kotlin inlines this logic in each composable)

/// pluralStringResource(R.plurals.n_song, n, n): "%d song" / "%d songs".
/// autoPlaylist -> ""; songCount 0 + remoteSongCount -> remote count.
private func OTItemsPlaylistCountText(playlist: OTPlaylist, autoPlaylist: Bool) -> String {
    if autoPlaylist {
        return ""
    }
    let count: Int
    if playlist.songCount == 0, let remote = playlist.playlist.remoteSongCount {
        count = remote
    } else {
        count = playlist.songCount
    }
    return count == 1 ? "\(count) song" : "\(count) songs"
}

/// Placeholder painter by playlist name: liked -> favorite_border,
/// offline ("Downloaded") -> offline, cached_playlist ("Cached") -> cached,
/// else autoPlaylist -> trending_up, else queue_music. SF Symbols closest.
private func OTItemsPlaylistPlaceholderIconName(playlist: OTPlaylist, autoPlaylist: Bool) -> String {
    switch playlist.playlist.name {
    case "Liked": // R.string.liked
        return "heart" // R.drawable.favorite_border
    case "Downloaded": // R.string.offline
        return "arrow.down.circle" // R.drawable.offline
    case "Cached": // R.string.cached_playlist
        return "internaldrive" // R.drawable.cached
    default:
        return autoPlaylist
            ? "chart.line.uptrend.xyaxis" // R.drawable.trending_up
            : "music.note.list" // R.drawable.queue_music
    }
}

// MARK: - PlaylistListItem (lines 1162-1217)

struct OTPlaylistListItem: View {
    var playlist: OTPlaylist
    var autoPlaylist: Bool = false
    var metadata: OTItemMetadata? = nil
    /// Default badges: metadata.isLiked -> Icon.Favorite().
    var badges: (() -> AnyView)? = nil
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }

    var body: some View {
        OTItemsListItemScaffold(
            title: playlist.playlist.name,
            subtitle: OTItemsPlaylistCountText(playlist: playlist, autoPlaylist: autoPlaylist),
            badges: {
                if let badges {
                    return badges()
                }
                return AnyView(HStack(spacing: 0) {
                    if let metadata, metadata.isLiked {
                        OTItemsIcon.favorite()
                    }
                })
            },
            thumbnailContent: {
                AnyView(OTPlaylistThumbnail(
                    thumbnails: playlist.thumbnails,
                    size: OTTheme.listThumbnailSize,
                    placeHolder: {
                        AnyView(Image(systemName: OTItemsPlaylistPlaceholderIconName(
                            playlist: playlist, autoPlaylist: autoPlaylist))
                            .font(.system(size: OTTheme.listThumbnailSize / 2))
                            .frame(
                                width: OTTheme.listThumbnailSize / 2,
                                height: OTTheme.listThumbnailSize / 2
                            )
                            // LocalContentColor alpha 0.8
                            .foregroundStyle(Color.white.opacity(0.8)))
                    },
                    shape: AnyShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius))
                ))
            },
            trailingContent: trailingContent
        )
    }
}

// MARK: - OverlayPlaylistListItem (lines 1219-1338)

struct OTOverlayPlaylistListItem: View {
    var playlist: OTPlaylist
    var autoPlaylist: Bool = false
    /// Declared in Kotlin but never invoked in the body; kept for parity.
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }
    var onClick: (() -> Void)? = nil
    /// rememberPreference(DisableBlurKey, false)
    var disableBlur: Bool = false

    // showPreview is never set to true in the Kotlin body (dead dialog);
    // preserved as-is.
    @State private var showPreview = false

    private var backgroundUrl: String? {
        playlist.thumbnails.first // thumbnails.getOrNull(0)
    }

    var body: some View {
        // Card(containerColor = surface, RoundedCornerShape(12.dp), fillMaxWidth)
        ZStack {
            cardContent
        }
        .frame(maxWidth: .infinity)
        .background(OTTheme.background, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture { onClick?() }
        .alert("", isPresented: $showPreview) {
            Button("Close") { showPreview = false } // R.string.close_dialog
        } message: {
            // AlertDialog text: Box(fillMaxWidth, height 360) AsyncImage Crop.
            // SwiftUI alert cannot host a 360pt image; text-only adaptation.
            Text("")
        }
    }

    private var cardContent: some View {
        ZStack {
            if let backgroundUrl, !backgroundUrl.isEmpty { // !isNullOrBlank()
                OTItemsAsyncImage(urlString: backgroundUrl, crop: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .blur(radius: disableBlur ? 0 : 8)
                // Brush.verticalGradient(Transparent -> Black 0.45, startY 40f)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 40.0 / 120.0),
                        .init(color: Color.black.opacity(0.45), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                OTTheme.surfaceContainer
            }

            HStack(alignment: .center, spacing: 0) {
                OTPlaylistThumbnail(
                    thumbnails: playlist.thumbnails,
                    size: 72,
                    placeHolder: {
                        AnyView(Image(systemName: OTItemsPlaylistPlaceholderIconName(
                            playlist: playlist, autoPlaylist: autoPlaylist))
                            .font(.system(size: 36))
                            .frame(width: 36, height: 36)
                            // LocalContentColor alpha 0.9
                            .foregroundStyle(Color.white.opacity(0.9)))
                    },
                    shape: AnyShape(RoundedRectangle(cornerRadius: 8))
                )

                Spacer().frame(width: 12)

                VStack(alignment: .leading, spacing: 0) {
                    Text(playlist.playlist.name)
                        .font(.poppins(16, weight: .medium)) // titleMedium
                        .foregroundStyle(.white) // onSurface
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer().frame(height: 4)
                    Text(OTItemsPlaylistCountText(playlist: playlist, autoPlaylist: autoPlaylist))
                        .font(.poppins(14, weight: .regular)) // bodyMedium
                        .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(alignment: .top, spacing: 0) {
                    trailingContent()
                }
                .padding(.leading, 8)
            }
            .padding(12)
        }
        .frame(height: 120)
    }
}

// MARK: - PlaylistGridItem (lines 1340-1421)

struct OTPlaylistGridItem: View {
    var playlist: OTPlaylist
    var autoPlaylist: Bool = false
    var metadata: OTItemMetadata? = nil
    /// Default badges: metadata.isLiked -> Icon.Favorite().
    var badges: (() -> AnyView)? = nil
    var fillMaxWidth: Bool = false

    var body: some View {
        OTItemsGridItemScaffold(
            title: {
                AnyView(Text(playlist.playlist.name)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)) // basicMarquee
            },
            subtitle: {
                AnyView(Text(OTItemsPlaylistCountText(playlist: playlist, autoPlaylist: autoPlaylist))
                    .font(.poppins(14, weight: .regular)) // bodyMedium
                    .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                    .lineLimit(2)
                    .truncationMode(.tail))
            },
            badges: {
                if let badges {
                    return badges()
                }
                return AnyView(HStack(spacing: 0) {
                    if let metadata, metadata.isLiked {
                        OTItemsIcon.favorite()
                    }
                })
            },
            thumbnailContent: { width in
                AnyView(OTPlaylistThumbnail(
                    thumbnails: playlist.thumbnails,
                    size: width, // val width = maxWidth
                    placeHolder: {
                        AnyView(ZStack {
                            Image(systemName: OTItemsPlaylistPlaceholderIconName(
                                playlist: playlist, autoPlaylist: autoPlaylist))
                                .font(.system(size: width / 2))
                                .frame(width: width / 2, height: width / 2)
                                // LocalContentColor alpha 0.8
                                .foregroundStyle(Color.white.opacity(0.8))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity))
                    },
                    shape: AnyShape(RoundedRectangle(cornerRadius: OTTheme.gridThumbnailCornerRadius))
                ))
            },
            fillMaxWidth: fillMaxWidth
        )
    }
}

// MARK: - MediaMetadataListItem (lines 1423-1455)

struct OTMediaMetadataListItem: View {
    var mediaMetadata: OTDBMediaMetadata
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var shouldLoadImage: Bool = true
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }

    var body: some View {
        OTItemsListItemScaffold(
            title: mediaMetadata.title,
            // joinByBullet(artists.joinToString, makeTimeString(duration * 1000L))
            subtitle: OTUtilStringUtils.joinByBullet(
                mediaMetadata.artists.map(\.name).joined(separator: ", "),
                OTUtilStringUtils.makeTimeString(duration: Int64(mediaMetadata.duration) * 1000)
            ),
            thumbnailContent: {
                AnyView(OTItemThumbnail(
                    thumbnailUrl: mediaMetadata.thumbnailUrl,
                    isActive: isActive,
                    isPlaying: isPlaying,
                    shape: AnyShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius)),
                    albumIndex: nil,
                    isSelected: isSelected,
                    shouldLoadImage: shouldLoadImage
                )
                .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize))
            },
            trailingContent: trailingContent,
            isActive: isActive
        )
    }
}

// MARK: YouTube item badge state (LocalDatabase / LocalDownloadUtil lookups)

/// Result of the default-badges database lookups in YouTubeListItem /
/// YouTubeGridItem when metadata == nil: song.liked, album.bookmarkedAt,
/// song.inLibrary, downloads[item.id]?.state.
struct OTItemsDBBadgeState: Hashable {
    var songLiked: Bool = false
    var albumBookmarked: Bool = false
    var songInLibrary: Bool = false
    var downloadState: Int? = nil
}

/// Shared default-badges logic of YouTubeListItem / YouTubeGridItem.
private func OTItemsYouTubeBadges(
    item: YTItem,
    metadata: OTItemMetadata?,
    dbBadgeState: (YTItem) -> OTItemsDBBadgeState
) -> AnyView {
    let explicit: Bool
    let isSong: Bool
    let isAlbum: Bool
    switch item {
    case .song(let song):
        explicit = song.explicit
        isSong = true
        isAlbum = false
    case .album(let album):
        explicit = album.explicit
        isSong = false
        isAlbum = true
    case .artist, .playlist:
        explicit = false
        isSong = false
        isAlbum = false
    }
    let state = metadata == nil ? dbBadgeState(item) : OTItemsDBBadgeState()
    return AnyView(HStack(spacing: 0) {
        if let metadata {
            if metadata.isLiked { OTItemsIcon.favorite() }
            if explicit { OTItemsIcon.explicit() }
            if metadata.isInLibrary { OTItemsIcon.library() }
            if isSong { OTItemsIcon.download(state: metadata.downloadState) }
        } else {
            if (isSong && state.songLiked) || (isAlbum && state.albumBookmarked) {
                OTItemsIcon.favorite()
            }
            if explicit { OTItemsIcon.explicit() }
            if isSong && state.songInLibrary { OTItemsIcon.library() }
            if isSong { OTItemsIcon.download(state: state.downloadState) }
        }
    })
}

/// item.thumbnail (String?) from the Swift model's thumbnailURL.
private func OTItemsThumbnailUrlString(_ item: YTItem) -> String? {
    item.thumbnailURL?.absoluteString
}

/// item.id without the Swift enum's case prefix (database/download key).
private func OTItemsRawId(_ item: YTItem) -> String {
    switch item {
    case .song(let song): return song.id
    case .album(let album): return album.id
    case .artist(let artist): return artist.id
    case .playlist(let playlist): return playlist.id
    }
}

// MARK: - YouTubeListItem (lines 1457-1545)

struct OTYouTubeListItem: View {
    var item: YTItem
    var albumIndex: Int? = nil
    var viewCountText: String? = nil
    var metadata: OTItemMetadata? = nil
    var isSelected: Bool = false
    var isActive: Bool = false
    var isPlaying: Bool = false
    var isSwipeable: Bool = true
    var trailingContent: () -> AnyView = { AnyView(EmptyView()) }
    /// rememberPreference(SwipeToSongKey, false)
    var swipeEnabled: Bool = false
    /// rememberPreference(CropThumbnailToSquareKey, false)
    var cropThumbnailToSquare: Bool = false
    /// Default badges (metadata / database lookups) when nil.
    var badges: (() -> AnyView)? = nil
    /// LocalDatabase.song/album + LocalDownloadUtil.downloads lookups.
    var dbBadgeState: (YTItem) -> OTItemsDBBadgeState = { _ in OTItemsDBBadgeState() }
    /// SwipeToSongBox player actions + Toast (see OTSwipeToSongBox).
    var playNext: (SongItem) -> Void = { _ in }
    var addToQueue: (SongItem) -> Void = { _ in }
    var showToast: (String) -> Void = { _ in }

    /// remember(item, viewCountText) formattedSubtitle.
    private var formattedSubtitle: String? {
        switch item {
        case .song(let song):
            return OTUtilStringUtils.joinByBullet(
                song.artists.map(\.name).joined(separator: ", "),
                OTUtilStringUtils.makeTimeString(
                    duration: song.duration.map { Int64($0) * 1000 }),
                viewCountText
            )
        case .album(let album):
            return OTUtilStringUtils.joinByBullet(
                album.artists.map(\.name).joined(separator: ", "),
                album.year.map { String($0) }
            )
        case .artist:
            return nil
        case .playlist(let playlist):
            return OTUtilStringUtils.joinByBullet(playlist.author?.name, playlist.songCountText)
        }
    }

    private var isArtist: Bool {
        if case .artist = item { return true }
        return false
    }

    private var content: some View {
        OTItemsListItemScaffold(
            title: item.title,
            subtitle: formattedSubtitle,
            badges: {
                badges?() ?? OTItemsYouTubeBadges(
                    item: item, metadata: metadata, dbBadgeState: dbBadgeState)
            },
            thumbnailContent: {
                AnyView(OTItemThumbnail(
                    thumbnailUrl: OTItemsThumbnailUrlString(item),
                    isActive: isActive,
                    isPlaying: isPlaying,
                    shape: isArtist
                        ? AnyShape(Circle())
                        : AnyShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius)),
                    albumIndex: albumIndex,
                    isSelected: isSelected,
                    cropThumbnailToSquare: cropThumbnailToSquare
                )
                .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize))
            },
            trailingContent: trailingContent,
            isActive: isActive
        )
    }

    var body: some View {
        if case .song(let song) = item, isSwipeable, swipeEnabled {
            // item.copy(thumbnail = item.thumbnail.resize(1080, 1080)).toMediaItem()
            OTSwipeToSongBox(
                song: OTItemsSongWithResizedThumbnail(song, width: 1080, height: 1080),
                playNext: playNext,
                addToQueue: addToQueue,
                showToast: showToast
            ) {
                AnyView(content)
            }
            .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}

/// SongItem.copy(thumbnail = thumbnail.resize(w, h)).
private func OTItemsSongWithResizedThumbnail(_ song: SongItem, width: Int, height: Int) -> SongItem {
    var copy = song
    if let url = song.thumbnailURL {
        copy.thumbnailURL = URL(string: OTResizeThumbnail(url.absoluteString, width, height))
    }
    return copy
}

// MARK: - YouTubeGridItem (lines 1547-1655)

struct OTYouTubeGridItem: View {
    var item: YTItem
    var metadata: OTItemMetadata? = nil
    /// Default badges (metadata / database lookups) when nil.
    var badges: (() -> AnyView)? = nil
    /// thumbnailRatio default: SongItem 16/9, else 1.
    var thumbnailRatio: CGFloat? = nil
    var isActive: Bool = false
    var isPlaying: Bool = false
    var fillMaxWidth: Bool = false
    /// LocalDatabase.song/album + LocalDownloadUtil.downloads lookups.
    var dbBadgeState: (YTItem) -> OTItemsDBBadgeState = { _ in OTItemsDBBadgeState() }
    /// LocalPlayerConnection.current == null -> thumbnailContent returns
    /// early (empty thumbnail box).
    var hasPlayerConnection: Bool = true
    /// AlbumPlayButton onClick: database.albumWithSongs(id), falling back to
    /// YouTube.album(id) + insert, then playerConnection.playQueue(
    /// LocalAlbumRadio(albumWithSongs)) on the main dispatcher.
    var playAlbum: (String) async -> Void = { _ in }

    private var ratio: CGFloat {
        if let thumbnailRatio { return thumbnailRatio }
        if case .song = item { return 16.0 / 9.0 }
        return 1
    }

    private var isArtist: Bool {
        if case .artist = item { return true }
        return false
    }

    private var isSong: Bool {
        if case .song = item { return true }
        return false
    }

    private var isAlbum: Bool {
        if case .album = item { return true }
        return false
    }

    private var subtitle: String? {
        switch item {
        case .song(let song):
            return OTUtilStringUtils.joinByBullet(
                song.artists.map(\.name).joined(separator: ", "),
                OTUtilStringUtils.makeTimeString(
                    duration: song.duration.map { Int64($0) * 1000 })
            )
        case .album(let album):
            return OTUtilStringUtils.joinByBullet(
                album.artists.map(\.name).joined(separator: ", "),
                album.year.map { String($0) }
            )
        case .artist:
            return nil
        case .playlist(let playlist):
            return OTUtilStringUtils.joinByBullet(playlist.author?.name, playlist.songCountText)
        }
    }

    var body: some View {
        OTItemsGridItemScaffold(
            title: {
                AnyView(Text(item.title)
                    .font(.poppins(16, weight: .bold)) // bodyLarge + Bold
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(isArtist ? .center : .leading)
                    .frame(
                        maxWidth: .infinity,
                        alignment: isArtist ? .center : .leading
                    )) // basicMarquee + fillMaxWidth
            },
            subtitle: {
                AnyView(Group {
                    if let subtitle {
                        Text(subtitle)
                            .font(.poppins(14, weight: .regular)) // bodyMedium
                            .foregroundStyle(OTTheme.onSurfaceVariant) // secondary
                            .lineLimit(2)
                            .truncationMode(.tail)
                    }
                })
            },
            badges: {
                badges?() ?? OTItemsYouTubeBadges(
                    item: item, metadata: metadata, dbBadgeState: dbBadgeState)
            },
            thumbnailContent: { _ in
                AnyView(thumbnailContent)
            },
            thumbnailRatio: ratio,
            fillMaxWidth: fillMaxWidth
        )
    }

    @ViewBuilder
    private var thumbnailContent: some View {
        if hasPlayerConnection {
            ZStack {
                OTItemThumbnail(
                    thumbnailUrl: OTItemsThumbnailUrlString(item),
                    isActive: isActive,
                    isPlaying: isPlaying,
                    shape: isArtist
                        ? AnyShape(Circle())
                        : AnyShape(RoundedRectangle(cornerRadius: OTTheme.gridThumbnailCornerRadius)),
                    thumbnailRatio: ratio
                )
                if isSong && !isActive {
                    OTOverlayPlayButton(visible: true)
                }
                OTAlbumPlayButton(visible: isAlbum && !isActive) {
                    // coroutineScope?.launch(Dispatchers.IO)
                    Task { await playAlbum(OTItemsRawId(item)) }
                }
            }
        }
    }
}

// MARK: - LocalSongsGrid (lines 1657-1684)

struct OTLocalSongsGrid: View {
    var title: String
    var subtitle: String
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnailUrl: String?
    var isActive: Bool = false
    var isPlaying: Bool = false
    var fillMaxWidth: Bool = false

    var body: some View {
        OTItemsGridItemScaffold(
            title: { AnyView(OTItemsGridTitleText(title)) },
            subtitle: { AnyView(OTItemsGridSubtitleText(subtitle)) },
            badges: badges,
            thumbnailContent: { _ in
                AnyView(OTLocalThumbnail(
                    thumbnailUrl: thumbnailUrl,
                    isActive: isActive,
                    isPlaying: isPlaying,
                    shape: AnyShape(RoundedRectangle(cornerRadius: OTTheme.gridThumbnailCornerRadius)),
                    showCenterPlay: true,
                    playButtonVisible: false
                )
                .frame(maxWidth: fillMaxWidth ? .infinity : nil))
            },
            fillMaxWidth: fillMaxWidth
        )
    }
}

// MARK: - LocalArtistsGrid (lines 1686-1713)

struct OTLocalArtistsGrid: View {
    var title: String
    var subtitle: String
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnailUrl: String?
    var isActive: Bool = false // unused: Kotlin passes isActive = false
    var isPlaying: Bool = false // unused: Kotlin passes isPlaying = false
    var fillMaxWidth: Bool = false

    var body: some View {
        OTItemsGridItemScaffold(
            title: { AnyView(OTItemsGridTitleText(title)) },
            subtitle: { AnyView(OTItemsGridSubtitleText(subtitle)) },
            badges: badges,
            thumbnailContent: { _ in
                AnyView(OTLocalThumbnail(
                    thumbnailUrl: thumbnailUrl,
                    isActive: false,
                    isPlaying: false,
                    shape: AnyShape(Circle()),
                    showCenterPlay: false,
                    playButtonVisible: false
                )
                .frame(maxWidth: fillMaxWidth ? .infinity : nil))
            },
            fillMaxWidth: fillMaxWidth
        )
    }
}

// MARK: - LocalAlbumsGrid (lines 1715-1742)

struct OTLocalAlbumsGrid: View {
    var title: String
    var subtitle: String
    var badges: () -> AnyView = { AnyView(EmptyView()) }
    var thumbnailUrl: String?
    var isActive: Bool = false
    var isPlaying: Bool = false
    var fillMaxWidth: Bool = false

    var body: some View {
        OTItemsGridItemScaffold(
            title: { AnyView(OTItemsGridTitleText(title)) },
            subtitle: { AnyView(OTItemsGridSubtitleText(subtitle)) },
            badges: badges,
            thumbnailContent: { _ in
                AnyView(OTLocalThumbnail(
                    thumbnailUrl: thumbnailUrl,
                    isActive: isActive,
                    isPlaying: isPlaying,
                    shape: AnyShape(RoundedRectangle(cornerRadius: OTTheme.gridThumbnailCornerRadius)),
                    showCenterPlay: false,
                    playButtonVisible: true
                )
                .frame(maxWidth: fillMaxWidth ? .infinity : nil))
            },
            fillMaxWidth: fillMaxWidth
        )
    }
}

/// GridItem String title/subtitle overload rendering (used by Local*Grid):
/// title bodyLarge bold 1 line, subtitle bodyMedium secondary 2 lines.
private func OTItemsGridTitleText(_ title: String) -> some View {
    Text(title)
        .font(.poppins(16, weight: .bold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
}

private func OTItemsGridSubtitleText(_ subtitle: String) -> some View {
    Text(subtitle)
        .font(.poppins(14, weight: .regular))
        .foregroundStyle(OTTheme.onSurfaceVariant)
        .lineLimit(2)
        .truncationMode(.tail)
}

// MARK: - ItemThumbnail (lines 1744-1838)

struct OTItemThumbnail: View {
    var thumbnailUrl: String?
    var isActive: Bool
    var isPlaying: Bool
    var shape: AnyShape
    var albumIndex: Int? = nil
    var isSelected: Bool = false
    var shouldLoadImage: Bool = true
    /// @DrawableRes placeholderIconRes: declared in Kotlin, never used.
    var placeholderIconName: String? = nil
    var thumbnailRatio: CGFloat = 1
    /// rememberPreference(CropThumbnailToSquareKey, false)
    var cropThumbnailToSquare: Bool = false

    private var isYouTubeThumb: Bool {
        thumbnailUrl?.lowercased().contains("ytimg.com") == true
    }

    private var shouldApplySquareCrop: Bool {
        cropThumbnailToSquare && isYouTubeThumb && abs(thumbnailRatio - 1) < 0.001
    }

    var body: some View {
        ZStack {
            if albumIndex == nil {
                if shouldLoadImage {
                    // ImageRequest data = thumbnailUrl?.resize(544, 544)
                    OTItemsAsyncImage(
                        urlString: thumbnailUrl.map { OTResizeThumbnail($0, 544, 544) },
                        crop: shouldApplySquareCrop // Crop else Fit
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                } else {
                    OTTheme.surfaceContainerHigh // surfaceVariant
                }
            }

            if let albumIndex {
                // AnimatedVisibility(!isActive, fadeIn + expandIn(Center),
                // shrinkOut(Center) + fadeOut)
                if !isActive {
                    Text(String(albumIndex))
                        .font(.poppins(14, weight: .medium)) // labelLarge
                        .foregroundStyle(.white)
                        .transition(.opacity.combined(with: .scale))
                }
            }

            if isSelected {
                ZStack {
                    Color.black.opacity(0.5)
                    Image(systemName: "checkmark") // R.drawable.done
                        .font(.system(size: 24))
                        .foregroundStyle(.white)
                }
                .clipShape(shape)
                .zIndex(1)
            }

            OTItemsPlayingIndicatorBox(
                isActive: isActive,
                playWhenReady: isPlaying,
                color: albumIndex != nil ? .white : .white, // onBackground else White
                backgroundColor: albumIndex != nil
                    ? .clear
                    : Color.black.opacity(OTItemsActiveBoxAlpha),
                shape: shape
            )
        }
        .aspectRatio(thumbnailRatio, contentMode: .fit)
        .clipShape(shape)
        .animation(.easeInOut(duration: 0.3), value: isActive)
    }
}

// MARK: - LocalThumbnail (lines 1840-1951)

struct OTLocalThumbnail: View {
    var thumbnailUrl: String?
    var isActive: Bool
    var isPlaying: Bool
    var shape: AnyShape
    var showCenterPlay: Bool = false
    var playButtonVisible: Bool = false
    var thumbnailRatio: CGFloat = 1
    /// rememberPreference(CropThumbnailToSquareKey, false)
    var cropThumbnailToSquare: Bool = false

    private var isYouTubeThumb: Bool {
        thumbnailUrl?.lowercased().contains("ytimg.com") == true
    }

    private var shouldApplySquareCrop: Bool {
        cropThumbnailToSquare && isYouTubeThumb && abs(thumbnailRatio - 1) < 0.001
    }

    var body: some View {
        ZStack {
            // ImageRequest data = thumbnailUrl (no resize)
            OTItemsAsyncImage(urlString: thumbnailUrl, crop: shouldApplySquareCrop)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

            // AnimatedVisibility(isActive, fadeIn/fadeOut tween 500)
            if isActive {
                ZStack {
                    Color.black.opacity(0.4)
                    if isPlaying {
                        OTItemsPlayingIndicator(color: .white)
                            .frame(height: 24)
                    } else {
                        Image(systemName: "play.fill") // R.drawable.play
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                    }
                }
                .clipShape(shape)
                .transition(.opacity)
            }

            if showCenterPlay {
                // AnimatedVisibility(!(isActive && isPlaying), align Center,
                // padding 8): 36dp circle, Black alpha 0.6, play icon.
                if !(isActive && isPlaying) {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.6))
                        Image(systemName: "play.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 36, height: 36)
                    .padding(8)
                    .transition(.opacity)
                }
            }

            if playButtonVisible {
                // AnimatedVisibility(true, align BottomEnd, padding 8):
                // 36dp circle, Black alpha ActiveBoxAlpha, play icon.
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        ZStack {
                            Circle().fill(Color.black.opacity(OTItemsActiveBoxAlpha))
                            Image(systemName: "play.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 36, height: 36)
                    }
                }
                .padding(8)
                .transition(.opacity)
            }
        }
        .aspectRatio(thumbnailRatio, contentMode: .fit)
        .clipShape(shape)
        .animation(.easeInOut(duration: 0.5), value: isActive)
        .animation(.easeInOut(duration: 0.3), value: isPlaying)
    }
}

// MARK: - PlaylistThumbnail (lines 1953-2022)

struct OTPlaylistThumbnail: View {
    var thumbnails: [String]
    var size: CGFloat
    var placeHolder: () -> AnyView
    var shape: AnyShape

    var body: some View {
        Group {
            switch thumbnails.count {
            case 0:
                ZStack {
                    OTTheme.surfaceContainer
                    placeHolder()
                }
                .frame(width: size, height: size)
                .clipShape(shape)
            case 1:
                // resize(sizePx * 1.5) with sizePx = size in px; pt used 1:1.
                OTItemsAsyncImage(
                    urlString: OTResizeThumbnail(
                        thumbnails[0], Int(size * 1.5), Int(size * 1.5)),
                    crop: true
                )
                .frame(width: size, height: size)
                .clipped()
                .clipShape(shape)
            default:
                // 2x2 collage: TopStart, TopEnd, BottomStart, BottomEnd,
                // each size/2, resize(halfPx * 1.5), ContentScale.Crop.
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        collageCell(index: 0)
                        collageCell(index: 1)
                    }
                    HStack(spacing: 0) {
                        collageCell(index: 2)
                        collageCell(index: 3)
                    }
                }
                .frame(width: size, height: size)
                .clipShape(shape)
            }
        }
    }

    private func collageCell(index: Int) -> some View {
        let half = size / 2
        let url = index < thumbnails.count ? thumbnails[index] : nil
        return OTItemsAsyncImage(
            urlString: url.map { OTResizeThumbnail($0, Int(half * 1.5), Int(half * 1.5)) },
            crop: true
        )
        .frame(width: half, height: half)
        .clipped()
    }
}

// MARK: - OverlayPlayButton (lines 2024-2050, BoxScope)

struct OTOverlayPlayButton: View {
    var visible: Bool

    var body: some View {
        ZStack {
            if visible {
                ZStack {
                    Circle().fill(Color.black.opacity(OTItemsActiveBoxAlpha))
                    Image(systemName: "play.fill") // R.drawable.play, size 20
                        .font(.system(size: 20))
                        .frame(width: 20, height: 20)
                        .foregroundStyle(.white)
                }
                .frame(width: 36, height: 36)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(.easeInOut(duration: 0.3), value: visible) // fadeIn/fadeOut
    }
}

// MARK: - AlbumPlayButton (lines 2052-2080, BoxScope)

struct OTAlbumPlayButton: View {
    var visible: Bool
    var onClick: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if visible {
                Button(action: onClick) {
                    ZStack {
                        Circle().fill(Color.black.opacity(OTItemsActiveBoxAlpha))
                        Image(systemName: "play.fill") // R.drawable.play
                            .font(.system(size: 24))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .padding(8)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .animation(.easeInOut(duration: 0.3), value: visible) // fadeIn/fadeOut
    }
}

// MARK: - SwipeToSongBox (lines 2082-2167)

struct OTSwipeToSongBox: View {
    /// MediaItem; Swift model equivalent is SongItem (thumbnail already
    /// resized by the caller, as in YouTubeListItem).
    var song: SongItem
    /// player?.playNext(listOf(mediaItem))
    var playNext: (SongItem) -> Void = { _ in }
    /// player?.addToQueue(listOf(mediaItem))
    var addToQueue: (SongItem) -> Void = { _ in }
    /// Toast.makeText(ctx, resId, LENGTH_SHORT).show()
    var showToast: (String) -> Void = { _ in }
    var content: () -> AnyView

    @State private var offset: CGFloat = 0
    private let threshold: CGFloat = 300

    var body: some View {
        ZStack {
            if offset != 0 {
                swipeBackground
            }
            content()
                .frame(maxWidth: .infinity)
                .background(OTTheme.background) // surface
                .offset(x: offset)
        }
        .frame(maxWidth: .infinity)
        .gesture(
            DragGesture(minimumDistance: 10) // draggable(Horizontal)
                .onChanged { value in
                    // offset = (offset + delta).coerceIn(-threshold, threshold)
                    offset = min(max(value.translation.width, -threshold), threshold)
                }
                .onEnded { _ in
                    // onDragStopped
                    if offset >= threshold {
                        playNext(song)
                        showToast("Play next") // R.string.play_next
                        OTItemsResetSwipeOffset($offset)
                    } else if offset <= -threshold {
                        addToQueue(song)
                        showToast("Add to queue") // R.string.add_to_queue
                        OTItemsResetSwipeOffset($offset)
                    } else {
                        OTItemsResetSwipeOffset($offset)
                    }
                }
        )
    }

    private var swipeBackground: some View {
        // Quadruple(iconRes, bg, tint, align) by swipe direction.
        let visual: OTQuadruple<String, Color, Color, Alignment> = offset > 0
            ? OTQuadruple(
                first: "play.square.stack.fill", // R.drawable.playlist_play
                second: OTTheme.primaryContainer, // secondary
                third: .white, // onSecondary
                fourth: .leading // CenterStart
            )
            : OTQuadruple(
                first: "music.note.list", // R.drawable.queue_music
                second: OTTheme.accent, // primary
                third: .white, // onPrimary
                fourth: .trailing // CenterEnd
            )
        return ZStack(alignment: visual.fourth) {
            visual.second
            Image(systemName: visual.first)
                .font(.system(size: 30))
                .frame(width: 30, height: 30)
                .foregroundStyle(visual.third)
                .opacity(0.9)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 60)
    }
}

/// Helper to animate reset of swipe offset (lines 2169-2177):
/// animate(offset -> 0, tween(300)).
private func OTItemsResetSwipeOffset(_ offset: Binding<CGFloat>) {
    withAnimation(.easeInOut(duration: 0.3)) {
        offset.wrappedValue = 0
    }
}

// MARK: - Quadruple (lines 2180-2186, data holder for swipe visuals)

struct OTQuadruple<A, B, C, D> {
    var first: A
    var second: B
    var third: C
    var fourth: D
}

// MARK: - Icon (lines 2188-2240, private object)

enum OTItemsIcon {
    /// R.drawable.favorite, tint error, size 18, padding end 2.
    static func favorite() -> some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 18))
            .frame(width: 18, height: 18)
            .foregroundStyle(.red) // colorScheme.error
            .padding(.trailing, 2)
    }

    /// R.drawable.library_add_check, size 18, padding end 2.
    static func library() -> some View {
        Image(systemName: "books.vertical.fill")
            .font(.system(size: 18))
            .frame(width: 18, height: 18)
            .foregroundStyle(.white)
            .padding(.trailing, 2)
    }

    /// Download state icon: STATE_COMPLETED -> R.drawable.offline;
    /// STATE_QUEUED / STATE_DOWNLOADING -> CircularProgressIndicator
    /// (strokeWidth 2, size 16, padding end 2); else no icon.
    @ViewBuilder
    static func download(state: Int?) -> some View {
        switch state.flatMap({ OTDownloadState(rawValue: $0) }) {
        case .completed:
            Image(systemName: "arrow.down.circle.fill") // R.drawable.offline
                .font(.system(size: 18))
                .frame(width: 18, height: 18)
                .foregroundStyle(.white)
                .padding(.trailing, 2)
        case .queued, .downloading:
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.small) // strokeWidth 2 approximation
                .frame(width: 16, height: 16)
                .padding(.trailing, 2)
        default:
            EmptyView()
        }
    }

    /// R.drawable.explicit, size 18, padding end 2.
    static func explicit() -> some View {
        Image(systemName: "e.square.fill")
            .font(.system(size: 18))
            .frame(width: 18, height: 18)
            .foregroundStyle(.white)
            .padding(.trailing, 2)
    }
}
