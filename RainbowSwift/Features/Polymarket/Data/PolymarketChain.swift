// Port of src/features/polymarket/utils/tradingApprovals.ts
import Foundation

/// Polygon reads used by the trading flow. RN reads through `getProvider({ chainId: ChainId.polygon })`
/// (tradingApprovals.ts, collateral.ts, erc20Read.ts, confirmation.ts); here the same chain is reached through the app's
/// backend-network Polygon RPC (`TransferNetwork.broadcasting`).
enum PolymarketChain {
  private static let fallbackEndpoint = URL(string: "https://polygon-bor-rpc.publicnode.com")!
  private final class ConfirmedBlock: @unchecked Sendable {
    private let lock = NSLock()
    private var block = 0
    var value: Int { lock.withLock { block } }
    func record(_ newBlock: Int) { lock.withLock { block = Swift.max(block, newBlock) } }
  }
  private static let confirmed = ConfirmedBlock()
  static var latestConfirmedBlock: Int { confirmed.value }


  static var rpc: EthereumRPC {
    TransferNetwork.broadcasting(chainId: PolymarketConfig.chainID)?.rpc ?? EthereumRPC(endpoint: fallbackEndpoint)
  }

  private static func word(from result: String) throws -> Data {
    let bytes = try PolymarketCodec.data(hex: result)
    guard bytes.count >= 32 else { throw PolymarketError.failure("[polymarket] Provider returned non-hex call data") }
    return Data(bytes.prefix(32))
  }

  /// erc20Read.ts getErc20Balance: base units as a decimal string.
  static func erc20Balance(token: String, owner: String) async throws -> Decimal {
    let result = try await rpc.ethCall(
      to: token, data: PolymarketCodec.calldata("balanceOf(address)", [try PolymarketCodec.word(address: owner)])
    )
    _ = try word(from: result)
    guard let balance = Decimal(hexQuantity: result) else { throw PolymarketError.failure("[polymarket] Invalid balance") }
    return balance
  }

  /// erc20Read.ts hasSufficientErc20Allowance: allowance >= amount, compared as 256-bit big-endian words.
  static func hasSufficientErc20Allowance(token: String, owner: String, spender: String, amount: Data) async throws -> Bool {
    let result = try await rpc.ethCall(
      to: token,
      data: PolymarketCodec.calldata("allowance(address,address)", [try PolymarketCodec.word(address: owner), try PolymarketCodec.word(address: spender)])
    )
    return try word(from: result).lexicographicallyPrecedes(amount) == false
  }

  /// tradingApprovals.ts getMissingOperatorApproval read: ERC1155 `isApprovedForAll`.
  static func isApprovedForAll(token: String, owner: String, operatorAddress: String) async throws -> Bool {
    let result = try await rpc.ethCall(
      to: token,
      data: PolymarketCodec.calldata(
        "isApprovedForAll(address,address)", [try PolymarketCodec.word(address: owner), try PolymarketCodec.word(address: operatorAddress)]
      )
    )
    return try word(from: result).contains { $0 != 0 }
  }

  /// deriveDepositWalletAddress's `publicClient.call` against the factory beacon selector (builder-relayer-client client.ts).
  /// A revert or short return means the factory has no beacon (zero address).
  static func depositWalletFactoryBeacon() async throws -> Data? {
    let result: String
    do {
      result = try await rpc.ethCall(to: PolymarketConfig.depositWalletFactory, data: "0x49493a4d")
    } catch RPCError.node(_) {
      return nil
    }
    guard let bytes = try? PolymarketCodec.data(hex: result), bytes.count >= 32 else { return nil }
    let beacon = Data(bytes.suffix(20))
    return beacon.allSatisfy { $0 == 0 } ? nil : beacon
  }

  /// `publicClient.getCode` != "0x".
  static func isContractDeployed(_ address: String, endpoint: URL, badResponse: Error) async throws -> Bool {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(
      withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_getCode", "params": [address, "latest"]] as [String: Any]
    )
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let code = object["result"] as? String else { throw badResponse }
    return code != "0x"
  }

  /// confirmation.ts awaitPolygonConfirmation: one confirmation within one minute; a reverted receipt is a failed transaction.
  static func awaitConfirmation(hash: String) async throws {
    let deadline = Date().addingTimeInterval(PolymarketConfig.confirmationTimeout)
    // RN confirmation.ts:14-16 waits for the Polygon receipt.
    while true {
      if let receipt = try await rpc.transactionReceipt(hash: hash) {
        guard receipt.status else { throw PolymarketError.transactionFailed("[polymarket]: Transaction reverted") }
        confirmed.record(receipt.blockNumber)
        return
      }
      guard Date() < deadline else { throw PolymarketError.failure("[polymarket] timeout exceeded waiting for transaction \(hash)") }
      try await Task.sleep(for: .seconds(2))
    }
  }
}
