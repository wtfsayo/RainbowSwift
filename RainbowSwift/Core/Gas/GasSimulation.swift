import Foundation

enum GasSimulation {
  static func supportsApprovalOverride(chainID: Int) -> Bool { chainID == 1 }

  static func traceApprovalSlot(rpc: EthereumRPC, from: String, token: String, data: Data) async throws -> String {
    struct Ignored: Decodable { init(from decoder: Decoder) throws {} }
    struct Account: Decodable { let storage: [String: Ignored]? }
    struct Trace: Decodable { let stateDiff: [String: Account]? }
    let block = try await rpc.intQuantity("eth_blockNumber", [String]())
    guard block >= 20 else { throw RPCError.badResponse }
    let transaction = ["from": from, "to": token, "data": "0x" + data.hexString, "value": "0x0"]
    let trace: Trace = try await rpc.call("trace_call", [transaction, ["stateDiff"], "0x" + String(block - 20, radix: 16)])
    guard let account = trace.stateDiff?.first(where: { $0.key.lowercased() == token.lowercased() }),
          let slot = account.value.storage?.keys.first else { throw RPCError.badResponse }
    return slot
  }

  static func callWithStateOverride(rpc: EthereumRPC, transaction: [String: String], token: String, slot: String, value: String) async throws {
    let override = [token: ["stateDiff": [slot: value]]]
    let _: String = try await rpc.call("eth_call", [transaction, "latest", override])
  }
}
