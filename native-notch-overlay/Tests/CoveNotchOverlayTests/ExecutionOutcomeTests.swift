import XCTest
@testable import CoveNotchOverlay

final class ExecutionOutcomeTests: XCTestCase {
  func testAcceptanceDoesNotAchieveObjective() {
    let outcome = ActionStepOutcome(stepID: UUID(), result: .status("Opened"), verification: .requestAccepted)
    XCTAssertEqual(PlanOutcomeSummary(outcomes: [outcome], expectedCount: 1).status, .unresolved)
  }
  func testMixedOutcomesArePartial() {
    let outcomes = [
      ActionStepOutcome(stepID: UUID(), result: .status("2"), verification: .observed("calculated")),
      ActionStepOutcome(stepID: UUID(), result: .error("failed"), verification: .failed("failed"))
    ]
    XCTAssertEqual(PlanOutcomeSummary(outcomes: outcomes, expectedCount: 2).status, .partiallyCompleted)
  }
  func testRecoveryRequiresSafeTaskAndRevalidation() {
    let policy = ExecutionRecoveryPolicy()
    XCTAssertTrue(policy.mayRetry(.calculation("1+1"), failure: .timeout, prerequisitesRevalidated: true))
    XCTAssertFalse(policy.mayRetry(.calculation("1+1"), failure: .timeout, prerequisitesRevalidated: false))
    XCTAssertFalse(policy.mayRetry(.shutdownMac, failure: .timeout, prerequisitesRevalidated: true))
    XCTAssertFalse(policy.mayRetry(.calculation("1+1"), failure: .cancellation, prerequisitesRevalidated: true))
  }
  func testStructuredPermissionFailure() {
    let step = ActionStep(task: .openApp("Finder"))
    let outcome = ExecutionOutcome(planID: UUID(), step: step,
      outcome: .init(stepID: step.id, result: .error("Permission denied."), verification: .failed("Permission denied."), failure: .permissionDenied))
    XCTAssertEqual(outcome.failure, .permissionDenied)
    XCTAssertEqual(outcome.execution, .failed)
    XCTAssertEqual(outcome.evidence, "Permission denied.")
  }
}
