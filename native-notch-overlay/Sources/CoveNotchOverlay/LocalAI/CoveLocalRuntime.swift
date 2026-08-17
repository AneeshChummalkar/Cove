import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

actor CoveLocalRuntime: LocalInferenceRuntime {
  static let shared = CoveLocalRuntime()

  private let hardwareDetector: any HardwareCapabilityDetecting
  private let modelSelector: LocalModelSelector

  #if canImport(FoundationModels)
  private var systemRuntime: (any AppleModelRunning)?
  #endif

  init(
    hardwareDetector: any HardwareCapabilityDetecting = SystemHardwareCapabilityDetector(),
    modelSelector: LocalModelSelector = LocalModelSelector()
  ) {
    self.hardwareDetector = hardwareDetector
    self.modelSelector = modelSelector
  }

  func availability() async -> LocalRuntimeAvailability {
    guard #available(macOS 26.0, *) else {
      return .unavailable(.unsupportedOperatingSystem)
    }

    let hardware = hardwareDetector.detect()
    guard let profile = modelSelector.bestCompatibleProfile(
      from: CoveLocalModelRegistry.profiles,
      hardware: hardware,
      osMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
      runtimeIsAvailable: { $0 == .appleFoundationModels }
    ) else {
      return .unavailable(
        hardware.architecture == .arm64 ? .noCompatibleModel : .unsupportedHardware
      )
    }

    #if canImport(FoundationModels)
    switch await appleRuntime().availabilityReason() {
    case nil:
      print(
        "[Diagnostics] runtime=\(profile.runtime.rawValue) profile=\(profile.id) availability=available"
      )
      return .available(profile)
    case .some(let reason):
      print(
        "[Diagnostics] runtime=\(profile.runtime.rawValue) profile=\(profile.id) availability=\(reason)"
      )
      return .unavailable(reason)
    }
    #else
    return .unavailable(.unsupportedOperatingSystem)
    #endif
  }

  func request(input: String) async throws -> String {
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      return try await appleRuntime().request(input: input)
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      return try await appleRuntime().requestStreaming(
        input: input,
        onPartialResponse: onPartialResponse
      )
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  func planActions(input: String) async throws -> LocalActionPlan {
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      return try await appleRuntime().planActions(input: input)
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  private func requireAvailability() async throws {
    if case .unavailable(let reason) = await availability() {
      throw unavailableError(reason)
    }
  }

  private func unavailableError(_ reason: LocalRuntimeUnavailableReason) -> AIServiceError {
    .provider(provider: .coveLocal, kind: .unavailable, message: reason.userMessage)
  }

  #if canImport(FoundationModels)
  @available(macOS 26.0, *)
  private func appleRuntime() -> any AppleModelRunning {
    if let systemRuntime { return systemRuntime }
    let runtime = AppleSystemModelRuntime()
    systemRuntime = runtime
    return runtime
  }
  #endif
}

#if canImport(FoundationModels)
private protocol AppleModelRunning: Sendable {
  func availabilityReason() async -> LocalRuntimeUnavailableReason?
  func request(input: String) async throws -> String
  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String
  func planActions(input: String) async throws -> LocalActionPlan
}

@available(macOS 26.0, *)
private actor AppleSystemModelRuntime: AppleModelRunning {
  private let model = SystemLanguageModel.default
  private func makeSession() -> LanguageModelSession {
    let session = LanguageModelSession(
      model: model,
      instructions: AIRequestStyle.coveLocalInstructions
    )
    session.prewarm()
    return session
  }

  func availabilityReason() -> LocalRuntimeUnavailableReason? {
    switch model.availability {
    case .available:
      return nil
    case .unavailable(.deviceNotEligible):
      return .unsupportedHardware
    case .unavailable(.appleIntelligenceNotEnabled):
      return .appleIntelligenceDisabled
    case .unavailable(.modelNotReady):
      return .modelNotReady
    @unknown default:
      return .noCompatibleModel
    }
  }

  func request(input: String) async throws -> String {
    do {
      let session = makeSession()
      let response = try await session.respond(
        to: input,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      return try validated(response.content)
    } catch {
      throw mappedError(error)
    }
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    do {
      let session = makeSession()
      let stream = session.streamResponse(
        to: input,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      var output = ""
      for try await snapshot in stream {
        output = snapshot.content
        let partial = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !partial.isEmpty else { continue }
        await onPartialResponse(partial)
      }
      return try validated(output)
    } catch {
      throw mappedError(error)
    }
  }

  func planActions(input: String) async throws -> LocalActionPlan {
    do {
      let planningSession = LanguageModelSession(
        model: model,
        instructions: """
          Classify one user request for Cove, a macOS assistant. Return an action plan only when \
          the user clearly asks Cove to perform one or more supported Mac actions. Greetings, \
          questions, explanations, factual requests, summaries, and requests for information are \
          conversation and must return isActionRequest false with no actions. Preserve action \
          order. Choose openApplication only for open, launch, or start requests. Choose \
          quitApplication only for quit, close, exit, or stop-application requests. Never invert \
          the requested application action. restartCove means Cove itself; restartMac and \
          shutdownMac are macOS system actions and must never be represented as quitApplication. \
          If a restart target is ambiguous, return conversation so Cove can clarify. Never invent \
          an action, executor, script, or shell command. Never mark confirmation as \
          granted. You may request only the tools in the schema; you do not execute them and you \
          do not report success.
          """
      )
      planningSession.prewarm()
      let response = try await planningSession.respond(
        to: input,
        generating: GeneratedLocalActionPlan.self,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      guard response.content.isActionRequest,
            !response.content.actions.isEmpty else {
        return .conversation
      }
      guard response.content.actions.count <= 8 else {
        throw AIServiceError.provider(
          provider: .coveLocal,
          kind: .requestFailed,
          message: "Cove Local requested too many actions at once."
        )
      }
      return .actions(response.content.actions.map(\.structuredRequest))
    } catch {
      throw mappedError(error)
    }
  }

  private func validated(_ output: String) throws -> String {
    let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw AIServiceError.provider(provider: .coveLocal, kind: .emptyResponse)
    }
    return trimmed
  }

  private func mappedError(_ error: Error) -> AIServiceError {
    if let serviceError = error as? AIServiceError { return serviceError }
    if let generationError = error as? LanguageModelSession.GenerationError {
      switch generationError {
      case .assetsUnavailable:
        return .provider(
          provider: .coveLocal,
          kind: .unavailable,
          message: LocalRuntimeUnavailableReason.modelNotReady.userMessage
        )
      case .exceededContextWindowSize:
        return .provider(
          provider: .coveLocal,
          kind: .requestFailed,
          message: "This request is too long for Cove Local's current context window."
        )
      case .guardrailViolation, .refusal:
        return .provider(
          provider: .coveLocal,
          kind: .requestFailed,
          message: "Cove Local can't help with that request."
        )
      default:
        break
      }
    }
    return .provider(provider: .coveLocal, kind: .requestFailed)
  }
}

@available(macOS 26.0, *)
@Generable
private enum GeneratedLocalToolName: String, CaseIterable {
  case openApplication
  case quitApplication
  case restartCove
  case restartMac
  case shutdownMac
  case sleepMac
  case logOutMac
  case lockMac
  case createFolder
  case createFile
  case renameItem
  case moveItem
  case copyItem
  case duplicateItem
  case deleteItem
  case deleteFolder
  case compressItem
  case adjustBrightness
  case adjustVolume
  case setMute
  case setWiFi
  case setBluetooth
  case setDarkMode
  case setNightShift
  case setFocus
}

@available(macOS 26.0, *)
@Generable
private enum GeneratedLocalLevelAdjustment: String, CaseIterable {
  case increase
  case decrease
  case set
  case maximum
  case minimum
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedLocalAction {
  @Guide(description: "The single existing Cove capability to request.")
  var tool: GeneratedLocalToolName

  @Guide(description: "Application name or source file/folder name when required.")
  var target: String?

  @Guide(description: "Destination name for rename, move, or copy when required.")
  var destination: String?

  @Guide(description: "Brightness or volume adjustment when required.")
  var adjustment: GeneratedLocalLevelAdjustment?

  @Guide(description: "A level from 0 through 100, only when adjustment is set.")
  var value: Int?

  @Guide(description: "The requested toggle state for set tools.")
  var enabled: Bool?

  var structuredRequest: StructuredLocalActionRequest {
    StructuredLocalActionRequest(
      tool: LocalToolName(rawValue: tool.rawValue)!,
      target: target,
      destination: destination,
      adjustment: adjustment.flatMap { LocalLevelAdjustment(rawValue: $0.rawValue) },
      value: value,
      enabled: enabled
    )
  }
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedLocalActionPlan {
  @Guide(description: "True only for a clear request to perform supported Mac actions.")
  var isActionRequest: Bool

  @Guide(description: "Requested actions in the exact order the user specified.")
  var actions: [GeneratedLocalAction]
}
#endif
