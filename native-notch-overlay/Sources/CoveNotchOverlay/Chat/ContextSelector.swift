import Foundation

struct ContextSelectionMetadata: Equatable {
  enum Omission: Equatable { case irrelevant, budget, privacy }
  let selectedTurnIDs: [UUID]
  let omitted: [UUID: Omission]
  let inputBytes: Int
  let systemInstructionBytes: Int
  let maximumInputBytes: Int
}
struct ContextSelection {
  let items: [ModelContextItem]
  let metadata: ContextSelectionMetadata
  /// A derived answer cannot gain broader transmission rights than its inputs.
  func inheritedTransmission(from current: ContextTransmission, sessionID: UUID) -> ContextTransmission {
    .permittedProviders(Set(AIProvider.allCases.filter { destination in
      current.permits(destination) && items.allSatisfy { $0.permits(destination, sessionID: sessionID) }
    }))
  }
}

/// A byte bound, not a provider tokenizer or a claim about a model's context window.
struct ContextSelector {
  let maximumInputBytes: Int
  init(maximumInputBytes: Int = 12_000) { self.maximumInputBytes = max(0, maximumInputBytes) }

  func select(message: String, turns: [SessionConversationTurn], sessionID: UUID,
              provider: AIProvider, checkCancellation: () throws -> Void = { try Task.checkCancellation() }) throws -> ContextSelection {
    try checkCancellation()
    let instructions = provider == .coveLocal ? AIRequestStyle.coveLocalInstructions : AIRequestStyle.notchInstructions
    let instructionBytes = instructions.utf8.count
    guard instructionBytes + message.utf8.count <= maximumInputBytes else {
      throw AIServiceError.provider(provider: provider, kind: .contextOverflow,
        message: "The complete current message and instructions exceed Cove's input budget. Shorten the request.")
    }
    let words = keywords(message)
    let referencesRecent = message.lowercased().range(of:
      #"\b(he|she|they|it|that|this|those|these|his|her|their|continue|more|again|previous|earlier)\b"#,
      options: .regularExpression) != nil
    var selected: [SessionConversationTurn] = []
    var omitted: [UUID: ContextSelectionMetadata.Omission] = [:]
    // Recent continuity first; lexical matches can retrieve earlier retained turns.
    let candidates = turns.enumerated().filter { index, turn in
      let relevant = !words.isDisjoint(with: keywords(turn.user + " " + turn.assistant))
        || (referencesRecent && index >= max(0, turns.count - 2))
      if !relevant { omitted[turn.id] = .irrelevant }
      return relevant
    }.reversed()
    for (_, turn) in candidates {
      try checkCancellation()
      guard turn.sessionID == sessionID, turn.item.permits(provider, sessionID: sessionID) else {
        // Relevant private context must not silently disappear to make a cloud request eligible.
        throw AIServiceError.provider(provider: provider, kind: .privacyRejected,
          message: "Relevant session context is not authorized for this destination.")
      }
      let proposed = selected + [turn]
      let input = ModelRequest.renderInput(message: message, context: proposed.reversed().map(\.item))
      if instructionBytes + input.utf8.count <= maximumInputBytes { selected.append(turn) }
      else { omitted[turn.id] = .budget }
    }
    try checkCancellation()
    let ordered = turns.filter { turn in selected.contains(where: { $0.id == turn.id }) }
    let inputBytes = instructionBytes + ModelRequest.renderInput(message: message, context: ordered.map(\.item)).utf8.count
    return .init(items: ordered.map(\.item), metadata: .init(selectedTurnIDs: ordered.map(\.id), omitted: omitted,
      inputBytes: inputBytes, systemInstructionBytes: instructionBytes, maximumInputBytes: maximumInputBytes))
  }

  private func keywords(_ text: String) -> Set<String> {
    let stop: Set<String> = ["the", "and", "with", "what", "who", "how", "why", "this", "that", "for", "are", "was", "you", "your", "please", "about", "can", "tell", "does", "have", "from", "into", "would", "could"]
    return Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
      .map(String.init).filter { $0.count > 2 && !stop.contains($0) })
  }
}
