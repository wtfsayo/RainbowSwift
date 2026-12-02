// Port of src/screens/AddWalletSheet.tsx
// AddWalletSheet.tsx:163-175 / AddWalletRow.tsx:41-78: inset 28, top 36,
// text width screen - 2 * 24 - 30; 64pt icons with -12 margins, text gap 16.
// AddWalletList.tsx:14 / Separator.tsx:16-25: divider60, 2pt thick, stack 24.
// First wallet: cloud, seed, hardware (experimental flag), watch; press scale .9.
import SwiftUI
import UIKit

struct AddWalletSheet: View {
  var isFirstWallet = true
  var onSelect: (ImportOrWatchWalletSheet.WalletType) -> Void
  /// AddWalletSheet.tsx:95-105: `replace(PAIR_HARDWARE_WALLET_NAVIGATOR)`; the host navigator swaps itself out.
  var onPairHardware: () -> Void
  @Environment(\.openURL) private var openURL
  @Environment(\.dismiss) private var dismiss
  @State private var cloudUnavailable = false
  @State private var showRestore = false
  @AppStorage(.experimental(.hardwareWallets)) private var hardwareEnabled: Bool

  var body: some View {
    VStack(spacing: 24) {
      if !isFirstWallet {
        row(image: "CreateNewWallet", title: L.t("wallet.new.add_wallet_sheet.options.create_new.title"), description: L.t("wallet.new.add_wallet_sheet.options.create_new.description"), type: .create)
        Capsule().rainbowForeground(.divider60).frame(height: 2)
      }
      if isFirstWallet {
        actionRow(image: "WalletsAndBackup",
                  title: L.t("wallet.new.add_wallet_sheet.options.cloud.title", ["platform": "iCloud"]),
                  description: L.t("wallet.new.add_wallet_sheet.options.cloud.description_restore_sheet", ["cloudPlatform": "iCloud"]),
                  descriptionToken: .blue) {
          Task {
            let available = await CloudBackupService.isAvailable()
            if available { showRestore = true } else { cloudUnavailable = true }
          }
        }
        Capsule().rainbowForeground(.divider60).frame(height: 2)
      }
      row(image: "ImportSecretPhraseOrPrivateKey", title: L.t("wallet.new.add_wallet_sheet.options.seed.title"), description: L.t("wallet.new.add_wallet_sheet.options.seed.description"), type: .import)
      Capsule().rainbowForeground(.divider60).frame(height: 2)
      if hardwareEnabled {
        actionRow(image: "PairHardwareWallet",
                  title: L.t("wallet.new.add_wallet_sheet.options.hardware_wallet.title"),
                  description: L.t("wallet.new.add_wallet_sheet.options.hardware_wallet.description"),
                  testID: "connect-hardware-wallet-button") {
          onPairHardware()
        }
        Capsule().rainbowForeground(.divider60).frame(height: 2)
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
    .panModalSheet(isPresented: $showRestore, background: RColor.surfaceSecondary,
                   handleStyle: .sheet, avoidsKeyboard: true) {
      // RestoreCloudStep.tsx:118-121 pops every screen after a restore, including this sheet's navigator.
      RestoreSheet { dismiss() }
    }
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
                         descriptionToken: RForeground = .labelTertiary, testID: String? = nil,
                         action: @escaping () -> Void) -> some View {
    Button(action: action) {
      ZStack(alignment: .trailing) {
        VStack(alignment: .leading, spacing: 16) {
          Image(image).resizable().frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 32))
            .padding(-12)
          AddWalletWrappedText(text: title, type: .title20, weight: .heavy, token: .label)
            .modifier(CapsizeTrim(size: RainbowType.title20.size, lineHeight: RainbowType.title20.lineHeight))
            .padding(.vertical, -(RainbowType.title20.lineHeight - (FontMetrics.ascent + FontMetrics.descent) / FontMetrics.unitsPerEm * RainbowType.title20.size) / 2)
            .frame(width: UIScreen.main.bounds.width - 78, alignment: .leading)
          AddWalletWrappedText(text: description, type: .sub15, weight: .semibold, token: descriptionToken)
            .modifier(CapsizeTrim(size: RainbowType.sub15.size, lineHeight: RainbowType.sub15.lineHeight))
            .padding(.vertical, -(RainbowType.sub15.lineHeight - (FontMetrics.ascent + FontMetrics.descent) / FontMetrics.unitsPerEm * RainbowType.sub15.size) / 2)
            .frame(width: UIScreen.main.bounds.width - 78, alignment: .leading)
        }
        .frame(width: UIScreen.main.bounds.width - 78, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        Image("Caret").renderingMode(.template).resizable().frame(width: 9, height: 21)
          .foregroundStyle(RColor.labelQuaternary).padding(.bottom, 5.25)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityIdentifier(testID ?? "")
  }
}

// RN Text uses native word wrapping rather than SwiftUI's balanced line breaking.
private struct AddWalletWrappedText: UIViewRepresentable {
  let text: String
  let type: RainbowType
  let weight: RainbowWeight
  let token: RForeground
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.rainbowAccentColor) private var accent

  func makeUIView(context: Context) -> UILabel {
    let label = UILabel()
    label.numberOfLines = 0
    label.lineBreakMode = .byWordWrapping
    label.lineBreakStrategy = []
    return label
  }

  func updateUIView(_ label: UILabel, context: Context) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byWordWrapping
    paragraph.lineBreakStrategy = []
    paragraph.minimumLineHeight = type.lineHeight
    paragraph.maximumLineHeight = type.lineHeight
    label.attributedText = NSAttributedString(string: text, attributes: [
      .font: UIFont(name: weight.rawValue, size: type.size) ?? UIFont.systemFont(ofSize: type.size),
      .foregroundColor: UIColor(token.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light), accent: accent)),
      .kern: type.tracking,
      .paragraphStyle: paragraph,
    ])
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
    guard let width = proposal.width else { return nil }
    return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
  }
}
