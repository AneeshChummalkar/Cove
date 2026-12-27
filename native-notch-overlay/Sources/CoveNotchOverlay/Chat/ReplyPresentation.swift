import AppKit
import Combine

struct ReplyEntry: Equatable, Identifiable {
  let id: UUID
  let text: String
  let isFailure: Bool
  let isComplete: Bool
}

enum ReplyEvent {
  case begin(UUID)
  case update(owner: UUID, entry: ReplyEntry)
  case cancel(UUID)
}

/// One current submission, with one entry per response/task step. No disk history.
/// New submissions deliberately replace the previous presentation; timers do not.
@MainActor
final class ReplyPresentation: ObservableObject {
  @Published private(set) var entries: [ReplyEntry] = []
  private(set) var owner: UUID?
  private(set) var dismissed = false

  func receive(_ event: ReplyEvent) {
    switch event {
    case .begin(let id):
      guard owner != id else { return }
      owner = id
      dismissed = false
      entries = []
    case .update(let id, let entry):
      guard owner == id, !dismissed,
            !entry.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
      if let index = entries.firstIndex(where: { $0.id == entry.id }) {
        guard !entries[index].isComplete, entries[index] != entry else { return }
        entries[index] = entry
      } else {
        entries.append(entry)
      }
    case .cancel(let id):
      guard owner == id else { return }
      dismiss()
    }
  }

  func dismiss() {
    dismissed = true
    entries = []
  }

  var documentText: String {
    entries.map { ($0.isFailure ? "Unable to complete\n" : "") + $0.text }
      .joined(separator: "\n\n────────\n\n")
  }
}

enum ReplySurfaceGeometry {
  /// AppKit point coordinates, including negative-origin and vertically stacked displays.
  /// Place below the notch anchor, inside this display's visible frame (not across displays).
  static func frame(visible: NSRect, anchor: NSRect?) -> NSRect? {
    guard [visible.minX, visible.minY, visible.width, visible.height].allSatisfy(\.isFinite),
          visible.width > 0, visible.height > 0 else { return nil }
    let margin = min(12, min(visible.width, visible.height) / 4)
    let top: CGFloat
    if let anchor, [anchor.minX, anchor.minY, anchor.width, anchor.height].allSatisfy(\.isFinite),
       anchor.intersects(visible) || anchor.minY >= visible.maxY {
      top = min(visible.maxY - margin, anchor.minY - margin)
    } else {
      top = visible.maxY - margin
    }
    let width = min(480, visible.width - 2 * margin)
    let height = min(360, top - visible.minY - margin)
    guard width > 0, height > 0 else { return nil }
    return NSRect(x: visible.maxX - margin - width, y: top - height,
                  width: width, height: height)
  }
}
