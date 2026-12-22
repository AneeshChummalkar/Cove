import AppKit
import QuartzCore

enum ThinkingBorderTone: Equatable {
  case idle
  case blue
  case green
  case yellow
  case red

  var usesFourColorIdentity: Bool { self == .idle }

  var color: NSColor {
    switch self {
    case .idle:
      return NSColor(srgbRed: 0.30, green: 0.62, blue: 1.00, alpha: 1)
    case .blue:
      return NSColor(srgbRed: 0.30, green: 0.62, blue: 1.00, alpha: 1)
    case .green:
      return NSColor(srgbRed: 0.30, green: 0.82, blue: 0.55, alpha: 1)
    case .yellow:
      return NSColor(srgbRed: 0.96, green: 0.76, blue: 0.30, alpha: 1)
    case .red:
      return NSColor(srgbRed: 1.00, green: 0.38, blue: 0.36, alpha: 1)
    }
  }
}

enum ThinkingBorderRenderMode: Equatable {
  case hidden
  case orbitingFourColorIdentity
  case solid(ThinkingBorderTone)
}

final class ThinkingBorderView: NSView {
  private static let segmentCount = 32
  private let bloomContainerLayer = CALayer()
  private var bloomSegmentLayers: [CAShapeLayer] = []
  private let highlightContainerLayer = CALayer()
  private var highlightSegmentLayers: [CAShapeLayer] = []
  private var tone: ThinkingBorderTone?
  private var bloomPerimeter: CGFloat = 0
  private var highlightPerimeter: CGFloat = 0
  private var renderedBounds: CGRect?
  private var renderedCornerRadius: CGFloat?
  private var orbitEpoch: CFTimeInterval?
  private(set) var renderMode: ThinkingBorderRenderMode = .hidden
  private(set) var renderedHighlightColors: [NSColor] = []

  var hasActiveOrbitAnimation: Bool {
    let segmentLayers = bloomSegmentLayers + highlightSegmentLayers
    return !segmentLayers.isEmpty && segmentLayers.allSatisfy {
      $0.animation(forKey: "thinkingBorderOrbit") != nil
    }
  }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configureLayers()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configureLayers()
  }

  override func layout() {
    super.layout()
    updateFromCurrentBounds()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  func updateFromCurrentBounds() {
    // The panel spring updates real view frames on every tick. Presentation
    // layers can still describe the preceding transaction, including at rest.
    updateLayerGeometry(notchBounds: bounds)
  }

  func setTone(_ nextTone: ThinkingBorderTone?) {
    guard tone != nextTone else {
      if nextTone == .idle {
        startOrbitingIfNeeded()
      }
      return
    }
    tone = nextTone

    if let nextTone {
      updateColors(for: nextTone)
      if nextTone.usesFourColorIdentity {
        renderMode = .orbitingFourColorIdentity
        startOrbitingIfNeeded()
      } else {
        renderMode = .solid(nextTone)
        stopOrbiting()
      }
    } else {
      renderMode = .hidden
      stopOrbiting()
    }

    let targetOpacity: Float = nextTone == nil ? 0 : 1
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = layer?.presentation()?.opacity ?? layer?.opacity ?? 0
    fade.toValue = targetOpacity
    fade.duration = nextTone == nil ? 0.38 : 0.24
    fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

    layer?.opacity = targetOpacity
    layer?.add(fade, forKey: "thinkingBorderFade")
  }

  private func configureLayers() {
    wantsLayer = true
    layer?.opacity = 0
    layer?.masksToBounds = true

    configureContainer(bloomContainerLayer)
    bloomContainerLayer.opacity = 0.42
    bloomContainerLayer.shadowOpacity = 0.55
    bloomContainerLayer.shadowRadius = 4
    bloomContainerLayer.shadowOffset = .zero
    bloomSegmentLayers = makeSegmentLayers(in: bloomContainerLayer)

    configureContainer(highlightContainerLayer)
    highlightContainerLayer.opacity = 0.96
    highlightSegmentLayers = makeSegmentLayers(in: highlightContainerLayer)

    layer?.addSublayer(bloomContainerLayer)
    layer?.addSublayer(highlightContainerLayer)
  }

  private func configureContainer(_ container: CALayer) {
    container.masksToBounds = false
  }

  private func makeSegmentLayers(in container: CALayer) -> [CAShapeLayer] {
    (0..<Self.segmentCount).map { _ in
      let segment = CAShapeLayer()
      segment.fillColor = NSColor.clear.cgColor
      segment.lineCap = .butt
      segment.lineJoin = .round
      container.addSublayer(segment)
      return segment
    }
  }

  private func updateColors(for tone: ThinkingBorderTone) {
    if tone.usesFourColorIdentity {
      // These palettes are applied along the rounded path, rather than by angle
      // from its center, so every color remains visible at every capsule width.
      let bloomStops = [
        ThinkingBorderTone.blue.color.withAlphaComponent(0.58),
        ThinkingBorderTone.green.color.withAlphaComponent(0.44),
        ThinkingBorderTone.yellow.color.withAlphaComponent(0.32),
        ThinkingBorderTone.red.color.withAlphaComponent(0.44),
        ThinkingBorderTone.blue.color.withAlphaComponent(0.58)
      ]
      let highlightStops = [
        ThinkingBorderTone.blue.color.withAlphaComponent(0.98),
        ThinkingBorderTone.green.color.withAlphaComponent(0.92),
        ThinkingBorderTone.yellow.color.withAlphaComponent(0.78),
        ThinkingBorderTone.red.color.withAlphaComponent(0.92),
        ThinkingBorderTone.blue.color.withAlphaComponent(0.98)
      ]
      let bloomColors = interpolatedPalette(stops: bloomStops)
      let highlightColors = interpolatedPalette(stops: highlightStops)

      renderedHighlightColors = highlightColors
      bloomContainerLayer.shadowColor = NSColor.white.withAlphaComponent(0.28).cgColor
      apply(colors: bloomColors, to: bloomSegmentLayers)
      apply(colors: highlightColors, to: highlightSegmentLayers)
      return
    }

    let color = tone.color
    let bloomColors = Array(
      repeating: color.withAlphaComponent(0.58),
      count: Self.segmentCount
    )
    let highlightColors = Array(
      repeating: color.withAlphaComponent(0.96),
      count: Self.segmentCount
    )

    renderedHighlightColors = highlightColors
    bloomContainerLayer.shadowColor = color.cgColor
    apply(colors: bloomColors, to: bloomSegmentLayers)
    apply(colors: highlightColors, to: highlightSegmentLayers)
  }

  private func interpolatedPalette(stops: [NSColor]) -> [NSColor] {
    (0..<Self.segmentCount).map { index in
      let position = CGFloat(index) / CGFloat(Self.segmentCount)
      let scaledPosition = position * CGFloat(stops.count - 1)
      let lowerIndex = min(Int(scaledPosition), stops.count - 2)
      let fraction = scaledPosition - CGFloat(lowerIndex)
      return stops[lowerIndex].blended(
        withFraction: fraction,
        of: stops[lowerIndex + 1]
      ) ?? stops[lowerIndex]
    }
  }

  private func apply(colors: [NSColor], to segmentLayers: [CAShapeLayer]) {
    for (segmentLayer, color) in zip(segmentLayers, colors) {
      segmentLayer.strokeColor = color.cgColor
    }
  }

  private func updateLayerGeometry(notchBounds: CGRect) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }

    let currentCornerRadius = superview?.layer?.cornerRadius
      ?? min(notchBounds.width, notchBounds.height) / 2
    let cornerRadius = min(
      currentCornerRadius,
      min(notchBounds.width, notchBounds.height) / 2
    )
    guard renderedBounds != notchBounds || renderedCornerRadius != cornerRadius else { return }
    renderedBounds = notchBounds
    renderedCornerRadius = cornerRadius

    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous
    bloomContainerLayer.frame = notchBounds
    highlightContainerLayer.frame = notchBounds

    let bloomWidth: CGFloat = 2.8
    let highlightWidth: CGFloat = 1.05
    let bloomRadius = max(0, cornerRadius - bloomWidth / 2)
    let bloomRect = notchBounds.insetBy(dx: bloomWidth / 2, dy: bloomWidth / 2)
    let bloomPath = CGPath(
      roundedRect: bloomRect,
      cornerWidth: bloomRadius,
      cornerHeight: bloomRadius,
      transform: nil
    )
    let highlightRadius = max(0, cornerRadius - highlightWidth / 2)
    let highlightRect = notchBounds.insetBy(dx: highlightWidth / 2, dy: highlightWidth / 2)
    let highlightPath = CGPath(
      roundedRect: highlightRect,
      cornerWidth: highlightRadius,
      cornerHeight: highlightRadius,
      transform: nil
    )

    let nextBloomPerimeter = roundedRectPerimeter(rect: bloomRect, radius: bloomRadius)
    let nextHighlightPerimeter = roundedRectPerimeter(
      rect: highlightRect,
      radius: highlightRadius
    )
    bloomPerimeter = nextBloomPerimeter
    highlightPerimeter = nextHighlightPerimeter

    updateSegmentGeometry(
      bloomSegmentLayers,
      frame: notchBounds,
      path: bloomPath,
      lineWidth: bloomWidth,
      perimeter: bloomPerimeter
    )
    updateSegmentGeometry(
      highlightSegmentLayers,
      frame: notchBounds,
      path: highlightPath,
      lineWidth: highlightWidth,
      perimeter: highlightPerimeter
    )

    if renderMode == .orbitingFourColorIdentity {
      startOrbitingIfNeeded(forceRestart: true)
    }
  }

  private func roundedRectPerimeter(rect: CGRect, radius: CGFloat) -> CGFloat {
    guard rect.width > 0, rect.height > 0 else { return 0 }
    let constrainedRadius = min(radius, min(rect.width, rect.height) / 2)
    return 2 * (rect.width + rect.height - 4 * constrainedRadius)
      + 2 * .pi * constrainedRadius
  }

  private func updateSegmentGeometry(
    _ segmentLayers: [CAShapeLayer],
    frame: CGRect,
    path: CGPath,
    lineWidth: CGFloat,
    perimeter: CGFloat
  ) {
    guard perimeter > 0 else { return }
    let segmentLength = perimeter / CGFloat(Self.segmentCount)
    let overlap = min(0.25, segmentLength / 4)
    let gapLength = max(0.01, perimeter - segmentLength - overlap)

    for (index, segmentLayer) in segmentLayers.enumerated() {
      segmentLayer.frame = frame
      segmentLayer.path = path
      segmentLayer.lineWidth = lineWidth
      segmentLayer.lineDashPattern = [
        NSNumber(value: Double(segmentLength + overlap)),
        NSNumber(value: Double(gapLength))
      ]
      segmentLayer.lineDashPhase = -CGFloat(index) * segmentLength
    }
  }

  private func startOrbitingIfNeeded(forceRestart: Bool = false) {
    let segmentLayers = bloomSegmentLayers + highlightSegmentLayers
    guard forceRestart || segmentLayers.contains(where: {
      $0.animation(forKey: "thinkingBorderOrbit") == nil
    }) else { return }
    guard bloomPerimeter > 0, highlightPerimeter > 0 else { return }

    let mediaTime = CACurrentMediaTime()
    let epoch = orbitEpoch ?? mediaTime
    orbitEpoch = epoch
    removeOrbitAnimations()
    let orbitProgress = CGFloat(
      (mediaTime - epoch).truncatingRemainder(dividingBy: 2.8) / 2.8
    )
    addOrbitAnimations(
      to: bloomSegmentLayers,
      perimeter: bloomPerimeter,
      mediaTime: mediaTime,
      progress: orbitProgress
    )
    addOrbitAnimations(
      to: highlightSegmentLayers,
      perimeter: highlightPerimeter,
      mediaTime: mediaTime,
      progress: orbitProgress
    )
  }

  private func addOrbitAnimations(
    to segmentLayers: [CAShapeLayer],
    perimeter: CGFloat,
    mediaTime: CFTimeInterval,
    progress: CGFloat
  ) {
    let segmentLength = perimeter / CGFloat(Self.segmentCount)
    for (index, segmentLayer) in segmentLayers.enumerated() {
      let basePhase = -CGFloat(index) * segmentLength
      segmentLayer.lineDashPhase = basePhase
      let orbit = CABasicAnimation(keyPath: "lineDashPhase")
      let currentPhase = basePhase - perimeter * progress
      orbit.fromValue = currentPhase
      orbit.toValue = currentPhase - perimeter
      orbit.duration = 2.8
      orbit.repeatCount = .infinity
      orbit.timingFunction = CAMediaTimingFunction(name: .linear)
      orbit.isRemovedOnCompletion = false
      orbit.beginTime = segmentLayer.convertTime(mediaTime, from: nil)
      segmentLayer.add(orbit, forKey: "thinkingBorderOrbit")
    }
  }

  private func stopOrbiting() {
    orbitEpoch = nil
    removeOrbitAnimations()
  }

  private func removeOrbitAnimations() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for segmentLayer in bloomSegmentLayers + highlightSegmentLayers {
      segmentLayer.removeAnimation(forKey: "thinkingBorderOrbit")
    }
    CATransaction.commit()
  }
}
