import Foundation

final class OllamaClient {
  private let endpoint = URL(string: "http://127.0.0.1:11434/api/chat")!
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

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 5
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let apiKey = nonEmpty(settingsStore.ollamaAPIKey) {
      request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    }

    var output = ""
    var completed = false
    do {
      try await streamingHTTPClient.sendNewlineDelimitedJSON(
        request,
        body: requestBody(input: input, stream: true)
      ) { data in
        guard !completed else { return }
        let response = try JSONDecoder().decode(ResponseBody.self, from: data)
        if response.done == true {
          guard response.doneReason != "length" else { throw AIServiceError.provider(provider: .ollama, kind: .incompleteResponse) }
          completed = true
        }
        let delta = response.message.content
        guard !delta.isEmpty else { return }
        output += delta
        await onPartialResponse(output)
      }
    } catch let error as AIServiceError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw AIServiceError.from(
        error,
        provider: .ollama,
        apiMessage: Self.apiMessage(from: error)
      )
    } catch {
      throw AIServiceError.provider(provider: .ollama, kind: .invalidResponse)
    }

    guard completed else { throw AIServiceError.provider(provider: .ollama, kind: .incompleteResponse) }
    let trimmedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedOutput.isEmpty else {
      throw AIServiceError.provider(provider: .ollama, kind: .emptyResponse)
    }
    return trimmedOutput
  }

  private func requestBody(input: String, stream: Bool) -> RequestBody {
    RequestBody(
      model: settingsStore.ollamaModel.rawValue,
      messages: [
        .init(role: "system", content: AIRequestStyle.notchInstructions),
        .init(role: "user", content: input)
      ],
      stream: stream,
      options: .init(numPredict: 512)
    )
  }

  func request(input: String) async throws -> String {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 5
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let apiKey = nonEmpty(settingsStore.ollamaAPIKey) {
      request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    }

    do {
      let response: ResponseBody = try await httpClient.send(
        request,
        body: requestBody(input: input, stream: false)
      )
      if response.done == false || response.doneReason == "length" {
        throw AIServiceError.provider(provider: .ollama, kind: .incompleteResponse)
      }
      let output = response.message.content
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !output.isEmpty else {
        throw AIServiceError.provider(provider: .ollama, kind: .emptyResponse)
      }
      return output
    } catch let error as AIServiceError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw AIServiceError.from(
        error,
        provider: .ollama,
        apiMessage: Self.apiMessage(from: error)
      )
    }
  }

  private func nonEmpty(_ value: String?) -> String? {
    let value = value?.trimmingCharacters(in: .whitespacesAndNewlines)
    return value?.isEmpty == false ? value : nil
  }

  private static func apiMessage(from error: JSONHTTPClientError) -> String? {
    guard case .http(_, let data) = error else { return nil }
    return try? JSONDecoder().decode(ErrorEnvelope.self, from: data).error
  }

  private struct RequestBody: Encodable {
    let model: String
    let messages: [Message]
    let stream: Bool
    let options: Options
  }

  private struct Message: Codable {
    let role: String
    let content: String
  }

  private struct Options: Encodable {
    let numPredict: Int

    enum CodingKeys: String, CodingKey {
      case numPredict = "num_predict"
    }
  }

  private struct ResponseBody: Decodable {
    let message: Message
    let done: Bool?
    let doneReason: String?
    enum CodingKeys: String, CodingKey { case message, done; case doneReason = "done_reason" }
  }

  private struct ErrorEnvelope: Decodable {
    let error: String
  }
}
