import SwiftUI

struct TaskPresentationView: View {
  @ObservedObject var viewModel: TaskPresentationViewModel

  var body: some View {
    HStack(spacing: 12) {
      Text(indicator)
        .font(.system(size: 20, weight: .semibold))
        .accessibilityHidden(true)

      Text(viewModel.state.message ?? "")
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)

      Spacer(minLength: 0)
    }
    .padding(.horizontal, 22)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black.opacity(0.18))
  }

  private var indicator: String {
    switch viewModel.state {
    case .idle, .executing:
      return "🧭"
    case .success:
      return "✓"
    case .failure:
      return "⚠"
    }
  }
}
