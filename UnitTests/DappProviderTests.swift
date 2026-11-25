import XCTest
import WalletCore
@testable import RainbowSwift

final class DappProviderTests: XCTestCase {
  func testRoutingTable() {
    let cases: [(String, DappProvider.Route)] = [
      ("eth_requestAccounts", .connect), ("eth_accounts", .accounts),
      ("eth_chainId", .chainID), ("net_version", .networkVersion),
      ("wallet_switchEthereumChain", .switchChain), ("personal_sign", .personalSign),
      ("eth_sign", .personalSign), ("eth_signTypedData_v4", .typedData),
      ("eth_sendTransaction", .sendTransaction), ("eth_call", .read),
      ("eth_getBalance", .read), ("eth_blockNumber", .read),
      ("eth_estimateGas", .read), ("eth_getTransactionReceipt", .read),
      ("eth_sendRawTransaction", .unsupported), ("unknown_method", .unsupported),
    ]
    for (method, route) in cases { XCTAssertEqual(DappProvider.route(method), route, method) }
  }

  func testCastSigningVectors() async throws {
    try WalletService.shared.importWallet(mnemonic: "test test test test test test test test test test test junk")
    defer { WalletService.shared.clear() }
    let key = try await WalletService.shared.signingKey()
    XCTAssertEqual(try DappMessageSigner.personal(Data("hello".utf8), key: key),
                   "0xf16ea9a3478698f695fd1401bfe27e9e4a7e8e3da94aa72b021125e31fa899cc573c48ea3fe1d4ab61a9db10c19032026e3ed2dbccba5a178235ac27f94504311c")
    let json = #"{"types":{"EIP712Domain":[{"name":"name","type":"string"},{"name":"version","type":"string"},{"name":"chainId","type":"uint256"}],"Mail":[{"name":"contents","type":"string"}]},"primaryType":"Mail","domain":{"name":"Rainbow","version":"1","chainId":1},"message":{"contents":"hello"}}"#
    XCTAssertEqual(try DappMessageSigner.typedData(json, key: key),
                   "0x54a14b73a68c9f0fb297c91280d843ac837f781118f411c944b8b31ca2b9013c1d3fe94341b8203001fc15dab7821375d9411b46cabc4a9dc4f40db2c7476d731b")
  }

  func testPersonalSignRecoversSignerForBinaryMessage() throws {
    let key = PrivateKey()
    let message = Data([0x00, 0xff, 0x61])
    let signature = try DappMessageSigner.personal(message, key: key)
    var bytes = try XCTUnwrap(Data(hexString: String(signature.dropFirst(2))))
    XCTAssertEqual(bytes.count, 65)
    XCTAssertTrue(bytes[64] == 27 || bytes[64] == 28)
    bytes[64] -= 27
    let digest = Hash.keccak256(data: Data("\u{19}Ethereum Signed Message:\n3".utf8) + message)
    let recovered = try XCTUnwrap(PublicKey.recover(signature: bytes, message: digest))
    XCTAssertEqual(recovered.compressed.data, key.getPublicKeySecp256k1(compressed: true).data)
  }

  func testPersonalHexRejectsMalformedInput() {
    let key = PrivateKey()
    XCTAssertThrowsError(try DappMessageSigner.personalHex("1234", key: key))
    XCTAssertThrowsError(try DappMessageSigner.personalHex("0x1", key: key))
    XCTAssertThrowsError(try DappMessageSigner.personalHex("0xzz", key: key))
  }

  func testTypedDataRejectsMalformedJSON() {
    let key = PrivateKey()
    XCTAssertThrowsError(try DappMessageSigner.typedData("not json", key: key))
    XCTAssertThrowsError(try DappMessageSigner.typedData("[]", key: key))
  }
}
