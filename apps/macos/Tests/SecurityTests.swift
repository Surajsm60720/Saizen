import XCTest
@testable import Saizen

@MainActor
final class SecurityTests: XCTestCase {
    func testModuleFetchBlocksPrivateLoopbackAndTrackerHosts() {
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("localhost"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("127.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("10.0.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("192.168.1.5"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("172.16.0.1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("169.254.169.254"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("::1"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("my-mac.local"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("anilist.co"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("graphql.anilist.co"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("myanimelist.net"))
        XCTAssertTrue(ModuleFetchSession.isDisallowedHost("api.myanimelist.net"))

        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("cdn.example.com"))
        XCTAssertFalse(ModuleFetchSession.isDisallowedHost("172.32.0.1"))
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
