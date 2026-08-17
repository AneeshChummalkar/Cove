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
  private let informationalResultDisplayDurationNanoseconds: UInt64
  private var presentationTask: Task<Void, Never>?

  init(
    executor: TaskExecutor = TaskExecutor(),
    thinkingDisplayDurationNanoseconds: UInt64 = 650_000_000,
    minimumExecutionDurationNanoseconds: UInt64 = 750_000_000,
    resultDisplayDurationNanoseconds: UInt64 = 1_350_000_000,
    informationalResultDisplayDurationNanoseconds: UInt64 = 5_000_000_000
  ) {
    self.executor = executor
    self.thinkingDisplayDurationNanoseconds = thinkingDisplayDurationNanoseconds
    self.minimumExecutionDurationNanoseconds = minimumExecutionDurationNanoseconds
    self.resultDisplayDurationNanoseconds = resultDisplayDurationNanoseconds
    self.informationalResultDisplayDurationNanoseconds = informationalResultDisplayDurationNanoseconds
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
        let result = await executor.execute(task)
        let executionElapsed = DispatchTime.now().uptimeNanoseconds - executionStartedAt
        if executionElapsed < minimumExecutionDurationNanoseconds {
          try? await Task.sleep(
            nanoseconds: minimumExecutionDurationNanoseconds - executionElapsed
          )
        }
        guard !Task.isCancelled else { return }

        let resultState = Self.presentationState(for: result, task: task)
        state = resultState

        let resultDuration = task.isInformational
          ? informationalResultDisplayDurationNanoseconds
          : resultDisplayDurationNanoseconds
        if case .failure = resultState {
          try? await Task.sleep(nanoseconds: resultDuration)
          guard !Task.isCancelled else { return }
        } else if task.holdsResultForReading {
          try? await Task.sleep(nanoseconds: resultDuration)
          guard !Task.isCancelled else { return }
        }
      }

      state = .idle
      activityKind = nil
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  func presentSafetyRejection(_ message: String) {
    presentationTask?.cancel()
    activityKind = .systemAction
    state = .failure(message)
    let resultDuration = resultDisplayDurationNanoseconds
    presentationTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: resultDuration)
      guard let self, !Task.isCancelled else { return }
      state = .idle
      activityKind = nil
      presentationTask = nil
      onPresentationFinished?()
    }
  }

  private static func activityKind(for task: TaskType) -> TaskActivityKind {
    switch task {
    case .calculation, .liveInformation:
      return .search
    case .openApp(let name):
      return name.lowercased().hasPrefix("search ") ? .search : .systemAction
    case .quitApp:
      return .systemAction
    case .fileOperation, .confirmFileOperation:
      return .systemAction
    case .systemControl:
      return .systemAction
    }
  }

  private static func executingMessage(for task: TaskType) -> String {
    switch task {
    case .calculation:
      return "Calculating..."
    case .openApp(let appName):
      return "Opening \(appName)..."
    case .quitApp(let appName):
      return "Quitting \(appName)..."
    case .fileOperation, .confirmFileOperation:
      return "Working with files..."
    case .systemControl(let command):
      return command.executingMessage
    case .liveInformation:
      return "Checking live information..."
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

private extension TaskType {
  var isInformational: Bool {
    if case .liveInformation = self { return true }
    return false
  }

  var holdsResultForReading: Bool {
    switch self {
    case .calculation, .systemControl, .liveInformation:
      return true
    default:
      return false
    }
  }
}

private extension SystemControlCommand {
  var executingMessage: String {
    switch self {
    case .brightness(.increase):
      return "Increasing brightness..."
    case .brightness(.decrease):
      return "Decreasing brightness..."
    case .brightness:
      return "Setting brightness..."
    case .volume(.increase):
      return "Increasing volume..."
    case .volume(.decrease):
      return "Decreasing volume..."
    case .volume:
      return "Setting volume..."
    case .mute(true):
      return "Muting..."
    case .mute(false):
      return "Unmuting..."
    case .wifi(true):
      return "Enabling Wi-Fi..."
    case .wifi(false):
      return "Disabling Wi-Fi..."
    case .bluetooth(true):
      return "Enabling Bluetooth..."
    case .bluetooth(false):
      return "Disabling Bluetooth..."
    case .darkMode(true):
      return "Enabling Dark Mode..."
    case .darkMode(false):
      return "Disabling Dark Mode..."
    case .nightShift(true):
      return "Enabling Night Shift..."
    case .nightShift(false):
      return "Disabling Night Shift..."
    case .focus(true):
      return "Enabling Focus..."
    case .focus(false):
      return "Disabling Focus..."
    }
  }
}

enum TaskActivityKind: Equatable {
  case systemAction
  case search
}
