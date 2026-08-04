@MainActor
final class PromptSubmissionCoordinator {
  private let intentRouter: IntentRouter
  private let conversationViewModel: ConversationViewModel
  private let taskPresentationViewModel: TaskPresentationViewModel

  init(
    intentRouter: IntentRouter = IntentRouter(),
    conversationViewModel: ConversationViewModel,
    taskPresentationViewModel: TaskPresentationViewModel
  ) {
    self.intentRouter = intentRouter
    self.conversationViewModel = conversationViewModel
    self.taskPresentationViewModel = taskPresentationViewModel
  }

  @discardableResult
  func submit(_ input: String) -> CoveIntent {
    let intent = intentRouter.routeAndLog(input)

    switch intent {
    case .task(let task):
      taskPresentationViewModel.present(task)
    case .tasks(let tasks):
      taskPresentationViewModel.present(tasks)
    case .conversation:
      conversationViewModel.sendMessage(input)
    }

    return intent
  }
}
