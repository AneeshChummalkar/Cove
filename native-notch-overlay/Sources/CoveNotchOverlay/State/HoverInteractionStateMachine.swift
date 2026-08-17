import CoreGraphics
import Foundation

enum HoverInteractionPhase: Equatable {
  case collapsed
  case expanding
  case expanded
  case collapsePending(since: TimeInterval)
  case collapsing
}

enum HoverInteractionCommand: Equatable {
  case none
  case expand
  case collapse
}

struct HoverInteractionSample {
  let pointer: CGPoint
  let regions: HoverInteractionRegions
  let isPinned: Bool
  let canActivate: Bool
  let time: TimeInterval
}

struct HoverInteractionRegions: Equatable {
  let activation: CGRect
  let retention: CGRect

  init(
    compactFrame: CGRect,
    expandedFrame: CGRect,
    screenFrame: CGRect,
    slop: CGFloat
  ) {
    let compact = Self.regionBridgedToScreenEdge(
      compactFrame.insetBy(dx: -slop, dy: -slop),
      screenFrame: screenFrame
    )
    let expanded = Self.regionBridgedToScreenEdge(
      expandedFrame.insetBy(dx: -slop, dy: -slop),
      screenFrame: screenFrame
    )
    activation = compact
    retention = compact.union(expanded)
  }

  private static func regionBridgedToScreenEdge(
    _ region: CGRect,
    screenFrame: CGRect
  ) -> CGRect {
    guard region.maxY <= screenFrame.maxY,
          region.maxY >= screenFrame.maxY - 80 else {
      return region
    }
    return CGRect(
      x: region.minX,
      y: region.minY,
      width: region.width,
      height: screenFrame.maxY - region.minY
    )
  }
}

struct HoverInteractionStateMachine {
  private(set) var phase: HoverInteractionPhase = .collapsed
  let collapseDelay: TimeInterval

  init(collapseDelay: TimeInterval = 0.14) {
    self.collapseDelay = collapseDelay
  }

  var keepsOverlayExpanded: Bool {
    switch phase {
    case .collapsed, .collapsing:
      return false
    case .expanding, .expanded, .collapsePending:
      return true
    }
  }

  mutating func update(_ sample: HoverInteractionSample) -> HoverInteractionCommand {
    if sample.isPinned {
      return requestExpansionIfNeeded()
    }

    let isInsideActivation = sample.regions.activation.contains(sample.pointer)
    let isInsideRetention = sample.regions.retention.contains(sample.pointer)

    switch phase {
    case .collapsed:
      guard sample.canActivate, isInsideActivation else { return .none }
      phase = .expanding
      return .expand

    case .expanding, .expanded:
      guard !isInsideRetention else { return .none }
      phase = .collapsePending(since: sample.time)
      return .none

    case .collapsePending(let since):
      if isInsideRetention {
        phase = .expanded
        return .none
      }
      guard sample.time - since >= collapseDelay else { return .none }
      phase = .collapsing
      return .collapse

    case .collapsing:
      guard sample.canActivate, isInsideActivation else { return .none }
      phase = .expanding
      return .expand
    }
  }

  mutating func animationDidSettle(expanded: Bool) {
    switch (phase, expanded) {
    case (.expanding, true):
      phase = .expanded
    case (.collapsing, false):
      phase = .collapsed
    default:
      break
    }
  }

  mutating func forceExpanded() -> HoverInteractionCommand {
    requestExpansionIfNeeded()
  }

  mutating func forceCollapsed() -> HoverInteractionCommand {
    guard phase != .collapsed else { return .none }
    phase = .collapsed
    return .collapse
  }

  private mutating func requestExpansionIfNeeded() -> HoverInteractionCommand {
    switch phase {
    case .collapsed, .collapsing:
      phase = .expanding
      return .expand
    case .collapsePending:
      phase = .expanded
      return .none
    case .expanding, .expanded:
      return .none
    }
  }
}
