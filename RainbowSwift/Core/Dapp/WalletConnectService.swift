import Foundation
import Combine
import Observation
import ReownWalletKit
import WalletCore

@MainActor @Observable
final class WalletConnectService {
  static let shared = WalletConnectService()
  struct Proposal: Identifiable {
    let value: WalletConnectSign.Session.Proposal
    var isScam = false
    var verifiedOrigin: String?
    var id: String { value.id }
  }
  struct PendingRequest: Identifiable {
    let value: WalletConnectSign.Request
    var id: String { "\(value.topic):\(value.id)" }
  }
  enum Notice: Identifiable {
    case connect, sign, signCanceled, transaction, transactionCanceled
    case error(String)
    var id: String { String(describing: self) }
  }
  enum ServiceError: LocalizedError {
    case missingProjectID, invalidAccount, invalidNamespaces(String)
    var errorDescription: String? {
      switch self {
      case .missingProjectID: return "WalletConnect project ID is missing."
      case .invalidAccount: return "The selected account is not available."
      case .invalidNamespaces(let message): return message
      }
    }
  }

  private(set) var proposals: [Proposal] = []
  private(set) var requests: [PendingRequest] = []
  private(set) var sessions: [WalletConnectSign.Session] = []
  let requestQueue = DappRequestQueue()
  private var processing = Set<String>()
  var errorMessage: String?
  private(set) var notice: Notice?
  private var queuedNotices: [Notice] = []
  private var noticeDismissalPending = false
  private var subscriptions = Set<AnyCancellable>()
  private var configured = false

  private func enqueueNotice(_ notice: Notice) {
    queuedNotices.append(notice)
    presentNextNotice()
  }

  func dismissNotice() {
    guard notice != nil else { return }
    notice = nil
    noticeDismissalPending = true
  }

  func presentNextNotice() {
    guard notice == nil, !noticeDismissalPending, !queuedNotices.isEmpty else { return }
    notice = queuedNotices.removeFirst()
  }

  func noticeDidDismiss() {
    noticeDismissalPending = false
    presentNextNotice()
  }

  func configure() throws {
    guard !configured else { return }
    guard !Env.walletConnectProjectID.isEmpty else { throw ServiceError.missingProjectID }
    Networking.configure(groupIdentifier: "group.me.rainbowswift.app", projectId: Env.walletConnectProjectID, socketFactory: WalletConnectSocketFactory())
    let redirect = try AppMetadata.Redirect(native: "rainbow://wc", universal: "https://rnbwapp.com/wc")
    WalletKit.configure(metadata: AppMetadata(name: "🌈 Rainbow", description: "Rainbow makes exploring Ethereum fun and accessible 🌈", url: "https://rainbow.me", icons: ["https://avatars2.githubusercontent.com/u/48327834?s=200&v=4"], redirect: redirect), crypto: WalletConnectCrypto())
    let client = WalletKit.instance
    configured = true
    sessions = client.getSessions()
    proposals = client.getPendingProposals().map {
      Proposal(value: $0.proposal, isScam: $0.context?.validation == .scam, verifiedOrigin: $0.context?.origin)
    }
    requests = client.getPendingRequests().map { PendingRequest(value: $0.request) }
    client.sessionProposalPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
      guard let self, !self.proposals.contains(where: { $0.id == event.proposal.id }) else { return }
      self.proposals.append(Proposal(value: event.proposal, isScam: event.context?.validation == .scam, verifiedOrigin: event.context?.origin))
    }.store(in: &subscriptions)
    client.sessionRequestPublisher.receive(on: DispatchQueue.main).sink { [weak self] event in
      guard let self else { return }
      let item = PendingRequest(value: event.request)
      if !self.requests.contains(where: { $0.id == item.id }) { self.requests.append(item) }
      self.processRequests()
    }.store(in: &subscriptions)
    client.sessionsPublisher.receive(on: DispatchQueue.main).sink { [weak self] in self?.sessions = $0 }.store(in: &subscriptions)
    client.sessionProposalExpirationPublisher.receive(on: DispatchQueue.main).sink { [weak self] proposal in
      self?.proposals.removeAll { $0.id == proposal.id }
    }.store(in: &subscriptions)
    client.requestExpirationPublisher.receive(on: DispatchQueue.main).sink { [weak self] id in
      self?.requests.removeAll { $0.value.id == id }
    }.store(in: &subscriptions)
    processRequests()
  }

  func pair(uri: String) async throws {
    try configure()
    try await WalletKit.instance.pair(uri: WalletConnectURI(uriString: uri))
  }

  func approve(_ proposal: Proposal, address: String) async throws {
    try configure()
    let chains = BackendNetworksStore.shared.networks.compactMap { WalletConnectUtils.Blockchain("eip155:\($0.id)") }
    let accounts = chains.compactMap { WalletConnectUtils.Account(blockchain: $0, address: address) }
    guard !accounts.isEmpty else { throw ServiceError.invalidAccount }
    let methods = ["eth_sign", "personal_sign", "eth_signTypedData", "eth_signTypedData_v1", "eth_signTypedData_v3", "eth_signTypedData_v4", "eth_sendTransaction", "wallet_switchEthereumChain"]
    let namespacesResult = Result { try AutoNamespaces.build(sessionProposal: proposal.value, chains: chains, methods: methods, events: ["chainChanged", "accountsChanged"], accounts: accounts) }
    if case .failure(let error) = namespacesResult {
      try await WalletKit.instance.rejectSession(proposalId: proposal.id, reason: .userRejected)
      throw ServiceError.invalidNamespaces(error.localizedDescription)
    }
    let namespaces = try namespacesResult.get()
    _ = try await WalletKit.instance.approve(proposalId: proposal.id, namespaces: namespaces)
    proposals.removeAll { $0.id == proposal.id }
    enqueueNotice(.connect)
  }
  func finishInvalidProposal(_ proposal: Proposal) {
    proposals.removeAll { $0.id == proposal.id }
  }


  func reject(_ proposal: Proposal) async throws {
    try configure()
    try await WalletKit.instance.rejectSession(proposalId: proposal.id, reason: .userRejected)
    proposals.removeAll { $0.id == proposal.id }
  }

  private func processRequests() {
    for pending in requests where !processing.contains(pending.id) {
      processing.insert(pending.id)
      Task {
        let response: RPCResult
        var notice: Notice?
        let method = pending.value.method
        let isSigning = ["personal_sign", "eth_signTypedData", "eth_signTypedData_v1", "eth_signTypedData_v3", "eth_signTypedData_v4"].contains(method)
        let isTransaction = method == "eth_sendTransaction"
        do {
          let request = pending.value
          guard let session = WalletKit.instance.getSessions().first(where: { $0.topic == request.topic }),
                let namespace = session.namespaces[request.chainId.namespace],
                let chainID = Int(request.chainId.reference),
                let origin = URL(string: session.peer.url), origin.host != nil else {
            throw JSONRPCError(code: 4100, message: "The requested account is not authorized.")
          }
          guard request.method != "eth_sign" else {
            notice = .error("eth_sign")
            throw JSONRPCError(code: 4200, message: "Unsupported method.")
          }
          guard isSigning || isTransaction || request.method == "wallet_switchEthereumChain" else {
            notice = .error("request_unsupported_methods")
            throw JSONRPCError(code: 4200, message: "Unsupported method.")
          }
          guard namespace.methods.contains(request.method) else {
            throw JSONRPCError(code: 4100, message: "The requested account is not authorized.")
          }
          let params: Any
          do {
            params = try JSONSerialization.jsonObject(with: request.params.getDataRepresentation(), options: .fragmentsAllowed)
          } catch {
            if isSigning { notice = .error("request_invalid") }
            throw JSONRPCError(code: -32602, message: "Invalid RPC params.")
          }
          let args = params as? [Any] ?? []
          let requestedAddress: String?
          if isSigning, args.count >= 2 {
            let first = args[0] as? String
            requestedAddress = first.map(AddressValidation.looksLikeAddress) == true ? first : args[1] as? String
          } else if isTransaction {
            requestedAddress = (args.first as? [String: Any])?["from"] as? String
          } else {
            requestedAddress = nil
          }
          if isSigning || isTransaction {
            guard let requestedAddress, AddressValidation.looksLikeAddress(requestedAddress) else {
              if isSigning { notice = .error("request_invalid") }
              throw JSONRPCError(code: -32602, message: "Invalid RPC params.")
            }
          }
          if isSigning {
            guard args.count >= 2 else {
              notice = .error("request_invalid")
              throw JSONRPCError(code: -32602, message: "Invalid RPC params.")
            }
            let firstIsAddress = (args[0] as? String).map(AddressValidation.looksLikeAddress) ?? false
            let message = args[firstIsAddress ? 1 : 0]
            if message is NSNull || (message as? String)?.isEmpty == true {
              notice = .error("request_invalid")
              throw JSONRPCError(code: -32602, message: "Invalid RPC params.")
            }
          }
          guard let account = namespace.accounts.first(where: { candidate in
            candidate.blockchain == request.chainId && (requestedAddress.map { $0.caseInsensitiveCompare(candidate.address) == .orderedSame } ?? true)
          }) else {
            throw JSONRPCError(code: 4100, message: "The requested account is not authorized.")
          }
          if isSigning {
            let selected = DappProvider.shared.account
            let stored = UserDefaults.standard.data(forKey: "wallets").flatMap { try? JSONDecoder().decode([Account].self, from: $0) } ?? []
            let wallet = selected?.address.caseInsensitiveCompare(account.address) == .orderedSame ? selected : stored.first { $0.address.caseInsensitiveCompare(account.address) == .orderedSame }
            if wallet == nil || wallet?.isReadOnly == true {
              notice = .error(wallet?.isReadOnly == true ? "read_only_wallet_on_signing_method" : "generic_error")
              throw JSONRPCError(code: 4100, message: "Wallet is read-only.")
            }
          }
          let result: Any
          if request.method == "wallet_switchEthereumChain" {
            guard let args = params as? [[String: String]], let chain = args.first?["chainId"],
                  let id = Int(chain.hasPrefix("0x") ? String(chain.dropFirst(2)) : chain, radix: chain.hasPrefix("0x") ? 16 : 10),
                  let target = WalletConnectUtils.Blockchain("eip155:\(id)"),
                  namespace.accounts.contains(where: { $0.blockchain == target && $0.address.caseInsensitiveCompare(account.address) == .orderedSame }),
                  TransferNetwork.broadcasting(chainId: id) != nil else {
              throw JSONRPCError(code: 4902, message: "Unrecognized chain ID.")
            }
            result = try await requestChainSwitch(topic: request.topic, origin: origin, address: account.address, chain: target, chainID: id, expiry: request.expiryTimestamp, dappName: session.peer.name, dappImageURL: session.peer.icons.first.flatMap(URL.init(string:)))
          } else {
            result = try await DappProvider.shared.handleWalletConnect(method: request.method, params: params, origin: origin, address: account.address, chainID: chainID, queue: requestQueue, dappName: session.peer.name, dappImageURL: session.peer.icons.first.flatMap(URL.init(string:))) {
              (request.expiryTimestamp.map { $0 > UInt64(Date().timeIntervalSince1970) } ?? true) &&
                (WalletKit.instance.getSessions().first(where: { $0.topic == request.topic })?.namespaces[request.chainId.namespace].map {
                  $0.methods.contains(request.method) && $0.accounts.contains(where: { $0.blockchain == request.chainId && $0.address.caseInsensitiveCompare(account.address) == .orderedSame })
                } ?? false)
            }
          }
          if result is NSNull { response = .response(AnyCodable(Optional<String>.none)) }
          else { response = .response(AnyCodable(any: result)) }
          if isSigning { notice = .sign }
          if isTransaction { notice = .transaction }
        } catch let error as JSONRPCError {
          response = .error(error)
        } catch let error as DappProvider.ProviderError {
          response = .error(JSONRPCError(code: error.code, message: error.message))
          if error.code == 4001 { notice = isSigning ? .signCanceled : isTransaction ? .transactionCanceled : nil }
          else if error.code == -32602 && isSigning { notice = .error("request_invalid") }
        } catch {
          response = .error(JSONRPCError(code: -32603, message: error.localizedDescription))
        }
        requests.removeAll { $0.id == pending.id }
        if let notice { enqueueNotice(notice) }
        do {
          try await respond(pending, result: response)
        }
        catch { errorMessage = error.localizedDescription }
        processing.remove(pending.id)
      }
    }
  }
  private func requestChainSwitch(topic: String, origin: URL, address: String, chain: WalletConnectUtils.Blockchain, chainID: Int, expiry: UInt64?, dappName: String?, dappImageURL: URL?) async throws -> Any {
    try await withCheckedThrowingContinuation { continuation in
      requestQueue.enqueue(DappRequest(origin: origin, kind: .switchNetwork(address: address), chainID: chainID, isBrowser: false, dappName: dappName, dappImageURL: dappImageURL, approve: { _ in
        do {
          guard expiry.map({ $0 > UInt64(Date().timeIntervalSince1970) }) ?? true,
                DappProvider.shared.account?.address.caseInsensitiveCompare(address) == .orderedSame,
                let namespace = WalletKit.instance.getSessions().first(where: { $0.topic == topic })?.namespaces[chain.namespace],
                namespace.methods.contains("wallet_switchEthereumChain"),
                namespace.accounts.contains(where: { $0.blockchain == chain && $0.address.caseInsensitiveCompare(address) == .orderedSame }) else {
            throw JSONRPCError(code: 4100, message: "The requested account is not authorized.")
          }
          if namespace.events.contains("chainChanged") {
            try await WalletKit.instance.emit(topic: topic, event: WalletConnectSign.Session.Event(name: "chainChanged", data: AnyCodable("0x" + String(chainID, radix: 16))), chainId: chain)
          }
          continuation.resume(returning: NSNull())
          return NSNull()
        } catch {
          continuation.resume(throwing: error)
          throw error
        }
      }, reject: { continuation.resume(throwing: JSONRPCError(code: 4001, message: "User rejected the request.")) }))
    }
  }


  func respond(_ request: PendingRequest, result: RPCResult) async throws {
    try configure()
    try await WalletKit.instance.respond(topic: request.value.topic, requestId: request.value.id, response: result)
    requests.removeAll { $0.id == request.id }
  }

  func disconnect(_ session: WalletConnectSign.Session) async throws {
    try configure()
    try await WalletKit.instance.disconnect(topic: session.topic)
  }

  func changeAccount(_ session: WalletConnectSign.Session, address: String) async throws {
    try configure()
    var namespaces = session.namespaces
    for (key, var namespace) in namespaces {
      let chains = namespace.chains ?? namespace.accounts.map(\.blockchain)
      for chain in chains where chain.namespace == "eip155" {
        guard let account = WalletConnectUtils.Account(blockchain: chain, address: address) else { throw ServiceError.invalidAccount }
        namespace.accounts.removeAll { $0 == account }
        namespace.accounts.insert(account, at: 0)
      }
      namespaces[key] = namespace
    }
    try await WalletKit.instance.update(topic: session.topic, namespaces: namespaces)
    for namespace in namespaces.values where namespace.events.contains("accountsChanged") {
      for chain in namespace.chains ?? namespace.accounts.map(\.blockchain) where chain.namespace == "eip155" {
        try await WalletKit.instance.emit(topic: session.topic, event: WalletConnectSign.Session.Event(name: "accountsChanged", data: AnyCodable([address])), chainId: chain)
      }
    }
    sessions = WalletKit.instance.getSessions()
  }
}

private struct WalletConnectCrypto: CryptoProvider {
  enum Error: Swift.Error { case invalidSignature }
  func keccak256(_ data: Data) -> Data { WalletCore.Hash.keccak256(data: data) }
  func recoverPubKey(signature: EthereumSignature, message: Data) throws -> Data {
    let prefix = Data("\u{19}Ethereum Signed Message:\n\(message.count)".utf8)
    let digest = WalletCore.Hash.keccak256(data: prefix + message)
    guard let key = WalletCore.PublicKey.recover(signature: Data(signature.r + signature.s + [signature.v]), message: digest) else { throw Error.invalidSignature }
    return Data(key.uncompressed.data.dropFirst())
  }
}

private struct WalletConnectSocketFactory: WebSocketFactory {
  func create(with url: URL) -> WebSocketConnecting { WalletConnectSocket(url: url) }
}

private final class WalletConnectSocket: NSObject, WebSocketConnecting, URLSessionWebSocketDelegate {
  var isConnected = false
  var onConnect: (() -> Void)?
  var onDisconnect: ((Error?) -> Void)?
  var onText: ((String) -> Void)?
  var request: URLRequest
  private var session: URLSession?
  private var socket: URLSessionWebSocketTask?
  init(url: URL) { request = URLRequest(url: url) }
  func connect() {
    let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    self.session = session
    let socket = session.webSocketTask(with: request)
    self.socket = socket
    socket.resume()
    receive(socket)
  }
  func disconnect() {
    socket?.cancel(with: .normalClosure, reason: nil)
    session?.invalidateAndCancel()
    socket = nil
    session = nil
  }
  func write(string: String, completion: (() -> Void)?) {
    socket?.send(.string(string)) { [weak self] error in
      if let error { self?.isConnected = false; self?.onDisconnect?(error) }
      completion?()
    }
  }
  private func receive(_ socket: URLSessionWebSocketTask) {
    socket.receive { [weak self, weak socket] result in
      guard let self, let socket else { return }
      switch result {
      case .success(let message):
        if case .string(let text) = message { self.onText?(text) }
        self.receive(socket)
      case .failure(let error):
        self.isConnected = false
        self.onDisconnect?(error)
      }
    }
  }
  func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
    isConnected = true
    onConnect?()
  }
  func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
    isConnected = false
    onDisconnect?(nil)
  }
}
