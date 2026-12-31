import XCTest
@testable import Saizen

final class AuthorizationTests: XCTestCase {
    @MainActor
    func testCallbacksRequireMatchingStateAndProvider() throws {
        for provider in Provider.allCases {
            let callback = provider.callback + "?code=sample&state=expected"
            let url = try XCTUnwrap(URL(string: callback))
            XCTAssertEqual(try Authorization.authorizationCode(url, provider: provider, state: "expected"), "sample")
            XCTAssertThrowsError(try Authorization.authorizationCode(url, provider: provider, state: "wrong"))
            let other: Provider = provider == .aniList ? .mal : .aniList
            XCTAssertThrowsError(try Authorization.authorizationCode(url, provider: other, state: "expected"))
            for suffix in ["&state=expected", "&error=denied", "&code=other", "#access_token=sample"] {
                let invalid = try XCTUnwrap(URL(string: callback + suffix))
                XCTAssertThrowsError(try Authorization.authorizationCode(invalid, provider: provider, state: "expected"))
            }
        }
    }

    @MainActor
    func testPublicSignInUsesAniListTokenAndMALCode() throws {
        for provider in Provider.allCases {
            let url = try Authorization.authorizationURL(provider, client: "123", state: "expected",
                                                         verifier: "sample", hasCredential: false)
            let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertEqual(items.first { $0.name == "response_type" }?.value, provider == .mal ? "code" : "token")
            XCTAssertEqual(items.first { $0.name == "code_challenge" }?.value, provider == .mal ? "sample" : nil)
            XCTAssertEqual(AnilistCallback.isAuthorizeURL(url), provider == .aniList)
        }
    }

    func testKeychainReplacesAndClearsAnItem() {
        let account = "test." + UUID().uuidString
        defer { SaizenKeychain.delete(account: account) }
        XCTAssertNil(SaizenKeychain.get(account: account))
        XCTAssertTrue(SaizenKeychain.set("first", account: account))
        XCTAssertTrue(SaizenKeychain.set("second", account: account))
        XCTAssertEqual(SaizenKeychain.get(account: account), "second")
        XCTAssertTrue(SaizenKeychain.set(SaizenKeychain.cleared, account: account))
        XCTAssertNil(SaizenKeychain.get(account: account))
        SaizenKeychain.delete(account: account)
        XCTAssertNil(SaizenKeychain.get(account: account))
    }

    @MainActor
    func testSyncMessagesSayWhatToDo() {
        XCTAssertEqual(Trackers.summary(ended: [], failed: []), "Lists updated.")
        XCTAssertEqual(Trackers.summary(ended: [.mal, .aniList], failed: []), "Sign in to AniList and MyAnimeList again to keep syncing.")
        XCTAssertEqual(Trackers.summary(ended: [.aniList], failed: [.mal]),
                       "Sign in to AniList again to keep syncing. Couldn’t reach MyAnimeList. Check your connection and try again.")
    }

    @MainActor
    func testAniListAuthorizationCodeExchange() throws {
        let url = try Authorization.authorizationURL(.aniList, client: "123", state: "expected", verifier: "unused", hasCredential: true)
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.first { $0.name == "response_type" }?.value, "code")
        XCTAssertEqual(items.first { $0.name == "redirect_uri" }?.value, Provider.aniList.callback)
        XCTAssertFalse(url.absoluteString.contains("secret"))
        let request = try Authorization.aniListRequest(client: "123", secret: "sample", code: "returned")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/v2/oauth/token")
        let body = try JSONDecoder().decode([String: String].self, from: XCTUnwrap(request.httpBody))
        XCTAssertEqual(body["grant_type"], "authorization_code")
        XCTAssertEqual(body["client_secret"], "sample")
        XCTAssertEqual(body["code"], "returned")
        XCTAssertEqual(body["redirect_uri"], Provider.aniList.callback)
    }
}
