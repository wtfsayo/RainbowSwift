import Foundation
import WalletCore
import CoreFoundation

// LedgerSigner.ts:151-165 hashes the EIP-712 domain and primary message separately.
enum LedgerTypedData {
  struct Field: Decodable { let name: String; let type: String }
  struct Document: Decodable {
    let types: [String: [Field]]
    let primaryType: String
  }

  static func hashes(_ json: String) throws -> (Data, Data) {
    guard let data = json.data(using: .utf8),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let domain = object["domain"] as? [String: Any],
          let message = object["message"] as? [String: Any] else { throw LedgerError.invalidData }
    let document = try JSONDecoder().decode(Document.self, from: data)
    return (try hashStruct("EIP712Domain", domain, document.types),
            try hashStruct(document.primaryType, message, document.types))
  }

  private static func hashStruct(_ name: String, _ value: [String: Any], _ types: [String: [Field]]) throws -> Data {
    guard let fields = types[name] else { throw LedgerError.invalidData }
    var dependencies = Set<String>()
    func visit(_ type: String) {
      let base = String(type.prefix { $0 != "[" })
      guard base != name, types[base] != nil, dependencies.insert(base).inserted else { return }
      for field in types[base] ?? [] { visit(field.type) }
    }
    fields.forEach { visit($0.type) }
    func definition(_ type: String) throws -> String {
      guard let fields = types[type] else { throw LedgerError.invalidData }
      return type + "(" + fields.map { "\($0.type) \($0.name)" }.joined(separator: ",") + ")"
    }
    let encodedType = try ([name] + dependencies.sorted()).map(definition).joined()
    var encoded = Hash.keccak256(data: Data(encodedType.utf8))
    for field in fields {
      guard let fieldValue = value[field.name], !(fieldValue is NSNull) else { throw LedgerError.invalidData }
      encoded.append(try encode(field.type, fieldValue, types))
    }
    return Hash.keccak256(data: encoded)
  }

  private static func encode(_ type: String, _ value: Any, _ types: [String: [Field]]) throws -> Data {
    if type.hasSuffix("]"), let open = type.lastIndex(of: "["), let array = value as? [Any] {
      let size = type[type.index(after: open)..<type.index(before: type.endIndex)]
      if !size.isEmpty, Int(size) != array.count { throw LedgerError.invalidData }
      let base = String(type[..<open])
      var encoded = Data()
      for item in array { encoded.append(try encode(base, item, types)) }
      return Hash.keccak256(data: encoded)
    }
    if types[type] != nil {
      guard let object = value as? [String: Any] else { throw LedgerError.invalidData }
      return try hashStruct(type, object, types)
    }
    if type == "string" {
      guard let string = value as? String else { throw LedgerError.invalidData }
      return Hash.keccak256(data: Data(string.utf8))
    }
    if type == "bytes" {
      guard let bytes = hex(value) else { throw LedgerError.invalidData }
      return Hash.keccak256(data: bytes)
    }
    if type.hasPrefix("bytes"), let count = Int(type.dropFirst(5)), (1...32).contains(count) {
      guard let bytes = hex(value), bytes.count == count else { throw LedgerError.invalidData }
      return bytes + Data(repeating: 0, count: 32 - count)
    }
    if type == "address" {
      guard let bytes = hex(value), bytes.count == 20 else { throw LedgerError.invalidData }
      return Data(repeating: 0, count: 12) + bytes
    }
    if type == "bool" {
      guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { throw LedgerError.invalidData }
      return Data(repeating: 0, count: 31) + Data([number.boolValue ? 1 : 0])
    }
    let signed = type.hasPrefix("int")
    guard signed || type.hasPrefix("uint") else { throw LedgerError.invalidData }
    let suffix = type.dropFirst(signed ? 3 : 4)
    guard let bits = suffix.isEmpty ? 256 : Int(suffix), bits >= 8, bits <= 256, bits % 8 == 0 else { throw LedgerError.invalidData }
    let text: String
    if let string = value as? String { text = string }
    else if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() { text = number.stringValue }
    else { throw LedgerError.invalidData }
    let negative = text.hasPrefix("-")
    guard !negative || signed else { throw LedgerError.invalidData }
    let magnitude = negative ? String(text.dropFirst()) : text
    let bytes: Data
    if magnitude.hasPrefix("0x") {
      let raw = String(magnitude.dropFirst(2))
      guard let decoded = Data(hexString: raw.count % 2 == 0 ? raw : "0" + raw) else { throw LedgerError.invalidData }
      bytes = Data(decoded.drop(while: { $0 == 0 }))
    } else {
      guard !magnitude.isEmpty, magnitude.allSatisfy({ $0.isASCII && $0.isNumber }) else { throw LedgerError.invalidData }
      bytes = Data.bigEndianDecimal(magnitude)
    }
    guard bytes.count <= bits / 8 else { throw LedgerError.invalidData }
    if signed, bytes.count == bits / 8, let first = bytes.first {
      if negative {
        guard first < 0x80 || (first == 0x80 && bytes.dropFirst().allSatisfy({ $0 == 0 })) else { throw LedgerError.invalidData }
      } else if first >= 0x80 { throw LedgerError.invalidData }
    }
    var result = [UInt8](Data(repeating: 0, count: 32 - bytes.count) + bytes)
    if negative {
      var carry = true
      for index in result.indices.reversed() {
        result[index] = ~result[index]
        if carry { let (next, overflow) = result[index].addingReportingOverflow(1); result[index] = next; carry = overflow }
      }
    }
    return Data(result)
  }

  private static func hex(_ value: Any) -> Data? {
    guard let text = value as? String, text.hasPrefix("0x") else { return nil }
    return Data(hexString: String(text.dropFirst(2)))
  }
}
