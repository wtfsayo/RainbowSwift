import SwiftUI

// MARK: - Wallet home (1:1 port of RecyclerAssetList2 profile header + coin rows)
// Specs from source:
//   ProfileAvatarRow: 80pt avatar, top inset 24, accent fill + glow shadow
//   ProfileNameRow: 16pt row, caret 22w, gap 4, label secondary60
//   ProfileBalanceRow: 34pt heavy (26pt when >14 chars), horizontal padding 36
//   ProfileActionButtonsRow: 60pt circles, accent bg, icon 23px bold, labels 14px/19px medium secondary80, inset 17
//   CoinRow: icon 40, padding 9/19/10, content gap 10

struct WalletView: View {
  var onSend: () -> Void
  var onReceive: () -> Void

  @Environment(AppModel.self) private var app

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        ProfileHeader(onSend: onSend, onReceive: onReceive)
        TokenListView()
      }
    }
    .background(RColor.surfacePrimary)
    .scrollIndicators(.hidden)
    .refreshable {
      await app.refreshNetworkState()
    }
  }
}

// MARK: - Profile header (avatar → name → balance → actions)

struct ProfileHeader: View {
  var onSend: () -> Void
  var onReceive: () -> Void

  @Environment(AppModel.self) private var app

  private let accent: Color = .blue50

  var body: some View {
    VStack(spacing: 0) {
      // Avatar: 80pt circle, accent background, glow
      AvatarView(size: 80)
        .padding(.top, 24)

      // Name row: label + caret
      HStack(spacing: 4) {
        Text(app.account?.label ?? "My Wallet")
          .rainbow(.body17Semibold)
          .foregroundColor(.white)
        Image(systemName: "chevron.down")
          .font(.system(size: 12, weight: .semibold))
          .foregroundColor(RColor.secondary60)
          .frame(width: 22)
      }
      .padding(.top, 8)

      // Balance: 34pt heavy, horizontal padding 36
      Text(Format.usd(app.portfolioValue))
        .rainbow(.heading34)
        .foregroundColor(.white)
        .padding(.horizontal, 36)
        .padding(.top, 10)
        .contentTransition(.numericText())
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: app.portfolioValue)

      // 24h change
      let totalChange = app.tokens.map(\.value).reduce(0, +)
        - app.tokens.map { $0.balance * $0.price / (1 + $0.priceChange24h / 100) }.reduce(0, +)
      Text("\(totalChange >= 0 ? "+" : "")\(Format.usd(totalChange)) · 24H")
        .rainbow(.caption13Semibold)
        .foregroundColor(totalChange >= 0 ? RColor.positive : RColor.negative)
        .padding(.top, 4)

      // Action row: 60pt accent circles, inset 17
      HStack(alignment: .top, spacing: 0) {
        ProfileActionButton(icon: "plus", label: "Buy") {}
        ProfileActionButton(icon: "arrow.2.squarepath", label: "Swap") {}
        ProfileActionButton(icon: "arrow.up", label: "Send", action: onSend)
        ProfileActionButton(icon: "arrow.down", label: "Receive", action: onReceive)
      }
      .padding(.horizontal, 17)
      .padding(.top, 20)
      .padding(.bottom, 24)
    }
    .frame(maxWidth: .infinity)
  }
}

// MARK: - Avatar (accent circle + emoji)

struct AvatarView: View {
  let size: CGFloat
  @Environment(AppModel.self) private var app

  var body: some View {
    ZStack {
      Circle()
        .fill(
          LinearGradient(colors: [accent, accent.opacity(0.7)],
                         startPoint: .topLeading, endPoint: .bottomTrailing)
        )
      Text("🌈")
        .font(.system(size: size * 0.42))
    }
    .frame(width: size, height: size)
    .shadow(color: .black.opacity(0.3), radius: 24, y: 8)
    .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
    .shadow(color: accent.opacity(0.3), radius: 24, y: 8)
  }

  private var accent: Color {
    app.account?.accentColor ?? .blue50
  }
}

// MARK: - Action button (60pt accent circle, 23px bold icon, 14px medium label)

struct ProfileActionButton: View {
  let icon: String
  let label: String
  let action: () -> Void

  @State private var pressed = false

  var body: some View {
    Button(action: action) {
      VStack(spacing: 10) {
        Image(systemName: icon)
          .font(.system(size: 23, weight: .bold))
          .foregroundColor(.white)
          .frame(width: 60, height: 60)
          .background(Circle().fill(accentGradient))
          .shadow(color: .black.opacity(0.3), radius: 24, y: 8)
          .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        Text(label)
          .rainbow(.caption14)
          .foregroundColor(RColor.secondary80)
      }
      .frame(maxWidth: .infinity)
      .scaleEffect(pressed ? 0.9 : 1)
      .animation(.spring(response: 0.3, dampingFraction: 0.6), value: pressed)
    }
    .buttonStyle(PressableStyle(pressed: $pressed))
  }

  @Environment(AppModel.self) private var app

  private var accentGradient: LinearGradient {
    let c = app.account?.accentColor ?? .blue50
    return LinearGradient(colors: [c, c.opacity(0.75)],
                          startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}

// MARK: - Token list (CoinRow: icon 40, padding 9/19/10, gap 10)

struct TokenListView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    VStack(spacing: 0) {
      Text("TOKENS")
        .rainbow(.tiny10)
        .foregroundColor(RColor.secondary60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 19)
        .padding(.vertical, 12)

      LazyVStack(spacing: 0) {
        // Live ETH row (Sepolia balance, mainnet price)
        if app.account != nil {
          let eth = app.ethAsset
          BalanceCoinRow(
            name: eth.name,
            symbol: eth.symbol,
            icon: eth.iconURL,
            nativeBalanceDisplay: Format.usd(eth.value),
            balanceDisplay: Format.token(eth.balance, symbol: eth.symbol),
            percentChange: app.ethChange24h
          )
        }
        ForEach(app.tokens) { token in
          BalanceCoinRow(
            name: token.name,
            symbol: token.symbol,
            icon: token.iconURL,
            nativeBalanceDisplay: Format.usd(token.value),
            balanceDisplay: Format.token(token.balance, symbol: token.symbol),
            percentChange: token.priceChange24h
          )
        }
      }

      // Collectibles
      Text("COLLECTIBLES")
        .rainbow(.tiny10)
        .foregroundColor(RColor.secondary60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 19)
        .padding(.top, 28)
        .padding(.bottom, 12)

      Text("Nothing here yet")
        .rainbow(.sub15)
        .foregroundColor(RColor.secondary60)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.bottom, 120)
    }
  }
}
