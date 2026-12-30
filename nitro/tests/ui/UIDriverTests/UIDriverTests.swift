import XCTest

final class UIDriverTests: XCTestCase {
  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  func testDrive() throws {
    let config: DriverConfig
    do {
      config = try DriverConfig.load()
    } catch {
      XCTFail("Could not load driver config: \(error)")
      return
    }

    let runner = ScriptRunner(config: config)
    do {
      try runner.run()
    } catch {
      try? runner.captureFailure(reason: String(describing: error))
      XCTFail(String(describing: error))
    }
  }
}
