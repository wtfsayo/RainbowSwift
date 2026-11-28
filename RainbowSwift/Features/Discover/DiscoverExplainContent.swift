// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static func unverified(symbol: String, explorerURL: URL?) -> Self {
    let text = explorerURL.map { explainFragments("explain.unverified", url: $0.absoluteString) }
      ?? (L.t("explain.unverified.fragment1") + L.t("explain.unverified.fragment2") + L.t("explain.unverified.fragment3"))
    return .init(title: L.t("explain.unverified.title", ["symbol": symbol]), text: text, artwork: .emoji("⚠️"), extraHeight: 120, action: .primaryWithBack(title: L.t("button.continue"), invokesContinue: true))
  }
}
