import XCTest
@testable import Saizen

@MainActor
final class SecurityTests: XCTestCase {
    func testModuleFetchBlocksPrivateLoopbackAndTrackerHosts() {
        // Blocked hostnames and IPv4
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("localhost"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("sub.localhost"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("127.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("10.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("192.168.1.5"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("172.16.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("169.254.169.254"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("0.0.0.0"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("my-mac.local"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("anilist.co"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("graphql.anilist.co"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("myanimelist.net"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("api.myanimelist.net"))

        // Blocked IPv6 and IPv4-mapped IPv6
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("fc00::1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("fd00::1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("fe80::1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("::"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("::1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("0:0:0:0:0:0:0:1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("::ffff:127.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("::ffff:10.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("[::1]"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("[fc00::1]"))

        // Allowed public domains (including fc/fd prefixes) and public IPs
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("fcdn.stream"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("fdn.example.com"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("fc2.com"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("cdn.example.com"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("172.32.0.1"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("2001:4860:4860::8888"))
    }

    func testModuleFetchRedirectChecksAddressBeforeAllowingHost() {
        let session = ModuleFetchSession(allowedHosts: ["source.example"], deniedHosts: ["blocked.example"])
        defer { session.invalidate() }

        // Disallowed IPv4/IPv6/tracker/denied/non-HTTPS redirects must throw and must NOT be added to allowedHosts.
        let rejected = [
            "https://127.0.0.1/secret",
            "https://[::1]/secret",
            "https://[fc00::1]/secret",
            "https://anilist.co/graphql",
            "https://blocked.example/path",
            "http://fcdn.stream/insecure"
        ]
        for raw in rejected {
            let url = URL(string: raw)!
            XCTAssertThrowsError(try session.validateRedirectURL(url), "Expected redirect to \(raw) to be rejected")
            if let host = url.host {
                XCTAssertFalse(session.isHostAllowed(host), "Rejected redirect host \(host) must not be added to allowlist")
            }
        }

        // Valid HTTPS redirect to a public host succeeds and adds it to allowedHosts.
        let allowed = URL(string: "https://fcdn.stream/video.m3u8")!
        XCTAssertNoThrow(try session.validateRedirectURL(allowed))
        XCTAssertTrue(session.isHostAllowed("fcdn.stream"))
    }

    func testModuleStoreIntegrityDetectsUnexpectedScriptModification() {
        let original = Data("function searchResults() { return []; }".utf8)
        let tampered = Data("function searchResults() { return ['evil']; }".utf8)
        let digest = ModuleStore.sha256Hex(original)

        XCTAssertTrue(ModuleStore.verifyIntegrity(data: original, expectedSha256: digest))
        XCTAssertFalse(ModuleStore.verifyIntegrity(data: tampered, expectedSha256: digest))
        // Legacy modules installed before hashing remain readable until updated
        XCTAssertTrue(ModuleStore.verifyIntegrity(data: original, expectedSha256: nil))
    }
}
