// SDK prepareIntentHash.ts, exactCallFeeAssets.ts, exactCallFees.ts and feePlanCodec.ts.
import Foundation
import WalletCore

enum RelayAsset: Equatable {
  case native
  case erc20(address: String)

  var address: String? { if case .erc20(let address) = self { return address }; return nil }
  var wire: [String: Any] { address.map { ["kind": "erc20", "address": $0] } ?? ["kind": "native"] }
}

struct RelayChainAsset {
  let chainId: Int
  let asset: RelayAsset
  var wire: [String: Any] { var value = asset.wire; value["chainId"] = chainId; return value }
  func matches(_ terms: RelayQuoteTerms) -> Bool {
    chainId == terms.feeChainId && asset.address?.lowercased() == terms.feeToken?.lowercased()
  }
}

enum RelayRouteFees {
  case sponsor
  case user(asset: RelayChainAsset?)
  var payer: String { if case .sponsor = self { return "sponsor" }; return "user" }
}

struct RelayAssetRoute {
  enum Amount {
    case exactInput(input: String, minOutput: String? = nil)
    case exactOutput(output: String, maxInput: String? = nil)
    var fields: (exactInput: Bool, amount: String, limit: String?) {
      switch self {
      case .exactInput(let input, let limit): return (true, input, limit)
      case .exactOutput(let output, let limit): return (false, output, limit)
      }
    }
  }
  let sourceAsset: RelayAsset
  let amount: Amount
  let destination: RelayChainAsset
  var recipient: String? = nil
  var calls: [RelayCall]? = nil

  func wire() throws -> [String: Any] {
    let fields = amount.fields
    let exact = fields.exactInput
    var quantity = ["kind": exact ? "exact-input" : "exact-output"]
    quantity[exact ? "input" : "output"] = try normalizedDecimal(fields.amount)
    if let limit = fields.limit { quantity[exact ? "minOutput" : "maxInput"] = try normalizedDecimal(limit) }
    var dest: [String: Any] = ["chainId": destination.chainId, "asset": destination.asset.wire]
    if let recipient { dest["recipient"] = recipient }
    if let calls {
      dest["calls"] = try calls.map { call -> [String: String] in
        guard AddressValidation.isValidAddress(call.to), call.data.hasPrefix("0x"), Data(hexString: call.data) != nil else { throw RelayCallHash.Failure.invalidCall }
        var wire = call.wire
        if !call.value.hasPrefix("0x") { wire["value"] = try DelegationTransaction.quantity(call.value) }
        return wire
      }
    }
    return ["kind": "asset-route", "sourceAsset": sourceAsset.wire, "amount": quantity, "destination": dest]
  }
  private func normalizedDecimal(_ value: String) throws -> String {
    try RelayFeeDerivation.Natural(value).decimal
  }
}

extension RelayCall {
  var wire: [String: String] { ["to": to, "value": value, "data": data] }
}

enum RelayExactCallFees {
  static let recipient = "0x261308557DE7131997ab08e2Ad1A2bA23c9fCb19"
  private static let supported: [Int: Set<String>] = [
    1: ["0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", "0x6b175474e89094c44da98b954eedeac495271d0f"],
    8453: ["0x833589fcd6edb6e08f4c7c32d4f71b54bda02913", "0x50c5725949a6f0c72e6c4a641f24049a917db0cb"],
    42161: ["0xaf88d065e77c8cc2239327c5edb3a432268e5831", "0xda10009cbd5d07dd0cecc66161fc93d7c9000da1"],
    10: ["0x0b2c639c533813f4aa9d7837caf62653d097ff85", "0xda10009cbd5d07dd0cecc66161fc93d7c9000da1"],
    137: ["0x3c499c542cef5e3811e1192ce70d8cc03d5c3359", "0x8f3cf7ad23cd3cadbd9735aff958023239c6a063"]
  ]
  static func transfer(asset: RelayChainAsset, amount: String) throws -> RelayCall {
    guard let token = asset.asset.address, AddressValidation.isValidAddress(token), supported[asset.chainId]?.contains(token.lowercased()) == true else { throw DelegationExecutionService.Failure.unavailable }
    let value = try RelayFeeDerivation.Natural(amount).decimal
    return RelayCall(to: token, value: "0x0", data: "0x" + (try TransferSigner.erc20TransferData(to: recipient, amountUnits: value)).hexString)
  }
}
