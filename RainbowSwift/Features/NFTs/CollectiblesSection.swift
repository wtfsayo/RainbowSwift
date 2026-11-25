// Port of src/components/asset-list/RecyclerAssetList2/WrappedCollectiblesHeader.tsx
// Wallet slot: 24 before, header 48 (horizontal 19, bottom 2, 22 heavy), 6 after.
// Family: header 50 (leading 19, trailing 14, icon 30, gap 10, title 18 heavy,
// count 18, caret 8x18); press scale 1.05; open rotates caret 90 degrees.
// Open family: two square NFT cards, inset 19, gap 15, radius 20, bottom 15;
// card press scale 0.96, inner border 0.5 at 4% opacity, then family space 5.
import SwiftUI

struct CollectiblesSection: View {
  let address: String
  @State private var store = NFTStore()

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Color.clear.frame(height: 24)
      RText(L.t("account.tab_collectibles"), .heading22, weight: .heavy)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .bottomLeading)
        .padding(.horizontal, 19)
        .padding(.bottom, 2)
      Color.clear.frame(height: 6)
      NFTFamilies(store: store, address: address, onSelect: nil)
    }
    .task(id: address) { await store.load(address: address) }
  }
}

struct NFTFamilies: View {
  let store: NFTStore
  let address: String
  let onSelect: ((UniqueToken) -> Void)?
  @State private var open: Set<String> = []

  var body: some View {
    LazyVStack(spacing: 0) {
      ForEach(store.collections) { collection in
        let key = collection.id.lowercased()
        if (Int(collection.totalCount) ?? 0) > 0 {
          familyHeader(collection, key: key)
          if open.contains(key) {
            if let tokens = store.tokens[key] {
              LazyVGrid(columns: [GridItem(.flexible(), spacing: 15), GridItem(.flexible(), spacing: 15)], spacing: 15) {
                ForEach(tokens) { token in
                  NFTCard(token: token, onSelect: onSelect)
                }
              }
              .padding(.horizontal, 19)
              .padding(.bottom, 15)
            } else if store.loadingCollections.contains(key) {
              ProgressView().frame(maxWidth: .infinity).frame(height: 50)
            }
          }
          Color.clear.frame(height: 5)
        }
      }
      if store.nextPageKey != nil {
        ProgressView().frame(maxWidth: .infinity).frame(height: 50)
          .task { await store.loadNextPage() }
      } else if store.isLoading {
        ProgressView().frame(maxWidth: .infinity).frame(height: 50)
      }
      if let error = store.error {
        VStack(spacing: 8) {
          RText(error, .caption13, color: RColor.labelSecondary, align: .center)
          Button("Retry") { Task { await store.load(address: address) } }
        }
        .padding(19)
      }
    }
    .onChange(of: address) { _, _ in open = [] }
  }

  private func familyHeader(_ collection: NFTCollection, key: String) -> some View {
    let isOpen = open.contains(key)
    return Button {
      if isOpen {
        open.remove(key)
      } else {
        open.insert(key)
        Task { await store.loadCollection(collection) }
      }
    } label: {
      HStack(spacing: 0) {
        RainbowCoinIcon(icon: collection.imageUrl.flatMap(URL.init(string:)), symbol: collection.name, size: 30)
        RText(collection.name, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
          .padding(.leading, 10)
          .padding(.trailing, 9)
          .frame(maxWidth: .infinity, alignment: .leading)
        if !isOpen {
          RText(collection.totalCount, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .medium))
        }
        Image(systemName: "chevron.right")
          .font(.system(size: 14, weight: .bold))
          .frame(width: 8, height: 18)
          .rotationEffect(.degrees(isOpen ? 90 : 0))
          .padding(.leading, 5)
          .padding(.trailing, 10)
      }
      .padding(.leading, 19)
      .padding(.trailing, 14)
      .frame(height: 50)
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 1.05))
    .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
  }
}

private struct NFTCard: View {
  let token: UniqueToken
  let onSelect: ((UniqueToken) -> Void)?

  private var title: String {
    if let name = token.name, !name.isEmpty { return name }
    if let collection = token.collectionName, !collection.isEmpty { return "\(collection) #\(token.tokenId)" }
    return "\(token.contractAddress ?? "")_\(token.tokenId)"
  }

  private var imageURL: URL? {
    (token.images.lowResUrl ?? token.images.highResUrl ?? token.images.animatedUrl).flatMap(URL.init(string:))
  }

  var body: some View {
    Group {
      if let onSelect {
        Button { onSelect(token) } label: { artwork }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
          .accessibilityLabel(title)
      } else {
        artwork.accessibilityLabel(title)
      }
    }
  }

  private var artwork: some View {
    GeometryReader { geometry in
      ZStack {
        RColor.fill
        AsyncImage(url: imageURL) { phase in
          if let image = phase.image {
            image.resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.width).clipped()
          } else if phase.error != nil || imageURL == nil {
            RText(title, .sub15, align: .center).padding(12)
          }
        }
      }
      .frame(width: geometry.size.width, height: geometry.size.width)
      .clipShape(RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(0.04), lineWidth: 0.5))
    }
    .aspectRatio(1, contentMode: .fit)
  }
}
