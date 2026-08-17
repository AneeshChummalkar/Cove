import Foundation

protocol LocationResolving {
  func resolve(_ location: String) async -> Result<ResolvedLocation, LocationResolutionError>
}

protocol WeatherProviding {
  func forecast(for request: WeatherRequest, at location: ResolvedLocation) async
    -> Result<WeatherResult, WeatherProviderError>
}

struct ResolvedLocation: Equatable, Sendable {
  let name: String
  let country: String
  let latitude: Double
  let longitude: Double
  let timezone: String
  let source: String
}

enum LocationResolutionError: Error, Equatable {
  case unreachable
  case temporarilyUnavailable
  case notFound
  case ambiguous
}

struct WeatherResult: Equatable, Sendable {
  let location: ResolvedLocation
  let forecastTimestamp: Date
  let retrievedAt: Date
  let temperatureCelsius: Double
  let minimumTemperatureCelsius: Double?
  let apparentTemperatureCelsius: Double?
  let humidityPercent: Double?
  let precipitationMillimeters: Double
  let precipitationProbabilityPercent: Double?
  let windKilometersPerHour: Double
  let weatherCode: Int
  let source: String
  let period: WeatherPeriod
  let metric: WeatherMetric

  var responseText: String {
    let place = location.name
    switch metric {
    case .precipitation:
      if let probability = precipitationProbabilityPercent {
        return "\(place): rain \(Int(probability.rounded()))%\(periodSuffix) · Open-Meteo.com"
      }
      return "\(place): \(precipitationMillimeters > 0 ? "rain now" : "no rain now") · Open-Meteo.com"
    case .temperature:
      return "\(place): \(Int(temperatureCelsius.rounded()))°C\(periodSuffix) · Open-Meteo.com"
    case .wind:
      return "\(place): wind \(Int(windKilometersPerHour.rounded())) km/h\(periodSuffix) · Open-Meteo.com"
    case .summary:
      return "\(place): \(Int(temperatureCelsius.rounded()))°C, \(weatherDescription)\(periodSuffix) · Open-Meteo.com"
    }
  }

  private var periodSuffix: String {
    switch period {
    case .current: return ""
    case .today: return " today"
    case .tomorrow: return " tomorrow"
    case .weekend: return " this weekend"
    case .hour(_, let hour):
      let value = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
      return " at \(value) \(hour >= 12 ? "PM" : "AM")"
    }
  }

  private var weatherDescription: String {
    switch weatherCode {
    case 0: return "clear skies"
    case 1: return "mostly clear"
    case 2: return "partly cloudy"
    case 3: return "overcast"
    case 45, 48: return "fog"
    case 51, 53, 55, 56, 57: return "drizzle"
    case 61, 63, 65, 66, 67, 80, 81, 82: return "rain"
    case 71, 73, 75, 77, 85, 86: return "snow"
    case 95, 96, 99: return "thunderstorms"
    default: return "mixed conditions"
    }
  }
}

enum WeatherProviderError: Error, Equatable {
  case unreachable
  case temporarilyUnavailable
  case forecastUnavailable
}

struct OpenMeteoLocationResolver: LocationResolving {
  static let allowedDomain = "geocoding-api.open-meteo.com"
  private let session: URLSession

  init(session: URLSession = OpenMeteoLocationResolver.makeEphemeralSession()) {
    self.session = session
  }

  func resolve(_ location: String) async -> Result<ResolvedLocation, LocationResolutionError> {
    let normalized = location.trimmingCharacters(in: .whitespacesAndNewlines)
    guard normalized.count >= 2, normalized.count <= 80,
          normalized.rangeOfCharacter(from: .controlCharacters) == nil else {
      return .failure(.notFound)
    }
    var components = URLComponents()
    components.scheme = "https"
    components.host = Self.allowedDomain
    components.path = "/v1/search"
    components.queryItems = [
      URLQueryItem(
        name: "name",
        value: normalized.split(separator: ",", maxSplits: 1).first.map(String.init) ?? normalized
      ),
      URLQueryItem(name: "count", value: "5"),
      URLQueryItem(name: "language", value: "en"),
      URLQueryItem(name: "format", value: "json")
    ]
    guard let url = components.url else { return .failure(.notFound) }
    var request = URLRequest(url: url)
    request.httpMethod = "GET"
    request.timeoutInterval = 8
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    do {
      let (data, response) = try await session.data(for: request)
      guard valid(response: response, data: data, domain: Self.allowedDomain) else {
        return .failure(.temporarilyUnavailable)
      }
      let payload: OpenMeteoGeocodingResponse
      do { payload = try JSONDecoder().decode(OpenMeteoGeocodingResponse.self, from: data) }
      catch { return .failure(.temporarilyUnavailable) }
      guard let results = payload.results, !results.isEmpty else { return .failure(.notFound) }
      return selectLocation(results, requested: normalized)
    } catch let error as URLError {
      return .failure(isConnectivity(error) ? .unreachable : .temporarilyUnavailable)
    } catch {
      return .failure(.temporarilyUnavailable)
    }
  }

  private func selectLocation(
    _ results: [OpenMeteoGeocodingResult],
    requested: String
  ) -> Result<ResolvedLocation, LocationResolutionError> {
    let parts = requested.split(separator: ",", maxSplits: 1).map {
      String($0).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let city = folded(parts[0])
    let qualifier = parts.count > 1 ? folded(parts[1]) : nil
    var candidates = results.filter { folded($0.name) == city }
    if let qualifier {
      candidates = candidates.filter {
        folded($0.country) == qualifier
          || folded($0.countryCode) == qualifier
          || folded($0.admin1 ?? "") == qualifier
      }
    }
    guard !candidates.isEmpty else { return .failure(.notFound) }
    let sorted = candidates.sorted { ($0.population ?? 0) > ($1.population ?? 0) }
    if sorted.count > 1 {
      let first = Double(sorted[0].population ?? 0)
      let second = Double(sorted[1].population ?? 0)
      guard first > 0, first >= max(1, second) * 3 else { return .failure(.ambiguous) }
    }
    let selected = sorted[0]
    guard selected.latitude.isFinite, (-90...90).contains(selected.latitude),
          selected.longitude.isFinite, (-180...180).contains(selected.longitude),
          TimeZone(identifier: selected.timezone) != nil else {
      return .failure(.temporarilyUnavailable)
    }
    return .success(ResolvedLocation(
      name: selected.name,
      country: selected.country,
      latitude: selected.latitude,
      longitude: selected.longitude,
      timezone: selected.timezone,
      source: "Open-Meteo Geocoding"
    ))
  }

  private func folded(_ value: String) -> String {
    value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
      .lowercased()
  }

  static func makeEphemeralSession() -> URLSession {
    weatherSession(allowedDomain: allowedDomain)
  }
}

struct OpenMeteoWeatherProvider: WeatherProviding {
  static let allowedDomain = "api.open-meteo.com"
  private let session: URLSession
  private let now: () -> Date

  init(
    session: URLSession = OpenMeteoWeatherProvider.makeEphemeralSession(),
    now: @escaping () -> Date = Date.init
  ) {
    self.session = session
    self.now = now
  }

  func forecast(for request: WeatherRequest, at location: ResolvedLocation) async
    -> Result<WeatherResult, WeatherProviderError> {
    guard let url = forecastURL(request: request, location: location) else {
      return .failure(.forecastUnavailable)
    }
    var urlRequest = URLRequest(url: url)
    urlRequest.httpMethod = "GET"
    urlRequest.timeoutInterval = 10
    urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")

    do {
      let (data, response) = try await session.data(for: urlRequest)
      guard valid(response: response, data: data, domain: Self.allowedDomain),
            data.count <= 512 * 1_024 else {
        return .failure(.temporarilyUnavailable)
      }
      let payload: OpenMeteoForecastResponse
      do { payload = try JSONDecoder().decode(OpenMeteoForecastResponse.self, from: data) }
      catch { return .failure(.temporarilyUnavailable) }
      guard payload.timezone == location.timezone,
            TimeZone(identifier: payload.timezone) != nil else {
        return .failure(.temporarilyUnavailable)
      }
      return validatedResult(payload, request: request, location: location)
    } catch let error as URLError {
      return .failure(isConnectivity(error) ? .unreachable : .temporarilyUnavailable)
    } catch {
      return .failure(.temporarilyUnavailable)
    }
  }

  private func forecastURL(request: WeatherRequest, location: ResolvedLocation) -> URL? {
    var components = URLComponents()
    components.scheme = "https"
    components.host = Self.allowedDomain
    components.path = "/v1/forecast"
    var items = [
      URLQueryItem(name: "latitude", value: String(location.latitude)),
      URLQueryItem(name: "longitude", value: String(location.longitude)),
      URLQueryItem(name: "timezone", value: "auto")
    ]
    switch request.period {
    case .current:
      items.append(URLQueryItem(
        name: "current",
        value: "temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,weather_code,wind_speed_10m"
      ))
      items.append(URLQueryItem(name: "forecast_days", value: "1"))
    case .hour(let dayOffset, _):
      items.append(URLQueryItem(
        name: "hourly",
        value: "temperature_2m,precipitation_probability,precipitation,weather_code,wind_speed_10m,relative_humidity_2m"
      ))
      items.append(URLQueryItem(name: "forecast_days", value: String(max(1, dayOffset + 1))))
    case .today, .tomorrow:
      items.append(URLQueryItem(
        name: "daily",
        value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,wind_speed_10m_max"
      ))
      items.append(URLQueryItem(name: "forecast_days", value: "2"))
    case .weekend:
      items.append(URLQueryItem(
        name: "daily",
        value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,wind_speed_10m_max"
      ))
      items.append(URLQueryItem(name: "forecast_days", value: "7"))
    }
    components.queryItems = items
    return components.url
  }

  private func validatedResult(
    _ payload: OpenMeteoForecastResponse,
    request: WeatherRequest,
    location: ResolvedLocation
  ) -> Result<WeatherResult, WeatherProviderError> {
    let values: WeatherValues?
    switch request.period {
    case .current:
      values = currentValues(payload.current, timezone: payload.timezone)
    case .hour(let dayOffset, let hour):
      values = hourlyValues(payload.hourly, timezone: payload.timezone, dayOffset: dayOffset, hour: hour)
    case .today:
      values = dailyValues(payload.daily, timezone: payload.timezone, dayOffset: 0)
    case .tomorrow:
      values = dailyValues(payload.daily, timezone: payload.timezone, dayOffset: 1)
    case .weekend:
      values = weekendValues(payload.daily, timezone: payload.timezone)
    }
    guard let values, validate(values) else { return .failure(.forecastUnavailable) }
    if case .current = request.period {
      let age = now().timeIntervalSince(values.timestamp)
      guard age >= -30 * 60, age <= 2 * 60 * 60 else {
        return .failure(.temporarilyUnavailable)
      }
    }
    return .success(WeatherResult(
      location: location,
      forecastTimestamp: values.timestamp,
      retrievedAt: now(),
      temperatureCelsius: values.temperature,
      minimumTemperatureCelsius: values.minimumTemperature,
      apparentTemperatureCelsius: values.apparentTemperature,
      humidityPercent: values.humidity,
      precipitationMillimeters: values.precipitation,
      precipitationProbabilityPercent: values.precipitationProbability,
      windKilometersPerHour: values.wind,
      weatherCode: values.weatherCode,
      source: "Open-Meteo",
      period: request.period,
      metric: request.metric
    ))
  }

  private func currentValues(_ value: OpenMeteoCurrent?, timezone: String) -> WeatherValues? {
    guard let value, let timestamp = parseLocal(value.time, timezone: timezone) else { return nil }
    return WeatherValues(
      timestamp: timestamp,
      temperature: value.temperature,
      minimumTemperature: nil,
      apparentTemperature: value.apparentTemperature,
      humidity: value.humidity,
      precipitation: value.precipitation,
      precipitationProbability: nil,
      wind: value.wind,
      weatherCode: value.weatherCode
    )
  }

  private func hourlyValues(
    _ value: OpenMeteoHourly?, timezone: String, dayOffset: Int, hour: Int
  ) -> WeatherValues? {
    guard let value, let target = targetDate(timezone: timezone, dayOffset: dayOffset, hour: hour),
          let index = value.time.firstIndex(of: formatLocal(target, timezone: timezone, includeTime: true)),
          value.arraysContain(index) else { return nil }
    return WeatherValues(
      timestamp: target,
      temperature: value.temperature[index],
      minimumTemperature: nil,
      apparentTemperature: nil,
      humidity: value.humidity[index],
      precipitation: value.precipitation[index],
      precipitationProbability: value.precipitationProbability[index],
      wind: value.wind[index],
      weatherCode: value.weatherCode[index]
    )
  }

  private func dailyValues(
    _ value: OpenMeteoDaily?, timezone: String, dayOffset: Int
  ) -> WeatherValues? {
    guard let value, let target = targetDate(timezone: timezone, dayOffset: dayOffset, hour: 12),
          let index = value.time.firstIndex(of: formatLocal(target, timezone: timezone, includeTime: false)),
          value.arraysContain(index) else { return nil }
    return dailyValues(value, index: index, timestamp: target)
  }

  private func weekendValues(_ value: OpenMeteoDaily?, timezone: String) -> WeatherValues? {
    guard let zone = TimeZone(identifier: timezone), let value else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let weekday = calendar.component(.weekday, from: now())
    let offset: Int
    if weekday == 1 { offset = 0 }
    else if weekday == 7 { offset = 0 }
    else { offset = 7 - weekday }
    guard let target = targetDate(timezone: timezone, dayOffset: offset, hour: 12),
          let index = value.time.firstIndex(of: formatLocal(target, timezone: timezone, includeTime: false)),
          value.arraysContain(index) else { return nil }
    return dailyValues(value, index: index, timestamp: target)
  }

  private func dailyValues(_ value: OpenMeteoDaily, index: Int, timestamp: Date) -> WeatherValues {
    WeatherValues(
      timestamp: timestamp,
      temperature: value.maximumTemperature[index],
      minimumTemperature: value.minimumTemperature[index],
      apparentTemperature: nil,
      humidity: nil,
      precipitation: value.precipitation[index],
      precipitationProbability: value.precipitationProbability[index],
      wind: value.wind[index],
      weatherCode: value.weatherCode[index]
    )
  }

  private func validate(_ value: WeatherValues) -> Bool {
    value.temperature.isFinite && (-100...70).contains(value.temperature)
      && (value.minimumTemperature.map { $0.isFinite && (-120...80).contains($0) } ?? true)
      && (value.apparentTemperature.map { $0.isFinite && (-120...80).contains($0) } ?? true)
      && (value.humidity.map { $0.isFinite && (0...100).contains($0) } ?? true)
      && value.precipitation.isFinite && (0...2_000).contains(value.precipitation)
      && (value.precipitationProbability.map { $0.isFinite && (0...100).contains($0) } ?? true)
      && value.wind.isFinite && (0...500).contains(value.wind)
      && (0...99).contains(value.weatherCode)
  }

  private func targetDate(timezone: String, dayOffset: Int, hour: Int) -> Date? {
    guard let zone = TimeZone(identifier: timezone) else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    guard let date = calendar.date(byAdding: .day, value: dayOffset, to: now()) else { return nil }
    return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date)
  }

  private func parseLocal(_ text: String, timezone: String) -> Date? {
    guard let zone = TimeZone(identifier: timezone) else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = zone
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return formatter.date(from: text)
  }

  private func formatLocal(_ date: Date, timezone: String, includeTime: Bool) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: timezone)
    formatter.dateFormat = includeTime ? "yyyy-MM-dd'T'HH:mm" : "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  static func makeEphemeralSession() -> URLSession { weatherSession(allowedDomain: allowedDomain) }
}

private struct OpenMeteoGeocodingResponse: Decodable { let results: [OpenMeteoGeocodingResult]? }

private struct OpenMeteoGeocodingResult: Decodable {
  let name: String
  let latitude: Double
  let longitude: Double
  let countryCode: String
  let timezone: String
  let population: Int?
  let country: String
  let admin1: String?

  enum CodingKeys: String, CodingKey {
    case name, latitude, longitude, timezone, population, country, admin1
    case countryCode = "country_code"
  }
}

private struct OpenMeteoForecastResponse: Decodable {
  let timezone: String
  let current: OpenMeteoCurrent?
  let hourly: OpenMeteoHourly?
  let daily: OpenMeteoDaily?
}

private struct OpenMeteoCurrent: Decodable {
  let time: String
  let temperature: Double
  let apparentTemperature: Double
  let humidity: Double
  let precipitation: Double
  let weatherCode: Int
  let wind: Double

  enum CodingKeys: String, CodingKey {
    case time, precipitation
    case temperature = "temperature_2m"
    case apparentTemperature = "apparent_temperature"
    case humidity = "relative_humidity_2m"
    case weatherCode = "weather_code"
    case wind = "wind_speed_10m"
  }
}

private struct OpenMeteoHourly: Decodable {
  let time: [String]
  let temperature: [Double]
  let precipitationProbability: [Double]
  let precipitation: [Double]
  let weatherCode: [Int]
  let wind: [Double]
  let humidity: [Double]

  enum CodingKeys: String, CodingKey {
    case time, precipitation
    case temperature = "temperature_2m"
    case precipitationProbability = "precipitation_probability"
    case weatherCode = "weather_code"
    case wind = "wind_speed_10m"
    case humidity = "relative_humidity_2m"
  }

  func arraysContain(_ index: Int) -> Bool {
    [temperature.count, precipitationProbability.count, precipitation.count,
     weatherCode.count, wind.count, humidity.count].allSatisfy { index < $0 }
  }
}

private struct OpenMeteoDaily: Decodable {
  let time: [String]
  let weatherCode: [Int]
  let maximumTemperature: [Double]
  let minimumTemperature: [Double]
  let precipitationProbability: [Double]
  let precipitation: [Double]
  let wind: [Double]

  enum CodingKeys: String, CodingKey {
    case time
    case weatherCode = "weather_code"
    case maximumTemperature = "temperature_2m_max"
    case minimumTemperature = "temperature_2m_min"
    case precipitationProbability = "precipitation_probability_max"
    case precipitation = "precipitation_sum"
    case wind = "wind_speed_10m_max"
  }

  func arraysContain(_ index: Int) -> Bool {
    [weatherCode.count, maximumTemperature.count, minimumTemperature.count,
     precipitationProbability.count, precipitation.count, wind.count].allSatisfy { index < $0 }
  }
}

private struct WeatherValues {
  let timestamp: Date
  let temperature: Double
  let minimumTemperature: Double?
  let apparentTemperature: Double?
  let humidity: Double?
  let precipitation: Double
  let precipitationProbability: Double?
  let wind: Double
  let weatherCode: Int
}

private func valid(response: URLResponse, data: Data, domain: String) -> Bool {
  guard let response = response as? HTTPURLResponse else { return false }
  return response.statusCode == 200
    && response.url?.scheme == "https"
    && response.url?.host == domain
    && response.value(forHTTPHeaderField: "Content-Type")?
      .lowercased().contains("application/json") == true
    && !data.isEmpty
    && data.count <= 512 * 1_024
}

private func isConnectivity(_ error: URLError) -> Bool {
  [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
   .cannotConnectToHost, .dnsLookupFailed, .timedOut].contains(error.code)
}

private func weatherSession(allowedDomain: String) -> URLSession {
  let configuration = URLSessionConfiguration.ephemeral
  configuration.urlCache = nil
  configuration.httpCookieStorage = nil
  configuration.httpShouldSetCookies = false
  configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
  configuration.timeoutIntervalForRequest = 8
  configuration.timeoutIntervalForResource = 12
  configuration.waitsForConnectivity = false
  return URLSession(
    configuration: configuration,
    delegate: WeatherRedirectDelegate(allowedDomain: allowedDomain),
    delegateQueue: nil
  )
}

private final class WeatherRedirectDelegate: NSObject, URLSessionTaskDelegate {
  private let allowedDomain: String
  init(allowedDomain: String) { self.allowedDomain = allowedDomain }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    guard request.url?.scheme == "https", request.url?.host == allowedDomain else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
}
