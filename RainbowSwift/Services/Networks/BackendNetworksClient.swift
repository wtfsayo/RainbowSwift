import Foundation

// Networks from Rainbow's metadata graph, as fetched by src/features/network/api/fetchBackendNetworks.ts:
//   POST `${METADATA_BASE_URL}/v1/graph`, no auth header, variables { device: "APP", includeTestnets: true }.
// The app sends every returned network id as `chainIds` to the platform API (getSupportedChainIds).
// This query requests only the fields this app reads.
struct BackendNetwork: Decodable, Hashable {
  struct Icons: Decodable, Hashable { let badgeURL: String? }
  struct Explorer: Decodable, Hashable {
    let url: String?
    let label: String?
    let transactionURL: String?
    let tokenURL: String?
  }
  struct NativeAsset: Decodable, Hashable {
    let address: String
    let name: String
    let symbol: String
    let decimals: Int
    let iconURL: String?
  }

  let id: Int
  let name: String
  let label: String
  let testnet: Bool
  let icons: Icons?
  let defaultExplorer: Explorer?
  let nativeAsset: NativeAsset?

  private enum CodingKeys: String, CodingKey { case id, name, label, testnet, icons, defaultExplorer, nativeAsset }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(LossyInt.self, forKey: .id).value
    name = try c.decode(String.self, forKey: .name)
    label = try c.decode(String.self, forKey: .label)
    testnet = try c.decodeIfPresent(Bool.self, forKey: .testnet) ?? false
    icons = try c.decodeIfPresent(Icons.self, forKey: .icons)
    defaultExplorer = try c.decodeIfPresent(Explorer.self, forKey: .defaultExplorer)
    nativeAsset = try c.decodeIfPresent(NativeAsset.self, forKey: .nativeAsset)
  }
}

struct BackendNetworksClient {
  var baseURL: String = Env.metadataBaseURL
  var session: URLSession = .shared

  private static let query = """
  query getNetworks($device: Device!, $includeTestnets: Boolean!) {
    networks(device: $device, includeTestnets: $includeTestnets) {
      id
      name
      label
      testnet
      icons { badgeURL }
      defaultExplorer { url label transactionURL tokenURL }
      nativeAsset { address name symbol decimals iconURL }
    }
  }
  """

  func fetchNetworks() async throws -> [BackendNetwork] {
    guard let url = URL(string: baseURL + "/v1/graph") else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": Self.query,
      "variables": ["device": "APP", "includeTestnets": true],
    ])
    let (data, _) = try await session.data(for: request)
    return try Self.decode(data)
  }

  static func decode(_ data: Data) throws -> [BackendNetwork] {
    struct Envelope: Decodable {
      struct Payload: Decodable { let networks: [BackendNetwork] }
      let data: Payload?
    }
    return try JSONDecoder().decode(Envelope.self, from: data).data?.networks ?? []
  }
}
