import AppKit
import Combine

final class ReplyPanel: NSPanel {
  var onDismiss: (() -> Void)?
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func cancelOperation(_ sender: Any?) { onDismiss?() }
}

/// A contextual output surface, not a second composer or an independent chat session.
@MainActor
final class ReplySurfaceController: NSObject, NSWindowDelegate {
  let presentation: ReplyPresentation
  private(set) var panel: ReplyPanel?
  private(set) var scrollView: ReplyTextScrollView?
  private var subscription: AnyCancellable?
  private var observers: [NSObjectProtocol] = []
  private let visibleFrame: @MainActor (NSWindow?) -> NSRect?
  private let orderFront: @MainActor (NSPanel) -> Void
  private var hasPlacement = false
  weak var anchorWindow: NSWindow? { didSet { relocate() } }

  init(presentation: ReplyPresentation,
       visibleFrame: @escaping @MainActor (NSWindow?) -> NSRect? = {
         ($0?.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
       },
       orderFront: @escaping @MainActor (NSPanel) -> Void = { $0.orderFront(nil) }) {
    self.presentation = presentation
    self.visibleFrame = visibleFrame
    self.orderFront = orderFront
    super.init()
    subscription = presentation.$entries.sink { [weak self] entries in
      self?.render(entries)
    }
    for name in [NSApplication.didChangeScreenParametersNotification,
                 NSWindow.didChangeScreenNotification, NSWindow.didMoveNotification] {
      observers.append(NotificationCenter.default.addObserver(
        forName: name, object: nil, queue: .main
      ) { [weak self] notification in
        // NotificationCenter's explicit main queue is the isolation boundary.
        MainActor.assumeIsolated {
          guard let self else { return }
          if notification.name == NSApplication.didChangeScreenParametersNotification
            || (notification.object as? NSWindow) === self.anchorWindow {
            self.relocate()
          }
        }
      })
    }
  }

  deinit { observers.forEach(NotificationCenter.default.removeObserver) }

  private func makePanel() {
    let panel = ReplyPanel(contentRect: .zero,
      styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.title = "COVE Reply"
    panel.isReleasedWhenClosed = false
    panel.isFloatingPanel = true
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    panel.delegate = self
    panel.onDismiss = { [weak self] in self?.dismiss() }
    let scroll = ReplyTextScrollView()
    scroll.textView.onDismiss = panel.onDismiss
    panel.contentView = scroll
    self.panel = panel
    scrollView = scroll
  }

  private func render(_ entries: [ReplyEntry]) {
    guard !entries.isEmpty else {
      hasPlacement = false
      scrollView?.show("") // New/dismissed submissions must not inherit old text/selection/scroll.
      panel?.orderOut(nil)
      return
    }
    if panel == nil { makePanel() }
    // @Published delivers before assignment; use the delivered value, not a stale store read.
    let text = entries.map { ($0.isFailure ? "Unable to complete\n" : "") + $0.text }
      .joined(separator: "\n\n────────\n\n")
    scrollView?.show(text)
    // Preserve a user's window position and focus while streaming.
    if !hasPlacement { relocate(hasContent: true) }
  }

  private func relocate(hasContent: Bool? = nil) {
    guard hasContent ?? !presentation.entries.isEmpty, let panel else { return }
    guard let visible = visibleFrame(anchorWindow),
          let frame = ReplySurfaceGeometry.frame(visible: visible, anchor: anchorWindow?.frame) else {
      panel.orderOut(nil) // Retain content for a later valid screen notification.
      return
    }
    panel.setFrame(frame, display: true)
    panel.maxSize = visible.size
    scrollView?.layoutSubtreeIfNeeded()
    orderFront(panel) // Never activate or steal the composer's keyboard focus.
    hasPlacement = true
  }

  func dismiss() { presentation.dismiss() }
  func windowShouldClose(_ sender: NSWindow) -> Bool { dismiss(); return false }
  func windowDidResize(_ notification: Notification) { scrollView?.refreshDocument() }
}

final class ReplyTextView: NSTextView {
  var onDismiss: (() -> Void)?
  override func cancelOperation(_ sender: Any?) { onDismiss?() }
}

final class ReplyTextScrollView: NSScrollView {
  let textView = ReplyTextView()
  private var refreshing = false

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    drawsBackground = true
    hasVerticalScroller = true
    autohidesScrollers = true
    scrollerStyle = .overlay
    textView.isEditable = false
    textView.isSelectable = true
    textView.isRichText = false
    textView.usesFindBar = true
    textView.font = .systemFont(ofSize: 15)
    textView.textColor = .labelColor
    textView.backgroundColor = .windowBackgroundColor
    textView.textContainerInset = NSSize(width: 16, height: 16)
    textView.textContainer?.lineFragmentPadding = 0
    textView.textContainer?.widthTracksTextView = true
    textView.isVerticallyResizable = true
    textView.isHorizontallyResizable = false
    textView.autoresizingMask = [.width]
    textView.setAccessibilityLabel("COVE reply text")
    documentView = textView
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func show(_ text: String) {
    guard textView.string != text else { return }
    let selection = textView.selectedRange()
    let origin = contentView.bounds.origin
    let followEnd = !textView.string.isEmpty && selection.length == 0
      && contentView.bounds.maxY >= textView.frame.height - 4
    textView.string = text
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byCharWrapping
    textView.textStorage?.addAttribute(.paragraphStyle, value: paragraph,
      range: NSRange(location: 0, length: text.utf16.count))
    let start = min(selection.location, text.utf16.count)
    textView.setSelectedRange(NSRange(location: start, length: min(selection.length, text.utf16.count - start)))
    refreshDocument()
    let y = followEnd ? max(0, textView.frame.height - contentSize.height) : origin.y
    contentView.scroll(to: NSPoint(x: 0, y: min(max(0, y), max(0, textView.frame.height - contentSize.height))))
    reflectScrolledClipView(contentView)
  }

  override func layout() { super.layout(); refreshDocument() }

  func refreshDocument() {
    guard !refreshing, contentSize.width > 0,
          let container = textView.textContainer, let manager = textView.layoutManager else { return }
    refreshing = true
    defer { refreshing = false }
    textView.setFrameSize(NSSize(width: contentSize.width, height: max(contentSize.height, textView.frame.height)))
    container.containerSize = NSSize(width: max(1, contentSize.width - 32), height: .greatestFiniteMagnitude)
    manager.ensureLayout(for: container)
    let height = ceil(max(manager.usedRect(for: container).maxY, manager.extraLineFragmentRect.maxY) + 32)
    textView.setFrameSize(NSSize(width: contentSize.width, height: max(contentSize.height, height)))
  }
}
