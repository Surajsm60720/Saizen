import AppKit
import SwiftUI

@MainActor
@Observable
final class Appearance {
    static let colors = [("Gold", "e8c478"), ("Sky", "7eb8ff"), ("Azure", "3b82f6"), ("Indigo", "818cf8"),
                         ("Teal", "2dd4bf"), ("Mint", "4ade80"), ("Violet", "c084fc"), ("Rose", "fb7185")]
    private let defaults = UserDefaults.standard
    var hue = 41.0 { didSet { save() } }
    var saturation = 71.0 { didSet { save() } }
    var brightness = 69.0 { didSet { save() } }
    var contrast = 50.0 { didSet { save() } }
    var glass = 55.0 { didSet { save() } }
    var frosted = true { didSet { save() } }

    init() {
        guard let values = defaults.array(forKey: "appearance") as? [Double], values.count == 6 else { return }
        hue = values[0]
        saturation = values[1]
        brightness = values[2]
        contrast = values[3]
        glass = values[4]
        frosted = values[5] > 0
    }

    private func save() {
        defaults.set([hue, saturation, brightness, contrast, glass, frosted ? 1 : 0], forKey: "appearance")
    }

    func reset() {
        hue = 41
        saturation = 71
        brightness = 69
        contrast = 50
        glass = 55
        frosted = true
    }

    static func color(_ hex: String) -> NSColor {
        let rgb = Int(hex, radix: 16) ?? 0
        return NSColor(srgbRed: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
                       blue: Double(rgb & 255) / 255, alpha: 1)
    }

    func choose(_ hex: String) {
        choose(Self.color(hex))
    }

    func choose(_ color: NSColor) {
        guard let rgb = color.usingColorSpace(.sRGB) else { return }
        let maxValue = max(rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        let minValue = min(rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        let lightness = (maxValue + minValue) / 2
        hue = rgb.hueComponent * 360
        brightness = lightness * 100
        saturation = maxValue == minValue ? 0 : (maxValue - minValue) / (1 - abs(2 * lightness - 1)) * 100
        contrast = 50
    }

    private var rgb: NSColor {
        let factor = (contrast - 50) / 50
        let s = min(1, max(0, saturation / 100 + factor * 0.12))
        let l = min(0.92, max(0.12, brightness / 100 + factor * 0.1))
        let v = l + s * min(l, 1 - l)
        return NSColor(hue: hue / 360, saturation: 2 * (1 - l / v), brightness: v, alpha: 1)
            .usingColorSpace(.sRGB) ?? .white
    }

    var accent: Color { Color(nsColor: rgb) }
    var foreground: Color {
        let color = rgb
        return color.redComponent * 0.3 + color.greenComponent * 0.59 + color.blueComponent * 0.11 > 0.56 ? .black : .white
    }
}

struct GlassChrome: ViewModifier {
    var radius: CGFloat = 24
    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let opacity = reduceTransparency ? 1 : 0.94 - appearance.glass * 0.0088
        if appearance.frosted && !reduceTransparency {
            content.glassEffect(.regular.tint(.black.opacity(opacity * 0.6)).interactive(),
                                in: RoundedRectangle(cornerRadius: radius))
        } else {
            content.background(Color.cinema.opacity(opacity), in: RoundedRectangle(cornerRadius: radius))
                .overlay { RoundedRectangle(cornerRadius: radius).stroke(.white.opacity(0.15)) }
        }
    }
}

struct Preferences: View {
    @Bindable var library: Library
    private var selection: Pane { library.preferencesPane }
    @State private var confirmAdult = false
    @AppStorage("watchedPercent") private var threshold = 90.0
    @AppStorage("autoSkip") private var autoSkip = false
    @AppStorage("autoplayNext") private var autoplay = false
    @AppStorage("continueWatching") private var showHistory = true
    @AppStorage("gestureSeek") private var gesture = true
    @AppStorage("doubleSeek") private var doubleSeek = 10
    @AppStorage("tripleSeek") private var tripleSeek = 30
    @AppStorage("lowData") private var lowData = false
    @AppStorage("bufferAhead") private var bufferAhead = false

    enum Pane: String, CaseIterable {
        case playback = "Playback", appearance = "Appearance", accounts = "Accounts", sync = "Device sync"
        case privacy = "Privacy", about = "Changelog"
        var icon: String {
            switch self {
            case .playback: "play.circle"
            case .appearance: "paintpalette"
            case .accounts: "person.crop.circle"
            case .sync: "arrow.triangle.2.circlepath"
            case .privacy: "hand.raised"
            case .about: "clock.arrow.circlepath"
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let narrow = proxy.size.width < 900
            HStack(alignment: .top, spacing: narrow ? 20 : 32) {
                sidebar.frame(width: narrow ? 186 : 220)
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(selection.rawValue).font(.ui(28, .bold)).accessibilityAddTraits(.isHeader)
                        switch selection {
                        case .playback: playback
                        case .appearance: AppearanceSettings(appearance: library.appearance, sample: library.trending.first)
                        case .accounts: AccountSettings(library: library)
                        case .sync: historySync
                        case .privacy: privacy
                        case .about: Changes()
                        }
                    }
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.automatic)
            }
            .padding(.horizontal, narrow ? 20 : Metrics.margin).padding(.top, 96)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.cinema)
        .alert("Enable Adult Mode?", isPresented: $confirmAdult) {
            Button("I’m 18 or older") { library.adultMode = true }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Adult sources appear in a separate tab. Watch history stays private.") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Settings").font(.ui(13, .semibold)).foregroundStyle(Color.text2).padding(.horizontal, 12)
            VStack(spacing: 2) {
                ForEach(Pane.allCases, id: \.self) { pane in
                    Button { library.preferencesPane = pane } label: {
                        Label(pane.rawValue, systemImage: pane.icon)
                            .font(.ui(14, pane == selection ? .semibold : .regular))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).frame(height: 34)
                            .background(pane == selection ? Color.white.opacity(0.1) : .clear,
                                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(pane == selection ? .isSelected : [])
                }
            }
            VStack(spacing: 2) {
                ForEach([Section.downloads, .modules], id: \.self) { section in
                    Button { library.navigate(section) } label: {
                        HStack {
                            Label(section.rawValue, systemImage: section.icon).font(.ui(14))
                            Spacer()
                            Chevron()
                        }
                        .padding(.horizontal, 12).frame(height: 34).contentShape(Rectangle())
                    }
                    .accessibilityLabel(section.rawValue)
                }
            }
        }
        .buttonStyle(PressFeedback())
        .padding(.vertical, 14).padding(.horizontal, 6)
        .background(Color.cell, in: RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
    }

    private var playback: some View {
        VStack(alignment: .leading, spacing: 22) {
            GroupedSection(header: "Episodes") {
                ToggleRow(title: "Skip openings and endings", isOn: $autoSkip)
                ToggleRow(title: "Autoplay next episode", detail: "Starts after a 5-second countdown.", isOn: $autoplay)
            }
            GroupedSection(header: "Controls", footer: gesture ? nil : "Turn on gesture seek to change the seek steps.") {
                ToggleRow(title: "Gesture seek", isOn: $gesture)
                GroupedRow(title: "Double-click seek") {
                    Stepper("\(doubleSeek)s", value: $doubleSeek, in: 5...30, step: 5).disabled(!gesture).monospacedDigit()
                }
                GroupedRow(title: "Triple-click seek") {
                    Stepper(tripleSeek == 0 ? "Off" : "\(tripleSeek)s", value: $tripleSeek, in: 0...90, step: 10)
                        .disabled(!gesture).monospacedDigit()
                }
            }
            GroupedSection(header: "Streaming") {
                ToggleRow(title: "Low data mode", detail: "Prefers adaptive and lower-quality sources.", isOn: $lowData)
                ToggleRow(title: "Buffer ahead", isOn: $bufferAhead)
                GroupedRow(title: "Default quality") {
                    QualityPicker(downloads: library.downloads).labelsHidden().fixedSize()
                }
            }
            GroupedSection(header: "Watch history") {
                ToggleRow(title: "Continue Watching on Home", isOn: $showHistory)
                GroupedRow(title: "Mark watched at") {
                    Slider(value: $threshold, in: 70...100, step: 1).frame(maxWidth: 220).accessibilityLabel("Mark watched at")
                    Text("\(Int(threshold))%").monospacedDigit().foregroundStyle(Color.text2).frame(width: 40, alignment: .trailing)
                }
            }
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 22) {
            GroupedSection(footer: "Pauses history and list updates. Session progress clears when you leave Incognito.") {
                ToggleRow(title: "Incognito", isOn: $library.incognito)
            }
            GroupedSection(footer: "Shows a separate tab for adult sources. Only turn this on if you’re 18 or older.") {
                ToggleRow(title: "Adult Mode", isOn: Binding(
                    get: { library.adultMode }, set: { if $0 { confirmAdult = true } else { library.adultMode = false } }
                ))
                if library.adultMode {
                    Button { library.navigate(.adultModules) } label: {
                        GroupedRow(title: "Manage adult modules") { Chevron() }.contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                }
            }
        }
    }

    private var historySync: some View {
        let paused = library.incognito || library.adultMode
        return VStack(alignment: .leading, spacing: 22) {
            GroupedSection(header: "Watch history",
                           footer: "Choose the same iCloud Drive folder on your Mac and iPhone. Saizen saves episode numbers and playback positions there.") {
                GroupedRow(title: library.history.connected ? "Folder connected" : "No folder chosen",
                           symbol: library.history.connected ? "checkmark.circle.fill" : "folder",
                           detail: paused ? (library.history.connected ? "Paused in private browsing" : "Turn off Incognito and Adult Mode to sync.")
                                          : library.history.status.isEmpty ? nil : library.history.status) {
                    if library.history.syncing { ProgressView().controlSize(.small) }
                }
                if library.history.connected {
                    Button { library.history.sync() } label: {
                        GroupedRow(title: "Sync now", symbol: "arrow.triangle.2.circlepath").contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .accessibilityLabel("Sync now")
                    Button { library.history.disconnect() } label: {
                        GroupedRow(title: "Disconnect folder", symbol: "xmark.circle").foregroundStyle(.red).contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .accessibilityLabel("Disconnect folder")
                } else {
                    Button {
                        let picker = NSOpenPanel()
                        picker.canChooseFiles = false
                        picker.canChooseDirectories = true
                        picker.canCreateDirectories = true
                        if picker.runModal() == .OK, let url = picker.url { library.history.connect(url) }
                    } label: {
                        GroupedRow(title: "Choose folder", symbol: "folder.badge.plus") { Chevron() }.contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedback())
                    .accessibilityLabel("Choose folder")
                }
            }
            .disabled(paused || library.history.syncing)
        }
    }
}

struct AppearanceSettings: View {
    @Bindable var appearance: Appearance
    let sample: Anime?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            let image = sample?.bannerImage ?? sample?.coverImage.large
            Group {
                if let image { Artwork(url: image) } else { Color.cell }
            }
            .frame(height: 120)
            .overlay(alignment: .bottomLeading) {
                Label(sample?.name ?? "Watch", systemImage: "play.fill").lineLimit(1)
                    .font(.ui(14, .semibold))
                    .padding(.horizontal, 16).frame(height: 34)
                    .foregroundStyle(appearance.foreground)
                    .background(appearance.accent, in: Capsule())
                    .padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: Metrics.groupRadius, style: .continuous))
            .accessibilityHidden(true)
            GroupedSection(header: "Accent", footer: "Used for the main action and selection.") {
                GroupedRow(title: "Preset") {
                    HStack(spacing: 7) {
                        ForEach(Appearance.colors, id: \.0) { name, hex in
                            Button { appearance.choose(hex) } label: {
                                Circle().fill(Color(nsColor: Appearance.color(hex))).frame(width: 22, height: 22)
                            }.buttonStyle(PressFeedback()).help(name).accessibilityLabel(name)
                        }
                        ColorPicker("Custom accent", selection: Binding(get: { appearance.accent },
                                    set: { appearance.choose(NSColor($0)) }), supportsOpacity: false)
                            .labelsHidden().help("Custom accent")
                    }
                }
                slider("Hue", $appearance.hue, max: 360)
                slider("Saturation", $appearance.saturation)
                slider("Brightness", $appearance.brightness)
                slider("Contrast", $appearance.contrast)
            }
            GroupedSection(header: "Navigation bar") {
                slider("Transparency", $appearance.glass)
                ToggleRow(title: "Liquid Glass", isOn: $appearance.frosted)
            }
            Button("Reset appearance") { appearance.reset() }.buttonStyle(.bordered)
        }
    }

    private func slider(_ label: String, _ value: Binding<Double>, max: Double = 100) -> some View {
        GrooveSlider(label: label, value: value, range: 0...max, step: 1, unit: max == 360 ? "°" : "%")
    }
}

/// Tracks discrete slider groove crossings and emits native Force Touch trackpad haptics.
struct SliderGrooveHaptics {
    let step: Double
    let minInterval: TimeInterval
    private(set) var lastGroove: Int?
    private(set) var lastFiredAt: TimeInterval = -.infinity

    init(step: Double = 1, minInterval: TimeInterval = 0.015) {
        self.step = max(step, .leastNonzeroMagnitude)
        self.minInterval = minInterval
    }

    func groove(for value: Double) -> Int {
        Int((value / step).rounded())
    }

    mutating func sync(to value: Double) {
        lastGroove = groove(for: value)
    }

    mutating func pattern(
        for value: Double,
        in range: ClosedRange<Double>,
        isEditing: Bool,
        now: TimeInterval
    ) -> NSHapticFeedbackManager.FeedbackPattern? {
        let current = groove(for: value)
        defer { lastGroove = current }
        guard isEditing else { return nil }
        guard let previous = lastGroove, previous != current else { return nil }
        let minGroove = groove(for: range.lowerBound)
        let maxGroove = groove(for: range.upperBound)
        let isBoundary = current == minGroove || current == maxGroove
        guard isBoundary || (now - lastFiredAt) >= minInterval else { return nil }
        lastFiredAt = now
        return isBoundary ? .levelChange : .alignment
    }
}

private struct GrooveSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String
    @State private var isEditing = false
    @State private var haptics: SliderGrooveHaptics

    init(label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double = 1, unit: String) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
        var initial = SliderGrooveHaptics(step: step)
        initial.sync(to: value.wrappedValue)
        self._haptics = State(initialValue: initial)
    }

    var body: some View {
        GroupedRow(title: label) {
            Slider(value: $value, in: range, step: step) { editing in
                if editing { haptics.sync(to: value) }
                isEditing = editing
            }
            .frame(maxWidth: 260)
            .accessibilityLabel(label)
            .onChange(of: value) { _, next in
                if let pattern = haptics.pattern(
                    for: next,
                    in: range,
                    isEditing: isEditing,
                    now: ProcessInfo.processInfo.systemUptime
                ) {
                    NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
                }
            }
            Text("\(Int(value.rounded()))\(unit)").monospacedDigit()
                .foregroundStyle(Color.text2).frame(width: 44, alignment: .trailing)
        }
    }
}

struct Changes: View {
    struct Release: Decodable {
        let version: String
        let title: String
        let date: String
        let highlights: [String]
    }
    private var releases: [Release] {
        guard let url = Bundle.main.url(forResource: "Changelog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Release].self, from: data)) ?? []
    }

    var body: some View {
        if releases.isEmpty {
            EmptyState(symbol: "doc.text", title: "No release notes")
        }
        ForEach(releases, id: \.version) { entry in
            GroupedSection(header: "\(entry.version) · \(entry.date)") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.title).font(.ui(15, .semibold))
                    ForEach(entry.highlights, id: \.self) { line in
                        Text(line).foregroundStyle(Color.text2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.ui(14))
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
