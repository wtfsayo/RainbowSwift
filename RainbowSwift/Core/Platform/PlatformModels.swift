import Foundation

// Wire models for Rainbow's platform API (platform.p.rainbow.me/v1).
// Sources: src/state/assets/types.ts (GetAssetsResponse, UserAsset, Asset) and
// src/features/positions/types/generated/transaction/transaction.ts (ListTransactionsResponse, Transaction).
// The JSON is protobuf-JSON: int64 fields (tx chainId, blockNumber, nonce) arrive as strings,
// empty fields are omitted, timestamps are RFC 3339 strings. Fixtures: UnitTests/Fixtures/*.json.

// MARK: - Assets

struct GetAssetsResponse: Decodable {
  struct Metadata: Decodable {
    let requestId: String?
    let currency: String?
    let success: Bool?
    let chainIdsWithErrors: [LossyInt]?
  }

  struct ChainError: Decodable {
    let chainId: LossyInt?
    let error: String?
  }

  let metadata: Metadata?
  /// Keyed by asset unique id. Absent when the server has nothing for the address.
  let result: [String: UserAsset]?
  let errors: [ChainError]?

  private enum CodingKeys: String, CodingKey { case metadata, result, errors }
  private struct AssetKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    metadata = try container.decodeIfPresent(Metadata.self, forKey: .metadata)
    errors = try container.decodeIfPresent([ChainError].self, forKey: .errors)
    if container.contains(.result), try !container.decodeNil(forKey: .result) {
      let assets = try container.nestedContainer(keyedBy: AssetKey.self, forKey: .result)
      var decoded: [String: UserAsset] = [:]
      decoded.reserveCapacity(assets.allKeys.count)
      for key in assets.allKeys {
        do { decoded[key.stringValue] = try assets.decode(UserAsset.self, forKey: key) }
        catch { Log.error("[assets]: Failed to decode asset \(key.stringValue): \(error)") }
      }
      result = decoded
    } else {
      result = nil
    }
  }
}

struct UserAsset: Decodable {
  let asset: PlatformAsset
  /// Raw integer amount in the asset's smallest unit.
  let quantity: String
  let updatedAt: String?
  /// Native-currency value of the whole balance, decimal string.
  let value: String
  let smallBalance: Bool?
}

struct PlatformAsset: Codable {
  struct Colors: Codable, Hashable {
    let primary: String?
    let fallback: String?
    let shadow: String?
  }

  struct Price: Codable, Hashable {
    let value: Double?
    let changedAt: String?
    let relativeChange24h: Double?
  }

  struct NetworkAddress: Codable, Hashable {
    let address: String
    let decimals: Int?
  }

  let address: String
  let chainId: LossyInt
  let name: String
  let symbol: String
  let decimals: Int?
  let type: String?
  let iconUrl: String?
  let network: String?
  let verified: Bool?
  let transferable: Bool?
  let probableSpam: Bool?
  let mainnetAddress: String?
  let colors: Colors?
  let price: Price?
  let networks: [String: NetworkAddress]?
  var creationDate: String? = nil
}

// MARK: - Transactions

struct ListTransactionsResponse: Codable {
  struct Pagination: Codable {
    let cursor: String?
  }

  let result: [PlatformTransaction]?
  let pagination: Pagination?
  let errors: [String]?
}

struct PlatformTransaction: Codable, Identifiable {
  let id: String
  let type: String
  let chainId: LossyInt
  let network: String?
  let blockNumber: LossyInt?
  let minedAt: String?
  let status: String
  let hash: String
  let direction: String?
  let addressFrom: String?
  let addressTo: String?
  let nonce: LossyInt?
  let changes: [Change]?
  let fee: Fee?
  let balance: TransactionBalance?
  let meta: Meta?

  struct Change: Codable {
    let asset: ChangeAsset?
    let direction: String?
    let addressFrom: String?
    let addressTo: String?
    let price: String?
    let quantity: String?
    let value: String?
  }

  struct TransactionBalance: Codable {
    let display: String?
  }

  struct ChangeAsset: Codable {
    let assetCode: String?
    let address: String?
    let chainId: LossyInt?
    let decimals: Int?
    let iconUrl: String?
    let imageUrl: String?
    let color: String?
    let name: String?
    let network: String?
    let symbol: String?
    let type: String?
    let verified: Bool?
    let tokenId: String?
    let colors: PlatformAsset.Colors?
    let balance: AssetBalance?
    let price: ChangePrice?
  }

  struct AssetBalance: Codable {
    let amount: String?
  }

  struct ChangePrice: Codable {
    let value: LossyDouble?
    let changedAt: String?
  }

  struct Fee: Codable {
    let value: String?
    let price: String?
  }

  struct Meta: Codable {
    let action: String?
    let contractName: String?
    let contractIconUrl: String?
    let explorerLabel: String?
    let explorerUrl: String?
    let quantity: String?
    let approvalTo: String?
    let type: String?
    let subType: String?
    let asset: ChangeAsset?
  }
}

// MARK: - Lossy numerics (protobuf int64/float may be encoded as JSON strings)

struct LossyInt: Codable, Hashable {
  let value: Int

  init(_ value: Int) { self.value = value }

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let i = try? c.decode(Int.self) { value = i; return }
    if let s = try? c.decode(String.self), let i = Int(s) { value = i; return }
    throw DecodingError.dataCorruptedError(in: c, debugDescription: "expected int or numeric string")
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(value)
  }
}

struct LossyDouble: Codable, Hashable {
  let value: Double

  init(_ value: Double) { self.value = value }

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if let d = try? c.decode(Double.self) { value = d; return }
    if let s = try? c.decode(String.self), let d = Double(s) { value = d; return }
    throw DecodingError.dataCorruptedError(in: c, debugDescription: "expected number or numeric string")
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(value)
  }
}
