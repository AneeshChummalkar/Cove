import Combine
import XCTest
@testable import CoveNotchOverlay

final class CapabilityRoutingTests: XCTestCase {
  private let router = IntentRouter()

  func testComputationMatrixUsesDeterministicCalculationCapability() async {
    let cases = [
      ("2 + 1", "3"),
      ("17 * 24", "408"),
      ("144 / 12", "12"),
      ("What is 2^10?", "1024"),
      ("Calculate 37% of 250", "92.5")
    ]

    for (input, expected) in cases {
      XCTAssertEqual(router.classifyCapability(for: input), .calculation(input), input)
      XCTAssertEqual(router.route(input), .task(.calculation(input)), input)
      let result = await TaskExecutor(log: { _ in }).execute(.calculation(input))
      XCTAssertEqual(result, .status(expected), input)
    }
  }

  func testCalculationNeverUsesApplicationLauncher() async {
    var openedTargets: [String] = []
    let executor = TaskExecutor(
      log: { _ in },
      openResolver: {
        openedTargets.append($0)
        return .status("Unexpected")
      }
    )

    let result = await executor.execute(.calculation("2 + 1"))
    XCTAssertEqual(result, .status("3"))
    XCTAssertEqual(openedTargets, [])
    XCTAssertEqual(router.route("Open Calculator"), .task(.openApp("Calculator")))
  }

  func testApplicationMatrixPreservesActionVerbThroughExecutorResult() async {
    let routingCases: [(String, TaskType)] = [
      ("Open Spotify", .openApp("Spotify")),
      ("Launch Spotify", .openApp("Spotify")),
      ("Quit Spotify", .quitApp("Spotify")),
      ("Close Spotify", .quitApp("Spotify"))
    ]
    for (input, task) in routingCases {
      XCTAssertEqual(router.route(input), .task(task), input)
    }

    var opened: [String] = []
    var quit: [String] = []
    let executor = TaskExecutor(
      log: { _ in },
      openResolver: {
        opened.append($0)
        return .status("\($0) Opened")
      },
      quitResolver: {
        quit.append($0)
        return .status("\($0) Quit")
      }
    )

    let openResult = await executor.execute(.openApp("Spotify"))
    let quitResult = await executor.execute(.quitApp("Spotify"))
    XCTAssertEqual(openResult, .status("Spotify Opened"))
    XCTAssertEqual(quitResult, .status("Spotify Quit"))
    XCTAssertEqual(opened, ["Spotify"])
    XCTAssertEqual(quit, ["Spotify"])
  }

  func testLiveInformationMatrixUsesTypedCapability() {
    let cases: [(String, LiveInformationRequest)] = [
      (
        "Current gold price",
        .market(.init(resolution: .instrument(.gold), targetCurrency: .usd))
      ),
      (
        "Current Bitcoin price",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "Current India cricket score",
        .sportsScore
      ),
      (
        "What is the current price of gold?",
        .market(.init(resolution: .instrument(.gold), targetCurrency: .usd))
      ),
      (
        "What is Bitcoin worth right now?",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "What is India's cricket score right now?",
        .sportsScore
      ),
      (
        "how much is BTC",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "gold price",
        .market(.init(resolution: .instrument(.gold), targetCurrency: .usd))
      ),
      (
        "Ethereum price right now",
        .market(.init(resolution: .instrument(.ethereum), targetCurrency: .usd))
      ),
      (
        "What is BTC at?",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "What's the S&P 500 at?",
        .market(.init(resolution: .instrument(.sp500), targetCurrency: .usd))
      ),
      (
        "price of Bitcoin",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "Bitcoin value right now",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
      ),
      (
        "price of gold",
        .market(.init(resolution: .instrument(.gold), targetCurrency: .usd))
      ),
      (
        "gold value right now",
        .market(.init(resolution: .instrument(.gold), targetCurrency: .usd))
      ),
      (
        "Bitcoin price in INR",
        .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .inr))
      ),
      (
        "100 USD in INR",
        .currencyExchange(.init(base: .usd, quote: .inr, amount: 100))
      ),
      (
        "Weather in Hyderabad tomorrow",
        .weather(.init(location: "Hyderabad", period: .tomorrow, metric: .summary))
      )
    ]

    for (input, request) in cases {
      XCTAssertEqual(router.classifyCapability(for: input), .liveInformation(request), input)
      XCTAssertEqual(router.route(input), .task(.liveInformation(request)), input)
    }
  }

  func testBitcoinWorthRightNowCannotFallThroughToAnotherCapability() {
    let input = "What's Bitcoin worth right now?"
    let request = LiveInformationRequest.market(
      .init(resolution: .instrument(.bitcoin), targetCurrency: .usd)
    )

    XCTAssertEqual(router.classifyCapability(for: input), .liveInformation(request))
    XCTAssertEqual(router.route(input), .task(.liveInformation(request)))
    XCTAssertNotEqual(router.classifyCapability(for: input), .conversation)
    XCTAssertNotEqual(router.classifyCapability(for: input), .calculation(input))
    XCTAssertNotEqual(router.classifyCapability(for: input), .macAction(.openApp("Bitcoin")))
  }

  func testConversationMatrixRemainsConversation() {
    for input in [
      "Hi", "Who are you?", "Explain recursion.", "Explain black holes.",
      "What is Bitcoin?", "What is USD?", "Bitcoin"
    ] {
      XCTAssertEqual(router.classifyCapability(for: input), .conversation, input)
      XCTAssertEqual(router.route(input), .conversation, input)
    }
  }

  @MainActor
  func testDeterministicCapabilitiesBypassLocalModelPlanner() async {
    let planner = RecordingCapabilityPlanner()
    var conversationInputs: [String] = []
    var openedTargets: [String] = []
    let conversation = ConversationViewModel(
      request: {
        conversationInputs.append($0)
        return "Model response"
      }
    )
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: {
          openedTargets.append($0)
          return .status("\($0) Opened")
        },
        liveInformationProvider: CapabilityStubLiveProvider(
          result: .failure(.marketTemporarilyUnavailable)
        )
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 100_000_000
    )
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )

    coordinator.submit("2 + 1")
    try? await Task.sleep(nanoseconds: 5_000_000)
    XCTAssertEqual(presentation.state, .success("3"))

    coordinator.submit("What is Bitcoin worth right now?")
    try? await Task.sleep(nanoseconds: 5_000_000)
    XCTAssertEqual(
      presentation.state,
      .failure("Live market data is temporarily unavailable.")
    )

    let plannedInputs = await planner.recordedInputs()
    XCTAssertEqual(plannedInputs, [])
    XCTAssertEqual(conversationInputs, [])
    XCTAssertEqual(openedTargets, [])
  }

  @MainActor
  func testQuitPresentationNeverClaimsItIsOpeningApplication() async {
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        quitResolver: { .status("\($0) Quit") }
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 50_000_000,
      resultDisplayDurationNanoseconds: 1_000_000
    )

    presentation.present(.quitApp("Spotify"))
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(presentation.state, .executing("Quitting Spotify..."))
    XCTAssertNotEqual(presentation.state, .executing("Opening Spotify..."))
  }
}

private struct CapabilityStubLiveProvider: LiveInformationProviding {
  let result: Result<LiveInformationResult, LiveInformationProviderError>

  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    result
  }
}

private actor RecordingCapabilityPlanner: LocalActionPlanning {
  private var inputs: [String] = []

  func plan(input: String) -> LocalActionPlan {
    inputs.append(input)
    return .conversation
  }

  func recordedInputs() -> [String] {
    inputs
  }
}
