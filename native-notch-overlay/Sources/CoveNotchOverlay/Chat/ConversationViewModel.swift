import Foundation

struct ConversationMessage: Identifiable, Equatable {
  enum Role {
    case user
    case assistant
  }

  let id = UUID()
  let role: Role
  let text: String
}

@MainActor
final class ConversationViewModel: ObservableObject {
  @Published var draft = ""
  @Published private(set) var messages: [ConversationMessage] = []
  @Published private(set) var isTyping = false

  private let intentRouter: IntentRouter
  private var mockReplyTask: Task<Void, Never>?

  init(intentRouter: IntentRouter = IntentRouter()) {
    self.intentRouter = intentRouter
  }

  deinit {
    mockReplyTask?.cancel()
  }

  func sendMessage() {
    sendMessage(draft)
  }

  func sendMessage(_ message: String) {
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }

    intentRouter.routeAndLog(text)
    draft = ""
    messages.append(ConversationMessage(role: .user, text: text))
    scheduleMockReply(to: text)
  }

  func appendAssistantMessage(_ text: String) {
    let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !reply.isEmpty else { return }

    messages.append(ConversationMessage(role: .assistant, text: reply))
  }

  func clearConversation() {
    mockReplyTask?.cancel()
    mockReplyTask = nil
    isTyping = false
    draft = ""
    messages.removeAll()
  }

  private func scheduleMockReply(to message: String) {
    mockReplyTask?.cancel()
    isTyping = true

    mockReplyTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 700_000_000)
      guard !Task.isCancelled, let self else { return }

      self.isTyping = false
      self.appendAssistantMessage("I’m running in preview mode, but I received: “\(message)”")
      self.mockReplyTask = nil
    }
  }
}
