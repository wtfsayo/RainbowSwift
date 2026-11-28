// Port of features/delegation/utils/{sponsoredCalls,willDelegate,calls}.ts and SDK callsPlanner.ts.
import Foundation

struct SponsoredCallsReview {
  fileprivate let client: RainbowRelayClient
  fileprivate let prepared: RelayPreparedExecution
  fileprivate let expected: RelayExpectedExecution
  fileprivate let attempt = RainbowRelayClient.ExecuteAttempt()
  var executionId: String { prepared.executionId }
  var terms: RelayQuoteTerms { prepared.terms }
  var sourceCalls: [RelayCall] { prepared.calls }
  var walletRequests: [[String: Any]] { prepared.walletProgram }

  init(client: RainbowRelayClient, prepared: RelayPreparedExecution, expected: RelayExpectedExecution) {
    self.client = client
    self.prepared = prepared
    self.expected = expected
  }
}

struct DelegationExecutionService {
  let remoteConfig: RemoteConfigStore

  enum Failure: LocalizedError {
    case unavailable, runtimeMismatch, execution(String), terminalExecution(status: String, code: String?, message: String)
    var errorDescription: String? {
      switch self {
      case .unavailable: return "Delegated execution is not available for this account and network."
      case .runtimeMismatch: return "The delegation contract does not match the supported Calibur runtime."
      case .execution(let message): return message
      case .terminalExecution(_, _, let message): return message
      }
    }
  }


  static func isEnabled(address: String) -> Bool {
    !Preference<[String]>.delegationDisabledAddresses.value.contains(address.lowercased())
  }

  @MainActor static func setEnabled(_ enabled: Bool, address: String) {
    guard AddressValidation.isValidAddress(address) else { return }
    var disabled = Set(Preference<[String]>.delegationDisabledAddresses.value)
    if enabled { disabled.remove(address.lowercased()) } else { disabled.insert(address.lowercased()) }
    Preference<[String]>.delegationDisabledAddresses.set(Array(disabled))
  }

  func canUseDelegatedExecution(account: Account?) -> Bool {
    guard let account, !account.isReadOnly, account.ledgerDeviceID == nil, AddressValidation.isValidAddress(account.address) else { return false }
    return DelegationStatusClient.enabled(remoteConfig: remoteConfig) && Self.isEnabled(address: account.address)
  }

  func willDelegate(account: Account, chainId: Int) async -> Bool? {
    guard canUseDelegatedExecution(account: account) else { return false }
    guard let status = try? await DelegationStatusClient().network(address: account.address, chainId: chainId) else { return nil }
    // useWillDelegate selects the backend decision without the runtime check used at preparation.
    return Self.authority(status: status, chainId: chainId, onchain: nil)?.code == 2
  }

  // resolveExecutionDelegationDecision: a stale NOT_DELEGATED status may race a mined authorization.
  static func authority(status: DelegationStatus?, chainId: Int, onchain: String?) -> (code: UInt8, address: String)? {
    guard let status else { return nil }
    let canonical = DelegationProtocol.implementation.lowercased()
    if DelegationStatusKind.isRainbowDelegated(status.delegationStatus) {
      guard let onchain, onchain.lowercased() == canonical else { return nil }
      return (1, onchain)
    }
    let notDelegated = status.delegationStatus == DelegationStatusKind.notDelegated
    guard DelegationProtocol.chains.contains(chainId), notDelegated || DelegationStatusKind.isThirdPartyDelegated(status.delegationStatus),
          let reason = status.updates?.reason, ["UPDATE_REASON_RAINBOW_ONBOARDING", "UPDATE_REASON_UPGRADE_AVAILABLE"].contains(reason),
          status.updates?.latest.map({ $0.address.lowercased() == canonical }) ?? true else { return nil }
    if notDelegated, let onchain, onchain.lowercased() == canonical { return (1, onchain) }
    return (2, DelegationProtocol.implementation)
  }

  func prepareSponsoredCalls(account: Account, chainId: Int, calls: [RelayCall]) async throws -> SponsoredCallsReview? {
    guard let network = BackendNetworksStore.currentNetworks.first(where: { $0.id == chainId }) else { return nil }
    return try await prepareSponsoredCalls(account: account, network: network, calls: calls)
  }

  @MainActor
  func execute(_ review: SponsoredCallsReview, wallet: WalletService) async throws -> ManagedExecutionStatus {
    let expected = review.expected
    guard DelegationStatusClient.enabled(remoteConfig: remoteConfig), Self.isEnabled(address: expected.account),
          DelegationSigner(wallet: wallet).canSign(account: expected.account) else { throw Failure.unavailable }
    let status: ManagedExecutionStatus
    do {
      let update = try await review.client.execute(review.prepared, expected: expected, wallet: wallet, attempt: review.attempt)
      status = try ManagedExecutionStatus(executionId: review.executionId, update: update)
    } catch RainbowRelayClient.ExecutionFailure.submissionPending {
      status = RelaySettlement.pending(executionId: review.executionId)
    }
    if let failure = status.failureMessage {
      // RN features/delegation/utils/managedExecutionFailure.ts:17-25 falls back if the status refresh fails.
      let refreshed = try? await review.client.request(.status(review.executionId))
      let detail = refreshed.flatMap { try? ManagedExecutionStatus(executionId: review.executionId, update: $0) }
      let terminal = detail?.failureMessage == nil ? status : detail!
      throw Failure.terminalExecution(status: terminal.status, code: terminal.errorCode, message: detail?.failureMessage ?? failure)
    }
    if ["SUBMITTING", "PENDING", "CONFIRMED"].contains(status.status) {
      for request in expected.walletProgram {
        if case .signAuthorization(let chainId, let address, _) = request {
          await DelegationStatusClient.record(address: expected.account, chainId: chainId, contract: address)
          break
        }
      }
    }
    return status
  }

  func status(executionId: String) async throws -> ManagedExecutionStatus {
    let client = try RainbowRelayClient.configured(remoteConfig: remoteConfig)
    return try await ManagedExecutionStatus(executionId: executionId, update: client.request(.status(executionId)))
  }

  func waitForConfirmation(executionId: String) async throws {
    let clock = ContinuousClock()
    let start = clock.now
    var lastStatus: String?, lastError: RelaySettlement.StatusFailure?
    while start.duration(to: clock.now) <= RelaySettlement.confirmationTimeout {
      let update: ManagedExecutionStatus
      do { update = try await status(executionId: executionId) }
      catch {
        try Task.checkCancellation()
        // RN features/delegation/utils/waitForManagedExecution.ts:30.
        lastError = RelaySettlement.StatusFailure(error)
        try await Task.sleep(for: RelaySettlement.interval); continue
      }
      lastStatus = update.status
      lastError = nil
      if update.status == "CONFIRMED" { return }
      if let failure = update.failureMessage {
        throw Failure.terminalExecution(status: update.status, code: update.errorCode, message: failure)
      }
      // RN features/delegation/utils/waitForManagedExecution.ts:43.
      try await Task.sleep(for: RelaySettlement.interval)
    }
    let detail = lastError.map { ", last error: \($0.message)" } ?? ""
    throw Failure.execution("Timed out waiting for managed relay confirmation (\(executionId), last status: \(lastStatus ?? "unknown")\(detail))")
  }
}
