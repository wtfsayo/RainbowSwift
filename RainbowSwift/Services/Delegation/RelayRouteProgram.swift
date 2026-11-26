// SDK relay/walletProgram.ts, walletAuthority.ts and the prepared-execution wire codec.
import Foundation
import CoreFoundation
import WalletCore

extension DelegatedWalletProgram.Request {
  init(wire: [String: Any]) throws {
    let malformed = DelegatedWalletProgram.Failure.invalidInput
    func integer(_ value: Any?) throws -> Int {
      guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue >= 0,
            n.doubleValue <= 9_007_199_254_740_991, n.doubleValue.rounded() == n.doubleValue else { throw malformed }
      return n.intValue
    }
    switch wire["kind"] as? String {
    case "signAuthorization":
      guard let auth = wire["authorization"] as? [String: Any], let address = auth["address"] as? String,
            AddressValidation.isValidAddress(address) else { throw malformed }
      self = try .signAuthorization(chainId: integer(auth["chainId"]), address: address, nonce: integer(auth["nonce"]))
    case "signMessage":
      guard let msg = wire["message"] as? [String: Any] else { throw malformed }
      if let raw = msg["raw"] as? String, msg["text"] == nil, raw.hasPrefix("0x"), Data(hexString: raw) != nil { self = .signMessage(raw: raw) }
      else if let text = msg["text"] as? String, msg["raw"] == nil { self = .signText(text) }
      else { throw malformed }
    case "signTypedData":
      guard let typed = wire["typedData"] as? [String: Any], let domain = typed["domain"] as? [String: Any],
            let types = typed["types"] as? [String: Any], let primary = typed["primaryType"] as? String, !primary.isEmpty,
            let msg = typed["message"] as? [String: Any] else { throw malformed }
      self = .signTypedData(["domain": domain, "types": types, "primaryType": primary, "message": msg])
    case "sendTransaction":
      guard let tx = wire["transaction"] as? [String: Any], let to = tx["to"] as? String, AddressValidation.isValidAddress(to),
            let data = tx["data"] as? String, data.hasPrefix("0x"), Data(hexString: data) != nil, let value = tx["value"] as? String else { throw malformed }
      self = try .sendTransaction(chainId: integer(tx["chainId"]), call: .init(to: to, value: RelayFeeDerivation.Natural(value).decimal, data: data))
    default: throw malformed
    }
  }
}

extension DelegatedWalletProgram {
  static func routeAuthority(_ steps: [Request]) throws -> (code: UInt8, address: String) {
    let account: (UInt8, String) = (0, DelegationTransaction.zeroAddress)
    guard (1...2).contains(steps.count), case .signTypedData(let typed) = steps[steps.count - 1] else { return account }
    var authorization: String?
    if steps.count == 2 {
      guard case .signAuthorization(_, let address, _) = steps[0] else { return account }
      authorization = address
    }
    func hex(_ raw: Any?) -> Bool {
      guard let value = raw as? String, value.hasPrefix("0x") else { return false }
      return value.dropFirst(2).allSatisfy(\.isHexDigit)
    }
    func integer(_ raw: Any?) -> Bool {
      if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue >= 0 && n.doubleValue.rounded() == n.doubleValue }
      guard let text = raw as? String, !text.isEmpty else { return false }
      return text.utf8.allSatisfy { (48...57).contains($0) } || (text.count > 2 && hex(text))
    }
    func address(_ value: Any?) -> Bool { (value as? String).map(AddressValidation.isValidAddress) == true }
    guard typed["primaryType"] as? String == "SignedBatchedCall", let types = typed["types"] as? [String: Any],
          signedTypes.allSatisfy({ entry in
            guard let fields = types[entry.key] as? [[String: Any]], fields.count == entry.value.count else { return false }
            return zip(fields, entry.value).allSatisfy { lhs, rhs in lhs["name"] as? String == rhs["name"] && lhs["type"] as? String == rhs["type"] }
          }), let domain = typed["domain"] as? [String: Any], let chain = domain["chainId"] as? NSNumber,
          integer(chain), (domain["name"] as? String)?.isEmpty == false, (domain["version"] as? String)?.isEmpty == false,
          address(domain["verifyingContract"]), let salt = domain["salt"] as? String, hex(salt),
          let msg = typed["message"] as? [String: Any], hex(msg["keyHash"]), address(msg["executor"]),
          integer(msg["nonce"]), integer(msg["deadline"]), let batch = msg["batchedCall"] as? [String: Any],
          let flag = batch["revertOnFailure"] as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID(),
          let calls = batch["calls"] as? [[String: Any]], calls.allSatisfy({ address($0["to"]) && integer($0["value"]) && hex($0["data"]) }) else { return account }
    guard salt.utf8.count == 66 else { throw Failure.invalidInput }
    let contract = AddressValidation.checksumAddress("0x" + salt.suffix(40))
    if let authorization, contract.caseInsensitiveCompare(authorization) != .orderedSame { throw Failure.invalidInput }
    return (authorization == nil ? 1 : 2, contract)
  }
}
