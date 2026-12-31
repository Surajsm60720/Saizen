import XCTest

final class ScriptRunner {
  let config: DriverConfig
  let app: XCUIApplication
  let fileManager = FileManager.default
  var logLines: [String] = []

  init(config: DriverConfig) {
    self.config = config
    self.app = XCUIApplication(bundleIdentifier: config.bundleId)
  }

  func run() throws {
    try prepareOutDir()
    let contents = try String(contentsOfFile: config.scriptPath, encoding: .utf8)
    let steps = try ScriptParser.parse(contents: contents)
    log("bundleId=\(config.bundleId)")
    log("script=\(config.scriptPath)")
    log("steps=\(steps.count)")

    for parsed in steps {
      log("step \(parsed.line): \(parsed.raw)")
      do {
        try execute(parsed.step)
      } catch {
        try captureFailure(reason: "Line \(parsed.line) `\(parsed.raw)` failed: \(error)")
        throw error
      }
    }
    log("ok")
    try writeLog()
  }

  private func execute(_ step: Step) throws {
    switch step {
    case .launch:
      app.launch()
      try waitUntilForeground()
    case .relaunch:
      if app.state != .notRunning {
        app.terminate()
      }
      app.launch()
      try waitUntilForeground()
    case .terminate:
      app.terminate()
      let deadline = Date().addingTimeInterval(5)
      while app.state != .notRunning && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
      }
    case .tap(let target):
      let element = try require(target)
      ElementFinder.tap(element, app: app)
    case .tapXY(let x, let y):
      app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    case .longPress(let target):
      let element = try require(target)
      ElementFinder.longPress(element, app: app)
    case .longPressXY(let x, let y):
      app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).press(forDuration: 1.0)
    case .type(let text):
      try focusForTyping()
      app.typeText(text)
    case .typeInto(let target, let text):
      let element = try require(target)
      ElementFinder.tap(element, app: app)
      RunLoop.current.run(until: Date().addingTimeInterval(0.3))
      if element.elementType == .textField || element.elementType == .secureTextField || element.elementType == .searchField || element.elementType == .textView {
        element.typeText(text)
      } else {
        app.typeText(text)
      }
    case .submit:
      try submit()
    case .swipe(let direction):
      switch direction {
      case "up": app.swipeUp()
      case "down": app.swipeDown()
      case "left": app.swipeLeft()
      case "right": app.swipeRight()
      default: throw DriverError("Unknown swipe \(direction)")
      }
    case .wait(let seconds):
      RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    case .waitFor(let target, let timeout):
      let limit = timeout ?? config.defaultTimeout
      guard ElementFinder.exists(target, in: app, timeout: limit) else {
        throw DriverError("Timed out waiting for \(describe(target))")
      }
    case .assertExists(let target):
      guard ElementFinder.exists(target, in: app, timeout: config.defaultTimeout) else {
        throw DriverError("Expected \(describe(target))")
      }
    case .assertAbsent(let target):
      if ElementFinder.findOnce(target, in: app) != nil {
        throw DriverError("Did not expect \(describe(target))")
      }
    case .screenshot(let name):
      try saveScreenshot(name)
    case .dump(let name):
      try saveTree(name)
    case .back:
      try goBack()
    }
  }

  private func require(_ target: Target) throws -> XCUIElement {
    guard let element = ElementFinder.find(target, in: app, timeout: config.defaultTimeout) else {
      throw DriverError("No element matching \(describe(target))")
    }
    return element
  }

  private func waitUntilForeground() throws {
    if app.wait(for: .runningForeground, timeout: 12) { return }
    throw DriverError("App \(config.bundleId) did not reach the foreground")
  }

  private func focusForTyping() throws {
    let fields = [app.textFields, app.secureTextFields, app.searchFields, app.textViews]
    for query in fields {
      let focused = query.matching(NSPredicate(format: "hasKeyboardFocus == YES")).firstMatch
      if focused.exists { return }
    }
    for query in fields {
      let first = query.firstMatch
      if first.exists {
        ElementFinder.tap(first, app: app)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        return
      }
    }
    throw DriverError("No text field available to type into")
  }

  private func submit() throws {
    let keyboard = app.keyboards.firstMatch
    let labels = ["Return", "return", "Search", "search", "Done", "Go", "Send", "Join"]
    if keyboard.exists {
      for label in labels {
        let key = keyboard.buttons[label]
        if key.exists && key.isHittable {
          key.tap()
          return
        }
      }
    }
    if let searchFor = ElementFinder.findOnce(Target(text: "Search for", mode: .contains), in: app),
       searchFor.isHittable || !searchFor.frame.isEmpty {
      ElementFinder.tap(searchFor, app: app)
      return
    }
    app.typeText("\n")
  }

  private func goBack() throws {
    let navButtons = app.navigationBars.buttons
    if navButtons.count > 0 {
      let first = navButtons.element(boundBy: 0)
      if first.exists && (first.isHittable || !first.frame.isEmpty) {
        ElementFinder.tap(first, app: app)
        return
      }
    }
    for label in ["Back", "Close", "Done"] {
      if let element = ElementFinder.findOnce(Target(text: label, mode: .exact), in: app), element.isHittable {
        element.tap()
        return
      }
    }
    let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: end)
  }

  private func prepareOutDir() throws {
    try fileManager.createDirectory(atPath: config.outDir, withIntermediateDirectories: true)
  }

  private func saveScreenshot(_ name: String) throws {
    let shot = XCUIScreen.main.screenshot()
    let path = (config.outDir as NSString).appendingPathComponent(name)
    try shot.pngRepresentation.write(to: URL(fileURLWithPath: path))
    log("screenshot \(path)")
  }

  private func saveTree(_ name: String) throws {
    let path = (config.outDir as NSString).appendingPathComponent(name)
    try TreeDump.dump(app: app).write(toFile: path, atomically: true, encoding: .utf8)
    log("dump \(path)")
  }

  func captureFailure(reason: String) throws {
    try prepareOutDir()
    log("FAIL \(reason)")
    try? saveScreenshot("failure.png")
    try? saveTree("failure.tree.txt")
    try reason.write(toFile: (config.outDir as NSString).appendingPathComponent("failure.txt"), atomically: true, encoding: .utf8)
    try writeLog()
  }

  private func writeLog() throws {
    let path = (config.outDir as NSString).appendingPathComponent("driver.log")
    try logLines.joined(separator: "\n").appending("\n").write(toFile: path, atomically: true, encoding: .utf8)
  }

  private func log(_ line: String) {
    logLines.append(line)
    NSLog("[uidriver] \(line)")
  }

  private func describe(_ target: Target) -> String {
    switch target.mode {
    case .exact: return "exact '\(target.text)'"
    case .contains: return "contains '\(target.text)'"
    }
  }
}
