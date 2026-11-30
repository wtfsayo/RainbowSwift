import Foundation

extension Preference where Value == Bool {
  static var isTest: Self { Self(key: "IS_TEST", defaultValue: false) }
}

extension Preference where Value == String? {
  static var emuProxy: Self { Self(key: "EMU_PROXY", defaultValue: nil) }
}

enum AppEnvironment {
  static let isTest = Preference<Bool>.isTest.value

  static let emuProxy = isTest ? Preference<String?>.emuProxy.value : nil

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
