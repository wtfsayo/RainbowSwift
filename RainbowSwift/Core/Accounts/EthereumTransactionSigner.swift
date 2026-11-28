import Foundation
import WalletCore

enum EthereumTransactionSigner {
  static func sign(_ input: EthereumSigningInput, with key: PrivateKey) throws -> String {
    var keyed = input
    keyed.privateKey = key.data
    let output: EthereumSigningOutput = AnySigner.sign(input: keyed, coin: .ethereum)
    guard output.error == .ok else { throw WalletError.signingFailed(output.errorMessage) }
    return output.encoded.hexString
  }
}
