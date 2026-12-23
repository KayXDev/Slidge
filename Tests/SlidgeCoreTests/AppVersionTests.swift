import XCTest
@testable import SlidgeCore

final class AppVersionTests: XCTestCase {
    func testNewerVersions() {
        XCTAssertTrue(AppVersion.isNewer("1.2.5", than: "1.2.4"))
        XCTAssertTrue(AppVersion.isNewer("1.10.0", than: "1.9.9"))
        XCTAssertTrue(AppVersion.isNewer("2", than: "1.9.9"))
        XCTAssertTrue(AppVersion.isNewer("v1.3", than: "1.2.4"))
    }

    func testSameOrOlderVersions() {
        XCTAssertFalse(AppVersion.isNewer("1.2.4", than: "1.2.4"))
        XCTAssertFalse(AppVersion.isNewer("1.2", than: "1.2.0"))
        XCTAssertFalse(AppVersion.isNewer("1.2.3", than: "1.2.4"))
        XCTAssertFalse(AppVersion.isNewer("1.2.4-beta", than: "1.2.4"))
        XCTAssertFalse(AppVersion.isNewer("", than: "1.0"))
        XCTAssertFalse(AppVersion.isNewer("nonsense", than: "0.0.1"))
    }
}
