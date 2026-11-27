// Port of src/screens/ChooseWalletGroup.tsx
// ChooseWalletGroup.tsx:31-73,128-174,216-255
// surfaceSecondary, gap 20, horizontal 24
// +-- back: top 24, bottom 12, 20x20, scale .9
// +-- title 22 heavy; description 15 semibold; separatorTertiary
// +-- scroll: top 20, horizontal 24, bottom 64, gap 16
//     +-- new group: height 60, radius 30, inset 12, icon 36, scale .95
//     +-- mnemonic groups: inset 12, gap 16; avatar grid 40, names 15/13
import SwiftUI

struct ChooseWalletGroup: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  var onComplete: () -> Void
  @State private var selectedGroup: UUID?
  @State private var creatingNew = false
  @State private var showingName = false
  @State private var error: String?
  @State private var backupGroup: UUID?
  @State private var showingBackup = false
  @State private var isCreating = false
  @State private var profileEmoji: String?
  @State private var profileColor: Int?

  private var groups: [[Account]] {
    var result: [[Account]] = []
    for wallet in app.wallets {
      guard let groupID = wallet.groupID, wallet.derivationIndex != nil,
            !wallet.isReadOnly, wallet.ledgerDeviceID == nil else { continue }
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
            RText("􀆉", .heading22, weight: .bold, token: .blue).frame(width: 20, height: 20)
              .padding(64).contentShape(Rectangle()).padding(-64)
          }.buttonStyle(.pressAnimation(scaleTo: 0.9))
          Spacer()
        }.padding(.top, 24).padding(.bottom, 12)
        RText(L.t("wallet.new.choose_wallet_group.title"), .heading22, weight: .heavy, align: .center)
        RText(L.t("wallet.new.choose_wallet_group.description"), .sub15, weight: .semibold, token: .labelQuaternary, align: .center)
        RColor.separatorTertiary.frame(height: 1 / UIScreen.main.scale)
      }.padding(.horizontal, 24)
      ScrollView {
        VStack(spacing: 16) {
          Button {
            creatingNew = true; selectedGroup = nil; showingName = true
          } label: {
            HStack(spacing: 10) {
              Image("CreateNewWalletGroup").resizable().frame(width: 36, height: 36).clipShape(Circle())
              VStack(alignment: .leading, spacing: 10) {
                RText(L.t("wallet.new.new_wallet_group.title"), .body17, weight: .heavy, color: RColor.blue)
                RText(L.t("wallet.new.new_wallet_group.description"), .caption13, weight: .bold, token: .labelQuaternary)
              }
              Spacer()
            }.padding(.horizontal, 12).frame(height: 60)
              .background(RColor.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 30))
              .overlay(RoundedRectangle(cornerRadius: 30).stroke(RColor.blue.opacity(0.06), lineWidth: 1))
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
                        Group {
                          if let url = account.avatarURL {
                            AccountAvatarImage(url: url) { account.accentColor }
                          } else {
                            Text(account.emoji).font(.system(size: 7))
                              .frame(maxWidth: .infinity, maxHeight: .infinity)
                              .background(account.accentColor)
                          }
                        }
                        .frame(width: 14, height: 14).clipShape(Circle())
                      }
                    }.padding(5).frame(width: 40, height: 40, alignment: .topLeading)
                      .background(RColor.separatorSecondary, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 8) {
                      RText(Self.groupName(first.groupName ?? "My Wallet"), .sub15, weight: .semibold)
                      HStack(spacing: 5) {
                        RText(first.ens.map(Self.abbreviateName) ?? AccountProfile.abbreviateAddress(first.address, truncationLength: 4, firstSectionLength: 4), .caption13, weight: .bold, token: .labelQuaternary)
                        if group.count > 1 {
                          RText("+\(group.count - 1)", .mini11, weight: .bold, token: .labelQuaternary)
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
                           showsAvatar: !creatingNew, onAvatarChange: { emoji, color in
          profileEmoji = emoji
          profileColor = color
        }) { name in
          showingName = false
          Task { await create(name: name) }
        } onCancel: {
          showingName = false
        }
      }
    }
    .overlay {
      if isCreating {
        GeometryReader { geometry in
          ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            HStack(spacing: 8) {
              ProgressView()
                .tint(RColor.Legacy.blueGreyDark)
                .frame(width: 25, height: 25)
              RText(L.t("loading.creating_wallet"), .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark)
            }
            .padding(.top, 19)
            .padding(.horizontal, 19)
            .padding(.bottom, 22)
            .background(.ultraThinMaterial)
            .background(RColor.Legacy.blueGreyDark.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .offset(y: geometry.safeAreaInsets.top / 2)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .zIndex(1)
      }
    }
    .sheet(isPresented: $showingBackup, onDismiss: {
      BackupsStore.recordPromptDismissal()
      router.sheetDidDismiss()
      onComplete()
    }) {
      if BackupsStore.backupProvider == .cloud {
        BackupPrompt(variant: .cloud) { showingBackup = false }
      } else {
        BackupChoicePrompt { showingBackup = false }
      }
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
  }

  private static func groupName(_ name: String) -> String {
    guard let first = name.first, first.unicodeScalars.contains(where: {
      ($0.properties.isEmoji && $0.value > 0x7F) || $0.value == 0xFE0F
    }) else { return name }
    return String(name.dropFirst(2))
  }

  private static func abbreviateName(_ name: String) -> String {
    guard !name.hasPrefix("0x"), let dot = name.firstIndex(of: ".") else { return name }
    let label = String(name[..<dot])
    guard label.utf16.count > 22 else { return name }
    let units = Array(label.utf16)
    return String(decoding: units.prefix(16), as: UTF16.self) + "..."
      + String(decoding: units.suffix(4), as: UTF16.self) + name[dot...]
  }

  private func create(name: String) async {
    guard !isCreating else { return }
    isCreating = true
    defer { isCreating = false }
    try? await Task.sleep(for: .milliseconds(17))
    do {
      if creatingNew {
        let defaultName = L.t("wallet.action.create_wallet_group_placeholder", ["numWalletGroups": groups.count + 1])
        try await app.addSigningWallet(.create, imported: false)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        app.account?.groupName = trimmed.isEmpty ? defaultName : trimmed
        backupGroup = app.account?.groupID
        showingBackup = backupGroup != nil
      } else if let selectedGroup {
        try await app.createAccount(inGroup: selectedGroup)
        if let account = app.account, !name.isEmpty { app.rename(account, label: name) }
        if let emoji = profileEmoji { app.account?.emoji = emoji }
        if let color = profileColor { app.account?.colorIndex = color }
        profileEmoji = nil
        profileColor = nil
        onComplete()
      }
    } catch {
      self.error = error.localizedDescription
    }
  }
}
