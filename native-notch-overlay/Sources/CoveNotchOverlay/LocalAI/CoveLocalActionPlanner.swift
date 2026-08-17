import Foundation

struct CoveLocalActionPlanner: LocalActionPlanning {
  private let runtime: CoveLocalRuntime

  init(runtime: CoveLocalRuntime = .shared) {
    self.runtime = runtime
  }

  func plan(input: String) async throws -> LocalActionPlan {
    try await runtime.planActions(input: input)
  }
}
