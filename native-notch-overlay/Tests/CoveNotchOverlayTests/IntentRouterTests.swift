import XCTest
@testable import CoveNotchOverlay

final class IntentRouterTests: XCTestCase {
  private let router = IntentRouter()

  func testQuestionsAndUnsupportedInputsCannotAuthorizeActions() {
    for input in ["What was the last application I asked you to open?",
                  "Can you explain what Safari does?", "Why did you open Terminal?",
                  "Which websites can you open?", "Write a Python program.",
                  "Summarize this PDF.", "Create a presentation.", "Safari.",
                  "Do something with Spotify.", "Open that application.", "", "open ;"] {
      XCTAssertEqual(router.route(input), .conversation, input)
    }
    for input in ["What was the last application I asked you to open?",
                  "Can you explain what Safari does?", "Explain recursion."] {
      XCTAssertFalse(router.permitsActionPlanning(input), input)
    }
  }

  func testCommaThenPreservesExplicitTargets() {
    XCTAssertEqual(router.route("Open GitHub, then open Terminal."),
                   .tasks([.openApp("Github"), .openApp("Terminal")]))
  }

  func testWeatherRoutesToLiveInformationTask() {
    XCTAssertEqual(
      router.route("weather"),
      .task(.liveInformation(.weather(.init(location: nil, period: .current, metric: .summary))))
    )
    XCTAssertEqual(
      router.route("What's the weather today?"),
      .task(.liveInformation(.weather(.init(location: nil, period: .today, metric: .summary))))
    )
  }

  func testSupportedAppsRouteToOpenAppTasks() {
    XCTAssertEqual(router.route("open safari"), .task(.openApp("Safari")))
    XCTAssertEqual(router.route("launch safari"), .task(.openApp("Safari")))
    XCTAssertEqual(router.route("start safari"), .task(.openApp("Safari")))
    XCTAssertEqual(router.route("OPEN CHROME"), .task(.openApp("Chrome")))
    XCTAssertEqual(router.route("  open finder  "), .task(.openApp("Finder")))
    XCTAssertEqual(router.route("open notes"), .task(.openApp("Notes")))
    XCTAssertEqual(router.route("open calculator"), .task(.openApp("Calculator")))
    XCTAssertEqual(router.route("open spotify"), .task(.openApp("Spotify")))
    XCTAssertEqual(router.route("open xcode"), .task(.openApp("Xcode")))
    XCTAssertEqual(router.route("open google chrome"), .task(.openApp("Google Chrome")))
    XCTAssertEqual(router.route("Open Downloads"), .task(.openApp("Downloads")))
  }

  func testQuitApplicationVerbsNeverRouteToOpen() {
    XCTAssertEqual(router.route("Quit Spotify"), .task(.quitApp("Spotify")))
    XCTAssertEqual(router.route("Close Spotify"), .task(.quitApp("Spotify")))
    XCTAssertEqual(router.route("Exit Spotify"), .task(.quitApp("Spotify")))
    XCTAssertEqual(router.route("Stop Spotify"), .task(.quitApp("Spotify")))
    XCTAssertEqual(
      router.route("Open Safari and Quit Spotify"),
      .tasks([.openApp("Safari"), .quitApp("Spotify")])
    )
  }

  func testCoveAndMacLifecycleCommandsHaveDistinctTypedRoutes() {
    let cases: [(String, TaskType)] = [
      ("Quit Cove", .quitApp("Cove")),
      ("Close Cove", .quitApp("Cove")),
      ("Restart Cove", .restartCove),
      ("Restart my Mac", .restartMac),
      ("Restart the Mac", .restartMac),
      ("Restart computer", .restartMac),
      ("Restart the computer", .restartMac),
      ("Shut down my Mac", .shutdownMac),
      ("Shutdown", .shutdownMac),
      ("Turn off my Mac", .shutdownMac),
      ("Put my Mac to sleep", .sleepMac),
      ("Log me out", .logOutMac),
      ("Lock my Mac", .lockMac),
      ("Open Safari", .openApp("Safari")),
      ("Quit Spotify", .quitApp("Spotify"))
    ]

    for (prompt, task) in cases {
      XCTAssertEqual(router.route(prompt), .task(task), prompt)
    }

    XCTAssertNotEqual(router.route("Restart my Mac"), .task(.quitApp("Cove")))
  }

  func testAmbiguousLifecycleCommandsAskForClarification() {
    XCTAssertEqual(router.route("Restart"), .task(.clarification(.restartTarget)))
    XCTAssertEqual(router.route("Close"), .task(.clarification(.closeTarget)))
  }

  func testCompoundApplicationCommandsCannotRewriteLifecycleActions() {
    XCTAssertEqual(
      router.route("Quit Spotify and Restart my Mac"),
      .tasks([.quitApp("Spotify"), .restartMac])
    )
    XCTAssertEqual(
      router.route("Open Safari and Shut down my Mac"),
      .tasks([.openApp("Safari"), .shutdownMac])
    )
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

    XCTAssertEqual(
      router.route("Open Safari and Finder"),
      .tasks([
        .openApp("Safari"),
        .openApp("Finder")
      ])
    )

    XCTAssertEqual(
      router.route("Open Safari, Finder and Terminal"),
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
      router.route("Create a folder named Projects"),
      .task(.fileOperation(.createFolder("Projects")))
    )
    XCTAssertEqual(
      router.route("Create a file named notes.txt"),
      .task(.fileOperation(.createFile("notes.txt")))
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

  func testBrightnessAndVolumeCommandsUseSystemControlPipeline() {
    XCTAssertEqual(
      router.route("Increase brightness"),
      .task(.systemControl(.brightness(.increase)))
    )
    XCTAssertEqual(
      router.route("Decrease brightness"),
      .task(.systemControl(.brightness(.decrease)))
    )
    XCTAssertEqual(
      router.route("Brightness 60%"),
      .task(.systemControl(.brightness(.set(60))))
    )
    XCTAssertEqual(
      router.route("Maximum brightness"),
      .task(.systemControl(.brightness(.maximum)))
    )
    XCTAssertEqual(
      router.route("Minimum brightness"),
      .task(.systemControl(.brightness(.minimum)))
    )
    XCTAssertEqual(
      router.route("Increase volume"),
      .task(.systemControl(.volume(.increase)))
    )
    XCTAssertEqual(
      router.route("Volume 80%"),
      .task(.systemControl(.volume(.set(80))))
    )
    XCTAssertEqual(router.route("Mute"), .task(.systemControl(.mute(true))))
    XCTAssertEqual(router.route("Unmute"), .task(.systemControl(.mute(false))))
  }

  func testToggleCommandsUseSystemControlPipeline() {
    let commands: [(String, SystemControlCommand)] = [
      ("Turn Wi-Fi on", .wifi(true)),
      ("Turn Wi-Fi off", .wifi(false)),
      ("Turn Bluetooth on", .bluetooth(true)),
      ("Turn Bluetooth off", .bluetooth(false)),
      ("Enable Dark Mode", .darkMode(true)),
      ("Disable Dark Mode", .darkMode(false)),
      ("Enable Night Shift", .nightShift(true)),
      ("Disable Night Shift", .nightShift(false)),
      ("Enable Focus", .focus(true)),
      ("Disable Focus", .focus(false))
    ]

    for (prompt, command) in commands {
      XCTAssertEqual(router.route(prompt), .task(.systemControl(command)), prompt)
    }
  }

  func testInvalidSystemLevelsRemainConversationPrompts() {
    XCTAssertEqual(router.route("Brightness 101%"), .conversation)
    XCTAssertEqual(router.route("Volume 200%"), .conversation)
  }
}
