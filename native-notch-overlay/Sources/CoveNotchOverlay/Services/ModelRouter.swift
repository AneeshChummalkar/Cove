import Foundation

enum ModelCapability: String, Hashable {
  case conversation, generalKnowledge, reasoning, structuredOutput, actionPlanning, streaming
}

struct ModelEndpoint: Equatable, Hashable {
  let provider: AIProvider
  let configuredModel: String
  let model: String
}

struct ModelCapabilityProfile: Equatable {
  let endpoint: ModelEndpoint
  let confirmed: Set<ModelCapability>
  let unsupported: Set<ModelCapability>
  let contextTokens: Int?
  let evidence: String
}

/// Declarations describe the adapter's exposed text contract, not remote access or quality.
struct ModelCapabilityCatalog {
  func profile(provider: AIProvider, model: String) -> ModelCapabilityProfile {
    let recognized: Bool
    let effectiveModel: String
    switch provider {
    case .openAI: recognized = OpenAIModel(rawValue: model) != nil; effectiveModel = model
    case .claude: recognized = ClaudeModel(rawValue: model) != nil; effectiveModel = model
    case .gemini:
      let configured = GeminiModel(rawValue: model)
      recognized = configured != nil
      effectiveModel = configured.map { GeminiClient.apiModelIdentifier(for: $0) } ?? model
    case .ollama: recognized = OllamaModel(rawValue: model) != nil; effectiveModel = model
    case .coveLocal: recognized = model == CoveLocalModelRegistry.appleSystemModel.id; effectiveModel = model
    }
    return .init(endpoint: .init(provider: provider, configuredModel: model, model: effectiveModel),
      confirmed: recognized ? [.conversation, .generalKnowledge, .streaming] : [],
      unsupported: [.actionPlanning, .structuredOutput],
      contextTokens: provider == .coveLocal && recognized ? CoveLocalModelRegistry.appleSystemModel.contextLength : nil,
      evidence: recognized
        ? "Source-reviewed text and streaming adapters; general knowledge uses the same text contract. No reasoning-quality benchmark. Apple capacity comes from the existing local profile. Structured generation/planning use a separate validated path, not this text adapter."
        : "Unknown model identifier; no adapter/model capability declaration.")
  }

  static func defaultModels() -> [AIProvider: String] {
    [.openAI: OpenAIModel.gpt5.rawValue, .claude: ClaudeModel.sonnet.rawValue,
     .gemini: GeminiModel.flash.rawValue, .ollama: OllamaModel.llama.rawValue,
     .coveLocal: CoveLocalModelRegistry.appleSystemModel.id]
  }
}

struct ModelAvailabilityObservation: Equatable {
  let runtimeReachable: ModelRuntimeAvailability
  let modelAvailable: ModelRuntimeAvailability
  var diagnostic: String? = nil
  static let unknown = Self(runtimeReachable: .unknown, modelAvailable: .unknown)
}

struct ModelRoutingCandidate: Equatable {
  let profile: ModelCapabilityProfile
  let configured: Bool
  let credentialsPresent: Bool?
  let availability: ModelAvailabilityObservation
}

enum ModelContextCompatibility: Equatable {
  case confirmed
  case unknown(String)
  case exceedsCapacity
  case invalidSelection
}

enum ModelCandidateRejection: Equatable {
  case privacy, fallbackDisabled, localBoundary, notConfigured, missingCredentials
  case unavailable, unsupported(Set<ModelCapability>), unknownCapabilities(Set<ModelCapability>)
  case contextOverflow, invalidContext, missingModel
}

struct ModelCandidateEvaluation: Equatable {
  let candidate: ModelRoutingCandidate
  let required: Set<ModelCapability>
  let privacyEligible: Bool
  let context: ModelContextCompatibility
  let rejection: ModelCandidateRejection?
}

struct ModelRoutingDecision: Equatable {
  let requestID: UUID
  let selected: ModelCandidateEvaluation?
  let fallbacks: [ModelCandidateEvaluation]
  let evaluations: [ModelCandidateEvaluation]
  let reason: String
  let limitations: [String]
  let contextSelection: ContextSelectionMetadata?
}

/// Pure preference-first eligibility matching. No model ranking, I/O or execution authority.
struct ModelRouter {
  func route(_ request: ModelRequest, candidates: [ModelRoutingCandidate], streaming: Bool = false, authorizedCloudProviders: Set<AIProvider>? = nil) throws -> ModelRoutingDecision {
    try Task.checkCancellation()
    var required = Set(request.requirements.map { requirement -> ModelCapability in
      switch requirement {
      case .conversation: return .conversation
      case .generalKnowledge: return .generalKnowledge
      case .reasoning: return .reasoning
      case .planning, .structuredActions: return .actionPlanning
      case .structuredOutput: return .structuredOutput
      case .streaming: return .streaming
      }
    })
    if streaming { required.insert(.streaming) }
    let order = [request.preferences.provider] + AIProvider.fallbackProviders.filter { $0 != request.preferences.provider }
    // Provider order, not caller array order or an invented quality score, determines ties.
    let ordered = order.compactMap { provider in candidates.first { $0.profile.endpoint.provider == provider } }
    let evaluations = try ordered.map { candidate -> ModelCandidateEvaluation in
      try Task.checkCancellation()
      let endpoint = candidate.profile.endpoint
      let privacyEligible = request.permits(endpoint.provider) && (!AIProvider.cloudProviders.contains(endpoint.provider) || authorizedCloudProviders?.contains(endpoint.provider) != false)
      let context: ModelContextCompatibility
      let selection = request.contextSelection
      let invalidSelection = selection.map { $0.inputBytes != request.systemInstructions.utf8.count + request.input.utf8.count
        || $0.inputBytes > $0.maximumInputBytes } ?? false
      if invalidSelection || (request.contextTokenRequirement.map { $0.tokens < 0 } ?? false) {
        context = .invalidSelection
      } else if let count = request.contextTokenRequirement, count.provider == endpoint.provider, count.model == endpoint.model,
                let capacity = candidate.profile.contextTokens {
        context = count.tokens > capacity ? .exceedsCapacity : .confirmed
      } else {
        context = .unknown("Input budget is measured in bytes, not tokens. Exact token demand or model capacity is unknown; runtime overflow remains possible.")
      }
      let rejection: ModelCandidateRejection?
      if endpoint.configuredModel != request.preferences.models[endpoint.provider] { rejection = .missingModel }
      else if !privacyEligible { rejection = .privacy }
      else if endpoint.provider != request.preferences.provider && (!request.preferences.fallbackEnabled || streaming) { rejection = .fallbackDisabled }
      else if !candidate.configured { rejection = .notConfigured }
      else if AIProvider.cloudProviders.contains(endpoint.provider) && candidate.credentialsPresent != true { rejection = .missingCredentials }
      else if candidate.availability.runtimeReachable == .unavailable || candidate.availability.modelAvailable == .unavailable { rejection = .unavailable }
      else if !required.intersection(candidate.profile.unsupported).isEmpty { rejection = .unsupported(required.intersection(candidate.profile.unsupported)) }
      else if !required.subtracting(candidate.profile.confirmed).isEmpty { rejection = .unknownCapabilities(required.subtracting(candidate.profile.confirmed)) }
      else if context == .invalidSelection { rejection = .invalidContext }
      else if context == .exceedsCapacity { rejection = .contextOverflow }
      else { rejection = nil }
      return .init(candidate: candidate, required: required, privacyEligible: privacyEligible, context: context, rejection: rejection)
    }
    let eligible = evaluations.filter { $0.rejection == nil }
    var limitations: [String] = []
    if let selected = eligible.first {
      if case .unknown(let reason) = selected.context { limitations.append(reason) }
      if selected.candidate.availability.runtimeReachable == .unknown || selected.candidate.availability.modelAvailable == .unknown {
        limitations.append("Runtime reachability/model access is unverified. Configuration and credentials do not prove availability.")
      }
    }
    return .init(requestID: request.id, selected: eligible.first, fallbacks: Array(eligible.dropFirst()), evaluations: evaluations,
      reason: eligible.first.map { $0.candidate.profile.endpoint.provider == request.preferences.provider
        ? "Preferred configured model satisfies declared adapter capabilities and privacy policy."
        : "Preferred model rejected; selected the first eligible authorized fallback in the existing provider order." }
        ?? "No eligible provider/model.", limitations: limitations, contextSelection: request.contextSelection)
  }
}
