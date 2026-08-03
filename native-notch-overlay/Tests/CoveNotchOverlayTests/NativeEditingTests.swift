import AppKit
import XCTest
@testable import CoveNotchOverlay

final class NativeEditingTests: XCTestCase {
  func testNotchPanelRoutesEditingKeyEquivalentsToFirstResponder() {
    let panel = NotchPanel(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 80),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.allowsKeyInteraction = true

    let responder = EditingActionView()
    panel.contentView = responder
    XCTAssertTrue(panel.makeFirstResponder(responder))

    XCTAssertTrue(panel.performKeyEquivalent(with: keyEvent("c", keyCode: 8)))
    XCTAssertTrue(panel.performKeyEquivalent(with: keyEvent("v", keyCode: 9)))
    XCTAssertTrue(panel.performKeyEquivalent(with: keyEvent("x", keyCode: 7)))
    XCTAssertTrue(panel.performKeyEquivalent(with: keyEvent("a", keyCode: 0)))
    XCTAssertTrue(panel.performKeyEquivalent(with: keyEvent("z", keyCode: 6)))
    XCTAssertTrue(
      panel.performKeyEquivalent(
        with: keyEvent("z", keyCode: 6, modifiers: [.command, .shift])
      )
    )

    XCTAssertEqual(
      responder.actions,
      ["copy", "paste", "cut", "selectAll", "undo", "redo"]
    )
  }

  private func keyEvent(
    _ character: String,
    keyCode: UInt16,
    modifiers: NSEvent.ModifierFlags = [.command]
  ) -> NSEvent {
    NSEvent.keyEvent(
      with: .keyDown,
      location: .zero,
      modifierFlags: modifiers,
      timestamp: 0,
      windowNumber: 0,
      context: nil,
      characters: character,
      charactersIgnoringModifiers: character,
      isARepeat: false,
      keyCode: keyCode
    )!
  }
}

private final class EditingActionView: NSView {
  var actions: [String] = []

  override var acceptsFirstResponder: Bool { true }

  @objc func copy(_ sender: Any?) {
    actions.append("copy")
  }

  @objc func paste(_ sender: Any?) {
    actions.append("paste")
  }

  @objc func cut(_ sender: Any?) {
    actions.append("cut")
  }

  override func selectAll(_ sender: Any?) {
    actions.append("selectAll")
  }

  @objc func undo(_ sender: Any?) {
    actions.append("undo")
  }

  @objc func redo(_ sender: Any?) {
    actions.append("redo")
  }
}
