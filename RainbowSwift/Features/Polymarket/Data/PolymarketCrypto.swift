// Port of src/features/polymarket/errors.ts
import Foundation
import WalletCore

// MARK: - Errors

/// Mirrors rainbow/src/features/polymarket/errors.ts.
enum PolymarketError: LocalizedError {
  /// POLYMARKET_CLOB_API_ERRORS.FOK_ORDER_NOT_FILLED
  static let fokOrderNotFilled = "order couldn't be fully filled. FOK orders are fully filled or killed."
  /// POLYMARKET_CLOB_API_ERRORS.NO_MATCH
  static let noMatch = "no match"

  enum BuyFailureReason: String, Sendable {
    case collateralConversionFailed = "collateral_conversion_failed"
    case tradingApprovalFailed = "trading_approval_failed"
  }

  case invalidInput(String)
  /// Hardware or unavailable signing key.
  case signerUnavailable(String)
  /// RN `PolymarketTransactionFailedError`: an explicit relay rejection or on-chain revert.
  case transactionFailed(String)
  /// Anything else RN surfaces as a plain `RainbowError`.
  case failure(String)
  /// RN `PolymarketBuyPositionError`.
  case buyPosition(BuyFailureReason, underlying: String)

  var errorDescription: String? {
    switch self {
    case .invalidInput(let message), .signerUnavailable(let message), .transactionFailed(let message), .failure(let message):
      message
    case .buyPosition(let reason, let underlying):
      "[polymarket] Failed to buy position: \(reason.rawValue) (\(underlying))"
    }
  }

  /// presentPolymarketOrderAlert.ts: FOK-not-filled and no-match share the "unfilled" copy.
  var isUnfilledOrder: Bool {
    guard case .failure(let message) = self else { return false }
    return message == Self.fokOrderNotFilled || message == Self.noMatch
  }
}

// MARK: - Hex and ABI words

enum PolymarketCodec {
  static func keccak(_ data: Data) -> Data { Hash.keccak256(data: data) }

  static func hex(_ data: Data) -> String { "0x" + data.hexString }

  static func data(hex: String) throws -> Data {
    let digits = hex.hasPrefix("0x") || hex.hasPrefix("0X") ? String(hex.dropFirst(2)) : hex
    if digits.isEmpty { return Data() }
    guard let data = Data(hexString: digits.count % 2 == 0 ? digits : "0" + digits) else {
      throw PolymarketError.invalidInput("Invalid hex string")
    }
    return data
  }

  /// EIP-55 form of an address (viem `getAddress`).
  static func checksum(_ address: String) throws -> String {
    guard let parsed = AnyAddress(string: address, coin: .ethereum) else {
      throw PolymarketError.invalidInput("Invalid address \(address)")
    }
    return parsed.description
  }

  static func addressBytes(_ address: String) throws -> Data {
    let bytes = try data(hex: address)
    guard bytes.count == 20 else { throw PolymarketError.invalidInput("Invalid address \(address)") }
    return bytes
  }

  // 32-byte ABI words

  static func word(address: String) throws -> Data {
    Data(repeating: 0, count: 12) + (try addressBytes(address))
  }

  static func word(decimal: String) throws -> Data {
    guard !decimal.isEmpty, decimal.allSatisfy({ $0.isASCII && $0.isNumber }) else {
      throw PolymarketError.invalidInput("Invalid integer \(decimal)")
    }
    let bytes = Data.bigEndianDecimal(decimal)
    guard bytes.count <= 32 else { throw PolymarketError.invalidInput("Integer out of range \(decimal)") }
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  static func word(uint value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  static func word(bytes32 hex: String) throws -> Data {
    let bytes = try data(hex: hex)
    guard bytes.count == 32 else { throw PolymarketError.invalidInput("Expected 32 bytes") }
    return bytes
  }

  static let maxUint256 = Data(repeating: 0xff, count: 32)

  /// Right-pads to a 32-byte boundary.
  static func padded(_ data: Data) -> Data {
    let remainder = data.count % 32
    return remainder == 0 ? data : data + Data(repeating: 0, count: 32 - remainder)
  }

  // Calldata

  static func selector(_ signature: String) -> Data { keccak(Data(signature.utf8)).prefix(4) }

  /// viem encodeFunctionData for functions with only static 32-byte arguments.
  static func calldata(_ signature: String, _ words: [Data]) -> String {
    hex(selector(signature) + words.reduce(Data()) { $0 + $1 })
  }

  static func erc20ApproveCalldata(spender: String) throws -> String {
    calldata("approve(address,uint256)", [try word(address: spender), maxUint256])
  }

  static func setApprovalForAllCalldata(operatorAddress: String) throws -> String {
    calldata("setApprovalForAll(address,bool)", [try word(address: operatorAddress), word(uint: 1)])
  }

  static func wrapCalldata(asset: String, to: String, amount: String) throws -> String {
    calldata("wrap(address,address,uint256)", [try word(address: asset), try word(address: to), try word(decimal: amount)])
  }

  static func unwrapCalldata(asset: String, to: String, amount: String) throws -> String {
    calldata("unwrap(address,address,uint256)", [try word(address: asset), try word(address: to), try word(decimal: amount)])
  }

  /// Gnosis MultiSend.multiSend(bytes) for a packed transaction list.
  static func multiSendCalldata(packed: Data) -> String {
    let length = Data.bigEndianInt(packed.count)
    let lengthWord = Data(repeating: 0, count: 32 - length.count) + length
    return hex(selector("multiSend(bytes)") + word(uint: 32) + lengthWord + padded(packed))
  }
}

// MARK: - EIP-712

/// Hand-rolled EIP-712 digests for the exact typed-data shapes the RN dependencies sign. Every digest is
/// `keccak256(0x1901 ‖ domainSeparator ‖ hashStruct(message))` with viem/ethers `_signTypedData` semantics.
enum PolymarketEIP712 {
  static let domainWithName = "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
  static let domainChainOnly = "EIP712Domain(uint256 chainId,address verifyingContract)"
  static let clobAuthDomain = "EIP712Domain(string name,string version,uint256 chainId)"

  static func typeHash(_ type: String) -> Data { PolymarketCodec.keccak(Data(type.utf8)) }

  static func hashString(_ value: String) -> Data { PolymarketCodec.keccak(Data(value.utf8)) }

  static func hashStruct(_ type: String, _ words: [Data]) -> Data {
    PolymarketCodec.keccak(words.reduce(typeHash(type)) { $0 + $1 })
  }

  static func digest(domainSeparator: Data, structHash: Data) -> Data {
    PolymarketCodec.keccak(Data([0x19, 0x01]) + domainSeparator + structHash)
  }

  /// Standard `name/version/chainId/verifyingContract` domain separator.
  static func domainSeparator(name: String, version: String, verifyingContract: String) throws -> Data {
    hashStruct(domainWithName, [
      hashString(name), hashString(version), PolymarketCodec.word(uint: PolymarketConfig.chainID),
      try PolymarketCodec.word(address: verifyingContract),
    ])
  }

  // clob-client-v2 signing/eip712.ts buildClobEip712Signature
  static let clobAuthMessage = "This message attests that I control the given wallet"

  static func clobAuthDigest(address: String, timestamp: String, nonce: Int) throws -> Data {
    let domain = hashStruct(clobAuthDomain, [
      hashString("ClobAuthDomain"), hashString("1"), PolymarketCodec.word(uint: PolymarketConfig.chainID),
    ])
    let message = hashStruct("ClobAuth(address address,string timestamp,uint256 nonce,string message)", [
      try PolymarketCodec.word(address: address), hashString(timestamp), PolymarketCodec.word(uint: nonce), hashString(clobAuthMessage),
    ])
    return digest(domainSeparator: domain, structHash: message)
  }

  // builder-relayer-client builder/safe.ts createStructHash (domain has no name/version)
  static func safeTransactionHash(
    safe: String, to: String, value: String, data: Data, operation: Int, nonce: String
  ) throws -> Data {
    let domain = hashStruct(domainChainOnly, [PolymarketCodec.word(uint: PolymarketConfig.chainID), try PolymarketCodec.word(address: safe)])
    let zeroAddress = Data(repeating: 0, count: 32)
    let message = hashStruct(
      "SafeTx(address to,uint256 value,bytes data,uint8 operation,uint256 safeTxGas,uint256 baseGas,uint256 gasPrice,address gasToken,address refundReceiver,uint256 nonce)",
      [
        try PolymarketCodec.word(address: to), try PolymarketCodec.word(decimal: value), PolymarketCodec.keccak(data),
        PolymarketCodec.word(uint: operation), PolymarketCodec.word(uint: 0), PolymarketCodec.word(uint: 0), PolymarketCodec.word(uint: 0),
        zeroAddress, zeroAddress, try PolymarketCodec.word(decimal: nonce),
      ]
    )
    return digest(domainSeparator: domain, structHash: message)
  }

  // builder-relayer-client builder/deposit-wallet.ts signBatch
  static func depositWalletBatchDigest(wallet: String, nonce: String, deadline: String, calls: [PolymarketCall]) throws -> Data {
    let callType = "Call(address target,uint256 value,bytes data)"
    var callHashes = Data()
    for call in calls {
      callHashes += hashStruct(callType, [
        try PolymarketCodec.word(address: call.to), try PolymarketCodec.word(decimal: call.value),
        PolymarketCodec.keccak(try PolymarketCodec.data(hex: call.data)),
      ])
    }
    let domain = try domainSeparator(name: "DepositWallet", version: "1", verifyingContract: wallet)
    let message = hashStruct("Batch(address wallet,uint256 nonce,uint256 deadline,Call[] calls)" + callType, [
      try PolymarketCodec.word(address: wallet), try PolymarketCodec.word(decimal: nonce), try PolymarketCodec.word(decimal: deadline),
      PolymarketCodec.keccak(callHashes),
    ])
    return digest(domainSeparator: domain, structHash: message)
  }
}

// MARK: - Signer

/// A signing key held for the length of one Polymarket operation, so a flow that signs many messages (API key derivation,
/// approvals, order, fee transfer) authenticates the user once. Mirrors RN `loadWallet`, which loads the EOA wallet once per
/// `usePolymarketClients` lifetime; hardware wallets are unsupported there too (`resolveSigningWallet`).
final class PolymarketSigner: @unchecked Sendable {
  /// EIP-55 address of the EOA.
  let address: String
  private let key: PrivateKey

  private init(key: PrivateKey) {
    self.key = key
    self.address = CoinType.ethereum.deriveAddress(privateKey: key)
  }

  /// Authenticates with `WalletService` (device auth) and captures the selected account's key.
  static func authenticated() async throws -> PolymarketSigner {
    do {
      return PolymarketSigner(key: try await WalletService.shared.signingKey())
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw PolymarketError.signerUnavailable("[PolymarketClients] Failed to load wallet: \(error.localizedDescription)")
    }
  }

  /// Raw 65-byte secp256k1 signature over a 32-byte digest; v is 27/28 (ethers/viem `signTypedData`).
  func sign(digest: Data) throws -> Data {
    guard digest.count == 32, var signature = key.sign(digest: digest, curve: .secp256k1), signature.count == 65, signature[64] <= 1 else {
      throw PolymarketError.failure("[polymarket] Failed to sign")
    }
    signature[64] += 27
    return signature
  }

  func signHex(digest: Data) throws -> String { PolymarketCodec.hex(try sign(digest: digest)) }

  /// ethers `signMessage(arrayify(hash))`: personal_sign over 32 raw bytes (builder-abstract-signer EthersSigner.signMessage).
  func signPersonal(_ message: Data) throws -> Data {
    let prefix = Data("\u{19}Ethereum Signed Message:\n\(message.count)".utf8)
    return try sign(digest: PolymarketCodec.keccak(prefix + message))
  }

  /// WalletService.sign(_:) with the already-authenticated key: signs a fully built input and returns the raw transaction hex (no 0x).
  func sign(_ input: EthereumSigningInput) throws -> String {
    var keyed = input
    keyed.privateKey = key.data
    let output: EthereumSigningOutput = AnySigner.sign(input: keyed, coin: .ethereum)
    guard output.error == .ok else { throw WalletError.signingFailed(output.errorMessage) }
    return output.encoded.hexString
  }
}
