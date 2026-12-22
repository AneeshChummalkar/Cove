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
  func testRapidResizesUseCurrentBoundsAndFinishAtExactTarget() throws {
    let parent = NSView(frame: NSRect(x: 0, y: 0, width: 188, height: 46))
    parent.wantsLayer = true
    let border = ThinkingBorderView(frame: parent.bounds)
    parent.addSubview(border)
    border.updateFromCurrentBounds()
    border.setTone(.idle)

    // Include reversals and sub-point steps that previously fell below the
    // perimeter-change threshold, followed by the exact settled frame.
    for size in [NSSize(width: 438, height: 76), NSSize(width: 280, height: 58),
                 NSSize(width: 280.1, height: 58), NSSize(width: 188, height: 46),
                 NSSize(width: 438, height: 76)] {
      parent.setFrameSize(size)
      parent.layer?.cornerRadius = size.height / 2
      border.frame = parent.bounds
      border.updateFromCurrentBounds()

      XCTAssertEqual(border.layer?.cornerRadius, size.height / 2)
      XCTAssertTrue(border.hasActiveOrbitAnimation)
      for container in try XCTUnwrap(border.layer?.sublayers) {
        XCTAssertEqual(container.frame, border.bounds)
        for case let segment as CAShapeLayer in container.sublayers ?? [] {
          XCTAssertEqual(segment.frame, border.bounds)
          let path = try XCTUnwrap(segment.path)
          XCTAssertEqual(path.boundingBoxOfPath, border.bounds.insetBy(
            dx: segment.lineWidth / 2, dy: segment.lineWidth / 2
          ))
          let dash = try XCTUnwrap(segment.lineDashPattern)
          let perimeter = dash.reduce(CGFloat.zero) { $0 + CGFloat($1.doubleValue) }
          let orbit = try XCTUnwrap(segment.animation(forKey: "thinkingBorderOrbit") as? CABasicAnimation)
          let from = try XCTUnwrap(orbit.fromValue as? NSNumber).doubleValue
          let to = try XCTUnwrap(orbit.toValue as? NSNumber).doubleValue
          XCTAssertEqual(from - to, Double(perimeter), accuracy: 0.0001)
          border.updateFromCurrentBounds()
          let unchanged = try XCTUnwrap(segment.animation(forKey: "thinkingBorderOrbit"))
          XCTAssertEqual(unchanged.beginTime, orbit.beginTime)
        }
      }
    }
  }

  @MainActor
  private func makeBorder(width: CGFloat, height: CGFloat) -> ThinkingBorderView {
    let parent = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    parent.wantsLayer = true
    parent.layer?.cornerRadius = height / 2
    let border = ThinkingBorderView(frame: parent.bounds)
    parent.addSubview(border)
    border.updateFromCurrentBounds()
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
