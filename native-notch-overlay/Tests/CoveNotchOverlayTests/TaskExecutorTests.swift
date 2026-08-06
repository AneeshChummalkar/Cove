import XCTest
@testable import CoveNotchOverlay

final class TaskExecutorTests: XCTestCase {
  func testWeatherTaskLogsExecutionAndReturnsStatus() {
    var logs: [String] = []
    let executor = TaskExecutor(log: { logs.append($0) })

    let result = executor.execute(.weather)

    XCTAssertEqual(result, .status("Preparing weather…"))
    XCTAssertEqual(logs, ["Executing Weather Task"])
  }

  func testApplicationLaunchSuccessReturnsOpenedStatus() {
    var logs: [String] = []
    var launchedApplications: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      openResolver: { appName in
        launchedApplications.append(appName)
        return .status("\(appName) Opened")
      }
    )

    let result = executor.execute(.openApp("Spotify"))

    XCTAssertEqual(result, .status("Spotify Opened"))
    XCTAssertEqual(launchedApplications, ["Spotify"])
    XCTAssertEqual(logs, ["Executing OpenApp(Spotify)"])
  }

  func testApplicationLaunchFailureReturnsError() {
    let executor = TaskExecutor(
      log: { _ in },
      openResolver: { _ in
        .error("Could not find application, file, folder, or website.")
      }
    )

    let result = executor.execute(.openApp("Missing App"))

    XCTAssertEqual(
      result,
      .error("Could not find application, file, folder, or website.")
    )
  }

  func testEveryApplicationUsesGenericLauncher() {
    var logs: [String] = []
    var launchedApplications: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      openResolver: { appName in
        launchedApplications.append(appName)
        return .status("\(appName) Opened")
      }
    )

    let chromeResult = executor.execute(.openApp("Chrome"))
    let finderResult = executor.execute(.openApp("Finder"))

    XCTAssertEqual(chromeResult, .status("Chrome Opened"))
    XCTAssertEqual(finderResult, .status("Finder Opened"))
    XCTAssertEqual(launchedApplications, ["Chrome", "Finder"])
    XCTAssertEqual(
      logs,
      [
        "Executing OpenApp(Chrome)",
        "Executing OpenApp(Finder)"
      ]
    )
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

  func testSystemControlsUseInjectedNativeResolver() {
    var commands: [SystemControlCommand] = []
    var logs: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      systemControlResolver: { command in
        commands.append(command)
        return .status("Wi-Fi disabled.")
      }
    )

    let result = executor.execute(.systemControl(.wifi(false)))

    XCTAssertEqual(result, .status("Wi-Fi disabled."))
    XCTAssertEqual(commands, [.wifi(false)])
    XCTAssertEqual(logs, ["Executing SystemControl(wifi(false))"])
  }

  func testRealApplicationLaunchWhenEnabled() throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["COVE_RUN_APPLICATION_INTEGRATION_TEST"] == "1"
    )

    let result = TaskExecutor(log: { _ in }).execute(.openApp("Safari"))

    XCTAssertEqual(result, .status("Safari Opened"))
  }
}
