import XCTest

enum ElementFinder {
  static let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  static func find(
    _ target: Target,
    in app: XCUIApplication,
    timeout: TimeInterval
  ) -> XCUIElement? {
    let deadline = Date().addingTimeInterval(timeout)
    repeat {
      if let element = findOnce(target, in: app) {
        return element
      }
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
    } while Date() < deadline
    return findOnce(target, in: app)
  }

  static func exists(_ target: Target, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
    find(target, in: app, timeout: timeout) != nil
  }

  static func findOnce(_ target: Target, in app: XCUIApplication) -> XCUIElement? {
    if let match = findOnce(target, in: app as XCUIElement, app: app) {
      return match
    }
    return findOnce(target, in: springboard as XCUIElement, app: springboard)
  }

  private static func findOnce(_ target: Target, in root: XCUIElement, app: XCUIApplication) -> XCUIElement? {
    if target.mode == .exact {
      if let direct = directMatch(target.text, in: app) {
        return direct
      }
    }

    let predicate = predicate(for: target)
    let query = root.descendants(matching: .any).matching(predicate)
    let count = min(query.count, 40)
    var fallback: XCUIElement?
    for index in 0..<count {
      let element = query.element(boundBy: index)
      guard element.exists else { continue }
      if fallback == nil { fallback = element }
      if element.isHittable { return element }
    }
    if let fallback { return fallback }

    if target.mode == .contains {
      return scan(target, in: root)
    }
    return scan(target, in: root)
  }

  private static func directMatch(_ text: String, in app: XCUIApplication) -> XCUIElement? {
    let queries: [XCUIElementQuery] = [
      app.buttons,
      app.tabBars.buttons,
      app.switches,
      app.staticTexts,
      app.textFields,
      app.secureTextFields,
      app.searchFields,
      app.cells,
      app.links,
      app.menuItems,
      app.alerts.buttons,
      app.sheets.buttons,
      app.navigationBars.buttons,
      app.segmentedControls.buttons,
      app.sliders,
      app.steppers,
      app.keys,
    ]
    for query in queries {
      let element = query[text]
      if element.exists {
        return element
      }
    }
    let springQueries: [XCUIElementQuery] = [
      springboard.buttons,
      springboard.alerts.buttons,
      springboard.sheets.buttons,
      springboard.staticTexts,
    ]
    for query in springQueries {
      let element = query[text]
      if element.exists {
        return element
      }
    }
    return nil
  }

  private static func predicate(for target: Target) -> NSPredicate {
    if target.mode == .exact {
      return NSPredicate(
        format: "label ==[c] %@ OR identifier ==[c] %@ OR title ==[c] %@ OR placeholderValue ==[c] %@",
        target.text, target.text, target.text, target.text
      )
    }
    return NSPredicate(
      format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@ OR title CONTAINS[c] %@ OR placeholderValue CONTAINS[c] %@",
      target.text, target.text, target.text, target.text
    )
  }

  private static func scan(_ target: Target, in root: XCUIElement) -> XCUIElement? {
    let query = root.descendants(matching: .any)
    let count = min(query.count, 250)
    var fallback: XCUIElement?
    for index in 0..<count {
      let element = query.element(boundBy: index)
      guard element.exists, matches(element, target: target) else { continue }
      if fallback == nil { fallback = element }
      if element.isHittable { return element }
    }
    return fallback
  }

  static func matches(_ element: XCUIElement, target: Target) -> Bool {
    let fields = [
      element.label,
      element.identifier,
      element.title,
      element.placeholderValue ?? "",
      stringValue(element),
    ]
    switch target.mode {
    case .exact:
      return fields.contains { $0.compare(target.text, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    case .contains:
      return fields.contains { $0.range(of: target.text, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
  }

  static func stringValue(_ element: XCUIElement) -> String {
    if let value = element.value as? String { return value }
    if let value = element.value as? NSNumber { return value.stringValue }
    return ""
  }

  static func tap(_ element: XCUIElement, app: XCUIApplication) {
    if element.isHittable {
      element.tap()
      return
    }
    let frame = element.frame
    if frame.isEmpty || frame.isNull {
      element.tap()
      return
    }
    let center = CGVector(dx: frame.midX, dy: frame.midY)
    app.coordinate(withNormalizedOffset: .zero).withOffset(center).tap()
  }

  static func longPress(_ element: XCUIElement, app: XCUIApplication, duration: TimeInterval = 1.0) {
    if element.isHittable {
      element.press(forDuration: duration)
      return
    }
    let frame = element.frame
    let center = CGVector(dx: frame.midX, dy: frame.midY)
    app.coordinate(withNormalizedOffset: .zero).withOffset(center).press(forDuration: duration)
  }
}
