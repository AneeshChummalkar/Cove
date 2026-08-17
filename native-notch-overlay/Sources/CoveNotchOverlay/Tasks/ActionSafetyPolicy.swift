import Foundation

enum ActionSafetyDecision: Equatable {
  case allow
  case requireConfirmation(ConfirmationRequest)
  case deny(String)
}

/// This policy runs in Cove, outside every AI provider. A model can suggest only a
/// typed TaskType; it cannot bypass this policy or call a macOS API directly.
struct ActionSafetyPolicy {
  func evaluate(_ task: TaskType) -> ActionSafetyDecision {
    switch task {
    case .calculation, .systemControl, .confirmFileOperation, .liveInformation,
         .clarification:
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
      return .requireConfirmation(.init(
        action: .quitApplication(normalized),
        title: "Quit \(normalized)?",
        summary: "Unsaved changes in \(normalized) may be lost.",
        affectedTarget: normalized,
        classification: .highImpact,
        primaryActionLabel: "Quit"
      ))
    case .restartCove:
      return .requireConfirmation(.init(
        action: .restartCove,
        title: "Restart Cove?",
        summary: "Cove will close and relaunch.",
        affectedTarget: "Cove",
        classification: .highImpact,
        primaryActionLabel: "Restart"
      ))
    case .restartMac:
      return .requireConfirmation(.init(
        action: .restartMac,
        title: "Restart Mac?",
        summary: "Open applications will be asked to quit.",
        affectedTarget: "Mac",
        classification: .highImpact,
        primaryActionLabel: "Restart"
      ))
    case .shutdownMac:
      return .requireConfirmation(.init(
        action: .shutdownMac,
        title: "Shut down Mac?",
        summary: "Open applications will be asked to quit.",
        affectedTarget: "Mac",
        classification: .highImpact,
        primaryActionLabel: "Shut Down"
      ))
    case .sleepMac:
      return .requireConfirmation(.init(
        action: .sleepMac,
        title: "Put Mac to sleep?",
        affectedTarget: "Mac",
        classification: .sensitive,
        primaryActionLabel: "Sleep"
      ))
    case .logOutMac:
      return .requireConfirmation(.init(
        action: .logOutMac,
        title: "Log out?",
        summary: "Open applications will be asked to quit.",
        affectedTarget: "Current macOS user",
        classification: .highImpact,
        primaryActionLabel: "Log Out"
      ))
    case .lockMac:
      return .requireConfirmation(.init(
        action: .lockMac,
        title: "Lock Mac?",
        affectedTarget: "Mac",
        classification: .sensitive,
        primaryActionLabel: "Lock"
      ))
    case .fileOperation(let operation):
      guard operationArguments(operation).allSatisfy(isSafeLocalItemName) else {
        return .deny("That file or folder request isn't safe to execute.")
      }
      if case .delete(let name, _) = operation {
        return .requireConfirmation(.init(
          action: .deleteItem(name),
          title: "Delete \(name)?",
          summary: "This item will be moved to Trash.",
          affectedTarget: name,
          classification: .destructive,
          primaryActionLabel: "Delete"
        ))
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
