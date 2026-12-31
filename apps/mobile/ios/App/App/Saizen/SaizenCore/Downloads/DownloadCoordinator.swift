import AVFoundation
import CoreMedia
import Foundation
import Network
import UniformTypeIdentifiers
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

public struct SaizenDownloadSettings: Codable {
  public var maxParallelDownloads: Int
  public var wifiOnly: Bool
  public var preferredQuality: String
  public var torrentPersist: Bool
  public var torrentStreamedDownload: Bool
  public var torrentSpeed: Int
  public var maxConns: Int

  public static let `default` = SaizenDownloadSettings(
    maxParallelDownloads: 2,
    wifiOnly: true,
    preferredQuality: "1080p",
    torrentPersist: false,
    torrentStreamedDownload: false,
    torrentSpeed: 0,
    maxConns: 100
  )
}

public struct SaizenDownloadRecord: Codable {
  public var id: String
  public var mediaId: Int
  public var episode: Int
  public var seriesTitle: String
  public var episodeTitle: String?
  public var poster: String?
  public var resolution: String?
  public var sourceLabel: String?
  public var seasonLabel: String
  public var source: String
  public var kind: String
  public var status: String
  public var progress: Double
  public var size: Int64
  public var downloaded: Int64
  public var speed: Int64
  public var error: String?
  public var hash: String
  public var name: String
  public var relativePath: String?
  /// Relative to the app container. AVFoundation owns this package, even with a custom download folder.
  public var managedAssetPath: String?
  public var date: TimeInterval
  public var files: Int
  /// Queued while Incognito Mode was on. Same download folder; filtered in UI when Incognito is off.
  public var isIncognito: Bool?
  /// Adult Mode / NSFW module download — filtered in UI when Adult Mode is off.
  public var isAdult: Bool?
  public var autoSave: Bool?
  /// HTTP headers for http/hls CDN downloads (Referer, User-Agent, etc.).
  public var headers: [String: String]?
}

private struct SaizenDownloadManifest: Codable {
  var settings: SaizenDownloadSettings
  var jobs: [SaizenDownloadRecord]
  var bookmark: Data?
  var folderDisplayPath: String?
}

public final class DownloadCoordinator: NSObject, URLSessionDownloadDelegate, AVAssetDownloadDelegate {
  public static let shared = DownloadCoordinator()

  private let lock = NSLock()
  private var manifest: SaizenDownloadManifest
  #if canImport(UIKit)
  private var engines: [String: LibtorrentEngine] = [:]
  #endif
  private var httpTasks: [Int: String] = [:]
  private var httpTaskByJobId: [String: URLSessionDownloadTask] = [:]
  private var hlsTasks: [Int: String] = [:]
  private var hlsTaskByJobId: [String: AVAssetDownloadTask] = [:]
  private var cancelFlags: Set<String> = []
  private var pausedFlags: Set<String> = []
  private var runningIds: Set<String> = []
  private var scopedRoot: URL?
  private var pathMonitor: NWPathMonitor?
  private var wifiAvailable = true
  private var confirmedWiFi = false
  private var bgSession: URLSession!
  private var assetSession: AVAssetDownloadURLSession!
  private var bgCompletions: [String: () -> Void] = [:]
  #if canImport(UIKit)
  private var audioPlayer: AVAudioPlayer?
  private var libraryServer: HTTPRangeServer?
  private var libraryStore: PieceStore?
  private var folderPickContinuation: CheckedContinuation<URL, Error>?
  #endif
  private var lastNotifAt = Date.distantPast
  private var lastNotifBody = ""
  private var lastEmitAt = Date.distantPast
  private var pendingEmitWorkItem: DispatchWorkItem?
  private var speedSamples: [String: (bytes: Int64, at: Date)] = [:]
  private let emitInterval: TimeInterval = 2.0

  public var onJobsUpdated: (([[String: Any]]) -> Void)?

  private override init() {
    manifest = SaizenDownloadManifest(settings: .default, jobs: [])
    super.init()
    loadManifest()
    restoreBookmark()
    sweepOrphanWorkDirs()
    #if os(macOS)
    let prefix = Bundle.main.bundleIdentifier ?? "app.saizen.mac"
    // macOS can defer background HTTP tasks before the first request. Keep
    // direct transfers in the app and restore unfinished jobs from the manifest.
    let cfg = URLSessionConfiguration.default
    cfg.urlCache = nil
    #else
    let prefix = "app.saizen"
    let cfg = URLSessionConfiguration.background(withIdentifier: prefix + ".downloads")
    cfg.sessionSendsLaunchEvents = true
    cfg.isDiscretionary = false
    #endif
    cfg.allowsCellularAccess = !manifest.settings.wifiOnly
    bgSession = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    let assetCfg = URLSessionConfiguration.background(withIdentifier: prefix + ".hls-downloads")
    assetCfg.sessionSendsLaunchEvents = true
    assetCfg.isDiscretionary = false
    assetCfg.allowsCellularAccess = !manifest.settings.wifiOnly
    // Keep HLS callbacks off the main thread so Cap/UI aren't starved by segment ticks.
    let hlsQueue = OperationQueue()
    hlsQueue.name = "app.saizen.hls-downloads"
    hlsQueue.qualityOfService = .utility
    hlsQueue.maxConcurrentOperationCount = 1
    assetSession = AVAssetDownloadURLSession(
      configuration: assetCfg,
      assetDownloadDelegate: self,
      delegateQueue: hlsQueue
    )
    startPathMonitor()
    purgeFailedJobs()
    purgeOrphanLibraryFiles()
    pumpQueue()
  }

  public func handleBackgroundSession(identifier: String, completionHandler: @escaping () -> Void) {
    lock.lock()
    bgCompletions[identifier] = completionHandler
    lock.unlock()
  }

  public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    guard let identifier = session.configuration.identifier else { return }
    DispatchQueue.main.async {
      self.lock.lock()
      let completion = self.bgCompletions.removeValue(forKey: identifier)
      self.lock.unlock()
      completion?()
    }
  }

  // MARK: - Settings / folder

  public func currentSettings() -> SaizenDownloadSettings {
    lock.lock(); defer { lock.unlock() }
    return manifest.settings
  }

  public func updateSettings(_ patch: [String: Any]) {
    lock.lock()
    if let n = patch["maxParallelDownloads"] as? Int {
      manifest.settings.maxParallelDownloads = min(3, max(1, n))
    }
    if let n = patch["maxParallelDownloads"] as? Double {
      manifest.settings.maxParallelDownloads = min(3, max(1, Int(n)))
    }
    if let v = patch["wifiOnly"] as? Bool {
      manifest.settings.wifiOnly = v
    }
    if let q = patch["preferredQuality"] as? String, !q.isEmpty {
      manifest.settings.preferredQuality = q
    }
    if let v = patch["torrentPersist"] as? Bool { manifest.settings.torrentPersist = v }
    if let v = patch["torrentStreamedDownload"] as? Bool { manifest.settings.torrentStreamedDownload = v }
    if let n = patch["torrentSpeed"] as? Int {
      manifest.settings.torrentSpeed = min(100, max(0, n))
    }
    if let n = patch["torrentSpeed"] as? Double {
      manifest.settings.torrentSpeed = min(100, max(0, Int(n.rounded())))
    }
    if let n = patch["maxConns"] as? Int {
      manifest.settings.maxConns = min(300, max(20, n))
    }
    if let n = patch["maxConns"] as? Double {
      manifest.settings.maxConns = min(300, max(20, Int(n.rounded())))
    }
    let wifiOnly = manifest.settings.wifiOnly
  #if canImport(UIKit)
    let speed = manifest.settings.torrentSpeed
    let conns = manifest.settings.maxConns
    let running = Array(engines.values)
  #endif
    lock.unlock()
    bgSession.configuration.allowsCellularAccess = !wifiOnly
    assetSession.configuration.allowsCellularAccess = !wifiOnly
    persist()
  #if canImport(UIKit)
    for engine in running {
      engine.applyTransferLimits(downloadMbps: speed, maxConns: conns)
    }
    SaizenPlayback.engine.applyTransferLimits()
  #endif
    pumpQueue()
  }

  public func folderPath() -> String {
    lock.lock(); defer { lock.unlock() }
    return manifest.folderDisplayPath ?? SaizenStorage.defaultDownloadsDir.path
  }

  #if canImport(UIKit)
  public func pickFolder(from presenter: UIViewController) async throws -> String {
    let url: URL = try await withCheckedThrowingContinuation { cont in
      DispatchQueue.main.async {
        self.folderPickContinuation = cont
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        presenter.present(picker, animated: true)
      }
    }
    try setFolder(url)
    return folderPath()
  }

  #endif
  public func resetFolder() throws -> String {
    lock.lock()
    manifest.bookmark = nil
    manifest.folderDisplayPath = SaizenStorage.defaultDownloadsDir.path
    lock.unlock()
    scopedRoot?.stopAccessingSecurityScopedResource()
    scopedRoot = nil
    persist()
    return folderPath()
  }

  #if canImport(UIKit)
  public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let url = urls.first else {
      folderPickContinuation?.resume(throwing: NSError(
        domain: "SaizenDownloads",
        code: 2,
        userInfo: [NSLocalizedDescriptionKey: "No folder was selected"]
      ))
      folderPickContinuation = nil
      return
    }
    folderPickContinuation?.resume(returning: url)
    folderPickContinuation = nil
  }

  public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    folderPickContinuation?.resume(throwing: NSError(
      domain: "SaizenDownloads",
      code: 1,
      userInfo: [NSLocalizedDescriptionKey: "Folder picker cancelled"]
    ))
    folderPickContinuation = nil
  }

  #else
  public func chooseFolder(_ url: URL) throws {
    guard records().isEmpty else { throw CocoaError(.fileWriteNoPermission) }
    try setFolder(url)
  }
  #endif
  // MARK: - Queue

  public func enqueue(options: [String: Any]) throws -> String {
    let source = (options["source"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !source.isEmpty else {
      throw NSError(domain: "SaizenDownloads", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing source"])
    }
    let mediaId = intVal(options["mediaId"])
    let episode = intVal(options["episode"])
    let seriesTitle = Self.sanitize((options["seriesTitle"] as? String) ?? "Anime")
    let rawSeason = (options["seasonLabel"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let seasonLabel = rawSeason.isEmpty ? "Season 1" : Self.sanitize(rawSeason)
    let id = UUID().uuidString
    let kind = Self.resolveKind(source: source, explicit: options["kind"] as? String)
    let headers = Self.parseHeaders(options["headers"])
    let record = SaizenDownloadRecord(
      id: id,
      mediaId: mediaId,
      episode: episode,
      seriesTitle: seriesTitle,
      episodeTitle: options["episodeTitle"] as? String,
      poster: options["poster"] as? String,
      resolution: options["resolution"] as? String,
      sourceLabel: options["sourceLabel"] as? String,
      seasonLabel: seasonLabel,
      source: source,
      kind: kind,
      status: "queued",
      progress: 0,
      size: 0,
      downloaded: 0,
      speed: 0,
      error: nil,
      hash: "",
      name: options["sourceLabel"] as? String ?? source,
      relativePath: nil,
      date: Date().timeIntervalSince1970,
      files: 1,
      isIncognito: (options["isIncognito"] as? Bool) ?? false,
      isAdult: (options["isAdult"] as? Bool) ?? false,
      autoSave: options["autoSave"] as? Bool,
      headers: headers.isEmpty ? nil : headers
    )
    lock.lock()
    #if os(macOS)
    guard !manifest.jobs.contains(where: { $0.mediaId == mediaId && $0.episode == episode }) else {
      lock.unlock()
      throw NSError(domain: "SaizenDownloads", code: 8, userInfo: [NSLocalizedDescriptionKey: "Episode already saved or queued."])
    }
    #endif
    if record.autoSave == true {
      let duplicate = manifest.jobs.contains { $0.mediaId == mediaId && $0.episode == episode }
      guard confirmedWiFi, manifest.settings.wifiOnly, !duplicate, record.isAdult != true, record.isIncognito != true else {
        lock.unlock()
        throw NSError(domain: "SaizenDownloads", code: 6, userInfo: [NSLocalizedDescriptionKey: "Automatic save unavailable"])
      }
    }
    manifest.jobs.append(record)
    lock.unlock()
    persist()
    emit()
    requestNotificationPermission()
    pumpQueue()
    return id
  }

  public func records() -> [SaizenDownloadRecord] {
    lock.withLock { manifest.jobs }
  }

  public func queueSnapshot() -> [[String: Any]] {
    records().map { $0.asDict() }
  }

  public func librarySnapshot() -> [[String: Any]] {
    lock.lock()
    let jobs = manifest.jobs.filter { $0.status == "completed" }
    lock.unlock()
    return jobs.map { $0.asLibraryDict() }
  }

  public func pause(id: String) {
    lock.lock()
    pausedFlags.insert(id)
    if let idx = manifest.jobs.firstIndex(where: { $0.id == id }),
       manifest.jobs[idx].status == "downloading" || manifest.jobs[idx].status == "queued"
    {
      manifest.jobs[idx].status = "paused"
      manifest.jobs[idx].speed = 0
    }
    let httpTask = httpTaskByJobId[id]
    let hlsTask = hlsTaskByJobId[id]
    lock.unlock()
    // Torrent loop polls pausedFlags; HTTP/HLS must actually stop transferring.
    httpTask?.suspend()
    hlsTask?.suspend()
    persist()
    emit()
    updateKeepAlive()
  }

  public func resume(id: String) {
    lock.lock()
    pausedFlags.remove(id)
    cancelFlags.remove(id)
    let httpTask = httpTaskByJobId[id]
    let hlsTask = hlsTaskByJobId[id]
    let hasLiveTask = httpTask != nil || hlsTask != nil
    if let idx = manifest.jobs.firstIndex(where: { $0.id == id }),
       manifest.jobs[idx].status == "paused" || manifest.jobs[idx].status == "failed"
    {
      if hasLiveTask {
        manifest.jobs[idx].status = "downloading"
        runningIds.insert(id)
      } else {
        manifest.jobs[idx].status = "queued"
      }
      manifest.jobs[idx].error = nil
    }
    lock.unlock()
    persist()
    emit()
    if hasLiveTask {
      httpTask?.resume()
      hlsTask?.resume()
      updateKeepAlive()
    } else {
      pumpQueue()
    }
  }

  public func cancel(id: String) {
    lock.lock()
    cancelFlags.insert(id)
    pausedFlags.remove(id)
    runningIds.remove(id)
    let cancelled = manifest.jobs.first { $0.id == id && $0.status != "completed" }
    manifest.jobs.removeAll { $0.id == id && $0.status != "completed" }
    #if canImport(UIKit)
    let engine = engines[id]
    engines[id] = nil
    #endif
    let httpTask = httpTaskByJobId[id]
    httpTaskByJobId[id] = nil
    if let httpTask {
      httpTasks[httpTask.taskIdentifier] = nil
    }
    let hlsTask = hlsTaskByJobId[id]
    hlsTaskByJobId[id] = nil
    if let hlsTask {
      hlsTasks[hlsTask.taskIdentifier] = nil
    }
    lock.unlock()
    httpTask?.cancel()
    hlsTask?.cancel()
    if let cancelled, cancelled.managedAssetPath != nil, let url = resolvedFileURL(for: cancelled) {
      try? FileManager.default.removeItem(at: url)
    }
    #if canImport(UIKit)
    engine?.shutdownSession()
    #endif
    clearSpeedSample(id: id)
    removeWorkDir(id: id)
    persist()
    emit()
    pumpQueue()
    updateKeepAlive()
  }

  public func deleteLibrary(ids: [String]?) {
    let wanted = (ids ?? [])
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
    guard !wanted.isEmpty else { return }

    lock.lock()
    let targets = manifest.jobs.filter { wanted.contains($0.id) || wanted.contains($0.hash) }
    manifest.jobs.removeAll { wanted.contains($0.id) || wanted.contains($0.hash) }
    lock.unlock()
    for job in targets {
      if let url = resolvedFileURL(for: job) {
        try? FileManager.default.removeItem(at: url)
        if job.managedAssetPath == nil { removeEmptyParents(of: url) }
      }
      removeWorkDir(id: job.id)
    }
    sweepOrphanWorkDirs()
    persist()
    emit()
  }

  public func storageUsage() -> [String: Any] {
    let cache =
      SaizenStorage.directorySize(SaizenStorage.piecesDir)
      + SaizenStorage.directorySize(SaizenStorage.torrentsDir)
      + SaizenStorage.directorySize(SaizenStorage.cacheDir)
      + SaizenStorage.directorySize(SaizenStorage.downloadsWorkDir)
    let libraryRoot = activeRoot()
    lock.lock()
    let managedBytes = manifest.jobs.filter { $0.status == "completed" && $0.managedAssetPath != nil }
      .reduce(Int64(0)) { $0 + $1.size }
    lock.unlock()
    let library = SaizenStorage.directorySize(libraryRoot) + managedBytes
    var free: Int64 = 0
    if let values = try? libraryRoot.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
       let bytes = values.volumeAvailableCapacityForImportantUsage
    {
      free = bytes
    }
    lock.lock()
    let wifi = confirmedWiFi && manifest.settings.wifiOnly
    lock.unlock()
    return ["libraryBytes": library, "cacheBytes": cache, "freeBytes": free, "wifiAvailable": wifi]
  }

  public func clearCache() {
    SaizenStorage.purgePlaybackData()
    purgeFailedJobs()
    purgeOrphanLibraryFiles()
    sweepOrphanWorkDirs()
    lock.lock()
    let active = Set(
      manifest.jobs
        .filter { $0.status == "downloading" || $0.status == "queued" || $0.status == "paused" }
        .map(\.id)
    )
    lock.unlock()
    if active.isEmpty {
      try? FileManager.default.removeItem(at: SaizenStorage.downloadsWorkDir)
      try? FileManager.default.createDirectory(at: SaizenStorage.downloadsWorkDir, withIntermediateDirectories: true)
    }
  }

  public func playLibraryItem(id: String, spawn: @escaping (URL, String, SaizenDownloadRecord) -> Void) throws {
    lock.lock()
    let job = manifest.jobs.first { $0.id == id && $0.status == "completed" }
    lock.unlock()
    guard let job, let fileURL = resolvedFileURL(for: job), FileManager.default.fileExists(atPath: fileURL.path) else {
      throw NSError(domain: "SaizenDownloads", code: 4, userInfo: [NSLocalizedDescriptionKey: "Download not found"])
    }
    // Offline HLS asset (.movpkg) — play local file URL with AVPlayer (no Range server).
    if job.kind == "hls" || fileURL.pathExtension.lowercased() == "movpkg" {
      spawn(fileURL, "avplayer", job)
      return
    }
  #if canImport(UIKit)
    libraryServer?.stop()
    let store = try PieceStore.openComplete(url: fileURL)
    libraryStore = store
    let server = HTTPRangeServer()
    libraryServer = server
    let type = fileURL.pathExtension.lowercased() == "mp4" ? "video/mp4" : "video/x-matroska"
    try server.start(store: store, contentType: type)
    guard let stream = server.streamURL() else {
      throw NSError(domain: "SaizenDownloads", code: 5, userInfo: [NSLocalizedDescriptionKey: "No stream URL"])
    }
    let hint = fileURL.pathExtension.lowercased() == "mp4" ? "avplayer" : "vlc"
    spawn(stream, hint, job)
  #else
    spawn(fileURL, "avplayer", job)
  #endif
  }

  // MARK: - Internals

  private func pumpQueue() {
    lock.lock()
    let maxParallel = manifest.settings.maxParallelDownloads
    let wifiOnly = manifest.settings.wifiOnly
    let blocked = wifiOnly && !wifiAvailable
    let queued = manifest.jobs.filter {
      ($0.autoSave != true || (confirmedWiFi && wifiOnly)) &&
        ($0.status == "queued" || ($0.status == "downloading" && !runningIds.contains($0.id)))
    }
    let active = runningIds.count
    lock.unlock()

    if blocked {
      updateNotificationSummary()
      return
    }

    let slots = max(0, maxParallel - active)
    for job in queued.prefix(slots) {
      startJob(job)
    }
    updateKeepAlive()
    updateNotificationSummary()
  }

  private func startJob(_ job: SaizenDownloadRecord) {
    lock.lock()
    guard !runningIds.contains(job.id) else {
      lock.unlock()
      return
    }
    runningIds.insert(job.id)
    cancelFlags.remove(job.id)
    if let idx = manifest.jobs.firstIndex(where: { $0.id == job.id }) {
      manifest.jobs[idx].status = "downloading"
    }
    lock.unlock()
    persist()
    emit()

    switch job.kind {
    case "http":
      startHttp(job)
    case "hls":
      startHls(job)
    default:
  #if canImport(UIKit)
      startTorrent(job)
  #else
      fail(id: job.id, message: "Choose an HTTP or HLS source.")
  #endif
    }
  }

  private func startHttp(_ job: SaizenDownloadRecord) {
    guard let url = URL(string: job.source),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          url.host != nil
    else {
      fail(id: job.id, message: "Invalid HTTP(S) URL")
      return
    }
    var request = URLRequest(url: url)
    if let headers = job.headers {
      for (key, value) in headers {
        request.setValue(value, forHTTPHeaderField: key)
      }
    }
    let task = bgSession.downloadTask(with: request)
    lock.lock()
    httpTasks[task.taskIdentifier] = job.id
    httpTaskByJobId[job.id] = task
    lock.unlock()
    task.taskDescription = job.id
    task.resume()
  }

  private func startHls(_ job: SaizenDownloadRecord) {
    guard let url = URL(string: job.source),
          let scheme = url.scheme?.lowercased(),
          scheme == "http" || scheme == "https",
          url.host != nil
    else {
      fail(id: job.id, message: "Invalid HLS URL")
      return
    }
    var assetOptions: [String: Any] = [:]
    if let headers = job.headers, !headers.isEmpty {
      assetOptions["AVURLAssetHTTPHeaderFieldsKey"] = headers
    }
    let asset = AVURLAsset(url: url, options: assetOptions.isEmpty ? nil : assetOptions)
    let title = job.sourceLabel ?? "\(job.seriesTitle) Ep \(job.episode)"
    let configuration = AVAssetDownloadConfiguration(asset: asset, title: Self.sanitize(title))
    let task = assetSession.makeAssetDownloadTask(downloadConfiguration: configuration)
    lock.lock()
    hlsTasks[task.taskIdentifier] = job.id
    hlsTaskByJobId[job.id] = task
    lock.unlock()
    task.taskDescription = job.id
    task.resume()
  }

  #if canImport(UIKit)
  private func startTorrent(_ job: SaizenDownloadRecord) {
    let engine = LibtorrentEngine()
    lock.lock()
    engines[job.id] = engine
    lock.unlock()
    let jobDir = SaizenStorage.downloadsWorkDir.appendingPathComponent(job.id, isDirectory: true)
    let workDir = jobDir.appendingPathComponent("lt", isDirectory: true)
    let partial = jobDir.appendingPathComponent("download.part")
    Task {
      do {
        let result = try await engine.downloadFullFile(
          source: job.source,
          workDir: workDir,
          partialURL: partial,
          shouldCancel: { [weak self] in
            guard let self else { return true }
            self.lock.lock(); defer { self.lock.unlock() }
            return self.cancelFlags.contains(job.id)
          },
          isPaused: { [weak self] in
            guard let self else { return true }
            self.lock.lock(); defer { self.lock.unlock() }
            return self.pausedFlags.contains(job.id)
          },
          onProgress: { [weak self] progress, downloaded, total, speed in
            self?.updateProgress(id: job.id, progress: progress, downloaded: downloaded, total: total, speed: speed)
          }
        )
        try finalizeFile(jobId: job.id, from: partial, originalName: result.fileName, size: result.fileSize, hash: result.hash)
      } catch is CancellationError {
        self.finishCancelled(id: job.id)
      } catch {
        self.fail(id: job.id, message: error.localizedDescription)
      }
    }
  }

  #endif
  public func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    lock.lock()
    let id = httpTasks[downloadTask.taskIdentifier] ?? downloadTask.taskDescription
    lock.unlock()
    guard let id else { return }
    let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : 0
    let progress = total > 0 ? Double(totalBytesWritten) / Double(total) : 0
    let speed = measuredSpeed(id: id, downloaded: totalBytesWritten)
    updateProgress(id: id, progress: progress, downloaded: totalBytesWritten, total: total, speed: speed)
  }

  public func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    lock.lock()
    let id = httpTasks[downloadTask.taskIdentifier] ?? downloadTask.taskDescription
    httpTasks[downloadTask.taskIdentifier] = nil
    if let id { httpTaskByJobId[id] = nil }
    lock.unlock()
    guard let id else { return }
    lock.lock()
    let wasCancelled = cancelFlags.contains(id)
    lock.unlock()
    if wasCancelled {
      finishCancelled(id: id)
      return
    }
    do {
      switch try DownloadValidation.inspect(location, response: downloadTask.response) {
      case .hls:
        // Extensionless or redirected playlists must never become Library files.
        promoteToHLS(id: id)
      case .mp4:
        let size = try location.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let suggested = downloadTask.response?.suggestedFilename ?? "episode.mp4"
        let name = (suggested as NSString).deletingPathExtension + ".mp4"
        try finalizeFile(jobId: id, from: location, originalName: name, size: Int64(size), hash: id)
      }
    } catch {
      fail(id: id, message: error.localizedDescription)
    }
  }

  private func promoteToHLS(id: String) {
    lock.lock()
    guard let index = manifest.jobs.firstIndex(where: { $0.id == id }), !cancelFlags.contains(id) else {
      lock.unlock()
      return
    }
    manifest.jobs[index].kind = "hls"
    manifest.jobs[index].progress = 0
    manifest.jobs[index].downloaded = 0
    manifest.jobs[index].size = 0
    manifest.jobs[index].speed = 0
    let job = manifest.jobs[index]
    if job.status == "paused" { runningIds.remove(id) }
    lock.unlock()
    persist()
    emit()
    if job.status == "downloading" { startHls(job) }
  }

  public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    // Task identifiers are unique only within a session. A completed HTTP request
    // can even have the same number as the HLS task it just started.
    let isHLS = task is AVAssetDownloadTask
    let key = task.taskIdentifier
    lock.lock()
    let id = (isHLS ? hlsTasks.removeValue(forKey: key) : httpTasks.removeValue(forKey: key))
      ?? task.taskDescription
    if let id {
      if isHLS, hlsTaskByJobId[id] === task { hlsTaskByJobId[id] = nil }
      if !isHLS, httpTaskByJobId[id] === task { httpTaskByJobId[id] = nil }
    }
    let cancelled = id.map { cancelFlags.contains($0) } ?? false
    lock.unlock()
    if let id {
      if cancelled {
        finishCancelled(id: id)
      } else if let error {
        if (error as NSError).code != NSURLErrorCancelled { fail(id: id, message: error.localizedDescription) }
      } else if isHLS {
        finishHLS(id: id)
      }
    }
  }

  // MARK: - AVAssetDownloadDelegate (HLS)

  public func urlSession(
    _ session: URLSession,
    assetDownloadTask: AVAssetDownloadTask,
    didLoad timeRange: CMTimeRange,
    totalTimeRangesLoaded loadedTimeRanges: [NSValue],
    timeRangeExpectedToLoad: CMTimeRange
  ) {
    lock.lock()
    let id = hlsTasks[assetDownloadTask.taskIdentifier] ?? assetDownloadTask.taskDescription
    lock.unlock()
    guard let id else { return }
    var loaded: Double = 0
    for value in loadedTimeRanges {
      loaded += value.timeRangeValue.duration.seconds
    }
    let expected = timeRangeExpectedToLoad.duration.seconds
    let progress = expected > 0 ? min(1, loaded / expected) : 0
    // HLS offline packs have no reliable byte totals — progress fraction only.
    updateProgress(
      id: id,
      progress: progress,
      downloaded: 0,
      total: 0,
      speed: 0
    )
  }

  @available(iOS 18.0, *)
  public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, willDownloadTo location: URL) {
    rememberPackage(assetDownloadTask, location)
  }

  public func urlSession(_ session: URLSession, assetDownloadTask: AVAssetDownloadTask, didFinishDownloadingTo location: URL) {
    rememberPackage(assetDownloadTask, location)
  }

  private func rememberPackage(_ task: AVAssetDownloadTask, _ location: URL) {
    let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
    // iOS and macOS 27 hand over "/.nofollow/<real path>", which never matches the home folder.
    let marker = "/.nofollow/"
    let real = location.path.hasPrefix(marker)
      ? URL(fileURLWithPath: String(location.path.dropFirst(marker.count - 1))) : location
    guard let path = Self.relativePath(of: real.resolvingSymlinksInPath(), under: home) else { return }
    lock.lock()
    if let id = hlsTasks[task.taskIdentifier] ?? task.taskDescription,
       let index = manifest.jobs.firstIndex(where: { $0.id == id }) {
      manifest.jobs[index].managedAssetPath = path
    }
    lock.unlock()
    persist()
  }

  private func finishHLS(id: String) {
    lock.lock()
    let job = manifest.jobs.first { $0.id == id }
    lock.unlock()
    guard let job, job.managedAssetPath != nil, let url = resolvedFileURL(for: job),
          AVURLAsset(url: url).assetCache?.isPlayableOffline == true else {
      fail(id: id, message: DownloadValidation.Failure.offline.localizedDescription)
      return
    }
    let bytes = SaizenStorage.directorySize(url)
    guard bytes > 0 else {
      fail(id: id, message: DownloadValidation.Failure.incomplete.localizedDescription)
      return
    }
    markCompleted(job, name: url.lastPathComponent, relativePath: nil, size: bytes, hash: id)
  }

  private func finalizeFile(jobId: String, from src: URL, originalName: String, size: Int64, hash: String) throws {
    lock.lock()
    guard let idx = manifest.jobs.firstIndex(where: { $0.id == jobId }) else {
      lock.unlock()
      return
    }
    let job = manifest.jobs[idx]
    lock.unlock()

    let root = try accessingRoot().standardizedFileURL
    let showDir = root
      .appendingPathComponent(Self.sanitize(job.seriesTitle), isDirectory: true)
      .appendingPathComponent(Self.sanitize(job.seasonLabel), isDirectory: true)
      .standardizedFileURL
    guard Self.isContained(showDir, in: root) else {
      throw NSError(
        domain: "SaizenDownloads",
        code: 3,
        userInfo: [NSLocalizedDescriptionKey: "Invalid download path"]
      )
    }
    try FileManager.default.createDirectory(at: showDir, withIntermediateDirectories: true)
    let destName = Self.sanitizeFileName(originalName)
    var dest = showDir.appendingPathComponent(destName).standardizedFileURL
    if FileManager.default.fileExists(atPath: dest.path) {
      dest = showDir.appendingPathComponent("\(job.episode)-\(destName)").standardizedFileURL
    }
    guard Self.isContained(dest, in: root) else {
      throw NSError(
        domain: "SaizenDownloads",
        code: 3,
        userInfo: [NSLocalizedDescriptionKey: "Invalid download path"]
      )
    }
    if FileManager.default.fileExists(atPath: dest.path) {
      dest = showDir.appendingPathComponent("\(job.id)-\(destName)").standardizedFileURL
    }
    lock.lock()
    #if canImport(UIKit)
    let engine = engines[jobId]
    engines[jobId] = nil
    #endif
    hlsTaskByJobId[jobId] = nil
    lock.unlock()
    #if canImport(UIKit)
    engine?.shutdownSession()
    #endif

    try FileManager.default.moveItem(at: src, to: dest)
    guard let rel = Self.relativePath(of: dest, under: root) else {
      throw NSError(
        domain: "SaizenDownloads",
        code: 3,
        userInfo: [NSLocalizedDescriptionKey: "Invalid download path"]
      )
    }
    removeWorkDir(id: jobId)

    markCompleted(job, name: dest.lastPathComponent, relativePath: rel, size: size, hash: hash)
  }

  private func markCompleted(_ job: SaizenDownloadRecord, name: String, relativePath: String?, size: Int64, hash: String) {
    let jobId = job.id
    lock.lock()
    runningIds.remove(jobId)
    if let idx = manifest.jobs.firstIndex(where: { $0.id == jobId }) {
      manifest.jobs[idx].status = "completed"
      manifest.jobs[idx].progress = 1
      manifest.jobs[idx].size = size
      manifest.jobs[idx].downloaded = size
      manifest.jobs[idx].speed = 0
      manifest.jobs[idx].hash = hash
      manifest.jobs[idx].name = name
      manifest.jobs[idx].relativePath = relativePath
      manifest.jobs[idx].date = Date().timeIntervalSince1970
    } else {
      lock.unlock()
      return
    }
    lock.unlock()
    clearSpeedSample(id: jobId)
    persist()
    emit()
    pumpQueue()
    updateKeepAlive()
    notifyCompleted(title: job.seriesTitle, episode: job.episode)
  }

  private func updateProgress(id: String, progress: Double, downloaded: Int64, total: Int64, speed: Int64) {
    lock.lock()
    if let idx = manifest.jobs.firstIndex(where: { $0.id == id }) {
      if manifest.jobs[idx].status == "paused" {
        lock.unlock()
        return
      }
      manifest.jobs[idx].progress = progress
      if downloaded > 0 || manifest.jobs[idx].kind != "hls" {
        manifest.jobs[idx].downloaded = downloaded
      }
      if total > 0 { manifest.jobs[idx].size = total }
      manifest.jobs[idx].speed = speed
      manifest.jobs[idx].status = "downloading"
    }
    lock.unlock()
    emitThrottled()
    updateNotificationSummary(force: false)
  }

  private func measuredSpeed(id: String, downloaded: Int64) -> Int64 {
    let now = Date()
    lock.lock()
    defer { lock.unlock() }
    guard let sample = speedSamples[id] else {
      speedSamples[id] = (downloaded, now)
      return 0
    }
    let dt = now.timeIntervalSince(sample.at)
    guard dt >= 0.25 else { return 0 }
    let delta = downloaded - sample.bytes
    speedSamples[id] = (downloaded, now)
    guard delta > 0 else { return 0 }
    return Int64(Double(delta) / dt)
  }

  private func clearSpeedSample(id: String) {
    lock.lock()
    speedSamples[id] = nil
    lock.unlock()
  }

  private func fail(id: String, message: String) {
    lock.lock()
    var failedPackage: SaizenDownloadRecord?
    if let idx = manifest.jobs.firstIndex(where: { $0.id == id }) {
      if manifest.jobs[idx].managedAssetPath != nil {
        failedPackage = manifest.jobs[idx]
        manifest.jobs[idx].managedAssetPath = nil
      }
      manifest.jobs[idx].status = "failed"
      manifest.jobs[idx].error = message
      manifest.jobs[idx].speed = 0
    }
    runningIds.remove(id)
    #if canImport(UIKit)
    let engine = engines[id]
    engines[id] = nil
    #endif
    let httpTask = httpTaskByJobId[id]
    httpTaskByJobId[id] = nil
    if let httpTask { httpTasks[httpTask.taskIdentifier] = nil }
    let hlsTask = hlsTaskByJobId[id]
    hlsTaskByJobId[id] = nil
    if let hlsTask { hlsTasks[hlsTask.taskIdentifier] = nil }
    lock.unlock()
    httpTask?.cancel()
    hlsTask?.cancel()
    if let failedPackage, let url = resolvedFileURL(for: failedPackage) {
      try? FileManager.default.removeItem(at: url)
    }
    #if canImport(UIKit)
    engine?.shutdownSession()
    #endif
    clearSpeedSample(id: id)
    removeWorkDir(id: id)
    persist()
    emit()
    pumpQueue()
    updateKeepAlive()
  }

  private func finishCancelled(id: String) {
    lock.lock()
    runningIds.remove(id)
    cancelFlags.remove(id)
    #if canImport(UIKit)
    let engine = engines[id]
    engines[id] = nil
    #endif
    httpTaskByJobId[id] = nil
    hlsTaskByJobId[id] = nil
    lock.unlock()
    #if canImport(UIKit)
    engine?.shutdownSession()
    #endif
    clearSpeedSample(id: id)
    removeWorkDir(id: id)
    updateKeepAlive()
    pumpQueue()
  }

  private func removeWorkDir(id: String) {
    let dir = SaizenStorage.downloadsWorkDir.appendingPathComponent(id, isDirectory: true)
    try? FileManager.default.removeItem(at: dir)
  }

  /// Drop failed queue rows and scrub partial work dirs.
  private func purgeFailedJobs() {
    lock.lock()
    let failed = manifest.jobs.filter { $0.status == "failed" }.map(\.id)
    manifest.jobs.removeAll { $0.status == "failed" }
    lock.unlock()
    for id in failed {
      removeWorkDir(id: id)
    }
    if !failed.isEmpty {
      persist()
      emit()
    }
  }

  /// Remove on-disk episodes not referenced by completed manifest rows (partial HLS / stale saves).
  private func purgeOrphanLibraryFiles() {
    lock.lock()
    let customFolder = manifest.bookmark != nil || scopedRoot != nil
    let referenced = Set(
      manifest.jobs
        .filter { $0.status == "completed" }
        .compactMap { $0.relativePath?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    )
    lock.unlock()

    Self.purgeOrphanLibraryFiles(in: activeRoot(), referenced: referenced, customFolder: customFolder)
  }

  static func purgeOrphanLibraryFiles(in root: URL, referenced: Set<String>, customFolder: Bool) {
    // A selected directory may contain unrelated videos. Only sweep our own library.
    guard !customFolder, root.standardizedFileURL == SaizenStorage.defaultDownloadsDir.standardizedFileURL else { return }
    guard let enumerator = FileManager.default.enumerator(
      at: root,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ) else { return }

    var removed = 0
    for case let url as URL in enumerator {
      let ext = url.pathExtension.lowercased()
      guard ext == "movpkg" || ext == "mp4" || ext == "mkv" else { continue }
      if ext == "movpkg" { enumerator.skipDescendants() }
      let rel = Self.relativePath(of: url, under: root)
      if let rel, referenced.contains(rel) { continue }
      try? FileManager.default.removeItem(at: url)
      removed += 1
    }

    if removed > 0 {
      NSLog("[Saizen][dl] purged %d orphan library file(s)", removed)
    }

    // Never sweep Apple's managed asset directory. Delete only a specific job's package.
  }

  private func sweepOrphanWorkDirs() {
    lock.lock()
    let keep = Set(
      manifest.jobs
        .filter { $0.status == "downloading" || $0.status == "queued" || $0.status == "paused" }
        .map(\.id)
    )
    lock.unlock()
    let root = SaizenStorage.downloadsWorkDir
    guard let items = try? FileManager.default.contentsOfDirectory(
      at: root,
      includingPropertiesForKeys: nil
    ) else { return }
    for item in items where !keep.contains(item.lastPathComponent) {
      try? FileManager.default.removeItem(at: item)
    }
  }

  private func removeEmptyParents(of file: URL) {
    let fm = FileManager.default
    var dir = file.deletingLastPathComponent()
    for _ in 0..<2 {
      guard let children = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil),
            children.isEmpty
      else { return }
      try? fm.removeItem(at: dir)
      dir = dir.deletingLastPathComponent()
    }
  }

  private func emit() {
    pendingEmitWorkItem?.cancel()
    pendingEmitWorkItem = nil
    lastEmitAt = Date()
    let snap = queueSnapshot()
    DispatchQueue.main.async { self.onJobsUpdated?(snap) }
  }

  /// Coalesce high-frequency HTTP/HLS progress ticks so Cap bridge / WebView don't flood.
  private func emitThrottled() {
    let elapsed = Date().timeIntervalSince(lastEmitAt)
    if elapsed >= emitInterval {
      emit()
      return
    }
    pendingEmitWorkItem?.cancel()
    let delay = max(0.05, emitInterval - elapsed)
    let work = DispatchWorkItem { [weak self] in
      self?.emit()
    }
    pendingEmitWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  private func persist() {
    lock.lock()
    let data: Data
    do {
      data = try JSONEncoder().encode(manifest)
    } catch {
      lock.unlock()
      return
    }
    defer { lock.unlock() }
    try? FileManager.default.createDirectory(at: SaizenStorage.libraryDir, withIntermediateDirectories: true)
    try? data.write(to: SaizenStorage.manifestURL, options: .atomic)
  }

  /// Decodes a persisted download manifest after an app relaunch, promoting in-flight
  /// downloading jobs back to queued while keeping paused and completed jobs intact.
  public static func decodeRestoredJobs(from url: URL) -> [SaizenDownloadRecord]? {
    guard let data = try? Data(contentsOf: url),
          var decoded = try? JSONDecoder().decode(SaizenDownloadManifest.self, from: data)
    else { return nil }
    for i in decoded.jobs.indices where decoded.jobs[i].status == "downloading" {
      decoded.jobs[i].status = "queued"
      decoded.jobs[i].speed = 0
    }
    return decoded.jobs
  }

  private func loadManifest() {
    guard let data = try? Data(contentsOf: SaizenStorage.manifestURL),
          var decoded = try? JSONDecoder().decode(SaizenDownloadManifest.self, from: data)
    else {
      try? FileManager.default.createDirectory(at: SaizenStorage.defaultDownloadsDir, withIntermediateDirectories: true)
      manifest.folderDisplayPath = SaizenStorage.defaultDownloadsDir.path
      return
    }
    for i in decoded.jobs.indices where decoded.jobs[i].status == "downloading" {
      decoded.jobs[i].status = "queued"
      decoded.jobs[i].speed = 0
    }
    manifest = decoded
  }

  private var bookmarkOptions: URL.BookmarkCreationOptions {
    #if os(macOS)
    return .withSecurityScope
    #else
    return .minimalBookmark
    #endif
  }

  private func restoreBookmark() {
    guard let data = manifest.bookmark else { return }
    var stale = false
    #if os(macOS)
    let options: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI]
    #else
    let options: URL.BookmarkResolutionOptions = []
    #endif
    guard let url = try? URL(
      resolvingBookmarkData: data,
      options: options,
      relativeTo: nil,
      bookmarkDataIsStale: &stale
    ) else { return }
    guard url.startAccessingSecurityScopedResource() else { return }
    scopedRoot = url
    if stale {
      manifest.bookmark = try? url.bookmarkData(
        options: bookmarkOptions,
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
    }
  }

  private func setFolder(_ url: URL) throws {
    let path = url.path
    if path.contains("Mobile Documents") || path.lowercased().contains("icloud") {
      throw NSError(
        domain: "SaizenDownloads",
        code: 6,
        userInfo: [NSLocalizedDescriptionKey: "Choose a local folder for downloads."]
      )
    }
    guard url.startAccessingSecurityScopedResource() else {
      throw NSError(
        domain: "SaizenDownloads",
        code: 7,
        userInfo: [NSLocalizedDescriptionKey: "Could not access the selected folder."]
      )
    }
    let bookmark: Data
    do {
      bookmark = try url.bookmarkData(
        options: bookmarkOptions,
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
    } catch {
      url.stopAccessingSecurityScopedResource()
      throw error
    }
    scopedRoot?.stopAccessingSecurityScopedResource()
    scopedRoot = url
    lock.lock()
    manifest.bookmark = bookmark
    manifest.folderDisplayPath = path
    lock.unlock()
    persist()
  }

  private func activeRoot() -> URL {
    scopedRoot ?? SaizenStorage.defaultDownloadsDir
  }

  private func accessingRoot() throws -> URL {
    if manifest.bookmark != nil && scopedRoot == nil { throw CocoaError(.fileWriteNoPermission) }
    let root = activeRoot()
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
  }

  private func resolvedFileURL(for job: SaizenDownloadRecord) -> URL? {
    if let path = job.managedAssetPath {
      let root = URL(fileURLWithPath: NSHomeDirectory())
      let url = root.appendingPathComponent(path).standardizedFileURL
      guard job.kind == "hls", url.pathExtension.lowercased() == "movpkg",
            Self.isContained(url, in: root) else { return nil }
      return url
    }
    guard let rel = job.relativePath?.trimmingCharacters(in: .whitespacesAndNewlines), !rel.isEmpty else {
      return nil
    }
    if rel.hasPrefix("/") || rel.hasPrefix("~") || rel.contains("\0") { return nil }
    guard manifest.bookmark == nil || scopedRoot != nil else { return nil }
    let root = activeRoot().standardizedFileURL
    let dest = root.appendingPathComponent(rel).standardizedFileURL
    guard Self.isContained(dest, in: root) else { return nil }
    return dest
  }

  private func startPathMonitor() {
    let monitor = NWPathMonitor()
    pathMonitor = monitor
    monitor.pathUpdateHandler = { [weak self] path in
      guard let self else { return }
      self.lock.lock()
      self.wifiAvailable = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
      self.confirmedWiFi = path.status == .satisfied && path.usesInterfaceType(.wifi) && !path.isConstrained
      self.lock.unlock()
      self.pumpQueue()
    }
    monitor.start(queue: DispatchQueue.global(qos: .utility))
  }

  #if canImport(UIKit)
  private func updateKeepAlive() {
    lock.lock()
    let torrentActive = manifest.jobs.contains { $0.kind == "torrent" && ($0.status == "downloading" || $0.status == "queued") }
    lock.unlock()
    DispatchQueue.main.async {
      if torrentActive {
        self.beginAudioKeepAlive()
      } else {
        self.endAudioKeepAlive()
      }
    }
  }

  private func beginAudioKeepAlive() {
    guard audioPlayer == nil else { return }
    do {
      // mixWithOthers so we don't steal the moviePlayback session from Watch.
      try AVAudioSession.sharedInstance().setCategory(
        .playback,
        mode: .default,
        options: [.mixWithOthers]
      )
      try AVAudioSession.sharedInstance().setActive(true)
      // 1-sample silent WAV
      let wav: [UInt8] = [
        0x52, 0x49, 0x46, 0x46, 0x28, 0x00, 0x00, 0x00, 0x57, 0x41, 0x56, 0x45, 0x66, 0x6D, 0x74, 0x20,
        0x10, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x44, 0xAC, 0x00, 0x00, 0x88, 0x58, 0x01, 0x00,
        0x02, 0x00, 0x10, 0x00, 0x64, 0x61, 0x74, 0x61, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
      ]
      let url = FileManager.default.temporaryDirectory.appendingPathComponent("saizen-keepalive.wav")
      try Data(wav).write(to: url)
      let player = try AVAudioPlayer(contentsOf: url)
      player.numberOfLoops = -1
      player.volume = 0.01
      player.play()
      audioPlayer = player
    } catch {
      NSLog("[Saizen][dl] keep-alive failed: %@", error.localizedDescription)
    }
  }

  private func endAudioKeepAlive() {
    audioPlayer?.stop()
    audioPlayer = nil
    // Never notifyOthersOnDeactivation — that pauses AVPlayer / VLC mid-watch.
  }

  #else
  private func updateKeepAlive() {}
  #endif
  private func requestNotificationPermission() {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
  }

  private func updateNotificationSummary(force: Bool = true) {
    lock.lock()
    let active = manifest.jobs.filter { $0.status == "downloading" || $0.status == "queued" || $0.status == "paused" }
    let wifiBlocked = manifest.settings.wifiOnly && !wifiAvailable
    lock.unlock()
    guard !active.isEmpty else {
      lastNotifBody = ""
      UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["saizen.downloads"])
      return
    }
    let downloading = active.filter { $0.status == "downloading" }
    let pct = downloading.first.map { Int(($0.progress * 100).rounded()) } ?? 0
    let body: String
    if wifiBlocked {
      body = "Waiting for Wi‑Fi · \(active.count) queued"
    } else if let first = downloading.first {
      body = "\(first.seriesTitle) · Ep \(first.episode) · \(pct)% · \(active.count) in queue"
    } else {
      body = "\(active.count) download(s) waiting"
    }
    if !force {
      let elapsed = Date().timeIntervalSince(lastNotifAt)
      if body == lastNotifBody { return }
      if elapsed < 8 { return }
    }
    lastNotifAt = Date()
    lastNotifBody = body
    let content = UNMutableNotificationContent()
    content.title = "Saizen downloads"
    content.body = body
    content.sound = nil
    if #available(iOS 15.0, *) {
      content.interruptionLevel = .passive
    }
    let req = UNNotificationRequest(identifier: "saizen.downloads", content: content, trigger: nil)
    UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
  }

  private func notifyCompleted(title: String, episode: Int) {
    let content = UNMutableNotificationContent()
    content.title = "Download complete"
    content.body = "\(title) · Episode \(episode)"
    let req = UNNotificationRequest(
      identifier: "saizen.downloads.done.\(UUID().uuidString)",
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    updateNotificationSummary()
  }

  private static func sanitize(_ name: String) -> String {
    sanitizePathComponent(name, replaceColon: true, fallback: "Untitled")
  }

  private static func sanitizeFileName(_ name: String) -> String {
    sanitizePathComponent((name as NSString).lastPathComponent, replaceColon: false, fallback: "episode.bin")
  }

  private static func sanitizePathComponent(_ name: String, replaceColon: Bool, fallback: String) -> String {
    var cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: "\0", with: "")
      .replacingOccurrences(of: "/", with: "-")
      .replacingOccurrences(of: "\\", with: "-")
    if replaceColon {
      cleaned = cleaned.replacingOccurrences(of: ":", with: "-")
    }
    cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.isEmpty || cleaned == "." || cleaned == ".." || cleaned.allSatisfy({ $0 == "." }) {
      return fallback
    }
    return cleaned
  }

  private static func isContained(_ url: URL, in root: URL) -> Bool {
    let destPath = url.standardizedFileURL.resolvingSymlinksInPath().path
    let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
    let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
    return destPath.hasPrefix(prefix)
  }

  private static func relativePath(of url: URL, under root: URL) -> String? {
    let destPath = url.standardizedFileURL.path
    let rootPath = root.standardizedFileURL.path
    let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
    guard destPath.hasPrefix(prefix) else { return nil }
    let rel = String(destPath.dropFirst(prefix.count))
    return rel.isEmpty ? nil : rel
  }

  private func intVal(_ raw: Any?) -> Int {
    if let n = raw as? Int { return n }
    if let n = raw as? Double { return Int(n) }
    if let s = raw as? String { return Int(s) ?? 0 }
    return 0
  }

  private static func resolveKind(source: String, explicit: String?) -> String {
    if let url = URL(string: source), ["http", "https"].contains(url.scheme?.lowercased()),
       url.pathExtension.lowercased() == "m3u8" { return "hls" }
    if let explicit {
      let k = explicit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      if k == "torrent" || k == "http" || k == "hls" { return k }
    }
  #if canImport(UIKit)
    if source.hasPrefix("magnet:") || LibtorrentEngine.isTorrentFileURL(source) {
      return "torrent"
    }
  #endif
    let lower = source.lowercased()
    if lower.contains(".m3u8") { return "hls" }
    return "http"
  }

  private static func parseHeaders(_ raw: Any?) -> [String: String] {
    guard let dict = raw as? [String: Any] else { return [:] }
    var out: [String: String] = [:]
    for (key, value) in dict {
      if let s = value as? String {
        out[key] = s
      } else if let n = value as? NSNumber {
        out[key] = n.stringValue
      }
    }
    return out
  }
}

private extension SaizenDownloadRecord {
  func asDict() -> [String: Any] {
    var d: [String: Any] = [
      "id": id,
      "mediaId": mediaId,
      "episode": episode,
      "seriesTitle": seriesTitle,
      "seasonLabel": seasonLabel,
      "source": source,
      "kind": kind,
      "status": status,
      "progress": progress,
      "size": size,
      "downloaded": downloaded,
      "speed": speed,
      "hash": hash,
      "name": name,
      "date": date,
      "files": files
    ]
    if let episodeTitle { d["episodeTitle"] = episodeTitle }
    if let poster { d["poster"] = poster }
    if let resolution { d["resolution"] = resolution }
    if let sourceLabel { d["sourceLabel"] = sourceLabel }
    if let error { d["error"] = error }
    if let relativePath { d["relativePath"] = relativePath }
    d["isIncognito"] = isIncognito ?? false
    d["isAdult"] = isAdult ?? false
    return d
  }

  func asLibraryDict() -> [String: Any] {
    var d = asDict()
    d["files"] = files
    return d
  }
}

#if canImport(UIKit)
extension DownloadCoordinator: UIDocumentPickerDelegate {}
#endif
