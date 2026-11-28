import Foundation

@MainActor
struct LedgerSession {
  struct Account: Equatable {
    let deviceID: UUID
    let path: String
    let address: String
  }

  let state: LedgerSigningState
  let transport: LedgerBluetooth

  func run<T>(account: () -> Account?, isCurrent: () -> Bool,
              operation: (LedgerEthereum) async throws -> T) async throws -> T {
    guard !state.presented else { throw LedgerError.busy }
    state.begin(onCancel: { self.transport.disconnect() })
    defer { state.finish() }
    // RN LedgerSigner.ts:91-129 retries transport readiness; useLedgerConnect.ts:73-91 reconnects every three seconds.
    while true {
      guard state.presented else { throw LedgerError.disconnected }
      do {
        let ledger = try await connect(account: account)
        state.ready()
        let result = try await operation(ledger)
        guard isCurrent() else { throw WalletError.noWallet }
        return result
      } catch LedgerError.status(0x6985) {
        guard await state.waitForRetry() else { throw LedgerError.status(0x6985) }
      } catch LedgerError.status(0x6a80) {
        state.phase = .blindSigning
        throw LedgerError.status(0x6a80)
      } catch LedgerError.status(0x6511) {
        state.phase = .openApp
        try await Task.sleep(nanoseconds: 1_000_000_000)
      } catch LedgerError.status(0x6b0c) {
        state.phase = .unlock
        try await Task.sleep(nanoseconds: 1_000_000_000)
      } catch LedgerError.disconnected {
        guard state.presented, isCurrent() else { throw LedgerError.disconnected }
        state.phase = .connecting
        try await Task.sleep(nanoseconds: 3_000_000_000)
      } catch where transport.state == .failed {
        guard state.presented, isCurrent() else { throw error }
        state.phase = .connecting
        try await Task.sleep(nanoseconds: 3_000_000_000)
      }
    }
  }

  private func connect(account: () -> Account?) async throws -> LedgerEthereum {
    guard let selected = account() else { throw WalletError.noWallet }
    try await transport.connect(deviceID: selected.deviceID)
    guard account() == selected else { throw WalletError.noWallet }
    let ledger = LedgerEthereum(path: selected.path, transport: transport)
    let address = try await ledger.address()
    guard account() == selected, address.caseInsensitiveCompare(selected.address) == .orderedSame else {
      throw WalletError.invalidAddress
    }
    return ledger
  }
}
