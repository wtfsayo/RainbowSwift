// Port of src/features/perps/screens/perps-trade-details-sheet/PnlShareGraphic.tsx
// Also ports perps-trade-details-sheet/TradeDetailsGraphic.tsx.
import SwiftUI
import UIKit

struct PerpsPnlShareCard: View {
  let trade: PerpsTrade
  let market: PerpsMarket?
  let character: Int
  let width: CGFloat
  var capture = false
  var capturedIcon: UIImage? = nil
  private var isLong: Bool {
    trade.fill.dir.contains("Long")
  }
  private var leverage: Decimal {
    PerpsRules.leverage(cloid: trade.fill.cloid ?? trade.order.cloid ?? "") ?? Decimal(market?.asset.maxLeverage ?? 1)
  }
  private var entry: Decimal { PerpsRules.entryPrice(trade.fill) ?? perpsDecimal(trade.fill.px) }
  private var percent: Decimal {
    guard entry > 0 else { return 0 }
    let change = (perpsDecimal(trade.fill.px) - entry) / entry * 100 * leverage
    return AmountFormatting.round(isLong ? change : -change, places: 2)
  }

  var body: some View {
    let positive = percent >= 0
    let pnlColor = positive ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative
    let scale = width / 366
    let height = width * 9 / 16
    let radius: CGFloat = capture ? 0 : 20 * scale
    let symbol = trade.fill.coin.components(separatedBy: ":").last ?? trade.fill.coin
    ZStack(alignment: .topLeading) {
      RColor.Perps.shareBackground
      // src/features/perps/screens/perps-trade-details-sheet/PnlShareGraphic.tsx:226-227.
      LinearGradient(stops: [.init(color: .clear, location: 0.17), .init(color: pnlColor.reinterpretedAsSRGB().opacity(0.2), location: 1)], startPoint: .top, endPoint: .bottom)
      Image(positive ? "PerpsPnl-green-arrows-background" : "PerpsPnl-red-arrows-background")
        .resizable().scaledToFill().frame(width: width, height: height).clipped()
      HStack(spacing: 0) {
        Spacer(minLength: 0)
        Image("PerpsPnl-\(positive ? "profit" : "loss")-character-\(character + 1)")
          .resizable().scaledToFit().frame(height: height)
      }
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 8 * scale) {
          Image("RainbowOG").resizable().scaledToFit().frame(width: 16 * scale, height: 16 * scale)
          Image("RainbowText").resizable().renderingMode(.template).foregroundStyle(.white)
            .frame(width: 63 * scale, height: 12 * scale)
        }
        Spacer(minLength: 0)
        VStack(alignment: .leading, spacing: 4 * scale) {
          HStack(spacing: 12 * scale) {
            HStack(spacing: 6 * scale) {
              assetIcon(symbol: symbol, scale: scale)
              Text(symbol).font(.custom(RainbowWeight.black.rawValue, size: 15 * scale)).foregroundStyle(.white)
            }
            Text("\(AmountFormatting.plainString(leverage))x \(L.t(isLong ? "perps.position_side.long" : "perps.position_side.short").uppercased())")
              .font(.custom(RainbowWeight.black.rawValue, size: 15 * scale))
              .foregroundStyle(.white)
              .padding(.horizontal, 8 * scale)
              .frame(height: 24 * scale)
              .background(isLong ? RColor.Perps.tradePositive : RColor.Perps.tradeNegative, in: Capsule())
              .overlay(Capsule().strokeBorder(RColor.Perps.sharePillBorder, lineWidth: 2.33 * scale))
          }
          Text("\(positive ? "+" : "")\(AmountFormatting.plainString(percent))%")
            .font(.custom(RainbowWeight.black.rawValue, size: 34 * scale))
            .tracking(0.38 * scale)
            .foregroundStyle(pnlColor)
            .shadow(color: (positive ? RColor.Perps.tradePositiveGlow : RColor.Perps.tradeNegativeGlow).opacity(0.42), radius: 1 * scale)
        }
        Spacer(minLength: 0)
        HStack(spacing: 12 * scale) {
          priceColumn(L.t("perps.positions.open"), entry, scale: scale)
          priceColumn(L.t("perps.positions.close"), perpsDecimal(trade.fill.px), scale: scale)
        }
      }
      .padding(14 * scale)
    }
    .frame(width: width, height: height)
    .clipShape(RoundedRectangle(cornerRadius: radius))
    .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(RColor.Perps.shareBorder, lineWidth: 1.33 * scale))
  }

  private func assetIcon(symbol: String, scale: CGFloat) -> some View {
    let url = market?.metadata?.iconUrl.flatMap(URL.init(string:))
    return Group {
      if let capturedIcon {
        renderedIcon(Image(uiImage: capturedIcon), scale: scale)
      } else if capture {
        fallbackIcon(symbol: symbol, scale: scale)
      } else {
        AsyncImage(url: url) { phase in
          if let image = phase.image {
            renderedIcon(image, scale: scale)
          } else {
            fallbackIcon(symbol: symbol, scale: scale)
          }
        }
      }
    }
    .frame(width: 24 * scale, height: 24 * scale)
    .clipShape(Circle())
  }

  private func renderedIcon(_ image: Image, scale: CGFloat) -> some View {
    image.resizable().scaledToFill()
      .frame(width: 24 * scale, height: 24 * scale)
      .clipShape(Circle())
      .overlay {
        Circle()
          .fill(.black.shadow(.inner(color: RColor.Perps.shareInnerHighlight, radius: 2.5 * scale, x: 0, y: scale)))
          .blendMode(.screen)
      }
  }

  private func fallbackIcon(symbol: String, scale: CGFloat) -> some View {
    Circle().fill(RColor.Perps.shareDot)
      .overlay(Text(String(symbol.prefix(1))).font(.custom(RainbowWeight.bold.rawValue, size: 15 * scale)).foregroundStyle(.white))
  }
  
  private func priceColumn(_ label: String, _ value: Decimal, scale: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 4 * scale) {
      Text(label).font(.custom(RainbowWeight.bold.rawValue, size: 13 * scale)).foregroundStyle(RColor.Perps.paleLabel)
      Text(perpsAssetPrice(AmountFormatting.plainString(value))).font(.custom(RainbowWeight.black.rawValue, size: 15 * scale)).foregroundStyle(.white)
    }
  }
}

struct PerpsShareActivity: UIViewControllerRepresentable {
  let image: UIImage
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [image], applicationActivities: nil)
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
