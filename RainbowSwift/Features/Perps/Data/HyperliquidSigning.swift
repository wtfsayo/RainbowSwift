// Port of src/features/perps/services/hyperliquid-exchange-client.ts
// and @nktkas/hyperliquid 0.32.2 signing/mod.js.
import Foundation
import WalletCore

/// A map is represented as an ordered sequence because Hyperliquid hashes MessagePack bytes.
indirect enum HyperliquidValue {
  case null
  case bool(Bool)
  case uint(UInt64)
  case string(String)
  case array([HyperliquidValue])
  case map([(String, HyperliquidValue)])

  var json: Any {
    switch self {
    case .null: return NSNull()
    case .bool(let value): return value
    case .uint(let value): return value
    case .string(let value): return value
    case .array(let values): return values.map(\.json)
    case .map(let fields): return Dictionary(uniqueKeysWithValues: fields.map { ($0.0, $0.1.json) })
    }
  }
}

enum HyperliquidSigning {
  enum Error: Swift.Error { case sizeOverflow, invalidAddress, invalidSignature }

  private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
    var bigEndian = value.bigEndian
    withUnsafeBytes(of: &bigEndian) { data.append(contentsOf: $0) }
  }

  private static func header(_ count: Int, fixLimit: Int, fixBase: UInt8, marker16: UInt8, marker32: UInt8, into data: inout Data) throws {
    guard count >= 0, let count32 = UInt32(exactly: count) else { throw Error.sizeOverflow }
    if count < fixLimit { data.append(fixBase | UInt8(count)) }
    else if count <= Int(UInt16.max) { data.append(marker16); append(UInt16(count), to: &data) }
    else { data.append(marker32); append(count32, to: &data) }
  }

  static func messagePack(_ value: HyperliquidValue) throws -> Data {
    var data = Data()
    try encode(value, into: &data)
    return data
  }

  private static func encode(_ value: HyperliquidValue, into data: inout Data) throws {
    switch value {
    case .null: data.append(0xc0)
    case .bool(let b): data.append(b ? 0xc3 : 0xc2)
    case .uint(let n):
      if n <= 0x7f { data.append(UInt8(n)) }
      else if n <= 0xff { data.append(0xcc); append(UInt8(n), to: &data) }
      else if n <= 0xffff { data.append(0xcd); append(UInt16(n), to: &data) }
      else if n <= 0xffffffff { data.append(0xce); append(UInt32(n), to: &data) }
      else { data.append(0xcf); append(n, to: &data) }
    case .string(let text):
      let bytes = Data(text.utf8)
      guard let count = UInt32(exactly: bytes.count) else { throw Error.sizeOverflow }
      if count < 32 { data.append(0xa0 | UInt8(count)) }
      else if count <= 255 { data.append(0xd9); append(UInt8(count), to: &data) }
      else if count <= 65535 { data.append(0xda); append(UInt16(count), to: &data) }
      else { data.append(0xdb); append(count, to: &data) }
      data.append(bytes)
    case .array(let values):
      try header(values.count, fixLimit: 16, fixBase: 0x90, marker16: 0xdc, marker32: 0xdd, into: &data)
      for item in values { try encode(item, into: &data) }
    case .map(let fields):
      try header(fields.count, fixLimit: 16, fixBase: 0x80, marker16: 0xde, marker32: 0xdf, into: &data)
      for (key, item) in fields { try encode(.string(key), into: &data); try encode(item, into: &data) }
    }
  }

  static func actionHash(_ action: HyperliquidValue, nonce: UInt64, vaultAddress: String? = nil, expiresAfter: UInt64? = nil) throws -> Data {
    var data = try messagePack(action)
    append(nonce, to: &data)
    if let vaultAddress {
      let hex = Array((vaultAddress.hasPrefix("0x") ? String(vaultAddress.dropFirst(2)) : vaultAddress).utf8)
      guard hex.count == 40 else { throw Error.invalidAddress }
      var address = Data()
      for index in stride(from: 0, to: 40, by: 2) {
        guard let byte = UInt8(String(decoding: hex[index..<(index + 2)], as: UTF8.self), radix: 16) else { throw Error.invalidAddress }
        address.append(byte)
      }
      data.append(1); data.append(address)
    } else { data.append(0) }
    if let expiresAfter { data.append(0); append(expiresAfter, to: &data) }
    return Hash.keccak256(data: data)
  }

  static func l1TypedData(_ action: HyperliquidValue, nonce: UInt64, testnet: Bool = false, vaultAddress: String? = nil, expiresAfter: UInt64? = nil) throws -> String {
    let hash = try actionHash(action, nonce: nonce, vaultAddress: vaultAddress, expiresAfter: expiresAfter)
    let connectionID = "0x" + hash.map { String(format: "%02x", $0) }.joined()
    return try typedData(primaryType: "Agent", fields: [("source", "string"), ("connectionId", "bytes32")], message: ["source": testnet ? "b" : "a", "connectionId": connectionID], domainName: "Exchange", chainID: 1337)
  }

  static func userTypedData(primaryType: String, fields: [(String, String)], message: [String: Any], chainID: UInt64) throws -> String {
    try typedData(primaryType: primaryType, fields: fields, message: message, domainName: "HyperliquidSignTransaction", chainID: chainID)
  }

  private static func typedData(primaryType: String, fields: [(String, String)], message: [String: Any], domainName: String, chainID: UInt64) throws -> String {
    let domainFields = [("name", "string"), ("version", "string"), ("chainId", "uint256"), ("verifyingContract", "address")]
    func definition(_ fields: [(String, String)]) -> [[String: String]] { fields.map { ["name": $0.0, "type": $0.1] } }
    let document: [String: Any] = [
      "domain": ["name": domainName, "version": "1", "chainId": chainID, "verifyingContract": "0x0000000000000000000000000000000000000000"],
      "types": ["EIP712Domain": definition(domainFields), primaryType: definition(fields)],
      "primaryType": primaryType,
      "message": message,
    ]
    return String(decoding: try JSONSerialization.data(withJSONObject: document), as: UTF8.self)
  }

  static func splitSignature(_ signature: String) throws -> [String: Any] {
    guard signature.hasPrefix("0x"), signature.utf8.count == 132,
          signature.dropFirst(2).utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
          let recovery = UInt8(signature.suffix(2), radix: 16) else { throw Error.invalidSignature }
    let v = recovery <= 1 ? recovery + 27 : recovery
    guard v == 27 || v == 28 else { throw Error.invalidSignature }
    let hex = signature.dropFirst(2)
    return ["r": "0x" + String(hex.prefix(64)), "s": "0x" + String(hex.dropFirst(64).prefix(64)), "v": v]
  }

  @MainActor static func sign(_ typedData: String) async throws -> [String: Any] {
    try splitSignature(await WalletService.shared.signTypedData(typedData))
  }
}
