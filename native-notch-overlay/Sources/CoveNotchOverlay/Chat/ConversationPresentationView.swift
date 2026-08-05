import SwiftUI

struct ConversationPresentationView: View {
  @ObservedObject var viewModel: ConversationViewModel

  var body: some View {
    Group {
      if let message = viewModel.state.message {
        Text(verbatim: message)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.white)
          .lineLimit(3)
          .truncationMode(.tail)
          .multilineTextAlignment(.leading)
          .textSelection(.enabled)
          .contentTransition(.opacity)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
          .padding(.horizontal, 22)
          .background(.black.opacity(0.18))
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.easeInOut(duration: 0.2), value: viewModel.state)
  }
}
