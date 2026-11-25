import XCTest
@testable import RainbowSwift

/// The avatar emoji and color shown for a new wallet come from Rainbow's JS string hash.
/// Vectors were computed by running profileUtils.ts `hashCode` in Node; a mismatch here
/// means the same address shows a different avatar than in the Rainbow app.
final class AccountProfileTests: XCTestCase {
  func testHashMatchesRainbowJavaScript() {
    XCTAssertEqual(AccountProfile.hashCode("0x9858effd232b4033e47d90003d41ec34ecaeda94"), 270_366_512)
    XCTAssertEqual(AccountProfile.hashCode("0xd8da6bf26964af9d7eed9e03e53415d37aa96045"), 67_487_615)
    XCTAssertEqual(AccountProfile.hashCode("0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0"), -1_942_609_769)
  }

  func testAvatarIndexMatchesRainbowIncludingNegativeHashes() {
    XCTAssertEqual(AccountProfile.addressHashedIndex("0x9858EfFD232B4033E47d90003D41EC34EcaEda94"), 17)
    XCTAssertEqual(AccountProfile.addressHashedIndex("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"), 20)
    XCTAssertEqual(AccountProfile.addressHashedIndex("0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0"), 9)
    XCTAssertEqual(AccountProfile.addressHashedEmoji("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"), "🐲")
  }

  func testNameFallsBackToShortAddress() {
    XCTAssertEqual(
      AccountProfile.displayName(address: "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045", label: nil, ens: nil),
      "0xd8...6045"
    )
  }
}
