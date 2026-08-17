import Foundation

protocol MarketDataProviding {
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError>
}

protocol LiveInformationProviding {
  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError>
}

struct MarketQuote: Equatable, Sendable {
  let instrument: MarketInstrument
  let value: Decimal
  let currency: CurrencyCode
  let source: String
  let timestamp: Date
  let age: TimeInterval
  let freshness: MarketDataFreshness
  let unit: String?
}

enum MarketDataFreshness: Equatable, Sendable {
  case realTime
  case delayed
  case reference
}

enum MarketDataError: Error, Equatable {
  case unreachable
  case temporarilyUnavailable
  case unsupportedAsset
}

struct LiveInformationResult: Equatable, Sendable {
  let responseText: String
  let sources: [String]
  let timestamp: Date?
}

enum LiveInformationProviderError: Error, Equatable {
  case marketUnreachable
  case marketTemporarilyUnavailable
  case currencyUnreachable
  case currencyTemporarilyUnavailable
  case weatherUnreachable
  case weatherTemporarilyUnavailable
  case unsupportedAsset
  case unsupportedCurrency
  case unsupportedCapability

  var userMessage: String {
    switch self {
    case .marketUnreachable:
      return "I can't reach live market data right now."
    case .marketTemporarilyUnavailable:
      return "Live market data is temporarily unavailable."
    case .currencyUnreachable:
      return "I can't reach exchange-rate data right now."
    case .currencyTemporarilyUnavailable:
      return "Exchange-rate data is temporarily unavailable."
    case .weatherUnreachable:
      return "I can't reach live weather data right now."
    case .weatherTemporarilyUnavailable:
      return "Live weather data is temporarily unavailable."
    case .unsupportedAsset:
      return "I don't have live data for that asset yet."
    case .unsupportedCurrency:
      return "I don't have an exchange rate for that currency yet."
    case .unsupportedCapability:
      return "I can't access that live information yet."
    }
  }
}

struct DefaultLiveInformationProvider: LiveInformationProviding {
  private let timeProvider: any TimeInformationProviding
  private let marketProvider: any MarketDataProviding
  private let currencyProvider: any CurrencyExchangeProviding
  private let locationResolver: any LocationResolving
  private let weatherProvider: any WeatherProviding

  init(
    timeProvider: any TimeInformationProviding = FoundationTimeInformationProvider(),
    marketProvider: any MarketDataProviding = DefaultMarketDataProvider(),
    currencyProvider: any CurrencyExchangeProviding = ExchangeRateAPIProvider(),
    locationResolver: any LocationResolving = OpenMeteoLocationResolver(),
    weatherProvider: any WeatherProviding = OpenMeteoWeatherProvider()
  ) {
    self.timeProvider = timeProvider
    self.marketProvider = marketProvider
    self.currencyProvider = currencyProvider
    self.locationResolver = locationResolver
    self.weatherProvider = weatherProvider
  }

  func fetch(_ request: LiveInformationRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    switch request {
    case .time(let request):
      return .success(timeProvider.currentTime(for: request))
    case .market(let request):
      return await marketResult(request)
    case .currencyExchange(let request):
      return await currencyResult(request)
    case .currencyClarification(let question):
      return .success(.init(responseText: question, sources: [], timestamp: nil))
    case .weather(let request):
      return await weatherResult(request)
    case .sportsScore, .news, .timeSensitive:
      return .failure(.unsupportedCapability)
    }
  }

  private func marketResult(_ request: MarketDataRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    let instrument: MarketInstrument
    switch request.resolution {
    case .instrument(let value):
      instrument = value
    case .ambiguousApple:
      return .success(LiveInformationResult(
        responseText: "Do you mean Apple stock (AAPL)?",
        sources: [],
        timestamp: nil
      ))
    case .unsupported:
      return .failure(.unsupportedAsset)
    }

    let quote: MarketQuote
    switch await marketProvider.quote(for: instrument) {
    case .success(let value): quote = value
    case .failure(let error): return .failure(mapMarketError(error))
    }

    if request.targetCurrency == quote.currency {
      return .success(LiveInformationResult(
        responseText: marketText(quote: quote, value: quote.value, currency: quote.currency),
        sources: [quote.source],
        timestamp: quote.timestamp
      ))
    }

    let exchange: CurrencyExchangeRate
    switch await currencyProvider.latestRate(base: quote.currency, quote: request.targetCurrency) {
    case .success(let value): exchange = value
    case .failure(let error): return .failure(mapCurrencyError(error))
    }
    let converted = quote.value * exchange.rate
    guard converted.isFiniteAndReasonable else { return .failure(.currencyTemporarilyUnavailable) }
    let unit = quote.unit.map { " / \($0)" } ?? ""
    let text = "\(quote.instrument.displayName): "
      + "\(format(converted, currency: request.targetCurrency))\(unit)"
    return .success(LiveInformationResult(
      responseText: text,
      sources: [quote.source, exchange.source],
      timestamp: min(quote.timestamp, exchange.timestamp)
    ))
  }

  private func currencyResult(_ request: CurrencyExchangeRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    let amount = request.amount ?? 1
    guard amount > 0, amount.isFiniteAndReasonable else {
      return .failure(.currencyTemporarilyUnavailable)
    }
    let exchange: CurrencyExchangeRate
    switch await currencyProvider.latestRate(base: request.base, quote: request.quote) {
    case .success(let value): exchange = value
    case .failure(let error): return .failure(mapCurrencyError(error))
    }
    let converted = amount * exchange.rate
    guard converted.isFiniteAndReasonable else { return .failure(.currencyTemporarilyUnavailable) }
    let text = "\(formatBase(amount, request: request)) ≈ "
      + format(converted, currency: request.quote)
    return .success(LiveInformationResult(
      responseText: text,
      sources: [exchange.source],
      timestamp: exchange.timestamp
    ))
  }

  private func weatherResult(_ request: WeatherRequest) async
    -> Result<LiveInformationResult, LiveInformationProviderError> {
    guard let locationName = request.location else {
      return .success(LiveInformationResult(
        responseText: "Which location should I check?",
        sources: [],
        timestamp: nil
      ))
    }
    let location: ResolvedLocation
    switch await locationResolver.resolve(locationName) {
    case .success(let value): location = value
    case .failure(.ambiguous):
      return .success(LiveInformationResult(
        responseText: "I found multiple matching locations. Which one should I check?",
        sources: [],
        timestamp: nil
      ))
    case .failure(.notFound):
      return .success(LiveInformationResult(
        responseText: "I couldn't resolve that location. Which location should I check?",
        sources: [],
        timestamp: nil
      ))
    case .failure(.unreachable): return .failure(.weatherUnreachable)
    case .failure(.temporarilyUnavailable): return .failure(.weatherTemporarilyUnavailable)
    }
    switch await weatherProvider.forecast(for: request, at: location) {
    case .success(let result):
      return .success(LiveInformationResult(
        responseText: result.responseText,
        sources: [location.source, result.source],
        timestamp: result.forecastTimestamp
      ))
    case .failure(.unreachable): return .failure(.weatherUnreachable)
    case .failure(.temporarilyUnavailable), .failure(.forecastUnavailable):
      return .failure(.weatherTemporarilyUnavailable)
    }
  }

  private func marketText(quote: MarketQuote, value: Decimal, currency: CurrencyCode) -> String {
    let unit = quote.unit.map { " / \($0)" } ?? ""
    return "\(quote.instrument.displayName): \(format(value, currency: currency))\(unit)"
      + (quote.freshness == .realTime ? "" : " · latest available")
  }

  private func format(_ value: Decimal, currency: CurrencyCode) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = Locale(identifier: "en_US")
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = value < 1 ? 8 : 2
    let numeric = formatter.string(from: value as NSDecimalNumber) ?? plain(value)
    return currency.symbol.map { "\($0)\(numeric)" } ?? "\(numeric) \(currency.rawValue)"
  }

  private func formatBase(_ amount: Decimal, request: CurrencyExchangeRequest) -> String {
    if request.baseDisplay == .symbol, let symbol = request.base.symbol {
      return "\(symbol)\(plain(amount))"
    }
    return "\(plain(amount)) \(request.base.rawValue)"
  }

  private func plain(_ value: Decimal) -> String {
    NSDecimalNumber(decimal: value).stringValue
  }

  private func mapMarketError(_ error: MarketDataError) -> LiveInformationProviderError {
    switch error {
    case .unreachable: return .marketUnreachable
    case .temporarilyUnavailable: return .marketTemporarilyUnavailable
    case .unsupportedAsset: return .unsupportedAsset
    }
  }

  private func mapCurrencyError(_ error: CurrencyExchangeError) -> LiveInformationProviderError {
    switch error {
    case .unreachable: return .currencyUnreachable
    case .temporarilyUnavailable: return .currencyTemporarilyUnavailable
    case .unsupportedCurrency: return .unsupportedCurrency
    }
  }
}

struct DefaultMarketDataProvider: MarketDataProviding {
  private let goldAPI: GoldAPIMarketDataProvider

  init(goldAPI: GoldAPIMarketDataProvider = GoldAPIMarketDataProvider()) {
    self.goldAPI = goldAPI
  }

  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    switch instrument.assetClass {
    case .cryptocurrency, .preciousMetal:
      return await goldAPI.quote(for: instrument)
    case .equity, .etf, .index, .commodity:
      return .failure(.unsupportedAsset)
    }
  }
}

struct GoldAPIMarketDataProvider: MarketDataProviding {
  static let sourceName = "Gold API"
  static let allowedDomain = "api.gold-api.com"
  static let freshnessLimit: TimeInterval = 10 * 60

  private let session: URLSession
  private let now: () -> Date

  init(
    session: URLSession = GoldAPIMarketDataProvider.makeEphemeralSession(),
    now: @escaping () -> Date = Date.init
  ) {
    self.session = session
    self.now = now
  }

  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    guard [.cryptocurrency, .preciousMetal].contains(instrument.assetClass) else {
      return .failure(.unsupportedAsset)
    }
    let url = URL(string: "https://\(Self.allowedDomain)/price/\(instrument.rawValue)")!
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 8
    request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    do {
      let (data, response) = try await session.data(for: request)
      guard let response = response as? HTTPURLResponse,
            (200...299).contains(response.statusCode),
            response.url?.scheme == "https",
            response.url?.host == Self.allowedDomain,
            response.value(forHTTPHeaderField: "Content-Type")?
              .lowercased().contains("application/json") == true,
            !data.isEmpty,
            data.count <= 64 * 1_024 else {
        return .failure(.temporarilyUnavailable)
      }
      let payload: GoldAPIPriceResponse
      do { payload = try JSONDecoder().decode(GoldAPIPriceResponse.self, from: data) }
      catch { return .failure(.temporarilyUnavailable) }
      guard payload.symbol == instrument.rawValue,
            payload.name.caseInsensitiveCompare(apiName(for: instrument)) == .orderedSame,
            payload.currency == "USD",
            payload.currencySymbol == "$",
            payload.exchangeRate.isFinite, payload.exchangeRate > 0,
            payload.price.isFinite, reasonable(payload.price, for: instrument),
            let value = Decimal(string: String(payload.price)),
            let timestamp = Self.parseTimestamp(payload.updatedAt) else {
        return .failure(.temporarilyUnavailable)
      }
      let age = now().timeIntervalSince(timestamp)
      guard age >= -60, age <= Self.freshnessLimit else {
        return .failure(.temporarilyUnavailable)
      }
      return .success(MarketQuote(
        instrument: instrument,
        value: value,
        currency: .usd,
        source: Self.sourceName,
        timestamp: timestamp,
        age: max(0, age),
        freshness: .realTime,
        unit: instrument.unitDescription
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

  private func apiName(for instrument: MarketInstrument) -> String {
    switch instrument {
    case .bitcoin: return "Bitcoin"
    case .ethereum: return "Ethereum"
    case .gold: return "Gold"
    case .silver: return "Silver"
    case .platinum: return "Platinum"
    case .palladium: return "Palladium"
    default: return instrument.displayName
    }
  }

  private func reasonable(_ value: Double, for instrument: MarketInstrument) -> Bool {
    guard value > 0 else { return false }
    return instrument.assetClass == .cryptocurrency ? value <= 1_000_000_000 : value <= 10_000_000
  }

  private static func parseTimestamp(_ value: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: value) { return date }
    formatter.formatOptions.insert(.withFractionalSeconds)
    return formatter.date(from: value)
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
      delegate: GoldAPIRedirectDelegate(),
      delegateQueue: nil
    )
  }
}

private struct GoldAPIPriceResponse: Decodable {
  let currency: String
  let currencySymbol: String
  let exchangeRate: Double
  let name: String
  let price: Double
  let symbol: String
  let updatedAt: String
}

private final class GoldAPIRedirectDelegate: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard request.url?.scheme == "https",
          request.url?.host == GoldAPIMarketDataProvider.allowedDomain else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
}

private extension Decimal {
  var isFiniteAndReasonable: Bool {
    let number = NSDecimalNumber(decimal: self)
    return number != .notANumber && number.doubleValue.isFinite
      && abs(number.doubleValue) <= 1_000_000_000_000_000
  }
}
