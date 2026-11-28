// Port of src/features/polymarket/utils/polymarketWallet.ts
import Foundation
import WalletCore

// MARK: - HTTP

enum PolymarketHTTP {
  static func send(_ method: String, _ url: URL, headers: [String: String] = [:], body: String? = nil, timeout: TimeInterval = 60) async throws -> (data: Data, status: Int) {
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = timeout
    for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
    if let body { request.httpBody = Data(body.utf8) }
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return (data, http.statusCode)
  }

  static func url(_ base: String, _ path: String, query: [String: String] = [:]) throws -> URL {
    guard var components = URLComponents(string: base + path) else { throw URLError(.badURL) }
    if !query.isEmpty {
      components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    }
    guard let url = components.url else { throw URLError(.badURL) }
    return url
  }

  static func json(_ object: Any) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    guard let text = String(data: data, encoding: .utf8) else { throw URLError(.cannotParseResponse) }
    return text
  }

  static func jsonString(_ value: String) -> String {
    let data = (try? JSONSerialization.data(withJSONObject: [value], options: [.withoutEscapingSlashes])) ?? Data("[\"\"]".utf8)
    let text = String(data: data, encoding: .utf8) ?? "[\"\"]"
    return String(text.dropFirst().dropLast())
  }
}

// MARK: - Relayer

/// Port of @polymarket/builder-relayer-client 0.0.10 (`RelayClient`) as RN drives it (polymarketWallet.ts, relayExecution.ts,
/// relayResponse.ts): Safe `execTransaction` requests for Safe wallets, deposit-wallet batches (deploying the wallet first) for
/// deposit wallets, builder-authenticated through Rainbow's signing proxy.
enum PolymarketRelayer {
  struct Response: Sendable {
    let transactionID: String
    let state: String?
    let transactionHash: String?
  }

  static let stateMined = "STATE_MINED"
  static let stateConfirmed = "STATE_CONFIRMED"
  static let stateFailed = "STATE_FAILED"
  static let stateInvalid = "STATE_INVALID"

  private static let zeroAddress = "0x0000000000000000000000000000000000000000"
  /// RelayerClient.pollUntilState: maxPolls 100 (relayResponse.wait) at the default 2 s frequency.
  private static let maxPolls = 100
  private static let pollInterval: Duration = .seconds(2)

  /// RN `wallet.execute(transactions, description)` followed by `waitForRelayerTransaction`: submits the batch through the
  /// relayer, waits until it is mined, and confirms it on Polygon. Returns the transaction hash.
  @discardableResult
  static func execute(
    wallet: PolymarketWalletDescriptor, calls: [PolymarketCall], description: String, signer: PolymarketSigner? = nil
  ) async throws -> String {
    let signer = try await resolve(signer)
    let response = try await submit(wallet: wallet, calls: calls, description: description, signer: signer)
    return try await waitForTransaction(response, description: description)
  }

  /// polymarketWallet.ts `execute`: relayer submission only (deploying a deposit wallet on first use).
  static func submit(
    wallet: PolymarketWalletDescriptor, calls: [PolymarketCall], description: String, signer: PolymarketSigner? = nil
  ) async throws -> Response {
    guard !calls.isEmpty else { throw PolymarketError.failure("no transactions to execute") }
    let signer = try await resolve(signer)
    guard signer.address.caseInsensitiveCompare(wallet.owner) == .orderedSame else {
      throw PolymarketError.failure("[PolymarketClients] Signer does not belong to the captured account")
    }

    let response: Response
    switch wallet.kind {
    case .depositWallet:
      try await ensureDepositWalletDeployed(wallet, signer: signer)
      response = try await submitDepositWalletBatch(wallet: wallet, calls: calls, signer: signer)
    case .safe:
      response = try await submitSafeTransactions(wallet: wallet, calls: calls, description: description, signer: signer)
    }
    try assertAccepted(state: response.state, description: description)
    return response
  }

  private static func resolve(_ signer: PolymarketSigner?) async throws -> PolymarketSigner {
    if let signer { return signer }
    return try await PolymarketSigner.authenticated()
  }

  // MARK: Deposit wallet

  private static func ensureDepositWalletDeployed(_ wallet: PolymarketWalletDescriptor, signer: PolymarketSigner) async throws {
    if await PolymarketRelayerCache.shared.isDeployed(wallet.address) { return }
    if try await isDeployed(address: wallet.address, type: "WALLET") {
      await PolymarketRelayerCache.shared.markDeployed(wallet.address)
      return
    }

    let body = try PolymarketHTTP.json(["type": "WALLET-CREATE", "from": signer.address, "to": PolymarketConfig.depositWalletFactory])
    let deployment = try await post(body: body)
    try await waitForSettlement(deployment, description: "wallet deployment")
    await PolymarketRelayerCache.shared.markDeployed(wallet.address)
  }

  private static func submitDepositWalletBatch(
    wallet: PolymarketWalletDescriptor, calls: [PolymarketCall], signer: PolymarketSigner
  ) async throws -> Response {
    let nonce = try await fetchNonce(address: signer.address, type: "WALLET")
    let deadline = String(Int(Date().timeIntervalSince1970 + Double(PolymarketConfig.depositWalletBatchDeadlineSeconds)))
    let digest = try PolymarketEIP712.depositWalletBatchDigest(
      wallet: wallet.address, nonce: nonce.text, deadline: deadline, calls: calls
    )
    let signature = try signer.signHex(digest: digest)
    let request: [String: Any] = [
      "type": "WALLET",
      "from": signer.address,
      "to": PolymarketConfig.depositWalletFactory,
      "nonce": nonce.json,
      "signature": signature,
      "depositWalletParams": [
        "depositWallet": wallet.address,
        "deadline": deadline,
        "calls": calls.map { ["target": $0.to, "value": $0.value, "data": $0.data] },
      ] as [String: Any],
    ]
    return try await post(body: PolymarketHTTP.json(request))
  }

  // MARK: Safe

  private static func submitSafeTransactions(
    wallet: PolymarketWalletDescriptor, calls: [PolymarketCall], description: String, signer: PolymarketSigner
  ) async throws -> Response {
    let expectedSafe = try PolymarketWalletResolver.deriveSafe(owner: signer.address)
    guard expectedSafe.caseInsensitiveCompare(wallet.address) == .orderedSame else {
      throw PolymarketError.failure("[polymarket] Safe wallet does not belong to the signer")
    }
    guard try await isDeployed(address: expectedSafe, type: nil) else {
      throw PolymarketError.failure("safe not deployed")
    }

    let nonce = try await fetchNonce(address: signer.address, type: "SAFE")
    let transaction = try aggregate(calls)
    let digest = try PolymarketEIP712.safeTransactionHash(
      safe: expectedSafe, to: transaction.to, value: "0", data: try PolymarketCodec.data(hex: transaction.data),
      operation: transaction.operation, nonce: nonce.text
    )
    // builder/safe.ts: signer.signMessage(structHash) then splitAndPackSig (v 27/28 -> 31/32).
    var signature = try signer.signPersonal(digest)
    signature[64] += 4
    let request: [String: Any] = [
      "from": signer.address,
      "to": transaction.to,
      "proxyWallet": expectedSafe,
      "data": transaction.data,
      "nonce": nonce.json,
      "signature": PolymarketCodec.hex(signature),
      "signatureParams": [
        "gasPrice": "0",
        "operation": String(transaction.operation),
        "safeTxnGas": "0",
        "baseGas": "0",
        "gasToken": zeroAddress,
        "refundReceiver": zeroAddress,
      ],
      "type": "SAFE",
      "metadata": description,
    ]
    return try await post(body: PolymarketHTTP.json(request))
  }

  /// builder/safe.ts aggregateTransaction: one call is sent directly; several become a delegate-called MultiSend.
  private static func aggregate(_ calls: [PolymarketCall]) throws -> (to: String, data: String, operation: Int) {
    if calls.count == 1 { return (calls[0].to, calls[0].data, 0) }
    var packed = Data()
    for call in calls {
      let data = try PolymarketCodec.data(hex: call.data)
      // encodePacked(uint8 operation, address to, uint256 value, uint256 dataLength, bytes data); RN's `execute` forces value "0".
      packed.append(0)
      packed.append(try PolymarketCodec.addressBytes(call.to))
      packed.append(PolymarketCodec.word(uint: 0))
      packed.append(PolymarketCodec.word(uint: data.count))
      packed.append(data)
    }
    return (PolymarketConfig.safeMultisend, PolymarketCodec.multiSendCalldata(packed: packed), 1)
  }

  // MARK: Requests

  private struct Nonce {
    let text: String
    let json: Any
  }

  private static func fetchNonce(address: String, type: String) async throws -> Nonce {
    let object = try await get("/nonce", query: ["address": address, "type": type])
    guard let payload = object as? [String: Any], let value = payload["nonce"] else {
      throw PolymarketError.failure("[polymarket] Relayer returned an invalid nonce")
    }
    if let text = value as? String { return Nonce(text: text, json: text) }
    if let number = value as? NSNumber { return Nonce(text: number.stringValue, json: number) }
    throw PolymarketError.failure("[polymarket] Relayer returned an invalid nonce")
  }

  /// RelayClient.getDeployed.
  static func isDeployed(address: String, type: String?) async throws -> Bool {
    var query = ["address": address]
    if let type { query["type"] = type }
    let object = try await get("/deployed", query: query)
    guard let payload = object as? [String: Any], let deployed = payload["deployed"] as? Bool else {
      throw PolymarketError.failure("[polymarket] Relayer returned an invalid deployment status")
    }
    return deployed
  }

  private static func get(_ path: String, query: [String: String]) async throws -> Any {
    let (data, status) = try await PolymarketHTTP.send("GET", try PolymarketHTTP.url(PolymarketConfig.relayerURL, path, query: query))
    return try decode(data, status: status)
  }

  private static func decode(_ data: Data, status: Int) throws -> Any {
    guard (200..<300).contains(status) else {
      // http-helpers HttpClient.send wraps failures as JSON {"error":"request error","status":...}.
      let body = String(data: data, encoding: .utf8) ?? ""
      throw PolymarketError.failure("{\"error\":\"request error\",\"status\":\(status),\"data\":\(body.isEmpty ? "null" : body)}")
    }
    return try JSONSerialization.jsonObject(with: data)
  }

  /// RelayClient.sendAuthedRequest(POST, "/submit", body): remote builder-config headers, then the submission.
  private static func post(body: String) async throws -> Response {
    var headers = await builderHeaders(path: "/submit", body: body)
    headers["Content-Type"] = "application/json"
    let (data, status) = try await PolymarketHTTP.send(
      "POST", try PolymarketHTTP.url(PolymarketConfig.relayerURL, "/submit"), headers: headers, body: body
    )
    guard let payload = try decode(data, status: status) as? [String: Any], let id = payload["transactionID"] as? String else {
      throw PolymarketError.failure("[polymarket] Relayer returned an invalid submission response")
    }
    return Response(transactionID: id, state: payload["state"] as? String, transactionHash: payload["transactionHash"] as? String)
  }

  /// builder-signing-sdk BuilderConfig.generateBuilderHeaders (remote): POST {method, path, body} with the platform bearer token.
  private static func builderHeaders(path: String, body: String) async -> [String: String] {
    guard !Env.platformAPIKey.isEmpty, let url = URL(string: PolymarketConfig.signingURL) else { return [:] }
    do {
      let payload = try PolymarketHTTP.json(["method": "POST", "path": path, "body": body])
      let (data, status) = try await PolymarketHTTP.send(
        "POST", url, headers: ["Authorization": "Bearer \(Env.platformAPIKey)", "Content-Type": "application/json"], body: payload
      )
      guard (200..<300).contains(status), let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        Log.error("[polymarket] error calling remote signer: HTTP \(status)")
        return [:]
      }
      var headers: [String: String] = [:]
      for (name, value) in object {
        if let text = value as? String { headers[name] = text } else if let number = value as? NSNumber { headers[name] = number.stringValue }
      }
      return headers
    } catch {
      Log.error("[polymarket] error calling remote signer: \(error.localizedDescription)")
      return [:]
    }
  }

  // MARK: Waiting

  private struct Transaction {
    let state: String?
    let hash: String?
  }

  private static func transactions(id: String) async throws -> [Transaction] {
    guard let list = try await get("/transaction", query: ["id": id]) as? [[String: Any]] else { return [] }
    return list.map { Transaction(state: $0["state"] as? String, hash: $0["transactionHash"] as? String) }
  }

  /// relayExecution.ts waitForRelayerTransaction.
  static func waitForTransaction(_ response: Response, description: String) async throws -> String {
    if let hash = response.transactionHash, !hash.isEmpty {
      try assertAccepted(state: response.state, description: description)
      try await PolymarketChain.awaitConfirmation(hash: hash)
      return hash
    }

    let transaction = try await waitForSettlement(response, description: description)
    let hash = transaction.hash ?? ""
    if !hash.isEmpty { try await PolymarketChain.awaitConfirmation(hash: hash) }
    return hash
  }

  /// relayResponse.ts waitForRelayerSettlement: until the relayer observes the transaction as mined or confirmed.
  @discardableResult
  private static func waitForSettlement(_ response: Response, description: String) async throws -> Transaction {
    try assertAccepted(state: response.state, description: description)

    var transaction = try await pollUntilMined(id: response.transactionID)
    if transaction == nil { transaction = try await transactions(id: response.transactionID).first }
    if let transaction { try assertAccepted(state: transaction.state, description: description) }

    guard let transaction, transaction.state == stateMined || transaction.state == stateConfirmed else {
      throw PolymarketError.failure("[polymarket] \(description) did not confirm")
    }
    return transaction
  }

  /// RelayClient.pollUntilState([MINED, CONFIRMED], FAILED, 100): nil on failure or timeout.
  private static func pollUntilMined(id: String) async throws -> Transaction? {
    for _ in 0..<maxPolls {
      if let transaction = try await transactions(id: id).first {
        if transaction.state == stateMined || transaction.state == stateConfirmed { return transaction }
        if transaction.state == stateFailed { return nil }
      }
      // RN dependency @polymarket/builder-relayer-client 0.0.10, client.js pollUntilState defaults to 2 s.
      try await Task.sleep(for: pollInterval)
    }
    return nil
  }

  /// relayResponse.ts assertRelayerTransactionAccepted.
  static func assertAccepted(state: String?, description: String) throws {
    if state == stateFailed { throw PolymarketError.transactionFailed("[polymarket] \(description) failed") }
    if state == stateInvalid { throw PolymarketError.transactionFailed("[polymarket] \(description) rejected as invalid") }
  }
}

actor PolymarketRelayerCache {
  static let shared = PolymarketRelayerCache()
  private var deployed = Set<String>()

  func isDeployed(_ address: String) -> Bool { deployed.contains(address.lowercased()) }
  func markDeployed(_ address: String) { deployed.insert(address.lowercased()) }
}

// MARK: - Wallet resolution

/// Port of polymarketWalletKindStore.ts `resolvePolymarketWalletDescriptor`: the owner's Safe when the relayer reports it
/// deployed, otherwise the (possibly undeployed) deposit wallet.
enum PolymarketWalletResolver {
  actor Cache {
    static let shared = Cache()
    private var descriptors: [String: PolymarketWalletDescriptor] = [:]

    func descriptor(for owner: String) -> PolymarketWalletDescriptor? { descriptors[owner.lowercased()] }
    func store(_ descriptor: PolymarketWalletDescriptor) { descriptors[descriptor.owner.lowercased()] = descriptor }
  }

  static func descriptor(owner: String) async throws -> PolymarketWalletDescriptor {
    let owner = try PolymarketCodec.checksum(owner)
    if let cached = await Cache.shared.descriptor(for: owner) { return cached }

    let safe = try deriveSafe(owner: owner)
    let descriptor: PolymarketWalletDescriptor
    if try await PolymarketRelayer.isDeployed(address: safe, type: nil) {
      descriptor = PolymarketWalletDescriptor(address: safe, kind: .safe, owner: owner)
    } else {
      descriptor = PolymarketWalletDescriptor(address: try await deriveDepositWallet(owner: owner), kind: .depositWallet, owner: owner)
    }
    await Cache.shared.store(descriptor)
    return descriptor
  }

  static func resolveStoreWallet(owner: String) async throws -> String {
    guard AddressValidation.looksLikeAddress(owner), let bytes = Data(hexString: String(owner.dropFirst(2))), bytes.count == 20 else {
      throw URLError(.badURL)
    }
    let rpc = EthereumRPC(endpoint: URL(string: "https://polygon-bor-rpc.publicnode.com")!)
    let safe = try deriveSafe(owner: owner)
    if try await storeContractDeployed(safe, rpc: rpc) { return safe.lowercased() }
    return try await deriveDepositWallet(owner: owner, storeRPC: rpc).lowercased()
  }

  private static func storeContractDeployed(_ address: String, rpc: EthereumRPC) async throws -> Bool {
    var request = URLRequest(url: rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_getCode", "params": [address, "latest"]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let code = object["result"] as? String else { throw URLError(.badServerResponse) }
    return code != "0x"
  }

  private static func create2(factory: String, salt: Data, initCodeHash: Data) throws -> String {
    let hash = PolymarketCodec.keccak(Data([0xff]) + (try PolymarketCodec.addressBytes(factory)) + salt + initCodeHash)
    return try PolymarketCodec.checksum(PolymarketCodec.hex(Data(hash.suffix(20))))
  }

  /// builder/derive.ts deriveSafe.
  static func deriveSafe(owner: String) throws -> String {
    let initCodeHash = try PolymarketCodec.data(hex: "0x2bce2127ff07fb632d16c8347c4ebf501f4841168bed00d9e6ef715ddb6fcecf")
    return try create2(
      factory: PolymarketConfig.safeFactory, salt: PolymarketCodec.keccak(try PolymarketCodec.word(address: owner)), initCodeHash: initCodeHash
    )
  }

  /// RelayClient.deriveDepositWalletAddress: UUPS clone unless the factory has a beacon and the UUPS clone is not deployed.
  static func deriveDepositWallet(owner: String, storeRPC: EthereumRPC? = nil) async throws -> String {
    let factory = PolymarketConfig.depositWalletFactory
    // depositWalletArgs: abi.encode(address factory, bytes32 walletId) with walletId = left-padded owner.
    let args = try PolymarketCodec.word(address: factory) + PolymarketCodec.word(address: owner)
    let salt = PolymarketCodec.keccak(args)

    // initCodeHashERC1967: prefix(0x61003d3d8160233d3973 + (len(args) << 56)) | implementation | 0x6009 | const2 | const1 | args
    var uupsCode = try PolymarketCodec.data(hex: "0x61007d3d8160233d3973")
    uupsCode.append(try PolymarketCodec.addressBytes(PolymarketConfig.depositWalletImplementation))
    uupsCode.append(try PolymarketCodec.data(hex: "0x6009"))
    uupsCode.append(try PolymarketCodec.data(hex: "0x5155f3363d3d373d3d363d7f360894a13ba1a3210667c828492db98dca3e2076"))
    uupsCode.append(try PolymarketCodec.data(hex: "0xcc3735a920a3ca505d382bbc545af43d6000803e6038573d6000fd5b3d6000f3"))
    uupsCode.append(args)
    let uups = try create2(factory: factory, salt: salt, initCodeHash: PolymarketCodec.keccak(uupsCode))

    let beacon: Data?
    if let storeRPC {
      let result = try await storeRPC.ethCall(to: factory, data: "0x49493a4d")
      guard result.hasPrefix("0x"), let data = Data(hexString: String(result.dropFirst(2))), data.count >= 20 else {
        throw URLError(.cannotParseResponse)
      }
      let address = Data(data.suffix(20))
      beacon = address.allSatisfy { $0 == 0 } ? nil : address
    } else {
      beacon = try await PolymarketChain.depositWalletFactoryBeacon()
    }
    guard let beacon else { return uups }
    if let storeRPC {
      if try await storeContractDeployed(uups, rpc: storeRPC) { return uups }
    } else if try await PolymarketChain.isContractDeployed(uups) {
      return uups
    }

    // initCodeHashERC1967Beacon: prefix(0x6100523d8160233d3973 + (len(args) << 56)) | beacon | const3 | const2 | const1 | args
    var beaconCode = try PolymarketCodec.data(hex: "0x6100923d8160233d3973")
    beaconCode.append(beacon)
    beaconCode.append(try PolymarketCodec.data(hex: "0x60195155f3363d3d373d3d363d602036600436635c60da"))
    beaconCode.append(try PolymarketCodec.data(hex: "0x1b60e01b36527fa3f0ad74e5423aebfd80d3ef4346578335a9a72aeaee59ff6c"))
    beaconCode.append(try PolymarketCodec.data(hex: "0xb3582b35133d50545afa5036515af43d6000803e604d573d6000fd5b3d6000f3"))
    beaconCode.append(args)
    return try create2(factory: factory, salt: salt, initCodeHash: PolymarketCodec.keccak(beaconCode))
  }
}
