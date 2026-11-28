import Foundation
import Observation

@MainActor @Observable
final class BackendNetworksStore {
  static let shared = BackendNetworksStore()
  private(set) var networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
  private var sponsorshipDisabled: Set<Int> = []

  func update(_ networks: [BackendNetwork]) {
    self.networks = networks
    sponsorshipDisabled.removeAll()
  }

  func isSponsorshipEligible(_ chainId: Int) -> Bool {
    !sponsorshipDisabled.contains(chainId) && (networks.first { $0.id == chainId }?.sponsorshipEligible ?? false)
  }

  func disableSponsorshipUntilNextFetch(_ chainId: Int) {
    sponsorshipDisabled.insert(chainId)
  }
}

// Networks from Rainbow's metadata graph, as fetched by src/features/network/api/fetchBackendNetworks.ts:
//   POST `${METADATA_BASE_URL}/v1/graph`, no auth header, variables { device: "APP", includeTestnets: true }.
// The app sends every returned network id as `chainIds` to the platform API (getSupportedChainIds).
// This query requests only the fields this app reads.
// backendNetworksStore.ts:138-170 appends the two local test chains to supported/default selectors;
// backendNetworks.ts:114-141 defines their IDs, display names, and testnet status.
// backendNetworksStore.ts:12-16,118-136 starts with the bundled snapshot and refreshes it.
// transformBackendNetworks.ts:52-53 excludes internal networks.
struct BackendNetwork: Decodable, Hashable {
  struct Icons: Decodable, Hashable { let badgeURL: String? }
  struct Colors: Decodable, Hashable { let light: String; let dark: String }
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
  struct RPC: Decodable, Hashable { let url: String }
  struct GasUnits: Decodable, Hashable {
    struct Basic: Decodable, Hashable {
      let approval: String?
      let swap: String?
      let swapPermit: String?
      let eoaTransfer: String?
      let tokenTransfer: String?
    }
    struct Wrapped: Decodable, Hashable {
      let wrap: String?
      let unwrap: String?
    }
    let basic: Basic?
    let wrapped: Wrapped?
  }
  struct EnabledServices: Decodable, Hashable {
    struct Sponsorship: Decodable, Hashable { let enabled: Bool }
    struct TokenSearch: Decodable, Hashable { let enabled: Bool }
    struct Simulation: Decodable, Hashable { let enabled: Bool; let bulk: Bool }
    struct Swap: Decodable, Hashable {
      let swapExactOutput: Bool
      let bridgeExactOutput: Bool
    }
    let sponsorship: Sponsorship?
    let tokenSearch: TokenSearch?
    let swap: Swap?
    let simulation: Simulation?
  }

  let id: Int
  let name: String
  let label: String
  let testnet: Bool
  let isInternal: Bool
  let icons: Icons?
  let colors: Colors?
  let defaultExplorer: Explorer?
  let nativeAsset: NativeAsset?
  let defaultRPC: RPC?
  let gasUnits: GasUnits?
  let enabledServices: EnabledServices?
  // backendNetworksStore.ts:399-408.
  var sponsorshipEligible: Bool { enabledServices?.sponsorship?.enabled ?? (id != 1) }

  private enum CodingKeys: String, CodingKey { case id, name, label, testnet, icons, colors, defaultExplorer, nativeAsset, defaultRPC, gasUnits, enabledServices; case isInternal = "internal" }
  private init(id: Int, name: String) {
    self.id = id
    self.name = name
    self.label = name
    self.testnet = true
    self.isInternal = false
    self.icons = nil
    self.colors = nil
    self.defaultExplorer = nil
    self.nativeAsset = nil
    self.defaultRPC = nil
    self.gasUnits = nil
    self.enabledServices = nil
  }

  static let anvil = BackendNetwork(id: 1337, name: "Anvil")
  static let anvilOptimism = BackendNetwork(id: 1338, name: "Anvil OP")


  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(LossyInt.self, forKey: .id).value
    name = try c.decode(String.self, forKey: .name)
    label = try c.decode(String.self, forKey: .label)
    testnet = try c.decodeIfPresent(Bool.self, forKey: .testnet) ?? false
    isInternal = try c.decodeIfPresent(Bool.self, forKey: .isInternal) ?? false
    icons = try c.decodeIfPresent(Icons.self, forKey: .icons)
    colors = try c.decodeIfPresent(Colors.self, forKey: .colors)
    defaultExplorer = try c.decodeIfPresent(Explorer.self, forKey: .defaultExplorer)
    nativeAsset = try c.decodeIfPresent(NativeAsset.self, forKey: .nativeAsset)
    defaultRPC = try c.decodeIfPresent(RPC.self, forKey: .defaultRPC)
    gasUnits = try c.decodeIfPresent(GasUnits.self, forKey: .gasUnits)
    enabledServices = try c.decodeIfPresent(EnabledServices.self, forKey: .enabledServices)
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
      internal
      testnet
      icons { badgeURL }
      colors { light dark }
      defaultExplorer { url label transactionURL tokenURL }
      nativeAsset { address name symbol decimals iconURL }
      defaultRPC { url }
      gasUnits { basic { approval swap swapPermit eoaTransfer tokenTransfer } wrapped { wrap unwrap } }
      enabledServices { sponsorship { enabled } tokenSearch { enabled } swap { swapExactOutput bridgeExactOutput } simulation { enabled bulk } }
    }
  }
  """

  static func bundledNetworks() throws -> [BackendNetwork] {
    struct Snapshot: Decodable { let networks: [BackendNetwork] }
    guard let url = Bundle.main.url(forResource: "BackendNetworksSnapshot", withExtension: "json") else {
      throw URLError(.fileDoesNotExist)
    }
    let networks = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url)).networks.filter { !$0.isInternal }
    return AppEnvironment.isTest ? networks + [.anvil, .anvilOptimism] : networks
  }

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
    let networks = try Self.decode(data)
    let supported = AppEnvironment.isTest ? networks + [.anvil, .anvilOptimism] : networks
    await MainActor.run { BackendNetworksStore.shared.update(supported) }
    return supported
  }

  static func decode(_ data: Data) throws -> [BackendNetwork] {
    struct Envelope: Decodable {
      struct Payload: Decodable { let networks: [BackendNetwork] }
      let data: Payload
    }
    return try JSONDecoder().decode(Envelope.self, from: data).data.networks.filter { !$0.isInternal }
  }
}
