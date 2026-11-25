// Port of src/features/discover/components/DiscoverSectionsPager.tsx
//
// fallback ScrollView: horizontal padding 20, top 20, section gap 32
// └── 3 sections, gap 20: skeleton heading 96/148 x 30 radius 12
//     └── row gap 12: 2 skeleton tiles, 48% width x 166, radius 20
// Search results: verified and unverified token sections, icon 40 and text rows.
import SwiftUI

struct DiscoverSections: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        ForEach(0..<3) { section in
          VStack(alignment: .leading, spacing: 20) {
            Skeleton { RoundedRectangle(cornerRadius: 12) }
              .frame(width: section == 0 ? 96 : 148, height: 30)
            GeometryReader { geometry in
              HStack(spacing: 12) {
                ForEach(0..<2) { _ in
                  Skeleton { RoundedRectangle(cornerRadius: 20) }
                    .frame(width: geometry.size.width * 0.48, height: 166)
                }
              }
            }
            .frame(height: 166)
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 20)
    }
    .scrollIndicators(.hidden)
  }
}

struct DiscoverSearchResults: View {
  let store: DiscoverStore
  let query: String
  let onSelect: (DiscoverToken) -> Void

  private var favoriteTokens: [DiscoverToken] {
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return store.favorites.filter {
      (store.selectedChain == nil || $0.chainId == store.selectedChain) &&
      (text.isEmpty || $0.name.lowercased().contains(text) || $0.symbol.lowercased().contains(text) || $0.address.lowercased() == text)
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  private var results: [DiscoverToken] {
    store.tokens.filter { token in
      (store.selectedChain == nil || token.chainId == store.selectedChain) &&
      !favoriteTokens.contains(where: { $0.id == token.id })
    }
  }

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        if store.isLoading && store.tokens.isEmpty && favoriteTokens.isEmpty {
          ForEach(0..<6) { index in AssetListItemSkeleton(index: index) }
        } else {
          section(L.t("exchange.token_sections.favoriteTokenSection"), tokens: favoriteTokens)
          section(L.t("exchange.token_sections.verifiedTokenSection"), tokens: Array(results.filter(\.isVerified).prefix(24)))
          if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            section(L.t("exchange.token_sections.unverifiedTokenSection"), tokens: Array(results.filter { !$0.isVerified && $0.highLiquidity }.prefix(6)))
            section(L.t("exchange.token_sections.lowLiquidityTokenSection"), tokens: Array(results.filter { !$0.isVerified && !$0.highLiquidity }.prefix(6)))
          }
          if results.isEmpty && favoriteTokens.isEmpty && !store.isLoading && !query.isEmpty {
            RText(L.t("token_search.nothing_found"), .body17Semibold, color: RColor.labelSecondary)
              .frame(maxWidth: .infinity).padding(.top, 40)
          }
        }
      }
      .padding(.bottom, 24)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.interactively)
  }

  @ViewBuilder private func section(_ title: String, tokens: [DiscoverToken]) -> some View {
    if !tokens.isEmpty {
      RText(title, .caption13Semibold, color: RColor.labelSecondary)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
      ForEach(tokens) { token in
        Button { onSelect(token) } label: {
          HStack(spacing: 10) {
            RainbowCoinIcon(icon: token.iconURL.flatMap(URL.init(string:)), symbol: token.symbol, size: 40,
              chainBadge: token.chainId == 1 ? nil : store.networks[token.chainId]?.icons?.badgeURL.flatMap(URL.init(string:)))
            VStack(alignment: .leading, spacing: 8) {
              RText(token.name, .deprecated16, color: RColor.Legacy.sky, numberOfLines: 1)
              RText(token.symbol, .deprecated14, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
            }
            Spacer(minLength: 0)
            if store.favorites.contains(where: { $0.id == token.id }) {
              Image(systemName: "star.fill").foregroundStyle(Color.yellow50)
            }
          }
          .frame(height: 59)
          .padding(.horizontal, 19)
          .contentShape(Rectangle())
        }
        .buttonStyle(.pressAnimation())
        .contextMenu {
          Button(store.favorites.contains(where: { $0.id == token.id }) ? "Remove from Favorites" : "Add to Favorites") {
            store.toggleFavorite(token)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}
