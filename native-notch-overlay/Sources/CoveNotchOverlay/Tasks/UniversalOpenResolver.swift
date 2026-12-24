import AppKit
import Foundation

struct WebsiteResolver {
  struct Match {
    let name: String
    let url: URL
    let confidence: Double
  }

  private let mappings: [String: URL]

  init(mappings: [String: String] = WebsiteResolver.defaultMappings) {
    self.mappings = mappings.reduce(into: [:]) { result, entry in
      result[entry.key] = URL(string: "https://\(entry.value)")
    }
  }

  func resolve(_ query: String) -> Match? {
    if let url = mappings[query] {
      return Match(name: query, url: url, confidence: 1)
    }

    let scored = mappings.map {
      (name: $0.key, url: $0.value, distance: UniversalOpenResolver.editDistance(query, $0.key))
    }
    guard let distance = scored.map(\.distance).min(),
          distance <= max(1, query.count / 4) else {
      return nil
    }
    let best = scored.filter { $0.distance == distance }
    guard best.count == 1, let match = best.first else { return nil }

    let confidence = 1 - (Double(distance) / Double(max(query.count, match.name.count)))
    guard confidence >= 0.75 else { return nil }
    return Match(name: match.name, url: match.url, confidence: confidence)
  }

  static let defaultMappings = [
    "chatgpt": "chatgpt.com",
    "google": "google.com",
    "youtube": "youtube.com",
    "reddit": "reddit.com",
    "github": "github.com",
    "instagram": "instagram.com",
    "facebook": "facebook.com",
    "x": "x.com",
    "twitter": "x.com",
    "amazon": "amazon.com",
    "netflix": "netflix.com",
    "figma": "figma.com",
    "notion": "notion.so",
    "linkedin": "linkedin.com",
    "stackoverflow": "stackoverflow.com",
    "gmail": "mail.google.com"
  ]
}

struct UniversalOpenResolver {
  typealias Application = (name: String, url: URL)

  private static let aliases: [String: String] = [
    "chrome": "Google Chrome",
    "google chrome": "Google Chrome",
    "vscode": "Visual Studio Code",
    "vs code": "Visual Studio Code",
    "visual studio code": "Visual Studio Code",
    "calc": "Calculator",
    "terminal": "Terminal",
    "finder": "Finder"
  ]

  private let applications: [Application]
  private let homeDirectory: URL
  private let openURL: (URL) -> Bool
  private let websiteResolver: WebsiteResolver

  init(
    applications: [Application],
    homeDirectory: URL,
    openURL: @escaping (URL) -> Bool,
    websiteResolver: WebsiteResolver = WebsiteResolver()
  ) {
    self.applications = applications
    self.homeDirectory = homeDirectory
    self.openURL = openURL
    self.websiteResolver = websiteResolver
  }

  static func live() -> UniversalOpenResolver {
    UniversalOpenResolver(
      applications: installedApplications(),
      homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
      openURL: { NSWorkspace.shared.open($0) }
    )
  }

  /// Strict, side-effect-free preflight. Never uses fuzzy matching or search fallback.
  func isRegisteredTarget(_ rawQuery: String, applicationOnly: Bool = false) -> Bool {
    let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let key = Self.normalize(query)
    guard !key.isEmpty, query.rangeOfCharacter(from: .controlCharacters) == nil else { return false }
    if exactApplication(named: key) != nil { return true }
    if let alias = Self.aliases[key], exactApplication(named: Self.normalize(alias)) != nil { return true }
    guard !applicationOnly else { return key == "cove" }
    if key.hasPrefix("play ") || key.hasPrefix("search ") {
      return query.dropFirst(key.hasPrefix("play ") ? 5 : 7)
        .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
    }
    return WebsiteResolver.defaultMappings[key] != nil
      || resolveLocalItem(named: query) != nil
  }

  /// Opens a previously validated concrete folder, without name/fuzzy/app resolution.
  func openValidatedFolder(_ url: URL) -> TaskResult {
    guard url.isFileURL, ActionResultVerifier.isFolder(url) else {
      return .error("The verified folder is no longer available.")
    }
    return open(url, success: "macOS accepted the request to open \(url.lastPathComponent).")
  }

  func resolveAndOpen(_ rawQuery: String) -> TaskResult {
    let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedQuery = Self.normalize(query)
    guard !normalizedQuery.isEmpty else {
      return .error(Self.notFoundMessage)
    }

    if normalizedQuery.hasPrefix("play ") {
      return playMusic(String(query.dropFirst(5)))
    }

    if normalizedQuery.hasPrefix("search ") {
      return openSearch(String(query.dropFirst(7)))
    }

    if let application = exactApplication(named: normalizedQuery) {
      return open(application.url, success: "\(application.name) Opened")
    }

    if let aliasTarget = Self.aliases[normalizedQuery],
       let application = exactApplication(named: Self.normalize(aliasTarget)) {
      return open(application.url, success: "\(application.name) Opened")
    }

    switch fuzzyApplication(for: normalizedQuery) {
    case .match(let application):
      return open(application.url, success: "\(application.name) Opened")
    case .ambiguous(let names):
      return .error("Multiple matches found: \(names.joined(separator: ", ")).")
    case .none:
      break
    }

    if let item = existingItem(named: query, directory: false) {
      return open(item, success: "\(item.lastPathComponent) Opened")
    }

    if let folder = commonFolder(named: normalizedQuery) {
      return open(folder.url, success: "\(folder.name) Opened")
    }

    if let item = existingItem(named: query, directory: true) {
      return open(item, success: "\(item.lastPathComponent) Opened")
    }

    if let website = websiteResolver.resolve(normalizedQuery) {
      return open(website.url, success: "Opened in Default Browser")
    }

    if Self.looksLikeSearch(normalizedQuery),
       let searchURL = Self.searchURL(for: query) {
      return open(searchURL, success: "Opened in Default Browser")
    }

    return .error(Self.notFoundMessage)
  }

  func resolveLocalItem(named name: String, directory: Bool? = nil) -> URL? {
    if directory != false, let folder = commonFolder(named: Self.normalize(name)) {
      return folder.url
    }
    if let directory {
      return existingItem(named: name, directory: directory)
    }
    return existingItem(named: name, directory: false)
      ?? existingItem(named: name, directory: true)
  }

  var defaultFileOperationDirectory: URL {
    homeDirectory.appendingPathComponent("Desktop", isDirectory: true)
  }

  private func open(_ url: URL, success: String) -> TaskResult {
    openURL(url) ? .status(success) : .error(Self.notFoundMessage)
  }

  private func playMusic(_ rawSong: String) -> TaskResult {
    let song = rawSong.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !song.isEmpty else { return .error(Self.notFoundMessage) }

    if exactApplication(named: "spotify") != nil {
      var components = URLComponents()
      components.scheme = "spotify"
      components.host = "search"
      components.path = "/\(song)"
      guard let url = components.url else { return .error(Self.notFoundMessage) }
      return open(url, success: "Searching Spotify for \(song)")
    }

    guard let encodedSong = song.addingPercentEncoding(
      withAllowedCharacters: .urlPathAllowed
    ), let url = URL(string: "https://open.spotify.com/search/\(encodedSong)") else {
      return .error(Self.notFoundMessage)
    }
    return open(url, success: "Opened Spotify Web Search")
  }

  private func openSearch(_ rawSearch: String) -> TaskResult {
    let search = rawSearch.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !search.isEmpty, let url = Self.searchURL(for: search) else {
      return .error(Self.notFoundMessage)
    }
    return open(url, success: "Opened in Default Browser")
  }

  private func exactApplication(named normalizedName: String) -> Application? {
    applications.first { Self.normalize($0.name) == normalizedName }
  }

  private enum FuzzyResult {
    case match(Application)
    case ambiguous([String])
    case none
  }

  private func fuzzyApplication(for query: String) -> FuzzyResult {
    var candidates: [(key: String, application: Application)] = applications.map {
      (Self.normalize($0.name), $0)
    }

    for (alias, target) in Self.aliases {
      if let application = exactApplication(named: Self.normalize(target)) {
        candidates.append((alias, application))
      }
    }

    let scored = candidates.map {
      (distance: Self.editDistance(query, $0.key), application: $0.application)
    }
    guard let bestDistance = scored.map(\.distance).min(),
          bestDistance <= max(2, query.count / 3) else {
      return .none
    }

    let best = scored
      .filter { $0.distance == bestDistance }
      .map(\.application)
      .reduce(into: [String: Application]()) { matches, application in
        matches[application.url.standardizedFileURL.path] = application
      }
      .values
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

    if best.count == 1, let application = best.first {
      return .match(application)
    }
    return .ambiguous(best.map(\.name))
  }

  private func commonFolder(named query: String) -> (name: String, url: URL)? {
    let names = [
      "desktop", "documents", "downloads", "movies",
      "music", "pictures", "applications"
    ]
    guard let name = names.first(where: { $0 == query }) else { return nil }

    let displayName = name.localizedCapitalized
    let url = name == "applications"
      ? URL(fileURLWithPath: "/Applications", isDirectory: true)
      : homeDirectory.appendingPathComponent(displayName, isDirectory: true)
    return FileManager.default.fileExists(atPath: url.path) ? (displayName, url) : nil
  }

  private func existingItem(named query: String, directory: Bool) -> URL? {
    let trimmedQuery = query
      .replacingOccurrences(
        of: #"\s+folder$"#,
        with: "",
        options: [.regularExpression, .caseInsensitive]
      )
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedQuery.isEmpty else { return nil }

    let roots = ["Desktop", "Documents", "Downloads"].map {
      homeDirectory.appendingPathComponent($0, isDirectory: true)
    }

    for root in roots {
      guard let contents = try? FileManager.default.contentsOfDirectory(
        at: root,
        includingPropertiesForKeys: nil,
        options: [.skipsHiddenFiles]
      ) else {
        continue
      }
      if let match = contents.first(where: { url in
        guard url.lastPathComponent.compare(
          trimmedQuery,
          options: .caseInsensitive
        ) == .orderedSame else {
          return false
        }
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        return values?.isDirectory == directory
      }) {
        return match
      }
    }
    return nil
  }

  private static let notFoundMessage =
    "Could not find application, file, folder, or website."

  private static func normalize(_ value: String) -> String {
    value
      .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .split(whereSeparator: \.isWhitespace)
      .joined(separator: " ")
  }

  private static func looksLikeSearch(_ query: String) -> Bool {
    query.contains(" ") && !query.contains("/") && !query.contains(".")
  }

  private static func searchURL(for query: String) -> URL? {
    var components = URLComponents(string: "https://www.google.com/search")
    components?.queryItems = [URLQueryItem(name: "q", value: query)]
    return components?.url
  }

  private static func installedApplications() -> [Application] {
    let manager = FileManager.default
    let roots = [
      URL(fileURLWithPath: "/Applications", isDirectory: true),
      URL(fileURLWithPath: "/System/Applications", isDirectory: true),
      URL(fileURLWithPath: "/System/Library/CoreServices", isDirectory: true),
      manager.homeDirectoryForCurrentUser.appendingPathComponent(
        "Applications",
        isDirectory: true
      )
    ]
    var applicationsByPath: [String: Application] = [:]

    for root in roots {
      if let rootApplications = try? manager.contentsOfDirectory(
        at: root,
        includingPropertiesForKeys: [.localizedNameKey],
        options: [.skipsHiddenFiles]
      ) {
        for url in rootApplications where url.pathExtension.lowercased() == "app" {
          let name = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName)
            ?? url.deletingPathExtension().lastPathComponent
          applicationsByPath[url.standardizedFileURL.path] = (name, url)
        }
      }

      guard let enumerator = manager.enumerator(
        at: root,
        includingPropertiesForKeys: [.isApplicationKey, .isDirectoryKey],
        options: [.skipsHiddenFiles, .skipsPackageDescendants]
      ) else {
        continue
      }

      for case let url as URL in enumerator where url.pathExtension.lowercased() == "app" {
        let name = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName)
          ?? url.deletingPathExtension().lastPathComponent
        applicationsByPath[url.standardizedFileURL.path] = (name, url)
        enumerator.skipDescendants()
      }
    }

    if let safariURL = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Safari"
    ) {
      applicationsByPath[safariURL.standardizedFileURL.path] = ("Safari", safariURL)
    }

    return Array(applicationsByPath.values)
  }

  static func editDistance(_ lhs: String, _ rhs: String) -> Int {
    let left = Array(lhs)
    let right = Array(rhs)
    var previous = Array(0...right.count)

    for (leftIndex, leftCharacter) in left.enumerated() {
      var current = [leftIndex + 1]
      for (rightIndex, rightCharacter) in right.enumerated() {
        current.append(
          min(
            current[rightIndex] + 1,
            previous[rightIndex + 1] + 1,
            previous[rightIndex] + (leftCharacter == rightCharacter ? 0 : 1)
          )
        )
      }
      previous = current
    }
    return previous[right.count]
  }
}
