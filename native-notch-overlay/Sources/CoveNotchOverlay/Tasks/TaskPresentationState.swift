enum TaskPresentationState: Equatable {
  case idle
  case executing(String)
  case success(String)
  case failure(String)

  var message: String? {
    switch self {
    case .idle:
      return nil
    case .executing(let message), .success(let message), .failure(let message):
      return message
    }
  }

  var content: TaskPresentationContent? {
    switch self {
    case .idle:
      return nil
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
