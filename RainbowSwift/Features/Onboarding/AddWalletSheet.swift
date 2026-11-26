// Port of src/screens/AddWalletSheet.tsx
// AddWalletSheet.tsx:163-175 / AddWalletRow.tsx:44-78: inset 28, top 36,
// stack 24 + separators; 64pt icons with -12 margins, text gap 16, caret 30.
// First wallet: cloud, seed, hardware (experimental flag), watch; press scale .9.
import SwiftUI

struct AddWalletSheet: View {
  var isFirstWallet = true
  var onSelect: (ImportOrWatchWalletSheet.WalletType) -> Void
  @Environment(\.openURL) private var openURL
  @State private var cloudUnavailable = false
  @State private var showRestore = false
  @State private var showHardware = false
  @AppStorage("experimental.Hardware Wallets") private var hardwareEnabled = true

  var body: some View {
    VStack(spacing: 24) {
      if !isFirstWallet {
        row(image: "CreateNewWallet", title: L.t("wallet.new.add_wallet_sheet.options.create_new.title"), description: L.t("wallet.new.add_wallet_sheet.options.create_new.description"), type: .create)
        RColor.separator.frame(height: 1 / UIScreen.main.scale)
      }
      if isFirstWallet {
        actionRow(image: "WalletsAndBackup",
                  title: L.t("wallet.new.add_wallet_sheet.options.cloud.title", ["platform": "iCloud"]),
                  description: L.t("wallet.new.add_wallet_sheet.options.cloud.description_restore_sheet", ["cloudPlatform": "iCloud"]),
                  descriptionColor: RColor.Legacy.appleBlue) {
          Task {
            let available = await Task.detached {
              FileManager.default.ubiquityIdentityToken != nil &&
                FileManager.default.url(forUbiquityContainerIdentifier: nil) != nil
            }.value
            if available { showRestore = true } else { cloudUnavailable = true }
          }
        }
        RColor.separator.frame(height: 1 / UIScreen.main.scale)
      }
      row(image: "ImportSecretPhraseOrPrivateKey", title: L.t("wallet.new.add_wallet_sheet.options.seed.title"), description: L.t("wallet.new.add_wallet_sheet.options.seed.description"), type: .import)
      RColor.separator.frame(height: 1 / UIScreen.main.scale)
      if hardwareEnabled {
        actionRow(image: "PairHardwareWallet",
                  title: L.t("wallet.new.add_wallet_sheet.options.hardware_wallet.title"),
                  description: L.t("wallet.new.add_wallet_sheet.options.hardware_wallet.description"),
                  testID: "connect-hardware-wallet-button") {
          showHardware = true
        }
        RColor.separator.frame(height: 1 / UIScreen.main.scale)
      }
      row(image: "WatchWallet", title: L.t("wallet.new.add_wallet_sheet.options.watch.title"), description: L.t("wallet.new.add_wallet_sheet.options.watch.description"), type: .watch)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 28)
    .padding(.top, 36)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfaceSecondary)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("add-wallet-sheet")
    .sheet(isPresented: $showRestore) { RestoreSheet() }
    .sheet(isPresented: $showHardware) { PairHardwareWalletSheet() }
    .alert(L.t("modal.back_up.alerts.cloud_not_enabled.label"), isPresented: $cloudUnavailable) {
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.show_me")) {
        if let url = URL(string: "https://support.apple.com/en-us/HT204025") { openURL(url) }
      }
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.no_thanks"), role: .cancel) {}
    } message: {
      Text(L.t("modal.back_up.alerts.cloud_not_enabled.description"))
    }
  }

  /// AddWalletSheet.tsx testIDs per option.
  private func row(image: String, title: String, description: String, type: ImportOrWatchWalletSheet.WalletType) -> some View {
    let testID = switch type {
    case .create: "create-new-button"
    case .import: "restore-with-key-button"
    case .watch: "watch-address-button"
    }
    return actionRow(image: image, title: title, description: description, testID: testID) { onSelect(type) }
  }

  private func actionRow(image: String, title: String, description: String,
                         descriptionColor: Color = RColor.labelTertiary, testID: String? = nil,
                         action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(alignment: .center, spacing: 0) {
        VStack(alignment: .leading, spacing: 16) {
          Image(image).resizable().frame(width: 64, height: 64)
            .padding(-12)
          RText(title, .title20, weight: .heavy)
          RText(description, .sub15, weight: .semibold, color: descriptionColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Image("Caret").renderingMode(.template).resizable().frame(width: 9, height: 21)
          .foregroundStyle(RColor.labelQuaternary).padding(.bottom, 5.25)
          .frame(width: 30, alignment: .trailing)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityIdentifier(testID ?? "")
  }
}
