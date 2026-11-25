import Foundation
import Observation
import WalletCore

struct PolymarketMarket: Decodable, Identifiable {
  let id: String
  let question: String
  let description: String?
  let groupItemTitle: String?
  let active: Bool?
  let closed: Bool?
  let outcomes: String?
  let outcomePrices: String?
  let lastTradePrice: Double?
  let bestAsk: Double?
  let bestBid: Double?
  let sportsMarketType: String?

  var outcomeNames: [String] { Self.array(outcomes) }
  var prices: [String] { Self.array(outcomePrices) }

  private static func array(_ value: String?) -> [String] {
    guard let value, let data = value.data(using: .utf8) else { return [] }
    return (try? JSONDecoder().decode([String].self, from: data)) ?? []
  }
}

struct PolymarketEvent: Decodable, Identifiable {
  let id: String
  let title: String
  let description: String?
  let icon: String?
  let image: String?
  let volume: Double?
  let closed: Bool?
  let ended: Bool?
  let markets: [PolymarketMarket]?
}

@MainActor @Observable final class PolymarketStore {
  private(set) var event: PolymarketEvent?
  private(set) var isLoading = false
  private(set) var error: String?
  private var requestID = UUID()
  private(set) var walletAddress: String?
  private(set) var collateralBalance: Decimal?
  private var walletRequestID = UUID()

  func loadWallet(owner: String) async {
    let requestID = UUID()
    walletRequestID = requestID
    walletAddress = nil
    collateralBalance = nil
    do {
      let address = try await Self.resolveWallet(owner: owner)
      guard walletRequestID == requestID else { return }
      walletAddress = address
      let rpc = EthereumRPC(endpoint: URL(string: "https://polygon-bor-rpc.publicnode.com")!)
      let argument = String(repeating: "0", count: 24) + String(address.dropFirst(2))
      async let usdc = rpc.ethCall(to: "0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174", data: "0x70a08231" + argument)
      async let pusd = rpc.ethCall(to: "0xC011a7E12a19f7B1f670d46F03B03f3342E82DFB", data: "0x70a08231" + argument)
      let (usdcHex, pusdHex) = try await (usdc, pusd)
      guard let u = Decimal(hexQuantity: usdcHex), let p = Decimal(hexQuantity: pusdHex) else { throw URLError(.cannotParseResponse) }
      guard walletRequestID == requestID else { return }
      collateralBalance = (u + p) / 1_000_000
    } catch {
      guard walletRequestID == requestID else { return }
      self.error = error.localizedDescription
    }
  }

  private static func resolveWallet(owner: String) async throws -> String {
    guard AddressValidation.looksLikeAddress(owner), let ownerData = Data(hexString: String(owner.dropFirst(2))), ownerData.count == 20 else { throw URLError(.badURL) }
    let safeFactory = Data(hexString: "aacfeea03eb1561c4e67d661e40682bd20e3541b")!
    let depositFactory = Data(hexString: "00000000000fb5c9adea0298d729a0cb3823cc07")!
    let paddedOwner = Data(repeating: 0, count: 12) + ownerData
    let safeSalt = Hash.keccak256(data: paddedOwner)
    let safe = create2(factory: safeFactory, salt: safeSalt, codeHash: Data(hexString: "2bce2127ff07fb632d16c8347c4ebf501f4841168bed00d9e6ef715ddb6fcecf")!)
    if try await deployed(safe) { return safe }
    let args = Data(repeating: 0, count: 12) + depositFactory + paddedOwner
    let salt = Hash.keccak256(data: args)
    let implementation = Data(hexString: "58ca52ebe0dadfdf531cde7062e76746de4db1eb")!
    let uupsCode = Data(hexString: "61007d3d8160233d3973")! + implementation + Data(hexString: "6009")!
      + Data(hexString: "5155f3363d3d373d3d363d7f360894a13ba1a3210667c828492db98dca3e2076")!
      + Data(hexString: "cc3735a920a3ca505d382bbc545af43d6000803e6038573d6000fd5b3d6000f3")! + args
    let uups = create2(factory: depositFactory, salt: salt, codeHash: Hash.keccak256(data: uupsCode))
    let rpc = EthereumRPC(endpoint: URL(string: "https://polygon-bor-rpc.publicnode.com")!)
    let beaconResult = try await rpc.ethCall(to: "0x" + depositFactory.hexString, data: "0x49493a4d")
    guard beaconResult.hasPrefix("0x"), let beaconData = Data(hexString: String(beaconResult.dropFirst(2))), beaconData.count >= 20 else { throw URLError(.cannotParseResponse) }
    let beacon = Data(beaconData.suffix(20))
    if beacon.allSatisfy({ $0 == 0 }) { return uups }
    if try await deployed(uups) { return uups }
    let code = Data(hexString: "6100923d8160233d3973")! + beacon
      + Data(hexString: "60195155f3363d3d373d3d363d602036600436635c60da")!
      + Data(hexString: "1b60e01b36527fa3f0ad74e5423aebfd80d3ef4346578335a9a72aeaee59ff6c")!
      + Data(hexString: "b3582b35133d50545afa5036515af43d6000803e604d573d6000fd5b3d6000f3")! + args
    return create2(factory: depositFactory, salt: salt, codeHash: Hash.keccak256(data: code))
  }

  private static func create2(factory: Data, salt: Data, codeHash: Data) -> String {
    let hash = Hash.keccak256(data: Data([0xff]) + factory + salt + codeHash)
    return "0x" + Data(hash.suffix(20)).hexString
  }

  private static func deployed(_ address: String) async throws -> Bool {
    let url = URL(string: "https://polygon-bor-rpc.publicnode.com")!
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "eth_getCode", "params": [address, "latest"]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let code = object["result"] as? String else { throw URLError(.badServerResponse) }
    return code != "0x"
  }

  func load(eventId: String) async {
    let requestID = UUID()
    self.requestID = requestID
    isLoading = true
    error = nil
    do {
      var components = URLComponents(string: "https://gamma-api.polymarket.com")!
      components.path = "/events/" + eventId
      guard let url = components.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url)
      request.timeoutInterval = 15
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
        throw URLError(.badServerResponse)
      }
      let event = try JSONDecoder().decode(PolymarketEvent.self, from: data)
      guard self.requestID == requestID else { return }
      self.event = event
      isLoading = false
    } catch {
      guard self.requestID == requestID else { return }
      self.event = nil
      self.error = error.localizedDescription
      isLoading = false
    }
  }
}
