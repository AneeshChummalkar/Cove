import XCTest
@testable import CoveNotchOverlay

@MainActor
final class ConversationRecoveryTests: XCTestCase {
  func testPartialFailureIsNotRememberedAndNextRequestRecovers() async {
    let store = SessionContextStore()
    var attempt = 0
    let model = ConversationViewModel(streamingRequest: { _, partial in
      attempt += 1
      if attempt == 1 {
        partial("Incomplete")
        throw LocalModelFailure(category: .assetsUnavailable, stage: .streaming)
      }
      return "Recovered"
    }, contextStore: store, minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
    var states: [ConversationPresentationState] = []
    let observation = model.$state.sink { states.append($0) }
    let failed = expectation(description: "failure capsule recovered")
    model.onPresentationFinished = { failed.fulfill() }
    model.sendMessage("First")
    await fulfillment(of: [failed], timeout: 1)
    XCTAssertEqual(model.state, .idle)
    XCTAssertTrue(store.turns.isEmpty)
    XCTAssertTrue(states.contains(.response("Incomplete")))
    XCTAssertTrue(states.contains(.failure(LocalModelFailureCategory.assetsUnavailable.userMessage)))
    let succeeded = expectation(description: "subsequent request completed")
    model.onPresentationFinished = { succeeded.fulfill() }
    model.sendMessage("Second")
    await fulfillment(of: [succeeded], timeout: 1)
    XCTAssertEqual(store.turns.map(\.assistant), ["Recovered"])
    XCTAssertEqual(store.turns.map(\.user), ["Second"])
    XCTAssertEqual(model.state, .idle)
    withExtendedLifetime(observation) {}
  }

  func testTypedCancellationIsIdleWithoutFailureOrHistory() async {
    let errors: [Error] = [CancellationError(), URLError(.cancelled),
      AIServiceError.provider(provider: .ollama, kind: .cancellation),
      LocalModelFailure(category: .cancellation, stage: .streaming)]
    for error in errors {
      let store = SessionContextStore()
      let model = ConversationViewModel(request: { _ in throw error }, contextStore: store,
        minimumThinkingDurationNanoseconds: 0, failureDisplayDurationNanoseconds: 0)
      var failure = false
      let observation = model.$state.sink { if case .failure = $0 { failure = true } }
      let finished = expectation(description: "cancelled request recovered")
      model.onPresentationFinished = { finished.fulfill() }
      model.sendMessage("Cancel")
      await fulfillment(of: [finished], timeout: 1)
      XCTAssertEqual(model.state, .idle)
      XCTAssertTrue(store.turns.isEmpty)
      XCTAssertFalse(failure)
      withExtendedLifetime(observation) {}
    }
  }

  func testStalePartialAndFinalCannotOverwriteNewRequest() async {
    let store = SessionContextStore()
    var oldPartial: AIResponseUpdate?
    var releaseOld: CheckedContinuation<String, Never>?
    let started = expectation(description: "old provider waiting")
    let model = ConversationViewModel(streamingRequest: { input, partial in
      if input == "Old" {
        oldPartial = partial
        return await withCheckedContinuation { releaseOld = $0; started.fulfill() }
      }
      return "New answer"
    }, contextStore: store, minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 0 }, failureDisplayDurationNanoseconds: 0)
    model.sendMessage("Old")
    await fulfillment(of: [started], timeout: 1)
    let newerFinished = expectation(description: "new request completed")
    model.onPresentationFinished = { newerFinished.fulfill() }
    model.sendMessage("New")
    await fulfillment(of: [newerFinished], timeout: 1)
    // A provider callback can arrive on another task whose cancellation flag is clear.
    oldPartial?("Stale text")
    XCTAssertEqual(model.state, .idle)
    releaseOld?.resume(returning: "Stale final")
    await Task.yield()
    XCTAssertEqual(store.turns.map(\.assistant), ["New answer"])
    XCTAssertEqual(model.state, .idle)
  }

  func testClearingSessionInvalidatesInFlightCallbacksAndHistory() async {
    let store = SessionContextStore()
    var callback: AIResponseUpdate?
    var release: CheckedContinuation<String, Never>?
    let started = expectation(description: "provider started")
    let model = ConversationViewModel(streamingRequest: { _, partial in
      callback = partial
      return await withCheckedContinuation { release = $0; started.fulfill() }
    }, contextStore: store, minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 })
    model.sendMessage("Clear this")
    await fulfillment(of: [started], timeout: 1)
    model.clearSessionContext()
    callback?("Stale")
    release?.resume(returning: "Stale")
    await Task.yield()
    XCTAssertEqual(model.state, .idle)
    XCTAssertTrue(store.turns.isEmpty)
  }
}
