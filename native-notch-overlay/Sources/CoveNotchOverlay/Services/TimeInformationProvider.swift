import Foundation

enum TimeResolution: Equatable, Sendable {
  case local
  case timeZone(label: String, identifier: String)
  case comparison(
    firstLabel: String,
    firstIdentifier: String,
    secondLabel: String,
    secondIdentifier: String
  )
  case unresolved(label: String)
}

struct TimeInformationRequest: Equatable, Sendable {
  let resolution: TimeResolution
}

struct TimeRequestClassifier {
  private struct NamedZone {
    let label: String
    let identifier: String
  }

  private let namedZones: [String: NamedZone] = [
    "london": .init(label: "London", identifier: "Europe/London"),
    "new york": .init(label: "New York", identifier: "America/New_York"),
    "new york city": .init(label: "New York", identifier: "America/New_York"),
    "nyc": .init(label: "New York", identifier: "America/New_York"),
    "tokyo": .init(label: "Tokyo", identifier: "Asia/Tokyo"),
    "japan": .init(label: "Japan", identifier: "Asia/Tokyo"),
    "hyderabad": .init(label: "Hyderabad", identifier: "Asia/Kolkata"),
    "india": .init(label: "India", identifier: "Asia/Kolkata"),
    "kolkata": .init(label: "Kolkata", identifier: "Asia/Kolkata"),
    "new delhi": .init(label: "New Delhi", identifier: "Asia/Kolkata"),
    "delhi": .init(label: "Delhi", identifier: "Asia/Kolkata"),
    "paris": .init(label: "Paris", identifier: "Europe/Paris"),
    "berlin": .init(label: "Berlin", identifier: "Europe/Berlin"),
    "los angeles": .init(label: "Los Angeles", identifier: "America/Los_Angeles"),
    "san francisco": .init(label: "San Francisco", identifier: "America/Los_Angeles"),
    "chicago": .init(label: "Chicago", identifier: "America/Chicago"),
    "sydney": .init(label: "Sydney", identifier: "Australia/Sydney"),
    "utc": .init(label: "UTC", identifier: "UTC")
  ]

  func classify(_ input: String) -> TimeInformationRequest? {
    let normalized = input
      .lowercased()
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))

    if let comparison = comparisonRequest(in: normalized) {
      return comparison
    }

    guard normalized.range(
      of: #"^(?:what time is it|what(?:['’]s| is) the (?:current )?time|current time|time now|tell me the (?:current )?time)(?:\s+right now)?(?:\s+in\s+.+)?$"#,
      options: .regularExpression
    ) != nil else {
      return nil
    }

    guard let locationRange = normalized.range(
      of: #"\s+in\s+(.+)$"#,
      options: .regularExpression
    ) else {
      return TimeInformationRequest(resolution: .local)
    }

    let location = normalized[locationRange]
      .replacingOccurrences(of: #"^\s+in\s+"#, with: "", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    if ["here", "my time zone", "my timezone", "local time"].contains(location) {
      return TimeInformationRequest(resolution: .local)
    }
    if let zone = namedZones[location] {
      return TimeInformationRequest(resolution: .timeZone(
        label: zone.label,
        identifier: zone.identifier
      ))
    }
    if let timeZone = TimeZone(identifier: location) {
      return TimeInformationRequest(resolution: .timeZone(
        label: location,
        identifier: timeZone.identifier
      ))
    }
    return TimeInformationRequest(resolution: .unresolved(
      label: location.split(separator: " ").map { $0.capitalized }.joined(separator: " ")
    ))
  }

  private func comparisonRequest(in input: String) -> TimeInformationRequest? {
    let pattern = #"^how many hours (?:ahead|behind) is (.+) compared (?:with|to) (.+)$"#
    guard let expression = try? NSRegularExpression(pattern: pattern),
          let match = expression.firstMatch(
            in: input,
            range: NSRange(input.startIndex..., in: input)
          ),
          let firstRange = Range(match.range(at: 1), in: input),
          let secondRange = Range(match.range(at: 2), in: input) else {
      return nil
    }
    let firstInput = String(input[firstRange])
    let secondInput = String(input[secondRange])
    guard let first = namedZones[firstInput] else {
      return TimeInformationRequest(resolution: .unresolved(label: firstInput.capitalized))
    }
    guard let second = namedZones[secondInput] else {
      return TimeInformationRequest(resolution: .unresolved(label: secondInput.capitalized))
    }
    return TimeInformationRequest(resolution: .comparison(
      firstLabel: first.label,
      firstIdentifier: first.identifier,
      secondLabel: second.label,
      secondIdentifier: second.identifier
    ))
  }
}

protocol TimeInformationProviding {
  func currentTime(for request: TimeInformationRequest) -> LiveInformationResult
}

struct FoundationTimeInformationProvider: TimeInformationProviding {
  private let now: () -> Date
  private let localTimeZone: () -> TimeZone
  private let locale: Locale

  init(
    now: @escaping () -> Date = Date.init,
    localTimeZone: @escaping () -> TimeZone = { .autoupdatingCurrent },
    locale: Locale = .autoupdatingCurrent
  ) {
    self.now = now
    self.localTimeZone = localTimeZone
    self.locale = locale
  }

  func currentTime(for request: TimeInformationRequest) -> LiveInformationResult {
    let instant = now()
    switch request.resolution {
    case .local:
      return result(text: formattedTime(instant, in: localTimeZone()), timestamp: instant)
    case .timeZone(let label, let identifier):
      guard let zone = TimeZone(identifier: identifier) else {
        return unresolvedResult(label: label)
      }
      var text = "\(label): \(formattedTime(instant, in: zone))"
      if calendarDate(for: instant, in: zone) != calendarDate(for: instant, in: localTimeZone()) {
        text += " · \(formattedDate(instant, in: zone))"
      }
      return result(text: text, timestamp: instant)
    case .comparison(
      let firstLabel,
      let firstIdentifier,
      let secondLabel,
      let secondIdentifier
    ):
      guard let firstZone = TimeZone(identifier: firstIdentifier) else {
        return unresolvedResult(label: firstLabel)
      }
      guard let secondZone = TimeZone(identifier: secondIdentifier) else {
        return unresolvedResult(label: secondLabel)
      }
      let difference = firstZone.secondsFromGMT(for: instant)
        - secondZone.secondsFromGMT(for: instant)
      return result(
        text: comparisonText(
          firstLabel: firstLabel,
          secondLabel: secondLabel,
          differenceInSeconds: difference
        ),
        timestamp: instant
      )
    case .unresolved(let label):
      return unresolvedResult(label: label)
    }
  }

  private func result(text: String, timestamp: Date) -> LiveInformationResult {
    LiveInformationResult(responseText: text, sources: ["System clock"], timestamp: timestamp)
  }

  private func unresolvedResult(label: String) -> LiveInformationResult {
    LiveInformationResult(
      responseText: "I can't resolve the time zone for \(label).",
      sources: [],
      timestamp: nil
    )
  }

  private func formattedTime(_ date: Date, in timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    return normalizedSpacing(formatter.string(from: date))
  }

  private func formattedDate(_ date: Date, in timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.setLocalizedDateFormatFromTemplate("MMM d, y")
    return normalizedSpacing(formatter.string(from: date))
  }

  private func calendarDate(for date: Date, in timeZone: TimeZone) -> DateComponents {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar.dateComponents([.year, .month, .day], from: date)
  }

  private func normalizedSpacing(_ text: String) -> String {
    text
      .replacingOccurrences(of: "\u{00a0}", with: " ")
      .replacingOccurrences(of: "\u{202f}", with: " ")
  }

  private func comparisonText(
    firstLabel: String,
    secondLabel: String,
    differenceInSeconds: Int
  ) -> String {
    guard differenceInSeconds != 0 else {
      return "\(firstLabel) and \(secondLabel) have the same current time."
    }
    let magnitude = abs(differenceInSeconds)
    let wholeHours = magnitude / 3_600
    let remainingMinutes = magnitude % 3_600 / 60
    let duration: String
    if remainingMinutes == 0 {
      duration = "\(wholeHours) hour\(wholeHours == 1 ? "" : "s")"
    } else {
      duration = "\(wholeHours) hours \(remainingMinutes) minutes"
    }
    let relationship = differenceInSeconds > 0 ? "ahead of" : "behind"
    return "\(firstLabel) is \(duration) \(relationship) \(secondLabel)."
  }
}
