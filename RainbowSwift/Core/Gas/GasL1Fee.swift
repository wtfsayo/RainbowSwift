import Foundation

enum GasL1Fee {
  static func calculateL1Fee(network: TransferNetwork, from: String, to: String, value: Decimal, data: Data, gasLimit: Int) async throws -> Decimal {
    guard GasPolicy.supportsL1Fee(chainID: network.chainID) else { return 0 }
    guard let address = Data(hexString: String(to.dropFirst(2))), address.count == 20, value >= 0 else { throw RPCError.badResponse }
    let nonce = try await network.rpc.nonce(address: from)
    let fields = [Data.bigEndianInt(nonce), Data(), Data.bigEndianInt(gasLimit), address,
                  Data.bigEndianDecimal(AmountFormatting.plainString(value)), data]
    let payload = fields.reduce(into: Data()) { $0.append(rlpBytes($1)) }
    let serialized = rlpPrefix(length: payload.count, short: 0xc0, long: 0xf7) + payload
    func word(_ number: Int) -> Data {
      let bytes = Data.bigEndianInt(number)
      return Data(repeating: 0, count: 32 - bytes.count) + bytes
    }
    let padding = (32 - serialized.count % 32) % 32
    let call = Data([0x49, 0x94, 0x8e, 0x0e]) + word(32) + word(serialized.count) + serialized + Data(repeating: 0, count: padding)
    let result = try await network.rpc.ethCall(to: "0x420000000000000000000000000000000000000F", data: "0x" + call.hexString)
    guard let fee = Decimal(hexQuantity: result), fee >= 0 else { throw RPCError.badResponse }
    return fee
  }

  private static func rlpBytes(_ bytes: Data) -> Data {
    if bytes.count == 1, let byte = bytes.first, byte < 0x80 { return bytes }
    return rlpPrefix(length: bytes.count, short: 0x80, long: 0xb7) + bytes
  }

  private static func rlpPrefix(length: Int, short: UInt8, long: UInt8) -> Data {
    if length < 56 { return Data([short + UInt8(length)]) }
    let bytes = Data.bigEndianInt(length)
    return Data([long + UInt8(bytes.count)]) + bytes
  }
}
