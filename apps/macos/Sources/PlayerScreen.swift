import AVKit
import SwiftUI

struct PlayerScreen: View {
    let library: Library
    let session: Playback
    @AppStorage("autoplayNext") private var autoplay = false
    @State private var countdown = 0
    @State private var cancelled = false
    @State private var controlsShown = true
    @State private var activity = 0
    @State private var overControls = false
    @State private var scrubbing: Double?
    @State private var fullScreen = false
    @State private var pip = PictureInPicture()
    @Environment(Appearance.self) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var modules: Modules { session.anime.isRestricted ? library.adultModules : library.modules }
    private var canFindAgain: Bool { !session.anime.isRestricted && session.current?.url.isFileURL != true && session.anime.id > 0 }
    private var hasNext: Bool { !session.anime.isRestricted && session.anime.hasNext(after: session.episode) }
    /// Controls stay up while paused, loading, failed or in use.
    private var showControls: Bool {
        controlsShown || !session.isPlaying || !session.loaded || session.error != nil || overControls || scrubbing != nil
    }

    var body: some View {
        ZStack {
            Color.black
            if session.current != nil {
                VideoSurface(session: session, pip: pip,
                             onClick: { poke(); session.togglePlay() },
                             onMultiClick: { count, side in
                                 poke()
                                 if side == 0 { if count == 2 { toggleFullScreen() } }
                                 else { session.clickSeek(count: count, left: side < 0) }
                             })
                    .accessibilityLabel("Video")
            }
            if !session.subtitle.isEmpty {
                Text(session.subtitle)
                    .font(.system(size: 24, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.horizontal, 60)
                    .padding(.bottom, showControls ? 140 : 56)
                    .allowsHitTesting(false)
            }
            if let error = session.error {
                failure(error)
            } else if !session.loaded {
                loading
            } else if session.waiting && session.isPlaying {
                ProgressView().controlSize(.large).allowsHitTesting(false).accessibilityLabel("Buffering")
            }
            if showControls { controls.transition(.opacity) }
            skipAndNext
        }
        .background(Color.black)
        .foregroundStyle(.white)
        .onContinuousHover { phase in
            if case .active = phase { poke() }
        }
        .background { shortcuts }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: showControls)
        .task(id: activity) {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, session.isPlaying, !overControls, scrubbing == nil else { return }
            controlsShown = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        .task(id: session.ended && autoplay && !cancelled) {
            guard session.ended && autoplay && !cancelled && hasNext else { return }
            for second in (1...5).reversed() {
                countdown = second
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            if !Task.isCancelled && !cancelled { next() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in fullScreen = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in fullScreen = false }
        .onAppear { fullScreen = NSApp.keyWindow?.styleMask.contains(.fullScreen) == true }
    }

    // MARK: States

    private var loading: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(session.current.map { "Opening \(moduleName($0))…" } ?? "Finding sources…").font(.ui(15, .semibold))
            if session.current == nil {
                Text("The first working source plays as soon as it’s found.").font(.ui(13)).foregroundStyle(Color.text2)
            }
            HStack(spacing: 10) {
                if session.candidates.count > 1 { sourceMenu(label: "Choose source") }
                Button("Close") { library.stop() }.buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, 6)
        }
        .padding(28)
        .accessibilityElement(children: .contain)
    }

    private func failure(_ message: String) -> some View {
        let others = session.candidates.filter { !session.failedSources.contains($0) && $0 != session.current }
        return VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 36)).foregroundStyle(Color.text2)
            Text(message).font(.ui(17, .semibold)).multilineTextAlignment(.center)
            Text(others.isEmpty ? "Try again, or turn on another source in Modules." : "Choose another source or try again.")
                .font(.ui(13)).foregroundStyle(Color.text2).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                if !others.isEmpty { sourceMenu(label: "Choose source") }
                if canFindAgain {
                    Button("Try again") { session.start() }.buttonStyle(PrimaryButtonStyle())
                }
                if !session.anime.isRestricted && session.current?.url.isFileURL != true {
                    Button("Modules") { library.stop(); library.openModulesForPlayback() }.buttonStyle(SecondaryButtonStyle())
                }
                Button("Close") { library.stop() }.buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: 560)
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            if session.loaded && session.error == nil { centerButtons }
            Spacer(minLength: 0)
            if session.loaded && session.error == nil { bottomBar }
        }
        .background {
            LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .clear, location: 0.22),
                                   .init(color: .clear, location: 0.7), .init(color: .black.opacity(0.65), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            Button { library.stop() } label: { Image(systemName: "xmark").font(.ui(15, .semibold)) }
                .buttonStyle(RoundIconButtonStyle(size: 38))
                .help("Close (Esc)")
                .accessibilityLabel("Close player")
            VStack(alignment: .leading, spacing: 2) {
                Text(session.anime.name).font(.ui(15, .semibold)).lineLimit(1)
                Text("Episode \(session.episode)").font(.ui(12)).foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            if library.incognito {
                Image(systemName: "eye.slash.fill").foregroundStyle(appearance.accent)
                    .help("Incognito").accessibilityLabel("Incognito")
            }
        }
        .padding(.horizontal, 22).padding(.top, 34)
        .onHover { overControls = $0 }
    }

    private var centerButtons: some View {
        HStack(spacing: 34) {
            Button { poke(); session.seek(by: -10) } label: { Image(systemName: "gobackward.10").font(.system(size: 26)) }
                .buttonStyle(RoundIconButtonStyle(size: 56)).help("Back 10 seconds (←)")
                .accessibilityLabel("Back 10 seconds")
            Button { poke(); session.togglePlay() } label: {
                Image(systemName: session.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 34))
            }
            .buttonStyle(RoundIconButtonStyle(size: 76)).help(session.isPlaying ? "Pause (Space)" : "Play (Space)")
            .accessibilityLabel(session.isPlaying ? "Pause" : "Play")
            Button { poke(); session.seek(by: 10) } label: { Image(systemName: "goforward.10").font(.system(size: 26)) }
                .buttonStyle(RoundIconButtonStyle(size: 56)).help("Forward 10 seconds (→)")
                .accessibilityLabel("Forward 10 seconds")
        }
        .opacity(session.waiting && session.isPlaying ? 0 : 1)
        .onHover { overControls = $0 }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                sourceMenu(label: nil)
                if session.qualities.count > 1 { qualityMenu }
                speedMenu
                if session.audioOptions.count > 1 { audioMenu }
                captionsMenu
                Spacer()
                iconButton(pip.active ? "pip.exit" : "pip.enter", label: pip.active ? "Exit Picture in Picture (P)" : "Picture in Picture (P)") {
                    pip.toggle()
                }
                .disabled(!pip.possible)
                iconButton(session.fill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                           label: session.fill ? "Fit to window" : "Fill window") { session.fill.toggle() }
                iconButton(fullScreen ? "arrow.down.forward.and.arrow.up.backward.rectangle" : "arrow.up.backward.and.arrow.down.forward.rectangle",
                           label: fullScreen ? "Exit full screen (F)" : "Full screen (F)") { toggleFullScreen() }
                if hasNext {
                    iconButton("forward.end.fill", label: "Next episode (N)") { next() }
                }
            }
            timeline
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .modifier(GlassChrome(radius: 22))
        .padding(.horizontal, 22).padding(.bottom, 22)
        .frame(maxWidth: 1100)
        .onHover { overControls = $0 }
    }

    private var timeline: some View {
        let length = max(session.duration, 0)
        let shown = scrubbing ?? session.position
        return HStack(spacing: 12) {
            Text(clock(shown)).font(.ui(12)).monospacedDigit().frame(minWidth: 44, alignment: .trailing)
            Scrubber(position: shown, duration: length, segments: session.segments, tint: appearance.accent,
                     scrubbing: $scrubbing) { session.seek(to: $0); poke() }
            Text("-" + clock(max(0, length - shown))).font(.ui(12)).monospacedDigit().frame(minWidth: 50, alignment: .leading)
        }
        .foregroundStyle(.white.opacity(0.9))
    }

    @ViewBuilder private var skipAndNext: some View {
        VStack(alignment: .trailing, spacing: 10) {
            if let skip = session.skip {
                Button(skip.skipType == "op" ? "Skip opening" : "Skip ending") { session.skipSegment() }
                    .buttonStyle(SecondaryButtonStyle())
                    .help("Skip (S)")
            }
            if countdown > 0 && session.ended {
                HStack(spacing: 10) {
                    Button("Next episode in \(countdown)s") { next() }.buttonStyle(PrimaryButtonStyle())
                    Button("Cancel") { cancelled = true; countdown = 0 }.buttonStyle(SecondaryButtonStyle())
                }
            } else if session.ended && hasNext && !autoplay {
                Button("Next episode", systemImage: "forward.end.fill") { next() }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.trailing, 36)
        .padding(.bottom, showControls && session.loaded ? 150 : 40)
    }

    // MARK: Menus

    private func sourceMenu(label: String?) -> some View {
        Menu {
            SwiftUI.Section("Sources") {
                ForEach(session.candidates.indices, id: \.self) { index in
                    let stream = session.candidates[index]
                    Button { poke(); session.play(stream) } label: {
                        if stream == session.current { Label(name(stream), systemImage: "checkmark") } else { Text(name(stream)) }
                    }
                    .disabled(session.failedSources.contains(stream))
                }
            }
            if canFindAgain {
                Button("Find sources again", systemImage: "arrow.clockwise") { session.start() }
            }
            if let current = session.current, !current.url.isFileURL {
                Button("Save this episode", systemImage: "arrow.down.circle") {
                    do { try library.downloads.enqueue(session.anime, episode: session.episode, source: current, incognito: library.incognito) }
                    catch { library.downloads.error = "Couldn’t save this episode. Check Downloads." }
                }
            }
        } label: {
            if let label {
                Text(label).font(.ui(15, .semibold)).padding(.horizontal, 22).frame(height: 40)
                    .background(Color.white.opacity(0.16), in: Capsule())
            } else {
                pill(session.current.map(moduleName) ?? "Source", symbol: "server.rack")
            }
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
        .help("Source")
        .accessibilityLabel("Source, \(session.current.map(moduleName) ?? "none")")
    }

    private var qualityMenu: some View {
        Menu {
            ForEach(session.qualities, id: \.self) { height in
                Button { poke(); session.play(height: height) } label: {
                    if height == session.currentHeight { Label("\(height)p", systemImage: "checkmark") } else { Text("\(height)p") }
                }
            }
        } label: { pill(session.currentHeight.map { "\($0)p" } ?? "Quality", symbol: nil) }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
        .help("Quality").accessibilityLabel("Quality, \(session.currentHeight.map { "\($0)p" } ?? "automatic")")
    }

    private var speedMenu: some View {
        Menu {
            ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 1.75, 2], id: \.self) { value in
                Button { session.speed = value } label: {
                    if value == session.speed { Label(speedLabel(value), systemImage: "checkmark") } else { Text(speedLabel(value)) }
                }
            }
        } label: { pill(speedLabel(session.speed), symbol: nil) }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
        .help("Speed ([ and ])").accessibilityLabel("Speed, \(speedLabel(session.speed))")
    }

    private var audioMenu: some View {
        Menu {
            ForEach(session.audioOptions, id: \.self) { option in
                Button { session.selectAudio(option) } label: {
                    if option == session.audioSelection { Label(option.displayName, systemImage: "checkmark") } else { Text(option.displayName) }
                }
            }
        } label: { pill(session.audioSelection?.displayName ?? "Audio", symbol: "speaker.wave.2") }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
        .help("Audio").accessibilityLabel("Audio, \(session.audioSelection?.displayName ?? "default")")
    }

    private var captionsMenu: some View {
        let on = session.selectedTrack != nil || session.embeddedSelection != nil
        return Menu {
            Button { session.select(nil); session.selectEmbedded(nil) } label: {
                if !on { Label("Off", systemImage: "checkmark") } else { Text("Off") }
            }
            if !session.tracks.isEmpty {
                SwiftUI.Section("Subtitles") {
                    ForEach(session.tracks, id: \.url) { track in
                        Button { session.select(track) } label: {
                            if track == session.selectedTrack { Label(track.label, systemImage: "checkmark") } else { Text(track.label) }
                        }
                    }
                }
            }
            if !session.embeddedCaptions.isEmpty {
                SwiftUI.Section("In the video") {
                    ForEach(session.embeddedCaptions, id: \.self) { option in
                        Button { session.selectEmbedded(option) } label: {
                            if option == session.embeddedSelection { Label(option.displayName, systemImage: "checkmark") } else { Text(option.displayName) }
                        }
                    }
                }
            }
        } label: {
            Image(systemName: on ? "captions.bubble.fill" : "captions.bubble").font(.ui(16))
                .frame(width: 34, height: 30).contentShape(Rectangle())
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(PressFeedback()).fixedSize()
        .disabled(session.tracks.isEmpty && session.embeddedCaptions.isEmpty)
        .help(session.subtitleFailed ? "Subtitles couldn’t load" : session.tracks.isEmpty && session.embeddedCaptions.isEmpty ? "No subtitles" : "Subtitles (C)")
        .accessibilityLabel(session.subtitleFailed ? "Subtitles couldn’t load" : "Subtitles, \(on ? "on" : "off")")
    }

    private func pill(_ text: String, symbol: String?) -> some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).font(.ui(12)) }
            Text(text).lineLimit(1).frame(maxWidth: 160)
        }
        .font(.ui(13, .medium))
        .padding(.horizontal, 10).frame(height: 30)
        .contentShape(Rectangle())
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button { poke(); action() } label: {
            Image(systemName: symbol).font(.ui(16)).frame(width: 34, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .help(label)
        .accessibilityLabel(label.replacingOccurrences(of: #" \(.*\)$"#, with: "", options: .regularExpression))
    }

    // MARK: Keyboard

    /// Shortcuts that work wherever focus is inside the player.
    private var shortcuts: some View {
        Group {
            key(.space) { session.togglePlay() }
            key("k") { session.togglePlay() }
            key(.leftArrow) { session.seek(by: -10) }
            key(.rightArrow) { session.seek(by: 10) }
            key("j") { session.seek(by: -10) }
            key("l") { session.seek(by: 10) }
            key(.upArrow) { session.player.volume = min(1, session.player.volume + 0.1) }
            key(.downArrow) { session.player.volume = max(0, session.player.volume - 0.1) }
            key("m") { session.player.isMuted.toggle() }
            key("f") { toggleFullScreen() }
            key("p") { pip.toggle() }
            key("s") { session.skipSegment() }
            key("n") { if hasNext { next() } }
            key("c") { cycleCaptions() }
            key("[") { changeSpeed(-1) }
            key("]") { changeSpeed(1) }
            key(.escape) {
                if fullScreen { toggleFullScreen() } else { library.stop() }
            }
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func key(_ key: KeyEquivalent, action: @escaping () -> Void) -> some View {
        Button("") { poke(); action() }.keyboardShortcut(key, modifiers: []).buttonStyle(.plain)
    }

    private func cycleCaptions() {
        let options: [SidecarSubtitle?] = [nil] + session.tracks.map { Optional($0) }
        if session.tracks.isEmpty {
            let embedded: [AVMediaSelectionOption?] = [nil] + session.embeddedCaptions.map { Optional($0) }
            guard embedded.count > 1 else { return }
            let index = embedded.firstIndex { $0 == session.embeddedSelection } ?? 0
            session.selectEmbedded(embedded[(index + 1) % embedded.count])
        } else {
            let index = options.firstIndex { $0 == session.selectedTrack } ?? 0
            session.select(options[(index + 1) % options.count])
        }
    }

    private func changeSpeed(_ direction: Int) {
        let steps: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
        let index = steps.firstIndex(of: session.speed) ?? 2
        session.speed = steps[max(0, min(steps.count - 1, index + direction))]
    }

    // MARK: Helpers

    private func poke() {
        controlsShown = true
        activity += 1
    }

    private func toggleFullScreen() {
        (NSApp.keyWindow ?? NSApp.mainWindow)?.toggleFullScreen(nil)
    }

    private func next() {
        pip.release()
        library.watch(session.anime, episode: session.episode + 1)
    }

    private func speedLabel(_ value: Float) -> String { "\(value.formatted())×" }

    private func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }

    private func moduleName(_ stream: StreamCandidate) -> String {
        if stream.url.isFileURL { return "Saved on this Mac" }
        return modules.installed.first { $0.id == stream.moduleId }?.name ?? stream.moduleId
    }

    private func name(_ stream: StreamCandidate) -> String {
        [moduleName(stream), stream.quality, stream.kind == .other ? nil : stream.kind.rawValue.uppercased()]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// The timeline: elapsed fill, opening and ending ranges, and a draggable knob.
private struct Scrubber: View {
    let position: Double
    let duration: Double
    let segments: [SkipInterval]
    let tint: Color
    @Binding var scrubbing: Double?
    let commit: (Double) -> Void
    @State private var hovering = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let fraction = duration > 0 ? max(0, min(1, position / duration)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25)).frame(height: hovering || scrubbing != nil ? 6 : 4)
                ForEach(segments.indices, id: \.self) { index in
                    let segment = segments[index].interval
                    if duration > 0 {
                        Capsule().fill(.white.opacity(0.45))
                            .frame(width: max(2, width * (segment.endTime - segment.startTime) / duration), height: hovering ? 6 : 4)
                            .offset(x: width * segment.startTime / duration)
                    }
                }
                Capsule().fill(tint).frame(width: width * fraction, height: hovering || scrubbing != nil ? 6 : 4)
                Circle().fill(.white).frame(width: 14, height: 14)
                    .offset(x: width * fraction - 7)
                    .opacity(hovering || scrubbing != nil ? 1 : 0)
            }
            .frame(height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard duration > 0 else { return }
                    scrubbing = max(0, min(1, value.location.x / width)) * duration
                }
                .onEnded { value in
                    guard duration > 0 else { scrubbing = nil; return }
                    commit(max(0, min(1, value.location.x / width)) * duration)
                    scrubbing = nil
                })
        }
        .frame(height: 18)
        .onHover { hovering = $0 }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { position }, set: { commit($0) }), in: 0...max(duration, 1)) { Text("Position") }
        }
    }
}

/// Picture in Picture for the player's video layer.
@MainActor
@Observable
final class PictureInPicture: NSObject, AVPictureInPictureControllerDelegate {
    private(set) var possible = false
    private(set) var active = false
    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    func attach(_ layer: AVPlayerLayer) {
        guard controller == nil, AVPictureInPictureController.isPictureInPictureSupported(),
              let controller = AVPictureInPictureController(playerLayer: layer) else { return }
        controller.delegate = self
        self.controller = controller
        observation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] controller, _ in
            let possible = controller.isPictureInPicturePossible
            Task { @MainActor in self?.possible = possible }
        }
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive { controller.stopPictureInPicture() }
        else if controller.isPictureInPicturePossible { controller.startPictureInPicture() }
    }

    /// Drops the controller before the video view goes away.
    func release() {
        controller?.stopPictureInPicture()
        observation?.invalidate()
        observation = nil
        controller?.delegate = nil
        controller = nil
        possible = false
        active = false
    }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in self.active = true }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in self.active = false }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        completion(true)
    }
}

/// The video layer. Clicks toggle playback; double clicks seek at the sides and toggle full screen in the middle.
struct VideoSurface: NSViewRepresentable {
    let session: Playback
    let pip: PictureInPicture
    let onClick: () -> Void
    /// Click count and side: -1 left, 0 middle, 1 right.
    let onMultiClick: (Int, Int) -> Void

    func makeNSView(context: Context) -> VideoView {
        let view = VideoView()
        view.playerLayer.player = session.player
        view.pictureInPicture = pip
        pip.attach(view.playerLayer)
        return view
    }

    func updateNSView(_ view: VideoView, context: Context) {
        if view.playerLayer.player !== session.player { view.playerLayer.player = session.player }
        view.playerLayer.videoGravity = session.fill ? .resizeAspectFill : .resizeAspect
        view.onClick = onClick
        view.onMultiClick = onMultiClick
    }

    /// References go first: Picture in Picture and the player are released before the view is detached.
    static func dismantleNSView(_ view: VideoView, coordinator: ()) {
        view.release()
    }
}

final class VideoView: NSView {
    let playerLayer = AVPlayerLayer()
    var onClick: (() -> Void)?
    var onMultiClick: ((Int, Int) -> Void)?
    private var pending: DispatchWorkItem?
    weak var pictureInPicture: PictureInPicture?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        playerLayer.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(playerLayer)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        pending?.cancel()
        let point = convert(event.locationInWindow, from: nil)
        let side = point.x < bounds.width * 0.35 ? -1 : point.x > bounds.width * 0.65 ? 1 : 0
        if event.clickCount <= 1 {
            let work = DispatchWorkItem { [weak self] in self?.onClick?() }
            pending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval, execute: work)
        } else {
            onMultiClick?(event.clickCount, side)
        }
    }

    func release() {
        pictureInPicture?.release()
        pictureInPicture = nil
        pending?.cancel()
        pending = nil
        onClick = nil
        onMultiClick = nil
        playerLayer.player = nil
    }
}
