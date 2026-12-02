import Foundation
import WalletCore

struct EnsResolver {
  var rpc: EthereumRPC = .mainnetReadOnly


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

  func address(forName name: String, chainId: Int) async throws -> String? {
    guard chainId >= 0, chainId < 0x80000000,
          let normalized = AddressValidation.normalizedASCIIName(name),
          let node = Self.namehash(normalized), let nodeBytes = Data(hexString: String(node.dropFirst(2))) else { return nil }
    let data: Data
    if chainId == 1 {
      data = Data(hexString: "3b3b57de")! + nodeBytes
    } else {
      let coinType = String(UInt64(chainId) | 0x80000000, radix: 16)
      data = Data(hexString: "f1cb7e06")! + nodeBytes + Data(hexString: String(repeating: "0", count: 64 - coinType.count) + coinType)!
    }
    let result: Data
    do {
      result = try await ENSCallTransport.resolve(name: normalized, data: data)
    } catch ENSCallTransport.ResolutionError.resolverNotFound {
      return nil
    }
    let encoded = "0x" + result.hexString
    if chainId == 1 { return Self.decodeAddress(encoded).map(AddressValidation.checksumAddress) }
    guard let bytes = Self.decodeBytes(encoded), bytes.count == 20, bytes.contains(where: { $0 != 0 }) else { return nil }
    return AddressValidation.checksumAddress("0x" + bytes.hexString)
  }
  struct Configuration {
    let owner: String?
    let registrant: String?
    let resolver: String?
    let expiry: Date?
  }

  func configuration(forName name: String) async throws -> Configuration? {
    guard let node = Self.namehash(name) else { return nil }
    let ownerResult = try await rpc.ethCall(to: ENSRecordsService.registry, data: "0x02571be3" + node.dropFirst(2))
    var owner = Self.decodeAddress(ownerResult).map(AddressValidation.checksumAddress)
    let wrapper = "0xD4416b13d2b3a9aBae7AcD5D6C2BbDBE25686401"
    var wrappedOwner: String?
    if owner?.caseInsensitiveCompare(wrapper) == .orderedSame {
      let result = try await rpc.ethCall(to: wrapper, data: "0x6352211e" + node.dropFirst(2))
      wrappedOwner = Self.decodeAddress(result).map(AddressValidation.checksumAddress)
      owner = wrappedOwner
    }
    let resolver = (try await self.resolver(for: node)).map(AddressValidation.checksumAddress)
    var registrant: String?
    var expiry: Date?
    if let normalized = AddressValidation.normalizedASCIIName(name) {
      let labels = normalized.split(separator: ".")
      if labels.count == 2, labels[1] == "eth" {
        let registrar = "0x57f1887a8BF19b14fC0dF6Fd9B2acc9Af147eA85"
        let label = Hash.keccak256(data: Data(labels[0].utf8)).hexString
        func selector(_ signature: String) -> String {
          Hash.keccak256(data: Data(signature.utf8)).prefix(4).hexString
        }
        let ownerResult = try await rpc.ethCall(to: registrar, data: "0x" + selector("ownerOf(uint256)") + label)
        registrant = Self.decodeAddress(ownerResult).map(AddressValidation.checksumAddress)
        if registrant?.caseInsensitiveCompare(wrapper) == .orderedSame { registrant = wrappedOwner }
        let expiryResult = try await rpc.ethCall(to: registrar, data: "0x" + selector("nameExpires(uint256)") + label)
        if let value = Decimal(hexQuantity: expiryResult), value > 0 {
          expiry = Date(timeIntervalSince1970: NSDecimalNumber(decimal: value).doubleValue)
        }
      }
    }
    return Configuration(owner: owner, registrant: registrant, resolver: resolver, expiry: expiry)
  }

  /// RN features/ens/data/ens.ts:127-132 reads text through the universal resolver and CCIP.
  func text(forName name: String, key: String) async throws -> String? {
    guard let normalized = AddressValidation.normalizedASCIIName(name),
          let node = Self.namehash(normalized) else { return nil }
    let bytes = Data(key.utf8)
    let length = String(bytes.count, radix: 16)
    guard length.count <= 64 else { return nil }
    let padded = bytes.hexString + String(repeating: "0", count: (32 - bytes.count % 32) % 32 * 2)
    let data = "59d1d43c" + node.dropFirst(2)
      + String(repeating: "0", count: 62) + "40"
      + String(repeating: "0", count: 64 - length.count) + length + padded
    guard let call = Data(hexString: data) else { return nil }
    do {
      let result = try await ENSCallTransport.resolve(name: normalized, data: call)
      return Self.decodeString("0x" + result.hexString)
    } catch ENSCallTransport.ResolutionError.resolverNotFound {
      return nil
    }
  }

  func coinAddress(forName name: String, key: String) async throws -> String? {
    guard let type = ENSCoinRecord.types[key], let node = Self.namehash(name),
          let resolver = try await resolver(for: node) else { return nil }
    let word = String(type, radix: 16)
    let result = try await rpc.ethCall(to: resolver, data: "0xf1cb7e06" + node.dropFirst(2) + String(repeating: "0", count: 64 - word.count) + word)
    guard let data = Self.decodeBytes(result), !data.isEmpty else { return nil }
    return ENSCoinRecord.decode(key: key, data: data)
  }

  func contenthash(forName name: String) async throws -> String? {
    guard let node = Self.namehash(name), let resolver = try await resolver(for: node) else { return nil }
    let result = try await rpc.ethCall(to: resolver, data: "0xbc1c58d1" + node.dropFirst(2))
    guard let data = Self.decodeBytes(result), !data.isEmpty else { return nil }
    return ENSContenthash.decode(data)
  }

  // imageStore.ts:18-24 reads the text and resolved owner together, allowing non-owner NFT avatars.
  func avatarURL(forName name: String) async throws -> URL? {
    async let record = text(forName: name, key: "avatar")
    async let resolvedAddress = self.address(forName: name, chainId: 1)
    guard let record = try await record, let address = try await resolvedAddress else { return nil }
    return try await imageURL(record: record, ownerAddress: address)
  }

  // Port of vendor/ens-avatar/src/{index.ts:48-82,utils.ts:42-128,specs/erc721.ts:15-40,specs/erc1155.ts:15-38}.
  func imageURL(record: String, ownerAddress: String? = nil, allowNonOwnerNFTs: Bool = true) async throws -> URL? {
    let normalized = record.hasPrefix("did:nft:") ? String(record.dropFirst(8)).replacingOccurrences(of: "_", with: "/") : record
    let parts = normalized.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    guard parts.count == 3, parts[0].lowercased().hasPrefix("eip155:") else { return Self.avatarResourceURL(record) }
    let asset = parts[1].split(separator: ":", maxSplits: 1).map(String.init)
    guard asset.count == 2, ["erc721", "erc1155"].contains(asset[0].lowercased()),
          AddressValidation.looksLikeAddress(asset[1]), let token = Self.uint256(parts[2]) else { return nil }
    let isERC721 = asset[0].lowercased() == "erc721"
    if let ownerAddress, !allowNonOwnerNFTs {
      guard AddressValidation.looksLikeAddress(ownerAddress) else { return nil }
      let ownerWord = String(repeating: "0", count: 24) + ownerAddress.dropFirst(2)
      let ownershipCall = isERC721 ? "0x6352211e" + token.hexString : "0x00fdd58e" + ownerWord + token.hexString
      let ownership = try await rpc.ethCall(to: asset[1], data: ownershipCall)
      if isERC721 {
        guard Self.decodeAddress(ownership)?.caseInsensitiveCompare(ownerAddress) == .orderedSame else { return nil }
      } else {
        guard let value = Data(hexString: String(ownership.dropFirst(2))), value.contains(where: { $0 != 0 }) else { return nil }
      }
    }
    let selector = isERC721 ? "c87b56dd" : "0e89341c"
    let result = try await rpc.ethCall(to: asset[1], data: "0x" + selector + token.hexString)
    guard var uri = Self.decodeString(result) else { return nil }
    uri = uri.replacingOccurrences(of: "{id}", with: token.hexString)
    let data: Data
    if uri.hasPrefix("data:application/json;base64,") {
      guard let decoded = Data(base64Encoded: String(uri.dropFirst("data:application/json;base64,".count))) else { return nil }
      data = decoded
    } else if uri.hasPrefix("data:application/json,") {
      guard let decoded = String(uri.dropFirst("data:application/json,".count)).removingPercentEncoding else { return nil }
      data = Data(decoded.utf8)
    } else {
      guard let url = Self.avatarResourceURL(uri) else { return nil }
      let (body, response) = try await URLSession.shared.data(from: url)
      guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { return nil }
      data = body
    }
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let image = (object["image"] as? String).flatMap({ $0.isEmpty ? nil : $0 })
            ?? (object["image_url"] as? String).flatMap({ $0.isEmpty ? nil : $0 })
            ?? (object["image_data"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) else { return nil }
    let value = image.hasPrefix("<svg") ? "data:image/svg+xml;base64," + Data(image.utf8).base64EncodedString() : image
    return Self.avatarResourceURL(value)
  }

  private static func avatarResourceURL(_ value: String) -> URL? {
    if value.hasPrefix("data:image/") { return URL(string: value) }
    if value.hasPrefix("ipfs://ipfs/") { return resourceURL("ipfs://" + value.dropFirst(12)) }
    if value.hasPrefix("ipns://ipns/") { return resourceURL("ipns://" + value.dropFirst(12)) }
    return resourceURL(value)
  }

  static func resourceURL(_ value: String) -> URL? {
    let resolved: String
    if value.hasPrefix("ipfs://") { resolved = "https://cloudflare-ipfs.com/ipfs/" + value.dropFirst(7) }
    else if value.hasPrefix("ipns://") { resolved = "https://cloudflare-ipfs.com/ipns/" + value.dropFirst(7) }
    else if value.hasPrefix("/ipfs/") || value.hasPrefix("/ipns/") { resolved = "https://cloudflare-ipfs.com" + value }
    else { resolved = value }
    guard let url = URL(string: resolved), url.scheme == "https" || url.scheme == "http" else { return nil }
    return url
  }

  private static func uint256(_ value: String) -> Data? {
    if value.hasPrefix("0x") {
      let hex = String(value.dropFirst(2))
      guard !hex.isEmpty, hex.count <= 64, let data = Data(hexString: hex.count.isMultiple(of: 2) ? hex : "0" + hex) else { return nil }
      return Data(repeating: 0, count: 32 - data.count) + data
    }
    guard !value.isEmpty else { return nil }
    var bytes = [UInt8](repeating: 0, count: 32)
    for character in value.utf8 {
      guard (48...57).contains(character) else { return nil }
      var carry = Int(character - 48)
      for index in bytes.indices.reversed() {
        carry += Int(bytes[index]) * 10
        bytes[index] = UInt8(carry & 255)
        carry >>= 8
      }
      guard carry == 0 else { return nil }
    }
    return Data(bytes)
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
    let result = try await rpc.ethCall(to: ENSRecordsService.registry, data: "0x0178b8bf" + node.dropFirst(2))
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
    guard let bytes = decodeBytes(hex), let value = String(data: bytes, encoding: .utf8), !value.isEmpty else { return nil }
    return value
  }

  private static func decodeBytes(_ hex: String) -> Data? {
    guard hex.hasPrefix("0x"), let data = Data(hexString: String(hex.dropFirst(2))), data.count >= 64,
          let offset = abiInt(data.prefix(32)), offset <= data.count - 32,
          let length = abiInt(data.dropFirst(offset).prefix(32)), length <= data.count - offset - 32 else { return nil }
    return Data(data.dropFirst(offset + 32).prefix(length))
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
