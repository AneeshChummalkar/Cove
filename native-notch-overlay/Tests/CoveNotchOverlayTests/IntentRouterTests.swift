import XCTest
@testable import CoveNotchOverlay

final class IntentRouterTests: XCTestCase {
  private let router = IntentRouter()

  func testWeatherRoutesToWeatherTask() {
    XCTAssertEqual(router.route("weather"), .task(.weather))
    XCTAssertEqual(router.route("What's the weather today?"), .task(.weather))
  }

  func testSupportedAppsRouteToOpenAppTasks() {
    XCTAssertEqual(router.route("open safari"), .task(.openApp("Safari")))
    XCTAssertEqual(router.route("launch safari"), .task(.openApp("Safari")))
    XCTAssertEqual(router.route("OPEN CHROME"), .task(.openApp("Chrome")))
    XCTAssertEqual(router.route("  open finder  "), .task(.openApp("Finder")))
  }

  func testOtherPromptsRouteToConversation() {
    XCTAssertEqual(router.route("Tell me a joke"), .conversation)
    XCTAssertEqual(router.route("open calendar"), .conversation)
  }
}
