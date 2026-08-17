import Foundation

enum ActionSafetyDecision: Equatable {
  case allow
  case allowWithExecutorConfirmation
  case deny(String)
}

/// This policy runs in Cove, outside every AI provider. A model can suggest only a
/// typed TaskType; it cannot bypass this policy or call a macOS API directly.
struct ActionSafetyPolicy {
  func evaluate(_ task: TaskType) -> ActionSafetyDecision {
    switch task {
    case .calculation, .systemControl, .confirmFileOperation, .liveInformation:
      return .allow
    case .openApp(let target):
      let normalized = target.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !normalized.isEmpty,
            normalized.count <= 200,
            normalized.rangeOfCharacter(from: .controlCharacters) == nil else {
        return .deny("That application or destination isn't safe to open.")
      }
      return .allow
    case .quitApp(let target):
      let normalized = target.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !normalized.isEmpty,
            normalized.count <= 200,
            normalized.rangeOfCharacter(from: .controlCharacters) == nil else {
        return .deny("That application isn't safe to quit.")
      }
      return .allow
    case .fileOperation(let operation):
      guard operationArguments(operation).allSatisfy(isSafeLocalItemName) else {
        return .deny("That file or folder request isn't safe to execute.")
      }
      if case .delete = operation {
        // FileOperationExecutor stages the operation and waits for the existing
        // native Cove confirmation flow before moving anything to Trash.
        return .allowWithExecutorConfirmation
      }
      return .allow
    }
  }

  private func operationArguments(_ operation: FileOperation) -> [String] {
    switch operation {
    case .createFolder(let name),
         .createFile(let name),
         .duplicate(let name),
         .delete(let name, _),
         .compress(let name):
      return [name]
    case .rename(let source, let destination),
         .move(let source, let destination),
         .copy(let source, let destination):
      return [source, destination]
    }
  }

  private func isSafeLocalItemName(_ value: String) -> Bool {
    let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return !normalized.isEmpty
      && normalized.count <= 255
      && normalized != "."
      && normalized != ".."
      && !normalized.contains("/")
      && normalized.rangeOfCharacter(from: .controlCharacters) == nil
  }
}

struct GroundedActionOutcome: Equatable {
  let task: TaskType
  let executorResult: TaskResult

  /// User-visible action text is derived only from the executor's real result.
  /// Model-authored success text is never accepted as input here.
  var response: String {
    switch executorResult {
    case .status(let message), .conversation(let message), .error(let message):
      return message
    case .nativeCard(let card):
      return card.title
    }
  }
}
