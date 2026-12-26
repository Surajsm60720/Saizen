import Foundation

struct AnilistCallback {
  let token: String
  let expiresIn: String?

  static func isAniList(_ url: URL) -> Bool {
    url.scheme?.lowercased() == "saizen" && url.host?.lowercased() == "anilist"
  }

  init?(_ url: URL, expectedState: String) {
    guard !expectedState.isEmpty,
          let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.string?.split(separator: "#").first == "saizen://anilist/callback",
          let fragment = parts.percentEncodedFragment else { return nil }
    var params = URLComponents()
    params.percentEncodedQuery = fragment
    var values: [String: String] = [:]
    for item in params.queryItems ?? [] {
      guard values[item.name] == nil else { return nil }
      values[item.name] = item.value ?? ""
    }
    guard values["error"] == nil, values["state"] == expectedState,
          let access = values["access_token"], !access.isEmpty else { return nil }
    if let raw = values["expires_in"] {
      guard let seconds = UInt32(raw), seconds > 0 else { return nil }
    }
    token = access
    expiresIn = values["expires_in"]
  }
}
