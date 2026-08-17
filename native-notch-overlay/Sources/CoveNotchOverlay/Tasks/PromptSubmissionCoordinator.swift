@MainActor
final class PromptSubmissionCoordinator {
  typealias IsCoveLocalSelected = () -> Bool

  var onLocalActionPresentationStarted: (() -> Void)?

  private let intentRouter: IntentRouter
  private let conversationViewModel: ConversationViewModel
  private let taskPresentationViewModel: TaskPresentationViewModel
  private let localActionPlanner: any LocalActionPlanning
  private let localActionConverter: StructuredLocalActionConverter
  private let isCoveLocalSelected: IsCoveLocalSelected
  private var planningTask: Task<Void, Never>?

  init(
    intentRouter: IntentRouter = IntentRouter(),
    conversationViewModel: ConversationViewModel,
    taskPresentationViewModel: TaskPresentationViewModel,
    localActionPlanner: any LocalActionPlanning = CoveLocalActionPlanner(),
    localActionConverter: StructuredLocalActionConverter = StructuredLocalActionConverter(),
    isCoveLocalSelected: @escaping IsCoveLocalSelected = {
      SettingsStore.shared.aiProvider == .coveLocal
    }
  ) {
    self.intentRouter = intentRouter
    self.conversationViewModel = conversationViewModel
    self.taskPresentationViewModel = taskPresentationViewModel
    self.localActionPlanner = localActionPlanner
    self.localActionConverter = localActionConverter
    self.isCoveLocalSelected = isCoveLocalSelected
  }

  deinit {
    planningTask?.cancel()
  }

  @discardableResult
  func submit(_ input: String) -> CoveIntent {
    planningTask?.cancel()
    planningTask = nil
    let intent = intentRouter.routeAndLog(input)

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

  private func planLocalRequest(_ input: String) {
    conversationViewModel.beginThinking()
    planningTask = Task { @MainActor [weak self] in
      guard let self else { return }
      do {
        switch try await localActionPlanner.plan(input: input) {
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
