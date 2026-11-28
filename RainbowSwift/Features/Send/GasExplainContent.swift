// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  enum BaseFeeTrend { case stable, falling, rising, surging, none }

  static func gas(network: String, symbol: String, icon: URL?) -> Self {
    .init(title: L.t("explain.gas.title", ["networkName": network]), text: L.t("explain.gas.text", ["networkName": network]), artwork: .coin(symbol: symbol, icon: icon), extraHeight: 2)
  }

  static func currentBaseFee(trend: BaseFeeTrend, value: String?) -> Self {
    let prefix = L.t("explain.base_fee.text_prefix")
    let info: (emoji: String, text: String, height: CGFloat, label: String, color: Color)
    // ExplainSheet.tsx:668-674 uses GAS_TRENDS from the light palette in both themes.
    switch trend {
    case .stable: info = ("🌞", prefix + L.t("explain.base_fee.text_stable"), 28, "􀆮  " + L.t("gas.card.stable"), RColor.Legacy.yellowFavorite)
    case .falling: info = ("📉", prefix + L.t("explain.base_fee.text_falling"), 2, "􀄱 " + L.t("gas.card.falling"), .green60)
    case .rising: info = ("🥵", prefix + L.t("explain.base_fee.text_rising"), 54, "􀰾  " + L.t("gas.card.rising"), .orange60)
    case .surging: info = ("🎢", prefix + L.t("explain.base_fee.text_surging"), 54, "􀇿  " + L.t("gas.card.surging"), .red60)
    case .none: info = ("⛽", prefix, -40, "", .blue60)
    }
    return .init(title: L.t("explain.base_fee.title"), text: info.text, artwork: .emoji(info.emoji), extraHeight: info.height, badge: value.map { .init(text: info.label.isEmpty ? $0 : "\(info.label) · \($0)", color: info.color) })
  }

  static var maxBaseFee: Self { .init(title: L.t("explain.max_base_fee.title"), text: L.t("explain.max_base_fee.text"), artwork: .emoji("📈"), extraHeight: -31) }
  static var minerTip: Self { .init(title: L.t("explain.miner_tip.title"), text: L.t("explain.miner_tip.text"), artwork: .emoji("⛏"), extraHeight: -31) }
  static var sendingToContract: Self { .init(title: L.t("explain.sending_to_contract.title"), text: L.t("explain.sending_to_contract.text"), artwork: .emoji("✋"), extraHeight: 80) }
}
