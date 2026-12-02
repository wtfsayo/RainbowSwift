// Port of src/features/polymarket/screens/polymarket-market-sheet/PolymarketMarketSheet.tsx
import SwiftUI
import UIKit

@MainActor private final class PolymarketHistoryCache {
  static let shared = PolymarketHistoryCache()
  var entries: [String: (date: Date, series: [[PolymarketPricePoint]])] = [:]
}
private struct PolymarketPanelModifier: ViewModifier {
  @Environment(\.panModalBottomInset) private var bottomInset

  func body(content: Content) -> some View {
    content
      .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
      .overlay(alignment: .top) {
        Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
          .padding(.top, 14).frame(maxWidth: .infinity).panModalDragRegion()
      }
      .padding(.horizontal, 8)
      .padding(.bottom, max(bottomInset, 8))
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
  }
}

extension View {
  func polymarketPanel() -> some View { modifier(PolymarketPanelModifier()) }
}


struct PolymarketHistoryChart: View {
  let tokenIDs: [String]
  var labels: [String] = []
  var seriesColors: [Color] = []
  var isMarketChart = false
  @AppStorage("polymarket.chartInterval") private var interval = "1d"
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var selectionNamespace
  @State private var series: [[PolymarketPricePoint]] = []
  @State private var loading = true
  @State private var chartError: String?
  private let intervals: [(String, String, Int)] = [("1h", "1H", 1), ("6h", "6H", 5), ("1d", "1D", 15), ("1w", "1W", 60), ("1m", "1M", 240), ("max", "MAX", 1440)]
  private let colors = RColor.Polymarket.marketSheetColors
  var body: some View {
    VStack(spacing: 8) {
      // PolymarketChartHeader.tsx:69-77,121-142,341-353 sorts the legend by latest price.
      let legend = series.indices.filter { $0 < labels.count && !series[$0].isEmpty }
        .sorted { (series[$0].last?.p ?? 0) > (series[$1].last?.p ?? 0) }
      if legend.count > 1 {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 16) {
            ForEach(legend, id: \.self) { index in
              HStack(spacing: 6) {
                Circle().fill(index < seriesColors.count ? seriesColors[index] : colors[index % colors.count]).frame(width: 6, height: 6)
                RText(labels[index], .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
              }
            }
          }
        }.frame(height: 18).padding(.bottom, 8)
      }
      let points = series.flatMap { $0 }.filter { $0.t.isFinite && $0.p.isFinite }
      if let minT = points.map(\.t).min(), let maxT = points.map(\.t).max(), maxT > minT {
        let values = points.map { min(1, max(0, $0.p)) }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        // PolymarketChartManager.ts:683-690 uses ten percent of the actual range.
        let padding = (maximum - minimum == 0 ? 0.1 : maximum - minimum) * 0.1
        let lower = max(-padding * 0.5, minimum - padding)
        let upper = min(1 + padding * 0.5, maximum + padding)
        MultiSeriesLineChart(series: series.enumerated().map { index, line in
          ChartSeries(points: line.filter { $0.t.isFinite && $0.p.isFinite }
            .sorted { $0.t < $1.t }
            .map { ChartPoint(timestamp: $0.t, value: min(1, max(0, $0.p))) },
            color: index < seriesColors.count ? seriesColors[index] : colors[index % colors.count])
        }, domain: lower < upper ? lower...upper : 0...1,
           valueFormatter: { value in
             let percent = value * 100
             return percent >= 99.95 ? "100%" : percent <= 0.05 ? "0%" : String(format: "%.1f%%", percent)
           }) // PolymarketChartManager.ts:364-369
        .frame(height: 272)
        .padding(.horizontal, -24) // PolymarketEventScreen.tsx:239-245 bleeds the chart to device edges.
        .accessibilityLabel("Prediction market price history")
        .transition(.opacity)
      } else if loading {
        ProgressView().frame(maxWidth: .infinity).frame(height: 272).transition(.opacity)
      } else {
        RText(chartError ?? "􀋪  " + L.t("expanded_state.chart.no_chart_data"), .body17, weight: .heavy, token: .labelQuaternary)
          .frame(maxWidth: .infinity).frame(height: 272).transition(.opacity)
      }
      HStack {
        ForEach(intervals, id: \.0) { item in
          Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) { interval = item.0 }
          } label: {
            RText(item.1, .caption13, weight: .bold, resolvedColor: { [self] mode, contextAccent in interval == item.0 ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
              .frame(maxWidth: .infinity).frame(height: 36)
              .background {
                if interval == item.0 {
                  Capsule().fill(RColor.fill).matchedGeometryEffect(id: "timeframe", in: selectionNamespace)
                }
              }
          }.buttonStyle(.plain)
        }
      }
    }
    .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.8), value: loading)
    .task(id: "\(tokenIDs.joined(separator: ","))|\(interval)|\(scenePhase)") {
      guard scenePhase == .active else { return }
      let selectedInterval = interval
      let ids = Array(tokenIDs.prefix(3))
      let key = "\(isMarketChart)|\(ids.joined(separator: ","))|\(selectedInterval)"
      let cache = PolymarketHistoryCache.shared
      let cached = cache.entries[key].flatMap { Date().timeIntervalSince($0.date) < 120 ? $0 : nil }
      series = cached?.series ?? []
      chartError = nil
      let staleTime: TimeInterval = isMarketChart ? 20 : 10
      if let cached, Date().timeIntervalSince(cached.date) < staleTime {
        loading = false
        return
      }
      loading = cached == nil
      let fidelity = intervals.first { $0.0 == selectedInterval }?.2 ?? 15
      let outcomes = await withTaskGroup(of: (Int, [PolymarketPricePoint]?, String?).self) { group in
        for (index, id) in ids.enumerated() {
          group.addTask {
            do {
              return (index, try await PolymarketMarketAPI.history(tokenID: id, interval: selectedInterval, fidelity: fidelity), nil)
            } catch {
              return (index, nil, error.localizedDescription)
            }
          }
        }
        var results = Array(repeating: [PolymarketPricePoint](), count: ids.count)
        var hasUsableSeries = false
        var firstError: String?
        for await (index, points, error) in group {
          if let points {
            results[index] = points
            hasUsableSeries = hasUsableSeries || !points.isEmpty
          } else if firstError == nil {
            firstError = error
          }
        }
        return (results, hasUsableSeries, firstError)
      }
      guard !Task.isCancelled else { return }
      if outcomes.1 || outcomes.2 == nil {
        cache.entries = cache.entries.filter { Date().timeIntervalSince($0.value.date) < 120 }
        cache.entries[key] = (Date(), outcomes.0)
        series = outcomes.0
      } else {
        chartError = outcomes.2
      }
      loading = false
    }
  }
}

struct PolymarketMarketSheet: View {
  let market: PolymarketMarket
  let event: PolymarketEvent
  let metadata: PolymarketMarketMetadata?
  @Environment(\.dismiss) private var dismiss
  @State private var selectedOutcome: Int?
  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(alignment: .top, spacing: 16) {
        AsyncImage(url: metadata?.icon.flatMap(URL.init(string:))) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12))
        VStack(alignment: .leading, spacing: 12) {
          RText(event.title, .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
          RText(market.groupItemTitle ?? market.question, (market.groupItemTitle?.count ?? 0) > 20 ? .heading22 : .heading26, weight: .heavy)
        }
      }
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      PolymarketHistoryChart(tokenIDs: metadata?.tokenIDs ?? [], labels: market.outcomeNames, isMarketChart: true)
      VStack(spacing: 12) {
        ForEach(Array(market.outcomeNames.enumerated()), id: \.offset) { index, outcome in
          let color: Color = index == 0 ? RColor.positive : RColor.negative
          Button { selectedOutcome = index } label: {
            HStack {
              RText(L.t("predictions.market.buy_outcome", ["outcome": outcome]), .heading22, weight: .heavy, color: color)
              Spacer()
              if index < market.prices.count, let price = Double(market.prices[index]), price.isFinite {
                RText("\(Int((price * 100).rounded()))%", .heading22, weight: .heavy, color: color)
              }
            }.padding(.horizontal, 24).frame(height: 56).background(color.opacity(0.16), in: Capsule())
          }.disabled(index >= (metadata?.tokenIDs.count ?? 0)).buttonStyle(.pressAnimation())
        }
      }.padding(.top, 4)
    }
    .padding(.horizontal, 24).padding(.top, 33).padding(.bottom, 24)
    .background(RColor.surfacePrimary)
    .polymarketPanel()
    .panModalSheet(isPresented: Binding(get: { selectedOutcome != nil }, set: { if !$0 { selectedOutcome = nil } }), topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: true) {
      if let index = selectedOutcome {
        PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: metadata?.tokenIDs[index], onSuccess: { dismiss() })
      }
    }
  }
}

// MARK: - PolymarketNewPositionSheet
//
// Port of src/features/polymarket/screens/polymarket-new-position-sheet/PolymarketNewPositionSheet.tsx.

/// `undefined` / `null` / value of RN's store reads: `loading` is an unresolved request, `failed` a settled miss.
private enum NewPositionLoad<Value> {
  case loading, failed, loaded(Value)
}

struct PolymarketTradeSheet: View {
  let market: PolymarketMarket
  let event: PolymarketEvent
  let outcomeIndex: Int
  let tokenID: String?
  let accentOverride: PolymarketThemeColor?
  let onSuccess: (() -> Void)?
  @Environment(AppModel.self) private var app
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @State private var wallet = PolymarketStore()
  @State private var sharedWallet = PolymarketStore.sharedWallet
  @State private var details: NewPositionLoad<String>
  @State private var balance: NewPositionLoad<Decimal> = .loading
  @State private var detailsAttempt = 0
  @State private var balanceAttempt = 0
  @State private var showingDeposit = false

  init(market: PolymarketMarket, event: PolymarketEvent, outcomeIndex: Int, tokenID: String?, accentOverride: PolymarketThemeColor? = nil, onSuccess: (() -> Void)? = nil) {
    self.market = market
    self.event = event
    self.outcomeIndex = outcomeIndex
    self.tokenID = tokenID
    self.accentOverride = accentOverride
    self.onSuccess = onSuccess
    // RN `routeDetails ?? fetchedDetails` (:90-92): details handed in by the route skip the fetch and the skeleton.
    _details = State(initialValue: tokenID.map { NewPositionLoad<String>.loaded($0) } ?? .loading)
  }

  private var mode: RColorMode { colorMode ?? (colorScheme == .dark ? .dark : .light) }
  private var isDark: Bool { mode.isDark }
  private var accent: Color { (accentOverride ?? wallet.outcomeAccent(market: market, outcomeIndex: outcomeIndex)).color(for: mode) }
  /// RN :223 / :375 `isDarkMode ? opacity(accentColor, 0.08) : white(0.9)`.
  private var cardColor: Color { isDark ? accent.opacity(0.08) : RColor.Polymarket.p3WhiteCard }
  private var buttonColor: Color { newPositionButtonColor(accent: accent) }

  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      RText(L.t("predictions.new_position.title"), .heading26, weight: .heavy)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 32).padding(.top, 43).padding(.bottom, 24)
    .background { background }
    .polymarketPanel()
    .task(id: detailsAttempt) { await resolveDetails() }
    .task(id: balanceAttempt) { await loadBalance() }
    .task(id: event.id) { await wallet.loadTeams(for: event) }
    .panModalSheet(isPresented: $showingDeposit, onDismiss: { balanceAttempt += 1 }, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) {
      PolymarketDepositScreen(refreshBalance: { await loadBalance() })
    }
  }

  @ViewBuilder private var content: some View {
    switch details {
    case .failed:
      NewPositionBetDetailsError { detailsAttempt += 1 }
    case .loading:
      NewPositionSkeleton(accent: accent, cardColor: cardColor, buttonColor: buttonColor)
    case .loaded(let resolvedTokenID):
      switch balance {
      case .failed:
        NewPositionBetDetailsError { balanceAttempt += 1 }
      case .loading:
        NewPositionSkeleton(accent: accent, cardColor: cardColor, buttonColor: buttonColor)
      case .loaded(let available):
        NewPositionForm(
          market: market, event: event, outcomeIndex: outcomeIndex, tokenID: resolvedTokenID,
          balance: sharedWallet.collateralBalance ?? available, mode: mode, accent: accent, cardColor: cardColor, buttonColor: buttonColor,
          teams: wallet.teams, onDeposit: { showingDeposit = true }, onSuccess: onSuccess
        )
        .id(resolvedTokenID)
      }
    }
  }

  /// RN :50-63: grey100 in dark, POLYMARKET_BACKGROUND_LIGHT (#F5F5F7) in light, under the accent gradient.
  private var background: some View {
    ZStack {
      isDark ? RColor.Polymarket.p3Black : RColor.Polymarket.fundingBackgroundLight
      LinearGradient(
        colors: isDark ? [accent.reinterpretedAsSRGB().opacity(0.22), accent.reinterpretedAsSRGB().opacity(0)] : [accent.reinterpretedAsSRGB().opacity(0), accent.reinterpretedAsSRGB().opacity(0.06)],
        startPoint: isDark ? .top : UnitPoint(x: 0.5, y: 0.12),
        endPoint: isDark ? .bottom : UnitPoint(x: 0.5, y: 0.82)
      )
    }.ignoresSafeArea()
  }

  /// RN `usePolymarketOrderStore.fetch({ outcome }, { force: true })` (:97): look the outcome's CLOB token up again.
  /// An outcome the event does not list resolves to `failed`, as RN's store resolves unavailable outcomes to `null`.
  @MainActor private func resolveDetails() async {
    guard tokenID == nil else { return }
    details = .loading
    do {
      let metadata = try await PolymarketMarketAPI.metadata(eventID: event.id)
      guard !Task.isCancelled else { return }
      let ids = metadata.first { $0.id == market.id }?.tokenIDs ?? []
      details = outcomeIndex >= 0 && outcomeIndex < ids.count ? .loaded(ids[outcomeIndex]) : .failed
    } catch {
      guard !Task.isCancelled else { return }
      details = .failed
    }
  }

  /// RN `useAvailablePolymarketBalance` (:84): `balance === null` is loading, or an error once the load settles.
  @MainActor private func loadBalance() async {
    balance = .loading
    guard let address = app.account?.address else {
      balance = .failed
      return
    }
    await sharedWallet.loadWallet(owner: address)
    guard !Task.isCancelled else { return }
    balance = sharedWallet.collateralBalance.map { NewPositionLoad<Decimal>.loaded($0) } ?? .failed
  }
}

/// RN NewPositionForm (:112–307).
private struct NewPositionForm: View {
  let market: PolymarketMarket
  let event: PolymarketEvent
  let outcomeIndex: Int
  let tokenID: String
  let balance: Decimal
  let mode: RColorMode
  let accent: Color
  let cardColor: Color
  let buttonColor: Color
  let teams: [PolymarketTeam]?
  let onDeposit: () -> Void
  let onSuccess: (() -> Void)?
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var processing = false
  @State private var showingError = false
  @State private var errorTitle = ""
  @State private var errorMessage = ""
  @State private var amount = ""
  @State private var quotedAmount = ""
  @State private var submissionBalance: Decimal?
  @State private var initializedAmount = false
  @State private var book: PolymarketOrderBook?
  @State private var feeInfo: PolymarketFeeInfo?

  private var quote: PolymarketBuyOrderExecution {
    PolymarketBuyOrderQuote.calculate(feeInfo: feeInfo, orderBook: book, buyAmountUsd: quotedAmount.isEmpty ? "0" : quotedAmount)
  }
  private var availableBalance: Decimal { submissionBalance ?? balance }
  private var validation: PolymarketBuyOrderValidation {
    PolymarketBuyOrderQuote.validate(buyAmount: quotedAmount.isEmpty ? "0" : quotedAmount,
                                    availableBalance: NSDecimalNumber(decimal: availableBalance).stringValue,
                                    minBuyAmountUsd: quote.formMinBuyAmountUsd)
  }

  var body: some View {
    let outcome = outcomeIndex < market.outcomeNames.count ? market.outcomeNames[outcomeIndex] : ""
    let subtitle: String = {
      guard let line = market.line, line != 0 else {
        return market.groupItemTitle.flatMap { $0.isEmpty ? nil : $0 } ?? outcome
      }
      let value = abs(line).formatted(.number.precision(.fractionLength(0...8)))
      return line > 0 ? "\(outcome) \(value)" : "\(outcome) \(outcomeIndex == 0 ? "-" : "+")\(value)"
    }()
    Group {
    VStack(alignment: .leading, spacing: 12) {
      NewPositionOutcomeCard(
        mode: mode, accent: accent, cardColor: cardColor,
        iconURL: market.icon.flatMap(URL.init(string:)),
        title: event.title.isEmpty ? market.question : event.title, subtitle: subtitle,
        groupItemTitle: market.groupItemTitle, outcome: outcome, outcomeIndex: outcomeIndex
      )
      NewPositionAmountCard(mode: mode, accent: accent, cardColor: cardColor, balance: availableBalance, amount: $amount,
                            minimum: Decimal(string: quote.formMinBuyAmountUsd) ?? 1,
                            isAboveMax: validation.isAboveMax, isBelowMin: validation.isBelowMin,
                            onSettle: { quotedAmount = amount })
    }
    NewPositionOrderSummary(
      spread: quote.isQuoteReady ? cents(quote.spread) : nil,
      averagePrice: quote.isQuoteReady ? cents(quote.averagePrice) : nil,
      amountToWin: quote.isQuoteReady ? Decimal(string: quote.tokensBought)?.formatted(.currency(code: "USD")) : nil
    )
    if quote.hasBlockedLiquidity {
      NewPositionLiquidityCard(noSellers: quote.hasNoLiquidityAtMarketPrice)
    }
    if availableBalance > 0 {
      NewPositionHoldButton(color: buttonColor,
                            disabled: !PolymarketBuyOrderQuote.canSubmit(validation: validation, execution: quote),
                            processing: processing) { Task { await submit() } }
    } else {
      Button(action: onDeposit) {
        RText(L.t("predictions.new_position.deposit_funds"), .title20, weight: .heavy, color: .white)
          .frame(maxWidth: .infinity).frame(height: 48)
          .background(buttonColor, in: Capsule())
          .overlay(Capsule().strokeBorder(RColor.Polymarket.white08, lineWidth: 2))
      }.buttonStyle(.pressAnimation(scaleTo: 0.96))
    }
    }
    .onAppear {
      guard !initializedAmount else { return }
      var initial = min(balance, max(10, balance / 2))
      var rounded = Decimal()
      NSDecimalRound(&rounded, &initial, 2, .plain)
      amount = rounded == 0 ? "0" : newPositionFormattedAmount(rounded)
      quotedAmount = amount
      initializedAmount = true
    }
    // AmountInputCard.tsx:209-215 debounces edits by 200ms, flushing on blur or slider settle.
    .task(id: amount) {
      do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
      quotedAmount = amount
    }
    // AmountInputCard.tsx:340-367 clamps the entry when the available balance changes.
    .onChange(of: availableBalance) { _, newBalance in
      if (Decimal(string: amount) ?? 0) > newBalance {
        amount = newBalance > 0 ? newPositionFormattedAmount(newBalance) : ""
        quotedAmount = amount
      }
    }
    .task(id: tokenID) {
      do {
        feeInfo = try await PolymarketFeeInfoStore.shared.feeInfo(conditionID: market.conditionId)
      } catch {
        guard !Task.isCancelled else { return }
        Log.warn("[polymarket] Fee refresh failed: \(error.localizedDescription)")
      }
    }
    // RN polymarketOrderBookStore.ts:50 uses a one-second stale window.
    .task(id: tokenID) {
      while !Task.isCancelled {
        do {
          let latest = try await PolymarketMarketAPI.book(tokenID: tokenID)
          guard !Task.isCancelled else { return }
          book = latest
        } catch {
          guard !Task.isCancelled else { return }
          Log.warn("[polymarket] Order book refresh failed: \(error.localizedDescription)")
        }
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
      }
    }
    .alert(errorTitle, isPresented: $showingError) {
      Button(L.t("button.ok"), role: .cancel) { }
    } message: { Text(errorMessage) }
  }

  @MainActor private func submit() async {
    // PolymarketNewPositionSheet.tsx:168 silently ignores read-only wallets.
    guard !processing, app.account?.isReadOnly == false else { return }
    guard PolymarketBuyOrderQuote.canSubmit(validation: validation, execution: quote),
          let conditionID = market.conditionId,
          let versionName = market.version, let version = PolymarketMarketVersion(rawValue: versionName),
          outcomeIndex >= 0, outcomeIndex < market.tokenIDs.count, market.tokenIDs[outcomeIndex] == tokenID,
          let negRisk = market.negRisk, let tick = market.orderPriceMinTickSize,
          let delay = market.secondsDelay, delay.isFinite, delay >= 0, delay < Double(Int.max),
          let spend = Decimal(string: quote.orderSpendCap),
          let tokens = Decimal(string: quote.tokensBought), let average = Decimal(string: quote.averagePrice),
          let fee = Decimal(string: quote.fee), let rainbowFee = Decimal(string: quote.rainbowFee),
          let best = Decimal(string: quote.bestPrice), let worst = Decimal(string: quote.worstPrice),
          let spread = Decimal(string: quote.spread), let proxy = PolymarketStore.sharedWallet.walletAddress else {
      showOrderAlert(title: "predictions.errors.title", message: "predictions.errors.failed_to_place_bet")
      return
    }
    processing = true
    // PolymarketNewPositionSheet.tsx:125-126,170 freezes balance until the submission finishes.
    submissionBalance = availableBalance
    defer { processing = false; submissionBalance = nil }
    let wallet = PolymarketStore.sharedWallet
    let updates = PolymarketPositionUpdates.shared
    var trackedProxy = proxy
    var balanceID = wallet.beginBuyBalance(proxy: proxy, debit: 0)
    var positionID = updates.beginBuy(proxy: proxy, tokenID: tokenID)
    var handedOff = false
    defer {
      if !handedOff {
        wallet.finishBuyBalance(proxy: trackedProxy, id: balanceID, adjustment: nil)
        updates.finishBuy(proxy: trackedProxy, tokenID: tokenID, id: positionID, amounts: nil, discard: true)
      }
    }
    do {
      let request = PolymarketBuyOrder(
        tokenID: tokenID, conditionID: conditionID, version: version, negRisk: negRisk,
        secondsDelay: Int(delay), minTickSize: tick, bookTickSize: book?.tick_size.flatMap(Double.init),
        orderSpendCapUsd: spend, availableBalanceUsd: availableBalance,
        quote: PolymarketOrderQuote(expectedTokens: tokens, expectedUsd: tokens * average,
                                   quotedTotalFeeUsd: fee, quotedRainbowFeeUsd: rainbowFee,
                                   bestPriceUsd: best, orderPriceUsd: worst, spread: spread))
      let submission = try await PolymarketTrading.buy(request)
      if submission.wallet.address.caseInsensitiveCompare(trackedProxy) != .orderedSame {
        wallet.finishBuyBalance(proxy: trackedProxy, id: balanceID, adjustment: nil)
        updates.finishBuy(proxy: trackedProxy, tokenID: tokenID, id: positionID, amounts: nil, discard: true)
        trackedProxy = submission.wallet.address
        balanceID = wallet.beginBuyBalance(proxy: trackedProxy, debit: 0)
        positionID = updates.beginBuy(proxy: trackedProxy, tokenID: tokenID)
      }
      handedOff = true
      Task { await reconcile(submission, order: request, balanceID: balanceID, positionID: positionID) }
      if submission.isDelayed {
        showOrderAlert(title: "predictions.errors.order.unconfirmed.title", message: "predictions.errors.order.unconfirmed.message")
      } else {
        if let onSuccess { onSuccess() } else { dismiss() }
      }
    } catch is CancellationError {
      // User-cancelled signing leaves the form open; the deferred cleanup resets submission state.
      return
    } catch let error as PolymarketError {
      if error.isUnfilledOrder {
        showOrderAlert(title: "predictions.errors.order.unfilled.title", message: "predictions.errors.order.unfilled.message")
      } else if case .buyPosition(let reason, _) = error {
        showOrderAlert(title: "predictions.new_position.errors.\(reason.rawValue)_title",
                       message: "predictions.new_position.errors.\(reason.rawValue)_message")
      } else {
        showOrderAlert(title: "predictions.errors.title", message: "predictions.errors.failed_to_place_bet")
      }
    } catch {
      showOrderAlert(title: "predictions.errors.title", message: "predictions.errors.failed_to_place_bet")
    }
  }

  @MainActor private func reconcile(_ submission: PolymarketOrderSubmission, order: PolymarketBuyOrder,
                                    balanceID: UUID, positionID: UUID) async {
    let proxy = submission.wallet.address
    let accepted: PolymarketOrderAmounts?
    if let fill = submission.pendingFill {
      do { accepted = (try await fill.value).amounts }
      catch {
        PolymarketStore.sharedWallet.finishBuyBalance(proxy: proxy, id: balanceID, adjustment: nil)
        PolymarketPositionUpdates.shared.finishBuy(proxy: proxy, tokenID: tokenID, id: positionID, amounts: nil, discard: true)
        await refreshStores(proxy: proxy)
        return
      }
    } else if submission.response.status?.lowercased() == "matched",
              let tokens = PolymarketNumber.decimal(submission.response.takingAmount),
              let usd = PolymarketNumber.decimal(submission.response.makingAmount), tokens > 0, usd > 0 {
      accepted = PolymarketOrderAmounts(tokens: tokens, usd: usd)
    } else {
      accepted = nil
    }
    let expected = accepted ?? PolymarketOrderAmounts(tokens: order.quote.expectedTokens, usd: order.quote.expectedUsd)
    let wallet = PolymarketStore.sharedWallet
    wallet.applyBuyBalance(proxy: proxy, id: balanceID, debit: expected.usd + order.quote.quotedTotalFeeUsd)
    let updates = PolymarketPositionUpdates.shared
    updates.publishBuy(proxy: proxy, tokenID: tokenID, id: positionID, market: market, event: event,
                       outcomeIndex: outcomeIndex, teams: teams, amounts: expected)
    Task { await refreshStores(proxy: proxy) }
    switch await submission.settlement.value {
    case .failed, .unconfirmed:
      updates.finishBuy(proxy: proxy, tokenID: tokenID, id: positionID, amounts: nil, discard: true)
      wallet.finishBuyBalance(proxy: proxy, id: balanceID, adjustment: nil)
    case .unresolved:
      break
    case .matched(let amounts, let collectedFee):
      if accepted == nil {
        updates.finishBuy(proxy: proxy, tokenID: tokenID, id: positionID, amounts: amounts, discard: false)
      }
      if let collectedFee {
        let adjustment = expected.usd - amounts.usd + order.quote.quotedRainbowFeeUsd - collectedFee
        wallet.finishBuyBalance(proxy: proxy, id: balanceID, adjustment: adjustment)
      }
    }
    await refreshStores(proxy: proxy)
  }

  @MainActor private func refreshStores(proxy: String) async {
    let wallet = PolymarketStore.sharedWallet
    guard wallet.walletAddress?.caseInsensitiveCompare(proxy) == .orderedSame else { return }
    async let positions: Void = PolymarketBrowseStore.sharedPositions.loadPositions(address: proxy)
    async let balance: Void = wallet.refreshWithdrawalBalance(proxyAddress: proxy)
    _ = await (positions, balance)
  }

  private func showOrderAlert(title: String, message: String) {
    errorTitle = L.t(title)
    errorMessage = L.t(message)
    showingError = true
  }

  private func cents(_ value: String) -> String {
    let cents = (Double(value) ?? 0) * 100
    return "\(cents.formatted(.number.precision(.fractionLength(0...1))))¢"
  }
}

/// RN PolymarketOutcomeCard (components/PolymarketOutcomeCard.tsx:31-65).
private struct NewPositionOutcomeCard: View {
  let mode: RColorMode
  let accent: Color
  let cardColor: Color
  let iconURL: URL?
  let title: String
  let subtitle: String
  let groupItemTitle: String?
  let outcome: String
  let outcomeIndex: Int

  var body: some View {
    let showsBadge = !(groupItemTitle ?? "").isEmpty && !subtitle.lowercased().contains(outcome.lowercased())
    HStack(spacing: 12) {
      AsyncImage(url: iconURL) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
        .frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 6) {
          RText(title, .sub15, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
          Spacer(minLength: 0)
          if showsBadge { NewPositionOutcomeBadge(mode: mode, outcome: outcome, outcomeIndex: outcomeIndex, color: accent) }
        }
        RText(subtitle, .body17, weight: .bold)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(20)
    .frame(maxWidth: .infinity, minHeight: polymarketOutcomeCardMinHeight, alignment: .leading)
    .background(cardColor, in: RoundedRectangle(cornerRadius: 26))
    .overlay { if mode.isDark { RoundedRectangle(cornerRadius: 26).strokeBorder(accent.opacity(0.03), lineWidth: 2.5) } }
  }
}

/// RN OutcomeBadge (components/OutcomeBadge.tsx:20-58).
private struct NewPositionOutcomeBadge: View {
  let mode: RColorMode
  let outcome: String
  let outcomeIndex: Int
  let color: Color

  var body: some View {
    let redGreen = ["yes", "no", "over", "under"].contains(outcome.lowercased())
    let green = RForeground.green.resolve(mode: mode)
    let red = mode.isDark ? RColor.Polymarket.outcomeRedDark : Color.red50
    let primary = redGreen ? (outcomeIndex == 0 ? green : red) : color
    RText(outcome.uppercased(), .mini11, weight: .heavy, color: primary, align: .center)
      .shadow(color: primary.opacity(0.24), radius: 6)
      .padding(.horizontal, 6).frame(height: 18)
      .background(primary.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
      .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(primary.opacity(0.08), lineWidth: 4.0 / 3.0))
  }
}

/// RN AmountInputCard (components/amount-input-card/AmountInputCard.tsx:392-445) with the typed field and a drag track
/// standing in for the slider; `NewPositionSkeleton` mirrors its 106pt frame.
private struct NewPositionAmountCard: View {
  let mode: RColorMode
  let accent: Color
  let cardColor: Color
  let balance: Decimal
  @Binding var amount: String
  var minimum: Decimal
  let isAboveMax: Bool
  let isBelowMin: Bool
  let onSettle: () -> Void
  @FocusState private var isAmountFocused: Bool

  private var hasBalance: Bool { balance > 0 }

  var body: some View {
    VStack(spacing: 20) {
      HStack(alignment: .center) {
        VStack(alignment: .leading, spacing: 12) {
          RText(L.t("predictions.new_position.amount"), .title20, weight: .heavy, color: accent)
          subtitle
        }
        Spacer(minLength: 0)
        TextField("", text: editingAmount)
          .keyboardType(.decimalPad)
          .focused($isAmountFocused)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 30))
          .foregroundStyle(.clear)
          .tint(.clear)
          .multilineTextAlignment(.trailing).frame(width: 200)
          .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
              Text(displayedAmount.isEmpty ? "$0" : displayedAmount)
                .font(.custom(RainbowWeight.heavy.rawValue, size: 30))
                .foregroundStyle(displayedAmount.isEmpty ? accent.opacity(0.24) : accent)
              if isAmountFocused {
                Rectangle().fill(accent).frame(width: 2, height: 30)
              }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
          }
          .accessibilityLabel(L.t("predictions.new_position.amount"))
      }
      NewPositionAmountSlider(mode: mode, accent: accent, balance: balance, amount: $amount, onSettle: onSettle)
    }
    .padding(20)
    .frame(maxWidth: .infinity)
    .frame(height: polymarketInputCardHeight, alignment: .top)
    .background(cardColor, in: RoundedRectangle(cornerRadius: 28))
    .overlay { if mode.isDark { RoundedRectangle(cornerRadius: 28).strokeBorder(accent.opacity(0.06), lineWidth: 2) } }
    .onChange(of: isAmountFocused) { _, focused in
      if !focused { onSettle() }
    }
  }

  /// AmountInputCardSubtitle.tsx:35-45: balance + "Available", "No Balance" at zero, red + "Max" above the balance.
  private var subtitle: some View {
    let hasError = isAboveMax || isBelowMin
    return HStack(spacing: 3) {
      Image(systemName: "exclamationmark.circle.fill")
        .font(.system(size: 12, weight: .black))
        .foregroundStyle(RForeground.red.resolve(mode: mode))
        .frame(width: 16, height: 8)
        .opacity(hasError ? 1 : 0)
        .scaleEffect(hasError ? 1 : 0.84)
        .accessibilityHidden(true)
      if hasBalance {
        HStack(spacing: 4) {
          RText((isBelowMin ? minimum : balance).formatted(.currency(code: "USD")), .sub15, weight: .heavy, color: hasError ? RForeground.red.resolve(mode: mode) : RColor.labelSecondary)
          RText(L.t(isAboveMax ? "perps.inputs.max" : isBelowMin ? "perps.inputs.minimum" : "perps.inputs.available"), .sub15, weight: .bold, token: .labelQuaternary)
        }
      } else {
        RText(L.t("perps.inputs.no_balance"), .sub15, weight: .heavy, color: hasError ? RForeground.red.resolve(mode: mode) : RColor.labelSecondary)
      }
    }
    .offset(x: hasError ? 0 : -19)
    .animation(.easeInOut(duration: 0.4), value: hasError)
  }

  private var editingAmount: Binding<String> {
    Binding(get: { amount }, set: { amount = Self.formatInputForEditing($0) })
  }

  private var displayedAmount: String {
    guard !amount.isEmpty, (Decimal(string: amount) ?? 0) != 0 else { return "" }
    let decimalIndex = amount.firstIndex(of: ".") ?? amount.endIndex
    let integer = amount[..<decimalIndex]
    var grouped = ""
    for (index, digit) in integer.reversed().enumerated() {
      if index > 0 && index.isMultiple(of: 3) { grouped.append(",") }
      grouped.append(digit)
    }
    return "$" + String(grouped.reversed()) + amount[decimalIndex...]
  }

  /// AmountInputCard.tsx:107-123 formatInputForEditing: digits and one point, no leading zeros, two decimals.
  static func formatInputForEditing(_ text: String) -> String {
    let cleaned = text.filter { ("0"..."9").contains($0) || $0 == "." }
    guard !cleaned.isEmpty else { return "" }
    let parts = cleaned.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    let integer = String(parts[0].drop { $0 == "0" })
    guard parts.count > 1 else { return integer.isEmpty ? "0" : integer }
    let fraction = parts[1].filter { $0 != "." }.prefix(2)
    return "\(integer.isEmpty ? "0" : integer).\(fraction)"
  }
}

private func newPositionFormattedAmount(_ amount: Decimal) -> String {
  amount.formatted(.number.precision(.fractionLength(2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
}

/// Amount track: AmountSlider colors (AmountInputCard.tsx:74-81), 10pt tall as in the skeleton (PolymarketNewPositionSheet.tsx:399).
private struct NewPositionAmountSlider: View {
  let mode: RColorMode
  let accent: Color
  let balance: Decimal
  @Binding var amount: String
  let onSettle: () -> Void
  @State private var startProgress: Double?
  @State private var previousProgress: Double?
  @State private var displayedProgress: Double?
  @State private var overshoot: CGFloat = 0
  @State private var pressed = false
  @StateObject private var spring = NewPositionSliderSpring()

  private let sliderSpring = Animation.interpolatingSpring(mass: 1.25, stiffness: 450, damping: 40, initialVelocity: 0)

  private var progress: Double {
    guard balance > 0 else { return 0 }
    let ratio = NSDecimalNumber(decimal: (Decimal(string: amount) ?? 0) / balance).doubleValue
    return ratio.isFinite ? min(1, max(0, ratio)) : 0
  }

  var body: some View {
    GeometryReader { proxy in
      let width = proxy.size.width
      let shown = min(1, max(0, displayedProgress ?? progress))
      ZStack(alignment: .leading) {
        Capsule().fill(mode.isDark ? RColor.Polymarket.marketButtonDark : accent.opacity(0.12))
        Capsule().fill(accent).frame(width: max(0, (width - 16) * shown))
        Capsule().fill(mode.isDark ? RColor.label : RColor.labelSecondary)
          .frame(width: 4, height: (pressed ? 14 : 10) * 5 / 6)
          .frame(width: 16)
          .offset(x: (width - 16) * shown)
      }
      .frame(height: pressed ? 14 : 10)
      // Slider.tsx:342-351 stretches and shifts the entire track during overscroll.
      .scaleEffect(x: (pressed ? 1.025 : 1) + abs(overshoot) / max(width, 1),
                   y: (pressed ? 1.025 : 1) - abs(overshoot) / max(width, 1) * 3)
      .offset(x: overshoot * 0.75)
      .frame(height: 10)
      .overlay {
        NewPositionSliderPan(
          began: {
            spring.stop()
            let current = displayedProgress ?? progress
            startProgress = current
            previousProgress = current
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(sliderSpring) { pressed = true }
          },
          changed: { translation in
            guard width > 0 else { return }
            let raw = (startProgress ?? progress) + Double(translation / width)
            let fraction = min(1, max(0, raw))
            updateProgress(fraction)
            // Slider.tsx:177-199 caps overscroll at 80pt before applying resistance.
            let distance = max(-80, min(80, (CGFloat(raw) - CGFloat(fraction)) * width))
            overshoot = distance / (1 + abs(distance) / 80 * 9)
          },
          ended: { translation, velocity, recognized in
            withAnimation(sliderSpring) {
              pressed = false
              overshoot = 0
            }
            defer { startProgress = nil; previousProgress = nil }
            guard recognized, width > 0 else { return }
            let current = displayedProgress ?? progress
            if balance <= 0 {
              // AmountInputCard.tsx:286-300 resets a zero-balance slider and reports an error on settlement.
              UINotificationFeedbackGenerator().notificationOccurred(.error)
              spring.animate(from: current, to: 0, mass: 0.8, stiffness: 275, damping: 100,
                             update: { updateProgress($0) }, completion: {})
              return
            }
            let changed = current != (startProgress ?? current)
            let target: Double?
            // Slider.tsx:226-286 uses velocity only to choose the next snap point.
            if current >= 0.995 {
              target = 1
            } else if current <= 0.005 {
              target = 0
            } else if abs(velocity) > 100 {
              let points = [0.0, 0.25, 0.5, 0.75, 1.0]
              target = velocity > 0
                ? (points.first { $0 > current + 0.005 } ?? 1)
                : (points.last { $0 < current - 0.005 } ?? 0)
            } else {
              target = nil
            }
            if let target {
              let edge = target == 0 || target == 1
              spring.animate(from: current, to: target, mass: 0.8,
                             stiffness: edge && (current <= 0.005 || current >= 0.995) ? 275 : 800,
                             damping: edge && (current <= 0.005 || current >= 0.995) ? 100 : 42,
                             update: { updateProgress($0) },
                             completion: { onSettle() })
            } else if changed {
              onSettle()
            }
          }
        )
        .frame(width: width + 40, height: 90)
      }
      .onChange(of: amount) { _, _ in
        if startProgress == nil && !spring.isRunning { displayedProgress = nil }
      }
      .onDisappear { spring.stop() }
    }
    .frame(height: 10)
    .accessibilityElement()
    .accessibilityLabel(L.t("predictions.new_position.amount"))
    .accessibilityValue("\(Int((progress * 100).rounded()))%")
    .accessibilityAdjustableAction { direction in
      let step: Decimal = direction == .increment ? 0.1 : -0.1
      var raw = min(balance, max(0, (Decimal(string: amount) ?? 0) + balance * step))
      var rounded = Decimal()
      NSDecimalRound(&rounded, &raw, 2, .plain)
      amount = rounded == 0 ? "" : newPositionFormattedAmount(rounded)
      onSettle()
    }
  }

  private func updateProgress(_ fraction: Double) {
    let fraction = min(1, max(0, fraction))
    if balance > 0, let previous = previousProgress ?? displayedProgress {
      // Slider.tsx:142-154 reacts to crossings, including during the release spring.
      if fraction >= 0.995 && previous < 0.995 {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
      } else if fraction < 0.005 && previous >= 0.005 {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
      }
    }
    previousProgress = fraction
    displayedProgress = fraction
    setProgress(fraction)
  }

  private func setProgress(_ fraction: Double) {
    var raw = balance * Decimal(fraction)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &raw, 2, .plain)
    amount = rounded == 0 ? "" : newPositionFormattedAmount(rounded)
  }
}

// Slider.tsx:207-300 springs progress itself; updating on each display frame also
// keeps the amount and edge reactions in sync with the animated progress.
@MainActor private final class NewPositionSliderSpring: NSObject, ObservableObject {
  private var displayLink: CADisplayLink?
  private var started: CFTimeInterval = 0
  private var from = 0.0
  private var target = 0.0
  private var mass = 0.0
  private var stiffness = 0.0
  private var damping = 0.0
  private var update: ((Double) -> Void)?
  private var completion: (() -> Void)?

  var isRunning: Bool { displayLink != nil }

  func animate(from: Double, to: Double, mass: Double, stiffness: Double, damping: Double,
               update: @escaping (Double) -> Void, completion: @escaping () -> Void) {
    stop()
    self.from = from
    target = to
    self.mass = mass
    self.stiffness = stiffness
    self.damping = damping
    self.update = update
    self.completion = completion
    started = CACurrentMediaTime()
    let link = CADisplayLink(target: self, selector: #selector(tick))
    displayLink = link
    link.add(to: .main, forMode: .common)
  }

  func stop() {
    displayLink?.invalidate()
    displayLink = nil
    update = nil
    completion = nil
  }

  @objc private func tick() {
    let time = CACurrentMediaTime() - started
    let alpha = damping / (2 * mass)
    let discriminant = alpha * alpha - stiffness / mass
    let displacement = from - target
    let value: Double
    let velocity: Double
    if discriminant > 0 {
      let root = sqrt(discriminant)
      let r1 = -alpha + root
      let r2 = -alpha - root
      let a = -displacement * r2 / (r1 - r2)
      let b = displacement - a
      value = target + a * exp(r1 * time) + b * exp(r2 * time)
      velocity = a * r1 * exp(r1 * time) + b * r2 * exp(r2 * time)
    } else {
      let omega = sqrt(-discriminant)
      let decay = exp(-alpha * time)
      let c = displacement * alpha / omega
      value = target + decay * (displacement * cos(omega * time) + c * sin(omega * time))
      velocity = -decay * displacement * (omega + alpha * alpha / omega) * sin(omega * time)
    }
    if abs(value - target) < 0.0001 && abs(velocity) < 0.02 {
      let finish = completion
      update?(target)
      stop()
      finish?()
    } else {
      update?(value)
    }
  }
}

// UIPanGestureRecognizer supplies UIKit's actual points-per-second velocity on iOS 17+.
private struct NewPositionSliderPan: UIViewRepresentable {
  var began: () -> Void
  var changed: (CGFloat) -> Void
  var ended: (CGFloat, CGFloat, Bool) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.backgroundColor = .clear
    let pan = TouchPan(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
    pan.delegate = context.coordinator
    pan.onTouchDown = { context.coordinator.touchBegan() }
    pan.onTouchEnd = { context.coordinator.touchEnded($0) }
    view.addGestureRecognizer(pan)
    return view
  }

  func updateUIView(_ view: UIView, context: Context) { context.coordinator.parent = self }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var parent: NewPositionSliderPan
    private var didRecognize = false
    init(parent: NewPositionSliderPan) { self.parent = parent }
    func touchBegan() {
      didRecognize = false
      parent.began()
    }


    @objc func pan(_ recognizer: UIPanGestureRecognizer) {
      switch recognizer.state {
      case .began, .changed:
        didRecognize = true
        parent.changed(recognizer.translation(in: recognizer.view).x)
      case .ended, .cancelled:
        parent.ended(recognizer.translation(in: recognizer.view).x,
                     recognizer.velocity(in: recognizer.view).x, recognizer.state == .ended)
      default: break
      }
    }

    func touchEnded(_ recognizer: UIPanGestureRecognizer) {
      if !didRecognize { parent.ended(0, 0, false) }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
  }

  final class TouchPan: UIPanGestureRecognizer {
    var onTouchDown: (() -> Void)?
    var onTouchEnd: ((UIPanGestureRecognizer) -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
      if numberOfTouches == 0 { onTouchDown?() }
      super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
      super.touchesEnded(touches, with: event)
      onTouchEnd?(self)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
      super.touchesCancelled(touches, with: event)
      onTouchEnd?(self)
    }
  }
}

/// RN OrderSummary (:309-346). `nil` renders as `—`.
private struct NewPositionOrderSummary: View {
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  var spread: String?
  var averagePrice: String?
  var amountToWin: String?

  var body: some View {
    VStack(spacing: 24) {
      row(L.t("predictions.new_position.spread"), spread)
      row(L.t("predictions.new_position.average_price"), averagePrice)
      row(L.t("predictions.new_position.to_win"), amountToWin, weight: .heavy, token: .green, glow: true)
    }
  }

  /// `glow` is RN `<TextShadow blur={6} shadowOpacity={0.24}>` (:338) around the green value.
  private func row(_ label: String, _ value: String?, weight: RainbowWeight = .bold, token: RForeground = .label, glow: Bool = false) -> some View {
    let glowColor = token.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)).opacity(glow ? 0.24 : 0)
    return HStack {
      RText(label, .sub15, weight: .semibold, token: .labelTertiary)
      Spacer()
      RText(value ?? "—", .body17, weight: weight, token: token)
        .shadow(color: glowColor, radius: 3)
    }.padding(.horizontal, 16)
  }
}

/// RN HoldToActivateButton / deposit button chrome (:262-298): 48pt capsule, `getButtonColor` fill, 2pt white@0.08 stroke,
/// white@0.5 label while disabled.
private struct NewPositionButton: View {
  let label: String
  let color: Color

  var body: some View {
    RText(label, .title20, weight: .heavy, color: RColor.Polymarket.p3WhiteHalf, align: .center)
      .frame(maxWidth: .infinity).frame(height: 48)
      .background(color, in: Capsule())
      .overlay(Capsule().strokeBorder(RColor.Polymarket.p3WhiteBorder, lineWidth: 2))
      .accessibilityAddTraits(.isButton)
      .accessibilityElement(children: .combine)
  }
}

// PolymarketNoLiquidityCard.tsx:10–27.
private struct NewPositionLiquidityCard: View {
  let noSellers: Bool

  var body: some View {
    HStack(spacing: 12) {
      RText("\u{1001FF}", .title20, weight: .heavy, token: .orange)
      VStack(alignment: .leading, spacing: 8) {
        RText(L.t(noSellers ? "predictions.new_position.no_liquidity_title" : "predictions.new_position.insufficient_liquidity_title"), .sub15, weight: .bold)
        RText(L.t(noSellers ? "predictions.new_position.no_liquidity_description" : "predictions.new_position.insufficient_liquidity_description"), .caption13, weight: .medium, token: .labelTertiary)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 20).padding(.vertical, 16)
    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RColor.separatorSecondary, lineWidth: 2))
  }
}

// HoldToActivateButton.tsx:29–32; PolymarketNewPositionSheet.tsx:272–287.
private struct NewPositionHoldButton: View {
  let color: Color
  let disabled: Bool
  let processing: Bool
  let action: () -> Void
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @State private var showSpinner = false
  @State private var activating = false

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(color)
        Capsule().fill(RColor.Polymarket.white22).frame(width: geometry.size.width * progress)
        if showSpinner {
          DelegationSpinner(color: .white, size: 25).padding(.leading, 18)
            .transition(.opacity)
        }
        RText(L.t(processing ? "predictions.new_position.placing_bet" : "predictions.new_position.hold_to_place_bet"),
              .title20, weight: .heavy, color: disabled ? RColor.Polymarket.white50 : Color.white, align: .center)
          .frame(maxWidth: .infinity)
      }
      .clipShape(Capsule())
      .overlay(Capsule().strokeBorder(RColor.Polymarket.white08, lineWidth: 2))
      .scaleEffect(pressing ? 0.96 : 1)
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30, pressing: { down in
        guard !disabled && !processing && !activating else { return }
        pressing = down
        withAnimation(down ? .linear(duration: 0.5) : .spring()) {
          progress = down ? 1 : 0
        }
      }, perform: {
        activate()
      })
      .accessibilityElement()
      .accessibilityLabel(L.t("predictions.new_position.hold_to_place_bet"))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { activate() }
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

  private func activate() {
    guard !disabled && !processing && !activating else { return }
    activating = true
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    // HoldToActivateButton.tsx:152-163 waits for the 150ms scale-back before submission.
    withAnimation(.linear(duration: 0.15)) { pressing = false }
    Task {
      try? await Task.sleep(for: .milliseconds(150))
      action()
      activating = false
    }
  }
}

/// RN BetDetailsError (:348-363): copy `sports.entry_error`, retry pill fillTertiary radius 22 height 44.
private struct NewPositionBetDetailsError: View {
  let onRetry: () -> Void

  var body: some View {
    VStack(spacing: 20) {
      RText(L.t("sports.entry_error"), .body17, weight: .bold, token: .labelSecondary, align: .center)
      Button(action: onRetry) {
        RText(L.t("sports.retry"), .body17, weight: .bold, token: .accent)
          .frame(height: 44).padding(.horizontal, 20)
          .rainbowBackground(.fillTertiary, in: RoundedRectangle(cornerRadius: 22))
      }.buttonStyle(.pressAnimation())
    }.frame(maxWidth: .infinity).padding(.vertical, 28)
  }
}

/// RN NewPositionSkeleton (:365-419). Static fillTertiary shapes, no shimmer.
private struct NewPositionSkeleton: View {
  let accent: Color
  let cardColor: Color
  let buttonColor: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        bar(width: 38, height: 38, radius: 10)
        VStack(alignment: .leading, spacing: 12) {
          bar(height: 10, radius: 4)
          // styles.skeletonSubtitle: width '75%' of the column.
          GeometryReader { proxy in bar(width: proxy.size.width * 0.75, height: 12, radius: 4) }.frame(height: 12)
        }.frame(maxWidth: .infinity)
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: polymarketOutcomeCardMinHeight)
      .background(cardColor, in: RoundedRectangle(cornerRadius: 26))
      .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 20) {
        HStack {
          VStack(alignment: .leading, spacing: 12) {
            RText(L.t("predictions.new_position.amount"), .title20, weight: .heavy, color: accent)
            bar(width: 96, height: 12, radius: 4)
          }
          Spacer(minLength: 0)
          bar(width: 110, height: 30, radius: 8)
        }
        bar(height: 10, radius: 10)
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: polymarketInputCardHeight, alignment: .top)
      .background(cardColor, in: RoundedRectangle(cornerRadius: 28))
    }
    NewPositionOrderSummary()
    NewPositionButton(label: L.t("predictions.new_position.hold_to_place_bet"), color: buttonColor)
      .disabled(true)
  }

  /// `<Box background="fillTertiary">`: the token resolves against the inherited color mode.
  private func bar(width: CGFloat? = nil, height: CGFloat, radius: CGFloat) -> some View {
    Color.clear
      .frame(width: width, height: height)
      .rainbowBackground(.fillTertiary, in: RoundedRectangle(cornerRadius: radius))
  }
}

/// perps/constants.ts:35 INPUT_CARD_HEIGHT and PolymarketOutcomeCard.tsx:14 POLYMARKET_OUTCOME_CARD_MIN_HEIGHT.
private let polymarketInputCardHeight: CGFloat = 106
private let polymarketOutcomeCardMinHeight: CGFloat = 78

/// RN getButtonColor (:421-423): getSolidColorEquivalent({ background: accent, foreground: '#000000', opacity: 0.4 }),
/// i.e. the accent blended 40% toward black.
private func newPositionButtonColor(accent: Color) -> Color {
  var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
  UIColor(accent).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
  return Color(UIColor(red: red * 0.6, green: green * 0.6, blue: blue * 0.6, alpha: 1))
}

struct PolymarketMarketDescriptionSheet: View {
  let description: String
  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      RText(L.t("predictions.event.rules"), .heading26, weight: .heavy)
      ScrollView {
        Text((try? AttributedString(markdown: description)) ?? AttributedString(description))
          .font(.custom(RainbowWeight.medium.rawValue, size: 20)).foregroundStyle(RColor.labelSecondary)
          .frame(maxWidth: .infinity, alignment: .leading).panModalContent()
      }
    }.padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 44)
      .frame(maxHeight: UIScreen.main.bounds.height * 0.725)
      .background(RColor.surfacePrimaryElevated)
      .polymarketPanel()
  }
}

struct PolymarketExplainSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var step = 0
  private var titles: [String] {
    (1...3).map { L.t("predictions.explain_sheet.steps.step_\($0).title") }
  }
  private var subtitles: [String] {
    (1...3).map { L.t("predictions.explain_sheet.steps.step_\($0).subtitle_parts.0") }
  }
  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("predictions.explain_sheet.title"), .title20, weight: .black)
      Image("PolymarketExplainer\(step + 1)")
        .resizable().scaledToFit().frame(width: 332, height: 280)
      RText(titles[step], .heading34, weight: .heavy, align: .center)
      RText(subtitles[step], RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .medium), token: .labelTertiary, align: .center)
        .padding(.horizontal, step == 0 ? 20 : 0)
      Spacer()
      HStack(spacing: 6) { ForEach(0..<3) { index in Circle().fill(index == step ? RColor.label : RColor.labelTertiary).frame(width: 6, height: 6) } }
      Button(L.t(step == 2 ? "predictions.explain_sheet.get_started" : "predictions.explain_sheet.next")) { if step == 2 { dismiss() } else { step += 1 } }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20)).frame(maxWidth: .infinity).frame(height: 56)
        .background(RColor.fill, in: Capsule()).buttonStyle(.pressAnimation())
    }.padding(24).frame(height: 625).frame(maxWidth: .infinity)
      .background {
        ZStack {
          Color.black
          LinearGradient(colors: [RColor.Polymarket.white08, .clear], startPoint: .top, endPoint: .bottom)
        }
      }
      .polymarketPanel()
      .environment(\.colorScheme, .dark)
      .rainbowColorMode(.dark)
  }
}

struct PolymarketTradeEntry: Identifiable {
  let id = UUID()
  let eventID: String?
  let marketID: String?
  let outcomeIndex: Int?
  let tokenID: String?
  let accent: PolymarketThemeColor
}

struct PolymarketTradeEntrySheet: View {
  let entry: PolymarketTradeEntry
  @State private var store = PolymarketStore()
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @State private var loading = true
  @State private var attempt = 0

  var body: some View {
    Group {
      if let event = store.event, let market = event.markets?.first(where: { $0.id == entry.marketID }),
         let index = entry.outcomeIndex, index >= 0, index < market.outcomeNames.count,
         let token = entry.tokenID, !token.isEmpty, market.active == true, market.closed != true,
         market.archived != true, market.acceptingOrders == true,
         index < market.tokenIDs.count, market.tokenIDs[index] == token {
        PolymarketTradeSheet(market: market, event: event, outcomeIndex: index, tokenID: token, accentOverride: entry.accent)
      } else {
        let mode = colorMode ?? (colorScheme == .dark ? .dark : .light)
        let accent = entry.accent.color(for: mode)
        VStack(alignment: .leading, spacing: 28) {
          RText(L.t("predictions.new_position.title"), .heading26, weight: .heavy)
          if loading || store.isLoading {
            // PolymarketNewPositionSheet.tsx:91-98 uses the full sheet skeleton while details load.
            NewPositionSkeleton(accent: accent,
                                cardColor: mode.isDark ? accent.opacity(0.08) : RColor.Polymarket.p3WhiteCard,
                                buttonColor: newPositionButtonColor(accent: accent))
          } else {
            NewPositionBetDetailsError { attempt += 1 }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 32).padding(.top, 43).padding(.bottom, 24)
        .background {
          ZStack {
            mode.isDark ? RColor.Polymarket.p3Black : RColor.Polymarket.fundingBackgroundLight
            LinearGradient(colors: mode.isDark ? [accent.reinterpretedAsSRGB().opacity(0.22), accent.reinterpretedAsSRGB().opacity(0)] : [accent.reinterpretedAsSRGB().opacity(0), accent.reinterpretedAsSRGB().opacity(0.06)],
                           startPoint: mode.isDark ? .top : UnitPoint(x: 0.5, y: 0.12),
                           endPoint: mode.isDark ? .bottom : UnitPoint(x: 0.5, y: 0.82))
          }.ignoresSafeArea()
        }
        .polymarketPanel()
      }
    }
    .task(id: attempt) {
      loading = true
      defer { loading = false }
      guard let eventID = entry.eventID else { return }
      // PolymarketNewPositionSheet.tsx:94 forces a fresh request on retry.
      await store.load(eventId: eventID, force: attempt > 0)
    }
  }
}
