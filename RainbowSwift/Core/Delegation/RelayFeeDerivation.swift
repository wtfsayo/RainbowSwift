// Port of @rainbow-me/sdk dist/index.js:7045-7163,8869-8893 (src/relay/feeDerivation.ts).
import Foundation
import WalletCore

struct RelayFeeDerivation {
  struct Component { let code: String; let amount: String }
  let version: String
  let kind: String
  let sourceId: String
  let policyVersion: String
  let components: [Component]
  let subsidizedAmount: String
  let adjustmentBps: UInt32
  let adjustmentKind: String
  let roundingMode: String

  enum Failure: Error { case invalidValue, subsidyExceedsTotal, adjustmentTooHigh, feeMismatch, digestMismatch }

  func validate(expectedHash: String, expectedMaxFee: String, maxAdjustmentBps: UInt32 = 100, maxAbsoluteFee: String? = nil) throws {
    guard adjustmentBps <= maxAdjustmentBps else { throw Failure.adjustmentTooHigh }
    if let maxAbsoluteFee, try Natural(expectedMaxFee) > Natural(maxAbsoluteFee) { throw Failure.feeMismatch }
    guard kind == "PROVIDER_QUOTE" || kind == "BACKEND_ESTIMATE",
          adjustmentKind == "MARGIN" || adjustmentKind == "BUFFER",
          roundingMode == "FLOOR" || roundingMode == "CEIL" else { throw Failure.invalidValue }
    let amounts = try components.map { try Natural($0.amount) }
    let subsidy = try Natural(subsidizedAmount)
    let total = amounts.reduce(Natural.zero, +)
    guard total >= subsidy else { throw Failure.subsidyExceedsTotal }
    let base = total - subsidy
    let (quotient, remainder) = (base * adjustmentBps).divided(by: 10_000)
    let adjustment = roundingMode == "CEIL" && remainder != 0 ? quotient + Natural.one : quotient
    guard base + adjustment == (try Natural(expectedMaxFee)) else { throw Failure.feeMismatch }
    guard try hash() == expectedHash else { throw Failure.digestMismatch }
  }

  func hash() throws -> String {
    let encodedKind = string(kind)
    let encodedSource = string(sourceId)
    let encodedAdjustment = string(adjustmentKind)
    let encodedRounding = string(roundingMode)
    var componentHeads = Data(), componentTails = Data()
    for component in components {
      componentHeads.append(word(components.count * 32 + componentTails.count))
      componentTails.append(word(64))
      componentTails.append(try uint(component.amount))
      componentTails.append(string(component.code))
    }
    let componentArray = word(components.count) + componentHeads + componentTails
    var offset = 9 * 32
    var tuple = try uint(version)
    tuple.append(word(offset)); offset += encodedKind.count
    tuple.append(word(offset)); offset += encodedSource.count
    tuple.append(try uint(policyVersion))
    tuple.append(word(offset)); offset += componentArray.count
    tuple.append(try uint(subsidizedAmount))
    tuple.append(word(Int(adjustmentBps)))
    tuple.append(word(offset)); offset += encodedAdjustment.count
    tuple.append(word(offset))
    tuple.append(encodedKind); tuple.append(encodedSource); tuple.append(componentArray)
    tuple.append(encodedAdjustment); tuple.append(encodedRounding)
    return "0x" + Hash.keccak256(data: word(32) + tuple).hexString
  }

  private func uint(_ text: String) throws -> Data {
    guard !text.isEmpty, text.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { throw Failure.invalidValue }
    let digits = String(text.drop(while: { $0 == "0" }))
    guard digits.count <= 78 else { throw Failure.invalidValue }
    let bytes = Data.bigEndianDecimal(digits)
    guard bytes.count <= 32 else { throw Failure.invalidValue }
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }
  private func word(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }
  private func string(_ value: String) -> Data {
    let bytes = Data(value.utf8)
    return word(bytes.count) + bytes + Data(repeating: 0, count: (32 - bytes.count % 32) % 32)
  }

  struct Natural: Equatable, Comparable {
    // Base-10 digits, least significant first. Fee arithmetic can exceed 256 bits before the final comparison.
    private var digits: [UInt8]
    var decimal: String { String(decoding: digits.reversed().map { $0 + 48 }, as: UTF8.self) }
    static let zero = Natural(digits: [0])
    static let one = Natural(digits: [1])
    private init(digits: [UInt8]) {
      var digits = digits
      while digits.count > 1 && digits.last == 0 { digits.removeLast() }
      self.digits = digits
    }
    init(_ value: String) throws {
      guard !value.isEmpty, value.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { throw Failure.invalidValue }
      let trimmed = value.drop(while: { $0 == "0" })
      guard trimmed.count <= 78 else { throw Failure.invalidValue }
      let bytes = Data.bigEndianDecimal(String(trimmed))
      guard bytes.count <= 32 else { throw Failure.invalidValue }
      self.init(digits: trimmed.isEmpty ? [0] : trimmed.utf8.reversed().map { $0 - 48 })
    }
    static func < (lhs: Natural, rhs: Natural) -> Bool {
      if lhs.digits.count != rhs.digits.count { return lhs.digits.count < rhs.digits.count }
      return lhs.digits.reversed().lexicographicallyPrecedes(rhs.digits.reversed())
    }
    static func + (lhs: Natural, rhs: Natural) -> Natural {
      var result: [UInt8] = [], carry = 0
      for index in 0..<max(lhs.digits.count, rhs.digits.count) {
        let sum = Int(index < lhs.digits.count ? lhs.digits[index] : 0) + Int(index < rhs.digits.count ? rhs.digits[index] : 0) + carry
        result.append(UInt8(sum % 10)); carry = sum / 10
      }
      if carry > 0 { result.append(UInt8(carry)) }
      return Natural(digits: result)
    }
    static func - (lhs: Natural, rhs: Natural) -> Natural {
      var result: [UInt8] = [], borrow = 0
      for index in lhs.digits.indices {
        var difference = Int(lhs.digits[index]) - Int(index < rhs.digits.count ? rhs.digits[index] : 0) - borrow
        if difference < 0 { difference += 10; borrow = 1 } else { borrow = 0 }
        result.append(UInt8(difference))
      }
      return Natural(digits: result)
    }
    static func * (lhs: Natural, rhs: UInt32) -> Natural {
      var result: [UInt8] = [], carry: UInt64 = 0
      for digit in lhs.digits {
        let product = UInt64(digit) * UInt64(rhs) + carry
        result.append(UInt8(product % 10)); carry = product / 10
      }
      while carry > 0 { result.append(UInt8(carry % 10)); carry /= 10 }
      return Natural(digits: result)
    }
    func divided(by divisor: UInt32) -> (Natural, UInt32) {
      var quotient: [UInt8] = [], remainder: UInt32 = 0
      for digit in digits.reversed() {
        let current = remainder * 10 + UInt32(digit)
        quotient.append(UInt8(current / divisor)); remainder = current % divisor
      }
      return (Natural(digits: Array(quotient.reversed())), remainder)
    }
  }
}
