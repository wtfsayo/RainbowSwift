// Port of @rainbow-me/sdk dist/index.js:7687-7897,9292-9320,9525-9583,9991-10065.
import Foundation

extension RainbowRelayClient {
  enum ExecutionFailure: Error { case invalidStatus, immutableApprovalDrift, invalidCursor, submissionPending }

  private func isTransport(_ error: Error) -> Bool {
    if let url = error as? URLError { return url.code != .cancelled }
    return (error as? Failure)?.isTransport == true
  }

  final class ExecuteAttempt {
    fileprivate var proof: String?
    fileprivate var results: [[String: Any]] = []
    fileprivate var inFlight = false
  }

  @MainActor
  func execute(_ initial: RelayPreparedExecution, expected original: RelayExpectedExecution,
               wallet: WalletService, attempt: ExecuteAttempt = ExecuteAttempt()) async throws -> [String: Any] {
    guard !attempt.inFlight else { throw Failure.invalidConfiguration }
    attempt.inFlight = true
    defer { attempt.inFlight = false }
    guard original.quoteSigner.caseInsensitiveCompare(quoteSigner) == .orderedSame else { throw Failure.invalidConfiguration }
    var expected = original
    try RelayPreflight.validate(initial, expected: expected, now: Int64(Date().timeIntervalSince1970))
    if attempt.proof == nil {
      attempt.proof = try await DelegatedWalletProgram.signExecutionDigest(initial.responseBinding.executionDigest,
        account: expected.account, wallet: wallet)
    }
    for step in expected.walletProgram.dropFirst(Int(initial.walletCursor) + attempt.results.count) {
      attempt.results.append(try await walletResult(step, account: expected.account, chainId: expected.chainId, wallet: wallet))
    }
    guard let proof = attempt.proof else { throw Failure.invalidConfiguration }
    var body: [String: Any] = ["submittedCalls": initial.calls.map { ["to": $0.to, "value": $0.value, "data": $0.data] },
                               "userSignature": proof]
    if !attempt.results.isEmpty { body["walletResults"] = attempt.results }
    var update = try await request(.execute(initial.executionId), body: body)
    var lastCursor: UInt32?
    while try ManagedExecutionStatus(executionId: initial.executionId, update: update).status == "AWAITING_WALLET" {
      let next = try RelayPreparedDecoder.decode(update)
      guard next.executionId == initial.executionId,
            next.responseBinding.executionDigest == initial.responseBinding.executionDigest,
            next.responseBinding.quoteDigest == initial.responseBinding.quoteDigest else { throw ExecutionFailure.immutableApprovalDrift }
      guard Int(next.walletCursor) < expected.walletProgram.count,
            lastCursor.map({ next.walletCursor > $0 }) ?? true else { throw ExecutionFailure.invalidCursor }
      expected.walletCursor = next.walletCursor
      try RelayPreflight.validate(next, expected: expected, now: Int64(Date().timeIntervalSince1970))
      var results: [[String: Any]] = []
      for step in expected.walletProgram.dropFirst(Int(next.walletCursor)) {
        results.append(try await walletResult(step, account: expected.account, chainId: expected.chainId, wallet: wallet))
      }
      lastCursor = next.walletCursor
      do {
        update = try await request(.walletResults(initial.executionId), body: ["walletResults": results])
      } catch where isTransport(error) {
        try Task.checkCancellation()
        update = try await recoverWalletSubmission(initial: initial, expected: expected, submittedCursor: next.walletCursor, results: results)
      }
    }
    return update
  }

  @MainActor
  private func walletResult(_ request: DelegatedWalletProgram.Request, account: String, chainId: Int, wallet: WalletService) async throws -> [String: Any] {
    switch try await DelegatedWalletProgram.sign(request, account: account, chainId: chainId, wallet: wallet) {
    case .signature(let signature): return ["signature": signature]
    case .transactionHash(let hash): return ["txHash": hash]
    case .authorization(let auth):
      return ["authorization": ["address": auth.address, "chainId": auth.chainId, "nonce": auth.nonce,
                                "yParity": Int(auth.yParity), "r": auth.r, "s": auth.s]]
    }
  }

  private func recoverWalletSubmission(initial: RelayPreparedExecution, expected: RelayExpectedExecution,
                                       submittedCursor: UInt32, results: [[String: Any]]) async throws -> [String: Any] {
    var update: [String: Any]?
    for attempt in 0..<RelaySettlement.recoveryAttempts {
      let candidate: [String: Any]
      let current: String
      do {
        candidate = try await request(.status(initial.executionId))
        current = try ManagedExecutionStatus(executionId: initial.executionId, update: candidate).status
      } catch {
        try Task.checkCancellation()
        throw ExecutionFailure.submissionPending
      }
      update = candidate
      if current == "AWAITING_WALLET" || ["CONFIRMED", "REVERTED", "FAILED"].contains(current) { break }
      if attempt + 1 < RelaySettlement.recoveryAttempts { try await Task.sleep(for: RelaySettlement.interval) }
    }
    guard let update else { throw ExecutionFailure.submissionPending }
    guard try ManagedExecutionStatus(executionId: initial.executionId, update: update).status == "AWAITING_WALLET" else { return update }
    let next = try RelayPreparedDecoder.decode(update)
    guard next.executionId == initial.executionId,
          next.responseBinding.executionDigest == initial.responseBinding.executionDigest,
          next.responseBinding.quoteDigest == initial.responseBinding.quoteDigest else { throw ExecutionFailure.immutableApprovalDrift }
    var nextExpected = expected
    nextExpected.walletCursor = next.walletCursor
    try RelayPreflight.validate(next, expected: nextExpected, now: Int64(Date().timeIntervalSince1970))
    if next.walletCursor > submittedCursor { return update }
    guard next.walletCursor == submittedCursor else { throw ExecutionFailure.invalidCursor }
    do { return try await request(.walletResults(initial.executionId), body: ["walletResults": results]) }
    catch where isTransport(error) { try Task.checkCancellation(); throw ExecutionFailure.submissionPending }
  }
}
