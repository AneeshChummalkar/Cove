import XCTest
@testable import CoveNotchOverlay

final class TaskPresentationTests: XCTestCase {
  func testIdleHasNoTaskPresentationAssets() {
    XCTAssertNil(TaskPresentationState.idle.content)
    XCTAssertNil(TaskPresentationState.idle.message)
  }

  func testOnlyCompletionStatesHaveTaskIcons() {
    XCTAssertEqual(
      TaskPresentationState.thinking.content,
      TaskPresentationContent(indicator: nil, message: "Thinking...")
    )
    XCTAssertEqual(
      TaskPresentationState.executing("Opening Safari...").content,
      TaskPresentationContent(
        indicator: nil,
        message: "Opening Safari..."
      )
    )
    XCTAssertEqual(
      TaskPresentationState.success("Safari Opened").content?.indicator,
      "✓"
    )
    XCTAssertEqual(
      TaskPresentationState.failure("Unable to open Safari.").content?.indicator,
      "⚠"
    )
  }

  @MainActor
  func testTaskPromptsBypassConversationHistory() {
    let conversation = ConversationViewModel()
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { .status("\($0) Opened") })
    )
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation
    )

    for prompt in [
      "open safari",
      "launch safari",
      "weather",
      "open chrome",
      "open finder"
    ] {
      coordinator.submit(prompt)
      XCTAssertTrue(conversation.messages.isEmpty)
    }
  }

  @MainActor
  func testConversationUsesChatAndBypassesTaskPresentation() {
    let conversation = ConversationViewModel()
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { .status("\($0) Opened") })
    )
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation
    )

    coordinator.submit("hello")

    XCTAssertEqual(conversation.messages.map(\.text), ["hello"])
    XCTAssertTrue(conversation.isTyping)
    XCTAssertEqual(presentation.state, .idle)
  }

  @MainActor
  func testMultipleCommandsExecuteSequentially() async {
    var executedApplications: [String] = []
    let conversation = ConversationViewModel()
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: { appName in
          executedApplications.append(appName)
          return .status("\(appName) Opened")
        }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 1_000_000
    )
    var didFinish = false
    presentation.onPresentationFinished = {
      didFinish = true
    }
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation
    )

    let intent = coordinator.submit("Open Safari and then Finder and then Terminal")
    XCTAssertEqual(
      intent,
      .tasks([
        .openApp("Safari"),
        .openApp("Finder"),
        .openApp("Terminal")
      ])
    )

    try? await Task.sleep(nanoseconds: 80_000_000)

    XCTAssertEqual(executedApplications, ["Safari", "Finder", "Terminal"])
    XCTAssertTrue(conversation.messages.isEmpty)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertTrue(didFinish)
  }

  @MainActor
  func testTaskActivityKindsDistinguishSystemAndSearchWork() {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { .status("Opened \($0)") })
    )

    presentation.present(.openApp("Safari"))
    XCTAssertEqual(presentation.activityKind, .systemAction)

    presentation.present(.fileOperation(.createFolder("Projects")))
    XCTAssertEqual(presentation.activityKind, .systemAction)

    presentation.present(.weather)
    XCTAssertEqual(presentation.activityKind, .search)

    presentation.present(.openApp("Search Cove documentation"))
    XCTAssertEqual(presentation.activityKind, .search)
  }

  @MainActor
  func testSafariPresentsExecutingThenSuccessAndCollapses() async {
    var didExecute = false
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: { appName in
          didExecute = true
          return .status("\(appName) Opened")
        }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 40_000_000,
      resultDisplayDurationNanoseconds: 60_000_000
    )
    var didFinish = false
    presentation.onPresentationFinished = {
      didFinish = true
    }

    presentation.present(.openApp("Safari"))
    XCTAssertEqual(presentation.state, .thinking)

    try? await Task.sleep(nanoseconds: 15_000_000)
    XCTAssertTrue(didExecute)
    XCTAssertEqual(presentation.state, .executing("Opening Safari..."))

    try? await Task.sleep(nanoseconds: 40_000_000)
    XCTAssertEqual(presentation.state, .success("Safari Opened"))

    try? await Task.sleep(nanoseconds: 70_000_000)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertTrue(didFinish)
  }

  @MainActor
  func testSafariFailurePresentation() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: { _ in .error("Unable to open Safari.") }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000
    )

    presentation.present(.openApp("Safari"))
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(
      presentation.state,
      .failure("Unable to open Safari.")
    )
  }
}
