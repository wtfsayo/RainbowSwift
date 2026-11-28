import Foundation
import Observation

final class DappConnectionSelection {
  var account: Account?
  var chainID: Int?
}

/// A wallet request raised by a dapp page that needs the user's decision (RN: dapp-browser handlers → Routes.CONFIRM_REQUEST /
/// connect approval). The provider bridge creates it; the request UI resolves it with `approve()` or `reject()`.
struct DappRequest: Identifiable {
  enum Kind {
    case connect
    case switchNetwork(address: String)
    case personalSign(message: Data, address: String)
    case signTypedData(json: String, address: String, method: String)
    case sendTransaction(DappTransaction)
  }

  let id = UUID()
  let origin: URL
  let kind: Kind
  var chainID: Int = 1
  var isBrowser = true
  var dappName: String? = nil
  var dappImageURL: URL? = nil
  var proposedAddress: String? = nil
  var connectionSelection: DappConnectionSelection? = nil
  /// Performs the approved action (sign / broadcast / connect) and returns the JSON-RPC result value sent back to the page.
  /// For `.sendTransaction`, `fee` is the gas the user chose in the sheet (nil = provider's own estimate); ignored otherwise.
  let approve: (_ fee: TransferSigner.Fee?) async throws -> Any
  /// Rejects with EIP-1193 error 4001 (user rejected).
  let reject: () -> Void
}

/// eth_sendTransaction params as sent by the page (hex quantities kept verbatim).
struct DappTransaction {
  let from: String
  let to: String?
  let value: String?
  let data: String?
  let gas: String?
}

/// Pending dapp requests, one at a time like the source. The browser presents `current`; the bridge enqueues.
@Observable
final class DappRequestQueue {
  private(set) var current: DappRequest?
  private var waiting: [DappRequest] = []

  func enqueue(_ request: DappRequest) {
    if current == nil { current = request } else { waiting.append(request) }
  }

  /// Call after the current request was approved or rejected.
  func finishCurrent() {
    current = waiting.isEmpty ? nil : waiting.removeFirst()
  }
}
