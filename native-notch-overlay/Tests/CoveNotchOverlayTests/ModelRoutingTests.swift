import XCTest
@testable import CoveNotchOverlay

final class ModelRoutingTests: XCTestCase {
  private func request(_ provider: AIProvider = .gemini, requirements: [ModelTaskRequirement] = [.conversation],
                       cloud: Set<AIProvider> = [.gemini, .openAI], fallback: Bool = true,
                       tokens: Int? = nil) -> ModelRequest {
    .init(message: "Question", requirements: requirements,
      preferences: .init(provider: provider, models: ModelCapabilityCatalog.defaultModels(), fallbackEnabled: fallback),
      privacy: .init(cloudProviders: cloud), permittedDestinations: Set(AIProvider.allCases), contextTokenRequirement: tokens.map { .init(provider: .gemini, model: GeminiClient.apiModelIdentifier(for: .flash), tokens: $0) })
  }
  private func candidate(_ provider: AIProvider, configured: Bool = true,
                         availability: ModelAvailabilityObservation = .unknown,
                         confirmed: Set<ModelCapability>? = nil, capacity: Int? = nil) -> ModelRoutingCandidate {
    let base = ModelCapabilityCatalog().profile(provider: provider, model: ModelCapabilityCatalog.defaultModels()[provider]!)
    return .init(profile: .init(endpoint: base.endpoint, confirmed: confirmed ?? base.confirmed,
      unsupported: base.unsupported, contextTokens: capacity ?? base.contextTokens, evidence: "Injected fixture"),
      configured: configured, credentialsPresent: AIProvider.cloudProviders.contains(provider) ? configured : nil, availability: availability)
  }
  func testPreferredProviderAndDeterministicOrder() throws {
    let request = request(requirements: [.generalKnowledge, .streaming])
    let a = candidate(.gemini), b = candidate(.openAI)
    let first = try ModelRouter().route(request, candidates: [b, a])
    XCTAssertEqual(first, try ModelRouter().route(request, candidates: [a, b]))
    XCTAssertEqual(first.selected?.candidate.profile.endpoint.provider, .gemini)
    XCTAssertEqual(first.fallbacks.map { $0.candidate.profile.endpoint.provider }, [.openAI])
    XCTAssertEqual(first.selected?.required, [.generalKnowledge, .streaming])
    XCTAssertEqual(first.selected?.candidate.availability, .unknown)
    XCTAssertFalse(first.limitations.isEmpty)
  }
  func testUnknownReasoningAndIncompatibleModelRejected() throws {
    let result = try ModelRouter().route(request(requirements: [.reasoning]), candidates: [candidate(.gemini)])
    XCTAssertNil(result.selected)
    XCTAssertEqual(result.evaluations.first?.rejection, .unknownCapabilities([.reasoning]))
    let structured = try ModelRouter().route(request(requirements: [.structuredOutput]), candidates: [candidate(.gemini)])
    XCTAssertEqual(structured.evaluations.first?.rejection, .unsupported([.structuredOutput]))
    let unknown = ModelCapabilityCatalog().profile(provider: .gemini, model: "unknown-model")
    XCTAssertTrue(unknown.confirmed.isEmpty)
  }
  func testCapabilityMatchCanSelectEligibleFallback() throws {
    let result = try ModelRouter().route(request(requirements: [.reasoning]), candidates: [candidate(.gemini), candidate(.openAI, confirmed: [.conversation, .reasoning])])
    XCTAssertEqual(result.selected?.candidate.profile.endpoint.provider, .openAI)
    XCTAssertEqual(result.evaluations.first?.rejection, .unknownCapabilities([.reasoning]))
  }
  func testPrivacyAndLocalBoundariesApplyAcrossCandidates() throws {
    for provider in [AIProvider.ollama, .coveLocal] {
      let result = try ModelRouter().route(request(provider), candidates: [candidate(provider), candidate(.openAI)])
      XCTAssertEqual(result.selected?.candidate.profile.endpoint.provider, provider)
      XCTAssertTrue(result.fallbacks.isEmpty)
      XCTAssertEqual(result.evaluations.last?.rejection, .privacy)
    }
    let rejected = try ModelRouter().route(request(cloud: []), candidates: [candidate(.gemini), candidate(.openAI)])
    XCTAssertNil(rejected.selected)
    XCTAssertTrue(rejected.evaluations.allSatisfy { !$0.privacyEligible })
  }
  func testKnownContextOverflowAndUnknownCapacityAreDistinct() throws {
    let overflow = try ModelRouter().route(request(tokens: 1001), candidates: [candidate(.gemini, capacity: 1000)])
    XCTAssertEqual(overflow.evaluations.first?.rejection, .contextOverflow)
    let fit = try ModelRouter().route(request(tokens: 1000), candidates: [candidate(.gemini, capacity: 1000)])
    XCTAssertEqual(fit.selected?.context, .confirmed)
    let unknown = try ModelRouter().route(request(tokens: 1000), candidates: [candidate(.gemini)])
    guard case .unknown = unknown.selected?.context else { return XCTFail("Do not invent a capacity") }
  }
  func testTokenCountsAreNotReusedAcrossDifferentModelTokenizers() throws {
    let offline = ModelAvailabilityObservation(runtimeReachable: .unavailable, modelAvailable: .unknown)
    let result = try ModelRouter().route(request(tokens: 1000), candidates: [candidate(.gemini, availability: offline), candidate(.openAI, capacity: 500)])
    XCTAssertEqual(result.selected?.candidate.profile.endpoint.provider, .openAI)
    guard case .unknown = result.selected?.context else { return XCTFail("Gemini count cannot establish OpenAI fit") }
  }

  func testConfiguredIsNotAvailableAndDisabledFallbackStaysDisabled() throws {
    let unavailable = ModelAvailabilityObservation(runtimeReachable: .available, modelAvailable: .unavailable)
    let result = try ModelRouter().route(request(fallback: false), candidates: [candidate(.gemini, availability: unavailable), candidate(.openAI)])
    XCTAssertNil(result.selected)
    XCTAssertEqual(result.evaluations.map(\.rejection), [.unavailable, .fallbackDisabled])
    let configured = try ModelRouter().route(request(), candidates: [candidate(.gemini, configured: false), candidate(.openAI)])
    XCTAssertEqual(configured.selected?.candidate.profile.endpoint.provider, .openAI)
  }
  func testStreamingDoesNotAddFallback() throws {
    let result = try ModelRouter().route(request(), candidates: [candidate(.gemini), candidate(.openAI)], streaming: true)
    XCTAssertTrue(result.fallbacks.isEmpty)
    XCTAssertEqual(result.evaluations.last?.rejection, .fallbackDisabled)
  }
  func testAvailabilityChangesBeforeDispatchPreventInvocation() async {
    var checks: [AIProvider: Int] = [:]
    var invoked: [AIProvider] = []
    let service = ProviderFallbackService(selectedProvider: .gemini, authorizedCloudProviders: [.gemini], fallbackEnabled: false,
      serviceBuilder: { provider in invoked.append(provider); return RoutingStub { "Wrong" } }, isConfigured: { _ in true },
      availability: { provider, _ in
        checks[provider, default: 0] += 1
        return checks[provider] == 1 ? .init(runtimeReachable: .available, modelAvailable: .available)
          : .init(runtimeReachable: .unavailable, modelAvailable: .unknown)
      })
    do { _ = try await service.request(input: "Question"); XCTFail("Must not dispatch") } catch {}
    XCTAssertTrue(invoked.isEmpty)
    XCTAssertEqual(checks[.gemini], 2)
    XCTAssertEqual(service.dispatchAvailability.values.first?.runtimeReachable, .unavailable)
    XCTAssertEqual(service.lastRoutingDecision?.selected?.candidate.availability.modelAvailable, .available)
  }
  func testSelectionMetadataIsRetainedAndNotTreatedAsTokens() throws {
    let base = request()
    let selection = try ContextSelector().select(message: base.message, turns: [], sessionID: base.sessionID, provider: .gemini)
    let captured = ModelRequest(sessionID: base.sessionID, message: base.message, preferences: base.preferences,
      privacy: base.privacy, permittedDestinations: base.permittedDestinations, contextSelection: selection.metadata)
    let result = try ModelRouter().route(captured, candidates: [candidate(.gemini, capacity: 4096)])
    XCTAssertEqual(result.contextSelection, selection.metadata)
    guard case .unknown = result.selected?.context else { return XCTFail("Bytes do not establish token fit") }
    let invalid = ContextSelectionMetadata(selectedTurnIDs: [], omitted: [:], inputBytes: 1,
      systemInstructionBytes: 1, maximumInputBytes: 12_000)
    let malformed = ModelRequest(message: base.message, preferences: base.preferences, privacy: base.privacy,
      permittedDestinations: base.permittedDestinations, contextSelection: invalid)
    XCTAssertEqual(try ModelRouter().route(malformed, candidates: [candidate(.gemini)]).evaluations.first?.rejection, .invalidContext)
  }
  func testCredentialsAreSeparateFromConfigurationAndAvailability() throws {
    let base = candidate(.gemini, availability: .init(runtimeReachable: .available, modelAvailable: .available))
    let absent = ModelRoutingCandidate(profile: base.profile, configured: true, credentialsPresent: false, availability: base.availability)
    XCTAssertEqual(try ModelRouter().route(request(), candidates: [absent]).evaluations.first?.rejection, .missingCredentials)
  }
  func testPrivacyRejectsBeforeAvailabilityOrAdapterInvocation() async {
    var calls = 0
    let service = ProviderFallbackService(selectedProvider: .openAI, fallbackEnabled: true,
      serviceBuilder: { _ in calls += 1; return RoutingStub { "Wrong" } }, isConfigured: { _ in true },
      availability: { _, _ in calls += 1; return .unknown })
    do { _ = try await service.request(input: "Private"); XCTFail("Must reject") }
    catch let error as AIServiceError { XCTAssertEqual(error.kind, .privacyRejected) }
    catch { XCTFail("Wrong failure") }
    XCTAssertEqual(calls, 0)
    XCTAssertEqual(service.lastRoutingDecision?.evaluations.first?.rejection, .privacy)
  }
  func testPureRouterHonorsCancellation() async {
    let captured = request()
    let candidates = [candidate(.gemini)]
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try ModelRouter().route(captured, candidates: candidates)
    }
    do { _ = try await task.value; XCTFail("Must cancel") }
    catch is CancellationError {} catch { XCTFail("Wrong failure") }
  }

  func testCancellationStopsAvailabilityAndFallback() async {
    var invoked = false
    let service = ProviderFallbackService(selectedProvider: .gemini, authorizedCloudProviders: [.gemini, .openAI], fallbackEnabled: true,
      serviceBuilder: { _ in invoked = true; return RoutingStub { "Wrong" } }, isConfigured: { _ in true },
      availability: { _, _ in throw CancellationError() })
    do { _ = try await service.request(input: "Cancel"); XCTFail("Must cancel") }
    catch is CancellationError {} catch { XCTFail("Incorrect classification") }
    XCTAssertFalse(invoked)
  }
}
private struct RoutingStub: AIService {
  let operation: () async throws -> String
  init(_ operation: @escaping () async throws -> String) { self.operation = operation }
  func request(input: String) async throws -> String { try await operation() }
}
