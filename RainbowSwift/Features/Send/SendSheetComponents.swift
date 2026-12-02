// Port of src/features/transfer/components/SendAssetFormToken.js
import SwiftUI
import LocalAuthentication
import UIKit


enum SendAssetColor {
  static func rgb(for asset: WalletAsset?, fallbackColor: String? = nil, isDark: Bool) async -> RGB {
    if isDark, asset?.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "eth" {
      return RGB(31, 135, 255).darkAdjusted
    }
    return await AssetColor.rgb(for: asset, fallbackColor: fallbackColor, isDark: isDark)
  }

  static func gasChillColor(for asset: WalletAsset?, nftImageURL: URL?, fallbackColor: String?, isDark: Bool) async -> Color {
    let nftFallback: String?
    if let nftImageURL {
      nftFallback = await AssetColor.persistentRGB(imageURL: nftImageURL)?.hex
    } else {
      nftFallback = nil
    }
    return await rgb(for: asset, fallbackColor: nftFallback ?? fallbackColor, isDark: isDark)
      .chilled(background: RGB(0, 0, 0)).color
  }
}

struct SendGasButton: View {
  let suggestions: GasSuggestions?
  @Binding var speed: GasSpeed
  let gasLimit: Int?
  let customFee: (base: Decimal, priority: Decimal)?
  let ethPrice: Double?
  let l1Fee: Decimal?
  let chainId: Int
  let accentColor: Color
  let speeds: [GasSpeed]
  let allowsCustomSettings: Bool
  let openCustom: () -> Void
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var explanation: ExplainContent?
  @State private var network: BackendNetwork?

  // features/gas/utils/gas.ts:24-31 maps each speed to bundled artwork.
  private static func iconName(for speed: GasSpeed) -> String {
    switch speed {
    case .normal: "stopwatch"
    case .fast: "rocket"
    case .urgent: "policeCarLight"
    case .custom: "gear"
    }
  }

  init(suggestions: GasSuggestions?, speed: Binding<GasSpeed>, gasLimit: Int?,
       customFee: (base: Decimal, priority: Decimal)?, ethPrice: Double?, l1Fee: Decimal? = 0,
       chainId: Int = 1, accentColor: Color = RColor.Legacy.appleBlue,
       speeds: [GasSpeed] = GasSpeed.allCases, allowsCustomSettings: Bool = true, openCustom: @escaping () -> Void) {
    self.suggestions = suggestions
    self._speed = speed
    self.gasLimit = gasLimit
    self.customFee = customFee
    self.ethPrice = ethPrice
    self.l1Fee = l1Fee
    self.chainId = chainId
    self.accentColor = accentColor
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
              Text(AmountFormatting.nativeDisplay((price * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice), currency: currency))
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
              let places = chainId != 1 && !(network?.testnet ?? false) ? 4 : 0
              let low = AmountFormatting.plainString(AmountFormatting.round(estimate / pow(10, 9), places: places))
              let high = AmountFormatting.plainString(AmountFormatting.round(maximum / pow(10, 9), places: places))
              return estimate > maximum ? "\(high) \(L.t("cards.gas.gwei"))" : "\(low)–\(high) \(L.t("cards.gas.gwei"))"
            }()
            // GasSpeedButton.tsx:328-349 presents the range as a separate discoverability title.
            Text(L.t("gas.speeds.\(option.rawValue)"))
            if !range.isEmpty { Text(range) }
            Image(Self.iconName(for: option)).renderingMode(.original)
          }
        }
      } label: {
        HStack(spacing: 5) {
          Image(Self.iconName(for: speed)).resizable().renderingMode(.original)
            .frame(width: 16, height: 16)
          Text(L.t("gas.speeds.\(speed.rawValue)")).font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          RText("􀁰", .deprecated16, weight: .heavy, color: RColor.label)
        }
        .foregroundStyle(RColor.label)
        .padding(.horizontal, 7).frame(height: 30)
        .overlay(Capsule().stroke(accentColor, lineWidth: 2))
      }
      .disabled(suggestions == nil || speeds.count <= 1)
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
      // RN features/network/stores/backendNetworksStore.ts:118-136 retains bundled network data on refresh failure.
      network = try? await BackendNetworksClient().fetchNetworks().first { $0.id == chainId }
    }
    .explainSheet(item: $explanation)
  }
}

struct CustomGasSheet: View {
  let suggestions: GasSuggestions
  let gasLimit: Int?
  let ethPrice: Double?
  let l1Fee: Decimal?
  let chainId: Int
  let save: ((base: Decimal, priority: Decimal)) -> Void
  @Binding var speed: GasSpeed
  @State private var selectedSpeed: GasSpeed
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var base: String
  @State private var priority: String
  @State private var showingWarning = false
  @State private var explanation: ExplainContent?
  @State private var network: BackendNetwork?
  // GasSpeedButton.tsx:179,489: the Done border is makeColorMoreChill(useColorForAsset(asset, fallbackColor, false, true), shadowBlack) || colors.appleBlue.
  private let asset: WalletAsset?
  private let nft: UniqueToken?
  private let fallbackColor: String?
  @State private var doneColor: Color?
  private enum FeeField: Hashable { case base, priority }
  @FocusState private var focusedFee: FeeField?

  init(suggestions: GasSuggestions, gasLimit: Int?, initial: (base: Decimal, priority: Decimal)?, ethPrice: Double?,
       l1Fee: Decimal? = 0, chainId: Int = 1, asset: WalletAsset? = nil, nft: UniqueToken? = nil, fallbackColor: String? = nil, speed: Binding<GasSpeed>, save: @escaping ((base: Decimal, priority: Decimal)) -> Void) {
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
  // gasFees.ts:31 and FeesPanel.tsx:379-421 define RN test comparators.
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
  private var trend: ExplainContent.BaseFeeTrend {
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
            RText(AmountFormatting.nativeDisplay(((baseWei + priorityWei) * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice), currency: currency), .deprecated16, weight: .heavy, token: .label)
          }
        }.padding(.top, 14)
      }.padding(.horizontal, 24).padding(.top, 29)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.horizontal, 24).padding(.top, 19)
      HStack(spacing: 10) {
        ForEach(GasSpeed.allCases, id: \.self) { option in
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
                Text(AmountFormatting.nativeDisplay((estimated * Decimal(gasLimit) + l1Fee) / pow(10, 18) * Decimal(ethPrice), currency: currency))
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
    }
    .panModalContent()
    .background(Color.clear)
    .ignoresSafeArea(.keyboard, edges: .bottom)
    .task(id: "\(asset?.id ?? nft?.id ?? "")-\(fallbackColor ?? "")-\(colorScheme == .dark)") {
      let action = colorScheme == .dark ? RColor.Values.action.dark : RColor.Values.action.light
      let nftFallback = nft == nil ? fallbackColor : String(format: "#%06X", action)
      let urls = nft.map { NFTImageURLs(images: $0.images, imageCDNEnabled: remoteConfig.bool("image_cdn_enabled")) }
      let nftColor = await urls?.dominantColor()
      let imageURL = nftColor == nil ? nil : urls?.lowRes.flatMap(URL.init(string:))
      let color = await SendAssetColor.gasChillColor(for: asset, nftImageURL: imageURL, fallbackColor: nftFallback, isDark: colorScheme == .dark)
      if !Task.isCancelled { doneColor = color }
    }
    .task(id: chainId) {
      // RN features/network/stores/backendNetworksStore.ts:118-136 retains bundled network data on refresh failure.
      network = try? await BackendNetworksClient().fetchNetworks().first { $0.id == chainId }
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
        // GweiInputPill.tsx:100 hides the unit in RN test mode.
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

  private func selectSpeed(_ option: GasSpeed) {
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
              // RN components/FeesGweiInput.tsx:15.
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
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }

  private var bubbleValue: String {
    let display = AmountFormatting.nativeDisplay(asset.nativeValue, currency: currency)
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
  let fromAddress: String
  let isOwnWallet: Bool
  let fee: String
  let sending: Bool
  let networkName: String
  let prefetchedAvatarURL: URL?
  var gasEstimating = false
  var insufficientGas = false
  var detailsContent: AnyView?
  var footerContent: AnyView?
  let send: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @State private var shimmer = false
  private enum Biometry { case none, face, touch, passcode }
  @State private var biometry: Biometry = .none
  @State private var explanation: ExplainContent?
  private enum InteractionHistory {
    case loading
    case loaded(total: Int, chain: Int)
  }
  @State private var interactionHistory: InteractionHistory = .loading
  @State private var recipientAvatarURL: URL?
  @State private var contacts = ContactsStore.shared
  @AppStorage(.experimental(.profiles)) private var profilesEnabled: Bool
  @State private var supportsNetwork = false
  @State private var tokenColor: Color = RColor.Legacy.blueGreyDark
  @State private var networks = BackendNetworksStore.currentNetworks

  private var isL2: Bool {
    chainId != 1 && !(networks.first { $0.id == chainId }?.testnet ?? false)
  }

  private var requiresNetworkCheck: Bool {
    guard isL2 && !isOwnWallet else { return false }
    if case let .loaded(_, chain) = interactionHistory { return chain < 3 }
    // SendConfirmationSheet.tsx:358 treats unavailable interaction counts as requiring the check.
    return true
  }

  private var canSend: Bool { !sending && !gasEstimating && !insufficientGas && (!requiresNetworkCheck || supportsNetwork) }
  // HoldToAuthorizeButton.tsx:22-35 uses tap for Touch ID and passcode, hold for Face ID or none.
  private var tapToSend: Bool { biometry == .touch || biometry == .passcode }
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
  private var recipientImage: URL? {
    (profilesEnabled ? (prefetchedAvatarURL ?? recipientAvatarURL) : nil) ?? recipientWallet?.avatarURL
  }
  private var recipientEmoji: String {
    if let emoji = ProfileNickname.firstEmoji(recipientWallet?.label ?? "") { return emoji }
    if let emoji = ProfileNickname.firstEmoji(recipientContact?.nickname ?? "") { return emoji }
    return AccountProfile.addressHashedEmoji(recipientAddress)
  }
  private var recipientColor: Color {
    let index = recipientWallet?.colorIndex ?? recipientContact?.colorIndex ?? AccountProfile.addressHashedColorIndex(recipientAddress)
    return RColor.avatarPalette[index % RColor.avatarPalette.count]
  }


  // SendConfirmationSheet.tsx:352-356: useColorForAsset(asset), overridden by colors.appleBlue for NFTs.
  private var assetColor: Color { asset == nil ? RColor.Legacy.appleBlue : tokenColor }

  init(asset: WalletAsset, amount: String, recipient: String, recipientAddress: String, fromAddress: String, isOwnWallet: Bool, fee: String, sending: Bool, networkName: String, prefetchedAvatarURL: URL? = nil, gasEstimating: Bool = false, send: @escaping () -> Void) {
    self.asset = asset
    self.nft = nil
    self.nftChainId = nil
    self.nftBadgeURL = nil
    self.amount = amount
    self.recipient = recipient
    self.recipientAddress = recipientAddress
    self.fromAddress = fromAddress
    self.isOwnWallet = isOwnWallet
    self.fee = fee
    self.sending = sending
    self.networkName = networkName
    self.prefetchedAvatarURL = prefetchedAvatarURL
    self.send = send
    self.gasEstimating = gasEstimating
  }

  init(nft: UniqueToken, chainId: Int, badgeURL: URL?, recipient: String, recipientAddress: String, fromAddress: String, isOwnWallet: Bool, fee: String, insufficientGas: Bool = false, sending: Bool, networkName: String, gasEstimating: Bool = false, detailsContent: AnyView? = nil, footerContent: AnyView? = nil, send: @escaping () -> Void) {
    self.asset = nil
    self.nft = nft
    self.nftChainId = chainId
    self.nftBadgeURL = badgeURL
    self.amount = ""
    self.recipient = recipient
    self.recipientAddress = recipientAddress
    self.fromAddress = fromAddress
    self.isOwnWallet = isOwnWallet
    self.fee = fee
    self.insufficientGas = insufficientGas
    self.sending = sending
    self.networkName = networkName
    self.prefetchedAvatarURL = nil
    self.send = send
    self.gasEstimating = gasEstimating
    self.detailsContent = detailsContent
    self.footerContent = footerContent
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
              RText(AmountFormatting.nativeDisplay(value * Decimal(price), currency: currency), .heading26, weight: .heavy, token: .label)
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
        // SendConfirmationSheet.tsx:169-186 overlays two offset chevrons.
        ZStack(alignment: .top) {
          RText("􀆈", .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.15))
          RText("􀆈", .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.09))
            .offset(y: 11)
        }
        // SendConfirmationSheet.tsx:172,522-540 positions the 34.5pt chevrons in a 30pt row.
        .frame(width: 50, height: 30, alignment: .top)
      }.padding(.vertical, 19)
      HStack {
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 4) {
            RText(AddressValidation.looksLikeAddress(recipient) ? AccountProfile.abbreviateAddress(recipient, truncationLength: 4, firstSectionLength: 8) : recipient, .heading26, weight: .heavy, token: .label, numberOfLines: 1)
            // ContactRowInfoButton.js:77-108 always includes the explorer action.
            NativeContextMenu(title: AddressValidation.looksLikeAddress(recipient) ? AccountProfile.abbreviateAddress(recipient, truncationLength: 4, firstSectionLength: 8) : recipient,
                              primaryAction: true, actions: {
              let explorer = networks.first(where: { $0.id == chainId })?.defaultExplorer
              var actions: [UIMenuElement] = [
                UIAction(title: L.t("wallet.action.view_on", ["blockExplorerName": explorer?.label ?? "Etherscan"]), image: UIImage(systemName: "link")) { _ in
                  if let base = explorer?.url, let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + recipientAddress) {
                    openURL(url)
                  }
                }
              ]
              let copy = UIAction(title: L.t("wallet.copy_address"), image: UIImage(systemName: "doc.on.doc")) { _ in UIPasteboard.general.string = recipientAddress }
              copy.discoverabilityTitle = AccountProfile.abbreviateAddress(recipientAddress, truncationLength: 4, firstSectionLength: 4)
              actions.append(copy)
              return actions
            }) {
              RText("\u{100361}", .title20, weight: .heavy, color: RColor.Legacy.blueGreyDark.opacity(colorScheme == .dark ? 0.5 : 0.6))
            }
          }
          if isOwnWallet {
            RText(L.t("wallet.transaction.you_own_this_wallet"), .deprecated16, weight: .bold, token: .secondary60)
              .frame(height: 18)
          } else if case .loading = interactionHistory {
            // SendConfirmationSheet.tsx:568-577 shimmers only while the interactions query is loading.
            Skeleton { FakeText(width: 140, height: 18) }.frame(width: 140, height: 18)
          } else if case let .loaded(total, _) = interactionHistory {
            RText(total == 0 ? L.t("wallet.transaction.first_time_send") : L.t(total == 1 ? "wallet.transaction.previous_send" : "wallet.transaction.previous_sends", ["number": total]),
                  .deprecated16, weight: .bold, token: .secondary60)
              .frame(height: 18)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // SendConfirmationSheet.tsx:582-587 uses a 50pt image or contact avatar.
        Group {
          if let recipientImage {
            // imageStore.ts:21-24 converts SVG ENS images before display.
            NFTArtworkImage(uri: recipientImage.absoluteString) { image in
              image.resizable().scaledToFill()
            } placeholder: { failed in
              if failed, let walletImage = recipientWallet?.avatarURL {
                NFTArtworkImage(uri: walletImage.absoluteString) { $0.resizable().scaledToFill() } placeholder: { _ in recipientFallbackAvatar }
              } else {
                recipientFallbackAvatar
              }
            }
            .frame(width: 50, height: 50)
            .clipShape(Circle())
          } else {
            recipientFallbackAvatar
          }
        }
        .frame(width: 50, height: 50)
        .fixedSize()
        .layoutPriority(2)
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
      detailsContent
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
      if let footerContent { footerContent.padding(.top, 19) }
    }
    .padding(.horizontal, 24)
    // SendConfirmationSheet.tsx:153-159 allocates 353pt plus the safe-area inset for the base sheet.
    .padding(.bottom, bottomInset + 9)
    .fixedSize(horizontal: false, vertical: true)
    .panModalContent()
    .background(RColor.surfacePrimary)
    .explainSheet(item: $explanation)
    .task { await loadInteractionHistory() }
    .task {
      // RN features/network/stores/backendNetworksStore.ts:118-136 retains bundled network data on refresh failure.
      if let refreshed = try? await BackendNetworksClient().fetchNetworks() { networks = refreshed }
    }
    .task(id: recipient) {
      guard profilesEnabled, AddressValidation.getNameService(recipient) == .ens else { recipientAvatarURL = nil; return }
      recipientAvatarURL = try? await EnsResolver().avatarURL(forName: recipient)
    }
    .task(id: "\(asset?.id ?? "")|\(colorScheme)") {
      if let asset {
        let color = await AssetColor.color(for: asset, isDark: colorScheme == .dark)
        if !Task.isCancelled { tokenColor = color }
      }
    }
  }
  // ContactAvatar.js:45-51,117-129 and profileUtils.ts:82-95 provide the address-hashed fallback.
  private var recipientFallbackAvatar: some View {
    Text(recipientEmoji)
      .font(.system(size: 28))
      .frame(width: 50, height: 50)
      .background(recipientColor, in: Circle())
  }

  @MainActor private func loadInteractionHistory() async {
    guard !isOwnWallet, !fromAddress.isEmpty else { return }
    let counts = await SendInteractionsCache.load(from: fromAddress, to: recipientAddress, currency: currencyCode)
    guard !Task.isCancelled else { return }
    interactionHistory = .loaded(total: counts.values.reduce(0, +), chain: counts[chainId] ?? 0)
  }

  private var sendButton: some View {
      ZStack(alignment: .leading) {
        // SendButton.js:22-29,36-51; HoldToAuthorizeButtonContent.tsx:66-68,239-252.
        Capsule().fill(assetColor)
        Circle().trim(from: 0, to: progress)
          .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
          .frame(width: 31, height: 31).rotationEffect(.degrees(-90)).padding(.leading, 15)
          .opacity(Double(min(1, progress * 4)))
          .scaleEffect(0.85 + 0.15 * max(0, min(1, (progress - 0.3) / 0.7)))
        HStack(spacing: 8) {
          // BiometricButtonContent.js:24-55: Ledger takes precedence over the device's auth icon.
          if canSend && !sending {
            if app.account?.ledgerDeviceID != nil {
              SendLedgerIcon()
                .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .frame(width: 21, height: 20)
            } else if biometry != .none {
              RText(biometry == .face ? "􀎽" : biometry == .touch ? "􀟒" : "􀒲", .title20, weight: .heavy, color: .white)
            }
          }
          Text(sending ? L.t("wallet.transaction.sending_title") + "…" : sendLabel)
            .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
        }
        .foregroundStyle(Color.white).frame(maxWidth: .infinity)
        // ShimmerAnimation.tsx:121 disables shimmer in RN test mode.
        if !AppEnvironment.isTest {
          GeometryReader { geometry in
            LinearGradient(colors: [.clear, RColor.Wallet.white20, .clear], startPoint: .trailing, endPoint: .leading)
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
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
          switch context.biometryType {
          case .faceID: biometry = .face
          case .touchID: biometry = .touch
          default: biometry = .none
          }
        } else {
          biometry = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) ? .passcode : .none
        }
        // RN components/animations/ShimmerAnimation.tsx:121.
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

// Port of src/components/icons/svg/LedgerIcon.tsx:7-17.
private struct SendLedgerIcon: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let x = rect.width / 21
    let y = rect.height / 20
    let corners: [(CGFloat, CGFloat)] = [(1, 1), (-1, 1), (1, -1), (-1, -1)]
    for (sx, sy) in corners {
      let originX: CGFloat = sx > 0 ? 1.9 : 19.1
      let originY: CGFloat = sy > 0 ? 1.4 : 18.6
      path.move(to: CGPoint(x: originX * x, y: (originY + sy * 3.5) * y))
      path.addLine(to: CGPoint(x: originX * x, y: (originY + sy * 2.1) * y))
      path.addQuadCurve(to: CGPoint(x: (originX + sx * 2.1) * x, y: originY * y),
                        control: CGPoint(x: originX * x, y: originY * y))
      path.addLine(to: CGPoint(x: (originX + sx * 4.5) * x, y: originY * y))
    }
    path.move(to: CGPoint(x: 9 * x, y: 7 * y))
    path.addLine(to: CGPoint(x: 9 * x, y: 13 * y))
    path.addLine(to: CGPoint(x: 12.4 * x, y: 13 * y))
    return path
  }
}

// Port of src/resources/addys/interactions.ts:98-145,164-179: shared queries remain fresh for 15 minutes.
@MainActor enum SendInteractionsCache {
  private struct Entry {
    let started: Date
    let task: Task<[Int: Int], Never>
  }
  private static var entries: [String: Entry] = [:]

  static func load(from: String, to: String, currency: String) async -> [Int: Int] {
    let key = "\(from.lowercased())|\(to.lowercased())|\(currency.lowercased())"
    if let entry = entries[key], Date().timeIntervalSince(entry.started) < 15 * 60 {
      return await entry.task.value
    }
    let task = Task { await fetch(from: from, to: to, currency: currency) }
    entries[key] = Entry(started: Date(), task: task)
    return await task.value
  }

  private static func fetch(from: String, to: String, currency: String) async -> [Int: Int] {
    struct NetworksSnapshot: Decodable {
      struct Network: Decodable {
        struct Services: Decodable {
          struct Addys: Decodable { let interactionsWith: Bool? }
          let addys: Addys?
        }
        let id: LossyInt
        let enabledServices: Services?
      }
      let networks: [Network]
    }
    struct InteractionsResponse: Decodable {
      struct Payload: Decodable {
        struct Transaction: Decodable { let chain_id: LossyInt }
        let transactions: [Transaction]
      }
      let payload: Payload
    }
    do {
      guard let snapshotURL = Bundle.main.url(forResource: "BackendNetworksSnapshot", withExtension: "json") else { throw RPCError.badResponse }
      let snapshot = try JSONDecoder().decode(NetworksSnapshot.self, from: Data(contentsOf: snapshotURL))
      let chainIds = snapshot.networks.filter { $0.enabledServices?.addys?.interactionsWith == true }.map { String($0.id.value) }
      guard !chainIds.isEmpty,
            var components = URLComponents(string: Env.addysBaseURL + "/" + chainIds.joined(separator: ",") + "/" + from.lowercased() + "/transactions") else { throw RPCError.badResponse }
      components.queryItems = [URLQueryItem(name: "currency", value: currency.lowercased()), URLQueryItem(name: "interactions_with", value: to)]
      guard let url = components.url else { throw RPCError.badResponse }
      var request = URLRequest(url: url, timeoutInterval: 20)
      request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw RPCError.badResponse }
      let result = try JSONDecoder().decode(InteractionsResponse.self, from: data)
      return result.payload.transactions.reduce(into: [:]) { $0[$1.chain_id.value, default: 0] += 1 }
    } catch {
      return [:]
    }
  }
}
