import AppKit
import Combine

/// Visible draft bounds in screen points; never a text-length or model-input limit.
struct PromptDraftSizing {
  static let minimumEditorHeight: CGFloat = 19
  static let nominalMaximumPanelHeight: CGFloat = 320
  private let basePanelHeight: CGFloat
  let maximumPanelHeight: CGFloat

  init(basePanelHeight: CGFloat, topEdge: CGFloat, visibleFrame: NSRect) {
    self.basePanelHeight = basePanelHeight
    let available = max(0, topEdge - visibleFrame.minY - 12)
    let preferred = max(basePanelHeight, min(Self.nominalMaximumPanelHeight, visibleFrame.height * 0.4))
    maximumPanelHeight = min(available, preferred)
  }

  var maximumEditorHeight: CGFloat {
    Self.minimumEditorHeight + max(0, maximumPanelHeight - basePanelHeight)
  }

  func panelHeight(for editorHeight: CGFloat) -> CGFloat {
    let height = editorHeight.isFinite ? editorHeight : Self.minimumEditorHeight
    let growth = min(maximumEditorHeight - Self.minimumEditorHeight, max(0, height - Self.minimumEditorHeight))
    return min(maximumPanelHeight, basePanelHeight + growth)
  }
}

/// Updating only the limit keeps the hosted editor's identity, draft and responder.
@MainActor
final class PromptDraftLayout: ObservableObject {
  @Published var maximumEditorHeight: CGFloat = PromptDraftSizing.minimumEditorHeight
}
