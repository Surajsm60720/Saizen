import Foundation

/// The answer to AniList's token sign-in.
///
/// AniList's authorize page takes `client_id` and `response_type=token` only. Adding `redirect_uri`
/// or `state` ends in `unsupported_grant_type` after the person signs in. The redirect address comes
/// from the AniList app settings, and ASWebAuthenticationSession hands the callback to the session
/// that asked for it, so there is no state to compare.
struct AnilistCallback {
  let token: String
  let expiresIn: String?

  static func isAniList(_ url: URL) -> Bool {
    url.scheme?.lowercased() == "saizen" && url.host?.lowercased() == "anilist"
  }

  static func isAuthorizeURL(_ url: URL) -> Bool {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let items = parts.queryItems,
          parts.scheme == "https", parts.host == "anilist.co", parts.path == "/api/v2/oauth/authorize",
          parts.user == nil, parts.port == nil, parts.fragment == nil,
          items.map(\.name).sorted() == ["client_id", "response_type"] else { return false }
    return items.allSatisfy { $0.name == "client_id" ? $0.value?.isEmpty == false : $0.value == "token" }
  }

  init?(_ url: URL) {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.string?.split(separator: "#").first == "saizen://anilist/callback",
          let fragment = parts.percentEncodedFragment else { return nil }
    var params = URLComponents()
    params.percentEncodedQuery = fragment
    var values: [String: String] = [:]
    for item in params.queryItems ?? [] {
      guard values[item.name] == nil else { return nil }
      values[item.name] = item.value ?? ""
    }
    guard values["error"] == nil, let access = values["access_token"], !access.isEmpty else { return nil }
    if let raw = values["expires_in"] {
      guard let seconds = UInt32(raw), seconds > 0 else { return nil }
    }
    token = access
    expiresIn = values["expires_in"]
  }
}
