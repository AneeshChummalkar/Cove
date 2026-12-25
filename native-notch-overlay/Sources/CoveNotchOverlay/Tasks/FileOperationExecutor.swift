import Foundation

final class FileOperationExecutor {
  private let resolver: UniversalOpenResolver
  private let fileManager: FileManager
  private let compress: (URL, URL) throws -> Void
  private let trash: (URL) throws -> Void
  private var recordFailure: (ExecutionFailureCategory) -> Void = { _ in }
  private var recordEvidence: (ActionEvidence) -> Void = { _ in }
  private var pendingOperation: FileOperation?

  init(
    resolver: UniversalOpenResolver = .live(),
    fileManager: FileManager = .default,
    compress: @escaping (URL, URL) throws -> Void = FileOperationExecutor.compressItem,
    trash: @escaping (URL) throws -> Void = FileOperationExecutor.trashItem
  ) {
    self.resolver = resolver
    self.fileManager = fileManager
    self.compress = compress
    self.trash = trash
  }

  func execute(_ operation: FileOperation, confirmed: Bool = false,
               evidence: @escaping (ActionEvidence) -> Void = { _ in },
               failure: @escaping (ExecutionFailureCategory) -> Void = { _ in }) -> TaskResult {
    recordFailure = failure
    recordEvidence = evidence
    defer { recordEvidence = { _ in }; recordFailure = { _ in } }
    switch operation {
    case .delete(let name, _) where !confirmed:
      guard resolver.resolveLocalItem(named: name) != nil else {
        recordFailure(.missingTarget)
          return .error("File or folder not found.")
      }
      pendingOperation = operation
      return .conversation("Delete \(name)? Reply yes to confirm.")
    default:
      return perform(operation, allowReplacement: confirmed)
    }
  }

  func confirmPendingOperation() -> TaskResult {
    guard let operation = pendingOperation else {
      return .error("There is no pending file operation to confirm.")
    }
    pendingOperation = nil
    return perform(operation, allowReplacement: true)
  }

  private func perform(
    _ operation: FileOperation,
    allowReplacement: Bool
  ) -> TaskResult {
    do {
      switch operation {
      case .createFolder(let name):
        let url = resolver.defaultFileOperationDirectory
          .appendingPathComponent(name, isDirectory: true)
        guard !fileManager.fileExists(atPath: url.path) else {
          return .error("Destination already exists.")
        }
        try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
        guard fileManager.fileExists(atPath: url.path) else {
          recordFailure(.verificationFailure)
          return .error("Verification failed: created item is missing.")
        }
        recordEvidence(.filesystem(destination: url, source: nil, sourceMustBeAbsent: false, directory: ActionResultVerifier.isFolder(url)))
        return .status("\(name) Created")

      case .createFile(let name):
        let url = resolver.defaultFileOperationDirectory.appendingPathComponent(name)
        guard !fileManager.fileExists(atPath: url.path) else {
          return .error("Destination already exists.")
        }
        guard fileManager.createFile(atPath: url.path, contents: Data()) else {
          return .error("Unable to create file.")
        }
        guard fileManager.fileExists(atPath: url.path) else {
          recordFailure(.verificationFailure)
          return .error("Verification failed: created item is missing.")
        }
        recordEvidence(.filesystem(destination: url, source: nil, sourceMustBeAbsent: false, directory: ActionResultVerifier.isFolder(url)))
        return .status("\(name) Created")

      case .rename(let source, let destination):
        guard let sourceURL = resolver.resolveLocalItem(named: source) else {
          recordFailure(.missingTarget)
          return .error("File or folder not found.")
        }
        let destinationURL = sourceURL.deletingLastPathComponent()
          .appendingPathComponent(destination)
        return try transfer(
          operation,
          from: sourceURL,
          to: destinationURL,
          allowReplacement: allowReplacement,
          action: fileManager.moveItem
        )

      case .move(let source, let destination):
        guard let sourceURL = resolver.resolveLocalItem(named: source) else {
          recordFailure(.missingTarget)
          return .error("File or folder not found.")
        }
        guard let folderURL = resolver.resolveLocalItem(
          named: destination,
          directory: true
        ) else {
          recordFailure(.missingTarget)
          return .error("Folder not found.")
        }
        return try transfer(
          operation,
          from: sourceURL,
          to: folderURL.appendingPathComponent(sourceURL.lastPathComponent),
          allowReplacement: allowReplacement,
          action: fileManager.moveItem
        )

      case .copy(let source, let destination):
        guard let sourceURL = resolver.resolveLocalItem(named: source) else {
          recordFailure(.missingTarget)
          return .error("File or folder not found.")
        }
        guard let folderURL = resolver.resolveLocalItem(
          named: destination,
          directory: true
        ) else {
          recordFailure(.missingTarget)
          return .error("Folder not found.")
        }
        return try transfer(
          operation,
          from: sourceURL,
          to: folderURL.appendingPathComponent(sourceURL.lastPathComponent),
          allowReplacement: allowReplacement,
          action: fileManager.copyItem
        )

      case .duplicate(let name):
        guard let sourceURL = resolver.resolveLocalItem(named: name) else {
          recordFailure(.missingTarget)
          return .error("File or folder not found.")
        }
        let destinationURL = uniqueDuplicateURL(for: sourceURL)
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        return .status("\(destinationURL.lastPathComponent) Created")

      case .delete(let name, let folderOnly):
        guard let url = resolver.resolveLocalItem(
          named: name,
          directory: folderOnly ? true : nil
        ) else {
          return .error(folderOnly ? "Folder not found." : "File or folder not found.")
        }
        try trash(url)
        return .status("\(name) Deleted")

      case .compress(let name):
        guard let sourceURL = resolver.resolveLocalItem(named: name) else {
          recordFailure(.missingTarget)
          return .error("File or folder not found.")
        }
        let destinationURL = sourceURL.deletingPathExtension()
          .appendingPathExtension("zip")
        if fileManager.fileExists(atPath: destinationURL.path) {
          guard allowReplacement else {
            pendingOperation = operation
            return .conversation(
              "Replace \(destinationURL.lastPathComponent)? Reply yes to confirm."
            )
          }
          try fileManager.removeItem(at: destinationURL)
        }
        try compress(sourceURL, destinationURL)
        return .status("\(destinationURL.lastPathComponent) Created")
      }
    } catch let error as CocoaError where [
      CocoaError.fileReadNoPermission,
      CocoaError.fileWriteNoPermission
    ].contains(error.code) {
      recordFailure(.permissionDenied)
      return .error("Permission denied.")
    } catch {
      recordFailure(.executionFailure)
      return .error("File operation failed: \(error.localizedDescription)")
    }
  }

  private func transfer(
    _ operation: FileOperation,
    from source: URL,
    to destination: URL,
    allowReplacement: Bool,
    action: (URL, URL) throws -> Void
  ) throws -> TaskResult {
    if fileManager.fileExists(atPath: destination.path) {
      guard allowReplacement else {
        pendingOperation = operation
        return .conversation(
          "Replace \(destination.lastPathComponent)? Reply yes to confirm."
        )
      }
      try fileManager.removeItem(at: destination)
    }
    try action(source, destination)
    guard fileManager.fileExists(atPath: destination.path) else {
      recordFailure(.verificationFailure)
          return .error("Verification failed: destination is missing.")
    }
    if case .copy = operation {} else if fileManager.fileExists(atPath: source.path) {
      recordFailure(.verificationFailure)
          return .error("Verification failed: source still exists.")
    }
    let removesSource: Bool
    if case .copy = operation { removesSource = false } else { removesSource = true }
    recordEvidence(.filesystem(destination: destination, source: source, sourceMustBeAbsent: removesSource, directory: ActionResultVerifier.isFolder(destination)))
    return .status("\(destination.lastPathComponent) Completed")
  }

  private func uniqueDuplicateURL(for source: URL) -> URL {
    let directory = source.deletingLastPathComponent()
    let base = source.deletingPathExtension().lastPathComponent
    let pathExtension = source.pathExtension
    var number = 1
    while true {
      let suffix = number == 1 ? " copy" : " copy \(number)"
      var candidate = directory.appendingPathComponent(base + suffix)
      if !pathExtension.isEmpty {
        candidate.appendPathExtension(pathExtension)
      }
      if !fileManager.fileExists(atPath: candidate.path) {
        return candidate
      }
      number += 1
    }
  }

  private static func compressItem(_ source: URL, _ destination: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", source.path, destination.path]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw CocoaError(.fileWriteUnknown)
    }
  }

  private static func trashItem(_ url: URL) throws {
    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
  }
}
