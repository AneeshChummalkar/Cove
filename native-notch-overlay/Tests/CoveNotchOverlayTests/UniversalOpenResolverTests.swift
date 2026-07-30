import Foundation
import XCTest
@testable import CoveNotchOverlay

final class UniversalOpenResolverTests: XCTestCase {
  private let home = URL(fileURLWithPath: "/Users/tester", isDirectory: true)

  func testExactApplicationMatchIsPreferred() {
    let safari = application("Safari")
    var openedURLs: [URL] = []
    let resolver = makeResolver(applications: [safari]) {
      openedURLs.append($0)
      return true
    }

    XCTAssertEqual(resolver.resolveAndOpen("safari"), .status("Safari Opened"))
    XCTAssertEqual(openedURLs, [safari.url])
  }

  func testAliasesResolveToInstalledApplications() {
    let chrome = application("Google Chrome")
    let vscode = application("Visual Studio Code")
    let resolver = makeResolver(applications: [chrome, vscode])

    XCTAssertEqual(resolver.resolveAndOpen("chrome"), .status("Google Chrome Opened"))
    XCTAssertEqual(
      resolver.resolveAndOpen("vs code"),
      .status("Visual Studio Code Opened")
    )
  }

  func testClearFuzzyMatchesAreCorrected() {
    let resolver = makeResolver(
      applications: [
        application("Safari"),
        application("Google Chrome"),
        application("Calculator"),
        application("Terminal"),
        application("Xcode")
      ]
    )

    XCTAssertEqual(resolver.resolveAndOpen("safri"), .status("Safari Opened"))
    XCTAssertEqual(resolver.resolveAndOpen("chorme"), .status("Google Chrome Opened"))
    XCTAssertEqual(resolver.resolveAndOpen("calcultor"), .status("Calculator Opened"))
    XCTAssertEqual(resolver.resolveAndOpen("termnal"), .status("Terminal Opened"))
    XCTAssertEqual(resolver.resolveAndOpen("xocde"), .status("Xcode Opened"))
  }

  func testEqualFuzzyMatchesReturnAmbiguousResult() {
    let resolver = makeResolver(
      applications: [application("Cat"), application("Car")]
    )

    XCTAssertEqual(
      resolver.resolveAndOpen("cap"),
      .error("Multiple matches found: Car, Cat.")
    )
  }

  func testKnownWebsiteOpensInDefaultBrowser() {
    var openedURL: URL?
    let resolver = makeResolver { url in
      openedURL = url
      return true
    }

    XCTAssertEqual(
      resolver.resolveAndOpen("youtube"),
      .status("Opened in Default Browser")
    )
    XCTAssertEqual(openedURL?.host, "youtube.com")
  }

  func testApplicationWinsOverWebsiteWithSameName() {
    let chatGPT = application("ChatGPT")
    var openedURL: URL?
    let resolver = makeResolver(applications: [chatGPT]) {
      openedURL = $0
      return true
    }

    XCTAssertEqual(resolver.resolveAndOpen("chatgpt"), .status("ChatGPT Opened"))
    XCTAssertEqual(openedURL, chatGPT.url)
  }

  func testExpandedWebsitesAndWebsiteTypos() {
    let expectations: [(String, String)] = [
      ("instagram", "instagram.com"),
      ("amazon", "amazon.com"),
      ("netflix", "netflix.com"),
      ("figma", "figma.com"),
      ("notion", "notion.so"),
      ("instgram", "instagram.com"),
      ("yotube", "youtube.com"),
      ("githb", "github.com"),
      ("chatgptt", "chatgpt.com")
    ]

    for (query, expectedHost) in expectations {
      var openedURL: URL?
      let resolver = makeResolver {
        openedURL = $0
        return true
      }
      XCTAssertEqual(
        resolver.resolveAndOpen(query),
        .status("Opened in Default Browser"),
        query
      )
      XCTAssertEqual(openedURL?.host, expectedHost, query)
    }
  }

  func testPlayUsesSpotifyDeepLinkWhenApplicationIsInstalled() {
    var openedURL: URL?
    let resolver = makeResolver(applications: [application("Spotify")]) {
      openedURL = $0
      return true
    }

    XCTAssertEqual(
      resolver.resolveAndOpen("play blinding lights"),
      .status("Searching Spotify for blinding lights")
    )
    XCTAssertEqual(openedURL?.scheme, "spotify")
    XCTAssertEqual(openedURL?.host, "search")
    XCTAssertEqual(openedURL?.path, "/blinding lights")
  }

  func testPlayUsesSpotifyWebSearchWhenApplicationIsMissing() {
    var openedURL: URL?
    let resolver = makeResolver {
      openedURL = $0
      return true
    }

    XCTAssertEqual(
      resolver.resolveAndOpen("play starboy"),
      .status("Opened Spotify Web Search")
    )
    XCTAssertEqual(openedURL?.host, "open.spotify.com")
    XCTAssertEqual(openedURL?.path, "/search/starboy")
  }

  func testExplicitSearchAlwaysUsesBrowserSearch() {
    var openedURL: URL?
    let resolver = makeResolver(applications: [application("Robotics")]) {
      openedURL = $0
      return true
    }

    XCTAssertEqual(
      resolver.resolveAndOpen("search robotics"),
      .status("Opened in Default Browser")
    )
    XCTAssertEqual(
      URLComponents(url: openedURL!, resolvingAgainstBaseURL: false)?
        .queryItems?.first?.value,
      "robotics"
    )
  }

  func testCommonFolderAndShallowFileAndFolderMatches() throws {
    let temporaryHome = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let desktop = temporaryHome.appendingPathComponent("Desktop", isDirectory: true)
    let documents = temporaryHome.appendingPathComponent("Documents", isDirectory: true)
    let downloads = temporaryHome.appendingPathComponent("Downloads", isDirectory: true)
    let report = downloads.appendingPathComponent("report.pdf")
    let robotics = documents.appendingPathComponent("Robotics", isDirectory: true)

    try FileManager.default.createDirectory(
      at: desktop,
      withIntermediateDirectories: true
    )
    try FileManager.default.createDirectory(
      at: robotics,
      withIntermediateDirectories: true
    )
    try FileManager.default.createDirectory(
      at: downloads,
      withIntermediateDirectories: true
    )
    XCTAssertTrue(FileManager.default.createFile(atPath: report.path, contents: Data()))
    defer { try? FileManager.default.removeItem(at: temporaryHome) }

    var openedURLs: [URL] = []
    let resolver = UniversalOpenResolver(
      applications: [],
      homeDirectory: temporaryHome,
      openURL: {
        openedURLs.append($0)
        return true
      }
    )

    XCTAssertEqual(resolver.resolveAndOpen("desktop"), .status("Desktop Opened"))
    XCTAssertEqual(resolver.resolveAndOpen("report.pdf"), .status("report.pdf Opened"))
    XCTAssertEqual(
      resolver.resolveAndOpen("robotics folder"),
      .status("Robotics Opened")
    )
    XCTAssertEqual(
      openedURLs.map { $0.resolvingSymlinksInPath().path },
      [desktop, report, robotics].map { $0.resolvingSymlinksInPath().path }
    )
  }

  func testSearchFallbackUsesEncodedQuery() {
    var openedURL: URL?
    let resolver = makeResolver { url in
      openedURL = url
      return true
    }

    XCTAssertEqual(
      resolver.resolveAndOpen("rust programming"),
      .status("Opened in Default Browser")
    )
    XCTAssertEqual(
      URLComponents(url: openedURL!, resolvingAgainstBaseURL: false)?
        .queryItems?.first(where: { $0.name == "q" })?.value,
      "rust programming"
    )
  }

  func testUnresolvedSingleTokenReturnsCleanFailure() {
    let resolver = makeResolver()

    XCTAssertEqual(
      resolver.resolveAndOpen("abcdef123"),
      .error("Could not find application, file, folder, or website.")
    )
  }

  func testOpenFailureReturnsCleanFailure() {
    let resolver = makeResolver(applications: [application("Safari")]) { _ in false }

    XCTAssertEqual(
      resolver.resolveAndOpen("safari"),
      .error("Could not find application, file, folder, or website.")
    )
  }

  private func application(_ name: String) -> UniversalOpenResolver.Application {
    (
      name: name,
      url: URL(fileURLWithPath: "/Applications/\(name).app", isDirectory: true)
    )
  }

  private func makeResolver(
    applications: [UniversalOpenResolver.Application] = [],
    openURL: @escaping (URL) -> Bool = { _ in true }
  ) -> UniversalOpenResolver {
    UniversalOpenResolver(
      applications: applications,
      homeDirectory: home,
      openURL: openURL
    )
  }
}
