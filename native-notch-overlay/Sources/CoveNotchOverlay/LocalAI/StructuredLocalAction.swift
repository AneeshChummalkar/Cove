import Foundation

enum LocalToolName: String, CaseIterable, Codable, Sendable {
  case openApplication
  case quitApplication
  case restartCove
  case restartMac
  case shutdownMac
  case sleepMac
  case logOutMac
  case lockMac
  case createFolder
  case createFile
  case renameItem
  case moveItem
  case copyItem
  case duplicateItem
  case deleteItem
  case deleteFolder
  case compressItem
  case adjustBrightness
  case adjustVolume
  case setMute
  case setWiFi
  case setBluetooth
  case setDarkMode
  case setNightShift
  case setFocus
}

enum LocalLevelAdjustment: String, CaseIterable, Codable, Sendable {
  case increase
  case decrease
  case set
  case maximum
  case minimum
}

/// Data-only request emitted by the local model. It has no executor reference and
/// cannot invoke macOS APIs. Optional fields are interpreted only by the converter
/// for the selected tool.
struct StructuredLocalActionRequest: Equatable, Codable, Sendable {
  let tool: LocalToolName
  let target: String?
  let destination: String?
  let adjustment: LocalLevelAdjustment?
  let value: Int?
  let enabled: Bool?

  init(
    tool: LocalToolName,
    target: String? = nil,
    destination: String? = nil,
    adjustment: LocalLevelAdjustment? = nil,
    value: Int? = nil,
    enabled: Bool? = nil
  ) {
    self.tool = tool
    self.target = target
    self.destination = destination
    self.adjustment = adjustment
    self.value = value
    self.enabled = enabled
  }
}

enum LocalActionPlan: Equatable, Sendable {
  case conversation
  case actions([StructuredLocalActionRequest])
}

protocol LocalActionPlanning: Sendable {
  func plan(input: String) async throws -> LocalActionPlan
}

enum StructuredLocalActionError: LocalizedError, Equatable {
  case missingArgument(tool: LocalToolName, argument: String)
  case invalidLevel(Int)
  case rejected(String)

  var errorDescription: String? {
    switch self {
    case .missingArgument:
      return "Cove Local produced an incomplete action request."
    case .invalidLevel:
      return "Cove Local requested a level outside 0–100%."
    case .rejected(let message):
      return message
    }
  }
}

struct StructuredLocalActionConverter {
  private let safetyPolicy: ActionSafetyPolicy

  init(safetyPolicy: ActionSafetyPolicy = ActionSafetyPolicy()) {
    self.safetyPolicy = safetyPolicy
  }

  func actionPlan(from requests: [StructuredLocalActionRequest], id: UUID = UUID()) throws -> ActionPlan {
    .independent(try validatedTasks(from: requests), id: id)
  }

  func validatedTasks(from requests: [StructuredLocalActionRequest]) throws -> [TaskType] {
    guard !requests.isEmpty else { return [] }

    return try requests.map { request in
      let task = try task(from: request)
      if case .deny(let message) = safetyPolicy.evaluate(task) {
        throw StructuredLocalActionError.rejected(message)
      }
      return task
    }
  }

  private func task(from request: StructuredLocalActionRequest) throws -> TaskType {
    switch request.tool {
    case .openApplication:
      return .openApp(try required(request.target, for: request.tool, named: "target"))
    case .quitApplication:
      return .quitApp(try required(request.target, for: request.tool, named: "target"))
    case .restartCove:
      return .restartCove
    case .restartMac:
      return .restartMac
    case .shutdownMac:
      return .shutdownMac
    case .sleepMac:
      return .sleepMac
    case .logOutMac:
      return .logOutMac
    case .lockMac:
      return .lockMac
    case .createFolder:
      return .fileOperation(
        .createFolder(try required(request.target, for: request.tool, named: "target"))
      )
    case .createFile:
      return .fileOperation(
        .createFile(try required(request.target, for: request.tool, named: "target"))
      )
    case .renameItem:
      return .fileOperation(.rename(
        source: try required(request.target, for: request.tool, named: "target"),
        destination: try required(
          request.destination,
          for: request.tool,
          named: "destination"
        )
      ))
    case .moveItem:
      return .fileOperation(.move(
        source: try required(request.target, for: request.tool, named: "target"),
        destination: try required(
          request.destination,
          for: request.tool,
          named: "destination"
        )
      ))
    case .copyItem:
      return .fileOperation(.copy(
        source: try required(request.target, for: request.tool, named: "target"),
        destination: try required(
          request.destination,
          for: request.tool,
          named: "destination"
        )
      ))
    case .duplicateItem:
      return .fileOperation(
        .duplicate(try required(request.target, for: request.tool, named: "target"))
      )
    case .deleteItem:
      return .fileOperation(.delete(
        name: try required(request.target, for: request.tool, named: "target"),
        folderOnly: false
      ))
    case .deleteFolder:
      return .fileOperation(.delete(
        name: try required(request.target, for: request.tool, named: "target"),
        folderOnly: true
      ))
    case .compressItem:
      return .fileOperation(
        .compress(try required(request.target, for: request.tool, named: "target"))
      )
    case .adjustBrightness:
      return .systemControl(.brightness(try levelAdjustment(from: request)))
    case .adjustVolume:
      return .systemControl(.volume(try levelAdjustment(from: request)))
    case .setMute:
      return .systemControl(.mute(try required(request.enabled, for: request.tool)))
    case .setWiFi:
      return .systemControl(.wifi(try required(request.enabled, for: request.tool)))
    case .setBluetooth:
      return .systemControl(.bluetooth(try required(request.enabled, for: request.tool)))
    case .setDarkMode:
      return .systemControl(.darkMode(try required(request.enabled, for: request.tool)))
    case .setNightShift:
      return .systemControl(.nightShift(try required(request.enabled, for: request.tool)))
    case .setFocus:
      return .systemControl(.focus(try required(request.enabled, for: request.tool)))
    }
  }

  private func levelAdjustment(from request: StructuredLocalActionRequest) throws -> LevelAdjustment {
    guard let adjustment = request.adjustment else {
      throw StructuredLocalActionError.missingArgument(
        tool: request.tool,
        argument: "adjustment"
      )
    }
    switch adjustment {
    case .increase: return .increase
    case .decrease: return .decrease
    case .maximum: return .maximum
    case .minimum: return .minimum
    case .set:
      guard let value = request.value else {
        throw StructuredLocalActionError.missingArgument(
          tool: request.tool,
          argument: "value"
        )
      }
      guard (0...100).contains(value) else {
        throw StructuredLocalActionError.invalidLevel(value)
      }
      return .set(value)
    }
  }

  private func required(
    _ value: String?,
    for tool: LocalToolName,
    named argument: String
  ) throws -> String {
    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
          !value.isEmpty else {
      throw StructuredLocalActionError.missingArgument(tool: tool, argument: argument)
    }
    return value
  }

  private func required(_ value: Bool?, for tool: LocalToolName) throws -> Bool {
    guard let value else {
      throw StructuredLocalActionError.missingArgument(tool: tool, argument: "enabled")
    }
    return value
  }
}
