import Foundation

// swiftc AnilistCallback.swift AnilistCallbackTests.swift -o /tmp/anilist-tests && /tmp/anilist-tests
@main
enum AnilistCallbackTests {
  static func main() {
    let base = "saizen://anilist/callback"
    let fragment = "#access_token=a%2Bb%3D&token_type=Bearer&expires_in=3600"
    func read(_ string: String) -> AnilistCallback? { AnilistCallback(URL(string: string)!) }
    let accepted = read(base + fragment)
    precondition(accepted?.token == "a+b=" && accepted?.expiresIn == "3600")
    for invalid in [
      "saizen://mal/callback" + fragment, base + "/wrong" + fragment,
      base + "?access_token=a", base + "#token_type=Bearer", base + "#access_token=",
      base + fragment + "&access_token=other", base + fragment + "&error=access_denied",
      base + "#access_token=a&expires_in=1e99"
    ] {
      precondition(read(invalid) == nil)
    }

    let page = "https://anilist.co/api/v2/oauth/authorize?client_id=1&response_type=token"
    func allowed(_ string: String) -> Bool { AnilistCallback.isAuthorizeURL(URL(string: string)!) }
    precondition(allowed(page))
    // Either extra parameter makes AniList answer unsupported_grant_type.
    for invalid in [
      page + "&state=a", page + "&redirect_uri=saizen%3A%2F%2Fanilist%2Fcallback", page + "&client_id=2",
      "https://anilist.co/api/v2/oauth/authorize?client_id=1&response_type=code",
      "https://anilist.co/api/v2/oauth/authorize?client_id=&response_type=token",
      "https://anilist.co/other?client_id=1&response_type=token",
      "https://example.org/api/v2/oauth/authorize?client_id=1&response_type=token",
      "http://anilist.co/api/v2/oauth/authorize?client_id=1&response_type=token"
    ] {
      precondition(!allowed(invalid))
    }
    print("AniList callback tests passed")
  }
}
