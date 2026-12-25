import Foundation

/// Wording consumes verified runtime outcomes; generated prose cannot upgrade them.
struct OutcomePresentation {
  static func state(for outcome: ActionStepOutcome, summary: PlanOutcomeSummary? = nil) -> TaskPresentationState {
    let text = outcome.result?.displayText ?? "Result unavailable."
    let state: TaskPresentationState
    switch outcome.verification {
    case .verified, .observed: state = .success(text)
    case .requestAccepted: state = .success("Request accepted; completion not verified.")
    case .unverifiable:
      if case .conversation = outcome.result { state = .success(text) }
      else { state = .success("Result could not be verified.") }
    case .failed(let message):
      if case .error = outcome.result, outcome.failure != .verificationFailure { state = .failure(message) }
      else { state = .failure("Verification failed: \(message)") }
    case .skipped(let reason): state = .failure("Skipped: \(reason)")
    case .cancelled: state = .failure("Cancelled. Already dispatched actions may still take effect.")
    }
    guard let summary, summary.expectedCount > 1 else { return state }
    switch summary.status {
    case .partiallyCompleted: return .failure("Partially completed. \(state.message ?? "")")
    case .unresolved:
      if case .failure = state { return state }
      return .success("Completion remains unverified. \(state.message ?? "")")
    case .failed: return .failure("Plan failed. \(state.message ?? "")")
    case .cancelled: return .failure("Plan cancelled.")
    default: return state
    }
  }
}
