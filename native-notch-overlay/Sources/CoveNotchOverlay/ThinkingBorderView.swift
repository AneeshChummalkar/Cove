import AppKit
import QuartzCore

enum ThinkingBorderTone: Equatable {
  case idle
  case blue
  case green
  case yellow
  case red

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

final class ThinkingBorderView: NSView {
  private let bloomContainerLayer = CALayer()
  private let bloomLayer = CAGradientLayer()
  private let bloomMaskLayer = CAShapeLayer()
  private let highlightContainerLayer = CALayer()
  private let highlightLayer = CAGradientLayer()
  private let highlightMaskLayer = CAShapeLayer()
  private var tone: ThinkingBorderTone?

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
    updateFromCurrentPresentationBounds()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  func updateFromCurrentPresentationBounds() {
    let currentBounds = layer?.presentation()?.bounds ?? bounds
    updateLayerGeometry(notchBounds: currentBounds)
  }

  func setTone(_ nextTone: ThinkingBorderTone?) {
    guard tone != nextTone else { return }
    tone = nextTone

    if let nextTone {
      updateColors(for: nextTone)
      startOrbitingIfNeeded()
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

    configureContainer(bloomContainerLayer, mask: bloomMaskLayer)
    configureGradient(bloomLayer)
    bloomContainerLayer.opacity = 0.42
    bloomContainerLayer.shadowOpacity = 0.55
    bloomContainerLayer.shadowRadius = 4
    bloomContainerLayer.shadowOffset = .zero
    bloomContainerLayer.addSublayer(bloomLayer)

    configureContainer(highlightContainerLayer, mask: highlightMaskLayer)
    configureGradient(highlightLayer)
    highlightContainerLayer.opacity = 0.96
    highlightContainerLayer.addSublayer(highlightLayer)

    layer?.addSublayer(bloomContainerLayer)
    layer?.addSublayer(highlightContainerLayer)
  }

  private func configureContainer(_ container: CALayer, mask: CAShapeLayer) {
    container.mask = mask
    container.masksToBounds = false
  }

  private func configureGradient(_ gradient: CAGradientLayer) {
    gradient.type = .conic
    gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
    gradient.endPoint = CGPoint(x: 0.5, y: 0)
    gradient.locations = [0, 0.50, 0.72, 0.86, 1]
  }

  private func updateColors(for tone: ThinkingBorderTone) {
    if tone == .idle {
      let colors = [
        ThinkingBorderTone.blue.color.withAlphaComponent(0.42).cgColor,
        ThinkingBorderTone.green.color.withAlphaComponent(0.36).cgColor,
        ThinkingBorderTone.yellow.color.withAlphaComponent(0.34).cgColor,
        ThinkingBorderTone.red.color.withAlphaComponent(0.36).cgColor,
        ThinkingBorderTone.blue.color.withAlphaComponent(0.42).cgColor
      ]
      bloomLayer.colors = colors
      bloomLayer.locations = [0, 0.25, 0.50, 0.75, 1]
      bloomContainerLayer.shadowColor = NSColor.white.withAlphaComponent(0.28).cgColor
      highlightLayer.colors = colors
      highlightLayer.locations = [0, 0.25, 0.50, 0.75, 1]
      return
    }

    let color = tone.color
    let clear = color.withAlphaComponent(0).cgColor
    let soft = color.withAlphaComponent(0.12).cgColor
    let medium = color.withAlphaComponent(0.46).cgColor
    let bright = color.withAlphaComponent(0.96).cgColor
    let colors = [clear, soft, medium, bright, clear]

    bloomLayer.colors = colors
    bloomLayer.locations = [0, 0.50, 0.72, 0.86, 1]
    bloomContainerLayer.shadowColor = color.cgColor
    highlightLayer.colors = colors
    highlightLayer.locations = [0, 0.50, 0.72, 0.86, 1]
  }

  private func updateLayerGeometry(notchBounds: CGRect) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }

    let presentationBounds = bounds
    let presentationCornerRadius = superview?.layer?.presentation()?.cornerRadius
      ?? superview?.layer?.cornerRadius
      ?? min(notchBounds.width, notchBounds.height) / 2
    let cornerRadius = min(
      presentationCornerRadius,
      min(notchBounds.width, notchBounds.height) / 2
    )
    layer?.cornerRadius = cornerRadius
    layer?.cornerCurve = .continuous
    bloomContainerLayer.frame = presentationBounds
    highlightContainerLayer.frame = presentationBounds

    let gradientSize = max(presentationBounds.width, presentationBounds.height) * 1.45
    let gradientBounds = CGRect(
      x: 0,
      y: 0,
      width: gradientSize,
      height: gradientSize
    )
    let gradientPosition = CGPoint(
      x: presentationBounds.midX,
      y: presentationBounds.midY
    )
    bloomLayer.bounds = gradientBounds
    bloomLayer.position = gradientPosition
    highlightLayer.bounds = gradientBounds
    highlightLayer.position = gradientPosition

    let bloomWidth: CGFloat = 2.8
    let highlightWidth: CGFloat = 1.05
    let bloomPath = CGPath(
      roundedRect: notchBounds.insetBy(dx: bloomWidth / 2, dy: bloomWidth / 2),
      cornerWidth: max(0, cornerRadius - bloomWidth / 2),
      cornerHeight: max(0, cornerRadius - bloomWidth / 2),
      transform: nil
    )
    let highlightPath = CGPath(
      roundedRect: notchBounds.insetBy(dx: highlightWidth / 2, dy: highlightWidth / 2),
      cornerWidth: max(0, cornerRadius - highlightWidth / 2),
      cornerHeight: max(0, cornerRadius - highlightWidth / 2),
      transform: nil
    )

    bloomMaskLayer.frame = presentationBounds
    bloomMaskLayer.path = bloomPath
    bloomMaskLayer.fillColor = NSColor.clear.cgColor
    bloomMaskLayer.strokeColor = NSColor.white.cgColor
    bloomMaskLayer.lineJoin = .round
    bloomMaskLayer.lineWidth = bloomWidth

    highlightMaskLayer.frame = presentationBounds
    highlightMaskLayer.path = highlightPath
    highlightMaskLayer.fillColor = NSColor.clear.cgColor
    highlightMaskLayer.strokeColor = NSColor.white.cgColor
    highlightMaskLayer.lineJoin = .round
    highlightMaskLayer.lineWidth = highlightWidth
  }

  private func startOrbitingIfNeeded() {
    for gradientLayer in [bloomLayer, highlightLayer]
    where gradientLayer.animation(forKey: "thinkingBorderOrbit") == nil {
      let orbit = CABasicAnimation(keyPath: "transform.rotation.z")
      orbit.fromValue = 0
      orbit.toValue = CGFloat.pi * 2
      orbit.duration = 2.8
      orbit.repeatCount = .infinity
      orbit.timingFunction = CAMediaTimingFunction(name: .linear)
      orbit.isRemovedOnCompletion = false
      gradientLayer.add(orbit, forKey: "thinkingBorderOrbit")
    }
  }
}
