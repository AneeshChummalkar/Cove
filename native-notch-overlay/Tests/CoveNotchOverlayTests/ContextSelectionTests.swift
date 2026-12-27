import XCTest
@testable import CoveNotchOverlay

final class ContextSelectionTests: XCTestCase {
  private func turn(_ user: String, _ answer: String = "Answer", session: UUID,
                    transmission: ContextTransmission = .localOnly) -> SessionConversationTurn {
    .init(id: UUID(), sessionID: session, requestID: UUID(), user: user, assistant: answer, transmission: transmission)
  }
  func testEmptySessionPreservesExactCurrentMessage() throws {
    let message = "  Current request\nwith whitespace  "
    let selection = try ContextSelector().select(message: message, turns: [], sessionID: UUID(), provider: .ollama)
    XCTAssertTrue(selection.items.isEmpty)
    XCTAssertEqual(ModelRequest.renderInput(message: message, context: selection.items), message)
    XCTAssertEqual(selection.metadata.inputBytes, AIRequestStyle.notchInstructions.utf8.count + message.utf8.count)
  }
  func testRelevantEarlierTurnAndUnrelatedHistory() throws {
    let id = UUID()
    let earlier = turn("Discuss Swift actors", session: id)
    let unrelated = turn("Weather in London", session: id)
    let selected = try ContextSelector().select(message: "Explain Swift isolation", turns: [earlier, unrelated], sessionID: id, provider: .ollama)
    XCTAssertEqual(selected.items, [earlier.item])
    XCTAssertEqual(selected.metadata.omitted[unrelated.id], .irrelevant)
  }
  func testReferencesPreserveRecentContinuity() throws {
    let id = UUID()
    let earlier = turn("Who is Ada?", "Ada was a mathematician.", session: id)
    let selection = try ContextSelector().select(message: "Tell me more about her", turns: [earlier], sessionID: id, provider: .ollama)
    XCTAssertEqual(selection.items, [earlier.item])
    XCTAssertEqual(selection.items.first?.provenance, .conversation(session: id, request: earlier.requestID, turn: earlier.id))
  }
  func testBudgetKeepsWholeTurnsAndRejectsOversizedCurrentMessage() throws {
    let id = UUID()
    let big = turn("Swift " + String(repeating: "x", count: 1000), session: id)
    let selector = ContextSelector(maximumInputBytes: AIRequestStyle.notchInstructions.utf8.count + 200)
    let selection = try selector.select(message: "Swift", turns: [big], sessionID: id, provider: .ollama)
    XCTAssertTrue(selection.items.isEmpty)
    XCTAssertEqual(selection.metadata.omitted[big.id], .budget)
    XCTAssertLessThanOrEqual(selection.metadata.inputBytes, selection.metadata.maximumInputBytes)
    XCTAssertThrowsError(try selector.select(message: String(repeating: "x", count: 201), turns: [], sessionID: id, provider: .ollama)) {
      XCTAssertEqual(($0 as? AIServiceError)?.kind, .contextOverflow)
    }
  }
  func testPrivateRelevantContextRejectsCloudButUnrelatedContextIsExcluded() throws {
    let id = UUID()
    let privateTurn = turn("Private Swift notes", session: id)
    XCTAssertThrowsError(try ContextSelector().select(message: "Continue", turns: [privateTurn], sessionID: id, provider: .openAI)) {
      XCTAssertEqual(($0 as? AIServiceError)?.kind, .privacyRejected)
    }
    let selected = try ContextSelector().select(message: "Describe Saturn rings", turns: [privateTurn], sessionID: id, provider: .openAI)
    XCTAssertTrue(selected.items.isEmpty)
    XCTAssertEqual(selected.metadata.omitted[privateTurn.id], .irrelevant)
  }
  func testUnknownProvenanceAndFallbackStayRestricted() {
    let session = UUID()
    let preferences = ModelPreferenceSnapshot(provider: .gemini, models: [:], fallbackEnabled: true)
    let unknown = ModelContextItem(text: "Unclassified", transmission: .permittedProviders([.gemini, .openAI]))
    let blocked = ModelRequest(sessionID: session, message: "Hello", preferences: preferences,
      privacy: .init(cloudProviders: [.gemini, .openAI]), permittedDestinations: [.gemini, .openAI], context: [unknown])
    XCTAssertFalse(blocked.permits(.gemini))
    let known = turn("Gemini-only", session: session, transmission: .permittedProviders([.gemini]))
    let request = ModelRequest(sessionID: session, message: "Continue", preferences: preferences,
      privacy: .init(cloudProviders: [.gemini, .openAI]), permittedDestinations: [.gemini, .openAI], context: [known.item])
    XCTAssertTrue(request.permits(.gemini))
    XCTAssertFalse(request.permits(.openAI))
  }
  func testDerivedAnswerCannotBroadenContextPermissions() throws {
    let id = UUID()
    let restricted = turn("Swift actors", session: id, transmission: .permittedProviders([.gemini]))
    let selected = try ContextSelector().select(message: "Swift explanation", turns: [restricted], sessionID: id, provider: .gemini)
    let inherited = selected.inheritedTransmission(from: .permittedProviders([.gemini, .openAI]), sessionID: id)
    XCTAssertTrue(inherited.permits(.gemini))
    XCTAssertFalse(inherited.permits(.openAI))
  }

  @MainActor
  func testStoreBoundsCompleteTurnsAndClearing() {
    let store = SessionContextStore(maximumTurns: 2, maximumBytes: 100)
    for user in ["one", "two", "three"] { store.append(requestID: UUID(), user: user, assistant: "Answer", transmission: .localOnly) }
    XCTAssertEqual(store.turns.map(\.user), ["two", "three"])
    XCTAssertFalse(store.append(requestID: UUID(), user: String(repeating: "x", count: 200), assistant: "A", transmission: .localOnly))
    let generation = store.generation
    store.clear()
    XCTAssertTrue(store.turns.isEmpty)
    XCTAssertNotEqual(generation, store.generation)
  }
  @MainActor
  func testDefaultStoreEnforcesSixTurnsAnd48000Bytes() {
    let store = SessionContextStore()
    for i in 0..<7 { store.append(requestID: UUID(), user: "Turn \(i)", assistant: "Answer", transmission: .localOnly) }
    XCTAssertEqual(store.turns.count, 6)
    XCTAssertEqual(store.turns.first?.user, "Turn 1")
    for _ in 0..<6 { store.append(requestID: UUID(), user: String(repeating: "x", count: 9_000), assistant: "Answer", transmission: .localOnly) }
    XCTAssertEqual(store.turns.count, 5)
    XCTAssertLessThanOrEqual(store.turns.reduce(0) { $0 + $1.item.text.utf8.count }, 48_000)
  }

  @MainActor
  func testSelectionSnapshotSurvivesStoreClearing() throws {
    let store = SessionContextStore()
    store.append(requestID: UUID(), user: "Swift actors", assistant: "Isolation", transmission: .localOnly)
    let selection = try ContextSelector().select(message: "More about Swift", turns: store.turns,
      sessionID: store.sessionID, provider: .ollama)
    let preferences = ModelPreferenceSnapshot(provider: .ollama, models: [:], fallbackEnabled: true)
    let request = ModelRequest(sessionID: store.sessionID, message: "More about Swift", preferences: preferences,
      privacy: .localOnly, permittedDestinations: [.ollama], context: selection.items, contextSelection: selection.metadata)
    store.clear()
    XCTAssertEqual(request.context.count, 1)
    XCTAssertEqual(request.contextSelection?.selectedTurnIDs.count, 1)
    XCTAssertTrue(request.input.contains("Swift actors"))
    XCTAssertTrue(store.turns.isEmpty)
  }

  func testCancellationDuringPreparationNeverReturnsSelection() {
    let id = UUID()
    var checks = 0
    XCTAssertThrowsError(try ContextSelector().select(message: "Continue", turns: [turn("Swift", session: id)], sessionID: id,
      provider: .ollama, checkCancellation: {
        checks += 1
        if checks == 2 { throw CancellationError() }
      })) { XCTAssertTrue($0 is CancellationError) }
  }
  @MainActor
  func testCancelledPreparationDoesNotInvokeProviderOrRememberTurn() async {
    let store = SessionContextStore()
    var invocations = 0
    let model = ConversationViewModel(request: { _ in invocations += 1; return "Wrong" }, contextStore: store,
      minimumThinkingDurationNanoseconds: 0)
    model.sendMessage("Question")
    model.clearPresentation()
    await Task.yield()
    XCTAssertEqual(invocations, 0)
    XCTAssertTrue(store.turns.isEmpty)
    XCTAssertEqual(model.state, .idle)
  }
}
