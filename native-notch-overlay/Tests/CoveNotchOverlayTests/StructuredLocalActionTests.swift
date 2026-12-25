import Combine
import XCTest
@testable import CoveNotchOverlay

final class StructuredLocalActionTests: XCTestCase {
  @MainActor
  func testSubmissionSafetyAndRequestIdentity() async {
    var opened: [String] = []
    let conversation = ConversationViewModel(request: { _ in "Conversation" })
    let presentation = fastPresentation(openResolver: { target in
      opened.append(target)
      return .status("Opened")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      localActionPlanner: StubLocalActionPlanner(plan: .actions([
        .init(tool: .openApplication, target: "Safari")
      ])),
      isCoveLocalSelected: { true })
    for input in ["What was the last application I asked you to open?",
                  "Why did you open Terminal?", "Can you explain what Safari does?",
                  "Safari.", "Do something with Spotify.", "Open that application.",
                  "Open and Spotify.", "Open Safari then.", "Open Safari, then.",
                  "Open Safari and then.", "Open Safari and the other browser.",
                  "Open that application and Spotify.",
                  "Do something with Spotify and Terminal.",
                  "Open Spotify, then perform an unsupported operation.",
                  "Calculate 125 multiplied by 8 and summarize a PDF.",
                  "", "open ;", "Open Safari; nonsense", "Open Safari and", "Write a Python program.",
                  "Open Safari and create a presentation."] {
      coordinator.submit(input)
      try? await Task.sleep(nanoseconds: 10_000_000)
      XCTAssertEqual(opened, [], input)
    }
    XCTAssertEqual(conversation.state, .response("Cove doesn't currently support writing programs, summarizing PDFs, or creating presentations. No desktop actions were run."))
    let requestID = UUID()
    coordinator.submit("Open Safari", requestID: requestID)
    try? await Task.sleep(nanoseconds: 15_000_000)
    coordinator.submit("Open Safari", requestID: requestID)
    try? await Task.sleep(nanoseconds: 15_000_000)
    XCTAssertEqual(opened, ["Safari"])
    coordinator.submit("Open Safari")
    try? await Task.sleep(nanoseconds: 15_000_000)
    XCTAssertEqual(opened, ["Safari", "Safari"])
    coordinator.submit("Open Safari, open Finder and calculate 125 multiplied by 8.")
    try? await Task.sleep(nanoseconds: 20_000_000)
    XCTAssertEqual(Array(opened.suffix(2)), ["Safari", "Finder"])
    coordinator.submit("Open YouTube and GitHub")
    try? await Task.sleep(nanoseconds: 20_000_000)
    XCTAssertEqual(Array(opened.suffix(2)), ["Youtube", "Github"])
    coordinator.submit("Open GitHub, then open Terminal")
    try? await Task.sleep(nanoseconds: 20_000_000)
    XCTAssertEqual(Array(opened.suffix(2)), ["Github", "Terminal"])
  }

  @MainActor
  func testMixedSequencePreservesFailureAndDoesNotRepeatDelivery() async {
    var targets: [String] = []
    let presentation = fastPresentation(openResolver: { target in
      targets.append(target)
      return target == "Safari" ? .error("Launch failed") : .status("Opened")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: ConversationViewModel(),
      taskPresentationViewModel: presentation, isCoveLocalSelected: { false })
    let id = UUID()
    coordinator.submit("Open Safari; open Terminal", requestID: id)
    try? await Task.sleep(nanoseconds: 10_000_000)
    XCTAssertEqual(presentation.state, .failure("Launch failed"))
    coordinator.submit("Open Safari; open Terminal", requestID: id)
    try? await Task.sleep(nanoseconds: 130_000_000)
    XCTAssertEqual(targets, ["Safari", "Terminal"])
    XCTAssertEqual(IntentRouter().route("Open Safari and calculate 125 multiplied by 8"),
                   .tasks([.openApp("Safari"), .calculation("calculate 125 * 8")]))
  }

  @MainActor
  func testSecondActionFailureIsNotReportedAsSuccess() async {
    var targets: [String] = []
    let presentation = fastPresentation(openResolver: { target in
      targets.append(target)
      return target == "Terminal" ? .error("Terminal failed") : .status("Safari opened")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: ConversationViewModel(),
      taskPresentationViewModel: presentation, isCoveLocalSelected: { false })
    let id = UUID()
    coordinator.submit("Open Safari and open Terminal", requestID: id)
    coordinator.submit("Open Safari and open Terminal", requestID: id)
    try? await Task.sleep(nanoseconds: 20_000_000)
    XCTAssertEqual(targets, ["Safari", "Terminal"])
    XCTAssertEqual(presentation.state, .failure("Terminal failed"))
  }

  @MainActor
  func testRegisteredTargetsArePreflightedAtomically() async {
    let registry = UniversalOpenResolver(
      applications: ["Safari", "Finder", "Spotify", "Google Chrome"].map {
        (name: $0, url: URL(fileURLWithPath: "/Applications/\($0).app"))
      }, homeDirectory: URL(fileURLWithPath: "/nonexistent"), openURL: { _ in
        XCTFail("Preflight must not open anything")
        return false
      })
    var opened: [String] = []
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { registry.isRegisteredTarget($0, applicationOnly: $1) },
      conversationViewModel: ConversationViewModel(request: { _ in "Conversation" }),
      taskPresentationViewModel: fastPresentation(openResolver: {
        opened.append($0); return .status("Opened")
      }), isCoveLocalSelected: { false })
    for input in ["Open Safari and an unsupported operation.",
                  "Open Safari and write a Python program.",
                  "Open Finder then perform an unsupported operation.",
                  "Open Safari and an unknown application.",
                  "Open Safari, Spotify and an unknown target.",
                  "Open unknown and Safari", "Open Safari and unknown",
                  "Open Safari and", "Open Safari; unknown"] {
      coordinator.submit(input)
      try? await Task.sleep(nanoseconds: 10_000_000)
      XCTAssertEqual(opened, [], input)
    }
    coordinator.submit("Open chrome and Safari and Spotify")
    try? await Task.sleep(nanoseconds: 30_000_000)
    XCTAssertEqual(opened, ["Chrome", "Safari", "Spotify"])
    XCTAssertFalse(registry.isRegisteredTarget("Safar", applicationOnly: true))
    XCTAssertTrue(registry.isRegisteredTarget("chrome", applicationOnly: true))
  }

  func testStructuredSchemaConvertsEverySupportedToolToExistingTaskTypes() throws {
    let requests: [StructuredLocalActionRequest] = [
      .init(tool: .openApplication, target: "Safari"),
      .init(tool: .quitApplication, target: "Spotify"),
      .init(tool: .restartCove),
      .init(tool: .restartMac),
      .init(tool: .shutdownMac),
      .init(tool: .sleepMac),
      .init(tool: .logOutMac),
      .init(tool: .lockMac),
      .init(tool: .createFolder, target: "Projects"),
      .init(tool: .createFile, target: "notes.txt"),
      .init(tool: .renameItem, target: "old.txt", destination: "new.txt"),
      .init(tool: .moveItem, target: "notes.txt", destination: "Documents"),
      .init(tool: .copyItem, target: "notes.txt", destination: "Desktop"),
      .init(tool: .duplicateItem, target: "notes.txt"),
      .init(tool: .deleteItem, target: "notes.txt"),
      .init(tool: .deleteFolder, target: "Projects"),
      .init(tool: .compressItem, target: "Projects"),
      .init(tool: .adjustBrightness, adjustment: .increase),
      .init(tool: .adjustVolume, adjustment: .set, value: 45),
      .init(tool: .setMute, enabled: true),
      .init(tool: .setWiFi, enabled: false),
      .init(tool: .setBluetooth, enabled: true),
      .init(tool: .setDarkMode, enabled: true),
      .init(tool: .setNightShift, enabled: false),
      .init(tool: .setFocus, enabled: true)
    ]

    XCTAssertEqual(
      try StructuredLocalActionConverter().validatedTasks(from: requests),
      [
        .openApp("Safari"),
        .quitApp("Spotify"),
        .restartCove,
        .restartMac,
        .shutdownMac,
        .sleepMac,
        .logOutMac,
        .lockMac,
        .fileOperation(.createFolder("Projects")),
        .fileOperation(.createFile("notes.txt")),
        .fileOperation(.rename(source: "old.txt", destination: "new.txt")),
        .fileOperation(.move(source: "notes.txt", destination: "Documents")),
        .fileOperation(.copy(source: "notes.txt", destination: "Desktop")),
        .fileOperation(.duplicate("notes.txt")),
        .fileOperation(.delete(name: "notes.txt", folderOnly: false)),
        .fileOperation(.delete(name: "Projects", folderOnly: true)),
        .fileOperation(.compress("Projects")),
        .systemControl(.brightness(.increase)),
        .systemControl(.volume(.set(45))),
        .systemControl(.mute(true)),
        .systemControl(.wifi(false)),
        .systemControl(.bluetooth(true)),
        .systemControl(.darkMode(true)),
        .systemControl(.nightShift(false)),
        .systemControl(.focus(true))
      ]
    )
  }

  func testStructuredMultiCommandOrderIsPreserved() throws {
    let tasks = try StructuredLocalActionConverter().validatedTasks(from: [
      .init(tool: .openApplication, target: "Safari"),
      .init(tool: .openApplication, target: "Finder"),
      .init(tool: .openApplication, target: "Terminal")
    ])

    XCTAssertEqual(tasks, [
      .openApp("Safari"),
      .openApp("Finder"),
      .openApp("Terminal")
    ])
  }

  func testSafetyPolicyRejectsUnsafeModelRequestedPath() {
    XCTAssertThrowsError(
      try StructuredLocalActionConverter().validatedTasks(from: [
        .init(tool: .createFolder, target: "../Secrets")
      ])
    ) { error in
      XCTAssertEqual(
        error as? StructuredLocalActionError,
        .rejected("That file or folder request isn't safe to execute.")
      )
    }
  }

  func testDestructiveModelRequestStillRequiresExistingExecutorConfirmation() throws {
    let task = try XCTUnwrap(
      StructuredLocalActionConverter().validatedTasks(from: [
        .init(tool: .deleteItem, target: "notes.txt")
      ]).first
    )

    guard case .requireConfirmation(let request) = ActionSafetyPolicy().evaluate(task) else {
      return XCTFail("Delete should require structured confirmation")
    }
    XCTAssertEqual(request.action, .deleteItem("notes.txt"))
  }

  @MainActor
  func testPlannedActionUsesActualSuccessfulExecutorResult() async {
    let planner = StubLocalActionPlanner(plan: .actions([
      .init(tool: .openApplication, target: "Safari")
    ]))
    var conversationWasCalled = false
    let conversation = ConversationViewModel(request: { _ in
      conversationWasCalled = true
      return "Model-authored Done."
    })
    var openedTargets: [String] = []
    let presentation = fastPresentation(openResolver: { target in
      openedTargets.append(target)
      return .status("Safari opened.")
    })
    var states: [TaskPresentationState] = []
    let cancellable = presentation.$state.sink { states.append($0) }
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )
    var actionPresentationStarted = false
    coordinator.onLocalActionPresentationStarted = {
      actionPresentationStarted = true
    }

    XCTAssertEqual(coordinator.submit("Could you bring up Safari for me?"), .conversation)
    try? await Task.sleep(nanoseconds: 30_000_000)

    XCTAssertEqual(openedTargets, ["Safari"])
    XCTAssertTrue(states.contains(.success("Request accepted; completion not verified.")))
    XCTAssertFalse(conversationWasCalled)
    XCTAssertTrue(actionPresentationStarted)
    withExtendedLifetime(cancellable) {}
  }

  @MainActor
  func testFailedExecutorResultCannotBecomeModelAuthoredSuccess() async {
    let planner = StubLocalActionPlanner(plan: .actions([
      .init(tool: .openApplication, target: "Safari")
    ]))
    var conversationWasCalled = false
    let conversation = ConversationViewModel(request: { _ in
      conversationWasCalled = true
      return "Done."
    })
    let presentation = fastPresentation(openResolver: { _ in
      .error("Safari couldn't be opened.")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )

    coordinator.submit("Could you bring up Safari for me?")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(presentation.state, .failure("Safari couldn't be opened."))
    XCTAssertFalse(conversationWasCalled)
    XCTAssertNotEqual(conversation.state, .response("Done."))
  }

  @MainActor
  func testPlannerSafetyRejectionNeverReachesExecutor() async {
    let planner = StubLocalActionPlanner(plan: .actions([
      .init(tool: .openApplication, target: "Safari\n\u{0000}unsafe")
    ]))
    var executorWasCalled = false
    let presentation = fastPresentation(openResolver: { _ in
      executorWasCalled = true
      return .status("Done")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: ConversationViewModel(request: { _ in "Done" }),
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )

    coordinator.submit("Please open the target")
    try? await Task.sleep(nanoseconds: 5_000_000)

    XCTAssertFalse(executorWasCalled)
    XCTAssertEqual(
      presentation.state,
      .failure("That application or destination isn't safe to open.")
    )
  }

  @MainActor
  func testConversationalPlanContinuesThroughConversationPipeline() async {
    let planner = StubLocalActionPlanner(plan: .conversation)
    var requestedInputs: [String] = []
    let conversation = ConversationViewModel(
      request: { input in
        requestedInputs.append(input)
        return "The speed of light is 299,792,458 m/s."
      },
      minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 100_000_000 }
    )
    let presentation = fastPresentation(openResolver: { _ in .status("Unexpected") })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )

    coordinator.submit("What is the speed of light?")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(requestedInputs, ["What is the speed of light?"])
    XCTAssertEqual(
      conversation.state,
      .response("The speed of light is 299,792,458 m/s.")
    )
    XCTAssertEqual(presentation.state, .idle)
  }

  @MainActor
  func testUnavailableLocalPlannerPreservesHonestAvailabilityFailure() async {
    var conversationWasCalled = false
    let conversation = ConversationViewModel(
      request: { _ in
        conversationWasCalled = true
        return "This must not be used."
      },
      failureDisplayDurationNanoseconds: 100_000_000
    )
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: fastPresentation(openResolver: { _ in .status("Unexpected") }),
      localActionPlanner: FailingLocalActionPlanner(),
      isCoveLocalSelected: { true }
    )

    coordinator.submit("Hi")
    try? await Task.sleep(nanoseconds: 5_000_000)

    XCTAssertFalse(conversationWasCalled)
    XCTAssertEqual(
      conversation.state,
      .failure("Turn on Apple Intelligence in System Settings to use Cove Local.")
    )
  }

  @MainActor
  func testNonLocalProviderDoesNotInvokeLocalPlanner() async {
    let planner = StubLocalActionPlanner(plan: .actions([
      .init(tool: .openApplication, target: "Safari")
    ]))
    let conversation = ConversationViewModel(
      request: { _ in "Claude response." },
      minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 100_000_000 }
    )
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: conversation,
      taskPresentationViewModel: fastPresentation(openResolver: { _ in .status("Unexpected") }),
      localActionPlanner: planner,
      isCoveLocalSelected: { false }
    )

    coordinator.submit("Explain recursion.")
    try? await Task.sleep(nanoseconds: 5_000_000)

    let plannedInputs = await planner.recordedInputs()
    XCTAssertEqual(plannedInputs, [])
    XCTAssertEqual(conversation.state, .response("Claude response."))
  }

  @MainActor
  func testExistingCommandFastPathBypassesPlannerAndStillExecutes() async {
    let planner = StubLocalActionPlanner(plan: .conversation)
    var openedTargets: [String] = []
    let presentation = fastPresentation(openResolver: { target in
      openedTargets.append(target)
      return .status("\(target) Opened")
    })
    let coordinator = PromptSubmissionCoordinator(
      validateTarget: { target, _ in
        ["safari", "finder", "terminal", "spotify", "youtube", "github"].contains(target.lowercased())
      },
      conversationViewModel: ConversationViewModel(),
      taskPresentationViewModel: presentation,
      localActionPlanner: planner,
      isCoveLocalSelected: { true }
    )

    XCTAssertEqual(coordinator.submit("Open Safari"), .task(.openApp("Safari")))
    try? await Task.sleep(nanoseconds: 15_000_000)

    XCTAssertEqual(openedTargets, ["Safari"])
    let plannedInputs = await planner.recordedInputs()
    XCTAssertEqual(plannedInputs, [])
  }

  @MainActor
  private func fastPresentation(
    openResolver: @escaping (String) -> TaskResult
  ) -> TaskPresentationViewModel {
    TaskPresentationViewModel(
      executor: TaskExecutor(log: { _ in }, openResolver: openResolver),
      thinkingDisplayDurationNanoseconds: 1_000_000,
      minimumExecutionDurationNanoseconds: 1_000_000,
      resultDisplayDurationNanoseconds: 100_000_000
    )
  }
}

private actor StubLocalActionPlanner: LocalActionPlanning {
  private let result: LocalActionPlan
  private var inputs: [String] = []

  init(plan: LocalActionPlan) {
    result = plan
  }

  func plan(input: String) -> LocalActionPlan {
    inputs.append(input)
    return result
  }

  func recordedInputs() -> [String] {
    inputs
  }
}

private struct FailingLocalActionPlanner: LocalActionPlanning {
  func plan(input: String) async throws -> LocalActionPlan {
    throw AIServiceError.provider(
      provider: .coveLocal,
      kind: .unavailable,
      message: "Turn on Apple Intelligence in System Settings to use Cove Local."
    )
  }
}
