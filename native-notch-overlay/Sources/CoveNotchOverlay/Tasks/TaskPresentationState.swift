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
}
