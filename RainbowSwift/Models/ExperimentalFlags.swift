import Foundation

enum ExperimentalFlags {
  enum Flag: String, CaseIterable, Identifiable {
    case hardwareWallets = "Hardware Wallets", l2Transactions = "L2 Transactions", languageSettings = "languageSettings"
    case notifications = "Notifications", profiles = "ENS Profiles", reviewAndroid = "reviewAndroid"
    case opRewards = "$OP Rewards", defiPositions = "Defi Positions", dappBrowser = "Dapp Browser"
    case degenMode = "Degen Mode", featuredResults = "Featured Results", claimables = "Claimables"
    case nftsEnabled = "Nfts Enabled", performanceToast = "Performance Toast", rainbowCoinEffect = "Rainbow Coin Effect"
    case princeOfTheHill = "Prince of the Hill", lazyTabs = "Lazy Tabs", sideDrawer = "Side Drawer"
    case candlestickCharts = "Candlestick Charts", candlestickDataMonitor = "Candlestick Data Monitor"
    case rainbowToasts = "Rainbow Toasts", perps = "Perps", defiPositionsThresholdFilter = "DeFi Minimum Value Filter"
    case polymarket = "Polymarket", cash = "Cash", cashBalance = "Cash Balance"
    case rnbwRewards = "RNBW Rewards", rnbwMembership = "RNBW Membership", delegation = "7702 Delegation"
    case goRelayBackend = "Go Relay Backend", solana = "Solana", spotPnl = "Spot P&L"
    case topHolders = "Top Holders", tokenSearchV2 = "Token Search V2"

    var id: String { rawValue }
    var key: String { "experimental.\(rawValue)" }
    var visible: Bool { self != .reviewAndroid }
    var needsRestart: Bool { [.l2Transactions, .notifications, .lazyTabs, .sideDrawer, .goRelayBackend].contains(self) }
    var defaultValue: Bool {
      switch self {
      case .hardwareWallets, .l2Transactions, .languageSettings, .notifications, .profiles,
           .defiPositions, .defiPositionsThresholdFilter, .goRelayBackend: true
      case .dappBrowser, .nftsEnabled: AppEnvironment.isTest
      case .candlestickCharts: true
      default: false
      }
    }
  }

  static func isOn(_ flag: Flag) -> Bool {
    let defaults = UserDefaults.standard
    return defaults.object(forKey: flag.key) as? Bool ?? flag.defaultValue
  }

  static func set(_ flag: Flag, to value: Bool) {
    UserDefaults.standard.set(value, forKey: flag.key)
  }
}

enum RemoteConfigDefaults {
  static let dappBrowser = true
  static let discover = true
  static let perps = true
  static let polymarket = true
  static let rnbwRewards = false
  static let rnbwMembership = false
  static let swaggEnabled = true
  static let f2cEnabled = true
}
