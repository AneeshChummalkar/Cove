import XCTest
@testable import CoveNotchOverlay

final class OutcomeReportingTests: XCTestCase {
  func testPresentationClassifications() {
    func state(_ verification: ActionVerification, result: TaskResult = .status("Done")) -> TaskPresentationState {
      OutcomePresentation.state(for: .init(stepID: UUID(), result: result, verification: verification))
    }
    XCTAssertEqual(state(.observed("evidence")), .success("Done"))
    XCTAssertEqual(state(.requestAccepted), .success("Request accepted; completion not verified."))
    XCTAssertEqual(state(.unverifiable), .success("Result could not be verified."))
    XCTAssertEqual(state(.failed("Mismatch")), .failure("Verification failed: Mismatch"))
    XCTAssertEqual(state(.failed("Offline"), result: .error("Offline")), .failure("Offline"))
    XCTAssertEqual(state(.skipped("Prerequisite")), .failure("Skipped: Prerequisite"))
    XCTAssertEqual(state(.cancelled), .failure("Cancelled. Already dispatched actions may still take effect."))
  }
  func testFailureCategoryDoesNotConflateVerificationAndExecution() {
    let step = ActionStep(task: .calculation("1+1"))
    let verification = ExecutionOutcome(planID: UUID(), step: step,
      outcome: .init(stepID: step.id, result: .status("3"), verification: .failed("Mismatch")))
    XCTAssertEqual(verification.execution, .accepted)
    XCTAssertEqual(verification.failure, .verificationFailure)
    for category in [ExecutionFailureCategory.permissionDenied, .timeout, .providerFailure, .missingTarget, .capabilityUnavailable] {
      let failure = ExecutionOutcome(planID: UUID(), step: step,
        outcome: .init(stepID: step.id, result: .error("Original diagnostic"), verification: .failed("Original diagnostic"), failure: category))
      XCTAssertEqual(failure.failure, category)
      XCTAssertEqual(failure.verification, .unavailable)
      XCTAssertEqual(failure.explanation, "Original diagnostic")
    }
  }
  func testCancellationAndPartialAggregation() {
    XCTAssertEqual(PlanOutcomeSummary(outcomes: [], expectedCount: 0).status, .pending)
    let verified = ActionStepOutcome(stepID: UUID(), result: .status("2"), verification: .observed("2"))
    let failed = ActionStepOutcome(stepID: UUID(), result: .error("Failed"), verification: .failed("Failed"))
    let summary = PlanOutcomeSummary(outcomes: [verified, failed], expectedCount: 2)
    XCTAssertEqual(summary.status, .partiallyCompleted)
    XCTAssertTrue(OutcomePresentation.state(for: failed, summary: summary).message!.hasPrefix("Partially completed."))
    XCTAssertEqual(PlanOutcomeSummary(outcomes: [verified, .init(stepID: UUID(), result: nil, verification: .cancelled)], expectedCount: 2).status, .cancelled)
  }
  @MainActor
  func testObservedTimestampsAndUndispatchedCancellation() async throws {
    var tick: TimeInterval = 0
    let coordinator = PlanExecutionCoordinator(clock: { tick += 1; return Date(timeIntervalSince1970: tick) })
    try coordinator.start(.independent([.calculation("1+1"), .calculation("2+2")]))
    let step = try XCTUnwrap(coordinator.nextStep())
    _ = await coordinator.executeReport(step) { .init(result: .status("2"), evidence: .calculation(expression: "1+1", value: "2")) }
    let times = try XCTUnwrap(coordinator.executionOutcomes.first).timestamps
    XCTAssertEqual(times.requestReceived, Date(timeIntervalSince1970: 1))
    XCTAssertEqual(times.executionStarted, Date(timeIntervalSince1970: 2))
    XCTAssertEqual(times.operationDispatched, Date(timeIntervalSince1970: 3))
    XCTAssertEqual(times.operationReturned, Date(timeIntervalSince1970: 4))
    XCTAssertEqual(times.verificationCompleted, Date(timeIntervalSince1970: 5))
    coordinator.cancel()
    XCTAssertNil(coordinator.executionOutcomes.last?.timestamps.operationDispatched)
    XCTAssertEqual(coordinator.summary.status, .cancelled)
  }
}
