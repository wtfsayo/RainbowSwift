import Foundation
import CryptoKit
import WalletCore

struct UnstoppableResolver {
  private let polygon = EthereumRPC(endpoint: URL(string: "https://polygon-bor-rpc.publicnode.com")!)
  private let ethereum = EthereumRPC.mainnetReadOnly
  private let polygonReader = "0xA3f32c8cd786dc089Bd1fC175F2707223aeE5d00"
  private let ethereumReader = "0xc3C2BAB5e3e52DBF311b2aAcEf2e40344f19494E"

  func address(forName name: String) async throws -> String? {
    let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard normalized.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 }) else { return nil }
    let labels = normalized.split(separator: ".", omittingEmptySubsequences: false)
    guard labels.count > 1, labels.allSatisfy({ !$0.isEmpty }) else { return nil }
    let value: String?
    if labels.last == "zil" {
      value = try await zilliqaRecord(labels: labels)
    } else {
      var node = Data(repeating: 0, count: 32)
      for label in labels.reversed() {
        node = Hash.keccak256(data: node + Hash.keccak256(data: Data(label.utf8)))
      }
      let polygonResult = try await record(rpc: polygon, reader: polygonReader, node: node)
      if polygonResult.registered {
        value = polygonResult.value
      } else {
        value = try await record(rpc: ethereum, reader: ethereumReader, node: node).value
      }
    }
    guard let value, AddressValidation.looksLikeAddress(value) else { return nil }
    return AddressValidation.checksumAddress(value)
  }

  private func record(rpc: EthereumRPC, reader: String, node: Data) async throws -> (registered: Bool, value: String?) {
    let key = Data("crypto.ETH.address".utf8)
    let selector = Hash.keccak256(data: Data("getData(string[],uint256)".utf8)).prefix(4)
    let paddedKey = key + Data(repeating: 0, count: (32 - key.count % 32) % 32)
    let input = selector + word(64) + node + word(1) + word(32) + word(key.count) + paddedKey
    let result = try await rpc.ethCall(to: reader, data: "0x" + input.hexString)
    guard result.hasPrefix("0x"), let bytes = Data(hexString: String(result.dropFirst(2))), bytes.count >= 96,
          let arrayOffset = integer(bytes, at: 64), arrayOffset <= bytes.count - 32,
          let count = integer(bytes, at: arrayOffset) else { throw URLError(.badServerResponse) }
    let registered = bytes[32..<64].contains { $0 != 0 }
    let hasResolver = bytes[0..<32].contains { $0 != 0 }
    guard count == 1, arrayOffset <= bytes.count - 64,
          let relativeOffset = integer(bytes, at: arrayOffset + 32),
          relativeOffset <= bytes.count - arrayOffset - 32 else { return (registered, nil) }
    let stringOffset = arrayOffset + 32 + relativeOffset
    guard hasResolver, stringOffset <= bytes.count - 32,
          let length = integer(bytes, at: stringOffset), length <= bytes.count - stringOffset - 32,
          let value = String(data: bytes.subdata(in: (stringOffset + 32)..<(stringOffset + 32 + length)), encoding: .utf8),
          !value.isEmpty else { return (registered, nil) }
    return (registered, value)
  }

  private func zilliqaRecord(labels: [Substring]) async throws -> String? {
    var node = Data(repeating: 0, count: 32)
    for label in labels.reversed() {
      let labelHash = Data(SHA256.hash(data: Data(label.utf8)))
      node = Data(SHA256.hash(data: node + labelHash))
    }
    let registry = "9611c53be6d1b32058b2747bdececed7e1216793"
    let hash = "0x" + node.hexString
    let registryState = try await zilliqaState(address: registry, keys: [hash])
    guard let records = registryState["records"] as? [String: Any],
          let record = records[hash] as? [String: Any],
          let arguments = record["arguments"] as? [String], arguments.count >= 2,
          let resolver = Data(hexString: arguments[1].hasPrefix("0x") ? String(arguments[1].dropFirst(2)) : arguments[1]),
          resolver.count == 20, resolver.contains(where: { $0 != 0 }) else { return nil }
    let state = try await zilliqaState(address: resolver.hexString, keys: [])
    return (state["records"] as? [String: String])?["crypto.ETH.address"]
  }

  private func zilliqaState(address: String, keys: [String]) async throws -> [String: Any] {
    var request = URLRequest(url: URL(string: "https://api.zilliqa.com")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "GetSmartContractSubState", "params": [address, "records", keys]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let result = json["result"] as? [String: Any] else { throw URLError(.badServerResponse) }
    return result
  }

  private func word(_ number: Int) -> Data {
    var value = number
    var bytes = Data(repeating: 0, count: 32)
    for index in (0..<32).reversed() {
      bytes[index] = UInt8(value & 255)
      value >>= 8
    }
    return bytes
  }

  private func integer(_ bytes: Data, at offset: Int) -> Int? {
    guard offset >= 0, offset <= bytes.count - 32 else { return nil }
    var value = 0
    for byte in bytes[offset..<(offset + 32)] {
      let (shifted, overflow) = value.multipliedReportingOverflow(by: 256)
      let (next, addedOverflow) = shifted.addingReportingOverflow(Int(byte))
      guard !overflow, !addedOverflow else { return nil }
      value = next
    }
    return value
  }
}
