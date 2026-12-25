import XCTest
@testable import CoveNotchOverlay

final class RuntimeStabilizationTests: XCTestCase {
  @MainActor
  func testDirectResponseExpiresAndStaleCompletionCannotClearNextResponse() async {
    let model = ConversationViewModel(responseDisplayDuration: { _ in 0 })
    let finished = expectation(description: "latest response completed")
    finished.assertForOverFulfill = true
    model.onPresentationFinished = { finished.fulfill() }
    model.presentResponse("Failure diagnostic")
    model.presentResponse("Next response")
    await fulfillment(of: [finished], timeout: 2)
    XCTAssertEqual(model.state, .idle)
  }

  @MainActor
  func testExactFolderWorkflowAndVerificationFollowUp() async throws {
    try await workflow(creationFails: false)
  }

  @MainActor
  func testFolderFailureSkipsOpenAndFinishesPresentation() async throws {
    try await workflow(creationFails: true)
  }

  @MainActor
  private func workflow(creationFails: Bool) async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
    try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    var opens: [URL] = []
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: {
      opens.append($0); return .status("Accepted")
    })
    let resolver = UniversalOpenResolver(applications: [],
      homeDirectory: creationFails ? home.appendingPathComponent("Unavailable") : home, openURL: { _ in XCTFail("Use exact open"); return false })
    let presentation = TaskPresentationViewModel(executor: TaskExecutor(log: { _ in }, fileOperationExecutor: FileOperationExecutor(resolver: resolver)),
      planExecution: execution, thinkingDisplayDurationNanoseconds: 0, minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0)
    let done = expectation(description: "workflow completed")
    presentation.onPresentationFinished = { done.fulfill() }
    let conversation = ConversationViewModel(request: { _ in XCTFail("No provider required"); return "" })
    let submission = PromptSubmissionCoordinator(conversationViewModel: conversation, taskPresentationViewModel: presentation)
    let intent = submission.submit("Create a folder named Project Alpha, then open it.")
    XCTAssertEqual(intent, .tasks([.fileOperation(.createFolder("Project Alpha")), .openApp("Project Alpha")]))
    await fulfillment(of: [done], timeout: 3)
    XCTAssertEqual(presentation.state, .idle)
    if creationFails {
      XCTAssertTrue(opens.isEmpty)
      if case .skipped = try XCTUnwrap(presentation.stepOutcomes.last).verification {} else { XCTFail("Must skip") }
    } else {
      XCTAssertEqual(opens, [desktop.appendingPathComponent("Project Alpha", isDirectory: true)])
      submission.submit("Did you actually verify that the folder exists?")
      XCTAssertTrue(conversation.state.message?.contains("Filesystem evidence verified") == true)
    }
  }

  @MainActor
  func testFailuresVerificationFailuresPartialCompletionAndRepeatedRequestsFinish() async {
    let executor = TaskExecutor(log: { _ in }, openResolver: { _ in .error("Launch failed") },
      calculator: DeterministicCalculator())
    let presentation = TaskPresentationViewModel(executor: executor, thinkingDisplayDurationNanoseconds: 0,
      minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0)
    for tasks in [[TaskType.openApp("Safari")], [.calculation("1+1"), .openApp("Safari")], [.calculation("2+2")]] {
      let finished = expectation(description: "request finished")
      presentation.onPresentationFinished = { finished.fulfill() }
      presentation.present(tasks)
      await fulfillment(of: [finished], timeout: 3)
      XCTAssertEqual(presentation.state, .idle)
    }
  }

  @MainActor
  func testVerificationFailureCompletesAndNextRequestWorks() async {
    let files = FileOperationExecutor(fileManager: MissingCreatedFileManager())
    let presentation = TaskPresentationViewModel(executor: TaskExecutor(log: { _ in }, fileOperationExecutor: files),
      thinkingDisplayDurationNanoseconds: 0, minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0)
    var states: [TaskPresentationState] = []
    let subscription = presentation.$state.sink { states.append($0) }
    let finished = expectation(description: "verification failure finished")
    presentation.onPresentationFinished = { finished.fulfill() }
    presentation.present(.fileOperation(.createFile(UUID().uuidString)))
    await fulfillment(of: [finished], timeout: 3)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertTrue(states.contains { $0.message?.hasPrefix("Verification failed:") == true })
    XCTAssertEqual(presentation.executionOutcomes.last?.failure, .verificationFailure)
    withExtendedLifetime(subscription) {}
  }

  func testVerificationAnswersUseEvidenceOnly() {
    let id = UUID()
    let url = URL(fileURLWithPath: "/tmp/Project Alpha", isDirectory: true)
    XCTAssertTrue(VerificationFollowUp.response(to: [.init(stepID: id, result: .status("Created"), verification: .verified(url))]).hasPrefix("Yes."))
    XCTAssertTrue(VerificationFollowUp.response(to: [.init(stepID: id, result: .status("Opened"), verification: .requestAccepted)]).contains("not verified"))
    XCTAssertTrue(VerificationFollowUp.response(to: [.init(stepID: id, result: .error("Denied"), verification: .failed("Denied"))]).contains("operation failed"))
    XCTAssertTrue(VerificationFollowUp.response(to: [.init(stepID: id, result: .status("Done"), verification: .failed("Missing"))]).contains("verification failed"))
    XCTAssertTrue(VerificationFollowUp.response(to: [.init(stepID: id, result: .status("Created"), verification: .unverifiable)]).contains("cannot establish"))
    XCTAssertTrue(VerificationFollowUp.response(to: []).contains("cannot establish"))
  }
}

private final class MissingCreatedFileManager: FileManager, @unchecked Sendable {
  override func createFile(atPath path: String, contents data: Data?, attributes attr: [FileAttributeKey: Any]? = nil) -> Bool { true }
}
