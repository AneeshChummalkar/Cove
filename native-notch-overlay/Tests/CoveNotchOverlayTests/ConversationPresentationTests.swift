import XCTest
@testable import CoveNotchOverlay

final class ConversationPresentationTests: XCTestCase {
  func testShortResponseIsPresentedWithoutContinuation() {
    let presentation = NotchResponseLimiter.presentation(
      for: "The speed of light is 299,792,458 metres per second.",
      width: 394
    )

    XCTAssertEqual(
      presentation,
      NotchResponsePresentation(
        text: "The speed of light is 299,792,458 metres per second.",
        showsContinuation: false
      )
    )
  }

  func testLongResponseEndsAtAWordBoundaryWithContinuation() {
    let response = """
      A black hole is a region of spacetime where gravity is so strong that nothing, \
      including light, can escape once it crosses the event horizon. Most black holes \
      form when massive stars collapse, while supermassive black holes sit at the centers \
      of galaxies and can contain millions or billions of times the Sun’s mass.
      """
    let presentation = NotchResponseLimiter.presentation(for: response, width: 394)

    XCTAssertTrue(presentation.showsContinuation)
    XCTAssertTrue(presentation.displayText.hasSuffix(" More…"))
    XCTAssertTrue(response.hasPrefix(presentation.text))
    if presentation.text.count < response.count {
      let boundary = response.index(response.startIndex, offsetBy: presentation.text.count)
      XCTAssertTrue(response[boundary].isWhitespace)
    }
    XCTAssertLessThanOrEqual(
      NotchResponseLimiter.visibleLineCount(
        for: presentation.displayText,
        width: 394
      ),
      3
    )
    XCTAssertTrue(NotchResponseLimiter.fits(presentation.displayText, width: 394))
  }

  func testExplicitLinesAreReducedToThreeVisibleLines() {
    let presentation = NotchResponseLimiter.presentation(
      for: "First line\nSecond line\nThird line\nFourth line",
      width: 394
    )

    XCTAssertTrue(presentation.showsContinuation)
    XCTAssertLessThanOrEqual(
      NotchResponseLimiter.visibleLineCount(
        for: presentation.displayText,
        width: 394
      ),
      3
    )
  }

  func testUnbrokenTextCannotOverflowHorizontally() {
    let presentation = NotchResponseLimiter.presentation(
      for: String(repeating: "unbroken", count: 80),
      width: 394
    )

    XCTAssertTrue(presentation.showsContinuation)
    XCTAssertTrue(NotchResponseLimiter.fits(presentation.displayText, width: 394))
  }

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
  func testFirstStreamedTextReplacesThinkingImmediately() async {
    let viewModel = ConversationViewModel(
      streamingRequest: { _, onPartialResponse in
        onPartialResponse("Recursion")
        try? await Task.sleep(nanoseconds: 40_000_000)
        return "Recursion is when a function calls itself."
      },
      minimumThinkingDurationNanoseconds: 1_000_000_000,
      responseDisplayDuration: { _ in 100_000_000 }
    )

    viewModel.sendMessage("Explain recursion")
    XCTAssertEqual(viewModel.state, .thinking)

    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(viewModel.state, .response("Recursion"))
  }

  @MainActor
  func testFollowUpIncludesRecentSessionContext() async {
    var receivedPrompts: [String] = []
    let responses = [
      "Elon Musk leads Tesla and SpaceX.",
      "He is 55 years old."
    ]
    let viewModel = ConversationViewModel(
      request: { input in
        receivedPrompts.append(input)
        return responses[receivedPrompts.count - 1]
      },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 100_000_000 }
    )

    viewModel.sendMessage("Who is Elon Musk?")
    try? await Task.sleep(nanoseconds: 10_000_000)
    viewModel.sendMessage("How old is he?")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(receivedPrompts.first, "Who is Elon Musk?")
    XCTAssertEqual(
      receivedPrompts.last,
      """
      Conversation so far:
      User: Who is Elon Musk?
      Assistant: Elon Musk leads Tesla and SpaceX.

      Current user message:
      How old is he?
      """
    )
    XCTAssertEqual(viewModel.state, .response("He is 55 years old."))
  }

  @MainActor
  func testSessionContextCanBeCleared() async {
    var receivedPrompts: [String] = []
    let viewModel = ConversationViewModel(
      request: { input in
        receivedPrompts.append(input)
        return "Done."
      },
      minimumThinkingDurationNanoseconds: 1_000_000,
      responseDisplayDuration: { _ in 100_000_000 }
    )

    viewModel.sendMessage("First prompt")
    try? await Task.sleep(nanoseconds: 10_000_000)
    viewModel.clearSessionContext()
    viewModel.sendMessage("Fresh prompt")
    try? await Task.sleep(nanoseconds: 10_000_000)

    XCTAssertEqual(receivedPrompts, ["First prompt", "Fresh prompt"])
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
      request: { _ in throw AIServiceError.notImplemented(provider: .ollama) },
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

  @MainActor
  func testUnavailableCoveLocalShowsHonestRuntimeCondition() async {
    let viewModel = ConversationViewModel(
      request: { _ in
        throw AIServiceError.provider(
          provider: .coveLocal,
          kind: .unavailable,
          message: "Turn on Apple Intelligence in System Settings to use Cove Local."
        )
      },
      minimumThinkingDurationNanoseconds: 0,
      responseDisplayDuration: { _ in 10_000_000 },
      failureDisplayDurationNanoseconds: 10_000_000
    )

    viewModel.sendMessage("Hi")
    try? await Task.sleep(nanoseconds: 2_000_000)

    XCTAssertEqual(
      viewModel.state,
      .failure("Turn on Apple Intelligence in System Settings to use Cove Local.")
    )
  }
}
