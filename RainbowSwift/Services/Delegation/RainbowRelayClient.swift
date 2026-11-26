// Port of src/features/delegation/utils/relayService.ts and @rainbow-me/sdk dist/index.js:11776-11788,12763-13070.
import Security
import Foundation

struct RainbowRelayClient {
  enum Stage {
    case prepare, planFees, execute(String), walletResults(String), status(String)

    var path: String? {
      switch self {
      case .prepare: return "/v1/executions/prepare"
      case .planFees: return "/v1/executions/plan-fees"
      case .execute(let id), .walletResults(let id), .status(let id):
        guard let escaped = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))) else { return nil }
        let action: String
        switch self {
        case .execute: action = "execute"
        case .walletResults: action = "wallet-results"
        case .status: action = "status"
        case .prepare, .planFees: return nil
        }
        return "/v1/executions/\(escaped)/\(action)"
      }
    }
  }

  enum Failure: LocalizedError {
    case invalidConfiguration, invalidExecutionID, invalidResponse, http(Int, String?, String)

    var isTransport: Bool {
      switch self {
      case .invalidResponse: return true
      case .http(_, let code, _):
        return code == nil || ["PREPARE_TRANSPORT_ERROR", "EXECUTE_TRANSPORT_ERROR", "RELAY_UNAVAILABLE"].contains(code?.uppercased() ?? "")
      default: return false
      }
    }

    var errorDescription: String? {
      switch self {
      case .invalidConfiguration: return "Invalid relay configuration."
      case .invalidExecutionID: return "Invalid relay execution ID."
      case .invalidResponse: return "Invalid relay response."
      case .http(let status, let code, let message): return "Relay returned HTTP \(status): \([code, message].compactMap { $0 }.joined(separator: ": "))"
      }
    }
  }

  let baseURL: URL
  let apiKey: String
  let quoteSigner: String

  init(baseURL: String, apiKey: String, quoteSigner: String) throws {
    guard AddressValidation.isValidAddress(quoteSigner), let url = URL(string: baseURL),
          let scheme = url.scheme?.lowercased(), (scheme == "https" || scheme == "http"), url.host != nil else {
      throw Failure.invalidConfiguration
    }
    self.baseURL = url
    self.apiKey = apiKey
    self.quoteSigner = quoteSigner
  }

  static func configured(remoteConfig: RemoteConfigStore) throws -> RainbowRelayClient {
    let go = ExperimentalFlags.isOn(.goRelayBackend) && remoteConfig.bool("go_relay_backend_enabled")
    return try RainbowRelayClient(baseURL: go ? Env.platformBaseURL : Env.rainbowRelayURL,
                                  apiKey: go ? Env.platformAPIKey : Env.rainbowRelayAPIKey,
                                  quoteSigner: go ? Env.rainbowRelayGoBackendQuoteSigner : Env.rainbowRelayQuoteSigner)
  }

  static func requestID() throws -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw Failure.invalidConfiguration }
    return "0x" + Data(bytes).hexString
  }

  func prepare(body: [String: Any], expected: RelayExpectedExecution, now: Int64) async throws -> RelayPreparedExecution {
    guard expected.quoteSigner.caseInsensitiveCompare(quoteSigner) == .orderedSame else { throw Failure.invalidConfiguration }
    let response = try await request(.prepare, body: body)
    let prepared = try RelayPreparedDecoder.decode(response)
    var current = expected
    current.walletCursor = prepared.walletCursor
    try RelayPreflight.validate(prepared, expected: current, now: max(now, Int64(Date().timeIntervalSince1970)))
    return prepared
  }

  func request(_ stage: Stage, body: [String: Any]? = nil) async throws -> [String: Any] {
    guard let path = stage.path else { throw Failure.invalidExecutionID }
    let base = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard let url = URL(string: base + path) else { throw Failure.invalidConfiguration }
    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    switch stage {
    case .status: request.httpMethod = "GET"
    default:
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body ?? [:])
    }
    if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
    let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    guard (200..<300).contains(http.statusCode) else {
      let message = json?["message"] as? String
      let code = json?["error"] as? String
      throw Failure.http(http.statusCode, message?.isEmpty == false ? code : nil, message ?? "")
    }
    guard let json else { throw Failure.invalidResponse }
    return json
  }
}
