import Foundation

@MainActor
final class PromptSubmissionCoordinator {
  typealias IsCoveLocalSelected = () -> Bool

  var onLocalActionPresentationStarted: (() -> Void)?

  private let intentRouter: IntentRouter
  private let conversationViewModel: ConversationViewModel
  private let taskPresentationViewModel: TaskPresentationViewModel
  private let localActionPlanner: any LocalActionPlanning
  private let localActionConverter: StructuredLocalActionConverter
  private let liveInformationFollowUpResolver: LiveInformationFollowUpResolver
  private let isCoveLocalSelected: IsCoveLocalSelected
  private let diagnosticsLog: (String) -> Void
  private var planningTask: Task<Void, Never>?
  private var pendingClarification: ActionClarification?
  private var lastLiveInformationRequest: LiveInformationRequest?

  init(
    intentRouter: IntentRouter = IntentRouter(),
    conversationViewModel: ConversationViewModel,
    taskPresentationViewModel: TaskPresentationViewModel,
    localActionPlanner: any LocalActionPlanning = CoveLocalActionPlanner(),
    localActionConverter: StructuredLocalActionConverter = StructuredLocalActionConverter(),
    liveInformationFollowUpResolver: LiveInformationFollowUpResolver = LiveInformationFollowUpResolver(),
    diagnosticsLog: @escaping (String) -> Void = { print($0) },
    isCoveLocalSelected: @escaping IsCoveLocalSelected = {
      SettingsStore.shared.aiProvider == .coveLocal
    }
  ) {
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
  func submit(_ input: String) -> CoveIntent {
    planningTask?.cancel()
    planningTask = nil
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
    conversationViewModel.beginThinking()
    planningTask = Task { @MainActor [weak self] in
      guard let self else { return }
      let planningStartedAt = DispatchTime.now().uptimeNanoseconds
      do {
        let plan = try await localActionPlanner.plan(input: input)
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
          conversationViewModel.sendMessage(input)
        case .actions(let requests):
          let tasks = try localActionConverter.validatedTasks(from: requests)
          guard !Task.isCancelled else { return }
          guard !tasks.isEmpty else {
            conversationViewModel.sendMessage(input)
            return
          }
          conversationViewModel.clearPresentation()
          onLocalActionPresentationStarted?()
          taskPresentationViewModel.present(tasks)
        }
      } catch let error as StructuredLocalActionError {
        guard !Task.isCancelled else { return }
        conversationViewModel.clearPresentation()
        onLocalActionPresentationStarted?()
        taskPresentationViewModel.presentSafetyRejection(
          error.localizedDescription
        )
      } catch {
        guard !Task.isCancelled else { return }
        conversationViewModel.presentFailure(error)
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
