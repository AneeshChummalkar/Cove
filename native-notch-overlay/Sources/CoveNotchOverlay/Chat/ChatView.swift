import SwiftUI

struct ChatView: View {
  @ObservedObject private var viewModel: ConversationViewModel
  private let showsComposer: Bool

  init(viewModel: ConversationViewModel, showsComposer: Bool = true) {
    self.viewModel = viewModel
    self.showsComposer = showsComposer
  }

  var body: some View {
    VStack(spacing: 0) {
      conversation
      if showsComposer {
        MessageInputView(text: $viewModel.draft, onSend: viewModel.sendMessage)
          .padding(.horizontal, 10)
          .padding(.bottom, 8)
      }
    }
    .background(.black.opacity(0.18))
  }

  private var conversation: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 8) {
          if viewModel.messages.isEmpty {
            Text("Ask Cove anything")
              .font(.system(size: 12, weight: .medium))
              .foregroundStyle(.white.opacity(0.42))
              .frame(maxWidth: .infinity, alignment: .center)
              .padding(.top, 12)
          }

          ForEach(viewModel.messages) { message in
            ChatBubbleView(message: message)
              .id(message.id)
          }

          if viewModel.isTyping {
            TypingIndicatorView()
              .id("typing-indicator")
          }

          Color.clear
            .frame(height: 1)
            .id("conversation-bottom")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
      }
      .onChange(of: viewModel.messages.count) { _ in
        scrollToBottom(using: proxy)
      }
      .onChange(of: viewModel.isTyping) { _ in
        scrollToBottom(using: proxy)
      }
    }
  }

  private func scrollToBottom(using proxy: ScrollViewProxy) {
    withAnimation(.easeOut(duration: 0.2)) {
      proxy.scrollTo("conversation-bottom", anchor: .bottom)
    }
  }
}
