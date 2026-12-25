import XCTest
@testable import CoveNotchOverlay

final class CapabilityEvidenceTests: XCTestCase {
  private let verifier = ActionResultVerifier()
  private let desktop = URL(fileURLWithPath: "/tmp")
  func testCalculationRequiresMatchingEvidence() {
    let step = ActionStep(task: .calculation("1+1"))
    XCTAssertEqual(verifier.verify(step, result: .status("2"), desktop: desktop), .unverifiable)
    XCTAssertEqual(verifier.verify(step, result: .status("2"), desktop: desktop,
      evidence: .calculation(expression: "1+1", value: "2")), .observed("2"))
    if case .failed = verifier.verify(step, result: .status("3"), desktop: desktop,
      evidence: .calculation(expression: "1+1", value: "3")) {} else { XCTFail("Contradictory calculation") }
  }
  func testMissingFilesystemPostconditionFails() {
    let url = desktop.appendingPathComponent(UUID().uuidString)
    let step = ActionStep(task: .fileOperation(.createFile(url.lastPathComponent)))
    if case .failed = verifier.verify(step, result: .status("Created"), desktop: desktop,
      evidence: .filesystem(destination: url, source: nil, sourceMustBeAbsent: false, directory: false)) {} else { XCTFail("Missing file") }
  }
  func testControlReadbackMismatchFails() {
    let command = SystemControlCommand.volume(.set(60))
    let step = ActionStep(task: .systemControl(command))
    XCTAssertEqual(verifier.verify(step, result: .status("Accepted"), desktop: desktop), .requestAccepted)
    if case .failed = verifier.verify(step, result: .status("Changed"), desktop: desktop,
      evidence: .control(command: command, expected: 0.6, observed: 0.2)) {} else { XCTFail("Wrong volume") }
  }
  func testProviderFailureOverridesEvidence() {
    let step = ActionStep(task: .calculation("1+1"))
    XCTAssertEqual(verifier.verify(step, result: .error("Provider failed"), desktop: desktop,
      evidence: .calculation(expression: "1+1", value: "2")), .failed("Provider failed"))
  }
  func testSearchAcceptanceIsNotPlayback() {
    XCTAssertEqual(verifier.verify(ActionStep(task: .openApp("Play jazz")),
      result: .status("Opened Spotify search"), desktop: desktop), .requestAccepted)
  }
  func testProviderEvidenceRetainsMetadata() {
    let request = LiveInformationRequest.weather(.init(location: "Hyderabad", period: .current, metric: .summary))
    let data = LiveInformationResult(responseText: "Cloudy", sources: ["fixture"], timestamp: Date(timeIntervalSince1970: 1))
    let result = verifier.verify(ActionStep(task: .liveInformation(request)), result: .status("Cloudy"), desktop: desktop,
      evidence: .information(request: request, result: data))
    if case .observed = result {} else { XCTFail("Valid retrieval") }
    XCTAssertEqual(verifier.verify(ActionStep(task: .liveInformation(request)), result: .error("Offline"), desktop: desktop,
      evidence: .information(request: request, result: data)), .failed("Offline"))
  }
  func testConcreteFileEvidenceAndUnsupportedCapability() throws {
    let url = desktop.appendingPathComponent(UUID().uuidString)
    try Data().write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    XCTAssertEqual(verifier.verify(ActionStep(task: .fileOperation(.createFile(url.lastPathComponent))),
      result: .status("Created"), desktop: desktop,
      evidence: .filesystem(destination: url, source: nil, sourceMustBeAbsent: false, directory: false)), .verified(url))
    XCTAssertEqual(ToolCapabilityCatalog().capability(for: .systemControl(.bluetooth(true))).contract.classification, .unavailable)
  }
  func testExecutorCarriesCalculationEvidence() async {
    let report = await TaskExecutor(log: { _ in }).executeReport(.calculation("1+1"))
    XCTAssertEqual(report.evidence, .calculation(expression: "1+1", value: "2"))
  }
}
