import SwiftUI

struct TypingIndicatorView: View {
  @State private var activeDot = 0

  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<3, id: \.self) { index in
        Circle()
          .fill(.white.opacity(activeDot == index ? 0.85 : 0.28))
          .frame(width: 5, height: 5)
          .scaleEffect(activeDot == index ? 1.12 : 0.88)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .background(
      Capsule()
        .fill(.white.opacity(0.10))
        .overlay {
          Capsule().stroke(.white.opacity(0.08), lineWidth: 1)
        }
    )
    .frame(maxWidth: .infinity, alignment: .leading)
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(nanoseconds: 260_000_000)
        withAnimation(.easeInOut(duration: 0.2)) {
          activeDot = (activeDot + 1) % 3
        }
      }
    }
    .accessibilityLabel("Cove is typing")
  }
}
