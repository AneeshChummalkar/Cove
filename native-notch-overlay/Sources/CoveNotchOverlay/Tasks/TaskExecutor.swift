struct TaskExecutor {
  private let log: (String) -> Void
  private let openResolver: (String) -> TaskResult
  private let fileOperationExecutor: FileOperationExecutor

  init(
    log: @escaping (String) -> Void = { print($0) },
    openResolver: @escaping (String) -> TaskResult = {
      UniversalOpenResolver.live().resolveAndOpen($0)
    },
    fileOperationExecutor: FileOperationExecutor = FileOperationExecutor()
  ) {
    self.log = log
    self.openResolver = openResolver
    self.fileOperationExecutor = fileOperationExecutor
  }

  func execute(_ task: TaskType) -> TaskResult {
    switch task {
    case .weather:
      log("Executing Weather Task")
      return .status("Preparing weather…")
    case .openApp(let appName):
      log("Executing OpenApp(\(appName))")
      return openResolver(appName)
    case .fileOperation(let operation):
      log("Executing FileOperation(\(operation))")
      return fileOperationExecutor.execute(operation)
    case .confirmFileOperation:
      log("Executing ConfirmFileOperation")
      return fileOperationExecutor.confirmPendingOperation()
    }
  }
}
