import Foundation

protocol AIService {
  func request(input: String) async throws -> String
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
    case .provider(.local, .unavailable, _):
      return "Ollama isn't running."
    case .provider(let provider, .unavailable, _):
      return "\(provider.displayName) is unavailable."
    case .provider(let provider, .authentication, _):
      return "\(provider.displayName) couldn't authenticate."
    case .provider(let provider, .emptyResponse, _):
      return "\(provider.displayName) returned an empty response."
    case .provider(let provider, .invalidResponse, _):
      return "\(provider.displayName) returned an invalid response."
    case .provider(.local, .requestFailed, _):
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
          !message.isEmpty else {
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
  static let notchInstructions = """
    Answer as a concise native macOS assistant. Use plain text with no Markdown. \
    Prefer one short paragraph that fits in three to five lines. Do not use headings, \
    lists, or code blocks unless the user explicitly asks for them.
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
}

final class ClaudeService: AIService {
  private let client: ClaudeClient

  init(client: ClaudeClient = ClaudeClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    try await client.request(input: input)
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
}

final class OllamaService: AIService {
  private let client: OllamaClient

  init(client: OllamaClient = OllamaClient()) {
    self.client = client
  }

  func request(input: String) async throws -> String {
    try await client.request(input: input)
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
    let providers = candidateProviders()
    var failures: [AIServiceError] = []

    for provider in providers {
      guard let service = serviceBuilder(provider) else { continue }
      do {
        let response = try await service.request(input: input)
          .trimmingCharacters(in: .whitespacesAndNewlines)
        if !response.isEmpty {
          return response
        }
        failures.append(.provider(provider: provider, kind: .emptyResponse))
      } catch let error as AIServiceError {
        failures.append(error)
      } catch {
        failures.append(.provider(provider: provider, kind: .unavailable))
      }
    }

    return finalFailureMessage(from: failures)
  }

  private func candidateProviders() -> [AIProvider] {
    guard fallbackEnabled else { return [selectedProvider] }

    return [selectedProvider] + AIProvider.allCases.filter {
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
    case .openAI:
      return OpenAIService(client: OpenAIClient(session: session, settingsStore: settingsStore))
    case .claude:
      return ClaudeService(client: ClaudeClient(session: session, settingsStore: settingsStore))
    case .gemini:
      return GeminiService(client: GeminiClient(session: session, settingsStore: settingsStore))
    case .local:
      return OllamaService(client: OllamaClient(session: session, settingsStore: settingsStore))
    }
  }
}
