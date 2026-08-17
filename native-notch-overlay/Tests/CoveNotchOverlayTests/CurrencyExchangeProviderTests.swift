import Foundation
import XCTest
@testable import CoveNotchOverlay

final class CurrencyExchangeProviderTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_787_000_000)

  override func tearDown() {
    CurrencyStubURLProtocol.handler = nil
    super.tearDown()
  }

  func testCurrencyNaturalLanguageMatrixRoutesToTypedExchangeRequests() {
    let cases: [(String, CurrencyCode, CurrencyCode, Decimal?, CurrencyDisplayPreference)] = [
      ("1 USD in INR", .usd, .inr, 1, .code),
      ("What is 1 USD in INR?", .usd, .inr, 1, .code),
      ("1 $ in ₹", .usd, .inr, 1, .symbol),
      ("$1 in ₹", .usd, .inr, 1, .symbol),
      ("1$ in ₹", .usd, .inr, 1, .symbol),
      ("$1 → ₹", .usd, .inr, 1, .symbol),
      ("USD → INR", .usd, .inr, nil, .code),
      ("USD to INR", .usd, .inr, nil, .code),
      ("100 dollars in rupees", .usd, .inr, 100, .symbol),
      ("100 rupees in dollars", .inr, .usd, 100, .symbol),
      ("₹100 in $", .inr, .usd, 100, .symbol),
      ("€100 in £", .eur, .gbp, 100, .symbol),
      ("¥1000 in ₹", .jpy, .inr, 1_000, .symbol),
      ("100 USD to INR", .usd, .inr, 100, .code),
      ("100 EUR in GBP", .eur, .gbp, 100, .symbol),
      ("How much is 50 GBP in INR?", .gbp, .inr, 50, .symbol)
    ]
    let router = IntentRouter()
    for (input, base, quote, amount, display) in cases {
      XCTAssertEqual(
        router.route(input),
        .task(.liveInformation(.currencyExchange(.init(
          base: base, quote: quote, amount: amount, baseDisplay: display
        )))), input
      )
    }
    XCTAssertEqual(router.route("What is USD?"), .conversation)
    XCTAssertEqual(
      router.route("¥ to INR"),
      .task(.liveInformation(.currencyClarification(
        "Does ¥ mean Japanese yen (JPY) or Chinese yuan (CNY)?"
      )))
    )
  }

  func testValidDailyReferenceRateIsValidated() async throws {
    let provider = provider { request in
      XCTAssertEqual(request.url?.absoluteString, "https://open.er-api.com/v6/latest/USD")
      XCTAssertEqual(request.httpMethod, "GET")
      XCTAssertNil(request.httpBody)
      return Self.response(request, json: self.validJSON(base: "USD", rates: "\"INR\":83.25"))
    }
    let result = try await provider.latestRate(base: .usd, quote: .inr).get()
    XCTAssertEqual(result.base, .usd)
    XCTAssertEqual(result.quote, .inr)
    XCTAssertEqual(result.rate, Decimal(string: "83.25"))
    XCTAssertEqual(result.source, "ExchangeRate-API")
    XCTAssertEqual(result.freshness, .dailyReference)
    XCTAssertEqual(result.age, 0)
  }

  func testCurrencyProviderRejectsMalformedMissingInvalidAndStaleValues() async {
    let bodies = [
      "{bad-json",
      validJSON(base: "USD", rates: "\"EUR\":0.9"),
      validJSON(base: "USD", rates: "\"INR\":-4"),
      validJSON(base: "EUR", rates: "\"INR\":83")
    ]
    for body in bodies {
      let provider = provider { Self.response($0, json: body) }
      let result = await provider.latestRate(base: .usd, quote: .inr)
      XCTAssertTrue(
        result == .failure(.unsupportedCurrency)
          || result == .failure(.temporarilyUnavailable), body
      )
    }
    let stale = provider { request in
      let json = self.validJSON(
        base: "USD", rates: "\"INR\":83",
        timestamp: Int64(self.now.timeIntervalSince1970) - 73 * 60 * 60
      )
      return Self.response(request, json: json)
    }
    let staleResult = await stale.latestRate(base: .usd, quote: .inr)
    XCTAssertEqual(staleResult, .failure(.temporarilyUnavailable))
  }

  func testCurrencyHTTPTimeoutAndOfflineFailures() async {
    var provider = provider { Self.response($0, status: 503, json: "{}") }
    var result = await provider.latestRate(base: .usd, quote: .inr)
    XCTAssertEqual(result, .failure(.temporarilyUnavailable))
    provider = self.provider { _ in throw URLError(.timedOut) }
    result = await provider.latestRate(base: .usd, quote: .inr)
    XCTAssertEqual(result, .failure(.unreachable))
    provider = self.provider { _ in throw URLError(.notConnectedToInternet) }
    result = await provider.latestRate(base: .usd, quote: .inr)
    XCTAssertEqual(result, .failure(.unreachable))
  }

  func testOfflineCurrencyExecutorNeverFabricatesAValue() async {
    let service = DefaultLiveInformationProvider(
      marketProvider: EmptyMarketProvider(),
      currencyProvider: OfflineCurrencyProvider(),
      locationResolver: EmptyLocationResolver(),
      weatherProvider: EmptyWeatherProvider()
    )
    let result = await TaskExecutor(
      log: { _ in }, liveInformationProvider: service
    ).execute(.liveInformation(.currencyExchange(.init(
      base: .usd, quote: .inr, amount: 100
    ))))
    XCTAssertEqual(result, .error("I can't reach exchange-rate data right now."))
    XCTAssertNil(result.displayText?.range(of: #"[0-9]"#, options: .regularExpression))
  }

  func testCurrencyConversionMatrixUsesDeterministicArithmetic() async throws {
    let rates: [CurrencyPairKey: Decimal] = [
      .init(.usd, .inr): 83, .init(.inr, .usd): Decimal(string: "0.012")!,
      .init(.usd, .gbp): Decimal(string: "0.75")!, .init(.gbp, .inr): 110,
      .init(.jpy, .inr): Decimal(string: "0.56")!, .init(.eur, .usd): Decimal(string: "1.1")!,
      .init(.eur, .jpy): 170, .init(.eur, .gbp): Decimal(string: "0.86")!
    ]
    let service = DefaultLiveInformationProvider(
      marketProvider: EmptyMarketProvider(),
      currencyProvider: MatrixCurrencyProvider(rates: rates),
      locationResolver: EmptyLocationResolver(),
      weatherProvider: EmptyWeatherProvider()
    )
    let cases: [(String, String)] = [
      ("USD to INR", "1 USD ≈ ₹83.00"),
      ("INR to USD", "₹1 ≈ $0.012"),
      ("USD to GBP", "1 USD ≈ £0.75"),
      ("GBP to INR", "£1 ≈ ₹110.00"),
      ("JPY to INR", "¥1 ≈ ₹0.56"),
      ("EUR to USD", "€1 ≈ $1.10"),
      ("100 USD in INR", "100 USD ≈ ₹8,300.00"),
      ("What is 1 USD in INR?", "1 USD ≈ ₹83.00"),
      ("5000 INR in USD", "₹5000 ≈ $60.00"),
      ("100 EUR in JPY", "€100 ≈ ¥17,000.00"),
      ("$1 in ₹", "$1 ≈ ₹83.00"),
      ("100 EUR in GBP", "€100 ≈ £86.00"),
      ("¥1000 in ₹", "¥1000 ≈ ₹560.00")
    ]
    for (prompt, expected) in cases {
      guard case .task(.liveInformation(let request)) = IntentRouter().route(prompt) else {
        return XCTFail("Expected FX request for \(prompt)")
      }
      let result = try await service.fetch(request).get()
      XCTAssertEqual(result.responseText, expected, prompt)
      XCTAssertFalse(result.responseText.contains("ExchangeRate-API"), prompt)
      XCTAssertEqual(result.sources, ["ExchangeRate-API"])
    }
  }

  func testFXRequestDoesNotTransmitAmountPromptOrQuoteCurrency() async {
    let secret = "private-content"
    var captured: URLRequest?
    let provider = provider {
      captured = $0
      return Self.response($0, json: self.validJSON(base: "USD", rates: "\"INR\":83"))
    }
    _ = await provider.latestRate(base: .usd, quote: .inr)
    XCTAssertEqual(captured?.url?.path, "/v6/latest/USD")
    XCTAssertNil(captured?.url?.query)
    XCTAssertNil(captured?.httpBody)
    XCTAssertFalse(captured?.url?.absoluteString.contains(secret) ?? true)
  }

  func testLiveCurrencyProviderWhenEnabled() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["COVE_RUN_LIVE_INFORMATION_TEST"] == "1")
    let service = DefaultLiveInformationProvider(
      marketProvider: EmptyMarketProvider(),
      currencyProvider: ExchangeRateAPIProvider(),
      locationResolver: EmptyLocationResolver(),
      weatherProvider: EmptyWeatherProvider()
    )
    let cases = [
      ("$1 in ₹", #"^\$1 ≈ ₹[0-9,.]+$"#),
      ("1 USD in INR", #"^1 USD ≈ ₹[0-9,.]+$"#),
      ("100 EUR in GBP", #"^€100 ≈ £[0-9,.]+$"#)
    ]

    for (prompt, pattern) in cases {
      guard case .task(.liveInformation(let request)) = IntentRouter().route(prompt) else {
        return XCTFail("Expected live currency request for \(prompt)")
      }
      let result = try await service.fetch(request).get()
      XCTAssertNotNil(
        result.responseText.range(of: pattern, options: .regularExpression),
        result.responseText
      )
      XCTAssertFalse(result.responseText.contains("ExchangeRate-API"), result.responseText)
      XCTAssertEqual(result.sources, ["ExchangeRate-API"])
    }
  }

  private func provider(
    _ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
  ) -> ExchangeRateAPIProvider {
    CurrencyStubURLProtocol.handler = handler
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [CurrencyStubURLProtocol.self]
    return ExchangeRateAPIProvider(
      session: URLSession(configuration: configuration), now: { self.now }
    )
  }

  private func validJSON(
    base: String, rates: String, timestamp: Int64? = nil
  ) -> String {
    """
    {"result":"success","provider":"https://www.exchangerate-api.com",
     "base_code":"\(base)","time_last_update_unix":\(timestamp ?? Int64(now.timeIntervalSince1970)),
     "rates":{\(rates)}}
    """
  }

  private static func response(
    _ request: URLRequest, status: Int = 200, json: String
  ) -> (HTTPURLResponse, Data) {
    (HTTPURLResponse(
      url: request.url!, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/json"]
    )!, Data(json.utf8))
  }
}

private struct CurrencyPairKey: Hashable {
  let base: CurrencyCode
  let quote: CurrencyCode
  init(_ base: CurrencyCode, _ quote: CurrencyCode) { self.base = base; self.quote = quote }
}

private struct MatrixCurrencyProvider: CurrencyExchangeProviding {
  let rates: [CurrencyPairKey: Decimal]
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> {
    guard let rate = rates[CurrencyPairKey(base, quote)] else { return .failure(.unsupportedCurrency) }
    return .success(.init(
      base: base, quote: quote, rate: rate, source: "ExchangeRate-API",
      timestamp: Date(), age: 0, freshness: .dailyReference
    ))
  }
}

private struct OfflineCurrencyProvider: CurrencyExchangeProviding {
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> { .failure(.unreachable) }
}

private struct EmptyMarketProvider: MarketDataProviding {
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    .failure(.unsupportedAsset)
  }
}

private struct EmptyLocationResolver: LocationResolving {
  func resolve(_ location: String) async -> Result<ResolvedLocation, LocationResolutionError> {
    .failure(.notFound)
  }
}

private struct EmptyWeatherProvider: WeatherProviding {
  func forecast(for request: WeatherRequest, at location: ResolvedLocation) async
    -> Result<WeatherResult, WeatherProviderError> { .failure(.forecastUnavailable) }
}

private final class CurrencyStubURLProtocol: URLProtocol {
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
