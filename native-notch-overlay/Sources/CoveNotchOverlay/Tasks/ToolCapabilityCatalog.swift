import Foundation

struct ToolCapability {
  enum VerificationSupport { case folderExistence, requestAcceptance, executorOnly }
  let arguments: [String]
  let verification: VerificationSupport
}

/// Describes existing TaskType dispatch; it never grants permissions or executes tools.
struct ToolCapabilityCatalog {
  func capability(for task: TaskType) -> ToolCapability {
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
