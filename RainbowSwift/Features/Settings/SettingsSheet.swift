// Port of src/screens/SettingsSheet/components/SettingsSection.tsx
// SettingsSheet / SimpleSheet (surfaceSecondary, iOS top inset 12)
// └── MenuContainer (horizontal 19, stack 36, footer top 32)
//     ├── Menu (card radius 18, shadow 12, separator)
//     │   ├── Wallets & Backup / Currency / Theme / Privacy / App Icon (height 60)
//     │   └── ImageIcon 60, left slot 46, horizontal inset 16, arrow 7×16
//     ├── Menu (radius 18): Support / Share / Learn / X / Review (height 52)
//     └── AppVersionStamp (14/19 bold)
// CurrencySection: MenuItem height 52, flags and selected checkmark.
// SecretWarning: inset 24, top 104, heading gap 20, warning rows gap 36;
// SecretDisplayCard: radius 25, horizontal 24, height 240 (phrase) / 120 (key).
// Theme: System / Light / Dark context menu; Language: 52pt rows and selected check.
// Backup status: 72pt header icon, title and description; wallet rows show warning.
// AppVersionStamp: 15 presses, reset after 3 seconds without a press.
import SwiftUI
import UIKit

import UniformTypeIdentifiers
struct SettingsSheet: View {
  private let backupGroupID: UUID?

  init(backupGroupID: UUID? = nil) {
    self.backupGroupID = backupGroupID
  }
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var path: [Page] = []
  @State private var secretKind: SecretKind = .phrase
  @State private var secret: String?
  @State private var authenticationError = false
  @State private var backupAccount: Account?
  @State private var hasPhrase = false
  @State private var isBackingUp = false
  @State private var iconError = false
  @State private var restartNotice = false
  @State private var mailError = false
  @State private var selectedIcon = UIApplication.shared.alternateIconName
  @State private var diagnosticsPresented = false
  @State private var versionTapCount = 0
  @State private var versionLastTap: Date?
  @State private var backupRevision = 0
  @State private var experimentalRevision = 0
  @AppStorage("languageSettings") private var languageSettings = true
  @AppStorage("doNotTrack") private var doNotTrack = false
  @AppStorage("RPC_FORK") private var rpcFork = false
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @AppStorage("theme") private var theme = "system"
  @Environment(\.scenePhase) private var scenePhase

  private enum Page: Hashable { case backup, walletBackup, manualBackup, currency, language, warning, secret, privacy, appIcon, developer, network, support, supportCategories }
  private enum SecretKind { case phrase, key }
  private let itemType = RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold)

  var body: some View {
    NavigationStack(path: $path) {
      Group {
        if backupGroupID != nil {
          walletBackup
        } else {
          menu
        }
      }
        .navigationTitle(backupGroupID == nil ? L.t("settings.label") : (backupAccount?.displayName ?? L.t("wallet.wallet_title")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button(L.t("settings.done")) { dismiss() }.fontWeight(.semibold)
          }
        }
        .navigationDestination(for: Page.self) { page in
          switch page {
          case .backup: backup.navigationTitle(L.t("settings.backup"))
          case .walletBackup: walletBackup.navigationTitle(backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .manualBackup:
            BackupPrompt(variant: .manual, onDone: { path.removeLast() }, onBackup: {
              secretKind = .phrase
              isBackingUp = true
              path.append(.warning)
            })
              .navigationTitle(backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .currency: currency.navigationTitle(L.t("settings.currency.title"))
          case .language: language.navigationTitle(L.t("settings.language"))
          case .warning: warning.navigationTitle(backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .secret: secretView.navigationTitle(backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .privacy: privacy.navigationTitle(L.t("settings.privacy"))
          case .appIcon: appIcons.navigationTitle(L.t("settings.app_icon"))
          case .developer: developer.navigationTitle(L.t("settings.developer"))
          case .network: network.navigationTitle(L.t("settings.network"))
          case .support: support.navigationTitle(L.t("settings.support.title"))
          case .supportCategories: supportCategories.navigationTitle(L.t("settings.support.entry.contact_support"))
          }
        }
    }
    .tint(RColor.Legacy.appleBlue)
    .sheet(isPresented: $diagnosticsPresented) { WalletDiagnosticsSheet() }
    .onAppear {
      guard let backupGroupID, let account = app.wallets.first(where: { $0.id == backupGroupID }) else { return }
      backupAccount = account
      hasPhrase = account.groupID != nil
    }
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { secret = nil; if path.last == .secret { path.removeLast() } }
    }
    .alert("Unable to change app icon", isPresented: $iconError) { Button(L.t("button.ok"), role: .cancel) {} }
    .alert(L.t("error_boundary.restart_rainbow"), isPresented: $restartNotice) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: { Text("Close and reopen Rainbow for this change to take effect.") }
    .alert(L.t("send_feedback.email_error.title"), isPresented: $mailError) {
      Button(L.t("send_feedback.copy_email")) { UIPasteboard.general.string = "support@rainbow.me" }
      Button(L.t("button.cancel"), role: .cancel) {}
    }
  }

  private var menu: some View {
    ScrollView {
      VStack(spacing: 36) {
        group {
          row(L.t("settings.backup"), image: "WalletsAndBackup", warning: hasUnbackedWallets, arrow: true, height: 60) { path.append(.backup) }
          separator
          row(L.t("settings.currency.title"), image: "settingsCurrencyDark", selection: currencyCode, arrow: true, height: 60) { path.append(.currency) }
          separator
          Menu {
            Picker(L.t("settings.theme"), selection: $theme) {
              Label(L.t("settings.theme_section.system"), systemImage: "gear").tag("system")
              Label(L.t("settings.theme_section.light"), systemImage: "sun.max").tag("light")
              Label(L.t("settings.theme_section.dark"), systemImage: "moon").tag("dark")
            }
          } label: {
            rowContents(L.t("settings.theme"), image: "settingsDarkModeDark", selection: L.t("settings.theme_section.\(theme)"), chevron: true, height: 60)
          }
          if app.account?.isReadOnly == false {
            separator
            row(L.t("settings.privacy"), image: "settingsPrivacyDark", arrow: true, height: 60) { path.append(.privacy) }
          }
          if languageSettings {
            separator
            row(L.t("settings.language"), emoji: "🌐", selection: L.languages.first(where: { $0.code == L.shared.language })?.label ?? "", arrow: true, height: 60) { path.append(.language) }
          }
          separator
          row(L.t("settings.app_icon"), image: "settingsAppIconDark", arrow: true, height: 60) { path.append(.appIcon) }
          separator
          row(L.t("settings.developer"), emoji: "🛠️", arrow: true, height: 60) { path.append(.developer) }
        }
        group {
          row(L.t("settings.support.title"), emoji: "💬", arrow: true, height: 52) { path.append(.support) }
          separator
          ShareLink(item: "\(L.t("settings.hey_friend_message")) https://rainbow.me") {
            rowContents(L.t("settings.share_rainbow"), emoji: "🌈", height: 52)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          separator
          row(L.t("settings.learn"), emoji: "🧠", height: 52) { open("https://learn.rainbow.me?utm_medium=referral&utm_source=rainbow-app&campaign=settings") }
          separator
          row(L.t("settings.follow_us_on_twitter"), emoji: "𝕏", height: 52) { open("https://x.com/rainbowdotme") }
          separator
          row(L.t("settings.review"), emoji: "❤️", height: 52) { open("itms-apps://itunes.apple.com/us/app/appName/id1457119021?mt=8&action=write-review") }
        }
      }
      .padding(.horizontal, 19)
      .padding(.top, 12)
      Button {
        let now = Date()
        if let start = versionLastTap, now.timeIntervalSince(start) <= 3 {
          versionTapCount += 1
        } else {
          versionTapCount = 1
          versionLastTap = now
        }
        if versionTapCount == 15 {
          versionTapCount = 0
          versionLastTap = nil
          diagnosticsPresented = true
        }
      } label: {
        RText("\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · internal", .deprecated14, color: RColor.secondary60.opacity(0.5))
          .padding(.horizontal, 40).padding(.vertical, 10).contentShape(Rectangle())
      }.buttonStyle(.plain).padding(.top, 22).padding(.bottom, 14)
    }
    .background(RColor.surfacePrimary)
  }

  private var backup: some View {
    ScrollView {
      group {
        ForEach(Array(app.wallets.enumerated()), id: \.element.id) { index, account in
          if index > 0 { separator }
          row(account.displayName, emoji: account.emoji, selection: !account.isReadOnly && !isBackedUp(account) ? L.t("wallet.back_ups.not_backed_up") : nil, arrow: true, height: 60) {
            backupAccount = account
            hasPhrase = account.groupID != nil
            path.append(.walletBackup)
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var walletBackup: some View {
    ScrollView {
      if let account = backupAccount {
        if !account.isReadOnly {
          let backedUp = isBackedUp(account)
          let kind = L.t(hasPhrase ? "back_up.secret.secret_phrase_title" : "back_up.secret.private_key_title").lowercased()
          group {
            VStack(spacing: 16) {
              if backedUp {
                Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72)
              } else {
                Image(systemName: "exclamationmark.triangle.fill")
                  .font(.system(size: 40)).foregroundStyle(Color.red50).frame(width: 72, height: 72)
              }
              RText(L.t(backedUp ? "wallet.back_ups.backed_up_manually" : "wallet.back_ups.not_backed_up"), itemType, weight: .heavy, align: .center)
              RText(L.t(backedUp ? "wallet.back_ups.backed_up_message" : "wallet.back_ups.not_backed_up_message", ["backupType": kind]),
                    .caption14, color: RColor.secondary60, align: .center)
            }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
          }.padding(.horizontal, 19).padding(.top, 12)
        }
        group {
          row(account.displayName, emoji: account.emoji, height: 60, action: nil)
          if !account.isReadOnly {
            separator
            row(L.t("back_up.manual.backup_manually"), arrow: true, height: 52) {
              if hasPhrase {
                path.append(.manualBackup)
              } else {
                secretKind = .key
                isBackingUp = true
                path.append(.warning)
              }
            }
            if hasPhrase {
              separator
              row(L.t("wallet.back_ups.view_secret_phrase"), arrow: true, height: 52) { isBackingUp = false; secretKind = .phrase; path.append(.warning) }
            }
            separator
            row(L.t("wallet.back_ups.view_private_key"), arrow: true, height: 52) { isBackingUp = false; secretKind = .key; path.append(.warning) }
          }
        }.padding(.horizontal, 19).padding(.top, 12)
      }
    }.background(RColor.surfacePrimary)
  }

  private var currency: some View {
    ScrollView {
      group {
        ForEach(Array(NativeCurrency.all.enumerated()), id: \.element.code) { index, currency in
          if index > 0 { separator }
          Button {
            NativeCurrency.selected = currency
            currencyCode = currency.code
          } label: {
            HStack(spacing: 0) {
              Text(currency.emoji).font(.system(size: 18)).frame(width: 46, alignment: .leading).padding(.leading, 7)
              RText(currency.label, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
              Spacer(minLength: 8)
              if currency.code == currencyCode { Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue) }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var language: some View {
    ScrollView {
      group {
        ForEach(Array(L.languages.enumerated()), id: \.element.code) { index, item in
          if index > 0 { separator }
          Button {
            L.shared.language = item.code
          } label: {
            HStack {
              RText(item.label, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
              Spacer()
              if item.code == L.shared.language {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue)
              }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
          .accessibilityAddTraits(item.code == L.shared.language ? .isSelected : [])
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private func isBackedUp(_ account: Account) -> Bool {
    _ = backupRevision
    let defaults = UserDefaults.standard
    return defaults.bool(forKey: "manualBackup.\((account.groupID ?? account.id).uuidString)")
      || app.wallets.contains { wallet in
        wallet.groupID != nil && wallet.groupID == account.groupID
          && defaults.bool(forKey: "manualBackup.\(wallet.id.uuidString)")
      }
  }

  private var hasUnbackedWallets: Bool {
    app.wallets.contains { !$0.isReadOnly && !isBackedUp($0) }
  }

  private var privacy: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        group {
          Toggle(isOn: Binding(get: { !doNotTrack }, set: { doNotTrack = !$0 })) {
            RText(L.t("settings.privacy_section.analytics_toggle"), itemType, color: RColor.Legacy.sky)
          }.tint(.green).padding(.horizontal, 16).frame(height: 52)
        }
        RText(L.t("settings.privacy_section.analytics_toggle_description"), .caption13, color: RColor.labelSecondary)
          .padding(.horizontal, 16)
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var appIcons: some View {
    ScrollView {
      group {
        ForEach(["og", "pixel"], id: \.self) { icon in
          if icon == "pixel" { separator }
          Button {
            guard UIApplication.shared.supportsAlternateIcons else { iconError = true; return }
            UIApplication.shared.setAlternateIconName(icon == "og" ? nil : icon) { error in
              DispatchQueue.main.async {
                if error != nil { iconError = true }
                else { selectedIcon = UIApplication.shared.alternateIconName }
              }
            }
          } label: {
            HStack(spacing: 12) {
              if let image = UIImage(named: icon) {
                Image(uiImage: image).resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 8))
              }
              RText(icon == "og" ? "OG" : "Pixel", itemType, color: RColor.Legacy.sky)
              Spacer()
              if (selectedIcon ?? "og") == icon {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue)
              }
            }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var developer: some View {
    let _ = experimentalRevision
    return ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        group {
          Toggle(isOn: $rpcFork) {
            RText("Mainnet fork via anvil", itemType, color: RColor.Legacy.sky)
          }
          .tint(.green).padding(.horizontal, 16).frame(height: 52)
          .onChange(of: rpcFork) { _, _ in restartNotice = true }
          separator
          row(L.t("settings.network"), emoji: "🌐", arrow: true, height: 52) { path.append(.network) }
          separator
          row(L.t("developer_settings.reset_experimental_config"), emoji: "🤷", height: 52) {
            for flag in ExperimentalFlags.Flag.allCases { UserDefaults.standard.removeObject(forKey: flag.key) }
            experimentalRevision += 1
          }
        }
        RText(L.t("developer_settings.headers.feature_flags"), .sub15Semibold, color: RColor.labelSecondary).padding(.horizontal, 16)
        group {
        ForEach(Array(ExperimentalFlags.Flag.allCases.filter(\.visible).sorted { $0.rawValue < $1.rawValue }.enumerated()), id: \.element) { index, flag in
          if index > 0 { separator }
          Button {
            ExperimentalFlags.set(flag, to: !ExperimentalFlags.isOn(flag))
            experimentalRevision += 1
            if flag.needsRestart { restartNotice = true }
          } label: {
            HStack {
              RText(flag.rawValue, itemType, color: RColor.Legacy.sky)
              Spacer()
              if ExperimentalFlags.isOn(flag) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue)
              }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var network: some View {
    ScrollView {
      group {
        ForEach([false, true], id: \.self) { fork in
          if fork { separator }
          Button {
            if rpcFork != fork {
              rpcFork = fork
              restartNotice = true
            }
          } label: {
            HStack {
              RText(fork ? TransferNetwork.localFork.name : TransferNetwork.sepolia.name, itemType, color: RColor.Legacy.sky)
              Spacer()
              if rpcFork == fork { Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue) }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var support: some View {
    ScrollView {
      VStack(spacing: 24) {
        Button { path.append(.supportCategories) } label: {
          VStack(spacing: 16) {
            HStack(spacing: 10) {
              Text("🙋").font(.system(size: 20))
              RText(L.t("settings.support.entry.contact_support"), .title20, weight: .heavy)
            }
            RText(L.t("settings.support.entry.contact_support_description"), .sub15, color: RColor.labelTertiary, align: .center)
            RText(L.t("settings.support.entry.get_started") + "  →", .body17Semibold, color: RColor.Legacy.appleBlue)
              .padding(.vertical, 12).padding(.horizontal, 16)
              .background(RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
          }.frame(maxWidth: .infinity).padding(20)
            .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.pressAnimation(scaleTo: 0.98))
        group {
          row(L.t("settings.support.entry.share_feedback"), emoji: "💡", height: 60) { sendMail(category: nil) }
          separator
          row(L.t("settings.support.entry.faqs_and_guides"), emoji: "📚", height: 52) { open("https://rainbow.me/support") }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var supportCategories: some View {
    let categories: [(String, String, String, String)] = [
      ("☁️", L.t("settings.support.category.backup_recovery.name"), L.t("settings.support.category.backup_recovery.description"), "Backup & Recovery"),
      ("🚀", L.t("settings.support.category.getting_started.name"), L.t("settings.support.category.getting_started.description"), "Getting Started"),
      ("💰", L.t("settings.support.category.tokens_transactions.name"), L.t("settings.support.category.tokens_transactions.description"), "Tokens & Transactions"),
      ("🔄", L.t("settings.support.category.bridge_swap.name"), L.t("settings.support.category.bridge_swap.description"), "Bridge & Swap"),
      ("⭐", L.t("settings.support.category.rewards.name"), L.t("settings.support.category.rewards.description"), "Rewards"),
      ("🚨", L.t("settings.support.category.security.name"), L.t("settings.support.category.security.description"), "Security"),
      ("🤝", L.t("settings.support.category.partnership.name"), L.t("settings.support.category.partnership.description"), "Partnership"),
      ("❓", L.t("settings.support.category.other.name"), L.t("settings.support.category.other.description"), "Other")
    ]
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        RText(L.t("settings.support.entry.category_picker_description"), .sub15Semibold, color: RColor.labelSecondary)
          .padding(.horizontal, 16)
        group {
          ForEach(Array(categories.enumerated()), id: \.offset) { index, category in
            if index > 0 { separator }
            Button { sendMail(category: category.3) } label: {
              HStack(spacing: 0) {
                Text(category.0).font(.system(size: 18)).frame(width: 46, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                  RText(category.1, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
                  RText(category.2, .caption13, color: RColor.labelSecondary, numberOfLines: 1)
                }
                Spacer(minLength: 0)
              }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private func sendMail(category: String?) {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    let subject = category.map { "🌈 Help [\($0)] - iOS \(version)" } ?? "🌈 Feedback - iOS \(version)"
    var components = URLComponents()
    components.scheme = "mailto"
    components.path = "support@rainbow.me"
    let addresses = app.wallets.map(\.address).joined(separator: ", ")
    let debug = "\n\n\n---\nDebug Info (please do not delete):\nApp: \(version)\nPlatform: iOS\nDevice: \(UIDevice.current.model)\nOS: iOS \(UIDevice.current.systemVersion)\nDevice ID: unknown\nWallets: \(addresses.isEmpty ? "none" : addresses)"
    components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: debug)]
    guard let url = components.url else { mailError = true; return }
    openURL(url) { accepted in if !accepted { mailError = true } }
  }

  private var kindName: String { L.t(secretKind == .phrase ? "back_up.secret.secret_phrase_title" : "back_up.secret.private_key_title") }

  private var warning: some View {
    VStack {
      ScrollView {
        VStack(spacing: 44) {
          VStack(spacing: 20) {
            Image(systemName: "eye.slash.fill").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.orange50)
            RText(L.t("back_up.warning.title", ["typeName": kindName]), .title20, align: .center)
          }
          VStack(spacing: 36) {
            warningRow("exclamationmark.triangle.fill", color: .orange50, text: L.t("back_up.warning.never_share", ["typeName": kindName]))
            warningRow("person.fill", color: .red50, text: L.t("back_up.warning.access", ["typeName": kindName]))
            warningRow("eye.slash.fill", color: .pink50, text: L.t("back_up.warning.hide", ["typeName": kindName]))
            warningRow("questionmark.bubble.fill", color: .blue50, text: L.t("back_up.warning.support", ["typeName": kindName]))
          }
        }.padding(.horizontal, 24).padding(.top, 104)
      }
      TintButton(title: L.t("back_up.warning.button", ["typeName": kindName]), accent: .red50, height: 52) { Task { await reveal() } }
        .padding(.horizontal, 24).padding(.bottom, 20)
    }
    .background(RColor.surfacePrimary)
    .alert(L.t("back_up.secret.for_your_eyes_only"), isPresented: $authenticationError) {
      Button(L.t("button.ok"), role: .cancel) { }
    } message: {
      Text(L.t("back_up.secret.you_need_to_authenticate", ["typeName": kindName]))
    }
  }

  private func warningRow(_ icon: String, color: Color, text: String) -> some View {
    HStack(alignment: .top, spacing: 13) {
      Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(color).frame(width: 50)
      RText(text, .sub15Semibold, color: RColor.labelSecondary).frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @MainActor private func reveal() async {
    guard let account = backupAccount, !account.isReadOnly else { return }
    do {
      let service = app.walletService
      defer {
        let selected = app.account
        service.selectSecret(for: selected?.isReadOnly == false ? selected?.id : nil,
                             index: selected?.derivationIndex ?? 0, address: selected?.address)
      }
      service.selectSecret(for: account.id, index: account.derivationIndex ?? 0, address: account.address)
      guard try service.ethereumAddress().lowercased() == account.address.lowercased() else {
        authenticationError = true
        return
      }
      if secretKind == .phrase {
        let phrase = try await service.authenticatedMnemonic()
        guard !phrase.isEmpty else { authenticationError = true; return }
        secret = phrase
      } else {
        secret = try await service.signingKey().data.hexString
      }
      path.append(.secret)
    } catch { authenticationError = true }
  }

  private var secretView: some View {
    ScrollView {
      if let secret {
        VStack(spacing: 20) {
          Image(systemName: secretKind == .phrase ? "eye.slash.fill" : "key.fill")
            .font(.system(size: 34, weight: .bold)).foregroundStyle(Color.orange50)
          RText(L.t("back_up.manual.with_your_label", ["typeName": kindName]), .title20, align: .center)
          RText(L.t(secretKind == .phrase ? "back_up.manual.seed.description" : "back_up.manual.pkey.description"), .sub15Semibold, color: RColor.labelTertiary, align: .center)
            .padding(.top, 16)
          Button { UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]) } label: {
            RText("􀐅 " + L.t("back_up.secret.copy_to_clipboard"), .deprecated16, weight: .bold, color: RColor.Legacy.appleBlue)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.vertical, 16)
          Group {
            if secretKind == .phrase {
              let words = secret.split(separator: " ").map(String.init)
              HStack(alignment: .top, spacing: 20) {
                wordColumn(words, start: 0, end: words.count / 2)
                Rectangle().fill(RColor.separatorSecondary).frame(width: 1)
                wordColumn(words, start: words.count / 2, end: words.count)
              }
            } else {
              Text(secret).font(.custom(RainbowWeight.semibold.rawValue, size: 16)).textSelection(.enabled).multilineTextAlignment(.center)
            }
          }
          .frame(maxWidth: .infinity).frame(height: secretKind == .phrase ? 240 : 120)
          .padding(.horizontal, 24)
          .background(RoundedRectangle(cornerRadius: 25).fill(RColor.surfaceSecondaryElevated))
          if isBackingUp {
            TintButton(title: L.t(secretKind == .phrase ? "back_up.manual.seed.confirm_save" : "back_up.manual.pkey.confirm_save"), accent: RColor.Legacy.appleBlue, height: 52) {
              guard let account = backupAccount else { return }
              UserDefaults.standard.set(true, forKey: "manualBackup.\((account.groupID ?? account.id).uuidString)")
              BackupsStore.backupProvider = .manual
              backupRevision += 1
              self.secret = nil
              isBackingUp = false
              if let index = path.lastIndex(of: .walletBackup) {
                path.removeSubrange((index + 1)..<path.endIndex)
              } else {
                dismiss()
              }
            }
          }
        }.padding(.horizontal, 24).padding(.top, 62)
      }
    }.background(RColor.surfacePrimary)
      .onDisappear { secret = nil }
  }

  private func wordColumn(_ words: [String], start: Int, end: Int) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      ForEach(start..<end, id: \.self) { index in
        HStack(spacing: 6) {
          RText(String(format: "%02d", index + 1), RainbowType(size: 12, lineHeight: 16, tracking: 0.5, weight: .medium), color: RColor.labelTertiary)
          RText(words[index], .sub15, color: RColor.label)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0, content: content)
      .background(RoundedRectangle(cornerRadius: 18).fill(RColor.surfaceSecondaryElevated).rainbowShadow(RShadow.s12))
  }

  private var separator: some View { RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale) }

  private func row(_ title: String, image: String? = nil, emoji: String? = nil, selection: String? = nil, warning: Bool = false, arrow: Bool = false, chevron: Bool = false, height: CGFloat, action: (() -> Void)?) -> some View {
    Group {
      if let action {
        Button(action: action) { rowContents(title, image: image, emoji: emoji, selection: selection, warning: warning, arrow: arrow, chevron: chevron, height: height) }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
      } else {
        rowContents(title, image: image, emoji: emoji, selection: selection, warning: warning, arrow: arrow, chevron: chevron, height: height)
      }
    }
  }

  private func rowContents(_ title: String, image: String? = nil, emoji: String? = nil, selection: String? = nil, warning: Bool = false, arrow: Bool = false, chevron: Bool = false, height: CGFloat) -> some View {
    HStack(spacing: 0) {
      if let image {
        Image(image).resizable().frame(width: 60, height: 60).offset(x: -12, y: 8).frame(width: 46, alignment: .leading)
      } else if let emoji {
        Text(emoji).font(.system(size: 18)).padding(.leading, 7).frame(width: 46, alignment: .leading)
      }
      RText(title, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
      Spacer(minLength: 8)
      if let selection { RText(selection, itemType, color: RColor.secondary60) }
      if warning {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.red50)
          .frame(width: 44, height: 44).accessibilityLabel(L.t("wallet.back_ups.not_backed_up"))
      }
      if arrow { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.secondary60).padding(.leading, 9) }
      if chevron { Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.secondary60).padding(.leading, 9) }
    }.padding(.horizontal, 16).frame(height: height).contentShape(Rectangle())
  }

  private func open(_ value: String) { if let url = URL(string: value) { openURL(url) } }
}
