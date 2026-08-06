import Foundation

enum CoveIntent: Equatable {
  case task(TaskType)
  case tasks([TaskType])
  case conversation
}

enum TaskType: Equatable {
  case weather
  case openApp(String)
  case fileOperation(FileOperation)
  case confirmFileOperation
  case systemControl(SystemControlCommand)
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
  func route(_ input: String) -> CoveIntent {
    if let compoundOpenIntent = compoundOpenIntent(in: input) {
      return compoundOpenIntent
    }

    let commandInputs = input
      .replacingOccurrences(
        of: #"\s+and\s+then\s+"#,
        with: "\n",
        options: [.regularExpression, .caseInsensitive]
      )
      .components(separatedBy: CharacterSet(charactersIn: ".;\n"))
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }

    if commandInputs.count > 1 {
      let sharedCommand = commandPrefix(in: commandInputs[0])
      let intents = commandInputs.enumerated().map { index, commandInput in
        let normalizedCommand: String
        if index > 0, let sharedCommand, commandPrefix(in: commandInput) == nil {
          normalizedCommand = "\(sharedCommand) \(commandInput)"
        } else {
          normalizedCommand = commandInput
        }
        return routeSingleCommand(normalizedCommand)
      }
      let tasks = intents.compactMap { intent -> TaskType? in
        guard case .task(let task) = intent else { return nil }
        return task
      }
      if tasks.count == commandInputs.count {
        return .tasks(tasks)
      }
    }

    return routeSingleCommand(input)
  }

  private func compoundOpenIntent(in input: String) -> CoveIntent? {
    let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedInput = trimmedInput.lowercased()
    guard let command = ["open ", "launch "].first(where: normalizedInput.hasPrefix)
    else {
      return nil
    }

    let targetsInput = String(trimmedInput.dropFirst(command.count))
      .replacingOccurrences(
        of: #"\s+and\s+then\s+"#,
        with: ",",
        options: [.regularExpression, .caseInsensitive]
      )
      .replacingOccurrences(
        of: #"\s*,\s*|\s+and\s+"#,
        with: "\n",
        options: [.regularExpression, .caseInsensitive]
      )
    let targets = targetsInput
      .components(separatedBy: "\n")
      .map { target in
        var target = target.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["open ", "launch "] where target.lowercased().hasPrefix(prefix) {
          target = target.dropFirst(prefix.count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
          break
        }
        return target
      }

    guard targets.count > 1, targets.allSatisfy({ !$0.isEmpty }) else { return nil }
    return .tasks(targets.map { .openApp($0.localizedCapitalized) })
  }

  private func commandPrefix(in input: String) -> String? {
    let normalizedInput = input
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()

    return ["open", "launch", "play", "search"].first {
      normalizedInput.hasPrefix("\($0) ")
    }
  }

  private func routeSingleCommand(_ input: String) -> CoveIntent {
    let trimmedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedInput = trimmedInput.lowercased()

    if let systemControl = systemControlCommand(in: normalizedInput) {
      return .task(.systemControl(systemControl))
    }

    for command in ["open ", "launch "] where normalizedInput.hasPrefix(command) {
      let appName = normalizedInput
        .dropFirst(command.count)
        .trimmingCharacters(in: .whitespacesAndNewlines)

      if !appName.isEmpty {
        return .task(.openApp(appName.localizedCapitalized))
      }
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

    let words = normalizedInput.split { !$0.isLetter }
    return words.contains("weather") ? .task(.weather) : .conversation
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
    let intent = route(input)
    print("[IntentRouter] Detected intent: \(intent.logDescription)")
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
    case .weather:
      return "weather"
    case .openApp(let appName):
      return "openApp(\(appName))"
    case .fileOperation(let operation):
      return "fileOperation(\(operation))"
    case .confirmFileOperation:
      return "confirmFileOperation"
    case .systemControl(let command):
      return "systemControl(\(command))"
    }
  }
}
