import Foundation
import WalletCore

// LedgerSigner.ts:186-211: serialize the unsigned transaction, then append the device signature.
struct LedgerTransaction {
  let fields: [Data]
  let chainID: UInt64
  let typed: Bool
  let contractAddress: Data
  let callData: Data

  init(_ input: EthereumSigningInput) throws {
    guard input.chainID.count <= 8, !input.chainID.isEmpty else { throw LedgerError.invalidData }
    chainID = input.chainID.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    guard chainID > 0, chainID <= (UInt64.max - 36) / 2 else { throw LedgerError.invalidData }
    let to: Data
    if input.toAddress.isEmpty { to = Data() }
    else {
      let text = input.toAddress.hasPrefix("0x") ? String(input.toAddress.dropFirst(2)) : input.toAddress
      guard let address = Data(hexString: text), address.count == 20 else { throw LedgerError.invalidData }
      to = address
    }
    let value: Data, data: Data
    switch input.transaction.transactionOneof {
    case .transfer(let transfer): value = transfer.amount; data = transfer.data
    case .contractGeneric(let call): value = call.amount; data = call.data
    default: throw LedgerError.invalidData
    }
    contractAddress = to
    callData = data
    typed = input.txMode == .enveloped
    if typed {
      fields = [input.chainID, input.nonce, input.maxInclusionFeePerGas, input.maxFeePerGas, input.gasLimit, to, value, data]
    } else {
      guard input.txMode == .legacy else { throw LedgerError.invalidData }
      fields = [input.nonce, input.gasPrice, input.gasLimit, to, value, data]
    }
  }

  struct Encoding {
    let payload: Data
    let finalChunkStart: Int?
  }

  var encoding: Encoding {
    if typed {
      return Encoding(payload: Data([2]) + Self.list(fields.map(Self.bytes) + [Data([0xc0])]), finalChunkStart: nil)
    }
    let chain = Self.bytes(Self.integer(chainID))
    let payload = Self.list((fields + [Self.integer(chainID), Data(), Data()]).map(Self.bytes))
    return Encoding(payload: payload, finalChunkStart: payload.count - chain.count - 2)
  }

  func signed(_ signature: LedgerSignature) throws -> Data {
    let parity: UInt64
    if typed {
      if signature.v <= 1 { parity = UInt64(signature.v) }
      else if signature.v == 27 || signature.v == 28 { parity = UInt64(signature.v - 27) }
      else {
        let expected = UInt8(truncatingIfNeeded: chainID &* 2 &+ 35)
        parity = UInt64(signature.v &- expected)
      }
    } else {
      let expected = UInt8(truncatingIfNeeded: chainID &* 2 &+ 35)
      parity = signature.v == 27 || signature.v == 28 ? UInt64(signature.v - 27) : UInt64(signature.v &- expected)
    }
    guard parity <= 1 else { throw LedgerError.invalidData }
    let v = typed ? parity : chainID * 2 + 35 + parity
    let rs = [signature.r, signature.s].map { Data($0.drop(while: { $0 == 0 })) }
    let sig = [Self.integer(v)] + rs
    if typed { return Data([2]) + Self.list(fields.map(Self.bytes) + [Data([0xc0])] + sig.map(Self.bytes)) }
    return Self.list((fields + sig).map(Self.bytes))
  }

  private static func integer(_ value: UInt64) -> Data {
    var value = value, bytes = [UInt8]()
    while value > 0 { bytes.insert(UInt8(truncatingIfNeeded: value), at: 0); value >>= 8 }
    return Data(bytes)
  }
  private static func prefix(_ length: Int, short: UInt8, long: UInt8) -> Data {
    if length < 56 { return Data([short + UInt8(length)]) }
    let count = integer(UInt64(length))
    return Data([long + UInt8(count.count)]) + count
  }
  private static func bytes(_ value: Data) -> Data {
    if value.count == 1, let byte = value.first, byte < 128 { return value }
    return prefix(value.count, short: 0x80, long: 0xb7) + value
  }
  private static func list(_ values: [Data]) -> Data {
    let payload = values.reduce(into: Data()) { $0.append($1) }
    return prefix(payload.count, short: 0xc0, long: 0xf7) + payload
  }
}
