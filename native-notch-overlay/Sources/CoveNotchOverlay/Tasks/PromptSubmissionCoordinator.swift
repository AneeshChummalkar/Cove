import Foundation

@MainActor
final class PromptSubmissionCoordinator {
  typealias IsCoveLocalSelected = () -> Bool

  var onLocalActionPresentationStarted: (() -> Void)?

  private let validateTarget: (String, Bool) -> Bool
  private let intentRouter: IntentRouter
  private let conversationViewModel: ConversationViewModel
  private let taskPresentationViewModel: TaskPresentationViewModel
  private let localActionPlanner: any LocalActionPlanning
  private let localActionConverter: StructuredLocalActionConverter
  private let liveInformationFollowUpResolver: LiveInformationFollowUpResolver
  private let isCoveLocalSelected: IsCoveLocalSelected
  private let diagnosticsLog: (String) -> Void
  private let now: () -> Date
  private var submittedRequests: [UUID: CoveIntent] = [:]
  private var planningTask: Task<Void, Never>?
  private var pendingClarification: ActionClarification?
  private var lastLiveInformationRequest: LiveInformationRequest?

  init(
    intentRouter: IntentRouter = IntentRouter(),
    validateTarget: @escaping (String, Bool) -> Bool = { target, applicationOnly in
      UniversalOpenResolver.live().isRegisteredTarget(target, applicationOnly: applicationOnly)
    },
    conversationViewModel: ConversationViewModel,
    taskPresentationViewModel: TaskPresentationViewModel,
    localActionPlanner: any LocalActionPlanning = CoveLocalActionPlanner(),
    localActionConverter: StructuredLocalActionConverter = StructuredLocalActionConverter(),
    liveInformationFollowUpResolver: LiveInformationFollowUpResolver = LiveInformationFollowUpResolver(),
    diagnosticsLog: @escaping (String) -> Void = { print($0) },
    now: @escaping () -> Date = Date.init,
    isCoveLocalSelected: @escaping IsCoveLocalSelected = {
      SettingsStore.shared.aiProvider == .coveLocal
    }
  ) {
    self.now = now
    self.validateTarget = validateTarget
    self.intentRouter = intentRouter
    self.conversationViewModel = conversationViewModel
    self.taskPresentationViewModel = taskPresentationViewModel
    self.localActionPlanner = localActionPlanner
    self.localActionConverter = localActionConverter
    self.liveInformationFollowUpResolver = liveInformationFollowUpResolver
    self.diagnosticsLog = diagnosticsLog
    self.isCoveLocalSelected = isCoveLocalSelected
  }

  deinit {
    planningTask?.cancel()
  }

  @discardableResult
  func submit(_ input: String, requestID: UUID = UUID()) -> CoveIntent {
    if let previous = submittedRequests[requestID] { return previous }
    planningTask?.cancel()
    planningTask = nil
    // A fresh submission supersedes undispatched work on either presentation path.
    taskPresentationViewModel.cancelExecution()
    conversationViewModel.clearPresentation()
    if VerificationFollowUp.matches(input) {
      submittedRequests[requestID] = .conversation
      conversationViewModel.presentResponse(VerificationFollowUp.response(to: taskPresentationViewModel.stepOutcomes))
      return .conversation
    }
    if let name = intentRouter.folderWorkflowName(in: input) {
      let plan = ActionPlan.createAndOpenFolder(name, id: requestID)
      let intent = CoveIntent.tasks(plan.steps.map(\.task))
      submittedRequests[requestID] = intent
      pendingClarification = nil
      taskPresentationViewModel.present(plan)
      return intent
    }
    if let response = intentRouter.unsupportedResponse(for: input) {
      submittedRequests[requestID] = .conversation
      conversationViewModel.presentResponse(response)
      return .conversation
    }
    let intent = resolvedClarification(for: input)
      ?? resolvedLiveInformationFollowUp(for: input)
      ?? intentRouter.routeAndLog(input)

    if case .task(.clarification(let clarification)) = intent {
      pendingClarification = clarification
    } else if intent != .conversation {
      pendingClarification = nil
    }

    if case .task(.liveInformation(let request)) = intent,
       !request.isClarification {
      lastLiveInformationRequest = request
    }

    let tasks: [TaskType]
    switch intent {
    case .task(let task): tasks = [task]
    case .tasks(let sequence): tasks = sequence
    case .conversation: tasks = []
    }
    guard preflight(tasks) else {
      submittedRequests[requestID] = .conversation
      conversationViewModel.presentResponse("Cove couldn't validate every action or target. No actions were run. Please use registered application names or supported destinations.")
      return .conversation
    }
    submittedRequests[requestID] = intent

    switch intent {
    case .task(let task):
      taskPresentationViewModel.present(task)
    case .tasks(let tasks):
      taskPresentationViewModel.present(tasks)
    case .conversation:
      if isCoveLocalSelected() {
        planLocalRequest(input)
      } else {
        conversationViewModel.sendMessage(input)
      }
    }

    return intent
  }

  private func preflight(_ tasks: [TaskType]) -> Bool {
    do {
      try PlanValidator().validateRegisteredTargets(tasks, using: validateTarget)
      return true
    } catch {
      return false
    }
  }

  private func resolvedLiveInformationFollowUp(for input: String) -> CoveIntent? {
    liveInformationFollowUpResolver.resolve(
      input,
      previous: lastLiveInformationRequest
    ).map { .task(.liveInformation($0)) }
  }

  private func resolvedClarification(for input: String) -> CoveIntent? {
    guard let pendingClarification else { return nil }
    let answer = input
      .lowercased()
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))

    switch pendingClarification {
    case .restartTarget:
      if ["cove", "restart cove"].contains(answer) {
        return .task(.restartCove)
      }
      if ["mac", "my mac", "the mac", "computer", "my computer",
          "restart mac", "restart my mac"].contains(answer) {
        return .task(.restartMac)
      }
    case .closeTarget:
      if ["cove", "quit cove", "close cove"].contains(answer) {
        return .task(.quitApp("Cove"))
      }
    }

    return nil
  }

  private func planLocalRequest(_ input: String) {
    let settings = conversationViewModel.captureLocalSettings()
    let deadline = now().addingTimeInterval(45)
    conversationViewModel.beginThinking()
    planningTask = Task { @MainActor [weak self] in
      guard let self else { return }
      let planningStartedAt = DispatchTime.now().uptimeNanoseconds
      do {
        let plan = try await ModelRequestDeadline.run(deadline: deadline, provider: .coveLocal, now: now) {
          try await self.localActionPlanner.plan(input: input)
        }
        let planningElapsed = DispatchTime.now().uptimeNanoseconds - planningStartedAt
        let planningMilliseconds = Double(planningElapsed) / 1_000_000
        diagnosticsLog(String(
          format: "[Diagnostics] model=%@ capability=localPlanning modelLatencyMs=%.2f totalLatencyMs=%.2f",
          CoveLocalModelRegistry.appleSystemModel.id,
          planningMilliseconds,
          planningMilliseconds
        ))
        switch plan {
        case .conversation:
          guard !Task.isCancelled else { return }
          conversationViewModel.sendMessage(input, settingsSnapshot: settings, deadline: deadline)
        case .actions(let requests):
          guard intentRouter.permitsActionPlanning(input) else {
            guard !Task.isCancelled else { return }
            conversationViewModel.sendMessage(input, settingsSnapshot: settings, deadline: deadline)
            return
          }
          let actionPlan = try localActionConverter.actionPlan(from: requests)
          let tasks = actionPlan.steps.map(\.task)
          guard !Task.isCancelled else { return }
          guard preflight(tasks) else {
            conversationViewModel.presentResponse("Cove couldn't validate every action or target. No actions were run.")
            return
          }
          guard !tasks.isEmpty else {
            conversationViewModel.sendMessage(input, settingsSnapshot: settings, deadline: deadline)
            return
          }
          conversationViewModel.clearPresentation()
          onLocalActionPresentationStarted?()
          taskPresentationViewModel.present(actionPlan)
        }
      } catch is CancellationError {
        guard !Task.isCancelled else { return }
        conversationViewModel.clearPresentation(notifyFinished: true)
      } catch let error as StructuredLocalActionError {
        guard !Task.isCancelled else { return }
        conversationViewModel.clearPresentation()
        onLocalActionPresentationStarted?()
        taskPresentationViewModel.presentSafetyRejection(
          error.localizedDescription
        )
      } catch {
        guard !Task.isCancelled else { return }
        if (error as? AIServiceError)?.kind == .cancellation
          || (error as? LocalModelFailure)?.category == .cancellation
          || (error as? URLError)?.code == .cancelled {
          conversationViewModel.clearPresentation(notifyFinished: true)
        } else {
          conversationViewModel.presentFailure(error)
        }
      }
      planningTask = nil
    }
  }
}

private extension LiveInformationRequest {
  var isClarification: Bool {
    if case .currencyClarification = self { return true }
    return false
  }
}
