import Foundation

// swiftc AnilistCallback.swift AnilistCallbackTests.swift -o /tmp/anilist-tests && /tmp/anilist-tests
@main
enum AnilistCallbackTests {
  static func main() {
    let base = "saizen://anilist/callback"
    let fragment = "#access_token=a%2Bb%3D&state=test&expires_in=3600"
    func read(_ string: String) -> AnilistCallback? {
      AnilistCallback(URL(string: string)!, expectedState: "test")
    }
    let accepted = read(base + fragment)
    precondition(accepted?.token == "a+b=" && accepted?.expiresIn == "3600")
    for invalid in [
      "saizen://mal/callback" + fragment, base + "/wrong" + fragment,
      base + "?access_token=a&state=test", base + "#access_token=a",
      base + "#access_token=a&state=wrong", base + "#state=test",
      base + fragment + "&state=test", base + fragment + "&error=access_denied",
      base + "#state=test&access_token=a&expires_in=1e99"
    ] {
      precondition(read(invalid) == nil)
    }
    print("AniList callback tests passed")
  }
}
