import AppKit
import SwiftUI

struct HoverPromptView: View {
  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  @State private var prompt = ""
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "circle.fill")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.86))
        .accessibilityHidden(true)

      NativePromptEditor(
        text: $prompt,
        onSubmit: submitPrompt,
        onDismiss: onDismiss,
        onEditingChanged: onEditingChanged
      )
    }
    .padding(.leading, 16)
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

  func makeCoordinator() -> Coordinator {
    Coordinator(
      text: $text,
      onSubmit: onSubmit,
      onDismiss: onDismiss,
      onEditingChanged: onEditingChanged
    )
  }

  func makeNSView(context: Context) -> NSScrollView {
    let textView = NativePromptTextView(
      frame: NSRect(
        x: 0,
        y: 0,
        width: 320,
        height: NativePromptTextView.controlHeight
      )
    )
    textView.delegate = context.coordinator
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
    textView.isVerticallyResizable = false
    textView.isHorizontallyResizable = true
    textView.autoresizingMask = [.height]
    textView.textContainer?.widthTracksTextView = false
    textView.textContainer?.containerSize = NSSize(
      width: CGFloat.greatestFiniteMagnitude,
      height: CGFloat.greatestFiniteMagnitude
    )
    textView.setAccessibilityLabel("Ask Cove anything")

    let scrollView = NativePromptScrollView()
    scrollView.drawsBackground = false
    scrollView.borderType = .noBorder
    scrollView.contentInsets = NSEdgeInsets()
    scrollView.scrollerInsets = NSEdgeInsets()
    scrollView.hasHorizontalScroller = false
    scrollView.hasVerticalScroller = false
    scrollView.autohidesScrollers = true
    scrollView.documentView = textView
    scrollView.setContentHuggingPriority(.required, for: .vertical)
    scrollView.setContentCompressionResistancePriority(.required, for: .vertical)

    return scrollView
  }

  func updateNSView(_ scrollView: NSScrollView, context: Context) {
    context.coordinator.onSubmit = onSubmit
    context.coordinator.onDismiss = onDismiss
    context.coordinator.onEditingChanged = onEditingChanged

    guard let textView = scrollView.documentView as? NativePromptTextView else { return }
    textView.onSubmit = onSubmit
    textView.onDismiss = onDismiss
    guard textView.string != text else { return }

    let selection = textView.selectedRange()
    textView.string = text
    textView.setSelectedRange(
      NSRange(
        location: min(selection.location, text.utf16.count),
        length: 0
      )
    )
  }

  static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
    coordinator.onEditingChanged(false)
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
    }
  }
}

final class NativePromptTextView: NSTextView {
  static let controlHeight: CGFloat = 19

  var onSubmit: (() -> Void)?
  var onDismiss: (() -> Void)?

  override var acceptsFirstResponder: Bool { true }

  override func keyDown(with event: NSEvent) {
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
    guard string.isEmpty else { return }

    let placeholder = "Ask Cove anything..." as NSString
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
  override var intrinsicContentSize: NSSize {
    NSSize(
      width: NSView.noIntrinsicMetric,
      height: NativePromptTextView.controlHeight
    )
  }

  func focusEditor() {
    guard
      let textView = documentView as? NativePromptTextView,
      let window
    else { return }
    window.makeFirstResponder(textView)
  }

  override func layout() {
    super.layout()
    guard let textView = documentView as? NativePromptTextView else { return }

    var textFrame = textView.frame
    textFrame.size.height = contentSize.height
    textFrame.size.width = max(textFrame.width, contentSize.width)
    if textView.frame != textFrame {
      textView.frame = textFrame
    }
  }
}

struct HoverPromptModeView: View {
  @ObservedObject var viewModel: CoveViewModel

  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    ZStack {
      if viewModel.currentMode == .hoverPrompt {
        HoverPromptView(
          onSubmit: onSubmit,
          onDismiss: onDismiss,
          onEditingChanged: onEditingChanged
        )
        .padding(.horizontal, 10)
        .transition(
          .asymmetric(
            insertion: .scale(scale: 0.94).combined(with: .opacity),
            removal: .scale(scale: 0.98).combined(with: .opacity)
          )
        )
      }
    }
    .animation(
      .spring(response: 0.32, dampingFraction: 0.82),
      value: viewModel.currentMode
    )
  }
}
