import XCTest
@testable import CoveNotchOverlay

final class SemanticLightingStateTests: XCTestCase {
  private let resolver = SemanticLightingStateResolver()

  func testIdleUsesFourColorOrbitIdentity() {
    let tone = resolver.tone(
      taskState: .idle,
      activityKind: nil,
      conversationState: .idle
    )

    XCTAssertEqual(tone, .idle)
    XCTAssertTrue(tone.usesFourColorIdentity)
  }

  func testPromptProcessingIsBlueForInformationAndActions() {
    XCTAssertEqual(tone(.thinking, .search), .blue)
    XCTAssertEqual(tone(.thinking, .systemAction), .blue)
    XCTAssertEqual(resolver.tone(
      taskState: .idle,
      activityKind: nil,
      conversationState: .thinking
    ), .blue)
  }

  func testInformationResponseUsesSemanticInformationTone() {
    XCTAssertEqual(tone(.executing("Checking live information..."), .search), .yellow)
    XCTAssertEqual(tone(.success("Tokyo: 7:42 PM"), .search), .yellow)
    XCTAssertEqual(resolver.tone(
      taskState: .idle,
      activityKind: nil,
      conversationState: .response("Recursion uses a base case.")
    ), .yellow)
  }

  func testActionsAndConfirmationUseGreen() {
    XCTAssertEqual(tone(.executing("Opening Safari..."), .systemAction), .green)
    XCTAssertEqual(tone(.success("Safari Opened"), .systemAction), .green)
    XCTAssertEqual(tone(.confirmation(.init(
      action: .shutdownMac,
      title: "Shut down Mac?",
      affectedTarget: "Mac",
      classification: .highImpact,
      primaryActionLabel: "Shut Down"
    )), .systemAction), .green)
  }

  func testCompletionResetReturnsToFourColorIdle() {
    XCTAssertEqual(tone(.success("BTC: $60,000.00"), .search), .yellow)
    let reset = resolver.tone(
      taskState: .idle,
      activityKind: nil,
      conversationState: .idle
    )
    XCTAssertEqual(reset, .idle)
    XCTAssertTrue(reset.usesFourColorIdentity)
  }

  func testFailureUsesExistingRedState() {
    XCTAssertEqual(tone(.failure("Couldn't complete the task."), .systemAction), .red)
    XCTAssertEqual(resolver.tone(
      taskState: .idle,
      activityKind: nil,
      conversationState: .failure("Couldn't answer.")
    ), .red)
  }

  private func tone(
    _ taskState: TaskPresentationState,
    _ activityKind: TaskActivityKind
  ) -> ThinkingBorderTone {
    resolver.tone(
      taskState: taskState,
      activityKind: activityKind,
      conversationState: .idle
    )
  }
}
