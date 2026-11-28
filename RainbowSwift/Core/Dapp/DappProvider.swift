import Foundation
import WebKit

extension Preference where Value == [String: Any] {
  static var dappOriginChains: Self { Self(key: "dappOriginChains", defaultValue: [:]) }
}

extension Preference where Value == [String: String] {
  static var browserPanelAddresses: Self { Self(key: "browserPanelAddresses", defaultValue: [:]) }
}

private enum DappBridgeProtocol {
  static let handlerName = "rainbowProvider"
}

protocol DappBridgeDelivery: AnyObject {
  var url: URL? { get }
  func deliver(_ script: String)
  func deliver(_ script: String, arguments: [String: Any])
}

extension WKWebView: DappBridgeDelivery {
  func deliver(_ script: String) {
    evaluateJavaScript(script, completionHandler: nil)
  }

  func deliver(_ script: String, arguments: [String: Any]) {
    callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page, completionHandler: nil)
  }
}

final class DappProvider: NSObject, WKScriptMessageHandlerWithReply {
  static let shared = DappProvider()
  let queue = DappRequestQueue()
  var account: Account? { AccountStorage.selectedAccount() }
  private var lastNotifiedAccount: Account?
  private let defaults = UserDefaults.standard
  private let connectionsKey = "dappOriginConnections"
  static let pageIconScript = """
    (() => {
      const icons = [...document.querySelectorAll("link[rel='apple-touch-icon'], link[rel='shortcut icon'], link[rel='icon']")];
      let best = null, bestSize = -1;
      for (const icon of icons) {
        const size = icon.type === 'image/svg+xml' ? 1000 : icon.sizes.length ? Math.max(...[...icon.sizes].map(s => parseInt(s, 10) || 0)) : icon.rel === 'apple-touch-icon' ? 180 : 0;
        if (size > bestSize) { best = icon.href; bestSize = size; }
        if (size >= 180) break;
      }
      return best;
    })()
    """
  private var chainByOrigin: [String: Int] = [:]

  func updateAccount(_ selected: Account?) {
    guard lastNotifiedAccount != selected else { return }
    lastNotifiedAccount = selected
    for case let view as DappBridgeDelivery in views.allObjects {
      guard let origin = view.url else { continue }
      let address = connectedAddress(for: origin)
      let accounts = address.map { [$0] } ?? []
      emit("accountsChanged", value: accounts, origin: origin)
    }
  }
  private var views = NSHashTable<AnyObject>.weakObjects()

  enum Route: Equatable {
    case connect, accounts, chainID, networkVersion, switchChain, personalSign, typedData, sendTransaction, read, unsupported
  }


  private static let methods: [String: (route: Route, walletConnect: Bool, rejected: Bool)] = {
    var methods: [String: (Route, Bool, Bool)] = [:]
    func add(_ names: [String], _ route: Route, walletConnect: Bool = false, rejected: Bool = false) {
      for name in names { methods[name] = (route, walletConnect, rejected) }
    }
    add(["eth_requestAccounts"], .connect)
    add(["eth_accounts"], .accounts)
    add(["eth_chainId"], .chainID)
    add(["net_version"], .networkVersion)
    add(["wallet_switchEthereumChain"], .switchChain, walletConnect: true)
    add(["personal_sign"], .personalSign, walletConnect: true)
    add(["eth_sign"], .personalSign, walletConnect: true, rejected: true)
    add(["eth_signTypedData", "eth_signTypedData_v1", "eth_signTypedData_v3", "eth_signTypedData_v4"], .typedData, walletConnect: true)
    add(["eth_sendTransaction"], .sendTransaction, walletConnect: true)
    add(["eth_call", "eth_getBalance", "eth_blockNumber", "eth_estimateGas", "eth_getTransactionReceipt",
         "eth_getTransactionByHash", "eth_getTransactionCount", "eth_getCode", "eth_getStorageAt",
         "eth_getBlockByNumber", "eth_getBlockByHash", "eth_gasPrice", "eth_maxPriorityFeePerGas",
         "eth_feeHistory", "eth_getLogs", "eth_getBlockTransactionCountByHash", "eth_getBlockTransactionCountByNumber"], .read)
    return methods
  }()
  static var walletConnectMethods: [String] {
    methods.compactMap { $0.value.walletConnect ? $0.key : nil }.sorted()
  }
  static func route(_ method: String) -> Route { methods[method]?.route ?? .unsupported }
  static func walletConnectRejects(_ method: String) -> Bool { methods[method]?.rejected == true }

  struct ProviderError: LocalizedError {
    let code: Int
    let message: String
    var errorDescription: String? { message }
  }

  private func error(_ code: Int, _ message: String) -> ProviderError { ProviderError(code: code, message: message) }

  private func originKey(_ url: URL) -> String? {
    guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), let host = url.host?.lowercased() else { return nil }
    let port = url.port.flatMap { (scheme == "https" && $0 == 443) || (scheme == "http" && $0 == 80) ? nil : $0 }
    return "\(scheme)://\(host)" + (port.map { ":\($0)" } ?? "")
  }

  func connectedAddress(for origin: URL) -> String? {
    guard let key = originKey(origin) else { return nil }
    return defaults.dictionary(forKey: connectionsKey)?[key] as? String
  }

  private func panelKey(for origin: URL?) -> String {
    guard let origin, var host = origin.host?.lowercased(), !host.isEmpty else { return "RAINBOW_HOME" }
    if host.hasPrefix("www.") { host.removeFirst(4) }
    if let port = origin.port,
       !((origin.scheme?.lowercased() == "http" && port == 80) || (origin.scheme?.lowercased() == "https" && port == 443)) {
      host += ":\(port)"
    }
    return host
  }

  func panelAddress(for origin: URL?) -> String? {
    Preference<[String: String]>.browserPanelAddresses.value(in: defaults)[panelKey(for: origin)]
  }

  func setPanelAddress(_ address: String?, for origin: URL?) {
    var addresses = Preference<[String: String]>.browserPanelAddresses.value(in: defaults)
    addresses[panelKey(for: origin)] = address
    Preference<[String: String]>.browserPanelAddresses.set(addresses, in: defaults)
  }

  func panelChainID(for origin: URL?) -> Int {
    guard let origin, let key = originKey(origin) else { return 1 }
    let sessionKey = chainKey(key, address: connectedAddress(for: origin))
    return chainByOrigin[sessionKey] ?? (Preference<[String: Any]>.dappOriginChains.value(in: defaults)[sessionKey] as? Int) ?? 1
  }

  func setPanelChainID(_ chainID: Int, origin: URL, pageURL: URL?, webView: DappBridgeDelivery) {
    guard let key = originKey(origin), pageURL.flatMap(originKey) == key else { return }
    saveChainID(chainID, key: chainKey(key, address: connectedAddress(for: origin)))
    webView.deliver("""
      if (window.location.origin === origin && window.ethereum) window.ethereum.emit('chainChanged', chainId);
      """, arguments: ["origin": key, "chainId": "0x" + String(chainID, radix: 16)])
  }

  private func chainKey(_ origin: String, address: String?) -> String {
    "\(origin)|\(address?.lowercased() ?? "")"
  }

  private func saveChainID(_ chainID: Int, key: String) {
    chainByOrigin[key] = chainID
    var chains = Preference<[String: Any]>.dappOriginChains.value(in: defaults) as? [String: Int] ?? [:]
    chains[key] = chainID
    Preference<[String: Any]>.dappOriginChains.set(chains, in: defaults)
  }


  // ControlPanel.tsx:214–225,238–265 sends panel events to the active tab,
  // not through the request messenger or to every tab at the origin.
  func setPanelConnection(_ address: String?, origin: URL, pageURL: URL?, webView: DappBridgeDelivery) -> Bool {
    guard let key = originKey(origin), pageURL.flatMap(originKey) == key,
          webView.url.map({ originKey($0) == key }) ?? true else { return false }
    let previous = connectedAddress(for: origin)
    let chainID = panelChainID(for: origin)
    persistConnection(address, key: key)
    if let address { saveChainID(chainID, key: chainKey(key, address: address)) }
    let arguments: [String: Any] = [
      "origin": key, "accounts": address.map { [$0] } ?? [],
      "wasConnected": previous != nil, "chainId": "0x" + String(chainID, radix: 16)
    ]
    webView.deliver("""
      if (window.location.origin !== origin || !window.ethereum) return;
      window.ethereum.emit('accountsChanged', accounts);
      if (!accounts.length) window.ethereum.emit('disconnect', []);
      else if (!wasConnected) window.ethereum.emit('connect', {address: accounts[0], chainId});
      """, arguments: arguments)
    return true
  }

  private func persistConnection(_ address: String?, key: String) {
    var connections = defaults.dictionary(forKey: connectionsKey) as? [String: String] ?? [:]
    connections[key] = address
    defaults.set(connections, forKey: connectionsKey)
  }

  private func connect(_ origin: URL, address: String) {
    guard let key = originKey(origin) else { return }
    persistConnection(address, key: key)
    emit("accountsChanged", value: [address], origin: origin)
  }

  func install(on configuration: WKWebViewConfiguration) {
    guard let url = Bundle.main.url(forResource: "provider", withExtension: "js"),
          let script = try? String(contentsOf: url, encoding: .utf8),
          let bridgeURL = Bundle.main.url(forResource: "bridge", withExtension: "js"),
          let bridge = try? String(contentsOf: bridgeURL, encoding: .utf8) else { preconditionFailure("Missing bundled dapp provider script") }
    let configuredBridge = bridge.replacingOccurrences(of: "__RAINBOW_PROVIDER_HANDLER__", with: DappBridgeProtocol.handlerName)
    configuration.userContentController.addUserScript(WKUserScript(source: configuredBridge + "\n" + script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    configuration.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: DappBridgeProtocol.handlerName)
  }

  func register(_ view: DappBridgeDelivery) { views.add(view) }

  private func emit(_ event: String, value: Any, origin: URL) {
    guard let host = origin.host else { return }
    let sourceHost = (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host) + (origin.port.map { ":\($0)" } ?? "")
    let payload: Any
    if event == "accountsChanged", let accounts = value as? [String] {
      if accounts.isEmpty {
        for case let view as DappBridgeDelivery in views.allObjects where view.url.flatMap(originKey) == originKey(origin) {
          view.deliver("window.rainbow && window.rainbow.emit('accountsChanged', [])")
        }
        return
      }
      payload = accounts[0]
    } else if event == "chainChanged" { payload = value }
    else { payload = value }
    guard let data = try? JSONSerialization.data(withJSONObject: ["topic": "> \(event):\(sourceHost)", "payload": payload]),
          let json = String(data: data, encoding: .utf8) else { return }
    for case let view as DappBridgeDelivery in views.allObjects where view.url.flatMap(originKey) == originKey(origin) {
      view.deliver("window.postMessage(\(json), '*')")
    }
  }

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                             replyHandler: @escaping (Any?, String?) -> Void) {
    guard message.frameInfo.isMainFrame, let url = message.frameInfo.request.url, originKey(url) != nil,
          let body = message.body as? [String: Any], let method = body["method"] as? String else {
      replyHandler(["error": ["code": -32600, "message": "Invalid request"]], nil); return
    }
    let params = body["params"] ?? []
    Task {
      do {
        let metadata = try? await message.webView?.evaluateJavaScript("({ title: document.title, icon: \(Self.pageIconScript) })") as? [String: Any]
        guard message.webView?.url.flatMap(originKey) == originKey(url) else { throw error(4100, "The requesting page has changed.") }
        let result = try await handle(method: method, params: params, origin: url, dappName: metadata?["title"] as? String, dappImageURL: (metadata?["icon"] as? String).flatMap(URL.init(string:)))
        replyHandler(["result": result], nil)
      } catch {
        let failure = error as? ProviderError
        replyHandler(["error": ["code": failure?.code ?? -32603, "message": failure?.message ?? error.localizedDescription]], nil)
      }
    }
  }

  private func walletAccount(_ address: String) -> Account? {
    if let account, account.address.caseInsensitiveCompare(address) == .orderedSame { return account }
    return AccountStorage.accounts().first { $0.address.caseInsensitiveCompare(address) == .orderedSame }
  }

  private func requireAccount(_ origin: URL, requested: String? = nil, sessionAddress: String? = nil) throws -> String {
    guard let connected = sessionAddress ?? connectedAddress(for: origin),
          let account = walletAccount(connected), !account.isReadOnly,
          requested == nil || requested?.caseInsensitiveCompare(connected) == .orderedSame else {
      throw error(4100, "The requested account is not authorized.")
    }
    return connected
  }

  func requestApproval(origin: URL, kind: DappRequest.Kind, queue: DappRequestQueue? = nil, chainID: Int = 1, dappName: String? = nil, dappImageURL: URL? = nil, action: @escaping (DappRequest.Approval) async throws -> Any) async throws -> Any {
    try await withCheckedThrowingContinuation { continuation in
      (queue ?? self.queue).enqueue(DappRequest(origin: origin, kind: kind, chainID: chainID, isBrowser: queue == nil, dappName: dappName, dappImageURL: dappImageURL, approve: { fee in
        let result = try await action(fee)
        continuation.resume(returning: result)
        return result
      }, reject: { failure in continuation.resume(throwing: failure ?? self.error(4001, "User rejected the request.")) }))
    }
  }

  func handle(method: String, params: Any, origin: URL, dappName: String? = nil, dappImageURL: URL? = nil) async throws -> Any {
    let chainID = panelChainID(for: origin)
    guard let network = TransferNetwork.broadcasting(chainId: chainID) else { throw error(4902, "Unrecognized chain ID.") }
    return try await handleRequest(method: method, params: params, origin: origin, sessionAddress: nil, requestQueue: nil, network: network, dappName: dappName, dappImageURL: dappImageURL, authorize: { true })
  }

  func handleWalletConnect(method: String, params: Any, origin: URL, address: String, chainID: Int, queue: DappRequestQueue, dappName: String?, dappImageURL: URL?, authorize: @escaping () -> Bool) async throws -> Any {
    guard let network = TransferNetwork.broadcasting(chainId: chainID) else { throw error(4902, "Unrecognized chain ID.") }
    return try await handleRequest(method: method, params: params, origin: origin, sessionAddress: address, requestQueue: queue, network: network, dappName: dappName, dappImageURL: dappImageURL, authorize: authorize)
  }

  private func handleRequest(method: String, params: Any, origin: URL, sessionAddress: String?, requestQueue: DappRequestQueue?, network: TransferNetwork, dappName: String?, dappImageURL: URL?, authorize: @escaping () -> Bool) async throws -> Any {
    let args = params as? [Any] ?? []
    switch Self.route(method) {
    case .connect:
      guard account != nil else { throw error(4100, "No account available.") }
      let proposed = (args.first as? [String: Any])?["chainId"]
      let proposedChain: Int?
      if let value = proposed as? String {
        proposedChain = Int(value.hasPrefix("0x") ? String(value.dropFirst(2)) : value, radix: value.hasPrefix("0x") ? 16 : 10)
      } else {
        proposedChain = (proposed as? NSNumber)?.intValue
      }
      return try await requestApproval(origin: origin, kind: .connect(proposedAddress: connectedAddress(for: origin)), chainID: proposedChain ?? network.chainID, dappName: dappName, dappImageURL: dappImageURL) { approval in
        guard case let .connection(selected, chainID) = approval,
              let key = self.originKey(origin) else { throw self.error(4100, "No account available.") }
        self.saveChainID(chainID, key: self.chainKey(key, address: selected.address))
        self.connect(origin, address: selected.address)
        return [selected.address]
      }
    case .accounts:
      guard let connected = connectedAddress(for: origin), walletAccount(connected) != nil else { return [String]() }
      return [connected]
    case .chainID: return "0x" + String(network.chainID, radix: 16)
    case .networkVersion: return String(network.chainID)
    case .switchChain:
      guard let chain = (args.first as? [String: Any])?["chainId"] as? String,
            let id = Int(chain.hasPrefix("0x") ? String(chain.dropFirst(2)) : chain, radix: chain.hasPrefix("0x") ? 16 : 10) else { throw error(-32602, "Invalid chain ID.") }
      guard TransferNetwork.broadcasting(chainId: id) != nil else { throw error(4902, "Unrecognized chain ID.") }
      guard id != network.chainID else { return NSNull() }
      let address = try requireAccount(origin, sessionAddress: sessionAddress)
      return try await requestApproval(origin: origin, kind: .switchNetwork(address: address), queue: requestQueue, chainID: id, dappName: dappName, dappImageURL: dappImageURL) { _ in
        _ = try self.requireAccount(origin, requested: address, sessionAddress: sessionAddress)
        guard authorize(), let key = self.originKey(origin) else { throw self.error(4100, "The requested account is not authorized.") }
        self.saveChainID(id, key: self.chainKey(key, address: sessionAddress ?? self.connectedAddress(for: origin)))
        self.emit("chainChanged", value: "0x" + String(id, radix: 16), origin: origin)
        return NSNull()
      }
    case .personalSign:
      guard args.count >= 2, let first = args[0] as? String, let second = args[1] as? String else { throw error(-32602, "Invalid signing parameters.") }
      let firstIsAddress = AddressValidation.looksLikeAddress(first)
      let address = firstIsAddress ? first : second
      let message = firstIsAddress ? second : first
      let authorized = try requireAccount(origin, requested: address, sessionAddress: sessionAddress)
      let bytes: Data
      if message.hasPrefix("0x") {
        guard let decoded = Data(hexString: String(message.dropFirst(2))) else { throw error(-32602, "Invalid message.") }
        bytes = decoded
      } else { bytes = Data(message.utf8) }
      return try await requestApproval(origin: origin, kind: .personalSign(message: bytes, address: authorized), queue: requestQueue, chainID: network.chainID, dappName: dappName, dappImageURL: dappImageURL) { _ in
        guard authorize() else { throw self.error(4100, "The requested account is not authorized.") }
        _ = try self.requireAccount(origin, requested: authorized, sessionAddress: sessionAddress)
        guard let account = self.walletAccount(authorized) else { throw self.error(4100, "The requested account is not authorized.") }
        return try await WalletService.shared.accountWallet(for: account).signPersonalMessage(bytes)
      }
    case .typedData:
      guard args.count >= 2 else { throw error(-32602, "Invalid typed data parameters.") }
      let firstIsAddress = (args[0] as? String).map(AddressValidation.looksLikeAddress) ?? false
      guard let address = args[firstIsAddress ? 0 : 1] as? String else { throw error(-32602, "Invalid typed data parameters.") }
      let payload = args[firstIsAddress ? 1 : 0]
      let authorized = try requireAccount(origin, requested: address, sessionAddress: sessionAddress)
      let json: String
      if let string = payload as? String { json = string }
      else if JSONSerialization.isValidJSONObject(payload), let text = String(data: try JSONSerialization.data(withJSONObject: payload), encoding: .utf8) { json = text }
      else { throw error(-32602, "Invalid typed data.") }
      return try await requestApproval(origin: origin, kind: .signTypedData(json: json, address: authorized, method: method), queue: requestQueue, chainID: network.chainID, dappName: dappName, dappImageURL: dappImageURL) { _ in
        guard authorize() else { throw self.error(4100, "The requested account is not authorized.") }
        _ = try self.requireAccount(origin, requested: authorized, sessionAddress: sessionAddress)
        guard let account = self.walletAccount(authorized) else { throw self.error(4100, "The requested account is not authorized.") }
        return try await WalletService.shared.accountWallet(for: account).signTypedData(json)
      }
    case .sendTransaction:
      guard let tx = args.first as? [String: Any], let from = tx["from"] as? String else { throw error(-32602, "Invalid transaction.") }
      _ = try requireAccount(origin, requested: from, sessionAddress: sessionAddress)
      let transaction = DappTransaction(from: from, to: tx["to"] as? String, value: tx["value"] as? String, data: tx["data"] as? String, gas: tx["gas"] as? String)
      return try await requestApproval(origin: origin, kind: .sendTransaction(transaction), queue: requestQueue, chainID: network.chainID, dappName: dappName, dappImageURL: dappImageURL) { approval in
        guard authorize() else { throw self.error(4100, "The requested account is not authorized.") }
        _ = try self.requireAccount(origin, requested: from, sessionAddress: sessionAddress)
        guard case let .transaction(fee) = approval else { throw self.error(-32602, "Invalid transaction approval.") }
        return try await self.send(transaction, origin: origin, selectedFee: fee, sessionAddress: sessionAddress, network: network, authorize: authorize)
      }
    case .read: return try await rpc(method: method, params: params, network: network)
    case .unsupported: throw error(4200, "Unsupported method.")
    }
  }

  private func rpc(method: String, params: Any, network: TransferNetwork = .mainnet) async throws -> Any {
    var request = URLRequest(url: network.rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, _) = try await URLSession.shared.data(for: request)
    guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw RPCError.badResponse }
    if let rpcError = response["error"] as? [String: Any] { throw error(rpcError["code"] as? Int ?? -32603, rpcError["message"] as? String ?? "RPC error") }
    guard let result = response["result"] else { throw RPCError.badResponse }
    return result
  }

  private func send(_ transaction: DappTransaction, origin: URL, selectedFee: TransferSigner.Fee?, sessionAddress: String?, network: TransferNetwork, authorize: () -> Bool) async throws -> String {
    guard try await network.rpc.chainID() == network.chainID else { throw error(4901, "RPC chain mismatch.") }
    let to = transaction.to ?? ""
    guard to.isEmpty || AddressValidation.isValidAddress(to) else { throw error(-32602, "Invalid destination.") }
    let value: Decimal
    if let quantity = transaction.value {
      guard quantity.hasPrefix("0x"), quantity.dropFirst(2).drop(while: { $0 == "0" }).count <= 31,
            let parsed = Decimal(hexQuantity: quantity), parsed >= 0 else { throw error(-32602, "Invalid value.") }
      value = parsed
    } else { value = 0 }
    let data: Data
    if let hex = transaction.data {
      guard hex.hasPrefix("0x"), let parsed = Data(hexString: String(hex.dropFirst(2))) else { throw error(-32602, "Invalid calldata.") }
      data = parsed
    } else { data = Data() }
    guard !to.isEmpty || !data.isEmpty else { throw error(-32602, "Contract creation requires deployment data.") }
    var estimateTransaction: [String: String] = ["from": transaction.from, "data": "0x" + data.hexString]
    if !to.isEmpty { estimateTransaction["to"] = to }
    if let value = transaction.value { estimateTransaction["value"] = value }
    async let estimate = rpc(method: "eth_estimateGas", params: [estimateTransaction], network: network)
    async let nonce = network.rpc.nonce(address: transaction.from)
    async let fees = network.rpc.transferFeeHistory()
    let (gasResult, transactionNonce, feeHistory) = try await (estimate, nonce, fees)
    guard let gasHex = gasResult as? String, let estimatedGas = Decimal(hexQuantity: gasHex) else { throw RPCError.badResponse }
    guard authorize() else { throw error(4100, "The requested account is not authorized.") }
    _ = try requireAccount(origin, requested: transaction.from, sessionAddress: sessionAddress)
    let gas: Decimal
    if let supplied = transaction.gas {
      guard let parsed = Decimal(hexQuantity: supplied), parsed >= estimatedGas else { throw error(-32602, "Invalid gas limit.") }
      gas = parsed
    } else { gas = estimatedGas }
    guard gas > 0, gas <= Decimal(Int.max) else { throw error(-32602, "Invalid gas limit.") }
    let priority = feeHistory.priorities[1]
    let fee = selectedFee ?? TransferSigner.Fee.eip1559(maxFee: AmountFormatting.plainString(feeHistory.baseFee * 2 + priority), priorityFee: AmountFormatting.plainString(priority))
    let input = try TransferSigner.contractCallInput(to: to, valueWei: AmountFormatting.plainString(value), data: data, fee: fee, gasLimit: NSDecimalNumber(decimal: gas).intValue, nonce: transactionNonce, chainId: network.chainID)
    guard let account = walletAccount(transaction.from) else { throw error(4100, "The requested account is not authorized.") }
    let signed = try await WalletService.shared.accountWallet(for: account).sign(input)
    guard authorize() else { throw error(4100, "The requested account is not authorized.") }
    guard try await network.rpc.chainID() == network.chainID else { throw error(4901, "RPC chain mismatch.") }
    return try await network.rpc.sendRawTransaction(signedHex: signed)
  }
}
