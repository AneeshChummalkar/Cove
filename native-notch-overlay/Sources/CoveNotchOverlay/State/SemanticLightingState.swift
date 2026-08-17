import Foundation

struct SemanticLightingStateResolver {
  func tone(
    taskState: TaskPresentationState,
    activityKind: TaskActivityKind?,
    conversationState: ConversationPresentationState
  ) -> ThinkingBorderTone {
    switch taskState {
    case .thinking:
      return .blue
    case .confirmation:
      return .green
    case .executing:
      return activityKind == .search ? .yellow : .green
    case .failure:
      return .red
    case .success:
      return activityKind == .search ? .yellow : .green
    case .idle:
      switch conversationState {
      case .thinking:
        return .blue
      case .response:
        return .yellow
      case .failure:
        return .red
      case .idle:
        return .idle
      }
    }
  }
}
