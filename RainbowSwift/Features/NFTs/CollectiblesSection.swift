// Port of src/components/asset-list/RecyclerAssetList2/WrappedCollectiblesHeader.tsx
// buildBriefUniqueTokenList (helpers/assets.ts:270-275): header 48, then 6 after; no leading spacer.
// Family: header 50 (leading 19, trailing 14, icon 30, gap 10, title 18 heavy,
// count 18 (fades out when open), caret 8x18 with left 5 / bottom 1); press scale 1.05; open rotates caret 90 degrees.
// Open family: two square NFT cards, inset 19, gap 15, radius 20, bottom 15;
// card press scale 0.96, inner border 0.5 at 4% opacity, then family space 5.
// TokenFamilyHeader.tsx:127-172 and TokenFamilyHeaderIcon.tsx:77-90: legacy primary labels and fallback initials.
// useMemoBriefSectionData.ts:106-113 hides each family's trailing 5pt spacer while it is closed.
// TokenFamilyHeaderIcon.tsx:59-73 uses src/assets/sf-eye.slash.png at 25×17.
import SwiftUI
import UIKit

struct CollectiblesSection: View {
  let address: String
  let store: NFTStore

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText(L.t("account.tab_collectibles"), .heading22, weight: .heavy)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .bottomLeading)
        .padding(.horizontal, 19)
      Color.clear.frame(height: 6)
      if store.collections.isEmpty {
        if store.isLoading {
          VStack(spacing: 5) {
            ForEach(0..<5, id: \.self) { _ in
              HStack(spacing: 12) {
                Circle().fill(RColor.labelTertiary.opacity(0.04)).frame(width: 30, height: 30)
                Capsule().fill(RColor.labelTertiary.opacity(0.08)).frame(width: 160, height: 14)
                Spacer()
              }
              .padding(.horizontal, 19)
              .frame(height: 50)
            }
          }
          .frame(height: 250, alignment: .top)
          .clipped()
        } else {
          VStack(spacing: 16) {
            RText("🌟", RainbowType(size: 26, lineHeight: 31, tracking: 0, weight: .bold))
            RText(L.t("nfts.empty"), .title20, weight: .semibold, token: .labelTertiary, align: .center)
            RText(L.t("nfts.will_appear_here"), .deprecated14, weight: .regular, token: .labelQuaternary, align: .center)
          }
          .padding(.horizontal, 44)
          .frame(maxWidth: .infinity)
          .frame(height: 250)
        }
      } else {
        NFTFamilies(store: store, address: address, onSelect: nil)
      }
    }
  }
}

struct NFTFamilies: View {
  let store: NFTStore
  let address: String
  let onSelect: ((UniqueToken) -> Void)?
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @State private var open: Set<String> = []
  @State private var openOrder: [String] = []
  @State private var selectedToken: UniqueToken?

  var body: some View {
    LazyVStack(spacing: 0) {
      if onSelect == nil, !store.showcaseTokens.isEmpty {
        let showcase = NFTCollection(id: "showcase", name: L.t("account.tab_showcase"), imageUrl: nil, totalCount: String(store.showcaseTokens.count))
        familyHeader(showcase, key: "showcase", count: store.showcaseTokens.count)
        if open.contains("showcase") {
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
            ForEach(Array(store.showcaseTokens.enumerated()), id: \.element) { index, id in
              if let token = store.tokens.values.lazy.flatMap({ $0 }).first(where: { $0.id == id }) {
                NFTCard(token: token, hidden: store.hiddenTokens.contains(token.id), isLeft: index.isMultiple(of: 2), onSelect: { selectedToken = $0 })
              }
            }
          }
          Color.clear.frame(height: 5)
        }
      }
      ForEach(store.collections) { collection in
        let key = collection.id.lowercased()
        let specialCount = onSelect == nil ? Set(store.hiddenTokens + store.showcaseTokens).filter { $0.hasPrefix(key + "_") }.count : 0
        let visibleCount = max(0, (Int(collection.totalCount) ?? 0) - specialCount)
        if visibleCount > 0 {
          familyHeader(collection, key: key, count: visibleCount)
            .task(id: store.nextPageKey) {
              guard store.nextPageKey != nil,
                    store.collections.count >= 6,
                    collection.id == store.collections[store.collections.count - 6].id else { return }
              await store.loadNextPage()
            }
            .task(id: open.contains(key)) {
              if open.contains(key) { await store.loadCollection(collection) }
            }
          if open.contains(key) {
            if let tokens = store.tokens[key] {
              LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                ForEach(Array(tokens.filter { onSelect != nil || (!store.hiddenTokens.contains($0.id) && !store.showcaseTokens.contains($0.id)) }.enumerated()), id: \.element.id) { index, token in
                  NFTCard(token: token, hidden: store.hiddenTokens.contains(token.id), isLeft: index.isMultiple(of: 2), onSelect: { token in
                    if let onSelect { onSelect(token) } else { selectedToken = token }
                  })
                }
              }
            } else if store.loadingCollections.contains(key) {
              ProgressView().frame(maxWidth: .infinity).frame(height: 50)
            }
            Color.clear.frame(height: 5)
          }
        }
      }
      if store.nextPageKey != nil {
        Color.clear.frame(height: 1)
          .task(id: store.nextPageKey) { await store.loadNextPage() }
      } else if store.isLoading {
        ProgressView().frame(maxWidth: .infinity).frame(height: 50)
      }
      if onSelect == nil, app.account?.isReadOnly == false, store.nextPageKey == nil, !store.hiddenTokens.isEmpty {
        let hidden = NFTCollection(id: "hidden", name: L.t("button.hidden"), imageUrl: nil, totalCount: String(store.hiddenTokens.count))
        familyHeader(hidden, key: "hidden", count: store.hiddenTokens.count)
        if open.contains("hidden") {
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
            ForEach(Array(store.hiddenTokens.enumerated()), id: \.element) { index, id in
              if let token = store.tokens.values.lazy.flatMap({ $0 }).first(where: { $0.id == id }) {
                NFTCard(token: token, hidden: true, isLeft: index.isMultiple(of: 2), onSelect: { selectedToken = $0 })
              }
            }
          }
          Color.clear.frame(height: 5)
        }
      }
    }
    // openCollectionsStore.ts:35-48 routes all mounted lists for an address to the same store.
    .onReceive(NotificationCenter.default.publisher(for: Self.collectionsDidChange)) { notification in
      guard let changedAddress = notification.object as? String,
            changedAddress.caseInsensitiveCompare(address) == .orderedSame else { return }
      openOrder = Preference<[String]>.openCollections(address).value
      open = Set(openOrder)
    }
    .task(id: address) {
      openOrder = Preference<[String]>.openCollections(address).value
      open = Set(openOrder)
      for collection in store.collections where open.contains(collection.id.lowercased()) {
        await store.loadCollection(collection)
      }
    }
    .task(id: [address] + store.collections.map(\.id) + store.hiddenTokens + store.showcaseTokens + open.sorted()) {
      let ids = (open.contains("hidden") ? store.hiddenTokens : []) + (open.contains("showcase") ? store.showcaseTokens : [])
      for family in store.collections where ids.contains(where: { $0.hasPrefix(family.id.lowercased() + "_") }) {
        if store.tokens[family.id.lowercased()] == nil {
          Task { await store.loadCollection(family) }
        }
      }
    }
    .onChange(of: store.showcaseTokens) { previous, current in
      if current.count > previous.count {
        if !open.contains("showcase") { openOrder.append("showcase") }
        open.insert("showcase")
        saveOpenCollections()
      }
    }
    .panModalSheet(item: $selectedToken, longFormHeight: .full, topOffset: 0, cornerRadius: 30,
                   backdropOpacity: 1, background: .clear, showsHandle: false,
                   interactWithScrollView: true, transitionDuration: 0.28, springDamping: 1) { token in
      UniqueTokenExpandedSheet(token: token, ownerAddress: address, store: store, presentingColorScheme: colorScheme)
    }
  }

  private static var collectionsDidChange: Notification.Name { Notification.Name("NFTFamilies.openCollectionsDidChange") }

  private func saveOpenCollections() {
    Preference<[String]>.openCollections(address).set(openOrder)
    NotificationCenter.default.post(name: Self.collectionsDidChange, object: address)
  }

  private func familyHeader(_ collection: NFTCollection, key: String, count: Int) -> some View {
    let isOpen = open.contains(key)
    return Button {
      if isOpen {
        open.remove(key)
        openOrder.removeAll { $0 == key }
      } else {
        if key.contains("0x"), openOrder.filter({ $0 != "showcase" && $0.contains("0x") }).count >= 20,
           let oldest = openOrder.first(where: { $0 != "showcase" && $0.contains("0x") }) {
          open.remove(oldest)
          openOrder.removeAll { $0 == oldest }
        }
        openOrder.append(key)
        open.insert(key)
        if key == "hidden" || key == "showcase" {
          let ids = key == "hidden" ? store.hiddenTokens : store.showcaseTokens
          Task {
            for family in store.collections where ids.contains(where: { $0.hasPrefix(family.id.lowercased() + "_") }) {
              await store.loadCollection(family)
            }
          }
        } else {
          Task { await store.loadCollection(collection) }
        }
      }
      saveOpenCollections()
    } label: {
      HStack(spacing: 0) {
        if key == "hidden" {
          Image("NFTHiddenEye").resizable().renderingMode(.template).foregroundStyle(RColor.secondary60)
            .frame(width: 25, height: 17).padding(.top, 3).frame(width: 30, height: 30)
        } else if key == "showcase" {
          Text("🏆").font(.system(size: 16)).frame(width: 30, height: 30)
        } else if let image = collection.imageUrl, !image.isEmpty {
          NFTArtworkImage(uri: image) { image in
            image.resizable().scaledToFill()
          } placeholder: { _ in
            Color.clear
          }
          .frame(width: 30, height: 30)
          .clipShape(Circle())
        } else {
          let initials = String(collection.name.split(separator: " ").compactMap(\.first).filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(5)).uppercased()
          Text(initials)
            .font(.system(size: initials.count > 4 ? 8 : initials.count == 4 ? 10 : initials.count <= 2 ? 13 : 11, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(RColor.Legacy.fallbackIcon, in: Circle())
        }
        RText(collection.name, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), token: .primary, numberOfLines: 1)
          .padding(.leading, 10)
          .padding(.trailing, 9)
          .frame(maxWidth: .infinity, alignment: .leading)
        RText(String(count), RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .regular), token: .primary)
          .opacity(isOpen ? 0 : 1)
        Image("CoinDividerArrow")
          .resizable()
          .foregroundStyle(RColor.Legacy.dark)
          .frame(width: 8, height: 18)
          .rotationEffect(.degrees(isOpen ? 90 : 0))
          .padding(.leading, 5)
          .padding(.bottom, 1)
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
  var hidden = false
  var isLeft: Bool
  @Environment(\.colorScheme) private var colorScheme
  let onSelect: ((UniqueToken) -> Void)?

  private var title: String {
    if let name = token.name, !name.isEmpty { return name }
    if let collection = token.collectionName, !collection.isEmpty { return "\(collection) #\(token.tokenId)" }
    return "\(token.contractAddress ?? "")_\(token.tokenId)"
  }
  private var background: Color {
    token.backgroundColor.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }
      .map(Color.init(hex:)) ?? RColor.Legacy.lightestGrey
  }
  private var fallbackTextColor: Color {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(background).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    func linear(_ value: CGFloat) -> CGFloat {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    let light = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) > 0.5
    return light
      ? (colorScheme == .dark ? RColor.Wallet.white25 : RColor.Legacy.blueGreyDark.opacity(0.5))
      : (colorScheme == .dark ? RColor.Legacy.blueGreyDark.opacity(0.25) : Color.white)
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
    // WrappedNFT.tsx:50-65 attaches the test ID to the half-width recycler cell,
    // including its card margin, not to the square artwork.
    .padding(.leading, isLeft ? 19 : 7.5)
    .padding(.trailing, isLeft ? 7.5 : 19)
    .padding(.bottom, 15)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("wrapped-nft-\(token.name ?? "undefined")")
  }

  private var artwork: some View {
    GeometryReader { geometry in
      ZStack {
        background
        NFTArtworkImage(uri: imageURI) { image in
          image.resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.width).clipped()
        } placeholder: { failed in
          if failed && !hidden { RText(title, .sub15, color: fallbackTextColor, align: .center).padding(12) }
        }
        if hidden {
          RainbowBlurView(style: colorScheme == .dark ? .dark : .light, intensity: 40)
          RText(title, .sub15, color: fallbackTextColor, align: .center).padding(12)
        }
      }
      .frame(width: geometry.size.width, height: geometry.size.width)
      .clipShape(RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(RColor.Wallet.white04, lineWidth: 0.5))
      .shadow(color: RColor.Legacy.shadow.opacity(0.08), radius: 6, x: 0, y: 2)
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
