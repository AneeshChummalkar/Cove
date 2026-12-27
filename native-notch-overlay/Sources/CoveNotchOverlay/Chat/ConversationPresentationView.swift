import AppKit
import SwiftUI

struct NotchResponsePresentation: Equatable {
  let text: String
  let showsContinuation: Bool

  var displayText: String {
    guard showsContinuation else { return text }
    return text.isEmpty ? "More…" : "\(text) More…"
  }
}

enum NotchResponseLimiter {
  static let maximumVisibleLines = 3

  private static let font = NSFont.systemFont(ofSize: 14, weight: .medium)

  static func presentation(for message: String, width: CGFloat) -> NotchResponsePresentation {
    let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !message.isEmpty, !fits(message, width: width) else {
      return NotchResponsePresentation(text: message, showsContinuation: false)
    }

    let wordEnds = wordBoundaryEndIndices(in: message)
    var lowerBound = 0
    var upperBound = wordEnds.count

    while lowerBound < upperBound {
      let candidateCount = (lowerBound + upperBound + 1) / 2
      let candidate = truncatedText(
        message,
        endingAt: wordEnds[candidateCount - 1]
      )
      if fits("\(candidate) More…", width: width) {
        lowerBound = candidateCount
      } else {
        upperBound = candidateCount - 1
      }
    }

    let text = lowerBound > 0
      ? truncatedText(message, endingAt: wordEnds[lowerBound - 1])
      : ""
    return NotchResponsePresentation(text: text, showsContinuation: true)
  }

  static func visibleLineCount(for text: String, width: CGFloat) -> Int {
    layoutMetrics(for: text, width: width).lineCount
  }

  static func fits(_ text: String, width: CGFloat) -> Bool {
    let metrics = layoutMetrics(for: text, width: width)
    return metrics.lineCount <= maximumVisibleLines && metrics.maximumLineWidth <= width
  }

  private static func layoutMetrics(
    for text: String,
    width: CGFloat
  ) -> (lineCount: Int, maximumLineWidth: CGFloat) {
    guard !text.isEmpty else { return (0, 0) }

    let textStorage = NSTextStorage(
      string: text,
      attributes: [.font: font]
    )
    let layoutManager = NSLayoutManager()
    let textContainer = NSTextContainer(
      containerSize: NSSize(
        width: max(1, width),
        height: .greatestFiniteMagnitude
      )
    )
    textContainer.lineFragmentPadding = 0
    textContainer.lineBreakMode = .byWordWrapping
    layoutManager.addTextContainer(textContainer)
    textStorage.addLayoutManager(layoutManager)
    layoutManager.ensureLayout(for: textContainer)

    let glyphRange = layoutManager.glyphRange(for: textContainer)
    var lineCount = 0
    var maximumLineWidth: CGFloat = 0
    layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { _, usedRect, _, _, _ in
      lineCount += 1
      maximumLineWidth = max(maximumLineWidth, usedRect.width)
    }
    return (lineCount, maximumLineWidth)
  }

  private static func wordBoundaryEndIndices(in text: String) -> [String.Index] {
    var ends: [String.Index] = []
    var isInsideWord = false

    for index in text.indices {
      if text[index].isWhitespace {
        if isInsideWord {
          ends.append(index)
          isInsideWord = false
        }
      } else {
        isInsideWord = true
      }
    }
    if isInsideWord {
      ends.append(text.endIndex)
    }
    return ends
  }

  private static func truncatedText(_ text: String, endingAt endIndex: String.Index) -> String {
    text[..<endIndex].trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

struct ConversationPresentationView: View {
  @ObservedObject var viewModel: ConversationViewModel

  var body: some View {
    Group {
      if let message = viewModel.state.message {
        GeometryReader { geometry in
          let presentation = NotchResponseLimiter.presentation(
            for: message,
            width: geometry.size.width - 44
          )

          responseText(for: presentation)
            .font(.system(size: 14, weight: .medium))
            .lineLimit(3)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .textSelection(.enabled)
            .contentTransition(.opacity)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(.black.opacity(0.18))
            .transition(.opacity)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.easeInOut(duration: 0.2), value: viewModel.state)
  }

  private func responseText(for presentation: NotchResponsePresentation) -> Text {
    let response = Text(verbatim: presentation.text)
      .foregroundColor(.white)
    guard presentation.showsContinuation else { return response }

    let separator = presentation.text.isEmpty ? "" : " "
    let continuation = Text(verbatim: "\(separator)More…")
      .foregroundColor(.white.opacity(0.68))
    return response + continuation
  }
}

/// The notch holds progress only. Full reply/error text is owned by ReplySurfaceController.
struct ConversationProgressView: View {
  @ObservedObject var viewModel: ConversationViewModel

  var body: some View {
    HStack(spacing: 10) {
      if viewModel.state == .thinking { ProgressView().controlSize(.small) }
      Text(status).font(.system(size: 14, weight: .medium))
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 22)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var status: String {
    switch viewModel.state {
    case .idle: return ""
    case .thinking: return "Thinking…"
    case .response: return "Reply on screen"
    case .failure: return "Request failed — see reply"
    }
  }
}
