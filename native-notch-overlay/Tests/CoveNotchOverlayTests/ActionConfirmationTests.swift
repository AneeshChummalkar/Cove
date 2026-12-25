import XCTest
@testable import CoveNotchOverlay

final class ActionConfirmationTests: XCTestCase {
  @MainActor
  func testRestartMacCancelNeverInvokesExecutor() {
    var invocations = 0
    let presentation = makePresentation(macLifecycleResolver: { _ in
      invocations += 1
      return .status("Unexpected")
    })

    presentation.present(.restartMac)
    guard case .confirmation(let request) = presentation.state else {
      return XCTFail("Restart Mac should require confirmation")
    }
    XCTAssertEqual(request.action, .restartMac)
    XCTAssertEqual(request.title, "Restart Mac?")

    presentation.cancelConfirmation()

    XCTAssertEqual(presentation.state, .idle)
    XCTAssertEqual(invocations, 0)
  }

  @MainActor
  func testShutdownMacCancelNeverInvokesExecutorAndPreservesSummary() {
    var invocations = 0
    let presentation = makePresentation(macLifecycleResolver: { _ in
      invocations += 1
      return .status("Unexpected")
    })

    presentation.present(.shutdownMac)
    guard case .confirmation(let request) = presentation.state else {
      return XCTFail("Shutdown Mac should require confirmation")
    }
    XCTAssertEqual(request.title, "Shut down Mac?")
    XCTAssertEqual(request.summary, "Open applications will be asked to quit.")
    XCTAssertEqual(request.primaryActionLabel, "Shut Down")

    presentation.cancelConfirmation()

    XCTAssertEqual(presentation.state, .idle)
    XCTAssertEqual(invocations, 0)
  }

  @MainActor
  func testRestartMacConfirmInvokesExecutorExactlyOnce() async {
    var actions: [MacLifecycleAction] = []
    let presentation = makePresentation(macLifecycleResolver: { action in
      actions.append(action)
      return .status("Restart request accepted by macOS.")
    })

    presentation.present(.restartMac)
    presentation.confirmPendingAction()
    presentation.confirmPendingAction()
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(actions, [.restart])
    XCTAssertEqual(
      presentation.state,
      .success("Request accepted; completion not verified.")
    )
  }

  @MainActor
  func testShutdownQuitCoveAndDeleteUseStructuredConfirmation() {
    let presentation = makePresentation(macLifecycleResolver: { _ in
      .status("Unexpected")
    })

    presentation.present(.shutdownMac)
    XCTAssertEqual(confirmationRequest(from: presentation.state)?.action, .shutdownMac)

    presentation.present(.quitApp("Cove"))
    XCTAssertEqual(
      confirmationRequest(from: presentation.state)?.action,
      .quitApplication("Cove")
    )

    presentation.present(.fileOperation(.delete(name: "notes.txt", folderOnly: false)))
    XCTAssertEqual(
      confirmationRequest(from: presentation.state)?.action,
      .deleteItem("notes.txt")
    )
  }

  @MainActor
  func testHarmlessActionsDoNotShowConfirmation() {
    let presentation = makePresentation(macLifecycleResolver: { _ in
      .status("Unexpected")
    })

    presentation.present(.openApp("Safari"))
    XCTAssertEqual(presentation.state, .thinking)

    presentation.present(.systemControl(.brightness(.increase)))
    XCTAssertEqual(presentation.state, .thinking)
  }

  @MainActor
  func testExecutorFailureIsPresentedWithoutFalseSuccess() async {
    let presentation = makePresentation(macLifecycleResolver: { _ in
      .error("Couldn't restart the Mac.")
    })

    presentation.present(.restartMac)
    presentation.confirmPendingAction()
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(presentation.state, .failure("Couldn't restart the Mac."))
  }

  func testUnconfirmedSystemActionIsRejectedBeforeNativeExecutor() async {
    var invocations = 0
    let executor = TaskExecutor(
      log: { _ in },
      macLifecycleResolver: { _ in
        invocations += 1
        return .status("Unexpected")
      }
    )

    let result = await executor.execute(.restartMac)

    XCTAssertEqual(
      result,
      .error("Confirmation is required before this action can run.")
    )
    XCTAssertEqual(invocations, 0)
  }

  @MainActor
  func testConfirmationTimesOutWithoutExecution() async {
    var invocations = 0
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        macLifecycleResolver: { _ in
          invocations += 1
          return .status("Unexpected")
        }
      ),
      confirmationTimeoutNanoseconds: 2_000_000
    )

    presentation.present(.restartMac)
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(presentation.state, .idle)
    XCTAssertEqual(invocations, 0)
  }

  @MainActor
  func testRestartClarificationResolvesFollowUpWithoutGuessing() {
    let presentation = makePresentation(macLifecycleResolver: { _ in
      .status("Restart request accepted by macOS.")
    })
    let coordinator = PromptSubmissionCoordinator(
      conversationViewModel: ConversationViewModel(),
      taskPresentationViewModel: presentation
    )

    XCTAssertEqual(
      coordinator.submit("Restart"),
      .task(.clarification(.restartTarget))
    )
    XCTAssertEqual(coordinator.submit("Mac"), .task(.restartMac))
    XCTAssertEqual(confirmationRequest(from: presentation.state)?.action, .restartMac)
  }

  @MainActor
  func testRestartCoveConfirmUsesDedicatedRelaunchExecutor() async {
    var actions: [CoveLifecycleAction] = []
    let presentation = TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        quitResolver: { _ in .error("Generic quit must not run") },
        coveLifecycleResolver: { action in
          actions.append(action)
          return .status("Cove restarted.")
        }
      ),
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 100_000_000
    )

    presentation.present(.restartCove)
    presentation.confirmPendingAction()
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(actions, [.restart])
    XCTAssertEqual(presentation.state, .success("Request accepted; completion not verified."))
  }

  func testCoveRelaunchTargetSelectsContainingApplicationBundle() {
    let target = CoveRelaunchTargetResolver(
      bundleURL: URL(fileURLWithPath: "/Applications/Cove.app/Contents/Resources"),
      executableURL: URL(fileURLWithPath: "/Applications/Cove.app/Contents/MacOS/Cove"),
      arguments: ["--test"]
    ).resolve()

    guard case .application(let applicationURL) = target else {
      return XCTFail("Expected an application relaunch target")
    }
    XCTAssertEqual(applicationURL.path, "/Applications/Cove.app")
  }

  func testCoveRelaunchTargetFallsBackToExecutableForDevelopmentBuild() {
    let executable = URL(fileURLWithPath: "/tmp/CovePackageBuild/Cove")
    let target = CoveRelaunchTargetResolver(
      bundleURL: URL(fileURLWithPath: "/tmp/CovePackageBuild"),
      executableURL: executable,
      arguments: ["--developer-mode"]
    ).resolve()

    XCTAssertEqual(target, .executable(executable, arguments: ["--developer-mode"]))
  }

  @MainActor
  func testCoveRestartLaunchesAndVerifiesBeforeRequestingTerminationExactlyOnce() async {
    let target = CoveRelaunchTarget.executable(
      URL(fileURLWithPath: "/tmp/CovePackageBuild/Cove"),
      arguments: []
    )
    var events: [String] = []
    var launchTargets: [CoveRelaunchTarget] = []
    let executor = NativeCoveLifecycleExecutor(dependencies: .init(
      target: { target },
      currentProcessIdentifier: { 42 },
      launchAndVerifyReplacement: { launchedTarget, currentPID in
        launchTargets.append(launchedTarget)
        events.append("verified:\(currentPID)")
        return true
      },
      terminateCurrentProcess: { events.append("terminate") }
    ))

    let result = await executor.execute(.restart)

    XCTAssertEqual(result, .status("Cove restarted."))
    XCTAssertEqual(launchTargets, [target])
    XCTAssertEqual(events, ["verified:42", "terminate"])
  }

  @MainActor
  func testCoveRestartLaunchFailureNeverTerminatesCurrentProcess() async {
    var launchCount = 0
    var terminationCount = 0
    let executor = NativeCoveLifecycleExecutor(dependencies: .init(
      target: {
        .executable(URL(fileURLWithPath: "/tmp/CovePackageBuild/Cove"), arguments: [])
      },
      currentProcessIdentifier: { 42 },
      launchAndVerifyReplacement: { _, _ in
        launchCount += 1
        return false
      },
      terminateCurrentProcess: { terminationCount += 1 }
    ))

    let result = await executor.execute(.restart)

    XCTAssertEqual(result, .error("Cove couldn’t relaunch."))
    XCTAssertEqual(launchCount, 1)
    XCTAssertEqual(terminationCount, 0)
  }

  @MainActor
  private func makePresentation(
    macLifecycleResolver: @escaping (MacLifecycleAction) async -> TaskResult
  ) -> TaskPresentationViewModel {
    TaskPresentationViewModel(
      executor: TaskExecutor(
        log: { _ in },
        openResolver: { .status("\($0) Opened") },
        systemControlResolver: { _ in .status("Brightness increased.") },
        coveLifecycleResolver: { _ in .status("Cove is quitting.") },
        macLifecycleResolver: macLifecycleResolver
      ),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 100_000_000,
      confirmationTimeoutNanoseconds: 100_000_000
    )
  }

  private func confirmationRequest(
    from state: TaskPresentationState
  ) -> ConfirmationRequest? {
    guard case .confirmation(let request) = state else { return nil }
    return request
  }
}
