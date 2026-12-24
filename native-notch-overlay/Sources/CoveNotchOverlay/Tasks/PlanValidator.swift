import Foundation

struct PlanValidationError: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

struct ValidatedActionPlan {
  let plan: ActionPlan
  let desktop: URL
  fileprivate init(plan: ActionPlan, desktop: URL) {
    self.plan = plan
    self.desktop = desktop
  }
}

struct PlanValidator {
  let desktop: URL
  private let safety = ActionSafetyPolicy()
  private let catalog = ToolCapabilityCatalog()

  /// Shared side-effect-free target validation used at the submission boundary.
  /// Direct legacy presenter calls retain executor-based resolution for compatibility.
  func validateRegisteredTargets(_ tasks: [TaskType],
                                 using resolve: (String, Bool) -> Bool) throws {
    for task in tasks {
      try validateArguments(task)
      switch task {
      case .openApp(let target):
        guard resolve(target, false) else { throw invalid("The open target is not registered.") }
      case .quitApp(let target):
        guard resolve(target, true) else { throw invalid("The quit target is not registered.") }
      default: break
      }
    }
  }

  init(desktop: URL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Desktop", isDirectory: true)) {
    self.desktop = desktop.standardizedFileURL
  }

  func validate(_ plan: ActionPlan) throws -> ValidatedActionPlan {
    guard !plan.steps.isEmpty else { throw invalid("The action plan is empty.") }
    var seen = Set<UUID>()
    for step in plan.steps {
      guard !seen.contains(step.id), step.dependencies.isSubset(of: seen) else {
        throw invalid("The action plan has duplicate, missing, or forward dependencies.")
      }
      if plan.semantics == .independentSequence {
        guard step.dependencies.isEmpty, step.expectedOutcome == .executorReported else {
          throw invalid("Independent commands cannot declare dependent effects.")
        }
      }
      try validateArguments(step.task)
      seen.insert(step.id)
    }
    if plan.semantics == .dependentWorkflow {
      // Task 03A deliberately supports only this bounded dependency shape.
      guard plan.steps.count == 2,
            case .fileOperation(.createFolder(let name)) = plan.steps[0].task,
            plan.steps[0].dependencies.isEmpty,
            plan.steps[0].expectedOutcome == .folderExists(name),
            plan.steps[1].task == .openApp(name),
            plan.steps[1].dependencies == [plan.steps[0].id],
            plan.steps[1].expectedOutcome == .openRequestAccepted(name),
            catalog.capability(for: plan.steps[0].task).verification == .folderExistence else {
        throw invalid("This dependent workflow is not supported yet.")
      }
      guard name == name.trimmingCharacters(in: .whitespacesAndNewlines),
            name.count <= 200, !name.contains(":"), !name.contains("\\") else {
        throw invalid("That folder name isn't supported by this workflow.")
      }
      try recheck(plan.steps[0], desktop: desktop)
      // Opening the absent folder is valid only because the earlier step projects it.
    }
    return ValidatedActionPlan(plan: plan, desktop: desktop)
  }

  func recheck(_ step: ActionStep, desktop: URL) throws {
    try validateArguments(step.task)
    switch step.expectedOutcome {
    case .folderExists(let name):
      guard ActionResultVerifier.isFolder(desktop),
            FileManager.default.isWritableFile(atPath: desktop.path),
            !FileManager.default.fileExists(atPath: desktop.appendingPathComponent(name).path),
            (try? desktop.appendingPathComponent(name).resourceValues(forKeys: [.isSymbolicLinkKey])) == nil else {
        throw invalid("The Desktop destination is unavailable or already exists.")
      }
    case .openRequestAccepted(let name):
      guard ActionResultVerifier.isFolder(desktop),
            ActionResultVerifier.isFolder(desktop.appendingPathComponent(name)) else {
        throw invalid("The verified folder is no longer available. No open request was sent.")
      }
    case .executorReported: break // Legacy resolution and permission checks stay in existing executors.
    }
  }

  private func validateArguments(_ task: TaskType) throws {
    if case .deny(let message) = safety.evaluate(task) { throw invalid(message) }
    switch task {
    case .calculation(let expression):
      if case .failure = DeterministicCalculator().calculate(expression) {
        throw invalid("The calculation is invalid.")
      }
    case .systemControl(.brightness(.set(let level))), .systemControl(.volume(.set(let level))):
      guard (0...100).contains(level) else { throw invalid("The level must be between 0 and 100.") }
    default: break
    }
  }

  private func invalid(_ message: String) -> PlanValidationError { .init(message: message) }
}
