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
    // Match the stub executor with a deterministic registry rather than installed apps.
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "chrome", "finder", "terminal"].contains(target.lowercased())
      },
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
      XCTAssertEqual(conversation.state, .idle)
    }
  }

  @MainActor
  func testConversationUsesNotchPresentationAndBypassesTasks() async {
    let conversation = ConversationViewModel(
      request: { _ in "Hello from Cove." },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 100_000_000 }
    )
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { .status("\($0) Opened") })
    )
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation
    )

    coordinator.submit("hello")

    XCTAssertEqual(conversation.state, .thinking)
    XCTAssertEqual(presentation.state, .idle)

    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(conversation.state, .response("Hello from Cove."))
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
    // Match the stub executor with a deterministic registry rather than installed apps.
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "chrome", "finder", "terminal"].contains(target.lowercased())
      },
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
    XCTAssertEqual(conversation.state, .idle)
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

    presentation.present(.liveInformation(.weather(
      .init(location: nil, period: .current, metric: .summary)
    )))
    XCTAssertEqual(presentation.activityKind, .search)

    presentation.present(.openApp("Search Cove documentation"))
    XCTAssertEqual(presentation.activityKind, .search)

    presentation.present(.systemControl(.brightness(.increase)))
    XCTAssertEqual(presentation.activityKind, .systemAction)
  }

  @MainActor
  func testSystemControlShowsNativeFeedbackBeforeCollapsing() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        systemControlResolver: { _ in .status("Brightness 60%.") }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 60_000_000
    )

    presentation.present(.systemControl(.brightness(.set(60))))
    XCTAssertEqual(presentation.state, .thinking)

    try? await Task.sleep(nanoseconds: 15_000_000)
    // The injected legacy control resolver supplies acceptance, without readback evidence.
    XCTAssertEqual(presentation.state, .success("Request accepted; completion not verified."))

    try? await Task.sleep(nanoseconds: 70_000_000)
    XCTAssertEqual(presentation.state, .idle)
  }

  @MainActor
  func testSafariPresentsExecutingThenCollapsesWithoutAResultHold() async {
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
      resultDisplayDurationNanoseconds: 500_000_000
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

    try? await Task.sleep(nanoseconds: 50_000_000)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertTrue(didFinish)
  }

  @MainActor
  func testInvalidCommandShowsFailureBeforeCollapsing() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: { _ in .error("Unable to open Missing App.") }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 100_000_000
    )

    presentation.present(.openApp("Missing App"))
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(
      presentation.state,
      .failure("Unable to open Missing App.")
    )

    try? await Task.sleep(nanoseconds: 120_000_000)
    XCTAssertEqual(presentation.state, .idle)
  }

  @MainActor
  func testLiveInformationUsesReadableInformationalDwell() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        liveInformationProvider: PresentationLiveProvider(
          result: .success(.init(
            responseText: "BTC: $63,414.00", sources: ["Gold API"], timestamp: Date()
          ))
        )
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 5_000_000,
      informationalResultDisplayDurationNanoseconds: 80_000_000
    )

    presentation.present(.liveInformation(.market(.init(
      resolution: .instrument(.bitcoin), targetCurrency: .usd
    ))))
    try? await Task.sleep(nanoseconds: 15_000_000)
    XCTAssertEqual(presentation.state, .success("BTC: $63,414.00"))

    try? await Task.sleep(nanoseconds: 25_000_000)
    XCTAssertEqual(
      presentation.state, .success("BTC: $63,414.00"),
      "Live information must remain visible beyond the ordinary task dwell"
    )

    try? await Task.sleep(nanoseconds: 70_000_000)
    XCTAssertEqual(presentation.state, .idle)
  }

  @MainActor
  func testAuthoritativeWeatherResultCannotReceiveAppendedModelProse() async {
    var conversationRequests: [String] = []
    let conversation = ConversationViewModel(
      request: {
        conversationRequests.append($0)
        return "Unrelated generated sentence."
      }
    )
    let expected = "Hyderabad: 78°F, Cloudy, H:86° L:74°"
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        liveInformationProvider: PresentationLiveProvider(
          result: .success(.init(
            responseText: expected,
            sources: ["Open-Meteo"],
            timestamp: Date()
          ))
        )
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      informationalResultDisplayDurationNanoseconds: 100_000_000
    )
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      isCoveLocalSelected: { true }
    )

    XCTAssertEqual(
      coordinator.submit("What's the weather in Hyderabad?"),
      .task(.liveInformation(.weather(.init(
        location: "Hyderabad", period: .current, metric: .summary
      ))))
    )
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(presentation.state, .success(expected))
    XCTAssertEqual(conversation.state, .idle)
    XCTAssertEqual(conversationRequests, [])
  }

  @MainActor
  func testActionTimingDoesNotUseInformationalDwell() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        systemControlResolver: { _ in .status("Brightness 60%.") }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 10_000_000,
      informationalResultDisplayDurationNanoseconds: 200_000_000
    )
    presentation.present(.systemControl(.brightness(.set(60))))
    try? await Task.sleep(nanoseconds: 35_000_000)
    XCTAssertEqual(presentation.state, .idle)
  }
}

private struct PresentationLiveProvider: LiveInformationProviding {
  let result: Result<LiveInformationResult, LiveInformationProviderError>
  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> { result }
}
