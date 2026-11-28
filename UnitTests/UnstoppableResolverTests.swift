import XCTest
@testable import RainbowSwift

final class UnstoppableResolverTests: XCTestCase {
  func testResolvesKnownCryptoDomain() async throws {
    do {
      let address = try await UnstoppableResolver().address(forName: "brad.crypto")
      XCTAssertEqual(address, "0x8aaD44321A86b170879d7A244c1e8d360c99DdA8")
    } catch let error as URLError where error.code != .badServerResponse {
      throw XCTSkip("Resolver RPC unavailable: \(error.localizedDescription)")
    }
  }

  func testUnregisteredDomainResolvesToNil() async throws {
    do {
      let address = try await UnstoppableResolver().address(forName: "rainbow-swift-port-unregistered-\(UUID().uuidString.prefix(8).lowercased()).crypto")
      XCTAssertNil(address)
    } catch let error as URLError where error.code != .badServerResponse {
      throw XCTSkip("Resolver RPC unavailable: \(error.localizedDescription)")
    }
  }
}
