import Foundation
import SwiftUI
import WalletCore

// MARK: - Domain models

struct TokenAsset: Identifiable, Hashable {
  let id: String
  let symbol: String
  let name: String
  let address: String? // nil = native
  let decimals: Int
  let balance: Double // human units
  let price: Double
  let priceChange24h: Double

  var value: Double { balance * price }

  /// Stand-in for Rainbow's `icon_url` (backend-provided): TrustWallet asset CDN,
  /// which keys contract directories by checksummed address.
  var iconURL: URL? {
    let base = "https://raw.githubusercontent.com/trustwallet/assets/master/blockchains/ethereum"
    if let address { return URL(string: "\(base)/assets/\(address)/logo.png") }
    return URL(string: "\(base)/info/logo.png")
  }
}

/// Rainbow account profile: label/ens/colorIndex/emoji as stored by initializeWalletProfilePreference.
struct Account: Identifiable, Hashable {
  let id: UUID
  var label: String?
  var ens: String?
  var address: String
  var colorIndex: Int
  var emoji: String

  init(address: String, label: String? = nil, ens: String? = nil) {
    self.id = UUID()
    self.address = address
    self.label = label
    self.ens = ens
    self.colorIndex = AccountProfile.addressHashedColorIndex(address)
    self.emoji = AccountProfile.addressHashedEmoji(address)
  }

  /// `useAccountAccentColor().accentColor` — avatarBackgrounds[accountColor].
  /// Dark-mode highContrastAccentColor is identical for every avatar color (verified with chroma-js 2.1.0).
  var accentColor: Color { RColor.avatarPalette[colorIndex % RColor.avatarPalette.count] }

  /// ProfileNameRow name.
  var displayName: String { AccountProfile.displayName(address: address, label: label, ens: ens) }
}

// MARK: - App model

@Observable
final class AppModel {
  var account: Account?
  var tokens: [TokenAsset] = []

  /// Live network state (Sepolia only).
  var networkBalance: Double?
  var isNetworkLoading = false
  var networkError: String?
  var lastTxHash: String?

  private let walletService = WalletService.shared
  private let rpc = EthereumRPC.sepolia

  /// Mainnet ETH price + 24h change (CoinGecko), used to value the Sepolia balance.
  private(set) var ethPrice: Double = 0
  private(set) var ethChange24h: Double?

  /// The live ETH row as a TokenAsset.
  var ethAsset: TokenAsset {
    TokenAsset(id: "eth", symbol: "ETH", name: "Ethereum", address: nil, decimals: 18,
               balance: networkBalance ?? 0, price: ethPrice, priceChange24h: ethChange24h ?? 0)
  }

  /// True once onboarding finishes; RootView switches to the wallet UI.
  var onboardingComplete = false

  var hasWallet: Bool { account != nil }

  var portfolioValue: Double {
    ethAsset.value + tokens.map(\.value).reduce(0, +)
  }

  // MARK: Wallet lifecycle (real BIP39 via WalletCore)

  func createWallet() throws {
    let wallet = try walletService.createWallet()
    let address = try walletService.ethereumAddress(wallet: wallet)
    account = Account(address: address)
    tokens = []
    Task { await refreshNetworkState() }
  }

  /// The freshly generated mnemonic, for the backup-reveal screen.
  var currentMnemonic: String {
    walletService.wallet?.mnemonic ?? ""
  }

  func importWallet(mnemonic: String) throws {
    let wallet = try walletService.importWallet(mnemonic: mnemonic)
    let address = try walletService.ethereumAddress(wallet: wallet)
    account = Account(address: address)
    tokens = []
    Task { await refreshNetworkState() }
  }

  func completeOnboarding() {
    onboardingComplete = true
  }

  func reset() {
    walletService.clear()
    onboardingComplete = false
    account = nil
    tokens = []
    networkBalance = nil
    networkError = nil
    lastTxHash = nil
  }

  // MARK: Live network state

  @MainActor
  func refreshNetworkState() async {
    guard let account else { return }
    isNetworkLoading = true
    networkError = nil
    defer { isNetworkLoading = false }

    do {
      async let balance = rpc.ethBalance(address: account.address)
      async let quote = fetchEthQuote()
      networkBalance = try await balance
      if let q = try await quote {
        ethPrice = q.usd
        ethChange24h = q.usd_24h_change
      }
    } catch {
      networkError = error.localizedDescription
    }
  }

  private struct EthQuote: Decodable {
    let usd: Double
    let usd_24h_change: Double?
  }

  /// CoinGecko simple price with 24h change (no key needed).
  private func fetchEthQuote() async throws -> EthQuote? {
    guard let url = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=ethereum&vs_currencies=usd&include_24hr_change=true") else { return nil }
    var request = URLRequest(url: url)
    request.timeoutInterval = 10
    let (data, _) = try await URLSession.shared.data(for: request)
    struct Response: Decodable { let ethereum: EthQuote }
    return try? JSONDecoder().decode(Response.self, from: data).ethereum
  }

  // MARK: Fees

  struct FeeQuote {
    let ether: Double
    let usd: Double
  }

  /// Native transfer fee: live gas price × 21,000 gas, valued at the mainnet ETH price.
  @MainActor
  func estimateTransferFee() async throws -> FeeQuote {
    let gwei = try await rpc.gasPriceGwei()
    let ether = gwei * 21_000 / 1e9
    return FeeQuote(ether: ether, usd: ether * ethPrice)
  }

  // MARK: Real send (Sepolia only)

  @MainActor
  func sendEth(to address: String, amountEther: Double) async throws -> String {
    guard let account else { throw WalletError.noWallet }
    let nonce = try await rpc.ethNonce(address: account.address)
    let gasGwei = try await rpc.gasPriceGwei()
    let chainId = try await rpc.chainID()

    let signed = try walletService.signEthTransfer(
      toAddress: address,
      amountEther: amountEther,
      gasPriceGwei: gasGwei,
      nonce: nonce,
      chainId: chainId
    )
    let hash = try await rpc.sendRawTransaction(signedHex: signed)
    lastTxHash = hash
    await refreshNetworkState()
    return hash
  }
}
