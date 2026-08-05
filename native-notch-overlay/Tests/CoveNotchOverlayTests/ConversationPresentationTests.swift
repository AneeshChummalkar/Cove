import XCTest
@testable import CoveNotchOverlay

final class ConversationPresentationTests: XCTestCase {
  func testResponseFormatterRemovesChatMarkdown() {
    let response = """
      ### Recursion
      **Recursion** is when a `function` calls *itself*.
      [Learn more](https://example.com)
      """

    XCTAssertEqual(
      NotchResponseFormatter.displayText(from: response),
      "Recursion\nRecursion is when a function calls itself.\nLearn more"
    )
  }

  func testResponseFormatterKeepsAppropriateListsAsPlainTextBullets() {
    XCTAssertEqual(
      NotchResponseFormatter.displayText(from: "- First\n* Second"),
      "• First\n• Second"
    )
  }

  @MainActor
  func testGreetingQuestionAndJokeUseOneTransientSurface() async {
    let promptsAndResponses = [
      ("Hi", "Hi — how can I help?"),
      ("What is recursion?", "Recursion is when a function calls itself."),
      ("Tell me a joke", "Why did the Mac stay calm? It had good cache control.")
    ]

    for (prompt, response) in promptsAndResponses {
      var receivedPrompt: String?
      let viewModel = ConversationViewModel(
        request: { input in
          receivedPrompt = input
          return response
        },
        minimumThinkingDurationNanoseconds: 1_000_000,
        responseDisplayDuration: { _ in 100_000_000 }
      )

      viewModel.sendMessage(prompt)
      XCTAssertEqual(viewModel.state, .thinking)

      try? await Task.sleep(nanoseconds: 10_000_000)

      XCTAssertEqual(receivedPrompt, prompt)
      XCTAssertEqual(viewModel.state, .response(response))
    }
  }

  @MainActor
  func testConversationAutoCollapsesAfterReadableDelay() async {
    let viewModel = ConversationViewModel(
      request: { _ in "A short answer." },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 5_000_000 }
    )
    var didFinish = false
    viewModel.onPresentationFinished = {
      didFinish = true
    }

    viewModel.sendMessage("Explain this")
    try? await Task.sleep(nanoseconds: 30_000_000)

    XCTAssertEqual(viewModel.state, .idle)
    XCTAssertTrue(didFinish)
  }

  @MainActor
  func testConversationFailureUsesTransientFailureState() async {
    let viewModel = ConversationViewModel(
      request: { _ in throw OpenAIClientError.missingAPIKey },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 1_000_000 },
      failureDisplayDurationNanoseconds: 100_000_000
    )

    viewModel.sendMessage("Hi")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(
      viewModel.state,
      .failure("Add an AI API key in Settings to ask Cove questions.")
    )
  }

  @MainActor
  func testUnavailableProviderFailureIsShortAndActionable() async {
    let viewModel = ConversationViewModel(
      request: { _ in throw AIServiceError.notImplemented(provider: .local) },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 1_000_000 },
      failureDisplayDurationNanoseconds: 100_000_000
    )

    viewModel.sendMessage("Explain recursion")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(
      viewModel.state,
      .failure("Ollama isn’t available yet. Choose another provider in Settings.")
    )
  }
}
