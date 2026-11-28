// Port of src/state/swaps/swapsStore.ts
import Foundation

extension Preference where Value == Int {
  static var preferredSwapNetwork: Self { Self(key: "swaps.preferredNetwork", defaultValue: SwapPreferences.automaticNetwork) }
}

extension Preference where Value == [String: Any] {
  fileprivate static var preferredGasSpeed: Self { Self(key: "preferred gas speed", defaultValue: [:]) }
}

enum SwapPreferences {
  static let automaticNetwork = 0

  static func selectedNetwork(_ value: Int) -> Int? { value == automaticNetwork ? nil : value }
  static func storedNetwork(_ value: Int?) -> Int { value ?? automaticNetwork }

  static var gasSpeeds: [Int: GasSpeed] {
    Preference<[String: Any]>.preferredGasSpeed.value.reduce(into: [:]) { result, entry in
      guard let chain = Int(entry.key), let raw = entry.value as? String, let speed = GasSpeed(rawValue: raw) else { return }
      result[chain] = speed
    }
  }

  static func setGasSpeed(_ speed: GasSpeed, chainId: Int) {
    var values = Preference<[String: Any]>.preferredGasSpeed.value
    values[String(chainId)] = speed.rawValue
    Preference<[String: Any]>.preferredGasSpeed.set(values)
  }
}
