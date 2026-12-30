import AVKit
import SwiftUI

struct PlayerScreen: View {
    let library: Library
    let session: Playback
    @AppStorage("autoplayNext") private var autoplay = false
    @State private var countdown = 0
    @State private var cancelled = false
    @Environment(Appearance.self) private var appearance

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button("Back", systemImage: "chevron.left") { library.stop() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .labelStyle(.iconOnly)
                Text(session.anime.name).font(.heading(18)).lineLimit(1)
                Text("EP \(session.episode)").foregroundStyle(.secondary)
                Spacer()
                if library.incognito {
                    Image(systemName: "eye.slash.fill").foregroundStyle(appearance.accent).accessibilityLabel("Incognito")
                }
                if let skip = session.skip {
                    Button(skip.skipType == "op" ? "Skip opening" : "Skip ending") { session.skipSegment() }
                        .buttonStyle(.borderedProminent)
                }
                if session.current != nil {
                    Menu {
                        ForEach([Float(0.5), 0.75, 1, 1.25, 1.5, 1.75, 2], id: \.self) { value in
                            Button("\(value.formatted())×") { session.speed = value }
                        }
                        Divider()
                        Button(session.fill ? "Fit to screen" : "Fill screen") { session.fill.toggle() }
                        Button("Back 10 seconds") { session.seek(by: -10) }
                        Button("Forward 10 seconds") { session.seek(by: 10) }
                        if let current = session.current, !current.url.isFileURL {
                            Button("Save episode") {
                                do { try library.downloads.enqueue(session.anime, episode: session.episode, source: current, incognito: library.incognito) }
                                catch { library.downloads.error = "Couldn’t save this episode. Check Downloads." }
                            }
                            if !session.anime.isRestricted { Button("Retry sources") { session.start() } }
                        }
                    } label: { Text("\(session.speed.formatted())×") }
                    .fixedSize()
                }
                if !session.tracks.isEmpty {
                    Menu {
                        Button("Off") { session.select(nil) }
                        ForEach(session.tracks, id: \.url) { track in
                            Button(track.label) { session.select(track) }
                        }
                    } label: {
                        Label(session.subtitleFailed ? "Subtitles unavailable" : session.selectedTrack?.label ?? "Subtitles",
                              systemImage: "captions.bubble")
                    }
                    .fixedSize()
                }
                if !session.candidates.isEmpty {
                    Menu {
                        ForEach(session.candidates.indices, id: \.self) { index in
                            let stream = session.candidates[index]
                            Button(name(stream)) { session.play(stream) }
                        }
                    } label: {
                        Text(session.current.map(name) ?? "Sources").lineLimit(1).frame(maxWidth: 180)
                    }
                    .fixedSize()
                }
                if !session.anime.isRestricted && session.anime.hasNext(after: session.episode) {
                    Button("Next episode", systemImage: "forward.end.fill") { next() }
                        .labelStyle(.iconOnly)
                }
            }
            .buttonStyle(PressFeedback())
            .padding(.horizontal, 26)
            .padding(.vertical, 12)
            .modifier(GlassChrome())
            .padding(.horizontal, 14)
            .padding(.top, 30)
            .padding(.bottom, 10)
            if let error = session.error {
                Failure(message: error) { session.start() }
            } else if session.current == nil {
                VStack(spacing: 16) {
                    ProgressView()
                    Text("Finding sources…")
                    Button("Cancel") { library.stop() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                NativePlayer(session: session)
                    .overlay(alignment: .bottomTrailing) {
                        if countdown > 0 {
                            HStack {
                                Button("Next episode in \(countdown)s") { next() }
                                Button("Cancel") { cancelled = true; countdown = 0 }
                            }.padding(14).background(.regularMaterial, in: Capsule()).padding(48)
                        }
                    }
                    .onKeyPress(.leftArrow) { session.seek(by: -10); return .handled }
                    .onKeyPress(.rightArrow) { session.seek(by: 10); return .handled }
                    .onKeyPress("m") { session.player.isMuted.toggle(); return .handled }
            }
        }
        .background(Color.black)
        .task(id: session.ended && autoplay && !cancelled) {
            guard session.ended && autoplay && !cancelled && !session.anime.isRestricted && session.anime.hasNext(after: session.episode) else { return }
            for second in (1...5).reversed() {
                countdown = second
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            if !Task.isCancelled && !cancelled { next() }
        }
    }

    private func next() {
        library.watch(session.anime, episode: session.episode + 1)
    }

    private func name(_ stream: StreamCandidate) -> String {
        let modules = session.anime.isRestricted ? library.adultModules : library.modules
        let module = modules.installed.first { $0.id == stream.moduleId }?.name ?? stream.moduleId
        return [module, stream.quality, stream.kind.rawValue.uppercased()].compactMap { $0 }.joined(separator: " · ")
    }
}

struct NativePlayer: NSViewRepresentable {
    let session: Playback

    func makeNSView(context: Context) -> AVPlayerView {
        let view = ClickPlayerView()
        view.session = session
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.allowsPictureInPicturePlayback = true
        view.player = session.player
        if let overlay = view.contentOverlayView {
            let label = NSTextField(labelWithString: "")
            label.identifier = NSUserInterfaceItemIdentifier("sidecar")
            label.font = .systemFont(ofSize: 24, weight: .semibold)
            label.textColor = .white
            label.backgroundColor = .black.withAlphaComponent(0.72)
            label.drawsBackground = true
            label.alignment = .center
            label.maximumNumberOfLines = 4
            label.translatesAutoresizingMaskIntoConstraints = false
            overlay.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
                label.bottomAnchor.constraint(equalTo: overlay.bottomAnchor, constant: -94),
                label.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, multiplier: 0.9)
            ])
        }
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== session.player { view.player = session.player }
        view.videoGravity = session.fill ? .resizeAspectFill : .resizeAspect
        (view as? ClickPlayerView)?.session = session
        let label = view.contentOverlayView?.subviews.first { $0.identifier?.rawValue == "sidecar" } as? NSTextField
        label?.stringValue = session.subtitle
        label?.isHidden = session.subtitle.isEmpty
    }
}

private final class ClickPlayerView: AVPlayerView {
    weak var session: Playback?
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount >= 2 && point.y > 84 && (point.x < bounds.width * 0.35 || point.x > bounds.width * 0.65) {
            session?.clickSeek(count: event.clickCount, left: point.x < bounds.midX)
        } else {
            super.mouseDown(with: event)
        }
    }
}
