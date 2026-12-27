import AppKit
import XCTest
@testable import CoveNotchOverlay

@MainActor
final class Phase5DiagnosticsTests: XCTestCase {
  func testDistinctSafeCloudFailureCategories() async {
    let secret = "PRIVATE-PROMPT-CREDENTIAL-URL"
    let transport = NSError(domain: "fixture", code: 3, userInfo: [NSLocalizedDescriptionKey: secret])
    let pairs: [(JSONHTTPClientError, AIProviderFailureKind)] = [
      (.transport(transport), .transport), (.transport(URLError(.cancelled)), .cancellation),
      (.transport(URLError(.timedOut)), .timeout), (.http(statusCode: 401, data: Data(secret.utf8)), .authentication),
      (.http(statusCode: 429, data: Data(secret.utf8)), .rateLimited),
      (.http(statusCode: 503, data: Data(secret.utf8)), .unavailable),
      (.responseDecoding(transport), .invalidResponse)
    ]
    for (error, kind) in pairs {
      for provider in AIProvider.cloudProviders + [.ollama] {
        let mapped = AIServiceError.from(error, provider: provider, apiMessage: secret)
        XCTAssertEqual(mapped.kind, kind)
        XCTAssertFalse(mapped.connectionDescription.contains(secret))
      }
    }
    for kind in [AIProviderFailureKind.rateLimited, .transport, .notConfigured, .unknownFailure] {
      let error = AIServiceError.provider(provider: .gemini, kind: kind)
      let finished = expectation(description: "typed diagnostic presented")
      let model = ConversationViewModel(request: { _ in throw error }, minimumThinkingDurationNanoseconds: 0,
        failureDisplayDurationNanoseconds: 0)
      var states: [ConversationPresentationState] = []
      let observation = model.$state.sink { states.append($0) }
      model.onPresentationFinished = { finished.fulfill() }
      model.sendMessage("Fixture")
      await fulfillment(of: [finished], timeout: 1)
      XCTAssertTrue(states.contains(.failure(error.localizedDescription)))
      XCTAssertEqual(model.state, .idle)
      withExtendedLifetime(observation) {}
    }
    XCTAssertEqual(OpenAIClientError.emptyResponse.aiServiceError.kind, .emptyResponse)
    XCTAssertEqual(OpenAIClientError.api(statusCode: 429, error: .init(message: secret, type: nil, code: nil, param: nil)).aiServiceError.kind, .rateLimited)
    let unknown = ProviderFallbackService(selectedProvider: .ollama, fallbackEnabled: false,
      serviceBuilder: { _ in Phase5Service { throw transport } }, isConfigured: { _ in true })
    do { _ = try await unknown.request(input: "Fixture"); XCTFail("Expected failure") }
    catch {
      XCTAssertEqual((error as? AIServiceError)?.kind, .unknownFailure)
      XCTAssertFalse(error.localizedDescription.contains(secret))
    }
  }

  func testSettingsDisappearanceCancelsAndRejectsOldAlertAfterReopening() async throws {
    let controller = AIViewController()
    var alerts: [String] = []
    controller.connectionAlertPresenter = { message, _, _ in alerts.append(message) }
    let started = expectation(description: "old connection running")
    var release: CheckedContinuation<String, Never>?
    let old = try XCTUnwrap(controller.startConnectionTest(provider: .ollama, selectedModel: "Fixture",
      service: Phase5Service { await withCheckedContinuation { release = $0; started.fulfill() } }))
    await fulfillment(of: [started], timeout: 1)
    XCTAssertTrue(controller.isTestingConnection)
    controller.viewWillDisappear()
    XCTAssertFalse(controller.isTestingConnection)
    XCTAssertTrue(old.isCancelled)
    let newer = try XCTUnwrap(controller.startConnectionTest(provider: .ollama, selectedModel: "Fixture",
      service: Phase5Service { "OK" }))
    await newer.value
    XCTAssertEqual(alerts, ["Connected successfully."])
    release?.resume(returning: "Late old output")
    await old.value
    XCTAssertEqual(alerts, ["Connected successfully."])
    XCTAssertFalse(controller.isTestingConnection)
  }

  func testSettingsPreservesTypedConnectionIdentityPrivacyAndDeadline() async throws {
    let controller = AIViewController()
    controller.connectionAlertPresenter = { _, _, _ in }
    let request = ModelRequest(message: "Reply with OK.",
      preferences: .init(provider: .ollama, models: ModelCapabilityCatalog.defaultModels(), fallbackEnabled: false),
      privacy: .localOnly, permittedDestinations: [.ollama], deadline: Date().addingTimeInterval(45))
    var captured: ModelRequest?
    let task = try XCTUnwrap(controller.startConnectionTest(provider: .ollama, selectedModel: "Fixture",
      service: TypedConnectionFixture { captured = $0; return "OK" }, request: request))
    await task.value
    XCTAssertEqual(captured, request)
    XCTAssertFalse(captured?.permits(.openAI) == true)
    XCTAssertFalse(controller.isTestingConnection)
  }

  func testSettingsRejectsEmptyGenerationAndRecovers() async throws {
    let controller = AIViewController()
    var alerts: [String] = []
    controller.connectionAlertPresenter = { message, information, _ in alerts.append(message + information) }
    let empty = try XCTUnwrap(controller.startConnectionTest(provider: .ollama, selectedModel: "Fixture",
      service: Phase5Service { " " }))
    await empty.value
    XCTAssertTrue(alerts.first?.contains("empty response") == true)
    let recovered = try XCTUnwrap(controller.startConnectionTest(provider: .ollama, selectedModel: "Fixture",
      service: Phase5Service { "OK" }))
    await recovered.value
    XCTAssertTrue(alerts.last?.contains("Connected successfully.") == true)
    XCTAssertFalse(controller.isTestingConnection)
  }

  func testConnectionDeadlineIncludesAvailabilityWithoutStartingGeneration() async {
    let origin = Date()
    let clock = TestConnectionClock(origin)
    let runtime = Phase5AvailabilityRuntime { clock.value = origin.addingTimeInterval(46) }
    let tester = LocalConnectionTester(runtime: runtime, log: { _ in }, now: { clock.value })
    let report = await tester.run(deadline: origin.addingTimeInterval(45))
    XCTAssertTrue(report.availabilityPassed)
    XCTAssertFalse(report.generationSucceeded)
    XCTAssertFalse(report.generationAttempted)
    XCTAssertEqual(report.failure?.category, .timeout)
    XCTAssertTrue(report.userMessage.contains("Generation was not attempted"))
    let calls = await runtime.calls
    XCTAssertEqual(calls, 0)
  }
}

private struct Phase5Service: AIService {
  let operation: @MainActor () async throws -> String
  func request(input: String) async throws -> String { try await operation() }
}
private final class TestConnectionClock: @unchecked Sendable {
  private let lock = NSLock()
  private var storage: Date
  init(_ value: Date) { storage = value }
  var value: Date {
    get { lock.lock(); defer { lock.unlock() }; return storage }
    set { lock.lock(); defer { lock.unlock() }; storage = newValue }
  }
}
private actor Phase5AvailabilityRuntime: LocalInferenceRuntime {
  let onAvailability: @Sendable () -> Void
  var calls = 0
  init(onAvailability: @escaping @Sendable () -> Void) { self.onAvailability = onAvailability }
  func availability() -> LocalRuntimeAvailability { onAvailability(); return .available(CoveLocalModelRegistry.appleSystemModel) }
  func request(input: String) -> String { calls += 1; return "Wrong" }
  func requestStreaming(input: String, onPartialResponse: @escaping AIResponseUpdate) -> String { calls += 1; return "Wrong" }
}

private struct TypedConnectionFixture: AIService {
  let operation: @MainActor (ModelRequest) async throws -> String
  func request(input: String) async throws -> String { XCTFail("Must use the typed connection contract"); return "Wrong" }
  func request(_ request: ModelRequest, onPartialResponse: AIResponseUpdate?) async throws -> String { try await operation(request) }
}
