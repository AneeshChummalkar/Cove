import Foundation

enum CoveIntent: Equatable {
  case task(TaskType)
  case tasks([TaskType])
  case conversation
}

enum CoveCapability: Equatable {
  case conversation
  case calculation(String)
  case macAction(TaskType)
  case macActions([TaskType])
  case liveInformation(LiveInformationRequest)
}

enum TaskType: Equatable {
  case calculation(String)
  case openApp(String)
  case quitApp(String)
  case restartCove
  case restartMac
  case shutdownMac
  case sleepMac
  case logOutMac
  case lockMac
  case clarification(ActionClarification)
  case fileOperation(FileOperation)
  case confirmFileOperation
  case systemControl(SystemControlCommand)
  case liveInformation(LiveInformationRequest)
}

enum ActionClarification: Equatable {
  case restartTarget
  case closeTarget

  var question: String {
    switch self {
    case .restartTarget:
      return "Restart Cove or restart your Mac?"
    case .closeTarget:
      return "Close the current window or quit Cove?"
    }
  }
}

enum SystemControlCommand: Equatable {
  case brightness(LevelAdjustment)
  case volume(LevelAdjustment)
  case mute(Bool)
  case wifi(Bool)
  case bluetooth(Bool)
  case darkMode(Bool)
  case nightShift(Bool)
  case focus(Bool)
}

enum LevelAdjustment: Equatable {
  case increase
  case decrease
  case set(Int)
  case maximum
  case minimum
}

struct IntentRouter {
  private let calculator = DeterministicCalculator()
  private let liveInformationClassifier = LiveInformationClassifier()

  /// One fully anchored workflow grammar; does not relax general compound routing.
  func folderWorkflowName(in input: String) -> String? {
    let pattern = #"^Create a folder named ([A-Za-z0-9][A-Za-z0-9 _-]{0,99}?)(?: on my Desktop)?, then open it\.?$"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
          let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
          let range = Range(match.range(at: 1), in: input) else { return nil }
    return String(input[range])
  }

  func route(_ input: String) -> CoveIntent {
    switch classifyCapability(for: input) {
    case .conversation:
      return .conversation
    case .calculation(let expression):
      return .task(.calculation(expression))
    case .macAction(let task):
      return .task(task)
    case .macActions(let tasks):
      return .tasks(tasks)
    case .liveInformation(let request):
      return .task(.liveInformation(request))
    }
  }

  func classifyCapability(for input: String) -> CoveCapability {
    capability(for: routeByDeterministicPriority(input))
  }

  func unsupportedResponse(for input: String) -> String? {
    let pattern = #"\b(?:write (?:a |an )?(?:python|program|script)|summarize (?:this |a |the )?pdf|create (?:a |the )?presentation)\b"#
    guard input.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
    return "Cove doesn't currently support writing programs, summarizing PDFs, or creating presentations. No desktop actions were run."
  }

  /// Model planning may interpret a command, but cannot turn a question into one.
  func permitsActionPlanning(_ input: String) -> Bool {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard normalizedCommand(text).range(of: #"\b(?:and|then)$"#, options: .regularExpression) == nil else { return false }
    guard text.rangeOfCharacter(from: .controlCharacters) == nil,
          !text.contains(";"), !text.contains("that application"),
          !text.contains("that app"), !text.contains("do something"),
          !normalizedCommand(text).hasSuffix("open"),
          !text.contains(" and "), !text.contains(","), !text.contains(" then ") else { return false }
    return text.range(
      of: #"^(?:please\s+|(?:could|can|would) you\s+(?:please\s+)?)?(?:open|launch|start|quit|close|exit|stop|play|search|restart|shutdown|lock|create|rename|move|copy|delete|duplicate|compress|set|increase|decrease|enable|disable|turn|bring up)\s+"#,
      options: .regularExpression
    ) != nil
  }

  private func routeByDeterministicPriority(_ input: String) -> CoveIntent {
    guard normalizedCommand(input).range(of: #"\b(?:and|then)$"#, options: .regularExpression) == nil else { return .conversation }
    guard unsupportedResponse(for: input) == nil else { return .conversation }
    guard input.rangeOfCharacter(from: .controlCharacters.subtracting(.newlines)) == nil else {
      return .conversation
    }
    // Explicit clause boundaries never inherit a verb. Validate every clause before
    // returning any tasks; an unrecognized clause rejects the whole instruction.
    let clauses = input.replacingOccurrences(
      of: #"\s+(?:and(?:\s+then)?|then)\s+(?=(?:open|quit|play|calculate|write|summarize|create|increase|decrease)\b)|,\s*(?:then\s+)?(?=(?:open|quit|play|calculate|perform)\b)|;|\n|\.\s+(?=[A-Za-z])"#,
      with: "\n", options: [.regularExpression, .caseInsensitive])
      .components(separatedBy: "\n")
    if clauses.count > 1 {
      var tasks: [TaskType] = []
      for clause in clauses {
        switch routeByDeterministicPriority(clause) {
        case .task(let task): tasks.append(task)
        case .tasks(let nested): tasks.append(contentsOf: nested)
        case .conversation: return .conversation
        }
      }
      return .tasks(tasks)
    }
    if let compoundApplicationIntent = compoundApplicationIntent(in: input) {
      return compoundApplicationIntent
    }

    return routeSingleCommand(input)
  }

  private func capability(for intent: CoveIntent) -> CoveCapability {
    switch intent {
    case .conversation:
      return .conversation
    case .tasks(let tasks):
      return .macActions(tasks)
    case .task(.calculation(let expression)):
      return .calculation(expression)
    case .task(.liveInformation(let request)):
      return .liveInformation(request)
    case .task(let task):
      return .macAction(task)
    }
  }

  private func compoundApplicationIntent(in input: String) -> CoveIntent? {
    let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedInput = trimmedInput.lowercased()
    guard let command = ApplicationCommand.prefixes.first(where: normalizedInput.hasPrefix)
    else {
      return nil
    }

    let action = ApplicationCommand(command)

    let targetsInput = String(trimmedInput.dropFirst(command.count))
      .replacingOccurrences(
        of: #"\s+and\s+then\s+"#,
        with: ",",
        options: [.regularExpression, .caseInsensitive]
      )
      .replacingOccurrences(
        of: #"\s*,\s*(?:then\s+)?|\s+and\s+"#,
        with: "\n",
        options: [.regularExpression, .caseInsensitive]
      )
    var invalidTarget = false
    let taskTargets = targetsInput
      .components(separatedBy: "\n")
      .compactMap { target -> TaskType? in
        var target = target.trimmingCharacters(in: .whitespacesAndNewlines)
        var targetAction = action
        for prefix in ApplicationCommand.prefixes where target.lowercased().hasPrefix(prefix) {
          targetAction = ApplicationCommand(prefix)
          target = target.dropFirst(prefix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
          break
        }

        guard isExplicitTarget(target) else { invalidTarget = true; return nil }
        if let lifecycleTask = lifecycleTask(in: normalizedCommand(target)) {
          return lifecycleTask
        }
        return targetAction.task(for: applicationName(from: target))
      }

    if invalidTarget { return .conversation }
    guard taskTargets.count > 1 else { return nil }
    return .tasks(taskTargets)
  }

  private func commandPrefix(in input: String) -> String? {
    let normalizedInput = input
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()

    return ["open", "launch", "start", "quit", "close", "exit", "stop", "play", "search"].first {
      normalizedInput.hasPrefix("\($0) ")
    }
  }

  private func routeSingleCommand(_ input: String) -> CoveIntent {
    let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedInput = normalizedCommand(trimmedInput)

    if let lifecycleTask = lifecycleTask(in: normalizedInput) {
      return .task(lifecycleTask)
    }

    if let systemControl = systemControlCommand(in: normalizedInput) {
      return .task(.systemControl(systemControl))
    }

    if let applicationTask = applicationTask(in: trimmedInput) {
      return .task(applicationTask)
    }

    let calculationInput = trimmedInput.replacingOccurrences(
      of: "multiplied by", with: "*", options: .caseInsensitive)
    if calculator.isCalculationRequest(calculationInput) {
      return .task(.calculation(calculationInput))
    }

    for command in ["play ", "search "] where normalizedInput.hasPrefix(command) {
      let subject = normalizedInput
        .dropFirst(command.count)
        .trimmingCharacters(in: .whitespacesAndNewlines)
      if !subject.isEmpty {
        return .task(.openApp("\(command)\(subject)".localizedCapitalized))
      }
    }

    if ["yes", "confirm", "yes, delete it", "yes delete it"].contains(normalizedInput) {
      return .task(.confirmFileOperation)
    }

    if let operation = FileOperation.parse(trimmedInput) {
      return .task(.fileOperation(operation))
    }

    if let liveInformation = liveInformationClassifier.classify(trimmedInput) {
      return .task(.liveInformation(liveInformation))
    }

    return .conversation
  }

  private func lifecycleTask(in input: String) -> TaskType? {
    switch input {
    case "restart":
      return .clarification(.restartTarget)
    case "close":
      return .clarification(.closeTarget)
    case "restart cove":
      return .restartCove
    case "restart my mac", "restart the mac", "restart mac",
         "restart computer", "restart the computer", "restart my computer":
      return .restartMac
    case "shutdown", "shut down", "shutdown my mac", "shut down my mac",
         "shutdown the mac", "shut down the mac", "turn off my mac",
         "turn off the mac", "turn off my computer", "turn off the computer":
      return .shutdownMac
    case "put my mac to sleep", "put the mac to sleep", "sleep my mac",
         "sleep the mac", "sleep computer", "sleep the computer":
      return .sleepMac
    case "log out", "log me out", "log out of my mac", "log out of the mac", "sign out":
      return .logOutMac
    case "lock my mac", "lock the mac", "lock mac", "lock my computer",
         "lock the computer", "lock computer":
      return .lockMac
    default:
      return nil
    }
  }

  private func normalizedCommand(_ input: String) -> String {
    input
      .lowercased()
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
  }

  private func applicationTask(in input: String) -> TaskType? {
    let normalizedInput = input.lowercased()
    guard let prefix = ApplicationCommand.prefixes.first(where: normalizedInput.hasPrefix)
    else {
      return nil
    }

    let target = input.dropFirst(prefix.count)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard isExplicitTarget(String(target)) else { return nil }
    return ApplicationCommand(prefix).task(for: applicationName(from: target))
  }

  private func isExplicitTarget(_ target: String) -> Bool {
    let text = normalizedCommand(target)
    guard !text.isEmpty, text.count <= 200 else { return false }
    return !["that application", "that app", "it", "something", "the target", "the other browser", "and spotify"].contains(text)
      && text.range(of: #"[;\n]|\b(?:explain|write|summarize|why|what|calculate|play|search|create|perform|and|then)\b"#,
                    options: .regularExpression) == nil
  }

  private func applicationName(from target: String) -> String {
    target
      .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
      .localizedCapitalized
  }

  private func systemControlCommand(in input: String) -> SystemControlCommand? {
    if let adjustment = levelAdjustment(for: "brightness", in: input) {
      return .brightness(adjustment)
    }
    if let adjustment = levelAdjustment(for: "volume", in: input) {
      return .volume(adjustment)
    }

    switch normalizedToggleInput(input) {
    case "mute", "mute volume", "mute audio":
      return .mute(true)
    case "unmute", "unmute volume", "unmute audio":
      return .mute(false)
    case "turn wifi on", "enable wifi":
      return .wifi(true)
    case "turn wifi off", "disable wifi":
      return .wifi(false)
    case "turn bluetooth on", "enable bluetooth":
      return .bluetooth(true)
    case "turn bluetooth off", "disable bluetooth":
      return .bluetooth(false)
    case "enable dark mode", "turn dark mode on":
      return .darkMode(true)
    case "disable dark mode", "turn dark mode off":
      return .darkMode(false)
    case "enable night shift", "turn night shift on":
      return .nightShift(true)
    case "disable night shift", "turn night shift off":
      return .nightShift(false)
    case "enable focus", "turn focus on":
      return .focus(true)
    case "disable focus", "turn focus off":
      return .focus(false)
    default:
      return nil
    }
  }

  private func levelAdjustment(
    for control: String,
    in input: String
  ) -> LevelAdjustment? {
    let input = normalizedToggleInput(input)
    switch input {
    case "increase \(control)", "turn \(control) up", "\(control) up":
      return .increase
    case "decrease \(control)", "turn \(control) down", "\(control) down":
      return .decrease
    case "maximum \(control)", "set \(control) to maximum", "set \(control) to max":
      return .maximum
    case "minimum \(control)", "set \(control) to minimum", "set \(control) to min":
      return .minimum
    default:
      break
    }

    let pattern = "^(?:set )?\(control)(?: to)? ([0-9]{1,3})%?$"
    guard
      let expression = try? NSRegularExpression(pattern: pattern),
      let match = expression.firstMatch(
        in: input,
        range: NSRange(input.startIndex..., in: input)
      ),
      let valueRange = Range(match.range(at: 1), in: input),
      let value = Int(input[valueRange]),
      (0...100).contains(value)
    else {
      return nil
    }
    return .set(value)
  }

  private func normalizedToggleInput(_ input: String) -> String {
    input
      .replacingOccurrences(of: "wi-fi", with: "wifi")
      .replacingOccurrences(of: "wi fi", with: "wifi")
      .replacingOccurrences(
        of: #"\s+"#,
        with: " ",
        options: .regularExpression
      )
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  @discardableResult
  func routeAndLog(_ input: String) -> CoveIntent {
    let startedAt = DispatchTime.now().uptimeNanoseconds
    let intent = route(input)
    let elapsed = DispatchTime.now().uptimeNanoseconds - startedAt
    print(String(
      format: "[Diagnostics] capability=%@ deterministicBypass=%@ routingLatencyMs=%.2f",
      intent.logDescription,
      intent == .conversation ? "false" : "true",
      Double(elapsed) / 1_000_000
    ))
    return intent
  }
}

private extension CoveIntent {
  var logDescription: String {
    switch self {
    case .task(let taskType):
      return "task(\(taskType.logDescription))"
    case .tasks(let taskTypes):
      let tasks = taskTypes.map(\.logDescription).joined(separator: ", ")
      return "tasks([\(tasks)])"
    case .conversation:
      return "conversation"
    }
  }
}

private extension TaskType {
  var logDescription: String {
    switch self {
    case .calculation:
      return "calculation"
    case .openApp:
      return "openApplication"
    case .quitApp:
      return "quitApplication"
    case .restartCove:
      return "restartCove"
    case .restartMac:
      return "restartMac"
    case .shutdownMac:
      return "shutdownMac"
    case .sleepMac:
      return "sleepMac"
    case .logOutMac:
      return "logOutMac"
    case .lockMac:
      return "lockMac"
    case .clarification:
      return "clarification"
    case .fileOperation:
      return "fileOperation"
    case .confirmFileOperation:
      return "confirmFileOperation"
    case .systemControl:
      return "systemControl"
    case .liveInformation(let request):
      return "liveInformation(\(request.logDescription))"
    }
  }
}

private enum ApplicationCommand {
  case open
  case quit

  static let prefixes = [
    "open ", "launch ", "start ",
    "quit ", "close ", "exit ", "stop "
  ]

  init(_ prefix: String) {
    switch prefix.trimmingCharacters(in: .whitespacesAndNewlines) {
    case "quit", "close", "exit", "stop":
      self = .quit
    default:
      self = .open
    }
  }

  func task(for applicationName: String) -> TaskType {
    switch self {
    case .open:
      return .openApp(applicationName)
    case .quit:
      return .quitApp(applicationName)
    }
  }
}
