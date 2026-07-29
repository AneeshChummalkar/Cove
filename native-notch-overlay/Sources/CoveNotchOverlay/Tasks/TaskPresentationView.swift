import SwiftUI

struct TaskPresentationView: View {
  @ObservedObject var viewModel: TaskPresentationViewModel

  var body: some View {
    Group {
      if let content = viewModel.state.content {
        HStack(spacing: 12) {
          if let indicator = content.indicator {
            Text(indicator)
              .font(.system(size: 20, weight: .semibold))
              .contentTransition(.opacity)
              .accessibilityHidden(true)
          }

          Text(content.message)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .contentTransition(.opacity)

          Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.18))
        .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.easeInOut(duration: 0.2), value: viewModel.state)
  }
}
