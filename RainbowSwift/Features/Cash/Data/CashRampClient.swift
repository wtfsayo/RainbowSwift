// Port of src/features/cash/services/rampClient.ts
import Foundation

// Port of src/features/cash/services/rampClient.ts:301-428.
struct CashRampClient {
  var baseURL = Env.platformBaseURL
  var session: URLSession = .shared

  struct Card: Decodable { let id: String; let brand: String; let lastFourDigits: String }
  struct Wallet: Decodable { let id: String; let address: String }
  struct LinkSession: Decodable { let linkUrl: String; let token: String }
  struct WalletSignature: Encodable { let hexSignature: String; let method = "WALLET_SIGNATURE_METHOD_ETH_PERSONAL_SIGN"; let timestamp: String }
  struct Asset: Encodable { let asset = "CRYPTO_ASSET_USDC"; let network: String }
  struct Order: Encodable {
    let id: String
    let cardId: String
    let depositAmount: String
    let expireTime: String
    let walletAddress: String
    let cryptoAsset: Asset
  }
  struct OrderStatus: Decodable {
    let status: String
    let failureReason: String?
    let transactionHash: String?
  }
  enum RampError: Error { case invalidURL, unauthorized, accessBlocked, http(Int), invalidResponse }
  private struct Empty: Codable {}
  private struct CardList: Decodable { let cards: [Card]? }
  private struct WalletList: Decodable { let wallets: [Wallet]? }
  private struct LinkedWallet: Decodable { struct Value: Decodable { let id: String }; let wallet: Value }
  private struct LinkedCard: Decodable { let card: Card }
  private struct OrderResponse: Decodable { let order: OrderStatus }
  private struct CompleteCard: Encodable { let brand: String; let providerCardId: String }
  private struct LinkWallet: Encodable { let address: String; let signature: WalletSignature }

  private func request<Response: Decodable, Body: Encodable>(_ path: String, method: String, body: Body, token: String) async throws -> Response {
    guard !token.isEmpty, let url = URL(string: baseURL + "/v1" + path) else { throw RampError.invalidURL }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    if method == "POST" {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let response = response as? HTTPURLResponse else { throw RampError.invalidResponse }
    switch response.statusCode {
    case 200..<300: break
    case 401: throw RampError.unauthorized
    case 403: throw RampError.accessBlocked
    default: throw RampError.http(response.statusCode)
    }
    if Response.self == Empty.self, data.isEmpty { return Empty() as! Response }
    return try JSONDecoder().decode(Response.self, from: data)
  }
  private func pathComponent(_ value: String) throws -> String {
    var allowed = CharacterSet.urlPathAllowed
    allowed.remove(charactersIn: "/?#%")
    guard let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) else { throw RampError.invalidURL }
    return encoded
  }
  func startCardLink(token: String) async throws -> LinkSession {
    try await request("/ramp/payment-methods/link-card-session", method: "POST", body: Empty(), token: token)
  }
  func finishCardLink(token: String, providerCardID: String, brand: String) async throws -> Card {
    let result: LinkedCard = try await request("/ramp/payment-methods/link-card-session/complete", method: "POST", body: CompleteCard(brand: brand, providerCardId: providerCardID), token: token)
    return result.card
  }
  @MainActor
  func cards(token: String) async throws -> [Card] {
    if CashTestMode.enabled { return CashAccountStore.shared.cards ?? [] }
    let result: CardList = try await request("/ramp/payment-methods/cards", method: "GET", body: Empty(), token: token)
    return result.cards ?? []
  }
  func deleteCard(token: String, cardID: String) async throws {
    if CashTestMode.enabled { return }
    let _: Empty = try await request("/ramp/payment-methods/\(pathComponent(cardID))", method: "DELETE", body: Empty(), token: token)
  }
  func wallets(token: String) async throws -> [Wallet] {
    let result: WalletList = try await request("/ramp/wallets", method: "GET", body: Empty(), token: token)
    return result.wallets ?? []
  }
  func linkWallet(token: String, address: String, signature: WalletSignature) async throws -> Wallet {
    let result: LinkedWallet = try await request("/ramp/wallets/link", method: "POST", body: LinkWallet(address: address, signature: signature), token: token)
    return Wallet(id: result.wallet.id, address: address)
  }
  func createOrder(token: String, order: Order) async throws {
    let _: Empty = try await request("/ramp/orders/buy", method: "POST", body: order, token: token)
  }
  func order(token: String, id: String) async throws -> OrderStatus {
    let result: OrderResponse = try await request("/ramp/orders/\(pathComponent(id))", method: "GET", body: Empty(), token: token)
    return result.order
  }
}
