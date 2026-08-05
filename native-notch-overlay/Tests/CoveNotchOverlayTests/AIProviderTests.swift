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
      XCTAssertEqual(
        (generationConfig["thinkingConfig"] as? [String: Any])?["thinkingLevel"] as? String,
        "minimal"
      )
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
      XCTAssertEqual(error.provider, .local)
      XCTAssertEqual(error.kind, .unavailable)
      XCTAssertEqual(error.localizedDescription, "Ollama isn't running.")
    }
  }

  func testUnavailableSelectedProviderFallsBackToConfiguredProvider() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .local,
      fallbackEnabled: true,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          if provider == .local {
            throw AIServiceError.provider(provider: .local, kind: .unavailable)
          }
          return "Fallback response"
        }
      },
      isConfigured: { $0 == .openAI }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Fallback response")
    XCTAssertEqual(attempts, [.local, .openAI])
  }

  func testFallbackDisabledReturnsSelectedProviderFailure() async throws {
    var attempts: [AIProvider] = []
    let service = ProviderFallbackService(
      selectedProvider: .local,
      fallbackEnabled: false,
      serviceBuilder: { provider in
        StubAIService {
          attempts.append(provider)
          throw AIServiceError.provider(provider: provider, kind: .unavailable)
        }
      },
      isConfigured: { _ in true }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "Ollama isn't running.")
    XCTAssertEqual(attempts, [.local])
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
      isConfigured: { $0 == .local }
    )

    let output = try await service.request(input: "Hi")

    XCTAssertEqual(output, "No AI provider is configured.")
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
    json: String
  ) -> (HTTPURLResponse, Data) {
    let response = HTTPURLResponse(
      url: request.url!,
      statusCode: statusCode,
      httpVersion: nil,
      headerFields: ["Content-Type": "application/json"]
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
    case .openAI:
      return openAIAPIKey?.isEmpty == false
    case .claude:
      return claudeAPIKey?.isEmpty == false
    case .gemini:
      return geminiAPIKey?.isEmpty == false
    case .local:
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
