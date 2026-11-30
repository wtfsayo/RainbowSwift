// Port of src/screens/claimables/ClaimPanel.tsx
import SwiftUI

private enum ClaimGasStatus {
  case estimating, insufficient, error, ready
}

// Port of src/screens/claimables/transaction/components/ClaimCustomization.tsx
private struct ClaimOutputToken {
  let symbol: String
  let name: String
  let icon: URL?
  let decimals: Int
  let native: Bool
  let networks: [Int: String]
}

struct ClaimClaimablePanel: View {
  let claimable: AddysClaimable
  let address: String
  var onClaimed: () -> Void = {}
  var onSponsoredSettled: () -> Void = {}
  @Environment(AppModel.self) private var model
  @Environment(AppRouter.self) private var router
  @Environment(\.panModalDismiss) private var dismiss
  @State private var busy = false
  @State private var submitted = false
  @State private var sponsoredPending = false
  @State private var direct = ClaimSequence.DirectRecovery(completed: 0, hash: nil, signed: nil, nonce: nil,
    broadcastAttempted: nil, accepted: nil)
  @Environment(\.colorScheme) private var colorScheme
  @State private var networks = BackendNetworksStore.currentNetworks
  @State private var gasStatus: ClaimGasStatus = .estimating
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var outputSymbol: String?
  @State private var outputChain: Int?
  @State private var outputInitialized = false
  @State private var outputInitial = true
  @State private var usdcNetworks: [Int: String] = [:]
  @State private var quote: SwapQuote?
  @State private var quoteError: String?
  @State private var quoteNativeValue: String?
  @State private var sequence: ClaimSequence.SequentialState?
  @State private var gasFeeDisplay: String?
  @State private var error: String?
  @State private var swapFailed = false
  @State private var showingNetworks = false

  private var gasRefreshKey: String {
    let asset = model.assetStore.userAssets?.first { $0.chainId == claimable.network && $0.isNativeAsset }
    return "\(outputKey):\(asset?.amount.description ?? ""):\(asset?.priceUSD?.description ?? ""):\(currencyCode):\(busy)"
  }

  private var canClaim: Bool {
    ClaimableEligibility.supports(actionType: claimable.actionType, hasActions: !(claimable.actions?.isEmpty ?? true)) &&
      (claimable.actionType == "sponsored" || TransferNetwork.broadcasting(chainId: claimable.network) != nil) &&
      model.account?.isReadOnly == false && model.account?.address.lowercased() == address.lowercased()
  }

  private var swapEnabled: Bool {
    claimable.actionType == "transaction" &&
      claimable.type.replacingOccurrences(of: "_", with: "-") != "rainbow-super-token-creator-fees"
  }

  private var sourceAsset: AddysClaimable.Asset? { claimable.asset ?? claimable.assets.first?.asset }

  private var outputTokens: [ClaimOutputToken] {
    var tokens: [String: ClaimOutputToken] = [:]
    for network in networks {
      guard let asset = network.nativeAsset else { continue }
      let previous = tokens[asset.symbol]
      var mappings = previous?.networks ?? [:]
      mappings[network.id] = asset.address
      tokens[asset.symbol] = ClaimOutputToken(symbol: asset.symbol, name: asset.name,
        icon: asset.iconURL.flatMap(URL.init(string:)), decimals: asset.decimals, native: true, networks: mappings)
    }
    if let asset = sourceAsset {
      var mappings = Dictionary(uniqueKeysWithValues: (asset.networks ?? [:]).compactMap { key, value in
        Int(key).map { ($0, value.address) }
      })
      mappings[claimable.network] = mappings[claimable.network] ?? asset.assetCode
      let native = asset.assetCode.lowercased() == "eth" ||
        asset.assetCode.lowercased() == SwapSigner.native ||
        networks.first(where: { $0.id == claimable.network })?.nativeAsset?.address.lowercased() == asset.assetCode.lowercased()
      tokens[asset.symbol] = ClaimOutputToken(symbol: asset.symbol, name: asset.name,
        icon: asset.iconURL.flatMap(URL.init(string:)), decimals: asset.decimals, native: native, networks: mappings)
    }
    if !usdcNetworks.isEmpty {
      tokens["USDC"] = ClaimOutputToken(symbol: "USDC", name: "USD Coin",
        icon: URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png"),
        decimals: 6, native: false, networks: usdcNetworks)
    }
    return tokens.values.sorted { $0.name > $1.name }
  }

  private var outputToken: ClaimOutputToken? { outputTokens.first { $0.symbol == outputSymbol } }
  private var requiresSwap: Bool {
    swapEnabled && outputSymbol != nil && outputChain != nil &&
      (outputSymbol != sourceAsset?.symbol || outputChain != claimable.network)
  }
  private var outputKey: String { "\(outputSymbol ?? ""):\(outputChain ?? 0):\(outputInitialized)" }

  private func resetOutput() {
    quoteNativeValue = nil
    outputSymbol = sourceAsset?.symbol
    outputChain = claimable.network
    outputInitial = true
  }

  private var recovery: ClaimSequence.Recovery {
    ClaimSequence.Recovery(address: address, chainID: claimable.network, claimID: claimable.uniqueID)
  }


  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        VStack(spacing: 10) {
          RText(headerTitle, .title20, weight: .heavy,
                token: submitted ? .green : (error != nil ? .red : .label))
          if claimable.type.replacingOccurrences(of: "_", with: "-") == "merkl-claimable" {
            RText(L.t("claimables.panel.merkl_claimable_description", ["assetSymbols": claimable.assets.prefix(2).map(\.asset.symbol).joined(separator: " / ")]), .caption13, weight: .semibold, token: .labelTertiary)
          }
          if claimable.type.replacingOccurrences(of: "_", with: "-") == "rainbow-super-token-creator-fees" {
            RText(L.t("claimables.panel.rainbow_token_launcher"), .caption13, weight: .semibold, token: .labelTertiary)
          }
        }
        HStack {
          AsyncImage(url: URL(string: claimable.dapp.iconURL)) { image in image.resizable().scaledToFill() }
            placeholder: { RColor.fill }
            .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 10))
          Spacer()
        }
      }.padding(.horizontal, 24).padding(.top, 24)
      VStack(spacing: 42) {
        VStack(spacing: 20) {
          VStack(spacing: 32) {
            if claimable.assets.count == 1 {
              singleClaimValue
            } else {
              RText(AmountFormatting.nativeDisplay(claimable.totalValue, currency: currency), .heading44, weight: .black)
            }
          if claimable.assets.count > 1 {
            VStack(spacing: 4) {
              ForEach(Array(claimable.assets.enumerated()), id: \.offset) { index, asset in
                let highlighted = claimable.assets.count <= 2 || index % 2 == 1
                let tint: Color = colorScheme == .dark ? .white : RColor.Wallet.nearBlack
                HStack(spacing: 12) {
                  RainbowCoinIcon(icon: asset.asset.iconURL.flatMap(URL.init(string:)), symbol: asset.asset.symbol, size: 24,
                    chainBadge: claimable.network == 1 ? nil : networks.first(where: { $0.id == claimable.network })?.icons?.badgeURL.flatMap(URL.init(string:)))
                  RText(AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: asset.amount, decimals: asset.asset.decimals) ?? 0, decimals: asset.asset.decimals, symbol: asset.asset.symbol), .body17, weight: .semibold)
                  Spacer()
                  RText(AmountFormatting.nativeDisplay(asset.usdValue, currency: currency), .body17, weight: .bold)
                }
                .padding(.vertical, 12).padding(.leading, 10).padding(.trailing, 12)
                .background(highlighted ? tint.opacity(0.025) : .clear, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(highlighted ? tint.opacity(0.01) : .clear, lineWidth: 1))
              }
            }.padding(.horizontal, 8)
          }
          }
          if swapEnabled { customization }
        }
        Group {
        if claimable.actionType == "sponsored" {
          if submitted {
            ClaimDoneButton { dismiss() }
          } else {
            DelegationHoldToActivateButton(backgroundColor: Color.blue50,
              disabledBackgroundColor: Color.blue50.opacity(0.2), isProcessing: busy,
              label: sponsoredLabel, processingLabel: L.t("claimables.panel.claim_in_progress"),
              showBiometryIcon: error == nil, height: 48, accessibilityID: "claim-button") {
                guard router.allowsWalletAction(inSheet: true, isReadOnly: model.account?.isReadOnly == true) else { return }
                Task { await claim() }
              }
            .frame(width: UIScreen.main.bounds.width - 52)
          }
        } else {
          VStack(spacing: 12) {
            if submitted || swapFailed {
              ClaimDoneButton { dismiss() }
            } else {
              DelegationHoldToActivateButton(backgroundColor: Color.blue50,
                disabledBackgroundColor: Color.blue50.opacity(0.2),
                disabled: gasStatus != .ready || (swapEnabled && (outputChain == nil || outputToken == nil || (requiresSwap && quote == nil && sequence == nil))), isProcessing: busy,
                label: transactionLabel, processingLabel: L.t("claimables.panel.claim_in_progress"),
                showBiometryIcon: gasStatus == .ready && error == nil, height: 48, accessibilityID: "claim-button") {
                  guard router.allowsWalletAction(inSheet: true, isReadOnly: model.account?.isReadOnly == true) else { return }
                  Task { await claim() }
                }
              .frame(width: UIScreen.main.bounds.width - 52)
              if !busy, gasStatus == .ready, let gasFeeDisplay,
                 let network = TransferNetwork.broadcasting(chainId: claimable.network) {
                RText("􀵟 " + L.t("claimables.panel.amount_to_claim_on_network", ["amount": gasFeeDisplay, "network": network.name]), .caption13, weight: .bold, token: .labelQuaternary)
                  .padding(.top, 8)
              }
            }
          }
        }
        }
        .padding(.horizontal, 18)
      }.padding(.top, 44).padding(.bottom, 24)
    }
    .frame(maxWidth: .infinity)
    .background(RColor.surfaceSecondaryElevated)
    .task {
      if let fetched = try? await BackendNetworksClient().fetchNetworks() { networks = fetched }
      if let usdc = try? await TokenNetworkCatalogue.fetch(address: "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48", chainID: 1) {
        usdcNetworks = usdc.networks.mapValues(\.address)
      }
    }
    .task(id: claimable.uniqueID) {
      if let recovery = ClaimSequence.restoreDirect(recovery, actionCount: claimable.actions?.count ?? 0) {
        direct = recovery
        if recovery.hash != nil { gasStatus = .ready }
        if recovery.completed == (claimable.actions?.count ?? 0) {
          submitted = true
          onClaimed()
        }
      }
      if let recovery = recovery.restoreSwap(),
         recovery.sequence.completed < recovery.sequence.calls.count {
        outputSymbol = recovery.outputSymbol
        outputChain = recovery.outputChain
        outputInitial = false
        sequence = recovery.sequence
        gasStatus = .ready
      } else {
        resetOutput()
      }
      outputInitialized = true
    }
    .task(id: gasRefreshKey) {
      guard outputInitialized, claimable.actionType != "sponsored", !busy, !submitted, !swapFailed,
            direct.hash == nil, (sequence?.completed ?? 0) == 0, sequence?.pendingHash == nil else { return }
      await updateQuoteAndGas()
      while !Task.isCancelled {
        // RN meteorology.ts:84 refetches gas data every 12 seconds.
        do { try await Task.sleep(for: .seconds(12)) } catch { return }
        guard !busy, !submitted, !swapFailed, (sequence?.completed ?? 0) == 0,
              sequence?.pendingHash == nil, !requiresSwap || quote != nil else { continue }
        await estimateGas()
      }
    }
    .overlay {
      Toast(text: submitted ? headerTitle : ((claimable.actionType == "sponsored" ? error : nil) ?? L.t("claimables.panel.claim_in_progress")),
            isVisible: busy || submitted || (claimable.actionType == "sponsored" && error != nil))
    }
    .watchingModeAlert(inSheet: true)
  }

  private var headerTitle: String {
    if claimable.type.replacingOccurrences(of: "_", with: "-") == "rainbow-super-token-creator-fees", !submitted, !busy, error == nil {
      return L.t("claimables.panel.creator_lp_fees")
    }
    if submitted { return L.t(sponsoredPending ? "claimables.panel.tokens_on_the_way" : "claimables.panel.claimed") }
    if busy { return L.t("claimables.panel.claiming") }
    if error != nil {
      if swapFailed {
        return L.t("claimables.panel.swap_failed")
      }
      return L.t("claimables.panel.claiming_failed")
    }
    return L.t("claimables.panel.claim")
  }

  private var singleClaimValue: some View {
    Group {
      if let token = outputToken, let chain = outputChain {
        HStack(spacing: 8) {
          RainbowCoinIcon(icon: token.icon, symbol: token.symbol,
            chainBadge: chain == 1 ? nil : networks.first(where: { $0.id == chain })?.icons?.badgeURL.flatMap(URL.init(string:)))
          if let value = requiresSwap ? quoteNativeValue : AmountFormatting.nativeDisplay(claimable.totalValue, currency: currency) {
            RText(value, .heading44, weight: .black)
          } else {
            claimValueSkeleton(width: 200, height: 31)
          }
        }
      } else {
        claimValueSkeleton(width: 248, height: 40)
      }
    }
  }

  private func claimValueSkeleton(width: CGFloat, height: CGFloat) -> some View {
    ClaimValueShimmer().frame(width: width, height: height)
  }

  private var quotedValue: String? {
    guard requiresSwap, let quote, let token = outputToken else { return nil }
    return AmountFormatting.plainString(AmountFormatting.decimalAmount(raw: quote.buyAmountMinusFees ?? quote.buyAmount, decimals: token.decimals) ?? 0)
  }

  private var customization: some View {
    HStack(spacing: 5) {
      RText(L.t("claimables.panel.receive"), .body17, weight: .bold, token: .labelTertiary)
      Menu {
        Button { resetOutput() } label: { Label(L.t("claimables.panel.reset"), systemImage: "arrow.counterclockwise") }
        // ClaimCustomization.tsx:133-175 filters ETH separately and sorts names descending.
        ForEach(outputTokens.filter { token in
          guard token.symbol != outputSymbol else { return false }
          if token.symbol == "ETH" {
            return !token.native || outputInitial || outputChain == nil || token.networks[outputChain ?? 0] != nil
          }
          if token.native { return outputChain != nil && token.networks[outputChain ?? 0] != nil }
          return outputInitial || outputChain == nil || token.networks[outputChain ?? 0] != nil
        }.sorted { $0.name > $1.name }, id: \.symbol) { token in
          Button { quoteNativeValue = nil; outputSymbol = token.symbol; if token.networks[outputChain ?? 0] == nil { outputChain = nil }; outputInitial = false } label: {
            HStack {
              AsyncImage(url: token.icon) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
                .frame(width: 20, height: 20).clipShape(Circle())
              Text(token.name)
            }
          }
        }
      } label: {
        HStack(spacing: 4) {
          RText(outputSymbol ?? L.t("claimables.panel.a_token"), .body17, weight: .heavy, token: outputInitial ? .labelQuaternary : .label)
          Image(systemName: "chevron.down").font(.caption2.weight(.heavy)).foregroundStyle(RColor.labelSecondary)
        }.padding(.horizontal, 7).frame(height: 28)
          .background(RColor.Claimables.surface, in: RoundedRectangle(cornerRadius: 12))
          .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(RColor.Claimables.surface, lineWidth: 1.33))
      }
      RText(L.t("claimables.panel.on"), .body17, weight: .bold, token: .labelTertiary)
      Button { showingNetworks = true } label: {
        HStack(spacing: 4) {
          if let badge = networks.first(where: { $0.id == outputChain })?.icons?.badgeURL.flatMap(URL.init(string:)) {
            AsyncImage(url: badge) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
              .frame(width: 16, height: 16).clipShape(Circle())
          }
          RText(networks.first(where: { $0.id == outputChain })?.label ?? L.t("claimables.panel.select_a_network"), .body17, weight: .heavy, token: outputInitial ? .labelQuaternary : .label)
          Image(systemName: "chevron.down").font(.caption2.weight(.heavy)).foregroundStyle(RColor.labelSecondary)
        }.padding(.horizontal, 7).frame(height: 28)
          .background(RColor.Claimables.surface, in: RoundedRectangle(cornerRadius: 12))
          .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(RColor.Claimables.surface, lineWidth: 1.33))
      }
    }
    .disabled(busy || submitted || swapFailed || direct.hash != nil || (sequence?.completed ?? 0) > 0 || sequence?.pendingHash != nil)
    .panModalSheet(isPresented: $showingNetworks, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.7,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      NetworkSelector(
        selected: Binding(get: { outputChain }, set: { _ in }),
        onSelect: { chain in
          guard let chain else { return }
          quoteNativeValue = nil
          outputChain = chain
          if outputToken?.networks[chain] == nil { outputSymbol = nil }
          outputInitial = false
          showingNetworks = false
        },
        allowedNetworks: networks.filter { network in
          outputInitial || (network.id != outputChain && (outputToken == nil || outputToken?.networks[network.id] != nil))
        }.map(\.id),
        mastheadAction: AnyView(Button {
          resetOutput()
          showingNetworks = false
        } label: {
          RText(L.t("claimables.panel.reset"), .body17, weight: .bold)
            .frame(maxWidth: .infinity).frame(height: 48)
            .overlay(alignment: .leading) {
              RText("􀅉", RainbowType(size: 23, lineHeight: 28, tracking: 0, weight: .bold), token: .labelTertiary)
                .padding(.leading, 20)
            }
            .background(RColor.fill.opacity(0.1), in: Capsule())
            .overlay(Capsule().stroke(RColor.labelSecondary.opacity(0.02), lineWidth: 4.0 / 3.0))
        }.buttonStyle(.pressAnimation(scaleTo: 0.94)))
      )
    }
  }

  @MainActor private func updateQuoteAndGas() async {
    let key = outputKey
    quote = nil
    sequence = nil
    quoteError = nil
    quoteNativeValue = nil
    gasStatus = .estimating
    guard !swapEnabled || (outputToken != nil && outputChain != nil) else { return }
    if requiresSwap {
      guard let input = claimable.assets.first, let output = outputToken,
            let chain = outputChain, let destination = output.networks[chain] else { return }
      let source = input.asset
      let sourceNative = source.assetCode.lowercased() == "eth" || source.assetCode.lowercased() == SwapSigner.native ||
        networks.first(where: { $0.id == claimable.network })?.nativeAsset?.address.lowercased() == source.assetCode.lowercased()
      let bips = SwapSlippage.defaultBips(chainId: claimable.network, remoteConfig: remoteConfig)
      let request = SwapQuoteRequest(chainId: claimable.network, toChainId: chain, fromAddress: address,
        sellTokenAddress: sourceNative ? SwapSigner.native : source.assetCode,
        buyTokenAddress: output.native ? SwapSigner.native : destination,
        sellAmount: input.amount, buyAmount: nil, slippage: AmountFormatting.plainString(Decimal(bips) / 100),
        currency: currencyCode, feePercentageBasisPoints: 0)
      do {
        let result = try await SwapQuoteClient().quote(request)
        guard !Task.isCancelled, outputKey == key else { return }
        guard result.chainId == claimable.network, result.from.lowercased() == address.lowercased(),
              result.sellTokenAddress.lowercased() == request.sellTokenAddress.lowercased(),
              result.buyTokenAddress.lowercased() == request.buyTokenAddress.lowercased(),
              result.sellAmount == input.amount, result.swapType != "cross-chain" || result.targets(address) else {
          throw SwapExecutionError.invalidQuote
        }
        quote = result
        let priceQuery = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { price { value } } }"
        if let metadata = try? await ExternalTokenCache.fetch(address: destination, chainID: chain, currency: currencyCode, query: priceQuery),
           let price = (metadata["price"] as? [String: Any])?["value"] as? NSNumber,
           !Task.isCancelled, outputKey == key {
          let amount = AmountFormatting.decimalAmount(raw: result.buyAmountMinusFees ?? result.buyAmount, decimals: output.decimals) ?? 0
          quoteNativeValue = AmountFormatting.nativeDisplay(amount * price.decimalValue, currency: currency)
        }
      } catch {
        guard !Task.isCancelled, outputKey == key else { return }
        quoteError = (error as? SwapQuoteClient.QuoteFailure)?.error_code == 504
          ? L.t("claimables.panel.no_route_found") : L.t("claimables.panel.quote_error")
        return
      }
    }
    guard !Task.isCancelled, outputKey == key else { return }
    await estimateGas()
  }

  private var transactionLabel: String {
    if swapEnabled && outputChain == nil { return L.t("claimables.panel.select_a_network") }
    if swapEnabled && outputToken == nil { return L.t("claimables.panel.select_a_token") }
    if requiresSwap && quote == nil && sequence == nil { return quoteError ?? L.t("claimables.panel.fetching_quote") }
    if requiresSwap && quote == nil && sequence != nil { return L.t("points.points.try_again") }
    switch gasStatus {
    case .estimating: return L.t("claimables.panel.estimating_gas_fee")
    case .insufficient: return L.t("claimables.panel.insufficient_funds")
    case .error: return L.t("claimables.panel.gas_error")
    case .ready:
      if error != nil { return L.t("points.points.try_again") }
      if requiresSwap, let value = quotedValue, let token = outputToken {
        let formatted = AmountFormatting.balanceDisplay(Decimal(string: value) ?? 0, decimals: token.decimals, symbol: token.symbol)
        return L.t("claimables.panel.claim_amount", ["amount": formatted])
      }
      return claimable.assets.count > 1 ? L.t("claimables.panel.hold_to_claim") : sponsoredLabel
    }
  }

  @MainActor private func estimateGas() async {
    let key = outputKey
    let hadEstimate = gasStatus == .ready || gasStatus == .insufficient
    if !hadEstimate { gasStatus = .estimating }
    do {
      guard let network = TransferNetwork.broadcasting(chainId: claimable.network),
            let actions = claimable.actions, !actions.isEmpty else { throw RPCError.badResponse }
      let claimCalls: [SwapSigner.Call] = try actions.dropFirst(direct.completed).map { action in
        guard (action.chainID ?? claimable.network) == network.chainID,
              let to = action.addressTo, AddressValidation.isValidAddress(to),
              let data = action.calldata, let bytes = Data(hexString: data) else { throw RPCError.badResponse }
        return SwapSigner.Call(to: to, value: "0", data: bytes)
      }
      let allCalls: [SwapSigner.Call]
      if requiresSwap {
        guard let quote else { throw SwapExecutionError.invalidQuote }
        let prepared = try await ClaimSequence.prepareSequential(claims: claimCalls, quote: quote, owner: address, network: network)
        guard !Task.isCancelled, outputKey == key, !busy, !submitted, !swapFailed,
              (sequence?.completed ?? 0) == 0, sequence?.pendingHash == nil else { return }
        sequence = prepared
        allCalls = prepared.calls
      } else {
        allCalls = claimCalls
      }
      let calls: [[String: String]] = allCalls.map { call in
        let digits = Data.bigEndianDecimal(call.value).hexString.drop { $0 == "0" }
        return ["from": address, "to": call.to, "data": "0x" + call.data.hexString,
                "value": digits.isEmpty ? "0x0" : "0x" + String(digits)]
      }
      async let limits = TransactionSimulationClient.estimates(chainID: network.chainID, transactions: calls,
        support: networks.first { $0.id == network.chainID }?.enabledServices?.simulation)
      async let settings = GasSuggestions.fetch(network: network)
      async let balance = network.rpc.balance(address: address)
      let (estimates, prices, funds) = try await (limits, settings, balance)
      var gas = Decimal.zero
      for (index, estimate) in estimates.enumerated() {
        if let estimate, estimate > 0 {
          gas += estimate
        } else if requiresSwap, index >= claimCalls.count, let quote {
          let call = allCalls[index]
          if index == allCalls.count - 1 {
            gas += Decimal(try await ClaimSequence.estimateClaimSwapGasLimit(quote, call: call, owner: address,
              network: network, networks: networks,
              approval: allCalls.count > claimCalls.count + 1 ? allCalls[claimCalls.count] : nil).gas)
          } else {
            var data = call.data
            data.replaceSubrange((data.count - 32)..<data.count, with: Data(repeating: 0xff, count: 32))
            gas += await GasPolicy.approvalLimit(rpc: network.rpc, from: address, token: call.to, data: data)
          }
        } else {
          throw RPCError.badResponse
        }
      }
      guard !Task.isCancelled, outputKey == key, !busy, !submitted, !swapFailed,
            (sequence?.completed ?? 0) == 0, sequence?.pendingHash == nil else { return }
      let fee = gas * prices.maxFee(for: .fast)
      let native = networks.first { $0.id == network.chainID }?.nativeAsset
      if let native, let asset = model.assetStore.userAssets?.first(where: { $0.chainId == network.chainID && $0.isNativeAsset }),
         let price = asset.priceUSD, price > 0 {
        gasFeeDisplay = AmountFormatting.nativeDisplay(fee / pow(10, native.decimals) * Decimal(price), currency: currency)
      } else {
        gasFeeDisplay = AmountFormatting.plainString(fee / 1_000_000_000) + " Gwei"
      }
      gasStatus = funds >= fee ? .ready : .insufficient
    } catch {
      guard !Task.isCancelled, outputKey == key, !busy, !submitted, !swapFailed else { return }
      if !hadEstimate { gasStatus = .error }
    }
  }

  private var sponsoredLabel: String {
    if error != nil { return L.t("points.points.try_again") }
    guard let asset = claimable.assets.first else { return L.t("claimables.panel.claim") }
    let amount = AmountFormatting.balanceDisplay(
      AmountFormatting.decimalAmount(raw: asset.amount, decimals: asset.asset.decimals) ?? 0,
      decimals: asset.asset.decimals, symbol: asset.asset.symbol)
    return L.t("claimables.panel.claim_amount", ["amount": amount])
  }

  @MainActor private func claim() async {
    guard canClaim, !busy, let actions = claimable.actions, !actions.isEmpty else { return }
    busy = true
    error = nil
    defer {
      busy = false
      if claimable.actionType == "sponsored" { onSponsoredSettled() }
    }
    do {
      if claimable.actionType == "sponsored" {
        sponsoredPending = try await ClaimSequence.executeSponsored(actions[0], owner: address,
          isLedger: model.account?.ledgerDeviceID != nil, canClaim: { canClaim })
        submitted = true
        onClaimed()
        return
      }
      guard let network = TransferNetwork.broadcasting(chainId: claimable.network) else { throw RPCError.badResponse }
      try await ClaimSequence.validate(actions: actions, chainID: claimable.network, network: network)
      if requiresSwap {
        guard var running = sequence, let outputSymbol, let outputChain else { throw SwapExecutionError.invalidQuote }
        try await ClaimSequence.executeClaimSwap(&running, claimCount: actions.count, owner: address,
          network: network, recovery: recovery, outputSymbol: outputSymbol, outputChain: outputChain,
          onProgress: { sequence = $0 }, onSwapFailed: { swapFailed = true })
        submitted = true
        onClaimed()
        return
      }
      var running = direct
      try await ClaimSequence.executeDirect(&running, actions: actions, owner: address, network: network,
        recovery: recovery, canClaim: { canClaim }) { progress in
        direct = progress
      }
      submitted = true
      onClaimed()
    } catch {
      self.error = error.localizedDescription
    }
  }

}

private struct ClaimDoneButton: View {
  let action: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @State private var shimmerOffset: CGFloat = -1.5

  var body: some View {
    Button(action: action) {
      GeometryReader { geometry in
        ZStack {
          Capsule()
            // ClaimButton.tsx:64-67 uses rgba(41, 90, 247, 1).
            .fill(RColor.Wallet.claimButton)
            .shadow(color: colorScheme == .dark ? RColor.Wallet.black40 : RColor.Wallet.claimButton.opacity(0.4), radius: 15, y: 10)
            .shadow(color: RColor.Wallet.black02, radius: 3, y: 2)
          RText(L.t("button.done"), .title20, weight: .heavy, color: .white)
            .shadow(color: colorScheme == .dark ? RColor.Wallet.white30 : .clear, radius: 16)
          LinearGradient(colors: [.clear, RColor.Wallet.white20, .clear],
                         startPoint: .trailing, endPoint: .leading)
            .frame(width: geometry.size.width)
            .offset(x: geometry.size.width * shimmerOffset)
            .allowsHitTesting(false)
            .clipShape(Capsule())
        }
      }
      .frame(width: UIScreen.main.bounds.width - 52, height: 48)
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
    .onAppear {
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
        shimmerOffset = 1.5
      }
    }
  }
}


private struct ClaimValueShimmer: View {
  @State private var phase: CGFloat = -1.5

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        RColor.Claimables.surface
        LinearGradient(colors: [.clear, RColor.Wallet.white20, .clear], startPoint: .trailing, endPoint: .leading)
          .frame(width: geometry.size.width)
          .offset(x: phase * geometry.size.width)
      }
      .clipShape(RoundedRectangle(cornerRadius: 20))
    }
    .onAppear {
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
        phase = 1.5
      }
    }
  }
}
