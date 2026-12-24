import Foundation

/// Owns ordering and outcome state. The presenter supplies timing and existing approvals.
@MainActor
final class PlanExecutionCoordinator {
  private let validator: PlanValidator
  private let verifier: ActionResultVerifier
  private let openFolder: (URL) -> TaskResult
  private var validated: ValidatedActionPlan?
  private var index = 0
  private var activeStep: UUID?
  private var executing = false
  private var generation = UUID()
  private var delivered = Set<UUID>()
  private(set) var outcomes: [ActionStepOutcome] = []

  init(validator: PlanValidator = PlanValidator(), verifier: ActionResultVerifier = ActionResultVerifier(),
       openFolder: @escaping (URL) -> TaskResult = { UniversalOpenResolver.live().openValidatedFolder($0) }) {
    self.validator = validator
    self.verifier = verifier
    self.openFolder = openFolder
  }

  @discardableResult
  func start(_ plan: ActionPlan) throws -> Bool {
    guard !delivered.contains(plan.id) else { return false }
    cancel()
    let checked = try validator.validate(plan)
    delivered.insert(plan.id)
    validated = checked
    index = 0
    outcomes = []
    return true
  }

  func cancel() {
    generation = UUID()
    if let validated {
      for step in validated.plan.steps where !outcomes.contains(where: { $0.stepID == step.id }) {
        outcomes.append(.init(stepID: step.id, result: nil, verification: .cancelled))
      }
    }
    validated = nil
    activeStep = nil
    executing = false
  }

  func nextStep() -> ActionStep? {
    guard let validated, activeStep == nil, index < validated.plan.steps.count else { return nil }
    let step = validated.plan.steps[index]
    guard step.dependencies.allSatisfy({ dependency in
      outcomes.contains { outcome in
        guard outcome.stepID == dependency else { return false }
        if case .verified = outcome.verification { return true }
        return false
      }
    }) else {
      for skipped in validated.plan.steps[index...] {
        outcomes.append(.init(stepID: skipped.id, result: nil,
                              verification: .skipped("A prerequisite was not verified.")))
      }
      index = validated.plan.steps.count
      return nil
    }
    activeStep = step.id
    return step
  }

  func execute(_ step: ActionStep, operation: () async -> TaskResult) async -> TaskResult? {
    guard let validated, activeStep == step.id, !executing,
          validated.plan.steps[index] == step else { return nil }
    executing = true
    let token = generation
    let result: TaskResult
    do {
      try validator.recheck(step, desktop: validated.desktop)
      guard !Task.isCancelled, token == generation else { return nil }
      if case .openRequestAccepted(let name) = step.expectedOutcome {
        result = openFolder(validated.desktop.appendingPathComponent(name, isDirectory: true))
      } else {
        result = await operation()
      }
    } catch {
      result = .error(error.localizedDescription)
    }
    guard !Task.isCancelled, token == generation, activeStep == step.id else { return nil }
    let verification = verifier.verify(step, result: result, desktop: validated.desktop)
    outcomes.append(.init(stepID: step.id, result: result, verification: verification))
    activeStep = nil
    executing = false
    index += 1
    if case .failed(let message) = verification { return .error(message) }
    return result
  }
}
