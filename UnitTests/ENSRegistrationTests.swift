import Foundation
import XCTest
import WalletCore
@testable import RainbowSwift

final class ENSRegistrationTests: XCTestCase {
  private let network = TransferNetwork.localFork

  func testCoinAndContenthashVectors() throws {
    let payload = Data(repeating: 0, count: 20)
    let script = "76a914" + String(repeating: "00", count: 20) + "88ac"
    let vectors: [(String, UInt8)] = [("BTC", 0), ("LTC", 48), ("DOGE", 30)]
    for (coin, version) in vectors {
      let address = Base58.encode(data: Data([version]) + payload)
      XCTAssertEqual(try ENSRegistration.coinRecord(key: coin, value: address).hexString, script)
    }
    XCTAssertEqual(try ENSRegistration.coinRecord(key: "ETH", value: "").count, 0)
    XCTAssertThrowsError(try ENSRegistration.coinRecord(key: "BTC", value: "not-an-address"))
    let cid = "QmRAQB6YaCyidP37UdDnjFY5vQuiBrcqdyoW1CuDgwxkD4"
    let multihash = "122029f2d17be6139079dc48696d1f582a8530eb9805b561eda517e22a892c7e3f1f"
    XCTAssertEqual(try ENSRegistration.contenthash("ipfs://" + cid).hexString, "e3010170" + multihash)
    XCTAssertEqual(try ENSRegistration.contenthash("ipns://" + cid).hexString, "e5010172" + multihash)
    XCTAssertEqual(try ENSRegistration.contenthash("ipfs://bafybeibj6lixxzqtsb45ysdjnupvqkufgdvzqbnvmhw2kf7cfkesy7r7d4").hexString, "e3010170" + multihash)
    let swarm = "d1de9994b4d039f6548d191eb26786769f580809256b4685ef316805265ea162"
    XCTAssertEqual(try ENSRegistration.contenthash("bzz://" + swarm).hexString, "e40101701b20" + swarm)
    XCTAssertThrowsError(try ENSRegistration.contenthash("ipns://not-a-cid"))
  }
  private let registrar = "0x57f1887a8BF19b14fC0dF6Fd9B2acc9Af147eA85"

  func testForkCommitRegisterAndRecords() async throws {
    do {
      guard try await network.rpc.chainID() == 1 else { throw ENSRegistrationError.unsupportedNetwork }
    } catch let error as URLError {
      throw XCTSkip("anvil fork unavailable: \(error.localizedDescription)")
    }
    let snapshot = try await rpc("evm_snapshot", []) as? String
    let snapshotID = try XCTUnwrap(snapshot)
    do {
      try await runRegistration()
    } catch {
      _ = try? await rpc("evm_revert", [snapshotID])
      WalletService.shared.clear()
      throw error
    }
    _ = try await rpc("evm_revert", [snapshotID])
    WalletService.shared.clear()
  }

  private func runRegistration() async throws {
    let ownerWord = try await network.rpc.ethCall(to: registrar, data: "0x8da5cb5b")
    guard ownerWord.hasPrefix("0x"), ownerWord.count == 66 else { throw ENSRegistrationError.invalidResponse }
    let registrarOwner = "0x" + ownerWord.suffix(40)
    let addController = "0x" + Hash.keccak256(data: Data("addController(address)".utf8)).prefix(4).hexString
      + String(repeating: "0", count: 24) + ENSRegistration.controller.dropFirst(2).lowercased()
    try await sendImpersonated(from: registrarOwner, to: registrar, data: addController)

    // The source's legacy ReverseRegistrar (0x084b…) no longer owns addr.reverse on mainnet (the newer registrar does),
    // so its setName reverts there too. Hand addr.reverse back to it from the `reverse` node owner, test setup only.
    let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"
    let reverseNode = try XCTUnwrap(EnsResolver.namehash("reverse"))
    let reverseOwnerWord = try await network.rpc.ethCall(to: registry, data: "0x02571be3" + reverseNode.dropFirst(2))
    let setSubnodeOwner = "0x" + Hash.keccak256(data: Data("setSubnodeOwner(bytes32,bytes32,address)".utf8)).prefix(4).hexString
      + reverseNode.dropFirst(2) + Hash.keccak256(data: Data("addr".utf8)).hexString
      + String(repeating: "0", count: 24) + "084b1c3c81545d370f3634392de611caabff8148"
    try await sendImpersonated(from: "0x" + reverseOwnerWord.suffix(40), to: registry, data: setSubnodeOwner)

    // Public default anvil test fixture, not an application wallet credential.
    try WalletService.shared.importWallet(mnemonic: "test test test test test test test test test test test junk")
    let owner = try WalletService.shared.ethereumAddress()
    // On mainnet this well-known key carries an EIP-7702 delegation; the legacy controller refunds excess rent with
    // `transfer` (2300 gas), which the delegate's fallback exhausts. Clear the forked code so it behaves as a plain EOA.
    _ = try await rpc("anvil_setCode", [owner, "0x"])
    let accountResponse = try await rpc("eth_accounts", [])
    let accounts = try XCTUnwrap(accountResponse as? [String])
    XCTAssertEqual(accounts.first?.lowercased(), owner.lowercased())
    let name = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
    let service = ENSRegistration(network: network)
    let available = try await service.available(name)
    XCTAssertTrue(available)
    let price = try await service.rentPrice(name, duration: 31_536_000)
    XCTAssertGreaterThan(price, 0)
    let records = ["description": "Rainbow ENS registration test"]
    let commitment = try await service.commit(name: name, owner: owner, duration: 31_536_000, records: records)
    defer { try? service.discard(commitment) }
    let pending = try service.pendingCommitments()
    XCTAssertTrue(pending.contains { $0.id == commitment.id })
    _ = try await rpc("evm_increaseTime", [61])
    _ = try await rpc("evm_mine", [])
    _ = try await service.register(commitment)
    _ = try await service.setRecords(name: commitment.name, records: commitment.records)
    _ = try await service.setPrimaryName(commitment.name)
    let resolver = EnsResolver(rpc: network.rpc)
    let resolved = try await resolver.address(forName: commitment.name)
    let description = try await resolver.text(forName: commitment.name, key: "description")
    let reverseName = try await resolver.name(forAddress: owner)
    XCTAssertEqual(resolved?.lowercased(), owner.lowercased())
    XCTAssertEqual(description, records["description"])
    XCTAssertEqual(reverseName, commitment.name)
  }

  /// Sends `data` to `to` as `from` via anvil impersonation (fork state setup only), funding the sender first.
  private func sendImpersonated(from: String, to: String, data: String) async throws {
    _ = try await rpc("anvil_impersonateAccount", [from])
    defer { Task { _ = try? await rpc("anvil_stopImpersonatingAccount", [from]) } }
    _ = try await rpc("anvil_setBalance", [from, "0x56bc75e2d63100000"])
    let response = try await rpc("eth_sendTransaction", [["from": from, "to": to, "data": data]])
    try await SwapSigner.waitForReceipt(try XCTUnwrap(response as? String), rpc: network.rpc)
  }

  private func rpc(_ method: String, _ params: [Any]) async throws -> Any {
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, _) = try await URLSession.shared.data(for: request)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ENSRegistrationError.invalidResponse }
    if let error = object["error"] as? [String: Any] { throw RPCError.node(error["message"] as? String ?? "JSON-RPC error") }
    guard let result = object["result"] else { throw ENSRegistrationError.invalidResponse }
    return result
  }
}
