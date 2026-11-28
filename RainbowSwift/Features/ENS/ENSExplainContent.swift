// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static var ensPrimaryName: Self { .init(title: L.t("explain.ens_primary_name.title"), text: L.t("explain.ens_primary_name.text"), artwork: .emoji("❓"), extraHeight: 50) }
  static var ensManager: Self { .init(title: L.t("explain.ens_manager.title"), text: L.t("explain.ens_manager.text"), artwork: .emoji("❓"), extraHeight: -30) }
  static var ensOwner: Self { .init(title: L.t("explain.ens_owner.title"), text: L.t("explain.ens_owner.text"), artwork: .emoji("❓")) }
  static var ensResolver: Self { .init(title: L.t("explain.ens_resolver.title"), text: L.t("explain.ens_resolver.text"), artwork: .emoji("❓"), extraHeight: -60) }
  static var ensConfiguration: Self { .init(title: L.t("explain.ens_configuration.title"), text: L.t("explain.ens_configuration.text"), artwork: .emoji("❓"), extraHeight: 80) }
  static var ensOnChainDataWarning: Self { .init(title: L.t("explain.ens_on_chain_data_warning.title"), text: L.t("explain.ens_on_chain_data_warning.text"), artwork: .emoji("✋"), extraHeight: -30) }
}
