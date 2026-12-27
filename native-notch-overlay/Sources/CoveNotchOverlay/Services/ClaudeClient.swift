import Foundation

final class ClaudeClient {
  private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
  private let httpClient: JSONHTTPClient
  private let streamingHTTPClient: StreamingHTTPClient
  private let settingsStore: any AIProviderSettings

  init(
    session: URLSession = .shared,
    settingsStore: any AIProviderSettings = SettingsStore.shared
  ) {
    httpClient = JSONHTTPClient(session: session)
    streamingHTTPClient = StreamingHTTPClient(session: session)
    self.settingsStore = settingsStore
  }

  func request(input: String) async throws -> String {
    guard let apiKey = nonEmpty(settingsStore.claudeAPIKey) else {
      throw AIServiceError.provider(provider: .claude, kind: .missingCredential)
    }

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

    do {
      let response: ResponseBody = try await httpClient.send(
        request,
        body: RequestBody(
          model: settingsStore.claudeModel.rawValue,
          maxTokens: 512,
          system: AIRequestStyle.notchInstructions,
          messages: [.init(role: "user", content: input)],
          stream: nil
        )
      )
      if response.stopReason == "refusal" { throw AIServiceError.provider(provider: .claude, kind: .refusal) }
      if response.stopReason == "max_tokens" || response.stopReason == "model_context_window_exceeded" {
        throw AIServiceError.provider(provider: .claude, kind: .incompleteResponse)
      }
      let output = response.content
        .filter { $0.type == "text" }
        .compactMap(\.text)
        .joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !output.isEmpty else {
        throw AIServiceError.provider(provider: .claude, kind: .emptyResponse)
      }
      return output
    } catch let error as AIServiceError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw AIServiceError.from(
        error,
        provider: .claude,
        apiMessage: Self.apiMessage(from: error)
      )
    } catch {
      throw AIServiceError.provider(provider: .claude, kind: .invalidResponse)
    }
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    guard let apiKey = nonEmpty(settingsStore.claudeAPIKey) else {
      throw AIServiceError.provider(provider: .claude, kind: .missingCredential)
    }

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

    var output = ""
    var completed = false
    do {
      try await streamingHTTPClient.sendServerSentEvents(
        request,
        body: RequestBody(
          model: settingsStore.claudeModel.rawValue,
          maxTokens: 512,
          system: AIRequestStyle.notchInstructions,
          messages: [.init(role: "user", content: input)],
          stream: true
        )
      ) { data in
        guard !completed else { return }
        let event = try JSONDecoder().decode(StreamEvent.self, from: data)
        if event.type == "content_block_delta",
           event.delta?.type == "text_delta",
           let text = event.delta?.text {
          output += text
          await onPartialResponse(output)
        } else if event.type == "message_delta", let reason = event.delta?.stopReason {
          if reason == "refusal" { throw AIServiceError.provider(provider: .claude, kind: .refusal) }
          if reason == "max_tokens" || reason == "model_context_window_exceeded" {
            throw AIServiceError.provider(provider: .claude, kind: .incompleteResponse)
          }
        } else if event.type == "message_stop" {
          completed = true
        } else if event.type == "error", event.error != nil {
          throw AIServiceError.provider(
            provider: .claude,
            kind: .requestFailed,
            message: nil
          )
        }
      }
    } catch let error as AIServiceError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw AIServiceError.from(
        error,
        provider: .claude,
        apiMessage: Self.apiMessage(from: error)
      )
    } catch {
      throw AIServiceError.provider(provider: .claude, kind: .invalidResponse)
    }

    guard completed else { throw AIServiceError.provider(provider: .claude, kind: .incompleteResponse) }
    let trimmedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedOutput.isEmpty else {
      throw AIServiceError.provider(provider: .claude, kind: .emptyResponse)
    }
    return trimmedOutput
  }

  private func nonEmpty(_ value: String?) -> String? {
    let value = value?.trimmingCharacters(in: .whitespacesAndNewlines)
    return value?.isEmpty == false ? value : nil
  }

  private static func apiMessage(from error: JSONHTTPClientError) -> String? {
    guard case .http(_, let data) = error else { return nil }
    return try? JSONDecoder().decode(ErrorEnvelope.self, from: data).error.message
  }

  private struct RequestBody: Encodable {
    let model: String
    let maxTokens: Int
    let system: String
    let messages: [Message]
    let stream: Bool?

    enum CodingKeys: String, CodingKey {
      case model
      case maxTokens = "max_tokens"
      case system
      case messages
      case stream
    }
  }

  private struct Message: Encodable {
    let role: String
    let content: String
  }

  private struct ResponseBody: Decodable {
    let content: [Content]
    let stopReason: String?
    enum CodingKeys: String, CodingKey { case content; case stopReason = "stop_reason" }
  }

  private struct Content: Decodable {
    let type: String
    let text: String?
  }

  private struct ErrorEnvelope: Decodable {
    let error: APIError
  }

  private struct APIError: Decodable {
    let message: String
  }

  private struct StreamEvent: Decodable {
    let type: String
    let delta: StreamDelta?
    let error: APIError?
  }

  private struct StreamDelta: Decodable {
    let type: String?
    let text: String?
    let stopReason: String?
    enum CodingKeys: String, CodingKey { case type, text; case stopReason = "stop_reason" }
  }
}
