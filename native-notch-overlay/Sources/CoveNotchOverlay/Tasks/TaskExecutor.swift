struct TaskExecutor {
  private let log: (String) -> Void

  init(log: @escaping (String) -> Void = { print($0) }) {
    self.log = log
  }

  func execute(_ task: TaskType) -> TaskResult {
    switch task {
    case .weather:
      log("Executing Weather Task")
      return .status("Preparing weather…")
    case .openApp(let appName):
      log("Executing OpenApp(\(appName))")
      return .status("Opening \(appName)…")
    }
  }
}
