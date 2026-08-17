import Foundation
import XCTest
@testable import CoveNotchOverlay

final class LiveInformationProviderTests: XCTestCase {
  private let now = ISO8601DateFormatter().date(from: "2026-08-17T10:40:00Z")!

  override func tearDown() {
    MarketStubURLProtocol.handler = nil
    super.tearDown()
  }

  func testValidBitcoinAndGoldResponsesReturnStructuredQuotes() async throws {
    let provider = goldProvider { request in
      if request.url?.path == "/price/BTC" {
        return Self.response(request, json: Self.bitcoinJSON)
      }
      return Self.response(request, json: Self.goldJSON)
    }

    let bitcoin = try await provider.quote(for: .bitcoin).get()
    let gold = try await provider.quote(for: .gold).get()

    XCTAssertEqual(bitcoin.instrument, .bitcoin)
    XCTAssertEqual(bitcoin.value, Decimal(63_414))
    XCTAssertEqual(bitcoin.currency, .usd)
    XCTAssertEqual(bitcoin.source, "Gold API")
    XCTAssertEqual(bitcoin.freshness, .realTime)
    XCTAssertNil(bitcoin.unit)
    XCTAssertEqual(gold.instrument, .gold)
    XCTAssertEqual(gold.unit, "troy oz")
    XCTAssertEqual(gold.value, Decimal(string: "4398.799805"))
  }

  func testMarketValidationRejectsMalformedMissingInvalidAndStaleData() async {
    let invalidBodies = [
      "{not-json",
      #"{"currency":"USD","currencySymbol":"$","exchangeRate":1,"name":"Bitcoin","symbol":"BTC","updatedAt":"2026-08-17T10:39:30Z"}"#,
      Self.bitcoinJSON.replacingOccurrences(of: "63414.0", with: "-1.0"),
      Self.bitcoinJSON.replacingOccurrences(of: "2026-08-17T10:39:30Z", with: "2026-08-17T10:20:00Z")
    ]
    for body in invalidBodies {
      let provider = goldProvider { Self.response($0, json: body) }
      let result = await provider.quote(for: .bitcoin)
      XCTAssertEqual(result, .failure(.temporarilyUnavailable))
    }
  }

  func testMarketHTTPTimeoutAndOfflineFailuresAreHonest() async {
    var provider = goldProvider { Self.response($0, status: 503, json: "{}") }
    var result = await provider.quote(for: .bitcoin)
    XCTAssertEqual(result, .failure(.temporarilyUnavailable))
    provider = goldProvider { _ in throw URLError(.timedOut) }
    result = await provider.quote(for: .bitcoin)
    XCTAssertEqual(result, .failure(.unreachable))
    provider = goldProvider { _ in throw URLError(.notConnectedToInternet) }
    result = await provider.quote(for: .gold)
    XCTAssertEqual(result, .failure(.unreachable))
  }

  func testOfflineMarketExecutorNeverFabricatesAValue() async {
    let service = DefaultLiveInformationProvider(
      marketProvider: OfflineMarketProvider(),
      currencyProvider: StubCurrencyProvider(rate: 1),
      locationResolver: StubLocationResolver(),
      weatherProvider: StubWeatherProvider()
    )
    let result = await TaskExecutor(
      log: { _ in }, liveInformationProvider: service
    ).execute(.liveInformation(.market(.init(
      resolution: .instrument(.bitcoin), targetCurrency: .usd
    ))))
    XCTAssertEqual(result, .error("I can't reach live market data right now."))
    XCTAssertNil(result.displayText?.range(of: #"[0-9]"#, options: .regularExpression))
  }

  func testDefaultProviderHonestlyRejectsUnlicensedMarketClasses() async {
    let provider = DefaultMarketDataProvider(goldAPI: goldProvider { request in
      XCTFail("Unsupported instruments must not make a request: \(request)")
      return Self.response(request, json: "{}")
    })
    for instrument in [
      MarketInstrument.apple, .tesla, .sp500ETF, .nasdaq100ETF,
      .sp500, .dowJones, .nasdaqComposite, .wtiCrudeOil
    ] {
      let result = await provider.quote(for: instrument)
      XCTAssertEqual(result, .failure(.unsupportedAsset))
    }
  }

  func testTypedMarketLayerSupportsInjectedStockAndIndexProviders() async throws {
    let provider = StubMarketProvider(quotes: [
      .apple: Self.quote(.apple, value: 230),
      .sp500: Self.quote(.sp500, value: 6_500)
    ])
    let service = DefaultLiveInformationProvider(
      marketProvider: provider,
      currencyProvider: StubCurrencyProvider(rate: 1),
      locationResolver: StubLocationResolver(),
      weatherProvider: StubWeatherProvider()
    )
    let apple = try await service.fetch(.market(.init(
      resolution: .instrument(.apple), targetCurrency: .usd
    ))).get()
    let index = try await service.fetch(.market(.init(
      resolution: .instrument(.sp500), targetCurrency: .usd
    ))).get()
    XCTAssertTrue(apple.responseText.hasPrefix("Apple: $230.00"))
    XCTAssertTrue(index.responseText.hasPrefix("S&P 500: $6,500.00"))
  }

  func testMarketCurrencyConversionUsesValidatedFXAndDeterministicArithmetic() async throws {
    let market = RecordingMarketProvider(quote: Self.quote(.bitcoin, value: 60_000))
    let currency = RecordingCurrencyProvider(rate: Decimal(string: "83.25")!)
    let service = DefaultLiveInformationProvider(
      marketProvider: market,
      currencyProvider: currency,
      locationResolver: StubLocationResolver(),
      weatherProvider: StubWeatherProvider()
    )

    let result = try await service.fetch(.market(.init(
      resolution: .instrument(.bitcoin), targetCurrency: .inr
    ))).get()

    XCTAssertEqual(result.responseText, "BTC: ₹4,995,000.00")
    XCTAssertFalse(result.responseText.contains("Test Market"))
    XCTAssertFalse(result.responseText.contains("ExchangeRate-API"))
    XCTAssertEqual(result.sources, ["Test Market", "ExchangeRate-API"])
    let instruments = await market.recordedInstruments()
    let pairs = await currency.recordedPairs()
    XCTAssertEqual(instruments, [.bitcoin])
    XCTAssertEqual(pairs, [CurrencyPair(base: .usd, quote: .inr)])
  }

  func testGoldCurrencyConversionPreservesUnit() async throws {
    let service = DefaultLiveInformationProvider(
      marketProvider: StubMarketProvider(quotes: [.gold: Self.quote(.gold, value: 2_000)]),
      currencyProvider: StubCurrencyProvider(rate: 83),
      locationResolver: StubLocationResolver(),
      weatherProvider: StubWeatherProvider()
    )
    let result = try await service.fetch(.market(.init(
      resolution: .instrument(.gold), targetCurrency: .inr
    ))).get()
    XCTAssertEqual(
      result.responseText,
      "Gold: ₹166,000.00 / troy oz"
    )
  }

  func testUnsupportedAndAmbiguousMarketRequestsNeverCallProvider() async throws {
    let market = RecordingMarketProvider(quote: Self.quote(.bitcoin, value: 1))
    let service = DefaultLiveInformationProvider(
      marketProvider: market,
      currencyProvider: StubCurrencyProvider(rate: 1),
      locationResolver: StubLocationResolver(),
      weatherProvider: StubWeatherProvider()
    )
    let ambiguous = try await service.fetch(.market(.init(
      resolution: .ambiguousApple, targetCurrency: .usd
    ))).get()
    XCTAssertEqual(ambiguous.responseText, "Do you mean Apple stock (AAPL)?")
    let unsupported = await service.fetch(.market(.init(
      resolution: .unsupported, targetCurrency: .usd
    )))
    XCTAssertEqual(unsupported, .failure(.unsupportedAsset))
    let instruments = await market.recordedInstruments()
    XCTAssertEqual(instruments, [])
  }

  func testMarketPromptContentCannotLeakIntoProviderRequestOrLogs() async {
    let secret = "private-follow-up-content"
    let prompt = "What's Bitcoin worth right now? \(secret)"
    guard case .task(let task) = IntentRouter().route(prompt) else {
      return XCTFail("Expected task")
    }
    var captured: URLRequest?
    let provider = goldProvider {
      captured = $0
      return Self.response($0, json: Self.bitcoinJSON)
    }
    var logs: [String] = []
    let executor = TaskExecutor(
      log: { logs.append($0) },
      liveInformationProvider: DefaultLiveInformationProvider(
        marketProvider: provider,
        currencyProvider: StubCurrencyProvider(rate: 1),
        locationResolver: StubLocationResolver(),
        weatherProvider: StubWeatherProvider()
      )
    )
    _ = await executor.execute(task)
    XCTAssertEqual(captured?.url?.absoluteString, "https://api.gold-api.com/price/BTC")
    XCTAssertNil(captured?.httpBody)
    XCTAssertFalse(logs.joined().contains(secret))
    XCTAssertEqual(logs.count, 1)
    XCTAssertTrue(logs[0].hasPrefix(
      "[Diagnostics] tool=liveInformation.market(BTC,USD) toolLatencyMs="
    ))
  }

  func testLiveMarketProviderWhenEnabled() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["COVE_RUN_LIVE_INFORMATION_TEST"] == "1")
    let service = DefaultLiveInformationProvider()
    let cases: [(String, Int, String)] = [
      ("Bitcoin price", 1, "BTC: $"),
      ("Ethereum price", 1, "ETH: $"),
      ("Gold price", 1, "Gold: $"),
      ("BTC in INR", 2, "BTC: ₹"),
      ("Gold price in GBP", 2, "Gold: £")
    ]
    for (prompt, expectedSourceCount, expectedPrefix) in cases {
      guard case .task(.liveInformation(let request)) = IntentRouter().route(prompt) else {
        return XCTFail("Expected live task for \(prompt)")
      }
      let result = try await service.fetch(request).get()
      XCTAssertTrue(result.responseText.hasPrefix(expectedPrefix), result.responseText)
      XCTAssertFalse(result.responseText.contains("daily FX"), result.responseText)
      XCTAssertFalse(result.responseText.contains("Gold API"), result.responseText)
      XCTAssertFalse(result.responseText.contains("ExchangeRate-API"), result.responseText)
      XCTAssertEqual(result.sources.count, expectedSourceCount)
      XCTAssertEqual(result.sources.first, "Gold API")
    }
  }

  private func goldProvider(
    _ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
  ) -> GoldAPIMarketDataProvider {
    MarketStubURLProtocol.handler = handler
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MarketStubURLProtocol.self]
    return GoldAPIMarketDataProvider(
      session: URLSession(configuration: configuration), now: { self.now }
    )
  }

  private static func response(
    _ request: URLRequest, status: Int = 200, json: String
  ) -> (HTTPURLResponse, Data) {
    (HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/json"]
    )!, Data(json.utf8))
  }

  private static func quote(_ instrument: MarketInstrument, value: Decimal) -> MarketQuote {
    MarketQuote(
      instrument: instrument, value: value, currency: .usd, source: "Test Market",
      timestamp: Date(timeIntervalSince1970: 1_787_000_000), age: 10,
      freshness: .realTime, unit: instrument.unitDescription
    )
  }

  private static let bitcoinJSON = """
    {"currency":"USD","currencySymbol":"$","exchangeRate":1.0,
     "name":"Bitcoin","price":63414.0,"symbol":"BTC",
     "updatedAt":"2026-08-17T10:39:30Z"}
    """
  private static let goldJSON = """
    {"currency":"USD","currencySymbol":"$","exchangeRate":1.0,
     "name":"Gold","price":4398.799805,"symbol":"XAU",
     "updatedAt":"2026-08-17T10:39:40Z"}
    """
}

private struct CurrencyPair: Equatable { let base: CurrencyCode; let quote: CurrencyCode }

private actor RecordingMarketProvider: MarketDataProviding {
  private(set) var instruments: [MarketInstrument] = []
  let quoteValue: MarketQuote
  init(quote: MarketQuote) { quoteValue = quote }
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    instruments.append(instrument)
    return .success(quoteValue)
  }
  func recordedInstruments() -> [MarketInstrument] { instruments }
}

private struct StubMarketProvider: MarketDataProviding {
  let quotes: [MarketInstrument: MarketQuote]
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    quotes[instrument].map(Result.success) ?? .failure(.unsupportedAsset)
  }
}

private struct OfflineMarketProvider: MarketDataProviding {
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    .failure(.unreachable)
  }
}

private actor RecordingCurrencyProvider: CurrencyExchangeProviding {
  private(set) var pairs: [CurrencyPair] = []
  let rateValue: Decimal
  init(rate: Decimal) { rateValue = rate }
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> {
    pairs.append(CurrencyPair(base: base, quote: quote))
    return .success(CurrencyExchangeRate(
      base: base, quote: quote, rate: rateValue, source: "ExchangeRate-API",
      timestamp: Date(timeIntervalSince1970: 1_787_000_000), age: 100,
      freshness: .dailyReference
    ))
  }
  func recordedPairs() -> [CurrencyPair] { pairs }
}

private struct StubCurrencyProvider: CurrencyExchangeProviding {
  let rate: Decimal
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> {
    .success(CurrencyExchangeRate(
      base: base, quote: quote, rate: rate, source: "ExchangeRate-API",
      timestamp: Date(), age: 0, freshness: .dailyReference
    ))
  }
}

private struct StubLocationResolver: LocationResolving {
  func resolve(_ location: String) async -> Result<ResolvedLocation, LocationResolutionError> {
    .failure(.notFound)
  }
}

private struct StubWeatherProvider: WeatherProviding {
  func forecast(for request: WeatherRequest, at location: ResolvedLocation) async
    -> Result<WeatherResult, WeatherProviderError> { .failure(.forecastUnavailable) }
}

private final class MarketStubURLProtocol: URLProtocol {
  static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    do {
      guard let handler = Self.handler else { throw URLError(.badServerResponse) }
      let (response, data) = try handler(request)
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch { client?.urlProtocol(self, didFailWithError: error) }
  }
  override func stopLoading() {}
}
