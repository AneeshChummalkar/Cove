import XCTest
@testable import CoveNotchOverlay

final class TaskExecutorTests: XCTestCase {
  func testSafetyPolicyBlocksMalformedOpenTargetsBeforeExecutor() async {
    var resolverWasCalled = false
    let resolvedResult = await TaskExecutor(
      log: { _ in },
      openResolver: { _ in
        resolverWasCalled = true
        return .status("Should not run")
      }
    ).execute(.openApp("Safari\n\u{0000}unsafe"))

    XCTAssertEqual(resolvedResult, .error("That application or destination isn't safe to open."))
    XCTAssertFalse(resolverWasCalled)
  }

  func testGroundedOutcomeUsesExecutorFailureNotClaimedSuccess() async {
    let outcome = await TaskExecutor(
      log: { _ in },
      openResolver: { _ in .error("Safari couldn't be opened.") }
    ).executeGrounded(.openApp("Safari"))

    XCTAssertEqual(outcome.response, "Safari couldn't be opened.")
    XCTAssertEqual(outcome.executorResult, .error("Safari couldn't be opened."))
  }

  func testLiveWeatherWithoutProviderReturnsHonestUnavailableResult() async {
    var logs: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      liveInformationProvider: StubLiveInformationProvider(result: .failure(.unsupportedAsset))
    )
    let request = LiveInformationRequest.weather(
      .init(location: nil, period: .current, metric: .summary)
    )

    let result = await executor.execute(.liveInformation(request))

    XCTAssertEqual(result, .error("I don't have live data for that asset yet."))
    XCTAssertEqual(logs.count, 1)
    XCTAssertTrue(logs[0].hasPrefix(
      "[Diagnostics] tool=liveInformation.weather(locationProvided:false,summary) toolLatencyMs="
    ))
  }

  func testApplicationLaunchSuccessReturnsOpenedStatus() async {
    var logs: [String] = []
    var launchedApplications: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      openResolver: { appName in
        launchedApplications.append(appName)
        return .status("\(appName) Opened")
      }
    )

    let result = await executor.execute(.openApp("Spotify"))

    XCTAssertEqual(result, .status("Spotify Opened"))
    XCTAssertEqual(launchedApplications, ["Spotify"])
    XCTAssertEqual(logs.count, 1)
    XCTAssertTrue(logs[0].hasPrefix("[Diagnostics] tool=openApplication toolLatencyMs="))
  }

  func testApplicationLaunchFailureReturnsError() async {
    let executor = TaskExecutor(
      log: { _ in },
      openResolver: { _ in
        .error("Could not find application, file, folder, or website.")
      }
    )

    let result = await executor.execute(.openApp("Missing App"))

    XCTAssertEqual(
      result,
      .error("Could not find application, file, folder, or website.")
    )
  }

  func testEveryApplicationUsesGenericLauncher() async {
    var logs: [String] = []
    var launchedApplications: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      openResolver: { appName in
        launchedApplications.append(appName)
        return .status("\(appName) Opened")
      }
    )

    let chromeResult = await executor.execute(.openApp("Chrome"))
    let finderResult = await executor.execute(.openApp("Finder"))

    XCTAssertEqual(chromeResult, .status("Chrome Opened"))
    XCTAssertEqual(finderResult, .status("Finder Opened"))
    XCTAssertEqual(launchedApplications, ["Chrome", "Finder"])
    XCTAssertEqual(logs.count, 2)
    XCTAssertTrue(logs.allSatisfy {
      $0.hasPrefix("[Diagnostics] tool=openApplication toolLatencyMs=")
    })
  }

  func testTaskResultSupportsFutureOutputTypes() {
    let card = NativeCard(
      title: "Weather",
      subtitle: "Current conditions",
      items: [.init(label: "Temperature", value: "21°")]
    )

    XCTAssertEqual(TaskResult.nativeCard(card), .nativeCard(card))
    XCTAssertEqual(
      TaskResult.conversation("Here is what I found."),
      .conversation("Here is what I found.")
    )
    XCTAssertEqual(
      TaskResult.error("The task could not be completed."),
      .error("The task could not be completed.")
    )
  }

  func testOnlyTextualTaskResultsHaveDisplayText() {
    XCTAssertEqual(TaskResult.status("Working…").displayText, "Working…")
    XCTAssertEqual(TaskResult.conversation("Done").displayText, "Done")
    XCTAssertEqual(TaskResult.error("Failed").displayText, "Failed")
    XCTAssertNil(TaskResult.nativeCard(NativeCard(title: "Weather")).displayText)
  }

  func testSystemControlsUseInjectedNativeResolver() async {
    var commands: [SystemControlCommand] = []
    var logs: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      systemControlResolver: { command in
        commands.append(command)
        return .status("Wi-Fi disabled.")
      }
    )

    let result = await executor.execute(.systemControl(.wifi(false)))

    XCTAssertEqual(result, .status("Wi-Fi disabled."))
    XCTAssertEqual(commands, [.wifi(false)])
    XCTAssertEqual(logs.count, 1)
    XCTAssertTrue(logs[0].hasPrefix(
      "[Diagnostics] tool=systemControl.wifi toolLatencyMs="
    ))
  }

  func testRealApplicationLaunchWhenEnabled() async throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["COVE_RUN_APPLICATION_INTEGRATION_TEST"] == "1"
    )

    let executor = TaskExecutor(log: { _ in })
    let result = await executor.execute(.openApp("Safari"))
    let multiOpenResults = await execute(
      IntentRouter().route("Open Safari and Finder"),
      with: executor
    )

    XCTAssertEqual(result, .status("Safari Opened"))
    XCTAssertEqual(multiOpenResults, [.status("Safari Opened"), .status("Finder Opened")])
  }

  func testRealSpotifyOpenQuitAndCloseWhenEnabled() async throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["COVE_RUN_APPLICATION_INTEGRATION_TEST"] == "1"
    )
    try XCTSkipUnless(
      FileManager.default.fileExists(atPath: "/Applications/Spotify.app")
    )

    let router = IntentRouter()
    let executor = TaskExecutor(log: { _ in })

    for closingPrompt in ["Quit Spotify", "Close Spotify"] {
      let openResults = await execute(router.route("Open Spotify"), with: executor)
      XCTAssertEqual(openResults, [.status("Spotify Opened")])
      try await Task.sleep(nanoseconds: 1_000_000_000)
      let closeResults = await execute(router.route(closingPrompt), with: executor)
      XCTAssertEqual(closeResults, [.status("Spotify Quit")])
      try await Task.sleep(nanoseconds: 1_000_000_000)
    }
  }

  private func execute(_ intent: CoveIntent, with executor: TaskExecutor) async -> [TaskResult] {
    switch intent {
    case .task(let task):
      return [await executor.execute(task)]
    case .tasks(let tasks):
      var results: [TaskResult] = []
      for task in tasks {
        results.append(await executor.execute(task))
      }
      return results
    case .conversation:
      return []
    }
  }
}

private struct StubLiveInformationProvider: LiveInformationProviding {
  let result: Result<LiveInformationResult, LiveInformationProviderError>

  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    result
  }
}
