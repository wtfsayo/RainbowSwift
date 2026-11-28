import Foundation

enum GasPolicy {
  static let basicApproval = 55_000
  private static let basicSwap: [Int: Int] = [
    1: 200_000, 42161: 350_000, 10: 350_000, 8453: 350_000, 7777777: 1_000_000,
    56: 600_000, 137: 600_000, 43114: 350_000, 666666666: 350_000, 81457: 300_000
  ]

  static func defaultSwapLimit(chainID: Int) -> Int { basicSwap[chainID] ?? 200_000 }

  static func approveData(spender: String) -> Data? {
    guard AddressValidation.looksLikeAddress(spender), let address = Data(hexString: String(spender.dropFirst(2))) else { return nil }
    return Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + address + Data(repeating: 0xff, count: 32)
  }

  static func approvalLimit(rpc: EthereumRPC, from: String, token: String, data: Data) async -> Decimal {
    // RN raps/actions/unlock.ts:105-121.
    (try? await rpc.estimateGas(from: from, to: token, value: 0, data: data)) ?? Decimal(basicApproval)
  }

  static func pollingInterval(chainID: Int) -> Duration {
    switch chainID {
    case 137: return .seconds(2)
    case 42161, 56: return .seconds(3)
    default: return .seconds(5)
    }
  }

  static func defaultGasLimit(chainID: Int) -> Int {
    chainID == 42161 ? 735_000 : 21_000
  }

  enum Estimate {
    case measured(Int)
    case fallback(limit: Int, error: Error)

    var limit: Int {
      switch self {
      case .measured(let limit), .fallback(let limit, _): return limit
      }
    }
  }

  static func estimate(previous: Int?, chainID: Int, operation: () async throws -> Int) async -> Estimate {
    do {
      return .measured(try await operation())
    } catch {
      return .fallback(limit: previous ?? defaultGasLimit(chainID: chainID), error: error)
    }
  }

  static func supportsL1Fee(chainID: Int) -> Bool { chainID == 8453 }
}
