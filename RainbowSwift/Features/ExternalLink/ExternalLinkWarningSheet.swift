// Port of src/screens/ExternalLinkWarningSheet.tsx
// SlackSheet: height 380, padding 19, column gap 15
// |- 🧭, centered title, body maxWidth 376 / horizontal 23 / bottom 15
// `- Visit URL and Go back: big buttons, height 60
import SwiftUI

struct ExternalLinkWarningSheet: View {
  let url: URL
  let onConfirm: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 15) {
      Text("🧭").font(.system(size: 40))
      Text("Visit external link?")
        .font(.custom(RainbowWeight.heavy.rawValue, size: 22))
        .foregroundStyle(RColor.label).lineLimit(1)
      Text("You are attempting to visit a link that is not affiliated with Rainbow.")
        .font(.custom(RainbowWeight.medium.rawValue, size: 17)).tracking(0.6)
        .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
        .padding(.horizontal, 23).padding(.bottom, 15).frame(maxWidth: 376)
      Button { dismiss(); onConfirm() } label: {
        Text("Visit \(displayURL)").lineLimit(1).frame(maxWidth: .infinity).frame(height: 60)
      }
      .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
      .foregroundStyle(RColor.Legacy.appleBlue)
      .background(RColor.Legacy.appleBlue.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
      .buttonStyle(.pressAnimation())
      Button { dismiss() } label: {
        Text("Go back").frame(maxWidth: .infinity).frame(height: 60)
      }
      .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
      .foregroundStyle(RColor.secondary60)
      .background(RColor.fill, in: RoundedRectangle(cornerRadius: 18))
      .buttonStyle(.pressAnimation())
    }
    .padding(19).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimaryElevated)
    .presentationDetents([.height(380)])
    .presentationDragIndicator(.visible)
  }

  private var displayURL: String {
    var value = url.absoluteString
    if value.hasPrefix("https://") { value.removeFirst(8) }
    else if value.hasPrefix("http://") { value.removeFirst(7) }
    if value.hasPrefix("www.") { value.removeFirst(4) }
    if value.hasSuffix("/") { value.removeLast() }
    return value
  }
}
