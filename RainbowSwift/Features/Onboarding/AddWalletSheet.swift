// Port of src/screens/AddWalletSheet.tsx
// AddWalletList: inset horizontal 28, top 36; Stack gap 24, divider60
// ├── Import: image 64 with -12 margins; title 20 heavy; description 15 semibold
// └── Watch: same row; caret 9x21, bottom offset 5.25; press scale 0.9
import SwiftUI

struct AddWalletSheet: View {
  var isFirstWallet = true
  var onSelect: (ImportOrWatchWalletSheet.WalletType) -> Void

  var body: some View {
    VStack(spacing: 24) {
      if !isFirstWallet {
        row(image: "CreateNewWallet", title: L.t("wallet.new.add_wallet_sheet.options.create_new.title"), description: L.t("wallet.new.add_wallet_sheet.options.create_new.description"), type: .create)
        RColor.separator.frame(height: 1 / UIScreen.main.scale)
      }
      row(image: "ImportSecretPhraseOrPrivateKey", title: L.t("wallet.new.add_wallet_sheet.options.seed.title"), description: L.t("wallet.new.add_wallet_sheet.options.seed.description"), type: .import)
      RColor.separator.frame(height: 1 / UIScreen.main.scale)
      row(image: "WatchWallet", title: L.t("wallet.new.add_wallet_sheet.options.watch.title"), description: L.t("wallet.new.add_wallet_sheet.options.watch.description"), type: .watch)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 28)
    .padding(.top, 36)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfaceSecondary)
  }

  private func row(image: String, title: String, description: String, type: ImportOrWatchWalletSheet.WalletType) -> some View {
    Button { onSelect(type) } label: {
      HStack(alignment: .center, spacing: 0) {
        VStack(alignment: .leading, spacing: 16) {
          Image(image).resizable().frame(width: 64, height: 64)
            .padding(-12)
          RText(title, .title20, weight: .heavy)
          RText(description, .sub15, weight: .semibold, color: RColor.labelTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Image("Caret").renderingMode(.template).resizable().frame(width: 9, height: 21)
          .foregroundStyle(RColor.label.opacity(0.4)).padding(.bottom, 5.25)
          .frame(width: 30, alignment: .trailing)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
  }
}
