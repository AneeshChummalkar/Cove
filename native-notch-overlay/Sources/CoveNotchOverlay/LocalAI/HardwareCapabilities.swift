import Foundation
import Metal
import Darwin

enum CPUArchitecture: String, Equatable, Sendable {
  case arm64
  case x86_64
  case unknown
}

struct MetalCapabilities: Equatable, Sendable {
  let isAvailable: Bool
  let deviceName: String?
  let hasUnifiedMemory: Bool
  let recommendedWorkingSetBytes: UInt64?
}

struct HardwareCapabilities: Equatable, Sendable {
  let architecture: CPUArchitecture
  let physicalMemoryBytes: UInt64
  let availableMemoryBytes: UInt64?
  let processorCount: Int
  let activeProcessorCount: Int
  let metal: MetalCapabilities

  var isAppleSilicon: Bool {
    architecture == .arm64 && metal.hasUnifiedMemory
  }
}

protocol HardwareCapabilityDetecting {
  func detect() -> HardwareCapabilities
}

struct SystemHardwareCapabilityDetector: HardwareCapabilityDetecting {
  func detect() -> HardwareCapabilities {
    let processInfo = ProcessInfo.processInfo
    let metalDevice = MTLCreateSystemDefaultDevice()

    return HardwareCapabilities(
      architecture: Self.architecture,
      physicalMemoryBytes: processInfo.physicalMemory,
      availableMemoryBytes: Self.availableMemoryBytes(),
      processorCount: processInfo.processorCount,
      activeProcessorCount: processInfo.activeProcessorCount,
      metal: MetalCapabilities(
        isAvailable: metalDevice != nil,
        deviceName: metalDevice?.name,
        hasUnifiedMemory: metalDevice?.hasUnifiedMemory ?? false,
        recommendedWorkingSetBytes: metalDevice.map {
          UInt64($0.recommendedMaxWorkingSetSize)
        }
      )
    )
  }

  private static var architecture: CPUArchitecture {
    #if arch(arm64)
    return .arm64
    #elseif arch(x86_64)
    return .x86_64
    #else
    return .unknown
    #endif
  }

  private static func availableMemoryBytes() -> UInt64? {
    var statistics = vm_statistics64()
    var count = mach_msg_type_number_t(
      MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
    )
    let status = withUnsafeMutablePointer(to: &statistics) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
      }
    }
    guard status == KERN_SUCCESS else { return nil }

    let pages = UInt64(statistics.free_count)
      + UInt64(statistics.inactive_count)
      + UInt64(statistics.speculative_count)
    return pages * UInt64(vm_kernel_page_size)
  }
}
