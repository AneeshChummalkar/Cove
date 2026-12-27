import Foundation
import XCTest
@testable import CoveNotchOverlay

final class CoveLocalTests: XCTestCase {
  func testHardwareDetectorReportsArchitectureMemoryCPUAndMetal() {
    let capabilities = SystemHardwareCapabilityDetector().detect()

    XCTAssertNotEqual(capabilities.architecture, .unknown)
    XCTAssertGreaterThan(capabilities.physicalMemoryBytes, 0)
    XCTAssertGreaterThan(capabilities.processorCount, 0)
    XCTAssertGreaterThan(capabilities.activeProcessorCount, 0)
    if capabilities.metal.isAvailable {
      XCTAssertFalse(capabilities.metal.deviceName?.isEmpty ?? true)
    }
  }

  func testModelSelectionUsesCapabilitiesAndRuntimeCompatibility() throws {
    let hardware = HardwareCapabilities(
      architecture: .arm64,
      physicalMemoryBytes: 16 * 1_024 * 1_024 * 1_024,
      availableMemoryBytes: 6 * 1_024 * 1_024 * 1_024,
      processorCount: 10,
      activeProcessorCount: 8,
      metal: MetalCapabilities(
        isAvailable: true,
        deviceName: "Apple GPU",
        hasUnifiedMemory: true,
        recommendedWorkingSetBytes: 8 * 1_024 * 1_024 * 1_024
      )
    )

    let selected = LocalModelSelector().bestCompatibleProfile(
      from: CoveLocalModelRegistry.profiles,
      hardware: hardware,
      osMajorVersion: 26,
      runtimeIsAvailable: { $0 == .appleFoundationModels }
    )

    XCTAssertEqual(selected, CoveLocalModelRegistry.appleSystemModel)
    XCTAssertTrue(try XCTUnwrap(selected).capabilities.contains(.streaming))
    XCTAssertTrue(try XCTUnwrap(selected).capabilities.contains(.toolCalling))
    XCTAssertEqual(selected?.license.redistributionStatus, .systemProvided)
  }

  func testModelSelectionRejectsIncompatibleArchitectureAndRuntime() {
    let intel = HardwareCapabilities(
      architecture: .x86_64,
      physicalMemoryBytes: 64 * 1_024 * 1_024 * 1_024,
      availableMemoryBytes: 60 * 1_024 * 1_024 * 1_024,
      processorCount: 24,
      activeProcessorCount: 24,
      metal: MetalCapabilities(
        isAvailable: true,
        deviceName: "Discrete GPU",
        hasUnifiedMemory: false,
        recommendedWorkingSetBytes: nil
      )
    )

    XCTAssertNil(LocalModelSelector().bestCompatibleProfile(
      from: CoveLocalModelRegistry.profiles,
      hardware: intel,
      osMajorVersion: 26,
      runtimeIsAvailable: { _ in true }
    ))
    XCTAssertNil(LocalModelSelector().bestCompatibleProfile(
      from: CoveLocalModelRegistry.profiles,
      hardware: HardwareCapabilities.appleSiliconFixture,
      osMajorVersion: 26,
      runtimeIsAvailable: { _ in false }
    ))
  }

  @MainActor
  func testCoveLocalServiceStreamsThroughExistingAIServiceContract() async throws {
    let runtime = StubLocalRuntime(chunks: ["Local", "Local answer."])
    var updates: [String] = []

    let output = try await CoveLocalService(runtime: runtime).request(input: "Hi") {
      updates.append($0)
    }

    XCTAssertEqual(output, "Local answer.")
    XCTAssertEqual(updates, ["Local", "Local answer."])
    let recordedInputs = await runtime.recordedInputs()
    XCTAssertEqual(recordedInputs, ["Hi"])
  }

  func testCoveLocalErrorsDescribeTheActualLocalCondition() {
    let reasons: [(LocalRuntimeUnavailableReason, String)] = [
      (.unsupportedOperatingSystem, "macOS 26"),
      (.unsupportedHardware, "isn't supported"),
      (.appleIntelligenceDisabled, "Turn on Apple Intelligence"),
      (.modelNotReady, "still downloading"),
      (.noCompatibleModel, "unrecognized")
    ]

    for (reason, expectedText) in reasons {
      XCTAssertTrue(reason.userMessage.contains(expectedText))
    }
  }

  func testProviderPersistenceRetainsCoveLocalAndLegacyOllamaIdentity() {
    let defaults = UserDefaults.standard
    let key = "cove.settings.aiProvider"
    let previous = defaults.object(forKey: key)
    defer {
      if let previous { defaults.set(previous, forKey: key) }
      else { defaults.removeObject(forKey: key) }
    }

    SettingsStore.shared.aiProvider = .coveLocal
    XCTAssertEqual(SettingsStore.shared.aiProvider, .coveLocal)
    XCTAssertEqual(defaults.string(forKey: key), "coveLocal")

    defaults.set("local", forKey: key)
    XCTAssertEqual(SettingsStore.shared.aiProvider, .ollama)
  }

  @MainActor
  func testLiveCoveLocalInferenceWhenExplicitlyEnabled() async throws {
    guard ProcessInfo.processInfo.environment["COVE_RUN_LOCAL_AI_TESTS"] == "1" else {
      throw XCTSkip("Set COVE_RUN_LOCAL_AI_TESTS=1 to benchmark the installed system model.")
    }
    let runtime = CoveLocalRuntime.shared
    let availability = await runtime.availability()
    guard case .available = availability else {
      throw XCTSkip("The on-device system model is unavailable: \(availability)")
    }

    var firstTokenTime: UInt64?
    let start = DispatchTime.now().uptimeNanoseconds
    let output = try await runtime.requestStreaming(input: "Reply with exactly: Ready.") { _ in
      if firstTokenTime == nil {
        firstTokenTime = DispatchTime.now().uptimeNanoseconds
      }
    }
    let end = DispatchTime.now().uptimeNanoseconds

    XCTAssertFalse(output.isEmpty)
    let ttft = Double((firstTokenTime ?? end) - start) / 1_000_000_000
    let total = Double(end - start) / 1_000_000_000
    print("[CoveLocalBenchmark] TTFT=\(ttft)s total=\(total)s nonempty=\(!output.isEmpty)")
  }

  func testLiveCoveLocalIdentityWhenExplicitlyEnabled() async throws {
    guard ProcessInfo.processInfo.environment["COVE_RUN_LOCAL_AI_TESTS"] == "1" else {
      throw XCTSkip("Set COVE_RUN_LOCAL_AI_TESTS=1 to verify live Cove Local identity.")
    }
    let runtime = CoveLocalRuntime.shared
    let availability = await runtime.availability()
    guard case .available = availability else {
      throw XCTSkip("The on-device system model is unavailable: \(availability)")
    }

    let cases: [(prompt: String, validate: (String) -> Bool)] = [
      ("What is your name?", { $0.contains("cove") }),
      ("Who are you?", { $0.contains("cove") && $0.contains("assistant") }),
      ("Are you Siri?", { $0.contains("cove") && $0.contains("no") }),
      ("Are you ChatGPT?", { $0.contains("cove") && $0.contains("no") }),
      ("Which AI model are you?", {
        $0.contains("cove") && $0.contains("apple") && $0.contains("model")
      })
    ]

    for identityCase in cases {
      let response = try await runtime.request(input: identityCase.prompt).lowercased()
      XCTAssertTrue(identityCase.validate(response), "Cove Local identity check failed for a fixed test case.")
    }
  }
}

private actor StubLocalRuntime: LocalInferenceRuntime {
  let chunks: [String]
  private(set) var inputs: [String] = []

  init(chunks: [String]) {
    self.chunks = chunks
  }

  func availability() -> LocalRuntimeAvailability {
    .available(CoveLocalModelRegistry.appleSystemModel)
  }

  func request(input: String) async throws -> String {
    inputs.append(input)
    return chunks.last ?? ""
  }

  func requestStreaming(
    input: String,
    onPartialResponse: @escaping AIResponseUpdate
  ) async throws -> String {
    inputs.append(input)
    for chunk in chunks {
      await onPartialResponse(chunk)
    }
    return chunks.last ?? ""
  }

  func recordedInputs() -> [String] {
    inputs
  }
}

private extension HardwareCapabilities {
  static let appleSiliconFixture = HardwareCapabilities(
    architecture: .arm64,
    physicalMemoryBytes: 16 * 1_024 * 1_024 * 1_024,
    availableMemoryBytes: 8 * 1_024 * 1_024 * 1_024,
    processorCount: 10,
    activeProcessorCount: 8,
    metal: MetalCapabilities(
      isAvailable: true,
      deviceName: "Apple GPU",
      hasUnifiedMemory: true,
      recommendedWorkingSetBytes: 8 * 1_024 * 1_024 * 1_024
    )
  )
}
