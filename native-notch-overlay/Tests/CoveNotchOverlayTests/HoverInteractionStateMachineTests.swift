import CoreGraphics
import XCTest
@testable import CoveNotchOverlay

final class HoverInteractionStateMachineTests: XCTestCase {
  private let regions = HoverInteractionRegions(
    compactFrame: CGRect(x: 40, y: 80, width: 20, height: 20),
    expandedFrame: CGRect(x: 20, y: 50, width: 60, height: 50),
    screenFrame: CGRect(x: 0, y: 0, width: 100, height: 120),
    slop: 5
  )

  func testEnterNotchExpandsOnce() {
    var machine = HoverInteractionStateMachine()
    XCTAssertEqual(machine.update(sample(50, 90, time: 0)), .expand)
    XCTAssertEqual(machine.update(sample(50, 90, time: 0.05)), .none)
    XCTAssertEqual(machine.phase, .expanding)
  }

  func testStationaryPointerNeverOscillates() {
    var machine = expandedMachine()
    for tick in 0..<20 {
      XCTAssertEqual(machine.update(sample(50, 90, time: Double(tick) * 0.05)), .none)
      XCTAssertEqual(machine.phase, .expanded)
    }
  }

  func testMovementTowardExpandedBoundaryRemainsExpanded() {
    var machine = expandedMachine()
    XCTAssertEqual(machine.update(sample(19, 70, time: 1)), .none)
    XCTAssertEqual(machine.phase, .expanded)
  }

  func testScreenEdgeBridgeKeepsBoundaryPointerStable() {
    var machine = expandedMachine()
    for tick in 0..<20 {
      XCTAssertEqual(machine.update(sample(50, 119, time: Double(tick) * 0.05)), .none)
      XCTAssertEqual(machine.phase, .expanded)
    }
  }

  func testActualLeaveCollapsesOnlyAfterDelay() {
    var machine = expandedMachine()
    XCTAssertEqual(machine.update(sample(0, 0, time: 1)), .none)
    XCTAssertEqual(machine.phase, .collapsePending(since: 1))
    XCTAssertEqual(machine.update(sample(0, 0, time: 1.10)), .none)
    XCTAssertEqual(machine.update(sample(0, 0, time: 1.15)), .collapse)
    XCTAssertEqual(machine.phase, .collapsing)
  }

  func testRapidEnterExitDoesNotImmediatelyCollapse() {
    var machine = HoverInteractionStateMachine()
    XCTAssertEqual(machine.update(sample(50, 90, time: 0)), .expand)
    XCTAssertEqual(machine.update(sample(0, 0, time: 0.02)), .none)
    XCTAssertEqual(machine.update(sample(50, 90, time: 0.06)), .none)
    XCTAssertTrue(machine.keepsOverlayExpanded)
  }

  func testReentryDuringCollapseRestartsExpansion() {
    var machine = expandedMachine()
    _ = machine.update(sample(0, 0, time: 1))
    XCTAssertEqual(machine.update(sample(0, 0, time: 1.2)), .collapse)
    XCTAssertEqual(machine.update(sample(50, 90, time: 1.21)), .expand)
    XCTAssertEqual(machine.phase, .expanding)
  }

  func testLeaveDuringExpansionUsesSameCollapseDelay() {
    var machine = HoverInteractionStateMachine()
    _ = machine.update(sample(50, 90, time: 0))
    XCTAssertEqual(machine.update(sample(0, 0, time: 0.01)), .none)
    XCTAssertEqual(machine.update(sample(0, 0, time: 0.10)), .none)
    XCTAssertEqual(machine.update(sample(0, 0, time: 0.16)), .collapse)
  }

  func testAnimationMovementCannotChangeFixedInteractionGeometry() {
    var machine = expandedMachine()
    let boundary = sample(18, 110, time: 1)
    XCTAssertTrue(regions.retention.contains(boundary.pointer))
    XCTAssertEqual(machine.update(boundary), .none)
    machine.animationDidSettle(expanded: true)
    XCTAssertEqual(machine.update(sample(18, 110, time: 1.1)), .none)
    XCTAssertEqual(machine.phase, .expanded)
  }

  private func expandedMachine() -> HoverInteractionStateMachine {
    var machine = HoverInteractionStateMachine()
    _ = machine.update(sample(50, 90, time: 0))
    machine.animationDidSettle(expanded: true)
    return machine
  }

  private func sample(
    _ x: CGFloat,
    _ y: CGFloat,
    time: TimeInterval,
    pinned: Bool = false,
    canActivate: Bool = true
  ) -> HoverInteractionSample {
    HoverInteractionSample(
      pointer: CGPoint(x: x, y: y),
      regions: regions,
      isPinned: pinned,
      canActivate: canActivate,
      time: time
    )
  }
}
