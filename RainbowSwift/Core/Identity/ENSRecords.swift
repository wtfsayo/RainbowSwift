// Port of src/features/ens/data/stores/recordsStore.ts
import Foundation
import Observation
import WalletCore


enum ProfileNickname {
  static func firstEmoji(_ value: String) -> String? {
    guard let first = value.first, first.unicodeScalars.contains(where: {
      $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x7f) || $0.value == 0x20e3
    }) else { return nil }
    return String(first)
  }

  static func removingFirstEmoji(_ value: String) -> String {
    guard firstEmoji(value) != nil else { return value }
    let remainder = value.dropFirst()
    return String(remainder.first == " " ? remainder.dropFirst() : remainder)
  }
}

struct ENSRecordField: Identifiable {
  let key: String
  let label: String
  let placeholder: String
  let limit: Int
  var id: String { key }

  static var all: [ENSRecordField] { [
    .init(key: "name", label: L.t("profiles.create.name"), placeholder: L.t("profiles.create.name_placeholder"), limit: 50),
    .init(key: "description", label: L.t("profiles.create.bio"), placeholder: L.t("profiles.create.bio_placeholder"), limit: 160),
    .init(key: "url", label: L.t("profiles.create.website"), placeholder: L.t("profiles.create.website_placeholder"), limit: 100),
    .init(key: "com.twitter", label: L.t("profiles.create.twitter"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "email", label: L.t("profiles.create.email"), placeholder: L.t("profiles.create.email_placeholder"), limit: 50),
    .init(key: "com.instagram", label: L.t("profiles.create.instagram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.discord", label: L.t("profiles.create.discord"), placeholder: L.t("profiles.create.username_placeholder"), limit: 50),
    .init(key: "com.github", label: L.t("profiles.create.github"), placeholder: L.t("profiles.create.username_placeholder"), limit: 20),
    .init(key: "BTC", label: L.t("profiles.create.btc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.btc")]), limit: 42),
    .init(key: "com.snapchat", label: L.t("profiles.create.snapchat"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "org.telegram", label: L.t("profiles.create.telegram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.reddit", label: L.t("profiles.create.reddit"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "notice", label: L.t("profiles.create.notice"), placeholder: L.t("profiles.create.notice_placeholder"), limit: 100),
    .init(key: "keywords", label: L.t("profiles.create.keywords"), placeholder: L.t("profiles.create.keywords_placeholder"), limit: 100),
    .init(key: "LTC", label: L.t("profiles.create.ltc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.ltc")]), limit: 64),
    .init(key: "DOGE", label: L.t("profiles.create.doge"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.doge")]), limit: 34),
    .init(key: "contenthash", label: L.t("profiles.create.content"), placeholder: L.t("profiles.create.content_placeholder"), limit: 256)
  ] }

  static var editorTextKeys: [String] {
    all.map(\.key).filter { ENSCoinRecord.types[$0] == nil && $0 != "contenthash" }
      + ["avatar", "header", "me.rainbow.displayName", "content"]
  }

  static var profileTextKeys: [String] {
    all.map(\.key).filter { ENSCoinRecord.types[$0] == nil && $0 != "contenthash" }
      + ["avatar", "header", "me.rainbow.displayName"]
  }

  static var profileTags: [String] {
    all.map(\.key).filter { $0 != "description" && $0 != "contenthash" }
      .flatMap { $0 == "name" ? [$0, "me.rainbow.displayName"] : [$0] }
  }

  static let profileLinks = [
    "com.twitter": "https://x.com/", "com.github": "https://github.com/",
    "com.instagram": "https://instagram.com/", "com.reddit": "https://reddit.com/",
    "org.telegram": "https://t.me/"
  ]
  static let profileLabels = [
    "url": "website", "com.twitter": "twitter", "com.github": "github",
    "com.instagram": "instagram", "com.reddit": "reddit", "org.telegram": "telegram"
  ]
  static let profileIcons = [
    "com.twitter": "X", "com.github": "GitHub", "com.instagram": "Instagram",
    "com.snapchat": "Snapchat", "com.discord": "Discord", "com.reddit": "Reddit",
    "org.telegram": "Telegram", "BTC": "BTC", "LTC": "LTC", "DOGE": "DOGE"
  ]

  func validationError(_ value: String) -> String? {
    guard !value.isEmpty else { return nil }
    if ENSCoinRecord.types[key] != nil {
      return (try? ENSCoinRecord.encode(key: key, value: value)) == nil ? L.t("profiles.create.invalid_asset", ["coin": key]) : nil
    }
    switch key {
    case "contenthash":
      return (try? ENSContenthash.contenthash(value)) == nil ? L.t("profiles.create.invalid_content_hash") : nil
    case "email":
      return value.range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_email") : nil
    case "url":
      return value.range(of: #"[-a-zA-Z0-9@:%._+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_+.~#?&//=]*)"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_website") : nil
    case "com.twitter", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit":
      let patterns = ["com.twitter": #"^\w*$"#, "com.instagram": #"^[\w.]*$"#, "com.discord": #"^\w+#[0-9]{4}$"#,
                      "com.github": #"^[\w.-]*$"#, "com.snapchat": #"^[\w.]*$"#, "org.telegram": #"^[\w#.]*$"#, "com.reddit": #"^[\w#.]*$"#]
      return value.range(of: patterns[key]!, options: .regularExpression) == nil ? L.t("profiles.create.invalid_username", ["app": label]) : nil
    default: return nil
    }
  }
}
struct ENSRecords {
  var text: [String: String] = [:]
  var coins: [Int: String] = [:]
  var contenthash: Data?
}

@MainActor @Observable final class ENSProfileLoadState {
  private(set) var records: ENSRecords?
  private(set) var configuration: EnsResolver.Configuration?
  private(set) var recordsLoading = false
  private(set) var configurationLoading = true
  private(set) var recordsError: String?
  private(set) var configurationError: String?

  func loadRecords(name: String) async -> ENSRecords? {
    recordsLoading = true
    defer { recordsLoading = false }
    do {
      let value = try await ENSRecordsService.fetch(name: name)
      records = value
      recordsError = nil
      return value
    } catch {
      recordsError = String(describing: error)
      return nil
    }
  }

  func loadConfiguration(name: String) async {
    configurationLoading = true
    defer { configurationLoading = false }
    do {
      configuration = try await EnsResolver().configuration(forName: name)
      configurationError = nil
    } catch {
      configurationError = String(describing: error)
    }
  }
}

enum ENSRecordsService {
  static let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"
  private static var profileTexts: [String] { ENSRecordField.editorTextKeys + ["website", "eth.ens.delegate"] }
  private static var profileCoins: [Int] { Array(ENSCoinRecord.types.values) }

  static func profileRecords(name: String, textKeys: [String]) async throws -> [String: String] {
    let coinKeys = ENSRecordField.all.map(\.key).filter { ENSCoinRecord.types[$0] != nil }
    let fetched = try await fetch(name: name, textKeys: textKeys, coinTypes: coinKeys.compactMap { ENSCoinRecord.types[$0] })
    var records = fetched.text
    for key in coinKeys {
      if let type = ENSCoinRecord.types[key], let value = fetched.coins[type], key == "ETH" || !value.hasPrefix("0x") { records[key] = value }
    }
    if let contenthash = fetched.contenthash {
      guard let value = ENSContenthash.decode(contenthash) else { throw ENSRecordError.unsupportedRecord("contenthash") }
      records["contenthash"] = value
    }
    return records
  }

  static func migratedEditRecords(_ fetched: [String: String]) -> [String: String] {
    var records = fetched
    for (oldKey, key) in [("me.rainbow.displayName", "name"), ("content", "contenthash")] {
      if let value = records[oldKey], !value.isEmpty {
        if records[key] == nil { records[key] = value }
        records[oldKey] = ""
      }
    }
    return records
  }

  private static func node(_ name: String) throws -> Data {
    guard let hash = EnsResolver.namehash(name), let data = Data(hexString: String(hash.dropFirst(2))) else { throw ENSRecordError.invalidName }
    return data
  }

  static func resolverAddress(name: String) async throws -> String {
    let call = ENSRegistration.encode("resolver(bytes32)", [.word(try node(name))])
    let result = try await read(to: registry, data: call)
    guard result.count == 32, result.prefix(12).allSatisfy({ $0 == 0 }), result.suffix(20).contains(where: { $0 != 0 }) else { throw ENSRecordError.invalidResponse }
    return AddressValidation.checksumAddress("0x" + result.suffix(20).hexString)
  }

  static func fetch(name: String, textKeys: [String]? = nil, coinTypes: [Int]? = nil) async throws -> ENSRecords {
    guard let normalized = AddressValidation.normalizedASCIIName(name) else { throw ENSRecordError.invalidName }
    let hash = try node(normalized)
    let indexed = textKeys == nil || coinTypes == nil ? try await recordIndex(name: normalized) : (texts: [], coins: [])
    let texts = Array(Set(textKeys ?? (profileTexts + indexed.texts))).sorted()
    let coins = Array(Set(coinTypes ?? (profileCoins + indexed.coins))).sorted()
    var calls = texts.map { ENSRegistration.encode("text(bytes32,string)", [.word(hash), .dynamic(Data($0.utf8))]) }
    calls += coins.map { coin in
      coin == 60
        ? ENSRegistration.encode("addr(bytes32)", [.word(hash)])
        : ENSRegistration.encode("addr(bytes32,uint256)", [.word(hash), .word(ENSRegistration.uint(coin))])
    }
    calls.append(ENSRegistration.encode("contenthash(bytes32)", [.word(hash)]))
    let values: [Data]
    do {
      values = try await ENSCallTransport.records(name: normalized, calls: calls)
    } catch ENSCallTransport.ResolutionError.resolverNotFound {
      return ENSRecords()
    }
    let unsupported = Hash.keccak256(data: Data("UnsupportedResolverProfile(bytes4)".utf8)).prefix(4)
    func supported(_ data: Data) throws -> Bool {
      if data.count.isMultiple(of: 32) { return true }
      if data.prefix(4) == unsupported { return false }
      throw ENSRecordError.invalidResponse
    }
    var records = ENSRecords()
    for (index, key) in texts.enumerated() {
      let result = values[index]
      if try !supported(result) { continue }
      let bytes = try decodeBytes(result)
      guard let value = String(data: bytes, encoding: .utf8) else { throw ENSRecordError.invalidResponse }
      if !value.isEmpty { records.text[key] = value }
    }
    for (index, coin) in coins.enumerated() {
      let result = values[texts.count + index]
      if try !supported(result) { continue }
      let bytes: Data
      if coin == 60 {
        guard result.count == 32, result.prefix(12).allSatisfy({ $0 == 0 }) else { throw ENSRecordError.invalidResponse }
        bytes = Data(result.suffix(20))
        if bytes.allSatisfy({ $0 == 0 }) { continue }
      } else {
        bytes = try decodeBytes(result)
        if bytes.isEmpty { continue }
      }
      records.coins[coin] = decodeCoin(coin, bytes)
    }
    let contentResult = values[texts.count + coins.count]
    if try supported(contentResult) {
      let content = try decodeBytes(contentResult)
      if !content.isEmpty { records.contenthash = content }
    }
    return records
  }

  static func clearRecordsCalls(name: String, records: ENSRecords) throws -> [Data] {
    let hash = try node(name)
    var calls: [Data] = []
    if records.contenthash != nil {
      calls.append(ENSRegistration.encode("setContenthash(bytes32,bytes)", [.word(hash), .dynamic(Data())]))
    }
    for coin in records.coins.keys.sorted() {
      calls.append(try setAddrCall(name: name, coinType: coin, address: ""))
    }
    for key in records.text.keys.sorted() {
      calls.append(ENSRegistration.encode("setText(bytes32,string,string)", [.word(hash), .dynamic(Data(key.utf8)), .dynamic(Data())]))
    }
    return calls
  }

  static func setAddrCall(name: String, coinType: Int, address: String) throws -> Data {
    guard coinType >= 0, coinType <= Int(UInt32.max) else { throw ENSRecordError.unsupportedRecord("coin type \(coinType)") }
    let value: Data
    if coinType == 60 || coinType & 0x80000000 != 0 {
      value = try ENSCoinRecord.encode(key: "ETH", value: address)
    } else if let key = coinKey(coinType) {
      value = try ENSCoinRecord.encode(key: key, value: address)
    } else if address.isEmpty {
      value = Data()
    } else {
      throw ENSRecordError.unsupportedRecord("coin type \(coinType)")
    }
    return ENSRegistration.encode("setAddr(bytes32,uint256,bytes)", [.word(try node(name)), .word(ENSRegistration.uint(coinType)), .dynamic(value)])
  }

  private static func coinKey(_ coin: Int) -> String? {
    ENSCoinRecord.types.first { $0.value == coin }?.key
  }

  static func decodeCoin(_ coin: Int, _ data: Data) -> String {
    if coin & 0x80000000 != 0, let value = ENSCoinRecord.decode(key: "ETH", data: data) { return value }
    if let key = coinKey(coin), let value = ENSCoinRecord.decode(key: key, data: data) { return value }
    let hex = "0x" + data.hexString
    if let raw = UInt32(exactly: coin), let type = CoinType(rawValue: raw),
       let address = AnyAddress(string: hex, coin: type), address.data == data {
      return address.description
    }
    return hex
  }

  private static func read(to: String, data: Data) async throws -> Data {
    let hex = try await EthereumRPC.mainnetReadOnly.ethCall(to: to, data: "0x" + data.hexString)
    guard hex.hasPrefix("0x"), let bytes = Data(hexString: String(hex.dropFirst(2))) else { throw ENSRecordError.invalidResponse }
    return bytes
  }

  private static func decodeBytes(_ data: Data) throws -> Data {
    func integer(_ bytes: Data) -> Int? {
      var value = 0
      for byte in bytes {
        let (product, overflow) = value.multipliedReportingOverflow(by: 256)
        let (sum, added) = product.addingReportingOverflow(Int(byte))
        if overflow || added { return nil }
        value = sum
      }
      return value
    }
    guard data.count >= 64, let offset = integer(Data(data.prefix(32))), offset <= data.count - 32,
          let length = integer(Data(data.dropFirst(offset).prefix(32))), length <= data.count - offset - 32 else { throw ENSRecordError.invalidResponse }
    return Data(data.dropFirst(offset + 32).prefix(length))
  }

  private static func recordIndex(name: String) async throws -> (texts: [String], coins: [Int]) {
    var request = URLRequest(url: URL(string: "https://api.thegraph.com/subgraphs/name/ensdomains/ens")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": "query Records($name: String!) { domains(first: 1, where: { name: $name }) { resolver { texts coinTypes } } }", "variables": ["name": name]])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Domain: Decodable {
          struct Resolver: Decodable {
            let texts: [String]?
            let coinTypes: [Int]?

            enum CodingKeys: String, CodingKey { case texts, coinTypes }
            init(from decoder: Decoder) throws {
              let container = try decoder.container(keyedBy: CodingKeys.self)
              texts = try container.decodeIfPresent([String].self, forKey: .texts)
              if let numbers = try? container.decodeIfPresent([Int].self, forKey: .coinTypes) {
                coinTypes = numbers
              } else if let strings = try container.decodeIfPresent([String].self, forKey: .coinTypes) {
                coinTypes = try strings.map {
                  guard let value = Int($0), value >= 0, value <= Int(UInt32.max) else { throw ENSRecordError.invalidResponse }
                  return value
                }
              } else {
                coinTypes = nil
              }
              guard coinTypes?.allSatisfy({ $0 >= 0 && $0 <= Int(UInt32.max) }) != false else { throw ENSRecordError.invalidResponse }
            }
          }
          let resolver: Resolver?
        }
        let domains: [Domain]
      }
      let data: Payload?
      let errors: [GraphError]?
      struct GraphError: Decodable { let message: String }
    }
    let envelope = try JSONDecoder().decode(Envelope.self, from: data)
    guard envelope.errors?.isEmpty != false, let payload = envelope.data else { throw ENSRecordError.invalidResponse }
    let resolver = payload.domains.first?.resolver
    return (resolver?.texts ?? [], resolver?.coinTypes ?? [])
  }
}
