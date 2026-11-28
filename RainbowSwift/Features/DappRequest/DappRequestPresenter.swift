// Port of src/features/dapp-request/utils/requestNavigationHandlers.ts
import SwiftUI

struct DappRequestPresenter: View {
  let request: DappRequest
  let queue: DappRequestQueue

  var body: some View {
    switch request.kind {
    case .connect, .switchNetwork:
      WalletConnectApprovalSheet(input: .request(request, queue))
    default:
      DappRequestSheet(request: request, queue: queue)
    }
  }
}
