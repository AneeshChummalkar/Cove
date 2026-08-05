import Foundation

final class GeminiClient {
  /// Google recommends pinning production apps to a specific stable model
  /// instead of a `latest` alias, which may resolve to a preview release.
  private static let productionModelIdentifier = "gemini-3.6-flash"

  private let httpClient: JSONHTTPClient
  private let settingsStore: any AIProviderSettings

  init(
    session: URLSession = .shared,
    settingsStore: any AIProviderSettings = SettingsStore.shared
  ) {
    httpClient = JSONHTTPClient(session: session)
    self.settingsStore = settingsStore
  }

  func request(input: String) async throws -> String {
    guard let apiKey = nonEmpty(settingsStore.geminiAPIKey) else {
      throw AIServiceError.provider(provider: .gemini, kind: .missingCredential)
    }
    guard let endpoint = endpoint(for: Self.productionModelIdentifier) else {
      throw AIServiceError.provider(provider: .gemini, kind: .invalidResponse)
    }

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

    do {
      let response: ResponseBody = try await httpClient.send(
        request,
        body: RequestBody(
          systemInstruction: .init(parts: [.init(text: AIRequestStyle.notchInstructions)]),
          contents: [.init(role: "user", parts: [.init(text: input)])],
          generationConfig: .init(
            maxOutputTokens: 512,
            thinkingConfig: .init(thinkingLevel: "minimal")
          )
        )
      )
      let output = response.candidates
        .flatMap(\.content.parts)
        .compactMap(\.text)
        .joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
      guard !output.isEmpty else {
        throw AIServiceError.provider(provider: .gemini, kind: .emptyResponse)
      }
      return output
    } catch let error as AIServiceError {
      throw error
    } catch let error as JSONHTTPClientError {
      throw AIServiceError.from(
        error,
        provider: .gemini,
        apiMessage: Self.apiMessage(from: error)
      )
    }
  }

  private func endpoint(for model: String) -> URL? {
    let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
    guard let model = model.addingPercentEncoding(withAllowedCharacters: allowed) else {
      return nil
    }
    return URL(
      string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent"
    )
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
    let systemInstruction: Content
    let contents: [Content]
    let generationConfig: GenerationConfig
  }

  private struct Content: Codable {
    let role: String?
    let parts: [Part]

    init(role: String? = nil, parts: [Part]) {
      self.role = role
      self.parts = parts
    }
  }

  private struct Part: Codable {
    let text: String?
  }

  private struct GenerationConfig: Encodable {
    let maxOutputTokens: Int
    let thinkingConfig: ThinkingConfig?
  }

  private struct ThinkingConfig: Encodable {
    let thinkingLevel: String
  }

  private struct ResponseBody: Decodable {
    let candidates: [Candidate]
  }

  private struct Candidate: Decodable {
    let content: Content
  }

  private struct ErrorEnvelope: Decodable {
    let error: APIError
  }

  private struct APIError: Decodable {
    let message: String
  }
}
