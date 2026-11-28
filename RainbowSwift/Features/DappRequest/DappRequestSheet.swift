// Port of src/features/dapp-request/screens/SignTransactionSheet.tsx
// Request: radius 39, padding top 32 / horizontal 20 / bottom 24, gap 24
// |- dapp: 44x44 radius 12, inset 12, gap 12; name 20 heavy, request 15 bold
// |- simulation: collapsed 56, auto-expanded up to 176, inset 16, gap 24, animated 300ms
// |- message or details: gap 14; message header and copy, scroll max 176; detail rows gap 24
// |- signing account: avatar 44, gap 12, signing with / free to sign
// `- Cancel / Confirm: height 52, gap 16; transaction gas below, gap 24
// Connect: src/screens/WalletConnectApprovalSheet.tsx; logo, title, URL, actions, wallet/network.
import SwiftUI
import UIKit
import WalletCore

struct DappRequestSheet: View {
  let request: DappRequest
  let queue: DappRequestQueue
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var submitting = false
  @State private var resolved = false
  @State private var error: String?
  @State private var copied = false
  @State private var detailsExpanded = false
  private enum ExpandedCard { case simulation, message, details }
  @State private var expandedCard: ExpandedCard?
  @State private var showingFiatOnRamp = false
  @State private var messageContentHeight: CGFloat = 176
  @State private var messageHeaderHeight: CGFloat = 0
  @State private var suggestions: SendGasSuggestions?
  @State private var gasLimit: Int?
  @State private var gasSpeed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var showingCustomGas = false
  @State private var gasError: String?
  @State private var simulationLoading = false
  @State private var simulationFailed = false
  @State private var simulation: DappSimulationResult?
  @State private var simulationNonce: Int?
  @State private var detailsContentHeight: CGFloat = 56
  @State private var simulationContentHeight: CGFloat = 56
  @State private var balanceWei: Decimal?
  @State private var network: BackendNetwork?
  @State private var methodName: String?
  @State private var externalAssets: [String: DappExternalAsset] = [:]
  @Environment(\.openURL) private var openURL

  private var chainID: Int { request.chainID }
  private var hasEnoughBalance: Bool? {
    guard case .sendTransaction(let transaction) = request.kind else { return true }
    guard let balanceWei, let gasLimit, let suggestions else { return nil }
    let fee = gasSpeed == .custom ? customFee.map { $0.base + $0.priority } : suggestions.maxFee(for: gasSpeed)
    guard let fee else { return nil }
    let value = transaction.value.flatMap(Decimal.init(hexQuantity:)) ?? 0
    return balanceWei >= value + fee * Decimal(gasLimit)
  }
  private var nativeSymbol: String { network?.nativeAsset?.symbol ?? nativeAsset?.symbol ?? "ETH" }

  private var noChanges: Bool {
    guard let result = simulation, result.error == nil, result.scanning?.result == "OK",
          result.simulation != nil else { return false }
    return (result.simulation?.approvals ?? []).isEmpty &&
      (result.simulation?.out ?? []).isEmpty && (result.simulation?.inbound ?? []).isEmpty
  }

  private var host: String { request.origin.host ?? request.origin.absoluteString }
  private var isConnect: Bool { if case .connect = request.kind { return true }; return false }
  private var isMessage: Bool {
    switch request.kind { case .personalSign, .signTypedData: return true; default: return false }
  }
  private var signingAddress: String? {
    switch request.kind {
    case .personalSign(_, let address), .signTypedData(_, let address, _): return address
    case .sendTransaction(let transaction): return transaction.from
    case .connect: return app.account?.address
    case .switchNetwork(let address): return address
    }
  }
  private var signingAccount: Account? {
    app.wallets.first { $0.address.lowercased() == signingAddress?.lowercased() }
  }
  private var nativeAsset: WalletAsset? {
    guard app.account?.address.lowercased() == signingAddress?.lowercased() else { return nil }
    return app.userAssets?.first { $0.isNativeAsset && $0.chainId == chainID }
  }
  private var nativeBalanceDisplay: String? {
    if let balanceWei {
      return AmountFormatting.balanceDisplay(balanceWei / pow(Decimal(10), 18), decimals: 18, symbol: nativeSymbol)
    }
    return nativeAsset?.balanceDisplay
  }
  private var message: String {
    switch request.kind {
    case .personalSign(let data, _): return String(data: data, encoding: .utf8) ?? "0x" + data.hexString
    case .signTypedData(let json, _, _):
      guard let data = json.data(using: .utf8),
            var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return json }
      if let primaryType = object["primaryType"] as? String,
         let types = object["types"] as? [String: [[String: Any]]],
         let fields = types[primaryType], !fields.isEmpty,
         let original = object["message"] as? [String: Any] {
        let names = Set(fields.compactMap { $0["name"] as? String })
        object["message"] = original.filter { names.contains($0.key) }
      }
      guard let formatted = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: formatted, encoding: .utf8) else { return json }
      return text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
        let indentation = line.prefix { $0 == " " }.count
        return String(repeating: " ", count: indentation * 2) + String(line.dropFirst(indentation))
      }.joined(separator: "\n")
    default: return ""
    }
  }
  private var rawMessage: String {
    if case .signTypedData(let json, _, _) = request.kind { return json }
    return message
  }

  var body: some View {
    ScrollView {
      if isConnect { connectContent } else { requestContent }
    }
    .scrollIndicators(.hidden)
    .background(Color.black.opacity(0.7))
    .overlay {
      if let expandedCard {
        GeometryReader { proxy in
          ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { self.expandedCard = nil }
            Group {
              switch expandedCard {
              case .simulation: simulationCard
              case .message: messageCard
              case .details: transactionCard
              }
            }
            .frame(maxHeight: min(expandedHeight, proxy.size.height))
            .padding(.horizontal, 28)
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
    }
    .sheet(isPresented: $showingFiatOnRamp, onDismiss: { Task { await refreshBalance() } }) {
      if let signingAddress {
        GeometryReader { geo in
          FiatOnRampSheet(walletAddress: signingAddress, onClose: { showingFiatOnRamp = false }, safeAreaTop: geo.safeAreaInsets.top)
        }
      }
    }
    .interactiveDismissDisabled()
    .alert("Oops!", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .task(id: request.id) { await pollGas() }
    .task(id: request.id) { await loadSimulation() }
    .task(id: request.id) { await loadRequestMetadata() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { Task { await refreshBalance() } }
    }
    .panModalSheet(isPresented: $showingCustomGas, longFormHeight: .content, backdropOpacity: 1,
                   background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
      if let suggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: gasLimit, initial: customFee, ethPrice: app.nativeAssetPrice(chainId: chainID), chainId: chainID, fallbackColor: simulation?.error == nil ? nil : (colorScheme == .dark ? "#FF584D" : "#FA423C"), speed: $gasSpeed) { fee in
          customFee = fee
          gasSpeed = .custom
        }
      }
    }
  }

  private var requestContent: some View {
    VStack(spacing: 24) {
      VStack(spacing: 24) {
        HStack(spacing: 12) {
          siteIcon(size: 44)
          VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) {
              RText(request.dappName.flatMap { $0.isEmpty ? nil : $0 } ?? host, .title20, weight: .heavy, token: simulation?.scanning?.result == "WARNING" ? .orange : simulation?.scanning?.result == "MALICIOUS" ? .red : .label, numberOfLines: 1)
              if request.isBrowser {
                ZStack {
                  Circle().fill(.white).frame(width: 11, height: 11)
                  RText("􀇻", .sub15, weight: .heavy, color: .blue40)
                }
              }
            }
            RText(L.t(isMessage ? "walletconnect.simulation.titles.message_request" : "walletconnect.simulation.titles.transaction_request"), .sub15, weight: .bold, token: .labelTertiary)
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 12)
        VStack(spacing: 14) {
          simulationCard.frame(maxHeight: expandedCard == nil ? nil : 176).clipped()
          if isMessage { messageCard.frame(maxHeight: expandedCard == nil ? nil : 176).clipped() }
          else { transactionCard.frame(maxHeight: expandedCard == nil ? nil : 176).clipped() }
        }
        HStack(spacing: 12) {
          if let account = signingAccount { avatar(account, size: 44) }
          VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 3) {
              RText(L.t("walletconnect.simulation.profile_section.signing_with"), .sub15, weight: .semibold, token: .labelTertiary)
              RText(signingAccount?.displayName ?? signingAddress ?? "", .sub15, weight: .bold, numberOfLines: 1)
            }
            if isMessage {
              RText(L.t("walletconnect.simulation.profile_section.free_to_sign"), .caption13, weight: .semibold, token: .labelQuaternary)
            } else {
              HStack(spacing: 5) {
                chainImage
                RText("\(nativeBalanceDisplay.map { $0 + " " } ?? "")\(L.t("walletconnect.simulation.profile_section.on_network", ["network": network?.label ?? TransferNetwork.mainnet.name]))", .caption13, weight: .semibold, token: .labelQuaternary)
              }
            }
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 12)
        actionRow(confirmLabel: L.t("walletconnect.simulation.buttons.confirm"))
      }
      .padding(.top, 32).padding(.horizontal, 20).padding(.bottom, 24)
      .background(colorScheme == .dark ? Color(hex: 0x191A1C) : RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
      if case .sendTransaction = request.kind {
        VStack(spacing: 4) {
          SendGasButton(suggestions: suggestions, speed: $gasSpeed, gasLimit: gasLimit, customFee: customFee, ethPrice: app.nativeAssetPrice(chainId: chainID), chainId: chainID) {
            showingCustomGas = true
          }
          if let gasError {
            RText(gasError, .caption13, token: .labelTertiary)
            Button("Retry") { Task { await loadGas() } }.foregroundStyle(Color.blue50)
          }
        }.padding(.horizontal, 20)
      }
    }.padding(.horizontal, 8).padding(.vertical, 20)
  }

  private var simulationCard: some View {
    let scan = simulation?.scanning?.result
    let insufficient = !simulationLoading && hasEnoughBalance == false
    let expanded = !simulationLoading && !isPersonalSign && (insufficient || simulationFailed || simulation?.error != nil || (simulation?.simulation != nil && !noChanges))
    let title: String = {
      if simulationLoading { return "simulating" }
      if insufficient { return "not_enough_native_balance" }
      if isPersonalSign || simulationFailed || (isMessage && simulation == nil) { return "simulation_unavailable" }
      if scan == "WARNING" { return "proceed_carefully" }
      if scan == "MALICIOUS" { return "suspicious_transaction" }
      if simulation?.error != nil { return "likely_to_fail" }
      return "simulation_result"
    }()
    let token: RForeground = insufficient ? .blue : scan == "WARNING" ? .orange :
      (scan == "MALICIOUS" || simulation?.error != nil ? .red :
        (noChanges || simulationFailed || isPersonalSign || (isMessage && simulation == nil) ? .labelQuaternary : .label))
    return ScrollView {
    VStack(alignment: .leading, spacing: simulation?.error != nil || insufficient ? 16 : 24) {
      HStack(spacing: 12) {
        if simulationLoading { DappSimulationSpinner() }
        else if insufficient || scan == "WARNING" || scan == "MALICIOUS" || simulation?.error != nil {
          RText("􀇿", .body17, weight: .bold, token: insufficient ? .blue : scan == "WARNING" ? .orange : .red).frame(width: 20, height: 20)
        } else if noChanges && !isPersonalSign {
          RText("􀻾 ", .body17, weight: .bold, token: .labelQuaternary).frame(width: 20, height: 20)
        } else {
          RText("􀬨", .sub15, weight: .bold, token: simulationFailed || isPersonalSign ? .labelQuaternary : .label).frame(width: 20, height: 20)
        }
        RText(insufficient ? L.t("walletconnect.simulation.simulation_card.titles.not_enough_native_balance", ["symbol": nativeSymbol]) : noChanges ? L.t("walletconnect.simulation.simulation_card.messages.no_changes") : L.t("walletconnect.simulation.simulation_card.titles.\(title)"), .body17, weight: .bold, token: token)
        Spacer()
      }
      if expanded {
        VStack(alignment: .leading, spacing: 20) {
          if insufficient {
            RText(L.t("walletconnect.simulation.simulation_card.messages.need_more_native", ["symbol": nativeSymbol, "network": network?.label ?? TransferNetwork.mainnet.name]), .caption13, weight: .semibold, token: .labelQuaternary)
          } else {
            if simulationFailed { simulationMessage("tx_api_error") }
            if simulation?.error != nil { simulationMessage("failed_to_simulate") }
            if scan == "WARNING" { simulationMessage("warning") }
            if scan == "MALICIOUS" { simulationMessage("malicious") }
          }
          if !insufficient, let changes = simulation?.simulation {
            ForEach(Array((changes.approvals ?? []).enumerated()), id: \.offset) { _, change in
              simulationRow("approve", amount: change.quantityAllowed, asset: change.asset, price: nil)
            }
            ForEach(Array((changes.out ?? []).enumerated()), id: \.offset) { _, change in
              simulationRow("send", amount: change.quantity, asset: change.asset, price: change.price)
            }
            ForEach(Array((changes.inbound ?? []).enumerated()), id: \.offset) { _, change in
              simulationRow("receive", amount: change.quantity, asset: change.asset, price: change.price)
            }
          }
        }
      }
    }.padding(22.5).frame(maxWidth: .infinity, alignment: .leading)
      .background(GeometryReader { proxy in
        Color.clear.onAppear { simulationContentHeight = proxy.size.height }
          .onChange(of: proxy.size.height) { _, height in simulationContentHeight = height }
      })
    }
    .frame(height: expandedCard == .simulation ? min(simulationContentHeight, expandedHeight) : expanded ? min(176, max(56, simulationContentHeight)) : 56)
    .scrollIndicators(.hidden)
    .modifier(DappCardSurface(colorScheme: colorScheme, fullyExpanded: expandedCard == .simulation))
    .onTapGesture { if expanded && simulationContentHeight > 176 { expandedCard = expandedCard == .simulation ? nil : .simulation } }
    .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.3), value: expanded)
  }

  private func simulationMessage(_ key: String) -> some View {
    RText(L.t("walletconnect.simulation.simulation_card.messages.\(key)"), .caption13, weight: .semibold, token: .labelQuaternary)
  }

  private func simulationRow(_ type: String, amount: String?, asset: DappSimulationAsset?, price: Double?) -> some View {
    let resolved = asset?.assetCode.flatMap { externalAssets[$0.lowercased()] }
    let nft = asset?.type == "NFT"
    let symbol = nft ? (asset?.name ?? asset?.symbol ?? ((Decimal(string: amount ?? "") ?? 0) > 1 ? "NFTs" : "NFT")) : (asset?.symbol ?? asset?.name ?? "")
    let shortSymbol = symbol.count > 12 ? String(symbol.prefix(12)).trimmingCharacters(in: .whitespaces) + "…" : symbol
    let quantity = amount ?? ""
    let display = quantity == "UNLIMITED"
      ? L.t("walletconnect.simulation.simulation_card.event_row.unlimited") + " " + (asset?.symbol ?? "")
      : asset?.decimals == 0 ? quantity + (shortSymbol.isEmpty ? "" : " " + shortSymbol)
      : quantity.isEmpty ? shortSymbol : AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: quantity, decimals: asset?.decimals ?? 18), decimals: asset?.decimals ?? 18, symbol: shortSymbol)
    return HStack(spacing: 12) {
      RText(type == "send" ? "􀁷" : type == "receive" ? "􀁹" : type == "revoke" ? "􀎠" : "􀎤", .body17, weight: .bold, color: type == "send" || type == "revoke" ? RColor.Legacy.red : RColor.Legacy.green).frame(width: 20, height: 20)
      RText(L.t("walletconnect.simulation.simulation_card.event_row.types.\(type)"), .body17, weight: .bold)
      if let price, price != 0 { RText(AmountFormatting.nativeDisplay(Decimal(price)), .caption13, weight: .bold, token: .labelQuaternary) }
      Spacer(minLength: 0)
      if nft {
        AsyncImage(url: asset?.iconURL.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4.5))
      } else {
        RainbowCoinIcon(icon: (resolved?.iconUrl ?? asset?.iconURL).flatMap(URL.init(string:)), symbol: resolved?.symbol ?? symbol, color: resolved?.color.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16).map(Color.init(hex:)) }, size: 16)
      }
      RText((type == "send" ? "- " : type == "receive" ? "+ " : "") + display, .body17, weight: .bold, resolvedColor: { [self] mode, contextAccent in type == "send" ? RColor.Legacy.red : type == "receive" ? RColor.Legacy.green : RForeground.label.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
    }
  }
  private var isPersonalSign: Bool { if case .personalSign = request.kind { return true }; return false }

  private var messageCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        RText("􀙤", .sub15, weight: .bold, token: .label).frame(width: 20, height: 20)
        RText(L.t("walletconnect.simulation.message_card.title"), .body17, weight: .bold)
        Spacer()
        Button {
          UIPasteboard.general.string = rawMessage
          withAnimation(.easeInOut(duration: 0.3)) { copied = true }
          Task { try? await Task.sleep(for: .seconds(2)); withAnimation(.easeInOut(duration: 0.3)) { copied = false } }
        } label: {
          HStack(spacing: 4) {
            if copied {
              ZStack {
                Circle().fill(.white).frame(width: 10, height: 10)
                RText("􀁣", .caption13, weight: .heavy, token: .blue)
              }.transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.8)).combined(with: .offset(x: 10)), removal: .opacity.combined(with: .scale(scale: 0.6))))
            }
            RText(L.t("walletconnect.simulation.message_card.copy"), .sub15, weight: .bold, token: copied ? .labelQuaternary : .blue)
          }
        }.disabled(copied)
          .buttonStyle(.pressAnimation())
      }.background(GeometryReader { proxy in Color.clear.onAppear { messageHeaderHeight = proxy.size.height }.onChange(of: proxy.size.height) { _, height in messageHeaderHeight = height } })
      ScrollView { RText(message, .sub15, weight: .medium, token: .labelTertiary).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        .background(GeometryReader { proxy in Color.clear.onAppear { messageContentHeight = proxy.size.height }.onChange(of: proxy.size.height) { _, height in messageContentHeight = height } })
      }
        .scrollIndicators(.hidden)
        .frame(maxHeight: max(0, (expandedCard == .message ? expandedHeight : 176) - messageHeaderHeight - 16 - 45))
    }.padding(22.5).frame(maxWidth: .infinity, alignment: .leading)
      .modifier(DappCardSurface(colorScheme: colorScheme, fullyExpanded: expandedCard == .message))
      .onTapGesture { if messageContentHeight + messageHeaderHeight + 16 + 45 > 176 { expandedCard = expandedCard == .message ? nil : .message } }
  }

  @ViewBuilder private var transactionCard: some View {
    if case .sendTransaction(let transaction) = request.kind, hasEnoughBalance != false || simulationLoading {
      ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        Button { withAnimation(.timingCurve(0.2, 0, 0, 1, duration: 0.3)) { detailsExpanded = true } } label: {
          HStack(spacing: 12) {
            RText("􁙠", .sub15, weight: .bold, resolvedColor: { [self] mode, contextAccent in detailsExpanded || noChanges ? RForeground.label.resolve(mode: mode, accent: contextAccent) : simulationLoading ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : .blue50 }).frame(width: 20, height: 20)
            RText(L.t("walletconnect.simulation.details_card.title"), .body17, weight: .bold, resolvedColor: { [self] mode, contextAccent in detailsExpanded || noChanges ? RForeground.label.resolve(mode: mode, accent: contextAccent) : simulationLoading ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : .blue50 })
            Spacer()
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.96)).disabled(simulationLoading)
        if detailsExpanded || noChanges {
          detail("chain", network?.label ?? TransferNetwork.mainnet.name, icon: "􀤆")
          if let to = simulation?.simulation?.meta?.to?.address ?? transaction.to ?? simulation?.simulation?.meta?.transferTo?.address {
            let target = simulation?.simulation?.meta?.to
            let contract = target?.function != nil || methodName != nil || target?.created != nil || target?.sourceCodeStatus != nil
            detail(contract ? "contract" : "to", target?.name ?? AccountProfile.abbreviateAddress(to, truncationLength: 4, firstSectionLength: 6), icon: contract ? "􀉆" : "􀉩", address: to)
          }
          if let function = methodName ?? simulation?.simulation?.meta?.to?.function {
            detail("function", function, icon: "􀡅", badge: true)
          }
          if let status = simulation?.simulation?.meta?.to?.sourceCodeStatus {
            detail("source_code", status, icon: "􀕹", badge: true)
          }
          if let created = simulation?.simulation?.meta?.to?.created {
            detail("contract_created", formattedDate(created), icon: "􀉉")
          }
          if let nonce = simulationNonce { detail("nonce", String(nonce), icon: "􀆃") }
        }
      }.padding(22.5).frame(maxWidth: .infinity, alignment: .leading)
        .background(GeometryReader { proxy in
          Color.clear.onAppear { detailsContentHeight = proxy.size.height }
            .onChange(of: proxy.size.height) { _, height in detailsContentHeight = height }
        })
      }
      .frame(height: expandedCard == .details ? min(detailsContentHeight, expandedHeight) : detailsExpanded || noChanges ? min(176, max(56, detailsContentHeight)) : 56)
      .scrollIndicators(.hidden)
      .animation(.timingCurve(0.2, 0, 0, 1, duration: 0.3), value: detailsExpanded || noChanges)
      .modifier(DappCardSurface(colorScheme: colorScheme, fullyExpanded: expandedCard == .details))
      .onTapGesture { if (detailsExpanded || noChanges) && detailsContentHeight > 176 { expandedCard = expandedCard == .details ? nil : .details } }
    }
  }
  private func detail(_ key: String, _ value: String, icon: String, address: String? = nil, badge: Bool = false) -> some View {
    HStack(spacing: 12) {
      RText(icon, .caption13, weight: .semibold, token: .labelTertiary).frame(width: 20, height: 20)
      RText(L.t("walletconnect.simulation.details_card.types.\(key)"), .sub15, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
      Spacer(minLength: 12)
      if key == "chain" { chainImage }
      RText(key == "source_code" ? (value == "VERIFIED" ? "Verified" : value == "UNVERIFIED" ? "Unverified" : L.t("walletconnect.simulation.details_card.unknown")) : value,
            .sub15, weight: .semibold, resolvedColor: { [self] mode, contextAccent in badge ? (value == "VERIFIED" ? RColor.Legacy.green.opacity(0.76) : value == "UNVERIFIED" ? RColor.Legacy.red.opacity(0.76) : RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent)) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1, align: .trailing)
        .padding(.horizontal, badge ? 5.75 : 0).frame(minHeight: badge ? 24 : 10)
        .background(badge && value == "VERIFIED" ? (colorScheme == .dark ? RColor.Legacy.green.opacity(0.05) : Color.green10) : badge && value == "UNVERIFIED" ? (colorScheme == .dark ? RColor.Legacy.red.opacity(0.05) : Color.red10) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .overlay { if badge { RoundedRectangle(cornerRadius: 10).strokeBorder(value == "VERIFIED" ? RColor.Legacy.green.opacity(0.02) : value == "UNVERIFIED" ? RColor.Legacy.red.opacity(0.02) : colorScheme == .dark ? RColor.separatorTertiary : Color(hex: 0x09111F).opacity(0.025), lineWidth: 1.25) } }
      if let address, let base = network?.defaultExplorer?.url, let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + address) {
        Button { openURL(url) } label: { RText("􀂄", .sub15, weight: .semibold, token: .labelQuaternary).frame(width: 16, height: 16) }
          .buttonStyle(.pressAnimation())
      }
    }.frame(minHeight: 10)
  }

  private var connectContent: some View {
    VStack(spacing: 0) {
      siteIcon(size: 72).padding(.bottom, 24)
      RText(host, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
      RText(L.t("walletconnect.wants_to_connect"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60, align: .center)
        .padding(.top, 12)
      RText(host, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: app.account?.accentColor ?? .blue50)
        .padding(.vertical, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 84)
      actionRow(confirmLabel: L.t("button.connect")).padding(.top, 24).padding(.bottom, 30)
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 8) {
          RText(L.t("wallet.wallet_title"), .caption13, weight: .bold, token: .labelTertiary)
          Menu {
            ForEach(app.wallets) { wallet in Button(wallet.displayName) { app.select(wallet) } }
          } label: {
            HStack(spacing: 5) {
              if let account = app.account { avatar(account, size: 22); RText(account.displayName, .sub15, weight: .bold, numberOfLines: 1) }
              RText("􀁰", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .bold))
            }.frame(height: 38)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 8) {
          RText(L.t("walletconnect.approval_sheet_network"), .caption13, weight: .bold, token: .labelTertiary)
          RText(network?.label ?? TransferNetwork.mainnet.name, .sub15, weight: .bold).frame(height: 38)
        }
      }.padding(.bottom, 21)
    }.padding(.top, 17).padding(.horizontal, 24)
      .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
      .padding(.horizontal, 8).padding(.vertical, 20)
  }

  private func actionRow(confirmLabel: String) -> some View {
    HStack(spacing: 16) {
      Button(L.t(isConnect ? "button.cancel" : "walletconnect.simulation.buttons.cancel")) { reject() }.foregroundStyle(RColor.label)
        .frame(maxWidth: .infinity).frame(height: 52)
        .background(RColor.fill, in: RoundedRectangle(cornerRadius: 26))
        .disabled(submitting)
      Button {
        if isTransaction && hasEnoughBalance != true { showingFiatOnRamp = true }
        else { Task { await approve() } }
      } label: {
        if submitting && isConnect { ProgressView().tint(.white) }
        else { Text(submitting ? L.t("walletconnect.simulation.buttons.confirming") : isTransaction && !simulationLoading && hasEnoughBalance == false ? L.t("walletconnect.simulation.buttons.buy_native_token", ["symbol": nativeSymbol]) : confirmLabel).font(.custom(RainbowWeight.heavy.rawValue, size: 17)) }
      }.foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
        .background(isConnect ? (app.account?.accentColor ?? .blue50) : simulation?.scanning?.result == "WARNING" ? RColor.Legacy.orange : simulation?.scanning?.result == "MALICIOUS" || simulation?.error != nil ? RColor.Legacy.red : RColor.Legacy.appleBlue, in: RoundedRectangle(cornerRadius: 26))
        .opacity(confirmDisabled ? 0.6 : 1)
        .disabled(confirmDisabled)
    }.font(.custom(RainbowWeight.bold.rawValue, size: 17)).buttonStyle(.pressAnimation(scaleTo: 0.94))
  }
  private func siteIcon(size: CGFloat) -> some View {
    AsyncImage(url: request.dappImageURL) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 12))
      .background(colorScheme == .dark ? Color.white10 : Color(hex: 0xFBFCFD), in: RoundedRectangle(cornerRadius: 12))
      .shadow(color: colorScheme == .dark ? .black : RColor.Legacy.dark.opacity(0.12), radius: 27, x: 0, y: 18)
  }
  private func avatar(_ account: Account, size: CGFloat) -> some View {
    Group {
      if let url = account.avatarURL {
        AccountAvatarImage(url: url) { avatarFallback(account, size: size) }
          .clipShape(Circle())
      } else {
        avatarFallback(account, size: size)
      }
    }.frame(width: size, height: size)
  }
  private func avatarFallback(_ account: Account, size: CGFloat) -> some View {
    Text(account.emoji).font(.system(size: size * 0.55)).frame(width: size, height: size)
      .background(account.accentColor, in: Circle())
  }
  private var isTransaction: Bool { if case .sendTransaction = request.kind { return true }; return false }
  private var confirmDisabled: Bool {
    submitting || (isTransaction && hasEnoughBalance == true && (suggestions == nil || gasLimit == nil))
  }
  private var expandedHeight: CGFloat {
    let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }
    return max(176, (window?.bounds.height ?? UIScreen.main.bounds.height) - (window?.safeAreaInsets.top ?? 0) - (window?.safeAreaInsets.bottom ?? 0) - 72 - 188 - (isMessage ? 0 : 54))
  }
  private var chainImage: some View {
    AsyncImage(url: network?.icons?.badgeURL.flatMap(URL.init(string:))) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
      .frame(width: 12, height: 12)
  }

  private var chosenFee: TransferSigner.Fee? {
    guard isTransaction, let suggestions else { return nil }
    let base = gasSpeed == .custom ? customFee?.base : suggestions.maxBaseFee(for: gasSpeed)
    let priority = gasSpeed == .custom ? customFee?.priority : suggestions.priority(for: gasSpeed)
    guard let base, let priority else { return nil }
    return .eip1559(maxFee: AmountFormatting.plainString(base + priority), priorityFee: AmountFormatting.plainString(priority))
  }
  @MainActor private func approve() async {
    guard !submitting, !resolved else { return }
    submitting = true
    do {
      _ = try await request.approve(chosenFee)
    } catch {
      self.error = error.localizedDescription
    }
    resolved = true
    queue.finishCurrent()
    submitting = false
  }
  private func reject() {
    guard !submitting, !resolved else { return }
    resolved = true
    request.reject()
    queue.finishCurrent()
  }
  @MainActor private func loadRequestMetadata() async {
    network = try? await BackendNetworksClient().fetchNetworks().first { $0.id == chainID }
    guard case .sendTransaction(let transaction) = request.kind else { return }
    guard let data = transaction.data, data.count >= 10 else { return }
    let selector = String(data.prefix(10))
    let response = try? await graph(
      "query getContractFunction($chainID: Int!, $hex: String!) { contractFunction(chainID: $chainID, hex: $hex) { text } }",
      variables: ["chainID": chainID, "hex": selector]
    )
    var signature = (response?["contractFunction"] as? [String: Any])?["text"] as? String
    if signature?.isEmpty != false {
      let registrySelector = Hash.keccak256(data: Data("entries(bytes4)".utf8)).prefix(4).hexString
      let input = "0x" + registrySelector + String(selector.dropFirst(2)) + String(repeating: "0", count: 56)
      if let hex = try? await TransferNetwork.mainnet.rpc.ethCall(to: "0x44691B39d1a75dC4E0A0346CBB15E310e6ED1E86", data: input),
         let bytes = Data(hexString: hex.hasPrefix("0x") ? String(hex.dropFirst(2)) : hex), bytes.count >= 64,
         bytes.prefix(31).allSatisfy({ $0 == 0 }), bytes[31] == 32,
         bytes[32..<56].allSatisfy({ $0 == 0 }) {
        let length = bytes[56..<64].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        if length <= UInt64(bytes.count - 64) {
          signature = String(data: bytes.subdata(in: 64..<(64 + Int(length))), encoding: .utf8)
        }
      }
    }
    guard let signature, let end = signature.firstIndex(of: "(") else { return }
    let name = String(signature[..<end])
    guard let first = name.first else { return }
    methodName = String(first).uppercased() + name.dropFirst().map { $0.isUppercase ? " \($0)" : String($0) }.joined()
  }

  private func formattedDate(_ value: String) -> String {
    let formatter = ISO8601DateFormatter()
    let date = formatter.date(from: value) ?? {
      formatter.formatOptions.insert(.withFractionalSeconds)
      return formatter.date(from: value)
    }()
    guard let date else { return value }
    let days = Int(ceil(abs(date.timeIntervalSinceNow) / 86400))
    let key: String
    let count: Int
    if days <= 1 { return L.t("walletconnect.simulation.formatted_dates.today") }
    if days < 7 { key = "days_ago"; count = days }
    else if days < 14 { key = "week_ago"; count = 1 }
    else if Double(days) < 30.44 { key = "weeks_ago"; count = days / 7 }
    else if Double(days) < 60.88 { key = "month_ago"; count = 1 }
    else if Double(days) < 365.25 { key = "months_ago"; count = Int(Double(days) / 30.44) }
    else {
      let display = DateFormatter()
      display.setLocalizedDateFormatFromTemplate("MMM yyyy")
      return display.string(from: date)
    }
    return "\(count) \(L.t("walletconnect.simulation.formatted_dates.\(key)"))"
  }

  private func graph(_ query: String, variables: [String: Any]) async throws -> [String: Any] {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw RPCError.badResponse }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let result = envelope["data"] as? [String: Any] else { throw RPCError.badResponse }
    return result
  }

  @MainActor private func resolveAssets(_ result: DappSimulationResult) async {
    guard let changes = result.simulation else { return }
    let assets = (changes.inbound ?? []).compactMap(\.asset) + (changes.out ?? []).compactMap(\.asset) + (changes.approvals ?? []).compactMap(\.asset)
    let networks = (try? await BackendNetworksClient().fetchNetworks()) ?? []
    for asset in assets where asset.type != "NFT" {
      guard let address = asset.assetCode, externalAssets[address.lowercased()] == nil else { continue }
      let id = networks.first { $0.name.caseInsensitiveCompare(asset.network ?? "") == .orderedSame }?.id ?? chainID
      let currency = NativeCurrency.selected.code.lowercased()
      func apply(_ token: [String: Any]) {
        let colors = token["colors"] as? [String: String]
        externalAssets[address.lowercased()] = DappExternalAsset(iconUrl: token["iconUrl"] as? String, symbol: token["symbol"] as? String, color: colors?["primary"] ?? colors?["fallback"])
      }
      let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { iconUrl symbol colors { primary fallback } } }"
      if let cached = ExternalTokenCache.cached(address: address, chainID: id, currency: currency, query: query) { apply(cached) }
      if let token = try? await ExternalTokenCache.fetch(address: address, chainID: id, currency: currency, query: query) { apply(token) }
    }
  }
  @MainActor private func loadSimulation() async {
    let variables: [String: Any]
    let query: String
    let operation: String
    switch request.kind {
    case .sendTransaction(let transaction):
      var input: [String: String] = [
        "from": transaction.from, "data": transaction.data ?? "0x", "value": transaction.value ?? "0x0"
      ]
      if let to = transaction.to { input["to"] = to }
      variables = ["chainId": chainID, "transactions": [input],
                   "domain": request.origin.absoluteString, "currency": NativeCurrency.selected.code.lowercased()]
      query = DappSimulationResult.query
      operation = "simulateTransactions"
    case .signTypedData(let json, let address, let method):
      variables = ["address": address, "chainId": chainID,
                   "message": ["method": method, "params": [json]],
                   "domain": request.origin.absoluteString]
      query = DappSimulationResult.messageQuery
      operation = "simulateMessage"
    default: return
    }
    simulationLoading = true
    simulationFailed = false
    defer { simulationLoading = false }
    do {
      if case .sendTransaction(let transaction) = request.kind {
        simulationNonce = try? await TransferNetwork.broadcasting(chainId: chainID)?.rpc.nonce(address: transaction.from)
      }
      let data = try await TransactionSimulationClient.request(query: query, operation: operation, variables: variables)
      let payload = try JSONDecoder().decode(DappSimulationEnvelope.self, from: data).data
      guard var result = operation == "simulateMessage" ? payload?.simulateMessage : payload?.simulateTransactions?.first ?? nil else {
        throw RPCError.badResponse
      }
      if result.simulation == nil && result.error == nil {
        result.simulation = .init(inbound: [], out: [], approvals: [], meta: nil)
      }
      simulation = result
      await resolveAssets(result)
    } catch {
      simulationFailed = true
    }
  }
  @MainActor private func refreshBalance() async {
    guard case .sendTransaction(let transaction) = request.kind,
          let network = TransferNetwork.broadcasting(chainId: chainID) else { return }
    if let balance = try? await network.rpc.balance(address: transaction.from) {
      balanceWei = balance
    }
  }

  @MainActor private func pollGas() async {
    guard isTransaction else { return }
    await loadGas()
    let interval: Duration
    switch chainID {
    case 137: interval = .seconds(2)
    case 42161, 56: interval = .seconds(3)
    default: interval = .seconds(5)
    }
    while !Task.isCancelled {
      do { try await Task.sleep(for: interval) } catch { return }
      guard let network = TransferNetwork.broadcasting(chainId: chainID) else { continue }
      if let updated = try? await SendGasSuggestions.fetch(network: network), !Task.isCancelled {
        suggestions = updated
        if gasLimit == nil { await loadGas(recoveredSuggestions: updated) }
      }
    }
  }

  @MainActor private func loadGas(recoveredSuggestions: SendGasSuggestions? = nil) async {
    guard case .sendTransaction(let transaction) = request.kind else { return }
    gasError = nil
    do {
      guard let network = TransferNetwork.broadcasting(chainId: chainID) else { throw RPCError.badResponse }
      let rpc = network.rpc
      guard try await rpc.chainID() == chainID else { throw RPCError.badResponse }
      balanceWei = try await rpc.balance(address: transaction.from)
      async let fetchedSuggestions: SendGasSuggestions = {
        if let recoveredSuggestions { return recoveredSuggestions }
        return try await SendGasSuggestions.fetch(network: network)
      }()
      let limit: Decimal
      if let gas = transaction.gas, let supplied = Decimal(hexQuantity: gas) { limit = supplied }
      else {
        let data = transaction.data.flatMap { Data(hexString: $0.hasPrefix("0x") ? String($0.dropFirst(2)) : $0) }
        limit = try await rpc.estimateGas(from: transaction.from, to: transaction.to, value: transaction.value.flatMap(Decimal.init(hexQuantity:)), data: data)
      }
      guard limit > 0, limit <= Decimal(Int.max) else { throw RPCError.badResponse }
      gasLimit = NSDecimalNumber(decimal: limit).intValue
      suggestions = try await fetchedSuggestions
    } catch {
      if recoveredSuggestions == nil { suggestions = nil }
      gasLimit = nil
      gasError = error.localizedDescription
    }
  }
}

private struct DappSimulationSpinner: View {
  @State private var rotating = false

  var body: some View {
    RText("􀬨", .sub15, weight: .bold, token: .label)
      .rotationEffect(.degrees(rotating ? 360 : 0))
      .frame(width: 20, height: 20)
      .onAppear {
        withAnimation(.linear(duration: 2.1).repeatForever(autoreverses: false)) {
          rotating = true
        }
      }
  }
}

private struct DappCardSurface: ViewModifier {
  let colorScheme: ColorScheme
  let fullyExpanded: Bool

  func body(content: Content) -> some View {
    let surface = colorScheme == .dark ? Color.white10 : Color(hex: 0xFBFCFD)
    content
      .background(surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
      .overlay(alignment: .top) {
        LinearGradient(colors: [surface, surface.opacity(0)], startPoint: .top, endPoint: .bottom)
          .frame(height: 20).allowsHitTesting(false)
      }
      .overlay(alignment: .bottom) {
        LinearGradient(colors: [surface, surface.opacity(0)], startPoint: .bottom, endPoint: .top)
          .frame(height: 20).allowsHitTesting(false)
      }
      .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(
        colorScheme == .dark ? Color(hex: fullyExpanded ? 0x242527 : 0x1F2023) : Color(hex: fullyExpanded ? 0xFBFCFD : 0xF5F7F8),
        lineWidth: 1.5
      ))
      .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
      .shadow(color: .black.opacity(fullyExpanded ? (colorScheme == .dark ? 0.9 : 0.16) : 0), radius: 15, x: 0, y: 10)
  }
}

private struct DappSimulationEnvelope: Decodable {
  struct Payload: Decodable {
    let simulateTransactions: [DappSimulationResult?]?
    let simulateMessage: DappSimulationResult?
  }
  let data: Payload?
}

private struct DappExternalAsset {
  let iconUrl: String?
  let symbol: String?
  let color: String?
}

private struct DappSimulationAsset: Decodable {
  let assetCode: String?
  let network: String?
  let type: String?
  let decimals: Int?
  let iconURL: String?
  let name: String?
  let symbol: String?
}

private struct DappSimulationResult: Decodable {
  struct Failure: Decodable { let type: String? }
  struct Scan: Decodable { let result: String? }
  struct Target: Decodable {
    let address: String?
    let name: String?
    let function: String?
    let created: String?
    let sourceCodeStatus: String?
  }
  struct Change: Decodable {
    let asset: DappSimulationAsset?
    let quantity: String?
    let price: Double?
  }
  struct Approval: Decodable {
    let asset: DappSimulationAsset?
    let quantityAllowed: String?
  }
  struct Changes: Decodable {
    struct Meta: Decodable { let to: Target?; let transferTo: Target? }
    let inbound: [Change]?
    let out: [Change]?
    let approvals: [Approval]?
    let meta: Meta?
    enum CodingKeys: String, CodingKey { case inbound = "in", out, approvals, meta }
  }
  let error: Failure?
  let scanning: Scan?
  var simulation: Changes?

  static let query = """
    query simulateTransactions($chainId: Int!, $transactions: [Transaction!], $domain: String, $currency: String) {
      simulateTransactions(chainID: $chainId, transactions: $transactions, domain: $domain, currency: $currency) {
        error { type }
        scanning { result description }
        simulation {
          in { asset { assetCode decimals iconURL name network symbol type } quantity price }
          out { asset { assetCode decimals iconURL name network symbol type } quantity price }
          approvals { asset { assetCode decimals iconURL name network symbol type } quantityAllowed }
          meta { to { address name function created sourceCodeStatus } transferTo { address } }
        }
      }
    }
    """

  static let messageQuery = """
    query simulateMessage($address: String!, $chainId: Int!, $message: Message!, $domain: String!) {
      simulateMessage(address: $address, chainID: $chainId, message: $message, domain: $domain) {
        error { type }
        scanning { result description }
        simulation {
          in { asset { assetCode decimals iconURL name network symbol type } quantity price }
          out { asset { assetCode decimals iconURL name network symbol type } quantity price }
          approvals { asset { assetCode decimals iconURL name network symbol type } quantityAllowed }
          meta { to { address name function created sourceCodeStatus } }
        }
      }
    }
    """
}
