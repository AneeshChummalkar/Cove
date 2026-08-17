import AppKit
import ApplicationServices
import IOKit.pwr_mgt

enum CoveLifecycleAction: Equatable {
  case quit
  case restart
}

enum MacLifecycleAction: Equatable {
  case restart
  case shutdown
  case sleep
  case logOut
  case lock
}

enum CoveRelaunchTarget: Equatable {
  case application(URL)
  case executable(URL, arguments: [String])
}

struct CoveRelaunchTargetResolver {
  let bundleURL: URL
  let executableURL: URL?
  let arguments: [String]

  func resolve() -> CoveRelaunchTarget? {
    var candidate = bundleURL
    while candidate.path != "/" {
      if candidate.pathExtension.caseInsensitiveCompare("app") == .orderedSame {
        return .application(candidate)
      }
      candidate.deleteLastPathComponent()
    }
    return executableURL.map { .executable($0, arguments: arguments) }
  }
}

@MainActor
struct CoveRelaunchDependencies {
  let target: () -> CoveRelaunchTarget?
  let currentProcessIdentifier: () -> pid_t
  let launchAndVerifyReplacement: (CoveRelaunchTarget, pid_t) async -> Bool
  let terminateCurrentProcess: () -> Void

  static func live() -> CoveRelaunchDependencies {
    CoveRelaunchDependencies(
      target: {
        CoveRelaunchTargetResolver(
          bundleURL: Bundle.main.bundleURL,
          executableURL: Bundle.main.executableURL,
          arguments: Array(CommandLine.arguments.dropFirst())
        ).resolve()
      },
      currentProcessIdentifier: { ProcessInfo.processInfo.processIdentifier },
      launchAndVerifyReplacement: { target, currentPID in
        switch target {
        case .application(let applicationURL):
          let configuration = NSWorkspace.OpenConfiguration()
          configuration.activates = false
          configuration.createsNewApplicationInstance = true
          let replacement: NSRunningApplication? = await withCheckedContinuation { continuation in
            NSWorkspace.shared.openApplication(
              at: applicationURL,
              configuration: configuration
            ) { application, _ in
              continuation.resume(returning: application)
            }
          }
          return replacement.map {
            $0.processIdentifier != currentPID && !$0.isTerminated
          } ?? false

        case .executable(let executableURL, let arguments):
          let replacement = Process()
          replacement.executableURL = executableURL
          replacement.arguments = arguments
          var environment = ProcessInfo.processInfo.environment
          environment["COVE_RELAUNCHED_FROM_PID"] = String(currentPID)
          replacement.environment = environment
          do {
            try replacement.run()
            try? await Task.sleep(nanoseconds: 250_000_000)
            return replacement.isRunning
          } catch {
            return false
          }
        }
      },
      terminateCurrentProcess: {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
          NSApp.terminate(nil)
        }
      }
    )
  }
}

@MainActor
struct NativeCoveLifecycleExecutor {
  private let dependencies: CoveRelaunchDependencies

  init(dependencies: CoveRelaunchDependencies? = nil) {
    self.dependencies = dependencies ?? .live()
  }

  func execute(_ action: CoveLifecycleAction) async -> TaskResult {
    switch action {
    case .quit:
      dependencies.terminateCurrentProcess()
      return .status("Cove is quitting.")
    case .restart:
      return await restart()
    }
  }

  private func restart() async -> TaskResult {
    guard let target = dependencies.target() else {
      return .error("Cove couldn’t locate its executable to relaunch.")
    }
    let currentPID = dependencies.currentProcessIdentifier()
    guard await dependencies.launchAndVerifyReplacement(target, currentPID) else {
      return .error("Cove couldn’t relaunch.")
    }
    dependencies.terminateCurrentProcess()
    return .status("Cove restarted.")
  }
}

@MainActor
struct NativeMacLifecycleExecutor {
  func execute(_ action: MacLifecycleAction) async -> TaskResult {
    switch action {
    case .restart:
      return executeSystemEventsCommand(
        "restart",
        acceptedMessage: "Restart request accepted by macOS.",
        failureMessage: "Couldn’t restart the Mac."
      )
    case .shutdown:
      return executeSystemEventsCommand(
        "shut down",
        acceptedMessage: "Shut down request accepted by macOS.",
        failureMessage: "Couldn’t shut down the Mac."
      )
    case .logOut:
      return executeSystemEventsCommand(
        "log out",
        acceptedMessage: "Log out request accepted by macOS.",
        failureMessage: "Couldn’t log out."
      )
    case .sleep:
      return sleepMac()
    case .lock:
      return await lockMac()
    }
  }

  private func executeSystemEventsCommand(
    _ command: String,
    acceptedMessage: String,
    failureMessage: String
  ) -> TaskResult {
    // The command is selected exclusively from the typed enum above. NSAppleScript
    // delegates authorization to macOS Automation/TCC and never executes shell text.
    guard let script = NSAppleScript(
      source: "tell application \"System Events\" to \(command)"
    ) else {
      return .error(failureMessage)
    }

    var errorInfo: NSDictionary?
    _ = script.executeAndReturnError(&errorInfo)
    guard let errorInfo else {
      return .status(acceptedMessage)
    }

    if (errorInfo[NSAppleScript.errorNumber] as? Int) == -1743 {
      return .error(
        "Allow Cove to control System Events in System Settings, then try again."
      )
    }
    return .error(failureMessage)
  }

  private func sleepMac() -> TaskResult {
    let connection = IOPMFindPowerManagement(mach_port_t(MACH_PORT_NULL))
    guard connection != 0 else {
      return .error("Couldn’t put the Mac to sleep.")
    }
    defer { IOServiceClose(connection) }

    guard IOPMSleepSystem(connection) == kIOReturnSuccess else {
      return .error("Couldn’t put the Mac to sleep.")
    }
    return .status("Sleep request accepted by macOS.")
  }

  private func lockMac() async -> TaskResult {
    guard AXIsProcessTrusted() else {
      let options = [
        kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
      ] as CFDictionary
      _ = AXIsProcessTrustedWithOptions(options)
      return .error("Allow Accessibility for Cove to lock the Mac, then try again.")
    }

    guard let source = CGEventSource(stateID: .hidSystemState),
          let keyDown = CGEvent(
            keyboardEventSource: source,
            virtualKey: 12,
            keyDown: true
          ),
          let keyUp = CGEvent(
            keyboardEventSource: source,
            virtualKey: 12,
            keyDown: false
          ) else {
      return .error("Couldn’t lock the Mac.")
    }

    keyDown.flags = [.maskCommand, .maskControl]
    keyUp.flags = [.maskCommand, .maskControl]
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)

    for _ in 0..<15 {
      try? await Task.sleep(nanoseconds: 100_000_000)
      if isScreenLocked {
        return .status("Mac locked.")
      }
    }
    return .error("Couldn’t verify that the Mac locked.")
  }

  private var isScreenLocked: Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else {
      return false
    }
    return session["CGSSessionScreenIsLocked"] as? Bool ?? false
  }
}
