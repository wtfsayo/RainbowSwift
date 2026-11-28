// Port of src/features/cash/services/walletLinkService.ts
import Foundation

// Port of src/features/cash/services/walletLinkService.ts:32-70.
@MainActor
struct CashWalletLink {
  let walletService: WalletService
  private let ramp = CashRampClient()

  init(walletService: WalletService) { self.walletService = walletService }

  // RN features/cash/services/walletLinkService.ts:38 treats test wallets as linked.
  func isLinked(address: String) async throws -> Bool {
    if CashTestMode.enabled { return true }
    let token = try await CashAuthentication.shared.accessToken()
    let wallets = try await ramp.wallets(token: token)
    return wallets.contains { $0.address.lowercased() == address.lowercased() }
  }
  func link(address: String) async throws {
    guard let userID = CashAccountStore.shared.userID else { throw CashAuthentication.AuthenticationError.noAccount }
    let token = try await CashAuthentication.shared.accessToken()
    let address = address.lowercased()
    let timestamp = String(Int(Date().timeIntervalSince1970))
    let message = "rainbow/\(userID)/link-wallet/\(address)/\(timestamp)"
    let signature = try await walletService.signPersonalMessage(Data(message.utf8))
    _ = try await ramp.linkWallet(token: token, address: address, signature: .init(hexSignature: signature, timestamp: timestamp))
  }
}
