// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static func walletConnectInvalidNamespaces(message: String) -> Self {
    .init(title: L.t("walletconnect.errors.generic_title"), text: L.t("walletconnect.errors.namespaces_invalid") + "\n\n" + message, action: .compactBack(title: L.t("walletconnect.errors.go_back")))
  }
}
