import Foundation

struct StreamingHTTPClient {
  typealias EventHandler = (Data) async throws -> Void

  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func sendServerSentEvents<Body: Encodable>(
    _ request: URLRequest,
    body: Body,
    onEvent: @escaping EventHandler
  ) async throws {
    let bytes = try await responseBytes(for: request, body: body)
    var dataLines: [String] = []
    var lineBytes: [UInt8] = []
    var iterator = bytes.makeAsyncIterator()

    func processLine(_ rawLine: String) async throws {
      let line = rawLine.trimmingCharacters(in: .whitespaces)
      if line.isEmpty {
        try await emitServerSentEvent(dataLines, onEvent: onEvent)
        dataLines.removeAll(keepingCapacity: true)
      } else if line.hasPrefix("data:") {
        let data = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        dataLines.append(data)
      }
    }

    while true {
      let byte: UInt8?
      do {
        byte = try await iterator.next()
      } catch {
        throw JSONHTTPClientError.transport(error)
      }
      guard let byte else { break }

      if byte == 0x0A {
        if lineBytes.last == 0x0D {
          lineBytes.removeLast()
        }
        guard let line = String(bytes: lineBytes, encoding: .utf8) else {
          throw JSONHTTPClientError.invalidResponse
        }
        lineBytes.removeAll(keepingCapacity: true)
        try await processLine(line)
      } else {
        lineBytes.append(byte)
      }
    }

    if !lineBytes.isEmpty {
      guard let line = String(bytes: lineBytes, encoding: .utf8) else {
        throw JSONHTTPClientError.invalidResponse
      }
      try await processLine(line)
    }
    try await emitServerSentEvent(dataLines, onEvent: onEvent)
  }

  func sendNewlineDelimitedJSON<Body: Encodable>(
    _ request: URLRequest,
    body: Body,
    onObject: @escaping EventHandler
  ) async throws {
    try await sendLines(request, body: body) { line in
      let line = line.trimmingCharacters(in: .whitespaces)
      guard !line.isEmpty else { return }
      try await onObject(Data(line.utf8))
    }
  }

  private func sendLines<Body: Encodable>(
    _ request: URLRequest,
    body: Body,
    onLine: (String) async throws -> Void
  ) async throws {
    let bytes = try await responseBytes(for: request, body: body)
    var iterator = bytes.lines.makeAsyncIterator()
    while true {
      let line: String?
      do {
        line = try await iterator.next()
      } catch {
        throw JSONHTTPClientError.transport(error)
      }
      guard let line else { return }
      try await onLine(line)
    }
  }

  private func responseBytes<Body: Encodable>(
    for request: URLRequest,
    body: Body
  ) async throws -> URLSession.AsyncBytes {
    var request = request
    do {
      request.httpBody = try JSONEncoder().encode(body)
    } catch {
      throw JSONHTTPClientError.requestEncoding(error)
    }

    let bytes: URLSession.AsyncBytes
    let response: URLResponse
    do {
      (bytes, response) = try await session.bytes(for: request)
    } catch {
      throw JSONHTTPClientError.transport(error)
    }

    guard let httpResponse = response as? HTTPURLResponse else {
      throw JSONHTTPClientError.invalidResponse
    }
    guard (200...299).contains(httpResponse.statusCode) else {
      var data = Data()
      do {
        for try await byte in bytes {
          data.append(byte)
        }
      } catch {
        throw JSONHTTPClientError.transport(error)
      }
      throw JSONHTTPClientError.http(
        statusCode: httpResponse.statusCode,
        data: data
      )
    }
    return bytes
  }

  private func emitServerSentEvent(
    _ dataLines: [String],
    onEvent: EventHandler
  ) async throws {
    guard !dataLines.isEmpty else { return }
    let payload = dataLines.joined(separator: "\n")
    guard payload != "[DONE]" else { return }
    try await onEvent(Data(payload.utf8))
  }
}
