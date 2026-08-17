import Combine
import XCTest
@testable import CoveNotchOverlay

final class CapabilityRoutingTests: XCTestCase {
  private let router = IntentRouter()

  func testComputationMatrixUsesDeterministicCalculationCapability() async {
    let cases = [
      ("2 + 1", "3"),
      ("17 * 24", "408"),
      ("37% of 250", "92.5"),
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

  func testApplicationMatrixPreservesActionVerbAndRequiresQuitConfirmation() async {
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
    XCTAssertEqual(
      quitResult,
      .error("Confirmation is required before this action can run.")
    )
    XCTAssertEqual(opened, ["Spotify"])
    XCTAssertEqual(quit, [])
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

  func testUnsupportedCurrentEquityRequestNeverFallsThroughToConversation() async {
    let prompt = "What is Apple's stock price right now?"
    guard case .task(.liveInformation(let request)) = router.route(prompt) else {
      return XCTFail("Current equity request must stay in the authoritative live-data path")
    }
    XCTAssertNotEqual(router.route(prompt), .conversation)

    let result = await TaskExecutor(log: { _ in }).execute(.liveInformation(request))
    XCTAssertEqual(result, .error("I don't have live data for that asset yet."))
  }

  func testConversationMatrixRemainsConversation() {
    for input in [
      "Hi", "Who are you?", "Explain recursion.", "Explain black holes.",
      "Why is the sky blue?", "What is Bitcoin?", "What is USD?", "Bitcoin"
    ] {
      XCTAssertEqual(router.classifyCapability(for: input), .conversation, input)
      XCTAssertEqual(router.route(input), .conversation, input)
    }
  }

  func testEvaluationMarketWeatherAndMacMatrixUsesAuthoritativeCapabilities() {
    let cases: [(String, CoveIntent)] = [
      ("BTC price", .task(.liveInformation(.market(.init(
        resolution: .instrument(.bitcoin), targetCurrency: .usd
      ))))),
      ("BTC in INR", .task(.liveInformation(.market(.init(
        resolution: .instrument(.bitcoin), targetCurrency: .inr
      ))))),
      ("gold in INR", .task(.liveInformation(.market(.init(
        resolution: .instrument(.gold), targetCurrency: .inr
      ))))),
      ("ETH in USD", .task(.liveInformation(.market(.init(
        resolution: .instrument(.ethereum), targetCurrency: .usd
      ))))),
      ("weather in Hyderabad", .task(.liveInformation(.weather(.init(
        location: "Hyderabad", period: .current, metric: .summary
      ))))),
      ("weather tomorrow in Hyderabad", .task(.liveInformation(.weather(.init(
        location: "Hyderabad", period: .tomorrow, metric: .summary
      ))))),
      ("will it rain in Hyderabad?", .task(.liveInformation(.weather(.init(
        location: "Hyderabad", period: .current, metric: .precipitation
      ))))),
      ("Open Safari", .task(.openApp("Safari"))),
      ("Quit Spotify", .task(.quitApp("Spotify"))),
      ("Increase brightness", .task(.systemControl(.brightness(.increase))))
    ]

    for (prompt, expected) in cases {
      XCTAssertEqual(router.route(prompt), expected, prompt)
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
    guard case .confirmation(let request) = presentation.state else {
      return XCTFail("Quit should wait for Cove confirmation")
    }
    XCTAssertEqual(request.title, "Quit Spotify?")

    presentation.confirmPendingAction()
    try? await Task.sleep(nanoseconds: 10_000_000)
    XCTAssertEqual(presentation.state, .executing("Quitting Spotify..."))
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
