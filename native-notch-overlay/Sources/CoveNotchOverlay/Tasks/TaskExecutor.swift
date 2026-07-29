import AppKit

struct TaskExecutor {
  private let log: (String) -> Void
  private let launchSafari: () -> Bool

  init(
    log: @escaping (String) -> Void = { print($0) },
    launchSafari: @escaping () -> Bool = TaskExecutor.launchSafari
  ) {
    self.log = log
    self.launchSafari = launchSafari
  }

  func execute(_ task: TaskType) -> TaskResult {
    switch task {
    case .weather:
      log("Executing Weather Task")
      return .status("Preparing weather…")
    case .openApp(let appName):
      log("Executing OpenApp(\(appName))")
      if appName == "Safari" {
        return launchSafari()
          ? .status("Opened Safari")
          : .error("Unable to open Safari.")
      }
      return .status("Opening \(appName)…")
    }
  }

  private static func launchSafari() -> Bool {
    guard let safariURL = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Safari"
    ) else {
      return false
    }

    return NSWorkspace.shared.open(safariURL)
  }
}
