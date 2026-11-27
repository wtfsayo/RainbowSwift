// Port of src/features/ens/data/stores/ownershipStores.ts
import Foundation
import WalletCore

enum ENSRegistrationMetadata {
  static func fetch(name: String) async throws -> Date? {
    guard let normalized = AddressValidation.normalizedASCIIName(name), !normalized.contains(".") else { return nil }
    let id = "0x" + Hash.keccak256(data: Data(normalized.utf8)).hexString
    var request = URLRequest(url: URL(string: "https://api.thegraph.com/subgraphs/name/ensdomains/ens")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query getRegistration($id: ID!) { registration(id: $id) { registrationDate } }",
      "variables": ["id": id]
    ])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Registration: Decodable { let registrationDate: String? }
        let registration: Registration?
      }
      let data: Payload?
    }
    guard let timestamp = try JSONDecoder().decode(Envelope.self, from: data).data?.registration?.registrationDate.flatMap(Double.init) else { return nil }
    return Date(timeIntervalSince1970: timestamp)
  }
}
