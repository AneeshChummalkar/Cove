import Foundation

/// A bounded query over the current in-memory execution, not a general history service.
struct VerificationFollowUp {
  static func matches(_ input: String) -> Bool {
    let text = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: .punctuationCharacters)
    return ["did you actually verify that the folder exists", "did you verify that the folder exists"].contains(text)
  }

  static func response(to outcomes: [ActionStepOutcome]) -> String {
    // An accepted open step must not hide earlier filesystem evidence.
    if let folder = outcomes.last(where: {
      if case .verified(let url) = $0.verification {
        if case .filesystem(_, _, _, let directory) = $0.evidence { return directory }
        // Task 03A's verifier supplies a concrete directory URL without typed evidence.
        return url.hasDirectoryPath
      }
      return false
    }), case .verified(let url) = folder.verification {
      return "Yes. Filesystem evidence verified that \(url.lastPathComponent) existed when the operation was checked. This is not a fresh check."
    }
    guard let outcome = outcomes.first(where: {
      if case .skipped = $0.verification { return false }
      return true
    }) else { return "I cannot establish whether the folder exists: no filesystem verification evidence is available for the previous operation." }
    switch outcome.verification {
    case .failed(let message):
      if case .error = outcome.result, outcome.failure != .verificationFailure {
        return "The operation failed: \(message) I cannot establish whether the folder exists."
      }
      return "Folder verification failed: \(message) I cannot establish whether the folder exists."
    case .requestAccepted: return "Request acceptance was recorded, but the result was not verified. I cannot establish whether the folder exists."
    default: return "I cannot establish whether the folder exists: no filesystem verification evidence is available for the previous operation."
    }
  }
}
