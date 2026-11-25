import Foundation

enum AppEnvironment {
  static let isTest = UserDefaults.standard.bool(forKey: "IS_TEST")
}
