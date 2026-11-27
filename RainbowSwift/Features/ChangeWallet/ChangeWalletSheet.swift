// Port of src/screens/change-wallet/ChangeWalletSheet.tsx
// ChangeWalletSheet.tsx:58,78-95,114-130,525-603,621-665; layout.ts:3-6:
// Floating, content-sized panel, first-visit edit hint, wallet rows and footer.
// AddressRow.tsx:103-115,141-185; AddressAvatar.tsx:63-82; FeatureHintTooltip.tsx:26-31,143-150,230-293.
// AddressRow.tsx:95-96,121-133,187-188,237-242; SelectedAddressBadge.tsx:6-19.
import SwiftUI
import UIKit

struct ChangeWalletSheet: View {
  var currentAccountAddress: String? = nil
  var onChangeWallet: ((Account) -> Void)? = nil
  var watchOnly = false
  var hideReadOnlyWallets = false
  private var visibleWallets: [Account] { app.wallets.filter { !hideReadOnlyWallets || !$0.isReadOnly } }
  private func isSelected(_ wallet: Account) -> Bool {
    if let currentAccountAddress { return wallet.address.caseInsensitiveCompare(currentAccountAddress) == .orderedSame }
    return wallet.id == app.selectedAccountID
  }
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var editMode = false
  @State private var editing: Account?
  @State private var removing: Account?
  @State private var error: String?
  @State private var showAdd = false
  @State private var backupAfterAdd = false
  @State private var showBackupPrompt = false
  @State private var balances: [UUID: String] = [:]
  @AppStorage("changeWallet.hasShownEditHintTooltip") private var hasShownEditHintTooltip = false
  @State private var showEditHint = false
  @State private var failedBalances: Set<UUID> = []
  @State private var dragOffset: CGFloat = 0

  var body: some View {
    GeometryReader { geo in
      let panelHeight = min(690, geo.size.height - 100, 58 + 20 + CGFloat(visibleWallets.count) * 64 + 67)
      ZStack(alignment: .bottom) {
        Color.black.opacity(0.7)
          .ignoresSafeArea()
          .onTapGesture { dismiss() }
        VStack(spacing: 0) {
          ZStack(alignment: .trailing) {
            RText(L.t("wallet.change_wallet.wallets"), .title20, weight: .heavy)
              .frame(maxWidth: .infinity)
            Button {
              showEditHint = false
              editMode.toggle()
            } label: {
              RText(L.t(editMode ? "button.done" : "button.edit"), .body17, color: RColor.blue)
                .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.pressAnimation())
          }
          .frame(height: 14)
          .padding(.top, 32).padding(.bottom, 12)
          ScrollView {
            VStack(spacing: 0) {
              Color.clear.frame(height: 20)
              ForEach(visibleWallets) { wallet in row(wallet) }
            }
            .padding(.bottom, 67)
          }
          .scrollIndicators(.hidden)
          .overlay(alignment: .bottom) {
            HStack {
              Spacer()
              Button {
                showAdd = true
              } label: {
                HStack(spacing: 5) {
                  RText("􀅼", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy), token: .label)
                  RText(L.t("button.add"), .body17, weight: .heavy)
                }
                .foregroundStyle(RColor.label)
                .padding(.horizontal, 16).frame(height: 44)
                .background(RColor.blue, in: Capsule())
              }
              .accessibilityIdentifier("add-another-wallet-button")
              .buttonStyle(.pressAnimation())
            }
            .padding(.top, 24).frame(height: 91, alignment: .top)
            .background(LinearGradient(colors: [.clear, RColor.listPanelBackground], startPoint: .top, endPoint: .bottom))
          }
        }
        .padding(.horizontal, 20)
        .frame(height: panelHeight)
        .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 42, style: .continuous)
            .strokeBorder(RColor.separatorSecondary, lineWidth: 1)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
          Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
            .padding(.top, 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .offset(y: max(dragOffset, 0))
        .overlay(alignment: .topTrailing) {
          if showEditHint {
            editHint(width: min(geo.size.width * 0.9, 350))
              .padding(.top, 69)
              .padding(.trailing, 6)
          }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, max(geo.safeAreaInsets.bottom + 5, 8))
      }
      .ignoresSafeArea()
      // panelConfig → buildCoolModalConfig (navigation/config.tsx:63-66,197-207): allowsDragToDismiss + allowsTapToDismiss
      // over the whole modal (backdrop included); the panel tracks the drag and the wallet list keeps its own scroll.
      .simultaneousGesture(DragGesture(minimumDistance: 10)
        .onChanged { dragOffset = $0.translation.height }
        .onEnded { value in
          if value.translation.height > 60 || value.predictedEndTranslation.height > 200 { dismiss() }
          else { withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 } }
        })
    }
    .onAppear {
      if !hasShownEditHintTooltip {
        showEditHint = true
        hasShownEditHintTooltip = true
      }
    }
    .overlay {
      if let wallet = editing {
        WalletProfileModal(address: wallet.address, initialName: wallet.label ?? "", submitTitle: L.t("button.done"),
                           initialEmoji: wallet.emoji, initialColorIndex: wallet.colorIndex,
                           onAvatarChange: { emoji, color in
          app.account?.emoji = emoji
          app.account?.colorIndex = color
        }) { name in
          app.rename(wallet, label: name)
          editing = nil
        } onCancel: { editing = nil }
      }
    }
    .sheet(isPresented: $showAdd, onDismiss: {
      if backupAfterAdd {
        backupAfterAdd = false
        showBackupPrompt = true
      }
    }) {
      AddWalletNavigator(isFirstWallet: false) { completion in
        backupAfterAdd = completion == .backupCloud
        showAdd = false
      } onGroupCreated: {
        showAdd = false
        dismiss()
      }
    }
    .sheet(isPresented: $showBackupPrompt, onDismiss: { BackupsStore.recordPromptDismissal() }) {
      BackupPrompt(variant: .cloud) { showBackupPrompt = false }
    }
    .confirmationDialog(L.t("wallet.action.remove_confirm"), isPresented: Binding(
      get: { removing != nil }, set: { if !$0 { removing = nil } }
    ), titleVisibility: .visible) {
      Button(L.t("wallet.action.remove"), role: .destructive) {
        if let wallet = removing {
          do { try app.remove(wallet); if app.account == nil { dismiss() } }
          catch { self.error = error.localizedDescription }
        }
        removing = nil
      }
      Button(L.t("button.cancel"), role: .cancel) { removing = nil }
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .task(id: app.wallets.map(\.id)) { await loadBalances() }
  }

  private func row(_ wallet: Account) -> some View {
    Group {
      if editMode {
        rowContent(wallet)
      } else {
        NativeContextMenu(title: walletMenuTitle(wallet), actions: { walletMenuActions(wallet) }) {
          Button {
            if let onChangeWallet { onChangeWallet(wallet) }
            else if !isSelected(wallet) && !watchOnly { app.select(wallet) }
            dismiss()
          } label: {
            rowContent(wallet)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }
    }
  }

  private func walletMenuTitle(_ wallet: Account) -> String {
    var label = wallet.label ?? ""
    if let first = label.first, first.unicodeScalars.contains(where: { ($0.properties.isEmoji && $0.value > 0x7F) || $0.value == 0xFE0F }) {
      label = String(label.dropFirst(2))
    }
    return label.isEmpty ? AccountProfile.abbreviateAddress(wallet.address, truncationLength: 4, firstSectionLength: 6) : label
  }

  private func rowContent(_ wallet: Account) -> some View {
    HStack(spacing: 0) {
      if editMode {
        Image(systemName: "line.3.horizontal").foregroundStyle(RColor.labelQuaternary).padding(.trailing, 8)
      }
      Group {
        if let url = wallet.avatarURL {
          AccountAvatarImage(url: url) { RColor.Legacy.skeleton }
            .clipShape(Circle())
        } else {
          Text(wallet.emoji).font(.system(size: 17, weight: .heavy))
            .frame(width: 40, height: 40).background(wallet.accentColor, in: Circle())
        }
      }
      .frame(width: 40, height: 40)
      .rainbowShadow(RShadow.s12)
      VStack(alignment: .leading, spacing: 10) {
        RText(wallet.label?.isEmpty == false ? wallet.label! : AccountProfile.abbreviateAddress(wallet.address, truncationLength: 4, firstSectionLength: 6), .body17,
              resolvedColor: { [self] mode, contextAccent in isSelected(wallet) ? .blue50 : RForeground.label.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
          .accessibilityIdentifier("change-wallet-address-row-label-\(wallet.label?.isEmpty == false ? wallet.label! : AccountProfile.abbreviateAddress(wallet.address, truncationLength: 4, firstSectionLength: 6))")
        if let balance = balances[wallet.id] {
          RText(balance, .caption13, token: .labelSecondary, numberOfLines: 1)
        } else if !failedBalances.contains(wallet.id) {
          RText(L.t("wallet.change_wallet.loading_balance"), .caption13, token: .labelSecondary, numberOfLines: 1)
        }
      }
      .padding(.leading, 10).padding(.trailing, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 10) {
        if wallet.isReadOnly {
          if editMode {
            RText("􀋮", RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .bold), token: .labelTertiary)
          } else {
            RText(L.t("wallet.change_wallet.watching"), .caption13, weight: .bold, token: .labelTertiary)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .background(RColor.Legacy.blueGreyDark.opacity(0.03), in: Capsule())
              .overlay(Capsule().strokeBorder(RColor.separatorTertiary, lineWidth: 1))
          }
        }
        if editMode {
          menu(wallet)
        } else if isSelected(wallet) {
          RText("􀆅", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), color: RForeground.label.resolve(mode: .dark), align: .center)
            .frame(width: 22, height: 22)
            .background(Color.blue50, in: Circle()).rainbowShadow(RShadow.s12)
        }
      }
    }
    .frame(height: 64).contentShape(Rectangle())
  }

  private func menu(_ wallet: Account) -> some View {
    NativeContextMenu(title: walletMenuTitle(wallet), primaryAction: true, actions: { walletMenuActions(wallet) }) {
      RText("􀍠", RainbowType(size: 12, lineHeight: 15, tracking: 0, weight: .heavy), token: .labelQuaternary, align: .center)
        .frame(width: 28, height: 28)
        .background(RColor.fill, in: Circle()).frame(width: 44, height: 44)
    }
  }

  private func walletMenuActions(_ wallet: Account) -> [UIMenuElement] {
    [
      UIAction(title: L.t("wallet.change_wallet.address_menu.edit"), image: UIImage(systemName: "pencil")) { _ in app.select(wallet); editing = wallet },
      UIAction(title: L.t("wallet.change_wallet.address_menu.copy"), image: UIImage(systemName: "doc.fill")) { _ in UIPasteboard.general.string = wallet.address },
      UIAction(title: L.t("wallet.change_wallet.address_menu.remove"), image: UIImage(systemName: "trash.fill"), attributes: .destructive) { _ in removing = wallet }
    ]
  }

  private func editHint(width: CGFloat) -> some View {
    HStack(alignment: .center, spacing: 12) {
      RText("\u{100371}", .body17, weight: .heavy, color: RColor.FeatureHint.accent)
        .frame(width: 36, height: 36)
        .background(LinearGradient(colors: [RColor.FeatureHint.accent.opacity(0x1F / 255.0), RColor.FeatureHint.accent.opacity(0x14 / 255.0)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 0) {
        RText(L.t("wallet.change_wallet.edit_hint_tooltip.title"), .sub15, weight: .heavy, color: RColor.grey80, numberOfLines: 1)
        Spacer(minLength: 0)
        (Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.prefix")) +
         Text(" ") + Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.action")).foregroundColor(RColor.blue) +
         Text(" ") + Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.suffix")))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 13))
          .tracking(0.51)
          .foregroundStyle(RColor.grey60)
          .lineLimit(1)
          .modifier(CapsizeTrim(size: 13, lineHeight: 18))
      }
      .padding(.vertical, 4)
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: 36)
      Button { showEditHint = false } label: {
        RText("􀆄", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), color: RColor.grey60, align: .center)
          .frame(width: 28, height: 36)
      }
      .accessibilityLabel(L.t("button.dismiss"))
    }
    .padding(.horizontal, 16)
    .frame(width: width, height: 68)
    .background(RColor.FeatureHint.background, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(alignment: .topTrailing) {
      Path { path in
        path.move(to: CGPoint(x: 0, y: 10))
        path.addQuadCurve(to: CGPoint(x: 4, y: 6), control: CGPoint(x: 0, y: 10))
        path.addLine(to: CGPoint(x: 6, y: 4))
        path.addQuadCurve(to: CGPoint(x: 14, y: 4), control: CGPoint(x: 10, y: 0))
        path.addLine(to: CGPoint(x: 16, y: 6))
        path.addQuadCurve(to: CGPoint(x: 20, y: 10), control: CGPoint(x: 20, y: 10))
        path.closeSubpath()
      }
        .fill(RColor.FeatureHint.background)
        .frame(width: 20, height: 10)
        .offset(x: -26, y: -10)
        .allowsHitTesting(false)
    }
    .shadow(color: .black.opacity(0.3), radius: 25, y: 10)
  }

  private func loadBalances() async {
    let wallets = app.wallets
    if let selected = app.account, let assets = app.userAssets {
      balances[selected.id] = AmountFormatting.nativeDisplay(assets.reduce(Decimal.zero) { $0 + $1.nativeValue })
    }
    for wallet in wallets {
      guard !Task.isCancelled else { return }
      do {
        if let total = try await WalletSummaryClient().balance(address: wallet.address, addresses: wallets.map(\.address), currency: NativeCurrency.selected.code) {
          balances[wallet.id] = AmountFormatting.nativeDisplay(total)
        } else if balances[wallet.id] == nil {
          failedBalances.insert(wallet.id)
        }
      } catch {
        if balances[wallet.id] == nil { failedBalances.insert(wallet.id) }
      }
    }
  }
}
