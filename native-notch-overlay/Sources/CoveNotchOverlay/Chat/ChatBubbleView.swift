import SwiftUI

struct ChatBubbleView: View {
  let message: ConversationMessage

  var body: some View {
    HStack {
      if message.role == .user {
        Spacer(minLength: 48)
      }

      Text(message.text)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .textSelection(.enabled)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(bubbleBackground)

      if message.role == .assistant {
        Spacer(minLength: 48)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private var bubbleBackground: some View {
    RoundedRectangle(cornerRadius: 14, style: .continuous)
      .fill(
        message.role == .user
          ? Color.accentColor.opacity(0.72)
          : Color.white.opacity(0.11)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .stroke(.white.opacity(message.role == .user ? 0.16 : 0.10), lineWidth: 1)
      }
  }
}
