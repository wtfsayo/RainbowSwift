// Port of src/features/cash/utils/buildCashPurchaseTransaction.ts
import Foundation

// RN constants.ts:32-45 pins the two USDC deployments; testnets need not appear in the catalogue.
enum CashPurchaseNetwork {
  case base, arbitrumSepolia

  init?(wireName: String) {
    switch wireName {
    case "NETWORK_BASE": self = .base
    case "NETWORK_ARBITRUM_TESTNET": self = .arbitrumSepolia
    default: return nil
    }
  }
  init?(chainID: Int) {
    switch chainID {
    case 8453: self = .base
    case 421614: self = .arbitrumSepolia
    default: return nil
    }
  }
  var chainID: Int {
    switch self { case .base: 8453; case .arbitrumSepolia: 421614 }
  }
  var name: String {
    BackendNetworksStore.resolve(String(chainID))?.name ?? (self == .base ? "base" : "arbitrumSepolia")
  }
  var contract: String {
    switch self {
    case .base: "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"
    case .arbitrumSepolia: "0x75faf114eafb1bdbe2f0316df893fd58ce46aa4d"
    }
  }
}

// Port of src/features/cash/utils/buildCashPurchaseTransaction.ts:12-68.
struct PendingCashPurchase: Codable, Identifiable {
  let hash: String
  let walletAddress: String
  let cryptoAmount: String
  let fiatAmount: String?
  let fiatCurrency: String?
  let chainID: Int
  let createdAt: Date
  var resolution: String?
  var resolvedAt: Date?
  var id: String { "\(chainID)-\(hash.lowercased())" }

  private var purchaseNetwork: CashPurchaseNetwork? { CashPurchaseNetwork(chainID: chainID) }
  private var iconURL: URL? {
    guard let network = purchaseNetwork else { return nil }
    return URL(string: "https://rainbowme-res.cloudinary.com/image/upload/assets/\(network.name)/\(network.contract).png")
  }

  var description: String? {
    guard let fiatAmount else { return nil }
    let symbol = NativeCurrency.all.first { $0.code == fiatCurrency }?.symbol ?? ""
    return symbol + fiatAmount
  }

  var toastTransaction: PendingSend? {
    guard let network = purchaseNetwork else { return nil }
    let amount = Decimal(string: cryptoAmount, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    return PendingSend(hash: hash, from: walletAddress, to: walletAddress, contract: network.contract,
                       amountUnits: NSDecimalNumber(decimal: amount * 1_000_000).stringValue,
                       gasLimit: nil, nonce: nil, chainID: chainID, symbol: "USDC", assetName: description ?? "USD Coin",
                       iconURL: iconURL, decimals: 6, createdAt: createdAt, action: "purchase",
                       resolution: resolution, resolvedAt: resolvedAt)
  }

  var platformTransaction: PlatformTransaction? {
    guard let network = purchaseNetwork, let amount = Decimal(string: cryptoAmount, locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { return nil }
    let units = NSDecimalNumber(decimal: amount * 1_000_000).stringValue
    let timestamp = ISO8601DateFormatter().string(from: resolvedAt ?? createdAt)
    let asset = PlatformTransaction.ChangeAsset(assetCode: network.contract, address: network.contract, chainId: LossyInt(chainID),
      decimals: 6, iconUrl: iconURL?.absoluteString ?? "", imageUrl: nil, color: nil, name: "USD Coin",
      network: network.name, symbol: "USDC", type: "token", verified: nil, tokenId: nil, colors: nil, balance: nil,
      price: PlatformTransaction.ChangePrice(value: LossyDouble(1), changedAt: nil))
    let change = PlatformTransaction.Change(asset: asset, direction: "in", addressFrom: nil,
      addressTo: walletAddress, price: nil, quantity: units, value: units)
    let meta = PlatformTransaction.Meta(action: nil, contractName: nil, contractIconUrl: nil, explorerLabel: nil,
      explorerUrl: nil, quantity: nil, approvalTo: nil, type: "purchase", subType: nil, asset: nil)
    return PlatformTransaction(id: id, type: "transaction", chainId: LossyInt(chainID), network: network.name,
      blockNumber: nil, minedAt: timestamp, status: resolution ?? "pending", hash: hash.lowercased(),
      direction: "in", addressFrom: nil, addressTo: walletAddress, nonce: nil, changes: [change],
      fee: nil, balance: nil, meta: meta)
  }
}


