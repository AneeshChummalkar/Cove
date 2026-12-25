import Foundation

typealias AIResponseUpdate = @MainActor (String) -> Void

protocol AIService {
  func request(input: String) async throws -> String
  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String
}

extension AIService {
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

extension SettingsStore: AIProviderSettings {}

enum AIProviderFailureKind: Equatable {
  case missingCredential
  case unavailable
  case authentication
  case invalidResponse
  case requestFailed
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
    case .provider(let provider, .missingCredential, _):
      return "No \(provider.displayName) API key is configured."
    case .provider(.coveLocal, .unavailable, let message):
      return message ?? "Cove Local isn't available on this Mac."
    case .provider(.ollama, .unavailable, _):
      return "Ollama isn't running."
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
      return "The selected Ollama model isn't installed."
    case .provider(let provider, .requestFailed, _):
      return "\(provider.displayName) couldn't complete that request."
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
    case .transport:
      return .provider(provider: provider, kind: .unavailable)
    case .http(let statusCode, _):
      if statusCode == 401 || statusCode == 403 {
        return .provider(provider: provider, kind: .authentication)
      }
      if statusCode == 408 || statusCode == 429 || statusCode >= 500 {
        return .provider(provider: provider, kind: .unavailable)
      }
      return .provider(
        provider: provider,
        kind: .requestFailed,
        message: apiMessage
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
    Never claim to have current or live information unless the prompt contains verified tool \
    results. Say when live data is unavailable. Never claim a Mac action succeeded; only Cove's \
    executor reports action outcomes. Express uncertainty instead of inventing facts. Do not \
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

  private let selectedProvider: AIProvider
  private let fallbackEnabled: Bool
  private let serviceBuilder: ServiceBuilder
  private let isConfigured: IsConfigured

  init(
    selectedProvider: AIProvider,
    fallbackEnabled: Bool,
    serviceBuilder: @escaping ServiceBuilder,
    isConfigured: @escaping IsConfigured
  ) {
    self.selectedProvider = selectedProvider
    self.fallbackEnabled = fallbackEnabled
    self.serviceBuilder = serviceBuilder
    self.isConfigured = isConfigured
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
    let providers = candidateProviders()
    var failures: [AIServiceError] = []

    for provider in providers {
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
        let trimmedResponse = response
          .trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedResponse.isEmpty {
          return trimmedResponse
        }
        failures.append(.provider(provider: provider, kind: .emptyResponse))
      } catch let error as AIServiceError {
        failures.append(error)
      } catch {
        failures.append(.provider(provider: provider, kind: .unavailable))
      }
    }

    if selectedProvider == .coveLocal,
       let localFailure = failures.first(where: { $0.provider == .coveLocal }) {
      throw localFailure
    }

    throw AIServiceError.provider(provider: selectedProvider,
      kind: failures.first?.kind ?? .unavailable,
      message: finalFailureMessage(from: failures))
  }

  private func candidateProviders() -> [AIProvider] {
    // Cove Local is a strict privacy boundary: never route its prompt elsewhere.
    if selectedProvider == .coveLocal {
      return [.coveLocal]
    }
    guard fallbackEnabled else { return [selectedProvider] }

    return [selectedProvider] + AIProvider.fallbackProviders.filter {
      $0 != selectedProvider && isConfigured($0)
    }
  }

  private func finalFailureMessage(from failures: [AIServiceError]) -> String {
    guard let selectedFailure = failures.first(where: { $0.provider == selectedProvider })
      ?? failures.first
    else {
      return "No AI provider is configured."
    }

    if selectedFailure.kind == .missingCredential,
       !AIProvider.cloudProviders.contains(where: isConfigured) {
      return "No AI provider is configured."
    }

    return selectedFailure.localizedDescription
  }
}

enum AIServiceFactory {
  static func makeService(
    settingsStore: any AIProviderSettings = SettingsStore.shared,
    session: URLSession = .shared
  ) -> any AIService {
    ProviderFallbackService(
      selectedProvider: settingsStore.aiProvider,
      fallbackEnabled: settingsStore.aiFallbackEnabled,
      serviceBuilder: { provider in
        makeService(for: provider, settingsStore: settingsStore, session: session)
      },
      isConfigured: { provider in
        settingsStore.isAIProviderConfigured(provider)
      }
    )
  }

  static func makeSelectedService(
    settingsStore: any AIProviderSettings = SettingsStore.shared,
    session: URLSession = .shared
  ) -> any AIService {
    makeService(
      for: settingsStore.aiProvider,
      settingsStore: settingsStore,
      session: session
    )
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
