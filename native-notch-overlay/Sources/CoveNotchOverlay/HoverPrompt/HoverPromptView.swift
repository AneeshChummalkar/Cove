import AppKit
import SwiftUI

struct HoverPromptView: View {
  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  let maximumEditorHeight: CGFloat
  let onHeightChanged: (CGFloat) -> Void

  @State private var prompt = ""
  @State private var editorHeight = NativePromptTextView.controlHeight
  var body: some View {
    HStack(spacing: 10) {
      NativePromptEditor(
        text: $prompt,
        onSubmit: submitPrompt,
        onDismiss: onDismiss,
        onEditingChanged: onEditingChanged,
        maximumHeight: maximumEditorHeight,
        onHeightChanged: { height in
          editorHeight = height
          onHeightChanged(height)
        }
      )
      .frame(height: editorHeight)
    }
    .padding(.vertical, 12)
    .padding(.leading, 18)
    .padding(.trailing, 52)
    .frame(maxWidth: .infinity, minHeight: 44)
    .background(
      RoundedRectangle(cornerRadius: 22, style: .continuous)
        .fill(.black.opacity(0.32))
        .overlay {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(.white.opacity(0.18), lineWidth: 1)
        }
    )
      .onDisappear {
        onEditingChanged(false)
      }
  }

  private func submitPrompt() {
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }

    prompt = ""
    onSubmit(text)
  }
}

struct NativePromptEditor: NSViewRepresentable {
  @Binding var text: String
  let onSubmit: () -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void
  let maximumHeight: CGFloat
  let onHeightChanged: (CGFloat) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(
      text: $text,
      onSubmit: onSubmit,
      onDismiss: onDismiss,
      onEditingChanged: onEditingChanged
    )
  }

  func makeNSView(context: Context) -> NSScrollView {
    makeScrollView(coordinator: context.coordinator)
  }

  func makeScrollView(coordinator: Coordinator) -> NativePromptScrollView {
    let textView = NativePromptTextView(
      frame: NSRect(
        x: 0,
        y: 0,
        width: 320,
        height: NativePromptTextView.controlHeight
      )
    )
    textView.delegate = coordinator
    textView.onSubmit = onSubmit
    textView.onDismiss = onDismiss
    textView.string = text
    textView.font = .systemFont(ofSize: 15, weight: .medium)
    textView.textColor = .white
    textView.insertionPointColor = .white
    textView.backgroundColor = .clear
    textView.drawsBackground = false
    textView.isRichText = false
    textView.importsGraphics = false
    textView.allowsUndo = true
    textView.usesFindBar = true
    textView.isAutomaticQuoteSubstitutionEnabled = true
    textView.isAutomaticDashSubstitutionEnabled = true
    textView.isAutomaticTextReplacementEnabled = true
    textView.isAutomaticSpellingCorrectionEnabled = true
    textView.textContainerInset = .zero
    textView.textContainer?.lineFragmentPadding = 0
    textView.isVerticallyResizable = true
    textView.isHorizontallyResizable = false
    textView.minSize = NSSize(width: 0, height: NativePromptTextView.controlHeight)
    textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    textView.autoresizingMask = [.width]
    textView.textContainer?.widthTracksTextView = true
    textView.textContainer?.containerSize = NSSize(width: 320, height: CGFloat.greatestFiniteMagnitude)
    textView.setAccessibilityLabel("Control computer")

    let scrollView = NativePromptScrollView()
    scrollView.maximumEditorHeight = maximumHeight
    scrollView.onHeightChanged = onHeightChanged
    scrollView.scrollerStyle = .overlay
    scrollView.drawsBackground = false
    scrollView.borderType = .noBorder
    scrollView.contentInsets = NSEdgeInsets()
    scrollView.scrollerInsets = NSEdgeInsets()
    scrollView.hasHorizontalScroller = false
    scrollView.hasVerticalScroller = true
    scrollView.autohidesScrollers = true
    scrollView.documentView = textView
    scrollView.setContentHuggingPriority(.required, for: .vertical)
    scrollView.setContentCompressionResistancePriority(.required, for: .vertical)

    return scrollView
  }

  func updateNSView(_ scrollView: NSScrollView, context: Context) {
    updateScrollView(scrollView, coordinator: context.coordinator)
  }

  func updateScrollView(_ scrollView: NSScrollView, coordinator: Coordinator) {
    coordinator.onSubmit = onSubmit
    coordinator.onDismiss = onDismiss
    coordinator.onEditingChanged = onEditingChanged

    guard let textView = scrollView.documentView as? NativePromptTextView else { return }
    textView.onSubmit = onSubmit
    textView.onDismiss = onDismiss
    if let promptScroll = scrollView as? NativePromptScrollView {
      promptScroll.maximumEditorHeight = maximumHeight
      promptScroll.onHeightChanged = onHeightChanged
    }
    textView.refreshPlaceholder()
    guard textView.string != text, !textView.hasMarkedText() else { return }

    let selection = textView.selectedRange()
    textView.string = text
    textView.refreshPlaceholder(reset: true)
    textView.setSelectedRange(
      NSRange(
        location: min(selection.location, text.utf16.count),
        length: min(selection.length, text.utf16.count - min(selection.location, text.utf16.count))
      )
    )
    (scrollView as? NativePromptScrollView)?.refreshDocument(revealSelection: true)
  }

  static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
    (scrollView as? NativePromptScrollView)?.onHeightChanged = nil
    coordinator.onEditingChanged(false)
    (scrollView.documentView as? NativePromptTextView)?.stopPlaceholder()
    (scrollView.documentView as? NativePromptTextView)?.delegate = nil
  }

  final class Coordinator: NSObject, NSTextViewDelegate {
    @Binding private var text: String
    var onSubmit: () -> Void
    var onDismiss: () -> Void
    var onEditingChanged: (Bool) -> Void

    init(
      text: Binding<String>,
      onSubmit: @escaping () -> Void,
      onDismiss: @escaping () -> Void,
      onEditingChanged: @escaping (Bool) -> Void
    ) {
      _text = text
      self.onSubmit = onSubmit
      self.onDismiss = onDismiss
      self.onEditingChanged = onEditingChanged
    }

    func textDidBeginEditing(_ notification: Notification) {
      onEditingChanged(true)
    }

    func textDidEndEditing(_ notification: Notification) {
      onEditingChanged(false)
    }

    func textDidChange(_ notification: Notification) {
      guard let textView = notification.object as? NSTextView else { return }
      text = textView.string
      (textView.enclosingScrollView as? NativePromptScrollView)?.refreshDocument(revealSelection: true)
    }
  }
}

final class NativePromptTextView: NSTextView {
  static let controlHeight = PromptDraftSizing.minimumEditorHeight

  var onSubmit: (() -> Void)?
  var onDismiss: (() -> Void)?

  let placeholderAnimator = PromptPlaceholderAnimator()
  private var editorFocused = false

  override var acceptsFirstResponder: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    refreshPlaceholder(reset: true)
  }

  override func viewDidHide() {
    super.viewDidHide()
    refreshPlaceholder(reset: true)
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    refreshPlaceholder(reset: true)
  }

  override func becomeFirstResponder() -> Bool {
    let accepted = super.becomeFirstResponder()
    if accepted { editorFocused = true; refreshPlaceholder(reset: true) }
    return accepted
  }

  override func resignFirstResponder() -> Bool {
    let accepted = super.resignFirstResponder()
    if accepted { editorFocused = false; refreshPlaceholder(reset: true) }
    return accepted
  }

  override func didChangeText() {
    super.didChangeText()
    refreshPlaceholder(reset: true)
  }

  func refreshPlaceholder(reset: Bool = false) {
    placeholderAnimator.onChange = { [weak self] _ in self?.needsDisplay = true }
    placeholderAnimator.setEligible(window != nil && !isHiddenOrHasHiddenAncestor
      && !editorFocused && string.isEmpty && !hasMarkedText(), reset: reset)
    needsDisplay = true
  }

  func stopPlaceholder() { placeholderAnimator.setEligible(false, reset: true) }

  override func keyDown(with event: NSEvent) {
    // Let the input method commit/cancel its marked text before submit/dismiss.
    if hasMarkedText() { super.keyDown(with: event); return }
    let isReturn = event.keyCode == 36 || event.keyCode == 76
    if isReturn && !event.modifierFlags.contains(.shift) {
      onSubmit?()
      return
    }

    if event.keyCode == 53 {
      onDismiss?()
      return
    }

    super.keyDown(with: event)
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    guard string.isEmpty, !hasMarkedText() else { return }

    let placeholder = placeholderAnimator.text as NSString
    placeholder.draw(
      at: NSPoint(x: textContainerInset.width, y: textContainerInset.height),
      withAttributes: [
        .font: font ?? NSFont.systemFont(ofSize: 15, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.42)
      ]
    )
  }
}

final class NativePromptScrollView: NSScrollView {
  var maximumEditorHeight: CGFloat = PromptDraftSizing.nominalMaximumPanelHeight {
    didSet { if maximumEditorHeight != oldValue { needsLayout = true } }
  }
  var onHeightChanged: ((CGFloat) -> Void)?
  private(set) var visibleEditorHeight = NativePromptTextView.controlHeight
  private var reportedHeight = NativePromptTextView.controlHeight
  private var heightNotificationPending = false
  private var refreshingDocument = false
  private var previousViewportSize = NSSize.zero

  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: visibleEditorHeight)
  }

  func focusEditor() {
    guard let textView = documentView as? NativePromptTextView, let window else { return }
    window.makeFirstResponder(textView)
  }

  override func layout() {
    super.layout()
    refreshDocument()
  }

  /// Reflow the existing TextKit document. Never replace its string, selection or responder.
  func refreshDocument(revealSelection: Bool = false) {
    guard !refreshingDocument, let textView = documentView as? NativePromptTextView,
          let container = textView.textContainer, let manager = textView.layoutManager,
          contentSize.width > 0 else { return }
    refreshingDocument = true
    defer { refreshingDocument = false }
    let viewport = contentSize
    let resized = previousViewportSize != viewport
    previousViewportSize = viewport
    textView.setFrameSize(NSSize(width: viewport.width, height: max(textView.frame.height, viewport.height)))
    container.containerSize = NSSize(width: viewport.width, height: .greatestFiniteMagnitude)
    manager.ensureLayout(for: container)
    var contentHeight = manager.usedRect(for: container).maxY
    if manager.extraLineFragmentTextContainer === container {
      contentHeight = max(contentHeight, manager.extraLineFragmentRect.maxY)
    }
    contentHeight = max(NativePromptTextView.controlHeight, ceil(contentHeight + textView.textContainerInset.height * 2))
    let limit = maximumEditorHeight.isFinite ? max(NativePromptTextView.controlHeight, maximumEditorHeight) : NativePromptTextView.controlHeight
    let visibleHeight = min(contentHeight, limit)
    textView.setFrameSize(NSSize(width: viewport.width, height: max(contentHeight, viewport.height)))
    if visibleEditorHeight != visibleHeight {
      visibleEditorHeight = visibleHeight
      invalidateIntrinsicContentSize()
    }
    // Defer SwiftUI/AppDelegate state changes until after this layout/update transaction.
    if reportedHeight != visibleEditorHeight, !heightNotificationPending {
      heightNotificationPending = true
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        heightNotificationPending = false
        guard reportedHeight != visibleEditorHeight else { return }
        reportedHeight = visibleEditorHeight
        onHeightChanged?(visibleEditorHeight)
      }
    }
    if revealSelection || (resized && window?.firstResponder === textView) {
      textView.scrollRangeToVisible(textView.selectedRange())
    }
  }
}

struct HoverPromptModeView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ObservedObject var viewModel: CoveViewModel
  @ObservedObject var draftLayout: PromptDraftLayout
  let onHeightChanged: (CGFloat) -> Void

  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    ZStack {
      if viewModel.currentMode == .hoverPrompt {
        HoverPromptView(
          onSubmit: onSubmit,
          onDismiss: onDismiss,
          onEditingChanged: onEditingChanged,
          maximumEditorHeight: draftLayout.maximumEditorHeight,
          onHeightChanged: onHeightChanged
        )
        .padding(.horizontal, 10)
        .transition(
          .asymmetric(
            insertion: reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity),
            removal: reduceMotion ? .opacity : .scale(scale: 0.98).combined(with: .opacity)
          )
        )
      }
    }
    .animation(
      reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82),
      value: viewModel.currentMode
    )
  }
}
