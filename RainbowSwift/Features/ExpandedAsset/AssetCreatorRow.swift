// Port of src/screens/expandedAssetSheet/components/sections/shared/CreatorInfoRow.tsx
import SwiftUI

struct AssetCreatorRow: View {
  let address: String
  let label: String
  let icon: String
  let highlighted: Bool
  let accent: Color
  @Environment(\.colorScheme) private var colorScheme
  @State private var name: String?
  @State private var avatar: URL?

  var body: some View {
    HStack(spacing: 12) {
      RText(icon, RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .medium), token: .labelSecondary, align: .center)
        .frame(width: 20)
      RText(label, .body17, weight: .medium, token: .labelSecondary, numberOfLines: 1)
      Spacer(minLength: 0)
      HStack(spacing: 6) {
        Group {
          if let avatar {
            AccountAvatarImage(url: avatar) { RColor.Legacy.skeleton }.clipShape(Circle())
          } else {
            Text(AccountProfile.addressHashedEmoji(address))
              .font(.system(size: 8, weight: .bold))
              .frame(width: 16, height: 16)
              .background(RColor.avatarPalette[AccountProfile.addressHashedColorIndex(address)], in: Circle())
          }
        }.frame(width: 16, height: 16)
        RText(name ?? AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 6), .body17, weight: .semibold, color: accent, numberOfLines: 1, align: .trailing)
      }
    }
    .padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
    .background(highlighted ? accent.opacity(colorScheme == .dark ? 0.03 : 0.025) : .clear, in: RoundedRectangle(cornerRadius: 14))
    .task(id: address) {
      name = nil
      avatar = nil
      let resolver = EnsResolver()
      guard let resolved = try? await resolver.name(forAddress: address) else { return }
      name = resolved
      if let record = try? await resolver.text(forName: resolved, key: "avatar") {
        avatar = try? await resolver.imageURL(record: record)
      }
    }
  }
}
