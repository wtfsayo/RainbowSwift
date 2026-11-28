import Foundation

// HardwareWalletTxNavigator.tsx:25-79; PairHardwareWalletAgainSheet.tsx:53-71.
@MainActor
final class LedgerSigningState: ObservableObject {
  static let shared = LedgerSigningState()
  enum Phase: Equatable { case connecting, confirming, rejected, blindSigning, openApp, unlock }
  @Published var presented = false
  @Published var phase: Phase = .connecting
  private var retryContinuation: CheckedContinuation<Bool, Never>?

  func begin() { phase = .connecting; presented = true }
  func ready() { phase = .confirming }
  func finish() { if phase != .blindSigning { presented = false } }
  func waitForRetry() async -> Bool {
    phase = .rejected
    return await withCheckedContinuation { retryContinuation = $0 }
  }
  func retry() {
    let continuation = retryContinuation
    retryContinuation = nil
    phase = .connecting
    continuation?.resume(returning: true)
  }
  func cancel() {
    let continuation = retryContinuation
    retryContinuation = nil
    LedgerBluetooth.shared.disconnect()
    presented = false
    continuation?.resume(returning: false)
  }
}
