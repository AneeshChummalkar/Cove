import SwiftUI

struct TaskPresentationView: View {
  @ObservedObject var viewModel: TaskPresentationViewModel

  var body: some View {
    HStack(spacing: 12) {
      Text(indicator)
        .font(.system(size: 20, weight: .semibold))
        .contentTransition(.opacity)
        .accessibilityHidden(true)

      Text(viewModel.state.message ?? "")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .contentTransition(.opacity)

      Spacer(minLength: 0)
    }
    .padding(.horizontal, 22)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black.opacity(0.18))
    .animation(.easeInOut(duration: 0.2), value: viewModel.state)
  }

  private var indicator: String {
    switch viewModel.state {
    case .idle:
      return ""
    case .executing:
      return "🧭"
    case .success:
      return "✓"
    case .failure:
      return "⚠"
    }
  }
}
