// Port of src/features/dapp-request/utils/requestNavigationHandlers.ts
import SwiftUI

struct DappRequestPresenter: View {
  let request: DappRequest
  let queue: DappRequestQueue

  var body: some View {
    if case .switchNetwork = request.kind {
      WalletConnectApprovalSheet(request: request, queue: queue)
    } else {
      DappRequestSheet(request: request, queue: queue)
    }
  }
}
