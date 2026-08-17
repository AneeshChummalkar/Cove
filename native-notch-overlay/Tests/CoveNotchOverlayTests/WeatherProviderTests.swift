import Foundation
import XCTest
@testable import CoveNotchOverlay

final class WeatherProviderTests: XCTestCase {
  private let now = ISO8601DateFormatter().date(from: "2026-08-17T11:00:00Z")!

  override func tearDown() {
    WeatherStubURLProtocol.handler = nil
    super.tearDown()
  }

  func testWeatherNaturalLanguageMatrixCreatesTypedRequests() {
    let cases: [(String, String?, WeatherPeriod, WeatherMetric)] = [
      ("What's the weather in Hyderabad?", "Hyderabad", .current, .summary),
      ("Weather in London tomorrow.", "London", .tomorrow, .summary),
      ("Will it rain today?", nil, .today, .precipitation),
      ("Will it rain in Hyderabad at 6 PM?", "Hyderabad", .hour(dayOffset: 0, hour: 18), .precipitation),
      ("Temperature in New York.", "New York", .current, .temperature),
      ("Weather this weekend in Mumbai.", "Mumbai", .weekend, .summary),
      ("How hot will it be tomorrow?", nil, .tomorrow, .temperature),
      ("Do I need an umbrella in Hyderabad today?", "Hyderabad", .today, .precipitation),
      ("Wind in London", "London", .current, .wind)
    ]
    let router = IntentRouter()
    for (prompt, location, period, metric) in cases {
      XCTAssertEqual(
        router.route(prompt),
        .task(.liveInformation(.weather(.init(
          location: location, period: period, metric: metric
        )))), prompt
      )
    }
  }

  func testMissingLocationAsksWithoutUsingDeviceLocationOrNetwork() async throws {
    let location = RecordingLocationResolver(result: .failure(.notFound))
    let service = DefaultLiveInformationProvider(
      marketProvider: WeatherEmptyMarketProvider(),
      currencyProvider: WeatherEmptyCurrencyProvider(),
      locationResolver: location,
      weatherProvider: RecordingWeatherProvider(result: .failure(.forecastUnavailable))
    )
    let result = try await service.fetch(.weather(.init(
      location: nil, period: .current, metric: .summary
    ))).get()
    XCTAssertEqual(result.responseText, "Which location should I check?")
    let queries = await location.recordedQueries()
    XCTAssertEqual(queries, [])
  }

  func testLocationResolutionSelectsClearlyDominantExactCity() async throws {
    let resolver = locationResolver { request in
      XCTAssertEqual(request.url?.host, "geocoding-api.open-meteo.com")
      XCTAssertEqual(
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
          .queryItems?.first(where: { $0.name == "name" })?.value,
        "Hyderabad"
      )
      return Self.response(request, json: Self.hyderabadGeocodingJSON)
    }
    let result = try await resolver.resolve("Hyderabad").get()
    XCTAssertEqual(result.name, "Hyderabad")
    XCTAssertEqual(result.country, "India")
    XCTAssertEqual(result.timezone, "Asia/Kolkata")
    XCTAssertEqual(result.latitude, 17.38405)
  }

  func testAmbiguousLocationDoesNotRandomlySelect() async {
    let resolver = locationResolver { request in
      Self.response(request, json: """
      {"results":[
        {"name":"Springfield","latitude":39.8,"longitude":-89.6,"country_code":"US","timezone":"America/Chicago","population":100000,"country":"United States","admin1":"Illinois"},
        {"name":"Springfield","latitude":44.0,"longitude":-123.0,"country_code":"US","timezone":"America/Los_Angeles","population":90000,"country":"United States","admin1":"Oregon"}
      ]}
      """)
    }
    let result = await resolver.resolve("Springfield")
    XCTAssertEqual(result, .failure(.ambiguous))
  }

  func testCurrentWeatherResponseIsValidatedAndConcise() async throws {
    let provider = weatherProvider { request in
      XCTAssertEqual(request.url?.host, "api.open-meteo.com")
      let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
      XCTAssertEqual(items?.first(where: { $0.name == "latitude" })?.value, "17.38405")
      XCTAssertNotNil(items?.first(where: { $0.name == "current" }))
      XCTAssertNil(items?.first(where: { $0.name == "hourly" }))
      return Self.response(request, json: Self.currentWeatherJSON)
    }
    let result = try await provider.forecast(
      for: .init(location: "Hyderabad", period: .current, metric: .summary),
      at: Self.hyderabad
    ).get()
    XCTAssertEqual(result.temperatureCelsius, 30.3)
    XCTAssertNil(result.minimumTemperatureCelsius)
    XCTAssertEqual(result.apparentTemperatureCelsius, 31.7)
    XCTAssertEqual(result.humidityPercent, 55)
    XCTAssertEqual(result.weatherCode, 3)
    XCTAssertEqual(result.responseText, "Hyderabad: 30°C, overcast")
    XCTAssertFalse(result.responseText.contains("Open-Meteo"))
  }

  func testHourlyRainAndDailyForecastPeriods() async throws {
    var provider = weatherProvider { request in
      Self.response(request, json: Self.hourlyWeatherJSON)
    }
    var result = try await provider.forecast(
      for: .init(location: "Hyderabad", period: .hour(dayOffset: 0, hour: 18), metric: .precipitation),
      at: Self.hyderabad
    ).get()
    XCTAssertEqual(result.precipitationProbabilityPercent, 70)
    XCTAssertEqual(result.responseText, "Hyderabad: rain 70% at 6 PM")

    provider = weatherProvider { request in Self.response(request, json: Self.dailyWeatherJSON) }
    result = try await provider.forecast(
      for: .init(location: "Hyderabad", period: .tomorrow, metric: .temperature),
      at: Self.hyderabad
    ).get()
    XCTAssertEqual(result.temperatureCelsius, 31)
    XCTAssertEqual(result.minimumTemperatureCelsius, 24)
    XCTAssertTrue(result.responseText.contains("31°C tomorrow"))
  }

  func testWeatherValidationRejectsMalformedSchemaValuesAndStaleCurrentData() async {
    var provider = weatherProvider { Self.response($0, json: "{bad") }
    var result = await provider.forecast(
      for: .init(location: "Hyderabad", period: .current, metric: .summary), at: Self.hyderabad
    )
    XCTAssertEqual(result, .failure(.temporarilyUnavailable))
    provider = weatherProvider { request in
      Self.response(request, json: Self.currentWeatherJSON.replacingOccurrences(of: "30.3", with: "130.3"))
    }
    result = await provider.forecast(
      for: .init(location: "Hyderabad", period: .current, metric: .summary), at: Self.hyderabad
    )
    XCTAssertEqual(result, .failure(.forecastUnavailable))
    provider = weatherProvider { request in
      Self.response(request, json: Self.currentWeatherJSON.replacingOccurrences(
        of: "2026-08-17T16:30", with: "2026-08-17T10:00"
      ))
    }
    result = await provider.forecast(
      for: .init(location: "Hyderabad", period: .current, metric: .summary), at: Self.hyderabad
    )
    XCTAssertEqual(result, .failure(.temporarilyUnavailable))
  }

  func testWeatherOfflineAndProviderFailureAreHonest() async {
    var resolver = locationResolver { _ in throw URLError(.notConnectedToInternet) }
    var locationResult = await resolver.resolve("London")
    XCTAssertEqual(locationResult, .failure(.unreachable))
    resolver = locationResolver { request in Self.response(request, status: 503, json: "{}") }
    locationResult = await resolver.resolve("London")
    XCTAssertEqual(locationResult, .failure(.temporarilyUnavailable))
    let provider = weatherProvider { _ in throw URLError(.timedOut) }
    let weatherResult = await provider.forecast(
      for: .init(location: "Hyderabad", period: .current, metric: .summary), at: Self.hyderabad
    )
    XCTAssertEqual(weatherResult, .failure(.unreachable))
  }

  func testOfflineWeatherExecutorNeverFabricatesAValue() async {
    let service = DefaultLiveInformationProvider(
      marketProvider: WeatherEmptyMarketProvider(),
      currencyProvider: WeatherEmptyCurrencyProvider(),
      locationResolver: RecordingLocationResolver(result: .success(Self.hyderabad)),
      weatherProvider: RecordingWeatherProvider(result: .failure(.unreachable))
    )
    let result = await TaskExecutor(
      log: { _ in }, liveInformationProvider: service
    ).execute(.liveInformation(.weather(.init(
      location: "Hyderabad", period: .current, metric: .summary
    ))))
    XCTAssertEqual(result, .error("I can't reach live weather data right now."))
    XCTAssertNil(result.displayText?.range(of: #"[0-9]"#, options: .regularExpression))
  }

  func testOnlyNormalizedLocationAndCoordinatesReachProviders() async throws {
    let resolver = RecordingLocationResolver(result: .success(Self.hyderabad))
    let weather = RecordingWeatherProvider(result: .success(Self.weatherResult))
    let service = DefaultLiveInformationProvider(
      marketProvider: WeatherEmptyMarketProvider(),
      currencyProvider: WeatherEmptyCurrencyProvider(),
      locationResolver: resolver,
      weatherProvider: weather
    )
    guard case .task(.liveInformation(let request)) = IntentRouter().route(
      "Weather in Hyderabad tomorrow? unrelated private prompt content"
    ) else { return XCTFail("Expected weather task") }
    _ = try await service.fetch(request).get()
    let queries = await resolver.recordedQueries()
    let locations = await weather.recordedLocations()
    XCTAssertEqual(queries, ["Hyderabad"])
    XCTAssertEqual(locations, [Self.hyderabad])
  }

  func testLiveWeatherProviderWhenEnabled() async throws {
    try XCTSkipUnless(ProcessInfo.processInfo.environment["COVE_RUN_LIVE_INFORMATION_TEST"] == "1")
    let service = DefaultLiveInformationProvider()
    for prompt in [
      "What's the weather in Boston?", "What's the weather in Hyderabad?",
      "Weather in London tomorrow.",
      "Temperature in New York.", "Weather this weekend in Mumbai."
    ] {
      guard case .task(.liveInformation(let request)) = IntentRouter().route(prompt) else {
        return XCTFail("Expected weather request for \(prompt)")
      }
      let result = try await service.fetch(request).get()
      XCTAssertFalse(result.responseText.contains("Open-Meteo"), result.responseText)
      XCTAssertFalse(result.responseText.contains("api.open-meteo.com"), result.responseText)
      XCTAssertEqual(result.sources.count, 2)
    }
  }

  private func locationResolver(
    _ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
  ) -> OpenMeteoLocationResolver {
    WeatherStubURLProtocol.handler = handler
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [WeatherStubURLProtocol.self]
    return OpenMeteoLocationResolver(session: URLSession(configuration: configuration))
  }

  private func weatherProvider(
    _ handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
  ) -> OpenMeteoWeatherProvider {
    WeatherStubURLProtocol.handler = handler
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [WeatherStubURLProtocol.self]
    return OpenMeteoWeatherProvider(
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

  private static let hyderabad = ResolvedLocation(
    name: "Hyderabad", country: "India", latitude: 17.38405, longitude: 78.45636,
    timezone: "Asia/Kolkata", source: "Open-Meteo Geocoding"
  )

  private static let weatherResult = WeatherResult(
    location: hyderabad, forecastTimestamp: Date(), retrievedAt: Date(),
    temperatureCelsius: 30, minimumTemperatureCelsius: nil,
    apparentTemperatureCelsius: 31, humidityPercent: 55,
    precipitationMillimeters: 0, precipitationProbabilityPercent: nil,
    windKilometersPerHour: 15, weatherCode: 1, source: "Open-Meteo",
    period: .tomorrow, metric: .summary
  )

  private static let hyderabadGeocodingJSON = """
  {"results":[
    {"name":"Hyderabad","latitude":17.38405,"longitude":78.45636,"country_code":"IN","timezone":"Asia/Kolkata","population":6993262,"country":"India","admin1":"Telangana"},
    {"name":"Hyderābād","latitude":25.39689,"longitude":68.37718,"country_code":"PK","timezone":"Asia/Karachi","population":1921275,"country":"Pakistan","admin1":"Sindh"}
  ]}
  """

  private static let currentWeatherJSON = """
  {"timezone":"Asia/Kolkata","current":{"time":"2026-08-17T16:30",
   "temperature_2m":30.3,"apparent_temperature":31.7,"relative_humidity_2m":55,
   "precipitation":0,"weather_code":3,"wind_speed_10m":17.1}}
  """

  private static let hourlyWeatherJSON = """
  {"timezone":"Asia/Kolkata","hourly":{"time":["2026-08-17T18:00"],
   "temperature_2m":[28],"precipitation_probability":[70],"precipitation":[1.2],
   "weather_code":[61],"wind_speed_10m":[18],"relative_humidity_2m":[72]}}
  """

  private static let dailyWeatherJSON = """
  {"timezone":"Asia/Kolkata","daily":{"time":["2026-08-17","2026-08-18"],
   "weather_code":[3,61],"temperature_2m_max":[30,31],"temperature_2m_min":[23,24],
   "precipitation_probability_max":[20,70],"precipitation_sum":[0,4],
   "wind_speed_10m_max":[15,20]}}
  """
}

private actor RecordingLocationResolver: LocationResolving {
  private(set) var queries: [String] = []
  let result: Result<ResolvedLocation, LocationResolutionError>
  init(result: Result<ResolvedLocation, LocationResolutionError>) { self.result = result }
  func resolve(_ location: String) async -> Result<ResolvedLocation, LocationResolutionError> {
    queries.append(location)
    return result
  }
  func recordedQueries() -> [String] { queries }
}

private actor RecordingWeatherProvider: WeatherProviding {
  private(set) var locations: [ResolvedLocation] = []
  let result: Result<WeatherResult, WeatherProviderError>
  init(result: Result<WeatherResult, WeatherProviderError>) { self.result = result }
  func forecast(for request: WeatherRequest, at location: ResolvedLocation) async
    -> Result<WeatherResult, WeatherProviderError> {
    locations.append(location)
    return result
  }
  func recordedLocations() -> [ResolvedLocation] { locations }
}

private struct WeatherEmptyMarketProvider: MarketDataProviding {
  func quote(for instrument: MarketInstrument) async -> Result<MarketQuote, MarketDataError> {
    .failure(.unsupportedAsset)
  }
}

private struct WeatherEmptyCurrencyProvider: CurrencyExchangeProviding {
  func latestRate(base: CurrencyCode, quote: CurrencyCode) async
    -> Result<CurrencyExchangeRate, CurrencyExchangeError> { .failure(.unsupportedCurrency) }
}

private final class WeatherStubURLProtocol: URLProtocol {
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
