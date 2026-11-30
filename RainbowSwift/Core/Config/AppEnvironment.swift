import Foundation

extension Preference where Value == Bool {
  static var isTest: Self { Self(key: "IS_TEST", defaultValue: false) }
}

extension Preference where Value == String? {
  /// Test builds only: `-HL_API_BASE <url>` routes Hyperliquid info/exchange to the e2e emulator.
  static var hyperliquidAPIBase: Self { Self(key: "HL_API_BASE", defaultValue: nil) }
  /// Test builds only: `-PLATFORM_API_BASE <url>` routes the Rainbow platform API through the e2e proxy.
  static var platformAPIBase: Self { Self(key: "PLATFORM_API_BASE", defaultValue: nil) }
}

enum AppEnvironment {
  static let isTest = Preference<Bool>.isTest.value

  /// @nktkas/hyperliquid HttpTransport's mainnet API; e2e runs may point it at a local emulator.
  static let hyperliquidAPIBase = (isTest ? Preference<String?>.hyperliquidAPIBase.value : nil) ?? "https://api.hyperliquid.xyz"
  /// Env.platformBaseURL override for e2e runs (nil outside test builds).
  static let platformAPIBase = isTest ? Preference<String?>.platformAPIBase.value : nil

  /// RN env.ts IS_STORE_INSTALL + ios/AppInstallInfo.swift: dev builds, simulators and builds carrying an
  /// embedded.mobileprovision (local/ad-hoc) are never store installs; otherwise TestFlight's sandboxReceipt is not.
  static let isStoreInstall: Bool = {
    #if DEBUG
    return false
    #elseif targetEnvironment(simulator)
    return false
    #else
    if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil { return false }
    guard let receipt = Bundle.main.appStoreReceiptURL else { return true }
    return receipt.lastPathComponent != "sandboxReceipt"
    #endif
  }()
}
