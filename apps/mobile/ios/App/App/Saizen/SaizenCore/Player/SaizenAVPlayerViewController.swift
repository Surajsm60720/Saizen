import AVFoundation
import AVKit
import UIKit

/// Fullscreen custom AVPlayer chrome for CDN Watch (clean-room Shirox-pattern UX).
final class SaizenAVPlayerViewController: UIViewController, AVPlayerItemLegibleOutputPushDelegate {
  var onDismiss: (() -> Void)?

  private let player: AVPlayer
  private let playbackContext: PlaybackContext
  private let titleText: String?

  private let playerView = PlayerLayerView()
  private let chrome = PassthroughChromeView()
  private let dimTop = GradientFadeView(topHeavy: true)
  private let dimBottom = GradientFadeView(topHeavy: false)

  private let closeButton = UIButton(type: .system)

  private let playPauseButton = UIButton(type: .system)
  private let skipBack10Button = UIButton(type: .system)
  private let skipForward10Button = UIButton(type: .system)
  private var centerTransport: UIStackView!

  private let episodeLabel = UILabel()
  private let showTitleLabel = UILabel()
  private let skipSegmentButton = UIButton(type: .system)
  private let qualityButton = UIButton(type: .system)
  private var networkPolicy = PlaybackNetworkPolicy()
  private var qualityMode: PlaybackNetworkPolicy.Mode = .auto
  private var lastNetworkSample = -1.0
  private var bufferAhead = false
  private var triedFallback = false
  private var retriedTimeout = false
  private var requestedBufferedPlayback = false
  private var fallbackPosition: Double?
  private var bufferedSeconds = 0
  private let speedButton = UIButton(type: .system)
  private let captionsButton = UIButton(type: .system)
  private let aspectButton = UIButton(type: .system)
  private let nextEpisodeButton = UIButton(type: .system)
  private let actionsTray = UIStackView()

  private let timeLabel = UILabel()
  private let durationLabel = UILabel()
  private let scrubber = SaizenPlayerScrubber()
  private let bufferingLabel = UILabel()
  private let seekFlashLabel = UILabel()

  private var timeObserver: Any?
  private var endObserver: NSObjectProtocol?
  private var interruptionObserver: NSObjectProtocol?
  private var rateObserver: NSKeyValueObservation?
  private var timeControlObserver: NSKeyValueObservation?
  private var itemStatusObserver: NSKeyValueObservation?
  private var startupBufferObserver: NSKeyValueObservation?

  private var didNotify = false
  private var hasAppeared = false
  private var userPaused = false
  private var wantsPlayback = true
  private var hasStartedPlaying = false
  private var audioInterrupted = false
  private var isRotating = false
  private var isSeeking = false
  private var chromeVisible = true
  private var hideChromeWorkItem: DispatchWorkItem?
  private var seekFlashWorkItem: DispatchWorkItem?
  private var seekFlashLeading: NSLayoutConstraint?
  private var seekFlashTrailing: NSLayoutConstraint?
  private var didAutoSkipOp = false
  private var didAutoSkipEd = false
  private var activeSkipKind: String?
  private var activeSkipEnd: Double?
  private var didHandleEnded = false
  private var didResume = false
  private var stallCheck: Task<Void, Never>?
  private var countdown: Task<Void, Never>?
  private var rateIndex = 1
  private let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0]
  private var aspectFill = false

  private let glassFill = UIColor.black.withAlphaComponent(0.48)
  private let glassStroke = UIColor.white.withAlphaComponent(0.18)

  private let subtitleURL: URL?
  private let subtitleHeaders: [String: String]
  private let subtitleTracks: [SidecarSubtitle]
  private let streamTitle: String?
  private let subtitleLabel = UILabel()
  private var subtitleCues: [(start: Double, end: Double, text: String)] = []
  private var subtitleLoadTask: URLSessionDataTask?
  private var playlistSubtitleTask: URLSessionDataTask?
  private var legibleOutput: AVPlayerItemLegibleOutput?
  private var embeddedOptions: [SaizenMediaOption] = []
  private var selectedCaptionKind: SaizenCaptionMenuItem.Kind = .off
  private var userPickedCaption = false
  private var subtitleBottomChrome: NSLayoutConstraint?
  private var subtitleBottomHidden: NSLayoutConstraint?

  init(
    player: AVPlayer,
    title: String?,
    context: PlaybackContext,
    subtitleURL: URL? = nil,
    subtitleHeaders: [String: String] = [:],
    subtitleTracks: [SidecarSubtitle] = [],
    streamTitle: String? = nil
  ) {
    self.player = player
    self.titleText = title
    self.playbackContext = context
    self.subtitleURL = subtitleURL
    self.subtitleHeaders = subtitleHeaders
    self.subtitleTracks = subtitleTracks
    self.streamTitle = streamTitle
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .fullScreen
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) { fatalError() }

  override var prefersStatusBarHidden: Bool { true }
  override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    if playbackContext.options.lowData { qualityMode = .low }
    bufferAhead = playbackContext.options.bufferAhead
    configureBuffer()
    player.currentItem?.preferredPeakBitRate = networkPolicy.limit(
      mode: qualityMode, observed: 0, buffer: 0, playing: false
    )
    configureVideo()
    configureChrome()
    configureGestures()
    installLegibleOutput()
    installObservers()
    applySkipRanges()
    scheduleHideChrome()
    applyInitialSidecarIfSafe()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    hasAppeared = true
    SaizenPlaybackAudio.activate()
    if wantsPlayback, !userPaused {
      player.play()
    }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    playerView.playerLayer.frame = playerView.bounds
  }

  override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
    super.viewWillTransition(to: size, with: coordinator)
    let shouldKeepPlaying = wantsPlayback && !userPaused
    isRotating = true
    coordinator.animate(alongsideTransition: { _ in
      self.playerView.playerLayer.frame = CGRect(origin: .zero, size: size)
    }, completion: { [weak self] _ in
      guard let self else { return }
      self.isRotating = false
      guard shouldKeepPlaying else { return }
      if self.player.rate == 0 {
        NSLog("[Saizen] custom AVPlayer resume after orientation change")
        SaizenPlaybackAudio.activate()
        self.player.play()
      }
    })
  }

  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    guard hasAppeared else { return }
    guard isBeingDismissed || isMovingFromParent else { return }
    notifyDismiss()
  }

  deinit {
    stallCheck?.cancel()
    countdown?.cancel()
    subtitleLoadTask?.cancel()
    playlistSubtitleTask?.cancel()
    tearDownObservers()
  }

  // MARK: - Setup

  private func configureVideo() {
    playerView.translatesAutoresizingMaskIntoConstraints = false
    playerView.backgroundColor = .black
    playerView.playerLayer.player = player
    playerView.playerLayer.videoGravity = .resizeAspect
    view.addSubview(playerView)
    NSLayoutConstraint.activate([
      playerView.topAnchor.constraint(equalTo: view.topAnchor),
      playerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      playerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      playerView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])
  }

  private func configureChrome() {
    chrome.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(chrome)
    NSLayoutConstraint.activate([
      chrome.topAnchor.constraint(equalTo: view.topAnchor),
      chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      chrome.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])

    for fade in [dimTop, dimBottom] {
      fade.translatesAutoresizingMaskIntoConstraints = false
      fade.isUserInteractionEnabled = false
      chrome.addSubview(fade)
    }
    NSLayoutConstraint.activate([
      dimTop.topAnchor.constraint(equalTo: chrome.topAnchor),
      dimTop.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
      dimTop.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
      dimTop.heightAnchor.constraint(equalTo: chrome.heightAnchor, multiplier: 0.28),
      dimBottom.bottomAnchor.constraint(equalTo: chrome.bottomAnchor),
      dimBottom.leadingAnchor.constraint(equalTo: chrome.leadingAnchor),
      dimBottom.trailingAnchor.constraint(equalTo: chrome.trailingAnchor),
      dimBottom.heightAnchor.constraint(equalTo: chrome.heightAnchor, multiplier: 0.42)
    ])

    styleGlassCircle(closeButton, size: 44)
    closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: symbolConfig(14, .semibold)), for: .normal)
    closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    closeButton.accessibilityLabel = "Close"
    chrome.addSubview(closeButton)

    styleGlassCircle(skipBack10Button, size: 46)
    skipBack10Button.setImage(
      UIImage(systemName: "gobackward.10", withConfiguration: symbolConfig(18, .regular)),
      for: .normal
    )
    skipBack10Button.addTarget(self, action: #selector(skipBack10), for: .touchUpInside)
    skipBack10Button.accessibilityLabel = "Back 10 seconds"

    styleGlassCircle(playPauseButton, size: 54)
    playPauseButton.setImage(
      UIImage(systemName: "pause.fill", withConfiguration: symbolConfig(20, .semibold)),
      for: .normal
    )
    playPauseButton.addTarget(self, action: #selector(togglePlay), for: .touchUpInside)
    playPauseButton.accessibilityLabel = "Pause"

    styleGlassCircle(skipForward10Button, size: 46)
    skipForward10Button.setImage(
      UIImage(systemName: "goforward.10", withConfiguration: symbolConfig(18, .regular)),
      for: .normal
    )
    skipForward10Button.addTarget(self, action: #selector(skipForward10), for: .touchUpInside)
    skipForward10Button.accessibilityLabel = "Forward 10 seconds"

    centerTransport = UIStackView(arrangedSubviews: [
      skipBack10Button, playPauseButton, skipForward10Button
    ])
    centerTransport.axis = .horizontal
    centerTransport.alignment = .center
    centerTransport.spacing = 22
    centerTransport.translatesAutoresizingMaskIntoConstraints = false
    chrome.addSubview(centerTransport)

    let ep = playbackContext.episode
    let suffix = " · Ep \(ep)"
    let title = titleText ?? "Saizen"
    showTitleLabel.text = title.hasSuffix(suffix) ? String(title.dropLast(suffix.count)) : title
    showTitleLabel.textColor = .white
    showTitleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
    showTitleLabel.lineBreakMode = .byTruncatingTail
    let metadata = [
      ep > 0 ? "Episode \(ep)" : nil,
      playbackContext.options.sourceLabel,
      playbackContext.options.resolution
    ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    episodeLabel.text = metadata.joined(separator: " · ")
    episodeLabel.isHidden = metadata.isEmpty
    episodeLabel.textColor = .white.withAlphaComponent(0.82)
    episodeLabel.font = .systemFont(ofSize: 13, weight: .medium)
    episodeLabel.lineBreakMode = .byTruncatingTail

    let heading = UIStackView(arrangedSubviews: [showTitleLabel, episodeLabel])
    heading.axis = .vertical
    heading.spacing = 2
    heading.translatesAutoresizingMaskIntoConstraints = false
    chrome.addSubview(heading)

    skipSegmentButton.translatesAutoresizingMaskIntoConstraints = false
    skipSegmentButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    skipSegmentButton.isHidden = true
    skipSegmentButton.addTarget(self, action: #selector(skipSegmentTapped), for: .touchUpInside)
    applySkipButtonStyle(seconds: nil, title: "Skip Opening")
    chrome.addSubview(skipSegmentButton)

    speedButton.accessibilityLabel = "Playback speed"
    speedButton.accessibilityValue = "1×"
    speedButton.setTitle("1×", for: .normal)
    speedButton.setTitleColor(.white, for: .normal)
    speedButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
    speedButton.titleLabel?.textAlignment = .center
    speedButton.contentHorizontalAlignment = .center
    speedButton.addTarget(self, action: #selector(speedTapped), for: .touchUpInside)
    speedButton.translatesAutoresizingMaskIntoConstraints = false
    speedButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
    speedButton.heightAnchor.constraint(equalToConstant: 44).isActive = true

    styleTrayIcon(qualityButton, "wifi", #selector(qualityTapped))
    qualityButton.accessibilityLabel = "Streaming quality"
    qualityButton.accessibilityValue = qualityMode.rawValue
    styleTrayIcon(aspectButton, "arrow.up.left.and.arrow.down.right", #selector(aspectTapped))
    styleTrayIcon(captionsButton, "captions.bubble", #selector(captionsTapped))
    aspectButton.accessibilityLabel = "Fill screen"
    captionsButton.accessibilityLabel = "Captions"
    captionsButton.isHidden = true
    styleTrayIcon(nextEpisodeButton, "forward.end.fill", #selector(nextEpisodeTapped))
    nextEpisodeButton.isHidden = !playbackContext.options.hasNextEpisode
    nextEpisodeButton.accessibilityLabel = "Next episode"

    actionsTray.axis = .horizontal
    actionsTray.alignment = .center
    actionsTray.spacing = 0
    actionsTray.translatesAutoresizingMaskIntoConstraints = false
    actionsTray.isLayoutMarginsRelativeArrangement = true
    actionsTray.layoutMargins = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
    applyGlassTray(actionsTray, corner: 18)
    actionsTray.addArrangedSubview(qualityButton)
    actionsTray.addArrangedSubview(speedButton)
    actionsTray.addArrangedSubview(captionsButton)
    actionsTray.addArrangedSubview(aspectButton)
    actionsTray.addArrangedSubview(nextEpisodeButton)
    chrome.addSubview(actionsTray)

    timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    timeLabel.textColor = .white.withAlphaComponent(0.85)
    timeLabel.text = "0:00"
    durationLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    durationLabel.textColor = .white.withAlphaComponent(0.55)
    durationLabel.text = "0:00"
    durationLabel.textAlignment = .right
    scrubber.translatesAutoresizingMaskIntoConstraints = false
    scrubber.heightAnchor.constraint(equalToConstant: 44).isActive = true
    scrubber.onSeek = { [weak self] t in self?.seek(to: t) }
    scrubber.onDragStart = { [weak self] in
      self?.isSeeking = true
      self?.showChrome(persistent: true)
    }
    scrubber.onDragEnd = { [weak self] in
      self?.isSeeking = false
      self?.scheduleHideChrome()
    }
    chrome.addSubview(scrubber)
    chrome.addSubview(timeLabel)
    chrome.addSubview(durationLabel)
    timeLabel.translatesAutoresizingMaskIntoConstraints = false
    durationLabel.translatesAutoresizingMaskIntoConstraints = false

    bufferingLabel.translatesAutoresizingMaskIntoConstraints = false
    bufferingLabel.text = "Buffering…"
    bufferingLabel.textColor = .white.withAlphaComponent(0.9)
    bufferingLabel.font = .systemFont(ofSize: 14, weight: .semibold)
    bufferingLabel.isHidden = true
    chrome.addSubview(bufferingLabel)

    subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
    subtitleLabel.textColor = .white
    subtitleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
    subtitleLabel.textAlignment = .center
    subtitleLabel.numberOfLines = 0
    subtitleLabel.layer.shadowColor = UIColor.black.cgColor
    subtitleLabel.layer.shadowOpacity = 0.9
    subtitleLabel.layer.shadowRadius = 3
    subtitleLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
    subtitleLabel.isHidden = true
    // Below chrome in z-order so cues stay visible when chrome auto-hides.
    view.insertSubview(subtitleLabel, belowSubview: chrome)

    seekFlashLabel.font = .systemFont(ofSize: 15, weight: .semibold)
    seekFlashLabel.textColor = .white
    seekFlashLabel.backgroundColor = glassFill
    seekFlashLabel.textAlignment = .center
    seekFlashLabel.layer.cornerRadius = 18
    seekFlashLabel.clipsToBounds = true
    seekFlashLabel.isHidden = true
    seekFlashLabel.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(seekFlashLabel)

    let guide = chrome.safeAreaLayoutGuide
    // Landscape safeArea.top is often 0 — keep title/close clear of Dynamic Island without huge chrome.
    let topMin = closeButton.topAnchor.constraint(greaterThanOrEqualTo: chrome.topAnchor, constant: 20)
    let topSafe = closeButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 8)
    topSafe.priority = .defaultHigh

    NSLayoutConstraint.activate([
      topMin,
      topSafe,
      closeButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),

      heading.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
      heading.leadingAnchor.constraint(equalTo: closeButton.trailingAnchor, constant: 10),
      heading.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),

      centerTransport.centerXAnchor.constraint(equalTo: chrome.centerXAnchor),
      centerTransport.centerYAnchor.constraint(equalTo: chrome.centerYAnchor, constant: -6),

      scrubber.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
      scrubber.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
      scrubber.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -22),

      timeLabel.leadingAnchor.constraint(equalTo: scrubber.leadingAnchor),
      timeLabel.topAnchor.constraint(equalTo: scrubber.bottomAnchor, constant: 1),
      durationLabel.trailingAnchor.constraint(equalTo: scrubber.trailingAnchor),
      durationLabel.centerYAnchor.constraint(equalTo: timeLabel.centerYAnchor),

      // Keep both action groups below the caption baseline.
      actionsTray.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -14),
      actionsTray.bottomAnchor.constraint(equalTo: scrubber.topAnchor, constant: -6),

      skipSegmentButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 14),
      skipSegmentButton.centerYAnchor.constraint(equalTo: actionsTray.centerYAnchor),
      skipSegmentButton.trailingAnchor.constraint(lessThanOrEqualTo: actionsTray.leadingAnchor, constant: -6),

      bufferingLabel.centerXAnchor.constraint(equalTo: chrome.centerXAnchor),
      bufferingLabel.bottomAnchor.constraint(equalTo: centerTransport.topAnchor, constant: -12),

      subtitleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      subtitleLabel.leadingAnchor.constraint(
        greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor,
        constant: 48
      ),
      subtitleLabel.trailingAnchor.constraint(
        lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor,
        constant: -48
      ),
      subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.72),

      seekFlashLabel.centerYAnchor.constraint(equalTo: playerView.centerYAnchor),
      seekFlashLabel.heightAnchor.constraint(equalToConstant: 32),
      seekFlashLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 64)
    ])
    seekFlashLeading = seekFlashLabel.leadingAnchor.constraint(equalTo: playerView.leadingAnchor, constant: 24)
    seekFlashTrailing = seekFlashLabel.trailingAnchor.constraint(equalTo: playerView.trailingAnchor, constant: -24)
    seekFlashLeading?.isActive = true
    subtitleBottomChrome = subtitleLabel.bottomAnchor.constraint(
      equalTo: actionsTray.topAnchor,
      constant: -10
    )
    subtitleBottomHidden = subtitleLabel.bottomAnchor.constraint(
      equalTo: view.safeAreaLayoutGuide.bottomAnchor,
      constant: -28
    )
    subtitleBottomChrome?.isActive = true
    refreshCaptionsButton()
  }

  private func applyGlassTray(_ view: UIView, corner: CGFloat) {
    view.backgroundColor = glassFill
    view.layer.cornerRadius = corner
    view.layer.borderWidth = 1 / UIScreen.main.scale
    view.layer.borderColor = glassStroke.cgColor
    if #available(iOS 13.0, *) {
      view.layer.cornerCurve = .continuous
    }
  }

  private func styleGlassCircle(_ button: UIButton, size: CGFloat) {
    button.tintColor = .white
    button.backgroundColor = glassFill
    button.layer.cornerRadius = size / 2
    button.layer.borderWidth = 1 / UIScreen.main.scale
    button.layer.borderColor = glassStroke.cgColor
    button.translatesAutoresizingMaskIntoConstraints = false
    button.widthAnchor.constraint(equalToConstant: size).isActive = true
    button.heightAnchor.constraint(equalToConstant: size).isActive = true
  }

  private func styleTrayIcon(_ button: UIButton, _ systemName: String, _ action: Selector) {
    button.setImage(UIImage(systemName: systemName, withConfiguration: symbolConfig(14, .medium)), for: .normal)
    button.tintColor = .white
    button.contentHorizontalAlignment = .center
    button.contentVerticalAlignment = .center
    button.addTarget(self, action: action, for: .touchUpInside)
    button.translatesAutoresizingMaskIntoConstraints = false
    // UIStackView collapses hidden actions to zero width.
    let width = button.widthAnchor.constraint(equalToConstant: 44)
    width.priority = .defaultHigh
    width.isActive = true
    button.heightAnchor.constraint(equalToConstant: 44).isActive = true
  }

  private func symbolConfig(_ point: CGFloat, _ weight: UIImage.SymbolWeight) -> UIImage.SymbolConfiguration {
    UIImage.SymbolConfiguration(pointSize: point, weight: weight)
  }

  private func applySkipButtonStyle(seconds: Int?, title: String) {
    var cfg = UIButton.Configuration.plain()
    cfg.cornerStyle = .capsule
    cfg.baseForegroundColor = .white
    cfg.background.backgroundColor = glassFill
    cfg.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 12)
    cfg.image = UIImage(systemName: "goforward", withConfiguration: symbolConfig(11, .semibold))
    cfg.imagePadding = 6
    cfg.title = (seconds != nil && seconds! > 0) ? "\(seconds!)s" : title
    cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var out = incoming
      out.font = .systemFont(ofSize: 13, weight: .semibold)
      return out
    }
    skipSegmentButton.configuration = cfg
    skipSegmentButton.layer.borderWidth = 1 / UIScreen.main.scale
    skipSegmentButton.layer.borderColor = glassStroke.cgColor
    skipSegmentButton.layer.cornerRadius = 16
  }

  private func configureGestures() {
    let single = UITapGestureRecognizer(target: self, action: #selector(toggleChrome))
    single.numberOfTapsRequired = 1
    playerView.addGestureRecognizer(single)
    playerView.isUserInteractionEnabled = true

    guard playbackContext.options.gestureSeekEnabled else { return }

    let double = UITapGestureRecognizer(target: self, action: #selector(handleSeekTap(_:)))
    double.numberOfTapsRequired = 2
    playerView.addGestureRecognizer(double)
    single.require(toFail: double)

    if playbackContext.options.tripleTapSeekSec > 0 {
      let triple = UITapGestureRecognizer(target: self, action: #selector(handleSeekTap(_:)))
      triple.numberOfTapsRequired = 3
      playerView.addGestureRecognizer(triple)
      double.require(toFail: triple)
    }
  }

  private func applySkipRanges() {
    if let op = playbackContext.options.op {
      scrubber.opRange = (op.start, op.end)
    }
    if let ed = playbackContext.options.ed {
      scrubber.edRange = (ed.start, ed.end)
    }
  }

  // MARK: - Observers

  private func installObservers() {
    let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
    timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) {
      [weak self] time in
      self?.handleTime(time.seconds)
    }

    if let item = player.currentItem {
      startupBufferObserver = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] item, _ in
        DispatchQueue.main.async { self?.startWhenBuffered(item) }
      }
      itemStatusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
        guard let self else { return }
        switch item.status {
        case .readyToPlay:
          NSLog("[Saizen] custom AVPlayerItem readyToPlay")
          NowPlayingSession.shared.refresh(from: self.player)
          self.applyCaptionPolicyIfNeeded()
          let resume = self.fallbackPosition ?? self.playbackContext.options.resumeSec
          if self.fallbackPosition != nil {
            self.fallbackPosition = nil
            self.didResume = false
          }
          if !self.didResume, resume > 0, resume < item.duration.seconds {
            self.didResume = true
            self.seek(to: resume)
            return
          }
          if self.wantsPlayback, !self.userPaused, !self.requestedBufferedPlayback {
            self.player.play()
            self.startWhenBuffered(item)
          }
        case .failed:
          DispatchQueue.main.async { self.recoverFailure(item) }
        default:
          break
        }
      }

      endObserver = NotificationCenter.default.addObserver(
        forName: .AVPlayerItemDidPlayToEndTime,
        object: item,
        queue: .main
      ) { [weak self] _ in
        self?.handlePlaybackEnded()
      }
    }

    rateObserver = player.observe(\.rate, options: [.new]) { [weak self] player, _ in
      guard let self else { return }
      if player.rate > 0 {
        self.userPaused = false
        self.wantsPlayback = true
        self.updatePlayPauseButton(playing: true)
        return
      }
      guard self.hasStartedPlaying else { return }
      guard !self.audioInterrupted, !self.isRotating, !self.isSeeking else { return }
      if player.timeControlStatus == .paused, player.reasonForWaitingToPlay == nil {
        self.userPaused = true
        self.wantsPlayback = false
        self.updatePlayPauseButton(playing: false)
        self.showChrome(persistent: true)
      }
    }

    timeControlObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
      guard let self else { return }
      if player.timeControlStatus != .waitingToPlayAtSpecifiedRate {
        self.stallCheck?.cancel()
        self.stallCheck = nil
      }
      switch player.timeControlStatus {
      case .playing:
        self.requestedBufferedPlayback = false
        self.bufferingLabel.isHidden = true
        self.hasStartedPlaying = true
        self.userPaused = false
        self.wantsPlayback = true
        self.updatePlayPauseButton(playing: true)
        self.scheduleHideChrome()
      case .waitingToPlayAtSpecifiedRate:
        self.bufferingLabel.isHidden = false
        if let item = player.currentItem { self.startWhenBuffered(item) }
        if self.hasStartedPlaying, self.qualityMode == .low {
          player.currentItem?.preferredPeakBitRate = 180_000
          player.currentItem?.preferredMaximumResolution = CGSize(width: 426, height: 240)
        }
        guard self.stallCheck == nil else { return }
        self.stallCheck = Task { @MainActor [weak self] in
          let observed = self?.player.currentItem?.accessLog()?.events.last?.observedBitrate ?? 0
          let delay = PlaybackNetworkPolicy.recoveryDelay(observed: observed)
          try? await Task.sleep(for: .seconds(delay))
          guard !Task.isCancelled, let self, self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
          if self.player.currentTime().seconds > 0, self.qualityMode != .best, !self.triedFallback {
            self.triedFallback = true
            await self.recoverVariant()
          }
          try? await Task.sleep(for: .seconds(12 - delay))
          guard !Task.isCancelled, self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
          self.offerRecovery()
        }
        self.wantsPlayback = true
        self.userPaused = false
      case .paused:
        self.bufferingLabel.isHidden = true
        self.updatePlayPauseButton(playing: false)
      @unknown default:
        break
      }
    }

    interruptionObserver = NotificationCenter.default.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main
    ) { [weak self] note in
      self?.handleInterruption(note)
    }
  }

  private func handleTime(_ pos: Double) {
    guard pos.isFinite else { return }
    NowPlayingSession.shared.refresh(from: player)
    updateSubtitle(at: pos)
    let dur = player.currentItem?.duration.seconds ?? .nan
    if !isSeeking {
      scrubber.currentTime = pos
      if dur.isFinite, dur > 0 {
        scrubber.duration = dur
        durationLabel.text = Self.formatSec(dur)
      }
      timeLabel.text = Self.formatSec(pos)
    }

    if let range = player.currentItem?.loadedTimeRanges.last?.timeRangeValue,
       dur.isFinite, dur > 0 {
      let end = CMTimeGetSeconds(range.start) + CMTimeGetSeconds(range.duration)
      if end.isFinite {
        scrubber.bufferedFraction = min(1, max(0, end / dur))
      }
    }

    if let item = player.currentItem, pos < lastNetworkSample || pos >= lastNetworkSample + 1 {
      lastNetworkSample = pos
      let end = item.loadedTimeRanges.first { $0.timeRangeValue.containsTime(player.currentTime()) }?.timeRangeValue.end.seconds ?? pos
      let buffered = max(0, end - pos)
      bufferedSeconds = Int(buffered)
      let rate = item.accessLog()?.events.last?.observedBitrate ?? 0
      let limit = networkPolicy.limit(mode: qualityMode, observed: rate, buffer: buffered, playing: hasStartedPlaying)
      if item.preferredPeakBitRate != limit { item.preferredPeakBitRate = limit }
      if qualityMode == .low, limit > 0, limit <= 220_000 {
        item.preferredMaximumResolution = CGSize(width: 426, height: 240)
      } else {
        item.preferredMaximumResolution = .zero
      }
      let height = item.presentationSize.height
      if height.isFinite, height > 0 {
        let label = "\(Int(height))p"
        episodeLabel.text = ["Episode \(playbackContext.episode)", label, "\(bufferedSeconds) s buffered"]
          .compactMap { $0 }.joined(separator: " · ")
        qualityButton.accessibilityValue = "\(qualityMode.rawValue), \(label)"
      }
    }
    updateSkipUI(at: pos)

    if playbackContext.isValid, dur.isFinite, dur >= 30, !isSeeking, pos > 0 {
      PlaybackProgressReporter.shared.emit(
        anilistId: playbackContext.anilistId,
        episode: playbackContext.episode,
        idMal: playbackContext.idMal,
        positionSec: pos,
        durationSec: dur
      )
    }
  }

  private func handleInterruption(_ note: Notification) {
    guard
      let info = note.userInfo,
      let typeVal = info[AVAudioSessionInterruptionTypeKey] as? UInt,
      let type = AVAudioSession.InterruptionType(rawValue: typeVal)
    else { return }

    switch type {
    case .began:
      audioInterrupted = true
    case .ended:
      audioInterrupted = false
      let optsVal = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
      let opts = AVAudioSession.InterruptionOptions(rawValue: optsVal)
      let shouldResume = opts.contains(.shouldResume) || wantsPlayback
      if shouldResume, !userPaused {
        wantsPlayback = true
        SaizenPlaybackAudio.activate()
        player.play()
      }
    @unknown default:
      break
    }
  }

  private func startWhenBuffered(_ item: AVPlayerItem) {
    guard player.currentItem === item, item.status != .failed,
          player.timeControlStatus == .waitingToPlayAtSpecifiedRate,
          !requestedBufferedPlayback, !isSeeking, !userPaused, wantsPlayback,
          fallbackPosition == nil, didResume || playbackContext.options.resumeSec == 0,
          !bufferAhead, qualityMode != .best, !didNotify, !audioInterrupted,
          let asset = item.asset as? AVURLAsset, !asset.url.isFileURL,
          let range = item.loadedTimeRanges.first(where: { $0.timeRangeValue.containsTime(player.currentTime()) }) else { return }
    let position = player.currentTime().seconds
    let minimumLead = position > 0 ? 3.0 : 1.5
    guard range.timeRangeValue.end.seconds - position >= minimumLead else { return }
    requestedBufferedPlayback = true
    player.playImmediately(atRate: rates[rateIndex])
  }

  private func recoverFailure(_ item: AVPlayerItem) {
    guard player.currentItem === item, !didNotify else { return }
    let error = item.error as NSError?
    guard !retriedTimeout, wantsPlayback, !userPaused, !audioInterrupted,
          error?.domain == NSURLErrorDomain, error?.code == NSURLErrorTimedOut,
          let asset = item.asset as? AVURLAsset, !asset.url.isFileURL else {
      offerRecovery()
      return
    }
    retriedTimeout = true
    let position = player.currentTime().seconds
    replaceStream(url: asset.url, position: position.isFinite && position > 0 ? position : nil)
  }

  @MainActor
  private func recoverVariant() async {
    guard let item = player.currentItem, let asset = item.asset as? AVURLAsset,
          asset.url.pathExtension.lowercased() == "m3u8" else { return }
    var request = URLRequest(url: asset.url, timeoutInterval: 4)
    for (key, value) in subtitleHeaders { request.setValue(value, forHTTPHeaderField: key) }
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse, http.statusCode == 200,
          http.url?.host == asset.url.host, data.count < 512_000,
          let playlist = String(data: data, encoding: .utf8),
          let url = PlaybackNetworkPolicy.fallbackVariant(in: playlist, base: asset.url),
          !Task.isCancelled, player.currentItem === item, !didNotify,
          player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
    let position = player.currentTime().seconds
    guard position.isFinite, position > 0 else { return }
    NSLog("[Saizen] Trying a lower bitrate at %.1f seconds", position)
    replaceStream(url: url, position: position)
  }

  private func replaceStream(url: URL, position: Double?) {
    fallbackPosition = position
    requestedBufferedPlayback = false
    lastNetworkSample = -1
    networkPolicy = PlaybackNetworkPolicy()
    let replacement = AVPlayerItem(asset: AVURLAsset(
      url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": subtitleHeaders]
    ))
    tearDownObservers()
    stallCheck = nil
    player.replaceCurrentItem(with: replacement)
    configureBuffer()
    replacement.preferredPeakBitRate = networkPolicy.limit(
      mode: qualityMode, observed: 0, buffer: 0, playing: false
    )
    installLegibleOutput()
    installObservers()
    player.play()
  }

  private func offerRecovery() {
    guard playbackContext.isValid, !didHandleEnded, presentedViewController == nil, view.window != nil else { return }
    let alert = UIAlertController(title: "Playback interrupted", message: playbackContext.options.sourceLabel, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "Try another source", style: .default) { [weak self] _ in
      guard let self else { return }
      let context = self.playbackContext
      self.dismiss(animated: true) {
        PlaybackProgressReporter.shared.emitPlayerAction(
          "retrySource", anilistId: context.anilistId, episode: context.episode
        )
      }
    })
    if player.currentItem?.status == .failed {
      alert.addAction(UIAlertAction(title: "Close", style: .cancel) { [weak self] _ in
        self?.dismiss(animated: true)
      })
    } else {
      alert.addAction(UIAlertAction(title: "Keep waiting", style: .cancel))
    }
    present(alert, animated: true)
  }

  private func handlePlaybackEnded() {
    guard !didHandleEnded else { return }
    didHandleEnded = true
    let duration = player.currentItem?.duration.seconds ?? 0
    if duration.isFinite, duration >= 30 {
      PlaybackProgressReporter.shared.resetThrottle()
      handleTime(duration)
    }
    updatePlayPauseButton(playing: false)
    showChrome(persistent: true)
    guard playbackContext.options.autoplayNext,
          playbackContext.options.hasNextEpisode,
          playbackContext.isValid
    else { return }
    let episode = playbackContext.episode + 1
    let alert = UIAlertController(title: "Episode \(episode) in 5 seconds", message: nil, preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
      self?.countdown?.cancel()
      self?.wantsPlayback = false
    })
    alert.addAction(UIAlertAction(title: "Play now", style: .default) { [weak self] _ in
      self?.countdown?.cancel()
      self?.nextEpisodeTapped()
    })
    present(alert, animated: true)
    countdown = Task { @MainActor [weak self, weak alert] in
      for remaining in (0..<5).reversed() {
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled, let alert, let self, self.presentedViewController === alert else { return }
        if remaining == 0 {
          alert.dismiss(animated: true) { [weak self] in self?.nextEpisodeTapped() }
        } else {
          alert.title = "Episode \(episode) in \(remaining) s"
        }
      }
    }
  }

  // MARK: - Skip

  private func updateSkipUI(at t: Double) {
    let opts = playbackContext.options
    if let op = opts.op, t < op.start { didAutoSkipOp = false }
    if let ed = opts.ed, t < ed.start { didAutoSkipEd = false }

    if let op = opts.op, op.contains(t) {
      activeSkipKind = "op"
      activeSkipEnd = op.end
      let remaining = max(1, Int((op.end - t).rounded(.up)))
      applySkipButtonStyle(seconds: remaining, title: "Skip Opening")
      skipSegmentButton.isHidden = false
      if opts.autoSkipOpEd, !didAutoSkipOp {
        didAutoSkipOp = true
        skipSegmentButton.isHidden = true
        activeSkipKind = nil
        activeSkipEnd = nil
        seek(to: op.end)
      }
      return
    }
    if let ed = opts.ed, ed.contains(t) {
      activeSkipKind = "ed"
      activeSkipEnd = ed.end
      let remaining = max(1, Int((ed.end - t).rounded(.up)))
      applySkipButtonStyle(seconds: remaining, title: "Skip Ending")
      skipSegmentButton.isHidden = false
      if opts.autoSkipOpEd, !didAutoSkipEd {
        didAutoSkipEd = true
        skipSegmentButton.isHidden = true
        activeSkipKind = nil
        activeSkipEnd = nil
        seek(to: ed.end)
      }
      return
    }
    activeSkipKind = nil
    activeSkipEnd = nil
    skipSegmentButton.isHidden = true
  }

  @objc private func skipSegmentTapped() {
    guard let kind = activeSkipKind else { return }
    let opts = playbackContext.options
    if kind == "op", let op = opts.op {
      didAutoSkipOp = true
      seek(to: op.end)
    } else if kind == "ed", let ed = opts.ed {
      didAutoSkipEd = true
      seek(to: ed.end)
    }
    activeSkipKind = nil
    activeSkipEnd = nil
    skipSegmentButton.isHidden = true
  }

  // MARK: - Actions

  @objc private func closeTapped() {
    dismiss(animated: true)
  }

  @objc private func nextEpisodeTapped() {
    guard playbackContext.isValid, playbackContext.options.hasNextEpisode else { return }
    let context = playbackContext
    dismiss(animated: true) {
      PlaybackProgressReporter.shared.emitPlayerAction(
        "nextEpisode", anilistId: context.anilistId, episode: context.episode
      )
    }
  }

  @objc private func aspectTapped() {
    aspectFill.toggle()
    aspectButton.accessibilityLabel = aspectFill ? "Fit to screen" : "Fill screen"
    playerView.playerLayer.videoGravity = aspectFill ? .resizeAspectFill : .resizeAspect
    let name = aspectFill ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
    aspectButton.setImage(UIImage(systemName: name, withConfiguration: symbolConfig(14, .medium)), for: .normal)
    showChrome(persistent: player.rate == 0)
  }

  @objc private func togglePlay() {
    if player.rate > 0 {
      userPaused = true
      wantsPlayback = false
      player.pause()
      updatePlayPauseButton(playing: false)
      showChrome(persistent: true)
    } else {
      userPaused = false
      wantsPlayback = true
      SaizenPlaybackAudio.activate()
      player.play()
      updatePlayPauseButton(playing: true)
      scheduleHideChrome()
    }
  }

  @objc private func skipBack10() { seekBy(-10) }
  @objc private func skipForward10() { seekBy(10) }

  @objc private func handleSeekTap(_ gr: UITapGestureRecognizer) {
    guard playbackContext.options.gestureSeekEnabled else { return }
    let x = gr.location(in: playerView).x
    let left = x < playerView.bounds.width / 2
    let taps = gr.numberOfTapsRequired
    let sec: Double
    if taps >= 3 {
      sec = Double(playbackContext.options.tripleTapSeekSec)
    } else {
      sec = Double(playbackContext.options.doubleTapSeekSec)
    }
    let delta = left ? -sec : sec
    seekBy(delta)
    flashSeek(amount: delta, left: left)
  }

  private func configureBuffer() {
    player.currentItem?.preferredForwardBufferDuration = bufferAhead ? 45 : 12
  }

  @objc private func qualityTapped() {
    let sheet = UIAlertController(
      title: "Streaming quality", message: "\(bufferedSeconds) seconds buffered", preferredStyle: .actionSheet
    )
    for mode in PlaybackNetworkPolicy.Mode.allCases {
      let title = mode.rawValue + (mode == qualityMode ? " ✓" : "")
      sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
        guard let self else { return }
        self.qualityMode = mode
        self.qualityButton.accessibilityValue = mode.rawValue
        self.networkPolicy = PlaybackNetworkPolicy()
        self.player.currentItem?.preferredMaximumResolution = .zero
        self.lastNetworkSample = -1
        self.player.currentItem?.preferredPeakBitRate = self.networkPolicy.limit(
          mode: mode, observed: 0, buffer: 0, playing: false
        )
      })
    }
    let bufferTitle = bufferAhead ? "Buffer ahead ✓" : "Buffer ahead"
    sheet.addAction(UIAlertAction(title: bufferTitle, style: .default) { [weak self] _ in
      guard let self else { return }
      self.bufferAhead.toggle()
      self.configureBuffer()
    })
    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    sheet.popoverPresentationController?.sourceView = qualityButton
    sheet.popoverPresentationController?.sourceRect = qualityButton.bounds
    present(sheet, animated: true)
    showChrome(persistent: true)
  }

  @objc private func speedTapped() {
    let sheet = UIAlertController(title: "Playback speed", message: nil, preferredStyle: .actionSheet)
    for (i, rate) in rates.enumerated() {
      let label = String(format: "%g×", rate)
      let mark = i == rateIndex ? " ✓" : ""
      sheet.addAction(UIAlertAction(title: label + mark, style: .default) { [weak self] _ in
        guard let self else { return }
        self.rateIndex = i
        self.player.rate = self.wantsPlayback && !self.userPaused ? rate : 0
        if self.wantsPlayback, !self.userPaused {
          self.player.play()
          self.player.rate = rate
        }
        self.speedButton.setTitle(label, for: .normal)
        self.speedButton.accessibilityValue = label
      })
    }
    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    if let pop = sheet.popoverPresentationController {
      pop.sourceView = speedButton
      pop.sourceRect = speedButton.bounds
    }
    present(sheet, animated: true)
    showChrome(persistent: true)
  }

  @objc private func captionsTapped() {
    let items = captionMenuItems()
    guard items.count > 1 else { return }
    let sheet = UIAlertController(title: "Captions", message: nil, preferredStyle: .actionSheet)
    for item in items {
      let mark = item.kind == selectedCaptionKind ? " ✓" : ""
      sheet.addAction(UIAlertAction(title: item.title + mark, style: .default) { [weak self] _ in
        guard let self else { return }
        self.userPickedCaption = true
        self.applyCaptionKind(item.kind)
      })
    }
    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    if let pop = sheet.popoverPresentationController {
      pop.sourceView = captionsButton
      pop.sourceRect = captionsButton.bounds
    }
    present(sheet, animated: true)
    showChrome(persistent: true)
  }

  @objc private func toggleChrome() {
    if chromeVisible {
      hideChrome()
    } else {
      showChrome(persistent: player.rate == 0)
    }
  }

  private func seekBy(_ delta: Double) {
    let pos = player.currentTime().seconds
    guard pos.isFinite else { return }
    seek(to: max(0, pos + delta))
  }

  private func seek(to seconds: Double) {
    let t = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
    isSeeking = true
    player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
      guard let self else { return }
      self.isSeeking = false
      if finished, self.wantsPlayback, !self.userPaused {
        self.player.play()
        let rate = self.rates[self.rateIndex]
        if rate != 1.0 { self.player.rate = rate }
      }
    }
  }

  private func flashSeek(amount: Double, left: Bool) {
    seekFlashWorkItem?.cancel()
    seekFlashLabel.text = String(format: "%@%.0fs", amount < 0 ? "" : "+", amount)
    seekFlashLabel.isHidden = false
    seekFlashLabel.alpha = 1
    seekFlashLeading?.isActive = left
    seekFlashTrailing?.isActive = !left
    let work = DispatchWorkItem { [weak self] in
      UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2) {
        self?.seekFlashLabel.alpha = 0
      } completion: { _ in
        self?.seekFlashLabel.isHidden = true
      }
    }
    seekFlashWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
  }

  private func updatePlayPauseButton(playing: Bool) {
    playPauseButton.setImage(
      UIImage(systemName: playing ? "pause.fill" : "play.fill", withConfiguration: symbolConfig(20, .semibold)),
      for: .normal
    )
    playPauseButton.accessibilityLabel = playing ? "Pause" : "Play"
  }

  // MARK: - Chrome visibility

  private func showChrome(persistent: Bool) {
    hideChromeWorkItem?.cancel()
    chromeVisible = true
    chrome.isHidden = false
    UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2) {
      self.chrome.alpha = 1
      self.updateSubtitleAnchor(chromeVisible: true)
      self.view.layoutIfNeeded()
    }
    if !persistent, player.rate > 0 {
      scheduleHideChrome()
    }
  }

  private func hideChrome() {
    hideChromeWorkItem?.cancel()
    chromeVisible = false
    UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25) {
      self.chrome.alpha = 0
      self.updateSubtitleAnchor(chromeVisible: false)
      self.view.layoutIfNeeded()
    }
  }

  private func scheduleHideChrome() {
    hideChromeWorkItem?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.player.rate > 0, !self.userPaused, !UIAccessibility.isVoiceOverRunning else { return }
      self.hideChrome()
    }
    hideChromeWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
  }

  // MARK: - Teardown

  private func tearDownObservers() {
    hideChromeWorkItem?.cancel()
    seekFlashWorkItem?.cancel()
    if let timeObserver {
      player.removeTimeObserver(timeObserver)
    }
    timeObserver = nil
    if let endObserver {
      NotificationCenter.default.removeObserver(endObserver)
    }
    endObserver = nil
    if let interruptionObserver {
      NotificationCenter.default.removeObserver(interruptionObserver)
    }
    interruptionObserver = nil
    rateObserver?.invalidate()
    rateObserver = nil
    timeControlObserver?.invalidate()
    timeControlObserver = nil
    itemStatusObserver?.invalidate()
    itemStatusObserver = nil
    startupBufferObserver?.invalidate()
    startupBufferObserver = nil
    if let item = player.currentItem, let legibleOutput {
      item.remove(legibleOutput)
    }
    legibleOutput = nil
  }

  private func notifyDismiss() {
    guard !didNotify else { return }
    didNotify = true
    wantsPlayback = false
    player.pause()
    tearDownObservers()
    NowPlayingSession.shared.tearDown()
    onDismiss?()
  }

  // MARK: - Captions

  private var cachedSubtitle: URL? {
    guard playbackContext.isValid, !playbackContext.options.isIncognito else { return nil }
    return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
      .appendingPathComponent("saizen-\(playbackContext.anilistId)-\(playbackContext.episode).vtt")
  }

  private var effectiveSidecarTracks: [SidecarSubtitle] {
    if !subtitleTracks.isEmpty { return subtitleTracks }
    if let subtitleURL {
      return [SidecarSubtitle(url: subtitleURL, label: "English", language: "en")]
    }
    if let cache = cachedSubtitle, FileManager.default.fileExists(atPath: cache.path) {
      return [SidecarSubtitle(url: cache, label: "Saved subtitles", language: nil)]
    }
    return []
  }

  private func captionMenuItems() -> [SaizenCaptionMenuItem] {
    SaizenCaptionPolicy.menu(
      sidecarTracks: effectiveSidecarTracks,
      embeddedOptions: embeddedOptions
    )
  }

  private func refreshCaptionsButton() {
    let items = captionMenuItems()
    captionsButton.isHidden = items.count <= 1
    captionsButton.accessibilityValue = items.first { $0.kind == selectedCaptionKind }?.title
    let symbol = selectedCaptionKind == .off ? "captions.bubble" : "captions.bubble.fill"
    captionsButton.setImage(UIImage(systemName: symbol, withConfiguration: symbolConfig(16, .medium)), for: .normal)
  }

  private func updateSubtitleAnchor(chromeVisible: Bool) {
    subtitleBottomChrome?.isActive = chromeVisible
    subtitleBottomHidden?.isActive = !chromeVisible
  }

  private func applyInitialSidecarIfSafe() {
    let hint = SaizenCaptionPolicy.hint(fromStreamTitle: streamTitle)
    guard hint != .hard else {
      selectedCaptionKind = .off
      refreshCaptionsButton()
      NSLog("[Saizen] captions default Off — stream looks hard-subbed")
      return
    }
    let tracks = effectiveSidecarTracks
    guard let first = tracks.first else {
      refreshCaptionsButton()
      return
    }
    applyCaptionKind(.sidecar(first.url))
  }

  private func applyCaptionPolicyIfNeeded() {
    Task { @MainActor [weak self] in
      guard let self else { return }
      self.embeddedOptions = await self.loadEmbeddedOptions()
      self.refreshCaptionsButton()
      if self.userPickedCaption { return }
      let kind = SaizenCaptionPolicy.defaultKind(
        hint: SaizenCaptionPolicy.hint(fromStreamTitle: self.streamTitle),
        sidecarTracks: self.effectiveSidecarTracks,
        embeddedOptions: self.embeddedOptions
      )
      self.applyCaptionKind(kind)
    }
  }

  private func applyCaptionKind(_ kind: SaizenCaptionMenuItem.Kind) {
    selectedCaptionKind = kind
    switch kind {
    case .off:
      clearSidecarCues()
      disableEmbeddedCaptions()
      NSLog("[Saizen] captions Off")
    case .sidecar(let url):
      disableEmbeddedCaptions()
      loadSidecarCues(from: url)
    case .embedded(let index):
      clearSidecarCues()
      Task { @MainActor [weak self] in
        await self?.selectEmbeddedCaption(index: index)
      }
    }
    refreshCaptionsButton()
  }

  private func clearSidecarCues() {
    subtitleLoadTask?.cancel()
    subtitleCues = []
    setCaptionText(nil)
  }

  private func setCaptionText(_ text: String?) {
    let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !trimmed.isEmpty else {
      subtitleLabel.isHidden = true
      subtitleLabel.attributedText = nil
      subtitleLabel.text = nil
      return
    }
    subtitleLabel.attributedText = Self.captionAttributedString(trimmed)
    subtitleLabel.isHidden = false
  }

  private static func captionAttributedString(_ text: String) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineSpacing = 2
    return NSAttributedString(string: text, attributes: [
      .font: UIFont.systemFont(ofSize: 18, weight: .semibold),
      .foregroundColor: UIColor.white,
      .strokeColor: UIColor.black,
      .strokeWidth: -2.4,
      .paragraphStyle: paragraph
    ])
  }

  private func disableEmbeddedCaptions() {
    guard let item = player.currentItem else { return }
    Task { @MainActor [weak item] in
      guard let item else { return }
      do {
        if let group = try await item.asset.loadMediaSelectionGroup(for: .legible) {
          item.select(nil, in: group)
        }
      } catch {}
    }
  }

  private func installLegibleOutput() {
    guard let item = player.currentItem else { return }
    if let existing = legibleOutput {
      item.remove(existing)
    }
    let output = AVPlayerItemLegibleOutput()
    output.suppressesPlayerRendering = true
    output.advanceIntervalForDelegateInvocation = 0.2
    output.setDelegate(self, queue: .main)
    item.add(output)
    legibleOutput = output
  }

  func legibleOutput(
    _: AVPlayerItemLegibleOutput,
    didOutputAttributedStrings strings: [NSAttributedString],
    nativeSampleBuffers _: [Any],
    forItemTime _: CMTime
  ) {
    guard case .embedded = selectedCaptionKind else { return }
    let text = strings
      .map { $0.string.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
      .joined(separator: "\n")
    setCaptionText(text.isEmpty ? nil : text)
  }

  private func updateSubtitle(at seconds: Double) {
    guard case .sidecar = selectedCaptionKind else { return }
    guard !subtitleCues.isEmpty else { return }
    if let cue = subtitleCues.first(where: { seconds >= $0.start && seconds < $0.end }) {
      setCaptionText(cue.text)
    } else {
      setCaptionText(nil)
    }
  }

  @MainActor
  private func loadEmbeddedOptions() async -> [SaizenMediaOption] {
    guard let item = player.currentItem else { return [] }
    do {
      let characteristics = try await item.asset.load(.availableMediaCharacteristicsWithMediaSelectionOptions)
      guard characteristics.contains(.legible),
            let group = try await item.asset.loadMediaSelectionGroup(for: .legible),
            !group.options.isEmpty
      else {
        NSLog("[Saizen] HLS has no subtitle renditions")
        if effectiveSidecarTracks.isEmpty {
          discoverPlaylistSubtitlesIfNeeded()
        }
        return []
      }
      let names = group.options.map(\.displayName).joined(separator: ",")
      NSLog("[Saizen] HLS subtitle options count=%d names=%@", group.options.count, names)
      return group.options.map { option in
        var codes: [String] = []
        if let code = option.locale?.language.languageCode?.identifier {
          codes.append(code)
        }
        codes.append(option.displayName)
        return SaizenMediaOption(
          name: option.displayName,
          languageCodes: codes,
          isDefault: option == group.defaultOption,
          isForced: option.hasMediaCharacteristic(.containsOnlyForcedSubtitles)
        )
      }
    } catch {
      NSLog("[Saizen] HLS subtitle inspect failed: %@", error.localizedDescription)
      return []
    }
  }

  @MainActor
  private func selectEmbeddedCaption(index: Int) async {
    guard let item = player.currentItem else { return }
    do {
      guard let group = try await item.asset.loadMediaSelectionGroup(for: .legible),
            group.options.indices.contains(index)
      else { return }
      item.select(group.options[index], in: group)
      NSLog("[Saizen] selected HLS subtitle %@", group.options[index].displayName)
    } catch {
      NSLog("[Saizen] HLS subtitle select failed: %@", error.localizedDescription)
    }
  }

  /// Variant playlists often omit `#EXT-X-MEDIA`. Fetch the playlist ourselves
  /// and load a sidecar VTT if the master still lists one.
  private func discoverPlaylistSubtitlesIfNeeded() {
    guard effectiveSidecarTracks.isEmpty, subtitleCues.isEmpty else { return }
    if userPickedCaption, selectedCaptionKind == .off { return }
    guard let streamURL = (player.currentItem?.asset as? AVURLAsset)?.url else { return }
    var request = URLRequest(url: streamURL)
    for (key, value) in subtitleHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }
    playlistSubtitleTask?.cancel()
    playlistSubtitleTask = URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
      guard let self else { return }
      if let error {
        NSLog("[Saizen] HLS playlist inspect failed: %@", error.localizedDescription)
        return
      }
      guard let data, let text = String(data: data, encoding: .utf8) else { return }
      let preview = text
        .split(whereSeparator: \.isNewline)
        .prefix(18)
        .map { String($0).trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
        .joined(separator: " · ")
      NSLog("[Saizen] HLS playlist head %@", String(preview.prefix(500)))
      let tags = HLSSubtitleDiscovery.mediaTags(in: text)
      guard !tags.isEmpty else { return }
      let preferred = ["en", "eng", "english"]
      guard let tag = HLSSubtitleDiscovery.pick(tags, preferredLanguages: preferred),
            let url = HLSSubtitleDiscovery.resolve(uri: tag.uri, against: streamURL)
      else { return }
      NSLog("[Saizen] HLS playlist subtitle tag name=%@ uri=%@", tag.name, url.lastPathComponent)
      let ext = url.pathExtension.lowercased()
      guard ext == "vtt" || ext == "srt" else { return }
      DispatchQueue.main.async {
        self.applyCaptionKind(.sidecar(url))
      }
    }
    playlistSubtitleTask?.resume()
  }

  private func loadSidecarCues(from url: URL) {
    if url.isFileURL, url == cachedSubtitle, let text = try? String(contentsOf: url, encoding: .utf8) {
      subtitleCues = Self.parseSubtitleCues(text)
      return
    }
    guard url.scheme == "https" else { return }
    let cache = cachedSubtitle
    var request = URLRequest(url: url)
    for (key, value) in subtitleHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }
    if request.value(forHTTPHeaderField: "Referer") == nil,
       let streamURL = (player.currentItem?.asset as? AVURLAsset)?.url,
       let host = streamURL.host {
      request.setValue("https://\(host)/", forHTTPHeaderField: "Referer")
    }
    subtitleLoadTask?.cancel()
    subtitleLoadTask = URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
      let status = (response as? HTTPURLResponse)?.statusCode ?? -1
      guard let self, let data, let text = String(data: data, encoding: .utf8),
            status == 200 || status == 206
      else { return }
      let cues = Self.parseSubtitleCues(text)
      if let cache, !cues.isEmpty, data.count <= 2_000_000 {
        try? data.write(to: cache, options: [.atomic, .completeFileProtection])
      }
      DispatchQueue.main.async {
        guard case .sidecar(let current) = self.selectedCaptionKind, current == url else { return }
        self.subtitleCues = cues
        NSLog("[Saizen] subtitle cues loaded count=%d url=%@", cues.count, url.lastPathComponent)
      }
    }
    subtitleLoadTask?.resume()
  }

  /// WebVTT or SRT cues (timestamps + text; ignores NOTE/STYLE/regions).
  private static func parseSubtitleCues(_ raw: String) -> [(start: Double, end: Double, text: String)] {
    parseWebVTT(raw)
  }

  /// Minimal WebVTT cue parser (timestamps + text; ignores NOTE/STYLE/regions).
  private static func parseWebVTT(_ raw: String) -> [(start: Double, end: Double, text: String)] {
    var cues: [(start: Double, end: Double, text: String)] = []
    let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    let blocks = normalized.components(separatedBy: "\n\n")
    let arrow = "-->"
    for block in blocks {
      let lines = block.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
      guard let timingLine = lines.first(where: { $0.contains(arrow) }) else { continue }
      let parts = timingLine.components(separatedBy: arrow)
      guard parts.count >= 2,
            let start = parseVTTTimestamp(parts[0].trimmingCharacters(in: .whitespaces)),
            let end = parseVTTTimestamp(
              parts[1].split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
            )
      else { continue }
      let textLines = lines
        .drop(while: { !$0.contains(arrow) })
        .dropFirst()
        .map { $0.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression) }
        .filter { !$0.isEmpty }
      let text = textLines.joined(separator: "\n")
      guard !text.isEmpty else { continue }
      cues.append((start, end, text))
    }
    return cues
  }

  private static func parseVTTTimestamp(_ raw: String) -> Double? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let bits = trimmed.split(separator: ":").map(String.init)
    guard bits.count == 2 || bits.count == 3 else { return nil }
    let hours = bits.count == 3 ? Double(bits[0]) ?? 0 : 0
    let minutes = Double(bits[bits.count == 3 ? 1 : 0]) ?? 0
    let secParts = bits[bits.count == 3 ? 2 : 1].replacingOccurrences(of: ",", with: ".").split(separator: ".")
    let seconds = Double(secParts.first.map(String.init) ?? "0") ?? 0
    let frac: Double
    if secParts.count > 1 {
      let fracStr = String(secParts[1].prefix(3))
      let padded = fracStr.padding(toLength: 3, withPad: "0", startingAt: 0)
      frac = (Double(padded) ?? 0) / 1000
    } else {
      frac = 0
    }
    return hours * 3600 + minutes * 60 + seconds + frac
  }

  private static func formatSec(_ sec: Double) -> String {
    let total = max(0, Int(sec.rounded(.down)))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
      return String(format: "%d:%02d:%02d", h, m, s)
    }
    return String(format: "%d:%02d", m, s)
  }
}

// MARK: - Helpers

enum SaizenPlaybackAudio {
  static func activate() {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .moviePlayback, options: [])
      try session.setActive(true)
    } catch {
      NSLog("[Saizen] AVAudioSession activate failed: %@", error.localizedDescription)
    }
  }
}

private final class PlayerLayerView: UIView {
  override class var layerClass: AnyClass { AVPlayerLayer.self }
  var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// Chrome overlay that only intercepts hits on real controls.
private final class PassthroughChromeView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    return hit === self ? nil : hit
  }
}

private final class GradientFadeView: UIView {
  private let topHeavy: Bool

  init(topHeavy: Bool) {
    self.topHeavy = topHeavy
    super.init(frame: .zero)
    backgroundColor = .clear
    isOpaque = false
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) { fatalError() }

  override class var layerClass: AnyClass { CAGradientLayer.self }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let layer = layer as? CAGradientLayer else { return }
    layer.colors = topHeavy
      ? [UIColor.black.withAlphaComponent(0.55).cgColor, UIColor.clear.cgColor]
      : [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.62).cgColor]
    layer.locations = [0, 1]
  }
}
