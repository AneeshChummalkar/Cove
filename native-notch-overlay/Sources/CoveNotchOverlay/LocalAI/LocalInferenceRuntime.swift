import Foundation

enum LocalRuntimeUnavailableReason: Equatable, Sendable {
  case unsupportedOperatingSystem
  case unsupportedHardware
  case appleIntelligenceDisabled
  case modelNotReady
  case frameworkUnavailable
  case noCompatibleModel

  var userMessage: String {
    switch self {
    case .unsupportedOperatingSystem:
      return "Cove Local requires macOS 26 or later."
    case .unsupportedHardware:
      return "Cove Local's on-device model isn't supported on this Mac."
    case .appleIntelligenceDisabled:
      return "Turn on Apple Intelligence in System Settings to use Cove Local."
    case .modelNotReady:
      return "Cove Local's on-device model is still downloading or isn't ready."
    case .frameworkUnavailable:
      return LocalModelFailureCategory.frameworkUnavailable.userMessage
    case .noCompatibleModel:
      return LocalModelFailureCategory.modelUnavailable.userMessage
    }
  }
}

enum LocalRuntimeAvailability: Equatable, Sendable {
  case available(LocalModelProfile)
  case unavailable(LocalRuntimeUnavailableReason)
}

protocol LocalInferenceRuntime: Sendable {
  func availability() async -> LocalRuntimeAvailability
  func request(input: String) async throws -> String
  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String
}

final class CoveLocalService: AIService {
  private let runtime: any LocalInferenceRuntime

  init(runtime: any LocalInferenceRuntime = CoveLocalRuntime.shared) {
    self.runtime = runtime
  }

  func request(input: String) async throws -> String {
    try await runtime.request(input: input)
  }

  func request(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    try await runtime.requestStreaming(
      input: input,
      onPartialResponse: onPartialResponse
    )
  }
}
