import Foundation
import XCTest
@testable import RainbowSwift

final class AnvilModeTests: XCTestCase {
  private var previous: Any?

  override func setUp() {
    super.setUp()
    previous = UserDefaults.standard.object(forKey: "connectedToAnvil")
  }

  override func tearDown() {
    if let previous { UserDefaults.standard.set(previous, forKey: "connectedToAnvil") }
    else { UserDefaults.standard.removeObject(forKey: "connectedToAnvil") }
    super.tearDown()
  }

  func testMainnetReroutesWithoutChangingOtherChains() throws {
    UserDefaults.standard.set(false, forKey: "connectedToAnvil")
    let mainnet = try XCTUnwrap(TransferNetwork.broadcasting(chainId: 1))
    let base = try XCTUnwrap(TransferNetwork.broadcasting(chainId: 8453))
    UserDefaults.standard.set(true, forKey: "connectedToAnvil")
    let anvil = try XCTUnwrap(TransferNetwork.broadcasting(chainId: 1))
    XCTAssertEqual(anvil.chainID, 1)
    XCTAssertEqual(anvil.rpc.endpoint.absoluteString, "http://127.0.0.1:8545")
    XCTAssertNotEqual(mainnet.rpc.endpoint, anvil.rpc.endpoint)
    XCTAssertEqual(TransferNetwork.broadcasting(chainId: 8453)?.rpc.endpoint, base.rpc.endpoint)
    XCTAssertNil(TransferNetwork.broadcasting(chainId: -1))
  }
}
