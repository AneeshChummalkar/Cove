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

  func testSafariLaunchSuccessReturnsOpenedStatus() {
    var logs: [String] = []
    var launchCount = 0
    let executor = TaskExecutor(
      log: { logs.append($0) },
      launchSafari: {
        launchCount += 1
        return true
      }
    )

    let result = executor.execute(.openApp("Safari"))

    XCTAssertEqual(result, .status("Opened Safari"))
    XCTAssertEqual(launchCount, 1)
    XCTAssertEqual(logs, ["Executing OpenApp(Safari)"])
  }

  func testSafariLaunchFailureReturnsError() {
    let executor = TaskExecutor(
      log: { _ in },
      launchSafari: { false }
    )

    let result = executor.execute(.openApp("Safari"))

    XCTAssertEqual(result, .error("Unable to open Safari."))
  }

  func testPlaceholderAppTasksRemainUnchanged() {
    var logs: [String] = []
    var didLaunchSafari = false
    let executor = TaskExecutor(
      log: { logs.append($0) },
      launchSafari: {
        didLaunchSafari = true
        return true
      }
    )

    let chromeResult = executor.execute(.openApp("Chrome"))
    let finderResult = executor.execute(.openApp("Finder"))

    XCTAssertEqual(chromeResult, .status("Opening Chrome…"))
    XCTAssertEqual(finderResult, .status("Opening Finder…"))
    XCTAssertFalse(didLaunchSafari)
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

  @MainActor
  func testConversationBypassesTaskExecutor() {
    var executionLogs: [String] = []
    let executor = TaskExecutor(log: { executionLogs.append($0) })
    let viewModel = ConversationViewModel(taskExecutor: executor)

    viewModel.sendMessage("Tell me a joke")

    XCTAssertTrue(executionLogs.isEmpty)
    XCTAssertTrue(viewModel.isTyping)
    XCTAssertEqual(
      viewModel.messages.map(\.text),
      ["Tell me a joke"]
    )
  }

  @MainActor
  func testTaskResultsAppearInConversation() {
    let viewModel = ConversationViewModel(
      taskExecutor: TaskExecutor(
        log: { _ in },
        launchSafari: { true }
      )
    )

    let expectations: [(input: String, response: String)] = [
      ("weather", "Preparing weather…"),
      ("open safari", "Opened Safari"),
      ("launch safari", "Opened Safari"),
      ("open chrome", "Opening Chrome…"),
      ("open finder", "Opening Finder…")
    ]

    for expectation in expectations {
      viewModel.clearConversation()
      viewModel.sendMessage(expectation.input)

      XCTAssertFalse(viewModel.isTyping)
      XCTAssertEqual(
        viewModel.messages.map(\.text),
        [expectation.input, expectation.response]
      )
      XCTAssertEqual(
        viewModel.messages.map(\.role),
        [.user, .assistant]
      )
    }
  }

  func testOnlyTextualTaskResultsHaveDisplayText() {
    XCTAssertEqual(TaskResult.status("Working…").displayText, "Working…")
    XCTAssertEqual(TaskResult.conversation("Done").displayText, "Done")
    XCTAssertEqual(TaskResult.error("Failed").displayText, "Failed")
    XCTAssertNil(TaskResult.nativeCard(NativeCard(title: "Weather")).displayText)
  }

  func testRealSafariLaunchWhenEnabled() throws {
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["COVE_RUN_SAFARI_INTEGRATION_TEST"] == "1"
    )

    let result = TaskExecutor(log: { _ in }).execute(.openApp("Safari"))

    XCTAssertEqual(result, .status("Opened Safari"))
  }
}
