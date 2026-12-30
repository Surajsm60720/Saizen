import XCTest

enum TreeDump {
  static func dump(app: XCUIApplication) -> String {
    var lines: [String] = []
    lines.append("bundle=\(app.description)")
    lines.append("state=\(stateName(app.state))")
    lines.append("--- app ---")
    walk(app, indent: 0, into: &lines, depth: 0)
    lines.append("--- springboard ---")
    walk(ElementFinder.springboard, indent: 0, into: &lines, depth: 0)
    lines.append("--- debugDescription ---")
    lines.append(app.debugDescription)
    return lines.joined(separator: "\n") + "\n"
  }

  private static func walk(_ element: XCUIElement, indent: Int, into lines: inout [String], depth: Int) {
    if depth > 40 { return }
    let pad = String(repeating: "  ", count: indent)
    let type = typeName(element.elementType)
    let value = ElementFinder.stringValue(element)
    let hittable = element.exists ? (element.isHittable ? "1" : "0") : "?"
    let frame = element.exists ? NSCoder.string(for: element.frame) : ""
    lines.append(
      "\(pad)\(type) id=\(quote(element.identifier)) label=\(quote(element.label)) title=\(quote(element.title)) value=\(quote(value)) placeholder=\(quote(element.placeholderValue ?? "")) hittable=\(hittable) frame=\(frame)"
    )
    guard element.exists else { return }
    let children = element.children(matching: .any)
    let count = min(children.count, 80)
    for index in 0..<count {
      walk(children.element(boundBy: index), indent: indent + 1, into: &lines, depth: depth + 1)
    }
  }

  private static func quote(_ value: String) -> String {
    "\"\(value.replacingOccurrences(of: "\"", with: "\\\""))\""
  }

  private static func stateName(_ state: XCUIApplication.State) -> String {
    switch state {
    case .unknown: return "unknown"
    case .notRunning: return "notRunning"
    case .runningBackgroundSuspended: return "runningBackgroundSuspended"
    case .runningBackground: return "runningBackground"
    case .runningForeground: return "runningForeground"
    @unknown default: return "other"
    }
  }

  private static func typeName(_ type: XCUIElement.ElementType) -> String {
    switch type {
    case .any: return "any"
    case .other: return "other"
    case .application: return "application"
    case .group: return "group"
    case .window: return "window"
    case .sheet: return "sheet"
    case .drawer: return "drawer"
    case .alert: return "alert"
    case .dialog: return "dialog"
    case .button: return "button"
    case .radioButton: return "radioButton"
    case .radioGroup: return "radioGroup"
    case .checkBox: return "checkBox"
    case .disclosureTriangle: return "disclosureTriangle"
    case .popUpButton: return "popUpButton"
    case .comboBox: return "comboBox"
    case .menuButton: return "menuButton"
    case .toolbarButton: return "toolbarButton"
    case .popover: return "popover"
    case .keyboard: return "keyboard"
    case .key: return "key"
    case .navigationBar: return "navigationBar"
    case .tabBar: return "tabBar"
    case .tabGroup: return "tabGroup"
    case .toolbar: return "toolbar"
    case .statusBar: return "statusBar"
    case .table: return "table"
    case .tableRow: return "tableRow"
    case .tableColumn: return "tableColumn"
    case .outline: return "outline"
    case .outlineRow: return "outlineRow"
    case .browser: return "browser"
    case .collectionView: return "collectionView"
    case .slider: return "slider"
    case .pageIndicator: return "pageIndicator"
    case .progressIndicator: return "progressIndicator"
    case .activityIndicator: return "activityIndicator"
    case .segmentedControl: return "segmentedControl"
    case .picker: return "picker"
    case .pickerWheel: return "pickerWheel"
    case .switch: return "switch"
    case .toggle: return "toggle"
    case .link: return "link"
    case .image: return "image"
    case .icon: return "icon"
    case .searchField: return "searchField"
    case .scrollView: return "scrollView"
    case .scrollBar: return "scrollBar"
    case .staticText: return "staticText"
    case .textField: return "textField"
    case .secureTextField: return "secureTextField"
    case .datePicker: return "datePicker"
    case .textView: return "textView"
    case .menu: return "menu"
    case .menuItem: return "menuItem"
    case .menuBar: return "menuBar"
    case .menuBarItem: return "menuBarItem"
    case .map: return "map"
    case .webView: return "webView"
    case .incrementArrow: return "incrementArrow"
    case .decrementArrow: return "decrementArrow"
    case .timeline: return "timeline"
    case .ratingIndicator: return "ratingIndicator"
    case .valueIndicator: return "valueIndicator"
    case .splitGroup: return "splitGroup"
    case .splitter: return "splitter"
    case .relevanceIndicator: return "relevanceIndicator"
    case .colorWell: return "colorWell"
    case .helpTag: return "helpTag"
    case .matte: return "matte"
    case .dockItem: return "dockItem"
    case .ruler: return "ruler"
    case .rulerMarker: return "rulerMarker"
    case .grid: return "grid"
    case .levelIndicator: return "levelIndicator"
    case .cell: return "cell"
    case .layoutArea: return "layoutArea"
    case .layoutItem: return "layoutItem"
    case .handle: return "handle"
    case .stepper: return "stepper"
    case .tab: return "tab"
    case .touchBar: return "touchBar"
    case .statusItem: return "statusItem"
    @unknown default: return "type\(type.rawValue)"
    }
  }
}
