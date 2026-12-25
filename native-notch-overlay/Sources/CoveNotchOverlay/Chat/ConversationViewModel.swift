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
  typealias StreamingRequest = (
    String,
    @escaping AIResponseUpdate
  ) async throws -> String

  private struct Turn {
    let user: String
    let assistant: String
  }

  @Published private(set) var state: ConversationPresentationState = .idle

  var onPresentationFinished: (() -> Void)?

  private let request: Request
  private let streamingRequest: StreamingRequest?
  private let minimumThinkingDurationNanoseconds: UInt64
  private let responseDisplayDuration: (String) -> UInt64
  private let failureDisplayDurationNanoseconds: UInt64
  private let diagnosticsLog: (String) -> Void
  private var presentationTask: Task<Void, Never>?
  private var turns: [Turn] = []

  private static let maximumContextTurns = 6

  init(
    request: Request? = nil,
    streamingRequest: StreamingRequest? = nil,
    minimumThinkingDurationNanoseconds: UInt64 = 650_000_000,
    responseDisplayDuration: @escaping (String) -> UInt64 =
      ConversationViewModel.readableDisplayDuration,
    failureDisplayDurationNanoseconds: UInt64 = 3_500_000_000,
    diagnosticsLog: @escaping (String) -> Void = { print($0) }
  ) {
    self.request = request ?? { input in
      try await AIServiceFactory.makeService().request(input: input)
    }
    if let streamingRequest {
      self.streamingRequest = streamingRequest
    } else if request == nil {
      self.streamingRequest = { input, onPartialResponse in
        try await AIServiceFactory.makeService().request(
          input: input,
          onPartialResponse: onPartialResponse
        )
      }
    } else {
      self.streamingRequest = nil
    }
    self.minimumThinkingDurationNanoseconds = minimumThinkingDurationNanoseconds
    self.responseDisplayDuration = responseDisplayDuration
    self.failureDisplayDurationNanoseconds = failureDisplayDurationNanoseconds
    self.diagnosticsLog = diagnosticsLog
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
      let requestStartedAt = DispatchTime.now().uptimeNanoseconds
      var receivedPartialResponse = false
      let result: Result<String, Error>
      do {
        let input = contextualInput(for: text)
        if let streamingRequest {
          result = .success(
            try await streamingRequest(input) { [weak self] partialResponse in
              guard let self, !Task.isCancelled else { return }
              let displayText = NotchResponseFormatter.displayText(from: partialResponse)
              guard !displayText.isEmpty else { return }

              receivedPartialResponse = true
              state = .response(displayText)
            }
          )
        } else {
          result = .success(try await request(input))
        }
      } catch {
        result = .failure(error)
      }

      let requestElapsed = DispatchTime.now().uptimeNanoseconds - requestStartedAt
      let requestMilliseconds = Double(requestElapsed) / 1_000_000
      diagnosticsLog(String(
        format: "[Diagnostics] capability=conversation modelRequestLatencyMs=%.2f totalLatencyMs=%.2f",
        requestMilliseconds,
        requestMilliseconds
      ))

      let thinkingElapsed = DispatchTime.now().uptimeNanoseconds - thinkingStartedAt
      if !receivedPartialResponse, thinkingElapsed < minimumThinkingDurationNanoseconds {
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
          remember(user: text, assistant: displayText)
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

  func presentResponse(_ text: String) {
    clearPresentation()
    state = .response(text)
    let duration = responseDisplayDuration(text)
    presentationTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: duration)
      guard let self, !Task.isCancelled else { return }
      state = .idle
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  func beginThinking() {
    presentationTask?.cancel()
    presentationTask = nil
    state = .thinking
  }

  func presentFailure(_ error: Error) {
    presentationTask?.cancel()
    state = .failure(Self.failureMessage(for: error))
    let failureDuration = failureDisplayDurationNanoseconds
    presentationTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: failureDuration)
      guard let self, !Task.isCancelled else { return }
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

  func clearSessionContext() {
    turns.removeAll()
  }

  private func contextualInput(for message: String) -> String {
    guard !turns.isEmpty else { return message }

    let context = turns.map { turn in
      "User: \(turn.user)\nAssistant: \(turn.assistant)"
    }.joined(separator: "\n")

    return """
      Conversation so far:
      \(context)

      Current user message:
      \(message)
      """
  }

  private func remember(user: String, assistant: String) {
    turns.append(Turn(user: user, assistant: assistant))
    if turns.count > Self.maximumContextTurns {
      turns.removeFirst(turns.count - Self.maximumContextTurns)
    }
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

    if let serviceError = error as? AIServiceError,
       serviceError.provider == .coveLocal {
      return serviceError.localizedDescription
    }

    return "Cove couldn’t complete that request. Please try again."
  }
}
