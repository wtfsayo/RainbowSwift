// Port of src/components/expanded-state/ContactProfileState.js
// ProfileModal: inset 19/24; avatar; centered name; address; bottom 30;
// divider; Add Contact and Cancel buttons height 58.
import SwiftUI
import UIKit

struct ContactProfileSheet: View {
  let address: String
  let ens: String?
  let existing: Contact?
  let store: ContactsStore
  let initialAvatarURL: URL?
  let onClose: (Contact?) -> Void
  @State private var nickname: String
  @State private var colorIndex: Int
  @State private var avatarURL: URL?
  @FocusState private var nameFocused: Bool

  init(address: String, ens: String? = nil, existing: Contact? = nil, store: ContactsStore, initialAvatarURL: URL? = nil, onClose: @escaping (Contact?) -> Void) {
    self.address = address
    self.ens = ens
    self.existing = existing
    self.store = store
    self.initialAvatarURL = initialAvatarURL
    self.onClose = onClose
    _nickname = State(initialValue: existing?.nickname ?? ens ?? "")
    _colorIndex = State(initialValue: existing?.colorIndex ?? AccountProfile.addressHashedColorIndex(address))
    _avatarURL = State(initialValue: initialAvatarURL)
  }

  var body: some View {
    VStack(spacing: 0) {
      Group {
        if let avatarURL {
          ENSAvatarCircle(url: avatarURL, size: 60)
        } else {
          Text(AccountProfile.addressHashedEmoji(address))
            .font(.system(size: 32))
            .frame(width: 60, height: 60)
            .background(RColor.avatarPalette[colorIndex], in: Circle())
        }
      }
      .padding(.top, 26)
      .padding(.bottom, 12)
      TextField(L.t("contacts.input_placeholder"), text: $nickname)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 23))
        .tracking(0.4)
        .frame(height: 28)
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.words)
        .focused($nameFocused)
        .accessibilityIdentifier("wallet-info-input")
        .submitLabel(.done)
        .onSubmit(save)
      Button {
        UIPasteboard.general.string = address
      } label: {
        Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4))
          .font(.custom(RainbowWeight.bold.rawValue, size: 18))
          .tracking(0.6)
          .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6))
      }
      .accessibilityLabel(L.t("wallet.settings.copy_address"))
      .padding(.top, 6)
      .padding(.bottom, 5)
      Color.clear.frame(height: 30)
      RColor.Legacy.rowDividerLight.frame(height: 2)
      Button(L.t("contacts.options.add"), action: save)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20)).foregroundStyle(RColor.Legacy.appleBlue)
        .frame(maxWidth: .infinity).frame(height: 58)
        .buttonStyle(.pressAnimation())
        .accessibilityIdentifier("wallet-info-submit-button")
        .disabled(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      RColor.Legacy.rowDividerLight.frame(height: 2)
      Button(L.t("contacts.options.cancel")) { onClose(nil) }
        .font(.custom(RainbowWeight.medium.rawValue, size: 20)).foregroundStyle(RColor.secondary60)
        .frame(maxWidth: .infinity).frame(height: 58)
        .buttonStyle(.pressAnimation())
    }
    .padding(.horizontal, 19)
    .background(RColor.surfacePrimary)
    .onAppear { nameFocused = true }
    .onChange(of: initialAvatarURL) { _, url in
      if let url { avatarURL = url }
    }
    .task(id: ens) {
      guard let ens else { avatarURL = nil; return }
      let resolver = EnsResolver()
      guard let record = try? await resolver.text(forName: ens, key: "avatar") else { return }
      avatarURL = try? await resolver.imageURL(record: record)
    }
  }

  private func save() {
    let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    store.save(address: address, nickname: name, colorIndex: colorIndex, ens: ens ?? existing?.ens)
    onClose(Contact(address: address.lowercased(), nickname: name, colorIndex: colorIndex, ens: ens ?? existing?.ens))
  }
}
