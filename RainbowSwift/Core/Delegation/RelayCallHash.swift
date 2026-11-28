// Port of @rainbow-me/sdk dist/index.js:8220-8235,8366-8401,8434-8451.
import Foundation
import WalletCore

struct RelayCall: Equatable {
  let to: String
  let value: String
  let data: String
}

struct RelayExecutionCommitment {
  let chainId: Int
  let account: String
  let authorityCode: UInt8
  let authorityAddress: String
  let value: String
  let calls: [RelayCall]
  let policyBindingHash: String
  let runtimeBindingHash: String
  let walletProgramHash: String
  let payer: String
  let feeChainId: Int
  let feeToken: String?
  let maxFee: String
  let clientRequestId: String
}

enum RelayABI {
  enum Failure: Error { case invalidValue }

  static func word(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  static func uint(_ value: String, hexadecimal: Bool = false) throws -> Data {
    var input = value
    if value.hasPrefix("0x") {
      guard hexadecimal else { throw Failure.invalidValue }
      let digits = value.dropFirst(2)
      guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
        throw Failure.invalidValue
      }
      let trimmed = digits.drop(while: { $0 == "0" })
      input = "0x" + (trimmed.isEmpty ? "0" : String(trimmed))
    }
    let bytes: Data
    do { bytes = Data.bigEndianDecimal(try DelegatedWalletProgram.decimalValue(input)) }
    catch { throw Failure.invalidValue }
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  static func address(_ value: String) throws -> Data {
    guard AddressValidation.looksLikeAddress(value), let bytes = Data(hexString: String(value.dropFirst(2))) else { throw Failure.invalidValue }
    return Data(repeating: 0, count: 12) + bytes
  }

  static func bytes32(_ value: String) throws -> Data {
    guard value.hasPrefix("0x"), let bytes = Data(hexString: String(value.dropFirst(2))), bytes.count == 32 else { throw Failure.invalidValue }
    return bytes
  }

  static func string(_ value: String) -> Data {
    let bytes = Data(value.utf8)
    return word(bytes.count) + bytes + Data(repeating: 0, count: (32 - bytes.count % 32) % 32)
  }
}

enum RelayCallHash {
  enum Failure: Error { case invalidCall, invalidValue }

  static func batch(_ calls: [RelayCall]) throws -> (calls: [RelayCall], value: String) {
    guard !calls.isEmpty else { throw Failure.invalidCall }
    var total = Data(repeating: 0, count: 32)
    let normalized = try calls.map { call in
      guard AddressValidation.isValidAddress(call.to), call.data.hasPrefix("0x"),
            Data(hexString: call.data) != nil else { throw Failure.invalidCall }
      let value = try uint(call.value)
      var carry = 0
      for i in total.indices.reversed() {
        let sum = Int(total[i]) + Int(value[i]) + carry
        total[i] = UInt8(truncatingIfNeeded: sum)
        carry = sum >> 8
      }
      guard carry == 0 else { throw Failure.invalidValue }
      let digits = value.hexString.drop(while: { $0 == "0" })
      return RelayCall(to: call.to, value: digits.isEmpty ? "0x0" : "0x" + digits, data: call.data)
    }
    return (normalized, try DelegatedWalletProgram.decimalValue("0x" + total.hexString))
  }

  static func executeCalldata(_ calls: [RelayCall]) throws -> Data {
    let selector = Hash.keccak256(data: Data("execute(((address,uint256,bytes)[],bool))".utf8)).prefix(4)
    return try selector + word(32) + word(64) + word(1) + encodeCalls(calls)
  }

  static func calls(_ calls: [RelayCall]) throws -> String {
    let array = try encodeCalls(calls)
    return "0x" + Hash.keccak256(data: word(32) + array).hexString
  }

  static func prepareIntent(_ calls: [RelayCall], value: String) throws -> String {
    let encoded = try word(1) + word(0) + uint(value) + word(128) + encodeCalls(calls)
    return "0x" + Hash.keccak256(data: encoded).hexString
  }

  static func prepareIntent(_ route: RelayAssetRoute) throws -> String {
    func asset(_ value: RelayAsset) throws -> Data {
      if let token = value.address {
        guard AddressValidation.isValidAddress(token) else { throw Failure.invalidCall }
        return try word(1) + address(token)
      }
      return Data(repeating: 0, count: 64)
    }
    guard route.destination.chainId > 0, route.recipient.map(AddressValidation.isValidAddress) ?? true else { throw Failure.invalidCall }
    let amount = route.amount.fields
    var head = try word(1) + word(1) + asset(route.sourceAsset)
    head.append(word(amount.exactInput ? 0 : 1))
    head.append(try uint(amount.amount))
    head.append(word(amount.limit == nil ? 0 : 1))
    head.append(try uint(amount.limit ?? "0"))
    head.append(word(9 * 32))
    head.append(word(route.destination.chainId))
    head.append(try asset(route.destination.asset))
    head.append(word(route.recipient == nil ? 0 : 1))
    head.append(try address(route.recipient ?? DelegationTransaction.zeroAddress))
    head.append(word(6 * 32))
    head.append(try encodeCalls(route.calls ?? []))
    return "0x" + Hash.keccak256(data: head).hexString
  }

  // SDK src/relay/intentHash.ts: hashIntent.
  static func execution(_ intent: RelayExecutionCommitment) throws -> String {
    guard intent.chainId > 0, intent.feeChainId >= 0, intent.payer == "user" || intent.payer == "sponsor" else {
      throw Failure.invalidValue
    }
    let feeToken = intent.feeToken ?? "0x0000000000000000000000000000000000000000"
    var head = word(1)
    head.append(word(intent.chainId))
    head.append(try address(intent.account))
    head.append(word(Int(intent.authorityCode)))
    head.append(try address(intent.authorityAddress))
    head.append(try uint(intent.value))
    head.append(word(16 * 32))
    head.append(try bytes32(intent.policyBindingHash))
    head.append(try bytes32(intent.runtimeBindingHash))
    head.append(try bytes32(intent.walletProgramHash))
    head.append(word(intent.payer == "user" ? 0 : 1))
    head.append(word(intent.feeChainId))
    head.append(word(intent.feeToken == nil ? 0 : 1))
    head.append(try address(feeToken))
    head.append(try uint(intent.maxFee))
    head.append(try bytes32(intent.clientRequestId))
    return "0x" + Hash.keccak256(data: try word(32) + head + encodeCalls(intent.calls)).hexString
  }
  private static func encodeCalls(_ calls: [RelayCall]) throws -> Data {
    var heads = Data()
    var tails = Data()
    for call in calls {
      guard AddressValidation.looksLikeAddress(call.to),
            call.data.hasPrefix("0x"), let data = Data(hexString: call.data) else {
        throw Failure.invalidCall
      }
      heads.append(word(calls.count * 32 + tails.count))
      let padding = (32 - data.count % 32) % 32
      tails.append(try address(call.to) + uint(call.value) + word(96)
                   + word(data.count) + data + Data(repeating: 0, count: padding))
    }
    return word(calls.count) + heads + tails
  }

  private static let word = RelayABI.word

  private static func address(_ value: String) throws -> Data {
    do { return try RelayABI.address(value) } catch { throw Failure.invalidCall }
  }

  private static func bytes32(_ value: String) throws -> Data {
    do { return try RelayABI.bytes32(value) } catch { throw Failure.invalidValue }
  }

  private static func uint(_ value: String) throws -> Data {
    do { return try RelayABI.uint(value, hexadecimal: true) } catch { throw Failure.invalidValue }
  }
}
