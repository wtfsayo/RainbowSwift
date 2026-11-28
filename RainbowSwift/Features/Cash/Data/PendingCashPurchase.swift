// Port of src/features/cash/utils/buildCashPurchaseTransaction.ts
import Foundation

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

  private var contract: String {
    chainID == 8453 ? "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913" : "0x75faf114eafb1bdbe2f0316df893fd58ce46aa4d"
  }
  private var network: String { chainID == 8453 ? "base" : "arbitrumSepolia" }
  private var iconURL: URL? {
    URL(string: "https://rainbowme-res.cloudinary.com/image/upload/assets/\(network)/\(contract).png")
  }

  var description: String? {
    guard let fiatAmount else { return nil }
    let symbol = NativeCurrency.all.first { $0.code == fiatCurrency }?.symbol ?? ""
    return symbol + fiatAmount
  }

  var toastTransaction: PendingSend {
    let amount = Decimal(string: cryptoAmount, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    return PendingSend(hash: hash, from: walletAddress, to: walletAddress, contract: contract,
                       amountUnits: NSDecimalNumber(decimal: amount * 1_000_000).stringValue,
                       gasLimit: nil, nonce: nil, chainID: chainID, symbol: "USDC", assetName: description ?? "USD Coin",
                       iconURL: iconURL, decimals: 6, createdAt: createdAt, action: "purchase",
                       resolution: resolution, resolvedAt: resolvedAt)
  }

  var platformTransaction: PlatformTransaction? {
    guard let amount = Decimal(string: cryptoAmount, locale: Locale(identifier: "en_US_POSIX")), amount > 0 else { return nil }
    let units = NSDecimalNumber(decimal: amount * 1_000_000).stringValue
    let timestamp = ISO8601DateFormatter().string(from: resolvedAt ?? createdAt)
    let asset: [String: Any] = ["assetCode": contract, "address": contract, "chainId": chainID, "decimals": 6,
                                "name": "USD Coin", "network": network, "symbol": "USDC", "type": "token",
                                "iconUrl": iconURL?.absoluteString ?? "", "price": ["value": 1]]
    let change: [String: Any] = ["asset": asset, "direction": "in", "addressTo": walletAddress, "quantity": units, "value": units]
    let object: [String: Any] = ["id": id, "type": "transaction", "chainId": chainID, "network": network,
                                 "minedAt": timestamp, "status": resolution ?? "pending", "hash": hash.lowercased(),
                                 "direction": "in", "addressTo": walletAddress, "changes": [change], "meta": ["type": "purchase"]]
    guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
    return try? JSONDecoder().decode(PlatformTransaction.self, from: data)
  }
}

enum PendingCashPurchaseStore {
  private static let key = "rainbow.pendingCashPurchases"
  static func forAddress(_ address: String) -> [PendingCashPurchase] {
    records().filter { $0.walletAddress.caseInsensitiveCompare(address) == .orderedSame }
  }
  static func find(id: String) -> PendingCashPurchase? { records().first { $0.id == id } }
  static func save(_ purchase: PendingCashPurchase) {
    var all = records().filter { $0.id != purchase.id }
    all.append(purchase)
    if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
  }
  static func remove(_ purchase: PendingCashPurchase) {
    let all = records().filter { $0.id != purchase.id }
    if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
  }
  private static func records() -> [PendingCashPurchase] {
    guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([PendingCashPurchase].self, from: data)) ?? []
  }
}

