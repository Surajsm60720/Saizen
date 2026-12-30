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
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings").font(.heading(25)).padding(.bottom, 16)
                ForEach(Pane.allCases, id: \.self) { pane in
                    Button { library.preferencesPane = pane } label: {
                        Label(pane.rawValue, systemImage: pane.icon)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14).frame(height: 36)
                            .foregroundStyle(pane == selection ? library.appearance.accent : .white)
                            .background(pane == selection ? Color.white.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                Divider().padding(.vertical, 6)
                ForEach([Section.downloads, .modules], id: \.self) { section in
                    Button { library.navigate(section) } label: {
                        HStack {
                            Label(section.rawValue, systemImage: section.icon)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(.horizontal, 14).frame(height: 36)
                    }
                }
            }
            .buttonStyle(PressFeedback())
            .frame(width: 195)
            .padding(12)
            .modifier(GlassChrome(radius: 22))
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(selection.rawValue).font(.heading(24))
                    switch selection {
                    case .playback: playback
                    case .appearance: AppearanceSettings(appearance: library.appearance, sample: library.trending.first)
                    case .accounts: AccountSettings(library: library)
                    case .sync: historySync
                    case .privacy:
                        Toggle("Incognito", isOn: $library.incognito).toggleStyle(.switch)
                        Text("Pause history and list updates. Session progress clears when you leave Incognito.")
                            .foregroundStyle(.secondary)
                        Divider()
                        Toggle("Adult Mode", isOn: Binding(
                            get: { library.adultMode }, set: { if $0 { confirmAdult = true } else { library.adultMode = false } }
                        )).toggleStyle(.switch)
                        Text("Show a separate tab for adult sources. Only enable this if you’re 18 or older.")
                            .foregroundStyle(.secondary)
                        if library.adultMode {
                            Button("Manage adult modules") { library.navigate(.adultModules) }
                        }
                    case .about: Changes()
                    }
                }
                .frame(maxWidth: 690, alignment: .leading)
                .padding(.bottom, 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 32).padding(.top, 104)
        .background {
            ZStack(alignment: .top) {
                Color.cinema
                if let featured = library.trending.first {
                    Backdrop(anime: featured).frame(height: 420).blur(radius: 28).opacity(0.38)
                } else {
                    RadialGradient(colors: [library.appearance.accent.opacity(0.15), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 540)
                }
            }.ignoresSafeArea()
        }
        .alert("Enable Adult Mode?", isPresented: $confirmAdult) {
            Button("I’m 18 or older") { library.adultMode = true }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Adult sources appear in a separate tab. Watch history stays private.") }
    }

    private var playback: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Episodes", systemImage: "play.circle").font(.bodyText(18).bold()).foregroundStyle(library.appearance.accent)
            option("Auto-skip openings and endings", $autoSkip)
            option("Autoplay next episode after 5 seconds", $autoplay)
            Divider()
            Label("Controls", systemImage: "hand.tap").font(.bodyText(18).bold()).foregroundStyle(library.appearance.accent)
            option("Gesture seek", $gesture)
            HStack {
                Text("Double-click seek")
                Spacer()
                Stepper("\(doubleSeek)s", value: $doubleSeek, in: 5...30, step: 5).disabled(!gesture)
            }
            HStack {
                Text("Triple-click seek")
                Spacer()
                Stepper(tripleSeek == 0 ? "Off" : "\(tripleSeek)s", value: $tripleSeek, in: 0...90, step: 10)
                    .disabled(!gesture)
            }
            Divider()
            Label("Streaming", systemImage: "wifi").font(.bodyText(18).bold()).foregroundStyle(library.appearance.accent)
            option("Low data", $lowData)
            option("Buffer ahead", $bufferAhead)
            HStack {
                Text("Default quality")
                Spacer()
                QualityPicker(downloads: library.downloads).labelsHidden()
            }
            Divider()
            Label("Progress", systemImage: "clock.arrow.circlepath").font(.bodyText(18).bold()).foregroundStyle(library.appearance.accent)
            option("Continue Watching on Home", $showHistory)
            HStack(spacing: 18) {
                Text("Mark watched at")
                Slider(value: $threshold, in: 70...100, step: 1).accessibilityLabel("Mark watched at")
                Text("\(Int(threshold))%").monospacedDigit().frame(width: 50, alignment: .trailing)
            }
        }
        .toggleStyle(.switch)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
    }

    private func option(_ title: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: binding).labelsHidden()
        }
    }

    private var historySync: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Watch history").font(.bodyText(19).bold())
            Text("Choose the same iCloud Drive folder on your Mac and iPhone. Saizen saves episode numbers and playback positions there.")
                .foregroundStyle(.secondary)
            if library.incognito || library.adultMode { Text("Turn off Incognito and Adult Mode to sync.") }
            if library.history.connected {
                Text(library.incognito || library.adultMode ? "Paused in private browsing" : library.history.status)
                HStack {
                    Button("Sync now") { library.history.sync() }
                    Button("Disconnect folder") { library.history.disconnect() }
                }
            } else {
                Button("Choose folder") {
                    let picker = NSOpenPanel()
                    picker.canChooseFiles = false
                    picker.canChooseDirectories = true
                    picker.canCreateDirectories = true
                    if picker.runModal() == .OK, let url = picker.url { library.history.connect(url) }
                }
                Text(library.history.status)
            }
        }.disabled(library.incognito || library.adultMode || library.history.syncing)
    }
}

struct AppearanceSettings: View {
    @Bindable var appearance: Appearance
    let sample: Anime?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            let image = sample?.bannerImage ?? sample?.coverImage.large
            Group {
                if let image { Artwork(url: image) }
                else { LinearGradient(colors: [appearance.accent.opacity(0.48), .cinema], startPoint: .topTrailing, endPoint: .bottomLeading) }
            }
                .frame(height: 112)
                .overlay(alignment: .bottomLeading) {
                    Label(sample?.name ?? "Saizen", systemImage: "play.fill")
                        .foregroundStyle(appearance.accent).padding(12).modifier(GlassChrome()).padding(16)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Text("Accent").font(.heading(18))
            HStack(spacing: 7) {
                ForEach(Appearance.colors, id: \.0) { name, hex in
                    Button { appearance.choose(hex) } label: {
                        Circle().fill(Color(nsColor: Appearance.color(hex))).frame(width: 28, height: 28)
                    }.buttonStyle(PressFeedback()).help(name).accessibilityLabel(name)
                }
                ColorPicker("Custom accent", selection: Binding(get: { appearance.accent },
                            set: { appearance.choose(NSColor($0)) }), supportsOpacity: false)
                    .labelsHidden().help("Custom accent")
            }
            slider("Hue", $appearance.hue, max: 360)
            slider("Saturation", $appearance.saturation)
            slider("Brightness", $appearance.brightness)
            slider("Contrast", $appearance.contrast)
            Divider()
            Text("Navigation bar").font(.heading(18))
            slider("Transparency", $appearance.glass)
            Toggle("Liquid Glass", isOn: $appearance.frosted).toggleStyle(.switch)
            Button("Reset appearance") { appearance.reset() }
        }
    }

    private func slider(_ label: String, _ value: Binding<Double>, max: Double = 100) -> some View {
        HStack {
            Text(label).frame(width: 110, alignment: .leading)
            Slider(value: value, in: 0...max, step: 1).accessibilityLabel(label)
            Text("\(Int(value.wrappedValue))" + (max == 360 ? "°" : "%")).monospacedDigit().frame(width: 48)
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
        ForEach(releases, id: \.version) { entry in
            DisclosureGroup("\(entry.version)  ·  \(entry.title)") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(entry.date).foregroundStyle(.secondary)
                    ForEach(entry.highlights, id: \.self) { Text($0) }
                }.padding(.vertical, 8)
            }
        }
    }
}
