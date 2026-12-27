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

  @Published private(set) var state: ConversationPresentationState = .idle

  var onPresentationFinished: (() -> Void)?
  var onReplyEvent: ((ReplyEvent) -> Void)?

  private let serviceFactory: @MainActor (FrozenProviderSettings, URLSession) -> any AIService
  private let usesFactory: Bool
  private let providerSession: URLSession
  private let providerSettings: any AIProviderSettings
  private let contextStore: SessionContextStore
  private let contextSelector: ContextSelector
  private(set) var lastContextSelection: ContextSelectionMetadata?
  private let request: Request
  private let streamingRequest: StreamingRequest?
  private let minimumThinkingDurationNanoseconds: UInt64
  private let responseDisplayDuration: (String) -> UInt64
  private let failureDisplayDurationNanoseconds: UInt64
  private let diagnosticsLog: (String) -> Void
  private var activeRequestID = UUID()
  private var presentationTask: Task<Void, Never>?

  init(
    request: Request? = nil,
    providerSettings: any AIProviderSettings = SettingsStore.shared,
    providerSession: URLSession = .shared,
    serviceFactory: @escaping @MainActor (FrozenProviderSettings, URLSession) -> any AIService = {
      AIServiceFactory.makeService(settingsStore: $0, session: $1)
    },
    streamingRequest: StreamingRequest? = nil,
    contextStore: SessionContextStore? = nil,
    contextSelector: ContextSelector = ContextSelector(),
    minimumThinkingDurationNanoseconds: UInt64 = 650_000_000,
    responseDisplayDuration: @escaping (String) -> UInt64 =
      ConversationViewModel.readableDisplayDuration,
    failureDisplayDurationNanoseconds: UInt64 = 3_500_000_000,
    diagnosticsLog: @escaping (String) -> Void = { print($0) }
  ) {
    self.serviceFactory = serviceFactory
    self.contextStore = contextStore ?? SessionContextStore()
    self.contextSelector = contextSelector
    self.providerSession = providerSession
    self.providerSettings = providerSettings
    self.usesFactory = request == nil && streamingRequest == nil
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

  // A local planner handoff must retain its original provider snapshot.
  func captureLocalSettings() -> FrozenProviderSettings? {
    guard usesFactory else { return nil }
    return FrozenProviderSettings(providerSettings, selectedProvider: .coveLocal)
  }

  func sendMessage(_ message: String, settingsSnapshot: FrozenProviderSettings? = nil, deadline: Date? = nil) {
    let text = message
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

    presentationTask?.cancel()
    state = .thinking
    let frozen = usesFactory ? (settingsSnapshot ?? FrozenProviderSettings(providerSettings)) : nil
    let transmission: ContextTransmission = frozen.map {
      AIProvider.cloudProviders.contains($0.aiProvider) ? .permittedProviders($0.authorizedCloudProviders.union([.ollama, .coveLocal])) : .localOnly
    } ?? .localOnly
    let sessionID = contextStore.sessionID
    let contextGeneration = contextStore.generation
    let deadline = deadline ?? Date().addingTimeInterval(45)
    let requestID = UUID()
    activeRequestID = requestID
    onReplyEvent?(.begin(requestID))
    let turns = contextStore.turns
    lastContextSelection = nil
    let service = frozen.map { serviceFactory($0, providerSession) }

    presentationTask = Task { @MainActor [weak self] in
      guard let self else { return }

      let thinkingStartedAt = DispatchTime.now().uptimeNanoseconds
      let requestStartedAt = DispatchTime.now().uptimeNanoseconds
      var receivedPartialResponse = false
      var acceptingPartials = true
      var resultTransmission = transmission
      let result: Result<String, Error>
      do {
        defer { acceptingPartials = false }
        try Task.checkCancellation()
        let provider = frozen?.aiProvider ?? .coveLocal
        let selection = try contextSelector.select(message: text, turns: turns, sessionID: sessionID, provider: provider)
        try Task.checkCancellation()
        guard contextStore.generation == contextGeneration else { throw CancellationError() }
        resultTransmission = selection.inheritedTransmission(from: transmission, sessionID: sessionID)
        lastContextSelection = selection.metadata
        let input = ModelRequest.renderInput(message: text, context: selection.items)
        if let service, let settings = frozen {
          let modelRequest = ModelRequest(id: requestID, sessionID: sessionID, cancellationGeneration: contextGeneration, message: text,
            preferences: settings.preferences, privacy: .init(cloudProviders: settings.authorizedCloudProviders),
            permittedDestinations: Set(AIProvider.allCases), context: selection.items, deadline: deadline, contextSelection: selection.metadata)
          result = .success(try await service.request(modelRequest, onPartialResponse: { [weak self] partial in
            guard let self, !Task.isCancelled, acceptingPartials, activeRequestID == requestID,
                  contextStore.sessionID == sessionID, contextStore.generation == contextGeneration, Date() < deadline else { return }
            let displayText = NotchResponseFormatter.displayText(from: partial)
            guard !displayText.isEmpty, state != .response(displayText) else { return }
            receivedPartialResponse = true
            state = .response(displayText)
            publishReply(displayText, complete: false)
          }))
        } else if let streamingRequest {
          result = .success(
            try await streamingRequest(input) { [weak self] partialResponse in
              guard let self, !Task.isCancelled, acceptingPartials, activeRequestID == requestID,
                  contextStore.sessionID == sessionID, contextStore.generation == contextGeneration, Date() < deadline else { return }
              let displayText = NotchResponseFormatter.displayText(from: partialResponse)
              guard !displayText.isEmpty, state != .response(displayText) else { return }

              receivedPartialResponse = true
              state = .response(displayText)
              publishReply(displayText, complete: false)
            }
          )
        } else {
          result = .success(try await request(input))
        }
      } catch is CancellationError {
        guard !Task.isCancelled else { return }
        onReplyEvent?(.cancel(activeRequestID))
        state = .idle
        presentationTask = nil
        onPresentationFinished?()
        return
      } catch {
        guard !Task.isCancelled else { return }
        if (error as? AIServiceError)?.kind == .cancellation
          || (error as? LocalModelFailure)?.category == .cancellation
          || (error as? URLError)?.code == .cancelled {
          onReplyEvent?(.cancel(activeRequestID))
          state = .idle
          presentationTask = nil
          onPresentationFinished?()
          return
        }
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
      guard !Task.isCancelled, activeRequestID == requestID, contextStore.sessionID == sessionID,
            contextStore.generation == contextGeneration else { return }

      let displayDuration: UInt64
      switch result {
      case .success(let response):
        let displayText = NotchResponseFormatter.displayText(from: response)
        if displayText.isEmpty {
          state = .failure("Cove didn’t return a response.")
          publishReply("Cove didn’t return a response.", failure: true, complete: true)
          displayDuration = failureDisplayDurationNanoseconds
        } else {
          if contextStore.generation == contextGeneration {
            contextStore.append(requestID: requestID, user: text, assistant: displayText, transmission: resultTransmission)
          }
          state = .response(displayText)
          publishReply(displayText, complete: true)
          displayDuration = responseDisplayDuration(displayText)
        }
      case .failure(let error):
        state = .failure(Self.failureMessage(for: error))
        publishReply(Self.failureMessage(for: error), failure: true, complete: true)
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
    onReplyEvent?(.begin(activeRequestID))
    state = .response(text)
    publishReply(text, complete: true)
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
    activeRequestID = UUID()
    onReplyEvent?(.begin(activeRequestID))
    presentationTask?.cancel()
    presentationTask = nil
    state = .thinking
  }

  func presentFailure(_ error: Error) {
    activeRequestID = UUID()
    onReplyEvent?(.begin(activeRequestID))
    presentationTask?.cancel()
    state = .failure(Self.failureMessage(for: error))
    publishReply(Self.failureMessage(for: error), failure: true, complete: true)
    let failureDuration = failureDisplayDurationNanoseconds
    presentationTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: failureDuration)
      guard let self, !Task.isCancelled else { return }
      state = .idle
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  func clearPresentation(notifyFinished: Bool = false) {
    onReplyEvent?(.cancel(activeRequestID))
    activeRequestID = UUID()
    presentationTask?.cancel()
    presentationTask = nil
    state = .idle
    if notifyFinished { onPresentationFinished?() }
  }

  func clearSessionContext() {
    clearPresentation()
    contextStore.clear()
    lastContextSelection = nil
  }

  private func publishReply(_ text: String, failure: Bool = false, complete: Bool) {
    onReplyEvent?(.update(owner: activeRequestID,
      entry: ReplyEntry(id: activeRequestID, text: text, isFailure: failure, isComplete: complete)))
  }

  nonisolated private static func readableDisplayDuration(for text: String) -> UInt64 {
    let wordCount = text.split(whereSeparator: { $0.isWhitespace }).count
    let seconds = min(5.5, max(2.8, 1.8 + Double(wordCount) * 0.16))
    return UInt64(seconds * 1_000_000_000)
  }

  private static func failureMessage(for error: Error) -> String {
    if let local = error as? LocalModelFailure { return local.category.userMessage }
    if case OpenAIClientError.missingAPIKey = error {
      return "Add an AI API key in Settings to ask Cove questions."
    }

    if case AIServiceError.notImplemented(let provider) = error {
      return "\(provider.displayName) isn’t available yet. Choose another provider in Settings."
    }

    if let serviceError = error as? AIServiceError {
      return serviceError.localizedDescription
    }

    return "Cove couldn’t complete that request. Please try again."
  }
}
