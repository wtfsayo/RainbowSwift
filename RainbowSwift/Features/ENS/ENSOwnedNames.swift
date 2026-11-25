// Port of src/features/ens/hooks/useAccountENSDomains.ts
// getDomainsByAddress
// +-- account.domains + registrations owned by address; deduplicate names
import Foundation

struct ENSOwnedNames {
  func fetch(address: String) async throws -> [String] {
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Account: Decodable {
          struct Domain: Decodable { let name: String? }
          struct Registration: Decodable {
            struct Domain: Decodable { struct Owner: Decodable { let id: String }; let name: String?; let owner: Owner }
            let domain: Domain
          }
          let domains: [Domain]
          let registrations: [Registration]?
        }
        let account: Account?
      }
      struct GraphError: Decodable { let message: String }
      let data: Payload?
      let errors: [GraphError]?
    }
    let endpoint = URL(string: "https://api.thegraph.com/subgraphs/name/ensdomains/ens")!
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query getDomainsByAddress($address: ID!) { account(id: $address) { domains(orderBy: createdAt, orderDirection: desc) { name } registrations(orderBy: registrationDate, orderDirection: desc) { domain { name owner { id } } } } }",
      "variables": ["address": address.lowercased()]
    ])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    let decoded = try JSONDecoder().decode(Envelope.self, from: data)
    if let message = decoded.errors?.first?.message { throw RPCError.node(message) }
    guard let payload = decoded.data else { throw URLError(.cannotParseResponse) }
    guard let account = payload.account else { return [] }
    var names = Set(account.domains.compactMap(\.name))
    for registration in account.registrations ?? [] where registration.domain.owner.id.lowercased() == address.lowercased() {
      if let name = registration.domain.name { names.insert(name) }
    }
    return names.sorted()
  }
}
