// Port of src/features/transfer/components/SendAssetFormToken.js
// SendAssetFormToken: centered form minHeight 167; asset amount + max, spacer 15,
// native currency amount + max; footer contains send button and gas speed.
// SendCoinRow: icon 40, name and balance; ButtonPressAnimation.
// SendConfirmationSheet: 24px content inset, 50px icon, 19px to-row margins,
// recipient, divider, HoldToAuthorizeButton with 19px horizontal inset.
import SwiftUI
import LocalAuthentication
import UIKit

enum SendGasSpeed: String, CaseIterable {
  case normal, fast, urgent, custom
  var icon: String {
    switch self {
    case .normal: return "stopwatch"
    case .fast: return "rocket"
    case .urgent: return "siren"
    case .custom: return "gearshape"
    }
  }
}

struct SendGasSuggestions: Decodable {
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

  static func fetch(network: TransferNetwork = .mainnet) async throws -> SendGasSuggestions {
    if AppEnvironment.isTest && TransferNetwork.connectedToAnvil {
      return Self(data: Payload(currentBaseFee: "3574694345", baseFeeSuggestion: "4659422459",
        maxPriorityFeeSuggestions: .init(normal: "80328581", fast: "765220124", urgent: "1325069176"),
        baseFeeTrend: 1,
        blocksToConfirmationByBaseFee: ["4": "4385338784", "8": "4127377679", "40": "3884590757", "120": "3656085418", "240": "3441021570"],
        blocksToConfirmationByPriorityFee: ["1": "765220123", "2": "80328580", "3": "75063929", "4": "100"],
        secondsPerNewBlock: 12))
    }
    guard let base = URL(string: Env.metadataBaseURL),
          let name = TransferNetwork.chainName(network.chainID) else { throw RPCError.badResponse }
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
            let urgent = wei(legacy["fastGasPrice"]), normal >= 0, fast >= 0, urgent >= 0 else { throw RPCError.badResponse }
      let zero = Payload.Priorities(normal: "0", fast: "0", urgent: "0")
      let normalText = AmountFormatting.plainString(normal)
      return Self(data: Payload(currentBaseFee: normalText, baseFeeSuggestion: normalText,
        maxPriorityFeeSuggestions: zero, baseFeeTrend: nil, blocksToConfirmationByBaseFee: nil,
        blocksToConfirmationByPriorityFee: nil, secondsPerNewBlock: nil),
        legacyPrices: LegacyPrices(normal: normal, fast: fast, urgent: urgent))
    }
    let result = try JSONDecoder().decode(Self.self, from: bytes)
    let values = [result.data.currentBaseFee, result.data.baseFeeSuggestion, result.data.maxPriorityFeeSuggestions.normal,
                  result.data.maxPriorityFeeSuggestions.fast, result.data.maxPriorityFeeSuggestions.urgent]
    guard values.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) && Decimal(string: $0) != nil }) else { throw RPCError.badResponse }
    return result
  }

  func priority(for speed: SendGasSpeed) -> Decimal {
    let value: String
    switch speed {
    case .normal: value = data.maxPriorityFeeSuggestions.normal
    case .fast: value = data.maxPriorityFeeSuggestions.fast
    case .urgent: value = data.maxPriorityFeeSuggestions.urgent
    case .custom: value = data.maxPriorityFeeSuggestions.normal
    }
    return Decimal(string: value)!
  }
  func maxBaseFee(for speed: SendGasSpeed) -> Decimal {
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
  func maxFee(for speed: SendGasSpeed) -> Decimal { maxBaseFee(for: speed) + priority(for: speed) }
  func estimatedFee(for speed: SendGasSpeed) -> Decimal {
    isEIP1559 ? min(maxFee(for: speed), Decimal(string: data.currentBaseFee)! + priority(for: speed)) : maxFee(for: speed)
  }

  func estimatedTime(for speed: SendGasSpeed, custom: (base: Decimal, priority: Decimal)?) -> String? {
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

struct SendGasButton: View {
  let suggestions: SendGasSuggestions?
  @Binding var speed: SendGasSpeed
  let gasLimit: Int?
  let customFee: (base: Decimal, priority: Decimal)?
  let ethPrice: Double?
  let l1Fee: Decimal?
  let chainId: Int
  let networkName: String
  let speeds: [SendGasSpeed]
  let allowsCustomSettings: Bool
  let openCustom: () -> Void
  @State private var explanation: ExplainType?
  @State private var network: BackendNetwork?

  init(suggestions: SendGasSuggestions?, speed: Binding<SendGasSpeed>, gasLimit: Int?,
       customFee: (base: Decimal, priority: Decimal)?, ethPrice: Double?, l1Fee: Decimal? = 0,
       chainId: Int = 1, networkName: String = TransferNetwork.mainnet.name,
       speeds: [SendGasSpeed] = SendGasSpeed.allCases, allowsCustomSettings: Bool = true, openCustom: @escaping () -> Void) {
    self.suggestions = suggestions
    self._speed = speed
    self.gasLimit = gasLimit
    self.customFee = customFee
    self.ethPrice = ethPrice
    self.l1Fee = l1Fee
    self.chainId = chainId
    self.networkName = networkName
    self.speeds = speeds
    self.allowsCustomSettings = allowsCustomSettings
    self.openCustom = openCustom
  }

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        if let suggestions, let gasLimit, let l1Fee {
          let price = speed == .custom
            ? min((customFee?.base ?? 0) + (customFee?.priority ?? 0), (Decimal(string: suggestions.data.currentBaseFee) ?? 0) + (customFee?.priority ?? 0))
            : suggestions.estimatedFee(for: speed)
          HStack(spacing: 5) {
            if let badge = network?.icons?.badgeURL.flatMap(URL.init(string:)) {
              AsyncImage(url: badge) { image in
                image.resizable().scaledToFill()
              } placeholder: {
                Color.clear
              }
              .frame(width: 16, height: 16).clipShape(Circle())
            }
            if let ethPrice {
              Text(AmountFormatting.nativeDisplay((price * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice)))
                .font(.custom(RainbowWeight.heavy.rawValue, size: 16)).foregroundStyle(RColor.label)
            } else {
              Text(L.t("button.confirm_exchange.loading")).font(.custom(RainbowWeight.heavy.rawValue, size: 16)).foregroundStyle(RColor.label)
            }
            if let time = suggestions.estimatedTime(for: speed, custom: customFee) {
              Text(time).font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.secondary60)
            }
          }
        } else {
          Text("—").foregroundStyle(RColor.secondary60)
        }
        Button {
          if let network, let asset = network.nativeAsset {
            explanation = .gas(network: network.label, symbol: asset.symbol, icon: asset.iconURL.flatMap(URL.init(string:)))
          }
        } label: {
          HStack(spacing: 4) {
            Text(L.t("swap.gas.estimated_fee")).font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.secondary60)
            RText("􀅵", .deprecated14, weight: .bold, color: RColor.Legacy.blueGreyDark.opacity(0.25))
          }
        }
        .disabled(network?.nativeAsset == nil)
      }
      Spacer()
      Menu {
        ForEach(speeds, id: \.self) { option in
          Button {
            if option == .custom { openCustom() } else { speed = option }
          } label: {
            let range: String = {
              guard let suggestions, option != .custom || speed == .custom else { return "" }
              let maximum = option == .custom ? (customFee.map { $0.base + $0.priority } ?? 0) : suggestions.maxFee(for: option)
              let estimate = (Decimal(string: suggestions.data.currentBaseFee) ?? 0) + (option == .custom ? (customFee?.priority ?? 0) : suggestions.priority(for: option))
              let low = AmountFormatting.plainString(AmountFormatting.round(estimate / pow(10, 9), places: 0))
              let high = AmountFormatting.plainString(AmountFormatting.round(maximum / pow(10, 9), places: 0))
              return estimate > maximum ? "\(high) \(L.t("cards.gas.gwei"))" : "\(low)–\(high) \(L.t("cards.gas.gwei"))"
            }()
            Label("\(L.t("gas.speeds.\(option.rawValue)"))  \(range)", systemImage: option.icon)
          }
        }
      } label: {
        HStack(spacing: 5) {
          Text(speed == .normal ? "⏱️" : speed == .fast ? "🚀" : speed == .urgent ? "🚨" : "⚙️")
            .font(.system(size: 14))
          Text(L.t("gas.speeds.\(speed.rawValue)")).font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          RText("􀁰", .deprecated16, weight: .heavy, color: RColor.label)
        }
        .foregroundStyle(RColor.label)
        .padding(.horizontal, 7).frame(height: 30)
        .overlay(Capsule().stroke(RColor.Legacy.appleBlue, lineWidth: 2))
      }
      .disabled(suggestions == nil)
      if allowsCustomSettings {
      Button(action: openCustom) {
        RText("􀌆", .deprecated16, weight: .heavy, color: RColor.label)
          .frame(width: 36, height: 30)
          .overlay(Capsule().stroke(RColor.secondary60.opacity(0.25), lineWidth: 2))
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.8))
      .accessibilityLabel(L.t("gas.gas_settings"))
      .disabled(suggestions == nil)
      }
    }
    .task(id: chainId) {
      network = try? await BackendNetworksClient().fetchNetworks().first { $0.id == chainId }
    }
    .explainSheet(item: $explanation)
  }
}

// CustomGasState: FloatingPanel radius 38, content height 342; handle inset 6,
// FeesPanel inset 19/24/29, trend, current base fee, max base fee and miner tip inputs,
// max transaction fee, divider inset 24, speed tabs; footer 79 with fee and Done.
struct CustomGasSheet: View {
  let suggestions: SendGasSuggestions
  let gasLimit: Int?
  let ethPrice: Double?
  let l1Fee: Decimal?
  let chainId: Int
  let save: ((base: Decimal, priority: Decimal)) -> Void
  @Binding var speed: SendGasSpeed
  @State private var selectedSpeed: SendGasSpeed
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var base: String
  @State private var priority: String
  @State private var showingWarning = false
  @State private var explanation: ExplainType?
  @State private var network: BackendNetwork?
  @State private var keyboardHeight: CGFloat = 0
  // GasSpeedButton.tsx:179,489: the Done border is makeColorMoreChill(useColorForAsset(asset, fallbackColor, false, true), shadowBlack) || colors.appleBlue.
  private let asset: WalletAsset?
  private let nft: UniqueToken?
  private let fallbackColor: String?
  @State private var doneColor: Color?
  private enum FeeField: Hashable { case base, priority }
  @FocusState private var focusedFee: FeeField?

  init(suggestions: SendGasSuggestions, gasLimit: Int?, initial: (base: Decimal, priority: Decimal)?, ethPrice: Double?,
       l1Fee: Decimal? = 0, chainId: Int = 1, asset: WalletAsset? = nil, nft: UniqueToken? = nil, fallbackColor: String? = nil, speed: Binding<SendGasSpeed>, save: @escaping ((base: Decimal, priority: Decimal)) -> Void) {
    self.suggestions = suggestions
    self.gasLimit = gasLimit
    self.ethPrice = ethPrice
    self.l1Fee = l1Fee
    self.chainId = chainId
    self.asset = asset
    self.nft = nft
    self.fallbackColor = fallbackColor
    self._speed = speed
    self._selectedSpeed = State(initialValue: speed.wrappedValue)
    self.save = save
    let initialSpeed = speed.wrappedValue
    let initialBase = initialSpeed == .custom ? (initial?.base ?? suggestions.maxBaseFee(for: .urgent)) : suggestions.maxBaseFee(for: initialSpeed)
    let initialPriority = initialSpeed == .custom ? (initial?.priority ?? suggestions.priority(for: .urgent)) : suggestions.priority(for: initialSpeed)
    _base = State(initialValue: AmountFormatting.plainString(initialBase / pow(10, 9)))
    _priority = State(initialValue: AmountFormatting.plainString(initialPriority / pow(10, 9)))
  }
  @State private var editedCustom: (base: Decimal, priority: Decimal)?

  private var baseWei: Decimal? { wei(base) }
  private var priorityWei: Decimal? { wei(priority) }
  private var current: Decimal { Decimal(string: suggestions.data.currentBaseFee)! }
  private var comparisonBase: Decimal { AppEnvironment.isTest ? 100 * pow(10, 9) : current }
  private var baseWarning: String? {
    guard let baseWei, baseWei > 0, baseWei >= comparisonBase / 10 else { return L.t("gas.max_base_fee_too_low_error") }
    return baseWei < comparisonBase ? L.t("gas.lower_than_suggested") : nil
  }
  private var priorityWarning: String? {
    guard let priorityWei, priorityWei >= pow(10, 9) else { return L.t("gas.tip_too_low_error") }
    let normal = AppEnvironment.isTest ? pow(10, 9) : suggestions.priority(for: .normal)
    let urgent = AppEnvironment.isTest ? pow(10, 9) : suggestions.priority(for: .urgent)
    if priorityWei < normal { return L.t("gas.lower_than_suggested") }
    if priorityWei > urgent * 2 { return L.t("gas.higher_than_suggested") }
    return nil
  }
  private var trend: ExplainType.BaseFeeTrend {
    switch suggestions.data.baseFeeTrend {
    case -1: return .falling
    case 0: return .stable
    case 1: return .rising
    case 2: return .surging
    default: return .none
    }
  }

  // FeesPanel.tsx:550 GAS_TRENDS[...].color (features/gas/utils/gas.ts:70-96) reads `@/styles/colors`' default export,
  // which spreads the light palette once at import, so these stay light-theme values in dark mode (yellowFavorite is identical in both).
  private var trendDisplay: (String, String, Color)? {
    switch suggestions.data.baseFeeTrend {
    case -1: return ("arrow.down", L.t("gas.card.falling"), .green60)
    case 0: return ("equal", L.t("gas.card.stable"), RColor.Legacy.yellowFavorite)
    case 1: return ("arrow.up", L.t("gas.card.rising"), .orange60)
    case 2: return ("exclamationmark.triangle", L.t("gas.card.surging"), .red60)
    default: return nil
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5).padding(.top, 6)
      VStack(spacing: 16) {
        if let (_, text, color) = trendDisplay {
          Button {
            explanation = .currentBaseFee(trend: trend, value: AmountFormatting.plainString(AmountFormatting.round(current / pow(10, 9), places: 0)))
          } label: {
            RText(text, .deprecated16, weight: .heavy, color: color)
              .frame(maxWidth: .infinity, alignment: .trailing)
          }
          .padding(.bottom, 12)
        }
        HStack {
          Button {
            explanation = .currentBaseFee(trend: trend, value: AmountFormatting.plainString(AmountFormatting.round(current / pow(10, 9), places: 0)))
          } label: {
            RText(L.t("gas.current_base_fee"), .deprecated16, weight: .heavy, token: .label)
          }
          Spacer()
          RText(current < pow(10, 9) ? "< 1 \(L.t("cards.gas.gwei"))" : "\(AmountFormatting.plainString(AmountFormatting.round(current / pow(10, 9), places: 0))) \(L.t("cards.gas.gwei"))", .deprecated16, weight: .heavy, token: .label)
        }.padding(.bottom, 14)
        feeRow(L.t("gas.max_base_fee"), value: $base, warning: baseWarning, isTip: false)
        feeRow(L.t("gas.miner_tip"), value: $priority, warning: priorityWarning, isTip: true)
        HStack {
          RText(L.t("gas.max_transaction_fee"), .deprecated16, weight: .heavy, token: .label)
          Spacer()
          if let baseWei, let priorityWei, let gasLimit, let ethPrice, let l1Fee {
            RText(AmountFormatting.nativeDisplay(((baseWei + priorityWei) * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice)), .deprecated16, weight: .heavy, token: .label)
          }
        }.padding(.top, 14)
      }.padding(.horizontal, 24).padding(.top, 29)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.horizontal, 24).padding(.top, 19)
      HStack(spacing: 10) {
        ForEach(SendGasSpeed.allCases, id: \.self) { option in
          Button {
            selectSpeed(option)
          } label: {
            RText(L.t("gas.speeds.\(option.rawValue)"), .deprecated16, weight: .heavy,
                  color: option == selectedSpeed ? .white : Color.blue50.opacity(0.9))
              .padding(.horizontal, 10).frame(height: 30)
              .rainbowColorMode(RAccentColor(option == selectedSpeed ? Color.blue50 : Color.blue50.opacity(0.06)).mode)
              .background(option == selectedSpeed ? Color.blue50 : Color.blue50.opacity(0.06), in: Capsule())
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
        }
      }.padding(.top, 19).padding(.bottom, 24)
      Spacer(minLength: 0)
      }
      .frame(height: 342)
      .background(RColor.surfacePrimaryElevated, in: RoundedRectangle(cornerRadius: 38))
      HStack {
        Button {
          if let network, let asset = network.nativeAsset {
            explanation = .gas(network: network.label, symbol: asset.symbol, icon: asset.iconURL.flatMap(URL.init(string:)))
          }
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
              if let badge = network?.icons?.badgeURL.flatMap(URL.init(string:)) {
                AsyncImage(url: badge) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  Color.clear
                }
                .frame(width: 16, height: 16).clipShape(Circle())
              }
              if let baseWei, let priorityWei, let gasLimit, let ethPrice, let l1Fee {
                let estimated = min(baseWei + priorityWei, current + priorityWei)
                Text(AmountFormatting.nativeDisplay((estimated * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice)))
                  .font(.custom(RainbowWeight.heavy.rawValue, size: 16)).foregroundStyle(RColor.label)
              } else {
                Text(L.t("button.confirm_exchange.loading"))
                  .font(.custom(RainbowWeight.heavy.rawValue, size: 16)).foregroundStyle(RColor.label)
              }
              if let baseWei, let priorityWei,
                 let time = suggestions.estimatedTime(for: selectedSpeed, custom: (baseWei, priorityWei)) {
                Text(time).font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.secondary60)
              }
            }
            Text(L.t("swap.gas.estimated_fee"))
              .font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.secondary60)
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.9))
        .disabled(network?.nativeAsset == nil)
        Spacer()
        Button(L.t("button.done")) {
          if selectedSpeed == .custom && (baseWarning != nil || priorityWarning != nil) { showingWarning = true } else { apply() }
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
        .foregroundStyle(RColor.label)
        .padding(.horizontal, 10).frame(height: 30)
        .overlay(Capsule().stroke(doneColor ?? RColor.Legacy.appleBlue, lineWidth: 2))
        .buttonStyle(.pressAnimation(scaleTo: 0.8))
        .disabled(baseWei == nil || priorityWei == nil)
        .accessibilityIdentifier("gas-speed-done-button")
      }
      .padding(.horizontal, 19).padding(.top, 18).padding(.bottom, 20)
      .frame(height: 79)
      Color.clear.frame(height: keyboardHeight)
    }
    .panModalContent()
    .background(Color.clear)
    .ignoresSafeArea(.keyboard, edges: .bottom)
    .task(id: "\(asset?.id ?? nft?.id ?? "")-\(fallbackColor ?? "")-\(colorScheme == .dark)") {
      let nftFallback = nft == nil ? fallbackColor : (colorScheme == .dark ? "#1F87FF" : "#0E76FD")
      let urls = nft.map { NFTImageURLs(images: $0.images, imageCDNEnabled: remoteConfig.bool("image_cdn_enabled")) }
      let nftColor = await urls?.dominantColor()
      let imageURL = nftColor == nil ? nil : urls?.lowRes.flatMap(URL.init(string:))
      let color = await AssetColor.gasChillColor(for: asset, nftImageURL: imageURL, fallbackColor: nftFallback, isDark: colorScheme == .dark)
      if !Task.isCancelled { doneColor = color }
    }
    .task(id: chainId) {
      network = try? await BackendNetworksClient().fetchNetworks().first { $0.id == chainId }
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
      guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
      keyboardHeight = max(0, UIScreen.main.bounds.maxY - frame.minY)
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
      keyboardHeight = 0
    }
    .explainSheet(item: $explanation)
    .alert(L.t(baseWarning != nil ? "gas.alert_title_higher_max_base_fee_needed" : (priorityWarning == L.t("gas.higher_than_suggested") ? "gas.alert_title_lower_miner_tip_needed" : "gas.alert_title_higher_miner_tip_needed")), isPresented: $showingWarning) {
      Button(L.t("gas.proceed_anyway")) { apply() }
      Button(L.t(baseWarning != nil ? "gas.edit_max_bass_fee" : "gas.edit_miner_tip"), role: .cancel) {
        focusedFee = baseWarning != nil ? .base : .priority
      }
    } message: {
      Text(L.t(baseWarning != nil ? "gas.alert_message_higher_max_base_fee_needed" : (priorityWarning == L.t("gas.higher_than_suggested") ? "gas.alert_message_lower" : "gas.alert_message_higher_miner_tip_needed")))
    }
  }

  private func feeRow(_ label: String, value: Binding<String>, warning: String?, isTip: Bool) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 8) {
        Button { explanation = isTip ? .minerTip : .maxBaseFee } label: {
          RText(label, .deprecated16, weight: .heavy, token: .label)
        }
        if selectedSpeed == .custom, let warning {
          let parts = warning.split(separator: "·", maxSplits: 1).map(String.init)
          (Text(parts[0]).foregroundColor(warning == L.t(isTip ? "gas.tip_too_low_error" : "gas.max_base_fee_too_low_error") ? RColor.Legacy.red : RColor.Legacy.yellowFavorite)
           + Text(parts.count > 1 ? "·" + parts[1] : "").foregroundColor(RColor.Legacy.blueGreyDark.opacity(0.5)))
            .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
        }
      }
      Spacer()
      GasStepButton(symbol: "minus", label: "\(L.t("button.less")) \(label)") {
        adjust(value, up: false, isTip: isTip)
      }
      HStack(spacing: 4) {
        TextField("0", text: value).keyboardType(.decimalPad)
          .focused($focusedFee, equals: isTip ? .priority : .base)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          .frame(minWidth: 12, maxWidth: 80)
          .fixedSize(horizontal: true, vertical: false)
          .accessibilityLabel("\(label), \(L.t("cards.gas.gwei"))")
          .onChange(of: value.wrappedValue) { _, _ in
            if focusedFee == (isTip ? .priority : .base) { selectedSpeed = .custom }
          }
        if !AppEnvironment.isTest {
          RText(L.t("cards.gas.gwei"), .deprecated16, weight: .heavy, token: .primary)
        }
      }
      .padding(.horizontal, 12).frame(height: 40)
      .background(RColor.fill, in: RoundedRectangle(cornerRadius: 15))
      GasStepButton(symbol: "plus", label: "\(L.t("button.more")) \(label)") {
        adjust(value, up: true, isTip: isTip)
      }
    }
  }

  private func selectSpeed(_ option: SendGasSpeed) {
    focusedFee = nil
    if selectedSpeed == .custom, let baseWei, let priorityWei {
      editedCustom = (baseWei, priorityWei)
    }
    let fees = option == .custom
      ? (editedCustom ?? (suggestions.maxBaseFee(for: .urgent), suggestions.priority(for: .urgent)))
      : (suggestions.maxBaseFee(for: option), suggestions.priority(for: option))
    base = AmountFormatting.plainString(fees.0 / pow(10, 9))
    priority = AmountFormatting.plainString(fees.1 / pow(10, 9))
    selectedSpeed = option
  }

  private func adjust(_ value: Binding<String>, up: Bool, isTip: Bool) {
    let current = Decimal(string: value.wrappedValue) ?? 0
    let next: Decimal
    if isTip {
      var remainder = current
      var whole = Decimal()
      NSDecimalRound(&whole, &remainder, 0, .down)
      let fraction = AmountFormatting.round(current - whole, places: 2)
      let difference = up ? (fraction > Decimal(string: "0.85")! ? 2 - fraction : 1 - fraction)
                          : (fraction < Decimal(string: "0.15")! ? 1 + fraction : fraction)
      next = AmountFormatting.round(current + (up ? difference : -difference), places: 2)
    } else {
      next = AmountFormatting.round(current + (up ? 3 : -3), places: 0)
    }
    guard next >= 0 else { return }
    selectedSpeed = .custom
    value.wrappedValue = AmountFormatting.plainString(next)
  }

  private func wei(_ text: String) -> Decimal? {
    guard !text.isEmpty, text.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
          text.filter({ $0 == "." }).count <= 1, let value = Decimal(string: text), value >= 0 else { return nil }
    var result = value * pow(10, 9)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &result, 0, .down)
    return rounded == result ? result : nil
  }

  private func apply() {
    guard let baseWei, let priorityWei else { return }
    if selectedSpeed == .custom { save((baseWei, priorityWei)) }
    speed = selectedSpeed
    dismiss()
  }
}

private struct GasStepButton: View {
  let symbol: String
  let label: String
  let action: () -> Void
  @State private var repeatTask: Task<Void, Never>?
  @State private var repeated = false

  var body: some View {
    Button {
      if !repeated { action() }
      repeated = false
    } label: {
      Image(systemName: symbol)
        .font(.system(size: 16, weight: .heavy))
        .frame(width: 30, height: 40)
        .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.75))
    .accessibilityLabel(label)
    .simultaneousGesture(
      LongPressGesture(minimumDuration: 0.2)
        .onEnded { _ in
          repeated = true
          action()
          repeatTask = Task { @MainActor in
            while !Task.isCancelled {
              try? await Task.sleep(for: .milliseconds(69))
              guard !Task.isCancelled else { break }
              action()
            }
          }
        }
        .sequenced(before: DragGesture(minimumDistance: 0))
        .onEnded { _ in repeatTask?.cancel(); repeatTask = nil }
    )
    .onDisappear { repeatTask?.cancel() }
  }
}

struct SendAssetRow: View {
  let asset: WalletAsset
  let action: () -> Void

  private var bubbleValue: String {
    let display = asset.nativeDisplay
    let integer = display.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)[0]
    let digits = integer.filter { $0.isASCII && $0.isNumber }
    guard let value = Decimal(string: String(digits)), value > 100 else { return display }
    return display.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: nil, size: 40, chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
        VStack(alignment: .leading, spacing: 10) {
          RText(asset.name, .deprecated16, weight: .regular, token: .label)
          RText(asset.balanceDisplay, .deprecated14, weight: .regular, token: .secondary60)
        }
        Spacer()
        RText(bubbleValue, .deprecated16, weight: .bold, token: .secondary60)
          .padding(.horizontal, 10).frame(height: 30)
          .background(RColor.fill, in: Capsule())
      }
      .frame(minHeight: 59)
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
  }
}

struct SendConfirmation: View {
  let asset: WalletAsset?
  let nft: UniqueToken?
  let nftChainId: Int?
  let nftBadgeURL: URL?
  let amount: String
  let recipient: String
  let recipientAddress: String
  let from: String
  let fromAddress: String
  let isOwnWallet: Bool
  let fee: String
  let sending: Bool
  let networkName: String
  var insufficientGas = false
  var ensAvailableOptions: Set<ENSTransferOption> = []
  @Binding var ensOptions: Set<ENSTransferOption>
  var ensEstimating = false
  var isENS = false
  var ensGasContent: AnyView?
  let send: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @State private var shimmer = false
  @State private var biometry: LABiometryType = .none
  @State private var explanation: ExplainType?
  @State private var interactionCounts: (total: Int, chain: Int)?
  @State private var recipientAvatarURL: URL?
  @State private var contacts = ContactsStore.shared
  @AppStorage("experimental.ENS Profiles") private var profilesEnabled = true
  @State private var historyLoading = false
  @State private var supportsNetwork = false
  @State private var tokenColor: Color = RColor.Legacy.blueGreyDark
  @State private var networks = (try? BackendNetworksClient.bundledNetworks()) ?? []

  private var isL2: Bool {
    chainId != 1 && !(networks.first { $0.id == chainId }?.testnet ?? false)
  }

  private var requiresNetworkCheck: Bool {
    isL2 && !isOwnWallet && (interactionCounts?.chain ?? 0) < 3
  }

  private var canSend: Bool { !sending && !ensEstimating && !insufficientGas && (!requiresNetworkCheck || supportsNetwork) }
  private var tapToSend: Bool { biometry == .none || biometry == .faceID }
  private var sendLabel: String {
    if requiresNetworkCheck && !supportsNetwork { return "􀄨 " + L.t("wallet.transaction.complete_check") }
    if insufficientGas { return L.t("button.confirm_exchange.insufficient_funds") }
    return tapToSend ? L.t("button.hold_to_send").replacingOccurrences(of: L.t("button.hold_to_authorize.hold_keyword"), with: L.t("button.hold_to_authorize.tap_keyword")) : L.t("button.hold_to_send")
  }
  private var chainId: Int { asset?.chainId ?? nftChainId ?? 0 }
  private var badgeURL: URL? { asset?.chainBadgeURL ?? nftBadgeURL }
  private var chainName: String { asset?.chainName ?? networkName }
  private var recipientWallet: Account? {
    app.wallets.first { $0.address.caseInsensitiveCompare(recipientAddress) == .orderedSame }
  }
  private var recipientContact: Contact? { contacts.contact(for: recipientAddress) }
  private var recipientImage: URL? { (profilesEnabled ? recipientAvatarURL : nil) ?? recipientWallet?.avatarURL }
  private var recipientEmoji: String {
    if let first = recipientWallet?.label?.first,
       first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x7f) || $0.value == 0x20e3 }) {
      return String(first)
    }
    return AccountProfile.addressHashedEmoji(recipientAddress)
  }
  private var recipientColor: Color {
    let index = recipientWallet?.colorIndex ?? recipientContact?.colorIndex ?? AccountProfile.addressHashedColorIndex(recipientAddress)
    return RColor.avatarPalette[index % RColor.avatarPalette.count]
  }


  // SendConfirmationSheet.tsx:352-356: useColorForAsset(asset), overridden by colors.appleBlue for NFTs.
  private var assetColor: Color { asset == nil ? RColor.Legacy.appleBlue : tokenColor }

  init(asset: WalletAsset, amount: String, recipient: String, recipientAddress: String, from: String, fromAddress: String, isOwnWallet: Bool, fee: String, sending: Bool, networkName: String, gasContent: AnyView? = nil, gasEstimating: Bool = false, send: @escaping () -> Void) {
    self.asset = asset
    self.nft = nil
    self.nftChainId = nil
    self.nftBadgeURL = nil
    self.amount = amount
    self.recipient = recipient
    self.recipientAddress = recipientAddress
    self.from = from
    self.fromAddress = fromAddress
    self.isOwnWallet = isOwnWallet
    self.fee = fee
    self.sending = sending
    self.networkName = networkName
    self.send = send
    self.ensGasContent = gasContent
    self.ensEstimating = gasEstimating
    self._ensOptions = .constant([])
  }

  init(nft: UniqueToken, chainId: Int, badgeURL: URL?, recipient: String, recipientAddress: String, from: String, fromAddress: String, isOwnWallet: Bool, fee: String, insufficientGas: Bool = false, sending: Bool, networkName: String, ensAvailableOptions: Set<ENSTransferOption> = [], ensOptions: Binding<Set<ENSTransferOption>> = .constant([]), ensEstimating: Bool = false, isENS: Bool = false, ensGasContent: AnyView? = nil, send: @escaping () -> Void) {
    self.asset = nil
    self.nft = nft
    self.nftChainId = chainId
    self.nftBadgeURL = badgeURL
    self.amount = ""
    self.recipient = recipient
    self.recipientAddress = recipientAddress
    self.from = from
    self.fromAddress = fromAddress
    self.isOwnWallet = isOwnWallet
    self.fee = fee
    self.insufficientGas = insufficientGas
    self.sending = sending
    self.networkName = networkName
    self.send = send
    self.ensAvailableOptions = ensAvailableOptions
    self._ensOptions = ensOptions
    self.ensEstimating = ensEstimating
    self.isENS = isENS
    self.ensGasContent = ensGasContent
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(L.t("wallet.transaction.sending_title"))
        .font(.custom(RainbowWeight.heavy.rawValue, size: 18))
        .tracking(0.5)
        .foregroundStyle(RColor.label)
        .frame(maxWidth: .infinity).padding(.top, 17)
      HStack {
        if let asset {
          VStack(alignment: .leading, spacing: 12) {
            if let price = asset.priceUSD, let value = Decimal(string: amount) {
              RText(AmountFormatting.nativeDisplay(value * Decimal(price)), .heading26, weight: .heavy, token: .label)
            }
            RText("\(amount) \(asset.symbol)", .deprecated16, weight: .heavy, color: assetColor)
          }
          Spacer()
          RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: nil, size: 50, chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
        } else if let nft {
          VStack(alignment: .leading, spacing: 12) {
            RText(nft.name ?? "", .heading26, weight: .heavy, numberOfLines: 1)
            if let name = nft.name { RText(name, .deprecated16, weight: .bold, token: .secondary60) }
          }
          Spacer()
          NFTArtworkImage(uri: nft.images.lowResUrl ?? nft.images.highResUrl) { $0.resizable().scaledToFill() } placeholder: { _ in RColor.fill }
            .frame(width: 50, height: 50).clipShape(RoundedRectangle(cornerRadius: 12))
        }
      }.padding(.top, 24)
      HStack {
        RText(L.t("account.tx_to_lowercase"), .deprecated16, weight: .heavy, token: .secondary60)
          .padding(.horizontal, 10).frame(height: 30).background(RColor.fill, in: Capsule())
        Spacer()
        VStack(spacing: -13) {
          RText("􀆈", .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.15))
          RText("􀆈", .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.09))
        }
        .frame(width: 50, height: 34.5)
      }.padding(.vertical, 19)
      HStack {
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 4) {
            RText(AddressValidation.looksLikeAddress(recipient) ? AccountProfile.abbreviateAddress(recipient, truncationLength: 4, firstSectionLength: 8) : recipient, .heading26, weight: .heavy, token: .label, numberOfLines: 1)
            Menu {
              if let explorer = networks.first(where: { $0.id == chainId })?.defaultExplorer,
                 let base = explorer.url,
                 let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + recipientAddress) {
                Button(L.t("wallet.action.view_on", ["blockExplorerName": explorer.label ?? ""])) { openURL(url) }
              }
              Button(L.t("wallet.copy_address")) { UIPasteboard.general.string = recipientAddress }
            } label: {
              RText("\u{100361}", .title20, weight: .heavy, color: RColor.Legacy.blueGreyDark.opacity(colorScheme == .dark ? 0.5 : 0.6))
            }
            .accessibilityLabel(L.t("wallet.copy_address"))
          }
          if isOwnWallet {
            RText(L.t("wallet.transaction.you_own_this_wallet"), .deprecated16, weight: .bold, token: .secondary60)
          } else if historyLoading {
            Skeleton { FakeText(width: 140, height: 18) }.frame(width: 140, height: 18)
          } else if let counts = interactionCounts {
            RText(counts.total == 0 ? L.t("wallet.transaction.first_time_send") : L.t(counts.total == 1 ? "wallet.transaction.previous_send" : "wallet.transaction.previous_sends", ["number": counts.total]),
                  .deprecated16, weight: .bold, token: .secondary60)
          }
        }
        Spacer()
        if let recipientImage {
          ENSAvatarCircle(url: recipientImage, size: 50)
        } else {
          Text(recipientEmoji)
            .frame(width: 50, height: 50)
            .background(recipientColor, in: Circle())
        }
      }
      // SendConfirmationSheet.tsx:590 specifies a zero-inset divider.
      .padding(.bottom, 30)
      RDivider(inset: EdgeInsets(), color: RColor.Legacy.rowDividerExtraLight)
        .padding(.bottom, 24)
      if isL2 {
        Button {
          explanation = .network(name: chainName, icon: badgeURL)
        } label: {
          HStack(spacing: 8) {
            AsyncImage(url: badgeURL) { image in image.resizable().scaledToFit() } placeholder: { Circle().fill(RColor.fill) }
              .frame(width: 20, height: 20)
            Text(L.t("expanded_state.asset.l2_disclaimer_send", ["network": chainName]))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 14))
              .foregroundStyle(RColor.secondary80)
              .frame(maxWidth: .infinity, alignment: .leading)
            RText("􀅵", .deprecated14, weight: .heavy, color: RColor.Legacy.blueGreyDark.opacity(0.3))
          }
          .padding(10).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.95))
        .padding(.bottom, 30)
      }
      if !ensAvailableOptions.isEmpty {
        Button { explanation = .ensConfiguration } label: {
          HStack {
            Text("􀅵")
            RText(L.t("wallet.transaction.ens_configuration_options"), .sub15, weight: .bold, token: .secondary80)
            Spacer()
            RText("􀅵", .deprecated14, weight: .heavy, token: .secondary60)
          }.padding(10).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.95))
        .padding(.bottom, 19)
        VStack(alignment: .leading, spacing: 16) {
          ForEach(ENSTransferOption.allCases.filter { ensAvailableOptions.contains($0) }) { option in
            Button {
              if ensOptions.contains(option) { ensOptions.remove(option) } else { ensOptions.insert(option) }
            } label: {
              HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 7)
                  .fill(ensOptions.contains(option) ? assetColor : .clear)
                  .frame(width: 20, height: 20)
                  .overlay(RoundedRectangle(cornerRadius: 7).stroke(ensOptions.contains(option) ? assetColor : RColor.secondary60, lineWidth: 2))
                  .overlay {
                    if ensOptions.contains(option) {
                      RText("􀆅", RainbowType(size: 12, lineHeight: 14, tracking: 0.6, weight: .bold), weight: .bold, color: .white)
                    }
                  }
                RText(option.label, .sub15, weight: .bold, token: .secondary80)
                Spacer()
              }.contentShape(Rectangle()).frame(minHeight: 44)
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.925))
            .accessibilityIdentifier(option.rawValue)
            .accessibilityAddTraits(ensOptions.contains(option) ? .isSelected : [])
          }
        }
        .padding(.bottom, 24)
      }
      if isENS {
        HStack {
          RText(L.t("gas.network_fee"), .sub15, weight: .bold, token: .secondary60)
          Spacer()
          if ensEstimating {
            ProgressView()
          } else {
            RText("\(fee) ETH", .sub15, weight: .bold, token: .secondary60)
          }
        }
        .padding(.bottom, 24)
      }
      if requiresNetworkCheck {
        Button { supportsNetwork.toggle() } label: {
          HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 7)
              .fill(supportsNetwork ? assetColor : .clear)
              .frame(width: 20, height: 20)
              .overlay(RoundedRectangle(cornerRadius: 7).stroke(supportsNetwork ? assetColor : RColor.secondary60, lineWidth: 2))
              .overlay { if supportsNetwork { RText("􀆅", RainbowType(size: 12, lineHeight: 14, tracking: 0.6, weight: .bold), weight: .bold, color: .white).padding(.leading, 1) } }
            RText(L.t("wallet.transaction.checkboxes.has_a_wallet_that_supports", ["networkName": networkName]), .sub15, weight: .bold,
                  resolvedColor: { [self] mode, contextAccent in supportsNetwork ? assetColor : RForeground.secondary80.resolve(mode: mode, accent: contextAccent) })
            Spacer()
          }.contentShape(Rectangle()).frame(minHeight: 44)
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.925))
        .accessibilityAddTraits(supportsNetwork ? .isSelected : [])
        .padding(.bottom, 24)
      }
      sendButton
      if isENS, let ensGasContent { ensGasContent.padding(.top, 19) }
    }
    .padding(.horizontal, 24)
    .padding(.bottom, bottomInset + 19)
    .fixedSize(horizontal: false, vertical: true)
    .panModalContent()
    .background(RColor.surfacePrimary)
    .explainSheet(item: $explanation)
    .task { await loadInteractionHistory() }
    .task {
      if let refreshed = try? await BackendNetworksClient().fetchNetworks() { networks = refreshed }
    }
    .task(id: recipientAddress) {
      let name = recipientContact?.ens ?? recipientWallet?.ens ?? recipient
      guard profilesEnabled, AddressValidation.getNameService(name) == .ens else { recipientAvatarURL = nil; return }
      let resolver = EnsResolver()
      guard let record = try? await resolver.text(forName: name, key: "avatar") else { return }
      recipientAvatarURL = try? await resolver.imageURL(record: record)
    }
    .task(id: "\(asset?.id ?? "")|\(colorScheme)") {
      if let asset {
        let color = await AssetColor.color(for: asset, isDark: colorScheme == .dark)
        if !Task.isCancelled { tokenColor = color }
      }
    }
  }
  @MainActor private func loadInteractionHistory() async {
    guard !isOwnWallet, !fromAddress.isEmpty else { return }
    historyLoading = true
    defer { historyLoading = false }
    do {
      struct NetworksResponse: Decodable {
        struct Payload: Decodable {
          struct Network: Decodable {
            struct Services: Decodable {
              struct Addys: Decodable { let interactionsWith: Bool }
              let addys: Addys
            }
            let id: LossyInt
            let enabledServices: Services
          }
          let networks: [Network]
        }
        let data: Payload
      }
      struct InteractionsResponse: Decodable {
        struct Metadata: Decodable { let status: String }
        struct Payload: Decodable {
          struct Transaction: Decodable { let chain_id: LossyInt }
          let transactions: [Transaction]
        }
        let meta: Metadata
        let payload: Payload
      }
      guard let metadataURL = URL(string: Env.metadataBaseURL + "/v1/graph") else { throw RPCError.badResponse }
      var metadataRequest = URLRequest(url: metadataURL)
      metadataRequest.httpMethod = "POST"
      metadataRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
      metadataRequest.httpBody = try JSONSerialization.data(withJSONObject: [
        "query": "query getNetworks($device: Device!, $includeTestnets: Boolean!) { networks(device: $device, includeTestnets: $includeTestnets) { id enabledServices { addys { interactionsWith } } } }",
        "variables": ["device": "APP", "includeTestnets": true],
      ])
      let (metadataData, metadataResponse) = try await URLSession.shared.data(for: metadataRequest)
      guard let metadataHTTP = metadataResponse as? HTTPURLResponse, (200..<300).contains(metadataHTTP.statusCode) else { throw RPCError.badResponse }
      let networks = try JSONDecoder().decode(NetworksResponse.self, from: metadataData).data.networks
      let chainIds = networks.filter { $0.enabledServices.addys.interactionsWith }.map { String($0.id.value) }
      guard !chainIds.isEmpty,
            var components = URLComponents(string: Env.addysBaseURL + "/" + chainIds.joined(separator: ",") + "/" + fromAddress.lowercased() + "/transactions") else { throw RPCError.badResponse }
      components.queryItems = [URLQueryItem(name: "currency", value: NativeCurrency.selected.code.lowercased()), URLQueryItem(name: "interactions_with", value: recipientAddress)]
      guard let url = components.url else { throw RPCError.badResponse }
      var request = URLRequest(url: url, timeoutInterval: 20)
      request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw RPCError.badResponse }
      let interactions = try JSONDecoder().decode(InteractionsResponse.self, from: data)
      guard interactions.meta.status == "ok" else { throw RPCError.badResponse }
      let total = interactions.payload.transactions.count
      let chain = interactions.payload.transactions.filter { $0.chain_id.value == chainId }.count
      guard !Task.isCancelled else { return }
      interactionCounts = (total, chain)
    } catch {
      if !Task.isCancelled { interactionCounts = nil }
    }
  }

  // Extracted to keep SendConfirmation.body within the type checker's budget.
  private var sendButton: some View {
      ZStack(alignment: .leading) {
        // SendButton.js:22-29,36-51; HoldToAuthorizeButtonContent.tsx:66-68,239-252.
        Capsule().fill(assetColor)
        Circle().trim(from: 0, to: progress)
          .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
          .frame(width: 31, height: 31).rotationEffect(.degrees(-90)).padding(.leading, 15)
          .opacity(Double(min(1, progress * 4)))
          .scaleEffect(0.85 + 0.15 * max(0, min(1, (progress - 0.3) / 0.7)))
        HStack(spacing: 6) {
          if canSend && biometry != .none {
            RText(biometry == .touchID ? "\u{1007D2}" : "\u{1003BD}", .title20, weight: .heavy, color: .white)
          }
          Text(sending ? L.t("wallet.transaction.sending_title") + "…" : sendLabel)
            .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
        }
        .foregroundStyle(Color.white).frame(maxWidth: .infinity)
        if !AppEnvironment.isTest {
          GeometryReader { geometry in
            LinearGradient(colors: [.clear, .white.opacity(0.2), .clear], startPoint: .trailing, endPoint: .leading)
              .offset(x: geometry.size.width * (shimmer ? 1.5 : -1.5))
          }
          .clipShape(Capsule())
          .allowsHitTesting(false)
        }
      }
      .frame(height: 56)
      .rainbowShadow([
        ShadowLayer(x: 0, y: 10, blur: 30, color: RColor.Legacy.shadow, opacity: 0.2),
        ShadowLayer(x: 0, y: 5, blur: 15, color: colorScheme == .dark ? RColor.Legacy.shadow : assetColor, opacity: 0.4),
      ])
      .onAppear {
        let context = LAContext()
        biometry = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) ? context.biometryType : .none
        guard !AppEnvironment.isTest else { return }
        withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
          shimmer = true
        }
      }
      .scaleEffect(pressing ? 0.97 : 1)
      .contentShape(Capsule())
      .onTapGesture {
        guard tapToSend, canSend else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        send()
      }
      .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30, pressing: { down in
        guard !tapToSend, canSend else { return }
        withAnimation(.linear(duration: down ? 0.5 : 0.15)) {
          pressing = down
          progress = down ? 1 : 0
        }
      }, perform: {
        guard !tapToSend, canSend else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        send()
      })
      .accessibilityAddTraits(.isButton)
      .accessibilityIdentifier("send-confirmation-button")
      .accessibilityLabel(sendLabel)
      .accessibilityAction { if canSend { send() } }
      .padding(.horizontal, -5)
  }
}
