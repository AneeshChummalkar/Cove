import Foundation

enum PlanSemantics: Equatable {
  case independentSequence
  case dependentWorkflow
}

enum ExpectedActionOutcome: Equatable {
  case executorReported
  case folderExists(String)
  case openRequestAccepted(String)
}

struct ActionStep: Equatable, Identifiable {
  let id: UUID
  let task: TaskType
  let dependencies: Set<UUID>
  let expectedOutcome: ExpectedActionOutcome

  init(id: UUID = UUID(), task: TaskType, dependencies: Set<UUID> = [],
       expectedOutcome: ExpectedActionOutcome = .executorReported) {
    self.id = id
    self.task = task
    self.dependencies = dependencies
    self.expectedOutcome = expectedOutcome
  }
}

struct ActionPlan: Equatable, Identifiable {
  let id: UUID
  let semantics: PlanSemantics
  let steps: [ActionStep]

  static func independent(_ tasks: [TaskType], id: UUID = UUID()) -> ActionPlan {
    ActionPlan(id: id, semantics: .independentSequence,
               steps: tasks.map { ActionStep(task: $0) })
  }

  static func createAndOpenFolder(_ name: String, id: UUID = UUID()) -> ActionPlan {
    let create = ActionStep(task: .fileOperation(.createFolder(name)),
                            expectedOutcome: .folderExists(name))
    let open = ActionStep(task: .openApp(name), dependencies: [create.id],
                          expectedOutcome: .openRequestAccepted(name))
    return ActionPlan(id: id, semantics: .dependentWorkflow, steps: [create, open])
  }
}
