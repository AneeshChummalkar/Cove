import Foundation

enum ActionVerification: Equatable {
  case verified(URL)
  case requestAccepted
  case unverifiable
  case failed(String)
  case skipped(String)
  case cancelled
}

struct ActionStepOutcome: Equatable {
  let stepID: UUID
  let result: TaskResult?
  let verification: ActionVerification
}

struct ActionResultVerifier {
  func verify(_ step: ActionStep, result: TaskResult, desktop: URL) -> ActionVerification {
    if case .error(let message) = result { return .failed(message) }
    // A clarification or replacement prompt is not a completed operation.
    guard case .status = result else { return .unverifiable }
    switch step.expectedOutcome {
    case .folderExists(let name):
      let url = desktop.appendingPathComponent(name, isDirectory: true)
      guard Self.isFolder(url) else { return .failed("Cove couldn’t verify the created folder.") }
      return .verified(url)
    case .openRequestAccepted:
      return .requestAccepted
    case .executorReported:
      switch step.task {
      case .openApp, .quitApp, .restartCove, .restartMac, .shutdownMac,
           .sleepMac, .logOutMac, .lockMac: return .requestAccepted
      default: return .unverifiable
      }
    }
  }

  static func isFolder(_ url: URL) -> Bool {
    guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
      return false
    }
    return values.isDirectory == true && values.isSymbolicLink != true
  }
}
