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
        let event = try JSONDecoder().decode(StreamEvent.self, from: data)
        if event.type == "content_block_delta",
           event.delta?.type == "text_delta",
           let text = event.delta?.text {
          output += text
          await onPartialResponse(output)
        } else if event.type == "error", let error = event.error {
          throw AIServiceError.provider(
            provider: .claude,
            kind: .requestFailed,
            message: error.message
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
    let type: String
    let text: String?
  }
}
