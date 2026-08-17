import Foundation

struct LiveInformationFollowUpResolver {
  private let currencyNormalizer = CurrencyNormalizer()

  func resolve(
    _ input: String,
    previous: LiveInformationRequest?
  ) -> LiveInformationRequest? {
    guard let previous else { return nil }
    let normalized = input
      .lowercased()
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))

    if let targetCurrency = conciseTargetCurrency(in: input) {
      switch previous {
      case .market(let request):
        return .market(.init(
          resolution: request.resolution,
          targetCurrency: targetCurrency
        ))
      case .currencyExchange(let request):
        return .currencyExchange(.init(
          base: request.base,
          quote: targetCurrency,
          amount: request.amount,
          baseDisplay: request.baseDisplay
        ))
      default:
        break
      }
    }

    guard case .market = previous,
          normalized.hasPrefix("what about ") || normalized.hasPrefix("and ") else {
      return nil
    }

    let candidates: [(String, MarketInstrument)] = [
      ("bitcoin", .bitcoin), ("btc", .bitcoin),
      ("ethereum", .ethereum), ("ether", .ethereum), ("eth", .ethereum),
      ("gold", .gold), ("silver", .silver),
      ("platinum", .platinum), ("palladium", .palladium)
    ]
    guard let instrument = candidates.first(where: { normalized.contains($0.0) })?.1 else {
      return nil
    }
    return .market(.init(resolution: .instrument(instrument), targetCurrency: .usd))
  }

  private func conciseTargetCurrency(in input: String) -> CurrencyCode? {
    let normalized = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard normalized.range(
      of: #"^(?:in|to)\s+[^?]+\??$"#,
      options: [.regularExpression, .caseInsensitive]
    ) != nil else {
      return nil
    }
    let codes = currencyNormalizer.codes(in: normalized)
    return codes.count == 1 ? codes[0] : nil
  }
}
