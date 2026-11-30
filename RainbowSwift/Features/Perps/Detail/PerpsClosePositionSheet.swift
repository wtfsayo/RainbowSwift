// Port of src/features/perps/screens/ClosePositionBottomSheet.tsx
import SwiftUI

struct PerpsClosePositionSheet: View {
  let position: PerpsClearinghouse.PositionEntry.Position
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppModel.self) private var app
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(PerpsStore.self) private var store
  @Environment(\.scenePhase) private var scenePhase
  @State private var fraction = 1.0
  @State private var processing = false
  @State private var error: String?
  @State private var selectedTrade: PerpsTrade?

  private var market: PerpsMarket? { store.markets.first { $0.symbol == position.coin } }
  private var value: Decimal { Decimal(string: position.positionValue) ?? 0 }
  private var pnl: Decimal { Decimal(string: position.unrealizedPnl) ?? 0 }
  private var margin: Decimal { Decimal(string: position.marginUsed) ?? 0 }
  private var equity: Decimal { PerpsRules.equity(position) }
  private var size: Decimal { abs(Decimal(string: position.szi) ?? 0) }
  private var valid: Bool { app.account?.isReadOnly == false && !processing && market != nil && fraction > 0 && value * Decimal(fraction) >= PerpsRules.minimumNotional }

  var body: some View {
    VStack(spacing: 0) {
    VStack(spacing: 24) {
      RText(L.t("perps.actions.close_position") + " · " + position.coin, .title20, weight: .heavy)
      if fraction > 0 && value * Decimal(fraction) < PerpsRules.minimumNotional && value > 0 {
        RText("\(L.t("perps.close_position.minimum_amount_is")) \(NSDecimalNumber(decimal: PerpsRules.minimumNotional * 100 / value).doubleValue.rounded(.up).formatted(.number.precision(.fractionLength(0))))%", .sub15, weight: .bold, color: RColor.negative)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      VStack(spacing: 20) {
        HStack {
          VStack(alignment: .leading, spacing: 12) {
            RText(L.t("perps.inputs.amount"), .title20, weight: .heavy, color: perpsGreen)
            RText("\(perpsFormatUSD(equity)) \(L.t("perps.positions.total"))", .sub15, weight: .heavy, token: .labelSecondary)
          }
          Spacer()
          RText("\(Int((fraction * 100).rounded()))%", .heading26, weight: .heavy, color: perpsGreen)
        }
        PerpsSlider(value: $fraction, onSettle: { fraction = ($0 * 100).rounded() / 100 })
      }.padding(20).frame(height: 106).background(colorScheme == .dark ? RColor.Perps.darkCardUIKit : .white, in: RoundedRectangle(cornerRadius: 28))
      VStack(spacing: 18) {
        HStack { RText(L.t("perps.deposit.receive"), .body17, token: .labelSecondary); Spacer(); RText(perpsFormatUSD(equity * Decimal(fraction)), .body17, weight: .semibold) }
        HStack { RText(L.t(pnl < 0 ? "perps.close_position.estimated_loss" : "perps.close_position.estimated_profit"), .body17, token: .labelSecondary); Spacer(); RText((pnl >= 0 ? "+" : "") + perpsFormatUSD(pnl * Decimal(fraction)), .body17, weight: .semibold, color: pnl < 0 ? RColor.negative : RColor.positive) }
      }.padding(16).background(perpsGreen.opacity(0.05), in: RoundedRectangle(cornerRadius: 24))
      DelegationHoldToActivateButton(backgroundColor: perpsGreen, disabledBackgroundColor: perpsGreen.opacity(0.24),
        disabled: !valid, isProcessing: processing, label: L.t("perps.close_position.hold_to_close"),
        processingLabel: L.t("perps.close_position.closing"), showBiometryIcon: false, height: 48, textColor: colorScheme == .dark ? .black : .white) { Task { await close() } }
    }.padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 20)
      .background(colorScheme == .dark ? RColor.Perps.sheetBackgroundUIKit : RColor.Perps.closeSheetLight, in: RoundedRectangle(cornerRadius: 42))
      .overlay(alignment: .top) {
        Capsule().fill(Color.primary.opacity(0.3)).frame(width: 36, height: 5)
          .frame(maxWidth: .infinity).frame(height: 32, alignment: .top).padding(.top, 14).panModalDragRegion()
      }
      .padding(.horizontal, 8)
      Color.clear.frame(height: max(8, bottomInset + 5))
    }
      // ClosePositionBottomSheet.tsx:103-109 subscribes the position's Hyperliquid mid-price.
      .liveTokenSubscription(tokenId: "\(position.coin):\(PerpsDepositExecution.hypercoreChainID)", route: .perpsFast)
      .task(id: scenePhase) {
        guard scenePhase == .active else { return }
        await store.subscribeMidPrices(fast: true)
      }
      .panModalSheet(item: $selectedTrade, onDismiss: {
        Task {
          if let address = app.account?.address { await store.refresh(address: address) }
          dismiss()
        }
      }, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, interactWithScrollView: false, transitionDuration: 0.3, springDamping: 1) { trade in PerpsTradeDetailsSheet(trade: trade) }
      .alert(L.t("perps.common.error_submitting_order"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        Button("OK", role: .cancel) { error = nil }
      } message: { Text(error ?? "") }
  }

  @MainActor private func close() async {
    guard valid, let market, let account = app.account else { return }
    processing = true
    defer { processing = false }
    do {
      let orderID = try await HyperliquidExchangeClient.shared.closePosition(market: market, positionIsLong: (Decimal(string: position.szi) ?? 0) > 0,
        size: AmountFormatting.plainString(size * Decimal(fraction)), leverage: position.leverage.value, address: account.address)
      if let orderID {
        if let trade = perpsTrades(store).first(where: { $0.fill.oid == orderID && $0.fill.coin == position.coin }) {
          selectedTrade = trade
          return
        }
        // waitForTradeByOrderId.ts:25-56 polls order status before fetching fills.
        let deadline = Date().addingTimeInterval(5)
        var filled = false
        while Date() < deadline {
          if try await store.isOrderFilled(address: account.address, orderID: orderID) {
            filled = true
            break
          }
          guard Date().addingTimeInterval(0.5) < deadline else { break }
          try await Task.sleep(for: .milliseconds(500))
        }
        while filled && Date() < deadline {
          try await store.refreshHistory(address: account.address)
          if let trade = perpsTrades(store).first(where: { $0.fill.oid == orderID && $0.fill.coin == position.coin }) {
            selectedTrade = trade
            return
          }
          guard Date().addingTimeInterval(0.5) < deadline else { break }
          try await Task.sleep(for: .milliseconds(500))
        }
      }
      await store.refresh(address: account.address)
      dismiss()
    } catch is CancellationError {
      return
    } catch { self.error = error.localizedDescription }
  }
}
