// Port of @rainbow-me/sdk dist/index.js:3556-3575,9490-9522 (delegationIndicator.ts and nonceSequence.ts).
import Foundation
import WalletCore

struct DelegationRPC {
  enum Failure: LocalizedError {
    case chainMismatch

    var errorDescription: String? { "This swap network is not supported." }
  }
  let network: TransferNetwork
  private let nonceSequenceSlot = "3b86514c5c56b21f08d8e56ab090292e07c2483b3e667a2a45849dcb71368604"

  func delegatedContract(account: String) async throws -> String? {
    guard AddressValidation.isValidAddress(account) else { throw WalletError.invalidAddress }
    let code = try await call("eth_getCode", [account, "latest"])
    return DelegationStatusClient.delegatedContract(runtimeCode: code)
  }

  func signedExecuteSequence(account: String) async throws -> UInt64 {
    guard AddressValidation.isValidAddress(account), let slot = Data(hexString: nonceSequenceSlot) else { throw WalletError.invalidAddress }
    let key = "0x" + Hash.keccak256(data: Data(repeating: 0, count: 32) + slot).hexString
    let raw = try await call("eth_getStorageAt", [account, key, "latest"])
    if raw == "0x" { return 0 }
    guard raw.hasPrefix("0x"), raw.count > 2, raw.count <= 66, raw.dropFirst(2).utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
      throw RPCError.badResponse
    }
    let digits = raw.dropFirst(2).drop(while: { $0 == "0" })
    if digits.isEmpty { return 0 }
    guard digits.count <= 16, let result = UInt64(digits, radix: 16) else { throw RPCError.badResponse }
    return result
  }

  func latestNonce(account: String) async throws -> Int {
    let raw = try await call("eth_getTransactionCount", [account, "latest"])
    guard raw.hasPrefix("0x"), let nonce = Int(raw.dropFirst(2), radix: 16), nonce >= 0,
          nonce <= 9_007_199_254_740_991 else { throw RPCError.badResponse }
    return nonce
  }

  // SDK createRuntimeVerifier, baseCalibur profile. Verify the implementation, not the account indicator.
  func verifyRuntime(contract: String) async throws {
    func keccak(_ string: String) -> Data { Hash.keccak256(data: Data(string.utf8)) }
    func read(_ signature: String, argument: String = "") async throws -> Data {
      let result = try await network.rpc.ethCall(to: contract, data: "0x" + keccak(signature).prefix(4).hexString + argument)
      guard result.hasPrefix("0x"), let bytes = Data(hexString: String(result.dropFirst(2))) else { throw RPCError.badResponse }
      return bytes
    }
    func dynamicBytes(_ encoded: Data) throws -> Data {
      guard encoded.count >= 64, encoded.prefix(32) == Data(repeating: 0, count: 31) + Data([32]),
            encoded[32..<56].allSatisfy({ $0 == 0 }) else { throw RPCError.badResponse }
      let size = encoded[56..<64].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
      guard size <= UInt64(encoded.count - 64) else { throw RPCError.badResponse }
      return encoded.subdata(in: 64..<(64 + Int(size)))
    }
    let code = try await call("eth_getCode", [contract, "latest"])
    guard code.hasPrefix("0x"), let bytes = Data(hexString: String(code.dropFirst(2))),
          Hash.keccak256(data: bytes).hexString == DelegationProtocol.runtimeHash else {
      throw DelegationExecutionService.Failure.runtimeMismatch
    }
    for prefix in ["0100", "0101"] {
      let mode = prefix + String(repeating: "0", count: 60)
      guard try await read("supportsExecutionMode(bytes32)", argument: mode) == Data(repeating: 0, count: 31) + Data([1]) else {
        throw DelegationExecutionService.Failure.runtimeMismatch
      }
    }
    let namespace = try dynamicBytes(await read("namespaceAndVersion()"))
    let domain = try dynamicBytes(await read("domainBytes()"))
    let chain = Data.bigEndianInt(network.chainID)
    guard namespace == Data(DelegationProtocol.namespace.utf8), domain.count >= 160,
          domain.prefix(32) == keccak(DelegationProtocol.name), domain[32..<64] == keccak(DelegationProtocol.version),
          domain[64..<96] == Data(repeating: 0, count: 32 - chain.count) + chain,
          domain[96..<108].allSatisfy({ $0 == 0 }),
          domain[108..<128].hexString == contract.dropFirst(2).lowercased() else {
      throw DelegationExecutionService.Failure.runtimeMismatch
    }
  }

  func call(_ method: String, _ params: [Any]) async throws -> String {
    guard let result = try await rpcResult(method, params) as? String else { throw RPCError.badResponse }
    return result
  }

  func rpcResult(_ method: String, _ params: [Any]) async throws -> Any {
    guard try await network.rpc.chainID() == network.chainID else { throw Failure.chainMismatch }
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw RPCError.badResponse }
    if let error = json["error"] as? [String: Any], let message = error["message"] as? String { throw RPCError.node(message) }
    guard let result = json["result"], !(result is NSNull) else { throw RPCError.badResponse }
    return result
  }
}
