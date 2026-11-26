// Port of src/components/expanded-state/profile/ProfileModal.tsx
// ProfileModalContainer.js:12-22 / KeyboardFixedOpenLayout.tsx:23-39:
// centered floating panel, max width screen - 110, iOS additional padding 80, bottom 10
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
  var submitTitle: String
  var onAvatarChange: (String, Int) -> Void
  var placeholder: String
  var showsAvatar: Bool
  @State private var emoji: String
  @State private var colorIndex: Int
  @State private var showAvatarBuilder = false
  var additionalKeyboardPadding = false

  @State private var name: String
  @FocusState private var nameFocused: Bool

  init(address: String, initialName: String, submitTitle: String = L.t("wallet.new.import_wallet"), placeholder: String = L.t("wallet.new.name_wallet"), showsAvatar: Bool = true, initialEmoji: String? = nil, initialColorIndex: Int? = nil, additionalKeyboardPadding: Bool = false, onAvatarChange: @escaping (String, Int) -> Void = { _, _ in }, onSubmit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
    self.address = address
    self.initialName = initialName
    self.submitTitle = submitTitle
    self.placeholder = placeholder
    self.showsAvatar = showsAvatar
    self.additionalKeyboardPadding = additionalKeyboardPadding
    self.onSubmit = onSubmit
    self.onAvatarChange = onAvatarChange
    _emoji = State(initialValue: initialEmoji ?? AccountProfile.addressHashedEmoji(address))
    _colorIndex = State(initialValue: initialColorIndex ?? AccountProfile.addressHashedColorIndex(address))
    self.onCancel = onCancel
    _name = State(initialValue: initialName)
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Color.black.opacity(0.5).ignoresSafeArea().onTapGesture(perform: onCancel)
        VStack(spacing: 0) {
          VStack(spacing: 0) {
            if showsAvatar {
            Button { nameFocused = false; showAvatarBuilder = true } label: {
              Text(emoji)
                .font(.system(size: 38))
                .frame(width: 60, height: 60)
                .background(RColor.avatarPalette[colorIndex], in: Circle())
            }
            .buttonStyle(.pressAnimation())
            .accessibilityLabel("Edit avatar")
            .padding(.bottom, 16)
            } else {
              Color.clear.frame(height: 19)
            }
            TextField(placeholder, text: $name)
              .font(.custom(RainbowWeight.heavy.rawValue, size: 24))
              .foregroundStyle(RColor.Legacy.dark)
              .multilineTextAlignment(.center)
              .textInputAutocapitalization(.words)
              .autocorrectionDisabled()
              .tint(RColor.avatarPalette[colorIndex])
              .focused($nameFocused)
              .submitLabel(.done)
              .onSubmit { onSubmit(name) }
              .onChange(of: name) { _, value in
                if value.first == " " { name.removeFirst() }
              }
            if !address.isEmpty {
            Menu {
              Button(L.t("wallet.settings.copy_address_capitalized")) {
                UIPasteboard.general.string = address
                nameFocused = true
              }
            } label: {
              Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4))
                .font(.custom(RainbowWeight.bold.rawValue, size: 16))
                .tracking(0.6)
                .foregroundStyle(RColor.Legacy.dark.opacity(0.6))
                .padding(.top, 6).padding(.bottom, 5)
            }
            .accessibilityLabel(L.t("wallet.settings.copy_address_capitalized"))
            .simultaneousGesture(TapGesture().onEnded { nameFocused = false })
            }
          }
          .padding(.top, 24).padding(.horizontal, 19).padding(.bottom, 30)
          RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale)
          Button { onSubmit(name) } label: {
            Text(submitTitle).font(.custom(RainbowWeight.semibold.rawValue, size: 17))
              .tracking(0.6).foregroundStyle(RColor.Legacy.appleBlue)
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
          RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale)
          Button(action: onCancel) {
            Text(L.t("button.cancel")).font(.custom(RainbowWeight.medium.rawValue, size: 17))
              .tracking(0.4).foregroundStyle(RColor.Legacy.dark.opacity(0.6))
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
        }
        .frame(maxWidth: max(0, geometry.size.width - 110))
        .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .rainbowShadow(RShadow.s18)
        .padding(.top, geometry.safeAreaInsets.top)
        .padding(.bottom, 10 + (additionalKeyboardPadding ? 80 : 0))
        if showAvatarBuilder {
          AvatarBuilder(emoji: $emoji, colorIndex: $colorIndex, onChange: onAvatarChange) {
            showAvatarBuilder = false
            nameFocused = true
          }
        }
      }
    }
    .onAppear { nameFocused = true }
  }
}
