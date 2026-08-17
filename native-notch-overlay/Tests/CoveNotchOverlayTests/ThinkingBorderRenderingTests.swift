import AppKit
import XCTest
@testable import CoveNotchOverlay

final class ThinkingBorderRenderingTests: XCTestCase {
  @MainActor
  func testIdleRendersAllFourIdentityColorsAndOrbitsAtWideNotchWidth() {
    let border = makeBorder(width: 438, height: 76)

    border.setTone(.idle)

    XCTAssertEqual(border.renderMode, .orbitingFourColorIdentity)
    XCTAssertTrue(border.hasActiveOrbitAnimation)
    XCTAssertEqual(border.renderedHighlightColors.count, 32)
    assertColor(border.renderedHighlightColors[0], matches: .blue)
    assertColor(border.renderedHighlightColors[8], matches: .green)
    assertColor(border.renderedHighlightColors[16], matches: .yellow)
    assertColor(border.renderedHighlightColors[24], matches: .red)
  }

  @MainActor
  func testSemanticStatesRenderOneColorAroundWholeBorderWithoutOrbiting() {
    let border = makeBorder(width: 438, height: 76)

    for tone in [ThinkingBorderTone.blue, .yellow, .green, .red] {
      border.setTone(tone)

      XCTAssertEqual(border.renderMode, .solid(tone))
      XCTAssertFalse(border.hasActiveOrbitAnimation)
      XCTAssertEqual(border.renderedHighlightColors.count, 32)
      for color in border.renderedHighlightColors {
        assertColor(color, matches: tone)
        XCTAssertEqual(color.alphaComponent, 0.96, accuracy: 0.001)
      }
    }
  }

  @MainActor
  func testCompletionResetRestoresFourColorOrbit() {
    let border = makeBorder(width: 188, height: 46)
    border.setTone(.green)
    XCTAssertFalse(border.hasActiveOrbitAnimation)

    border.setTone(.idle)

    XCTAssertEqual(border.renderMode, .orbitingFourColorIdentity)
    XCTAssertTrue(border.hasActiveOrbitAnimation)
    assertColor(border.renderedHighlightColors[0], matches: .blue)
    assertColor(border.renderedHighlightColors[8], matches: .green)
    assertColor(border.renderedHighlightColors[16], matches: .yellow)
    assertColor(border.renderedHighlightColors[24], matches: .red)
  }

  @MainActor
  func testHiddenBorderStopsOrbiting() {
    let border = makeBorder(width: 188, height: 46)
    border.setTone(.idle)
    XCTAssertTrue(border.hasActiveOrbitAnimation)

    border.setTone(nil)

    XCTAssertEqual(border.renderMode, .hidden)
    XCTAssertFalse(border.hasActiveOrbitAnimation)
  }

  @MainActor
  private func makeBorder(width: CGFloat, height: CGFloat) -> ThinkingBorderView {
    let parent = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    parent.wantsLayer = true
    parent.layer?.cornerRadius = height / 2
    let border = ThinkingBorderView(frame: parent.bounds)
    parent.addSubview(border)
    border.updateFromCurrentPresentationBounds()
    return border
  }

  private func assertColor(
    _ actual: NSColor,
    matches tone: ThinkingBorderTone,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    guard
      let actual = actual.usingColorSpace(.sRGB),
      let expected = tone.color.usingColorSpace(.sRGB)
    else {
      XCTFail("Expected sRGB colors", file: file, line: line)
      return
    }

    XCTAssertEqual(actual.redComponent, expected.redComponent, accuracy: 0.001, file: file, line: line)
    XCTAssertEqual(actual.greenComponent, expected.greenComponent, accuracy: 0.001, file: file, line: line)
    XCTAssertEqual(actual.blueComponent, expected.blueComponent, accuracy: 0.001, file: file, line: line)
  }
}
