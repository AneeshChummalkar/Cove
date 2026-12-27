import Foundation

@MainActor
final class TaskPresentationViewModel: ObservableObject {
  @Published private(set) var state: TaskPresentationState = .idle {
    didSet { publishReplyIfNeeded() }
  }
  @Published private(set) var activityKind: TaskActivityKind?

  var onPresentationFinished: (() -> Void)?
  var onReplyEvent: ((ReplyEvent) -> Void)?
  private var replyOwnerID = UUID()

  private let executor: TaskExecutor
  private let safetyPolicy: ActionSafetyPolicy
  private let confirmationController: ActionConfirmationController
  private let thinkingDisplayDurationNanoseconds: UInt64
  private let minimumExecutionDurationNanoseconds: UInt64
  private let resultDisplayDurationNanoseconds: UInt64
  private let informationalResultDisplayDurationNanoseconds: UInt64
  private let confirmationTimeoutNanoseconds: UInt64
  private var presentationTask: Task<Void, Never>?
  private let planExecution: PlanExecutionCoordinator
  private var currentStep: ActionStep?

  var executionOutcomes: [ExecutionOutcome] { planExecution.executionOutcomes }
  var outcomeSummary: PlanOutcomeSummary { planExecution.summary }
  var stepOutcomes: [ActionStepOutcome] { planExecution.outcomes }

  init(
    executor: TaskExecutor = TaskExecutor(),
    safetyPolicy: ActionSafetyPolicy = ActionSafetyPolicy(),
    confirmationController: ActionConfirmationController? = nil,
    planExecution: PlanExecutionCoordinator? = nil,
    thinkingDisplayDurationNanoseconds: UInt64 = 650_000_000,
    minimumExecutionDurationNanoseconds: UInt64 = 750_000_000,
    resultDisplayDurationNanoseconds: UInt64 = 1_350_000_000,
    informationalResultDisplayDurationNanoseconds: UInt64 = 5_000_000_000,
    confirmationTimeoutNanoseconds: UInt64 = 15_000_000_000
  ) {
    self.planExecution = planExecution ?? PlanExecutionCoordinator()
    self.executor = executor
    self.safetyPolicy = safetyPolicy
    self.confirmationController = confirmationController ?? ActionConfirmationController()
    self.thinkingDisplayDurationNanoseconds = thinkingDisplayDurationNanoseconds
    self.minimumExecutionDurationNanoseconds = minimumExecutionDurationNanoseconds
    self.resultDisplayDurationNanoseconds = resultDisplayDurationNanoseconds
    self.informationalResultDisplayDurationNanoseconds = informationalResultDisplayDurationNanoseconds
    self.confirmationTimeoutNanoseconds = confirmationTimeoutNanoseconds
  }

  deinit {
    presentationTask?.cancel()
  }

  func present(_ task: TaskType) {
    present([task])
  }

  func present(_ tasks: [TaskType]) {
    guard !tasks.isEmpty else { return }

    present(.independent(tasks))
  }

  func present(_ plan: ActionPlan) {
    do {
      guard try planExecution.start(plan) else { return }
    } catch {
      presentSafetyRejection(error.localizedDescription)
      return
    }
    presentationTask?.cancel()
    _ = confirmationController.cancel()
    currentStep = nil
    replyOwnerID = plan.id
    onReplyEvent?(.begin(replyOwnerID))
    presentNextTask()
  }

  /// Cancels only work that has not already been dispatched to macOS.
  func cancelExecution() {
    onReplyEvent?(.cancel(replyOwnerID))
    presentationTask?.cancel()
    _ = confirmationController.cancel()
    planExecution.cancel()
    currentStep = nil
    state = .idle
    activityKind = nil
    presentationTask = nil
  }

  func confirmPendingAction() {
    guard case .confirmation = state,
          let approvedAction = confirmationController.approve() else {
      return
    }

    presentationTask?.cancel()
    execute(approvedAction)
  }

  func cancelConfirmation() {
    guard confirmationController.cancel() else { return }
    presentationTask?.cancel()
    planExecution.cancel()
    currentStep = nil
    finishPresentation()
  }

  func presentSafetyRejection(_ message: String) {
    replyOwnerID = UUID()
    onReplyEvent?(.begin(replyOwnerID))
    presentationTask?.cancel()
    _ = confirmationController.cancel()
    planExecution.cancel()
    currentStep = nil
    activityKind = .systemAction
    state = .failure(message)
    let resultDuration = resultDisplayDurationNanoseconds
    presentationTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: resultDuration)
      guard let self, !Task.isCancelled else { return }
      finishPresentation()
    }
  }

  private func presentNextTask() {
    guard let step = planExecution.nextStep() else {
      if let skipped = planExecution.outcomes.last, case .skipped = skipped.verification {
        state = OutcomePresentation.state(for: skipped, summary: planExecution.summary)
        let duration = resultDisplayDurationNanoseconds
        presentationTask = Task { @MainActor [weak self] in
          try? await Task.sleep(nanoseconds: duration)
          guard let self, !Task.isCancelled else { return }
          finishPresentation()
        }
        return
      }
      finishPresentation()
      return
    }
    currentStep = step
    let task = step.task
    activityKind = Self.activityKind(for: task)

    switch safetyPolicy.evaluate(task) {
    case .deny(let message):
      presentSafetyRejection(message)
    case .requireConfirmation(let request):
      guard confirmationController.requestConfirmation(for: task, request: request) else {
        presentSafetyRejection("Cove couldn’t verify this confirmation request.")
        return
      }
      state = .confirmation(request)
      let timeout = confirmationTimeoutNanoseconds
      presentationTask = Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: timeout)
        guard let self, !Task.isCancelled else { return }
        _ = confirmationController.cancel()
        planExecution.cancel()
        currentStep = nil
        finishPresentation()
      }
    case .allow:
      state = .thinking
      let thinkingDuration = thinkingDisplayDurationNanoseconds
      presentationTask = Task { @MainActor [weak self] in
        try? await Task.sleep(nanoseconds: thinkingDuration)
        guard let self, !Task.isCancelled else { return }
        await execute(task)
      }
    }
  }

  private func execute(_ task: TaskType) async {
    await executeTask(task) {
      await self.executor.executeReport(task)
    }
  }

  private func execute(_ approvedAction: ApprovedAction) {
    let task = approvedAction.task
    state = .executing(Self.executingMessage(for: task))
    presentationTask = Task { @MainActor [weak self] in
      guard let self else { return }
      await executeTask(task) {
        await self.executor.executeReport(approvedAction)
      }
    }
  }

  private func executeTask(
    _ task: TaskType,
    operation: () async -> ActionExecutionReport
  ) async {
    state = .executing(Self.executingMessage(for: task))
    await Task.yield()
    guard !Task.isCancelled else { return }

    let executionStartedAt = DispatchTime.now().uptimeNanoseconds
    guard let step = currentStep,
          let _ = await planExecution.executeReport(step, operation: operation) else { return }
    let executionElapsed = DispatchTime.now().uptimeNanoseconds - executionStartedAt
    if executionElapsed < minimumExecutionDurationNanoseconds {
      try? await Task.sleep(
        nanoseconds: minimumExecutionDurationNanoseconds - executionElapsed
      )
    }
    guard !Task.isCancelled else { return }

    let resultState = planExecution.outcomes.last.map { OutcomePresentation.state(for: $0, summary: planExecution.summary) }
      ?? .failure("Cove could not establish the execution outcome.")
    state = resultState

    let resultDuration = task.isInformational
      ? informationalResultDisplayDurationNanoseconds
      : resultDisplayDurationNanoseconds
    if case .failure = resultState {
      try? await Task.sleep(nanoseconds: resultDuration)
      guard !Task.isCancelled else { return }
    } else if task.holdsResultForReading {
      try? await Task.sleep(nanoseconds: resultDuration)
      guard !Task.isCancelled else { return }
    }

    presentationTask = nil
    presentNextTask()
  }

  private func finishPresentation() {
    state = .idle
    activityKind = nil
    presentationTask = nil
    onPresentationFinished?()
  }

  private func publishReplyIfNeeded() {
    let message: String
    let failure: Bool
    switch state {
    case .success(let text): message = text; failure = false
    case .failure(let text): message = text; failure = true
    default: return // Progress and permission/confirmation controls stay in the notch.
    }
    onReplyEvent?(.update(owner: replyOwnerID,
      entry: ReplyEntry(id: planExecution.outcomes.last?.stepID ?? currentStep?.id ?? replyOwnerID, text: message,
                        isFailure: failure, isComplete: true)))
  }

  private static func activityKind(for task: TaskType) -> TaskActivityKind {
    switch task {
    case .calculation, .liveInformation:
      return .search
    case .openApp(let name):
      return name.lowercased().hasPrefix("search ") ? .search : .systemAction
    case .quitApp, .restartCove, .restartMac, .shutdownMac, .sleepMac,
         .logOutMac, .lockMac, .clarification, .fileOperation,
         .confirmFileOperation, .systemControl:
      return .systemAction
    }
  }

  private static func executingMessage(for task: TaskType) -> String {
    switch task {
    case .calculation:
      return "Calculating..."
    case .openApp(let appName):
      return "Opening \(appName)..."
    case .quitApp(let appName):
      return "Quitting \(appName)..."
    case .restartCove:
      return "Restarting Cove..."
    case .restartMac:
      return "Requesting restart..."
    case .shutdownMac:
      return "Requesting shut down..."
    case .sleepMac:
      return "Putting Mac to sleep..."
    case .logOutMac:
      return "Requesting log out..."
    case .lockMac:
      return "Locking Mac..."
    case .clarification:
      return "Clarifying..."
    case .fileOperation, .confirmFileOperation:
      return "Working with files..."
    case .systemControl(let command):
      return command.executingMessage
    case .liveInformation:
      return "Checking live information..."
    }
  }


}

private extension TaskType {
  var isInformational: Bool {
    if case .liveInformation = self { return true }
    return false
  }

  var holdsResultForReading: Bool {
    switch self {
    case .calculation, .systemControl, .liveInformation, .restartCove,
         .restartMac, .shutdownMac, .sleepMac, .logOutMac, .lockMac,
         .clarification:
      return true
    default:
      return false
    }
  }
}

private extension SystemControlCommand {
  var executingMessage: String {
    switch self {
    case .brightness(.increase):
      return "Increasing brightness..."
    case .brightness(.decrease):
      return "Decreasing brightness..."
    case .brightness:
      return "Setting brightness..."
    case .volume(.increase):
      return "Increasing volume..."
    case .volume(.decrease):
      return "Decreasing volume..."
    case .volume:
      return "Setting volume..."
    case .mute(true):
      return "Muting..."
    case .mute(false):
      return "Unmuting..."
    case .wifi(true):
      return "Enabling Wi-Fi..."
    case .wifi(false):
      return "Disabling Wi-Fi..."
    case .bluetooth(true):
      return "Enabling Bluetooth..."
    case .bluetooth(false):
      return "Disabling Bluetooth..."
    case .darkMode(true):
      return "Enabling Dark Mode..."
    case .darkMode(false):
      return "Disabling Dark Mode..."
    case .nightShift(true):
      return "Enabling Night Shift..."
    case .nightShift(false):
      return "Disabling Night Shift..."
    case .focus(true):
      return "Enabling Focus..."
    case .focus(false):
      return "Disabling Focus..."
    }
  }
}

enum TaskActivityKind: Equatable {
  case systemAction
  case search
}
