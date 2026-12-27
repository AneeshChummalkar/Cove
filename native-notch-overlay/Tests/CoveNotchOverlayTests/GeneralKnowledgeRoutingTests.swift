import XCTest
@testable import CoveNotchOverlay

final class GeneralKnowledgeRoutingTests: XCTestCase {
  private let questions = ["What is the capital of France?", "What is photosynthesis?"]

  func testStableKnowledgeIsConversationNotLiveInformation() {
    for question in questions {
      XCTAssertEqual(IntentRouter().route(question), .conversation)
      XCTAssertEqual(IntentRouter().classifyCapability(for: question), .conversation)
      XCTAssertNil(IntentRouter().unsupportedResponse(for: question))
      XCTAssertNil(LiveInformationClassifier().classify(question))
    }
  }

  @MainActor
  func testKnowledgeQuestionsReachAuthorizedConversationalProvider() async {
    var inputs: [String] = []
    let live = KnowledgeLiveSpy()
    let service = ProviderFallbackService(selectedProvider: .openAI, authorizedCloudProviders: [.openAI], fallbackEnabled: true,
      serviceBuilder: { provider in
        XCTAssertEqual(provider, .openAI)
        return KnowledgeProvider { input in inputs.append(input); return "Injected educational response." }
      }, isConfigured: { _ in true })
    for question in questions {
      let finished = expectation(description: question)
      let conversation = ConversationViewModel(request: { try await service.request(input: $0) },
        minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 })
      conversation.onPresentationFinished = { finished.fulfill() }
      var sawResponse = false
      let observation = conversation.$state.sink {
        if case .response("Injected educational response.") = $0 { sawResponse = true }
      }
      let tasks = TaskPresentationViewModel(executor: TaskExecutor(log: { _ in }, liveInformationProvider: live))
      let submission = PromptSubmissionCoordinator(conversationViewModel: conversation, taskPresentationViewModel: tasks,
        isCoveLocalSelected: { false })
      XCTAssertEqual(submission.submit(question), .conversation)
      await fulfillment(of: [finished], timeout: 3)
      XCTAssertTrue(sawResponse)
      XCTAssertEqual(tasks.state, .idle)
      withExtendedLifetime(observation) {}
    }
    XCTAssertEqual(inputs, questions)
    let requests = await live.requests
    XCTAssertTrue(requests.isEmpty)
  }

  @MainActor
  func testCurrentInformationStillUsesLiveExecutor() async {
    let live = KnowledgeLiveSpy()
    let finished = expectation(description: "live request finished")
    let conversation = ConversationViewModel(request: { _ in XCTFail("Live request must bypass conversation"); return "Wrong" })
    let presentation = TaskPresentationViewModel(executor: TaskExecutor(log: { _ in }, liveInformationProvider: live),
      thinkingDisplayDurationNanoseconds: 0, minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0, informationalResultDisplayDurationNanoseconds: 0)
    presentation.onPresentationFinished = { finished.fulfill() }
    let submission = PromptSubmissionCoordinator(conversationViewModel: conversation, taskPresentationViewModel: presentation,
      isCoveLocalSelected: { false })
    let expected = LiveInformationRequest.market(.init(resolution: .instrument(.bitcoin), targetCurrency: .usd))
    XCTAssertEqual(submission.submit("What is Bitcoin worth right now?"), .task(.liveInformation(expected)))
    await fulfillment(of: [finished], timeout: 3)
    let requests = await live.requests
    XCTAssertEqual(requests, [expected])
    XCTAssertEqual(conversation.state, .idle)
    XCTAssertEqual(presentation.stepOutcomes.first?.result, .error("Live market data is temporarily unavailable."))
  }

  func testSharedInstructionsDistinguishKnowledgeWithoutWeakeningEvidence() {
    for instructions in [AIRequestStyle.notchInstructions, AIRequestStyle.coveLocalInstructions] {
      XCTAssertTrue(instructions.contains("general-knowledge questions using learned knowledge"))
      XCTAssertTrue(instructions.contains("educational explanations do not require live retrieval"))
      XCTAssertTrue(instructions.contains("question genuinely requires current external information"))
      XCTAssertTrue(instructions.contains("relevant source is unavailable"))
      XCTAssertTrue(instructions.contains("Never invent live observations, retrieved evidence, or tool results"))
      XCTAssertTrue(instructions.contains("without the required execution evidence"))
      XCTAssertFalse(instructions.contains("Say when live data is unavailable."))
    }
  }
}
private struct KnowledgeProvider: AIService {
  let operation: (String) -> String
  init(_ operation: @escaping (String) -> String) { self.operation = operation }
  func request(input: String) async throws -> String { operation(input) }
}
private actor KnowledgeLiveSpy: LiveInformationProviding {
  private(set) var requests: [LiveInformationRequest] = []
  func fetch(_ request: LiveInformationRequest) async -> Result<LiveInformationResult, LiveInformationProviderError> {
    requests.append(request)
    return .failure(.marketTemporarilyUnavailable)
  }
}
