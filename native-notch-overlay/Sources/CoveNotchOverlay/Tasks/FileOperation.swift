import Foundation

enum FileOperation: Equatable {
  case createFolder(String)
  case createFile(String)
  case rename(source: String, destination: String)
  case move(source: String, destination: String)
  case copy(source: String, destination: String)
  case duplicate(String)
  case delete(name: String, folderOnly: Bool)
  case compress(String)

  static func parse(_ input: String) -> FileOperation? {
    if let value = remainder(
      afterAny: [
        "create a new folder named ",
        "create a folder named ",
        "create folder named ",
        "create a new folder ",
        "create a folder ",
        "create folder "
      ],
      in: input
    ) {
      return .createFolder(value)
    }
    if let value = remainder(
      afterAny: [
        "create a new file named ",
        "create a file named ",
        "create file named ",
        "create a new file ",
        "create a file ",
        "create file "
      ],
      in: input
    ) {
      return .createFile(value)
    }
    if let parts = pair(command: "rename ", separator: " to ", input: input) {
      return .rename(source: parts.0, destination: parts.1)
    }
    if let parts = pair(command: "move ", separator: " to ", input: input) {
      return .move(source: parts.0, destination: parts.1)
    }
    if let parts = pair(command: "copy ", separator: " to ", input: input) {
      return .copy(source: parts.0, destination: parts.1)
    }
    if let value = remainder(after: "duplicate ", in: input) {
      return .duplicate(value)
    }
    if let value = remainder(after: "delete folder ", in: input) {
      return .delete(name: value, folderOnly: true)
    }
    if let value = remainder(after: "delete ", in: input) {
      return .delete(name: value, folderOnly: false)
    }
    if let value = remainder(after: "compress ", in: input) {
      return .compress(value)
    }
    return nil
  }

  private static func remainder(afterAny prefixes: [String], in input: String) -> String? {
    for prefix in prefixes {
      if let value = remainder(after: prefix, in: input) {
        return value
      }
    }
    return nil
  }

  private static func remainder(after prefix: String, in input: String) -> String? {
    guard input.lowercased().hasPrefix(prefix) else { return nil }
    let value = input.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
    return value.isEmpty ? nil : value
  }

  private static func pair(
    command: String,
    separator: String,
    input: String
  ) -> (String, String)? {
    guard input.lowercased().hasPrefix(command),
          let range = input.range(of: separator, options: .caseInsensitive, range: input.index(
            input.startIndex,
            offsetBy: command.count
          )..<input.endIndex) else {
      return nil
    }
    let source = input[input.index(input.startIndex, offsetBy: command.count)..<range.lowerBound]
      .trimmingCharacters(in: .whitespaces)
    let destination = input[range.upperBound...].trimmingCharacters(in: .whitespaces)
    return source.isEmpty || destination.isEmpty ? nil : (source, destination)
  }
}
