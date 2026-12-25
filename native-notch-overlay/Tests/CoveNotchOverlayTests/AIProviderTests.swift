import Foundation
import XCTest
@testable import CoveNotchOverlay

final class AIProviderTests: XCTestCase {
  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  func testOpenAIUsesResponsesAPIAndDecodesText() async throws {
    let settings = MockProviderSettings()
    settings.openAIAPIKey = "openai-key"
    let session = stubSession { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/responses")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer openai-key")
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["model"] as? String, "gpt-5")
      XCTAssertEqual(body["input"] as? String, "Hi")
      XCTAssertNotNil(body["instructions"] as? String)
      XCTAssertEqual(body["max_output_tokens"] as? Int, 512)
      XCTAssertEqual((body["reasoning"] as? [String: Any])?["effort"] as? String, "minimal")
      return Self.response(
        for: request,
        json: """
          {"id":"resp_1","model":"gpt-5","output":[
            {"type":"message","content":[{"type":"output_text","text":"Hi!"}]}
          ]}
          """
      )
    }

    let output = try await OpenAIService(
      client: OpenAIClient(session: session, settingsStore: settings)
    ).request(input: "Hi")

    XCTAssertEqual(output, "Hi!")
  }

  @MainActor
  func testOpenAIStreamsTextDeltas() async throws {
    let settings = MockProviderSettings()
    settings.openAIAPIKey = "openai-key"
    let session = stubSession { request in
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["stream"] as? Bool, true)
      return Self.response(
        for: request,
        contentType: "text/event-stream",
        json: """
          data: {"type":"response.created"}

          data: {"type":"response.output_text.delta","delta":"Hi"}

          data: {"type":"response.output_text.delta","delta":" there."}

          data: {"type":"response.completed"}

          """
      )
    }
    var updates: [String] = []

    let output = try await OpenAIService(
      client: OpenAIClient(session: session, settingsStore: settings)
    ).request(input: "Hi") { updates.append($0) }

    XCTAssertEqual(updates, ["Hi", "Hi there."])
    XCTAssertEqual(output, "Hi there.")
  }

  func testClaudeUsesMessagesAPIAndDecodesText() async throws {
    let settings = MockProviderSettings()
    settings.claudeAPIKey = "claude-key"
    let session = stubSession { request in
      XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
      XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "claude-key")
      XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["model"] as? String, "claude-sonnet-5")
      XCTAssertEqual(body["max_tokens"] as? Int, 512)
      XCTAssertNotNil(body["system"] as? String)
      return Self.response(
        for: request,
        json: """
          {"id":"msg_1","model":"claude-sonnet-5","content":[
            {"type":"text","text":"I'm Cove."}
          ]}
          """
      )
    }

    let output = try await ClaudeClient(
      session: session,
      settingsStore: settings
    ).request(input: "Who are you?")

    XCTAssertEqual(output, "I'm Cove.")
  }

  @MainActor
  func testClaudeStreamsTextDeltas() async throws {
    let settings = MockProviderSettings()
    settings.claudeAPIKey = "claude-key"
    let session = stubSession { request in
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["stream"] as? Bool, true)
      return Self.response(
        for: request,
        contentType: "text/event-stream",
        json: """
          event: content_block_delta
          data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Recursion"}}

          event: content_block_delta
          data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":" calls itself."}}

          event: message_stop
          data: {"type":"message_stop"}

          """
      )
    }
    var updates: [String] = []

    let output = try await ClaudeService(
      client: ClaudeClient(session: session, settingsStore: settings)
    ).request(input: "Explain recursion") { updates.append($0) }

    XCTAssertEqual(updates, ["Recursion", "Recursion calls itself."])
    XCTAssertEqual(output, "Recursion calls itself.")
  }

  func testGeminiUsesGenerateContentAndDecodesText() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    let session = stubSession { request in
      XCTAssertEqual(
        request.url?.absoluteString,
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.6-flash:generateContent"
      )
      XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "gemini-key")
      let body = try self.jsonBody(request)
      XCTAssertNotNil(body["systemInstruction"] as? [String: Any])
      XCTAssertNotNil(body["contents"] as? [[String: Any]])
      let generationConfig = try XCTUnwrap(body["generationConfig"] as? [String: Any])
      XCTAssertEqual(generationConfig["maxOutputTokens"] as? Int, 512)
      XCTAssertNil(generationConfig["thinkingConfig"])
      return Self.response(
        for: request,
        json: """
          {"candidates":[{"content":{"role":"model","parts":[
            {"text":"Recursion is self-reference with a stopping condition."}
          ]}}]}
          """
      )
    }

    let output = try await GeminiClient(
      session: session,
      settingsStore: settings
    ).request(input: "Explain recursion")

    XCTAssertEqual(output, "Recursion is self-reference with a stopping condition.")
  }

  @MainActor
  func testGeminiStreamsContentChunks() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    let session = stubSession { request in
      XCTAssertEqual(
        request.url?.absoluteString,
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.6-flash:streamGenerateContent?alt=sse"
      )
      return Self.response(
        for: request,
        contentType: "text/event-stream",
        json: """
          data: {"candidates":[{"content":{"parts":[{"text":"Fast"}]}}]}

          data: {"candidates":[{"content":{"parts":[{"text":" response."}]}}]}

          """
      )
    }
    var updates: [String] = []

    let output = try await GeminiService(
      client: GeminiClient(session: session, settingsStore: settings)
    ).request(input: "Be concise") { updates.append($0) }

    XCTAssertEqual(updates, ["Fast", "Fast response."])
    XCTAssertEqual(output, "Fast response.")
  }

  func testGeminiUnavailableModelSurfacesAPIErrorCleanly() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    let session = stubSession { request in
      Self.response(
        for: request,
        statusCode: 404,
        json: """
          {"error":{"code":404,"message":"The requested model is unavailable.","status":"NOT_FOUND"}}
          """
      )
    }

    do {
      _ = try await GeminiClient(
        session: session,
        settingsStore: settings
      ).request(input: "Hi")
      XCTFail("Expected the unavailable model request to fail")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.provider, .gemini)
      XCTAssertEqual(error.kind, .requestFailed)
      XCTAssertTrue(error.connectionDescription.contains("The requested model is unavailable."))
    }
  }

  func testGeminiUsesTheModelSelectedInSettingsAndLogsConnectionDiagnostics() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    settings.geminiModel = .pro
    var logs: [String] = []
    let session = stubSession { request in
      XCTAssertEqual(
        request.url?.absoluteString,
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-pro-preview:generateContent"
      )
      return Self.response(
        for: request,
        json: #"{"candidates":[{"content":{"parts":[{"text":"OK"}]}}]}"#
      )
    }

    let output = try await GeminiClient(
      session: session,
      settingsStore: settings,
      log: { logs.append($0) }
    ).request(input: "Reply with OK.")

    XCTAssertEqual(output, "OK")
    XCTAssertTrue(logs.contains { $0.contains("Provider instantiated: GeminiClient") })
    XCTAssertTrue(logs.contains { $0.contains("API key load: present") })
    XCTAssertTrue(logs.contains { $0.contains("Settings model selection: gemini-2.5-pro") })
    XCTAssertTrue(logs.contains { $0.contains("Selected API model: gemini-3.1-pro-preview") })
    XCTAssertTrue(logs.contains { $0.contains("Outgoing endpoint:") })
    XCTAssertTrue(logs.contains { $0.contains("HTTP status: 200") })
    XCTAssertFalse(logs.contains { $0.contains("Raw response") })
    XCTAssertFalse(logs.contains { $0.contains("Reply with OK") })
    XCTAssertFalse(logs.contains { $0.contains("\"text\":\"OK\"") })
    XCTAssertFalse(logs.contains { $0.contains("gemini-key") })
  }

  func testGeminiMissingAPIKeyIsDistinguishedBeforeSending() async throws {
    let settings = MockProviderSettings()
    var requestWasSent = false
    let session = stubSession { request in
      requestWasSent = true
      return Self.response(for: request, json: "{}")
    }

    do {
      _ = try await GeminiClient(
        session: session,
        settingsStore: settings,
        log: { _ in }
      ).request(input: "Hi")
      XCTFail("Expected the missing Gemini key to fail")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.kind, .missingCredential)
      XCTAssertTrue(error.connectionDescription.contains("No Gemini API key could be loaded"))
    }
    XCTAssertFalse(requestWasSent)
  }

  func testGeminiInvalidAPIKeySurfacesGoogleReason() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "invalid-key"
    let session = stubSession { request in
      Self.response(
        for: request,
        statusCode: 400,
        json: """
          {"error":{"code":400,"message":"API key not valid. Please pass a valid API key.",
          "status":"INVALID_ARGUMENT","details":[{"reason":"API_KEY_INVALID"}]}}
          """
      )
    }

    do {
      _ = try await GeminiClient(
        session: session,
        settingsStore: settings,
        log: { _ in }
      ).request(input: "Hi")
      XCTFail("Expected the invalid Gemini key to fail")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.kind, .authentication)
      XCTAssertTrue(error.connectionDescription.contains("Invalid API key."))
      XCTAssertTrue(error.connectionDescription.contains("HTTP 400 / INVALID_ARGUMENT"))
    }
  }

  func testGeminiNotFoundPresentsModelSummaryAndDetails() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    let session = stubSession { request in
      Self.response(
        for: request,
        statusCode: 404,
        json: #"{"error":{"code":404,"message":"Requested URL was not found.","status":"NOT_FOUND"}}"#
      )
    }

    do {
      _ = try await GeminiClient(
        session: session,
        settingsStore: settings,
        log: { _ in }
      ).request(input: "Hi")
      XCTFail("Expected the invalid Gemini endpoint to fail")
    } catch let error as AIServiceError {
      XCTAssertTrue(error.connectionDescription.contains("Model not found."))
      XCTAssertTrue(error.connectionDescription.contains("Selected model: gemini-3.6-flash"))
      XCTAssertTrue(error.connectionDescription.contains("HTTP 404 / NOT_FOUND"))
      XCTAssertFalse(error.connectionDescription.contains("Invalid or unavailable Gemini model"))
    }
  }

  func testGeminiHTTPFailuresPresentConciseCategoryBeforeDetails() async throws {
    let cases: [(Int, String, String, AIProviderFailureKind)] = [
      (401, "UNAUTHENTICATED", "Invalid API key.", .authentication),
      (408, "DEADLINE_EXCEEDED", "Request timed out.", .unavailable),
      (429, "RESOURCE_EXHAUSTED", "Quota exceeded. Please retry later.", .unavailable),
      (500, "INTERNAL", "Gemini service unavailable.", .unavailable)
    ]

    for (statusCode, apiStatus, summary, expectedKind) in cases {
      let settings = MockProviderSettings()
      settings.geminiAPIKey = "gemini-key"
      let session = stubSession { request in
        Self.response(
          for: request,
          statusCode: statusCode,
          json: """
            {"error":{"code":\(statusCode),"message":"Detailed API response for model quota.",
            "status":"\(apiStatus)"}}
            """
        )
      }

      do {
        _ = try await GeminiClient(
          session: session,
          settingsStore: settings,
          log: { _ in }
        ).request(input: "Hi")
        XCTFail("Expected HTTP \(statusCode) to fail")
      } catch let error as AIServiceError {
        XCTAssertEqual(error.kind, expectedKind)
        guard case .provider(.gemini, _, let reason) = error else {
          return XCTFail("Expected a Gemini provider error")
        }
        let presentedReason = try XCTUnwrap(reason)
        XCTAssertTrue(presentedReason.hasPrefix("\(summary)\n\n"))
        XCTAssertTrue(presentedReason.contains("HTTP \(statusCode) / \(apiStatus)"))
        XCTAssertFalse(presentedReason.contains("Invalid or unavailable Gemini model"))
      }
    }
  }

  func testGeminiJSONDecodingFailureSurfacesActualReason() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    let session = stubSession { request in
      Self.response(for: request, json: #"{"unexpected":true}"#)
    }

    do {
      _ = try await GeminiClient(
        session: session,
        settingsStore: settings,
        log: { _ in }
      ).request(input: "Hi")
      XCTFail("Expected Gemini response decoding to fail")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.kind, .invalidResponse)
      XCTAssertTrue(error.connectionDescription.contains("Gemini JSON decoding failed"))
      XCTAssertTrue(error.connectionDescription.contains("HTTP 200"))
    }
  }

  func testGeminiNetworkAndTimeoutFailuresAreDistinct() async throws {
    for (urlError, expectedReason) in [
      (URLError(.notConnectedToInternet), "Gemini network failure"),
      (URLError(.timedOut), "Gemini request timed out after 45 seconds")
    ] {
      let settings = MockProviderSettings()
      settings.geminiAPIKey = "gemini-key"
      let session = stubSession { _ in throw urlError }

      do {
        _ = try await GeminiClient(
          session: session,
          settingsStore: settings,
          log: { _ in }
        ).request(input: "Hi")
        XCTFail("Expected Gemini transport to fail")
      } catch let error as AIServiceError {
        XCTAssertEqual(error.kind, .unavailable)
        XCTAssertTrue(error.connectionDescription.contains(expectedReason))
      }
    }
  }

  func testOllamaUsesLocalChatAPIWithoutRequiringAKey() async throws {
    let settings = MockProviderSettings()
    let session = stubSession { request in
      XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:11434/api/chat")
      XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["model"] as? String, "llama3.2")
      XCTAssertEqual(body["stream"] as? Bool, false)
      let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
      XCTAssertEqual(messages.map { $0["role"] as? String }, ["system", "user"])
      return Self.response(
        for: request,
        json: """
          {"model":"llama3.2","message":{"role":"assistant","content":"A local reply."},"done":true}
          """
      )
    }

    let output = try await OllamaClient(
      session: session,
      settingsStore: settings
    ).request(input: "Hi")

    XCTAssertEqual(output, "A local reply.")
  }

  @MainActor
  func testOllamaStreamsNewlineDelimitedChunks() async throws {
    let settings = MockProviderSettings()
    let session = stubSession { request in
      let body = try self.jsonBody(request)
      XCTAssertEqual(body["stream"] as? Bool, true)
      return Self.response(
        for: request,
        contentType: "application/x-ndjson",
        json: """
          {"message":{"role":"assistant","content":"Local"},"done":false}
          {"message":{"role":"assistant","content":" response."},"done":true}
          """
      )
    }
    var updates: [String] = []

    let output = try await OllamaService(
      client: OllamaClient(session: session, settingsStore: settings)
    ).request(input: "Hi") { updates.append($0) }

    XCTAssertEqual(updates, ["Local", "Local response."])
    XCTAssertEqual(output, "Local response.")
  }

  func testNativeInstructionsPreferShortActionableAnswers() {
    XCTAssertTrue(AIRequestStyle.notchInstructions.contains("one to three short"))
    XCTAssertTrue(AIRequestStyle.notchInstructions.contains("actionable"))
    XCTAssertTrue(AIRequestStyle.notchInstructions.contains("summary first"))
  }

  func testAssistantInstructionsKeepTheUserInControlAndForbidFalseLiveClaims() {
    let instructions = AIRequestStyle.notchInstructions
    XCTAssertTrue(instructions.contains("Work as a co-pilot"))
    XCTAssertTrue(instructions.contains("user remains the final decision-maker"))
    XCTAssertTrue(instructions.contains("Never fabricate live data"))
    XCTAssertTrue(instructions.contains("Never claim a Mac action succeeded"))
  }

  func testCoveLocalIdentityInstructionCoversRequiredQuestions() {
    let instructions = AIRequestStyle.coveLocalInstructions
    let requirements: [(question: String, requiredText: [String])] = [
      ("What is your name?", ["I'm Cove", "AI assistant for Mac"]),
      ("Who are you?", ["Cove", "inside the Cove application"]),
      ("Are you Siri?", ["clearly say no", "you are Cove"]),
      ("Are you ChatGPT?", ["clearly say no", "you are Cove"]),
      (
        "Which AI model are you?",
        ["distinguish Cove from the", "Apple's on-device system language model"]
      )
    ]

    for requirement in requirements {
      XCTAssertTrue(instructions.contains(requirement.question), requirement.question)
      for expectedText in requirement.requiredText {
        XCTAssertTrue(instructions.contains(expectedText), "\(requirement.question): \(expectedText)")
      }
    }
    for incorrectIdentity in ["Siri", "ChatGPT", "Gemini", "Claude", "Ollama"] {
      XCTAssertTrue(
        instructions.contains("Do not identify yourself as")
          && instructions.contains(incorrectIdentity)
      )
    }
  }

  @MainActor
  func testServiceWithoutStreamingPreservesFullResponseBehavior() async throws {
    var updates: [String] = []
    let service = StubAIService { "Complete response" }

    let output = try await service.request(input: "Hi") { updates.append($0) }

    XCTAssertEqual(output, "Complete response")
    XCTAssertTrue(updates.isEmpty)
  }

  func testUnavailableOllamaReturnsFriendlyFailure() async throws {
    let settings = MockProviderSettings()
    let session = stubSession { _ in
      throw URLError(.cannotConnectToHost)
    }

    do {
      _ = try await OllamaClient(
        session: session,
        settingsStore: settings
      ).request(input: "Hi")
      XCTFail("Expected Ollama to be unavailable")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.provider, .ollama)
      XCTAssertEqual(error.kind, .unavailable)
      XCTAssertEqual(error.localizedDescription, "Ollama isn't running.")
    }
  }

  func testUnavailableSelectedProviderFallsBackToConfiguredProvider() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .ollama,
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          if provider == .ollama {
            throw AIServiceError.provider(provider: .ollama, kind: .unavailable)
          }
          return "Fallback response"
        }
      },
      isConfigured: { $0 == .openAI }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Fallback response")
    XCTAssertEqual(attempts, [.ollama, .openAI])
  }

  func testFallbackDisabledReturnsSelectedProviderFailure() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .ollama,
      fallbackEnabled: false,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          throw AIServiceError.provider(provider: provider, kind: .unavailable)
        }
      },
      isConfigured: { _ in true }
    )

    do {
      _ = try await service.request(input: "Hi")
      XCTFail("Expected provider failure")
    } catch { XCTAssertEqual(error.localizedDescription, "Ollama isn't running.") }
    XCTAssertEqual(attempts, [.ollama])
  }

  func testEmptyPrimaryResponseUsesConfiguredFallback() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .gemini,
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          return provider == .gemini ? "   " : "Claude response"
        }
      },
      isConfigured: { $0 == .claude }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Claude response")
    XCTAssertEqual(attempts, [.gemini, .claude])
  }

  func testNoConfiguredProviderReturnsFriendlyMessage() async throws {
    let service = ProviderFallbackService(
      selectedProvider: .openAI,
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          if provider == .openAI {
            throw AIServiceError.provider(provider: provider, kind: .missingCredential)
          }
          throw AIServiceError.provider(provider: provider, kind: .unavailable)
        }
      },
      isConfigured: { $0 == .ollama }
    )

    do {
      _ = try await service.request(input: "Hi")
      XCTFail("Expected provider failure")
    } catch { XCTAssertEqual(error.localizedDescription, "No OpenAI API key is configured.") }
  }

  func testCoveLocalNeverFallsBackToCloud() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .coveLocal,
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          throw AIServiceError.provider(
            provider: provider,
            kind: .unavailable,
            message: "The local model is unavailable."
          )
        }
      },
      isConfigured: { _ in true }
    )

    do {
      _ = try await service.request(input: "Private prompt")
      XCTFail("Expected Cove Local to surface its local runtime error")
    } catch let error as AIServiceError {
      XCTAssertEqual(error.provider, .coveLocal)
      XCTAssertEqual(error.localizedDescription, "The local model is unavailable.")
    }
    XCTAssertEqual(attempts, [.coveLocal])
  }

  func testProviderOrderAndNamesKeepCoveLocalDistinctFromOllama() {
    XCTAssertEqual(
      AIProvider.allCases,
      [.coveLocal, .gemini, .openAI, .claude, .ollama]
    )
    XCTAssertEqual(AIProvider.coveLocal.displayName, "Cove Local")
    XCTAssertEqual(AIProvider.ollama.displayName, "Ollama")
    XCTAssertEqual(AIProvider.ollama.rawValue, "local")
  }

  func testFactoryReadsProviderSelectionForEachNewRequest() async throws {
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "gemini-key"
    settings.claudeAPIKey = "claude-key"
    var requestedHosts: [String] = []
    let session = stubSession { request in
      requestedHosts.append(try XCTUnwrap(request.url?.host))
      if request.url?.host == "generativelanguage.googleapis.com" {
        return Self.response(
          for: request,
          json: "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Gemini\"}]}}]}"
        )
      }
      return Self.response(
        for: request,
        json: "{\"content\":[{\"type\":\"text\",\"text\":\"Claude\"}]}"
      )
    }

    settings.aiProvider = .gemini
    let gemini = try await AIServiceFactory.makeService(
      settingsStore: settings,
      session: session
    ).request(input: "Hi")

    settings.aiProvider = .claude
    let claude = try await AIServiceFactory.makeService(
      settingsStore: settings,
      session: session
    ).request(input: "Hi")

    XCTAssertEqual(gemini, "Gemini")
    XCTAssertEqual(claude, "Claude")
    XCTAssertEqual(
      requestedHosts,
      ["generativelanguage.googleapis.com", "api.anthropic.com"]
    )
  }

  private func stubSession(
    handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
  ) -> URLSession {
    StubURLProtocol.handler = handler
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: configuration)
  }

  private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
    let data = try XCTUnwrap(request.httpBody ?? bodyStreamData(request))
    return try XCTUnwrap(
      JSONSerialization.jsonObject(with: data) as? [String: Any]
    )
  }

  private func bodyStreamData(_ request: URLRequest) -> Data? {
    guard let stream = request.httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }
    var data = Data()
    let bufferSize = 1_024
    var buffer = [UInt8](repeating: 0, count: bufferSize)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: bufferSize)
      guard count > 0 else { break }
      data.append(buffer, count: count)
    }
    return data
  }

  private static func response(
    for request: URLRequest,
    statusCode: Int = 200,
    contentType: String = "application/json",
    json: String
  ) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
      url: request.url!,
      statusCode: statusCode,
      httpVersion: nil,
      headerFields: ["Content-Type": contentType]
    )!
    return (response, Data(json.utf8))
  }
}

private final class MockProviderSettings: AIProviderSettings {
  var aiProvider: AIProvider = .openAI
  var aiFallbackEnabled = true
  var openAIModel: OpenAIModel = .gpt5
  var claudeModel: ClaudeModel = .sonnet
  var geminiModel: GeminiModel = .flash
  var ollamaModel: OllamaModel = .llama
  var openAIAPIKey: String?
  var claudeAPIKey: String?
  var geminiAPIKey: String?
  var ollamaAPIKey: String?

  func isAIProviderConfigured(_ provider: AIProvider) -> Bool {
    switch provider {
    case .coveLocal:
      return true
    case .openAI:
      return openAIAPIKey?.isEmpty == false
    case .claude:
      return claudeAPIKey?.isEmpty == false
    case .gemini:
      return geminiAPIKey?.isEmpty == false
    case .ollama:
      return true
    }
  }
}

private struct StubAIService: AIService {
  let response: () async throws -> String

  init(response: @escaping () async throws -> String) {
    self.response = response
  }

  func request(input: String) async throws -> String {
    try await response()
  }
}

private final class StubURLProtocol: URLProtocol {
  static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

  override class func canInit(with request: URLRequest) -> Bool {
    true
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    request
  }

  override func startLoading() {
    guard let handler = Self.handler else {
      client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
      return
    }

    do {
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch {
      client?.urlProtocol(self, didFailWithError: error)
    }
  }

  override func stopLoading() {}
}
