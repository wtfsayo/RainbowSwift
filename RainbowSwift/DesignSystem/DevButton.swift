import SwiftUI

// Port of src/features/debug/components/DevButton.js:12-72.
struct DevButton: View {
  let action: () -> Void
  @State private var position = CGSize(width: 2, height: 150)
  @GestureState private var translation = CGSize.zero

  var body: some View {
    GeometryReader { geometry in
      Button(action: action) {
        Text("👷").font(.system(size: 16))
          .frame(width: 20, height: 20)
          .background(RColor.purple, in: Circle())
          .shadow(color: .black.opacity(0.2), radius: 6)
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("dev-button-anvil")
      .accessibilityLabel("Connect to Anvil")
      .offset(x: position.width + translation.width - 12, y: position.height + translation.height - 12)
      .simultaneousGesture(DragGesture(minimumDistance: 4)
        .updating($translation) { value, state, _ in state = value.translation }
        .onEnded { value in
          let x = position.width + value.predictedEndTranslation.width
          withAnimation(.spring()) {
            position.width = x > (geometry.size.width - 10) / 2 ? geometry.size.width - 10 : 2
            position.height += value.predictedEndTranslation.height
          }
        })
    }
  }
}
