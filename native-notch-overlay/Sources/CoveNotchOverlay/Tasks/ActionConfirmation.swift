import Foundation

enum ConfirmationAction: Equatable {
  case quitApplication(String)
  case restartCove
  case restartMac
  case shutdownMac
  case sleepMac
  case logOutMac
  case lockMac
  case deleteItem(String)
}

enum ActionImpactClassification: Equatable {
  case destructive
  case sensitive
  case highImpact
}

enum ConfirmationCancelAction: Equatable {
  case cancel

  var label: String { "Cancel" }
}

/// Cove-authored confirmation data. None of these user-visible fields are accepted
/// from an AI model response.
struct ConfirmationRequest: Equatable {
  let action: ConfirmationAction
  let title: String
  let summary: String?
  let affectedTarget: String
  let classification: ActionImpactClassification
  let primaryActionLabel: String
  let cancelAction: ConfirmationCancelAction

  init(
    action: ConfirmationAction,
    title: String,
    summary: String? = nil,
    affectedTarget: String,
    classification: ActionImpactClassification,
    primaryActionLabel: String,
    cancelAction: ConfirmationCancelAction = .cancel
  ) {
    self.action = action
    self.title = title
    self.summary = summary
    self.affectedTarget = affectedTarget
    self.classification = classification
    self.primaryActionLabel = primaryActionLabel
    self.cancelAction = cancelAction
  }
}

/// An approved action can only be produced by this controller. Free-form text such
/// as "yes" is never converted into approval for a system action.
struct ApprovedAction {
  let task: TaskType

  fileprivate init(task: TaskType) {
    self.task = task
  }
}

@MainActor
final class ActionConfirmationController {
  private struct PendingAction {
    let task: TaskType
    let request: ConfirmationRequest
  }

  private var pendingAction: PendingAction?

  var pendingRequest: ConfirmationRequest? {
    pendingAction?.request
  }

  @discardableResult
  func requestConfirmation(for task: TaskType, request: ConfirmationRequest) -> Bool {
    guard case .requireConfirmation(let expectedRequest) = ActionSafetyPolicy().evaluate(task),
          expectedRequest == request else {
      pendingAction = nil
      return false
    }
    pendingAction = PendingAction(task: task, request: request)
    return true
  }

  func approve() -> ApprovedAction? {
    guard let pendingAction else { return nil }
    self.pendingAction = nil
    return ApprovedAction(task: pendingAction.task)
  }

  @discardableResult
  func cancel() -> Bool {
    guard pendingAction != nil else { return false }
    pendingAction = nil
    return true
  }
}
