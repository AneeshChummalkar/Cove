import Foundation

enum ActionEvidence: Equatable {
  case filesystem(destination: URL, source: URL?, sourceMustBeAbsent: Bool, directory: Bool)
  case calculation(expression: String, value: String)
  case information(request: LiveInformationRequest, result: LiveInformationResult)
  case control(command: SystemControlCommand, expected: Double, observed: Double)
}

struct ActionExecutionReport {
  let result: TaskResult
  var evidence: ActionEvidence? = nil
  var failure: ExecutionFailureCategory? = nil
}
