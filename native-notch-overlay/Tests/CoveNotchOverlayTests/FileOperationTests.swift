import Foundation
import XCTest
@testable import CoveNotchOverlay

final class FileOperationTests: XCTestCase {
  func testNaturalLanguageParsing() {
    XCTAssertEqual(
      FileOperation.parse("create folder AI Projects"),
      .createFolder("AI Projects")
    )
    XCTAssertEqual(FileOperation.parse("create file notes.txt"), .createFile("notes.txt"))
    XCTAssertEqual(
      FileOperation.parse("Create a folder named Projects"),
      .createFolder("Projects")
    )
    XCTAssertEqual(
      FileOperation.parse("Create a file named notes.txt"),
      .createFile("notes.txt")
    )
    XCTAssertEqual(
      FileOperation.parse("rename resume.pdf to Resume2026.pdf"),
      .rename(source: "resume.pdf", destination: "Resume2026.pdf")
    )
    XCTAssertEqual(
      FileOperation.parse("move notes.txt to Desktop"),
      .move(source: "notes.txt", destination: "Desktop")
    )
    XCTAssertEqual(
      FileOperation.parse("copy report.pdf to Downloads"),
      .copy(source: "report.pdf", destination: "Downloads")
    )
    XCTAssertEqual(
      FileOperation.parse("duplicate assignment.docx"),
      .duplicate("assignment.docx")
    )
    XCTAssertEqual(
      FileOperation.parse("delete folder Test"),
      .delete(name: "Test", folderOnly: true)
    )
    XCTAssertEqual(FileOperation.parse("compress Project"), .compress("Project"))
  }

  func testFileOperationLifecycleAndDeleteConfirmation() throws {
    let manager = FileManager.default
    let home = manager.temporaryDirectory.appendingPathComponent(
      UUID().uuidString,
      isDirectory: true
    )
    for folder in ["Desktop", "Documents", "Downloads"] {
      try manager.createDirectory(
        at: home.appendingPathComponent(folder, isDirectory: true),
        withIntermediateDirectories: true
      )
    }
    defer { try? manager.removeItem(at: home) }

    let resolver = UniversalOpenResolver(
      applications: [],
      homeDirectory: home,
      openURL: { _ in true }
    )
    let executor = FileOperationExecutor(
      resolver: resolver,
      fileManager: manager,
      compress: { _, destination in
        guard manager.createFile(atPath: destination.path, contents: Data("zip".utf8)) else {
          throw CocoaError(.fileWriteUnknown)
        }
      },
      trash: { try manager.removeItem(at: $0) }
    )

    XCTAssertEqual(executor.execute(.createFolder("Robotics")), .status("Robotics Created"))
    XCTAssertEqual(executor.execute(.createFile("notes.txt")), .status("notes.txt Created"))
    XCTAssertEqual(
      executor.execute(.rename(source: "notes.txt", destination: "notes_old.txt")),
      .status("notes_old.txt Completed")
    )
    XCTAssertEqual(
      executor.execute(.move(source: "notes_old.txt", destination: "Documents")),
      .status("notes_old.txt Completed")
    )
    XCTAssertEqual(
      executor.execute(.copy(source: "notes_old.txt", destination: "Downloads")),
      .status("notes_old.txt Completed")
    )
    XCTAssertEqual(
      executor.execute(.duplicate("notes_old.txt")),
      .status("notes_old copy.txt Created")
    )
    XCTAssertEqual(executor.execute(.compress("Robotics")), .status("Robotics.zip Created"))

    XCTAssertEqual(
      executor.execute(.delete(name: "notes_old.txt", folderOnly: false)),
      .conversation("Delete notes_old.txt? Reply yes to confirm.")
    )
    XCTAssertTrue(
      manager.fileExists(
        atPath: home.appendingPathComponent("Documents/notes_old.txt").path
      )
    )
    XCTAssertEqual(executor.confirmPendingOperation(), .status("notes_old.txt Deleted"))

    XCTAssertEqual(
      executor.execute(.delete(name: "Robotics", folderOnly: true)),
      .conversation("Delete Robotics? Reply yes to confirm.")
    )
    XCTAssertEqual(executor.confirmPendingOperation(), .status("Robotics Deleted"))
  }

  func testOverwriteRequiresConfirmation() throws {
    let manager = FileManager.default
    let home = manager.temporaryDirectory.appendingPathComponent(
      UUID().uuidString,
      isDirectory: true
    )
    let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
    let documents = home.appendingPathComponent("Documents", isDirectory: true)
    try manager.createDirectory(at: desktop, withIntermediateDirectories: true)
    try manager.createDirectory(at: documents, withIntermediateDirectories: true)
    try manager.createDirectory(
      at: home.appendingPathComponent("Downloads", isDirectory: true),
      withIntermediateDirectories: true
    )
    manager.createFile(atPath: desktop.appendingPathComponent("notes.txt").path, contents: Data())
    manager.createFile(
      atPath: documents.appendingPathComponent("notes.txt").path,
      contents: Data("old".utf8)
    )
    defer { try? manager.removeItem(at: home) }

    let resolver = UniversalOpenResolver(
      applications: [],
      homeDirectory: home,
      openURL: { _ in true }
    )
    let executor = FileOperationExecutor(
      resolver: resolver,
      fileManager: manager,
      trash: { try manager.removeItem(at: $0) }
    )

    XCTAssertEqual(
      executor.execute(.copy(source: "notes.txt", destination: "Documents")),
      .conversation("Replace notes.txt? Reply yes to confirm.")
    )
    XCTAssertEqual(executor.confirmPendingOperation(), .status("notes.txt Completed"))
  }
}
