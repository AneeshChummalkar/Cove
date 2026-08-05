import Combine

@MainActor
final class CoveViewModel: ObservableObject {
  static let shared = CoveViewModel()

  @Published private(set) var currentMode: CoveMode

  init(initialMode: CoveMode = .idle) {
    currentMode = initialMode
  }

  func transition(to mode: CoveMode) {
    guard currentMode != mode else { return }
    currentMode = mode
  }

  func showHoverPrompt() {
    transition(to: .hoverPrompt)
  }

  func showResponse() {
    transition(to: .response)
  }

  func startListening() {
    transition(to: .listening)
  }

  func startThinking() {
    transition(to: .thinking)
  }

  func startSpeaking() {
    transition(to: .speaking)
  }

  func returnToIdle() {
    transition(to: .idle)
  }
}
