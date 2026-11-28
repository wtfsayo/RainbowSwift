// Port of @rainbow-me/sdk dist/index.js:8618-8666,8755-8814,8830-8867,9005-9034.
import Foundation

enum RelayPreparedBinding {
  enum Failure: Error {
    case signerMismatch, chainSetMismatch, payerMismatch, invalidTime, invalidCursor, bindingMismatch, invalidSignature
  }

  /// The expected binding must be computed from the requested intent, calls, execution and continuation,
  /// not copied from the relay response.
  static func validate(response: RelayResponseBinding, expected: RelayResponseBinding,
                       signature: String, responseSigner: String, expectedSigner: String,
                       responseChainSetHash: String, expectedChainSetHash: String,
                       payer: String, expectedPayer: String?, issuedAt: Int64, expiresAt: Int64,
                       maxClockSkewSec: Int64, now: Int64, walletProgramCount: Int) throws {
    guard AddressValidation.isValidAddress(responseSigner), AddressValidation.isValidAddress(expectedSigner),
          responseSigner.caseInsensitiveCompare(expectedSigner) == .orderedSame else { throw Failure.signerMismatch }
    guard responseChainSetHash == expectedChainSetHash else { throw Failure.chainSetMismatch }
    guard expectedPayer == nil || payer == expectedPayer else { throw Failure.payerMismatch }
    let (ttl, ttlOverflow) = expiresAt.subtractingReportingOverflow(issuedAt)
    let (latest, latestOverflow) = expiresAt.subtractingReportingOverflow(max(maxClockSkewSec, 5))
    guard maxClockSkewSec >= 0, !ttlOverflow, !latestOverflow, (10...120).contains(ttl), now <= latest else {
      throw Failure.invalidTime
    }
    guard walletProgramCount >= 0, UInt64(response.walletCursor) <= UInt64(walletProgramCount),
          response.walletCursor == expected.walletCursor else { throw Failure.invalidCursor }
    guard response == expected else { throw Failure.bindingMismatch }
    guard try RelayResponseSignature.verify(response, signature: signature, signer: expectedSigner) else {
      throw Failure.invalidSignature
    }
  }
}
