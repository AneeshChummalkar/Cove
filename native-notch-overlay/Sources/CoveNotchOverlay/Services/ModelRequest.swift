import Foundation

enum ModelTaskRequirement: Hashable { case conversation, generalKnowledge, reasoning, planning, structuredActions, structuredOutput, streaming }
enum ModelRuntimeAvailability: Equatable { case unknown, available, unavailable }
enum ModelCapabilitySupport: Equatable { case unknown, supported, unsupported }

enum ContextTransmission: Equatable {
  case localOnly
  case permittedProviders(Set<AIProvider>)
  func permits(_ provider: AIProvider) -> Bool {
    switch self {
    case .localOnly: return !AIProvider.cloudProviders.contains(provider)
    case .permittedProviders(let providers): return providers.contains(provider)
    }
  }
}

enum ContextProvenance: Equatable {
  case unknown
  case conversation(session: UUID, request: UUID, turn: UUID)
}

struct ModelContextItem: Equatable {
  let text: String
  let transmission: ContextTransmission
  var provenance: ContextProvenance = .unknown
  func permits(_ provider: AIProvider, sessionID: UUID) -> Bool {
    guard transmission.permits(provider) else { return false }
    switch provenance {
    case .unknown: return !AIProvider.cloudProviders.contains(provider)
    case .conversation(let session, _, _): return session == sessionID
    }
  }
}

struct ModelPrivacyPolicy: Equatable {
  let cloudProviders: Set<AIProvider>
  static let localOnly = Self(cloudProviders: [])
  func permits(_ provider: AIProvider) -> Bool {
    !AIProvider.cloudProviders.contains(provider) || cloudProviders.contains(provider)
  }
}

struct ModelPreferenceSnapshot: Equatable {
  let provider: AIProvider
  let models: [AIProvider: String]
  let fallbackEnabled: Bool
}

struct ModelContextTokenRequirement: Equatable {
  let provider: AIProvider
  /// Effective model identifier whose tokenizer produced this complete input/output count.
  let model: String
  let tokens: Int
}

struct ModelRequest: Equatable {
  let id: UUID
  let sessionID: UUID
  let cancellationGeneration: UUID
  let message: String
  let requirements: [ModelTaskRequirement]
  let preferences: ModelPreferenceSnapshot
  let privacy: ModelPrivacyPolicy
  let permittedDestinations: Set<AIProvider>
  let context: [ModelContextItem]
  let deadline: Date?
  let contextSelection: ContextSelectionMetadata?
  /// Trusted adapter/tokenizer count for the complete input plus output reserve; nil means unknown.
  let contextTokenRequirement: ModelContextTokenRequirement?
  var systemInstructions: String { preferences.provider == .coveLocal ? AIRequestStyle.coveLocalInstructions : AIRequestStyle.notchInstructions }

  init(id: UUID = UUID(), sessionID: UUID = UUID(), cancellationGeneration: UUID = UUID(),
       message: String, requirements: [ModelTaskRequirement] = [.conversation],
       preferences: ModelPreferenceSnapshot, privacy: ModelPrivacyPolicy,
       permittedDestinations: Set<AIProvider>, context: [ModelContextItem] = [], deadline: Date? = nil, contextSelection: ContextSelectionMetadata? = nil, contextTokenRequirement: ModelContextTokenRequirement? = nil) {
    self.id = id; self.sessionID = sessionID; self.cancellationGeneration = cancellationGeneration
    self.message = message; self.requirements = requirements; self.preferences = preferences
    self.privacy = privacy; self.permittedDestinations = permittedDestinations
    self.context = context; self.deadline = deadline; self.contextSelection = contextSelection; self.contextTokenRequirement = contextTokenRequirement
  }

  func permits(_ destination: AIProvider) -> Bool {
    guard permittedDestinations.contains(destination), privacy.permits(destination),
          context.allSatisfy({ $0.permits(destination, sessionID: sessionID) }) else { return false }
    if preferences.provider == .coveLocal { return destination == .coveLocal }
    if preferences.provider == .ollama { return destination == .ollama }
    return true
  }

  var input: String { Self.renderInput(message: message, context: context) }

  static func renderInput(message: String, context: [ModelContextItem]) -> String {
    guard !context.isEmpty else { return message }
    return "Conversation so far:\n" + context.map(\.text).joined(separator: "\n")
      + "\n\nCurrent user message:\n" + message
  }
}

/// Frozen adapter configuration. Credentials remain private to the adapter boundary.
final class FrozenProviderSettings: AIProviderSettings {
  let aiProvider: AIProvider
  let aiFallbackEnabled: Bool
  let authorizedCloudProviders: Set<AIProvider>
  let openAIModel: OpenAIModel
  let claudeModel: ClaudeModel
  let geminiModel: GeminiModel
  let ollamaModel: OllamaModel
  let openAIAPIKey: String?
  let claudeAPIKey: String?
  let geminiAPIKey: String?
  let ollamaAPIKey: String?
  private let configured: Set<AIProvider>
  init(_ settings: any AIProviderSettings, selectedProvider: AIProvider? = nil) {
    aiProvider = selectedProvider ?? settings.aiProvider; aiFallbackEnabled = settings.aiFallbackEnabled
    authorizedCloudProviders = settings.authorizedCloudProviders
    openAIModel = settings.openAIModel; claudeModel = settings.claudeModel
    geminiModel = settings.geminiModel; ollamaModel = settings.ollamaModel
    openAIAPIKey = settings.openAIAPIKey; claudeAPIKey = settings.claudeAPIKey
    geminiAPIKey = settings.geminiAPIKey; ollamaAPIKey = settings.ollamaAPIKey
    configured = Set(AIProvider.allCases.filter { settings.isAIProviderConfigured($0) })
  }
  func isAIProviderConfigured(_ provider: AIProvider) -> Bool { configured.contains(provider) }
  func credentialsPresent(_ provider: AIProvider) -> Bool {
    let key: String?
    switch provider {
    case .openAI: key = openAIAPIKey
    case .claude: key = claudeAPIKey
    case .gemini: key = geminiAPIKey
    case .ollama: key = ollamaAPIKey
    case .coveLocal: key = nil
    }
    return key?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
  }
  var preferences: ModelPreferenceSnapshot {
    .init(provider: aiProvider, models: [.openAI: openAIModel.rawValue, .claude: claudeModel.rawValue,
      .gemini: geminiModel.rawValue, .ollama: ollamaModel.rawValue,
      .coveLocal: CoveLocalModelRegistry.appleSystemModel.id], fallbackEnabled: aiFallbackEnabled)
  }
}
