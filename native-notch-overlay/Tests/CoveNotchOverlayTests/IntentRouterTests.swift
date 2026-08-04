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
    XCTAssertEqual(router.route("open notes"), .task(.openApp("Notes")))
    XCTAssertEqual(router.route("open calculator"), .task(.openApp("Calculator")))
    XCTAssertEqual(router.route("open spotify"), .task(.openApp("Spotify")))
    XCTAssertEqual(router.route("open xcode"), .task(.openApp("Xcode")))
    XCTAssertEqual(router.route("open google chrome"), .task(.openApp("Google Chrome")))
  }

  func testMultipleSupportedCommandsRouteAsAnOrderedTaskSequence() {
    XCTAssertEqual(
      router.route("Open Safari. Open Finder. Open Terminal."),
      .tasks([
        .openApp("Safari"),
        .openApp("Finder"),
        .openApp("Terminal")
      ])
    )

    XCTAssertEqual(
      router.route("Open Safari and then Finder and then Terminal"),
      .tasks([
        .openApp("Safari"),
        .openApp("Finder"),
        .openApp("Terminal")
      ])
    )
  }

  func testOtherPromptsRouteToConversation() {
    XCTAssertEqual(router.route("Tell me a joke"), .conversation)
    XCTAssertEqual(router.route("open"), .conversation)
    XCTAssertEqual(router.route("launch"), .conversation)
  }

  func testMusicAndSearchActionsUseExistingTaskPipeline() {
    XCTAssertEqual(router.route("play daylight"), .task(.openApp("Play Daylight")))
    XCTAssertEqual(
      router.route("search swift concurrency"),
      .task(.openApp("Search Swift Concurrency"))
    )
  }

  func testFileOperationsUseExistingTaskPipeline() {
    XCTAssertEqual(
      router.route("create folder AI Projects"),
      .task(.fileOperation(.createFolder("AI Projects")))
    )
    XCTAssertEqual(
      router.route("rename notes.txt to notes_old.txt"),
      .task(
        .fileOperation(
          .rename(source: "notes.txt", destination: "notes_old.txt")
        )
      )
    )
    XCTAssertEqual(
      router.route("delete folder Test"),
      .task(.fileOperation(.delete(name: "Test", folderOnly: true)))
    )
    XCTAssertEqual(router.route("yes"), .task(.confirmFileOperation))
  }
}
