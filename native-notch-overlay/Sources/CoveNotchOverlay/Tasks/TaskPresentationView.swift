import SwiftUI

struct TaskPresentationView: View {
  @ObservedObject var viewModel: TaskPresentationViewModel

  var body: some View {
    Group {
      if case .confirmation(let request) = viewModel.state {
        confirmationView(request)
      } else if let content = viewModel.state.content {
        HStack(spacing: 12) {
          if let indicator = content.indicator {
            Text(indicator)
              .font(.system(size: 20, weight: .semibold))
              .contentTransition(.opacity)
              .accessibilityHidden(true)
          }

          Text(notchMessage)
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

  private var notchMessage: String {
    switch viewModel.state {
    case .success: return "Result on screen"
    case .failure: return "Request failed — see reply"
    default: return viewModel.state.content?.message ?? ""
    }
  }

  private func confirmationView(_ request: ConfirmationRequest) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      VStack(alignment: .leading, spacing: 2) {
        Text(request.title)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(.white)
          .lineLimit(1)

        if let summary = request.summary {
          Text(summary)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(0.66))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      HStack(spacing: 10) {
        Spacer(minLength: 0)

        Button(request.cancelAction.label) {
          viewModel.cancelConfirmation()
        }
        .buttonStyle(CoveConfirmationButtonStyle(isPrimary: false))
        .keyboardShortcut(.cancelAction)
        .accessibilityHint("Cancels without performing the action")

        Button(request.primaryActionLabel) {
          viewModel.confirmPendingAction()
        }
        .buttonStyle(CoveConfirmationButtonStyle(isPrimary: true))
        .keyboardShortcut(.defaultAction)
        .accessibilityHint("Confirms the requested action for \(request.affectedTarget)")
      }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black.opacity(0.18))
    .accessibilityElement(children: .contain)
  }
}

private struct CoveConfirmationButtonStyle: ButtonStyle {
  let isPrimary: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(.white)
      .padding(.horizontal, 12)
      .frame(height: 30)
      .background(
        Capsule()
          .fill(.white.opacity(isPrimary ? 0.22 : 0.10))
          .overlay(
            Capsule().stroke(.white.opacity(isPrimary ? 0.28 : 0.14), lineWidth: 1)
          )
      )
      .opacity(configuration.isPressed ? 0.72 : 1)
  }
}
