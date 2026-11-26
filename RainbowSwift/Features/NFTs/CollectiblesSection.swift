// Port of src/components/asset-list/RecyclerAssetList2/WrappedCollectiblesHeader.tsx
// Wallet slot: 24 before, header 48 (horizontal 19, bottom 2, 22 heavy), 6 after.
// Family: header 50 (leading 19, trailing 14, icon 30, gap 10, title 18 heavy,
// count 18, caret 8x18); press scale 1.05; open rotates caret 90 degrees.
// Open family: two square NFT cards, inset 19, gap 15, radius 20, bottom 15;
// card press scale 0.96, inner border 0.5 at 4% opacity, then family space 5.
import SwiftUI
import UIKit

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
  @State private var selectedToken: UniqueToken?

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
                  NFTCard(token: token, onSelect: { token in
                    if let onSelect { onSelect(token) } else { selectedToken = token }
                  })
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
    .sheet(item: $selectedToken) { token in
      UniqueTokenExpandedSheet(token: token, ownerAddress: address)
    }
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

  private var imageURI: String? {
    token.images.lowResUrl ?? token.images.highResUrl ?? token.images.animatedUrl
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
        NFTArtworkImage(uri: imageURI) { image in
          image.resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.width).clipped()
        } placeholder: { failed in
          if failed { RText(title, .sub15, align: .center).padding(12) }
        }
      }
      .frame(width: geometry.size.width, height: geometry.size.width)
      .clipShape(RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.white.opacity(0.04), lineWidth: 0.5))
    }
    .aspectRatio(1, contentMode: .fit)
  }
}

// The source's SVG conversion endpoint receives the original URL and a pixel width.
struct NFTArtworkImage<Content: View, Placeholder: View>: View {
  let uri: String?
  @ViewBuilder let content: (Image) -> Content
  @ViewBuilder let placeholder: (Bool) -> Placeholder

  private var dataImage: UIImage? {
    guard let uri, uri.lowercased().hasPrefix("data:image/"),
          let comma = uri.firstIndex(of: ",") else { return nil }
    let metadata = uri[..<comma].lowercased()
    guard !metadata.hasPrefix("data:image/svg") else { return nil }
    let payload = String(uri[uri.index(after: comma)...])
    let bytes = Array(payload.utf8)
    var decoded = [UInt8]()
    decoded.reserveCapacity(bytes.count)
    var index = 0
    while index < bytes.count {
      if bytes[index] == 37, index + 2 < bytes.count,
         let value = UInt8(String(decoding: bytes[(index + 1)...(index + 2)], as: UTF8.self), radix: 16) {
        decoded.append(value)
        index += 3
      } else {
        decoded.append(bytes[index])
        index += 1
      }
    }
    let data = metadata.contains(";base64") ? Data(base64Encoded: Data(decoded), options: .ignoreUnknownCharacters) : Data(decoded)
    return data.flatMap(UIImage.init(data:))
  }

  private var remoteURL: URL? {
    guard let uri, !uri.isEmpty else { return nil }
    let lower = uri.lowercased()
    let isSVG = lower.hasPrefix("data:image/svg") ||
      URLComponents(string: uri)?.path.lowercased().hasSuffix(".svg") == true ||
      lower.range(of: #"https://metadata\.ens\.domains/\w+/0x[0-9a-f]*/(?:0x)?[0-9a-f]+/image"#, options: .regularExpression) != nil
    if isSVG {
      var components = URLComponents(string: "https://images.rainbow.me/svg2png")
      let width = min(2000, Int((UIScreen.main.bounds.width * UIScreen.main.scale / 2).rounded()))
      let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))
      guard let encoded = uri.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
      components?.percentEncodedQuery = "url=\(encoded)&w=\(width)"
      return components?.url
    }
    guard !lower.hasPrefix("data:") else { return nil }
    return URL(string: uri)
  }

  var body: some View {
    if let dataImage {
      content(Image(uiImage: dataImage))
    } else if let remoteURL {
      AsyncImage(url: remoteURL) { phase in
        if let image = phase.image {
          content(image)
        } else {
          placeholder(phase.error != nil)
        }
      }
    } else {
      placeholder(true)
    }
  }
}
