import Foundation

enum ExecutionStatus: Equatable { case requested, accepted, failed, cancelled, skipped }
enum VerificationStatus: Equatable { case verified, unavailable, failed, pending }
enum ExecutionFailureCategory: Equatable {
  case invalidArguments, missingTarget, permissionDenied, capabilityUnavailable
  case executionFailure, timeout, verificationFailure, cancellation, externalStateChanged, providerFailure
}

/// Observations describe only the evidence actually collected, never model assertions.
struct ExecutionOutcome: Equatable {
  let requestID: UUID
  let planID: UUID
  let stepID: UUID
  let capability: String
  let target: String
  let execution: ExecutionStatus
  let verification: VerificationStatus
  let typedEvidence: ActionEvidence?
  let evidence: String?
  let failure: ExecutionFailureCategory?
  let explanation: String
  let recordedAt: Date
  let timestamps: ExecutionTimestamps

  init(planID: UUID, step: ActionStep, outcome: ActionStepOutcome) {
    typedEvidence = outcome.evidence
    requestID = step.id
    self.planID = planID
    stepID = step.id
    capability = String(describing: ToolCapabilityCatalog().capability(for: step.task).verification)
    target = String(describing: step.task)
    timestamps = outcome.timestamps
    recordedAt = outcome.timestamps.verificationCompleted ?? outcome.timestamps.operationReturned ?? outcome.timestamps.requestReceived ?? Date()
    if case .failed(let message) = outcome.verification { explanation = message }
    else { explanation = outcome.result?.displayText ?? String(describing: outcome.verification) }
    switch outcome.verification {
    case .verified(let url):
      execution = .accepted; verification = .verified; evidence = url.path; failure = nil
    case .observed(let observation):
      execution = .accepted; verification = .verified; evidence = observation; failure = nil
    case .requestAccepted:
      execution = .accepted; verification = .unavailable; evidence = nil; failure = nil
    case .unverifiable:
      execution = .requested; verification = .unavailable; evidence = nil; failure = nil
    case .failed(let message):
      let executionFailed: Bool
      if case .error = outcome.result { executionFailed = outcome.failure != .verificationFailure } else { executionFailed = false }
      execution = executionFailed ? .failed : .accepted
      verification = executionFailed ? .unavailable : .failed
      evidence = message
      failure = outcome.failure ?? (executionFailed ? .executionFailure : .verificationFailure)
    case .cancelled:
      execution = .cancelled; verification = .unavailable; evidence = nil; failure = .cancellation
    case .skipped:
      execution = .skipped; verification = .unavailable; evidence = nil; failure = nil
    }
  }
}

enum PlanObjectiveStatus: Equatable { case pending, achieved, partiallyCompleted, unresolved, failed, cancelled }
struct PlanOutcomeSummary {
  let outcomes: [ActionStepOutcome]
  let expectedCount: Int
  var status: PlanObjectiveStatus {
    guard expectedCount > 0, outcomes.count == expectedCount else { return .pending }
    if outcomes.contains(where: { $0.verification == .cancelled }) { return .cancelled }
    let verified = outcomes.filter {
      switch $0.verification { case .verified, .observed: return true; default: return false }
    }.count
    if verified == expectedCount { return .achieved }
    if verified > 0 { return .partiallyCompleted }
    if outcomes.contains(where: {
      switch $0.verification { case .requestAccepted, .unverifiable: return true; default: return false }
    }) { return .unresolved }
    return .failed
  }
}

/// Eligibility alone never dispatches a retry. Callers must revalidate and obtain approvals.
struct ExecutionRecoveryPolicy {
  func mayRetry(_ task: TaskType, failure: ExecutionFailureCategory,
                prerequisitesRevalidated: Bool) -> Bool {
    guard prerequisitesRevalidated, failure == .timeout || failure == .capabilityUnavailable else { return false }
    switch task {
    case .calculation, .liveInformation: return true
    default: return false
    }
  }
}

struct ExecutionTimestamps: Equatable {
  var requestReceived: Date?
  var executionStarted: Date?
  /// Dispatch to the executor boundary, not proof of an OS side effect.
  var operationDispatched: Date?
  var operationReturned: Date?
  var verificationCompleted: Date?
}
