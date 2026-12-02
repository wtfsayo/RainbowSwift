// Port of src/features/polymarket/screens/polymarket-sell-position-sheet/PolymarketSellPositionSheet.tsx
// Also ports PolymarketSellPositionSheet.tsx:33-255 and polymarket-sell-position-sheet/utils/calculateSellExecution.ts:38-75.
import SwiftUI

private struct SellQuote {
  let average: Decimal
  let worst: Decimal
  let best: Decimal
  let spread: Decimal
  let tokens: Decimal
  let gross: Decimal
  let fee: Decimal
  let rainbowFee: Decimal
  let noLiquidity: Bool
  let insufficient: Bool

  var payout: Decimal { gross - fee }

  static func calculate(book: PolymarketOrderBook, feeInfo: PolymarketFeeInfo, size: Double) -> SellQuote? {
    guard size.isFinite, size > 0 else { return nil }
    let fill = PolymarketOrderBookFills.simulateMarketFills(levels: book.bids, targetAmount: size, targetType: .shares)
    let average = fill.totalShares > 0 ? fill.totalNotionalUsd / fill.totalShares : 0
    guard average.isFinite, fill.totalNotionalUsd.isFinite, fill.totalShares.isFinite, fill.worstPrice.isFinite,
          let best = Decimal(string: PolymarketOrderBookFills.bestPrice(book.bids)),
          let spread = try? PolymarketOrderBookFills.spread(asks: book.asks, bids: book.bids),
          let spreadValue = Decimal(string: spread),
          let provider = try? PolymarketFees.calculateFillFeesUsd(feeInfo: feeInfo, fills: fill.fills), provider.isFinite,
          let rainbow = try? PolymarketTradeFee.calculateTradeFeeUsd(notionalUsd: PolymarketNumber.jsString(fill.totalNotionalUsd), price: PolymarketNumber.jsString(average)),
          let rainbowValue = Decimal(string: rainbow),
          let averageValue = Decimal(string: PolymarketNumber.jsString(average)),
          let worst = Decimal(string: PolymarketNumber.jsString(fill.worstPrice)),
          let tokens = Decimal(string: PolymarketNumber.jsString(fill.totalShares)),
          var grossInput = Decimal(string: PolymarketNumber.jsString(fill.totalNotionalUsd)),
          let providerValue = Decimal(string: PolymarketNumber.jsString(provider)) else { return nil }
    var gross = Decimal()
    NSDecimalRound(&gross, &grossInput, 6, .plain)
    return SellQuote(average: averageValue, worst: worst, best: best, spread: spreadValue, tokens: tokens,
                     gross: gross, fee: providerValue + rainbowValue, rainbowFee: rainbowValue,
                     noLiquidity: best <= 0, insufficient: fill.hasInsufficientLiquidity)
  }
}

struct PolymarketSellPositionSheet: View {
  private let initialPosition: PolymarketPosition
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @State private var event: PolymarketEvent?
  @State private var market: PolymarketMarket?
  @State private var book: PolymarketOrderBook?
  @State private var feeInfo: PolymarketFeeInfo?
  @State private var processing = false
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @State private var showSpinner = false
  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showingAlert = false
  @State private var loadError = false

  init(position: PolymarketPosition) { self.initialPosition = position }

  private var position: PolymarketPosition {
    guard let proxy = initialPosition.proxyWallet else { return initialPosition }
    return PolymarketPositionUpdates.shared.position(tokenID: initialPosition.tokenId, proxy: proxy) ?? initialPosition
  }

  private var mode: RColorMode { colorMode ?? (colorScheme == .dark ? .dark : .light) }
  private var accent: Color {
    let eventColor = PolymarketTeamColors.colorBySeed(event?.id ?? position.eventId)
    let marketColor = market.map { PolymarketTeamColors.marketColors(market: $0, eventColor: eventColor).color } ?? eventColor
    return PolymarketTeamColors.positionColors(outcome: position.outcome, outcomeIndex: position.outcomeIndex ?? 0,
                                               teams: position.teams, marketColor: marketColor).color(for: mode)
  }
  private var quote: SellQuote? {
    guard let book, let feeInfo else { return nil }
    return SellQuote.calculate(book: book, feeInfo: feeInfo, size: position.currentSize)
  }
  private var canSubmit: Bool {
    guard let quote else { return false }
    return !quote.noLiquidity && !quote.insufficient && market != nil && position.entryCostUSDC != nil && position.proxyWallet != nil
  }

  var body: some View {
    VStack(spacing: 24) {
      HStack(alignment: .top) {
        RText(L.t("predictions.cash_out.title"), .title20, weight: .heavy)
        Spacer()
        VStack(alignment: .trailing, spacing: 12) {
          RText(L.t("perps.common.current_price"), .sub15, weight: .bold, token: .labelTertiary)
          RText(cents(quote?.best ?? 0), .sub15, weight: .bold)
        }
      }.padding(.horizontal, 12)
      outcomeCard
      VStack(spacing: 12) {
        row("predictions.cash_out.spread", "\(NSDecimalNumber(decimal: (quote?.spread ?? 0) * 100).stringValue)¢", color: RColor.labelSecondary)
        Divider()
        row("predictions.cash_out.average_price", cents(quote?.average ?? 0), color: RColor.labelSecondary)
        Divider()
        let pnl = (quote?.payout ?? 0) - (position.entryCostUSDC.flatMap { Decimal(string: PolymarketNumber.jsString($0)) } ?? 0)
        row("predictions.cash_out.profit_loss", (pnl >= 0 ? "+" : "-") + dollars(pnl >= 0 ? pnl : -pnl),
            color: pnl >= 0 ? RForeground.green.resolve(mode: mode) : Color.red)
        Divider()
        row("predictions.cash_out.receive", dollars(quote?.payout ?? 0), heavy: true)
      }.padding(.horizontal, 16)
      if let quote, quote.noLiquidity || quote.insufficient {
        liquidityCard(noLiquidity: quote.noLiquidity)
      }
      if loadError {
        RText(L.t("predictions.errors.failed_to_load"), .caption13, weight: .medium, token: .labelTertiary)
        Button(L.t("sports.retry")) { Task { await loadDetails() } }
      }
      holdButton
    }
    .padding(.horizontal, 24).padding(.top, 48).padding(.bottom, 24)
    .background {
      ZStack {
        mode.isDark ? Color.black : RColor.Polymarket.fundingBackgroundLight
        // src/features/polymarket/screens/polymarket-sell-position-sheet/PolymarketSellPositionSheet.tsx:154.
        LinearGradient(colors: mode.isDark ? [accent.reinterpretedAsSRGB().opacity(0.22), .clear] : [.clear, accent.reinterpretedAsSRGB().opacity(0.06)], startPoint: .top, endPoint: .bottom)
      }
    }
    .polymarketPanel()
    .task { await loadDetails() }
    .task(id: position.tokenId) { await pollBook() }
    .alert(alertTitle, isPresented: $showingAlert) { Button(L.t("button.ok"), role: .cancel) {} } message: { Text(alertMessage) }
  }

  private var outcomeCard: some View {
    let outcome = position.outcome
    let subtitle: String = {
      guard let market else { return outcome }
      if let line = market.line, line != 0 {
        let value = abs(line).formatted(.number.precision(.fractionLength(0...8)))
        return line > 0 ? "\(outcome) \(value)" : "\(outcome) \((position.outcomeIndex ?? 0) == 0 ? "-" : "+")\(value)"
      }
      return market.groupItemTitle.flatMap { $0.isEmpty ? nil : $0 } ?? outcome
    }()
    return HStack(spacing: 12) {
      AsyncImage(url: (market?.icon ?? position.icon).flatMap(URL.init(string:))) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
        .frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          RText(event?.title ?? market?.question ?? position.slug, .sub15, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
          Spacer(minLength: 0)
          if !(market?.groupItemTitle ?? "").isEmpty && !subtitle.localizedCaseInsensitiveContains(outcome) {
            RText(outcome.uppercased(), .mini11, weight: .heavy, color: accent)
              .padding(.horizontal, 6).frame(height: 18).background(accent.opacity(0.12), in: Capsule())
          }
        }
        RText(subtitle, .body17, weight: .bold)
      }
    }
    .padding(20).frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
    .background(mode.isDark ? accent.opacity(0.08) : RColor.Polymarket.white90, in: RoundedRectangle(cornerRadius: 26))
  }

  private func row(_ key: String, _ value: String, color: Color? = nil, heavy: Bool = false) -> some View {
    HStack {
      RText(L.t(key), .sub15, weight: .bold, token: .labelTertiary)
      Spacer()
      if let color { RText(value, .body17, weight: heavy ? .heavy : .bold, color: color) }
      else { RText(value, .body17, weight: heavy ? .heavy : .bold) }
    }.monospacedDigit()
  }

  private func liquidityCard(noLiquidity: Bool) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
      VStack(alignment: .leading, spacing: 8) {
        RText(L.t(noLiquidity ? "predictions.cash_out.no_liquidity_title" : "predictions.cash_out.insufficient_liquidity_title"), .sub15, weight: .bold)
        RText(L.t(noLiquidity ? "predictions.cash_out.no_liquidity_description" : "predictions.cash_out.insufficient_liquidity_description"), .caption13, weight: .medium, token: .labelTertiary)
      }
      Spacer(minLength: 0)
    }.padding(.horizontal, 20).padding(.vertical, 16)
      .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RColor.separatorSecondary, lineWidth: 2))
  }

  private var holdButton: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(accent.opacity(canSubmit ? 0.6 : 0.02))
        Capsule().fill(RColor.Polymarket.white22).frame(width: geometry.size.width * progress)
        if showSpinner {
          DelegationSpinner(color: .white, size: 25).padding(.leading, 18)
            .transition(.opacity)
        }
        RText(L.t(processing ? "predictions.manage_position.confirming_order" : "predictions.cash_out.cash_out"), .title20, weight: .heavy,
              color: canSubmit ? Color.white : RColor.Polymarket.white50, align: .center).frame(maxWidth: .infinity)
      }
      .clipShape(Capsule()).overlay(Capsule().strokeBorder(RColor.Polymarket.white08, lineWidth: 2))
      .scaleEffect(pressing ? 0.96 : 1).contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30, pressing: { down in
        guard canSubmit && !processing else { return }
        pressing = down
        withAnimation(down ? .linear(duration: 0.5) : .spring()) { progress = down ? 1 : 0 }
      }, perform: { if canSubmit && !processing { Task { await submit() } } })
      .accessibilityElement().accessibilityLabel(L.t("predictions.manage_position.hold_to_cash_out"))
      .accessibilityAddTraits(.isButton).accessibilityAction { if canSubmit && !processing { Task { await submit() } } }
    }
    .task(id: processing) {
      if processing {
        // RN HoldToActivateButton.tsx:40 delays the spinner by 400 ms.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.15)) { showSpinner = true }
      } else {
        withAnimation(.easeInOut(duration: 0.15)) { showSpinner = false }
      }
    }
    .frame(height: 48)
  }

  private func cents(_ value: Decimal) -> String { "\((value * 100).formatted(.number.precision(.fractionLength(0...1))))¢" }
  private func dollars(_ value: Decimal) -> String { value.formatted(.currency(code: "USD")) }

  @MainActor private func loadDetails() async {
    do {
      guard let condition = position.conditionId else { throw PolymarketError.failure("Market unavailable") }
      let resolvedMarket: PolymarketMarket
      if let enriched = position.market {
        resolvedMarket = enriched
        self.event = position.event
      } else {
        var components = URLComponents(string: "https://gamma-api.polymarket.com/events/\(position.eventId)")!
        components.queryItems = [URLQueryItem(name: "version", value: "v1"), URLQueryItem(name: "version", value: "v2")]
        guard let url = components.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
        let event = try JSONDecoder().decode(PolymarketEvent.self, from: data)
        guard let found = event.markets?.first(where: { $0.conditionId?.caseInsensitiveCompare(condition) == .orderedSame }) else {
          throw PolymarketError.failure("Market unavailable")
        }
        resolvedMarket = found
        self.event = event
      }
      let fee = try await PolymarketFeeInfoStore.shared.feeInfo(conditionID: condition)
      self.market = resolvedMarket
      feeInfo = fee
      loadError = false
    } catch { loadError = true }
  }

  // RN polymarketOrderBookStore.ts:50 uses a one-second stale window.
  @MainActor private func pollBook() async {
    while !Task.isCancelled {
      do {
        let latest = try await PolymarketMarketAPI.book(tokenID: position.tokenId)
        guard !Task.isCancelled else { return }
        book = latest
      } catch {
        guard !Task.isCancelled else { return }
        Log.warn("[polymarket] Order book refresh failed: \(error.localizedDescription)")
      }
      do { try await Task.sleep(for: .seconds(1)) } catch { return }
    }
  }

  @MainActor private func submit() async {
    guard !processing, canSubmit, app.account?.isReadOnly == false, let quote, let market,
          let proxy = position.proxyWallet, let condition = position.conditionId,
          let negativeRisk = position.negativeRisk, let delay = market.secondsDelay,
          delay.isFinite, delay >= 0, delay < Double(Int.max), let tick = market.orderPriceMinTickSize else {
      showError("predictions.errors.title", "predictions.errors.failed_to_cash_out")
      return
    }
    processing = true
    defer { processing = false }
    do {
      let version = try await PolymarketSellExecution.heldVersion(tokenID: position.tokenId, market: market)
      let orderQuote = PolymarketOrderQuote(expectedTokens: quote.tokens, expectedUsd: quote.gross,
        quotedTotalFeeUsd: quote.fee, quotedRainbowFeeUsd: quote.rainbowFee,
        bestPriceUsd: quote.best, orderPriceUsd: quote.worst, spread: quote.spread)
      let order = PolymarketSellOrder(tokenID: position.tokenId, conditionID: condition, proxyWallet: proxy,
        version: version, negRisk: negativeRisk, secondsDelay: Int(delay), minTickSize: tick,
        bookTickSize: book?.tick_size.flatMap(Double.init), size: position.currentSize, quote: orderQuote)
      let submission = try await PolymarketSellExecution.submit(order)
      let acceptedGross = submission.response.status?.lowercased() == "matched"
        ? PolymarketNumber.decimal(submission.response.takingAmount) : nil
      let saleID = submission.isDelayed ? nil : PolymarketPositionUpdates.shared.beginSale(
        position: position, credit: (acceptedGross ?? quote.gross) - quote.fee)
      PolymarketPositionRefresh.post(proxy: submission.wallet.address)
      Task {
        let settlement = await submission.settlement.value
        if let saleID {
          let matched: Bool
          if case .matched = settlement { matched = true } else { matched = false }
          PolymarketPositionUpdates.shared.finishSale(saleID, succeeded: matched)
        }
        PolymarketPositionRefresh.post(proxy: submission.wallet.address)
      }
      if submission.isDelayed { showError("predictions.errors.order.unconfirmed.title", "predictions.errors.order.unconfirmed.message") }
      else { dismiss() }
    } catch let error as PolymarketError where error.isUnfilledOrder {
      showError("predictions.errors.order.unfilled.title", "predictions.errors.order.unfilled.message")
    } catch { showError("predictions.errors.title", "predictions.errors.failed_to_cash_out") }
  }

  private func showError(_ title: String, _ message: String) {
    alertTitle = L.t(title); alertMessage = L.t(message); showingAlert = true
  }
}
