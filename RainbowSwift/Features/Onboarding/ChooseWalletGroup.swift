// Port of src/screens/ChooseWalletGroup.tsx
// surfaceSecondary, gap 20, horizontal 24
// ├── back: top 24, bottom 12, 20x20, scale .9
// ├── title 22 heavy; description 15 semibold; separator
// └── scroll: top 20, horizontal 24, bottom 64, gap 16
//     ├── new group: 60 high, radius 30, inset 12, icon 36, scale .95
//     └── groups: inset 12, gap 16; avatar grid 40, names 15/13
import SwiftUI

struct ChooseWalletGroup: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  var onComplete: () -> Void
  @State private var selectedGroup: UUID?
  @State private var creatingNew = false
  @State private var showingName = false
  @State private var error: String?
  @State private var backupGroup: UUID?
  @State private var showingBackup = false

  private var groups: [[Account]] {
    var result: [[Account]] = []
    for wallet in app.wallets {
      guard let groupID = wallet.groupID else { continue }
      if let index = result.firstIndex(where: { $0.first?.groupID == groupID }) {
        result[index].append(wallet)
      } else {
        result.append([wallet])
      }
    }
    return result
  }

  var body: some View {
    VStack(spacing: 20) {
      VStack(spacing: 20) {
        HStack {
          Button { dismiss() } label: {
            Image(systemName: "chevron.left").font(.system(size: 22, weight: .bold))
              .foregroundStyle(Color.blue50).frame(width: 20, height: 20)
              .contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.9))
          Spacer()
        }.padding(.top, 24).padding(.bottom, 12)
        RText(L.t("wallet.new.choose_wallet_group.title"), .heading22, weight: .heavy, align: .center)
        RText(L.t("wallet.new.choose_wallet_group.description"), .sub15, weight: .semibold, color: RColor.labelQuaternary, align: .center)
        RColor.separator.frame(height: 1 / UIScreen.main.scale)
      }.padding(.horizontal, 24)
      ScrollView {
        VStack(spacing: 16) {
          Button {
            creatingNew = true; selectedGroup = nil; showingName = true
          } label: {
            HStack(spacing: 10) {
              Image("CreateNewWallet").resizable().frame(width: 36, height: 36).clipShape(Circle())
              VStack(alignment: .leading, spacing: 10) {
                RText(L.t("wallet.new.new_wallet_group.title"), .body17, weight: .heavy, color: .blue50)
                RText(L.t("wallet.new.new_wallet_group.description"), .caption13, weight: .bold, color: RColor.labelQuaternary)
              }
              Spacer()
            }.padding(.horizontal, 12).frame(height: 60)
              .background(Color.blue50.opacity(0.05), in: RoundedRectangle(cornerRadius: 30))
              .overlay(RoundedRectangle(cornerRadius: 30).stroke(Color.blue50.opacity(0.06), lineWidth: 1))
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          VStack(spacing: 16) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
              if let first = group.first, let id = first.groupID {
                Button {
                  selectedGroup = id; creatingNew = false; showingName = true
                } label: {
                  HStack(spacing: 10) {
                    LazyVGrid(columns: [GridItem(.fixed(14), spacing: 2), GridItem(.fixed(14), spacing: 2)], spacing: 2) {
                      ForEach(Array(group.prefix(4))) { account in
                        Text(account.emoji).font(.system(size: 7)).frame(width: 14, height: 14)
                          .background(account.accentColor, in: Circle())
                      }
                    }.padding(5).frame(width: 40, height: 40, alignment: .topLeading)
                      .background(RColor.separatorSecondary, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 8) {
                      RText(first.groupName ?? "My Wallet", .sub15, weight: .semibold)
                      HStack(spacing: 5) {
                        RText(first.ens ?? AccountProfile.abbreviateAddress(first.address, truncationLength: 4, firstSectionLength: 4), .caption13, weight: .bold, color: RColor.labelQuaternary)
                        if group.count > 1 {
                          RText("+\(group.count - 1)", .mini11, weight: .bold, color: RColor.labelQuaternary)
                            .padding(.horizontal, 3.5).frame(height: 16)
                            .background(RColor.separatorSecondary, in: RoundedRectangle(cornerRadius: 6))
                        }
                      }
                    }
                    Spacer()
                  }.contentShape(Rectangle())
                }.buttonStyle(.pressAnimation(scaleTo: 0.95))
              }
            }
          }.padding(.horizontal, 12)
        }.padding(.top, 20).padding(.horizontal, 24).padding(.bottom, 64)
      }.padding(.top, -20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfaceSecondary.ignoresSafeArea())
    .overlay {
      if showingName {
        WalletProfileModal(address: "", initialName: "",
                           submitTitle: creatingNew ? L.t("wallet.action.create_wallet_group") : L.t("wallet.new.create_wallet"),
                           placeholder: creatingNew ? L.t("wallet.action.create_wallet_group_placeholder", ["numWalletGroups": groups.count + 1]) : L.t("wallet.new.name_wallet"),
                           showsAvatar: false) { name in
          showingName = false
          Task { await create(name: name) }
        } onCancel: {
          showingName = false
        }
      }
    }
    .sheet(isPresented: $showingBackup, onDismiss: onComplete) {
      if let backupGroup {
        NavigationStack {
          VStack(spacing: 0) {
            RText(L.t("back_up.cloud.how_would_you_like_to_backup"), .heading26, weight: .bold, align: .center)
              .padding(.horizontal, 24).padding(.bottom, 44)
            RColor.separatorSecondary.frame(height: 1)
            NavigationLink {
              WalletBackupFlow(groupID: backupGroup)
            } label: {
              HStack(alignment: .center, spacing: 16) {
                Image("ManuallyBackedUp").resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 8) {
                  RText(L.t("back_up.cloud.manual_backup"), .body17, weight: .heavy)
                  RText(L.t("back_up.cloud.choose_backup_manual_description"), .caption14, weight: .semibold, color: RColor.labelTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(RColor.labelTertiary)
              }.padding(.vertical, 24)
            }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          }
          .padding(.horizontal, 24).padding(.vertical, 44)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .background(RColor.surfaceSecondary)
          .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L.t("button.done")) { showingBackup = false } } }
        }
      }
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
  }

  private func create(name: String) async {
    do {
      if creatingNew {
        let defaultName = L.t("wallet.action.create_wallet_group_placeholder", ["numWalletGroups": groups.count + 1])
        try app.createWallet()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        app.account?.groupName = trimmed.isEmpty ? defaultName : trimmed
        backupGroup = app.account?.groupID
        showingBackup = backupGroup != nil
      } else if let selectedGroup {
        try await app.createAccount(inGroup: selectedGroup)
        if let account = app.account, !name.isEmpty { app.rename(account, label: name) }
        onComplete()
      }
    } catch {
      self.error = error.localizedDescription
    }
  }
}
