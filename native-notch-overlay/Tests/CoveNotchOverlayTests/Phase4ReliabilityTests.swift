import XCTest
@testable import CoveNotchOverlay

@MainActor
final class Phase4ReliabilityTests: XCTestCase {
  private func service(now: @escaping () -> Date = Date.init,
                       availability: @escaping (AIProvider, String) async throws -> ModelAvailabilityObservation = { _, _ in .unknown },
                       operation: @escaping @MainActor (AIProvider, AIResponseUpdate?) async throws -> String) -> ProviderFallbackService {
    ProviderFallbackService(selectedProvider: .gemini, authorizedCloudProviders: [.gemini, .openAI, .claude],
      fallbackEnabled: true, serviceBuilder: { provider in
        Phase4Service { update in try await operation(provider, update) }
      }, isConfigured: { _ in true }, availability: availability, now: now)
  }

  func testStreamingFailureBeforeOrAfterPartialNeverFallsBackAndClosesCallbacks() async {
    for emitsPartial in [false, true] {
      var attempts: [AIProvider] = []
      var saved: AIResponseUpdate?
      var updates: [String] = []
      let adapter = service { provider, update in
        attempts.append(provider); saved = update
        if emitsPartial { update?("Partial") }
        throw AIServiceError.provider(provider: provider, kind: .transport)
      }
      do { _ = try await adapter.request(input: "Fixture", onPartialResponse: { updates.append($0) }); XCTFail("Expected failure") }
      catch { XCTAssertEqual((error as? AIServiceError)?.kind, .transport) }
      saved?("Late")
      XCTAssertEqual(attempts, [.gemini])
      XCTAssertEqual(updates, emitsPartial ? ["Partial"] : [])
    }
  }

  func testStreamingEmptyOrSuccessfulCompletionClosesCallbacks() async {
    for output in [" ", "Complete"] {
      var attempts: [AIProvider] = []
      var saved: AIResponseUpdate?
      var updates: [String] = []
      let adapter = service { provider, update in attempts.append(provider); saved = update; return output }
      do {
        let answer = try await adapter.request(input: "Fixture", onPartialResponse: { updates.append($0) })
        XCTAssertEqual(answer, "Complete")
      } catch { XCTAssertEqual((error as? AIServiceError)?.kind, .emptyResponse) }
      saved?("After terminal outcome")
      XCTAssertTrue(updates.isEmpty)
      XCTAssertEqual(attempts, [.gemini])
    }
  }

  func testCancellationClosesForeignTaskCallbacksWhileProviderStillPending() async {
    let started = expectation(description: "provider pending")
    var release: CheckedContinuation<String, Never>?
    var saved: AIResponseUpdate?
    var updates: [String] = []
    var attempts: [AIProvider] = []
    let adapter = service { provider, update in
      attempts.append(provider); saved = update; update?("Partial")
      return await withCheckedContinuation { release = $0; started.fulfill() }
    }
    let pending = Task { try await adapter.request(input: "Fixture", onPartialResponse: { updates.append($0) }) }
    await fulfillment(of: [started], timeout: 1)
    pending.cancel()
    saved?("Callback from an uncancelled task")
    XCTAssertEqual(updates, ["Partial"])
    release?.resume(returning: "Late final")
    do { _ = try await pending.value; XCTFail("Expected cancellation") }
    catch { XCTAssertTrue(error is CancellationError) }
    XCTAssertEqual(attempts, [.gemini])
  }

  func testExpiredStreamRejectsForeignCallbacksAndLateCompletion() async {
    let clock = Phase4Clock()
    let started = expectation(description: "stream pending")
    var release: CheckedContinuation<String, Never>?
    var saved: AIResponseUpdate?
    var updates: [String] = []
    var attempts: [AIProvider] = []
    let adapter = service(now: { clock.now }) { provider, callback in
      attempts.append(provider); saved = callback
      return await withCheckedContinuation { release = $0; started.fulfill() }
    }
    let pending = Task { try await adapter.request(input: "Fixture", onPartialResponse: { updates.append($0) }) }
    await fulfillment(of: [started], timeout: 1)
    clock.advance(46)
    saved?("Late partial")
    release?.resume(returning: "Late final")
    do { _ = try await pending.value; XCTFail("Expected timeout") }
    catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
    XCTAssertTrue(updates.isEmpty)
    XCTAssertEqual(attempts, [.gemini])
  }

  func testDeadlineExpiryDuringDispatchAvailabilityDoesNotDispatchOrFallback() async {
    let clock = Phase4Clock()
    var checks: [AIProvider: Int] = [:]
    var attempts: [AIProvider] = []
    let adapter = service(now: { clock.now }, availability: { provider, _ in
      checks[provider, default: 0] += 1
      if provider == .gemini, checks[provider] == 2 { clock.advance(46) }
      return .init(runtimeReachable: .available, modelAvailable: .available)
    }) { provider, _ in attempts.append(provider); return "Wrong" }
    do { _ = try await adapter.request(input: "Fixture"); XCTFail("Expected timeout") }
    catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
    XCTAssertTrue(attempts.isEmpty)
  }

  func testDeadlineIsNotRenewedForFallbackAndNextRequestRecovers() async throws {
    let clock = Phase4Clock()
    var attempts: [AIProvider] = []
    let adapter = service(now: { clock.now }) { provider, _ in
      attempts.append(provider)
      if attempts.count == 1 {
        clock.advance(46)
        throw AIServiceError.provider(provider: provider, kind: .transport)
      }
      return "Recovered"
    }
    do { _ = try await adapter.request(input: "Fixture"); XCTFail("Expected timeout") }
    catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
    XCTAssertEqual(attempts, [.gemini])
    let recovered = try await adapter.request(input: "Fresh request")
    XCTAssertEqual(recovered, "Recovered")
    XCTAssertEqual(attempts, [.gemini, .gemini])
  }

  func testCancellationDuringFallbackStopsRemainingProviders() async {
    let started = expectation(description: "fallback started")
    var release: CheckedContinuation<String, Never>?
    var attempts: [AIProvider] = []
    let adapter = service { provider, _ in
      attempts.append(provider)
      if provider == .gemini { throw AIServiceError.provider(provider: provider, kind: .transport) }
      return await withCheckedContinuation { release = $0; started.fulfill() }
    }
    let pending = Task { try await adapter.request(input: "Fixture") }
    await fulfillment(of: [started], timeout: 1)
    pending.cancel(); release?.resume(returning: "Late fallback output")
    do { _ = try await pending.value; XCTFail("Expected cancellation") }
    catch { XCTAssertTrue(error is CancellationError) }
    XCTAssertEqual(attempts, [.gemini, .openAI])
  }

  func testTerminalConversationCallbacksCannotReviveCapsuleOrChangeHistory() async {
    for succeeds in [true, false] {
      var saved: AIResponseUpdate?
      let store = SessionContextStore()
      let finished = expectation(description: "capsule finished")
      let model = ConversationViewModel(streamingRequest: { _, update in
        saved = update
        update("Partial")
        if !succeeds { throw AIServiceError.provider(provider: .gemini, kind: .transport) }
        return "Complete"
      }, contextStore: store, minimumThinkingDurationNanoseconds: 0,
        responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
      model.onPresentationFinished = { finished.fulfill() }
      model.sendMessage("Fixture")
      await fulfillment(of: [finished], timeout: 1)
      saved?("Late callback after success or failure")
      XCTAssertEqual(model.state, .idle)
      XCTAssertEqual(store.turns.map(\.assistant), succeeds ? ["Complete"] : [])
    }
  }

  func testDuplicateSnapshotsDoNotProduceDuplicateVisibleUpdates() async {
    let finished = expectation(description: "finished")
    let model = ConversationViewModel(streamingRequest: { _, update in
      update("Partial"); update("Partial"); update(" ")
      return "Complete"
    }, minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 })
    var snapshots: [String] = []
    let observation = model.$state.sink { if case .response(let value) = $0 { snapshots.append(value) } }
    model.onPresentationFinished = { finished.fulfill() }
    model.sendMessage("Fixture")
    await fulfillment(of: [finished], timeout: 1)
    XCTAssertEqual(snapshots, ["Partial", "Complete"])
    withExtendedLifetime(observation) {}
  }
}

private struct Phase4Service: AIService {
  let operation: @MainActor (AIResponseUpdate?) async throws -> String
  func request(input: String) async throws -> String { try await operation(nil) }
  func request(input: String, onPartialResponse: @escaping AIResponseUpdate) async throws -> String { try await operation(onPartialResponse) }
}

private final class Phase4Clock: @unchecked Sendable {
  private let lock = NSLock()
  private var value = Date()
  var now: Date { lock.lock(); defer { lock.unlock() }; return value }
  func advance(_ seconds: TimeInterval) { lock.lock(); defer { lock.unlock() }; value.addTimeInterval(seconds) }
}

@MainActor
final class LocalConcurrencyReliabilityTests: XCTestCase {
  func testSameRuntimeRejectsOverlapUntilCancelledInferenceActuallyReturns() async throws {
    guard #available(macOS 26.0, *) else { throw XCTSkip("Local runtime requires macOS 26") }
    let started = expectation(description: "inference held")
    let backend = ContendedAppleRuntime(started: { started.fulfill() })
    let runtime = CoveLocalRuntime(systemRuntime: backend)
    let first = Task { try await runtime.request(input: "Fixture") }
    await fulfillment(of: [started], timeout: 1)
    do { _ = try await runtime.requestStreaming(input: "Fixture", onPartialResponse: { _ in }); XCTFail("Expected local busy") }
    catch {
      XCTAssertEqual((error as? LocalModelFailure)?.category, .sessionBusy)
      XCTAssertEqual((error as? LocalModelFailure)?.stage, .streaming)
    }
    do { _ = try await runtime.planActions(input: "Fixture"); XCTFail("Expected local busy") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.stage, .planning) }
    first.cancel()
    do { _ = try await runtime.request(input: "Fixture"); XCTFail("Cancelled OS operation still owns inference until return") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.category, .sessionBusy) }
    let calls = await backend.calls
    XCTAssertEqual(calls, 1)
    await backend.release()
    do { _ = try await first.value; XCTFail("Expected cancellation") }
    catch { XCTAssertTrue(error is CancellationError) }
    let recovered = try await runtime.request(input: "Fresh")
    XCTAssertEqual(recovered, "Complete")
  }

  func testCancellationDuringLocalAvailabilityDoesNotDispatchGeneration() async throws {
    guard #available(macOS 26.0, *) else { throw XCTSkip("Local runtime requires macOS 26") }
    let started = expectation(description: "availability pending")
    let backend = PausedAppleAvailability(started: { started.fulfill() })
    let runtime = CoveLocalRuntime(systemRuntime: backend)
    let pending = Task { try await runtime.request(input: "Fixture") }
    await fulfillment(of: [started], timeout: 1)
    pending.cancel()
    await backend.release()
    do { _ = try await pending.value; XCTFail("Expected cancellation") }
    catch { XCTAssertTrue(error is CancellationError) }
    let calls = await backend.calls
    XCTAssertEqual(calls, 0)
    let recovered = try await runtime.request(input: "Fresh")
    XCTAssertEqual(recovered, "Complete")
  }

  func testLocalInferenceAdmissionRecoversAfterProviderFailure() async throws {
    guard #available(macOS 26.0, *) else { throw XCTSkip("Local runtime requires macOS 26") }
    let started = expectation(description: "inference held")
    let backend = ContendedAppleRuntime(started: { started.fulfill() })
    let runtime = CoveLocalRuntime(systemRuntime: backend)
    let first = Task { try await runtime.request(input: "Fixture") }
    await fulfillment(of: [started], timeout: 1)
    await backend.release(failing: true)
    do { _ = try await first.value; XCTFail("Expected failure") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.category, .unknownGeneration) }
    let recovered = try await runtime.request(input: "Fresh")
    XCTAssertEqual(recovered, "Complete")
  }
}

private actor ContendedAppleRuntime: AppleModelRunning {
  let started: @Sendable () -> Void
  private var pending: CheckedContinuation<String, Error>?
  private(set) var calls = 0
  init(started: @escaping @Sendable () -> Void) { self.started = started }
  func availabilityReason() -> LocalRuntimeUnavailableReason? { nil }
  func request(input: String) async throws -> String {
    calls += 1
    guard calls == 1 else { return "Complete" }
    return try await withCheckedThrowingContinuation { pending = $0; started() }
  }
  func requestStreaming(input: String, onPartialResponse: @escaping AIResponseUpdate) async throws -> String { try await request(input: input) }
  func planActions(input: String) async throws -> LocalActionPlan { _ = try await request(input: input); return .conversation }
  func release(failing: Bool = false) {
    if failing { pending?.resume(throwing: NSError(domain: "fixture", code: 1)) }
    else { pending?.resume(returning: "Complete") }
    pending = nil
  }
}

private actor PausedAppleAvailability: AppleModelRunning {
  let started: @Sendable () -> Void
  private var held = false
  private var pending: CheckedContinuation<LocalRuntimeUnavailableReason?, Never>?
  private(set) var calls = 0
  init(started: @escaping @Sendable () -> Void) { self.started = started }
  func availabilityReason() async -> LocalRuntimeUnavailableReason? {
    guard !held else { return nil }
    held = true
    return await withCheckedContinuation { pending = $0; started() }
  }
  func request(input: String) -> String { calls += 1; return "Complete" }
  func requestStreaming(input: String, onPartialResponse: @escaping AIResponseUpdate) -> String { calls += 1; return "Complete" }
  func planActions(input: String) -> LocalActionPlan { calls += 1; return .conversation }
  func release() { pending?.resume(returning: nil); pending = nil }
}

@MainActor
final class LocalPlanningHandoffReliabilityTests: XCTestCase {
  func testLocalPlanningRetainsFrozenProviderPrivacyAndOriginalDeadline() async {
    let settings = HandoffSettings()
    let clock = Phase4Clock()
    let deadline = clock.now.addingTimeInterval(45)
    let started = expectation(description: "local planning held")
    let planner = HandoffPlanner(started: { started.fulfill() })
    let store = SessionContextStore()
    var captured: ModelRequest?
    var providers: [AIProvider] = []
    let finished = expectation(description: "conversation completed")
    let conversation = ConversationViewModel(providerSettings: settings,
      serviceFactory: { frozen, _ in
        providers.append(frozen.aiProvider)
        return HandoffService { captured = $0; return "Safe local response" }
      }, contextStore: store, minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
    conversation.onPresentationFinished = { finished.fulfill() }
    let coordinator = PromptSubmissionCoordinator(conversationViewModel: conversation,
      taskPresentationViewModel: TaskPresentationViewModel(), localActionPlanner: planner,
      now: { clock.now }, isCoveLocalSelected: { true })
    coordinator.submit("Explain recursion")
    await fulfillment(of: [started], timeout: 1)
    settings.aiProvider = .openAI
    settings.authorizedCloudProviders = [.openAI]
    settings.aiFallbackEnabled = false
    await planner.release()
    await fulfillment(of: [finished], timeout: 1)
    XCTAssertEqual(providers, [.coveLocal])
    XCTAssertEqual(captured?.preferences.provider, .coveLocal)
    XCTAssertEqual(captured?.preferences.fallbackEnabled, true)
    XCTAssertEqual(captured?.privacy, .localOnly)
    XCTAssertFalse(captured?.permits(.openAI) == true)
    XCTAssertEqual(captured?.deadline, deadline)
    XCTAssertEqual(captured?.sessionID, store.sessionID)
    XCTAssertEqual(store.turns.count, 1)
    XCTAssertFalse(store.turns[0].transmission.permits(.openAI))
  }

  func testExpiredLocalPlanningCannotStartConversationAndCapsuleRecovers() async {
    let clock = Phase4Clock()
    let started = expectation(description: "local planning held")
    let planner = HandoffPlanner(started: { started.fulfill() })
    var providerCalls = 0
    let finished = expectation(description: "timeout recovered")
    let store = SessionContextStore()
    let conversation = ConversationViewModel(providerSettings: HandoffSettings(),
      serviceFactory: { _, _ in providerCalls += 1; return HandoffService { _ in "Wrong" } },
      contextStore: store, minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
    var failures: [String] = []
    let observation = conversation.$state.sink { if case .failure(let text) = $0 { failures.append(text) } }
    conversation.onPresentationFinished = { finished.fulfill() }
    let coordinator = PromptSubmissionCoordinator(conversationViewModel: conversation,
      taskPresentationViewModel: TaskPresentationViewModel(), localActionPlanner: planner,
      now: { clock.now }, isCoveLocalSelected: { true })
    coordinator.submit("Explain recursion")
    await fulfillment(of: [started], timeout: 1)
    clock.advance(46)
    await planner.release()
    await fulfillment(of: [finished], timeout: 1)
    XCTAssertEqual(providerCalls, 0)
    XCTAssertTrue(store.turns.isEmpty)
    XCTAssertTrue(failures.contains("The model request timed out."))
    XCTAssertEqual(conversation.state, .idle)
    withExtendedLifetime(observation) {}
  }

  func testLocalPlanningCancellationIsNotFailure() async {
    let conversation = ConversationViewModel(request: { _ in XCTFail("Cancelled planning must not start conversation"); return "Wrong" })
    let recovered = expectation(description: "planning cancellation recovered")
    var thinking = false
    var failures = 0
    var completions = 0
    conversation.onPresentationFinished = { completions += 1 }
    let observation = conversation.$state.sink { state in
      if state == .thinking { thinking = true }
      if case .failure = state { failures += 1 }
      if state == .idle, thinking { thinking = false; recovered.fulfill() }
    }
    let coordinator = PromptSubmissionCoordinator(conversationViewModel: conversation,
      taskPresentationViewModel: TaskPresentationViewModel(), localActionPlanner: CancelledHandoffPlanner(),
      isCoveLocalSelected: { true })
    coordinator.submit("Explain recursion")
    await fulfillment(of: [recovered], timeout: 1)
    XCTAssertEqual(failures, 0)
    XCTAssertEqual(completions, 1)
    XCTAssertEqual(conversation.state, .idle)
    withExtendedLifetime(observation) {}
  }
}

private final class HandoffSettings: AIProviderSettings {
  var aiProvider = AIProvider.coveLocal
  var aiFallbackEnabled = true
  var authorizedCloudProviders: Set<AIProvider> = []
  let openAIModel = OpenAIModel.gpt5
  let claudeModel = ClaudeModel.sonnet
  let geminiModel = GeminiModel.flash
  let ollamaModel = OllamaModel.llama
  let openAIAPIKey: String? = nil
  let claudeAPIKey: String? = nil
  let geminiAPIKey: String? = nil
  let ollamaAPIKey: String? = nil
  func isAIProviderConfigured(_ provider: AIProvider) -> Bool { true }
}
private struct HandoffService: AIService {
  let operation: @MainActor (ModelRequest) async throws -> String
  func request(input: String) async throws -> String { XCTFail("Expected typed request"); return "Wrong" }
  func request(_ request: ModelRequest, onPartialResponse: AIResponseUpdate?) async throws -> String { try await operation(request) }
}
private actor HandoffPlanner: LocalActionPlanning {
  let started: @Sendable () -> Void
  private var pending: CheckedContinuation<LocalActionPlan, Never>?
  init(started: @escaping @Sendable () -> Void) { self.started = started }
  func plan(input: String) async -> LocalActionPlan {
    await withCheckedContinuation { pending = $0; started() }
  }
  func release() { pending?.resume(returning: .conversation); pending = nil }
}
private struct CancelledHandoffPlanner: LocalActionPlanning {
  func plan(input: String) async throws -> LocalActionPlan { throw CancellationError() }
}
