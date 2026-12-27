import XCTest
@testable import CoveNotchOverlay

final class ModelRequestReliabilityTests: XCTestCase {
  private func service(_ operation: @escaping () async throws -> String) -> ProviderFallbackService {
    ProviderFallbackService(selectedProvider: .ollama, fallbackEnabled: false,
      serviceBuilder: { _ in ReliabilityService(operation: operation) }, isConfigured: { _ in true })
  }
  private func request(deadline: Date?, message: String = "Hello") -> ModelRequest {
    .init(message: message, preferences: .init(provider: .ollama, models: ModelCapabilityCatalog.defaultModels(), fallbackEnabled: false),
      privacy: .localOnly, permittedDestinations: [.ollama], deadline: deadline)
  }
  func testExpiredDeadlineDoesNotDispatch() async {
    var invoked = false
    do {
      _ = try await service { invoked = true; return "Wrong" }.request(request(deadline: .distantPast))
      XCTFail("Expired request must fail")
    } catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
    XCTAssertFalse(invoked)
  }
  func testDeadlineCancelsInFlightGeneration() async {
    let started = expectation(description: "generation began")
    let cancelled = expectation(description: "generation cancelled")
    let adapter = service {
      started.fulfill()
      do { try await Task.sleep(nanoseconds: 5_000_000_000) }
      catch { cancelled.fulfill(); throw error }
      return "Too late"
    }
    do {
      _ = try await adapter.request(request(deadline: Date().addingTimeInterval(0.1)))
      XCTFail("Expected timeout")
    } catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
    await fulfillment(of: [started, cancelled], timeout: 1)
    let recovered = try? await service { "Recovered" }.request(request(deadline: Date().addingTimeInterval(1)))
    XCTAssertEqual(recovered, "Recovered")
  }
  func testUncooperativeLateResultIsRejected() async {
    do {
      _ = try await service {
        try? await Task.sleep(nanoseconds: 5_000_000_000)
        return "Ignored cancellation"
      }.request(request(deadline: Date().addingTimeInterval(0.02)))
      XCTFail("Late output must not succeed")
    } catch { XCTAssertEqual((error as? AIServiceError)?.kind, .timeout) }
  }
  func testDirectRequestCannotBypassByteBudget() async {
    var invoked = false
    do {
      _ = try await service { invoked = true; return "Wrong" }.request(request(deadline: nil, message: String(repeating: "x", count: 12_001)))
      XCTFail("Oversized input must fail")
    } catch { XCTAssertEqual((error as? AIServiceError)?.kind, .contextOverflow) }
    XCTAssertFalse(invoked)
  }
  func testTransportDetailsDoNotLeakIntoSafeErrors() {
    let secret = "PRIVATE URL OR CREDENTIAL"
    let error = NSError(domain: "fixture", code: 1, userInfo: [NSLocalizedDescriptionKey: secret])
    XCTAssertFalse(AIServiceError.from(.transport(error), provider: .claude).connectionDescription.contains(secret))
    XCTAssertFalse(OpenAIClientError.transport(error).aiServiceError.connectionDescription.contains(secret))
  }
}
private struct ReliabilityService: AIService {
  let operation: () async throws -> String
  func request(input: String) async throws -> String { try await operation() }
}
