import Foundation
enum GasSpeed: String, CaseIterable {
  case normal, fast, urgent, custom
  var icon: String {
    switch self {
    case .normal: return "stopwatch"
    case .fast: return "rocket"
    case .urgent: return "siren"
    case .custom: return "gearshape"
    }
  }

  var symbol: String {
    switch self {
    case .normal: "clock"
    case .fast: "flame"
    case .urgent: "bolt"
    case .custom: "gearshape"
    }
  }
}

struct GasSuggestions: Decodable {
  struct Payload: Decodable {
    struct Priorities: Decodable { let normal: String; let fast: String; let urgent: String }
    let currentBaseFee: String
    let baseFeeSuggestion: String
    let maxPriorityFeeSuggestions: Priorities
    let baseFeeTrend: Int?
    let blocksToConfirmationByBaseFee: [String: String]?
    let blocksToConfirmationByPriorityFee: [String: String]?
    let secondsPerNewBlock: Int?
  }
  let data: Payload
  struct LegacyPrices {
    let normal: Decimal
    let fast: Decimal
    let urgent: Decimal
  }
  let legacyPrices: LegacyPrices?
  var isEIP1559: Bool { legacyPrices == nil }
  var supportsPriorityFee: Bool { isEIP1559 && priority(for: .normal) != 0 }

  init(data: Payload, legacyPrices: LegacyPrices? = nil) {
    self.data = data
    self.legacyPrices = legacyPrices
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    data = try container.decode(Payload.self, forKey: .data)
    legacyPrices = nil
  }

  private enum CodingKeys: String, CodingKey { case data }

  static func fetch(network: TransferNetwork = .mainnet) async throws -> GasSuggestions {
    try await fetch(chainID: network.chainID)
  }

  static func fetch(chainID: Int) async throws -> GasSuggestions {
    // RN features/gas/utils/gasFees.ts:29-33.
    if AppEnvironment.isTest && TransferNetwork.connectedToAnvil {
      return Self(data: Payload(currentBaseFee: "3574694345", baseFeeSuggestion: "4659422459",
        maxPriorityFeeSuggestions: .init(normal: "80328581", fast: "765220124", urgent: "1325069176"),
        baseFeeTrend: 1,
        blocksToConfirmationByBaseFee: ["4": "4385338784", "8": "4127377679", "40": "3884590757", "120": "3656085418", "240": "3441021570"],
        blocksToConfirmationByPriorityFee: ["1": "765220123", "2": "80328580", "3": "75063929", "4": "100"],
        secondsPerNewBlock: 12))
    }
    guard let base = URL(string: Env.metadataBaseURL),
          let name = TransferNetwork.chainName(chainID) else { throw RPCError.badResponse }
    let url = base.appendingPathComponent("meteorology/v1/gas/\(name)")
    let (bytes, response) = try await URLSession.shared.data(from: url)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw RPCError.badResponse }
    guard let root = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
          let payload = root["data"] as? [String: Any] else { throw RPCError.badResponse }
    let feeType = (root["meta"] as? [String: Any])?["feeType"] as? String
    if feeType == "legacy" || (feeType != "eip1559" && payload["legacy"] != nil && payload["baseFeeSuggestion"] == nil) {
      guard let legacy = payload["legacy"] as? [String: Any] else { throw RPCError.badResponse }
      func wei(_ value: Any?) -> Decimal? {
        let decimal: Decimal?
        if let string = value as? String { decimal = Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) }
        else { decimal = (value as? NSNumber).map { Decimal($0.doubleValue) } }
        return decimal.map { AmountFormatting.round($0 * 1_000_000_000, places: 0) }
      }
      guard let normal = wei(legacy["safeGasPrice"]), let fast = wei(legacy["proposeGasPrice"]),
            let urgent = wei(legacy["fastGasPrice"]) else { throw RPCError.badResponse }
      let zero = Payload.Priorities(normal: "0", fast: "0", urgent: "0")
      let normalText = AmountFormatting.plainString(normal)
      return Self(data: Payload(currentBaseFee: normalText, baseFeeSuggestion: normalText,
        maxPriorityFeeSuggestions: zero, baseFeeTrend: nil, blocksToConfirmationByBaseFee: nil,
        blocksToConfirmationByPriorityFee: nil, secondsPerNewBlock: nil),
        legacyPrices: LegacyPrices(normal: normal, fast: fast, urgent: urgent))
    }
    func decimal(_ value: Any?) -> Decimal? {
      if let string = value as? String { return Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) }
      return (value as? NSNumber).map { Decimal($0.doubleValue) }
    }
    guard let base = decimal(payload["baseFeeSuggestion"]),
          let tips = payload["maxPriorityFeeSuggestions"] as? [String: Any],
          let normal = decimal(tips["normal"]), let fast = decimal(tips["fast"]),
          let urgent = decimal(tips["urgent"]) else { throw RPCError.badResponse }
    let decoded = try? JSONDecoder().decode(Self.self, from: bytes)
    let current = decimal(payload["currentBaseFee"]) ?? base
    let text: (Decimal) -> String = AmountFormatting.plainString
    return Self(data: Payload(currentBaseFee: text(current), baseFeeSuggestion: text(base),
      maxPriorityFeeSuggestions: .init(normal: text(normal), fast: text(fast), urgent: text(urgent)),
      baseFeeTrend: decoded?.data.baseFeeTrend,
      blocksToConfirmationByBaseFee: decoded?.data.blocksToConfirmationByBaseFee,
      blocksToConfirmationByPriorityFee: decoded?.data.blocksToConfirmationByPriorityFee,
      secondsPerNewBlock: decoded?.data.secondsPerNewBlock))
  }


  func maxFeePerGas(_ speed: GasSpeed) -> Decimal {
    isEIP1559 ? Decimal(string: data.baseFeeSuggestion)! + priority(for: speed) : maxFee(for: speed)
  }

  func fee(_ speed: GasSpeed) -> TransferSigner.Fee {
    let max = AmountFormatting.plainString(maxFeePerGas(speed))
    return isEIP1559 ? .eip1559(maxFee: max, priorityFee: AmountFormatting.plainString(priority(for: speed))) : .legacy(max)
  }

  func rangeDescription(_ speed: GasSpeed) -> String {
    let value = AmountFormatting.plainString(AmountFormatting.round(maxFeePerGas(speed) / 1_000_000_000, places: 0))
    return isEIP1559 ? "\(value) - \(value) Gwei" : "\(value) Gwei"
  }

  func selectedFee(speed: GasSpeed, custom: (base: Decimal, priority: Decimal)?) -> (max: Decimal, priority: Decimal) {
    if speed == .custom, let custom { return (custom.base + custom.priority, custom.priority) }
    let selected = speed == .custom ? GasSpeed.normal : speed
    return (maxFee(for: selected), priority(for: selected))
  }

  static func estimateID(speed: GasSpeed, custom: (base: Decimal, priority: Decimal)?, suggestions: GasSuggestions?) -> String {
    "\(speed.rawValue)|\(custom?.base.description ?? "")|\(custom?.priority.description ?? "")|\(suggestions?.isEIP1559.description ?? "")|\(suggestions?.data.baseFeeSuggestion ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.normal ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.fast ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.urgent ?? "")|\(suggestions?.legacyPrices?.normal.description ?? "")|\(suggestions?.legacyPrices?.fast.description ?? "")|\(suggestions?.legacyPrices?.urgent.description ?? "")"
  }

  func priority(for speed: GasSpeed) -> Decimal {
    let value: String
    switch speed {
    case .normal: value = data.maxPriorityFeeSuggestions.normal
    case .fast: value = data.maxPriorityFeeSuggestions.fast
    case .urgent: value = data.maxPriorityFeeSuggestions.urgent
    case .custom: value = data.maxPriorityFeeSuggestions.normal
    }
    return Decimal(string: value)!
  }
  func maxBaseFee(for speed: GasSpeed) -> Decimal {
    if let legacyPrices {
      switch speed {
      case .normal, .custom: return legacyPrices.normal
      case .fast: return legacyPrices.fast
      case .urgent: return legacyPrices.urgent
      }
    }
    let multiplier: Decimal = speed == .fast ? Decimal(string: "1.05")! : speed == .urgent ? Decimal(string: "1.1")! : 1
    return AmountFormatting.round(Decimal(string: data.baseFeeSuggestion)! * multiplier, places: 0)
  }
  func maxFee(for speed: GasSpeed) -> Decimal { maxBaseFee(for: speed) + priority(for: speed) }
  func estimatedFee(for speed: GasSpeed) -> Decimal {
    isEIP1559 ? min(maxFee(for: speed), Decimal(string: data.currentBaseFee)! + priority(for: speed)) : maxFee(for: speed)
  }

  func estimatedTime(for speed: GasSpeed, custom: (base: Decimal, priority: Decimal)?) -> String? {
    guard let baseFees = data.blocksToConfirmationByBaseFee,
          let tips = data.blocksToConfirmationByPriorityFee,
          let seconds = data.secondsPerNewBlock,
          let b4 = baseFees["4"].flatMap({ Decimal(string: $0) }),
          let b8 = baseFees["8"].flatMap({ Decimal(string: $0) }),
          let b40 = baseFees["40"].flatMap({ Decimal(string: $0) }),
          let b120 = baseFees["120"].flatMap({ Decimal(string: $0) }),
          let b240 = baseFees["240"].flatMap({ Decimal(string: $0) }),
          let p1 = tips["1"].flatMap({ Decimal(string: $0) }),
          let p2 = tips["2"].flatMap({ Decimal(string: $0) }),
          let p3 = tips["3"].flatMap({ Decimal(string: $0) }),
          let p4 = tips["4"].flatMap({ Decimal(string: $0) }) else { return nil }
    let base = speed == .custom ? (custom?.base ?? maxBaseFee(for: .normal)) : maxBaseFee(for: speed)
    let tip = speed == .custom ? (custom?.priority ?? priority(for: .normal)) : priority(for: speed)
    let baseBlocks = b4 < base ? 1 : b8 < base ? 4 : b40 < base ? 8 : b120 < base ? 40 : b240 < base ? 120 : 240
    let tipBlocks = tip < p4 / 2 ? 240 : tip < p4 ? 4 : tip < p3 ? 3 : tip < p2 ? 2 : tip < p1 ? 1 : 0
    let duration = seconds * (baseBlocks + (baseBlocks < 240 ? tipBlocks : 0))
    if duration < 60 { return duration == 0 ? "< 1 sec" : "~\(duration) sec" }
    if duration < 3600 { return "~\(Int((Double(duration) / 60).rounded())) min" }
    return ">\(Int((Double(duration) / 3600).rounded())) hr"
  }
}
