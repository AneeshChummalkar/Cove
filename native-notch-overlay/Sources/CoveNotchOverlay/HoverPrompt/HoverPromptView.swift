import SwiftUI

struct HoverPromptView: View {
  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  @State private var prompt = ""
  @FocusState private var isPromptFocused: Bool

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "circle.fill")
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white.opacity(0.86))
        .accessibilityHidden(true)

      TextField("Ask Cove anything...", text: $prompt)
        .textFieldStyle(.plain)
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(.white)
        .focused($isPromptFocused)
        .onSubmit(submitPrompt)
        .onExitCommand(perform: onDismiss)
        .onChange(of: isPromptFocused, perform: onEditingChanged)
    }
    .padding(.leading, 16)
    .padding(.trailing, 52)
    .frame(maxWidth: .infinity, minHeight: 44)
    .background(
      RoundedRectangle(cornerRadius: 22, style: .continuous)
        .fill(.black.opacity(0.32))
        .overlay {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(.white.opacity(0.18), lineWidth: 1)
        }
    )
      .onAppear {
        Task { @MainActor in
          isPromptFocused = true
        }
      }
      .onDisappear {
        onEditingChanged(false)
      }
  }

  private func submitPrompt() {
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }

    onSubmit(text)
    prompt = ""
  }
}

struct HoverPromptModeView: View {
  @ObservedObject var viewModel: CoveViewModel

  let onSubmit: (String) -> Void
  let onDismiss: () -> Void
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    ZStack {
      if viewModel.currentMode == .hoverPrompt {
        HoverPromptView(
          onSubmit: onSubmit,
          onDismiss: onDismiss,
          onEditingChanged: onEditingChanged
        )
        .padding(.horizontal, 10)
        .transition(
          .asymmetric(
            insertion: .scale(scale: 0.94).combined(with: .opacity),
            removal: .scale(scale: 0.98).combined(with: .opacity)
          )
        )
      }
    }
    .animation(
      .spring(response: 0.32, dampingFraction: 0.82),
      value: viewModel.currentMode
    )
  }
}
