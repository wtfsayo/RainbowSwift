// Port of src/features/charts/stores/chartsStore.ts
import Foundation

extension Preference where Value == String {
  static var candleResolution: Self { Self(key: "chartSettings.candleResolution", defaultValue: "RESOLUTION_60_MIN") }
}

extension Preference where Value == Bool {
  static var showCandles: Self { Self(key: "chartSettings.showCandles", defaultValue: true) }
}
