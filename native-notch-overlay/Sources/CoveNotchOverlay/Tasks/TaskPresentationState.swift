enum TaskPresentationState: Equatable {
  case idle
  case thinking
  case confirmation(ConfirmationRequest)
  case executing(String)
  case success(String)
  case failure(String)

  var message: String? {
    switch self {
    case .idle:
      return nil
    case .confirmation(let request):
      return request.title
    case .thinking:
      return "Thinking..."
    case .executing(let message), .success(let message), .failure(let message):
      return message
    }
  }

  var content: TaskPresentationContent? {
    switch self {
    case .idle:
      return nil
    case .confirmation:
      return nil
    case .thinking:
      return TaskPresentationContent(indicator: nil, message: "Thinking...")
    case .executing(let message):
      return TaskPresentationContent(indicator: nil, message: message)
    case .success(let message):
      return TaskPresentationContent(indicator: "✓", message: message)
    case .failure(let message):
      return TaskPresentationContent(indicator: "⚠", message: message)
    }
  }
}

struct TaskPresentationContent: Equatable {
  let indicator: String?
  let message: String
}
