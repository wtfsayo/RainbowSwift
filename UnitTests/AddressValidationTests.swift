import XCTest
@testable import RainbowSwift

final class AddressValidationTests: XCTestCase {
  func testEIP55AndStrictAddressValidation() {
    let address = "0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed"
    let badChecksum = "0x5aaeb6053F3E94C9b9A09f33669435E7Ef1BeAed"
    XCTAssertEqual(AddressValidation.checksumAddress(address.lowercased()), address)
    XCTAssertEqual(AddressValidation.checksumAddress("0xfb6916095ca1df60bb79ce92ce3ea74c37c5d359"), "0xfB6916095ca1df60bB79Ce92cE3Ea74c37c5d359")
    XCTAssertTrue(AddressValidation.isValidAddress(address))
    XCTAssertTrue(AddressValidation.isValidAddress(address.lowercased()))
    XCTAssertTrue(AddressValidation.looksLikeAddress(badChecksum))
    XCTAssertFalse(AddressValidation.isValidAddress(badChecksum))
    XCTAssertFalse(AddressValidation.looksLikeAddress("0xabc"))
    XCTAssertFalse(AddressValidation.isValidAddress("0x" + String(repeating: "g", count: 40)))
  }

  func testNameServicesAndAddressOrDomainFormat() {
    XCTAssertEqual(AddressValidation.getNameService("vitalik.eth"), .ens)
    XCTAssertEqual(AddressValidation.getNameService("brad.crypto"), .unstoppable)
    XCTAssertNil(AddressValidation.getNameService("0xabc"))
    XCTAssertNil(AddressValidation.getNameService("plain"))
    XCTAssertTrue(AddressValidation.isValidAddressOrDomainFormat(" vitalik.eth "))
    XCTAssertTrue(AddressValidation.isValidAddressOrDomainFormat("0x5aaeb6053F3E94C9b9A09f33669435E7Ef1BeAed"))
    XCTAssertFalse(AddressValidation.isValidAddressOrDomainFormat("plain"))
    XCTAssertFalse(AddressValidation.isValidAddressOrDomainFormat(""))
  }

  func testSeedAndPrivateKeyValidation() {
    let phrase = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"
    XCTAssertEqual(AddressValidation.sanitizeSeedPhrase("  abandon\n abandon\r\n  about  "), "abandon abandon about")
    XCTAssertTrue(AddressValidation.isValidSeedPhrase(phrase))
    XCTAssertFalse(AddressValidation.isValidSeedPhrase("abandon abandon"))
    let key = String(repeating: "a", count: 64)
    XCTAssertTrue(AddressValidation.isValidPrivateKey(key))
    XCTAssertTrue(AddressValidation.isValidPrivateKey("0x" + key))
    XCTAssertFalse(AddressValidation.isValidPrivateKey(String(repeating: "z", count: 64)))
    XCTAssertFalse(AddressValidation.isValidPrivateKey("abc"))
    XCTAssertTrue(AddressValidation.isValidWallet(phrase))
    XCTAssertTrue(AddressValidation.isValidWallet(key))
    XCTAssertTrue(AddressValidation.isValidWallet("vitalik.eth"))
    XCTAssertFalse(AddressValidation.isValidWallet("not a wallet"))
    XCTAssertFalse(AddressValidation.isValidWallet(""))
  }

  func testENSNamehash() {
    XCTAssertEqual(EnsResolver.namehash("vitalik.eth"), "0xee6c4522aab0003e8d14cd40a6af439055fd2577951148c14b6cea9a53475835")
    XCTAssertEqual(EnsResolver.namehash("VITALIK.ETH"), EnsResolver.namehash("vitalik.eth"))
    XCTAssertEqual(EnsResolver.namehash(""), "0x" + String(repeating: "0", count: 64))
    // ENSIP-15: non-ASCII labels normalize (case-folded); disallowed characters are rejected.
    XCTAssertNotNil(EnsResolver.namehash("éth.eth"))
    XCTAssertEqual(EnsResolver.namehash("ÉTH.eth"), EnsResolver.namehash("éth.eth"))
    XCTAssertNil(EnsResolver.namehash("a b.eth"))
    XCTAssertNil(EnsResolver.namehash("a..eth"))
  }
}
