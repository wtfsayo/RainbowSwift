// Port of @rainbow-me/sdk dist/index.js:7404-7434 (src/relay/chainSetHash.ts).
import Foundation
import WalletCore

enum RelayChainSetHash {
  enum Failure: Error { case invalidChainIDs }

  static func hash(_ chainIDs: [Int]) throws -> String {
    guard !chainIDs.isEmpty, chainIDs.allSatisfy({ $0 > 0 && $0 <= 9_007_199_254_740_991 }) else {
      throw Failure.invalidChainIDs
    }
    let sorted = Array(Set(chainIDs)).sorted()
    func word(_ value: Int) -> Data {
      let bytes = Data.bigEndianInt(value)
      return Data(repeating: 0, count: 32 - bytes.count) + bytes
    }
    let domain = Data("rainbow-relay:chain-set:v1".utf8)
    let padding = (32 - domain.count % 32) % 32
    let encodedDomain = word(domain.count) + domain + Data(repeating: 0, count: padding)
    var encoded = word(64) + word(64 + encodedDomain.count) + encodedDomain + word(sorted.count)
    for chainID in sorted { encoded.append(word(chainID)) }
    return "0x" + Hash.keccak256(data: encoded).hexString
  }
}
