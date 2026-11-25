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
  @Environment(\.dismiss) private var dismiss
  @State private var nickname: String
  @State private var colorIndex: Int

  init(address: String, ens: String? = nil, existing: Contact? = nil, store: ContactsStore) {
    self.address = address
    self.ens = ens
    self.existing = existing
    self.store = store
    _nickname = State(initialValue: existing?.nickname ?? ens ?? "")
    _colorIndex = State(initialValue: existing?.colorIndex ?? AccountProfile.addressHashedColorIndex(address))
  }

  var body: some View {
    VStack(spacing: 0) {
      Text(AccountProfile.addressHashedEmoji(address))
        .font(.system(size: 42))
        .frame(width: 80, height: 80)
        .background(RColor.avatarPalette[colorIndex], in: Circle())
        .padding(.top, 24)
      TextField(L.t("contacts.input_placeholder"), text: $nickname)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.words)
        .submitLabel(.done)
        .onSubmit(save)
        .padding(.top, 20)
      Button {
        UIPasteboard.general.string = address
      } label: {
        RText(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4), .deprecated16, weight: .bold, color: RColor.secondary60)
      }
      .accessibilityLabel(L.t("wallet.settings.copy_address"))
      .padding(.top, 6)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 10) {
          ForEach(RColor.avatarPalette.indices, id: \.self) { index in
            Button { colorIndex = index } label: {
              Circle().fill(RColor.avatarPalette[index]).frame(width: 30, height: 30)
                .overlay { if index == colorIndex { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) } }
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Color \(index + 1)")
            .accessibilityAddTraits(index == colorIndex ? .isSelected : [])
          }
        }
      }.padding(.top, 12)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.top, 30)
      Button(L.t("contacts.options.add"), action: save)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20)).foregroundStyle(RColor.label)
        .frame(maxWidth: .infinity).frame(height: 58)
        .buttonStyle(.pressAnimation())
        .disabled(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      Rectangle().fill(RColor.separator).frame(height: 1)
      Button(L.t("contacts.options.cancel")) { dismiss() }
        .font(.custom(RainbowWeight.medium.rawValue, size: 20)).foregroundStyle(RColor.secondary60)
        .frame(maxWidth: .infinity).frame(height: 58)
        .buttonStyle(.pressAnimation())
    }
    .padding(.horizontal, 19)
    .background(RColor.surfacePrimary)
  }

  private func save() {
    let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    store.save(address: address, nickname: name, colorIndex: colorIndex, ens: ens ?? existing?.ens)
    dismiss()
  }
}
