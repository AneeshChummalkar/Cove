import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

actor CoveLocalRuntime: LocalInferenceRuntime {
  static let shared = CoveLocalRuntime()

  private var inferenceInProgress = false

  private var systemRuntime: (any AppleModelRunning)?

  init(systemRuntime: (any AppleModelRunning)? = nil) {
    self.systemRuntime = systemRuntime
  }

  func availability() async -> LocalRuntimeAvailability {
    guard #available(macOS 26.0, *) else {
      return .unavailable(.unsupportedOperatingSystem)
    }

    // Apple's own availability is authoritative. Metal visibility can be restricted
    // independently of on-device model eligibility (including in test/sandbox hosts).
    let profile = CoveLocalModelRegistry.appleSystemModel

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
    return .unavailable(.frameworkUnavailable)
    #endif
  }

  func request(input: String) async throws -> String {
    try beginInference(stage: .generation)
    defer { inferenceInProgress = false }
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      do {
        let output = try await appleRuntime().request(input: input)
        try Task.checkCancellation()
        return output
      } catch { throw executionError(error, stage: .generation) }
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try beginInference(stage: .streaming)
    defer { inferenceInProgress = false }
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      do {
        let output = try await appleRuntime().requestStreaming(input: input, onPartialResponse: onPartialResponse)
        try Task.checkCancellation()
        return output
      } catch { throw executionError(error, stage: .streaming) }
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  func planActions(input: String) async throws -> LocalActionPlan {
    try beginInference(stage: .planning)
    defer { inferenceInProgress = false }
    try await requireAvailability()
    #if canImport(FoundationModels)
    if #available(macOS 26.0, *) {
      do {
        let plan = try await appleRuntime().planActions(input: input)
        try Task.checkCancellation()
        return plan
      } catch { throw executionError(error, stage: .planning) }
    }
    #endif
    throw unavailableError(.unsupportedOperatingSystem)
  }

  // Fail fast on the same local inference resource; no queue or global scheduler.
  // Keep ownership until the underlying operation actually returns, even on cancellation.
  private func beginInference(stage: LocalModelStage) throws {
    try Task.checkCancellation()
    guard !inferenceInProgress else { throw LocalModelFailure(category: .sessionBusy, stage: stage) }
    inferenceInProgress = true
  }

  private func executionError(_ error: Error, stage: LocalModelStage) -> Error {
    let failure = LocalModelDiagnostics.classify(error, stage: stage)
    if failure.category == .cancellation { return CancellationError() }
    print(failure.logDescription)
    if let service = error as? AIServiceError, service.kind != .emptyResponse { return service }
    return failure
  }

  private func requireAvailability() async throws {
    try Task.checkCancellation()
    let status = await availability()
    try Task.checkCancellation()
    if case .unavailable(let reason) = status {
      throw unavailableError(reason)
    }
  }

  private func unavailableError(_ reason: LocalRuntimeUnavailableReason) -> LocalModelFailure {
    LocalModelDiagnostics.availability(reason)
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

protocol AppleModelRunning: Sendable {
  func availabilityReason() async -> LocalRuntimeUnavailableReason?
  func request(input: String) async throws -> String
  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String
  func planActions(input: String) async throws -> LocalActionPlan
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
private actor AppleSystemModelRuntime: AppleModelRunning {
  private let model = SystemLanguageModel.default
  private func makeSession() -> LanguageModelSession {
    let session = LanguageModelSession(
      model: model,
      instructions: AIRequestStyle.coveLocalInstructions
    )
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
      try Task.checkCancellation()
      let session = makeSession()
      let response = try await session.respond(
        to: input,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      try Task.checkCancellation()
      return try validated(response.content)
    } catch {
      throw mappedError(error, stage: .generation)
    }
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    do {
      try Task.checkCancellation()
      let session = makeSession()
      let stream = session.streamResponse(
        to: input,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      var output = ""
      for try await snapshot in stream {
        try Task.checkCancellation()
        output = snapshot.content
        let partial = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !partial.isEmpty else { continue }
        await onPartialResponse(partial)
      }
      try Task.checkCancellation()
      return try validated(output)
    } catch {
      throw mappedError(error, stage: .streaming)
    }
  }

  func planActions(input: String) async throws -> LocalActionPlan {
    do {
      try Task.checkCancellation()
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
      let response = try await planningSession.respond(
        to: input,
        generating: GeneratedLocalActionPlan.self,
        options: GenerationOptions(maximumResponseTokens: 512)
      )
      try Task.checkCancellation()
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
      throw mappedError(error, stage: .planning)
    }
  }

  private func validated(_ output: String) throws -> String {
    let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw AIServiceError.provider(provider: .coveLocal, kind: .emptyResponse)
    }
    return trimmed
  }

  private func mappedError(_ error: Error, stage: LocalModelStage) -> Error {
    let failure = LocalModelDiagnostics.classify(error, stage: stage)
    if failure.category == .cancellation { return CancellationError() }
    if let service = error as? AIServiceError, service.kind != .emptyResponse { return service }
    return failure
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
