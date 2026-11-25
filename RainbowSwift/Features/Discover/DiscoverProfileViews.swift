import SwiftUI

// MARK: - Discover (Rainbow's explore/market tab)

struct DiscoverView: View {
  @State private var query = ""

  private let trending = MockData.trending()

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        // Search bar
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 15, weight: .semibold))
          TextField("Search tokens, NFTs, apps", text: $query)
            .font(RT.body17.font)
            .foregroundColor(.white)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RColor.fillSecondary))
        .padding(.horizontal, 20)
        .padding(.top, 8)

        // Category cards
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
          DiscoverCard(icon: "chart.line.uptrend.xyaxis", title: "Markets", subtitle: "Prices & movers", color: .blue50)
          DiscoverCard(icon: "sparkles", title: "Airdrops", subtitle: "Claim rewards", color: .purple50)
          DiscoverCard(icon: "gamecontroller", title: "Games", subtitle: "Onchain play", color: .pink50)
          DiscoverCard(icon: "paintbrush", title: "NFTs", subtitle: "Collections", color: .orange50)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)

        // Trending section
        Text("TRENDING")
          .rainbow(.tiny10)
          .foregroundColor(RColor.textTertiary)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 20)
          .padding(.top, 28)
          .padding(.bottom, 12)

        LazyVStack(spacing: 0) {
          ForEach(trending) { token in
            HStack(spacing: 12) {
              RainbowCoinIcon(icon: token.iconURL, symbol: token.symbol, size: 40)
              VStack(alignment: .leading, spacing: 2) {
                Text(token.name).rainbow(.body17).foregroundColor(.white)
                Text(token.symbol).rainbow(.caption13).foregroundColor(RColor.textSecondary)
              }
              Spacer()
              VStack(alignment: .trailing, spacing: 2) {
                Text(Format.usd(token.price)).rainbow(.body17).foregroundColor(.white)
                Text(Format.percent(token.priceChange24h))
                  .rainbow(.mini11)
                  .foregroundColor(token.priceChange24h >= 0 ? RColor.positive : RColor.negative)
              }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
          }
        }
        .padding(.bottom, 120)
      }
    }
    .background(RColor.background)
    .scrollIndicators(.hidden)
  }
}

struct DiscoverCard: View {
  let icon: String
  let title: String
  let subtitle: String
  let color: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Image(systemName: icon)
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(color)
        .frame(width: 44, height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.opacity(0.18)))
      Text(title).rainbow(.body17Semibold).foregroundColor(.white)
      Text(subtitle).rainbow(.caption13).foregroundColor(RColor.textSecondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RColor.surfaceMuted))
  }
}

// MARK: - Profile (settings)

struct ProfileView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        // Account header
        VStack(spacing: 10) {
          ZStack {
            Circle().fill(
              LinearGradient(colors: [app.account?.accentColor ?? RColor.accent, RColor.accent.opacity(0.55)],
                             startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Text("🌈").font(.system(size: 26))
          }
          .frame(width: 64, height: 64)
          .overlay(Circle().strokeBorder(RColor.separator, lineWidth: 1))

          Text(app.account?.label ?? "My Wallet")
            .rainbow(.title20)
            .foregroundColor(.white)

          if let account = app.account {
            Text(Format.address(account.address))
              .rainbow(.mono17)
              .foregroundColor(RColor.textSecondary)
          }
        }
        .padding(.top, 16)
        .padding(.bottom, 24)

        LazyVStack(spacing: 0) {
          ProfileRow(icon: "wallet", title: "Wallets", value: "1")
          ProfileRow(icon: "icloud", title: "Backups", value: "None")
          ProfileRow(icon: "exclamationmark.triangle", title: "Backup your wallet", value: "", warning: true)
          ProfileRow(icon: "bell", title: "Notifications", value: "")
          ProfileRow(icon: "faceid", title: "Security & Privacy", value: "")
          ProfileRow(icon: "gearshape", title: "Preferences", value: "")
          ProfileRow(icon: "info.circle", title: "About Rainbow", value: "0.1.0")
        }

        // Danger zone
        Button {
          app.reset()
        } label: {
          HStack(spacing: 12) {
            Image(systemName: "trash")
              .font(.system(size: 17, weight: .medium))
            Text("Reset demo wallet").rainbow(.body17).foregroundColor(RColor.negative)
            Spacer()
          }
          .padding(16)
          .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(RColor.negativeSoft))
          .padding(.horizontal, 20)
        }
        .buttonStyle(.plain)
        .padding(.top, 24)
        .padding(.bottom, 120)
      }
    }
    .background(RColor.background)
    .scrollIndicators(.hidden)
  }
}

struct ProfileRow: View {
  let icon: String
  let title: String
  let value: String
  var warning = false

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.system(size: 17, weight: .medium))
        .foregroundColor(warning ? RColor.negative : RColor.accent)
        .frame(width: 36, height: 36)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(warning ? RColor.negativeSoft : RColor.accent.opacity(0.15)))
      Text(title).rainbow(.body17).foregroundColor(.white)
      Spacer()
      Text(value).rainbow(.sub15).foregroundColor(RColor.textSecondary)
      Image(systemName: "chevron.right")
        .font(.system(size: 13, weight: .semibold))
        .foregroundColor(RColor.textTertiary)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 10)
    .contentShape(Rectangle())
    .onTapGesture {}
  }
}
