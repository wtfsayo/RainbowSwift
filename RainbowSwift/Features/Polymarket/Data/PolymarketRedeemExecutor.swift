// Port of src/features/polymarket/utils/redeemPosition.ts
// and marketProtocol.ts
import Foundation

enum PolymarketRedeemExecutor {
  static let positionsChanged = Notification.Name("PolymarketRedeemPositionsChanged")
  private static let ctfAdapter = "0xAdA100Db00Ca00073811820692005400218FcE1f"
  private static let negRiskAdapter = "0xadA2005600Dec949baf300f4C6120000bDB6eAab"
  private static let router = "0x12121212006e4CD160D18e3f00711DA5c3372600"
  private static let description = "Redeem position"

  /// Returns after acceptance, as RN does. Settlement and store reconciliation continue independently.
  static func submit(_ position: PolymarketPosition) async throws {
    guard position.redeemable, let proxy = position.proxyWallet, !proxy.isEmpty else {
      throw PolymarketError.invalidInput("Missing redeemable position wallet")
    }
    let signer = try await PolymarketSigner.authenticated()
    let safe = try PolymarketWalletResolver.deriveSafe(owner: signer.address)
    let wallet: PolymarketWalletDescriptor
    if safe.caseInsensitiveCompare(proxy) == .orderedSame {
      wallet = PolymarketWalletDescriptor(address: safe, kind: .safe, owner: signer.address)
    } else {
      let deposit = try await PolymarketWalletResolver.deriveDepositWallet(owner: signer.address)
      guard deposit.caseInsensitiveCompare(proxy) == .orderedSame else {
        throw PolymarketError.invalidInput("Position wallet does not belong to the selected account")
      }
      wallet = PolymarketWalletDescriptor(address: deposit, kind: .depositWallet, owner: signer.address)
    }
    let calls = try await transactions(position, proxy: proxy)
    let response = try await PolymarketRelayer.submit(wallet: wallet, calls: calls, description: description, signer: signer)
    let updateID = await MainActor.run {
      let id = PolymarketPositionUpdates.shared.beginRedemption(position: position)
      NotificationCenter.default.post(name: positionsChanged, object: proxy)
      return id
    }
    Task {
      let succeeded: Bool
      do {
        _ = try await PolymarketRelayer.waitForTransaction(response, description: description)
        succeeded = true
      } catch {
        Log.error("[polymarket] redemption settlement failed: \(error.localizedDescription)")
        succeeded = false
      }
      await MainActor.run {
        PolymarketPositionUpdates.shared.finishRedemption(updateID, succeeded: succeeded)
        NotificationCenter.default.post(name: positionsChanged, object: proxy)
      }
    }
  }

  private struct TokenLookup: Decodable {
    struct Token: Decodable { let token_id: String; let module: String }
    let data: [Token]
  }

  private static func version(token: String) async throws -> PolymarketMarketVersion {
    let url = try PolymarketHTTP.url("https://data-api.polymarket.com/v2", "/tokens", query: ["token_id": token])
    let (data, status) = try await PolymarketHTTP.send("GET", url)
    guard (200..<300).contains(status) else { throw PolymarketError.failure("Token lookup failed") }
    let lookup = try JSONDecoder().decode(TokenLookup.self, from: data)
    switch lookup.data.first(where: { $0.token_id == token })?.module {
    case "v1_ctf": return .v1
    case "binary", "neg_risk", "directional": return .v2
    default: throw PolymarketError.failure("Unknown Polymarket position ledger")
    }
  }

  private static func transactions(_ position: PolymarketPosition, proxy: String) async throws -> [PolymarketCall] {
    let ledger: PolymarketMarketVersion
    if let market = position.market, market.tokenIDs.contains(position.tokenId), let version = market.version.flatMap(PolymarketMarketVersion.init(rawValue:)) {
      ledger = version
    } else {
      ledger = try await version(token: position.tokenId)
    }
    let token: String
    let operatorAddress: String
    let redemption: PolymarketCall
    if ledger == .v1 {
      guard let condition = position.conditionId, let negativeRisk = position.negativeRisk else {
        throw PolymarketError.invalidInput("Missing condition or risk type")
      }
      token = PolymarketConfig.ctf
      operatorAddress = negativeRisk ? negRiskAdapter : ctfAdapter
      let data = PolymarketCodec.calldata("redeemPositions(address,bytes32,bytes32,uint256[])", [
        try PolymarketCodec.word(address: PolymarketConfig.pusdAddress), Data(repeating: 0, count: 32),
        try PolymarketCodec.word(bytes32: condition), PolymarketCodec.word(uint: 128),
        PolymarketCodec.word(uint: 2), PolymarketCodec.word(uint: 1), PolymarketCodec.word(uint: 2),
      ])
      redemption = PolymarketCall(to: operatorAddress, data: data)
    } else {
      token = PolymarketConfig.positionManager
      operatorAddress = router
      let id = try PolymarketCodec.word(decimal: position.tokenId)
      let outcome = Int(id.last!)
      guard outcome <= 1 else { throw PolymarketError.invalidInput("Unsupported redemption outcome") }
      let result = try await PolymarketChain.rpc.ethCall(to: token, data: PolymarketCodec.calldata("balanceOf(address,uint256)", [try PolymarketCodec.word(address: proxy), id]))
      let amount = try PolymarketCodec.data(hex: result)
      guard amount.count == 32, amount.contains(where: { $0 != 0 }) else { throw PolymarketError.failure("No position to redeem") }
      let condition = Data(id.prefix(31)) + Data([0])
      redemption = PolymarketCall(to: router, data: PolymarketCodec.calldata("redeem(bytes31,uint256,uint256)", [condition, PolymarketCodec.word(uint: outcome), amount]))
    }
    let approved = try await PolymarketChain.isApprovedForAll(token: token, owner: proxy, operatorAddress: operatorAddress)
    if approved { return [redemption] }
    return [PolymarketCall(to: token, data: try PolymarketCodec.setApprovalForAllCalldata(operatorAddress: operatorAddress)), redemption]
  }
}
