import Foundation

enum CurrencyDisplayPreference: Equatable, Sendable {
  case code
  case symbol
}

enum CurrencyNormalizationOutcome: Equatable {
  case exchange(CurrencyExchangeRequest)
  case clarification(String)
}

/// Converts user-facing currency codes, names, and symbols into validated ISO
/// codes before any provider access. It performs no exchange-rate arithmetic.
struct CurrencyNormalizer {
  private struct Mention {
    let range: Range<String.Index>
    let code: CurrencyCode
    let display: CurrencyDisplayPreference
    let token: String
  }

  func exchangeRequest(in input: String) -> CurrencyNormalizationOutcome? {
    let mentions = currencyMentions(in: input)
    guard mentions.count == 2 else { return nil }

    let between = String(input[mentions[0].range.upperBound..<mentions[1].range.lowerBound])
    guard between.range(
      of: #"\b(?:to|in|into)\b|→"#,
      options: [.regularExpression, .caseInsensitive]
    ) != nil else {
      return nil
    }

    let amount = firstNumber(in: input).flatMap { Decimal(string: $0) }
    if mentions[0].token == "¥", amount == nil {
      return .clarification("Does ¥ mean Japanese yen (JPY) or Chinese yuan (CNY)?")
    }

    return .exchange(CurrencyExchangeRequest(
      base: mentions[0].code,
      quote: mentions[1].code,
      amount: amount,
      baseDisplay: mentions[0].display
    ))
  }

  func codes(in input: String) -> [CurrencyCode] {
    currencyMentions(in: input).map(\.code)
  }

  private func currencyMentions(in input: String) -> [Mention] {
    let pattern = #"(?i)(?<![a-z])(?:us\s+dollars?|indian\s+rupees?|british\s+pounds?|japanese\s+yen|chinese\s+yuan|dollars?|rupees?|pounds?|euros?|yen|yuan|[a-z]{3})(?![a-z])|[$₹£€¥]"#
    guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }

    return expression.matches(
      in: input,
      range: NSRange(input.startIndex..., in: input)
    ).compactMap { match -> Mention? in
      guard let range = Range(match.range, in: input) else { return nil }
      let token = String(input[range])
      guard let normalized = normalizedCurrency(for: token) else { return nil }
      return Mention(
        range: range,
        code: normalized.code,
        display: normalized.display,
        token: token
      )
    }
  }

  private func normalizedCurrency(
    for token: String
  ) -> (code: CurrencyCode, display: CurrencyDisplayPreference)? {
    switch token.lowercased().replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) {
    case "$", "dollar", "dollars", "us dollar", "us dollars":
      return (.usd, .symbol)
    case "₹", "rupee", "rupees", "indian rupee", "indian rupees":
      return (.inr, .symbol)
    case "£", "pound", "pounds", "british pound", "british pounds":
      return (.gbp, .symbol)
    case "€", "euro", "euros":
      return (.eur, .symbol)
    case "¥", "yen", "japanese yen":
      return (.jpy, .symbol)
    case "yuan", "chinese yuan":
      return (.cny, .symbol)
    default:
      guard let code = CurrencyCode(rawValue: token) else { return nil }
      // Preserve the especially familiar "1 USD" form while presenting the
      // other common currencies with their compact native symbols.
      let display: CurrencyDisplayPreference = code == .usd || code.symbol == nil
        ? .code
        : .symbol
      return (code, display)
    }
  }

  private func firstNumber(in input: String) -> String? {
    guard let range = input.range(
      of: #"(?<![a-z])\d+(?:\.\d+)?"#,
      options: [.regularExpression, .caseInsensitive]
    ) else {
      return nil
    }
    return String(input[range])
  }
}
