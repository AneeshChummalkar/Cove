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
}

struct IntentRouter {
  func route(_ input: String) -> CoveIntent {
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
    }
  }
}
