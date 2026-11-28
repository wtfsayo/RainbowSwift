import Foundation

enum GasSimulation {
  static func supportsApprovalOverride(chainID: Int) -> Bool { chainID == 1 }

  static func approvalOverrideLimit(rpc: EthereumRPC, chainID: Int, from: String, token: String, amount: String, spender: String, data: String?) async -> Int? {
    guard supportsApprovalOverride(chainID: chainID),
          let spenderBytes = Data(hexString: String(spender.dropFirst(2))), spenderBytes.count == 20,
          let data else { return nil }
    let amountBytes = Data.bigEndianDecimal(amount)
    guard amountBytes.count <= 32 else { return nil }
    let approval = Data([0x09, 0x5e, 0xa7, 0xb3]) + Data(repeating: 0, count: 12) + spenderBytes
      + Data(repeating: 0, count: 32 - amountBytes.count) + amountBytes
    // RN raps/utils.ts:163-201 falls back when state override estimation fails.
    guard let slot = try? await traceApprovalSlot(rpc: rpc, from: from, token: token, data: approval) else { return nil }
    let amountHex = amountBytes.hexString.drop(while: { $0 == "0" })
    let value = "0x" + (amountHex.isEmpty ? "0" : String(amountHex))
    var low = 4, high = 20
    var best: Int?
    while low <= high {
      let middle = (low + high) / 2
      let gas = middle * 50_000
      let call = ["data": data, "from": from, "gas": "0x" + String(gas, radix: 16),
                  "gasPrice": "0x174876e800", "to": spender, "value": "0x0"]
      do {
        try await callWithStateOverride(rpc: rpc, transaction: call, token: token, slot: slot, value: value)
        best = gas
        high = middle - 1
      } catch { low = middle + 1 }
    }
    guard let best, best > 200_000 else { return nil }
    return best
  }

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
