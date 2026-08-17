import Foundation

enum LocalRuntimeKind: String, Equatable, Sendable {
  case appleFoundationModels
}

enum ModelRedistributionStatus: String, Equatable, Sendable {
  case systemProvided
  case verified
  case unverified
}

struct LocalModelLicense: Equatable, Sendable {
  let name: String
  let commercialUseAllowed: Bool
  let redistributionStatus: ModelRedistributionStatus
  let attribution: String?
}

struct LocalModelCapabilities: OptionSet, Equatable, Sendable {
  let rawValue: Int

  static let streaming = Self(rawValue: 1 << 0)
  static let structuredOutput = Self(rawValue: 1 << 1)
  static let toolCalling = Self(rawValue: 1 << 2)
  static let instructionFollowing = Self(rawValue: 1 << 3)
  static let offline = Self(rawValue: 1 << 4)
}

struct LocalModelProfile: Equatable, Sendable {
  let id: String
  let displayName: String
  let runtime: LocalRuntimeKind
  let supportedArchitectures: Set<CPUArchitecture>
  let minimumOSMajorVersion: Int
  let modelSizeBytes: UInt64?
  let quantization: String
  let contextLength: Int
  let capabilities: LocalModelCapabilities
  /// Normalized benchmark scores. Nil means this exact OS/model revision has not
  /// been measured on supported Cove hardware and must not be presented as measured.
  let qualityScore: Double?
  let latencyScore: Double?
  let license: LocalModelLicense

  func compatibility(with hardware: HardwareCapabilities, osMajorVersion: Int) -> Bool {
    supportedArchitectures.contains(hardware.architecture)
      && osMajorVersion >= minimumOSMajorVersion
      && hardware.metal.isAvailable
      && license.commercialUseAllowed
      && license.redistributionStatus != .unverified
  }
}

enum CoveLocalModelRegistry {
  /// Apple owns and installs these weights as part of macOS. Cove neither bundles nor
  /// redistributes them. The concrete system-model revision follows the OS release.
  static let appleSystemModel = LocalModelProfile(
    id: "apple.system-language-model.default",
    displayName: "Apple On-Device Model",
    runtime: .appleFoundationModels,
    supportedArchitectures: [.arm64],
    minimumOSMajorVersion: 26,
    modelSizeBytes: nil,
    quantization: "System managed",
    contextLength: 4_096,
    capabilities: [
      .streaming,
      .structuredOutput,
      .toolCalling,
      .instructionFollowing,
      .offline
    ],
    qualityScore: nil,
    latencyScore: nil,
    license: LocalModelLicense(
      name: "Apple system software model (not redistributed by Cove)",
      commercialUseAllowed: true,
      redistributionStatus: .systemProvided,
      attribution: nil
    )
  )

  static let profiles = [appleSystemModel]
}

struct LocalModelSelector {
  func bestCompatibleProfile(
    from profiles: [LocalModelProfile],
    hardware: HardwareCapabilities,
    osMajorVersion: Int,
    runtimeIsAvailable: (LocalRuntimeKind) -> Bool
  ) -> LocalModelProfile? {
    profiles
      .filter {
        $0.compatibility(with: hardware, osMajorVersion: osMajorVersion)
          && runtimeIsAvailable($0.runtime)
      }
      .max { score($0, hardware: hardware) < score($1, hardware: hardware) }
  }

  private func score(_ profile: LocalModelProfile, hardware: HardwareCapabilities) -> Double {
    let featureScore = Double(profile.capabilities.rawValue.nonzeroBitCount) / 5.0
    let memoryHeadroom: Double
    if let size = profile.modelSizeBytes, size > 0 {
      let usable = hardware.availableMemoryBytes ?? hardware.physicalMemoryBytes
      memoryHeadroom = min(1, Double(usable) / Double(size * 2))
    } else {
      memoryHeadroom = 1
    }

    // Quality leads, but runtime latency, features, and current memory headroom all
    // participate. This deliberately avoids mapping a RAM tier directly to a model.
    return (profile.qualityScore ?? 0) * 0.45
      + (profile.latencyScore ?? 0) * 0.25
      + featureScore * 0.20
      + memoryHeadroom * 0.10
  }
}
