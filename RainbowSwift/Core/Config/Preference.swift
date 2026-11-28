import SwiftUI

struct Preference<Value> {
  let key: String
  let defaultValue: Value

  var value: Value { value(in: .standard) }
  /// Scalars read through UserDefaults' typed accessors, which coerce launch-argument strings (`-IS_TEST true`)
  /// and NSNumber the same way `bool(forKey:)` / `integer(forKey:)` / `double(forKey:)` always have.
  func value(in defaults: UserDefaults) -> Value {
    guard defaults.object(forKey: key) != nil else { return defaultValue }
    switch defaultValue {
    case is Bool: return defaults.bool(forKey: key) as? Value ?? defaultValue
    case is Int: return defaults.integer(forKey: key) as? Value ?? defaultValue
    case is Double: return defaults.double(forKey: key) as? Value ?? defaultValue
    default: return defaults.object(forKey: key) as? Value ?? defaultValue
    }
  }
  /// UserDefaults cannot store `nil`; writing an empty optional removes the key.
  func set(_ value: Value, in defaults: UserDefaults = .standard) {
    let mirror = Mirror(reflecting: value)
    if mirror.displayStyle == .optional, mirror.children.isEmpty {
      defaults.removeObject(forKey: key)
    } else {
      defaults.set(value, forKey: key)
    }
  }
  func remove(in defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}

extension Preference where Value == String {
  static var nativeCurrency: Self { Self(key: "nativeCurrency", defaultValue: "USD") }
  static var theme: Self { Self(key: "theme", defaultValue: "system") }
  static var rainbowFcmToken: Self { Self(key: "rainbowFcmToken", defaultValue: "") }
  static var language: Self { Self(key: "language", defaultValue: "en_US") }
}

extension Preference where Value == String? {
  static var selectedAccountID: Self { Self(key: "selectedAccountID", defaultValue: nil) }
}

extension Preference where Value == Data? {
  static var wallets: Self { Self(key: "wallets", defaultValue: nil) }
}

extension Preference where Value == [String: String]? {
}


extension Preference where Value == Double {
}


extension Preference where Value == [String] {
}

extension Preference where Value == [String: Bool] {
}


extension Preference where Value == [Double] {
}

extension Preference where Value == [String: Any] {
  static var preferredGasSpeed: Self { Self(key: "preferred gas speed", defaultValue: [:]) }
}

extension Preference where Value == Bool {
  static var hasShownNotificationPermissionScreen: Self { Self(key: "hasShownNotificationPermissionScreen", defaultValue: false) }
  static var notificationPending: Self { Self(key: "onboarding.notification.pending", defaultValue: false) }
}

extension AppStorage where Value == String {
  init(_ preference: Preference<String>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}

extension AppStorage where Value == Bool {
  init(_ preference: Preference<Bool>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}

extension AppStorage where Value == Int {
  init(_ preference: Preference<Int>) {
    self.init(wrappedValue: preference.defaultValue, preference.key)
  }
}
