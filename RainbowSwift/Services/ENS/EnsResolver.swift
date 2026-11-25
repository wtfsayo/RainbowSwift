import Foundation
import WalletCore

struct EnsResolver {
  var rpc: EthereumRPC = .mainnetReadOnly

  private static let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"

  static func namehash(_ name: String) -> String? {
    if name.isEmpty { return "0x" + String(repeating: "0", count: 64) }
    guard let normalized = AddressValidation.normalizedASCIIName(name) else { return nil }
    var node = Data(repeating: 0, count: 32)
    for label in normalized.split(separator: ".").reversed() {
      node = Hash.keccak256(data: node + Hash.keccak256(data: Data(label.utf8)))
    }
    return "0x" + node.hexString
  }

  func address(forName name: String) async throws -> String? {
    guard let node = Self.namehash(name), let resolver = try await resolver(for: node) else { return nil }
    let result = try await rpc.ethCall(to: resolver, data: "0x3b3b57de" + node.dropFirst(2))
    guard let address = Self.decodeAddress(result) else { return nil }
    return AddressValidation.checksumAddress(address)
  }

  /// Reads a text record from the name's configured resolver.
  func text(forName name: String, key: String) async throws -> String? {
    guard let node = Self.namehash(name), let resolver = try await resolver(for: node) else { return nil }
    let bytes = Data(key.utf8)
    let length = String(bytes.count, radix: 16)
    guard length.count <= 64 else { return nil }
    let padded = bytes.hexString + String(repeating: "0", count: (32 - bytes.count % 32) % 32 * 2)
    let data = "0x59d1d43c" + node.dropFirst(2)
      + String(repeating: "0", count: 62) + "40"
      + String(repeating: "0", count: 64 - length.count) + length + padded
    return Self.decodeString(try await rpc.ethCall(to: resolver, data: data))
  }

  func name(forAddress address: String) async throws -> String? {
    guard AddressValidation.isValidAddress(address) else { return nil }
    let reverse = String(address.dropFirst(2)).lowercased() + ".addr.reverse"
    guard let node = Self.namehash(reverse), let resolver = try await resolver(for: node) else { return nil }
    let result = try await rpc.ethCall(to: resolver, data: "0x691f3431" + node.dropFirst(2))
    guard let name = Self.decodeString(result),
          AddressValidation.normalizedASCIIName(name) == name,
          let resolved = try await self.address(forName: name),
          resolved.lowercased() == address.lowercased() else { return nil }
    return name
  }

  private func resolver(for node: String) async throws -> String? {
    let result = try await rpc.ethCall(to: Self.registry, data: "0x0178b8bf" + node.dropFirst(2))
    return Self.decodeAddress(result)
  }

  private static func decodeAddress(_ hex: String) -> String? {
    guard hex.hasPrefix("0x"), let data = Data(hexString: String(hex.dropFirst(2))), data.count == 32,
          data.prefix(12).allSatisfy({ $0 == 0 }) else { return nil }
    let address = data.suffix(20)
    guard address.contains(where: { $0 != 0 }) else { return nil }
    return "0x" + address.hexString
  }

  private static func decodeString(_ hex: String) -> String? {
    guard hex.hasPrefix("0x"), let data = Data(hexString: String(hex.dropFirst(2))), data.count >= 64,
          let offset = abiInt(data.prefix(32)), offset <= data.count - 32,
          let length = abiInt(data.dropFirst(offset).prefix(32)), length <= data.count - offset - 32 else { return nil }
    let bytes = data.dropFirst(offset + 32).prefix(length)
    guard let value = String(data: bytes, encoding: .utf8), !value.isEmpty else { return nil }
    return value
  }

  private static func abiInt(_ bytes: Data.SubSequence) -> Int? {
    var result = 0
    for byte in bytes {
      let (shifted, overflow) = result.multipliedReportingOverflow(by: 256)
      if overflow { return nil }
      let (next, addOverflow) = shifted.addingReportingOverflow(Int(byte))
      if addOverflow { return nil }
      result = next
    }
    return result
  }
}
