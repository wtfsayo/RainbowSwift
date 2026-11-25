import Foundation
@testable import RainbowSwift

/// XCTest instantiates the bundle's NSPrincipalClass once before any test runs. Signing tests go through
/// `WalletService.shared`; give it the no-passcode branch so they never wait on a system authentication prompt.
@objc(RainbowSwiftTestsPrincipal)
final class TestBundlePrincipal: NSObject {
  override init() {
    super.init()
    WalletService.shared = WalletService(authenticate: { nil })
  }
}
