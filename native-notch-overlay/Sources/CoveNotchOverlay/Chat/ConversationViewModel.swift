import Foundation

enum ConversationPresentationState: Equatable {
  case idle
  case thinking
  case response(String)
  case failure(String)

  var message: String? {
    switch self {
    case .idle:
      return nil
    case .thinking:
      return "Thinking..."
    case .response(let message), .failure(let message):
      return message
    }
  }
}

enum NotchResponseFormatter {
  static func displayText(from response: String) -> String {
    let normalized = response
      .replacingOccurrences(of: "\r\n", with: "\n")
      .replacingOccurrences(of: "\r", with: "\n")
      .replacingOccurrences(
        of: #"~~([^~\n]+)~~"#,
        with: "$1",
        options: .regularExpression
      )
      .replacingOccurrences(
        of: #"\[([^\]]+)\]\([^)]+\)"#,
        with: "$1",
        options: .regularExpression
      )

    let lines = normalized
      .components(separatedBy: "\n")
      .compactMap { rawLine -> String? in
        var line = rawLine.trimmingCharacters(in: .whitespaces)
        guard !line.hasPrefix("```") else { return nil }

        while line.hasPrefix("#") {
          line.removeFirst()
        }
        line = line.trimmingCharacters(in: .whitespaces)

        if line.hasPrefix("- ") || line.hasPrefix("* ") {
          line = "• " + line.dropFirst(2)
        }

        line = line
          .replacingOccurrences(of: "**", with: "")
          .replacingOccurrences(of: "__", with: "")
          .replacingOccurrences(of: "`", with: "")
          .replacingOccurrences(
            of: #"\*([^*\n]+)\*"#,
            with: "$1",
            options: .regularExpression
          )
          .replacingOccurrences(
            of: #"_([^_\n]+)_"#,
            with: "$1",
            options: .regularExpression
          )

        return line
      }

    return lines
      .joined(separator: "\n")
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

@MainActor
final class ConversationViewModel: ObservableObject {
  typealias Request = (String) async throws -> String

  @Published private(set) var state: ConversationPresentationState = .idle

  var onPresentationFinished: (() -> Void)?

  private let request: Request
  private let minimumThinkingDurationNanoseconds: UInt64
  private let responseDisplayDuration: (String) -> UInt64
  private let failureDisplayDurationNanoseconds: UInt64
  private var presentationTask: Task<Void, Never>?

  init(
    request: @escaping Request = { input in
      try await AIServiceFactory.makeService().request(input: input)
    },
    minimumThinkingDurationNanoseconds: UInt64 = 650_000_000,
    responseDisplayDuration: @escaping (String) -> UInt64 =
      ConversationViewModel.readableDisplayDuration,
    failureDisplayDurationNanoseconds: UInt64 = 3_500_000_000
  ) {
    self.request = request
    self.minimumThinkingDurationNanoseconds = minimumThinkingDurationNanoseconds
    self.responseDisplayDuration = responseDisplayDuration
    self.failureDisplayDurationNanoseconds = failureDisplayDurationNanoseconds
  }

  deinit {
    presentationTask?.cancel()
  }

  func sendMessage(_ message: String) {
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }

    presentationTask?.cancel()
    state = .thinking

    presentationTask = Task { @MainActor [weak self] in
      guard let self else { return }

      let thinkingStartedAt = DispatchTime.now().uptimeNanoseconds
      let result: Result<String, Error>
      do {
        result = .success(try await request(text))
      } catch {
        result = .failure(error)
      }

      let thinkingElapsed = DispatchTime.now().uptimeNanoseconds - thinkingStartedAt
      if thinkingElapsed < minimumThinkingDurationNanoseconds {
        try? await Task.sleep(
          nanoseconds: minimumThinkingDurationNanoseconds - thinkingElapsed
        )
      }
      guard !Task.isCancelled else { return }

      let displayDuration: UInt64
      switch result {
      case .success(let response):
        let displayText = NotchResponseFormatter.displayText(from: response)
        if displayText.isEmpty {
          state = .failure("Cove didn’t return a response.")
          displayDuration = failureDisplayDurationNanoseconds
        } else {
          state = .response(displayText)
          displayDuration = responseDisplayDuration(displayText)
        }
      case .failure(let error):
        state = .failure(Self.failureMessage(for: error))
        displayDuration = failureDisplayDurationNanoseconds
      }

      try? await Task.sleep(nanoseconds: displayDuration)
      guard !Task.isCancelled else { return }

      state = .idle
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  func clearPresentation() {
    presentationTask?.cancel()
    presentationTask = nil
    state = .idle
  }

  nonisolated private static func readableDisplayDuration(for text: String) -> UInt64 {
    let wordCount = text.split(whereSeparator: { $0.isWhitespace }).count
    let seconds = min(5.5, max(2.8, 1.8 + Double(wordCount) * 0.16))
    return UInt64(seconds * 1_000_000_000)
  }

  private static func failureMessage(for error: Error) -> String {
    if case OpenAIClientError.missingAPIKey = error {
      return "Add an AI API key in Settings to ask Cove questions."
    }

    if case AIServiceError.notImplemented(let provider) = error {
      return "\(provider.displayName) isn’t available yet. Choose another provider in Settings."
    }

    return "Cove couldn’t complete that request. Please try again."
  }
}
