import Foundation
import WalletCore

/// Legacy EIP-155 transfer inputs. The private key is added only by WalletService.
enum TransferSigner {
  static func erc20TransferData(to: String, amountUnits: String) throws -> Data {
    guard AddressValidation.isValidAddress(to),
          let address = Data(hexString: String(to.dropFirst(2))),
          !amountUnits.isEmpty, amountUnits.allSatisfy({ $0 >= "0" && $0 <= "9" })
    else { throw WalletError.invalidAddress }
    let amount = Data.bigEndianDecimal(amountUnits)
    guard amount.count <= 32 else { throw TransferError.invalidAmount }
    return Data([0xa9, 0x05, 0x9c, 0xbb]) + Data(repeating: 0, count: 12) + address
      + Data(repeating: 0, count: 32 - amount.count) + amount
  }

  static func nativeInput(to: String, amountUnits: String, gasPriceWei: String, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    guard AddressValidation.isValidAddress(to) else { throw WalletError.invalidAddress }
    try validate(amountUnits, gasPriceWei, gasLimit, nonce, chainId)
    return EthereumSigningInput.with {
      $0.chainID = Data.bigEndianInt(chainId)
      $0.nonce = Data.bigEndianInt(nonce)
      $0.gasPrice = Data.bigEndianDecimal(gasPriceWei)
      $0.gasLimit = Data.bigEndianInt(gasLimit)
      $0.toAddress = to
      $0.txMode = .legacy
      $0.transaction = TW_Ethereum_Proto_Transaction.with {
        $0.transfer = TW_Ethereum_Proto_Transaction.Transfer.with { $0.amount = Data.bigEndianDecimal(amountUnits) }
      }
    }
  }

  static func tokenInput(contract: String, to: String, amountUnits: String, gasPriceWei: String, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    guard AddressValidation.isValidAddress(contract) else { throw WalletError.invalidAddress }
    try validate(amountUnits, gasPriceWei, gasLimit, nonce, chainId)
    let data = try erc20TransferData(to: to, amountUnits: amountUnits)
    return EthereumSigningInput.with {
      $0.chainID = Data.bigEndianInt(chainId)
      $0.nonce = Data.bigEndianInt(nonce)
      $0.gasPrice = Data.bigEndianDecimal(gasPriceWei)
      $0.gasLimit = Data.bigEndianInt(gasLimit)
      $0.toAddress = contract
      $0.txMode = .legacy
      $0.transaction = TW_Ethereum_Proto_Transaction.with {
        $0.contractGeneric = TW_Ethereum_Proto_Transaction.ContractGeneric.with { $0.data = data }
      }
    }
  }

  static func sign(_ input: EthereumSigningInput) throws -> String { try WalletService.shared.sign(input) }

  private static func validate(_ amount: String, _ price: String, _ limit: Int, _ nonce: Int, _ chain: Int) throws {
    guard [amount, price].allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0 >= "0" && $0 <= "9" } && Data.bigEndianDecimal($0).count <= 32 }),
          limit > 0, nonce >= 0, chain > 0 else { throw TransferError.invalidAmount }
  }
}

enum TransferError: LocalizedError {
  case invalidAmount
  var errorDescription: String? { "Invalid transfer amount or gas settings." }
}
