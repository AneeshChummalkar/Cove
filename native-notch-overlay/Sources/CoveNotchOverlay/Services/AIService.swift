import Foundation

typealias AIResponseUpdate = @MainActor (String) -> Void

protocol AIService {
  func request(_ request: ModelRequest, onPartialResponse: AIResponseUpdate?) async throws -> String
  func request(input: String) async throws -> String
  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String
}

extension AIService {
  func request(_ request: ModelRequest, onPartialResponse: AIResponseUpdate? = nil) async throws -> String {
    throw AIServiceError.provider(provider: request.preferences.provider, kind: .unsupportedCapability)
  }
  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await request(input: input)
  }
}

protocol AIProviderSettings: AnyObject {
  var aiProvider: AIProvider { get }
  var aiFallbackEnabled: Bool { get }
  var authorizedCloudProviders: Set<AIProvider> { get }
  var openAIModel: OpenAIModel { get }
  var claudeModel: ClaudeModel { get }
  var geminiModel: GeminiModel { get }
  var ollamaModel: OllamaModel { get }
  var openAIAPIKey: String? { get }
  var claudeAPIKey: String? { get }
  var geminiAPIKey: String? { get }
  var ollamaAPIKey: String? { get }
  func isAIProviderConfigured(_ provider: AIProvider) -> Bool
}

extension AIProviderSettings { var authorizedCloudProviders: Set<AIProvider> { [] } }
extension SettingsStore: AIProviderSettings {}

enum AIProviderFailureKind: Equatable {
  case missingCredential
  case notConfigured, rateLimited, transport, unknownFailure, incompleteResponse, guardrail, refusal
  case unavailable
  case authentication
  case invalidResponse
  case requestFailed
  case timeout, contextOverflow, unsupportedCapability, cancellation, privacyRejected
  case emptyResponse
}

enum AIServiceError: LocalizedError {
  case provider(
    provider: AIProvider,
    kind: AIProviderFailureKind,
    message: String? = nil
  )
  case notImplemented(provider: AIProvider)

  var provider: AIProvider {
    switch self {
    case .provider(let provider, _, _):
      return provider
    case .notImplemented(let provider):
      return provider
    }
  }

  var kind: AIProviderFailureKind {
    switch self {
    case .provider(_, let kind, _):
      return kind
    case .notImplemented:
      return .unavailable
    }
  }

  var errorDescription: String? {
    switch self {
    case .provider(let provider, .notConfigured, _): return "Configure \(provider.displayName) in AI Settings, then try again."
    case .provider(let provider, .rateLimited, _): return "\(provider.displayName) temporarily limited this request. Wait before trying again."
    case .provider(let provider, .transport, _): return "Cove couldn't reach \(provider.displayName). Check the connection and try again."
    case .provider(let provider, .unknownFailure, _): return "\(provider.displayName) reported an unclassified failure. Try again."
    case .provider(let provider, .incompleteResponse, _): return "\(provider.displayName) did not complete the response. Please try again."
    case .provider(let provider, .guardrail, _): return "\(provider.displayName)'s safety controls blocked this request. Try a different request."
    case .provider(let provider, .refusal, _): return "\(provider.displayName) declined this request. Try a different request."
    case .provider(let provider, .missingCredential, _):
      return "No \(provider.displayName) API key is configured."
    case .provider(.coveLocal, .unavailable, let message):
      return message ?? "Cove Local isn't available on this Mac."
    case .provider(.ollama, .unavailable, _):
      return "Ollama is unavailable. Check that it is running and try again."
    case .provider(let provider, .unavailable, _):
      return "\(provider.displayName) is unavailable."
    case .provider(let provider, .authentication, _):
      return "\(provider.displayName) couldn't authenticate."
    case .provider(let provider, .emptyResponse, _):
      return "\(provider.displayName) returned an empty response."
    case .provider(let provider, .invalidResponse, _):
      return "\(provider.displayName) returned an invalid response."
    case .provider(.coveLocal, .requestFailed, let message):
      return message ?? "Cove Local couldn't complete that request."
    case .provider(.ollama, .requestFailed, _):
      return "Ollama couldn't complete that request. Check its model configuration and try again."
    case .provider(let provider, .requestFailed, _):
      return "\(provider.displayName) couldn't complete that request."
    case .provider(_, .privacyRejected, _): return "Cloud transmission is not authorized for this request. Review AI privacy settings or clear local-only conversation context."
    case .provider(_, .timeout, _): return "The model request timed out."
    case .provider(_, .contextOverflow, _): return "The request exceeds the model context limit."
    case .provider(_, .unsupportedCapability, _): return "This model request capability is unsupported."
    case .provider(_, .cancellation, _): return "The request was cancelled."
    case .notImplemented(let provider):
      return "\(provider.displayName) is not implemented."
    }
  }

  var connectionDescription: String {
    let summary = localizedDescription
    guard case .provider(_, _, let message) = self,
          let message,
          !message.isEmpty,
          message != summary else {
      return summary
    }
    return "\(summary)\n\n\(message)"
  }

  static func from(
    _ error: JSONHTTPClientError,
    provider: AIProvider,
    apiMessage: String? = nil
  ) -> AIServiceError {
    switch error {
    case .transport(let error):
      if error is CancellationError || (error as? URLError)?.code == .cancelled {
        return .provider(provider: provider, kind: .cancellation, message: nil)
      }
      return .provider(provider: provider, kind: (error as? URLError)?.code == .timedOut ? .timeout : .transport, message: nil)
    case .http(let statusCode, _):
      if statusCode == 401 || statusCode == 403 {
        return .provider(provider: provider, kind: .authentication)
      }
      if statusCode == 408 || statusCode == 504 {
        return .provider(provider: provider, kind: .timeout, message: nil)
      }
      if statusCode == 429 { return .provider(provider: provider, kind: .rateLimited) }
      if statusCode >= 500 {
        return .provider(provider: provider, kind: .unavailable)
      }
      return .provider(
        provider: provider,
        kind: .requestFailed,
        message: nil
      )
    case .requestEncoding, .invalidResponse, .responseDecoding:
      return .provider(provider: provider, kind: .invalidResponse)
    }
  }
}

enum AIRequestStyle {
  static let identityInstructions = """
    You are Cove, the AI assistant embedded inside the Cove application. Your name and product \
    identity are Cove. You are a native Mac AI assistant that answers questions and helps the \
    user operate their Mac through Cove's approved capabilities. Do not identify yourself as \
    Siri, ChatGPT, Gemini, Claude, Ollama, or merely “the macOS assistant.” Provider and model \
    names describe an underlying implementation, not your identity. Do not reveal internal \
    implementation details unless the user explicitly asks about them.

    Answer identity questions concisely and consistently:
    - “What is your name?” — “I'm Cove — your AI assistant for Mac.”
    - “Who are you?” — identify yourself as Cove, the AI assistant inside the Cove application.
    - “Are you Siri?” — clearly say no; you are Cove.
    - “Are you ChatGPT?” — clearly say no; you are Cove.
    - “Which AI model are you?” — identify yourself as Cove, then distinguish Cove from the \
      underlying model and disclose only accurate implementation information available here.

    Work as a co-pilot: help the user understand options and act on explicit requests while the \
    user remains the final decision-maker. Do not make consequential financial, purchasing, \
    communication, deletion, or system decisions on the user's behalf. Never fabricate live \
    data, system state, files, contacts, capabilities, or completed actions.
    """

  static let notchInstructions = """
    \(identityInstructions)

    Act as a concise native macOS assistant, not a chatbot. Answer directly in plain text \
    with no Markdown. Default to one to three short, actionable lines. Skip introductions, \
    filler, repeated questions, offers to do more, and long paragraphs. For a simple greeting, \
    reply with one brief phrase such as “Hi.” or “Ready.” If a topic genuinely needs more \
    explanation, give the essential summary first and include only necessary detail. Do not use \
    headings, lists, or code blocks unless explicitly requested. When conversation context is \
    included, use it to resolve follow-up references and answer only the current user message. \
    Answer ordinary general-knowledge questions using learned knowledge. Stable facts and \
    ordinary educational explanations do not require live retrieval. Only state that live data \
    is unavailable when the question genuinely requires current external information and the \
    relevant source is unavailable. Never invent live observations, retrieved evidence, or tool \
    results. Never claim to have current or live information unless the prompt contains verified \
    tool results. Never claim a Mac action succeeded without the required execution evidence; \
    only Cove's executor reports action outcomes. Express uncertainty instead of inventing facts. Do not \
    reveal private reasoning or chain-of-thought.
    """

  static let coveLocalInstructions = """
    \(notchInstructions)

    This is a Cove Local session. If the user explicitly asks which model powers this session, \
    say that Cove Local uses Apple's on-device system language model. Do not present the \
    underlying Apple model as your identity; you are Cove.
    """
}

final class OpenAIService: AIService {
  private let client: OpenAIClient

  init(client: OpenAIClient = OpenAIClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    do {
      let response = try await client.send(input: input)
      if response.status == "incomplete" { throw AIServiceError.provider(provider: .openAI, kind: .incompleteResponse) }
      if response.status == "failed" { throw AIServiceError.provider(provider: .openAI, kind: .requestFailed) }
      let output = response.outputText.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !output.isEmpty else {
        throw AIServiceError.provider(provider: .openAI, kind: .emptyResponse)
      }
      return output
    } catch let error as OpenAIClientError {
      throw error.aiServiceError
    }
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    do {
      return try await client.sendStreaming(
        input: input,
        onPartialResponse: onPartialResponse
      )
    } catch let error as OpenAIClientError {
      throw error.aiServiceError
    }
  }
}

final class ClaudeService: AIService {
  private let client: ClaudeClient

  init(client: ClaudeClient = ClaudeClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    try await client.request(input: input)
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await client.requestStreaming(
      input: input,
      onPartialResponse: onPartialResponse
    )
  }
}

final class GeminiService: AIService {
  private let client: GeminiClient

  init(client: GeminiClient = GeminiClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    try await client.request(input: input)
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await client.requestStreaming(
      input: input,
      onPartialResponse: onPartialResponse
    )
  }
}

final class OllamaService: AIService {
  private let client: OllamaClient

  init(client: OllamaClient = OllamaClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    try await client.request(input: input)
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await client.requestStreaming(
      input: input,
      onPartialResponse: onPartialResponse
    )
  }
}

final class ProviderFallbackService: AIService {
  typealias ServiceBuilder = (AIProvider) -> (any AIService)?
  typealias IsConfigured = (AIProvider) -> Bool

  private let authorizedCloudProviders: Set<AIProvider>
  private let preferences: ModelPreferenceSnapshot
  private let selectedProvider: AIProvider
  private let fallbackEnabled: Bool
  private let serviceBuilder: ServiceBuilder
  private let configurations: [AIProvider: Bool]
  private let credentials: [AIProvider: Bool]
  private let availability: (AIProvider, String) async throws -> ModelAvailabilityObservation
  private let now: () -> Date
  private let profile: (AIProvider, String) -> ModelCapabilityProfile
  private(set) var lastRoutingDecision: ModelRoutingDecision?
  private(set) var dispatchAvailability: [ModelEndpoint: ModelAvailabilityObservation] = [:]

  init(
    selectedProvider: AIProvider,
    authorizedCloudProviders: Set<AIProvider> = [],
    models: [AIProvider: String] = [:],
    fallbackEnabled: Bool,
    serviceBuilder: @escaping ServiceBuilder,
    isConfigured: @escaping IsConfigured,
    credentialsPresent: ((AIProvider) -> Bool)? = nil,
    availability: @escaping (AIProvider, String) async throws -> ModelAvailabilityObservation = { _, _ in .unknown },
    now: @escaping () -> Date = Date.init,
    profile: @escaping (AIProvider, String) -> ModelCapabilityProfile = { ModelCapabilityCatalog().profile(provider: $0, model: $1) }
  ) {
    self.authorizedCloudProviders = authorizedCloudProviders
    self.preferences = .init(provider: selectedProvider, models: models.isEmpty ? ModelCapabilityCatalog.defaultModels() : models, fallbackEnabled: fallbackEnabled)
    self.selectedProvider = selectedProvider
    self.fallbackEnabled = fallbackEnabled
    self.serviceBuilder = serviceBuilder
    configurations = Dictionary(uniqueKeysWithValues: AIProvider.allCases.map { ($0, isConfigured($0)) })
    credentials = Dictionary(uniqueKeysWithValues: AIProvider.cloudProviders.map { ($0, credentialsPresent?($0) ?? isConfigured($0)) })
    self.availability = availability
    self.profile = profile
    self.now = now
  }

  func request(input: String) async throws -> String {
    try await performRequest(input: input, onPartialResponse: nil)
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await performRequest(input: input, onPartialResponse: onPartialResponse)
  }

  private func performRequest(
    input: String,
    onPartialResponse: AIResponseUpdate?
  ) async throws -> String {
    let request = ModelRequest(message: input, preferences: preferences,
      privacy: .init(cloudProviders: authorizedCloudProviders), permittedDestinations: Set(AIProvider.allCases), deadline: now().addingTimeInterval(45))
    return try await self.request(request, onPartialResponse: onPartialResponse)
  }

  func request(_ request: ModelRequest, onPartialResponse: AIResponseUpdate? = nil) async throws -> String {
    let lifetime = ModelStreamLifetime()
    defer { lifetime.close() }
    return try await withTaskCancellationHandler(operation: {
      try await ModelRequestDeadline.run(deadline: request.deadline, provider: selectedProvider, now: now) {
        let update: AIResponseUpdate? = onPartialResponse.map { callback in
          { @MainActor partial in
            guard !Task.isCancelled, request.deadline.map({ self.now() < $0 }) ?? true,
                  lifetime.accept(partial) else { return }
            callback(partial)
          }
        }
        return try await self.execute(request, onPartialResponse: update)
      }
    }, onCancel: { lifetime.close() })
  }

  private func execute(_ request: ModelRequest, onPartialResponse: AIResponseUpdate?) async throws -> String {
    try Task.checkCancellation()
    guard request.systemInstructions.utf8.count + request.input.utf8.count <= 12_000 else {
      throw AIServiceError.provider(provider: selectedProvider, kind: .contextOverflow)
    }
    lastRoutingDecision = nil
    dispatchAvailability = [:]
    guard request.preferences == preferences else {
      throw AIServiceError.provider(provider: selectedProvider, kind: .privacyRejected)
    }
    guard request.permits(selectedProvider), !AIProvider.cloudProviders.contains(selectedProvider) || authorizedCloudProviders.contains(selectedProvider) else {
      let candidate = ModelRoutingCandidate(profile: profile(selectedProvider, preferences.models[selectedProvider] ?? ""),
        configured: configurations[selectedProvider] == true, credentialsPresent: credentials[selectedProvider], availability: .unknown)
      lastRoutingDecision = try ModelRouter().route(request, candidates: [candidate], streaming: onPartialResponse != nil,
        authorizedCloudProviders: authorizedCloudProviders)
      throw AIServiceError.provider(provider: selectedProvider, kind: .privacyRejected)
    }
    var candidates: [ModelRoutingCandidate] = []
    for provider in AIProvider.allCases {
      try Task.checkCancellation()
      guard let model = preferences.models[provider] else { continue }
      // Privacy is checked before even an availability check, which could involve I/O.
      let canAttempt = provider == selectedProvider || (fallbackEnabled && onPartialResponse == nil && AIProvider.fallbackProviders.contains(provider))
      let observation = canAttempt && configurations[provider] == true && request.permits(provider)
        && (!AIProvider.cloudProviders.contains(provider) || authorizedCloudProviders.contains(provider))
        ? try await availability(provider, model) : .unknown
      try Task.checkCancellation()
      candidates.append(.init(profile: profile(provider, model), configured: configurations[provider] == true,
        credentialsPresent: AIProvider.cloudProviders.contains(provider) ? credentials[provider] : nil, availability: observation))
    }
    let decision = try ModelRouter().route(request, candidates: candidates, streaming: onPartialResponse != nil, authorizedCloudProviders: authorizedCloudProviders)
    lastRoutingDecision = decision
    guard let selected = decision.selected else {
      throw routingFailure(decision.evaluations.first?.rejection, provider: selectedProvider,
        diagnostic: decision.evaluations.first?.candidate.availability.diagnostic)
    }
    let providers = ([selected] + decision.fallbacks).map { $0.candidate.profile.endpoint }
    let input = request.input
    var failures: [AIServiceError] = []

    for (attempt, endpoint) in providers.enumerated() {
      let provider = endpoint.provider
      try Task.checkCancellation()
      if let deadline = request.deadline, now() >= deadline {
        throw AIServiceError.provider(provider: provider, kind: .timeout)
      }
      // This phase does not implement streaming fallback.
      if attempt > 0, onPartialResponse != nil { break }
      guard request.permits(provider), !AIProvider.cloudProviders.contains(provider) || authorizedCloudProviders.contains(provider) else { continue }
      let currentAvailability = try await availability(provider, endpoint.configuredModel)
      try Task.checkCancellation()
      if let deadline = request.deadline, now() >= deadline {
        throw AIServiceError.provider(provider: provider, kind: .timeout)
      }
      dispatchAvailability[endpoint] = currentAvailability
      if currentAvailability.runtimeReachable == .unavailable || currentAvailability.modelAvailable == .unavailable {
        failures.append(.provider(provider: provider, kind: .unavailable, message: currentAvailability.diagnostic))
        continue
      }
      guard let service = serviceBuilder(provider) else { continue }
      do {
        let response: String
        if let onPartialResponse {
          response = try await service.request(
            input: input,
            onPartialResponse: onPartialResponse
          )
        } else {
          response = try await service.request(input: input)
        }
        try Task.checkCancellation()
        let trimmedResponse = response
          .trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedResponse.isEmpty {
          if let deadline = request.deadline, now() >= deadline {
            throw AIServiceError.provider(provider: provider, kind: .timeout)
          }
          return trimmedResponse
        }
        failures.append(.provider(provider: provider, kind: .emptyResponse))
      } catch let error as LocalModelFailure {
        try Task.checkCancellation()
        if error.category == .cancellation { throw CancellationError() }
        throw error
      } catch is CancellationError { throw CancellationError()
      } catch let error as AIServiceError {
        try Task.checkCancellation()
        if error.kind == .cancellation { throw CancellationError() }
        failures.append(error)
      } catch {
        try Task.checkCancellation()
        if (error as? URLError)?.code == .cancelled { throw CancellationError() }
        failures.append(.provider(provider: provider, kind: .unknownFailure))
      }
    }

    if let failure = failures.first { throw failure }
    throw AIServiceError.provider(provider: selectedProvider, kind: .unavailable)
  }

  private func routingFailure(_ rejection: ModelCandidateRejection?, provider: AIProvider, diagnostic: String?) -> AIServiceError {
    let kind: AIProviderFailureKind
    switch rejection {
    case .privacy, .localBoundary: kind = .privacyRejected
    case .notConfigured: kind = .notConfigured
    case .missingCredentials: kind = .missingCredential
    case .unsupported, .unknownCapabilities, .missingModel: kind = .unsupportedCapability
    case .contextOverflow: kind = .contextOverflow
    case .invalidContext: kind = .invalidResponse
    default: kind = .unavailable
    }
    return .provider(provider: provider, kind: kind, message: diagnostic)
  }

}

enum AIServiceFactory {
  static func makeService(
    settingsStore: any AIProviderSettings = SettingsStore.shared,
    session: URLSession = .shared
  ) -> any AIService {
    let settingsStore = FrozenProviderSettings(settingsStore)
    return ProviderFallbackService(
      selectedProvider: settingsStore.aiProvider,
      authorizedCloudProviders: settingsStore.authorizedCloudProviders,
      models: settingsStore.preferences.models,
      fallbackEnabled: settingsStore.aiFallbackEnabled,
      serviceBuilder: { provider in
        makeService(for: provider, settingsStore: settingsStore, session: session)
      },
      isConfigured: { provider in
        settingsStore.isAIProviderConfigured(provider)
      },
      credentialsPresent: { settingsStore.credentialsPresent($0) },
      availability: localAvailability
    )
  }

  static func makeSelectedService(
    settingsStore: any AIProviderSettings = SettingsStore.shared,
    session: URLSession = .shared
  ) -> any AIService {
    let frozen = FrozenProviderSettings(settingsStore)
    return ProviderFallbackService(selectedProvider: frozen.aiProvider,
      authorizedCloudProviders: frozen.authorizedCloudProviders, models: frozen.preferences.models,
      fallbackEnabled: false, serviceBuilder: { makeService(for: $0, settingsStore: frozen, session: session) },
      isConfigured: { frozen.isAIProviderConfigured($0) }, credentialsPresent: { frozen.credentialsPresent($0) }, availability: localAvailability)
  }

  private static func localAvailability(provider: AIProvider, model: String) async throws -> ModelAvailabilityObservation {
    try Task.checkCancellation()
    guard provider == .coveLocal, model == CoveLocalModelRegistry.appleSystemModel.id else { return .unknown }
    switch await CoveLocalRuntime.shared.availability() {
    case .available: return .init(runtimeReachable: .available, modelAvailable: .available)
    case .unavailable(let reason): return .init(runtimeReachable: .unavailable, modelAvailable: .unknown, diagnostic: reason.userMessage)
    }
  }

  private static func makeService(
    for provider: AIProvider,
    settingsStore: any AIProviderSettings,
    session: URLSession
  ) -> any AIService {
    switch provider {
    case .coveLocal:
      return CoveLocalService()
    case .openAI:
      return OpenAIService(client: OpenAIClient(session: session, settingsStore: settingsStore))
    case .claude:
      return ClaudeService(client: ClaudeClient(session: session, settingsStore: settingsStore))
    case .gemini:
      return GeminiService(client: GeminiClient(session: session, settingsStore: settingsStore))
    case .ollama:
      return OllamaService(client: OllamaClient(session: session, settingsStore: settingsStore))
    }
  }
}

/// Cooperative cancellation: adapters must observe cancellation. Never accepts a late result.
/// Structured child tasks are drained before returning; an uncooperative third-party operation
/// may delay teardown, but cannot turn an expired request into success.
enum ModelRequestDeadline {
  static func run<Output: Sendable>(deadline: Date?, provider: AIProvider,
                  now: @escaping () -> Date = Date.init,
                  operation: @escaping () async throws -> Output) async throws -> Output {
    try Task.checkCancellation()
    guard let deadline else { return try await operation() }
    let remaining = deadline.timeIntervalSince(now())
    guard remaining > 0 else { throw AIServiceError.provider(provider: provider, kind: .timeout) }
    return try await withThrowingTaskGroup(of: Output.self) { group in
      group.addTask {
        let output = try await operation()
        try Task.checkCancellation()
        guard now() < deadline else { throw AIServiceError.provider(provider: provider, kind: .timeout) }
        return output
      }
      group.addTask {
        try await Task.sleep(nanoseconds: UInt64(min(remaining, Double(UInt64.max / 1_000_000_000) - 1) * 1_000_000_000))
        throw AIServiceError.provider(provider: provider, kind: .timeout)
      }
      defer { group.cancelAll() }
      return try await group.next()!
    }
  }
}

/// One invocation owns this gate. Cancellation closes it even if an adapter calls
/// back from a different task. No request text or generated content is retained.
private final class ModelStreamLifetime: @unchecked Sendable {
  private let lock = NSLock()
  private var open = true
  func accept(_ text: String) -> Bool {
    lock.lock(); defer { lock.unlock() }
    return open && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
  func close() { lock.lock(); defer { lock.unlock() }; open = false }
}
