import XCTest
@testable import RainbowSwift

/// Request shapes must equal what the RN app sends (src/state/assets/utils.ts,
/// src/resources/transactions/consolidatedTransactions.ts); responses are real, recorded payloads.
final class PlatformClientTests: XCTestCase {
  private let client = PlatformClient(baseURL: "https://platform.example", apiKey: "test-key")
  private let address = "0xb8c2C29ee19D8307cb7255e1Cd9CbDE883A267d5"

  private func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }

  func testGetAssetUpdatesRequestMatchesSource() throws {
    let request = try client.getAssetUpdatesRequest(address: address, currency: "USD", chainIds: [1, 10, 8453])
    XCTAssertEqual(request.url?.path, "/v1/assets/GetAssetUpdates")
    XCTAssertEqual(request.httpMethod, "GET")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
    XCTAssertEqual(query(request), ["currency": "USD", "chainIds": "1,10,8453", "address": address])
    XCTAssertEqual(request.timeoutInterval, 20)
  }

  func testListTransactionsRequestMatchesSource() throws {
    let first = try client.listTransactionsRequest(address: address, currency: "USD", chainIds: [1, 8453], cursor: nil)
    XCTAssertEqual(first.url?.path, "/v1/transactions/ListTransactions")
    XCTAssertEqual(query(first), ["address": address, "chainIds": "1,8453", "currency": "usd", "limit": "30"])

    let next = try client.listTransactionsRequest(address: address, currency: "USD", chainIds: [1], cursor: "abc==")
    XCTAssertEqual(query(next)["cursor"], "abc==")
    XCTAssertEqual(query(next)["limit"], "30")
  }

  func testMissingKeyIsReportedBeforeAnyRequest() {
    let keyless = PlatformClient(baseURL: "https://platform.example", apiKey: "")
    XCTAssertThrowsError(try keyless.getAssetUpdatesRequest(address: address, currency: "USD", chainIds: [1]))
  }

  func testRecordedAssetsDecodeAndSortLikeRainbow() throws {
    let response = try JSONDecoder().decode(GetAssetsResponse.self, from: fixture("GetAssetUpdates"))
    let assets = PlatformClient.filterAndSort(Array(try XCTUnwrap(response.result).values))
    XCTAssertFalse(assets.isEmpty)
    let values = assets.map { Double($0.value) ?? 0 }
    XCTAssertEqual(values, values.sorted(by: >))
    XCTAssertTrue(assets.allSatisfy { (Decimal(string: $0.quantity) ?? 0) > 0 })
  }

  func testMissingDecimalsAndMalformedEntryDoNotDiscardOtherAssets() throws {
    let response = try JSONDecoder().decode(GetAssetsResponse.self, from: fixture("GetAssetUpdatesMissingDecimals"))
    let assets = try XCTUnwrap(response.result)
    XCTAssertEqual(assets.count, 2)
    let unknown = try XCTUnwrap(assets["unknown"])
    XCTAssertNil(unknown.asset.decimals)
    let walletAsset = WalletAsset(unknown, networks: [:])
    XCTAssertEqual(walletAsset.decimals, 18)
    XCTAssertEqual(walletAsset.amount, Decimal(string: "1"))
    XCTAssertEqual(assets["known"]?.asset.decimals, 6)
    XCTAssertNil(assets["malformed"])
  }

  func testRecordedTransactionsDecode() throws {
    let response = try JSONDecoder().decode(ListTransactionsResponse.self, from: fixture("ListTransactions"))
    let transactions = try XCTUnwrap(response.result)
    XCTAssertFalse(transactions.isEmpty)
    XCTAssertNotNil(response.pagination?.cursor)
    XCTAssertTrue(transactions.allSatisfy { $0.chainId.value > 0 && !$0.hash.isEmpty })
  }

  func testRecordedNetworksDecode() throws {
    let networks = try BackendNetworksClient.decode(fixture("BackendNetworks"))
    XCTAssertEqual(networks.first?.id, 1)
    XCTAssertTrue(networks.contains { $0.name == "base" && $0.id == 8453 })
  }

  private func fixture(_ name: String) throws -> Data {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).json")
    return try Data(contentsOf: url)
  }
}

/// Hits the real backend. Skipped when keys are absent (fresh clone without rainbow/.env).
final class PlatformLiveTests: XCTestCase {
  /// nick.eth — GetAssetUpdates returns no result for vitalik.eth (server skips very large addresses).
  static let balancesAddress = "0xb8c2C29ee19D8307cb7255e1Cd9CbDE883A267d5"
  /// vitalik.eth
  static let transactionsAddress = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"

  override func setUpWithError() throws {
    try XCTSkipIf(Env.platformAPIKey.isEmpty, "PLATFORM_API_KEY not set")
  }

  func testLiveBalancesAndTransactions() async throws {
    var probe = URLRequest(url: try XCTUnwrap(URL(string: Env.metadataBaseURL + "/v1/graph")))
    probe.httpMethod = "POST"
    probe.setValue("application/json", forHTTPHeaderField: "Content-Type")
    probe.httpBody = try JSONSerialization.data(withJSONObject: ["query": "{ __typename }"])
    do {
      let (_, response) = try await URLSession.shared.data(for: probe)
      if let status = (response as? HTTPURLResponse)?.statusCode,
         status == 401 || status == 403 || (500...599).contains(status) {
        throw XCTSkip("Metadata backend unavailable (HTTP \(status))")
      }
    } catch let error as URLError {
      throw XCTSkip("Metadata backend unreachable: \(error.localizedDescription)")
    }

    do {
      let chainIds = try await BackendNetworksClient().fetchNetworks().map(\.id)
      XCTAssertFalse(chainIds.isEmpty)

      let client = PlatformClient()
      let assets = try await client.fetchUserAssets(address: Self.balancesAddress, currency: "USD", chainIds: chainIds)
      XCTAssertGreaterThanOrEqual(try XCTUnwrap(assets).count, 1)

      let transactions = try await client.fetchTransactions(address: Self.transactionsAddress, currency: "USD", chainIds: chainIds, cursor: nil)
      XCTAssertGreaterThanOrEqual(transactions.result?.count ?? 0, 1)
    } catch PlatformAPIError.http(403, _) {
      throw XCTSkip("Platform API forbidden (HTTP 403)")
    } catch let error as URLError {
      throw XCTSkip("Live backend unreachable: \(error.localizedDescription)")
    }
  }
}
