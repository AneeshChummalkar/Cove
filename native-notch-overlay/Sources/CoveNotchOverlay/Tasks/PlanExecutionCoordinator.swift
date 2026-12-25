import Foundation

/// Owns ordering and outcome state. The presenter supplies timing and existing approvals.
@MainActor
final class PlanExecutionCoordinator {
  private let clock: () -> Date
  private var timestamps: [UUID: ExecutionTimestamps] = [:]
  private let validator: PlanValidator
  private let verifier: ActionResultVerifier
  private let openFolder: (URL) -> TaskResult
  private var validated: ValidatedActionPlan?
  private var index = 0
  private var activeStep: UUID?
  private var executing = false
  private var generation = UUID()
  private var delivered = Set<UUID>()
  private(set) var executionOutcomes: [ExecutionOutcome] = []
  var summary: PlanOutcomeSummary {
    .init(outcomes: outcomes, expectedCount: validated?.plan.steps.count ?? outcomes.count)
  }
  private(set) var outcomes: [ActionStepOutcome] = []

  init(clock: @escaping () -> Date = Date.init, validator: PlanValidator = PlanValidator(), verifier: ActionResultVerifier = ActionResultVerifier(),
       openFolder: @escaping (URL) -> TaskResult = { UniversalOpenResolver.live().openValidatedFolder($0) }) {
    self.clock = clock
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
    executionOutcomes = []
    let received = clock()
    timestamps = Dictionary(uniqueKeysWithValues: plan.steps.map { ($0.id, ExecutionTimestamps(requestReceived: received)) })
    return true
  }

  func cancel() {
    generation = UUID()
    if let validated {
      for step in validated.plan.steps where !outcomes.contains(where: { $0.stepID == step.id }) {
        let outcome = ActionStepOutcome(stepID: step.id, result: nil, verification: .cancelled, failure: .cancellation, timestamps: timestamps[step.id] ?? .init())
        outcomes.append(outcome)
        executionOutcomes.append(.init(planID: validated.plan.id, step: step, outcome: outcome))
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
        let outcome = ActionStepOutcome(stepID: skipped.id, result: nil,
                              verification: .skipped("A prerequisite was not verified."), timestamps: timestamps[skipped.id] ?? .init())
        outcomes.append(outcome)
        executionOutcomes.append(.init(planID: validated.plan.id, step: skipped, outcome: outcome))
      }
      index = validated.plan.steps.count
      return nil
    }
    activeStep = step.id
    return step
  }

  func execute(_ step: ActionStep, operation: () async -> TaskResult) async -> TaskResult? {
    await executeReport(step) { .init(result: await operation()) }
  }

  func executeReport(_ step: ActionStep, operation: () async -> ActionExecutionReport) async -> TaskResult? {
    guard let validated, activeStep == step.id, !executing,
          validated.plan.steps[index] == step else { return nil }
    executing = true
    timestamps[step.id]?.executionStarted = clock()
    let token = generation
    let result: TaskResult
    var evidence: ActionEvidence?
    var failure: ExecutionFailureCategory?
    do {
      try validator.recheck(step, desktop: validated.desktop)
      guard !Task.isCancelled, token == generation else {
        if token == generation { cancel() }
        return nil
      }
      timestamps[step.id]?.operationDispatched = clock()
      if case .openRequestAccepted(let name) = step.expectedOutcome {
        result = openFolder(validated.desktop.appendingPathComponent(name, isDirectory: true))
      } else {
        let report = await operation()
        result = report.result
        evidence = report.evidence
        failure = report.failure
      }
      if token == generation { timestamps[step.id]?.operationReturned = clock() }
    } catch {
      failure = step.dependencies.isEmpty ? .invalidArguments : .externalStateChanged
      result = .error(error.localizedDescription)
    }
    guard !Task.isCancelled, token == generation, activeStep == step.id else {
      if token == generation { cancel() }
      return nil
    }
    let verification = verifier.verify(step, result: result, desktop: validated.desktop, evidence: evidence)
    timestamps[step.id]?.verificationCompleted = clock()
    let outcome = ActionStepOutcome(stepID: step.id, result: result, verification: verification, evidence: evidence, failure: failure, timestamps: timestamps[step.id] ?? .init())
    outcomes.append(outcome)
    executionOutcomes.append(.init(planID: validated.plan.id, step: step, outcome: outcome))
    activeStep = nil
    executing = false
    index += 1
    if case .failed(let message) = verification { return .error(message) }
    return result
  }
}
