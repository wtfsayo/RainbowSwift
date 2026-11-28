import Foundation

extension Preference where Value == Data? {
  static var discoverSurface: Self { Self(key: "discover.surface.v1", defaultValue: nil) }
  static var currencyConversion: Self { Self(key: "currencyConversionStore", defaultValue: nil) }
}

extension Preference where Value == [String] {
  static func pinnedCoins(_ address: String) -> Self { Self(key: "pinned-coins-obj-" + address, defaultValue: []) }
  static func openCollections(_ address: String) -> Self { Self(key: "open-collections_" + address.lowercased(), defaultValue: ["showcase"]) }
  static func hiddenCoins(_ address: String) -> Self { Self(key: "hidden-coins-" + address, defaultValue: []) }
}

extension Preference where Value == Bool {
  static func positionsOpen(_ address: String) -> Self { Self(key: "positions-open-" + address, defaultValue: false) }
  static func claimablesOpen(_ address: String) -> Self { Self(key: "claimables-open-" + address, defaultValue: false) }
}
