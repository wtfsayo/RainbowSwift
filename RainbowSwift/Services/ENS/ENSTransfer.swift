// Port of src/features/ens/raps/registerENS.ts
import Foundation
import WalletCore

enum ENSTransferOption: String, Hashable, CaseIterable, Identifiable {
  case clearRecords = "clear-records"
  case setAddress = "set-address"
  case transferControl = "transfer-control"
  var id: String { rawValue }

  var label: String {
    switch self {
    case .clearRecords: return L.t("wallet.transaction.checkboxes.clear_profile_information")
    case .setAddress: return L.t("wallet.transaction.checkboxes.point_name_to_recipient")
    case .transferControl: return L.t("wallet.transaction.checkboxes.transfer_control")
    }
  }
}

struct ENSTransferCall {
  let to: String
  let data: Data
  let gasLimit: Int
}

enum ENSTransfer {
  private static let registrar = "0x57f1887a8BF19b14fC0dF6Fd9B2acc9Af147eA85"

  static func estimate(name: String, records: ENSRecords, recipient: String, owner: String,
                       options: Set<ENSTransferOption>, network: TransferNetwork) async throws -> [ENSTransferCall] {
    guard network.chainID == 1, try await network.rpc.chainID() == 1 else { throw ENSRegistrationError.unsupportedNetwork }
    var transactions: [(String, Data)] = []
    if options.contains(.clearRecords) || options.contains(.setAddress) {
      let resolver = try await ENSRecordsService.resolverAddress(name: name)
      var clearedRecords = records
      if options.contains(.setAddress) { clearedRecords.coins.removeValue(forKey: 60) }
      var calls = options.contains(.clearRecords) ? try ENSRecordsService.clearRecordsCalls(name: name, records: clearedRecords) : []
      if options.contains(.setAddress) {
        calls.append(try ENSRecordsService.setAddrCall(name: name, coinType: 60, address: recipient))
      }
      if !calls.isEmpty { transactions.append((resolver, calls.count == 1 ? calls[0] : multicall(calls))) }
    }
    if options.contains(.transferControl) {
      guard let normalized = AddressValidation.normalizedASCIIName(name), normalized.hasSuffix(".eth"),
            !normalized.dropLast(4).contains("."), AddressValidation.isValidAddress(recipient),
            let recipientData = Data(hexString: String(recipient.dropFirst(2))), recipientData.count == 20 else {
        throw ENSRegistrationError.invalidName
      }
      let label = String(normalized.dropLast(4))
      let selector = Hash.keccak256(data: Data("reclaim(uint256,address)".utf8)).prefix(4)
      let labelHash = Hash.keccak256(data: Data(label.utf8))
      transactions.append((registrar, selector + labelHash + Data(repeating: 0, count: 12) + recipientData))
    }
    var result: [ENSTransferCall] = []
    for (to, data) in transactions {
      let estimate = try await network.rpc.estimateGas(from: owner, to: to, value: 0, data: data)
      guard estimate > 0, estimate < Decimal(Int.max / 2) else { throw RPCError.badResponse }
      var buffered = estimate * Decimal(11) / 10
      var rounded = Decimal()
      NSDecimalRound(&rounded, &buffered, 0, .up)
      result.append(ENSTransferCall(to: to, data: data, gasLimit: NSDecimalNumber(decimal: rounded).intValue))
    }
    return result
  }

  private static func word(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  private static func multicall(_ calls: [Data]) -> Data {
    var offsets = Data(), values = Data()
    for call in calls {
      offsets += word(calls.count * 32 + values.count)
      values += word(call.count) + call + Data(repeating: 0, count: (32 - call.count % 32) % 32)
    }
    return Hash.keccak256(data: Data("multicall(bytes[])".utf8)).prefix(4) + word(32) + word(calls.count) + offsets + values
  }
}
