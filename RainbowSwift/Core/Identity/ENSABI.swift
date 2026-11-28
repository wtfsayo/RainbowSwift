import Foundation
import WalletCore

enum ENSABI {
  enum ABIValue { case word(Data), dynamic(Data) }
  static func uint(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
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
}
