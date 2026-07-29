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

  func testOpenAppTasksLogExecutionAndReturnStatuses() {
    var logs: [String] = []
    let executor = TaskExecutor(log: { logs.append($0) })

    let safariResult = executor.execute(.openApp("Safari"))
    let chromeResult = executor.execute(.openApp("Chrome"))
    let finderResult = executor.execute(.openApp("Finder"))

    XCTAssertEqual(safariResult, .status("Opening Safari…"))
    XCTAssertEqual(chromeResult, .status("Opening Chrome…"))
    XCTAssertEqual(finderResult, .status("Opening Finder…"))
    XCTAssertEqual(
      logs,
      [
        "Executing OpenApp(Safari)",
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
  }
}
