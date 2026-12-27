import AppKit

/// Display-only state: never touches the editor's text storage or selection.
struct PromptPlaceholderSequence {
  static let phrases = ["Control computer", "Manage tasks", "Ask a question"]
  static let holdDuration: TimeInterval = 4
  static let deletionInterval: TimeInterval = 0.04
  static let typingInterval: TimeInterval = 0.07

  private enum Phase { case holding, deleting, typing }
  private var phase = Phase.holding
  private var phraseIndex = 0
  private var elapsed: TimeInterval = 0
  private(set) var text = phrases[0]

  mutating func reset() { self = Self() }

  mutating func advance(by interval: TimeInterval) {
    guard interval.isFinite, interval > 0 else { return }
    elapsed += interval
    while elapsed >= nextInterval {
      elapsed -= nextInterval
      switch phase {
      case .holding:
        phase = .deleting
      case .deleting:
        if !text.isEmpty { text.removeLast() }
        if text.isEmpty {
          phraseIndex = (phraseIndex + 1) % Self.phrases.count
          phase = .typing
        }
      case .typing:
        text = String(Self.phrases[phraseIndex].prefix(text.count + 1))
        if text == Self.phrases[phraseIndex] { phase = .holding }
      }
    }
  }

  private var nextInterval: TimeInterval {
    switch phase {
    case .holding: return Self.holdDuration
    case .deleting: return Self.deletionInterval
    case .typing: return Self.typingInterval
    }
  }
}

/// One cancellable main-run-loop timer per visible, idle placeholder.
/// No delayed callbacks survive focus, draft, visibility or reduced-motion changes.
final class PromptPlaceholderAnimator {
  private var sequence = PromptPlaceholderSequence()
  private var timer: Timer?
  private var previousTime: TimeInterval = 0
  private var eligible = false
  private var accessibilityObserver: NSObjectProtocol?
  var onChange: ((String) -> Void)?
  var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  private(set) var text = PromptPlaceholderSequence.phrases[0]
  var isRunning: Bool { timer != nil }

  init() {
    accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
      object: nil, queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      self.setEligible(self.eligible, reset: true)
    }
  }

  func setEligible(_ value: Bool, reset: Bool = false) {
    let shouldRun = value && !reduceMotion()
    guard reset || eligible != value || isRunning != shouldRun else { return }
    eligible = value
    stop()
    sequence.reset()
    publish()
    guard shouldRun else { return }
    previousTime = ProcessInfo.processInfo.systemUptime
    let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
      guard let self else { return }
      guard !self.reduceMotion() else {
        self.setEligible(self.eligible, reset: true)
        return
      }
      let now = ProcessInfo.processInfo.systemUptime
      // Do not fast-forward through phrases after sleep or a blocked run loop.
      self.sequence.advance(by: min(0.25, max(0, now - self.previousTime)))
      self.previousTime = now
      self.publish()
    }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func publish() {
    text = sequence.text
    onChange?(text)
  }

  private func stop() { timer?.invalidate(); timer = nil }
  deinit {
    timer?.invalidate()
    if let accessibilityObserver {
      NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver)
    }
  }
}

final class PromptPlaceholderLabel: NSTextField {
  private let placeholder = PromptPlaceholderAnimator()
  private var animationEnabled = false

  func setAnimationEnabled(_ enabled: Bool) {
    self.animationEnabled = enabled
    placeholder.onChange = { [weak self] text in self?.stringValue = text }
    placeholder.setEligible(enabled && window != nil && !isHiddenOrHasHiddenAncestor)
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    setAnimationEnabled(animationEnabled)
  }

  override func viewDidHide() {
    super.viewDidHide()
    setAnimationEnabled(animationEnabled)
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    setAnimationEnabled(animationEnabled)
  }
}
