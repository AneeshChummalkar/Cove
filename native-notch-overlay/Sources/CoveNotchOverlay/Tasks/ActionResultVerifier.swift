import Foundation

enum ActionVerification: Equatable {
  case verified(URL)
  case observed(String)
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
  var evidence: ActionEvidence? = nil
  var failure: ExecutionFailureCategory? = nil
  var timestamps = ExecutionTimestamps()
}

struct ActionResultVerifier {
  func verify(_ step: ActionStep, result: TaskResult, desktop: URL, evidence: ActionEvidence? = nil) -> ActionVerification {
    if case .error(let message) = result { return .failed(message) }
    // A clarification or replacement prompt is not a completed operation.
    guard case .status = result else { return .unverifiable }
    if let evidence {
      switch (step.task, evidence) {
      case (.calculation(let expression), .calculation(let supplied, let value)):
        guard expression == supplied,
              case .success(let expected) = DeterministicCalculator().calculate(expression),
              expected == value else { return .failed("Calculation evidence does not match the request.") }
        return .observed(value)
      case (.liveInformation(let request), .information(let supplied, let data)):
        guard request == supplied, !data.responseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          return .failed("Information evidence does not match the request.")
        }
        return .observed("Provider returned data; sources: \(data.sources.joined(separator: ", "))")
      case (.fileOperation(let operation), .filesystem(let destination, let source, let absent, let directory)):
        let matches: Bool
        switch operation {
        case .createFolder(let name): matches = source == nil && directory && destination.lastPathComponent == name
        case .createFile(let name): matches = source == nil && !directory && destination.lastPathComponent == name
        case .rename(let name, let target): matches = source?.lastPathComponent == name && destination.lastPathComponent == target && absent
        case .move(let name, _): matches = source?.lastPathComponent == name && absent
        case .copy(let name, _): matches = source?.lastPathComponent == name && !absent
        default: matches = false
        }
        guard matches, FileManager.default.fileExists(atPath: destination.path),
              !directory || Self.isFolder(destination),
              !absent || source.map({ !FileManager.default.fileExists(atPath: $0.path) }) == true else {
          return .failed("Filesystem postconditions do not match the operation.")
        }
        return .verified(destination)
      case (.systemControl(let command), .control(let supplied, let expected, let observed)):
        let targetMatches: Bool
        switch command {
        case .wifi(let enabled): targetMatches = expected == (enabled ? 1 : 0)
        case .volume(.set(let level)), .brightness(.set(let level)):
          targetMatches = abs(expected - Double(level) / 100) <= 0.001
        case .volume, .brightness: targetMatches = (0...1).contains(expected)
        default: targetMatches = false
        }
        guard targetMatches, command == supplied, expected.isFinite, observed.isFinite, abs(expected - observed) <= 0.03 else {
          return .failed("System state does not match the requested state.")
        }
        return .observed("System state readback: \(observed)")
      default: return .failed("Evidence does not match the capability.")
      }
    }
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
      case .calculation: return .unverifiable
      case .liveInformation: return .unverifiable
      case .systemControl: return .requestAccepted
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
