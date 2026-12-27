import AppKit
import SwiftUI
import XCTest
@testable import CoveNotchOverlay

@MainActor
final class PromptDraftTests: XCTestCase {
  func testPanelGrowthKeepsBaseHeightAndClampsAtMaximum() {
    let sizing = PromptDraftSizing(basePanelHeight: 76, topEdge: 900,
      visibleFrame: NSRect(x: 0, y: 0, width: 1440, height: 900))
    XCTAssertEqual(sizing.maximumPanelHeight, 320)
    XCTAssertEqual(sizing.maximumEditorHeight, 263)
    XCTAssertEqual(sizing.panelHeight(for: 19), 76)
    XCTAssertEqual(sizing.panelHeight(for: 59), 116)
    XCTAssertEqual(sizing.panelHeight(for: 1000), 320)
    XCTAssertEqual(sizing.panelHeight(for: -1), 76)
    XCTAssertEqual(sizing.panelHeight(for: .nan), 76)
    XCTAssertEqual(sizing.panelHeight(for: .infinity), 76)
  }

  func testScreenRelativeCapsUsePointsAndRespectVisibleBottomMargin() {
    let large = PromptDraftSizing(basePanelHeight: 76, topEdge: 900,
      visibleFrame: NSRect(x: -1600, y: -100, width: 1600, height: 1000))
    let smaller = PromptDraftSizing(basePanelHeight: 76, topEdge: 400,
      visibleFrame: NSRect(x: -1600, y: 0, width: 800, height: 400))
    let constrained = PromptDraftSizing(basePanelHeight: 76, topEdge: 200,
      visibleFrame: NSRect(x: 0, y: 100, width: 800, height: 600))
    XCTAssertEqual(large.maximumPanelHeight, 320)
    XCTAssertEqual(smaller.maximumPanelHeight, 160)
    XCTAssertEqual(constrained.maximumPanelHeight, 88)
    XCTAssertGreaterThanOrEqual(200 - constrained.panelHeight(for: 1000), 112)
  }

  func testDegenerateScreenDoesNotProduceNegativePanelOrEditorBounds() {
    let sizing = PromptDraftSizing(basePanelHeight: 76, topEdge: 10,
      visibleFrame: NSRect(x: 0, y: 100, width: 800, height: 400))
    XCTAssertEqual(sizing.maximumPanelHeight, 0)
    XCTAssertEqual(sizing.maximumEditorHeight, 19)
    XCTAssertEqual(sizing.panelHeight(for: 100), 0)
  }

  func testLongUnbrokenDraftWrapsAndScrollsAtCapWithoutTruncation() throws {
    let fixture = try DraftFixture(limit: 70)
    let draft = String(repeating: "abcdefghij", count: 100)
    fixture.replaceDraft(draft)
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 70)
    XCTAssertGreaterThan(fixture.text.frame.height, 70)
    XCTAssertEqual(fixture.text.string, draft)
    XCTAssertEqual(fixture.state.text, draft)
    XCTAssertFalse(fixture.text.isHorizontallyResizable)
    XCTAssertFalse(fixture.scroll.hasHorizontalScroller)
    fixture.text.setSelectedRange(NSRange(location: draft.utf16.count, length: 0))
    fixture.scroll.refreshDocument(revealSelection: true)
    XCTAssertGreaterThan(fixture.scroll.contentView.bounds.minY, 0)
  }

  func testDeletionShrinksEditorAndResetsScrollWithoutReplacingTextView() throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.replaceDraft(String(repeating: "long draft line\n", count: 30))
    fixture.text.setSelectedRange(NSRange(location: fixture.text.string.utf16.count, length: 0))
    fixture.scroll.refreshDocument(revealSelection: true)
    fixture.replaceDraft("Short")
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 19)
    XCTAssertEqual(fixture.scroll.contentView.bounds.minY, 0)
    XCTAssertTrue(fixture.scroll.documentView === fixture.text)
  }

  func testTrailingNewlineIncludesCaretLineInGrowth() throws {
    let fixture = try DraftFixture(limit: 120)
    fixture.replaceDraft("Line")
    let initial = fixture.scroll.visibleEditorHeight
    fixture.replaceDraft("Line\n")
    XCTAssertGreaterThan(fixture.scroll.visibleEditorHeight, initial)
  }

  func testWidthAndHeightReflowPreserveTextSelectionAndFocus() throws {
    let fixture = try DraftFixture(limit: 200)
    fixture.replaceDraft(String(repeating: "word ", count: 40))
    fixture.text.setSelectedRange(NSRange(location: 6, length: 12))
    XCTAssertTrue(fixture.window.makeFirstResponder(fixture.text))
    let wideHeight = fixture.scroll.visibleEditorHeight
    fixture.scroll.setFrameSize(NSSize(width: 120, height: 70))
    fixture.scroll.refreshDocument()
    XCTAssertGreaterThanOrEqual(fixture.scroll.visibleEditorHeight, wideHeight)
    fixture.scroll.maximumEditorHeight = 50
    fixture.scroll.refreshDocument()
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 50)
    XCTAssertEqual(fixture.text.string, fixture.state.text)
    XCTAssertEqual(fixture.text.selectedRange(), NSRange(location: 6, length: 12))
    XCTAssertTrue(fixture.window.firstResponder === fixture.text)
    XCTAssertTrue(fixture.scroll.documentView === fixture.text)
  }

  func testReflowPreservesActualUndoAndRedoHistory() throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.text.insertText("Editable draft", replacementRange: NSRange(location: NSNotFound, length: 0))
    fixture.text.breakUndoCoalescing()
    let undo = try XCTUnwrap(fixture.text.undoManager)
    XCTAssertTrue(undo.canUndo)
    fixture.scroll.setFrameSize(NSSize(width: 120, height: 50))
    fixture.scroll.refreshDocument()
    undo.undo()
    XCTAssertEqual(fixture.text.string, "")
    undo.redo()
    XCTAssertEqual(fixture.text.string, "Editable draft")
  }

  func testReturnSubmitsShiftReturnInsertsNewlineAndEscapeDismisses() throws {
    let fixture = try DraftFixture(limit: 100)
    fixture.replaceDraft("Draft")
    fixture.text.setSelectedRange(NSRange(location: 5, length: 0))
    fixture.text.keyDown(with: keyEvent(keyCode: 36, character: "\r", modifiers: [.shift]))
    XCTAssertEqual(fixture.text.string, "Draft\n")
    XCTAssertEqual(fixture.state.submissions, 0)
    fixture.text.keyDown(with: keyEvent(keyCode: 36, character: "\r"))
    fixture.text.keyDown(with: keyEvent(keyCode: 76, character: "\r"))
    XCTAssertEqual(fixture.state.submissions, 2)
    fixture.text.keyDown(with: keyEvent(keyCode: 53, character: "\u{1b}"))
    XCTAssertEqual(fixture.state.dismissals, 1)
    XCTAssertEqual(fixture.text.string, "Draft\n")
  }

  func testMarkedCompositionSurvivesReflowAndBindingRefresh() throws {
    let fixture = try DraftFixture(limit: 80)
    fixture.text.setMarkedText("かな", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: NSNotFound, length: 0))
    XCTAssertTrue(fixture.text.hasMarkedText())
    let markedRange = fixture.text.markedRange()
    let markedString = fixture.text.string
    fixture.state.text = "A stale binding must not replace marked input"
    fixture.editor.updateScrollView(fixture.scroll, coordinator: fixture.coordinator)
    fixture.scroll.setFrameSize(NSSize(width: 120, height: 50))
    fixture.scroll.refreshDocument()
    XCTAssertTrue(fixture.text.hasMarkedText())
    XCTAssertEqual(fixture.text.markedRange(), markedRange)
    XCTAssertEqual(fixture.text.string, markedString)
    fixture.text.keyDown(with: keyEvent(keyCode: 36, character: "\r"))
    XCTAssertEqual(fixture.state.submissions, 0)
  }

  func testBindingUpdateClampsUTF16SelectionAndEmptyDraftShrinks() throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.replaceDraft(String(repeating: "Draft\n", count: 20))
    fixture.text.setSelectedRange(NSRange(location: 100, length: 10))
    fixture.state.text = "🙂"
    fixture.editor.updateScrollView(fixture.scroll, coordinator: fixture.coordinator)
    XCTAssertEqual(fixture.text.string, "🙂")
    XCTAssertEqual(fixture.text.selectedRange(), NSRange(location: 2, length: 0))
    fixture.state.text = ""
    fixture.editor.updateScrollView(fixture.scroll, coordinator: fixture.coordinator)
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 19)
  }

  func testMarkedEscapeDoesNotDismissComposer() throws {
    let fixture = try DraftFixture(limit: 80)
    fixture.text.setMarkedText("かな", selectedRange: NSRange(location: 2, length: 0),
      replacementRange: NSRange(location: NSNotFound, length: 0))
    XCTAssertTrue(fixture.text.hasMarkedText())
    fixture.text.keyDown(with: keyEvent(keyCode: 53, character: "\u{1b}"))
    XCTAssertEqual(fixture.state.dismissals, 0)
    XCTAssertEqual(fixture.state.submissions, 0)
  }

  func testChangingDisplayLimitGrowsAgainAndRejectsInvalidHeight() throws {
    let fixture = try DraftFixture(limit: 50)
    fixture.replaceDraft(String(repeating: "Draft\n", count: 30))
    fixture.scroll.maximumEditorHeight = 120
    fixture.scroll.refreshDocument()
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 120)
    fixture.scroll.maximumEditorHeight = .nan
    fixture.scroll.refreshDocument()
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 19)
    fixture.scroll.maximumEditorHeight = -100
    fixture.scroll.refreshDocument()
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 19)
    XCTAssertEqual(fixture.text.string, fixture.state.text)
  }

  func testHeightUpdatesReachHostOnceAndReportSubsequentShrink() async throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.replaceDraft(String(repeating: "Draft\n", count: 20))
    fixture.scroll.refreshDocument()
    let grown = expectation(description: "growth delivered")
    DispatchQueue.main.async { grown.fulfill() }
    await fulfillment(of: [grown], timeout: 1)
    XCTAssertEqual(fixture.state.heights, [70])
    fixture.replaceDraft("Short")
    let shrunk = expectation(description: "shrink delivered")
    DispatchQueue.main.async { shrunk.fulfill() }
    await fulfillment(of: [shrunk], timeout: 1)
    XCTAssertEqual(fixture.state.heights, [70, 19])
  }

  func testQueuedHeightNotificationCannotCallDismantledEditor() async throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.replaceDraft(String(repeating: "Draft\n", count: 20))
    NativePromptEditor.dismantleNSView(fixture.scroll, coordinator: fixture.coordinator)
    let drained = expectation(description: "main queue drained after teardown")
    DispatchQueue.main.async { drained.fulfill() }
    await fulfillment(of: [drained], timeout: 1)
    XCTAssertTrue(fixture.state.heights.isEmpty)
    XCTAssertEqual(fixture.state.editing.last, false)
    XCTAssertNil(fixture.text.delegate)
  }

  func testDeferredHeightNotificationsCoalesceToLatestDraft() async throws {
    let fixture = try DraftFixture(limit: 70)
    fixture.replaceDraft(String(repeating: "Draft\n", count: 20))
    fixture.replaceDraft("Short")
    let drained = expectation(description: "latest height delivered")
    DispatchQueue.main.async { drained.fulfill() }
    await fulfillment(of: [drained], timeout: 1)
    XCTAssertTrue(fixture.state.heights.isEmpty)
    XCTAssertEqual(fixture.scroll.visibleEditorHeight, 19)
  }

  private func keyEvent(keyCode: UInt16, character: String,
                        modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
      timestamp: 0, windowNumber: 0, context: nil, characters: character,
      charactersIgnoringModifiers: character, isARepeat: false, keyCode: keyCode)!
  }
}

@MainActor
private final class DraftState {
  var text = ""
  var submissions = 0
  var dismissals = 0
  var heights: [CGFloat] = []
  var editing: [Bool] = []
}

@MainActor
private final class DraftFixture {
  let state: DraftState
  let editor: NativePromptEditor
  let coordinator: NativePromptEditor.Coordinator
  let scroll: NativePromptScrollView
  let text: NativePromptTextView
  let window: NotchPanel

  init(limit: CGFloat) throws {
    let state = DraftState()
    self.state = state
    editor = NativePromptEditor(text: Binding(get: { state.text }, set: { state.text = $0 }),
      onSubmit: { state.submissions += 1 }, onDismiss: { state.dismissals += 1 },
      onEditingChanged: { state.editing.append($0) }, maximumHeight: limit,
      onHeightChanged: { state.heights.append($0) })
    coordinator = editor.makeCoordinator()
    scroll = editor.makeScrollView(coordinator: coordinator)
    scroll.setFrameSize(NSSize(width: 240, height: 70))
    text = try XCTUnwrap(scroll.documentView as? NativePromptTextView)
    window = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 70),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window.allowsKeyInteraction = true
    window.contentView = scroll
    window.makeFirstResponder(text)
    scroll.refreshDocument()
  }

  func replaceDraft(_ draft: String) {
    state.text = draft
    editor.updateScrollView(scroll, coordinator: coordinator)
  }
}
