import XCTest
@testable import RainbowSwift

final class GasMetadataTests: XCTestCase {
  private func snapshot() throws -> [[String: Any]] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("RainbowSwift/Core/Chain/BackendNetworksSnapshot.json")
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    return try XCTUnwrap(object["networks"] as? [[String: Any]])
  }

  private func decode(_ networks: [[String: Any]]) throws -> [BackendNetwork] {
    let data = try JSONSerialization.data(withJSONObject: ["data": ["networks": networks]])
    return try BackendNetworksClient.decode(data)
  }

  @MainActor func testSnapshotOpStackEligibility() throws {
    let store = BackendNetworksStore.shared
    let previous = store.networks
    defer { store.update(previous) }
    store.update(try decode(snapshot()))

    for chainID in [8453, 10, 7777777] {
      XCTAssertTrue(GasPolicy.supportsL1Fee(chainID: chainID), "chain \(chainID)")
    }
    for chainID in [1, 137] {
      XCTAssertFalse(GasPolicy.supportsL1Fee(chainID: chainID), "chain \(chainID)")
    }
  }

  @MainActor func testSwapGasUsesNetworkThenMainnetMetadata() throws {
    var networks = try snapshot()
    let mainnet = try XCTUnwrap(networks.firstIndex { "\($0["id"] ?? "")" == "1" })
    let base = try XCTUnwrap(networks.firstIndex { "\($0["id"] ?? "")" == "8453" })
    let polygon = try XCTUnwrap(networks.firstIndex { "\($0["id"] ?? "")" == "137" })
    var gasUnits = try XCTUnwrap(networks[base]["gasUnits"] as? [String: Any])
    var basic = try XCTUnwrap(gasUnits["basic"] as? [String: Any])
    basic["swap"] = "123456"
    gasUnits["basic"] = basic
    networks[base]["gasUnits"] = gasUnits
    var mainnetGasUnits = try XCTUnwrap(networks[mainnet]["gasUnits"] as? [String: Any])
    var mainnetBasic = try XCTUnwrap(mainnetGasUnits["basic"] as? [String: Any])
    mainnetBasic["swap"] = "222222"
    mainnetGasUnits["basic"] = mainnetBasic
    networks[mainnet]["gasUnits"] = mainnetGasUnits
    networks[polygon].removeValue(forKey: "gasUnits")

    let store = BackendNetworksStore.shared
    let previous = store.networks
    defer { store.update(previous) }
    store.update(try decode(networks))

    XCTAssertEqual(GasPolicy.defaultSwapLimit(chainID: 8453), 123_456)
    XCTAssertEqual(GasPolicy.defaultSwapLimit(chainID: 137), 222_222)
    XCTAssertEqual(GasPolicy.defaultSwapLimit(chainID: 999_999), 222_222)
    XCTAssertEqual(GasPolicy.defaultSwapLimit(chainID: 7777777), 1_000_000)
  }

  func testHTTP403ThrowsHTTPError() async throws {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [ForbiddenProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    let client = BackendNetworksClient(baseURL: "https://metadata.example", session: session)

    do {
      _ = try await client.fetchNetworks()
      XCTFail("Expected HTTP 403")
    } catch BackendNetworksError.http(let status) {
      XCTAssertEqual(status, 403)
    } catch {
      XCTFail("Expected HTTP error, got \(error)")
    }
  }
}

private final class ForbiddenProtocol: URLProtocol {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data("Forbidden".utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}
