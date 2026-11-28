import SwiftUI

struct Preference<Value> {
  let key: String
  let defaultValue: Value

  var value: Value { value(in: .standard) }
  func value(in defaults: UserDefaults) -> Value { defaults.object(forKey: key) as? Value ?? defaultValue }
  /// UserDefaults cannot store `nil`; writing an empty optional removes the key.
  func set(_ value: Value, in defaults: UserDefaults = .standard) {
    let mirror = Mirror(reflecting: value)
    if mirror.displayStyle == .optional, mirror.children.isEmpty {
      defaults.removeObject(forKey: key)
    } else {
      defaults.set(value, forKey: key)
    }
  }
  func remove(in defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}

extension Preference where Value == String {
  static var nativeCurrency: Self { Self(key: "nativeCurrency", defaultValue: "USD") }
  static var theme: Self { Self(key: "theme", defaultValue: "system") }
  static var rainbowFcmToken: Self { Self(key: "rainbowFcmToken", defaultValue: "") }
  static var candleResolution: Self { Self(key: "chartSettings.candleResolution", defaultValue: "RESOLUTION_60_MIN") }
  static var language: Self { Self(key: "language", defaultValue: "en_US") }
  static var perpsMarketSortOrder: Self { Self(key: "perpsMarketSortOrder", defaultValue: "") }
}

extension Preference where Value == String? {
  static var remoteConfigVersion: Self { Self(key: "remoteConfig.version", defaultValue: nil) }
  static var remoteConfigETag: Self { Self(key: "remoteConfig.etag", defaultValue: nil) }
  static var remoteConfigTemplateVersion: Self { Self(key: "remoteConfig.templateVersion", defaultValue: nil) }
  static var cashUserID: Self { Self(key: "cash.account.userID", defaultValue: nil) }
  static var cashLastUsedCardID: Self { Self(key: "cash.account.lastUsedCardID", defaultValue: nil) }
  static var selectedAccountID: Self { Self(key: "selectedAccountID", defaultValue: nil) }
}

extension Preference where Value == Data? {
  static var remoteConfigInstallation: Self { Self(key: "remoteConfig.installation", defaultValue: nil) }
  static var browserOpenTabs: Self { Self(key: "browserOpenTabs", defaultValue: nil) }
  static var cashPendingOrder: Self { Self(key: "cash.buyOrder.pending", defaultValue: nil) }
  static var pendingCashPurchases: Self { Self(key: "rainbow.pendingCashPurchases", defaultValue: nil) }
  static var wallets: Self { Self(key: "wallets", defaultValue: nil) }
  static var discoverSurface: Self { Self(key: "discover.surface.v1", defaultValue: nil) }
  static var pinnedWallets: Self { Self(key: "pinnedWallets", defaultValue: nil) }
  static var currencyConversion: Self { Self(key: "currencyConversionStore", defaultValue: nil) }
  static var recentSwaps: Self { Self(key: "recentSwaps", defaultValue: nil) }
  static var browserFavorites: Self { Self(key: "browserFavorites", defaultValue: nil) }
  static var browserRecents: Self { Self(key: "browserRecents", defaultValue: nil) }
}

extension Preference where Value == [String: String]? {
  static var remoteConfigEntries: Self { Self(key: "remoteConfig.entries", defaultValue: nil) }
}

extension Preference where Value == Int {
  static var timesPromptedForBackup: Self { Self(key: "timesPromptedForBackup", defaultValue: 0) }
  static var preferredSwapNetwork: Self { Self(key: "swaps.preferredNetwork", defaultValue: 0) }
  static var polymarketWithdrawalChain: Self { Self(key: "polymarketWithdrawal-withdrawalStore.selectedChainId", defaultValue: 0) }
}

extension Preference where Value == Double {
  static var lastBackupPromptAt: Self { Self(key: "lastBackupPromptAt", defaultValue: 0) }
  static var remoteConfigLastFetch: Self { Self(key: "remoteConfig.lastFetch", defaultValue: 0) }
  static var browserScreenshotLastCleanup: Self { Self(key: "browserScreenshotLastCleanup", defaultValue: 0) }
  static var customizeNetworksBannerDismissedAt: Self { Self(key: "customizeNetworksBannerDismissedAt", defaultValue: 0) }
  static func airdropClaimed(_ address: String, _ id: String) -> Self { Self(key: "airdrop-claimed-\(address.lowercased())-\(id)", defaultValue: 0) }
}

extension Preference where Value == [Int] {
  static var networkSelectorPinned: Self { Self(key: "networkSelectorPinned", defaultValue: [8453, 1, 10, 42161, 137]) }
}

extension Preference where Value == [String] {
  static func pinnedCoins(_ address: String) -> Self { Self(key: "pinned-coins-obj-" + address, defaultValue: []) }
  static func openCollections(_ address: String) -> Self { Self(key: "open-collections_" + address.lowercased(), defaultValue: ["showcase"]) }
  static var delegationDisabledAddresses: Self { Self(key: "delegationStatus.disabledAddresses", defaultValue: []) }
  static func hiddenCoins(_ address: String) -> Self { Self(key: "hidden-coins-" + address, defaultValue: []) }
}

extension Preference where Value == [String: Bool] {
  static var globalNotificationSettings: Self { Self(key: "globalNotificationSettings", defaultValue: [:]) }
}

extension Preference where Value == [String: String] {
  static var browserPanelAddresses: Self { Self(key: "browserPanelAddresses", defaultValue: [:]) }
}

extension Preference where Value == [Double] {
  static var reviewPromptTimestamps: Self { Self(key: "review.promptTimestamps", defaultValue: []) }
}

extension Preference where Value == [String: Any] {
  static var preferredGasSpeed: Self { Self(key: "preferred gas speed", defaultValue: [:]) }
  static var dappOriginChains: Self { Self(key: "dappOriginChains", defaultValue: [:]) }
}

extension Preference where Value == Bool {
  static var hasShownNotificationPermissionScreen: Self { Self(key: "hasShownNotificationPermissionScreen", defaultValue: false) }
  static func unlockedAppIcon(_ id: String) -> Self { Self(key: "unlockableAppIcons.\(id)", defaultValue: false) }
  static var connectedToAnvil: Self { Self(key: "connectedToAnvil", defaultValue: false) }
  static var showCandles: Self { Self(key: "chartSettings.showCandles", defaultValue: true) }
  static var changeWalletEditHint: Self { Self(key: "changeWallet.hasShownEditHintTooltip", defaultValue: false) }
  static var hasSeenPerpsExplainSheet: Self { Self(key: "hasSeenPerpsExplainSheet", defaultValue: false) }
  static var dismissedPerpsFeatureCard: Self { Self(key: "dismissed-perps-feature-card", defaultValue: false) }
  static var perpsIndicators: Self { Self(key: "chartSettings.perpsIndicators", defaultValue: true) }
  static var doNotTrack: Self { Self(key: "doNotTrack", defaultValue: false) }
  static var ownerNotifications: Self { Self(key: "notificationGroup.owner", defaultValue: true) }
  static var watcherNotifications: Self { Self(key: "notificationGroup.watcher", defaultValue: false) }
  static var swapDegenMode: Self { Self(key: "swaps.degenMode", defaultValue: true) }
  static var dismissedRnbwFeatureCard: Self { Self(key: "dismissed-rnbw-feature-card", defaultValue: false) }
  static var developerEnabled: Self {
    #if DEBUG
    Self(key: "dev_section_enabled", defaultValue: !AppEnvironment.isTest)
    #else
    Self(key: "dev_section_enabled", defaultValue: false)
    #endif
  }
  static var isTest: Self { Self(key: "IS_TEST", defaultValue: false) }
  static func manualBackup(_ id: UUID) -> Self { Self(key: "manualBackup.\(id.uuidString)", defaultValue: false) }
  static func rewardsAirdropFlow(_ address: String) -> Self { Self(key: "rnbwRewardsAirdropFlow." + address.lowercased(), defaultValue: false) }
  static func positionsOpen(_ address: String) -> Self { Self(key: "positions-open-" + address, defaultValue: false) }
  static func claimablesOpen(_ address: String) -> Self { Self(key: "claimables-open-" + address, defaultValue: false) }
  static func ensReverse(_ id: UUID) -> Self { Self(key: "ens.reverse.\(id.uuidString)", defaultValue: false) }
  static func ensRecordsApplied(_ id: UUID) -> Self { Self(key: "ens.records.applied.\(id.uuidString)", defaultValue: false) }
  static var notificationPending: Self { Self(key: "onboarding.notification.pending", defaultValue: false) }
  static func experimental(_ flag: ExperimentalFlags.Flag) -> Self {
    Self(key: flag.key, defaultValue: flag.defaultValue)
  }
}

extension AppStorage where Value == String {
  init(_ preference: Preference<String>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}

extension AppStorage where Value == Bool {
  init(_ preference: Preference<Bool>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}

extension AppStorage where Value == Int {
  init(_ preference: Preference<Int>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}
