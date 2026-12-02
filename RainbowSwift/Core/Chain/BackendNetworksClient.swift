import Foundation
import Observation

@MainActor @Observable
final class BackendNetworksStore {
  static let shared = BackendNetworksStore()
  private(set) var networks = BackendNetworksStore.catalogue.networks
  nonisolated private static let catalogue = NetworkCatalogue()
  nonisolated static var currentNetworks: [BackendNetwork] { catalogue.networks }
  nonisolated static func resolve(_ value: String?) -> BackendNetwork? {
    guard let value, !value.isEmpty else { return nil }
    let identifier = value.lowercased()
    let id = identifier == "mainnet" || identifier == "ethereum" ? 1 : Int(identifier)
    return currentNetworks.first { network in
      if let id { return network.id == id }
      return network.name.lowercased() == identifier
    }
  }
  private var sponsorshipDisabled: Set<Int> = []

  func update(_ networks: [BackendNetwork]) {
    Self.catalogue.networks = networks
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

private final class NetworkCatalogue: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [BackendNetwork]

  init() {
    do { stored = try BackendNetworksClient.bundledNetworks() }
    catch { fatalError("Failed to load bundled network catalogue: \(error)") }
  }

  var networks: [BackendNetwork] {
    get { lock.lock(); defer { lock.unlock() }; return stored }
    set { lock.lock(); defer { lock.unlock() }; stored = newValue }
  }
}

// Networks from Rainbow's metadata graph, as fetched by src/features/network/api/fetchBackendNetworks.ts:
//   POST `${METADATA_BASE_URL}/v1/graph`, no auth header, variables { device: "APP", includeTestnets: true }.
// The app sends every returned network id as `chainIds` to the platform API (getSupportedChainIds).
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
    struct Addys: Decodable, Hashable { let positions: Bool }
    struct Swap: Decodable, Hashable {
      let enabled: Bool?
      let swapExactOutput: Bool
      let bridgeExactOutput: Bool
    }
    let sponsorship: Sponsorship?
    let tokenSearch: TokenSearch?
    let swap: Swap?
    let simulation: Simulation?
    let addys: Addys?
  }

  let id: Int
  let name: String
  let label: String
  let testnet: Bool
  let opStack: Bool
  let isInternal: Bool
  // backendNetworksStore.ts:189-196,219-225 excludes synthetic test chains from metadata maps.
  let hasBackendMetadata: Bool
  let icons: Icons?
  let colors: Colors?
  let defaultExplorer: Explorer?
  let nativeAsset: NativeAsset?
  let defaultRPC: RPC?
  let gasUnits: GasUnits?
  let enabledServices: EnabledServices?
  // backendNetworksStore.ts:399-408.
  var sponsorshipEligible: Bool { enabledServices?.sponsorship?.enabled ?? (id != 1) }

  private enum CodingKeys: String, CodingKey { case id, name, label, testnet, opStack, icons, colors, defaultExplorer, nativeAsset, defaultRPC, gasUnits, enabledServices; case isInternal = "internal" }
  private init(id: Int, name: String) {
    self.id = id
    self.name = name
    self.label = name
    self.testnet = true
    self.opStack = false
    self.isInternal = false
    self.hasBackendMetadata = false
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
    opStack = try c.decodeIfPresent(Bool.self, forKey: .opStack) ?? false
    isInternal = try c.decodeIfPresent(Bool.self, forKey: .isInternal) ?? false
    hasBackendMetadata = true
    icons = try c.decodeIfPresent(Icons.self, forKey: .icons)
    colors = try c.decodeIfPresent(Colors.self, forKey: .colors)
    defaultExplorer = try c.decodeIfPresent(Explorer.self, forKey: .defaultExplorer)
    nativeAsset = try c.decodeIfPresent(NativeAsset.self, forKey: .nativeAsset)
    defaultRPC = try c.decodeIfPresent(RPC.self, forKey: .defaultRPC)
    gasUnits = try c.decodeIfPresent(GasUnits.self, forKey: .gasUnits)
    enabledServices = try c.decodeIfPresent(EnabledServices.self, forKey: .enabledServices)
  }
}

enum BackendNetworksError: Error {
  case http(Int)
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
      opStack
      icons { badgeURL }
      colors { light dark }
      defaultExplorer { url label transactionURL tokenURL }
      nativeAsset { address name symbol decimals iconURL }
      defaultRPC { url }
      gasUnits { basic { approval swap swapPermit eoaTransfer tokenTransfer } wrapped { wrap unwrap } }
      enabledServices { sponsorship { enabled } tokenSearch { enabled } swap { enabled swapExactOutput bridgeExactOutput } simulation { enabled bulk } addys { positions } }
    }
  }
  """

  fileprivate static func bundledNetworks() throws -> [BackendNetwork] {
    struct Snapshot: Decodable { let networks: [BackendNetwork] }
    guard let url = Bundle.main.url(forResource: "BackendNetworksSnapshot", withExtension: "json") else {
      throw URLError(.fileDoesNotExist)
    }
    let networks = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url)).networks.filter { !$0.isInternal }
    return withTestNetworks(networks)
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
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    // RN fetchBackendNetworks.ts:21-29 decodes without checking status; preserve HTTP failures explicitly.
    guard (200..<300).contains(http.statusCode) else { throw BackendNetworksError.http(http.statusCode) }
    let networks = try Self.decode(data)
    let supported = Self.withTestNetworks(networks)
    await MainActor.run { BackendNetworksStore.shared.update(supported) }
    return supported
  }

  private static func withTestNetworks(_ networks: [BackendNetwork]) -> [BackendNetwork] {
    // RN: src/features/network/stores/backendNetworksStore.ts:139-169.
    AppEnvironment.isTest ? networks + [.anvil, .anvilOptimism] : networks
  }

  static func decode(_ data: Data) throws -> [BackendNetwork] {
    struct Envelope: Decodable {
      struct Payload: Decodable { let networks: [BackendNetwork] }
      let data: Payload
    }
    return try JSONDecoder().decode(Envelope.self, from: data).data.networks.filter { !$0.isInternal }
  }
}
