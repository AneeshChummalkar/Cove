import Foundation

final class GeminiClient {
  private let session: URLSession
  private let streamingHTTPClient: StreamingHTTPClient
  private let settingsStore: any AIProviderSettings
  private let log: (String) -> Void

  init(
    session: URLSession = .shared,
    settingsStore: any AIProviderSettings = SettingsStore.shared,
    log: @escaping (String) -> Void = { print($0) }
  ) {
    self.session = session
    streamingHTTPClient = StreamingHTTPClient(session: session)
    self.settingsStore = settingsStore
    self.log = log
    log("[Gemini] Provider instantiated: GeminiClient")
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    let configuration = try requestConfiguration(streaming: true)
    var output = ""
    var completed = false

    do {
      try await streamingHTTPClient.sendServerSentEvents(
        configuration.request,
        body: requestBody(input: input)
      ) { data in
        guard !completed else { return }
        let response: ResponseBody
        do {
          response = try JSONDecoder().decode(ResponseBody.self, from: data)
        } catch {
          throw GeminiResponseDecodingError(underlying: error)
        }
        for candidate in response.candidates {
          if let reason = candidate.finishReason {
            try self.requireSuccessfulFinish(reason)
            completed = true
          }
        }
        let delta = response.candidates
          .flatMap { $0.content?.parts ?? [] }
          .compactMap(\.text)
          .joined()
        guard !delta.isEmpty else { return }
        output += delta
        await onPartialResponse(output)
      }
    } catch is GeminiResponseDecodingError {
      throw failure(
        kind: .invalidResponse,
        reason: "Gemini JSON decoding failed: [redacted error detail]"
      )
    } catch let error as JSONHTTPClientError {
      throw streamingFailure(
        error,
        model: configuration.model,
        endpoint: configuration.endpoint
      )
    } catch let error as AIServiceError {
      throw error
    } catch {
      throw transportFailure(error)
    }

    guard completed else { throw AIServiceError.provider(provider: .gemini, kind: .incompleteResponse) }
    let trimmedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedOutput.isEmpty else {
      throw failure(
        kind: .emptyResponse,
        reason: "Gemini completed the request without returning text."
      )
    }
    return trimmedOutput
  }

  func request(input: String) async throws -> String {
    let configuration = try requestConfiguration(streaming: false)
    var request = configuration.request

    do {
      request.httpBody = try JSONEncoder().encode(requestBody(input: input))
    } catch {
      log("[Gemini] Request construction failed: [redacted error detail]")
      throw failure(
        kind: .invalidResponse,
        reason: "Gemini request construction failed: [redacted error detail]"
      )
    }

    log("[Gemini] Sending request")
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      throw transportFailure(error)
    }

    guard let httpResponse = response as? HTTPURLResponse else {
      log("[Gemini] Invalid non-HTTP response")
      throw failure(
        kind: .invalidResponse,
        reason: "Gemini returned a non-HTTP response. Verify the endpoint and network proxy."
      )
    }

    log("[Gemini] HTTP status: \(httpResponse.statusCode)")

    guard (200...299).contains(httpResponse.statusCode) else {
      throw httpFailure(
        statusCode: httpResponse.statusCode,
        data: data,
        model: configuration.model,
        endpoint: configuration.endpoint
      )
    }

    let responseBody: ResponseBody
    do {
      responseBody = try JSONDecoder().decode(ResponseBody.self, from: data)
    } catch {
      log("[Gemini] JSON decoding failed: [redacted error detail]")
      throw failure(
        kind: .invalidResponse,
        reason: "Gemini JSON decoding failed after HTTP \(httpResponse.statusCode): "
          + "The response did not match the expected JSON structure."
      )
    }

    for candidate in responseBody.candidates {
      if let reason = candidate.finishReason { try self.requireSuccessfulFinish(reason) }
    }
    let output = responseBody.candidates
      .flatMap { $0.content?.parts ?? [] }
      .compactMap(\.text)
      .joined()
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !output.isEmpty else {
      throw failure(
        kind: .emptyResponse,
        reason: "Gemini returned HTTP \(httpResponse.statusCode), but the response contained no text."
      )
    }
    return output
  }

  private func requestConfiguration(
    streaming: Bool
  ) throws -> (request: URLRequest, endpoint: URL, model: String) {
    guard let apiKey = nonEmpty(settingsStore.geminiAPIKey) else {
      log("[Gemini] API key load: missing from Settings/Keychain")
      throw failure(
        kind: .missingCredential,
        reason: "No Gemini API key could be loaded from Settings or Keychain."
      )
    }
    log("[Gemini] API key load: present (value not logged)")

    let configuredModel = settingsStore.geminiModel
    let model = Self.apiModelIdentifier(for: configuredModel)
    log("[Gemini] Settings model selection: \(configuredModel.rawValue)")
    log("[Gemini] Selected API model: \(model)")
    guard let endpoint = endpoint(for: model, streaming: streaming) else {
      log("[Gemini] Endpoint construction failed for model: \(model)")
      throw failure(
        kind: .requestFailed,
        reason: "Invalid Gemini endpoint for selected model '\(model)'."
      )
    }
    log("[Gemini] Outgoing endpoint: \(endpoint.absoluteString)")

    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 45
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
    return (request, endpoint, model)
  }

  private func endpoint(for model: String, streaming: Bool = false) -> URL? {
    let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
    guard let model = model.addingPercentEncoding(withAllowedCharacters: allowed) else {
      return nil
    }
    let method = streaming ? "streamGenerateContent?alt=sse" : "generateContent"
    return URL(
      string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):\(method)"
    )
  }

  static func apiModelIdentifier(for configuredModel: GeminiModel) -> String {
    switch configuredModel {
    case .pro:
      return "gemini-3.1-pro-preview"
    case .flash:
      return "gemini-3.6-flash"
    case .flashLite:
      return "gemini-3.5-flash-lite"
    }
  }

  private func requestBody(input: String) -> RequestBody {
    RequestBody(
      systemInstruction: .init(parts: [.init(text: AIRequestStyle.notchInstructions)]),
      contents: [.init(role: "user", parts: [.init(text: input)])],
      generationConfig: .init(maxOutputTokens: 512)
    )
  }

  private func streamingFailure(
    _ error: JSONHTTPClientError,
    model: String,
    endpoint: URL
  ) -> AIServiceError {
    switch error {
    case .requestEncoding:
      log("[Gemini] Request construction failed: [redacted error detail]")
      return failure(
        kind: .invalidResponse,
        reason: "Gemini request construction failed: [redacted error detail]"
      )
    case .transport(let underlying):
      return transportFailure(underlying)
    case .invalidResponse:
      log("[Gemini] Invalid non-HTTP streaming response")
      return failure(
        kind: .invalidResponse,
        reason: "Gemini returned an invalid streaming response from \(endpoint.absoluteString)."
      )
    case .http(let statusCode, let data):
      log("[Gemini] HTTP status: \(statusCode)")
      return httpFailure(
        statusCode: statusCode,
        data: data,
        model: model,
        endpoint: endpoint
      )
    case .responseDecoding:
      log("[Gemini] JSON decoding failed: [redacted error detail]")
      return failure(
        kind: .invalidResponse,
        reason: "Gemini JSON decoding failed: [redacted error detail]"
      )
    }
  }

  private func httpFailure(
    statusCode: Int,
    data: Data,
    model: String,
    endpoint: URL
  ) -> AIServiceError {
    let apiError = try? JSONDecoder().decode(ErrorEnvelope.self, from: data).error
    let message = nonEmpty(apiError?.message) ?? "No error message was returned."
    let knownStatuses: Set<String> = ["INVALID_ARGUMENT", "NOT_FOUND", "PERMISSION_DENIED", "UNAUTHENTICATED", "RESOURCE_EXHAUSTED", "INTERNAL", "UNAVAILABLE", "DEADLINE_EXCEEDED"]
    let apiStatus = nonEmpty(apiError?.status).flatMap { knownStatuses.contains($0) ? " / \($0)" : nil } ?? ""
    let reason = apiError?.details?.compactMap(\.reason).first
    let suffix = "HTTP \(statusCode)\(apiStatus)"

    if reason == "API_KEY_INVALID"
      || message.localizedCaseInsensitiveContains("api key not valid")
      || statusCode == 401 {
      return failure(
        kind: .authentication,
        reason: presentedReason(summary: "Invalid API key.", detail: suffix)
      )
    }

    if statusCode == 403 {
      return failure(
        kind: .authentication,
        reason: presentedReason(
          summary: "Permission denied.",
          detail: suffix
        )
      )
    }

    if statusCode == 404 {
      return failure(
        kind: .requestFailed,
        reason: presentedReason(
          summary: "Model not found.",
          detail: "Selected model: \(model)\n\(suffix)"
        )
      )
    }

    switch statusCode {
    case 408, 504:
      return failure(
        kind: .timeout,
        reason: presentedReason(summary: "Request timed out.", detail: suffix)
      )
    case 429:
      return failure(
        kind: .rateLimited,
        reason: presentedReason(
          summary: "Request limited. Please retry later.",
          detail: suffix
        )
      )
    case 500...599:
      return failure(
        kind: .unavailable,
        reason: presentedReason(
          summary: "Gemini service unavailable.",
          detail: suffix
        )
      )
    case 400:
      let summary = message.localizedCaseInsensitiveContains("model")
        ? "Invalid model."
        : "Invalid Gemini request."
      return failure(
        kind: .requestFailed,
        reason: presentedReason(summary: summary, detail: suffix)
      )
    default:
      return failure(
        kind: .requestFailed,
        reason: presentedReason(
          summary: "Gemini request failed.",
          detail: "Endpoint: \(endpoint.absoluteString)\n\(suffix)"
        )
      )
    }
  }

  private func requireSuccessfulFinish(_ reason: String) throws {
    switch reason {
    case "STOP": return
    case "SAFETY", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII":
      throw AIServiceError.provider(provider: .gemini, kind: .guardrail)
    default: throw AIServiceError.provider(provider: .gemini, kind: .incompleteResponse)
    }
  }

  private func presentedReason(summary: String, detail: String) -> String {
    "\(summary)\n\n\(detail)"
  }

  private func transportFailure(_ error: Error) -> AIServiceError {
    if error is CancellationError || (error as? URLError)?.code == .cancelled {
      return failure(kind: .cancellation, reason: "The Gemini request was cancelled.")
    }
    if let urlError = error as? URLError, urlError.code == .timedOut {
      let reason = "Gemini request timed out after 45 seconds."
      log("[Gemini] \(reason)")
      return failure(kind: .timeout, reason: reason)
    }

    let reason: String
    if let urlError = error as? URLError {
      reason = "Gemini network failure (\(urlError.code.rawValue)): [redacted error detail]"
    } else {
      reason = "Gemini network failure: [redacted error detail]"
    }
    log("[Gemini] \(reason)")
    return failure(kind: .transport, reason: reason)
  }

  private func failure(
    kind: AIProviderFailureKind,
    reason: String
  ) -> AIServiceError {
    .provider(provider: .gemini, kind: kind, message: reason)
  }

  private func nonEmpty(_ value: String?) -> String? {
    let value = value?.trimmingCharacters(in: .whitespacesAndNewlines)
    return value?.isEmpty == false ? value : nil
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
  }

  private struct ResponseBody: Decodable {
    let candidates: [Candidate]
  }

  private struct Candidate: Decodable {
    let content: Content?
    let finishReason: String?
  }

  private struct ErrorEnvelope: Decodable {
    let error: APIError
  }

  private struct APIError: Decodable {
    let message: String?
    let status: String?
    let details: [ErrorDetail]?
  }

  private struct ErrorDetail: Decodable {
    let reason: String?
  }
}

private struct GeminiResponseDecodingError: Error {
  let underlying: Error
}
