// Port of src/components/expanded-state/profile/ProfileModal.tsx
// ProfileModalContainer: centered floating panel, max width screen - 110, keyboard padding 80
// ├── content: padding top 24, horizontal 19, bottom 30
// │   ├── AvatarCircle 60x60, bottom 16, address-hashed emoji and color
// │   ├── ProfileNameInput: centered, heavy, placeholder "Name your wallet"
// │   └── truncated address: 4+4, 6 top / 5 bottom, bold, blueGreyDark 60%
// └── dividers and buttons: Import Wallet / Cancel, each height 58
import SwiftUI
import UIKit

struct WalletProfileModal: View {
  let address: String
  let initialName: String
  var onSubmit: (String) -> Void
  var onCancel: () -> Void

  @State private var name: String
  @FocusState private var nameFocused: Bool

  init(address: String, initialName: String, onSubmit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
    self.address = address
    self.initialName = initialName
    self.onSubmit = onSubmit
    self.onCancel = onCancel
    _name = State(initialValue: initialName)
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: onCancel)
        VStack(spacing: 0) {
          VStack(spacing: 0) {
            Text(AccountProfile.addressHashedEmoji(address))
              .font(.system(size: 38))
              .frame(width: 60, height: 60)
              .background(RColor.avatarPalette[AccountProfile.addressHashedColorIndex(address)], in: Circle())
              .padding(.bottom, 16)
            TextField("Name your wallet", text: $name)
              .font(.custom(RainbowWeight.heavy.rawValue, size: 24))
              .foregroundStyle(RColor.Legacy.dark)
              .multilineTextAlignment(.center)
              .textInputAutocapitalization(.words)
              .autocorrectionDisabled()
              .tint(RColor.avatarPalette[AccountProfile.addressHashedColorIndex(address)])
              .focused($nameFocused)
              .submitLabel(.done)
              .onSubmit { onSubmit(name) }
              .onChange(of: name) { _, value in
                if value.first == " " { name.removeFirst() }
              }
            Button {
              UIPasteboard.general.string = address
              nameFocused = true
            } label: {
              Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4))
                .font(.custom(RainbowWeight.bold.rawValue, size: 16))
                .tracking(0.6)
                .foregroundStyle(RColor.Legacy.dark.opacity(0.6))
                .padding(.top, 6).padding(.bottom, 5)
            }
            .accessibilityLabel("Copy address")
          }
          .padding(.top, 24).padding(.horizontal, 19).padding(.bottom, 30)
          RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale)
          Button { onSubmit(name) } label: {
            Text("Import Wallet").font(.custom(RainbowWeight.semibold.rawValue, size: 17))
              .tracking(0.6).foregroundStyle(RColor.Legacy.appleBlue)
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
          RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale)
          Button(action: onCancel) {
            Text("Cancel").font(.custom(RainbowWeight.medium.rawValue, size: 17))
              .tracking(0.4).foregroundStyle(RColor.Legacy.dark.opacity(0.6))
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
        }
        .frame(maxWidth: max(0, geometry.size.width - 110))
        .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .rainbowShadow(RShadow.s18)
      }
    }
    .onAppear { nameFocused = true }
  }
}
