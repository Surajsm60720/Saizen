import Foundation

enum MatchMode {
  case exact
  case contains
}

struct Target {
  var text: String
  var mode: MatchMode
}

enum Step {
  case launch
  case relaunch
  case terminate
  case tap(Target)
  case tapXY(Double, Double)
  case longPress(Target)
  case longPressXY(Double, Double)
  case type(String)
  case typeInto(Target, String)
  case submit
  case swipe(String)
  case wait(TimeInterval)
  case waitFor(Target, TimeInterval?)
  case assertExists(Target)
  case assertAbsent(Target)
  case screenshot(String)
  case dump(String)
  case back
}

struct ParsedStep {
  var line: Int
  var raw: String
  var step: Step
}

enum ScriptParser {
  static func parse(contents: String) throws -> [ParsedStep] {
    var steps: [ParsedStep] = []
    let lines = contents.split(separator: "\n", omittingEmptySubsequences: false)
    for (index, rawLine) in lines.enumerated() {
      let lineNumber = index + 1
      let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
      let step = try parseLine(trimmed, line: lineNumber)
      steps.append(ParsedStep(line: lineNumber, raw: trimmed, step: step))
    }
    if steps.isEmpty {
      throw DriverError("Script has no steps")
    }
    return steps
  }

  private static func parseLine(_ line: String, line lineNumber: Int) throws -> Step {
    let (command, rest) = splitCommand(line)
    switch command {
    case "launch":
      return .launch
    case "relaunch":
      return .relaunch
    case "terminate":
      return .terminate
    case "tap":
      return .tap(try parseTarget(rest, line: lineNumber, command: command))
    case "tapxy", "tap-xy":
      let (x, y) = try parseXY(rest, line: lineNumber, command: command)
      return .tapXY(x, y)
    case "longpress", "long-press", "longPress":
      return .longPress(try parseTarget(rest, line: lineNumber, command: command))
    case "longpressxy", "long-press-xy":
      let (x, y) = try parseXY(rest, line: lineNumber, command: command)
      return .longPressXY(x, y)
    case "type":
      return try parseType(rest, line: lineNumber)
    case "submit", "return":
      return .submit
    case "swipe":
      let direction = rest.lowercased()
      guard ["up", "down", "left", "right"].contains(direction) else {
        throw DriverError("Line \(lineNumber): swipe needs up, down, left, or right")
      }
      return .swipe(direction)
    case "wait":
      guard let seconds = TimeInterval(rest), seconds >= 0 else {
        throw DriverError("Line \(lineNumber): wait needs a number of seconds")
      }
      return .wait(seconds)
    case "waitfor", "wait-for", "waitFor":
      return try parseWaitFor(rest, line: lineNumber)
    case "assert", "assert-exists", "assertexists":
      return .assertExists(try parseTarget(rest, line: lineNumber, command: command))
    case "assert-absent", "assertabsent", "absent":
      return .assertAbsent(try parseTarget(rest, line: lineNumber, command: command))
    case "screenshot":
      let name = rest.isEmpty ? "screenshot" : rest
      return .screenshot(sanitizeFileName(name, ext: "png"))
    case "dump", "tree":
      let name = rest.isEmpty ? "tree.txt" : rest
      return .dump(sanitizeFileName(name, ext: "txt"))
    case "back":
      return .back
    default:
      throw DriverError("Line \(lineNumber): unknown command '\(command)'")
    }
  }

  private static func parseType(_ rest: String, line: Int) throws -> Step {
    if rest.hasPrefix("into:") {
      let after = String(rest.dropFirst(5)).trimmingCharacters(in: .whitespaces)
      let (targetToken, text) = splitFirstToken(after)
      guard !targetToken.isEmpty, !text.isEmpty else {
        throw DriverError("Line \(line): type into:<target> <text>")
      }
      return .typeInto(try parseTarget(targetToken, line: line, command: "type"), unescape(text))
    }
    guard !rest.isEmpty else {
      throw DriverError("Line \(line): type needs text")
    }
    return .type(unescape(unquote(rest)))
  }

  private static func parseWaitFor(_ rest: String, line: Int) throws -> Step {
    guard !rest.isEmpty else {
      throw DriverError("Line \(line): waitfor needs text")
    }
    let tokens = tokenize(rest)
    if tokens.count >= 2, let timeout = TimeInterval(tokens.last!), timeout >= 0 {
      let text = tokens.dropLast().joined(separator: " ")
      return .waitFor(try parseTarget(text, line: line, command: "waitfor"), timeout)
    }
    return .waitFor(try parseTarget(rest, line: line, command: "waitfor"), nil)
  }

  static func parseTarget(_ raw: String, line: Int, command: String) throws -> Target {
    var text = raw.trimmingCharacters(in: .whitespaces)
    guard !text.isEmpty else {
      throw DriverError("Line \(line): \(command) needs a label or text")
    }
    var mode: MatchMode = .exact
    let lowered = text.lowercased()
    if lowered.hasPrefix("contains:") {
      mode = .contains
      text = String(text.dropFirst(9)).trimmingCharacters(in: .whitespaces)
    } else if lowered.hasPrefix("exact:") {
      mode = .exact
      text = String(text.dropFirst(6)).trimmingCharacters(in: .whitespaces)
    } else if lowered.hasPrefix("label:") {
      mode = .exact
      text = String(text.dropFirst(6)).trimmingCharacters(in: .whitespaces)
    }
    text = unquote(text)
    guard !text.isEmpty else {
      throw DriverError("Line \(line): \(command) needs a label or text")
    }
    return Target(text: text, mode: mode)
  }

  private static func parseXY(_ rest: String, line: Int, command: String) throws -> (Double, Double) {
    let parts = rest.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
    guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else {
      throw DriverError("Line \(line): \(command) needs x y")
    }
    return (x, y)
  }

  private static func splitCommand(_ line: String) -> (String, String) {
    guard let space = line.firstIndex(of: " ") else {
      return (line.lowercased(), "")
    }
    let command = String(line[..<space]).lowercased()
    let rest = String(line[line.index(after: space)...]).trimmingCharacters(in: .whitespaces)
    return (command, rest)
  }

  private static func splitFirstToken(_ text: String) -> (String, String) {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    if trimmed.hasPrefix("\"") {
      if let end = closingQuote(in: trimmed) {
        let token = String(trimmed[...end])
        let rest = String(trimmed[trimmed.index(after: end)...]).trimmingCharacters(in: .whitespaces)
        return (token, rest)
      }
    }
    guard let space = trimmed.firstIndex(of: " ") else {
      return (trimmed, "")
    }
    return (
      String(trimmed[..<space]),
      String(trimmed[trimmed.index(after: space)...]).trimmingCharacters(in: .whitespaces)
    )
  }

  private static func tokenize(_ text: String) -> [String] {
    var tokens: [String] = []
    var current = ""
    var inQuotes = false
    for char in text {
      if char == "\"" {
        inQuotes.toggle()
        current.append(char)
        continue
      }
      if char.isWhitespace && !inQuotes {
        if !current.isEmpty {
          tokens.append(current)
          current = ""
        }
        continue
      }
      current.append(char)
    }
    if !current.isEmpty { tokens.append(current) }
    return tokens
  }

  private static func closingQuote(in text: String) -> String.Index? {
    var index = text.index(after: text.startIndex)
    while index < text.endIndex {
      if text[index] == "\"" { return index }
      index = text.index(after: index)
    }
    return nil
  }

  private static func unquote(_ text: String) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    if trimmed.count >= 2, trimmed.hasPrefix("\""), trimmed.hasSuffix("\"") {
      return String(trimmed.dropFirst().dropLast())
    }
    return trimmed
  }

  private static func unescape(_ text: String) -> String {
    text.replacingOccurrences(of: "\\n", with: "\n")
      .replacingOccurrences(of: "\\t", with: "\t")
  }

  private static func sanitizeFileName(_ name: String, ext: String) -> String {
    let trimmed = unquote(name).trimmingCharacters(in: .whitespaces)
    let base = (trimmed as NSString).lastPathComponent
    if base.lowercased().hasSuffix(".\(ext)") { return base }
    return "\(base).\(ext)"
  }
}
