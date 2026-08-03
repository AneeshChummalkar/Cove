import AppKit
import QuartzCore

enum ThinkingBorderTone: Equatable {
  case blue
  case green
  case yellow
  case red

  var color: NSColor {
    switch self {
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
  private var cornerRadius: CGFloat = 0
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
    updateLayerGeometry()
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  func setCornerRadius(_ radius: CGFloat) {
    guard cornerRadius != radius else { return }
    cornerRadius = radius
    needsLayout = true
  }

  func setTone(_ nextTone: ThinkingBorderTone?) {
    guard tone != nextTone else { return }
    tone = nextTone

    if let nextTone {
      updateColors(for: nextTone.color)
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
    layer?.masksToBounds = false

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

  private func updateColors(for color: NSColor) {
    let clear = color.withAlphaComponent(0).cgColor
    let soft = color.withAlphaComponent(0.12).cgColor
    let medium = color.withAlphaComponent(0.46).cgColor
    let bright = color.withAlphaComponent(0.96).cgColor
    let colors = [clear, soft, medium, bright, clear]

    bloomLayer.colors = colors
    bloomContainerLayer.shadowColor = color.cgColor
    highlightLayer.colors = colors
  }

  private func updateLayerGeometry() {
    bloomContainerLayer.frame = bounds
    highlightContainerLayer.frame = bounds

    let gradientSize = max(bounds.width, bounds.height) * 1.45
    let gradientBounds = CGRect(
      x: 0,
      y: 0,
      width: gradientSize,
      height: gradientSize
    )
    let gradientPosition = CGPoint(x: bounds.midX, y: bounds.midY)
    bloomLayer.bounds = gradientBounds
    bloomLayer.position = gradientPosition
    highlightLayer.bounds = gradientBounds
    highlightLayer.position = gradientPosition

    let borderRect = bounds.insetBy(dx: 1, dy: 1)
    let path = CGPath(
      roundedRect: borderRect,
      cornerWidth: max(0, cornerRadius - 1),
      cornerHeight: max(0, cornerRadius - 1),
      transform: nil
    )

    bloomMaskLayer.frame = bounds
    bloomMaskLayer.path = path
    bloomMaskLayer.fillColor = NSColor.clear.cgColor
    bloomMaskLayer.strokeColor = NSColor.white.cgColor
    bloomMaskLayer.lineJoin = .round
    bloomMaskLayer.lineWidth = 2.2

    highlightMaskLayer.frame = bounds
    highlightMaskLayer.path = path
    highlightMaskLayer.fillColor = NSColor.clear.cgColor
    highlightMaskLayer.strokeColor = NSColor.white.cgColor
    highlightMaskLayer.lineJoin = .round
    highlightMaskLayer.lineWidth = 1.1
  }

  private func startOrbitingIfNeeded() {
    guard highlightLayer.animation(forKey: "thinkingBorderOrbit") == nil else { return }

    let orbit = CABasicAnimation(keyPath: "transform.rotation.z")
    orbit.fromValue = 0
    orbit.toValue = CGFloat.pi * 2
    orbit.duration = 2.8
    orbit.repeatCount = .infinity
    orbit.timingFunction = CAMediaTimingFunction(name: .linear)
    orbit.isRemovedOnCompletion = false

    bloomLayer.add(orbit, forKey: "thinkingBorderOrbit")
    highlightLayer.add(orbit, forKey: "thinkingBorderOrbit")
  }
}
