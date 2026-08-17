import AppKit
import Foundation

struct ApplicationQuitResolver {
  private static let aliases = [
    "chrome": "google chrome",
    "google chrome": "google chrome",
    "vscode": "visual studio code",
    "vs code": "visual studio code",
    "visual studio code": "visual studio code"
  ]

  private let runningApplications: () -> [NSRunningApplication]

  init(
    runningApplications: @escaping () -> [NSRunningApplication] = {
      NSWorkspace.shared.runningApplications
    }
  ) {
    self.runningApplications = runningApplications
  }

  func resolveAndQuit(_ rawName: String) -> TaskResult {
    let requestedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedName = normalize(requestedName)
    guard !normalizedName.isEmpty else {
      return .error("No application was specified.")
    }

    let targetName = Self.aliases[normalizedName] ?? normalizedName
    guard let application = runningApplications().first(where: { application in
      let names = [
        application.localizedName,
        application.bundleURL?.deletingPathExtension().lastPathComponent
      ].compactMap { $0 }.map(normalize)
      return names.contains(targetName)
    }) else {
      return .error("\(requestedName) isn't running.")
    }

    guard application.terminate() else {
      return .error("\(requestedName) couldn't be quit.")
    }

    return .status("\(application.localizedName ?? requestedName) Quit")
  }

  private func normalize(_ value: String) -> String {
    value
      .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
      .replacingOccurrences(
        of: #"\s+"#,
        with: " ",
        options: .regularExpression
      )
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
