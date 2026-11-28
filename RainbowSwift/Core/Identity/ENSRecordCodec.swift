import Foundation
import WalletCore

enum ENSRecordError: LocalizedError {
  case invalidName, invalidOwner, invalidResponse, unsupportedRecord(String)

  var errorDescription: String? {
    switch self {
    case .invalidName: return "Invalid ENS name."
    case .invalidOwner: return "Invalid registration owner."
    case .invalidResponse: return "Invalid response from ENS."
    case .unsupportedRecord(let key): return "Unsupported ENS record: \(key)."
    }
  }
}

enum ENSCoinRecord {
  static let types: [String: Int] = ["BTC": 0, "LTC": 2, "DOGE": 3, "ETH": 60]

  private static func coin(_ key: String) -> CoinType? {
    switch key {
    case "BTC": return .bitcoin
    case "LTC": return .litecoin
    case "DOGE": return .dogecoin
    default: return nil
    }
  }

  static func encode(key: String, value: String) throws -> Data {
    if value.isEmpty { return Data() }
    if key == "ETH" {
      guard AddressValidation.isValidAddress(value), let data = Data(hexString: String(value.dropFirst(2))) else { throw ENSRecordError.invalidOwner }
      return data
    }
    guard let coin = coin(key), AnyAddress.isValid(string: value, coin: coin) else { throw ENSRecordError.unsupportedRecord(key) }
    let data = BitcoinScript.lockScriptForAddress(address: value, coin: coin).data
    guard !data.isEmpty else { throw ENSRecordError.unsupportedRecord(key) }
    return data
  }

  static func decode(key: String, data: Data) -> String? {
    if key == "ETH" {
      guard data.count == 20 else { return nil }
      return AddressValidation.checksumAddress("0x" + data.hexString)
    }
    guard let coin = coin(key) else { return nil }
    let bytes = [UInt8](data)
    let address: String
    if bytes.count == 25, bytes[0...2] == [0x76, 0xa9, 0x14], bytes[23...24] == [0x88, 0xac] {
      let prefix: UInt8 = key == "BTC" ? 0 : key == "LTC" ? 48 : 30
      address = Base58.encode(data: Data([prefix] + Array(bytes[3..<23])))
    } else if bytes.count == 23, bytes[0...1] == [0xa9, 0x14], bytes[22] == 0x87 {
      let prefix: UInt8 = key == "BTC" ? 5 : key == "LTC" ? 50 : 22
      address = Base58.encode(data: Data([prefix] + Array(bytes[2..<22])))
    } else if key != "DOGE", bytes.count >= 4, bytes.count <= 42,
              (bytes[0] == 0 || (0x51...0x60).contains(bytes[0])), Int(bytes[1]) == bytes.count - 2 {
      let version = bytes[0] == 0 ? 0 : Int(bytes[0] - 0x50)
      guard let encoded = witnessAddress(hrp: key == "BTC" ? "bc" : "ltc", version: version, program: Array(bytes.dropFirst(2))) else { return nil }
      address = encoded
    } else { return nil }
    guard AnyAddress.isValid(string: address, coin: coin), BitcoinScript.lockScriptForAddress(address: address, coin: coin).data == data else { return nil }
    return address
  }

  private static func witnessAddress(hrp: String, version: Int, program: [UInt8]) -> String? {
    guard (2...40).contains(program.count), version != 0 || program.count == 20 || program.count == 32 else { return nil }
    var values = [version], accumulator = 0, bits = 0
    for byte in program {
      accumulator = ((accumulator << 8) | Int(byte)) & 0xfff
      bits += 8
      while bits >= 5 { bits -= 5; values.append((accumulator >> bits) & 31) }
    }
    if bits > 0 { values.append((accumulator << (5 - bits)) & 31) }
    let expanded = hrp.utf8.map { Int($0 >> 5) } + [0] + hrp.utf8.map { Int($0 & 31) }
    let generators = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3]
    var checksum = 1
    for value in expanded + values + Array(repeating: 0, count: 6) {
      let top = checksum >> 25
      checksum = ((checksum & 0x1ffffff) << 5) ^ value
      for i in 0..<5 where (top >> i) & 1 != 0 { checksum ^= generators[i] }
    }
    checksum ^= version == 0 ? 1 : 0x2bc830a3
    let alphabet = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
    return hrp + "1" + String((values + (0..<6).map { (checksum >> (5 * (5 - $0))) & 31 }).map { alphabet[$0] })
  }
}

enum ENSContenthash {
  static func contenthash(_ value: String) throws -> Data {
    if value.isEmpty { return Data() }
    let protocolName: String
    let identifier: String
    if let range = value.range(of: "://") {
      protocolName = String(value[..<range.lowerBound])
      identifier = String(value[range.upperBound...])
    } else if value.hasPrefix("/ipfs/") || value.hasPrefix("/ipns/") {
      let parts = value.split(separator: "/", omittingEmptySubsequences: true)
      guard parts.count == 2 else { throw ENSRecordError.unsupportedRecord("contenthash") }
      protocolName = String(parts[0])
      identifier = String(parts[1])
    } else {
      throw ENSRecordError.unsupportedRecord("contenthash")
    }
    guard identifier.count <= 256 else { throw ENSRecordError.unsupportedRecord("contenthash") }
    if protocolName == "bzz" {
      guard identifier.count == 64, let digest = Data(hexString: identifier), digest.count == 32 else { throw ENSRecordError.unsupportedRecord("contenthash") }
      return Data([0xe4, 0x01, 0x01, 0x70, 0x1b, 0x20]) + digest
    }
    guard protocolName == "ipfs" || protocolName == "ipns" else { throw ENSRecordError.unsupportedRecord("contenthash") }
    let raw: Data
    if identifier.hasPrefix("Qm") {
      guard let decoded = Base58.decodeNoCheck(string: identifier), decoded.count == 34, decoded[0] == 0x12, decoded[1] == 0x20 else { throw ENSRecordError.unsupportedRecord("contenthash") }
      raw = Data([1, 0x70]) + decoded
    } else if identifier.first == "b" || identifier.first == "B" {
      raw = try decodeBase32(String(identifier.dropFirst()))
    } else if identifier.first == "k" || identifier.first == "K" {
      raw = try decodeBase36(String(identifier.dropFirst()))
    } else {
      throw ENSRecordError.unsupportedRecord("contenthash")
    }
    var offset = 0
    guard try readVarint(raw, offset: &offset) == 1 else { throw ENSRecordError.unsupportedRecord("contenthash") }
    _ = try readVarint(raw, offset: &offset)
    let multihash = raw.dropFirst(offset)
    let algorithm = try readVarint(raw, offset: &offset)
    let length = try readVarint(raw, offset: &offset)
    guard length > 0, length == raw.count - offset else { throw ENSRecordError.unsupportedRecord("contenthash") }
    if protocolName == "ipns" {
      guard algorithm != 0 || length >= 36 else { throw ENSRecordError.unsupportedRecord("contenthash") }
      return Data([0xe5, 0x01, 0x01, 0x72]) + multihash
    }
    return Data([0xe3, 0x01]) + raw
  }

  private static func readVarint(_ data: Data, offset: inout Int) throws -> Int {
    var value = 0
    var shift = 0
    while offset < data.count && shift <= 56 {
      let byte = data[offset]
      offset += 1
      let part = Int(byte & 0x7f)
      guard part <= (Int.max >> shift) else { throw ENSRecordError.unsupportedRecord("contenthash") }
      value |= part << shift
      if byte & 0x80 == 0 { return value }
      shift += 7
    }
    throw ENSRecordError.unsupportedRecord("contenthash")
  }

  private static func decodeBase32(_ value: String) throws -> Data {
    let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
    var accumulator = 0, bits = 0
    var result = Data()
    for char in value.lowercased() {
      guard let digit = alphabet.firstIndex(of: char) else { throw ENSRecordError.unsupportedRecord("contenthash") }
      accumulator = (accumulator << 5) | digit
      bits += 5
      if bits >= 8 {
        bits -= 8
        result.append(UInt8((accumulator >> bits) & 0xff))
        accumulator &= (1 << bits) - 1
      }
    }
    guard accumulator == 0 else { throw ENSRecordError.unsupportedRecord("contenthash") }
    return result
  }

  private static func decodeBase36(_ value: String) throws -> Data {
    let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
    var bytes: [UInt8] = [0]
    for char in value.lowercased() {
      guard let digit = alphabet.firstIndex(of: char) else { throw ENSRecordError.unsupportedRecord("contenthash") }
      var carry = digit
      for index in bytes.indices.reversed() {
        carry += Int(bytes[index]) * 36
        bytes[index] = UInt8(carry & 0xff)
        carry >>= 8
      }
      while carry > 0 {
        bytes.insert(UInt8(carry & 0xff), at: 0)
        carry >>= 8
      }
    }
    return Data(bytes)
  }
  static func decode(_ data: Data) -> String? {
    let bytes = [UInt8](data)
    guard bytes.count > 2 else { return nil }
    if bytes.starts(with: [0xe4, 0x01, 0x01, 0x70, 0x1b, 0x20]), bytes.count == 38 {
      return "bzz://" + Data(bytes.dropFirst(6)).hexString
    }
    let protocolName: String
    if bytes.starts(with: [0xe3, 0x01]) { protocolName = "ipfs" }
    else if bytes.starts(with: [0xe5, 0x01]) { protocolName = "ipns" }
    else { return nil }
    let cid = Array(bytes.dropFirst(2))
    var offset = 0
    func varint() -> Int? {
      var value = 0, shift = 0
      while offset < cid.count && shift <= 56 {
        let byte = cid[offset]; offset += 1
        let part = Int(byte & 0x7f)
        guard part <= Int.max >> shift else { return nil }
        value |= part << shift
        if byte & 0x80 == 0 { return value }
        shift += 7
      }
      return nil
    }
    guard varint() == 1, varint() != nil, varint() != nil, let length = varint(), length > 0, length == cid.count - offset else { return nil }
    let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
    var output = "b", accumulator = 0, bits = 0
    for byte in cid {
      accumulator = ((accumulator << 8) | Int(byte)) & 0xfff
      bits += 8
      while bits >= 5 { bits -= 5; output.append(alphabet[(accumulator >> bits) & 31]) }
    }
    if bits > 0 { output.append(alphabet[(accumulator << (5 - bits)) & 31]) }
    return protocolName + "://" + output
  }
}
