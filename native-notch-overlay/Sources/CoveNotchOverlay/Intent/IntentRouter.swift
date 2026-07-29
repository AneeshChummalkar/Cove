import Foundation

enum CoveIntent: Equatable {
  case task(TaskType)
  case conversation
}

enum TaskType: Equatable {
  case weather
  case openApp(String)
}

struct IntentRouter {
  func route(_ input: String) -> CoveIntent {
    let normalizedInput = input
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()

    switch normalizedInput {
    case "open safari", "launch safari":
      return .task(.openApp("Safari"))
    case "open chrome":
      return .task(.openApp("Chrome"))
    case "open finder":
      return .task(.openApp("Finder"))
    default:
      let words = normalizedInput.split { !$0.isLetter }
      return words.contains("weather") ? .task(.weather) : .conversation
    }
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
    }
  }
}
