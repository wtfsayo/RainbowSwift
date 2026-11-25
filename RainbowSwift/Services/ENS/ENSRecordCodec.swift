import Foundation
import WalletCore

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
      guard AddressValidation.isValidAddress(value), let data = Data(hexString: String(value.dropFirst(2))) else { throw ENSRegistrationError.invalidOwner }
      return data
    }
    guard let coin = coin(key), AnyAddress.isValid(string: value, coin: coin) else { throw ENSRegistrationError.unsupportedRecord(key) }
    let data = BitcoinScript.lockScriptForAddress(address: value, coin: coin).data
    guard !data.isEmpty else { throw ENSRegistrationError.unsupportedRecord(key) }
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
