// Port of src/screens/change-wallet/ChangeWalletSheet.tsx
// Panel: horizontal 20, max height min(690, screen - 100)
// ├── header: top 32, bottom 12, Wallets 20 heavy, Edit/Done 17 medium right 4
// ├── WalletList: top 20; AddressRow height 64, avatar 40, gap 10, name 17, balance 13
// │   └── Watching pill / selected check 22 / edit actions 28
// └── footer height 91, top 24, Add pill height 44, horizontal 16, radius 22
import SwiftUI
import UIKit

struct ChangeWalletSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var editMode = false
  @State private var editing: Account?
  @State private var removing: Account?
  @State private var error: String?
  @State private var showAdd = false
  @State private var backupAfterAdd = false
  @State private var showBackupPrompt = false
  @State private var path: [ImportOrWatchWalletSheet.WalletType] = []
  @State private var balances: [UUID: String] = [:]

  var body: some View {
    ZStack {
      RColor.surfaceSecondaryElevated.ignoresSafeArea()
      VStack(spacing: 0) {
        ZStack(alignment: .trailing) {
          RText(L.t("wallet.change_wallet.wallets"), .title20, weight: .heavy)
            .frame(maxWidth: .infinity)
          Button { editMode.toggle() } label: {
            RText(L.t(editMode ? "button.done" : "button.edit"), .body17, color: .blue50)
              .frame(minWidth: 44, minHeight: 44)
          }
          .buttonStyle(.pressAnimation())
        }
        .padding(.top, 32).padding(.bottom, 12)
        ScrollView {
          VStack(spacing: 0) {
            Color.clear.frame(height: 20)
            ForEach(app.wallets) { wallet in row(wallet) }
          }
          .padding(.bottom, 67)
        }
        .overlay(alignment: .bottom) {
          HStack {
            Spacer()
            Button {
              path = []
              showAdd = true
            } label: {
              HStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 17, weight: .heavy))
                RText(L.t("button.add"), .body17, weight: .heavy)
              }
              .foregroundStyle(RColor.label)
              .padding(.horizontal, 16).frame(height: 44)
              .background(Color.blue50, in: Capsule())
            }
            .buttonStyle(.pressAnimation())
          }
          .padding(.top, 24).frame(height: 91, alignment: .top)
          .background(RColor.surfaceSecondaryElevated)
        }
      }
      .padding(.horizontal, 20)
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
      NavigationStack(path: $path) {
        AddWalletSheet(isFirstWallet: false) { path.append($0) }
          .navigationBarTitleDisplayMode(.inline)
          .navigationDestination(for: ImportOrWatchWalletSheet.WalletType.self) { type in
            if type == .create {
              ChooseWalletGroup {
                showAdd = false
                dismiss()
              }
              .navigationBarHidden(true)
            } else {
              ImportOrWatchWalletSheet(type: type) { completion in
                backupAfterAdd = completion == .backupCloud
                showAdd = false
              }
              .navigationBarTitleDisplayMode(.inline)
            }
          }
      }
      .presentationDragIndicator(.visible)
      .presentationDetents([.large])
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
        Button {
          guard wallet.id != app.selectedAccountID else { return }
          app.select(wallet)
          dismiss()
        } label: {
          rowContent(wallet)
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }
    .contextMenu { menuContents(wallet) }
  }

  private func rowContent(_ wallet: Account) -> some View {
    HStack(spacing: 0) {
      if editMode {
        Image(systemName: "line.3.horizontal").foregroundStyle(RColor.labelQuaternary).padding(.trailing, 8)
      }
      Text(wallet.emoji).font(.system(size: 17, weight: .heavy))
        .frame(width: 40, height: 40).background(wallet.accentColor, in: Circle())
        .rainbowShadow(RShadow.s12)
      VStack(alignment: .leading, spacing: 10) {
        RText(wallet.label?.isEmpty == false ? wallet.label! : AccountProfile.abbreviateAddress(wallet.address, truncationLength: 4, firstSectionLength: 6), .body17,
              color: wallet.id == app.selectedAccountID ? .blue50 : RColor.label, numberOfLines: 1)
        RText(balances[wallet.id] ?? L.t("wallet.change_wallet.loading_balance"), .caption13, color: RColor.labelSecondary, numberOfLines: 1)
      }
      .padding(.leading, 10).padding(.trailing, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 10) {
        if wallet.isReadOnly {
          if editMode {
            Image(systemName: "eye.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(RColor.labelTertiary)
          } else {
            RText(L.t("wallet.change_wallet.watching"), .caption13, weight: .bold, color: RColor.labelTertiary)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .background(RColor.fill, in: Capsule())
          }
        }
        if editMode {
          menu(wallet)
        } else if wallet.id == app.selectedAccountID {
          Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
            .foregroundStyle(RColor.label).frame(width: 22, height: 22)
            .background(Color.blue50, in: Circle()).rainbowShadow(RShadow.s12)
        }
      }
    }
    .frame(height: 64).contentShape(Rectangle())
  }

  private func menu(_ wallet: Account) -> some View {
    Menu { menuContents(wallet) } label: {
      Image(systemName: "ellipsis").font(.system(size: 12, weight: .heavy))
        .foregroundStyle(RColor.labelQuaternary).frame(width: 28, height: 28)
        .background(RColor.fill, in: Circle()).frame(width: 44, height: 44)
    }
  }

  @ViewBuilder private func menuContents(_ wallet: Account) -> some View {
    Button(L.t("wallet.change_wallet.address_menu.edit"), systemImage: "pencil") { app.select(wallet); editing = wallet }
    Button(L.t("wallet.change_wallet.address_menu.copy"), systemImage: "doc.fill") { UIPasteboard.general.string = wallet.address }
    Button(L.t("wallet.change_wallet.address_menu.remove"), systemImage: "trash.fill", role: .destructive) { removing = wallet }
  }

  private func loadBalances() async {
    guard let networks = try? await BackendNetworksClient().fetchNetworks() else { return }
    let ids = networks.map(\.id)
    for wallet in app.wallets {
      guard !Task.isCancelled else { return }
      if let assets = try? await PlatformClient().fetchUserAssets(address: wallet.address, currency: NativeCurrency.selected.code, chainIds: ids) {
        let total = assets.reduce(Decimal.zero) { $0 + (Decimal(string: $1.value, locale: Locale(identifier: "en_US_POSIX")) ?? 0) }
        balances[wallet.id] = AmountFormatting.nativeDisplay(total)
      }
    }
  }
}
