import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

enum LocalModelFailureCategory: String, CaseIterable, Sendable {
  case unsupportedOperatingSystem, frameworkUnavailable, modelUnavailable, unsupportedDevice, intelligenceDisabled, assetsUnavailable
  case contextOverflow, guardrail, refusal, cancellation, sessionInitialization, sessionBusy
  case rateLimited, unsupportedLanguage, unsupportedCapability, invalidResponse, emptyResponse, timeout, unknownGeneration
  var userMessage: String {
    switch self {
    case .unsupportedOperatingSystem: return "Cove Local requires macOS 26 or later."
    case .frameworkUnavailable: return "This build cannot load Foundation Models. Rebuild with a supported Xcode SDK."
    case .modelUnavailable: return "Apple reported an unrecognized model availability condition. Check Apple Intelligence readiness and try again. The exact cause is unknown."
    case .unsupportedDevice: return "Apple reports that this device is not eligible for its on-device model. Check Apple Intelligence eligibility in System Settings."
    case .intelligenceDisabled: return "Turn on Apple Intelligence in System Settings, then test Cove Local again."
    case .assetsUnavailable: return "Apple's model assets are unavailable or still downloading. Check Apple Intelligence in System Settings and allow the download to finish."
    case .contextOverflow: return "The request exceeds Cove Local's context window. Start a fresh conversation or shorten the request."
    case .guardrail: return "Apple's safety guardrails blocked generation. Rephrase the request; no safety controls were bypassed."
    case .refusal: return "Apple's model declined this request. Try a different supported request."
    case .cancellation: return "The local request was cancelled."
    case .sessionInitialization: return "The local session could not be initialized. Close the request and test again; restart Cove if it persists."
    case .sessionBusy: return "A local generation is already in progress or its session operations conflict. Let it finish, then try again."
    case .rateLimited: return "Apple temporarily limited local generation. Wait before testing again."
    case .unsupportedLanguage: return "Apple's model does not support this request's language or locale. Try a supported language."
    case .unsupportedCapability: return "Apple's model cannot perform this generation operation. Try a plain text request."
    case .invalidResponse: return "Apple's structured response could not be decoded. Try the request again."
    case .emptyResponse: return "Apple's model returned no text. Test again with a short request."
    case .timeout: return "Local generation timed out. Check Apple Intelligence readiness and try again later."
    case .unknownGeneration: return "Apple reported an unclassified local generation failure. Check Apple Intelligence readiness, restart Cove, and test again. This does not establish that the Mac is unsupported."
    }
  }
}

enum LocalModelStage: String, Sendable { case availability, sessionInitialization, generation, streaming, planning }

struct LocalModelFailure: LocalizedError, Equatable, Sendable {
  let category: LocalModelFailureCategory
  let stage: LocalModelStage
  var underlyingType: String? = nil
  var underlyingCode: Int? = nil
  var errorDescription: String? { category.userMessage }
  /// Deliberately excludes descriptions, userInfo, transcripts and model refusal text.
  var logDescription: String {
    "[CoveLocal] stage=\(stage.rawValue) category=\(category.rawValue) type=\(underlyingType ?? "none") code=\(underlyingCode.map(String.init) ?? "none") description=\(category.userMessage)"
  }
}

struct LocalModelDiagnostics {
  static func availability(_ reason: LocalRuntimeUnavailableReason) -> LocalModelFailure {
    let category: LocalModelFailureCategory
    switch reason {
    case .unsupportedOperatingSystem: category = .unsupportedOperatingSystem
    case .unsupportedHardware: category = .unsupportedDevice
    case .appleIntelligenceDisabled: category = .intelligenceDisabled
    case .modelNotReady: category = .assetsUnavailable
    case .noCompatibleModel: category = .modelUnavailable
    case .frameworkUnavailable: category = .frameworkUnavailable
    }
    return .init(category: category, stage: .availability)
  }

  static func classify(_ error: Error, stage: LocalModelStage = .generation) -> LocalModelFailure {
    if let local = error as? LocalModelFailure { return local }
    var category: LocalModelFailureCategory = stage == .sessionInitialization ? .sessionInitialization : .unknownGeneration
    if error is CancellationError || (error as? URLError)?.code == .cancelled { category = .cancellation }
    else if (error as? URLError)?.code == .timedOut { category = .timeout }
    else if error is DecodingError { category = .invalidResponse }
    else if let service = error as? AIServiceError {
      switch service.kind {
      case .rateLimited: category = .rateLimited
      case .guardrail: category = .guardrail
      case .refusal: category = .refusal
      case .invalidResponse: category = .invalidResponse
      case .emptyResponse: category = .emptyResponse
      case .contextOverflow: category = .contextOverflow
      case .cancellation: category = .cancellation
      case .timeout: category = .timeout
      case .unsupportedCapability: category = .unsupportedCapability
      default: break
      }
    }
    #if canImport(FoundationModels)
    #if compiler(>=6.4)
    if #available(macOS 27.0, *) {
      if let generation = error as? LanguageModelError {
        switch generation {
        case .contextSizeExceeded: category = .contextOverflow
        case .guardrailViolation: category = .guardrail
        case .refusal: category = .refusal
        case .rateLimited: category = .rateLimited
        case .timeout: category = .timeout
        case .unsupportedLanguageOrLocale: category = .unsupportedLanguage
        case .unsupportedCapability, .unsupportedTranscriptContent, .unsupportedGenerationGuide: category = .unsupportedCapability
        @unknown default: break
        }
      } else if error is GeneratedContent.ParsingError {
        category = .invalidResponse
      } else if let model = error as? SystemLanguageModel.Error {
        switch model { case .assetsUnavailable: category = .assetsUnavailable; @unknown default: break }
      } else if let session = error as? LanguageModelSession.Error {
        switch session {
        case .concurrentRequests, .transcriptMutationWhileResponding: category = .sessionBusy
        @unknown default: break
        }
      }
    }
    #endif
    if #available(macOS 26.0, *), let generation = error as? LanguageModelSession.GenerationError {
      switch generation {
      case .assetsUnavailable: category = .assetsUnavailable
      case .exceededContextWindowSize: category = .contextOverflow
      case .guardrailViolation: category = .guardrail
      case .refusal: category = .refusal
      case .concurrentRequests: category = .sessionBusy
      case .rateLimited: category = .rateLimited
      case .unsupportedLanguageOrLocale: category = .unsupportedLanguage
      case .unsupportedGuide: category = .unsupportedCapability
      case .decodingFailure: category = .invalidResponse
      @unknown default: break
      }
    }
    #endif
    // The type and numeric code retain classification clues without printing arbitrary error text.
    return .init(category: category, stage: stage, underlyingType: String(reflecting: type(of: error)), underlyingCode: (error as NSError).code)
  }
}

struct LocalConnectionTestReport: Equatable {
  let availabilityPassed: Bool
  let generationSucceeded: Bool
  let failure: LocalModelFailure?
  var generationAttempted = false
  var userMessage: String {
    if generationSucceeded { return "Availability check passed. Actual on-device generation succeeded." }
    let prefix = availabilityPassed
      ? (generationAttempted ? "Availability check passed. Actual generation failed." : "Availability check passed. Generation was not attempted.")
      : "Availability check failed. Generation was not attempted."
    return prefix + "\n\n" + (failure?.category.userMessage ?? "No diagnostic is available.")
  }
}

struct LocalConnectionTester {
  let runtime: any LocalInferenceRuntime
  var log: (String) -> Void = { print($0) }
  var now: () -> Date = Date.init
  func run(deadline: Date = Date().addingTimeInterval(45), generate: (() async throws -> String)? = nil) async -> LocalConnectionTestReport {
    var available = false
    var attempted = false
    do {
      let text = try await ModelRequestDeadline.run(deadline: deadline, provider: .coveLocal, now: now) {
        switch await runtime.availability() {
        case .unavailable(let reason): throw LocalModelDiagnostics.availability(reason)
        case .available: available = true
        }
        try Task.checkCancellation()
        guard now() < deadline else { throw AIServiceError.provider(provider: .coveLocal, kind: .timeout) }
        attempted = true
        log("[CoveLocal] connection availability=passed generation=notYetTested")
        if let generate { return try await generate() }
        return try await runtime.request(input: "Reply with OK.")
      }
      try Task.checkCancellation()
      guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return failure(.init(category: .emptyResponse, stage: .generation), available: available, attempted: attempted)
      }
      log("[CoveLocal] connection availability=passed generation=succeeded")
      return .init(availabilityPassed: true, generationSucceeded: true, failure: nil, generationAttempted: true)
    } catch {
      return failure(LocalModelDiagnostics.classify(error, stage: available ? .generation : .availability), available: available, attempted: attempted)
    }
  }

  private func failure(_ error: LocalModelFailure, available: Bool, attempted: Bool = false) -> LocalConnectionTestReport {
    log(error.logDescription)
    return .init(availabilityPassed: available, generationSucceeded: false, failure: error, generationAttempted: attempted)
  }
}
