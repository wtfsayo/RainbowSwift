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

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        if store.isLoading && store.tokens.isEmpty {
          ForEach(0..<6) { index in AssetListItemSkeleton(index: index) }
        } else if let error = store.error {
          RText(error, .sub15, color: RColor.labelSecondary)
            .padding(24)
        } else if store.tokens.isEmpty && !query.isEmpty {
          RText("Nothing found", .body17Semibold, color: RColor.labelSecondary)
            .frame(maxWidth: .infinity).padding(.top, 40)
        } else {
          section("Verified", tokens: Array(store.tokens.filter(\.isVerified).prefix(24)))
          section("Unverified", tokens: Array(store.tokens.filter { !$0.isVerified && $0.highLiquidity }.prefix(6)) + Array(store.tokens.filter { !$0.isVerified && !$0.highLiquidity }.prefix(6)))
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
        HStack(spacing: 10) {
          RainbowCoinIcon(icon: token.iconURL.flatMap(URL.init(string:)), symbol: token.symbol, size: 40)
          VStack(alignment: .leading, spacing: 8) {
            RText(token.name, .deprecated16, color: RColor.Legacy.sky, numberOfLines: 1)
            RText(token.symbol, .deprecated14, color: RColor.Legacy.blueGreyDark50, numberOfLines: 1)
          }
          Spacer(minLength: 0)
        }
        .frame(height: 59)
        .padding(.horizontal, 19)
        .accessibilityElement(children: .combine)
      }
    }
  }
}
