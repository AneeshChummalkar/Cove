import XCTest
@testable import CoveNotchOverlay

final class LiveInformationFollowUpResolverTests: XCTestCase {
  private let resolver = LiveInformationFollowUpResolver()

  func testMarketCurrencyFollowUpPreservesInstrument() {
    let previous = LiveInformationRequest.market(.init(
      resolution: .instrument(.bitcoin),
      targetCurrency: .usd
    ))

    XCTAssertEqual(
      resolver.resolve("In INR?", previous: previous),
      .market(.init(resolution: .instrument(.bitcoin), targetCurrency: .inr))
    )
  }

  func testMarketInstrumentFollowUpUsesPriorMarketContext() {
    let previous = LiveInformationRequest.market(.init(
      resolution: .instrument(.bitcoin),
      targetCurrency: .inr
    ))

    XCTAssertEqual(
      resolver.resolve("What about Ethereum?", previous: previous),
      .market(.init(resolution: .instrument(.ethereum), targetCurrency: .usd))
    )
    XCTAssertEqual(
      resolver.resolve("And ETH?", previous: previous),
      .market(.init(resolution: .instrument(.ethereum), targetCurrency: .usd))
    )
  }

  func testCurrencyFollowUpPreservesBaseAmountAndDisplay() {
    let previous = LiveInformationRequest.currencyExchange(.init(
      base: .eur,
      quote: .usd,
      amount: 100,
      baseDisplay: .symbol
    ))

    XCTAssertEqual(
      resolver.resolve("To GBP?", previous: previous),
      .currencyExchange(.init(
        base: .eur,
        quote: .gbp,
        amount: 100,
        baseDisplay: .symbol
      ))
    )
  }

  func testUnrelatedOrAmbiguousFollowUpDoesNotOverInfer() {
    let previous = LiveInformationRequest.market(.init(
      resolution: .instrument(.bitcoin),
      targetCurrency: .usd
    ))

    XCTAssertNil(resolver.resolve("Tell me more", previous: previous))
    XCTAssertNil(resolver.resolve("In USD or INR?", previous: previous))
    XCTAssertNil(resolver.resolve("What about it?", previous: previous))
    XCTAssertNil(resolver.resolve("In INR?", previous: nil))
  }
}
