import XCTest
@testable import CoveNotchOverlay

final class RequestPrivacyTests: XCTestCase {
  private func preferences(_ provider: AIProvider) -> ModelPreferenceSnapshot {
    .init(provider: provider, models: ModelCapabilityCatalog.defaultModels(), fallbackEnabled: true)
  }
  func testLocalProvidersCannotReachCloudEvenWithCloudGrants() async {
    for local in [AIProvider.ollama, .coveLocal] {
      var attempts: [AIProvider] = []
      let service = ProviderFallbackService(selectedProvider: local, authorizedCloudProviders: [.openAI], fallbackEnabled: true,
        serviceBuilder: { provider in
          attempts.append(provider)
          return PrivacyStub { throw AIServiceError.provider(provider: provider, kind: .unavailable) }
        }, isConfigured: { _ in true })
      do { _ = try await service.request(input: "Private"); XCTFail("Expected failure") } catch {}
      XCTAssertEqual(attempts, [local])
    }
  }
  func testCredentialsAndFallbackDoNotGrantCloudPermission() async {
    var invoked = false
    let service = ProviderFallbackService(selectedProvider: .openAI, fallbackEnabled: true,
      serviceBuilder: { _ in invoked = true; return PrivacyStub { "Wrong" } }, isConfigured: { _ in true })
    do { _ = try await service.request(input: "Private"); XCTFail("Expected privacy rejection") }
    catch let error as AIServiceError { XCTAssertEqual(error.kind, .privacyRejected) }
    catch { XCTFail("Unexpected error") }
    XCTAssertFalse(invoked)
  }
  func testExplicitCloudPermissionAllowsRequest() async throws {
    var inputs: [String] = []
    let service = ProviderFallbackService(selectedProvider: .openAI, authorizedCloudProviders: [.openAI], fallbackEnabled: true,
      serviceBuilder: { _ in CapturingPrivacyStub { inputs.append($0); return "Allowed" } }, isConfigured: { _ in true })
    let response = try await service.request(input: "Hello")
    XCTAssertEqual(response, "Allowed")
    XCTAssertEqual(inputs, ["Hello"])
  }
  func testLocalHistoryAndDestinationRestrictionRejectBeforeInvocation() async {
    var invoked = false
    let service = ProviderFallbackService(selectedProvider: .openAI, authorizedCloudProviders: [.openAI], fallbackEnabled: true,
      serviceBuilder: { _ in invoked = true; return PrivacyStub { "Wrong" } }, isConfigured: { _ in true })
    for request in [
      ModelRequest(message: "Hello", preferences: preferences(.openAI), privacy: .localOnly, permittedDestinations: [.openAI]),
      ModelRequest(message: "Hello", preferences: preferences(.openAI), privacy: .init(cloudProviders: [.openAI]), permittedDestinations: [.openAI], context: [.init(text: "Local history", transmission: .localOnly)]),
      ModelRequest(message: "Hello", preferences: preferences(.openAI), privacy: .init(cloudProviders: [.openAI]), permittedDestinations: [.claude])
    ] {
      do { _ = try await service.request(request); XCTFail("Expected rejection") }
      catch let error as AIServiceError { XCTAssertEqual(error.kind, .privacyRejected) }
      catch { XCTFail("Unexpected error") }
    }
    XCTAssertFalse(invoked)
  }
  func testFallbackRechecksContextEligibility() async {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(selectedProvider: .gemini, authorizedCloudProviders: [.gemini, .openAI], fallbackEnabled: true,
      serviceBuilder: { provider in attempts.append(provider); return PrivacyStub { throw AIServiceError.provider(provider: provider, kind: .unavailable) } }, isConfigured: { [.gemini, .openAI].contains($0) })
    let sessionID = UUID()
    let request = ModelRequest(sessionID: sessionID, message: "Hello", preferences: preferences(.gemini), privacy: .init(cloudProviders: [.gemini, .openAI]),
      permittedDestinations: [.gemini, .openAI], context: [.init(text: "Restricted", transmission: .permittedProviders([.gemini]), provenance: .conversation(session: sessionID, request: UUID(), turn: UUID()))])
    do { _ = try await service.request(request); XCTFail("Expected failure") } catch {}
    XCTAssertEqual(attempts, [.gemini])
  }
  func testCancellationDoesNotFallback() async {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(selectedProvider: .gemini, authorizedCloudProviders: [.gemini, .openAI], fallbackEnabled: true,
      serviceBuilder: { provider in attempts.append(provider); return PrivacyStub { throw CancellationError() } }, isConfigured: { _ in true })
    do { _ = try await service.request(input: "Cancel"); XCTFail("Expected cancellation") }
    catch is CancellationError {} catch { XCTFail("Cancellation was reclassified") }
    XCTAssertEqual(attempts, [.gemini])
  }
  func testFrozenSettingsAndRequestAreIndependentOfLaterChanges() {
    let settings = PrivacySettings()
    settings.authorizedCloudProviders = [.openAI]
    let frozen = FrozenProviderSettings(settings)
    let request = ModelRequest(message: "Original", preferences: frozen.preferences,
      privacy: .init(cloudProviders: frozen.authorizedCloudProviders), permittedDestinations: [.openAI])
    settings.aiProvider = .claude; settings.openAIModel = .gpt5Nano
    settings.openAIAPIKey = "changed"; settings.authorizedCloudProviders = []
    XCTAssertEqual(frozen.aiProvider, .openAI)
    XCTAssertEqual(frozen.openAIAPIKey, "fixture")
    XCTAssertEqual(request.preferences.models[.openAI], OpenAIModel.gpt5.rawValue)
    XCTAssertTrue(request.permits(.openAI))
  }
  func testFactoryUsesFrozenAdapterSettingsAndRejectsMissingConsent() async throws {
    let settings = PrivacySettings()
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [PrivacyURLProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel(); PrivacyURLProtocol.handler = nil }
    var requests: [URLRequest] = []
    PrivacyURLProtocol.handler = { requests.append($0) }
    let blocked = AIServiceFactory.makeService(settingsStore: settings, session: session)
    do { _ = try await blocked.request(input: "Private"); XCTFail("Expected rejection") }
    catch let error as AIServiceError { XCTAssertEqual(error.kind, .privacyRejected) }
    XCTAssertTrue(requests.isEmpty)
    settings.authorizedCloudProviders = [.openAI]
    let allowed = AIServiceFactory.makeService(settingsStore: settings, session: session)
    settings.aiProvider = .claude; settings.openAIModel = .gpt5Nano
    settings.openAIAPIKey = "changed"; settings.authorizedCloudProviders = []
    let output = try await allowed.request(input: "Snapshot")
    XCTAssertEqual(output, "OK")
    XCTAssertEqual(requests.count, 1)
    XCTAssertEqual(requests.first?.url?.host, "api.openai.com")
    XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer fixture")
    let body = try XCTUnwrap(requests.first?.httpBody)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
    XCTAssertEqual(json["model"] as? String, "gpt-5")
    XCTAssertEqual(json["input"] as? String, "Snapshot")
  }

  @MainActor
  func testConversationLocalHistoryDoesNotBecomeCloudEligible() async {
    let settings = PrivacySettings()
    settings.aiProvider = .ollama
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [PrivacyURLProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel(); PrivacyURLProtocol.handler = nil }
    var hosts: [String] = []
    PrivacyURLProtocol.handler = { hosts.append($0.url!.host!) }
    let model = ConversationViewModel(providerSettings: settings, providerSession: session,
      minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
    var sawLocalResponse = false
    let localObservation = model.$state.sink {
      if case .response("Local") = $0 { sawLocalResponse = true }
    }
    let first = expectation(description: "local turn")
    model.onPresentationFinished = { first.fulfill() }
    model.sendMessage("Local secret")
    await fulfillment(of: [first], timeout: 3)
    XCTAssertEqual(hosts, ["127.0.0.1"])
    XCTAssertTrue(sawLocalResponse)
    withExtendedLifetime(localObservation) {}
    settings.aiProvider = .openAI
    settings.authorizedCloudProviders = [.openAI]
    let second = expectation(description: "privacy rejection")
    model.onPresentationFinished = { second.fulfill() }
    var rejected = false
    let observation = model.$state.sink {
      if case .failure(let message) = $0 { rejected = message.contains("not authorized") }
    }
    model.sendMessage("Continue")
    await fulfillment(of: [second], timeout: 3)
    XCTAssertTrue(rejected)
    XCTAssertEqual(hosts, ["127.0.0.1"])
    withExtendedLifetime(observation) {}
  }

  func testSelectedConnectionServiceUsesGenerationWithoutFallback() async throws {
    let settings = PrivacySettings()
    settings.authorizedCloudProviders = [.openAI]
    settings.aiFallbackEnabled = true
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [PrivacyURLProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel(); PrivacyURLProtocol.handler = nil }
    var hosts: [String] = []
    PrivacyURLProtocol.handler = { hosts.append($0.url!.host!) }
    let service = AIServiceFactory.makeSelectedService(settingsStore: settings, session: session)
    let response = try await service.request(input: "Reply with OK.")
    XCTAssertEqual(response, "OK")
    XCTAssertEqual(hosts, ["api.openai.com"])
    let routed = try XCTUnwrap(service as? ProviderFallbackService)
    XCTAssertTrue(routed.lastRoutingDecision?.fallbacks.isEmpty == true)
    settings.authorizedCloudProviders = []
    let denied = AIServiceFactory.makeSelectedService(settingsStore: settings, session: session)
    do { _ = try await denied.request(input: "Reply with OK."); XCTFail("Expected privacy rejection") }
    catch { XCTAssertEqual((error as? AIServiceError)?.kind, .privacyRejected) }
    XCTAssertEqual(hosts.count, 1)
  }

  func testPermissionMigrationDoesNotChangeLegacySettings() {
    let suite = "CovePrivacyTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    // SettingsStore's initializer and persisted raw values remain the existing contract.
    defaults.set("local", forKey: "cove.settings.aiProvider")
    let settings = SettingsStore(defaults: defaults)
    XCTAssertEqual(settings.aiProvider, .ollama)
    XCTAssertTrue(settings.authorizedCloudProviders.isEmpty)
    XCTAssertTrue(settings.aiFallbackEnabled)
    settings.authorizedCloudProviders = [.openAI]
    XCTAssertEqual(SettingsStore(defaults: defaults).authorizedCloudProviders, [.openAI])
  }
}

private struct PrivacyStub: AIService {
  let operation: () async throws -> String
  init(_ operation: @escaping () async throws -> String) { self.operation = operation }
  func request(input: String) async throws -> String { try await operation() }
}
private struct CapturingPrivacyStub: AIService {
  let operation: (String) async throws -> String
  init(_ operation: @escaping (String) async throws -> String) { self.operation = operation }
  func request(input: String) async throws -> String { try await operation(input) }
}
private final class PrivacySettings: AIProviderSettings {
  var aiProvider = AIProvider.openAI
  var aiFallbackEnabled = true
  var authorizedCloudProviders: Set<AIProvider> = []
  var openAIModel = OpenAIModel.gpt5
  var claudeModel = ClaudeModel.sonnet
  var geminiModel = GeminiModel.flash
  var ollamaModel = OllamaModel.llama
  var openAIAPIKey: String? = "fixture"
  var claudeAPIKey: String? = nil
  var geminiAPIKey: String? = nil
  var ollamaAPIKey: String? = nil
  func isAIProviderConfigured(_ provider: AIProvider) -> Bool { true }
}

private final class PrivacyURLProtocol: URLProtocol {
  static var handler: ((URLRequest) -> Void)?
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    var captured = request
    if captured.httpBody == nil, let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      var data = Data()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while true {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count <= 0 { break }
        data.append(contentsOf: buffer.prefix(count))
      }
      captured.httpBody = data
    }
    Self.handler?(captured)
    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
    let data = Data(#"{"id":"fixture","model":"gpt-5","output":[{"type":"message","content":[{"type":"output_text","text":"OK"}]}]}"#.utf8)
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    let payload = request.url?.host == "127.0.0.1" ? Data("{\"message\":{\"role\":\"assistant\",\"content\":\"Local\"},\"done\":true}\n".utf8) : data
    client?.urlProtocol(self, didLoad: payload)
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}
