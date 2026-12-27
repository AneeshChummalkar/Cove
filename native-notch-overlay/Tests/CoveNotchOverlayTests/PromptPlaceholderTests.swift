import AppKit
import SwiftUI
import XCTest
@testable import CoveNotchOverlay

@MainActor
final class PromptPlaceholderTests: XCTestCase {
  func testInitialPhraseHoldsThenDeletesAndTypesNextPhrase() {
    var sequence = PromptPlaceholderSequence()
    XCTAssertEqual(sequence.text, "Control computer")
    sequence.advance(by: 3.99)
    XCTAssertEqual(sequence.text, "Control computer")
    sequence.advance(by: 0.06)
    XCTAssertEqual(sequence.text, "Control compute")
    sequence.advance(by: 0.60)
    XCTAssertEqual(sequence.text, "")
    sequence.advance(by: 0.07)
    XCTAssertEqual(sequence.text, "M")
    sequence.advance(by: 0.77)
    XCTAssertEqual(sequence.text, "Manage tasks")
    sequence.advance(by: 3)
    XCTAssertEqual(sequence.text, "Manage tasks")
  }

  func testSequenceCyclesAndResetRestoresFullInitialHold() {
    var sequence = PromptPlaceholderSequence()
    var observed = Set<String>()
    for _ in 0..<2000 {
      sequence.advance(by: 0.01)
      observed.insert(sequence.text)
    }
    for phrase in PromptPlaceholderSequence.phrases { XCTAssertTrue(observed.contains(phrase)) }
    sequence.reset()
    sequence.advance(by: 3.9)
    XCTAssertEqual(sequence.text, "Control computer")
    sequence.advance(by: .nan)
    sequence.advance(by: -.infinity)
    XCTAssertEqual(sequence.text, "Control computer")
  }

  func testAnimatorStopsResetsAndDoesNotDuplicateTimerOnRepeatedUpdates() {
    let animator = PromptPlaceholderAnimator()
    animator.reduceMotion = { false }
    var publications = 0
    animator.onChange = { _ in publications += 1 }
    animator.setEligible(true)
    XCTAssertTrue(animator.isRunning)
    let initial = publications
    animator.setEligible(true)
    XCTAssertEqual(publications, initial)
    animator.setEligible(false)
    XCTAssertFalse(animator.isRunning)
    XCTAssertEqual(animator.text, "Control computer")
  }

  func testReducedMotionUsesStaticTextAndRuntimeChangesStopAnimation() {
    let animator = PromptPlaceholderAnimator()
    var reduced = false
    animator.reduceMotion = { reduced }
    animator.setEligible(true)
    XCTAssertTrue(animator.isRunning)
    reduced = true
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    XCTAssertFalse(animator.isRunning)
    XCTAssertEqual(animator.text, "Control computer")
    reduced = false
    NSWorkspace.shared.notificationCenter.post(
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    XCTAssertTrue(animator.isRunning)
    animator.setEligible(false)
  }

  func testFocusDraftAndDetachStopPlaceholderWithoutChangingEditorState() throws {
    var draft = ""
    let editor = NativePromptEditor(text: Binding(get: { draft }, set: { draft = $0 }),
      onSubmit: {}, onDismiss: {}, onEditingChanged: { _ in },
      maximumHeight: 70, onHeightChanged: { _ in })
    let coordinator = editor.makeCoordinator()
    let scroll = editor.makeScrollView(coordinator: coordinator)
    let text = try XCTUnwrap(scroll.documentView as? NativePromptTextView)
    text.placeholderAnimator.reduceMotion = { false }
    let window = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 70),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window.allowsKeyInteraction = true
    window.contentView = scroll
    XCTAssertTrue(window.makeFirstResponder(text))
    XCTAssertFalse(text.placeholderAnimator.isRunning)
    draft = "Draft stays intact\nsecond line"
    editor.updateScrollView(scroll, coordinator: coordinator)
    text.setSelectedRange(NSRange(location: 2, length: 4))
    let undoManager = text.undoManager
    window.makeFirstResponder(nil)
    text.refreshPlaceholder(reset: true)
    XCTAssertFalse(text.placeholderAnimator.isRunning)
    XCTAssertEqual(text.string, draft)
    XCTAssertEqual(text.selectedRange(), NSRange(location: 2, length: 4))
    XCTAssertTrue(text.undoManager === undoManager)
    XCTAssertEqual(text.accessibilityLabel(), "Control computer")
    draft = ""
    editor.updateScrollView(scroll, coordinator: coordinator)
    XCTAssertTrue(text.placeholderAnimator.isRunning)
    XCTAssertEqual(text.string, "")
    scroll.isHidden = true
    XCTAssertFalse(text.placeholderAnimator.isRunning)
    scroll.isHidden = false
    XCTAssertTrue(text.placeholderAnimator.isRunning)
    NativePromptEditor.dismantleNSView(scroll, coordinator: coordinator)
    XCTAssertFalse(text.placeholderAnimator.isRunning)
    window.contentView = nil
  }

  func testCapsuleHasCleanIdleIdentityAndNoDecorativeLightingView() {
    let capsule = CapsuleView(frame: NSRect(x: 0, y: 0, width: 188, height: 46))
    capsule.setState(.compact, animated: false)
    let labels = capsule.subviews.compactMap { $0 as? NSTextField }.map(\.stringValue)
    XCTAssertEqual(labels, ["Control computer"])
    XCTAssertFalse(capsule.subviews.contains { $0 is ThinkingBorderView })
    XCTAssertNotNil(capsule.settingsButton.image)
  }
}
