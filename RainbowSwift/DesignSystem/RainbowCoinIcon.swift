import SwiftUI

// Port of <RainbowCoinIcon> (src/components/coin-icon/RainbowCoinIcon.tsx).
struct RainbowCoinIcon: View {
  let icon: URL?
  let symbol: String
  var color: Color?
  var size: CGFloat = 40
  /// Badge image for non-mainnet assets (`showBadge = chainId !== mainnet`); nil hides it.
  var chainBadge: URL?

  var body: some View {
    let chainSize = size / 2
    FastFallbackCoinIconImage(icon: icon, size: size) {
      FallbackIcon(color: color ?? RColor.Legacy.purpleUniswap, size: size, symbol: symbol)
    }
    .overlay(alignment: .bottomLeading) {
      if let chainBadge {
        ChainImage(url: chainBadge, size: chainSize)
          .offset(x: -chainSize / 2, y: 0)
      }
    }
    .frame(width: size, height: size)
  }
}

// MARK: - FastFallbackCoinIconImage
// (src/components/asset-list/RecyclerAssetList2/FastComponents/FastFallbackCoinIconImage.tsx)

private struct FastFallbackCoinIconImage<Fallback: View>: View {
  let icon: URL?
  let size: CGFloat
  @ViewBuilder let fallback: () -> Fallback

  var body: some View {
    Group {
      if let icon {
        AsyncImage(url: icon) { phase in
          switch phase {
          case .success(let image):
            image.resizable().scaledToFill()
          case .failure:
            fallback()
          default:
            Color.clear
          }
        }
      } else {
        fallback()
      }
    }
    .frame(width: size, height: size)
    .clipShape(Circle())
  }
}

// MARK: - FallbackIcon (src/utils/CoinIcons/FallbackIcon.js + RainbowCoinIcon fallbackTextStyles)

private struct FallbackIcon: View {
  let color: Color
  let size: CGFloat
  let symbol: String

  var body: some View {
    ZStack {
      Circle().fill(color)
      Text(formattedSymbol)
        .font(.custom(RainbowWeight.bold.rawValue, size: fontSize))
        .tracking(0.4) // fonts.letterSpacing.roundedTight
        .foregroundColor(.white)
        .padding(.bottom, 0.5)
    }
    .frame(width: size, height: size)
  }

  private var formattedSymbol: String {
    let alnum = symbol.unicodeScalars.filter {
      (65...90).contains($0.value) || (97...122).contains($0.value) || (48...57).contains($0.value)
    }
    return String(String.UnicodeScalarView(alnum.prefix(size < 30 ? 1 : 5))).uppercased()
  }

  /// buildFallbackFontSize × 1.6 when height > 80.
  private var fontSize: CGFloat {
    let s = formattedSymbol
    let base: CGFloat
    if s.isEmpty { base = 0 }
    else if size < 30 || s.count > 4 { base = 8 }
    else if s.count == 4 { base = 10 }
    else if s.count <= 2 { base = 13 }
    else { base = 11 }
    return base * (size > 80 ? 1.6 : 1)
  }
}

// MARK: - ChainImage (src/features/network/components/ChainImage.tsx, getChainBadgeStyles)

private struct ChainImage: View {
  @Environment(\.colorScheme) private var colorScheme
  let url: URL
  let size: CGFloat

  var body: some View {
    if colorScheme == .dark {
      image.clipShape(Circle())
    } else {
      image
    }
  }

  @ViewBuilder private var image: some View {
    let iconSize = size * 1.6
    let diff = iconSize - size
    AsyncImage(url: url) { image in
      image.resizable().scaledToFit()
    } placeholder: {
      Color.clear
    }
    .frame(width: iconSize, height: iconSize)
    .offset(x: -(diff / 2), y: -(diff / 3))
    .frame(width: size, height: size, alignment: .topLeading)
  }
}
