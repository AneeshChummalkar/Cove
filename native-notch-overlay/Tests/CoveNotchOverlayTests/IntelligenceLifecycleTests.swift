import Combine
import XCTest
@testable import CoveNotchOverlay

@MainActor
final class IntelligenceLifecycleTests: XCTestCase {
  private func temporaryDesktop() throws -> URL {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
    try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: home) }
    return desktop
  }

  private func resolver(_ desktop: URL, open: @escaping (URL) -> Bool = { _ in true }) -> UniversalOpenResolver {
    UniversalOpenResolver(applications: [], homeDirectory: desktop.deletingLastPathComponent(), openURL: open)
  }

  func testInvalidSecondStepExecutesNothing() throws {
    let desktop = try temporaryDesktop()
    var calls = 0
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: { _ in
      calls += 1; return .status("Unexpected")
    })
    let first = ActionStep(task: .fileOperation(.createFolder("COVE")), expectedOutcome: .folderExists("COVE"))
    let invalid = ActionStep(task: .openApp("Other"), dependencies: [first.id],
                             expectedOutcome: .openRequestAccepted("Other"))
    XCTAssertThrowsError(try execution.start(.init(id: UUID(), semantics: .dependentWorkflow, steps: [first, invalid])))
    XCTAssertNil(execution.nextStep())
    XCTAssertEqual(calls, 0)
    XCTAssertFalse(FileManager.default.fileExists(atPath: desktop.appendingPathComponent("COVE").path))
  }

  func testCreationVerifiedBeforeExactFolderOpen() async throws {
    let desktop = try temporaryDesktop()
    let folder = desktop.appendingPathComponent("COVE", isDirectory: true)
    var opened: [URL] = []
    let openResolver = resolver(desktop) { url in opened.append(url); return true }
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: {
      XCTAssertTrue(ActionResultVerifier.isFolder($0))
      return openResolver.openValidatedFolder($0)
    })
    let fileExecutor = FileOperationExecutor(resolver: resolver(desktop))
    let plan = ActionPlan.createAndOpenFolder("COVE")
    XCTAssertTrue(try execution.start(plan))
    let create = try XCTUnwrap(execution.nextStep())
    let created = await execution.execute(create) { fileExecutor.execute(.createFolder("COVE")) }
    XCTAssertEqual(created, .status("COVE Created"))
    XCTAssertEqual(execution.outcomes.first?.verification, .verified(folder))
    let open = try XCTUnwrap(execution.nextStep())
    let result = await execution.execute(open) { XCTFail("Must use exact URL"); return .error("Unexpected") }
    XCTAssertEqual(result, .status("macOS accepted the request to open COVE."))
    XCTAssertEqual(opened, [folder])
    XCTAssertEqual(execution.outcomes.last?.verification, .requestAccepted)
    XCTAssertNil(execution.nextStep())
  }

  func testFailedCreationPreventsOpening() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: { _ in
      XCTFail("Must not open"); return .status("Unexpected")
    })
    try execution.start(.createAndOpenFolder("COVE"))
    let step = try XCTUnwrap(execution.nextStep())
    let result = await execution.execute(step) { .error("Permission denied") }
    XCTAssertEqual(result, .error("Permission denied"))
    XCTAssertNil(execution.nextStep())
    XCTAssertEqual(execution.outcomes.count, 2)
    guard case .skipped = execution.outcomes[1].verification else { return XCTFail("Dependent step must be skipped") }
  }

  func testFailedVerificationPreventsOpening() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: { _ in
      XCTFail("Must not open"); return .status("Unexpected")
    })
    try execution.start(.createAndOpenFolder("COVE"))
    let step = try XCTUnwrap(execution.nextStep())
    let result = await execution.execute(step) { .status("Claimed creation without filesystem evidence") }
    XCTAssertEqual(result, .error("Cove couldn’t verify the created folder."))
    XCTAssertNil(execution.nextStep())
  }

  func testUnverifiablePrerequisitePreventsOpening() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop))
    try execution.start(.createAndOpenFolder("COVE"))
    let step = try XCTUnwrap(execution.nextStep())
    _ = await execution.execute(step) { .conversation("Please clarify") }
    XCTAssertEqual(execution.outcomes.first?.verification, .unverifiable)
    XCTAssertNil(execution.nextStep())
  }

  func testDuplicatePlanDeliveryDoesNotExecuteTwice() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop))
    let plan = ActionPlan.independent([.calculation("1+1")])
    try execution.start(plan)
    let step = try XCTUnwrap(execution.nextStep())
    var calls = 0
    _ = await execution.execute(step) { calls += 1; return .status("2") }
    XCTAssertFalse(try execution.start(plan))
    XCTAssertNil(execution.nextStep())
    XCTAssertEqual(calls, 1)
  }

  func testCancellationPreventsUndispatchedSteps() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop))
    try execution.start(.createAndOpenFolder("COVE"))
    let first = try XCTUnwrap(execution.nextStep())
    _ = await execution.execute(first) {
      try! FileManager.default.createDirectory(at: desktop.appendingPathComponent("COVE"), withIntermediateDirectories: false)
      return .status("Created")
    }
    execution.cancel()
    XCTAssertNil(execution.nextStep())
    XCTAssertEqual(execution.outcomes.last?.verification, .cancelled)
  }

  func testStaleAsyncResultCannotModifyNewPlan() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop))
    try execution.start(.independent([.calculation("1+1")]))
    let first = try XCTUnwrap(execution.nextStep())
    var pending: CheckedContinuation<TaskResult, Never>?
    let old = Task { await execution.execute(first) {
      await withCheckedContinuation { pending = $0 }
    } }
    while pending == nil { await Task.yield() }
    let newer = ActionPlan.independent([.calculation("2+2")])
    try execution.start(newer)
    let next = try XCTUnwrap(execution.nextStep())
    _ = await execution.execute(next) { .status("4") }
    pending?.resume(returning: .error("Stale failure"))
    let stale = await old.value
    XCTAssertNil(stale)
    XCTAssertEqual(execution.outcomes.map(\.stepID), [next.id])
    XCTAssertEqual(execution.outcomes.first?.result, .status("4"))
  }

  func testIndependentSequenceContinuesAfterFailure() async throws {
    let execution = PlanExecutionCoordinator()
    try execution.start(.independent([.openApp("Safari"), .openApp("Terminal")]))
    let first = try XCTUnwrap(execution.nextStep())
    _ = await execution.execute(first) { .error("Launch failed") }
    let second = try XCTUnwrap(execution.nextStep())
    XCTAssertEqual(second.task, .openApp("Terminal"))
    _ = await execution.execute(second) { .status("Accepted") }
    XCTAssertEqual(execution.outcomes.count, 2)
  }

  func testRechecksFolderBeforeOpening() async throws {
    let desktop = try temporaryDesktop()
    let execution = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: { _ in
      XCTFail("Removed folder must not open"); return .status("Unexpected")
    })
    try execution.start(.createAndOpenFolder("COVE"))
    let first = try XCTUnwrap(execution.nextStep())
    let folder = desktop.appendingPathComponent("COVE")
    _ = await execution.execute(first) {
      try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
      return .status("Created")
    }
    try FileManager.default.removeItem(at: folder)
    let second = try XCTUnwrap(execution.nextStep())
    let result = await execution.execute(second) { XCTFail("Must not dispatch"); return .status("Unexpected") }
    XCTAssertEqual(result, .error("The verified folder is no longer available. No open request was sent."))
  }

  func testValidationRejectsExistingDestinationUnsafeNamesAndDependencies() throws {
    let desktop = try temporaryDesktop()
    let validator = PlanValidator(desktop: desktop)
    for name in ["../COVE", ".", "..", "bad/name", "bad\nname", " COVE", "bad:name"] {
      XCTAssertThrowsError(try validator.validate(.createAndOpenFolder(name)), name)
    }
    try FileManager.default.createDirectory(at: desktop.appendingPathComponent("COVE"), withIntermediateDirectories: false)
    XCTAssertThrowsError(try validator.validate(.createAndOpenFolder("COVE")))
    let step = ActionStep(task: .openApp("Safari"), dependencies: [UUID()])
    XCTAssertThrowsError(try validator.validate(.init(id: UUID(), semantics: .dependentWorkflow, steps: [step])))
    let repeated = ActionStep(task: .openApp("Safari"))
    XCTAssertThrowsError(try validator.validate(.init(id: UUID(), semantics: .independentSequence, steps: [repeated, repeated])))
  }

  func testScopedRoutingDoesNotBroadenCompoundPermissions() {
    let router = IntentRouter()
    XCTAssertEqual(router.folderWorkflowName(in: "Create a folder named COVE on my Desktop, then open it."), "COVE")
    for prompt in ["Create a folder named COVE on my Desktop, then open it; quit Safari",
                   "Explain Create a folder named COVE on my Desktop, then open it.",
                   "Create a folder named ../COVE on my Desktop, then open it."] {
      XCTAssertNil(router.folderWorkflowName(in: prompt))
    }
    XCTAssertFalse(router.permitsActionPlanning("Open Safari then open it"))
  }

  func testSubmissionWorkflowDuplicateDeliveryAndPresentation() async throws {
    let desktop = try temporaryDesktop()
    var opens = 0
    let resolver = resolver(desktop) { _ in opens += 1; return true }
    let lifecycle = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: resolver.openValidatedFolder)
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, fileOperationExecutor: FileOperationExecutor(resolver: resolver)),
      planExecution: lifecycle, thinkingDisplayDurationNanoseconds: 0,
      minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0)
    let submission = PromptSubmissionCoordinator(
      conversationViewModel: ConversationViewModel(request: { _ in XCTFail("No model needed"); return "Unexpected" }),
      taskPresentationViewModel: presentation, isCoveLocalSelected: { false })
    let id = UUID()
    var finishes = 0
    presentation.onPresentationFinished = { finishes += 1 }
    submission.submit("Create a folder named COVE on my Desktop, then open it.", requestID: id)
    submission.submit("Create a folder named COVE on my Desktop, then open it.", requestID: id)
    for _ in 0..<100 where finishes == 0 { await Task.yield() }
    XCTAssertEqual(opens, 1)
    XCTAssertEqual(finishes, 1)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertEqual(presentation.stepOutcomes.count, 2)
    XCTAssertEqual(presentation.stepOutcomes.last?.verification, .requestAccepted)
  }

  func testPresenterCancellationDuringThinkingPreventsDispatch() async throws {
    var calls = 0
    let presentation = TaskPresentationViewModel(executor: TaskExecutor(log: { _ in }, openResolver: { _ in
      calls += 1; return .status("Unexpected")
    }), thinkingDisplayDurationNanoseconds: 1_000_000_000)
    presentation.present([.openApp("Safari"), .openApp("Terminal")])
    presentation.cancelExecution()
    await Task.yield()
    XCTAssertEqual(calls, 0)
    XCTAssertEqual(presentation.state, .idle)
    XCTAssertEqual(presentation.stepOutcomes.map(\.verification), [.cancelled, .cancelled])
  }

  func testInvalidWorkflowPresentedRunsZeroExecutors() async throws {
    let desktop = try temporaryDesktop()
    var calls = 0
    let lifecycle = PlanExecutionCoordinator(validator: PlanValidator(desktop: desktop), openFolder: { _ in
      calls += 1; return .status("Unexpected")
    })
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { _ in calls += 1; return .status("Unexpected") }),
      planExecution: lifecycle, thinkingDisplayDurationNanoseconds: 0,
      minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 1_000_000_000)
    let first = ActionStep(task: .fileOperation(.createFolder("COVE")), expectedOutcome: .folderExists("COVE"))
    let second = ActionStep(task: .openApp("Wrong"), dependencies: [first.id],
                            expectedOutcome: .openRequestAccepted("Wrong"))
    presentation.present(ActionPlan(id: UUID(), semantics: .dependentWorkflow, steps: [first, second]))
    await Task.yield()
    guard case .failure = presentation.state else { return XCTFail("Must reject entire plan") }
    XCTAssertEqual(calls, 0)
    XCTAssertFalse(ActionResultVerifier.isFolder(desktop.appendingPathComponent("COVE")))
    presentation.cancelExecution()
  }

  func testStalePresenterCompletionCannotChangeNewStateOrCallback() async throws {
    let provider = SuspendedLifecycleProvider()
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: { _ in .error("New request failure") },
                             liveInformationProvider: provider),
      thinkingDisplayDurationNanoseconds: 0, minimumExecutionDurationNanoseconds: 0,
      resultDisplayDurationNanoseconds: 1_000_000_000)
    var callbacks = 0
    presentation.onPresentationFinished = { callbacks += 1 }
    presentation.present(.liveInformation(.sportsScore))
    while !(await provider.isWaiting()) { await Task.yield() }
    presentation.present(.openApp("Safari"))
    for _ in 0..<100 {
      if case .failure = presentation.state { break }
      await Task.yield()
    }
    XCTAssertEqual(presentation.state, .failure("New request failure"))
    await provider.complete()
    for _ in 0..<20 { await Task.yield() }
    XCTAssertEqual(presentation.state, .failure("New request failure"))
    XCTAssertEqual(callbacks, 0)
    XCTAssertEqual(presentation.stepOutcomes.count, 1)
    XCTAssertEqual(presentation.stepOutcomes.first?.result, .error("New request failure"))
    presentation.cancelExecution()
  }

  func testTargetValidationRejectsInvalidSecondTargetWithoutSideEffects() {
    var targets: [String] = []
    XCTAssertThrowsError(try PlanValidator().validateRegisteredTargets(
      [.openApp("Safari"), .openApp("Unknown")], using: { target, _ in
        targets.append(target)
        return target == "Safari"
      }))
    XCTAssertEqual(targets, ["Safari", "Unknown"])
  }

  func testSymlinkIsNotFolderVerificationEvidence() throws {
    let desktop = try temporaryDesktop()
    let target = desktop.appendingPathComponent("Real")
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
    let link = desktop.appendingPathComponent("COVE")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
    XCTAssertFalse(ActionResultVerifier.isFolder(link))
    XCTAssertThrowsError(try PlanValidator(desktop: desktop).validate(.createAndOpenFolder("COVE")))
  }

  func testStructuredLocalActionsAdaptWithoutInventingDependencies() throws {
    let plan = try StructuredLocalActionConverter().actionPlan(from: [
      .init(tool: .openApplication, target: "Safari"), .init(tool: .openApplication, target: "Terminal")
    ])
    XCTAssertEqual(plan.semantics, .independentSequence)
    XCTAssertTrue(plan.steps.allSatisfy { $0.dependencies.isEmpty })
    XCTAssertEqual(plan.steps.map(\.task), [.openApp("Safari"), .openApp("Terminal")])
  }
}

private actor SuspendedLifecycleProvider: LiveInformationProviding {
  private var pending: CheckedContinuation<Result<LiveInformationResult, LiveInformationProviderError>, Never>?

  func isWaiting() -> Bool { pending != nil }

  func complete() {
    pending?.resume(returning: .success(.init(responseText: "Stale success", sources: [], timestamp: nil)))
    pending = nil
  }

  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    await withCheckedContinuation { pending = $0 }
  }
}
