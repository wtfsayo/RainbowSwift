// Port of src/screens/SettingsSheet/SettingsSheet.tsx
// SettingsSection.tsx:151-235,277-285; MenuItem.tsx:23-34,190-247.
// NotificationsSection.tsx:60-158,302-405; WalletNotificationsSettings.tsx:28-77,223-249.
// MenuContainer.tsx:16-37; Separator.tsx:16-29; navigation/config.tsx:756-796.
// SheetHandle.tsx:9-24; SheetHandleFixedToTop.tsx:9-17; ModalHeaderButton.js:22-40.
import SwiftUI
import UIKit
import UserNotifications
import LocalAuthentication
import StoreKit
import Network

import UniformTypeIdentifiers

extension Preference where Value == Bool {
  static var doNotTrack: Self { Self(key: "doNotTrack", defaultValue: false) }
}

enum SettingsRoute {
  case root
  case appIcon, backupSection, currency, language, notifications, privacy, support, supportCategories
  case backup(Account, addToCurrentBackup: Bool)
  case walletBackup(Account)
  case walletNotifications(Account)
  case secretWarning(Account)
}

@MainActor @Observable private final class SettingsIconState {
  var error = false
  var selected = UIApplication.shared.alternateIconName
}

@Observable private final class SettingsDeveloperState {
  var diagnosticsPresented = false
  var versionTapCount = 0
  var versionLastTap: Date?
  var experimentalRevision = 0
  var restartNotice = false
}

@MainActor @Observable private final class SettingsPrivacyState {
  var showingProfile = false
  var nftStore = NFTStore()
  var updatingShowcase = false
  var showcaseError: String?
}

@Observable private final class SettingsNotificationState {
  var authorization: UNAuthorizationStatus = .notDetermined
  var revision = 0
  var pending: [String: Bool] = [:]
  var pendingGroup: (readOnly: Bool, enabled: Bool)?
  var loadingKey: String?
  var updating = false
  var error: String?
  var networkMonitor: NWPathMonitor?
  var online = false
}

@Observable private final class SettingsCloudBackupState {
  var cloudUnavailable = false
  var showingCloudBackup = false
  var selectedCloudBackup: CloudBackupFile?
  var restoringCloudBackup = false
  var cloudCreating = false
  var showingCloudManagement = false
  var confirmingCloudDeletion = false
  var cloudDeletionComplete = false
  var showingBackupLearn = false
  var cloudListError: String?
  var cloudBackupAccount: Account?
  var cloudBackupAddToCurrent = false
  var cloudBackupError: String?
  var pendingCloudBackup: (account: Account, addToCurrentBackup: Bool)?
}

@Observable private final class SettingsWalletCreationState {
  var showingNewWalletGroup = false
  var newWalletGroupID: UUID?
  var newWalletEmoji: String?
  var newWalletColor: Int?
  var showingNewWalletBackup = false
  var pendingNewWalletManualBackup: Account?
  var walletCreationError: String?
}

struct SettingsSheet: View {
  private let backupGroupID: UUID?

  init(backupGroupID: UUID? = nil) {
    self.backupGroupID = backupGroupID
  }
  init(openAppIcons: Bool) {
    backupGroupID = nil
    _navigation = State(initialValue: NavigationState(path: openAppIcons ? [.appIcon] : []))
  }

  init(route: SettingsRoute) {
    backupGroupID = nil
    let initialSecretState = SecretState()
    let initialCloudState = SettingsCloudBackupState()
    switch route {
    case .root:
      break
    case .appIcon: _navigation = State(initialValue: NavigationState(path: [.appIcon]))
    case .backupSection: _navigation = State(initialValue: NavigationState(path: [.backup]))
    case .currency: _navigation = State(initialValue: NavigationState(path: [.currency]))
    case .language: _navigation = State(initialValue: NavigationState(path: [.language]))
    case .notifications: _navigation = State(initialValue: NavigationState(path: [.notifications]))
    case .privacy: _navigation = State(initialValue: NavigationState(path: [.privacy]))
    case .support: _navigation = State(initialValue: NavigationState(path: [.support]))
    case .supportCategories: _navigation = State(initialValue: NavigationState(path: [.supportCategories]))
    case .backup(let account, let addToCurrentBackup):
      _navigation = State(initialValue: NavigationState(path: [.backup]))
      initialCloudState.pendingCloudBackup = (account, addToCurrentBackup)
    case .walletBackup(let account):
      initialSecretState.backupAccount = account
      initialSecretState.hasPhrase = account.groupID != nil
      _navigation = State(initialValue: NavigationState(path: [.walletBackup]))
    case .walletNotifications(let account):
      _navigation = State(initialValue: NavigationState(path: [.notificationWallet(account)]))
    case .secretWarning(let account):
      initialSecretState.backupAccount = account
      initialSecretState.hasPhrase = account.groupID != nil
      initialSecretState.secretKind = account.groupID == nil ? .key : .phrase
      initialSecretState.isBackingUp = true
      _navigation = State(initialValue: NavigationState(path: [.warning]))
    }
    _secretState = State(initialValue: initialSecretState)
    _cloudState = State(initialValue: initialCloudState)
  }
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.dismiss) private var dismiss
  @Environment(\.requestReview) private var requestReview
  @Environment(\.openURL) private var openURL
  @State private var navigation = NavigationState()
  @State private var secretState = SecretState()
  @State private var iconState = SettingsIconState()
  @State private var developerState = SettingsDeveloperState()
  @State private var privacyState = SettingsPrivacyState()
  @State private var mailError = false
  @State private var cloudState = SettingsCloudBackupState()
  @State private var cloudBackupsState = CloudBackupsState.shared
  private var cloudFiles: [CloudBackupFile] { cloudBackupsState.files }
  private var cloudLoading: Bool { cloudBackupsState.isLoading }
  @State private var creationState = SettingsWalletCreationState()
  @State private var delegationNetworks = Dictionary(uniqueKeysWithValues: BackendNetworksStore.currentNetworks.map { ($0.id, $0) })
  @AppStorage(.experimental(.delegation)) private var delegationExperimental: Bool
  @AppStorage(.experimental(.languageSettings)) private var languageSettings: Bool
  @AppStorage(.doNotTrack) private var doNotTrack: Bool
  @AppStorage(.connectedToAnvil) private var connectedToAnvil: Bool
  @AppStorage(.nativeCurrency) private var currencyCode: String
  @AppStorage(.theme) private var theme: String
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @State private var notificationState = SettingsNotificationState()
  @AppStorage(.ownerNotifications) private var ownerNotifications: Bool
  @AppStorage(.watcherNotifications) private var watcherNotifications: Bool
  @AppStorage(.experimental(.notifications)) private var notificationsEnabled: Bool
  @AppStorage(.experimental(.profiles)) private var profilesEnabled: Bool

  @Observable fileprivate final class SecretState {
    var secret: String?
    var secretKind: SecretKind = .phrase
    var authenticationError = false
    var backupAccount: Account?
    var backupWalletTitle: String?
    var secretAccount: Account?
    var hasPhrase = false
    var isBackingUp = false
    var backupRevision = 0
  }
  private enum Page: Hashable { case backup, walletBackup, manualBackup, currency, language, warning, secret, privacy, appIcon, developer, support, supportCategories, notifications, notificationWallet(Account), walletDelegations(Account), cloudBackups }
  private struct NavigationState { var path: [Page] = [] }
  fileprivate enum SecretKind { case phrase, key }
  private let itemType = RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold)

  var body: some View {
    NavigationStack(path: $navigation.path) {
      Group {
        if backupGroupID != nil {
          walletBackup
        } else {
          menu
        }
      }
        .navigationTitle(backupGroupID == nil ? L.t("settings.label") : (secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(navigation.path.isEmpty && backupGroupID == nil ? .hidden : .visible, for: .navigationBar)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button(L.t("settings.done")) { dismissSettings() }.fontWeight(.semibold).buttonStyle(.plain)
          }
        }
        .navigationDestination(for: Page.self) { page in
          Group {
          switch page {
          case .backup: backup.navigationTitle(L.t("settings.backup"))
          case .walletBackup: walletBackup.navigationTitle(secretState.backupWalletTitle ?? secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .manualBackup:
            BackupPrompt(variant: .manual, onDone: { navigation.path.removeLast() }, onBackup: {
              secretState.secretKind = .phrase
              secretState.isBackingUp = true
              navigation.path.append(.warning)
            })
              .navigationTitle(secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .cloudBackups: cloudBackups.navigationTitle(L.t("back_up.cloud.manage_platform_backups", ["cloudPlatformName": "iCloud"]))
          case .currency: currency.navigationTitle(L.t("settings.currency.title"))
          case .language: language.navigationTitle(L.t("settings.language"))
          case .warning: warning.navigationTitle(secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .secret: secretView.navigationTitle(secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title"))
          case .privacy: privacy.navigationTitle(L.t("settings.privacy"))
          case .appIcon: appIcons.navigationTitle(L.t("settings.app_icon"))
          case .developer: developer.navigationTitle(L.t("settings.developer"))
          case .support: support.navigationTitle(L.t("settings.support.title"))
          case .notifications: notifications.navigationTitle(L.t("settings.notifications"))
          case .notificationWallet(let account): walletNotifications(account).navigationTitle(account.displayName)
          case .walletDelegations(let account):
            ViewWalletDelegations(account: account, networks: delegationNetworks,
              revokeService: DelegationExecutionRevokeService(service: DelegationExecutionService(remoteConfig: remoteConfig), wallet: app.walletService.accountWallet(for: account)),
              gas: DelegationMeteorologyGasSource(), refreshChainData: { address, chainId in
                let status = try await DelegationStatusClient().network(address: address, chainId: chainId)
                let delegation = status.map { WalletDelegation(chainId: chainId, status: $0) }
                let encoded = try JSONEncoder().encode(delegation)
                let data = try JSONSerialization.jsonObject(with: encoded, options: .fragmentsAllowed)
                let willDelegate = DelegationExecutionService.isEnabled(address: address)
                  && DelegationExecutionService.authority(status: status, chainId: chainId, onchain: nil)?.code == 2
                let output = try JSONSerialization.data(withJSONObject: ["willDelegate": willDelegate, "delegation": data],
                                                        options: [.prettyPrinted, .sortedKeys])
                return String(decoding: output, as: UTF8.self)
              })
              .navigationTitle(account.displayName)
              .task {
                if let loaded = try? await BackendNetworksClient().fetchNetworks() {
                  delegationNetworks = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
                }
              }
          case .supportCategories: supportCategories.navigationTitle(L.t("settings.support.entry.contact_support"))
          }
          }
          .toolbar(.hidden, for: .navigationBar)
          .safeAreaInset(edge: .top, spacing: 0) { backupHeader(page) }
          .navigationBarBackButtonHidden()
          .background(SettingsInteractivePopGesture())
        }
    }
    .panModalSheet(isPresented: $developerState.diagnosticsPresented, background: RColor.surfacePrimaryElevated,
                   handleStyle: .sheet, transitionDuration: 0.3, springDamping: 1) { WalletDiagnosticsSheet() }
    .panModalSheet(isPresented: $privacyState.showingProfile, backdropOpacity: 1,
                   handleStyle: .sheet, transitionDuration: 0.3, springDamping: 1) {
      if let name = app.account?.ens { ProfileSheet(addressOrName: name, isPreview: false) }
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { privacyState.showcaseError != nil }, set: { if !$0 { privacyState.showcaseError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { privacyState.showcaseError = nil }
    } message: { Text(privacyState.showcaseError ?? "") }
    .onAppear {
      let monitor = NWPathMonitor()
      notificationState.networkMonitor = monitor
      monitor.pathUpdateHandler = { path in
        Task { @MainActor in notificationState.online = path.status == .satisfied }
      }
      monitor.start(queue: DispatchQueue(label: "notifications.network"))
    }
    .onDisappear {
      notificationState.networkMonitor?.cancel()
      notificationState.networkMonitor = nil
    }
    .alert(L.t("settings.notifications_section.error_alert_title"), isPresented: Binding(get: { notificationState.error != nil }, set: { if !$0 { notificationState.error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { notificationState.error = nil }
    } message: { Text(notificationState.error ?? "") }
    // Routes.ios.tsx:186,229; config.tsx:139-157,409-420 use the native scroll interaction default.
    .panModalSheet(isPresented: $cloudState.showingCloudBackup, onDismiss: {
      cloudState.cloudBackupAccount = nil
      cloudState.cloudBackupAddToCurrent = false
      refreshCloudBackups()
    }, background: RColor.surfaceSecondary, handleStyle: .sheet,
       avoidsKeyboard: true) {
      CloudBackupCreateSheet(account: cloudState.cloudBackupAccount, addToCurrentBackup: cloudState.cloudBackupAddToCurrent)
    }
    .panModalSheet(item: $cloudState.selectedCloudBackup, onDismiss: refreshCloudBackups,
                   background: RColor.surfaceSecondary, handleStyle: .sheet,
                   avoidsKeyboard: true) { file in
      NavigationStack {
        RestorePasswordStep(file: file, onRestoringChange: { cloudState.restoringCloudBackup = $0 }) {
          cloudState.selectedCloudBackup = nil
        }
      }
      .panModalDismissDisabled(cloudState.restoringCloudBackup)
    }
    // useManageCloudBackups.ts:84-99 leaves Delete non-destructive in the first iOS sheet.
    .confirmationDialog(L.t("settings.manage_backups", ["cloudPlatformOrEmail": "iCloud"]), isPresented: $cloudState.showingCloudManagement, titleVisibility: .visible) {
      Button(L.t("settings.delete_backups", ["cloudPlatform": "iCloud"])) { cloudState.confirmingCloudDeletion = true }
      Button(L.t("button.cancel"), role: .cancel) {}
    }
    .confirmationDialog("", isPresented: $cloudState.confirmingCloudDeletion, titleVisibility: .hidden) {
      Button(L.t("settings.confirm_delete_backups"), role: .destructive) { deleteCloudBackups() }
      Button(L.t("button.cancel"), role: .cancel) {}
    } message: {
      Text(L.t("settings.confirm_delete_backups_description", ["cloudPlatform": "iCloud"]))
    }
    .alert(L.t("back_up.backup_deleted_successfully"), isPresented: $cloudState.cloudDeletionComplete) {
      Button(L.t("button.ok"), role: .cancel) {}
    }
    .panModalSheet(isPresented: $cloudState.showingBackupLearn, backdropOpacity: 1,
                   handleStyle: .sheet,
                   transitionDuration: 0.3, springDamping: 1) {
      LearnWebViewScreen(url: URL(string: "https://learn.rainbow.me/the-importance-of-backups")!)
    }
    .panModalSheet(isPresented: $creationState.showingNewWalletBackup, onDismiss: {
      BackupsStore.recordPromptDismissal()
      if let account = creationState.pendingNewWalletManualBackup {
        creationState.pendingNewWalletManualBackup = nil
        secretState.backupAccount = account
        secretState.backupWalletTitle = nil
        secretState.secretAccount = nil
        secretState.hasPhrase = account.groupID != nil
        secretState.secretKind = account.groupID == nil ? .key : .phrase
        secretState.isBackingUp = true
        navigation.path.append(.warning)
      }
    }, longFormHeight: .fixed(424), background: RColor.surfaceSecondary, handleStyle: .sheet) {
      BackupPrompt(variant: BackupsStore.backupProvider == .cloud ? .cloud : .manual, onDone: {
        creationState.showingNewWalletBackup = false
      }, onBackup: {
        guard let account = app.account else { return }
        creationState.pendingNewWalletManualBackup = account
        creationState.showingNewWalletBackup = false
      })
    }
    .overlay {
      if creationState.showingNewWalletGroup {
        WalletProfileModal(address: "", initialName: "",
                           submitTitle: L.t("wallet.action.create_wallet_group"),
                           placeholder: L.t("wallet.action.create_wallet_group_placeholder", ["numWalletGroups": Set(app.wallets.compactMap(\.groupID)).count + 1]),
                           showsAvatar: false, onAvatarChange: { _, _ in }) { name in
          creationState.showingNewWalletGroup = false
          Task {
            do {
              try await WalletCreation.group(app: app, name: name)
              creationState.showingNewWalletBackup = true
            } catch { creationState.walletCreationError = error.localizedDescription }
          }
        } onCancel: { creationState.showingNewWalletGroup = false }
      }
      if let groupID = creationState.newWalletGroupID {
        WalletProfileModal(address: "", initialName: "", submitTitle: L.t("wallet.new.create_wallet"),
                           onAvatarChange: { emoji, color in
          creationState.newWalletEmoji = emoji
          creationState.newWalletColor = color
        }) { name in
          creationState.newWalletGroupID = nil
          Task {
            do {
              try await WalletCreation.account(app: app, groupID: groupID, name: name, emoji: creationState.newWalletEmoji, color: creationState.newWalletColor)
              creationState.newWalletEmoji = nil
              creationState.newWalletColor = nil
            } catch { creationState.walletCreationError = error.localizedDescription }
          }
        } onCancel: {
          creationState.newWalletGroupID = nil
          creationState.newWalletEmoji = nil
          creationState.newWalletColor = nil
        }
      }
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { creationState.walletCreationError != nil }, set: { if !$0 { creationState.walletCreationError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { creationState.walletCreationError = nil }
    } message: { Text(creationState.walletCreationError ?? "") }
    .alert(L.t("back_up.cloud.failed_to_fetch_backups"), isPresented: Binding(get: { cloudState.cloudListError != nil }, set: { if !$0 { cloudState.cloudListError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { cloudState.cloudListError = nil }
    } message: { Text(cloudState.cloudListError ?? "") }
    .alert(L.t("back_up.cloud.backup_failed"), isPresented: Binding(get: { cloudState.cloudBackupError != nil }, set: { if !$0 { cloudState.cloudBackupError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: { Text(cloudState.cloudBackupError ?? "") }
    .alert(L.t("modal.back_up.alerts.cloud_not_enabled.label"), isPresented: $cloudState.cloudUnavailable) {
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.show_me")) { open("https://support.apple.com/en-us/HT204025") }
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.no_thanks"), role: .cancel) {}
    } message: {
      Text(L.t("modal.back_up.alerts.cloud_not_enabled.description"))
    }
    .onAppear {
      guard let backupGroupID, let account = app.wallets.first(where: { $0.id == backupGroupID }) else { return }
      secretState.backupAccount = account
      secretState.hasPhrase = account.groupID != nil
    }
    .onChange(of: app.dismissModalsToWallet) { _, _ in dismiss() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await refreshNotificationAuthorization() } }
      if phase != .active { secretState.secret = nil; if navigation.path.last == .secret { navigation.path.removeLast() } }
    }
    .alert("Unable to change app icon", isPresented: $iconState.error) { Button(L.t("button.ok"), role: .cancel) {} }
    .alert(L.t("error_boundary.restart_rainbow"), isPresented: $developerState.restartNotice) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: { Text("Close and reopen Rainbow for this change to take effect.") }
    .alert(L.t("send_feedback.email_error.title"), isPresented: $mailError) {
      Button(L.t("send_feedback.copy_email")) { UIPasteboard.general.string = "support@rainbow.me" }
      Button(L.t("button.cancel"), role: .cancel) {}
    }
  }

  private func pageTitle(_ page: Page) -> String {
    switch page {
    case .backup: L.t("settings.backup")
    case .cloudBackups: L.t("back_up.cloud.manage_platform_backups", ["cloudPlatformName": "iCloud"])
    case .walletBackup: secretState.backupWalletTitle ?? secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title")
    case .manualBackup: secretState.backupAccount?.displayName ?? L.t("wallet.wallet_title")
    case .warning, .secret: (secretState.secretAccount ?? secretState.backupAccount)?.displayName ?? L.t("wallet.wallet_title")
    case .currency: L.t("settings.currency.title")
    case .language: L.t("settings.language")
    case .privacy: L.t("settings.privacy")
    case .appIcon: L.t("settings.app_icon")
    case .developer: L.t("settings.developer")
    case .support: L.t("settings.support.title")
    case .supportCategories: L.t("settings.support.entry.contact_support")
    case .notifications: L.t("settings.notifications")
    case .notificationWallet(let account), .walletDelegations(let account): account.displayName
    }
  }

  private func backupHeader(_ page: Page) -> some View {
    ZStack {
      RText(pageTitle(page), itemType, weight: .heavy)
      HStack {
        Button { navigation.path.removeLast() } label: {
          Image(systemName: "chevron.left")
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(RColor.Legacy.appleBlue)
            .frame(width: 44, height: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Back"))
        Spacer()
        Button { dismissSettings() } label: {
          RText(L.t("settings.done"), itemType, weight: .bold, color: RColor.Legacy.appleBlue)
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
      }.padding(.horizontal, 19)
    }
    .frame(height: 60)
    .background(RColor.surfacePrimary)
  }

  private func dismissSettings() {
    if backupGroupID == nil && router.sheet == .settings(.root) {
      router.sheet = nil
    } else {
      dismiss()
    }
  }

  private var menu: some View {
    VStack(spacing: 0) {
      settingsHeader
      ScrollView {
        VStack(spacing: 0) {
      VStack(spacing: 36) {
        preferencesGroup
        moreGroup
      }
      .padding(.horizontal, 19)
      .padding(.top, 12)
      Button {
        let now = Date()
        if let start = developerState.versionLastTap, now.timeIntervalSince(start) <= 3 {
          developerState.versionTapCount += 1
        } else {
          developerState.versionTapCount = 1
        }
        developerState.versionLastTap = now
        if developerState.versionTapCount == 15 {
          developerState.versionTapCount = 0
          developerState.versionLastTap = nil
          developerState.diagnosticsPresented = true
        }
      } label: {
        RText("\(Self.appVersion) · \(Self.installType)", .deprecated14, weight: .bold, resolvedColor: { [self] mode, contextAccent in RForeground.secondary60.resolve(mode: mode, accent: contextAccent).opacity(0.5) })
          .padding(.horizontal, 40).contentShape(Rectangle())
      // AppVersionStamp.tsx:14-17 has 32pt top and no bottom padding on iOS.
      }.buttonStyle(.plain).padding(.top, 32)
        .accessibilityIdentifier("app-version-stamp")
        }
      }
    }
    .accessibilityIdentifier("settings-menu-container")
    .rainbowBackground(.surfaceSecondary)
  }

  // Device main-thread stacks overflowed while demangling the menu's nested generic view type
  // (crash in swift_getTypeByMangledName from SettingsSheet.menu); each group is type-erased.
  private var preferencesGroup: AnyView {
    AnyView(
        group {
          Button {
            navigation.path.append(.backup)
          } label: {
            rowContents(L.t("settings.backup"), image: "WalletsAndBackup", warning: hasUnbackedWallets, arrow: true, height: 60)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(Text(L.t("settings.backup") + (hasUnbackedWallets ? ", " + L.t("wallet.back_ups.not_backed_up") : "")))
          .accessibilityIdentifier("backup-section")
          if notificationsEnabled {
            separator
            row(L.t("settings.notifications"), image: colorScheme == .dark ? "settingsNotificationsDark" : "settingsNotifications", arrow: true, height: 60) { navigation.path.append(.notifications) }
          }
          separator
          row(L.t("settings.currency.title"), image: colorScheme == .dark ? "settingsCurrencyDark" : "settingsCurrency", selection: currencyCode, arrow: true, height: 60) { navigation.path.append(.currency) }
            .accessibilityIdentifier("currency-section")
          separator
          // SettingsSection.tsx:99-131 renders the selected theme in an untitled menu.
          Menu {
            Picker("", selection: $theme) {
              Label(L.t("settings.theme_section.system"), systemImage: "gear").tag("system")
              Label(L.t("settings.theme_section.light"), systemImage: "sun.max").tag("light")
              Label(L.t("settings.theme_section.dark"), systemImage: "moon").tag("dark")
            }
            .pickerStyle(.inline)
          } label: {
            rowContents(L.t("settings.theme"), image: colorScheme == .dark ? "settingsDarkModeDark" : "settingsDarkMode", selection: L.t("settings.theme_section.\(theme)"), chevron: true, height: 60)
          }
          .frame(height: 60)
          .accessibilityIdentifier("choose-theme-section-\(colorScheme == .dark ? "dark" : "light")")
          if app.account?.isReadOnly == false {
            separator
            row(L.t("settings.privacy"), image: colorScheme == .dark ? "settingsPrivacyDark" : "settingsPrivacy", arrow: true, height: 60) { navigation.path.append(.privacy) }
          }
          if languageSettings {
            separator
            row(L.t("settings.language"), image: colorScheme == .dark ? "settingsLanguageDark" : "settingsLanguage", selection: L.languages.first(where: { $0.code == L.shared.language })?.label ?? "", arrow: true, height: 60) { navigation.path.append(.language) }
          }
          separator
          row(L.t("settings.app_icon"), image: colorScheme == .dark ? "settingsAppIconDark" : "settingsAppIcon", arrow: true, height: 60) { navigation.path.append(.appIcon) }
        }
    )
  }

  private var moreGroup: AnyView {
    AnyView(
        group {
          row(L.t("settings.support.title"), emoji: "💬", arrow: true, height: 52) { navigation.path.append(.support) }
          separator
          ShareLink(item: "\(L.t("settings.hey_friend_message")) https://rainbow.me") {
            rowContents(L.t("settings.share_rainbow"), emoji: "🌈", height: 52)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          separator
          row(L.t("settings.learn"), emoji: "🧠", height: 52) { open("https://learn.rainbow.me?utm_medium=referral&utm_source=rainbow-app&campaign=settings") }
          separator
          Button { open("https://x.com/rainbowdotme") } label: {
            HStack(spacing: 0) {
              xIcon.frame(width: 36).frame(width: 46, alignment: .leading)
              RText(L.t("settings.follow_us_on_twitter"), itemType, token: .primary, numberOfLines: 1)
              Spacer(minLength: 8)
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          separator
          row(L.t("settings.review"), emoji: "❤️", height: 52) {
            dismissSettings()
            ReviewPrompt.handle(.userPrompt) { requestReview() }
          }
          // RN SettingsSection.tsx:277 reads remote config; test mode excludes the developer section.
          if !AppEnvironment.isTest && remoteConfig.bool("dev_section_enabled") {
            separator
            row(L.t("settings.developer"), emoji: "🚧", height: 52) { navigation.path.append(.developer) }
          }
        }
    )
  }

  private var settingsHeader: some View {
    ZStack(alignment: .top) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5).padding(.top, 6)
      ZStack {
        RText(L.t("settings.label"), itemType, weight: .heavy, color: RColor.Legacy.dark)
        HStack {
          Spacer()
          Button { dismissSettings() } label: {
            RText(L.t("settings.done"), itemType, weight: .semibold, color: RColor.Legacy.appleBlue)
              .frame(minWidth: 44, minHeight: 44)
          }.buttonStyle(.plain)
        }.padding(.trailing, 24)
      }.frame(height: 60)
    }.frame(height: 60).background(RColor.surfaceSecondary)
  }

  private func notificationValue(_ account: Account, _ setting: String) -> Bool {
    _ = notificationState.revision
    return NotificationSubscriptions.value(account, setting, overrides: notificationState.pending)
  }

  private func updateNotifications(_ updates: [String: Bool], group: (readOnly: Bool, enabled: Bool)? = nil, loadingKey: String) {
    guard !notificationState.updating else { return }
    guard notificationState.online else {
      notificationState.error = L.t("settings.notifications_section.offline_alert_content")
      return
    }
    notificationState.updating = true
    notificationState.pending = updates
    notificationState.pendingGroup = group
    notificationState.loadingKey = loadingKey
    let wallets = app.wallets
    let payload = NotificationSubscriptions.payload(wallets: wallets, overrides: updates)
    Task {
      defer {
        notificationState.pending = [:]
        notificationState.pendingGroup = nil
        notificationState.loadingKey = nil
        notificationState.updating = false
      }
      do {
        try await NotificationSubscriptions.publish(wallets: payload)
        for (key, value) in updates { UserDefaults.standard.set(value, forKey: key) }
        notificationState.revision += 1
        if let group {
          if group.readOnly { watcherNotifications = group.enabled } else { ownerNotifications = group.enabled }
        } else if let changed = wallets.first(where: { updates[NotificationSubscriptions.key($0, "enabled")] != nil }) {
          let enabled = wallets.filter { $0.isReadOnly == changed.isReadOnly }.contains { notificationValue($0, "enabled") }
          if changed.isReadOnly { watcherNotifications = enabled } else { ownerNotifications = enabled }
        }
      } catch { notificationState.error = L.t("settings.notifications_section.error_alert_content") }
    }
  }

  private func walletNotificationUpdates(_ wallets: [Account], enabled: Bool) -> [String: Bool] {
    var updates: [String: Bool] = [:]
    for wallet in wallets {
      updates[NotificationSubscriptions.key(wallet, "enabled")] = enabled
      for topic in NotificationSubscriptions.topics { updates[NotificationSubscriptions.key(wallet, topic.id)] = enabled }
    }
    return updates
  }


  @MainActor private func refreshNotificationAuthorization() async {
    notificationState.authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  private var notifications: some View {
    ScrollView {
      VStack(spacing: 36) {
        if notificationState.authorization == .notDetermined || notificationState.authorization == .denied {
          VStack(alignment: .leading, spacing: 17) {
            group {
              Button {
                if notificationState.authorization == .notDetermined {
                  Task {
                    let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                    await refreshNotificationAuthorization()
                    if granted {
                      UIApplication.shared.registerForRemoteNotifications()
                      do { try await NotificationSubscriptions.republish(wallets: app.wallets) }
                      catch { Log.error("[notifications] Failed to republish: \(error.localizedDescription)") }
                    }
                    if !granted, let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                  }
                } else if let url = URL(string: UIApplication.openSettingsURLString) {
                  openURL(url)
                }
              } label: {
                HStack(spacing: 12) {
                  RText(notificationState.authorization == .notDetermined ? "􀝖" : "􀍟",
                        RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .action)
                    .frame(width: 28)
                  RText(L.t(notificationState.authorization == .notDetermined ? "settings.notifications_section.first_time_allow_notifications" : "settings.notifications_section.open_system_settings"), itemType, weight: .bold, token: .action)
                  Spacer()
                }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            RText(L.t(notificationState.authorization == .notDetermined ? "settings.notifications_section.no_first_time_permissions" : "settings.notifications_section.no_permissions"), .deprecated14, token: .secondary60)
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
    let enabled = notificationState.pendingGroup?.readOnly == readOnly ? notificationState.pendingGroup!.enabled : (readOnly ? watcherNotifications : ownerNotifications)
    return VStack(alignment: .leading, spacing: 17) {
      group {
        HStack {
          RText(L.t(readOnly ? "settings.notifications_section.watched_wallets" : "settings.notifications_section.my_wallets"), itemType, weight: .bold)
          Spacer()
          if notificationState.loadingKey == "group.\(readOnly)" { ProgressView().padding(.trailing, 8) }
          Toggle("", isOn: Binding(get: { enabled }, set: { value in
            updateNotifications(walletNotificationUpdates(wallets, enabled: value), group: (readOnly, value), loadingKey: "group.\(readOnly)")
          }))
          .labelsHidden().disabled(wallets.isEmpty || notificationState.updating)
        }.padding(.horizontal, 16).frame(height: 52)
        ForEach(wallets) { wallet in
          separator
          Button { navigation.path.append(.notificationWallet(wallet)) } label: {
            HStack(spacing: 0) {
              Group {
                if let url = wallet.avatarURL {
                  AccountAvatarImage(url: url) { wallet.accentColor }
                    .frame(width: 36, height: 36).clipShape(Circle())
                } else {
                  Text(wallet.emoji).font(.system(size: 18)).frame(width: 36, height: 36)
                    .background(wallet.accentColor, in: Circle())
                }
              }
              .shadow(color: (colorScheme == .dark ? RColor.Legacy.shadow : wallet.accentColor).opacity(enabled && notificationValue(wallet, "enabled") && NotificationSubscriptions.topics.contains { notificationValue(wallet, $0.id) } ? 0.2 : 0), radius: 12, y: 4)
              .opacity(enabled && notificationValue(wallet, "enabled") && NotificationSubscriptions.topics.contains { notificationValue(wallet, $0.id) } ? 1 : 0.25)
              .frame(width: 46)
              VStack(alignment: .leading, spacing: 2) {
                RText(wallet.displayName, itemType, numberOfLines: 1)
                RText(notificationSummary(wallet, groupEnabled: enabled), .deprecated14, token: .secondary60, numberOfLines: 1)
              }
              Spacer(minLength: 8)
              Image("SettingsCaret").resizable().renderingMode(.template).foregroundStyle(RColor.secondary60).frame(width: 7, height: 16)
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            .disabled(notificationState.loadingKey == "group.\(readOnly)")
        }
      }
      if wallets.isEmpty {
        RText(L.t(readOnly ? "settings.notifications_section.no_watched_wallets" : "settings.notifications_section.no_owned_wallets"), .deprecated14, token: .secondary60)
          .padding(.horizontal, 16)
      }
    }
  }

  private func notificationSummary(_ account: Account, groupEnabled: Bool) -> String {
    let enabled = NotificationSubscriptions.topics.filter { notificationValue(account, $0.id) }
    guard groupEnabled, notificationValue(account, "enabled"), !enabled.isEmpty else {
      return L.t("settings.notifications_section.off")
    }
    if enabled.count == NotificationSubscriptions.topics.count { return L.t("settings.notifications_section.all") }
    let limit = UIScreen.main.bounds.width > 400 ? 3 : 2
    let names = enabled.prefix(limit).map { L.t($0.titleKey) }.joined(separator: ", ")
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
            if notificationState.loadingKey == NotificationSubscriptions.key(account, "enabled") { ProgressView().padding(.trailing, 8) }
            Toggle("", isOn: Binding(get: { enabled }, set: { value in
              updateNotifications(walletNotificationUpdates([account], enabled: value), loadingKey: NotificationSubscriptions.key(account, "enabled"))
            })).labelsHidden().disabled(notificationState.updating)
          }.padding(.horizontal, 16).frame(height: 52)
        }
        if enabled {
          group {
            ForEach(Array(NotificationSubscriptions.topics.enumerated()), id: \.element.id) { index, topic in
              if index > 0 { separator }
              HStack(spacing: 0) {
                RText(topic.symbol, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), color: topic.color)
                  .frame(width: 34)
                RText(L.t(topic.titleKey), itemType)
                Spacer()
                if notificationState.loadingKey == NotificationSubscriptions.key(account, topic.id) { ProgressView().padding(.trailing, 8) }
                Toggle("", isOn: Binding(get: { notificationValue(account, topic.id) }, set: { updateNotifications([NotificationSubscriptions.key(account, topic.id): $0], loadingKey: NotificationSubscriptions.key(account, topic.id)) })).labelsHidden().disabled(notificationState.updating)
              }.padding(.horizontal, 16).frame(height: 52)
            }
          }
          .transition(.opacity.combined(with: .offset(y: -20)))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
      .animation(.timingCurve(0.4, 0, 0.22, 1, duration: 0.15), value: enabled)
  }

  private var backup: some View {
    ScrollView {
      VStack(spacing: 24) {
        if BackupsStore.backupProvider != .manual {
          group {
            VStack(spacing: 0) {
              Image(BackupsStore.backupProvider == .cloud ? (hasUnbackedWallets ? "CloudBackupWarning" : "BackedUpCloud") : "WalletsAndBackup")
                .resizable().frame(width: 72, height: 72)
              RText(L.t("wallet.back_ups.cloud_backup_title"), itemType, weight: .heavy, align: .center)
              let statusKey = !cloudBackupsState.isAvailable ? "not_enabled" : (cloudLoading || cloudState.cloudCreating ? "syncing" : (hasUnbackedWallets ? "out_of_date" : "up_to_date"))
              let statusColor: Color = !cloudBackupsState.isAvailable ? RColor.secondary60 : (cloudLoading || cloudState.cloudCreating ? RColor.Legacy.yellow : (hasUnbackedWallets ? RColor.Legacy.brightRed : RColor.Legacy.green))
              RText(L.t("back_up.cloud.statuses.\(statusKey)"), .caption14, weight: .bold, color: statusColor)
                .padding(8)
                .background(statusColor.opacity(0.2), in: Capsule())
                .padding(.top, 8).padding(.bottom, 16)
              Text(backupDescription)
                .font(.custom(RainbowWeight.medium.rawValue, size: 14))
                .tracking(RainbowType.deprecated14.tracking)
                .foregroundStyle(RColor.secondary60)
                .multilineTextAlignment(.center)
                .modifier(CapsizeTrim(size: RainbowType.deprecated14.size, lineHeight: RainbowType.deprecated14.lineHeight))
                .environment(\.openURL, OpenURLAction { url in
                  guard url == URL(string: "rainbow-settings://backup-learn")! else { return .systemAction }
                  cloudState.showingBackupLearn = true
                  return .handled
                })
            }.frame(maxWidth: .infinity).padding(.horizontal, 32).padding(.top, 8).padding(.bottom, 24)
          }
        }
        if BackupsStore.backupProvider != .manual {
          VStack(alignment: .leading, spacing: 12) {
            cloudBackupButton
            if BackupsStore.backupProvider == .cloud {
              if let latest = cloudFiles.first {
                RText(L.t("back_up.cloud.latest_backup", ["date": (latest.lastModified ?? latest.date).formatted(date: .abbreviated, time: .shortened)]), .caption14, token: .secondary60)
                  .padding(.horizontal, 16)
              }
            } else {
              RText(L.t("back_up.cloud.enable_cloud_backups_description"), .caption14, token: .secondary60)
                .padding(.horizontal, 16)
            }
          }
        }
        ForEach(Array(app.wallets.enumerated()).sorted { lhs, rhs in
          let left = (isBackedUp(lhs.element) ? 2 : 0) + (lhs.element.groupID == nil ? 1 : 0)
          let right = (isBackedUp(rhs.element) ? 2 : 0) + (rhs.element.groupID == nil ? 1 : 0)
          return left == right ? lhs.offset < rhs.offset : left < right
        }, id: \.element.id) { index, account in
          if !account.isReadOnly && (account.groupID == nil || !app.wallets.prefix(index).contains(where: { $0.groupID == account.groupID })) {
          let accounts = account.groupID.map { id in app.wallets.filter { $0.groupID == id } } ?? [account]
          let ordinal = account.groupID == nil
            ? app.wallets.prefix(index).filter { $0.groupID == nil && !$0.isReadOnly }.count + 1
            : Set(app.wallets.prefix(index).compactMap(\.groupID)).count + 1
          let title = account.groupID == nil
            ? L.t("back_up.private_key_plural", ["privateKeyNumber": String(ordinal)])
            : L.t("back_up.wallet_group_title_plural", ["walletGroupNumber": String(ordinal)])
          group {
            Button {
              secretState.backupAccount = account
              secretState.backupWalletTitle = account.groupID == nil ? account.displayName : title
              secretState.secretAccount = nil
              secretState.hasPhrase = account.groupID != nil
              navigation.path.append(.walletBackup)
            } label: {
                HStack(spacing: 0) {
                  RText(isBackedUp(account) ? "􀢶" : "􀡝", RainbowType(size: 18, lineHeight: 24, tracking: 0, weight: .bold), color: isBackedUp(account) ? RColor.secondary60 : .red50)
                    .frame(width: 34, alignment: .leading)
                  VStack(alignment: .leading, spacing: 2) {
                    RText(title, itemType)
                    HStack(spacing: 4) {
                      if !isBackedUp(account) {
                        RText(L.t("wallet.back_ups.not_backed_up"), .caption14, color: .red50)
                        RText("·", .caption14, token: .secondary60)
                      }
                      if account.groupID == nil {
                        RText(L.t("wallet.back_ups.imported") + " ·", .caption14, token: .secondary60)
                      }
                      RText(L.t(accounts.count == 1 ? "wallet.back_ups.wallet_count" : "wallet.back_ups.wallet_count_gt_one", ["numAccounts": String(accounts.count)]), .caption14, token: .secondary60)
                    }
                  }
                  Spacer()
                  Image("SettingsCaret").resizable().renderingMode(.template).foregroundStyle(RColor.secondary60).frame(width: 7, height: 16)
                }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
                SettingsPillLayout(spacing: 4) {
                  ForEach(accounts) { item in
                    HStack(spacing: 6) {
                      SettingsWalletPillAvatar(account: item)
                      RText(item.displayName, RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .bold), weight: .bold, token: .labelSecondary)
                    }.padding(.leading, 4).padding(.trailing, 8).padding(.vertical, 4)
                      .rainbowBackground(.fillQuaternary, in: Capsule())
                  }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
          }
          }
        }
        group {
          backupAction(L.t("back_up.manual.create_new_secret_phrase"), icon: "􀁍") { creationState.showingNewWalletGroup = true }
        }
        if BackupsStore.backupProvider == .manual {
          VStack(alignment: .leading, spacing: 12) {
            cloudBackupButton
            Text(backupDescription)
              .font(.custom(RainbowWeight.regular.rawValue, size: 14))
              .tracking(RainbowType.deprecated14.tracking)
              .foregroundStyle(RColor.secondary60)
              .modifier(CapsizeTrim(size: RainbowType.deprecated14.size, lineHeight: RainbowType.deprecated14.lineHeight))
              .padding(.horizontal, 16)
              .environment(\.openURL, OpenURLAction { url in
                guard url == URL(string: "rainbow-settings://backup-learn")! else { return .systemAction }
                cloudState.showingBackupLearn = true
                return .handled
              })
          }.padding(.top, 12)
        }
        if BackupsStore.backupProvider == .cloud {
          group {
            backupAction(L.t("back_up.cloud.manage_platform_backups", ["cloudPlatformName": "iCloud"]), icon: "􀣔") {
              navigation.path.append(.cloudBackups)
            }
            separator
            backupAction(L.t("back_up.cloud.cloud_platform_backup_settings", ["cloudPlatformName": "iCloud"]), icon: "􀍡") {
              cloudState.showingCloudManagement = true
            }
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }
    .background(RColor.surfacePrimary)
    .onAppear {
      startPendingCloudBackup()
    }
    .task { await cloudBackupsState.refreshAvailability() }
  }
  private var cloudBackups: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        if cloudLoading {
          ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
        } else if cloudFiles.isEmpty {
          VStack(alignment: .leading, spacing: 20) {
            RText(L.t("back_up.cloud.latest_backup"), RainbowType(size: 16, lineHeight: 22, tracking: 0, weight: .bold), weight: .bold, token: .secondary60).padding(.horizontal, 16)
            if let error = cloudBackupsState.errorMessage {
              RText(L.t("back_up.cloud.failed_to_fetch_backups"), .caption14, weight: .bold, token: .secondary60).padding(.horizontal, 16)
              RText(error, .caption14, token: .secondary60).padding(.horizontal, 16)
            } else {
              group { row(L.t("back_up.cloud.no_backups"), height: 52) {}.disabled(true) }
            }
            group { row(L.t("back_up.cloud.refresh"), height: 52) { refreshCloudBackups() } }
          }
        } else {
          if let latest = cloudFiles.first {
            VStack(alignment: .leading, spacing: 12) {
              group {
                backupAction(L.t("back_up.cloud.most_recent_backup"), icon: "􀣔") { cloudState.selectedCloudBackup = latest }
              }
              RText(L.t("back_up.cloud.latest_backup", ["date": Self.backupTimestampFormatter.string(from: latest.lastModified ?? latest.date)]), .caption14, token: .secondary60).padding(.horizontal, 16)
            }
          }
          RText(L.t("back_up.cloud.older_backups"), .caption14, weight: .bold, token: .secondary60).padding(.horizontal, 16)
          group {
            if cloudFiles.count == 1 {
              row(L.t("back_up.cloud.no_older_backups"), height: 52) {}.disabled(true)
            } else {
              ForEach(Array(cloudFiles.dropFirst().enumerated()), id: \.element.id) { index, file in
                if index > 0 { separator }
                Button { cloudState.selectedCloudBackup = file } label: {
                  HStack {
                    RText(L.t("back_up.cloud.older_backups_title", ["date": Self.backupDayFormatter.string(from: file.date), "time": Self.backupTimeFormatter.string(from: file.date)]), itemType, token: .action, numberOfLines: 1)
                    Spacer(minLength: 0)
                  }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
                }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
          }
          group { row(L.t("back_up.cloud.refresh"), height: 52) { refreshCloudBackups() } }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private static let backupTimestampFormatter = backupFormatter("M/d/yy 'at' h:mm a")
  private static let backupDayFormatter = backupFormatter("M/d/yy")
  private static let backupTimeFormatter = backupFormatter("h:mm a")

  private static func backupFormatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter
  }

  private func deleteCloudBackups() {
    Task {
      do {
        let context = try await WalletService.authenticateUser() ?? LAContext()
        try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L.t("wallet.authenticate.please"))
        app.clearBackupStatus()
        secretState.backupRevision += 1
        try await Task.detached {
          for file in try CloudBackupService.list() { try CloudBackupService.delete(file) }
        }.value
        cloudBackupsState.clear()
        cloudState.cloudDeletionComplete = true
      } catch { cloudState.cloudBackupError = error.localizedDescription }
    }
  }


  private var backupDescription: AttributedString {
    let key = BackupsStore.backupProvider == .cloud
      ? (hasUnbackedWallets ? "wallet.back_ups.cloud_backup_out_of_date_description" : "wallet.back_ups.backed_up_to_cloud_message")
      : "wallet.back_ups.cloud_backup_description"
    var label = AttributedString(L.t(key, ["cloudPlatform": "iCloud"]))
    if BackupsStore.backupProvider != .cloud || !hasUnbackedWallets {
      var link = AttributedString(" " + L.t("wallet.back_ups.cloud_backup_link"))
      link.link = URL(string: "rainbow-settings://backup-learn")!
      link.foregroundColor = RColor.Legacy.appleBlue
      label.append(link)
    }
    return label
  }

  private func startPendingCloudBackup() {
    guard let pending = cloudState.pendingCloudBackup else { return }
    cloudState.pendingCloudBackup = nil
    beginCloudBackup(account: pending.account, addToCurrentBackup: pending.addToCurrentBackup)
  }

  private func beginCloudBackup(account: Account?, addToCurrentBackup: Bool) {
    guard !cloudState.cloudCreating else { return }
    cloudState.cloudCreating = true
    Task { @MainActor in
      defer { cloudState.cloudCreating = false }
      guard await CloudBackupService.isAvailable() else { cloudState.cloudUnavailable = true; return }
      do {
        if let password = try LocalBackupPassword.load(), !password.isEmpty {
          try await CloudBackupService.createBackup(app: app, account: account, password: password, addToCurrentBackup: addToCurrentBackup)
          refreshCloudBackups()
        } else {
          cloudState.cloudBackupAccount = account
          cloudState.cloudBackupAddToCurrent = addToCurrentBackup
          cloudState.showingCloudBackup = true
        }
      } catch {
        cloudState.cloudBackupError = error.localizedDescription
      }
    }
  }

  private var cloudBackupButton: some View {
    group {
      backupAction(L.t(BackupsStore.backupProvider == .cloud ? "back_up.cloud.backup_to_cloud_now" : "back_up.cloud.enable_cloud_backups", ["cloudPlatformName": "iCloud"]), icon: BackupsStore.backupProvider == .cloud ? "􀎽" : "􀊯", muted: BackupsStore.backupProvider == .manual && !cloudBackupsState.isAvailable) {
        beginCloudBackup(account: nil, addToCurrentBackup: false)
      }
      .disabled(cloudLoading || cloudState.cloudCreating || (BackupsStore.backupProvider == .manual && !cloudBackupsState.isAvailable))
        .accessibilityIdentifier("backup-now-button")
    }
  }

  private func refreshCloudBackups() {
    Task {
      await cloudBackupsState.refreshAvailability()
      do { try await cloudBackupsState.refresh() }
      catch { cloudState.cloudListError = error.localizedDescription }
    }
  }

  private var walletBackup: some View {
    ScrollView {
      VStack(spacing: 0) {
      if let account = secretState.backupAccount {
        if !account.isReadOnly {
          let backedUp = isBackedUp(account)
          let backupType = app.wallets.first(where: { $0.id == account.id })?.backupType
          let kind = L.t(secretState.hasPhrase ? "back_up.secret.secret_phrase_title" : "back_up.secret.private_key_title")
          group {
            VStack(spacing: 0) {
              if backedUp {
                Image(backupType == BackupProvider.cloud.rawValue ? "BackedUpCloud" : "ManuallyBackedUp").resizable().frame(width: 72, height: 72)
              } else {
                Image(BackupsStore.backupProvider == .cloud ? "CloudBackupWarning" : "BackupWarning").resizable().scaledToFill().frame(width: 72, height: 72).clipped()
              }
              RText(L.t(backedUp ? (backupType == BackupProvider.cloud.rawValue ? "wallet.back_ups.backed_up" : "wallet.back_ups.backed_up_manually") : "wallet.back_ups.not_backed_up"), itemType, weight: .heavy, align: .center)
              RText(L.t(backedUp ? (backupType == BackupProvider.cloud.rawValue ? "wallet.back_ups.backed_up_to_cloud_message" : "wallet.back_ups.backed_up_message") : (BackupsStore.backupProvider == .cloud ? "wallet.back_ups.not_backed_up_to_cloud_message" : "wallet.back_ups.not_backed_up_message"), ["backupType": kind, "cloudPlatform": "iCloud"]),
                    .deprecated14, weight: .medium, token: .secondary60, align: .center).padding(.top, 16)
            }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
          }.padding(.horizontal, 19).padding(.top, 12)
        }
        if !account.isReadOnly && (!isBackedUp(account) || account.backupType == BackupProvider.manual.rawValue) {
          VStack(alignment: .leading, spacing: 17) {
            group {
              backupAction(L.t("back_up.cloud.back_up_all_wallets_to_cloud", ["cloudPlatformName": "iCloud"]), icon: "􀎽") {
                beginCloudBackup(account: account, addToCurrentBackup: false)
              }
              .disabled(cloudLoading || cloudState.cloudCreating)
              if !isBackedUp(account) {
                separator
                backupAction(L.t("back_up.manual.backup_manually"), icon: "􀈊") {
                  secretState.secretAccount = nil
                  if secretState.hasPhrase {
                    navigation.path.append(.manualBackup)
                  } else {
                    secretState.secretKind = .key
                    secretState.isBackingUp = true
                    navigation.path.append(.warning)
                  }
                }
                .accessibilityIdentifier("back-up-manually")
              }
            }
            if !isBackedUp(account), BackupsStore.backupProvider == .cloud, let latest = cloudFiles.first {
              RText(L.t("back_up.cloud.latest_backup", ["date": Self.backupTimestampFormatter.string(from: latest.lastModified ?? latest.date)]), .caption14, token: .secondary60)
                .padding(.horizontal, 16)
            }
          }.padding(.horizontal, 19).padding(.top, 36)
        }
        if !account.isReadOnly {
          group {
            if secretState.hasPhrase {
              backupAction(L.t("wallet.back_ups.view_secret_phrase"), icon: "􀉆") { secretState.secretAccount = nil; secretState.isBackingUp = false; secretState.secretKind = .phrase; navigation.path.append(.warning) }
            } else {
              backupAction(L.t("wallet.back_ups.view_private_key"), icon: "􀟖") { secretState.secretAccount = nil; secretState.isBackingUp = false; secretState.secretKind = .key; navigation.path.append(.warning) }
            }
          }.padding(.horizontal, 19).padding(.top, 36)
        }
        group {
          ForEach(Array((account.groupID.map { id in app.wallets.filter { $0.groupID == id } } ?? [account]).enumerated()), id: \.element.id) { index, member in
            if index > 0 { separator }
            Menu {
              if delegationExperimental || remoteConfig.bool("delegation_enabled") {
              Button {
                navigation.path.append(.walletDelegations(member))
              } label: {
                Label(L.t("wallet.back_ups.edit_smart_wallet"), systemImage: "gearshape")
              }
              }
              if !account.isReadOnly {
                Button {
                  secretState.secretAccount = member; secretState.isBackingUp = false; secretState.secretKind = .key; navigation.path.append(.warning)
                } label: {
                  Label(L.t("wallet.back_ups.view_private_key"), systemImage: "key")
                }
              }
              Button {
                UIPasteboard.general.string = member.address
              } label: {
                Label(L.t("wallet.back_ups.copy_wallet_address"), systemImage: "square.on.square")
              }
            } label: {
              HStack(spacing: 10) {
                Text(member.emoji).font(.system(size: 20)).frame(width: 36, height: 36).background(member.accentColor, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                  RText(member.displayName, itemType, numberOfLines: 1)
                  RText(AccountProfile.abbreviateAddress(member.address, truncationLength: 4, firstSectionLength: 4), .caption14, token: .secondary60)
                }
                Spacer()
                Image(systemName: "ellipsis.circle").foregroundStyle(RColor.secondary60)
              }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
          }
          }
        }.padding(.horizontal, 19).padding(.top, 36)
        if let groupID = account.groupID, !account.isReadOnly {
          VStack(alignment: .leading, spacing: 12) {
            group {
              backupAction(L.t("wallet.back_ups.create_new_wallet"), icon: "􀁍") {
                creationState.newWalletGroupID = groupID
              }
            }
            RText(L.t("wallet.back_ups.create_new_wallet_description"), .caption14, token: .secondary60)
              .padding(.horizontal, 16)
          }.padding(.horizontal, 19).padding(.top, 24)
        }
      }
      }
    }.background(RColor.surfacePrimary)
  }

  private var currency: some View {
    ScrollView {
      group {
        ForEach(Array(NativeCurrency.all.enumerated()), id: \.element.code) { index, currency in
          if index > 0 { separator }
          Button {
            currencyCode = currency.code
          } label: {
            HStack(spacing: 0) {
              Group {
                if currency.code == "ETH" { Image("RewardsMethodEth").resizable().frame(width: 23, height: 23) }
                else { Text(currency.emoji).font(.system(size: 18)) }
              }.padding(.leading, 7).frame(width: 46, alignment: .leading)
              RText(L.t("settings.currency.\(currency.code).label"), itemType, token: .primary, numberOfLines: 1)
              Spacer(minLength: 8)
              if currency.code == currencyCode {
                SettingsCheckmarkCircled()
                  .shadow(color: (colorScheme == .dark ? Color.black : RColor.Legacy.appleBlue).opacity(0.4), radius: 6, y: 4)
              }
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
                SettingsCheckmarkCircled()
                  .shadow(color: (colorScheme == .dark ? Color.black : RColor.Legacy.appleBlue).opacity(0.4), radius: 6, y: 4)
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
    _ = secretState.backupRevision
    if app.wallets.first(where: { $0.id == account.id })?.backedUp == true { return true }
    return BackupsStore.isManuallyBackedUp(account, wallets: app.wallets)
  }

  private var hasUnbackedWallets: Bool {
    app.wallets.contains { !$0.isReadOnly && !isBackedUp($0) }
  }

  private var privacy: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        group {
          Toggle(isOn: Binding(get: { !doNotTrack }, set: { doNotTrack = !$0 })) {
            HStack(spacing: 0) {
              RText("􀣉", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .action).frame(width: 28).frame(width: 34)
              RText(L.t("settings.privacy_section.analytics_toggle"), itemType, token: .primary)
            }
          }.tint(.green).padding(.horizontal, 16).frame(height: 52)
        }
        RText(L.t("settings.privacy_section.analytics_toggle_description"), .caption13, token: .labelSecondary)
          .padding(.horizontal, 16)
        VStack(alignment: .leading, spacing: 12) {
          group {
            Toggle(isOn: Binding(get: { !privacyState.nftStore.showcaseTokens.isEmpty }, set: { _ in Task { await togglePublicShowcase() } })) {
              HStack(spacing: 0) {
                RText("􀏅", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .action).frame(width: 28).frame(width: 34)
                RText(L.t("settings.privacy_section.public_showcase"), itemType, token: .primary)
              }
            }
            .tint(.green).disabled(privacyState.updatingShowcase).padding(.horizontal, 16).frame(height: 52)
            .accessibilityIdentifier("public-showcase")
          }
          RText(L.t("settings.privacy_section.when_public"), .caption13, token: .labelSecondary).padding(.horizontal, 16)
        }.padding(.top, 24)
        if profilesEnabled, app.account?.ens != nil {
          group {
            Button { privacyState.showingProfile = true } label: {
              HStack(spacing: 0) {
                RText("􀉭", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .action).frame(width: 28).frame(width: 34)
                RText(L.t("settings.privacy_section.view_profile"), itemType, token: .action)
                Spacer()
              }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }.padding(.top, 24)
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
      .task(id: app.account?.address) {
        if let address = app.account?.address { await privacyState.nftStore.load(address: address) }
      }
  }

  private func togglePublicShowcase() async {
    guard let account = app.account, !privacyState.updatingShowcase else { return }
    privacyState.updatingShowcase = true
    defer { privacyState.updatingShowcase = false }
    let preferences = RainbowPreferences.shared
    let address = account.address
    do {
      let success: Bool
      if !privacyState.nftStore.showcaseTokens.isEmpty {
        async let showcase = preferences.set(.wipe, .showcase, address: address, ids: [])
        async let profile = preferences.setProfile(.wipe, address: address, profile: nil)
        let results = try await (showcase, profile)
        success = results.0 && results.1
      } else {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(account.accentColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let color = String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
        let profileValue = RainbowPreferences.Profile(accountColor: color, accountSymbol: account.emoji.isEmpty ? nil : account.emoji)
        async let showcase = preferences.set(.`init`, .showcase, address: address, ids: privacyState.nftStore.showcaseTokens)
        async let hidden = preferences.set(.`init`, .hidden, address: address, ids: privacyState.nftStore.hiddenTokens)
        async let profile = preferences.setProfile(.`init`, address: address, profile: profileValue)
        let results = try await (showcase, hidden, profile)
        success = results.0 && results.1 && results.2
      }
      if !success { throw URLError(.badServerResponse) }
      await privacyState.nftStore.load(address: address, staleTime: 0)
    } catch { privacyState.showcaseError = error.localizedDescription }
  }

  private var appIcons: some View {
    ScrollView {
      group {
        ForEach(Array(SettingsAppIcon.all.filter(\.unlocked).enumerated()), id: \.element.id) { index, icon in
          if index > 0 { separator }
          Button {
            guard UIApplication.shared.supportsAlternateIcons else { iconState.error = true; return }
            UIApplication.shared.setAlternateIconName(icon.id == "og" ? nil : icon.id) { error in
              DispatchQueue.main.async {
                if error != nil { iconState.error = true }
                else { iconState.selected = UIApplication.shared.alternateIconName }
              }
            }
          } label: {
            HStack(spacing: 12) {
              if let image = UIImage(named: icon.id) {
                Image(uiImage: image).resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 8))
                  .shadow(color: (colorScheme == .dark ? RColor.shellBlack : Color(hex: icon.accent)).opacity(0.3), radius: 4, y: 4)
              }
              RText(icon.name, itemType, token: .primary)
              Spacer()
              if (iconState.selected ?? "og") == icon.id {
                SettingsCheckmarkCircled()
                  .shadow(color: (colorScheme == .dark ? Color.black : RColor.Legacy.appleBlue).opacity(0.4), radius: 6, y: 4)
              }
            }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var developer: some View {
    let _ = developerState.experimentalRevision
    return ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        group {
          row(L.t(connectedToAnvil ? "developer_settings.disconnect_to_anvil" : "developer_settings.connect_to_anvil"), emoji: "👷", height: 52) {
            connectedToAnvil.toggle()
            router.selectedTab = .wallet
            dismiss()
          }.accessibilityIdentifier("anvil-section")
          separator
          row(L.t("developer_settings.reset_experimental_config"), emoji: "🤷", height: 52) {
            for flag in ExperimentalFlags.Flag.allCases { UserDefaults.standard.removeObject(forKey: flag.key) }
            developerState.experimentalRevision += 1
          }
          if SandboxDiagnosticsOverlay.isAvailable {
            separator
            row("Sandbox diagnostics", emoji: "🏝️", height: 52) {
              dismiss()
              SandboxDiagnosticsStore.shared.open()
            }.accessibilityIdentifier("sandbox-diagnostics-section")
          }
        }
        RText(L.t("developer_settings.headers.feature_flags"), .sub15Semibold, token: .labelSecondary).padding(.horizontal, 16)
        group {
        ForEach(Array(ExperimentalFlags.Flag.allCases.filter(\.visible).sorted { $0.rawValue < $1.rawValue }.enumerated()), id: \.element) { index, flag in
          if index > 0 { separator }
          Button {
            ExperimentalFlags.set(flag, to: !ExperimentalFlags.isOn(flag))
            developerState.experimentalRevision += 1
            if flag.needsRestart { developerState.restartNotice = true }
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


  private var support: some View {
    ScrollView {
      VStack(spacing: 24) {
        Button { navigation.path.append(.supportCategories) } label: {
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
          Button { sendMail(category: nil) } label: {
            HStack(spacing: 0) {
              Text("💡").font(.system(size: 18)).padding(.leading, 7).frame(width: 46, alignment: .leading)
              VStack(alignment: .leading, spacing: 2) {
                RText(L.t("settings.support.entry.share_feedback"), itemType, token: .primary, numberOfLines: 1)
                RText(L.t("settings.support.entry.share_feedback_description"), .deprecated14, token: .secondary60, numberOfLines: 1)
              }
              Spacer(minLength: 8)
            }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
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

  /// useAppVersion.ts:3-8 CURRENT_APP_VERSION: `${appVersion} (${buildVersion})`.
  private static var appVersion: String {
    let info = Bundle.main.infoDictionary
    return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
  }

  /// RN AppVersionStamp.tsx:43: dev, else store or internal per IS_STORE_INSTALL.
  private static var installType: String {
    #if DEBUG
    return "dev"
    #else
    return AppEnvironment.isStoreInstall ? "store" : "internal"
    #endif
  }

  private func sendMail(category: String?) {
    let version = Self.appVersion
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

  private var kindName: String { L.t(secretState.secretKind == .phrase ? "back_up.secret.secret_phrase_title" : "back_up.secret.private_key_title") }

  private var warning: some View {
    VStack {
      ScrollView {
        VStack(spacing: 44) {
          VStack(spacing: 20) {
            RText(secretState.isBackingUp ? "􀇿" : "􀉆", RainbowType(size: 34, lineHeight: 40, tracking: 0, weight: .bold), color: .orange50, align: .center)
            RText(secretState.isBackingUp ? L.t("back_up.warning.before_you_proceed") : L.t("back_up.warning.title", ["typeName": kindName]), .title20, align: .center)
          }
          VStack(spacing: 36) {
            warningRow("􀇿", color: .orange50, text: L.t("back_up.warning.never_share", ["typeName": kindName]))
            warningRow("􀎥", color: .red50, text: L.t("back_up.warning.access", ["typeName": kindName]))
            warningRow("􀋮", color: .pink50, text: L.t("back_up.warning.hide", ["typeName": kindName]))
            warningRow("􀡦", color: .blue50, text: L.t("back_up.warning.support", ["typeName": kindName]))
          }
        }.padding(.horizontal, 24).padding(.top, 104)
      }
      Button { Task { await reveal() } } label: {
        RText(L.t("back_up.warning.button", ["typeName": kindName]), RainbowType(size: 18, lineHeight: 46, tracking: 0, weight: .bold), color: .white, align: .center)
          .frame(maxWidth: .infinity).frame(height: 46)
          .background(RColor.secretWarningButton, in: Capsule())
      }
        .buttonStyle(.pressAnimation(scaleTo: 0.9))
        .padding(.horizontal, 24).padding(.bottom, 20)
        .accessibilityIdentifier("show-secret-button")
    }
    .background(RColor.surfacePrimary)
    .alert(L.t("back_up.secret.for_your_eyes_only"), isPresented: $secretState.authenticationError) {
      Button(L.t("button.ok"), role: .cancel) { }
    } message: {
      Text(L.t("back_up.secret.you_need_to_authenticate", ["typeName": kindName]))
    }
  }

  private func warningRow(_ icon: String, color: Color, text: String) -> some View {
    HStack(alignment: .top, spacing: 13) {
      RText(icon, RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .bold), color: color, align: .center).frame(width: 37)
      RText(text, .sub15Semibold, token: .labelSecondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, -3)
    }
  }

  @MainActor private func reveal() async {
    guard let account = secretState.secretAccount ?? secretState.backupAccount, !account.isReadOnly else { return }
    do {
      let service = app.walletService.accountWallet(for: account)
      guard try service.ethereumAddress().lowercased() == account.address.lowercased() else {
        secretState.authenticationError = true
        return
      }
      if secretState.secretKind == .phrase {
        guard case .mnemonic(let phrase) = try await service.authenticatedSecret() else {
          secretState.authenticationError = true
          return
        }
        secretState.secret = phrase
      } else {
        secretState.secret = "0x" + (try await service.signingKey().data.hexString)
      }
      navigation.path.append(.secret)
    } catch is CancellationError {
      return
    } catch { secretState.authenticationError = true }
  }

  private var secretView: some View {
    GeometryReader { geometry in
      // ShowSecretView centers the fixed-height section above a 50pt modal header inset.
      // The settings header is 60pt; SecretDisplaySection subtracts 100pt from the sheet height.
      let sectionHeight = geometry.size.height + 60 - 100
      let sectionTop = (geometry.size.height - 50 - sectionHeight) / 2
    ScrollView {
      if let secret = secretState.secret {
        VStack(spacing: 20) {
          if secretState.isBackingUp {
            Image("ManuallyBackedUp").resizable().scaledToFill().frame(width: 72, height: 72).clipped().padding(.bottom, -12)
          } else {
            RText(secretState.secretKind == .phrase ? "􀉆" : "􀟖", RainbowType(size: 34, lineHeight: 40, tracking: 0, weight: .bold), color: .orange50, align: .center)
          }
          RText(L.t(secretState.isBackingUp ? "back_up.manual.label" : "back_up.manual.with_your_label", ["typeName": kindName]), .title20, align: .center)
          RText(L.t(secretState.secretKind == .phrase ? "back_up.manual.seed.description" : "back_up.manual.pkey.description"), .sub15Semibold, token: .labelTertiary, align: .center)
          Button { UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]) } label: {
            RText("􀐅 " + L.t("back_up.secret.copy_to_clipboard"), .deprecated16, weight: .bold, token: .action)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.top, 16).padding(.bottom, 10)
          Group {
            if secretState.secretKind == .phrase {
              let words = secret.split(separator: " ").map(String.init)
              HStack(alignment: .top, spacing: 20) {
                wordColumn(words, start: 0, end: words.count / 2)
                Rectangle().fill(RColor.separatorSecondary).frame(width: 1)
                wordColumn(words, start: words.count / 2, end: words.count)
              }
            } else {
              Text(secret)
                .font(.custom(RainbowWeight.semibold.rawValue, size: 16))
                .tracking(0.6)
                .lineSpacing(7)
                .foregroundStyle(RColor.Legacy.dark)
                .textSelection(.enabled)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
          .frame(maxWidth: .infinity).frame(height: secretState.secretKind == .phrase ? 240 : 120)
          .padding(.horizontal, 24)
          .background(RoundedRectangle(cornerRadius: 25).fill(RColor.surfaceSecondaryElevated))
          .rainbowBackgroundMode(.card)
        }.padding(.horizontal, 24).padding(.top, 104 - 42 + sectionTop)
      }
    }.background(RColor.surfacePrimary)
      .safeAreaInset(edge: .bottom) {
        if secretState.isBackingUp {
          TintButton(title: L.t(secretState.secretKind == .phrase ? "back_up.manual.seed.confirm_save" : "back_up.manual.pkey.confirm_save"), accent: RColor.manualBackupButton, height: 46, style: .solid) {
            guard let account = secretState.backupAccount else { return }
            BackupsStore.markManualBackup(account)
            let ids = Set(app.wallets.filter { ($0.groupID ?? $0.id) == (account.groupID ?? account.id) }.map(\.id))
            app.markBackedUp(ids, type: .manual, date: Date(), file: nil)
            BackupsStore.backupProvider = .manual
            secretState.backupRevision += 1
            secretState.secret = nil
            secretState.isBackingUp = false
            if let index = navigation.path.lastIndex(of: .backup) {
              navigation.path.removeSubrange((index + 1)..<navigation.path.endIndex)
            } else {
              dismiss()
            }
          }
          .accessibilityIdentifier("saved-these-words")
          .padding(.horizontal, 24).padding(.bottom, 31)
        }
      }
      .onDisappear { secretState.secret = nil }
    }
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

  private var separator: some View {
    RDivider(size: 2, inset: EdgeInsets(), color: RColor.Legacy.divider60)
  }

  // MenuItem.tsx:190-247; ViewWalletBackup.tsx:328-342.
  private func backupAction(_ title: String, icon: String, muted: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 0) {
        RText(icon, RainbowType(size: 18, lineHeight: 24, tracking: 0, weight: .bold), color: muted ? RColor.secondary60 : RColor.Legacy.appleBlue)
          .frame(width: 34, alignment: .center)
        RText(title, itemType, color: muted ? RColor.secondary60 : RColor.Legacy.appleBlue, numberOfLines: 1)
        Spacer(minLength: 0)
      }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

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
        Text(emoji).font(.system(size: 18)).padding(.leading, 7).frame(width: 46, alignment: .leading)
      }
      RText(title, itemType, token: .primary, numberOfLines: 1)
      Spacer(minLength: 8)
      if let selection { RText(selection, itemType, token: .secondary60) }
      if warning {
        Image(BackupsStore.backupProvider == .cloud ? "CloudBackupWarning" : "BackupWarning")
          .resizable().frame(width: 44, height: 44)
          .padding(.horizontal, -12).padding(.top, 8)
          .padding(.bottom, 2).padding(.trailing, 8)
          .accessibilityLabel(L.t("wallet.back_ups.not_backed_up"))
      }
      if arrow { Image("SettingsCaret").resizable().renderingMode(.template).foregroundStyle(RColor.secondary60).frame(width: 7, height: 16).padding(.leading, 9) }
      if chevron { Image("SettingsChevron").resizable().renderingMode(.template).foregroundStyle(RColor.secondary60).frame(width: 16, height: 17).padding(.leading, 9) }
    }.padding(.horizontal, 16).frame(height: height).contentShape(Rectangle())
  }

  private var xIcon: some View {
    Canvas { context, _ in
      var mark = Path()
      mark.move(to: CGPoint(x: 20.2667, y: 18.0045))
      mark.addLines([CGPoint(x: 25.107, y: 12.4946), CGPoint(x: 23.9604, y: 12.4946), CGPoint(x: 19.7558, y: 17.2778), CGPoint(x: 16.4001, y: 12.4946), CGPoint(x: 12.5287, y: 12.4946), CGPoint(x: 17.6043, y: 19.7283), CGPoint(x: 12.5287, y: 25.5055), CGPoint(x: 13.6753, y: 25.5055), CGPoint(x: 18.1126, y: 20.4532), CGPoint(x: 21.6573, y: 25.5055), CGPoint(x: 25.5287, y: 25.5055)])
      mark.closeSubpath()
      mark.move(to: CGPoint(x: 14.0891, y: 13.3414))
      mark.addLines([CGPoint(x: 15.8506, y: 13.3414), CGPoint(x: 23.9596, y: 24.7003), CGPoint(x: 22.1976, y: 24.7003)])
      mark.closeSubpath()
      context.fill(mark, with: .color(colorScheme == .dark ? .white : .black))
      var outline = Path()
      outline.move(to: CGPoint(x: 12.144, y: 12.2947))
      outline.addLines([CGPoint(x: 16.5041, y: 12.2947), CGPoint(x: 19.7735, y: 16.9548), CGPoint(x: 23.87, y: 12.2947), CGPoint(x: 25.5489, y: 12.2947), CGPoint(x: 20.5207, y: 18.0184), CGPoint(x: 25.9133, y: 25.7055), CGPoint(x: 21.5533, y: 25.7055), CGPoint(x: 18.095, y: 20.7764), CGPoint(x: 13.7658, y: 25.7055), CGPoint(x: 12.0867, y: 25.7055), CGPoint(x: 17.3503, y: 19.7145)])
      outline.closeSubpath()
      outline.move(to: CGPoint(x: 14.4776, y: 13.5414))
      outline.addLines([CGPoint(x: 22.3006, y: 24.5004), CGPoint(x: 23.5711, y: 24.5004), CGPoint(x: 15.7476, y: 13.5414)])
      outline.closeSubpath()
      context.fill(outline, with: .color(colorScheme == .dark ? .white : .black), style: FillStyle(eoFill: true))
    }.frame(width: 38, height: 38).accessibilityHidden(true)
  }

  private func open(_ value: String) { if let url = URL(string: value) { openURL(url) } }
}

private struct SettingsInteractivePopGesture: UIViewControllerRepresentable {
  func makeUIViewController(context: Context) -> Controller { Controller() }
  func updateUIViewController(_ controller: Controller, context: Context) {
    controller.enableInteractivePop()
  }

  final class Controller: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      enableInteractivePop()
    }

    func enableInteractivePop() {
      var current: UIViewController? = self
      while let controller = current {
        if let gesture = controller.navigationController?.interactivePopGestureRecognizer {
          gesture.isEnabled = true
          gesture.delegate = nil
          return
        }
        current = controller.parent
      }
    }
  }
}

private struct SettingsPillLayout: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let result = arrange(subviews, width: bounds.width)
    for (index, point) in result.positions.enumerated() {
      subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, positions: [CGPoint]) {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var widest: CGFloat = 0
    var positions: [CGPoint] = []
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width {
        widest = max(widest, x - spacing)
        x = 0
        y += rowHeight + spacing
        rowHeight = 0
      }
      positions.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (CGSize(width: max(widest, max(0, x - spacing)), height: y + rowHeight), positions)
  }
}

private struct SettingsWalletPillAvatar: View {
  let account: Account
  @State private var resolvedAvatar: URL?

  var body: some View {
    Group {
      if let url = account.avatarURL ?? resolvedAvatar {
        AccountAvatarImage(url: url) {
          Text(account.emoji).font(.system(size: 12)).frame(width: 20, height: 20).background(account.accentColor, in: Circle())
        }.clipShape(Circle())
      } else {
        Text(account.emoji).font(.system(size: 12)).frame(width: 20, height: 20).background(account.accentColor, in: Circle())
      }
    }
    .frame(width: 20, height: 20)
    .task(id: account.ens) {
      resolvedAvatar = nil
      guard account.avatarURL == nil, let name = account.ens,
            let record = try? await EnsResolver().text(forName: name, key: "avatar") else { return }
      resolvedAvatar = try? await EnsResolver().imageURL(record: record)
    }
  }
}

private struct SettingsCheckmarkCircled: View {
  var body: some View {
    ZStack {
      Circle().fill(RColor.Legacy.appleBlue)
      Path { path in
        path.move(to: CGPoint(x: 8.4843, y: 16.0134))
        path.addCurve(to: CGPoint(x: 9.57904, y: 16.5815), control1: CGPoint(x: 8.80009, y: 16.3816), control2: CGPoint(x: 9.14746, y: 16.5815))
        path.addCurve(to: CGPoint(x: 10.6422, y: 15.9818), control1: CGPoint(x: 10.0001, y: 16.5815), control2: CGPoint(x: 10.379, y: 16.3711))
        path.addLine(to: CGPoint(x: 15.979, y: 7.75418))
        path.addCurve(to: CGPoint(x: 16.2633, y: 6.96508), control1: CGPoint(x: 16.1369, y: 7.50167), control2: CGPoint(x: 16.2633, y: 7.21759))
        path.addCurve(to: CGPoint(x: 15.1369, y: 5.94452), control1: CGPoint(x: 16.2633, y: 6.35485), control2: CGPoint(x: 15.7159, y: 5.94452))
        path.addCurve(to: CGPoint(x: 14.1896, y: 6.55475), control1: CGPoint(x: 14.7685, y: 5.94452), control2: CGPoint(x: 14.4422, y: 6.14442))
        path.addLine(to: CGPoint(x: 9.54746, y: 13.9407))
        path.addLine(to: CGPoint(x: 7.13693, y: 10.9526))
        path.addCurve(to: CGPoint(x: 6.22115, y: 10.4792), control1: CGPoint(x: 6.86325, y: 10.6265), control2: CGPoint(x: 6.57904, y: 10.4792))
        path.addCurve(to: CGPoint(x: 5.14746, y: 11.5629), control1: CGPoint(x: 5.63167, y: 10.4792), control2: CGPoint(x: 5.14746, y: 10.9526))
        path.addCurve(to: CGPoint(x: 5.46325, y: 12.373), control1: CGPoint(x: 5.14746, y: 11.847), control2: CGPoint(x: 5.2422, y: 12.1205))
        path.closeSubpath()
      }.fill(.white)
    }.frame(width: 22, height: 22)
  }
}
