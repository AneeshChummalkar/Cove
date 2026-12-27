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

          data: {"candidates":[{"content":{"parts":[{"text":" response."}]},"finishReason":"STOP"}]}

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

  func testGeminiFailureDoesNotExposeProviderEchoOrTransportDetails() async throws {
    let secret = "PRIVATE-PROMPT-AND-KEY"
    let settings = MockProviderSettings()
    settings.geminiAPIKey = "fixture"
    for transport in [false, true] {
      var logs: [String] = []
      let session = stubSession { request in
        if transport { throw NSError(domain: "fixture", code: 3, userInfo: [NSLocalizedDescriptionKey: secret]) }
        return Self.response(for: request, statusCode: 400,
          json: "{\"error\":{\"code\":400,\"message\":\"\(secret)\",\"status\":\"\(secret)\"}}")
      }
      do {
        _ = try await GeminiClient(session: session, settingsStore: settings, log: { logs.append($0) }).request(input: secret)
        XCTFail("Expected failure")
      } catch let error as AIServiceError {
        XCTAssertFalse(error.connectionDescription.contains(secret))
        XCTAssertFalse(logs.joined().contains(secret))
      }
    }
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
      XCTAssertTrue(error.connectionDescription.contains("Model not found."))
      XCTAssertFalse(error.connectionDescription.contains("The requested model is unavailable."))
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
      (408, "DEADLINE_EXCEEDED", "Request timed out.", .timeout),
      (429, "RESOURCE_EXHAUSTED", "Request limited. Please retry later.", .rateLimited),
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
        XCTAssertEqual(error.kind, urlError.code == .timedOut ? .timeout : .transport)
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
      XCTAssertEqual(error.kind, .transport)
      XCTAssertEqual(error.localizedDescription, "Cove couldn't reach Ollama. Check the connection and try again.")
    }
  }

  func testUnavailableSelectedProviderFallsBackToConfiguredProvider() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .gemini,
      authorizedCloudProviders: [.gemini, .openAI],
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          if provider == .gemini {
            throw AIServiceError.provider(provider: .gemini, kind: .unavailable)
          }
          return "Fallback response"
        }
      },
      isConfigured: { [.gemini, .openAI].contains($0) }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Fallback response")
    XCTAssertEqual(attempts, [.gemini, .openAI])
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
    } catch { XCTAssertEqual(error.localizedDescription, "Ollama is unavailable. Check that it is running and try again.") }
    XCTAssertEqual(attempts, [.ollama])
  }

  func testEmptyPrimaryResponseUsesConfiguredFallback() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .gemini,
      authorizedCloudProviders: [.gemini, .claude],
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          return provider == .gemini ? "   " : "Claude response"
        }
      },
      isConfigured: { [.gemini, .claude].contains($0) }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Claude response")
    XCTAssertEqual(attempts, [.gemini, .claude])
  }

  func testNoConfiguredProviderReturnsFriendlyMessage() async throws {
    let service = ProviderFallbackService(
      selectedProvider: .openAI,
      authorizedCloudProviders: [.openAI],
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          if provider == .openAI {
            throw AIServiceError.provider(provider: provider, kind: .missingCredential)
          }
          throw AIServiceError.provider(provider: provider, kind: .unavailable)
        }
      },
      isConfigured: { _ in false }
    )

    do {
      _ = try await service.request(input: "Hi")
      XCTFail("Expected provider failure")
    } catch {
      XCTAssertEqual((error as? AIServiceError)?.kind, .notConfigured)
      XCTAssertEqual(error.localizedDescription, "Configure OpenAI in AI Settings, then try again.")
    }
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
    settings.authorizedCloudProviders = [.gemini, .claude]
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

  private func providerFixture(provider: AIProvider, payload: String) -> any AIService {
    let settings = MockProviderSettings()
    settings.openAIAPIKey = "fixture"; settings.claudeAPIKey = "fixture"; settings.geminiAPIKey = "fixture"
    let session = stubSession { request in
      Self.response(for: request, contentType: provider == .ollama ? "application/x-ndjson" : "text/event-stream", json: payload)
    }
    switch provider {
    case .openAI: return OpenAIService(client: OpenAIClient(session: session, settingsStore: settings))
    case .claude: return ClaudeService(client: ClaudeClient(session: session, settingsStore: settings))
    case .gemini: return GeminiService(client: GeminiClient(session: session, settingsStore: settings, log: { _ in }))
    case .ollama: return OllamaService(client: OllamaClient(session: session, settingsStore: settings))
    case .coveLocal: fatalError("Remote stream fixture only")
    }
  }

  @MainActor
  func testRemoteStreamsRequireTerminalEvidenceBeforeOrAfterPartial() async {
    let partials: [(AIProvider, String)] = [
      (.openAI, "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Partial\"}\n\n"),
      (.claude, "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Partial\"}}\n\n"),
      (.gemini, "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Partial\"}]}}]}\n\n"),
      (.ollama, "{\"message\":{\"role\":\"assistant\",\"content\":\"Partial\"},\"done\":false}\n")
    ]
    for (provider, partial) in partials {
      for payload in ["", partial] {
        var updates: [String] = []
        do { _ = try await providerFixture(provider: provider, payload: payload).request(input: "Fixture", onPartialResponse: { updates.append($0) }); XCTFail("EOF must not imply success") }
        catch { XCTAssertEqual((error as? AIServiceError)?.kind, .incompleteResponse, "Provider: \(provider)") }
        XCTAssertEqual(updates, payload.isEmpty ? [] : ["Partial"])
      }
    }
  }

  @MainActor
  func testRemoteStreamsEmptyTerminalIsEmptyResponse() async {
    let terminals: [(AIProvider, String)] = [
      (.openAI, "data: {\"type\":\"response.completed\"}\n\n"),
      (.claude, "data: {\"type\":\"message_stop\"}\n\n"),
      (.gemini, "data: {\"candidates\":[{\"finishReason\":\"STOP\"}]}\n\n"),
      (.ollama, "{\"message\":{\"role\":\"assistant\",\"content\":\"\"},\"done\":true}\n")
    ]
    for (provider, payload) in terminals {
      do { _ = try await providerFixture(provider: provider, payload: payload).request(input: "Fixture", onPartialResponse: { _ in }); XCTFail("Expected empty response") }
      catch { XCTAssertEqual((error as? AIServiceError)?.kind, .emptyResponse, "Provider: \(provider)") }
    }
  }

  @MainActor
  func testExplicitStreamFailureRefusalAndTruncationAreNotSuccess() async {
    let failures: [(AIProvider, String, AIProviderFailureKind)] = [
      (.openAI, "data: {\"type\":\"response.failed\"}\n\n", .requestFailed),
      (.openAI, "data: {\"type\":\"response.incomplete\"}\n\n", .incompleteResponse),
      (.claude, "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"refusal\"}}\n\n", .refusal),
      (.claude, "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"max_tokens\"}}\n\n", .incompleteResponse),
      (.gemini, "data: {\"candidates\":[{\"finishReason\":\"SAFETY\"}]}\n\n", .guardrail),
      (.gemini, "data: {\"candidates\":[{\"finishReason\":\"MAX_TOKENS\"}]}\n\n", .incompleteResponse),
      (.ollama, "{\"message\":{\"role\":\"assistant\",\"content\":\"Partial\"},\"done\":true,\"done_reason\":\"length\"}\n", .incompleteResponse)
    ]
    for (provider, payload, kind) in failures {
      do { _ = try await providerFixture(provider: provider, payload: payload).request(input: "Fixture", onPartialResponse: { _ in }); XCTFail("Expected typed failure") }
      catch { XCTAssertEqual((error as? AIServiceError)?.kind, kind) }
    }
  }

  @MainActor
  func testRemoteStreamsIgnoreTextAfterSuccessfulTerminal() async throws {
    let fixtures: [(AIProvider, String)] = [
      (.openAI, "data: {\"type\":\"response.output_text.delta\",\"delta\":\"Complete\"}\n\ndata: {\"type\":\"response.completed\"}\n\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Late\"}\n\n"),
      (.claude, "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Complete\"}}\n\ndata: {\"type\":\"message_stop\"}\n\ndata: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"Late\"}}\n\n"),
      (.gemini, "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Complete\"}]},\"finishReason\":\"STOP\"}]}\n\ndata: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Late\"}]}}]}\n\n"),
      (.ollama, "{\"message\":{\"role\":\"assistant\",\"content\":\"Complete\"},\"done\":true}\n{\"message\":{\"role\":\"assistant\",\"content\":\"Late\"},\"done\":false}\n")
    ]
    for (provider, payload) in fixtures {
      var updates: [String] = []
      let output = try await providerFixture(provider: provider, payload: payload).request(input: "Fixture", onPartialResponse: { updates.append($0) })
      XCTAssertEqual(output, "Complete")
      XCTAssertEqual(updates, ["Complete"])
    }
  }

  func testExplicitIncompleteNonstreamOutputIsNotSuccessful() async {
    let fixtures: [(AIProvider, String)] = [
      (.openAI, #"{"id":"fixture","model":"fixture","status":"incomplete","output":[{"content":[{"type":"output_text","text":"Partial"}]}]}"#),
      (.claude, #"{"content":[{"type":"text","text":"Partial"}],"stop_reason":"max_tokens"}"#),
      (.gemini, #"{"candidates":[{"content":{"parts":[{"text":"Partial"}]},"finishReason":"MAX_TOKENS"}]}"#),
      (.ollama, #"{"message":{"role":"assistant","content":"Partial"},"done":false}"#)
    ]
    for (provider, payload) in fixtures {
      do { _ = try await providerFixture(provider: provider, payload: payload).request(input: "Fixture"); XCTFail("Incomplete output must fail") }
      catch { XCTAssertEqual((error as? AIServiceError)?.kind, .incompleteResponse) }
    }
  }

  func testGeminiCancellationDoesNotExposeTransportDescription() async {
    let secret = "PRIVATE-CANCELLATION-URL-KEY"
    let settings = MockProviderSettings(); settings.geminiAPIKey = "fixture"
    var logs: [String] = []
    let session = stubSession { _ in throw NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled, userInfo: [NSLocalizedDescriptionKey: secret]) }
    do { _ = try await GeminiClient(session: session, settingsStore: settings, log: { logs.append($0) }).request(input: "Fixture"); XCTFail("Expected cancellation") }
    catch {
      XCTAssertEqual((error as? AIServiceError)?.kind, .cancellation)
      XCTAssertFalse(error.localizedDescription.contains(secret))
      XCTAssertFalse((error as? AIServiceError)?.connectionDescription.contains(secret) == true)
      XCTAssertFalse(logs.joined().contains(secret))
    }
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
  var authorizedCloudProviders: Set<AIProvider> = []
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
