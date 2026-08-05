import Foundation

@MainActor
final class TaskPresentationViewModel: ObservableObject {
  @Published private(set) var state: TaskPresentationState = .idle
  @Published private(set) var activityKind: TaskActivityKind?

  var onPresentationFinished: (() -> Void)?

  private let executor: TaskExecutor
  private let thinkingDisplayDurationNanoseconds: UInt64
  private let minimumExecutionDurationNanoseconds: UInt64
  private let resultDisplayDurationNanoseconds: UInt64
  private var presentationTask: Task<Void, Never>?

  init(
    executor: TaskExecutor = TaskExecutor(),
    thinkingDisplayDurationNanoseconds: UInt64 = 650_000_000,
    minimumExecutionDurationNanoseconds: UInt64 = 750_000_000,
    resultDisplayDurationNanoseconds: UInt64 = 1_350_000_000
  ) {
    self.executor = executor
    self.thinkingDisplayDurationNanoseconds = thinkingDisplayDurationNanoseconds
    self.minimumExecutionDurationNanoseconds = minimumExecutionDurationNanoseconds
    self.resultDisplayDurationNanoseconds = resultDisplayDurationNanoseconds
  }

  deinit {
    presentationTask?.cancel()
  }

  func present(_ task: TaskType) {
    present([task])
  }

  func present(_ tasks: [TaskType]) {
    guard let firstTask = tasks.first else { return }

    presentationTask?.cancel()
    activityKind = Self.activityKind(for: firstTask)
    state = .thinking
    let thinkingDuration = thinkingDisplayDurationNanoseconds

    presentationTask = Task { @MainActor [weak self] in
      guard let self else { return }

      for (index, task) in tasks.enumerated() {
        if index > 0 {
          activityKind = Self.activityKind(for: task)
          state = .thinking
        }

        try? await Task.sleep(nanoseconds: thinkingDuration)
        guard !Task.isCancelled else { return }

        state = .executing(Self.executingMessage(for: task))
        await Task.yield()
        guard !Task.isCancelled else { return }

        let executionStartedAt = DispatchTime.now().uptimeNanoseconds
        let result = executor.execute(task)
        let executionElapsed = DispatchTime.now().uptimeNanoseconds - executionStartedAt
        if executionElapsed < minimumExecutionDurationNanoseconds {
          try? await Task.sleep(
            nanoseconds: minimumExecutionDurationNanoseconds - executionElapsed
          )
        }
        guard !Task.isCancelled else { return }

        let resultState = Self.presentationState(for: result, task: task)
        state = resultState

        if case .failure = resultState {
          try? await Task.sleep(nanoseconds: resultDisplayDurationNanoseconds)
          guard !Task.isCancelled else { return }
        }
      }

      state = .idle
      activityKind = nil
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  private static func activityKind(for task: TaskType) -> TaskActivityKind {
    switch task {
    case .weather:
      return .search
    case .openApp(let name):
      return name.lowercased().hasPrefix("search ") ? .search : .systemAction
    case .fileOperation, .confirmFileOperation:
      return .systemAction
    }
  }

  private static func executingMessage(for task: TaskType) -> String {
    switch task {
    case .weather:
      return "Preparing weather..."
    case .openApp(let appName):
      return "Opening \(appName)..."
    case .fileOperation, .confirmFileOperation:
      return "Working with files..."
    }
  }

  private static func presentationState(
    for result: TaskResult,
    task: TaskType
  ) -> TaskPresentationState {
    switch result {
    case .status(let message):
      if case .openApp(let appName) = task, message == "Opened \(appName)" {
        return .success("\(appName) Opened")
      }
      return .success(message)
    case .conversation(let message):
      return .success(message)
    case .error(let message):
      return .failure(message)
    case .nativeCard:
      return .success("Task completed")
    }
  }
}

enum TaskActivityKind: Equatable {
  case systemAction
  case search
}
