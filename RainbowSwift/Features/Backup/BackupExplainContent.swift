// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static var backup: Self { .init(title: L.t("explain.backup.title"), text: L.t("back_up.explainers.backup", ["cloudPlatformName": "iCloud"]), artwork: .emoji("🔐"), extraHeight: 20) }
}
