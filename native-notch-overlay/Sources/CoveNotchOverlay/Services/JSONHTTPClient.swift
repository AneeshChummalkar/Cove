import Foundation

enum JSONHTTPClientError: Error {
  case requestEncoding(Error)
  case transport(Error)
  case invalidResponse
  case http(statusCode: Int, data: Data)
  case responseDecoding(Error)
}

struct JSONHTTPClient {
  private let session: URLSession
  private let encoder: JSONEncoder
  private let decoder: JSONDecoder

  init(
    session: URLSession = .shared,
    encoder: JSONEncoder = JSONEncoder(),
    decoder: JSONDecoder = JSONDecoder()
  ) {
    self.session = session
    self.encoder = encoder
    self.decoder = decoder
  }

  func send<Body: Encodable, Response: Decodable>(
    _ request: URLRequest,
    body: Body,
    responseType: Response.Type = Response.self
  ) async throws -> Response {
    var request = request
    do {
      request.httpBody = try encoder.encode(body)
    } catch {
      throw JSONHTTPClientError.requestEncoding(error)
    }

    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      throw JSONHTTPClientError.transport(error)
    }

    guard let httpResponse = response as? HTTPURLResponse else {
      throw JSONHTTPClientError.invalidResponse
    }
    guard (200...299).contains(httpResponse.statusCode) else {
      throw JSONHTTPClientError.http(
        statusCode: httpResponse.statusCode,
        data: data
      )
    }

    do {
      return try decoder.decode(responseType, from: data)
    } catch {
      throw JSONHTTPClientError.responseDecoding(error)
    }
  }
}
