import XCTest
@testable import CoveNotchOverlay

final class TaskExecutorTests: XCTestCase {
  func testWeatherTaskLogsExecutionAndSucceeds() {
    var logs: [String] = []
    let executor = TaskExecutor(log: { logs.append($0) })

    let result = executor.execute(.weather)

    XCTAssertEqual(result, .success)
    XCTAssertEqual(logs, ["Executing Weather Task"])
  }

  func testOpenAppTasksLogExecutionAndSucceed() {
    var logs: [String] = []
    let executor = TaskExecutor(log: { logs.append($0) })

    let safariResult = executor.execute(.openApp("Safari"))
    let chromeResult = executor.execute(.openApp("Chrome"))
    let finderResult = executor.execute(.openApp("Finder"))

    XCTAssertEqual(safariResult, .success)
    XCTAssertEqual(chromeResult, .success)
    XCTAssertEqual(finderResult, .success)
    XCTAssertEqual(
      logs,
      [
        "Executing OpenApp(Safari)",
        "Executing OpenApp(Chrome)",
        "Executing OpenApp(Finder)"
      ]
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
