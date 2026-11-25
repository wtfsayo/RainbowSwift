import Foundation
import WalletCore

/// Transfer inputs. The private key is added only by WalletService.
enum TransferSigner {
  enum Fee {
    case legacy(String)
    case eip1559(maxFee: String, priorityFee: String)
  }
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
    try nativeInput(to: to, amountUnits: amountUnits, fee: .legacy(gasPriceWei), gasLimit: gasLimit, nonce: nonce, chainId: chainId)
  }

  static func nativeInput(to: String, amountUnits: String, fee: Fee, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    guard AddressValidation.isValidAddress(to) else { throw WalletError.invalidAddress }
    try validate(amountUnits, fee, gasLimit, nonce, chainId)
    var input = EthereumSigningInput.with {
      $0.chainID = Data.bigEndianInt(chainId)
      $0.nonce = Data.bigEndianInt(nonce)
      $0.gasLimit = Data.bigEndianInt(gasLimit)
      $0.toAddress = to
      $0.txMode = .legacy
      $0.transaction = TW_Ethereum_Proto_Transaction.with {
        $0.transfer = TW_Ethereum_Proto_Transaction.Transfer.with { $0.amount = Data.bigEndianDecimal(amountUnits) }
      }
    }
    apply(fee, to: &input)
    return input
  }

  static func tokenInput(contract: String, to: String, amountUnits: String, gasPriceWei: String, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    try tokenInput(contract: contract, to: to, amountUnits: amountUnits, fee: .legacy(gasPriceWei), gasLimit: gasLimit, nonce: nonce, chainId: chainId)
  }

  static func tokenInput(contract: String, to: String, amountUnits: String, fee: Fee, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    try validate(amountUnits, fee, gasLimit, nonce, chainId)
    let data = try erc20TransferData(to: to, amountUnits: amountUnits)
    return try contractCallInput(to: contract, valueWei: "0", data: data, fee: fee, gasLimit: gasLimit, nonce: nonce, chainId: chainId)
  }

  /// Arbitrary contract call (raw calldata plus optional ETH value): dapp eth_sendTransaction, swaps, approvals, ENS.
  /// An empty `to` with non-empty `data` is a contract creation (RLP `to` = empty bytes).
  static func contractCallInput(to: String, valueWei: String, data: Data, fee: Fee, gasLimit: Int, nonce: Int, chainId: Int) throws -> EthereumSigningInput {
    guard to.isEmpty ? !data.isEmpty : AddressValidation.isValidAddress(to) else { throw WalletError.invalidAddress }
    try validate(valueWei, fee, gasLimit, nonce, chainId)
    var input = EthereumSigningInput.with {
      $0.chainID = Data.bigEndianInt(chainId)
      $0.nonce = Data.bigEndianInt(nonce)
      $0.gasLimit = Data.bigEndianInt(gasLimit)
      $0.toAddress = to
      $0.transaction = TW_Ethereum_Proto_Transaction.with {
        $0.contractGeneric = TW_Ethereum_Proto_Transaction.ContractGeneric.with {
          $0.amount = Data.bigEndianDecimal(valueWei)
          $0.data = data
        }
      }
    }
    apply(fee, to: &input)
    return input
  }

  static func sign(_ input: EthereumSigningInput) async throws -> String { try await WalletService.shared.sign(input) }

  private static func apply(_ fee: Fee, to input: inout EthereumSigningInput) {
    switch fee {
    case .legacy(let price):
      input.txMode = .legacy
      input.gasPrice = Data.bigEndianDecimal(price)
    case .eip1559(let maxFee, let priorityFee):
      input.txMode = .enveloped
      input.maxFeePerGas = Data.bigEndianDecimal(maxFee)
      input.maxInclusionFeePerGas = Data.bigEndianDecimal(priorityFee)
    }
  }

  private static func validate(_ amount: String, _ fee: Fee, _ limit: Int, _ nonce: Int, _ chain: Int) throws {
    let prices: [String]
    switch fee {
    case .legacy(let price): prices = [price]
    case .eip1559(let maxFee, let priorityFee):
      guard let maximum = Decimal(string: maxFee), let priority = Decimal(string: priorityFee), maximum >= priority else { throw TransferError.invalidAmount }
      prices = [maxFee, priorityFee]
    }
    guard ([amount] + prices).allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0 >= "0" && $0 <= "9" } && Data.bigEndianDecimal($0).count <= 32 }),
          limit > 0, nonce >= 0, chain > 0 else { throw TransferError.invalidAmount }
  }
}

enum TransferError: LocalizedError {
  case invalidAmount
  var errorDescription: String? { "Invalid transfer amount or gas settings." }
}
