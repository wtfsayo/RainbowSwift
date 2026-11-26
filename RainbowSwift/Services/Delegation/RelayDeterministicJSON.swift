// Port of @rainbow-me/sdk dist/index.js:7250-7282 (src/relay/deterministicJson.ts).
import Foundation
import CoreFoundation
import JavaScriptCore
import WalletCore

enum RelayDeterministicJSON {
  enum Failure: Error { case invalidValue }

  static func hash(_ value: Any) throws -> String {
    "0x" + Hash.keccak256(data: Data(try serialize(value).utf8)).hexString
  }

  static func serialize(_ value: Any) throws -> String {
    guard let context = JSContext(), let json = context.objectForKeyedSubscript("JSON") else { throw Failure.invalidValue }
    func jsStringify(_ value: Any) throws -> String {
      guard let result = json.invokeMethod("stringify", withArguments: [value]), !result.isUndefined,
            let text = result.toString(), context.exception == nil else { throw Failure.invalidValue }
      return text
    }
    func encode(_ value: Any) throws -> String {
      if value is NSNull { return "null" }
      if let value = value as? String { return try jsStringify(value) }
      if let value = value as? NSNumber {
        if CFGetTypeID(value) == CFBooleanGetTypeID() { return value.boolValue ? "true" : "false" }
        guard value.doubleValue.isFinite else { throw Failure.invalidValue }
        return try jsStringify(value)
      }
      if let value = value as? [Any] { return "[" + (try value.map(encode)).joined(separator: ",") + "]" }
      if let value = value as? [String: Any] {
        let keys = value.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
        let fields = try keys.map { key in try jsStringify(key) + ":" + encode(value[key]!) }
        return "{" + fields.joined(separator: ",") + "}"
      }
      throw Failure.invalidValue
    }
    return try encode(value)
  }
}
