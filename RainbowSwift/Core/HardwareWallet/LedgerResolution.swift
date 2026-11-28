import Foundation
import WalletCore

// hw-app-eth/lib/services/ledger/{index,loadConfig,erc20,nfts,contracts}.js.
struct LedgerResolution {
  var plugins = [Data]()
  var externalPlugins = [Data]()
  var nfts = [Data]()
  var tokens = [Data]()

  static func attempt(timeout: UInt64 = 10_000_000_000,
                      operation: @escaping () async throws -> LedgerResolution) async -> LedgerResolution? {
    let gate = ResolutionGate()
    return await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        guard gate.setContinuation(continuation) else { return }
        let operationTask = Task {
          do { gate.finish(try await operation()) }
          catch {
            if !Task.isCancelled {
              NSLog("[LedgerSigner] Transaction resolution failed, falling back to blind signing: %@", error.localizedDescription)
            }
            gate.finish(nil)
          }
        }
        // RN LedgerSigner.ts:25 bounds transaction resolution to ten seconds.
        let timeoutTask = Task {
          do { try await Task.sleep(nanoseconds: timeout) }
          catch { return }
          gate.finish(nil, timedOut: true)
        }
        gate.setTasks(operation: operationTask, timeout: timeoutTask)
      }
    } onCancel: {
      gate.finish(nil)
    }
  }

  private final class ResolutionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<LedgerResolution?, Never>?
    private var finished = false
    private var operationTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    func setContinuation(_ continuation: CheckedContinuation<LedgerResolution?, Never>) -> Bool {
      lock.lock()
      if finished {
        lock.unlock()
        continuation.resume(returning: nil)
        return false
      }
      self.continuation = continuation
      lock.unlock()
      return true
    }
    func setTasks(operation: Task<Void, Never>, timeout: Task<Void, Never>) {
      lock.lock()
      if finished {
        lock.unlock()
        operation.cancel()
        timeout.cancel()
        return
      }
      operationTask = operation
      timeoutTask = timeout
      lock.unlock()
    }
    func finish(_ result: LedgerResolution?, timedOut: Bool = false) {
      lock.lock()
      guard !finished else { lock.unlock(); return }
      finished = true
      let current = continuation
      continuation = nil
      let operation = operationTask
      let timeout = timeoutTask
      operationTask = nil
      timeoutTask = nil
      lock.unlock()
      if timedOut {
        NSLog("[LedgerSigner] Transaction resolution timed out, falling back to blind signing")
      }
      operation?.cancel()
      timeout?.cancel()
      current?.resume(returning: result)
    }
  }
  static func resolve(_ transaction: LedgerTransaction) async throws -> LedgerResolution {
    let address = transaction.contractAddress
    let call = transaction.callData
    guard address.count == 20, call.count >= 4 else { return LedgerResolution() }
    let contract = "0x" + address.hexString.lowercased()
    let selector = "0x" + call.prefix(4).hexString
    let chain = transaction.chainID & 0xffffffff
    let deadline = Date().addingTimeInterval(10)
    let tokenSelectors: Set<String> = ["0x095ea7b3", "0xa9059cbb"]
    let nftSelectors: Set<String> = ["0x095ea7b3", "0xa22cb465", "0x23b872dd", "0x42842e0e", "0xb88d4fde", "0xf242432a", "0x2eb2c2d6"]
    var resolution = LedgerResolution()
    if nftSelectors.contains(selector), let payload = try await jsonPayload("https://nft.api.live.ledger.com/v1/ethereum/\(chain)/contracts/\(contract)/plugin-selector/\(selector)", deadline: deadline) {
      resolution.plugins.append(payload)
    }
    if let raw = try await fetch("https://cdn.live.ledger.com/plugins/ethereum.json", deadline: deadline),
       let root = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
       let contractMethods = root[contract] as? [String: Any],
       let entry = contractMethods[selector] as? [String: Any] {
      if entry["plugin"] != nil, let payload = entry["serialized_data"] as? String,
         let pluginData = Data(hexString: payload), let signature = entry["signature"] as? String,
         let signatureData = Data(hexString: signature) {
        resolution.externalPlugins.append(pluginData + signatureData)
      }
      if let paths = entry["erc20OfInterest"] as? [String], let abi = contractMethods["abi"],
         let inputs = decodeInputs(call, selector: selector, abi: abi) {
        for path in paths {
          if let tokenAddress = addressAt(path: path, inputs: inputs),
             let token = try await tokenInfo(address: tokenAddress, chain: UInt32(chain), deadline: deadline) {
            resolution.tokens.append(token)
          }
        }
      }
    }
    if nftSelectors.contains(selector), let payload = try await jsonPayload("https://nft.api.live.ledger.com/v1/ethereum/\(chain)/contracts/\(contract)", deadline: deadline) {
      resolution.nfts.append(payload)
    }
    if tokenSelectors.contains(selector), let token = try await tokenInfo(address: address, chain: UInt32(chain), deadline: deadline) {
      resolution.tokens.append(token)
    }
    return resolution
  }

  private static func tokenInfo(address: Data, chain: UInt32, deadline: Date) async throws -> Data? {
    let remote = try await fetch("https://cdn.live.ledger.com/cryptoassets/evm/\(chain)/erc20-signatures.json", deadline: deadline)
    let bundled = Bundle.main.url(forResource: String(chain), withExtension: "json").flatMap { try? Data(contentsOf: $0) }
    for source in [remote, bundled] {
      guard let source, let text = String(data: source, encoding: .utf8),
            let blob = Data(base64Encoded: text, options: .ignoreUnknownCharacters) else { continue }
      if let token = findToken(blob, address: address, chain: chain) { return token }
      if source == remote { return nil }
    }
    return nil
  }

  private static func decodeInputs(_ call: Data, selector: String, abi: Any) -> [[String: Any]]? {
    let decodedABI: Any
    if let string = abi as? String, let bytes = string.data(using: .utf8),
       let parsed = try? JSONSerialization.jsonObject(with: bytes) { decodedABI = parsed }
    else { decodedABI = abi }
    guard let methods = decodedABI as? [[String: Any]] else { return nil }
    for method in methods {
      guard let name = method["name"] as? String, let inputs = method["inputs"] as? [[String: Any]] else { continue }
      func canonical(_ input: [String: Any]) -> String? {
        guard let type = input["type"] as? String else { return nil }
        guard type.hasPrefix("tuple") else { return type }
        guard let components = input["components"] as? [[String: Any]] else { return nil }
        let types = components.compactMap(canonical)
        guard types.count == components.count else { return nil }
        return "(" + types.joined(separator: ",") + ")" + String(type.dropFirst(5))
      }
      let types = inputs.compactMap(canonical)
      guard types.count == inputs.count else { continue }
      let signature = name + "(" + types.joined(separator: ",") + ")"
      let hash = Hash.keccak256(data: Data(signature.utf8)).prefix(4).hexString
      guard "0x" + hash == selector,
            let abiData = try? JSONSerialization.data(withJSONObject: [hash: method]),
            let abiText = String(data: abiData, encoding: .utf8),
            let decoded = EthereumAbi.decodeCall(data: call, abi: abiText),
            let decodedData = decoded.data(using: .utf8),
            let result = try? JSONSerialization.jsonObject(with: decodedData) as? [String: Any] else { continue }
      return result["inputs"] as? [[String: Any]]
    }
    return nil
  }

  private static func addressAt(path: String, inputs: [[String: Any]]) -> Data? {
    var current: Any = inputs
    for segment in path.split(separator: ".") {
      if let array = current as? [[String: Any]] {
        let entry: [String: Any]?
        if let index = Int(segment) {
          let actual = index == -1 ? array.count - 1 : index
          entry = array.indices.contains(actual) ? array[actual] : nil
        } else { entry = array.first { $0["name"] as? String == String(segment) } }
        guard let value = entry?["value"] else { return nil }
        current = value
      } else if let array = current as? [Any], let index = Int(segment) {
        let actual = index == -1 ? array.count - 1 : index
        guard array.indices.contains(actual) else { return nil }
        current = array[actual]
      } else if let dictionary = current as? [String: Any], let value = dictionary[String(segment)] {
        current = value
      } else { return nil }
    }
    guard let string = current as? String, string.hasPrefix("0x"),
          let data = Data(hexString: String(string.dropFirst(2))), data.count == 20 else { return nil }
    return data
  }

  private static func jsonPayload(_ url: String, deadline: Date) async throws -> Data? {
    guard let data = try await fetch(url, deadline: deadline),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = json["payload"] as? String else { return nil }
    return Data(hexString: payload)
  }

  private static func fetch(_ url: String, deadline: Date) async throws -> Data? {
    let remaining = deadline.timeIntervalSinceNow
    guard remaining > 0, let url = URL(string: url) else { throw URLError(.timedOut) }
    var request = URLRequest(url: url)
    request.timeoutInterval = remaining
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
      return data
    } catch {
      if Task.isCancelled || Date() >= deadline { throw error }
      return nil
    }
  }

  private static func findToken(_ data: Data, address: Data, chain: UInt32) -> Data? {
    let bytes = [UInt8](data)
    var offset = 0
    while offset + 4 <= bytes.count {
      let length = Int(bytes[offset]) << 24 | Int(bytes[offset + 1]) << 16 | Int(bytes[offset + 2]) << 8 | Int(bytes[offset + 3])
      offset += 4
      guard length > 0, length <= bytes.count - offset else { return nil }
      let ticker = Int(bytes[offset])
      let contractOffset = offset + 1 + ticker
      let chainOffset = contractOffset + 24
      guard chainOffset + 4 <= offset + length else { return nil }
      let itemChain = UInt32(bytes[chainOffset]) << 24 | UInt32(bytes[chainOffset + 1]) << 16 | UInt32(bytes[chainOffset + 2]) << 8 | UInt32(bytes[chainOffset + 3])
      if itemChain == chain && Data(bytes[contractOffset..<(contractOffset + 20)]) == address {
        return Data(bytes[offset..<(offset + length)])
      }
      offset += length
    }
    return nil
  }
}
