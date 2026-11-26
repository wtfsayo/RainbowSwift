// Port of src/features/cash/navigation/getAddCashRoute.ts
// Add Cash entry: legacy on-ramp, setup resume, intro, or cash sheet.
import Foundation

enum CashAddRoute {
  case fiatOnRamp, intro, setup, addCash

  static func resolve(cashEnabled: Bool, experimentalCashEnabled: Bool, hasAccount: Bool, phoneVerified: Bool) -> CashAddRoute {
    guard cashEnabled || experimentalCashEnabled else { return .fiatOnRamp }
    guard !hasAccount else { return .addCash }
    return phoneVerified ? .setup : .intro
  }
}
