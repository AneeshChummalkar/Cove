import Foundation

@MainActor
final class TaskPresentationViewModel: ObservableObject {
  @Published private(set) var state: TaskPresentationState = .idle

  var onPresentationFinished: (() -> Void)?

  private let executor: TaskExecutor
  private let resultDisplayDurationNanoseconds: UInt64
  private var presentationTask: Task<Void, Never>?

  init(
    executor: TaskExecutor = TaskExecutor(),
    resultDisplayDurationNanoseconds: UInt64 = 1_750_000_000
  ) {
    self.executor = executor
    self.resultDisplayDurationNanoseconds = resultDisplayDurationNanoseconds
  }

  deinit {
    presentationTask?.cancel()
  }

  func present(_ task: TaskType) {
    presentationTask?.cancel()
    state = .executing(Self.executingMessage(for: task))

    presentationTask = Task { @MainActor [weak self] in
      await Task.yield()
      guard !Task.isCancelled, let self else { return }

      let result = executor.execute(task)
      state = Self.presentationState(for: result, task: task)

      try? await Task.sleep(nanoseconds: resultDisplayDurationNanoseconds)
      guard !Task.isCancelled else { return }

      state = .idle
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  private static func executingMessage(for task: TaskType) -> String {
    switch task {
    case .weather:
      return "Preparing weather..."
    case .openApp(let appName):
      return "Opening \(appName)..."
    }
  }

  private static func presentationState(
    for result: TaskResult,
    task: TaskType
  ) -> TaskPresentationState {
    switch result {
    case .status(let message):
      if task == .openApp("Safari"), message == "Opened Safari" {
        return .success("Safari Opened")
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
