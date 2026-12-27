import Foundation

struct OpenAIResponse: Decodable {
  let id: String
  let model: String
  let status: String?
  let output: [OutputItem]

  var outputText: String {
    output
      .flatMap(\.content)
      .filter { $0.type == "output_text" }
      .compactMap(\.text)
      .joined()
  }

  struct OutputItem: Decodable {
    let content: [Content]

    private enum CodingKeys: String, CodingKey {
      case content
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      content = try container.decodeIfPresent([Content].self, forKey: .content) ?? []
    }
  }

  struct Content: Decodable {
    let type: String
    let text: String?
  }
}

struct OpenAIAPIError: Decodable {
  let message: String
  let type: String?
  let code: String?
  let param: String?
}

enum OpenAIClientError: LocalizedError {
  case missingAPIKey
  case emptyResponse, incompleteResponse, failedResponse
  case invalidResponse
  case requestEncoding(Error)
  case transport(Error)
  case api(statusCode: Int, error: OpenAIAPIError)
  case response(OpenAIAPIError)
  case responseDecoding(Error)

  var errorDescription: String? {
    switch self {
    case .failedResponse: return "OpenAI reported a failed response."
    case .emptyResponse: return "OpenAI returned an empty response."
    case .incompleteResponse: return "OpenAI did not complete the response."
    case .missingAPIKey: return "No OpenAI API key is configured."
    case .invalidResponse: return "OpenAI returned an invalid HTTP response."
    case .requestEncoding: return "The OpenAI request could not be encoded."
    case .transport: return "The OpenAI request failed."
    case .api(let statusCode, _): return "OpenAI returned HTTP \(statusCode)."
    case .response: return "OpenAI could not complete the response."
    case .responseDecoding: return "The OpenAI response could not be decoded."
    }
  }

  var aiServiceError: AIServiceError {
    switch self {
    case .failedResponse: return .provider(provider: .openAI, kind: .requestFailed)
    case .emptyResponse: return .provider(provider: .openAI, kind: .emptyResponse)
    case .incompleteResponse: return .provider(provider: .openAI, kind: .incompleteResponse)
    case .missingAPIKey:
      return .provider(provider: .openAI, kind: .missingCredential)
    case .transport(let error):
      if error is CancellationError || (error as? URLError)?.code == .cancelled {
        return .provider(provider: .openAI, kind: .cancellation, message: nil)
      }
      return .provider(provider: .openAI, kind: (error as? URLError)?.code == .timedOut ? .timeout : .transport, message: nil)
    case .api(let statusCode, _):
      if statusCode == 401 || statusCode == 403 {
        return .provider(provider: .openAI, kind: .authentication)
      }
      if statusCode == 408 || statusCode == 504 {
        return .provider(provider: .openAI, kind: .timeout, message: nil)
      }
      if statusCode == 429 { return .provider(provider: .openAI, kind: .rateLimited) }
      if statusCode >= 500 {
        return .provider(provider: .openAI, kind: .unavailable)
      }
      return .provider(
        provider: .openAI,
        kind: .requestFailed,
        message: nil
      )
    case .response:
      return .provider(
        provider: .openAI,
        kind: .requestFailed,
        message: nil
      )
    case .invalidResponse, .requestEncoding, .responseDecoding:
      return .provider(provider: .openAI, kind: .invalidResponse)
    }
  }
}

final class OpenAIClient {
  typealias Completion = (Result<OpenAIResponse, OpenAIClientError>) -> Void

  private let endpoint = URL(string: "https://api.openai.com/v1/responses")!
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

  func send(input: String) async throws -> OpenAIResponse {
    guard let apiKey = Self.nonEmpty(settingsStore.openAIAPIKey) else {
      throw OpenAIClientError.missingAPIKey
    }

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

    do {
      let envelope: ResponseEnvelope = try await httpClient.send(
        request,
        body: RequestBody(
          model: settingsStore.openAIModel.rawValue,
          instructions: AIRequestStyle.notchInstructions,
          input: input,
          reasoning: .init(effort: "minimal"),
          maxOutputTokens: 512,
          stream: nil
        )
      )
      if let responseError = envelope.error {
        throw OpenAIClientError.response(responseError)
      }
      return envelope.response
    } catch let error as OpenAIClientError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw Self.map(error)
    } catch {
      throw OpenAIClientError.responseDecoding(error)
    }
  }

  func sendStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    guard let apiKey = Self.nonEmpty(settingsStore.openAIAPIKey) else {
      throw OpenAIClientError.missingAPIKey
    }

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

    var output = ""
    var completed = false
    do {
      try await streamingHTTPClient.sendServerSentEvents(
        request,
        body: RequestBody(
          model: settingsStore.openAIModel.rawValue,
          instructions: AIRequestStyle.notchInstructions,
          input: input,
          reasoning: .init(effort: "minimal"),
          maxOutputTokens: 512,
          stream: true
        )
      ) { data in
        guard !completed else { return }
        let event = try JSONDecoder().decode(StreamEvent.self, from: data)
        if event.type == "response.output_text.delta", let delta = event.delta {
          output += delta
          await onPartialResponse(output)
        } else if event.type == "response.completed" {
          completed = true
        } else if event.type == "response.failed" {
          throw OpenAIClientError.failedResponse
        } else if event.type == "response.incomplete" {
          throw OpenAIClientError.incompleteResponse
        } else if event.type == "error", let error = event.error {
          throw OpenAIClientError.response(error)
        }
      }
    } catch let error as OpenAIClientError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw Self.map(error)
    } catch {
      throw OpenAIClientError.responseDecoding(error)
    }

    guard completed else { throw OpenAIClientError.incompleteResponse }
    let trimmedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedOutput.isEmpty else {
      throw OpenAIClientError.emptyResponse
    }
    return trimmedOutput
  }

  func send(input: String, completion: @escaping Completion) {
    Task {
      do {
        completion(.success(try await send(input: input)))
      } catch let error as OpenAIClientError {
        completion(.failure(error))
      } catch {
        completion(.failure(.transport(error)))
      }
    }
  }

  private static func map(_ error: JSONHTTPClientError) -> OpenAIClientError {
    switch error {
    case .requestEncoding(let error):
      return .requestEncoding(error)
    case .transport(let error):
      return .transport(error)
    case .invalidResponse:
      return .invalidResponse
    case .http(let statusCode, let data):
      let apiError = (try? JSONDecoder().decode(ErrorEnvelope.self, from: data).error)
        ?? OpenAIAPIError(
          message: HTTPURLResponse.localizedString(forStatusCode: statusCode),
          type: nil,
          code: nil,
          param: nil
        )
      return .api(statusCode: statusCode, error: apiError)
    case .responseDecoding(let error):
      return .responseDecoding(error)
    }
  }

  private static func nonEmpty(_ value: String?) -> String? {
    let value = value?.trimmingCharacters(in: .whitespacesAndNewlines)
    return value?.isEmpty == false ? value : nil
  }

  private struct RequestBody: Encodable {
    let model: String
    let instructions: String
    let input: String
    let reasoning: Reasoning
    let maxOutputTokens: Int
    let stream: Bool?

    enum CodingKeys: String, CodingKey {
      case model
      case instructions
      case input
      case reasoning
      case maxOutputTokens = "max_output_tokens"
      case stream
    }
  }

  private struct StreamEvent: Decodable {
    let type: String
    let delta: String?
    let error: OpenAIAPIError?
  }

  private struct Reasoning: Encodable {
    let effort: String
  }

  private struct ErrorEnvelope: Decodable {
    let error: OpenAIAPIError
  }

  private struct ResponseEnvelope: Decodable {
    let response: OpenAIResponse
    let error: OpenAIAPIError?

    init(from decoder: Decoder) throws {
      response = try OpenAIResponse(from: decoder)
      let container = try decoder.container(keyedBy: CodingKeys.self)
      error = try container.decodeIfPresent(OpenAIAPIError.self, forKey: .error)
    }

    private enum CodingKeys: String, CodingKey {
      case error
    }
  }
}
