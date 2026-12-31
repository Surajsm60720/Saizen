import XCTest

enum TreeDump {
  static func dump(app: XCUIApplication) -> String {
    // Capture one accessibility snapshot per process instead of issuing
    // multiple remote queries for every node, including every keyboard key.
    return [app.debugDescription, ElementFinder.springboard.debugDescription].joined(separator: "\n")
  }
}
