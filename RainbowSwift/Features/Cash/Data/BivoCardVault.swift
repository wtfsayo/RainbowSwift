// Port of src/features/cash/services/cardLinkService.ts
import Foundation
import UIKit

// Port of @bivoglobal/payment-react-native BivoSecureStore.submit and validateField,
// used by src/features/cash/services/cardLinkService.ts:35-61.
struct BivoCardVault {
  enum Environment { case live, sandbox }
  enum VaultError: Error { case invalidConfiguration, invalidCard, invalidExpiry, invalidCVC, invalidZIP, rejected, invalidResponse }
  struct Card {
    var number: String
    var expiry: String
    var cvc: String
    var zip: String
  }
  private struct Address: Encodable {
    let postal_code: String?
    enum CodingKeys: String, CodingKey { case country_code, address_line1, address_line2, city, state, postal_code }
    func encode(to encoder: Encoder) throws {
      var values = encoder.container(keyedBy: CodingKeys.self)
      try values.encodeNil(forKey: .country_code)
      try values.encodeNil(forKey: .address_line1)
      try values.encodeNil(forKey: .address_line2)
      try values.encodeNil(forKey: .city)
      try values.encodeNil(forKey: .state)
      try values.encode(postal_code, forKey: .postal_code)
    }
  }
  private struct Device: Encodable {
    let brand = "Apple"
    let model: String
    let systemName: String
    let systemVersion: String
    let deviceType: String
    let isTablet: Bool
  }
  private struct Request: Encodable {
    let token: String
    let pan: String
    let expiry_month: Int
    let expiry_year: Int
    let cvv: String
    let address: Address
    let device: Device
  }
  private struct Response: Decodable { let status: String?; let identifier: String? }

  var environment: Environment
  init(vaultID: String, environment: String, session: URLSession = .shared) throws {
    guard vaultID.range(of: #"^[a-zA-Z0-9]+$"#, options: .regularExpression) != nil else { throw VaultError.invalidConfiguration }
    switch environment {
    case "live": self.environment = .live
    case "sandbox": self.environment = .sandbox
    default: throw VaultError.invalidConfiguration
    }
    self.session = session
  }
  var session: URLSession = .shared

  static func validate(_ card: Card) throws -> (number: String, month: Int, year: Int) {
    let number = card.number.filter { !$0.isWhitespace }
    guard number.filter(\.isNumber).hasPrefix("4") else { throw VaultError.invalidCard }
    guard number.filter(\.isNumber).count >= 12 else { throw VaultError.invalidCard }
    let parts = card.expiry.split(separator: "/", omittingEmptySubsequences: false)
    guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
          let month = Int(parts[0]), let yearPart = Int(parts[1]), (1...12).contains(month) else { throw VaultError.invalidExpiry }
    let year = 2000 + yearPart
    let today = Calendar.current.dateComponents([.year, .month], from: Date())
    guard year > (today.year ?? year) || (year == today.year && month >= (today.month ?? month)) else { throw VaultError.invalidExpiry }
    guard card.cvc.range(of: #"^\d{3,4}$"#, options: .regularExpression) != nil else { throw VaultError.invalidCVC }
    guard !card.zip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw VaultError.invalidZIP }
    return (number, month, year)
  }

  @MainActor
  func submit(token: String, card: Card) async throws -> String {
    let (number, month, year) = try Self.validate(card)
    let device = UIDevice.current
    let body = Request(token: token, pan: number, expiry_month: month, expiry_year: year, cvv: card.cvc,
                       address: Address(postal_code: card.zip.filter { !$0.isWhitespace }),
                       device: Device(model: device.model, systemName: device.systemName, systemVersion: device.systemVersion,
                                      deviceType: device.userInterfaceIdiom == .pad ? "Tablet" : "Handset", isTablet: device.userInterfaceIdiom == .pad))
    let host = environment == .live ? "https://info.bivocash.com" : "https://info.bivotech.co"
    guard let url = URL(string: host + "/pgw/v1/card") else { throw VaultError.invalidResponse }
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(body)
    let (data, _) = try await session.data(for: request)
    let response = try JSONDecoder().decode(Response.self, from: data)
    guard response.status != "ERROR" else { throw VaultError.rejected }
    guard let id = response.identifier, !id.isEmpty else { throw VaultError.invalidResponse }
    return id
  }
}
