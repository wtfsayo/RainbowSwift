// Port of src/features/polymarket/screens/polymarket-redeem-position-sheet/PolymarketRedeemPositionSheet.tsx
import SwiftUI
import UIKit

struct PolymarketRedeemPositionSheet: View {
  private let initialPosition: PolymarketPosition
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @State private var processing = false
  @State private var isPresented = true
  @State private var showingError = false
  @State private var progress: CGFloat = 0
  @State private var imageColor: PolymarketThemeColor?
  init(position: PolymarketPosition) { self.initialPosition = position }

  private var position: PolymarketPosition {
    guard let proxy = initialPosition.proxyWallet else { return initialPosition }
    return PolymarketPositionUpdates.shared.position(tokenID: initialPosition.tokenId, proxy: proxy) ?? initialPosition
  }

  private var isClaim: Bool { position.currentSize == position.currentValue }
  private var accent: Color {
    let eventColor = imageColor ?? PolymarketTeamColors.colorBySeed(position.event?.id ?? position.conditionId ?? "")
    let marketColor = position.market.map { PolymarketTeamColors.marketColors(market: $0, eventColor: eventColor).color } ?? eventColor
    return PolymarketTeamColors.positionColors(outcome: position.outcome, outcomeIndex: position.outcomeIndex ?? 0, teams: position.teams, marketColor: marketColor)
      .color(isDark: colorScheme == .dark)
  }
  private var label: String { L.t(isClaim ? "predictions.manage_position.hold_to_claim" : "predictions.manage_position.hold_to_clear") }
  private var loadingLabel: String { L.t(isClaim ? "predictions.manage_position.claiming" : "predictions.manage_position.clearing") }

  var body: some View {
    let dark = colorScheme == .dark
    ViewThatFits(in: .vertical) {
      panelContent.fixedSize(horizontal: false, vertical: true)
      ScrollView { panelContent.panModalContent() }
    }
    .background {
      ZStack {
        (dark ? RColor.Polymarket.redeemBackgroundDark : RColor.surfaceSecondary)
        // src/features/polymarket/screens/polymarket-redeem-position-sheet/PolymarketRedeemPositionSheet.tsx:84.
        LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(dark ? 0.22 : 0), accent.reinterpretedAsSRGB().opacity(dark ? 0 : 0.06)], startPoint: .top, endPoint: .bottom)
      }
    }
    .polymarketPanel()
    .onDisappear { isPresented = false }
    .task(id: position.event?.icon ?? position.market?.icon) {
      imageColor = await PolymarketRedeemImageColor.load(url: (position.event?.icon ?? position.market?.icon).flatMap(URL.init(string:)))
    }
    .alert(L.t("predictions.errors.title"), isPresented: $showingError) {
      Button("OK", role: .cancel) { }
    } message: { Text(L.t("predictions.errors.failed_to_claim")) }
  }

  private var panelContent: some View {
    let dark = colorScheme == .dark
    return VStack(spacing: 24) {
      VStack(spacing: 18) {
        RText(L.t("predictions.manage_position.position_value"), .title20, weight: .heavy, token: .labelTertiary)
        Text(position.currentValue.formatted(.currency(code: "USD")))
          .font(.system(size: 44, weight: .heavy)).monospacedDigit().foregroundStyle(RColor.label)
        RText((position.unrealizedPnl >= 0 ? "+" : "-") + abs(position.unrealizedPnl).formatted(.currency(code: "USD")), .title20, weight: .bold,
              color: (position.unrealizedPnl >= 0 ? RColor.Polymarket.outcomeGreen : RColor.Polymarket.outcomeThemeRed).resolve(dark: dark))
      }
      .frame(maxWidth: .infinity).padding(.top, 71).padding(.bottom, 54)
      positionCard
      holdButton
    }
    .padding(.horizontal, 24).padding(.bottom, 24)
  }

  private var positionCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let event = position.event {
        HStack(spacing: 7) {
          AsyncImage(url: event.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
            .frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
          RText(event.title, .sub15, weight: .bold, token: .labelSecondary, numberOfLines: 1)
          Spacer(minLength: 0)
        }
        .padding(.leading, 8).padding(.vertical, 6)
        .background(LinearGradient(colors: [colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.06) : RColor.Polymarket.positionGradient.reinterpretedAsSRGB().opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(LinearGradient(colors: [colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.04) : RColor.Polymarket.positionGradient.reinterpretedAsSRGB(), .clear], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
      }
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          RText(L.t("predictions.position.outcome"), .sub15, weight: .semibold, token: .labelQuaternary)
          Spacer()
          RText(L.t(isClaim ? "predictions.position.won_badge" : "predictions.position.lost_badge"), .sub15, weight: .heavy, color: .white)
            .padding(.horizontal, 8).frame(height: 26)
            .background(Capsule().fill(badgeColor.shadow(.inner(color: RColor.Polymarket.white28, radius: 2.5, x: 0, y: 1))))
            .overlay(Capsule().strokeBorder(colorScheme == .dark ? RColor.Polymarket.white12 : RColor.Polymarket.black12, lineWidth: colorScheme == .dark ? 2 : 2 / 3))
            .padding(.bottom, -16)
        }
        HStack(spacing: 6) {
          if position.market?.icon != (position.event?.icon ?? position.market?.icon) {
            AsyncImage(url: position.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
              .frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
          }
          Image(systemName: isClaim ? "checkmark" : "xmark")
            .font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
            .frame(width: 16, height: 16).background(Circle().fill(badgeColor.shadow(.inner(color: RColor.Polymarket.white28, radius: 2.5, x: 0, y: 1))))
            .overlay(Circle().strokeBorder(RColor.Polymarket.white12, lineWidth: colorScheme == .dark ? 1 : 2 / 3))
          RText(outcomeTitle, .body17, weight: .bold, numberOfLines: 1)
          if position.market?.groupItemTitle?.isEmpty == false { outcomeBadge }
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        HStack {
          statistic("predictions.position.odds", position.currentPrice.map { ($0 * 100).formatted(.number.precision(.fractionLength(0...8)).grouping(.never)) + "%" } ?? "—")
          Spacer(minLength: 4)
          statistic("predictions.position.bet", position.entryCostUSDC.map { polymarketCompactUSD($0, decimals: 2) } ?? "—")
          Spacer(minLength: 4)
          statistic(isClaim ? "predictions.position.won" : "predictions.position.to_win", polymarketCompactUSD(position.currentSize, decimals: 2))
        }
      }.padding(.horizontal, 4)
    }
    .padding(12)
    .background(LinearGradient(colors: [colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.14) : RColor.Polymarket.white80, .clear], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 24))
    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(LinearGradient(colors: [colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.06) : .white, .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1))
  }

  private var badgeColor: Color {
    colorScheme == .dark ? (isClaim ? RColor.Polymarket.wonDark : RColor.Polymarket.lostDark) : (isClaim ? RColor.Polymarket.outcomeGreen : RColor.Polymarket.outcomeThemeRed).resolve(dark: false)
  }

  private var outcomeBadge: some View {
    let standard = ["yes", "no", "over", "under"].contains(position.outcome.lowercased())
    let tint = standard ? (position.outcomeIndex == 0 ? RColor.Polymarket.outcomeGreen.resolve(dark: colorScheme == .dark) : (colorScheme == .dark ? RColor.Polymarket.outcomeRedDark : Color.red50)) : accent
    return RText(position.outcome.uppercased(), .mini11, weight: .heavy, color: tint)
      .padding(.horizontal, 6).frame(height: 18)
      .background(tint.opacity(0.12), in: Capsule())
      .overlay(Capsule().strokeBorder(tint.opacity(0.08), lineWidth: 2))
      .shadow(color: tint.opacity(0.24), radius: 12)
  }

  private var outcomeTitle: String {
    guard let market = position.market else { return position.outcome }
    if let line = market.line, line != 0 {
      if line > 0 { return "\(position.outcome) \(line.formatted())" }
      let sign = position.outcomeIndex == 0 ? "-" : "+"
      return "\(position.outcome) \(sign)\(abs(line).formatted())"
    }
    return (market.groupItemTitle?.isEmpty == false ? market.groupItemTitle : nil) ?? position.outcome
  }

  private func statistic(_ title: String, _ value: String) -> some View {
    HStack(spacing: 3) {
      RText(L.t(title), .sub15, weight: .bold, token: .labelQuaternary)
      RText(value, .sub15, weight: .bold, token: .labelSecondary, numberOfLines: 1)
    }
  }

  private var holdButton: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(accent.opacity(0.7))
        Capsule().fill(RColor.Polymarket.white30).frame(width: geometry.size.width * progress)
        HStack {
          Spacer()
          if processing { ProgressView().tint(.white).padding(.trailing, 4) }
          RText(processing ? loadingLabel : label, .title20, weight: .heavy, color: .white, numberOfLines: 1)
          Spacer()
        }
      }
      .clipShape(Capsule())
      .overlay(Capsule().strokeBorder(RColor.Polymarket.white08, lineWidth: 2))
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30, pressing: { down in
        guard !processing else { return }
        withAnimation(.easeInOut(duration: down ? 0.5 : 0.15)) { progress = down ? 1 : 0 }
      }, perform: redeem)
      .accessibilityElement().accessibilityLabel(processing ? loadingLabel : label)
      .accessibilityAddTraits(.isButton).accessibilityAction { redeem() }
    }.frame(height: 48).allowsHitTesting(!processing)
  }

  private func redeem() {
    guard !processing, router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
    processing = true
    progress = 0
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    Task {
      do {
        try await PolymarketRedeemExecutor.submit(position)
        if isPresented { dismiss() }
      } catch {
        processing = false
        showingError = true
      }
    }
  }
}
