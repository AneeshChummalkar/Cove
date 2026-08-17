import Foundation
import XCTest
@testable import CoveNotchOverlay

final class TimeInformationProviderTests: XCTestCase {
  private let router = IntentRouter()
  private let locale = Locale(identifier: "en_US_POSIX")

  func testTimePromptMatrixRoutesToTypedDeterministicRequests() {
    let cases: [(String, TimeResolution)] = [
      ("What time is it?", .local),
      ("What's the time?", .local),
      ("What’s the current time?", .local),
      ("Current time?", .local),
      ("What time is it in London?", .timeZone(
        label: "London", identifier: "Europe/London"
      )),
      ("What time is it in New York?", .timeZone(
        label: "New York", identifier: "America/New_York"
      )),
      ("What time is it in Tokyo?", .timeZone(
        label: "Tokyo", identifier: "Asia/Tokyo"
      )),
      ("What time is it in Japan?", .timeZone(
        label: "Japan", identifier: "Asia/Tokyo"
      )),
      ("What time is it in Hyderabad?", .timeZone(
        label: "Hyderabad", identifier: "Asia/Kolkata"
      )),
      ("What's the time in India?", .timeZone(
        label: "India", identifier: "Asia/Kolkata"
      )),
      ("What time is it in Delhi?", .timeZone(
        label: "Delhi", identifier: "Asia/Kolkata"
      )),
      ("What time is it in Los Angeles?", .timeZone(
        label: "Los Angeles", identifier: "America/Los_Angeles"
      )),
      ("What time is it in San Francisco?", .timeZone(
        label: "San Francisco", identifier: "America/Los_Angeles"
      )),
      ("What time is it in Chicago?", .timeZone(
        label: "Chicago", identifier: "America/Chicago"
      )),
      ("What time is it in Paris?", .timeZone(
        label: "Paris", identifier: "Europe/Paris"
      )),
      ("What time is it in Berlin?", .timeZone(
        label: "Berlin", identifier: "Europe/Berlin"
      )),
      ("What time is it in Sydney?", .timeZone(
        label: "Sydney", identifier: "Australia/Sydney"
      ))
    ]

    for (prompt, resolution) in cases {
      let request = LiveInformationRequest.time(.init(resolution: resolution))
      XCTAssertEqual(router.route(prompt), .task(.liveInformation(request)), prompt)
      XCTAssertEqual(router.classifyCapability(for: prompt), .liveInformation(request), prompt)
    }
  }

  func testActualTimeAndRelativeComparisonAreDistinctTypedIntents() {
    XCTAssertEqual(
      router.route("What time is it in Tokyo?"),
      .task(.liveInformation(.time(.init(resolution: .timeZone(
        label: "Tokyo", identifier: "Asia/Tokyo"
      )))))
    )
    XCTAssertEqual(
      router.route("How many hours ahead is Tokyo compared with New York?"),
      .task(.liveInformation(.time(.init(resolution: .comparison(
        firstLabel: "Tokyo",
        firstIdentifier: "Asia/Tokyo",
        secondLabel: "New York",
        secondIdentifier: "America/New_York"
      )))))
    )
  }

  func testUnknownWorldTimeNeverFallsThroughToModelKnowledge() {
    XCTAssertEqual(
      router.route("What time is it in Atlantis?"),
      .task(.liveInformation(.time(.init(resolution: .unresolved(label: "Atlantis")))))
    )
  }

  func testLocalTimeUsesInjectedSystemClockAndLocalTimeZone() {
    let instant = date("2026-01-15T12:00:00Z")
    let provider = makeProvider(at: instant, localIdentifier: "Asia/Kolkata")

    let result = provider.currentTime(for: .init(resolution: .local))

    XCTAssertEqual(result.responseText, "5:30 PM")
    XCTAssertEqual(result.sources, ["System clock"])
    XCTAssertEqual(result.timestamp, instant)
  }

  func testWorldTimeUsesIANAZonesAndHandlesWinterDST() {
    let instant = date("2026-01-15T12:00:00Z")
    let provider = makeProvider(at: instant)

    XCTAssertEqual(world(provider, instant, "London", "Europe/London"), "London: 12:00 PM")
    XCTAssertEqual(world(provider, instant, "New York", "America/New_York"), "New York: 7:00 AM")
    XCTAssertEqual(world(provider, instant, "Tokyo", "Asia/Tokyo"), "Tokyo: 9:00 PM")
    XCTAssertEqual(world(provider, instant, "Japan", "Asia/Tokyo"), "Japan: 9:00 PM")
    XCTAssertEqual(world(provider, instant, "Hyderabad", "Asia/Kolkata"), "Hyderabad: 5:30 PM")
    XCTAssertEqual(world(provider, instant, "Los Angeles", "America/Los_Angeles"), "Los Angeles: 4:00 AM")
    XCTAssertEqual(world(provider, instant, "Sydney", "Australia/Sydney"), "Sydney: 11:00 PM")
  }

  func testWorldTimeUsesIANAZonesAndHandlesSummerDST() {
    let instant = date("2026-07-15T12:00:00Z")
    let provider = makeProvider(at: instant)

    XCTAssertEqual(world(provider, instant, "London", "Europe/London"), "London: 1:00 PM")
    XCTAssertEqual(world(provider, instant, "New York", "America/New_York"), "New York: 8:00 AM")
  }

  func testRelativeComparisonUsesCurrentDSTOffsets() {
    let summer = makeProvider(at: date("2026-07-15T12:00:00Z"))
    let winter = makeProvider(at: date("2026-01-15T12:00:00Z"))
    let request = TimeInformationRequest(resolution: .comparison(
      firstLabel: "Tokyo",
      firstIdentifier: "Asia/Tokyo",
      secondLabel: "New York",
      secondIdentifier: "America/New_York"
    ))

    XCTAssertEqual(
      summer.currentTime(for: request).responseText,
      "Tokyo is 13 hours ahead of New York."
    )
    XCTAssertEqual(
      winter.currentTime(for: request).responseText,
      "Tokyo is 14 hours ahead of New York."
    )
  }

  func testWorldTimeIncludesDateOnlyAcrossCalendarBoundary() {
    let instant = date("2026-01-15T23:30:00Z")
    let provider = makeProvider(at: instant, localIdentifier: "America/Los_Angeles")

    XCTAssertEqual(
      world(provider, instant, "Tokyo", "Asia/Tokyo"),
      "Tokyo: 8:30 AM · Jan 16, 2026"
    )
    XCTAssertEqual(
      world(provider, instant, "New York", "America/New_York"),
      "New York: 6:30 PM"
    )
  }

  func testUnresolvedTimeZoneReturnsConciseOwnedResult() {
    let result = makeProvider(at: date("2026-01-15T12:00:00Z")).currentTime(
      for: .init(resolution: .unresolved(label: "Atlantis"))
    )

    XCTAssertEqual(result.responseText, "I can't resolve the time zone for Atlantis.")
    XCTAssertEqual(result.sources, [])
    XCTAssertNil(result.timestamp)
  }

  func testLiveLocalTimeUsesCurrentSystemClock() {
    let before = Date()
    let result = FoundationTimeInformationProvider().currentTime(
      for: .init(resolution: .local)
    )
    let after = Date()

    let timestamp = try? XCTUnwrap(result.timestamp)
    XCTAssertNotNil(timestamp)
    if let timestamp {
      XCTAssertGreaterThanOrEqual(timestamp, before)
      XCTAssertLessThanOrEqual(timestamp, after)
    }
    XCTAssertFalse(result.responseText.isEmpty)
    XCTAssertEqual(result.sources, ["System clock"])
  }

  func testLiveTokyoRequestReturnsCurrentClockInsteadOfRelativeCommentary() async throws {
    guard case .task(.liveInformation(let request)) = router.route(
      "What time is it in Tokyo?"
    ) else {
      return XCTFail("Expected deterministic Tokyo time request")
    }
    let before = Date()
    let result = try await DefaultLiveInformationProvider().fetch(request).get()
    let after = Date()

    XCTAssertNotNil(result.responseText.range(
      of: #"^Tokyo: [0-9]{1,2}:[0-9]{2}"#,
      options: .regularExpression
    ), result.responseText)
    XCTAssertFalse(result.responseText.localizedCaseInsensitiveContains("ahead"))
    XCTAssertFalse(result.responseText.contains("System clock"))
    let timestamp = try XCTUnwrap(result.timestamp)
    XCTAssertGreaterThanOrEqual(timestamp, before)
    XCTAssertLessThanOrEqual(timestamp, after)
    XCTAssertEqual(result.sources, ["System clock"])
  }

  private func makeProvider(
    at instant: Date,
    localIdentifier: String = "UTC"
  ) -> FoundationTimeInformationProvider {
    FoundationTimeInformationProvider(
      now: { instant },
      localTimeZone: { TimeZone(identifier: localIdentifier)! },
      locale: locale
    )
  }

  private func world(
    _ provider: FoundationTimeInformationProvider,
    _ instant: Date,
    _ label: String,
    _ identifier: String
  ) -> String {
    let result = provider.currentTime(for: .init(
      resolution: .timeZone(label: label, identifier: identifier)
    ))
    XCTAssertEqual(result.timestamp, instant)
    XCTAssertEqual(result.sources, ["System clock"])
    return result.responseText
  }

  private func date(_ value: String) -> Date {
    ISO8601DateFormatter().date(from: value)!
  }
}
