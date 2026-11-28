// Port of @rainbow-me/sdk dist/index.js:5466-5487,5518-5550,5578-5606,5685-5696,5730-5744,11558-11606.
import Foundation
import WalletCore

struct DelegatedWalletProgram {
  enum Request {
    case signAuthorization(chainId: Int, address: String, nonce: Int)
    case signTypedData([String: Any])
    case signMessage(raw: String)
    case signText(String)
    case sendTransaction(chainId: Int, call: RelayCall)

    var wire: [String: Any] {
      switch self {
      case .signAuthorization(let chainId, let address, let nonce):
        return ["kind": "signAuthorization", "authorization": ["chainId": chainId, "address": address, "nonce": nonce]]
      case .signTypedData(let typedData):
        return ["kind": "signTypedData", "typedData": typedData]
      case .signMessage(let raw): return ["kind": "signMessage", "message": ["raw": raw]]
      case .signText(let text): return ["kind": "signMessage", "message": ["text": text]]
      case .sendTransaction(let chainId, let call):
        var transaction: [String: Any] = ["chainId": chainId]
        for (key, value) in call.wire { transaction[key] = value }
        return ["kind": "sendTransaction", "transaction": transaction]
      }
    }
  }
  enum Result {
    case authorization(DelegationSigner.Authorization)
    case signature(String)
    case transactionHash(String)
  }
  enum Failure: Error { case invalidInput }

  static let signedTypes: [String: [[String: String]]] = [
    "Call": [["name": "to", "type": "address"], ["name": "value", "type": "uint256"], ["name": "data", "type": "bytes"]],
    "BatchedCall": [["name": "calls", "type": "Call[]"], ["name": "revertOnFailure", "type": "bool"]],
    "SignedBatchedCall": [["name": "batchedCall", "type": "BatchedCall"], ["name": "nonce", "type": "uint256"],
                          ["name": "keyHash", "type": "bytes32"], ["name": "executor", "type": "address"],
                          ["name": "deadline", "type": "uint256"]]
  ]

  static func build(chainId: Int, account: String, implementation: String, calls: [RelayCall],
                    sequence: String, authorizationNonce: Int?) throws -> [Request] {
    let trimmedSequence = String(sequence.drop(while: { $0 == "0" }))
    let normalizedSequence = trimmedSequence.isEmpty ? "0" : trimmedSequence
    guard chainId > 0, AddressValidation.isValidAddress(account), AddressValidation.isValidAddress(implementation),
          !sequence.isEmpty, sequence.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
          trimmedSequence.count <= 20, Data.bigEndianDecimal(normalizedSequence).count <= 8,
          authorizationNonce.map({ $0 >= 0 }) ?? true else {
      throw Failure.invalidInput
    }
    let normalizedCalls = try calls.map { call -> [String: String] in
      guard AddressValidation.looksLikeAddress(call.to), call.data.hasPrefix("0x"),
            Data(hexString: call.data) != nil else { throw Failure.invalidInput }
      return ["to": call.to, "value": try decimalValue(call.value), "data": call.data]
    }
    let zeroAddress = "0x0000000000000000000000000000000000000000"
    let typedData: [String: Any] = [
      "domain": ["name": DelegationProtocol.name, "version": DelegationProtocol.version, "chainId": chainId, "verifyingContract": account,
                 "salt": "0x" + String(repeating: "0", count: 24) + implementation.dropFirst(2).lowercased()],
      "types": signedTypes, "primaryType": "SignedBatchedCall",
      "message": ["batchedCall": ["calls": normalizedCalls, "revertOnFailure": true], "nonce": normalizedSequence,
                  "keyHash": "0x" + String(repeating: "0", count: 64), "executor": zeroAddress, "deadline": "0"]
    ]
    var requests: [Request] = []
    if let authorizationNonce { requests.append(.signAuthorization(chainId: chainId, address: implementation, nonce: authorizationNonce)) }
    requests.append(.signTypedData(typedData))
    return requests
  }

  // SDK src/relay/executeProof.ts: signMessage over the raw 32-byte execution digest.
  @MainActor
  static func signExecutionDigest(_ digest: String, account: String, wallet: WalletService) async throws -> String {
    guard digest.hasPrefix("0x"), let bytes = Data(hexString: digest), bytes.count == 32 else { throw Failure.invalidInput }
    return try await DelegationSigner(wallet: wallet).signMessage(bytes, account: account)
  }

  @MainActor
  static func sign(_ request: Request, account: String, chainId: Int, wallet: WalletService) async throws -> Result {
    switch request {
    case .signAuthorization(let chainId, let address, let nonce):
      return .authorization(try await DelegationSigner(wallet: wallet).signAuthorization(account: account, chainId: chainId, contract: address, nonce: nonce))
    case .signMessage(let raw):
      guard let data = Data(hexString: raw) else { throw Failure.invalidInput }
      return .signature(try await DelegationSigner(wallet: wallet).signMessage(data, account: account))
    case .signText(let text):
      return .signature(try await DelegationSigner(wallet: wallet).signMessage(Data(text.utf8), account: account))
    case .sendTransaction(let chain, let call):
      guard chain == chainId, let network = TransferNetwork.broadcasting(chainId: chainId) else { throw Failure.invalidInput }
      return .transactionHash(try await DelegationRPC(network: network).broadcastRelayTransaction(call, account: account, wallet: wallet))
    case .signTypedData(let typedData):
      var document = typedData
      guard var types = document["types"] as? [String: Any], let domain = document["domain"] as? [String: Any] else { throw Failure.invalidInput }
      if types["EIP712Domain"] == nil {
        let fields = [("name", "string"), ("version", "string"), ("chainId", "uint256"), ("verifyingContract", "address"), ("salt", "bytes32")]
        types["EIP712Domain"] = fields.compactMap { name, type in domain[name] == nil ? nil : ["name": name, "type": type] }
      }
      document["types"] = types
      guard let json = String(data: try JSONSerialization.data(withJSONObject: document), encoding: .utf8) else {
        throw Failure.invalidInput
      }
      return .signature(try await DelegationSigner(wallet: wallet).signTypedData(json, account: account))
    }
  }

  static func decimalValue(_ value: String) throws -> String {
    if !value.hasPrefix("0x") {
      guard !value.isEmpty, value.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { throw Failure.invalidInput }
      let digits = String(value.drop(while: { $0 == "0" }))
      guard digits.count <= 78, Data.bigEndianDecimal(digits).count <= 32 else { throw Failure.invalidInput }
      return digits.isEmpty ? "0" : digits
    }
    let raw = String(value.dropFirst(2))
    guard !raw.isEmpty, raw.count <= 64,
          let bytes = Data(hexString: raw.count.isMultiple(of: 2) ? raw : "0" + raw) else { throw Failure.invalidInput }
    var digits = [Int](repeating: 0, count: 1)
    for byte in bytes {
      var carry = Int(byte)
      for index in digits.indices {
        let result = digits[index] * 256 + carry
        digits[index] = result % 10
        carry = result / 10
      }
      while carry > 0 { digits.append(carry % 10); carry /= 10 }
    }
    return digits.reversed().map(String.init).joined()
  }
}
