import Foundation

struct ToolCapability {
  enum VerificationSupport { case folderExistence, requestAcceptance, executorOnly }
  let arguments: [String]
  let verification: VerificationSupport
  var contract: CapabilityVerificationContract = .unsupported

}

/// Describes existing TaskType dispatch; it never grants permissions or executes tools.
struct ToolCapabilityCatalog {
  func capability(for task: TaskType) -> ToolCapability {
    var capability = definition(for: task)
    switch task {
    case .fileOperation(.createFolder), .fileOperation(.createFile),
         .fileOperation(.rename), .fileOperation(.move), .fileOperation(.copy):
      capability.contract = .init(requirements: "Validated paths and existing replacement confirmation.",
        evidence: "Concrete destination, source and required source absence.", method: .filesystem,
        limitations: "Point-in-time existence/type; no byte identity or race exclusion.", classification: .verified)
    case .calculation:
      capability.contract = .init(requirements: "Valid deterministic expression.", evidence: "Expression and computed value.",
        method: .calculation, limitations: "Calculator grammar and numeric precision.", classification: .verified)
    case .liveInformation:
      capability.contract = .init(requirements: "Validated provider request and successful asynchronous fetch.",
        evidence: "Typed request, response, sources and optional timestamp.", method: .provider,
        limitations: "Confirms provider retrieval, not independent truth or freshness.", classification: .verified)
    case .systemControl(.volume), .systemControl(.brightness), .systemControl(.wifi):
      capability.contract = .init(requirements: "Supported native interface and existing permissions.",
        evidence: "Typed command, target and observed native state.", method: .readback,
        limitations: "Readback depends on hardware, Accessibility and native API availability; sliders tolerate 3%.", classification: .verified)
    case .openApp, .quitApp, .restartCove, .restartMac, .shutdownMac, .sleepMac, .logOutMac, .lockMac:
      capability.contract = .init(requirements: "Registered target and existing safety/confirmation policy.",
        evidence: "Executor request acceptance.", method: .acceptance,
        limitations: "No process completion or Spotify playback observation.", classification: .unavailable)
    default: capability.contract = .unsupported
    }
    return capability
  }

  private func definition(for task: TaskType) -> ToolCapability {
    switch task {
    case .fileOperation(.createFolder):
      return .init(arguments: ["name"], verification: .folderExistence)
    case .fileOperation(let operation):
      switch operation {
      case .rename, .move, .copy:
        return .init(arguments: ["source", "destination"], verification: .executorOnly)
      default: return .init(arguments: ["name"], verification: .executorOnly)
      }
    case .openApp, .quitApp:
      return .init(arguments: ["target"], verification: .requestAcceptance)
    case .restartCove, .restartMac, .shutdownMac, .sleepMac, .logOutMac, .lockMac:
      return .init(arguments: [], verification: .requestAcceptance)
    case .calculation: return .init(arguments: ["expression"], verification: .executorOnly)
    case .systemControl: return .init(arguments: ["typed control and value"], verification: .executorOnly)
    case .liveInformation: return .init(arguments: ["typed request"], verification: .executorOnly)
    case .clarification, .confirmFileOperation:
      return .init(arguments: [], verification: .executorOnly)
    }
  }
}

struct CapabilityVerificationContract {
  enum Method { case filesystem, calculation, provider, readback, acceptance, unsupported }
  let requirements: String
  let evidence: String
  let method: Method
  let limitations: String
  /// Classification with valid matching evidence. Missing evidence never upgrades success.
  let classification: VerificationStatus
  static let unsupported = Self(requirements: "Existing safety and confirmation policy.",
    evidence: "No typed completion evidence.", method: .unsupported,
    limitations: "Completion cannot be established.", classification: .unavailable)
}
