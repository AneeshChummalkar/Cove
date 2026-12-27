import XCTest
#if canImport(FoundationModels)
import FoundationModels
#endif
@testable import CoveNotchOverlay

final class LocalModelDiagnosticsTests: XCTestCase {
  func testAvailabilityMappingsAndMessages() {
    let pairs: [(LocalRuntimeUnavailableReason, LocalModelFailureCategory)] = [
      (.unsupportedOperatingSystem, .unsupportedOperatingSystem), (.frameworkUnavailable, .frameworkUnavailable),
      (.unsupportedHardware, .unsupportedDevice), (.appleIntelligenceDisabled, .intelligenceDisabled),
      (.modelNotReady, .assetsUnavailable), (.noCompatibleModel, .modelUnavailable)
    ]
    for (reason, category) in pairs {
      let failure = LocalModelDiagnostics.availability(reason)
      XCTAssertEqual(failure.category, category)
      XCTAssertEqual(failure.stage, .availability)
      XCTAssertEqual(failure.localizedDescription, category.userMessage)
    }
    XCTAssertTrue(LocalModelFailureCategory.unsupportedOperatingSystem.userMessage.contains("macOS 26"))
    for category in LocalModelFailureCategory.allCases {
      XCTAssertFalse(category.userMessage.isEmpty)
      XCTAssertEqual(LocalModelFailure(category: category, stage: .generation).localizedDescription, category.userMessage)
    }
  }

  func testRuntimeFailuresPreserveEvidenceWithoutPrivateDescriptions() {
    let secret = "PRIVATE PROMPT AND CREDENTIAL"
    let unknown = NSError(domain: "fixture", code: 73, userInfo: [NSLocalizedDescriptionKey: secret])
    let failure = LocalModelDiagnostics.classify(unknown)
    XCTAssertEqual(failure.category, .unknownGeneration)
    XCTAssertEqual(failure.underlyingCode, 73)
    XCTAssertFalse(failure.logDescription.contains(secret))
    XCTAssertEqual(LocalModelDiagnostics.classify(unknown, stage: .sessionInitialization).category, .sessionInitialization)
    XCTAssertEqual(LocalModelDiagnostics.classify(CancellationError()).category, .cancellation)
    XCTAssertEqual(LocalModelDiagnostics.classify(URLError(.cancelled)).category, .cancellation)
    XCTAssertEqual(LocalModelDiagnostics.classify(URLError(.timedOut)).category, .timeout)
    XCTAssertEqual(LocalModelDiagnostics.classify(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: secret))).category, .invalidResponse)
    for (kind, category): (AIProviderFailureKind, LocalModelFailureCategory) in [
      (.emptyResponse, .emptyResponse), (.invalidResponse, .invalidResponse), (.contextOverflow, .contextOverflow),
      (.timeout, .timeout), (.cancellation, .cancellation), (.unsupportedCapability, .unsupportedCapability)
    ] {
      let mapped = LocalModelDiagnostics.classify(AIServiceError.provider(provider: .coveLocal, kind: kind, message: secret))
      XCTAssertEqual(mapped.category, category)
      XCTAssertFalse(mapped.logDescription.contains(secret))
    }
  }

  #if canImport(FoundationModels)
  func testActualRuntimeBoundaryMapsInjectedFrameworkFailureAndCancellation() async throws {
    guard #available(macOS 26.0, *) else { throw XCTSkip("Runtime requires macOS 26") }
    let context = LanguageModelSession.GenerationError.Context(debugDescription: "PRIVATE")
    let runtime = CoveLocalRuntime(systemRuntime: BoundaryAppleRuntime(error: LanguageModelSession.GenerationError.exceededContextWindowSize(context)))
    do { _ = try await runtime.request(input: "Fixture"); XCTFail("Expected overflow") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.category, .contextOverflow) }
    do { _ = try await runtime.requestStreaming(input: "Fixture", onPartialResponse: { _ in }); XCTFail("Expected overflow") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.stage, .streaming) }
    do { _ = try await runtime.planActions(input: "Fixture"); XCTFail("Expected overflow") }
    catch { XCTAssertEqual((error as? LocalModelFailure)?.stage, .planning) }
    let cancelled = CoveLocalRuntime(systemRuntime: BoundaryAppleRuntime(error: CancellationError()))
    do { _ = try await cancelled.request(input: "Fixture"); XCTFail("Expected cancellation") }
    catch { XCTAssertTrue(error is CancellationError) }
  }

  func testActualLegacyFrameworkErrors() throws {
    guard #available(macOS 26.0, *) else { throw XCTSkip("Foundation Models error types require macOS 26") }
    let context = LanguageModelSession.GenerationError.Context(debugDescription: "PRIVATE")
    let pairs: [(Error, LocalModelFailureCategory)] = [
      (LanguageModelSession.GenerationError.assetsUnavailable(context), .assetsUnavailable),
      (LanguageModelSession.GenerationError.exceededContextWindowSize(context), .contextOverflow),
      (LanguageModelSession.GenerationError.guardrailViolation(context), .guardrail),
      (LanguageModelSession.GenerationError.refusal(.init(transcriptEntries: []), context), .refusal),
      (LanguageModelSession.GenerationError.concurrentRequests(context), .sessionBusy),
      (LanguageModelSession.GenerationError.rateLimited(context), .rateLimited),
      (LanguageModelSession.GenerationError.unsupportedLanguageOrLocale(context), .unsupportedLanguage),
      (LanguageModelSession.GenerationError.unsupportedGuide(context), .unsupportedCapability),
      (LanguageModelSession.GenerationError.decodingFailure(context), .invalidResponse)
    ]
    for (error, category) in pairs {
      let failure = LocalModelDiagnostics.classify(error, stage: .streaming)
      XCTAssertEqual(failure.category, category)
      XCTAssertEqual(failure.stage, .streaming)
      XCTAssertFalse(failure.logDescription.contains("PRIVATE"))
    }
  }

  #if compiler(>=6.4)
  func testActualCurrentFrameworkErrors() throws {
    guard #available(macOS 27.0, *) else { throw XCTSkip("New error types require macOS 27") }
    let pairs: [(Error, LocalModelFailureCategory)] = [
      (LanguageModelError.contextSizeExceeded(.init(contextSize: 4096, tokenCount: 5000, debugDescription: "PRIVATE")), .contextOverflow),
      (LanguageModelError.guardrailViolation(.init(debugDescription: "PRIVATE")), .guardrail),
      (LanguageModelError.refusal(.init(explanation: "PRIVATE", debugDescription: "PRIVATE")), .refusal),
      (LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: "PRIVATE")), .rateLimited),
      (LanguageModelError.timeout(.init(debugDescription: "PRIVATE")), .timeout),
      (LanguageModelError.unsupportedLanguageOrLocale(.init(languageCode: .init("en"), debugDescription: "PRIVATE")), .unsupportedLanguage),
      (GeneratedContent.ParsingError(rawContent: "PRIVATE", debugDescription: "PRIVATE"), .invalidResponse),
      (LanguageModelError.unsupportedCapability(.init(capability: .guidedGeneration, debugDescription: "PRIVATE")), .unsupportedCapability),
      (LanguageModelError.unsupportedTranscriptContent(.init(unsupportedContent: [], debugDescription: "PRIVATE")), .unsupportedCapability),
      (LanguageModelError.unsupportedGenerationGuide(.init(schemaName: nil, debugDescription: "PRIVATE")), .unsupportedCapability),
      (SystemLanguageModel.Error.assetsUnavailable(.init(debugDescription: "PRIVATE")), .assetsUnavailable),
      (LanguageModelSession.Error.concurrentRequests, .sessionBusy),
      (LanguageModelSession.Error.transcriptMutationWhileResponding, .sessionBusy)
    ]
    for (error, category) in pairs {
      let failure = LocalModelDiagnostics.classify(error)
      XCTAssertEqual(failure.category, category)
      XCTAssertFalse(failure.logDescription.contains("PRIVATE"))
    }
  }
  #endif
  #endif

  func testConnectionAvailabilityDoesNotEstablishGenerationSuccess() async {
    for reason in [LocalRuntimeUnavailableReason.frameworkUnavailable, .unsupportedOperatingSystem, .unsupportedHardware,
                   .appleIntelligenceDisabled, .modelNotReady, .noCompatibleModel] {
      let runtime = DiagnosticRuntime(status: .unavailable(reason), output: "OK")
      let report = await LocalConnectionTester(runtime: runtime, log: { _ in }).run()
      XCTAssertFalse(report.availabilityPassed)
      XCTAssertFalse(report.generationSucceeded)
      let calls = await runtime.calls
      XCTAssertEqual(calls, 0)
    }
    for output in ["", " \n", "OK"] {
      let runtime = DiagnosticRuntime(output: output)
      let report = await LocalConnectionTester(runtime: runtime, log: { _ in }).run()
      XCTAssertTrue(report.availabilityPassed)
      XCTAssertEqual(report.generationSucceeded, output == "OK")
      XCTAssertEqual(report.failure?.category, output == "OK" ? nil : .emptyResponse)
      let calls = await runtime.calls
      XCTAssertEqual(calls, 1)
    }
  }

  func testLiveSelectedLocalConnectionWhenExplicitlyEnabled() async throws {
    guard ProcessInfo.processInfo.environment["COVE_RUN_LOCAL_AI_TESTS"] == "1" else {
      throw XCTSkip("Set COVE_RUN_LOCAL_AI_TESTS=1 to verify actual selected-local connection generation")
    }
    let runtime = CoveLocalRuntime.shared
    guard case .available = await runtime.availability() else {
      throw XCTSkip("Apple's on-device model is unavailable on this host")
    }
    let service = AIServiceFactory.makeSelectedService(settingsStore: LocalConnectionSettings())
    let report = await LocalConnectionTester(runtime: runtime).run {
      try await service.request(input: "Reply with OK.")
    }
    XCTAssertTrue(report.availabilityPassed)
    XCTAssertTrue(report.generationSucceeded, report.userMessage)
    XCTAssertNil(report.failure)
  }

  func testConnectionFailureAndRecovery() async {
    let runtime = DiagnosticRuntime(output: "OK")
    let tester = LocalConnectionTester(runtime: runtime, log: { _ in })
    for category in LocalModelFailureCategory.allCases {
      let report = await tester.run { throw LocalModelFailure(category: category, stage: .generation) }
      XCTAssertTrue(report.availabilityPassed)
      XCTAssertFalse(report.generationSucceeded)
      XCTAssertEqual(report.failure?.category, category)
    }
    let recovered = await tester.run()
    XCTAssertTrue(recovered.generationSucceeded)
    let cancelled = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return await tester.run()
    }
    let report = await cancelled.value
    XCTAssertEqual(report.failure?.category, .cancellation)
  }
}

private actor DiagnosticRuntime: LocalInferenceRuntime {
  let status: LocalRuntimeAvailability
  let output: String
  private(set) var calls = 0
  init(status: LocalRuntimeAvailability = .available(CoveLocalModelRegistry.appleSystemModel), output: String) {
    self.status = status; self.output = output
  }
  func availability() -> LocalRuntimeAvailability { status }
  func request(input: String) throws -> String { calls += 1; return output }
  func requestStreaming(input: String, onPartialResponse: @escaping AIResponseUpdate) async throws -> String {
    try request(input: input)
  }
}

private struct BoundaryAppleRuntime: AppleModelRunning {
  let error: Error
  func availabilityReason() async -> LocalRuntimeUnavailableReason? { nil }
  func request(input: String) async throws -> String { throw error }
  func requestStreaming(input: String, onPartialResponse: @escaping AIResponseUpdate) async throws -> String { throw error }
  func planActions(input: String) async throws -> LocalActionPlan { throw error }
}

private final class LocalConnectionSettings: AIProviderSettings {
  let aiProvider = AIProvider.coveLocal
  let aiFallbackEnabled = true
  let authorizedCloudProviders: Set<AIProvider> = []
  let openAIModel = OpenAIModel.gpt5
  let claudeModel = ClaudeModel.sonnet
  let geminiModel = GeminiModel.flash
  let ollamaModel = OllamaModel.llama
  let openAIAPIKey: String? = nil
  let claudeAPIKey: String? = nil
  let geminiAPIKey: String? = nil
  let ollamaAPIKey: String? = nil
  func isAIProviderConfigured(_ provider: AIProvider) -> Bool { provider == .coveLocal }
}
