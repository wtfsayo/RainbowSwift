// Port of src/features/ens/data/ens.ts
import Foundation
import WalletCore

enum ENSCallTransport {
  enum ResolutionError: Error { case resolverNotFound }
  private static let universalResolver = "0xeeeeeeee14d718c2b47d9923deab1335e144eeee"
  private static let offchain = Data(hexString: "556f1830")!

  static func records(name: String, calls: [Data]) async throws -> [Data] {
    try await withThrowingTaskGroup(of: [Data].self) { group in
      group.addTask { try await resolveRecords(name: name, calls: calls) }
      group.addTask {
        try await Task.sleep(nanoseconds: 15_000_000_000)
        throw URLError(.timedOut)
      }
      defer { group.cancelAll() }
      guard let result = try await group.next() else { throw ENSRegistrationError.invalidResponse }
      return result
    }
  }

  static func resolve(name: String, data: Data) async throws -> Data {
    try await withThrowingTaskGroup(of: Data.self) { group in
      group.addTask {
        var dns = Data()
        for label in name.split(separator: ".", omittingEmptySubsequences: false) {
          let bytes = Data(label.utf8)
          guard !bytes.isEmpty, bytes.count <= 63 else { throw ENSRegistrationError.invalidName }
          dns.append(UInt8(bytes.count)); dns += bytes
        }
        dns.append(0)
        let dnsArg = dynamic(dns), dataArg = dynamic(data)
        let gateways = array([Data("x-batch-gateway:true".utf8)])
        let request = selector("resolveWithGateways(bytes,bytes,string[])") + word(96) + word(96 + dnsArg.count)
          + word(96 + dnsArg.count + dataArg.count) + dnsArg + dataArg + gateways
        let response = try await call(to: universalResolver, data: request, deadline: Date().addingTimeInterval(15))
        return try bytes(at: integer(response, at: 0), in: response)
      }
      group.addTask {
        try await Task.sleep(nanoseconds: 15_000_000_000)
        throw URLError(.timedOut)
      }
      defer { group.cancelAll() }
      guard let result = try await group.next() else { throw ENSRegistrationError.invalidResponse }
      return result
    }
  }

  private static func resolveRecords(name: String, calls: [Data]) async throws -> [Data] {
    var dns = Data()
    for label in name.split(separator: ".", omittingEmptySubsequences: false) {
      let bytes = Data(label.utf8)
      guard !bytes.isEmpty, bytes.count <= 63 else { throw ENSRegistrationError.invalidName }
      dns.append(UInt8(bytes.count)); dns += bytes
    }
    dns.append(0)
    let batch = selector("multicall(bytes[])") + word(32) + array(calls)
    let gateway = Data("x-batch-gateway:true".utf8)
    let dnsArg = dynamic(dns), batchArg = dynamic(batch), gateways = array([gateway])
    let request = selector("resolveWithGateways(bytes,bytes,string[])") + word(96) + word(96 + dnsArg.count)
      + word(96 + dnsArg.count + batchArg.count) + dnsArg + batchArg + gateways
    let response = try await call(to: universalResolver, data: request, deadline: Date().addingTimeInterval(15))
    let result = try bytes(at: try integer(response, at: 0), in: response)
    let start = try integer(result, at: 0)
    let values = try decodeArray(result, start: start)
    guard values.count == calls.count else { throw ENSRegistrationError.invalidResponse }
    return values
  }

  private static func call(to: String, data: Data, deadline: Date) async throws -> Data {
    var input = data
    for count in 0...8 {
      var request = URLRequest(url: EthereumRPC.mainnetReadOnly.endpoint)
      request.timeoutInterval = try remaining(deadline)
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_call", "params": [["to": to, "data": "0x" + input.hexString], "latest"]])
      let (body, http) = try await URLSession.shared.data(for: request)
      guard let http = http as? HTTPURLResponse, (200..<300).contains(http.statusCode),
            let object = try JSONSerialization.jsonObject(with: body) as? [String: Any] else { throw ENSRegistrationError.invalidResponse }
      if let value = object["result"] as? String, value.hasPrefix("0x"), let result = Data(hexString: String(value.dropFirst(2))) { return result }
      guard let error = object["error"] as? [String: Any] else { throw ENSRegistrationError.invalidResponse }
      let payload = error["data"] as? String ?? (error["data"] as? [String: Any])?["data"] as? String
      guard let payload, payload.hasPrefix("0x"), let revert = Data(hexString: String(payload.dropFirst(2))) else { throw ENSRegistrationError.invalidResponse }
      if revert.prefix(4) == selector("ResolverNotFound(bytes)") { throw ResolutionError.resolverNotFound }
      guard revert.prefix(4) == offchain, count < 8 else { throw ENSRegistrationError.invalidResponse }
      let args = Data(revert.dropFirst(4))
      guard args.count >= 160, args.prefix(12).allSatisfy({ $0 == 0 }) else { throw ENSRegistrationError.invalidResponse }
      let sender = "0x" + args[12..<32].hexString
      guard sender.lowercased() == to.lowercased() else { throw ENSRegistrationError.invalidResponse }
      let urls = try decodeArray(args, start: integer(args, at: 32)).map { bytes -> String in
        guard let value = String(data: bytes, encoding: .utf8) else { throw ENSRegistrationError.invalidResponse }
        return value
      }
      let callData = try bytes(at: integer(args, at: 64), in: args)
      let callback = Data(args[96..<100])
      let extra = try bytes(at: integer(args, at: 128), in: args)
      let result = try await tunnel(urls: urls, sender: sender, data: callData, deadline: deadline)
      let first = dynamic(result), second = dynamic(extra)
      input = callback + word(64) + word(64 + first.count) + first + second
    }
    throw ENSRegistrationError.invalidResponse
  }

  private static func tunnel(urls: [String], sender: String, data: Data, deadline: Date) async throws -> Data {
    let gatewayURL = ["https://ccip-v3.ens.xyz"]
    if urls.contains("x-batch-gateway:true") {
      return try await gateway(urls: gatewayURL, sender: sender, data: data, deadline: deadline)
    }
    guard let senderBytes = Data(hexString: String(sender.dropFirst(2))), senderBytes.count == 20 else { throw ENSRegistrationError.invalidResponse }
    let encodedURLs = array(urls.map { Data($0.utf8) })
    let tuple = Data(repeating: 0, count: 12) + senderBytes + word(96) + word(96 + encodedURLs.count) + encodedURLs + dynamic(data)
    let query = selector("query((address,string[],bytes)[])") + word(32) + word(1) + word(32) + tuple
    let response = try await gateway(urls: gatewayURL, sender: sender, data: query, deadline: deadline)
    let failures = try integer(response, at: 0)
    guard try integer(response, at: failures) == 1, try integer(response, at: failures + 32) == 0 else { throw ENSRegistrationError.invalidResponse }
    let responses = try decodeArray(response, start: integer(response, at: 32))
    guard responses.count == 1 else { throw ENSRegistrationError.invalidResponse }
    return responses[0]
  }
  private static func gateway(urls: [String], sender: String, data: Data, deadline: Date) async throws -> Data {
    var last: Error = ENSRegistrationError.invalidResponse

    for template in urls {
      do {
        let hex = "0x" + data.hexString
        let expanded = template.replacingOccurrences(of: "{sender}", with: sender).replacingOccurrences(of: "{data}", with: hex)
        guard let url = URL(string: expanded), url.scheme == "https" || url.scheme == "http" else { throw ENSRegistrationError.invalidResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = try remaining(deadline)
        if !template.contains("{data}") {
          request.httpMethod = "POST"
          request.setValue("application/json", forHTTPHeaderField: "Content-Type")
          request.httpBody = try JSONSerialization.data(withJSONObject: ["sender": sender, "data": hex])
        }
        let (body, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw ENSRegistrationError.invalidResponse }
        let value: String?
        if response.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("application/json") == true {
          value = (try JSONSerialization.jsonObject(with: body) as? [String: Any])?["data"] as? String
        } else {
          value = String(data: body, encoding: .utf8)
        }
        guard let value, value.hasPrefix("0x"), let decoded = Data(hexString: String(value.dropFirst(2))) else { throw ENSRegistrationError.invalidResponse }
        return decoded
      } catch { last = error }
    }
    throw last
  }

  private static func remaining(_ deadline: Date) throws -> TimeInterval {
    let value = deadline.timeIntervalSinceNow
    guard value > 0 else { throw URLError(.timedOut) }
    return value
  }

  private static func selector(_ signature: String) -> Data { Data(Hash.keccak256(data: Data(signature.utf8)).prefix(4)) }
  private static func word(_ value: Int) -> Data { ENSRegistration.uint(value) }
  private static func dynamic(_ data: Data) -> Data { word(data.count) + data + Data(repeating: 0, count: (32 - data.count % 32) % 32) }
  private static func array(_ values: [Data]) -> Data {
    var head = Data(), tail = Data()
    for value in values { head += word(values.count * 32 + tail.count); tail += dynamic(value) }
    return word(values.count) + head + tail
  }
  private static func integer(_ data: Data, at offset: Int) throws -> Int {
    guard offset >= 0, offset <= data.count - 32 else { throw ENSRegistrationError.invalidResponse }
    var value = 0
    for byte in data[offset..<(offset + 32)] {
      let (multiplied, overflow) = value.multipliedReportingOverflow(by: 256)
      let (next, added) = multiplied.addingReportingOverflow(Int(byte))
      guard !overflow && !added else { throw ENSRegistrationError.invalidResponse }
      value = next
    }
    return value
  }
  private static func bytes(at offset: Int, in data: Data) throws -> Data {
    let length = try integer(data, at: offset)
    guard offset <= data.count - 32, length <= data.count - offset - 32 else { throw ENSRegistrationError.invalidResponse }
    return Data(data[(offset + 32)..<(offset + 32 + length)])
  }
  private static func decodeArray(_ data: Data, start: Int) throws -> [Data] {
    let count = try integer(data, at: start)
    guard start <= data.count - 32, count <= (data.count - start - 32) / 32 else { throw ENSRegistrationError.invalidResponse }
    let base = start + 32
    return try (0..<count).map { index in
      let offset = try integer(data, at: base + index * 32)
      guard offset <= data.count - base else { throw ENSRegistrationError.invalidResponse }
      return try bytes(at: base + offset, in: data)
    }
  }
}
