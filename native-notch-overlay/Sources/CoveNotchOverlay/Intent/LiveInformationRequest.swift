import Foundation

enum MarketAssetClass: String, Equatable, Sendable {
  case cryptocurrency, preciousMetal, equity, etf, index, commodity
}

enum MarketInstrument: String, CaseIterable, Equatable, Sendable {
  case bitcoin = "BTC"
  case ethereum = "ETH"
  case gold = "XAU"
  case silver = "XAG"
  case platinum = "XPT"
  case palladium = "XPD"
  case apple = "AAPL"
  case tesla = "TSLA"
  case sp500ETF = "SPY"
  case nasdaq100ETF = "QQQ"
  case sp500 = "SPX"
  case dowJones = "DJI"
  case nasdaqComposite = "IXIC"
  case wtiCrudeOil = "WTI"

  var displayName: String {
    switch self {
    case .bitcoin: return "BTC"
    case .ethereum: return "ETH"
    case .gold: return "Gold"
    case .silver: return "Silver"
    case .platinum: return "Platinum"
    case .palladium: return "Palladium"
    case .apple: return "Apple"
    case .tesla: return "Tesla"
    case .sp500ETF: return "SPY"
    case .nasdaq100ETF: return "QQQ"
    case .sp500: return "S&P 500"
    case .dowJones: return "Dow Jones"
    case .nasdaqComposite: return "Nasdaq Composite"
    case .wtiCrudeOil: return "WTI crude oil"
    }
  }

  var assetClass: MarketAssetClass {
    switch self {
    case .bitcoin, .ethereum: return .cryptocurrency
    case .gold, .silver, .platinum, .palladium: return .preciousMetal
    case .apple, .tesla: return .equity
    case .sp500ETF, .nasdaq100ETF: return .etf
    case .sp500, .dowJones, .nasdaqComposite: return .index
    case .wtiCrudeOil: return .commodity
    }
  }

  var nativeCurrency: CurrencyCode { .usd }

  var unitDescription: String? {
    switch self {
    case .gold, .silver, .platinum, .palladium: return "troy oz"
    case .wtiCrudeOil: return "barrel"
    default: return nil
    }
  }
}

struct CurrencyCode: RawRepresentable, Hashable, Sendable {
  let rawValue: String

  init?(rawValue: String) {
    let normalized = rawValue.uppercased()
    guard Self.supportedCodes.contains(normalized) else { return nil }
    self.rawValue = normalized
  }

  static let usd = CurrencyCode(rawValue: "USD")!
  static let inr = CurrencyCode(rawValue: "INR")!
  static let gbp = CurrencyCode(rawValue: "GBP")!
  static let eur = CurrencyCode(rawValue: "EUR")!
  static let jpy = CurrencyCode(rawValue: "JPY")!
  static let cny = CurrencyCode(rawValue: "CNY")!

  var symbol: String? {
    switch rawValue {
    case "USD": return "$"
    case "INR": return "₹"
    case "GBP": return "£"
    case "EUR": return "€"
    case "JPY": return "¥"
    default: return nil
    }
  }

  private static let supportedCodes: Set<String> = Set(
    "AED AFN ALL AMD ANG AOA ARS AUD AWG AZN BAM BBD BDT BGN BHD BIF BMD BND BOB BRL BSD BTN BWP BYN BZD CAD CDF CHF CLP CNY COP CRC CUP CVE CZK DJF DKK DOP DZD EGP ERN ETB EUR FJD FKP FOK GBP GEL GGP GHS GIP GMD GNF GTQ GYD HKD HNL HRK HTG HUF IDR ILS IMP INR IQD IRR ISK JEP JMD JOD JPY KES KGS KHR KID KMF KRW KWD KYD KZT LAK LBP LKR LRD LSL LYD MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MYR MZN NAD NGN NIO NOK NPR NZD OMR PAB PEN PGK PHP PKR PLN PYG QAR RON RSD RUB RWF SAR SBD SCR SDG SEK SGD SHP SLE SLL SOS SRD SSP STN SYP SZL THB TJS TMT TND TOP TRY TTD TVD TWD TZS UAH UGX USD UYU UZS VES VND VUV WST XAF XCD XCG XOF XPF YER ZAR ZMW ZWL"
      .split(separator: " ").map(String.init)
  )
}

enum MarketResolution: Equatable, Sendable {
  case instrument(MarketInstrument)
  case ambiguousApple
  case unsupported
}

struct MarketDataRequest: Equatable, Sendable {
  let resolution: MarketResolution
  let targetCurrency: CurrencyCode
}

struct CurrencyExchangeRequest: Equatable, Sendable {
  let base: CurrencyCode
  let quote: CurrencyCode
  let amount: Decimal?
}

enum WeatherMetric: String, Equatable, Sendable { case summary, precipitation, temperature, wind }

enum WeatherPeriod: Equatable, Sendable {
  case current
  case today
  case tomorrow
  case weekend
  case hour(dayOffset: Int, hour: Int)
}

struct WeatherRequest: Equatable, Sendable {
  let location: String?
  let period: WeatherPeriod
  let metric: WeatherMetric
}

enum LiveInformationRequest: Equatable, Sendable {
  case market(MarketDataRequest)
  case currencyExchange(CurrencyExchangeRequest)
  case weather(WeatherRequest)
  case sportsScore
  case news
  case timeSensitive

  var logDescription: String {
    switch self {
    case .market(let request):
      guard case .instrument(let instrument) = request.resolution else {
        return "market(unresolved)"
      }
      return "market(\(instrument.rawValue),\(request.targetCurrency.rawValue))"
    case .currencyExchange(let request):
      return "currencyExchange(\(request.base.rawValue),\(request.quote.rawValue))"
    case .weather(let request):
      return "weather(locationProvided:\(request.location != nil),\(request.metric.rawValue))"
    case .sportsScore: return "sportsScore"
    case .news: return "news"
    case .timeSensitive: return "timeSensitive"
    }
  }
}

struct LiveInformationClassifier {
  func classify(_ input: String) -> LiveInformationRequest? {
    let normalized = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !normalized.isEmpty else { return nil }

    if let exchange = currencyExchangeRequest(in: normalized) { return .currencyExchange(exchange) }
    if let weather = weatherRequest(in: normalized) { return .weather(weather) }
    if let market = marketRequest(in: normalized) { return .market(market) }

    let currentCue = containsAny(
      ["current", "currently", "right now", "live", "latest", "today", "at the moment"],
      in: normalized
    )
    if containsAny(["news", "headlines", "breaking"], in: normalized), currentCue {
      return .news
    }
    if containsAny(["score", "scores", "scorecard"], in: normalized),
       currentCue || containsAny(
        ["cricket", "football", "soccer", "baseball", "basketball", "hockey"], in: normalized
       ) {
      return .sportsScore
    }
    if currentCue, looksLikeInformationRequest(normalized) { return .timeSensitive }
    return nil
  }

  private func marketRequest(in input: String) -> MarketDataRequest? {
    let priceCue = containsAny(
      ["price", "worth", "trading at", "value", "how much", "quote"], in: input
    ) || input.range(of: #"\b(what(?:'s| is)?|where is)\b.*\bat\b"#, options: .regularExpression) != nil
      || input.range(
      of: #"\b(at|in)\s+(usd|inr|gbp|eur|jpy|rupees?|pounds?|euros?|yen|dollars?)\b"#,
      options: .regularExpression
    ) != nil
    guard priceCue else { return nil }

    let target = currencies(in: input).last ?? .usd
    if containsAny(["apple price", "price of apple"], in: input),
       !containsAny(["stock", "share", "aapl"], in: input) {
      return MarketDataRequest(resolution: .ambiguousApple, targetCurrency: target)
    }
    if let instrument = instrument(in: input) {
      return MarketDataRequest(resolution: .instrument(instrument), targetCurrency: target)
    }
    if containsAny(
      ["stock", "share", "crypto", "coin", "index", "etf", "commodity", "dogecoin", "solana"],
      in: input
    ) {
      return MarketDataRequest(resolution: .unsupported, targetCurrency: target)
    }
    return nil
  }

  private func instrument(in input: String) -> MarketInstrument? {
    let candidates: [([String], MarketInstrument)] = [
      (["bitcoin", "btc"], .bitcoin), (["ethereum", "ether", "eth"], .ethereum),
      (["gold", "xau"], .gold), (["silver", "xag"], .silver),
      (["platinum", "xpt"], .platinum), (["palladium", "xpd"], .palladium),
      (["apple stock", "apple shares", "aapl"], .apple),
      (["tesla stock", "tesla shares", "tsla"], .tesla),
      (["s&p 500 etf", "sp500 etf", "spy etf", "spy"], .sp500ETF),
      (["nasdaq 100 etf", "qqq etf", "qqq"], .nasdaq100ETF),
      (["s&p 500", "sp500", "spx"], .sp500),
      (["dow jones", "dow 30", "dji"], .dowJones),
      (["nasdaq composite", "ixic"], .nasdaqComposite),
      (["wti", "crude oil", "oil price"], .wtiCrudeOil)
    ]
    return candidates.first(where: { containsAny($0.0, in: input) })?.1
  }

  private func currencyExchangeRequest(in input: String) -> CurrencyExchangeRequest? {
    guard input.range(of: #"\b(to|in|into)\b"#, options: .regularExpression) != nil else {
      return nil
    }
    let found = currencies(in: input)
    guard found.count == 2 else { return nil }
    let amount = firstNumber(in: input).flatMap { Decimal(string: $0) }
    return CurrencyExchangeRequest(base: found[0], quote: found[1], amount: amount)
  }

  private func currencies(in input: String) -> [CurrencyCode] {
    var matches: [(Range<String.Index>, CurrencyCode)] = []
    let aliases: [(String, CurrencyCode)] = [
      (#"\bus\s+dollars?\b|\busd\b|\bdollars?\b"#, .usd),
      (#"\bindian\s+rupees?\b|\binr\b|\brupees?\b|₹"#, .inr),
      (#"\bbritish\s+pounds?\b|\bgbp\b|\bpounds?\b|£"#, .gbp),
      (#"\beuros?\b|\beur\b|€"#, .eur),
      (#"\bjapanese\s+yen\b|\bjpy\b|\byen\b"#, .jpy)
    ]
    for (pattern, currency) in aliases {
      if let range = input.range(of: pattern, options: .regularExpression) {
        matches.append((range, currency))
      }
    }
    var searchRange = input.startIndex..<input.endIndex
    while let range = input.range(
      of: #"\b[a-z]{3}\b"#, options: .regularExpression, range: searchRange
    ) {
      if let code = CurrencyCode(rawValue: String(input[range])) { matches.append((range, code)) }
      searchRange = range.upperBound..<input.endIndex
    }
    return matches.sorted { $0.0.lowerBound < $1.0.lowerBound }.reduce(into: []) { result, item in
      if result.last != item.1 { result.append(item.1) }
    }
  }

  private func weatherRequest(in input: String) -> WeatherRequest? {
    guard containsAny(
      ["weather", "forecast", "temperature", "how hot", "how cold", "rain", "umbrella", "wind"],
      in: input
    ) else { return nil }

    let metric: WeatherMetric
    if containsAny(["rain", "umbrella", "precipitation"], in: input) { metric = .precipitation }
    else if containsAny(["temperature", "how hot", "how cold"], in: input) { metric = .temperature }
    else if containsAny(["wind", "windy"], in: input) { metric = .wind }
    else { metric = .summary }

    let dayOffset = input.contains("tomorrow") ? 1 : 0
    let period: WeatherPeriod
    if input.contains("weekend") { period = .weekend }
    else if let hour = requestedHour(in: input) { period = .hour(dayOffset: dayOffset, hour: hour) }
    else if dayOffset == 1 { period = .tomorrow }
    else if input.contains("today") { period = .today }
    else { period = .current }

    return WeatherRequest(location: explicitLocation(in: input), period: period, metric: metric)
  }

  private func explicitLocation(in input: String) -> String? {
    guard let match = input.range(
      of: #"\b(?:weather|forecast|temperature|rain|wind|umbrella|hot|cold)[^?]*?\bin\s+([a-z][a-z0-9 .,'-]{1,70})"#,
      options: .regularExpression
    ) else { return nil }
    let fragment = String(input[match])
    guard let inRange = fragment.range(of: #"\bin\s+"#, options: .regularExpression) else {
      return nil
    }
    var location = String(fragment[inRange.upperBound...])
    location = location.replacingOccurrences(
      of: #"\s+(today|tomorrow|this weekend|at\s+\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\b.*$"#,
      with: "", options: .regularExpression
    )
    location = location.trimmingCharacters(in: CharacterSet(charactersIn: " .,'?"))
    if ["here", "my location", "near me"].contains(location) { return nil }
    guard location.count >= 2 else { return nil }
    return location.split(separator: " ").map { $0.capitalized }.joined(separator: " ")
  }

  private func requestedHour(in input: String) -> Int? {
    guard let range = input.range(
      of: #"\bat\s+([0-9]{1,2})(?::[0-9]{2})?\s*(am|pm)?\b"#,
      options: .regularExpression
    ) else { return nil }
    let text = String(input[range])
    guard let numberRange = text.range(of: #"[0-9]{1,2}"#, options: .regularExpression),
          var hour = Int(text[numberRange]), hour <= 23 else { return nil }
    if text.contains("pm"), hour < 12 { hour += 12 }
    if text.contains("am"), hour == 12 { hour = 0 }
    return hour
  }

  private func firstNumber(in input: String) -> String? {
    guard let range = input.range(of: #"(?<![a-z])\d+(?:\.\d+)?"#, options: .regularExpression)
    else { return nil }
    return String(input[range])
  }

  private func containsAny(_ terms: [String], in input: String) -> Bool {
    terms.contains { term in
      input.range(
        of: "(?<![a-z0-9])\(NSRegularExpression.escapedPattern(for: term))(?![a-z0-9])",
        options: .regularExpression
      ) != nil
    }
  }

  private func looksLikeInformationRequest(_ input: String) -> Bool {
    ["what ", "what's ", "who ", "where ", "when ", "how ", "is ", "are ", "tell me "]
      .contains(where: input.hasPrefix)
  }
}
