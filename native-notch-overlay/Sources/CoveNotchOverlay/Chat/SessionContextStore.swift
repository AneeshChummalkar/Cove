import Foundation

struct SessionConversationTurn: Equatable, Identifiable {
  let id: UUID
  let sessionID: UUID
  let requestID: UUID
  let user: String
  let assistant: String
  let transmission: ContextTransmission
  var item: ModelContextItem {
    .init(text: "User: \(user)\nAssistant: \(assistant)", transmission: transmission,
      provenance: .conversation(session: sessionID, request: requestID, turn: id))
  }
}

/// Session-only, bounded storage of complete successful conversation turns.
@MainActor
final class SessionContextStore {
  let sessionID: UUID
  private let maximumTurns: Int
  private let maximumBytes: Int
  private(set) var turns: [SessionConversationTurn] = []
  private(set) var generation = UUID()
  init(sessionID: UUID = UUID(), maximumTurns: Int = 6, maximumBytes: Int = 48_000) {
    self.sessionID = sessionID
    self.maximumTurns = max(0, maximumTurns); self.maximumBytes = max(0, maximumBytes)
  }
  @discardableResult
  func append(requestID: UUID, user: String, assistant: String, transmission: ContextTransmission) -> Bool {
    let turn = SessionConversationTurn(id: UUID(), sessionID: sessionID, requestID: requestID,
      user: user, assistant: assistant, transmission: transmission)
    guard maximumTurns > 0, turn.item.text.utf8.count <= maximumBytes else { return false }
    turns.append(turn)
    while turns.count > maximumTurns || turns.reduce(0, { $0 + $1.item.text.utf8.count }) > maximumBytes {
      turns.removeFirst()
    }
    return true
  }
  func clear() { turns.removeAll(); generation = UUID() }
}
