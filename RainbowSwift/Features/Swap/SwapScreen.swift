// Port of src/__swaps__/screens/Swap/Swap.tsx
// Page (iOS screen-corner radius, clipped)
// ├── SwapNavbar
// ├── input asset bubble (width screen−24, height 104, radius 30)
// │   └── icon, amount, asset selector; native value and balance (stack 16)
// ├── FlipButton (30 × 30, radius 15)
// ├── output asset bubble (width screen−24, height 104, radius 30)
// ├── slider (height 16, width screen−40), keyboard (height 209)
// └── review panel (height 412), gas panel (height 274), hold action (400 ms)
import SwiftUI

private struct SwapAsset: Identifiable {
  let address: String
  let symbol: String
  let name: String
  let decimals: Int
  let icon: URL?
  let balance: Decimal?
  var id: String { address.lowercased() }
  var quoteAddress: String { address.lowercased() == "eth" ? "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE" : address }

  init(_ asset: WalletAsset) {
    address = asset.isNativeAsset ? "eth" : asset.address
    symbol = asset.symbol
    name = asset.name
    decimals = asset.decimals
    icon = asset.iconURL
    balance = asset.amount
  }

  init(_ token: DiscoverToken, decimals: Int) {
    address = token.address
    symbol = token.symbol
    name = token.name
    self.decimals = decimals
    icon = token.iconURL.flatMap(URL.init(string:))
    balance = nil
  }
}

struct SwapScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var sell: SwapAsset?
  @State private var buy: SwapAsset?
  @State private var amount = ""
  @State private var slippageTenths = 50
  @State private var quote: SwapQuote?
  @State private var error: String?
  @State private var searchingSell: Bool?
  @State private var reviewing = false
  @State private var executing = false
  @State private var explain: ExplainType?
  @State private var transactionHash: String?

  private var requestID: String { "\(sell?.id ?? "")|\(buy?.id ?? "")|\(amount)|\(slippageTenths)|\(app.account?.address ?? "")" }

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 36, height: 36) }
          .buttonStyle(.pressAnimation())
        Spacer()
        RText("Swap", .body17, weight: .heavy)
        Spacer()
        Color.clear.frame(width: 36, height: 36)
      }.padding(.horizontal, 20)
      Spacer().frame(height: 29)
      assetPanel(sell, isSell: true)
      Button {
        let previous = sell
        sell = buy
        buy = previous
        amount = ""
      } label: {
        Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .bold))
          .foregroundStyle(RColor.label).frame(width: 30, height: 30)
          .background(RColor.fill, in: Circle())
      }.buttonStyle(.pressAnimation())
      assetPanel(buy, isSell: false)
      if let balance = sell?.balance, balance > 0 {
        Slider(value: Binding(get: { min(1, max(0, NSDecimalNumber(decimal: (Decimal(string: amount) ?? 0) / balance).doubleValue)) },
                              set: { amount = AmountFormatting.plainString(balance * Decimal($0)) }))
          .padding(.horizontal, 20)
      }
      if let error { RText(error, .caption13, color: RColor.negative).padding(.horizontal, 20) }
      numberPad
      Spacer()
      if let transactionHash {
        RText("Transaction submitted", .sub15, color: RColor.positive)
        RText(transactionHash, .caption13, color: RColor.labelSecondary, numberOfLines: 1).padding(.horizontal, 20)
      } else {
        Button { reviewing = true } label: {
          RText("Review", .body17, weight: .heavy).frame(maxWidth: .infinity).frame(height: 54)
            .background(Color.swapPurple, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.pressAnimation())
        .disabled(quote == nil || app.account?.isReadOnly != false)
        .opacity(quote == nil ? 0.4 : 1)
        .padding(.horizontal, 20)
      }
    }
    .padding(.vertical, 12)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .task(id: requestID) { await refreshQuote() }
    .sheet(item: Binding(get: { searchingSell.map(SearchSide.init) }, set: { searchingSell = $0?.isSell })) { side in
      SwapTokenPicker(assets: app.userAssets ?? [], isSell: side.isSell) { asset in
        if side.isSell { sell = asset } else { buy = asset }
        searchingSell = nil
      }
    }
    .sheet(isPresented: $reviewing) { review }
    .explainSheet(item: $explain)
    .accessibilityIdentifier("swap-screen")
  }

  private func assetPanel(_ asset: SwapAsset?, isSell: Bool) -> some View {
    VStack(spacing: 16) {
      HStack(spacing: 10) {
        if let asset { RainbowCoinIcon(icon: asset.icon, symbol: asset.symbol, size: 40) }
        if isSell {
          RText(amount.isEmpty ? "0" : amount, .heading26, weight: .heavy)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
          let output = quote.flatMap { q in buy.map { AmountFormatting.significantDecimals(AmountFormatting.decimalAmount(raw: q.buyAmount, decimals: $0.decimals), decimals: $0.decimals) } } ?? "0"
          RText(output, .heading26, weight: .heavy).frame(maxWidth: .infinity, alignment: .leading)
        }
        Button { searchingSell = isSell } label: {
          HStack(spacing: 5) {
            RText(asset?.symbol ?? "Select", .sub15, weight: .heavy)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
          }.padding(.horizontal, 12).frame(height: 36).background(RColor.fill, in: Capsule())
        }.buttonStyle(.pressAnimation())
      }
      HStack {
        Spacer()
        if let asset, let balance = asset.balance {
          RText(AmountFormatting.balanceDisplay(balance, decimals: asset.decimals, symbol: asset.symbol), .caption13, color: RColor.labelSecondary)
        }
      }
    }
    .padding(.horizontal, 16).frame(height: 104)
    .background(RColor.surfacePrimaryElevated, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .padding(.horizontal, 12)
  }

  private var review: some View {
    VStack(spacing: 24) {
      RText("Review", .title20, weight: .heavy)
      if let buy, let quote {
        reviewRow("Network", value: "Ethereum")
        let minimum = quote.buyAmountDisplayMinimum ?? quote.buyAmountMinusFees
        reviewRow("Minimum received", value: minimum.map {
          AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: $0, decimals: buy.decimals), decimals: buy.decimals, symbol: buy.symbol)
        } ?? "–")
        if let raw = quote.feePercentageBasisPoints, let fee = Decimal(string: raw) {
          reviewRow("Included Rainbow fee", value: AmountFormatting.plainString(fee / Decimal(string: "10000000000000000")!) + "%")
        }
        HStack {
          Button("Slippage tolerance") { explain = .slippage }
          Spacer()
          Button("−") { slippageTenths = max(5, slippageTenths - 5) }
          RText("\(AmountFormatting.plainString(Decimal(slippageTenths) / 10))%", .sub15, weight: .bold, color: RColor.labelSecondary)
            .frame(minWidth: 60)
          Button("+") { slippageTenths += 5 }
        }
        Button("Network fee") { explain = .gas(network: "Ethereum", symbol: "ETH", icon: nil) }
        Button("Swap routing") { explain = .routeSwaps }
        if let error { RText(error, .caption13, color: RColor.negative) }
        if executing { ProgressView() } else {
          Text("Hold to Swap")
            .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(RColor.label)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Color.swapPurple, in: RoundedRectangle(cornerRadius: 18))
            .onLongPressGesture(minimumDuration: 0.4) { Task { await execute(quote) } }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { Task { await execute(quote) } }
        }
      }
    }.padding(20).presentationDetents([.height(412)]).presentationDragIndicator(.visible)
  }

  private func reviewRow(_ title: String, value: String) -> some View {
    HStack {
      RText(title, .sub15, weight: .semibold, color: RColor.labelTertiary)
      Spacer()
      RText(value, .sub15, weight: .bold, color: RColor.labelSecondary, numberOfLines: 1)
    }
  }

  private var numberPad: some View {
    VStack(spacing: 6) {
      Rectangle().fill(RColor.separator).frame(height: 1)
      ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [".", "0", "delete"]], id: \.self) { row in
        HStack(spacing: 6) {
          ForEach(row, id: \.self) { key in
            Button {
              updateAmount(key)
            } label: {
              Group {
                if key == "delete" {
                  Image(systemName: "delete.left").font(.system(size: 22, weight: .semibold))
                } else {
                  RText(key, .heading26, weight: .semibold)
                }
              }
              .foregroundStyle(RColor.label)
              .frame(maxWidth: .infinity).frame(height: 46)
              .background(key == "." || key == "delete" ? Color.clear : RColor.separatorSecondary,
                          in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.95))
            .accessibilityLabel(key == "delete" ? "Delete" : key)
          }
        }
      }
    }
    .padding(.horizontal, 6)
    .frame(height: 209, alignment: .top)
  }

  private func updateAmount(_ key: String) {
    if key == "delete" {
      if !amount.isEmpty { amount.removeLast() }
      return
    }
    if key == "." {
      if !amount.contains(".") && (sell?.decimals ?? 18) > 0 {
        amount = amount.isEmpty ? "0." : amount + "."
      }
      return
    }
    guard amount.count < 78 else { return }
    if let point = amount.firstIndex(of: "."),
       amount.distance(from: amount.index(after: point), to: amount.endIndex) >= (sell?.decimals ?? 18) { return }
    amount = amount == "0" ? key : amount + key
  }

  private func refreshQuote() async {
    quote = nil
    error = nil
    guard let sell, let buy, sell.id != buy.id, let owner = app.account?.address,
          let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")), value > 0,
          AmountFormatting.decimalPlaces(value) <= sell.decimals else { return }
    do {
      try await Task.sleep(for: .milliseconds(350))
      let request = SwapQuoteRequest(chainId: 1, toChainId: 1, fromAddress: owner, sellTokenAddress: sell.quoteAddress,
                                     buyTokenAddress: buy.quoteAddress, sellAmount: Units.baseUnits(value, decimals: sell.decimals), buyAmount: nil, slippage: String(slippageTenths * 10))
      while !Task.isCancelled {
        do {
          let result = try await SwapQuoteClient().quote(request)
          try Task.checkCancellation()
          guard result.chainId == 1, result.from.lowercased() == owner.lowercased(),
                result.sellTokenAddress.lowercased() == sell.quoteAddress.lowercased(),
                result.buyTokenAddress.lowercased() == buy.quoteAddress.lowercased(),
                result.sellAmount == request.sellAmount else { throw SwapExecutionError.invalidQuote }
          quote = result
          error = nil
        } catch is CancellationError {
          return
        } catch {
          guard !Task.isCancelled else { return }
          quote = nil
          self.error = error.localizedDescription
        }
        try await Task.sleep(for: .seconds(12))
      }
    } catch is CancellationError { } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }

  private func execute(_ quote: SwapQuote) async {
    guard !executing, let account = app.account, !account.isReadOnly else { return }
    executing = true
    defer { executing = false }
    do {
      transactionHash = try await SwapSigner.execute(quote, owner: account.address)
      reviewing = false
    } catch { self.error = error.localizedDescription }
  }
}

private struct SearchSide: Identifiable {
  let isSell: Bool
  var id: Bool { isSell }
  init(_ isSell: Bool) { self.isSell = isSell }
}

private struct SwapTokenPicker: View {
  let assets: [WalletAsset]
  let isSell: Bool
  let select: (SwapAsset) -> Void
  @State private var search = ""
  @State private var store = DiscoverStore()
  @State private var error: String?

  var body: some View {
    NavigationStack {
      List {
        if isSell || search.isEmpty {
          ForEach(assets.filter { $0.chainId == 1 && (search.isEmpty || $0.symbol.localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search)) }) { asset in
            Button { select(SwapAsset(asset)) } label: { row(asset.name, asset.symbol, asset.iconURL) }
          }
        }
        if !isSell {
          ForEach(store.tokens.filter { $0.chainId == 1 }) { token in
            Button { Task { await selectToken(token) } } label: { row(token.name, token.symbol, token.iconURL.flatMap(URL.init(string:))) }
          }
        }
        if let error { RText(error, .caption13, color: RColor.negative) }
      }
      .searchable(text: $search)
      .navigationTitle(isSell ? "Token to swap" : "Token to get")
      .task(id: search) { if !isSell { await store.search(search) } }
    }
  }

  private func row(_ name: String, _ symbol: String, _ icon: URL?) -> some View {
    HStack(spacing: 12) {
      RainbowCoinIcon(icon: icon, symbol: symbol)
      VStack(alignment: .leading, spacing: 6) {
        RText(name, .body17, weight: .bold)
        RText(symbol, .caption13, color: RColor.labelSecondary)
      }
    }
  }

  private func selectToken(_ token: DiscoverToken) async {
    if let held = assets.first(where: { $0.chainId == 1 && $0.address.lowercased() == token.address.lowercased() }) {
      select(SwapAsset(held)); return
    }
    do {
      let raw = try await EthereumRPC.mainnetReadOnly.ethCall(to: token.address, data: "0x313ce567")
      guard let value = Decimal(hexQuantity: raw), value >= 0, value <= 255 else { throw RPCError.badResponse }
      select(SwapAsset(token, decimals: NSDecimalNumber(decimal: value).intValue))
    } catch { self.error = error.localizedDescription }
  }
}
