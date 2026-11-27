import Foundation
import Security
import WalletCore

struct ENSCommitment: Codable, Identifiable {
  let id: UUID
  let name: String
  let owner: String
  let duration: Int
  let records: [String: String]
  let commitmentHash: String
}

enum ENSRegistrationError: LocalizedError {
  case invalidName, invalidOwner, invalidDuration, invalidResponse, unsupportedNetwork
  case unsupportedRecord(String), missingCommitment, keychain, random, commitmentExpired

  var errorDescription: String? {
    switch self {
    case .invalidName: return "Invalid ENS name."
    case .invalidOwner: return "Invalid registration owner."
    case .invalidDuration: return "Invalid registration duration."
    case .invalidResponse: return "Invalid response from ENS."
    case .unsupportedNetwork: return "ENS registration is unavailable on this network."
    case .unsupportedRecord(let key): return "Unsupported ENS record: \(key)."
    case .missingCommitment: return "The registration commitment could not be found."
    case .keychain: return "Could not save the registration commitment."
    case .random: return "Could not generate the registration secret."
    case .commitmentExpired: return "The registration commitment has expired."
    }
  }
}

struct ENSRegistration {
  static let controller = "0x283Af0B28c62C092C9727F1Ee09c02CA627EB7F5"
  static let resolver = "0x4976fb03C32e5B8cfe2b6cCB31c09Ba78EBaBa41"
  static let reverseRegistrar = "0x084b1c3c81545d370f3634392de611caabff8148"
  private static let keychainService = (Bundle.main.bundleIdentifier ?? "RainbowSwift") + ".ens.commitments"
  var network: TransferNetwork = .mainnet

  func available(_ name: String) async throws -> Bool {
    let label = try Self.label(name)
    let result = try await read("available(string)", [.dynamic(Data(label.utf8))])
    guard result.count == 32, result.dropLast().allSatisfy({ $0 == 0 }), result.last == 0 || result.last == 1 else {
      throw ENSRegistrationError.invalidResponse
    }
    return result.last == 1
  }

  func rentPrice(_ name: String, duration: Int) async throws -> Decimal {
    guard duration > 0 else { throw ENSRegistrationError.invalidDuration }
    let result = try await read("rentPrice(string,uint256)", [.dynamic(Data(try Self.label(name).utf8)), .word(Self.uint(duration))])
    guard result.count == 32, let amount = Decimal(hexQuantity: "0x" + result.hexString) else { throw ENSRegistrationError.invalidResponse }
    return amount
  }

  func commit(name: String, owner: String, duration: Int, records: [String: String]) async throws -> ENSCommitment {
    let label = try Self.label(name)
    guard duration > 0 else { throw ENSRegistrationError.invalidDuration }
    let ownerWord = try Self.address(owner)
    guard try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else { throw ENSRegistrationError.invalidOwner }
    try Self.validateRecords(records)
    var secret = Data(count: 32)
    guard secret.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess else { throw ENSRegistrationError.random }
    let fields: [ABIValue] = [.dynamic(Data(label.utf8)), .word(ownerWord), .word(secret), .word(try Self.address(Self.resolver)), .word(ownerWord)]
    let hash = try await read("makeCommitmentWithConfig(string,address,bytes32,address,address)", fields)
    guard hash.count == 32 else { throw ENSRegistrationError.invalidResponse }
    let commitment = ENSCommitment(id: UUID(), name: label + ".eth", owner: owner, duration: duration, records: records, commitmentHash: "0x" + hash.hexString)
    try save(commitment, secret: secret)
    let data = Self.encode("commit(bytes32)", [.word(hash)])
    _ = try await send(to: Self.controller, data: data, value: 0, owner: owner)
    return commitment
  }

  func register(_ commitment: ENSCommitment) async throws -> String {
    let secret = try loadSecret(commitment)
    guard try WalletService.shared.ethereumAddress().lowercased() == commitment.owner.lowercased() else { throw ENSRegistrationError.invalidOwner }
    let label = try Self.label(commitment.name)
    let age = try await read("minCommitmentAge()", [])
    guard let minAge = Self.int(age) else { throw ENSRegistrationError.invalidResponse }
    let hash = try Self.hex32(commitment.commitmentHash)
    while true {
      let value = try await read("commitments(bytes32)", [.word(hash)])
      guard let committedAt = Self.int(value), committedAt > 0 else { throw ENSRegistrationError.missingCommitment }
      let now = try await blockTimestamp()
      if now >= committedAt && now - committedAt >= minAge { break }
      try await Task.sleep(for: .seconds(1))
    }
    let owner = try Self.address(commitment.owner)
    let data = Self.encode("registerWithConfig(string,address,uint256,bytes32,address,address)", [
      .dynamic(Data(label.utf8)), .word(owner), .word(Self.uint(commitment.duration)), .word(secret),
      .word(try Self.address(Self.resolver)), .word(owner)
    ])
    let price = try await rentPrice(label, duration: commitment.duration)
    var buffered = price * Decimal(string: "1.1")!
    var rounded = Decimal()
    NSDecimalRound(&rounded, &buffered, 0, .up)
    let transaction = try await send(to: Self.controller, data: data, value: rounded, owner: commitment.owner)
    return transaction
  }

  @discardableResult
  func setRecords(name: String, records: [String: String]) async throws -> String? {
    try Self.validateRecords(records)
    guard !records.isEmpty else { return nil }
    let data = try Self.recordCall(name: name, records: records)
    let owner = try WalletService.shared.ethereumAddress()
    return try await send(to: Self.resolver, data: data, value: 0, owner: owner)
  }

  @discardableResult
  func setPrimaryName(_ name: String) async throws -> String {
    let input = name.contains(".") ? name : name + ".eth"
    guard let fullName = AddressValidation.normalizedASCIIName(input), !fullName.isEmpty else { throw ENSRegistrationError.invalidName }
    let owner = try WalletService.shared.ethereumAddress()
    let data = Self.encode("setName(string)", [.dynamic(Data(fullName.utf8))])
    return try await send(to: Self.reverseRegistrar, data: data, value: 0, owner: owner)
  }

  func estimatePrimaryNameFee(name: String, owner: String) async throws -> (fee: Decimal, sufficient: Bool) {
    let input = name.contains(".") ? name : name + ".eth"
    guard let normalized = AddressValidation.normalizedASCIIName(input), !normalized.isEmpty else { throw ENSRegistrationError.invalidName }
    try await checkNetwork()
    let data = Self.encode("setName(string)", [.dynamic(Data(normalized.utf8))])
    async let gas = network.rpc.estimateGas(from: owner, to: Self.reverseRegistrar, value: 0, data: data)
    async let price = network.rpc.gasPrice()
    async let balance = network.rpc.balance(address: owner)
    let fee = try await gas * price
    return (fee, try await balance >= fee)
  }

  func estimatedNetworkFee(name: String, owner: String, records: [String: String], setReverseRecord: Bool) async throws -> Decimal {
    try await checkNetwork()
    let label = try Self.label(name)
    let ownerWord = try Self.address(owner)
    try Self.validateRecords(records)
    var secret = Data(count: 32)
    guard secret.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess else { throw ENSRegistrationError.random }
    let hash = try await read("makeCommitmentWithConfig(string,address,bytes32,address,address)", [
      .dynamic(Data(label.utf8)), .word(ownerWord), .word(secret), .word(try Self.address(Self.resolver)), .word(ownerWord)
    ])
    guard hash.count == 32 else { throw ENSRegistrationError.invalidResponse }
    let commitData = Self.encode("commit(bytes32)", [.word(hash)])
    let rpc = network.rpc
    let commitGas = try await rpc.estimateGas(from: owner, to: Self.controller, value: 0, data: commitData)
    var gas = commitGas * Decimal(string: "1.1")! + 280_000
    if !records.isEmpty {
      let recordData = try Self.recordCall(name: label, records: records)
      let recordGas = try await rpc.estimateGas(from: owner, to: Self.resolver, value: 0, data: recordData)
      gas += recordGas * Decimal(string: "1.1")!
    }
    if setReverseRecord {
      let data = Self.encode("setName(string)", [.dynamic(Data((label + ".eth").utf8))])
      let reverseGas = try await rpc.estimateGas(from: owner, to: Self.reverseRegistrar, value: 0, data: data)
      gas += reverseGas * Decimal(string: "1.1")!
    }
    let suggestions = try await SendGasSuggestions.fetch(network: network)
    guard let baseFee = Decimal(string: suggestions.data.currentBaseFee) else { throw ENSRegistrationError.invalidResponse }
    let gasPrice = baseFee + suggestions.priority(for: .normal)
    var roundedGas = Decimal()
    NSDecimalRound(&roundedGas, &gas, 0, .up)
    return roundedGas * gasPrice
  }

  private static func recordCall(name: String, records: [String: String]) throws -> Data {
    let label = try Self.label(name)
    guard let nodeHex = EnsResolver.namehash(label + ".eth") else { throw ENSRegistrationError.invalidName }
    let node = try Self.hex32(nodeHex)
    let calls = try records.keys.sorted().map { key -> Data in
      let value = records[key]!
      if ["ETH", "BTC", "LTC", "DOGE"].contains(key) {
        let types = ["BTC": 0, "LTC": 2, "DOGE": 3, "ETH": 60]
        let bytes = try Self.coinRecord(key: key, value: value)
        return Self.encode("setAddr(bytes32,uint256,bytes)", [.word(node), .word(Self.uint(types[key]!)), .dynamic(bytes)])
      }
      if key == "contenthash" {
        return Self.encode("setContenthash(bytes32,bytes)", [.word(node), .dynamic(try Self.contenthash(value))])
      }
      return Self.encode("setText(bytes32,string,string)", [.word(node), .dynamic(Data(key.utf8)), .dynamic(Data(value.utf8))])
    }
    return calls.count == 1 ? calls[0] : Self.multicall(calls)
  }

  func pendingCommitments() throws -> [ENSCommitment] {
    var query = keychainQuery()
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitAll
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return [] }
    guard status == errSecSuccess, let items = result as? [Data] else { throw ENSRegistrationError.keychain }
    return try items.map { try JSONDecoder().decode(StoredCommitment.self, from: $0).commitment }
  }

  func discard(_ commitment: ENSCommitment) throws {
    let status = SecItemDelete(keychainQuery(commitment.id) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw ENSRegistrationError.keychain }
  }

  private struct StoredCommitment: Codable { let commitment: ENSCommitment; let secret: Data }

  private func keychainQuery(_ id: UUID? = nil) -> [String: Any] {
    var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.keychainService]
    if let id { query[kSecAttrAccount as String] = id.uuidString }
    return query
  }

  private func save(_ commitment: ENSCommitment, secret: Data) throws {
    var attributes = keychainQuery(commitment.id)
    attributes[kSecValueData as String] = try JSONEncoder().encode(StoredCommitment(commitment: commitment, secret: secret))
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw ENSRegistrationError.keychain }
  }

  private func loadSecret(_ commitment: ENSCommitment) throws -> Data {
    var query = keychainQuery(commitment.id)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { throw ENSRegistrationError.missingCommitment }
    let stored = try JSONDecoder().decode(StoredCommitment.self, from: data)
    guard stored.commitment.name == commitment.name, stored.commitment.owner == commitment.owner,
          stored.commitment.duration == commitment.duration, stored.commitment.records == commitment.records,
          stored.commitment.commitmentHash == commitment.commitmentHash, stored.secret.count == 32 else { throw ENSRegistrationError.missingCommitment }
    return stored.secret
  }

  private func checkNetwork() async throws {
    guard network.chainID == 1, try await network.rpc.chainID() == network.chainID else { throw ENSRegistrationError.unsupportedNetwork }
  }

  private func read(_ signature: String, _ args: [ABIValue]) async throws -> Data {
    try await checkNetwork()
    let hex = try await network.rpc.ethCall(to: Self.controller, data: "0x" + Self.encode(signature, args).hexString)
    guard hex.hasPrefix("0x"), let data = Data(hexString: String(hex.dropFirst(2))) else { throw ENSRegistrationError.invalidResponse }
    return data
  }

  private func send(to: String, data: Data, value: Decimal, owner: String) async throws -> String {
    try await checkNetwork()
    let rpc = network.rpc
    let gas = try await rpc.estimateGas(from: owner, to: to, value: value, data: data)
    let price = try await rpc.gasPrice()
    let limit = NSDecimalNumber(decimal: gas).intValue
    guard limit > 0, limit <= Int.max / 12 else { throw ENSRegistrationError.invalidResponse }
    let input = try TransferSigner.contractCallInput(to: to, valueWei: AmountFormatting.plainString(value), data: data,
      fee: .legacy(AmountFormatting.plainString(price)), gasLimit: max(limit, limit * 12 / 10),
      nonce: try await rpc.nonce(address: owner), chainId: network.chainID)
    try await checkNetwork()
    let hash = try await rpc.sendRawTransaction(signedHex: TransferSigner.sign(input))
    try await SwapSigner.waitForReceipt(hash, rpc: rpc)
    return hash
  }

  private func blockTimestamp() async throws -> Int {
    try await checkNetwork()
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_getBlockByNumber", "params": ["latest", false]])
    let (data, _) = try await URLSession.shared.data(for: request)
    struct Response: Decodable { struct Block: Decodable { let timestamp: String }; let result: Block? }
    guard let timestamp = try JSONDecoder().decode(Response.self, from: data).result?.timestamp,
          timestamp.hasPrefix("0x"), let value = Int(timestamp.dropFirst(2), radix: 16) else { throw ENSRegistrationError.invalidResponse }
    return value
  }

  private static func label(_ name: String) throws -> String {
    let input = name.lowercased().hasSuffix(".eth") ? String(name.dropLast(4)) : name
    guard let normalized = AddressValidation.normalizedASCIIName(input), !normalized.isEmpty,
          !normalized.contains(".") else { throw ENSRegistrationError.invalidName }
    return normalized
  }

  private static func validateRecords(_ records: [String: String]) throws {
    for (key, value) in records {
      guard !key.isEmpty else { throw ENSRegistrationError.unsupportedRecord(key) }
      if ["ETH", "BTC", "LTC", "DOGE"].contains(key) { _ = try coinRecord(key: key, value: value) }
      if key == "contenthash" { _ = try contenthash(value) }
    }
  }

  static func coinRecord(key: String, value: String) throws -> Data {
    try ENSCoinRecord.encode(key: key, value: value)
  }

  static func contenthash(_ value: String) throws -> Data {
    if value.isEmpty { return Data() }
    let protocolName: String
    let identifier: String
    if let range = value.range(of: "://") {
      protocolName = String(value[..<range.lowerBound])
      identifier = String(value[range.upperBound...])
    } else if value.hasPrefix("/ipfs/") || value.hasPrefix("/ipns/") {
      let parts = value.split(separator: "/", omittingEmptySubsequences: true)
      guard parts.count == 2 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
      protocolName = String(parts[0])
      identifier = String(parts[1])
    } else {
      throw ENSRegistrationError.unsupportedRecord("contenthash")
    }
    guard identifier.count <= 256 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
    if protocolName == "bzz" {
      guard identifier.count == 64, let digest = Data(hexString: identifier), digest.count == 32 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
      return Data([0xe4, 0x01, 0x01, 0x70, 0x1b, 0x20]) + digest
    }
    guard protocolName == "ipfs" || protocolName == "ipns" else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
    let raw: Data
    if identifier.hasPrefix("Qm") {
      guard let decoded = Base58.decodeNoCheck(string: identifier), decoded.count == 34, decoded[0] == 0x12, decoded[1] == 0x20 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
      raw = Data([1, 0x70]) + decoded
    } else if identifier.first == "b" || identifier.first == "B" {
      raw = try decodeBase32(String(identifier.dropFirst()))
    } else if identifier.first == "k" || identifier.first == "K" {
      raw = try decodeBase36(String(identifier.dropFirst()))
    } else {
      throw ENSRegistrationError.unsupportedRecord("contenthash")
    }
    var offset = 0
    guard try readVarint(raw, offset: &offset) == 1 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
    _ = try readVarint(raw, offset: &offset)
    let multihash = raw.dropFirst(offset)
    let algorithm = try readVarint(raw, offset: &offset)
    let length = try readVarint(raw, offset: &offset)
    guard length > 0, length == raw.count - offset else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
    if protocolName == "ipns" {
      guard algorithm != 0 || length >= 36 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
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
      guard part <= (Int.max >> shift) else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
      value |= part << shift
      if byte & 0x80 == 0 { return value }
      shift += 7
    }
    throw ENSRegistrationError.unsupportedRecord("contenthash")
  }

  private static func decodeBase32(_ value: String) throws -> Data {
    let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
    var accumulator = 0, bits = 0
    var result = Data()
    for char in value.lowercased() {
      guard let digit = alphabet.firstIndex(of: char) else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
      accumulator = (accumulator << 5) | digit
      bits += 5
      if bits >= 8 {
        bits -= 8
        result.append(UInt8((accumulator >> bits) & 0xff))
        accumulator &= (1 << bits) - 1
      }
    }
    guard accumulator == 0 else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
    return result
  }

  private static func decodeBase36(_ value: String) throws -> Data {
    let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
    var bytes: [UInt8] = [0]
    for char in value.lowercased() {
      guard let digit = alphabet.firstIndex(of: char) else { throw ENSRegistrationError.unsupportedRecord("contenthash") }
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

  enum ABIValue { case word(Data), dynamic(Data) }
  static func uint(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }
  private static func address(_ value: String) throws -> Data {
    guard AddressValidation.isValidAddress(value), let bytes = Data(hexString: String(value.dropFirst(2))), bytes.count == 20 else { throw ENSRegistrationError.invalidOwner }
    return Data(repeating: 0, count: 12) + bytes
  }
  private static func hex32(_ value: String) throws -> Data {
    guard value.hasPrefix("0x"), let bytes = Data(hexString: String(value.dropFirst(2))), bytes.count == 32 else { throw ENSRegistrationError.invalidResponse }
    return bytes
  }
  private static func int(_ bytes: Data) -> Int? {
    guard bytes.count == 32, bytes.prefix(24).allSatisfy({ $0 == 0 }) else { return nil }
    let value = bytes.suffix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    return value <= UInt64(Int.max) ? Int(value) : nil
  }
  private static func padded(_ data: Data) -> Data {
    uint(data.count) + data + Data(repeating: 0, count: (32 - data.count % 32) % 32)
  }
  static func encode(_ signature: String, _ args: [ABIValue]) -> Data {
    var head = Data(), tail = Data()
    for arg in args {
      switch arg {
      case .word(let word): head += word
      case .dynamic(let bytes):
        head += uint(args.count * 32 + tail.count)
        tail += padded(bytes)
      }
    }
    return Hash.keccak256(data: Data(signature.utf8)).prefix(4) + head + tail
  }
  private static func multicall(_ calls: [Data]) -> Data {
    var offsets = Data(), values = Data()
    for call in calls {
      offsets += uint(calls.count * 32 + values.count)
      values += padded(call)
    }
    return Hash.keccak256(data: Data("multicall(bytes[])".utf8)).prefix(4) + uint(32) + uint(calls.count) + offsets + values
  }
}
