import Flutter
import UIKit
import XCTest

class RunnerTests: XCTestCase {

  func testLocationIsOnlyRequestedWhileUsingTheApp() throws {
    let info = try XCTUnwrap(Bundle.main.infoDictionary)
    let reason = try XCTUnwrap(info["NSLocationWhenInUseUsageDescription"] as? String)
    XCTAssertFalse(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    XCTAssertNil(info["NSLocationAlwaysUsageDescription"])
    XCTAssertNil(info["NSLocationAlwaysAndWhenInUseUsageDescription"])
    let modes = info["UIBackgroundModes"] as? [String] ?? []
    XCTAssertFalse(modes.contains("location"))
  }

}
