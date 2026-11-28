// Port of src/features/ens/raps/registerENS.ts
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
  var commitTransactionHash: String? = nil
  var commitTransactionNonce: Int? = nil
  var registerTransactionHash: String? = nil
  var registerTransactionNonce: Int? = nil
  var commitConfirmedAt: Date? = nil
}

enum ENSRegistrationError: LocalizedError {
  case invalidName, invalidOwner, invalidDuration, invalidResponse, unsupportedNetwork
  case unsupportedRecord(String), missingCommitment, keychain, random, commitmentExpired, insufficientETH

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
    case .insufficientETH: return L.t("profiles.confirm.insufficient_eth")
    }
  }
}

struct ENSRegistration {
  static let controller = "0x283Af0B28c62C092C9727F1Ee09c02CA627EB7F5"
  static let resolver = "0x4976fb03C32e5B8cfe2b6cCB31c09Ba78EBaBa41"
  static let reverseRegistrar = "0x084b1c3c81545d370f3634392de611caabff8148"
  private static let keychainService = (Bundle.main.bundleIdentifier ?? "RainbowSwift") + ".ens.commitments"
  var network: TransferNetwork = .mainnet
  var gasSpeed: SendGasSpeed = .normal
  var customFee: (base: Decimal, priority: Decimal)?
  var gasSuggestions: SendGasSuggestions?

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
    var commitment = ENSCommitment(id: UUID(), name: label + ".eth", owner: owner, duration: duration, records: records, commitmentHash: "0x" + hash.hexString)
    try save(commitment, secret: secret)
    let data = Self.encode("commit(bytes32)", [.word(hash)])
    _ = try await send(to: Self.controller, data: data, value: 0, owner: owner, waitForConfirmation: false) { transactionHash, nonce in
      commitment.commitTransactionHash = transactionHash
      commitment.commitTransactionNonce = nonce
      try update(commitment, secret: secret)
    }
    return commitment
  }

  func commitmentStatus(_ commitment: ENSCommitment) async throws -> (confirmedAt: Date?, ready: Bool) {
    if let hash = commitment.commitTransactionHash {
      let replacement = commitment.commitTransactionNonce.flatMap { nonce in
        PendingSendStore.forAddress(commitment.owner).first { $0.chainID == network.chainID && $0.nonce == nonce }
      }
      let originalReceipt = try await network.rpc.transactionReceipt(hash: hash)
      let replacementReceipt: TransactionReceipt?
      if let replacement, replacement.hash != hash {
        replacementReceipt = try await network.rpc.transactionReceipt(hash: replacement.hash)
      } else { replacementReceipt = nil }
      if let receipt = originalReceipt ?? replacementReceipt, !receipt.status { throw SwapExecutionError.reverted }
    }
    let value = try await read("commitments(bytes32)", [.word(try Self.hex32(commitment.commitmentHash))])
    guard let timestamp = Self.int(value) else { throw ENSRegistrationError.invalidResponse }
    guard timestamp > 0 else { return (nil, false) }
    let age = try await read("minCommitmentAge()", [])
    guard let minAge = Self.int(age) else { throw ENSRegistrationError.invalidResponse }
    let now = try await blockTimestamp()
    return (Date(timeIntervalSince1970: TimeInterval(timestamp)), now >= timestamp && now - timestamp >= minAge)
  }

  func rememberConfirmation(_ commitment: ENSCommitment, at date: Date) throws -> ENSCommitment {
    var updated = commitment
    updated.commitConfirmedAt = date
    try update(updated, secret: loadSecret(commitment))
    return updated
  }

  func register(_ commitment: ENSCommitment, waitForReceipts: Bool = true, nonce: Int? = nil,
                onBroadcast: ((Int) -> Void)? = nil) async throws -> String {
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
    let transaction = try await send(to: Self.controller, data: data, value: rounded, owner: commitment.owner,
                                     waitForConfirmation: waitForReceipts, nonce: nonce, action: "ens_registration") { hash, submittedNonce in
      var updated = commitment
      updated.registerTransactionHash = hash
      updated.registerTransactionNonce = submittedNonce
      try update(updated, secret: secret)
      onBroadcast?(submittedNonce)
    }
    return transaction
  }

  @discardableResult
  func renew(name: String, owner: String, duration: Int) async throws -> String {
    guard duration > 0 else { throw ENSRegistrationError.invalidDuration }
    guard try WalletService.shared.ethereumAddress().lowercased() == owner.lowercased() else { throw ENSRegistrationError.invalidOwner }
    let label = try Self.label(name)
    let data = Self.encode("renew(string,uint256)", [.dynamic(Data(label.utf8)), .word(Self.uint(duration))])
    var buffered = try await rentPrice(label, duration: duration) * Decimal(string: "1.1")!
    var value = Decimal()
    NSDecimalRound(&value, &buffered, 0, .up)
    return try await send(to: Self.controller, data: data, value: value, owner: owner,
                          waitForConfirmation: false, action: "ens_renewal")
  }

  @discardableResult
  func setRecords(name: String, records: [String: String], waitForReceipts: Bool = true,
                  nonce: Int? = nil, afterRegistration: Bool = false) async throws -> String? {
    try Self.validateRecords(records)
    guard !records.isEmpty else { return nil }
    let data = try Self.recordCall(name: name, records: records)
    let owner = try WalletService.shared.ethereumAddress()
    let resolver: String
    if afterRegistration {
      resolver = Self.resolver
    } else {
      guard let current = try await EnsResolver(rpc: network.rpc).configuration(forName: name)?.resolver else {
        throw ENSRegistrationError.invalidResponse
      }
      resolver = current
    }
    return try await send(to: resolver, data: data, value: 0, owner: owner,
                          waitForConfirmation: waitForReceipts, nonce: nonce, action: "ens_records",
                          senderlessEstimate: afterRegistration)
  }

  @discardableResult
  func setPrimaryName(_ name: String, waitForReceipts: Bool = true, nonce: Int? = nil) async throws -> String {
    let input = name.contains(".") ? name : name + ".eth"
    guard let fullName = AddressValidation.normalizedASCIIName(input), !fullName.isEmpty else { throw ENSRegistrationError.invalidName }
    let owner = try WalletService.shared.ethereumAddress()
    let data = Self.encode("setName(string)", [.dynamic(Data(fullName.utf8))])
    return try await send(to: Self.reverseRegistrar, data: data, value: 0, owner: owner,
                          waitForConfirmation: waitForReceipts, nonce: nonce, action: "ens_set_name")
  }

  func estimatePrimaryNameFee(name: String, owner: String) async throws -> (fee: Decimal, sufficient: Bool) {
    let input = name.contains(".") ? name : name + ".eth"
    guard let normalized = AddressValidation.normalizedASCIIName(input), !normalized.isEmpty else { throw ENSRegistrationError.invalidName }
    try await checkNetwork()
    let data = Self.encode("setName(string)", [.dynamic(Data(normalized.utf8))])
    async let gas = network.rpc.estimateGas(from: owner, to: Self.reverseRegistrar, value: 0, data: data)
    async let suggestions = SendGasSuggestions.fetch(network: network)
    async let balance = network.rpc.balance(address: owner)
    let (estimatedGas, fees) = try await (gas, suggestions)
    guard fees.isEIP1559 else { throw ENSRegistrationError.invalidResponse }
    let limit = NSDecimalNumber(decimal: estimatedGas).intValue
    guard limit > 0, limit <= Int.max / 12 else { throw ENSRegistrationError.invalidResponse }
    let fee = Decimal(max(limit, limit * 12 / 10)) * fees.maxFee(for: .normal)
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
      let recordGas = try await estimateCommitRecordsGas(recordData)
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

  private func estimateCommitRecordsGas(_ data: Data) async throws -> Decimal {
    struct Response: Decodable {
      struct NodeError: Decodable { let message: String }
      let result: String?
      let error: NodeError?
    }
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "jsonrpc": "2.0", "id": 1, "method": "eth_estimateGas",
      "params": [["to": Self.resolver, "data": "0x" + data.hexString]],
    ])
    let (data, _) = try await URLSession.shared.data(for: request)
    let response = try JSONDecoder().decode(Response.self, from: data)
    if let error = response.error { throw RPCError.node(error.message) }
    guard let result = response.result, let gas = Decimal(hexQuantity: result) else { throw RPCError.badResponse }
    return gas
  }

  enum EstimateStep { case commit, register, renew, records, primary }

  func estimateStep(_ step: EstimateStep, name: String, owner: String, duration: Int,
                    records: [String: String], reverse: Bool, commitment: ENSCommitment?) async throws -> (step: Int, total: Int?, value: Decimal) {
    try await checkNetwork()
    let rpc = network.rpc
    func limit(_ to: String, _ data: Data, _ value: Decimal = 0) async throws -> Int {
      let gas = try await rpc.estimateGas(from: owner, to: to, value: value, data: data)
      let amount = NSDecimalNumber(decimal: gas).intValue
      guard amount > 0, amount <= Int.max / 12 else { throw ENSRegistrationError.invalidResponse }
      return (amount * 11 + 9) / 10
    }
    func recordsLimit(senderless: Bool = false, currentResolver: Bool = true) async throws -> Int {
      guard !records.isEmpty else { return 0 }
      let data = try Self.recordCall(name: name, records: records)
      if !senderless {
        if currentResolver {
          guard let resolver = try await EnsResolver(rpc: rpc).configuration(forName: name)?.resolver else {
            throw ENSRegistrationError.invalidResponse
          }
          return try await limit(resolver, data)
        }
        return try await limit(Self.resolver, data)
      }
      let gas = try await estimateCommitRecordsGas(data)
      let amount = NSDecimalNumber(decimal: gas).intValue
      guard amount > 0, amount <= Int.max / 12 else { throw ENSRegistrationError.invalidResponse }
      return (amount * 11 + 9) / 10
    }
    func reverseLimit() async throws -> Int {
      let input = name.contains(".") ? name : name + ".eth"
      guard let normalized = AddressValidation.normalizedASCIIName(input), !normalized.isEmpty else { throw ENSRegistrationError.invalidName }
      return try await limit(Self.reverseRegistrar, Self.encode("setName(string)", [.dynamic(Data(normalized.utf8))]))
    }
    switch step {
    case .commit:
      let label = try Self.label(name)
      let ownerWord = try Self.address(owner)
      var secret = Data(count: 32)
      guard secret.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess else { throw ENSRegistrationError.random }
      let hash = try await read("makeCommitmentWithConfig(string,address,bytes32,address,address)", [
        .dynamic(Data(label.utf8)), .word(ownerWord), .word(secret), .word(try Self.address(Self.resolver)), .word(ownerWord)
      ])
      guard hash.count == 32 else { throw ENSRegistrationError.invalidResponse }
      let current = try await limit(Self.controller, Self.encode("commit(bytes32)", [.word(hash)]))
      let recordGas = try? await recordsLimit(senderless: true)
      let reverseGas: Int?
      if reverse { reverseGas = try? await reverseLimit() } else { reverseGas = 0 }
      let total = recordGas.flatMap { records in reverseGas.map { current + 280_000 + records + $0 } }
      return (current, total, 0)
    case .register:
      guard let commitment else { throw ENSRegistrationError.missingCommitment }
      let label = try Self.label(commitment.name)
      let ownerWord = try Self.address(owner)
      let data = Self.encode("registerWithConfig(string,address,uint256,bytes32,address,address)", [
        .dynamic(Data(label.utf8)), .word(ownerWord), .word(Self.uint(commitment.duration)), .word(try loadSecret(commitment)),
        .word(try Self.address(Self.resolver)), .word(ownerWord)
      ])
      var buffered = try await rentPrice(label, duration: commitment.duration) * Decimal(string: "1.1")!
      var value = Decimal()
      NSDecimalRound(&value, &buffered, 0, .up)
      let current = try await limit(Self.controller, data, value)
      let recordGas = try await recordsLimit(currentResolver: false)
      let reverseGas: Int
      if reverse { reverseGas = try await reverseLimit() } else { reverseGas = 0 }
      return (current + recordGas + reverseGas, current + recordGas + reverseGas, value)
    case .renew:
      guard duration > 0 else { throw ENSRegistrationError.invalidDuration }
      let label = try Self.label(name)
      let data = Self.encode("renew(string,uint256)", [.dynamic(Data(label.utf8)), .word(Self.uint(duration))])
      var buffered = try await rentPrice(label, duration: duration) * Decimal(string: "1.1")!
      var value = Decimal()
      NSDecimalRound(&value, &buffered, 0, .up)
      let current = try await limit(Self.controller, data, value)
      return (current, current, value)
    case .records:
      let current = try await recordsLimit()
      let reverseGas: Int
      if reverse { reverseGas = try await reverseLimit() } else { reverseGas = 0 }
      guard current > 0 else { throw ENSRegistrationError.invalidResponse }
      return (current + reverseGas, current + reverseGas, 0)
    case .primary:
      let current = try await reverseLimit()
      return (current, current, 0)
    }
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

  func reconcileRegistration(_ commitment: ENSCommitment) async throws {
    guard let hash = commitment.registerTransactionHash else { return }
    let replacement = commitment.registerTransactionNonce.flatMap { nonce in
      PendingSendStore.forAddress(commitment.owner).first { $0.chainID == network.chainID && $0.nonce == nonce }
    }
    let originalReceipt = try await network.rpc.transactionReceipt(hash: hash)
    let replacementReceipt: TransactionReceipt?
    if let replacement, replacement.hash != hash {
      replacementReceipt = try await network.rpc.transactionReceipt(hash: replacement.hash)
    } else { replacementReceipt = nil }

    if let receipt = originalReceipt ?? replacementReceipt {
      if receipt.status {
        if originalReceipt == nil {
          guard let node = EnsResolver.namehash(commitment.name) else { throw ENSRegistrationError.invalidName }
          let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"
          let result = try await network.rpc.ethCall(to: registry, data: "0x02571be3" + node.dropFirst(2))
          guard result.hasPrefix("0x"), result.count == 66 else { throw ENSRegistrationError.invalidResponse }
          if ("0x" + result.suffix(40)).lowercased() != commitment.owner.lowercased() {
            try resetRegistration(commitment)
            return
          }
        }
        try discard(commitment)
      } else {
        try resetRegistration(commitment)
      }
    } else if !(try await network.rpc.transactionExists(hash: replacement?.hash ?? hash)) {
      try resetRegistration(commitment)
    }
  }

  private func resetRegistration(_ commitment: ENSCommitment) throws {
    var updated = commitment
    updated.registerTransactionHash = nil
    updated.registerTransactionNonce = nil
    try update(updated, secret: loadSecret(commitment))
  }

  private func clearPreferences(_ commitment: ENSCommitment) {
    UserDefaults.standard.removeObject(forKey: "ens.reverse.\(commitment.id.uuidString)")
    UserDefaults.standard.removeObject(forKey: "ens.records.applied.\(commitment.id.uuidString)")
  }


  func discard(_ commitment: ENSCommitment) throws {
    let status = SecItemDelete(keychainQuery(commitment.id) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw ENSRegistrationError.keychain }
    clearPreferences(commitment)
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

  private func update(_ commitment: ENSCommitment, secret: Data) throws {
    let data = try JSONEncoder().encode(StoredCommitment(commitment: commitment, secret: secret))
    guard SecItemUpdate(keychainQuery(commitment.id) as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess else {
      throw ENSRegistrationError.keychain
    }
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

  private func send(to: String, data: Data, value: Decimal, owner: String, waitForConfirmation: Bool = true,
                    nonce: Int? = nil, action: String = "ens_commit", senderlessEstimate: Bool = false,
                    onBroadcast: ((String, Int) throws -> Void)? = nil) async throws -> String {
    try await checkNetwork()
    let rpc = network.rpc
    let gas: Decimal
    if senderlessEstimate { gas = try await estimateCommitRecordsGas(data) }
    else { gas = try await rpc.estimateGas(from: owner, to: to, value: value, data: data) }
    let suggestions: SendGasSuggestions
    if let gasSuggestions { suggestions = gasSuggestions }
    else { suggestions = try await SendGasSuggestions.fetch(network: network) }
    guard suggestions.isEIP1559 else { throw ENSRegistrationError.invalidResponse }
    let limit = NSDecimalNumber(decimal: gas).intValue
    guard limit > 0, limit <= Int.max / 12 else { throw ENSRegistrationError.invalidResponse }
    let priority = gasSpeed == .custom ? (customFee?.priority ?? 0) : suggestions.priority(for: gasSpeed)
    let maximum = gasSpeed == .custom ? (customFee?.base ?? 0) + priority : suggestions.maxFee(for: gasSpeed)
    guard maximum > 0, priority >= 0, maximum >= priority,
          let base = Decimal(string: suggestions.data.currentBaseFee), maximum >= base else {
      throw ENSRegistrationError.invalidResponse
    }
    let paddedLimit = (limit * 11 + 9) / 10
    let required = value + Decimal(paddedLimit) * maximum
    guard try await rpc.balance(address: owner) >= required else { throw ENSRegistrationError.insufficientETH }
    let transactionNonce: Int
    if let nonce { transactionNonce = nonce }
    else { transactionNonce = try await rpc.nonce(address: owner) }
    let input = try TransferSigner.contractCallInput(to: to, valueWei: AmountFormatting.plainString(value), data: data,
      fee: .eip1559(maxFee: AmountFormatting.plainString(maximum),
                    priorityFee: AmountFormatting.plainString(priority)), gasLimit: paddedLimit,
      nonce: transactionNonce, chainId: network.chainID)
    let hash = try await rpc.sendRawTransaction(signedHex: TransferSigner.sign(input))
    if !waitForConfirmation {
      PendingSendStore.save(PendingSend(hash: hash, from: owner, to: to, contract: nil, amountUnits: AmountFormatting.plainString(value),
        gasLimit: paddedLimit, nonce: transactionNonce, chainID: network.chainID, symbol: "ETH", assetName: "Ethereum",
        iconURL: nil, decimals: 18, createdAt: Date(), action: action,
        maxFee: AmountFormatting.plainString(maximum), priorityFee: AmountFormatting.plainString(priority),
        gasPricingType: "eip1559", call: PendingSend.Call(to: to, value: AmountFormatting.plainString(value), data: data)))
    }
    try onBroadcast?(hash, transactionNonce)
    if waitForConfirmation { try await SwapSigner.waitForReceipt(hash, rpc: rpc) }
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
