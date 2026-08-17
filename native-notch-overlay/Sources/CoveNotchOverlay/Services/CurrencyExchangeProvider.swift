import Foundation

protocol CurrencyExchangeProviding {
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError>
}

struct CurrencyExchangeRate: Equatable, Sendable {
  let base: CurrencyCode
  let quote: CurrencyCode
  let rate: Decimal
  let source: String
  let timestamp: Date
  let age: TimeInterval
  let freshness: CurrencyRateFreshness
}

enum CurrencyRateFreshness: Equatable, Sendable { case dailyReference }

enum CurrencyExchangeError: Error, Equatable {
  case unreachable
  case temporarilyUnavailable
  case unsupportedCurrency
}

struct ExchangeRateAPIProvider: CurrencyExchangeProviding {
  static let sourceName = "ExchangeRate-API"
  static let allowedDomain = "open.er-api.com"
  static let freshnessLimit: TimeInterval = 72 * 60 * 60

  private let session: URLSession
  private let now: () -> Date

  init(
    session: URLSession = ExchangeRateAPIProvider.makeEphemeralSession(),
    now: @escaping () -> Date = Date.init
  ) {
    self.session = session
    self.now = now
  }

  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> {
    if base == quote {
      return .success(CurrencyExchangeRate(
        base: base,
        quote: quote,
        rate: 1,
        source: "Deterministic identity",
        timestamp: now(),
        age: 0,
        freshness: .dailyReference
      ))
    }

    let url = URL(string: "https://\(Self.allowedDomain)/v6/latest/\(base.rawValue)")!
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 8
    request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    do {
      let (data, response) = try await session.data(for: request)
      guard let response = response as? HTTPURLResponse,
            response.statusCode == 200,
            response.url?.scheme == "https",
            response.url?.host == Self.allowedDomain,
            response.value(forHTTPHeaderField: "Content-Type")?
              .lowercased().contains("application/json") == true,
            !data.isEmpty,
            data.count <= 512 * 1_024 else {
        return .failure(.temporarilyUnavailable)
      }

      let payload: ExchangeRateAPIResponse
      do { payload = try JSONDecoder().decode(ExchangeRateAPIResponse.self, from: data) }
      catch { return .failure(.temporarilyUnavailable) }

      guard payload.result == "success",
            payload.baseCode == base.rawValue,
            payload.provider == "https://www.exchangerate-api.com",
            let numericRate = payload.rates[quote.rawValue],
            numericRate.isFinite,
            numericRate > 0,
            numericRate <= 1_000_000_000,
            let rate = Decimal(string: String(numericRate)) else {
        return .failure(.unsupportedCurrency)
      }
      let timestamp = Date(timeIntervalSince1970: TimeInterval(payload.timeLastUpdateUnix))
      let age = now().timeIntervalSince(timestamp)
      guard age >= -60, age <= Self.freshnessLimit else {
        return .failure(.temporarilyUnavailable)
      }

      return .success(CurrencyExchangeRate(
        base: base,
        quote: quote,
        rate: rate,
        source: Self.sourceName,
        timestamp: timestamp,
        age: max(0, age),
        freshness: .dailyReference
      ))
    } catch let error as URLError {
      switch error.code {
      case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
           .cannotConnectToHost, .dnsLookupFailed, .timedOut:
        return .failure(.unreachable)
      default:
        return .failure(.temporarilyUnavailable)
      }
    } catch {
      return .failure(.temporarilyUnavailable)
    }
  }

  static func makeEphemeralSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.urlCache = nil
    configuration.httpCookieStorage = nil
    configuration.httpShouldSetCookies = false
    configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    configuration.timeoutIntervalForRequest = 8
    configuration.timeoutIntervalForResource = 10
    configuration.waitsForConnectivity = false
    return URLSession(
      configuration: configuration,
      delegate: CurrencyRedirectDelegate(),
      delegateQueue: nil
    )
  }
}

private struct ExchangeRateAPIResponse: Decodable {
  let result: String
  let provider: String
  let baseCode: String
  let timeLastUpdateUnix: Int64
  let rates: [String: Double]

  enum CodingKeys: String, CodingKey {
    case result, provider, rates
    case baseCode = "base_code"
    case timeLastUpdateUnix = "time_last_update_unix"
  }
}

private final class CurrencyRedirectDelegate: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard request.url?.scheme == "https",
          request.url?.host == ExchangeRateAPIProvider.allowedDomain else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
}
