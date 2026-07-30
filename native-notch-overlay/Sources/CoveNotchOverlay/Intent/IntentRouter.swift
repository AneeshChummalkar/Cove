import Foundation

enum CoveIntent: Equatable {
  case task(TaskType)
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
