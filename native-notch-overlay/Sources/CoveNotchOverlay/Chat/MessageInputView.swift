import AppKit
import SwiftUI

struct MessageInputView: View {
  @Binding var text: String
  let onSend: () -> Void

  var body: some View {
    HStack(alignment: .bottom, spacing: 8) {
      MultilineMessageEditor(text: $text, onSend: onSend)
        .frame(minHeight: 30, maxHeight: 64)

      Button(action: onSend) {
        Image(systemName: "arrow.up")
          .font(.system(size: 12, weight: .bold))
          .frame(width: 28, height: 28)
          .background(Circle().fill(.white.opacity(canSend ? 0.92 : 0.14)))
          .foregroundStyle(canSend ? Color.black : Color.white.opacity(0.35))
      }
      .buttonStyle(.plain)
      .disabled(!canSend)
      .accessibilityLabel("Send message")
    }
    .padding(6)
    .background(
      RoundedRectangle(cornerRadius: 17, style: .continuous)
        .fill(.black.opacity(0.28))
        .overlay {
          RoundedRectangle(cornerRadius: 17, style: .continuous)
            .stroke(.white.opacity(0.13), lineWidth: 1)
        }
    )
  }

  private var canSend: Bool {
    !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

private struct MultilineMessageEditor: NSViewRepresentable {
  @Binding var text: String
  let onSend: () -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(text: $text, onSend: onSend)
  }

  func makeNSView(context: Context) -> NSScrollView {
    let textView = SendingTextView()
    textView.delegate = context.coordinator
    textView.onSend = onSend
    textView.string = text
    textView.font = .systemFont(ofSize: 13, weight: .medium)
    textView.textColor = .white
    textView.insertionPointColor = .white
    textView.backgroundColor = .clear
    textView.drawsBackground = false
    textView.isRichText = false
    textView.allowsUndo = true
    textView.textContainerInset = NSSize(width: 6, height: 6)
    textView.textContainer?.lineFragmentPadding = 0
    textView.isVerticallyResizable = true
    textView.isHorizontallyResizable = false
    textView.autoresizingMask = [.width]
    textView.textContainer?.widthTracksTextView = true

    let scrollView = NSScrollView()
    scrollView.drawsBackground = false
    scrollView.borderType = .noBorder
    scrollView.hasVerticalScroller = false
    scrollView.documentView = textView
    return scrollView
  }

  func updateNSView(_ scrollView: NSScrollView, context: Context) {
    guard let textView = scrollView.documentView as? NSTextView, textView.string != text else {
      return
    }
    textView.string = text
  }

  final class Coordinator: NSObject, NSTextViewDelegate {
    @Binding private var text: String
    private let onSend: () -> Void

    init(text: Binding<String>, onSend: @escaping () -> Void) {
      _text = text
      self.onSend = onSend
    }

    func textDidChange(_ notification: Notification) {
      guard let textView = notification.object as? NSTextView else { return }
      text = textView.string
    }
  }
}

private final class SendingTextView: NSTextView {
  var onSend: (() -> Void)?

  override func keyDown(with event: NSEvent) {
    let isReturn = event.keyCode == 36 || event.keyCode == 76
    if isReturn && !event.modifierFlags.contains(.shift) {
      onSend?()
      return
    }

    super.keyDown(with: event)
  }
}
