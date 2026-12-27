import AppKit
import XCTest
@testable import CoveNotchOverlay

@MainActor
final class ReplyPresentationTests: XCTestCase {
  func testStreamingFinalAndLateDuplicateOwnership() {
    let store = ReplyPresentation()
    let first = UUID(), second = UUID(), entry = UUID()
    store.receive(.begin(first))
    store.receive(.update(owner: first, entry: reply(entry, "Partial", complete: false)))
    store.receive(.update(owner: first, entry: reply(entry, "Full reply")))
    store.receive(.update(owner: first, entry: reply(entry, "Late stale partial", complete: false)))
    store.receive(.update(owner: first, entry: reply(entry, "Full reply")))
    store.receive(.begin(first))
    XCTAssertEqual(store.entries.map(\.text), ["Full reply"])
    store.receive(.begin(second))
    store.receive(.update(owner: first, entry: reply(UUID(), "Old generation")))
    store.receive(.cancel(first))
    XCTAssertTrue(store.entries.isEmpty)
    store.receive(.update(owner: second, entry: reply(UUID(), "New reply")))
    XCTAssertEqual(store.documentText, "New reply")
  }

  func testDismissAndCancelCannotReopenFromLateUpdates() {
    let store = ReplyPresentation(), id = UUID()
    store.receive(.begin(id))
    store.receive(.update(owner: id, entry: reply(id, "Streaming", complete: false)))
    store.dismiss()
    store.receive(.update(owner: id, entry: reply(id, "Final")))
    XCTAssertTrue(store.entries.isEmpty)
    XCTAssertTrue(store.dismissed)
    let next = UUID()
    store.receive(.begin(next))
    store.receive(.update(owner: next, entry: reply(next, "Visible")))
    store.receive(.cancel(next))
    store.receive(.update(owner: next, entry: reply(next, "Late")))
    XCTAssertTrue(store.entries.isEmpty)
  }

  func testMultipleStepResultsAndLongFailureAreNotTruncatedOrDuplicated() {
    let store = ReplyPresentation(), owner = UUID()
    store.receive(.begin(owner))
    let long = String(repeating: "Synthetic long response 👩🏽‍💻\n", count: 500)
    let one = reply(UUID(), "First step"), two = reply(UUID(), long, failure: true)
    store.receive(.update(owner: owner, entry: one))
    store.receive(.update(owner: owner, entry: two))
    store.receive(.update(owner: owner, entry: two))
    store.receive(.update(owner: owner, entry: reply(UUID(), " \n ")))
    XCTAssertEqual(store.entries.count, 2)
    XCTAssertTrue(store.documentText.contains(long))
    XCTAssertTrue(store.documentText.contains("Unable to complete"))
  }

  func testGeometryClampsToEachDisplayAndAvoidsNotch() throws {
    for screen in [NSRect(x: 0, y: 0, width: 1440, height: 900),
                   NSRect(x: -1200, y: -800, width: 1200, height: 760),
                   NSRect(x: 0, y: 1000, width: 800, height: 550),
                   NSRect(x: 0, y: 0, width: 120, height: 100)] {
      let anchor = NSRect(x: screen.midX - 40, y: screen.maxY - 30, width: 80, height: 30)
      let frame = try XCTUnwrap(ReplySurfaceGeometry.frame(visible: screen, anchor: anchor))
      XCTAssertTrue(screen.contains(frame))
      XCTAssertFalse(frame.intersects(anchor))
      XCTAssertLessThanOrEqual(frame.width, 480)
      XCTAssertLessThanOrEqual(frame.height, 360)
    }
    XCTAssertNil(ReplySurfaceGeometry.frame(visible: .zero, anchor: nil))
    XCTAssertNil(ReplySurfaceGeometry.frame(visible: NSRect(x: 0, y: 0, width: CGFloat.nan, height: 50), anchor: nil))
    XCTAssertNil(ReplySurfaceGeometry.frame(visible: NSRect(x: 0, y: 0, width: 100, height: 100),
      anchor: NSRect(x: 0, y: 0, width: 100, height: 100)))
  }

  func testLongTextWrapScrollSelectionAndReflow() {
    let scroll = ReplyTextScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 160))
    let long = String(repeating: "unbroken", count: 600) + "\nEnd 👩🏽‍💻"
    scroll.show(long)
    scroll.refreshDocument()
    XCTAssertEqual(scroll.textView.string, long)
    XCTAssertGreaterThan(scroll.textView.frame.height, 160)
    XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
    XCTAssertFalse(scroll.hasHorizontalScroller)
    XCTAssertTrue(scroll.textView.isSelectable)
    XCTAssertFalse(scroll.textView.isEditable)
    let selection = NSRange(location: 10, length: 15)
    scroll.textView.setSelectedRange(selection)
    scroll.show(long + " appended")
    XCTAssertEqual(scroll.textView.selectedRange(), selection)
    XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
    let height = scroll.textView.frame.height
    scroll.setFrameSize(NSSize(width: 180, height: 160))
    scroll.refreshDocument()
    XCTAssertGreaterThan(scroll.textView.frame.height, height)
    scroll.show("Short")
    XCTAssertEqual(scroll.textView.string, "Short")
    XCTAssertLessThanOrEqual(NSMaxRange(scroll.textView.selectedRange()), 5)
  }

  func testConversationReplySurvivesAutomaticNotchDwellThenExplicitClear() async {
    let store = ReplyPresentation()
    let model = ConversationViewModel(request: { _ in "Full synthetic reply" },
      minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 }, diagnosticsLog: { _ in })
    model.onReplyEvent = store.receive
    let finished = expectation(description: "notch dwell finished")
    model.onPresentationFinished = { finished.fulfill() }
    model.sendMessage("Synthetic question")
    await fulfillment(of: [finished], timeout: 2)
    XCTAssertEqual(model.state, .idle)
    XCTAssertEqual(store.documentText, "Full synthetic reply")
    XCTAssertTrue(store.entries.first?.isComplete == true)
    model.clearPresentation()
    XCTAssertTrue(store.entries.isEmpty)
  }

  func testEmptyAndThrownConversationFailuresReachReplySurface() async {
    for throwsError in [false, true] {
      let store = ReplyPresentation()
      let model = ConversationViewModel(request: { _ in
        if throwsError { throw URLError(.notConnectedToInternet) }
        return ""
      }, minimumThinkingDurationNanoseconds: 0, failureDisplayDurationNanoseconds: 0, diagnosticsLog: { _ in })
      model.onReplyEvent = store.receive
      let finished = expectation(description: "failure completed")
      model.onPresentationFinished = { finished.fulfill() }
      model.sendMessage("Synthetic failure fixture")
      await fulfillment(of: [finished], timeout: 2)
      XCTAssertTrue(store.entries.first?.isFailure == true)
      XCTAssertFalse(store.documentText.isEmpty)
    }
  }

  func testDeterministicTaskResultRoutesOutsideAndSurvivesTaskIdle() async {
    let store = ReplyPresentation()
    let model = TaskPresentationViewModel(thinkingDisplayDurationNanoseconds: 0,
      minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0,
      informationalResultDisplayDurationNanoseconds: 0)
    model.onReplyEvent = store.receive
    let finished = expectation(description: "calculation completed")
    model.onPresentationFinished = { finished.fulfill() }
    model.present(.calculation("125*8"))
    await fulfillment(of: [finished], timeout: 2)
    XCTAssertEqual(model.state, .idle)
    XCTAssertTrue(store.documentText.contains("1000"))
    XCTAssertEqual(store.entries.count, 1)
  }

  func testStaleStreamAndFinalCannotReplaceNewReply() async {
    let store = ReplyPresentation()
    var oldPartial: AIResponseUpdate?
    var release: CheckedContinuation<String, Never>?
    let started = expectation(description: "old stream waiting")
    let model = ConversationViewModel(streamingRequest: { input, partial in
      if input == "Old" {
        oldPartial = partial
        partial("Old partial")
        return await withCheckedContinuation { release = $0; started.fulfill() }
      }
      return "New complete reply"
    }, minimumThinkingDurationNanoseconds: 0, responseDisplayDuration: { _ in 0 }, diagnosticsLog: { _ in })
    model.onReplyEvent = store.receive
    model.sendMessage("Old")
    await fulfillment(of: [started], timeout: 2)
    XCTAssertEqual(store.documentText, "Old partial")
    let finished = expectation(description: "new reply finished")
    model.onPresentationFinished = { finished.fulfill() }
    model.sendMessage("New")
    await fulfillment(of: [finished], timeout: 2)
    oldPartial?("Late partial")
    release?.resume(returning: "Late final")
    await Task.yield()
    XCTAssertEqual(store.documentText, "New complete reply")
    XCTAssertEqual(store.entries.count, 1)
  }

  func testControllerReusesOneSurfaceDismissesAndRecoversAfterDisplayLoss() throws {
    let store = ReplyPresentation()
    var visible: NSRect? = NSRect(x: -1200, y: 100, width: 1200, height: 800)
    var ordered: [NSPanel] = []
    let controller = ReplySurfaceController(presentation: store,
      visibleFrame: { _ in visible }, orderFront: { ordered.append($0) })
    let owner = UUID(), entry = UUID()
    store.receive(.begin(owner))
    XCTAssertNil(controller.panel) // No blank reply panel for progress.
    store.receive(.update(owner: owner, entry: reply(entry, "One", complete: false)))
    let panel = try XCTUnwrap(controller.panel)
    XCTAssertEqual(controller.scrollView?.textView.string, "One")
    store.receive(.update(owner: owner, entry: reply(entry, "One full reply")))
    XCTAssertEqual(controller.scrollView?.textView.string, "One full reply")
    XCTAssertTrue(controller.panel === panel)
    XCTAssertTrue(ordered.allSatisfy { $0 === panel })
    XCTAssertEqual(ordered.count, 1) // Streaming never reorders/moves the user's window.
    visible = nil
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
    XCTAssertEqual(store.documentText, "One full reply")
    visible = NSRect(x: 0, y: 0, width: 800, height: 500)
    NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
    XCTAssertTrue(try XCTUnwrap(visible).contains(panel.frame))
    XCTAssertFalse(controller.windowShouldClose(panel))
    XCTAssertTrue(store.dismissed)
    store.receive(.update(owner: owner, entry: reply(entry, "Must not reopen")))
    XCTAssertTrue(store.entries.isEmpty)
    let next = UUID()
    store.receive(.begin(next))
    store.receive(.update(owner: next, entry: reply(next, "Next reply")))
    XCTAssertTrue(controller.panel === panel)
    controller.scrollView?.textView.cancelOperation(nil)
    XCTAssertTrue(store.dismissed)
  }

  func testMultipleCalculationStepsAndSafetyFailureRouteWithoutExecutionChanges() async {
    let store = ReplyPresentation()
    let model = TaskPresentationViewModel(thinkingDisplayDurationNanoseconds: 0,
      minimumExecutionDurationNanoseconds: 0, resultDisplayDurationNanoseconds: 0,
      informationalResultDisplayDurationNanoseconds: 0)
    model.onReplyEvent = store.receive
    let finished = expectation(description: "two steps finished")
    model.onPresentationFinished = { finished.fulfill() }
    model.present([.calculation("1+1"), .calculation("2+2")])
    await fulfillment(of: [finished], timeout: 2)
    XCTAssertEqual(store.entries.count, 2)
    XCTAssertTrue(store.entries.allSatisfy(\.isComplete))
    let rejected = expectation(description: "safety failure presented")
    model.onPresentationFinished = { rejected.fulfill() }
    model.presentSafetyRejection("Synthetic rejection; no actions ran")
    await fulfillment(of: [rejected], timeout: 2)
    XCTAssertEqual(store.entries.count, 1)
    XCTAssertTrue(store.entries[0].isFailure)
    XCTAssertEqual(store.entries[0].text, "Synthetic rejection; no actions ran")
  }

  private func reply(_ id: UUID, _ text: String, failure: Bool = false, complete: Bool = true) -> ReplyEntry {
    ReplyEntry(id: id, text: text, isFailure: failure, isComplete: complete)
  }
}
