// EIP-7702: 0x04 || rlp([chain_id, nonce, priority_fee, max_fee, gas, to, value, data,
// access_list, authorization_list, y_parity, r, s]). Only the account itself is the destination.
import Foundation
import WalletCore

struct DelegationTransaction {
  static let zeroAddress = "0x0000000000000000000000000000000000000000"
  let account: String
  let chainId: Int
  let nonce: Int
  let gas: Int
  let priorityFee: String
  let maxFee: String
  let value: String
  let data: Data
  let authorization: WalletService.Authorization

  static func quantity(_ decimal: String) throws -> String {
    let value = try decimalBytes(decimal).hexString.drop(while: { $0 == "0" })
    return value.isEmpty ? "0x0" : "0x" + value
  }

  private static func decimalBytes(_ decimal: String) throws -> Data {
    guard !decimal.isEmpty, decimal.utf8.allSatisfy({ (48...57).contains($0) }) else { throw TransferError.invalidAmount }
    let digits = decimal.drop(while: { $0 == "0" })
    guard digits.count <= 78 else { throw TransferError.invalidAmount }
    let bytes = Data.bigEndianDecimal(String(digits))
    guard bytes.count <= 32 else { throw TransferError.invalidAmount }
    return bytes
  }

  func fields() throws -> Data {
    let auth = authorization
    guard AddressValidation.isValidAddress(account), chainId > 0, nonce >= 0, nonce < Int.max, gas > 0,
          auth.chainId == chainId, auth.nonce == nonce + 1, auth.yParity <= 1,
          auth.address.lowercased() == DelegationExecutionService.implementation.lowercased() || auth.address == Self.zeroAddress,
          let target = Data(hexString: String(account.dropFirst(2))), let implementation = Data(hexString: String(auth.address.dropFirst(2))),
          auth.r.hasPrefix("0x"), auth.s.hasPrefix("0x"), let r = Data(hexString: String(auth.r.dropFirst(2))), r.count == 32,
          let s = Data(hexString: String(auth.s.dropFirst(2))), s.count == 32 else { throw WalletError.signingFailed("Invalid delegation transaction") }
    if auth.address == Self.zeroAddress { guard data.isEmpty, try Self.decimalBytes(value).isEmpty else { throw TransferError.invalidAmount } }
    let priority = try Self.decimalBytes(priorityFee), maximum = try Self.decimalBytes(maxFee)
    guard priority.count < maximum.count || (priority.count == maximum.count && !maximum.lexicographicallyPrecedes(priority)) else {
      throw TransferError.invalidAmount
    }
    let scalarFields = [Data.bigEndianInt(chainId), Data.bigEndianInt(nonce), priority, maximum, Data.bigEndianInt(gas), target,
                        try Self.decimalBytes(value), data]
    var fields = scalarFields.reduce(into: Data()) { $0.append(Self.bytes($1)) }
    fields.append(Self.list(Data()))
    let authFields = [Data.bigEndianInt(chainId), implementation, Data.bigEndianInt(auth.nonce), Data.bigEndianInt(Int(auth.yParity)),
                      Data(r.drop(while: { $0 == 0 })), Data(s.drop(while: { $0 == 0 }))]
    fields.append(Self.list(Self.list(authFields.reduce(into: Data()) { $0.append(Self.bytes($1)) })))
    return fields
  }

  func signed(fields: Data, signature: Data) -> Data {
    let parity = Self.bytes(Data.bigEndianInt(Int(signature[64])))
    let r = Self.bytes(Data(signature.prefix(32).drop(while: { $0 == 0 })))
    let s = Self.bytes(Data(signature[32..<64].drop(while: { $0 == 0 })))
    return Data([0x04]) + Self.list(fields + parity + r + s)
  }

  static func list(_ payload: Data) -> Data { prefixed(payload, short: 0xc0, long: 0xf7) }
  private static func bytes(_ payload: Data) -> Data {
    if payload.count == 1, payload[payload.startIndex] < 0x80 { return payload }
    return prefixed(payload, short: 0x80, long: 0xb7)
  }
  private static func prefixed(_ payload: Data, short: UInt8, long: UInt8) -> Data {
    if payload.count <= 55 { return Data([short + UInt8(payload.count)]) + payload }
    let length = Data.bigEndianInt(payload.count)
    return Data([long + UInt8(length.count)]) + length + payload
  }
}
