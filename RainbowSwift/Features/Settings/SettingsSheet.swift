// Port of src/screens/SettingsSheet/SettingsSheet.tsx
// SettingsSection.tsx:151-235,277-285; MenuItem.tsx:23-34,190-247.
// NotificationsSection.tsx:60-158,302-405; WalletNotificationsSettings.tsx:28-77,223-249.
// MenuContainer.tsx:16-37; Separator.tsx:16-29; navigation/config.tsx:756-796.
// SheetHandle.tsx:9-24; SheetHandleFixedToTop.tsx:9-17; ModalHeaderButton.js:22-40.
// Main menu: 60pt icon rows, 52pt support rows, 2pt separators, 19pt inset, 36pt spacing.
// Notification preferences are local; RN's FCM publishing is unavailable in this build.
// Wallet and backup settings retain their existing layout.
//     └── AppVersionStamp (14/19 bold)
// CurrencySection: MenuItem height 52, flags and selected checkmark.
// SecretWarning: inset 24, top 104, heading gap 20, warning rows gap 36;
// SecretDisplayCard: radius 25, horizontal 24, height 240 (phrase) / 120 (key).
// Theme: System / Light / Dark context menu; Language: 52pt rows and selected check.
// Backup status: 72pt header icon, title and description; wallet rows show warning.
// AppVersionStamp: 15 presses, reset after 3 seconds without a press.
import SwiftUI
import UIKit
import UserNotifications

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
  @AppStorage("experimental.languageSettings") private var languageSettings = true
  @AppStorage("doNotTrack") private var doNotTrack = false
  @AppStorage("RPC_FORK") private var rpcFork = false
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @AppStorage("theme") private var theme = "system"
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @State private var notificationAuthorization: UNAuthorizationStatus = .notDetermined
  @State private var notificationRevision = 0
  @AppStorage("notificationGroup.owner") private var ownerNotifications = true
  @AppStorage("notificationGroup.watcher") private var watcherNotifications = false
  @AppStorage("experimental.Notifications") private var notificationsEnabled = true
  @AppStorage("dev_section_enabled") private var developerEnabled = SettingsSheet.developerDefault

  private enum Page: Hashable { case backup, walletBackup, manualBackup, currency, language, warning, secret, privacy, appIcon, developer, network, support, supportCategories, notifications, notificationWallet(Account) }
  private enum SecretKind { case phrase, key }
  private let itemType = RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold)
  private static var developerDefault: Bool {
    #if DEBUG
    return !AppEnvironment.isTest
    #else
    return false
    #endif
  }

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
        .toolbar(path.isEmpty && backupGroupID == nil ? .hidden : .visible, for: .navigationBar)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button(L.t("settings.done")) { dismiss() }.fontWeight(.semibold).buttonStyle(.plain)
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
          case .notifications: notifications.navigationTitle(L.t("settings.notifications"))
          case .notificationWallet(let account): walletNotifications(account).navigationTitle(account.displayName)
          case .supportCategories: supportCategories.navigationTitle(L.t("settings.support.entry.contact_support"))
          }
        }
    }
    .tint(RColor.Legacy.appleBlue)
    .presentationDragIndicator(path.isEmpty && backupGroupID == nil ? .hidden : .visible)
    .sheet(isPresented: $diagnosticsPresented) { WalletDiagnosticsSheet() }
    .onAppear {
      guard let backupGroupID, let account = app.wallets.first(where: { $0.id == backupGroupID }) else { return }
      backupAccount = account
      hasPhrase = account.groupID != nil
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await refreshNotificationAuthorization() } }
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
    VStack(spacing: 0) {
      settingsHeader
      ScrollView {
        VStack(spacing: 0) {
      VStack(spacing: 36) {
        group {
          row(L.t("settings.backup"), image: "WalletsAndBackup", warning: hasUnbackedWallets, arrow: true, height: 60) { path.append(.backup) }
          if notificationsEnabled {
            separator
            row(L.t("settings.notifications"), image: colorScheme == .dark ? "settingsNotificationsDark" : "settingsNotifications", arrow: true, height: 60) { path.append(.notifications) }
          }
          separator
          row(L.t("settings.currency.title"), image: colorScheme == .dark ? "settingsCurrencyDark" : "settingsCurrency", selection: currencyCode, arrow: true, height: 60) { path.append(.currency) }
          separator
          Menu {
            Picker(L.t("settings.theme"), selection: $theme) {
              Label(L.t("settings.theme_section.system"), systemImage: "gear").tag("system")
              Label(L.t("settings.theme_section.light"), systemImage: "sun.max").tag("light")
              Label(L.t("settings.theme_section.dark"), systemImage: "moon").tag("dark")
            }
          } label: {
            rowContents(L.t("settings.theme"), image: colorScheme == .dark ? "settingsDarkModeDark" : "settingsDarkMode", selection: L.t("settings.theme_section.\(theme)"), chevron: true, height: 60)
          }
          if app.account?.isReadOnly == false {
            separator
            row(L.t("settings.privacy"), image: colorScheme == .dark ? "settingsPrivacyDark" : "settingsPrivacy", arrow: true, height: 60) { path.append(.privacy) }
          }
          if languageSettings {
            separator
            row(L.t("settings.language"), image: colorScheme == .dark ? "settingsLanguageDark" : "settingsLanguage", selection: L.languages.first(where: { $0.code == L.shared.language })?.label ?? "", arrow: true, height: 60) { path.append(.language) }
          }
          separator
          row(L.t("settings.app_icon"), image: colorScheme == .dark ? "settingsAppIconDark" : "settingsAppIcon", arrow: true, height: 60) { path.append(.appIcon) }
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
          if developerEnabled {
            separator
            row(L.t("settings.developer"), emoji: "🚧", height: 52) { path.append(.developer) }
          }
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
        RText("\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · internal", .deprecated14, weight: .bold, resolvedColor: { [self] mode, contextAccent in RForeground.secondary60.resolve(mode: mode, accent: contextAccent).opacity(0.5) })
          .padding(.horizontal, 40).contentShape(Rectangle())
      }.buttonStyle(.plain).padding(.top, 32).padding(.bottom, 14)
        }
      }
    }
    .accessibilityIdentifier("settings-menu-container")
    .rainbowBackground(.surfaceSecondary)
  }

  private var settingsHeader: some View {
    ZStack(alignment: .top) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5).padding(.top, 6)
      ZStack {
        RText(L.t("settings.label"), itemType, weight: .heavy, color: RColor.Legacy.dark)
        HStack {
          Spacer()
          Button { dismiss() } label: {
            RText(L.t("settings.done"), itemType, weight: .semibold, color: RColor.Legacy.appleBlue)
              .frame(minWidth: 44, minHeight: 44)
          }.buttonStyle(.plain)
        }.padding(.trailing, 20)
      }.frame(height: 60)
    }.frame(height: 60).background(RColor.surfaceSecondary)
  }

  private let notificationTopics: [(key: String, symbol: String, color: Color)] = [
    ("sent", "arrow.up.right", RColor.Legacy.appleBlue),
    ("received", "arrow.down.left", .green),
    ("purchased", "bag.fill", .pink),
    ("sold", "tag.fill", .orange),
    ("minted", "sparkles", .yellow),
    ("swapped", "arrow.left.arrow.right", .purple),
    ("approvals", "checkmark.seal.fill", .green),
    ("other", "ellipsis.circle.fill", RColor.secondary60)
  ]

  private func notificationKey(_ account: Account, _ setting: String) -> String {
    "notifications.\(account.address.lowercased()).\(setting)"
  }

  private func notificationValue(_ account: Account, _ setting: String) -> Bool {
    _ = notificationRevision
    return UserDefaults.standard.object(forKey: notificationKey(account, setting)) as? Bool ?? !account.isReadOnly
  }

  private func setNotificationValue(_ account: Account, _ setting: String, _ value: Bool) {
    UserDefaults.standard.set(value, forKey: notificationKey(account, setting))
    notificationRevision += 1
  }

  private func setWalletNotifications(_ account: Account, enabled: Bool) {
    setNotificationValue(account, "enabled", enabled)
    for topic in notificationTopics { setNotificationValue(account, topic.key, enabled) }
  }

  @MainActor private func refreshNotificationAuthorization() async {
    notificationAuthorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  private var notifications: some View {
    ScrollView {
      VStack(spacing: 36) {
        if notificationAuthorization == .notDetermined || notificationAuthorization == .denied {
          VStack(alignment: .leading, spacing: 17) {
            group {
              Button {
                if notificationAuthorization == .notDetermined {
                  Task {
                    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                    await refreshNotificationAuthorization()
                    if !granted, let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                  }
                } else if let url = URL(string: UIApplication.openSettingsURLString) {
                  openURL(url)
                }
              } label: {
                HStack(spacing: 12) {
                  Image(systemName: notificationAuthorization == .notDetermined ? "bell.badge.fill" : "gear")
                    .frame(width: 28)
                  RText(L.t(notificationAuthorization == .notDetermined ? "settings.notifications_section.first_time_allow_notifications" : "settings.notifications_section.open_system_settings"), itemType, weight: .bold, token: .action)
                  Spacer()
                }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            RText(L.t(notificationAuthorization == .notDetermined ? "settings.notifications_section.no_first_time_permissions" : "settings.notifications_section.no_permissions"), .deprecated14, token: .secondary60)
              .padding(.horizontal, 16)
          }
        }
        notificationGroup(readOnly: false)
        notificationGroup(readOnly: true)
      }.padding(.horizontal, 19).padding(.top, 12)
    }
    .background(RColor.surfacePrimary)
    .task { await refreshNotificationAuthorization() }
  }

  private func notificationGroup(readOnly: Bool) -> some View {
    let wallets = app.wallets.filter { $0.isReadOnly == readOnly }
    let enabled = readOnly ? watcherNotifications : ownerNotifications
    return VStack(alignment: .leading, spacing: 17) {
      group {
        HStack {
          RText(L.t(readOnly ? "settings.notifications_section.watched_wallets" : "settings.notifications_section.my_wallets"), itemType, weight: .bold)
          Spacer()
          Toggle("", isOn: Binding(get: { enabled }, set: { value in
            if readOnly { watcherNotifications = value } else { ownerNotifications = value }
            for wallet in wallets { setWalletNotifications(wallet, enabled: value) }
          }))
          .labelsHidden().disabled(wallets.isEmpty)
        }.padding(.horizontal, 16).frame(height: 52)
        ForEach(wallets) { wallet in
          separator
          Button { path.append(.notificationWallet(wallet)) } label: {
            HStack(spacing: 0) {
              Text(wallet.emoji).font(.system(size: 18)).frame(width: 46)
                .opacity(enabled && notificationValue(wallet, "enabled") ? 1 : 0.25)
              VStack(alignment: .leading, spacing: 2) {
                RText(wallet.displayName, itemType, numberOfLines: 1)
                RText(notificationSummary(wallet, groupEnabled: enabled), .deprecated14, token: .secondary60, numberOfLines: 1)
              }
              Spacer(minLength: 8)
              Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.secondary60)
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }
      if wallets.isEmpty {
        RText(L.t(readOnly ? "settings.notifications_section.no_watched_wallets" : "settings.notifications_section.no_owned_wallets"), .deprecated14, token: .secondary60)
          .padding(.horizontal, 16)
      }
    }
  }

  private func notificationSummary(_ account: Account, groupEnabled: Bool) -> String {
    let enabled = notificationTopics.filter { notificationValue(account, $0.key) }
    guard groupEnabled, notificationValue(account, "enabled"), !enabled.isEmpty else {
      return L.t("settings.notifications_section.off")
    }
    if enabled.count == notificationTopics.count { return L.t("settings.notifications_section.all") }
    let limit = UIScreen.main.bounds.width > 400 ? 3 : 2
    let names = enabled.prefix(limit).map { L.t("settings.notifications_section.\($0.key)") }.joined(separator: ", ")
    return enabled.count > limit ? names + " " + L.t("settings.notifications_section.plus_n_more", ["n": String(enabled.count - limit)]) : names
  }

  private func walletNotifications(_ account: Account) -> some View {
    let enabled = notificationValue(account, "enabled")
    return ScrollView {
      VStack(spacing: 36) {
        group {
          HStack {
            RText(L.t("settings.notifications_section.allow_notifications"), itemType, weight: .bold)
            Spacer()
            Toggle("", isOn: Binding(get: { enabled }, set: { value in
              setWalletNotifications(account, enabled: value)
              let anyEnabled = app.wallets.filter { $0.isReadOnly == account.isReadOnly }.contains { notificationValue($0, "enabled") }
              if account.isReadOnly { watcherNotifications = anyEnabled } else { ownerNotifications = anyEnabled }
            })).labelsHidden()
          }.padding(.horizontal, 16).frame(height: 52)
        }
        if enabled {
          group {
            ForEach(Array(notificationTopics.enumerated()), id: \.element.key) { index, topic in
              if index > 0 { separator }
              HStack(spacing: 0) {
                Image(systemName: topic.symbol).font(.system(size: 18, weight: .semibold))
                  .foregroundStyle(topic.color).frame(width: 34)
                RText(L.t("settings.notifications_section.\(topic.key)"), itemType)
                Spacer()
                Toggle("", isOn: Binding(get: { notificationValue(account, topic.key) }, set: { setNotificationValue(account, topic.key, $0) })).labelsHidden()
              }.padding(.horizontal, 16).frame(height: 52)
            }
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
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
                    .caption14, token: .secondary60, align: .center)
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
              RText(currency.label, itemType, token: .primary, numberOfLines: 1)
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
              RText(item.label, itemType, token: .primary, numberOfLines: 1)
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
            RText(L.t("settings.privacy_section.analytics_toggle"), itemType, token: .primary)
          }.tint(.green).padding(.horizontal, 16).frame(height: 52)
        }
        RText(L.t("settings.privacy_section.analytics_toggle_description"), .caption13, token: .labelSecondary)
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
              RText(icon == "og" ? "OG" : "Pixel", itemType, token: .primary)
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
            RText("Mainnet fork via anvil", itemType, token: .primary)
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
        RText(L.t("developer_settings.headers.feature_flags"), .sub15Semibold, token: .labelSecondary).padding(.horizontal, 16)
        group {
        ForEach(Array(ExperimentalFlags.Flag.allCases.filter(\.visible).sorted { $0.rawValue < $1.rawValue }.enumerated()), id: \.element) { index, flag in
          if index > 0 { separator }
          Button {
            ExperimentalFlags.set(flag, to: !ExperimentalFlags.isOn(flag))
            experimentalRevision += 1
            if flag.needsRestart { restartNotice = true }
          } label: {
            HStack {
              RText(flag.rawValue, itemType, token: .primary)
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
              RText(fork ? TransferNetwork.localFork.name : TransferNetwork.sepolia.name, itemType, token: .primary)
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
            RText(L.t("settings.support.entry.contact_support_description"), .sub15, token: .labelTertiary, align: .center)
            RText(L.t("settings.support.entry.get_started") + "  →", .body17Semibold, token: .blue)
              .padding(.vertical, 12).padding(.horizontal, 16)
              .background(RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
          }.frame(maxWidth: .infinity).padding(20)
            .rainbowBackground(.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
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
        RText(L.t("settings.support.entry.category_picker_description"), .sub15Semibold, token: .labelSecondary)
          .padding(.horizontal, 16)
        group {
          ForEach(Array(categories.enumerated()), id: \.offset) { index, category in
            if index > 0 { separator }
            Button { sendMail(category: category.3) } label: {
              HStack(spacing: 0) {
                Text(category.0).font(.system(size: 18)).frame(width: 46, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                  RText(category.1, itemType, token: .primary, numberOfLines: 1)
                  RText(category.2, .caption13, token: .labelSecondary, numberOfLines: 1)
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
      TintButton(title: L.t("back_up.warning.button", ["typeName": kindName]), accent: .red50, height: 52, style: .solid) { Task { await reveal() } }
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
      RText(text, .sub15Semibold, token: .labelSecondary).frame(maxWidth: .infinity, alignment: .leading)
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
          RText(L.t(secretKind == .phrase ? "back_up.manual.seed.description" : "back_up.manual.pkey.description"), .sub15Semibold, token: .labelTertiary, align: .center)
            .padding(.top, 16)
          Button { UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]) } label: {
            RText("􀐅 " + L.t("back_up.secret.copy_to_clipboard"), .deprecated16, weight: .bold, token: .action)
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
          .rainbowBackgroundMode(.card)
          if isBackingUp {
            // SecretDisplaySection.tsx:227 passes the CSS keyword color="blue" to SheetActionButton as its backgroundColor: RN renders it as #0000FF (Display P3).
            TintButton(title: L.t(secretKind == .phrase ? "back_up.manual.seed.confirm_save" : "back_up.manual.pkey.confirm_save"), accent: Color(hex: 0x0000FF), height: 52, style: .solid) {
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
          RText(String(format: "%02d", index + 1), RainbowType(size: 12, lineHeight: 16, tracking: 0.5, weight: .medium), token: .labelTertiary)
          RText(words[index], .sub15, token: .label)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0, content: content)
      .background(RoundedRectangle(cornerRadius: 18).fill(RColor.surfaceSecondaryElevated).rainbowShadow(RShadow.s12))
      .rainbowBackgroundMode(.card)
  }

  private var separator: some View { Rectangle().rainbowForeground(.divider60).frame(height: 2) }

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
        Image(image).resizable().frame(width: 60, height: 60).offset(x: -12, y: 4).frame(width: 46, alignment: .leading)
      } else if let emoji {
        Text(emoji).font(.system(size: emoji == "𝕏" ? 22 : 18)).padding(.leading, 7).frame(width: 46, alignment: .leading)
      }
      RText(title, itemType, token: .primary, numberOfLines: 1)
      Spacer(minLength: 8)
      if let selection { RText(selection, itemType, token: .secondary60) }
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
