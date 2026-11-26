// Port of src/components/expanded-state/UniqueTokenExpandedState.tsx
// Sheet: handle, 24pt horizontal inset, zoomable artwork, 30pt section spacing.
// Header: share row, 42pt gap, 23/27 heavy title and collection row, 15pt gaps.
// Description, properties, ENS profile and collection information use 30pt separation.
import SwiftUI
import UIKit
import AVFoundation
import ImageIO

struct UniqueTokenExpandedSheet: View {
  let token: UniqueToken
  let ownerAddress: String
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @State private var networks: [BackendNetwork] = []
  @State private var ensRecords: [(String, String)] = []
  @State private var ensConfiguration: EnsResolver.Configuration?
  @State private var sendAfterDismiss = false
  @State private var dominantColor: Color?
  @State private var editingENS = false
  @State private var zoom: CGFloat = 1

  private var canEditENS: Bool {
    token.type == "ens" && app.account?.isReadOnly == false &&
      ensConfiguration?.owner?.caseInsensitiveCompare(app.account?.address ?? "") == .orderedSame
  }
  /// UniqueTokenExpandedState.tsx:307 `usePersistentDominantColorFromImage(...) ?? colors.paleBlue` (colors.ts:131, '#579DFF').
  private var actionColor: Color { dominantColor ?? Color(hex: 0x579DFF) }
  private var actionTextColor: Color {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(actionColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.65 ? .black : .white
  }

  private var title: String {
    if let name = token.name, !name.isEmpty { return name }
    if let collection = token.collectionName, !collection.isEmpty { return "\(collection) #\(token.tokenId)" }
    return token.uniqueId
  }
  private var network: BackendNetwork? {
    networks.first { String($0.id) == token.network || $0.name.caseInsensitiveCompare(token.network ?? "") == .orderedSame }
  }
  private var explorerURL: URL? {
    guard let base = network?.defaultExplorer?.url, let contract = token.contractAddress else { return nil }
    var parts = URLComponents(string: "\(base)/token/\(contract)")
    parts?.queryItems = [URLQueryItem(name: "a", value: token.tokenId)]
    return parts?.url
  }
  private var isMainnet: Bool { token.network?.lowercased() == "mainnet" || token.network == "1" || token.network?.lowercased() == "ethereum" }
  private var shareURL: URL? {
    guard isMainnet else { return token.marketplaceUrl.flatMap(URL.init(string:)) }
    var parts = URLComponents(string: "https://rainbow.me/profile/\(token.type == "ens" ? (token.name ?? ownerAddress) : ownerAddress)")
    var query: [URLQueryItem] = []
    if let collection = token.collectionUrl.flatMap(URL.init(string:)) {
      let segments = collection.pathComponents
      if let index = segments.firstIndex(where: { $0.lowercased() == "collection" }), index + 1 < segments.count {
        query.append(URLQueryItem(name: "family", value: segments[index + 1]))
      }
    }
    query.append(URLQueryItem(name: "nft", value: token.uniqueId.replacingOccurrences(of: "mainnet", with: "ethereum")))
    parts?.queryItems = query
    return parts?.url
  }
  private var traits: [(String, String)] {
    (token.traits ?? []).compactMap { trait in
      guard let name = trait.trait_type, !name.isEmpty, let value = trait.value else { return nil }
      let text: String
      switch value {
      case .string(let value): text = value
      case .number(let value): text = value.formatted()
      case .bool(let value): text = String(value)
      default: return nil
      }
      guard !text.isEmpty, !text.lowercased().hasPrefix("http://"), !text.lowercased().hasPrefix("https://") else { return nil }
      return (name, text)
    }.sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 30) {
        Capsule().fill(Color.white.opacity(0.24)).frame(width: 36, height: 5)
          .frame(maxWidth: .infinity).padding(.top, 10)
        NFTExpandedMedia(token: token)
          .aspectRatio(1, contentMode: .fit)
          .clipShape(RoundedRectangle(cornerRadius: 20))
          .scaleEffect(zoom)
          .gesture(MagnifyGesture().onChanged { zoom = max(1, $0.magnification) }.onEnded { _ in withAnimation { zoom = 1 } })
        VStack(alignment: .leading, spacing: 30) {
          HStack {
            Spacer()
            if let shareURL { ShareLink(item: shareURL) { Label(L.t("button.share"), systemImage: "square.and.arrow.up") } }
          }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top) {
              RText(title, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy))
              Spacer()
              Menu {
                Button(L.t("expanded_state.unique_expanded.copy_token_id")) { UIPasteboard.general.string = token.tokenId }
                if let explorerURL {
                  Button(L.t("expanded_state.unique_expanded.view_on_block_explorer", ["blockExplorerName": network?.defaultExplorer?.label ?? ""])) { openURL(explorerURL) }
                }
                if isMainnet, let contract = token.contractAddress,
                   let url = URL(string: "https://opensea.io/assets/\(contract)/\(token.tokenId)") {
                  Button(L.t("expanded_state.unique_expanded.view_on_platform", ["platform": "OpenSea"])) { openURL(url) }
                }
              } label: { Image(systemName: "ellipsis").font(.system(size: 23, weight: .heavy)).frame(width: 44, height: 44) }
              .accessibilityIdentifier("unique-token-expanded-state-context-menu-button")
            }
            if let collection = token.collectionName {
              HStack(spacing: 6) {
                if let uri = token.collectionImageUrl {
                  NFTArtworkImage(uri: uri) { $0.resizable().scaledToFill() } placeholder: { _ in Color.clear }
                    .frame(width: 30, height: 30).clipShape(Circle())
                }
                RText(collection, .deprecated16, weight: .bold, token: .labelSecondary)
              }
            }
          }
          HStack(spacing: 15) {
            if canEditENS {
              Button { editingENS = true } label: {
                RText(L.t("expanded_state.unique_expanded.edit"), .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).padding(.vertical, 18).background(actionColor, in: RoundedRectangle(cornerRadius: 20))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            } else if let name = token.marketplaceName, let raw = token.marketplaceUrl, let url = URL(string: raw) {
              Button { openURL(url) } label: {
                RText(token.isSendable == true ? name : L.t("expanded_state.unique_expanded.view_on_marketplace_name", ["marketplaceName": name]), .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).padding(.vertical, 18).background(actionColor, in: RoundedRectangle(cornerRadius: 20))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            if token.isSendable == true, app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame, app.account?.isReadOnly == false {
              Button {
                sendAfterDismiss = true
                dismiss()
              } label: {
                RText(L.t("button.send"), .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).padding(.vertical, 18).background(actionColor, in: RoundedRectangle(cornerRadius: 20))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
          if let expiry = ensConfiguration?.expiry {
            HStack {
              RText(L.t("expanded_state.unique_expanded.expires_on"), .sub15, token: .labelSecondary)
              Spacer()
              RText(expiry.formatted(date: .abbreviated, time: .omitted), .sub15Semibold)
            }
          }
          if token.type != "ens", let description = token.description, !description.isEmpty {
            section(L.t("expanded_state.unique_expanded.description"), emoji: "📖") { Text(description).font(.custom(RainbowWeight.medium.rawValue, size: 18)).foregroundStyle(RColor.labelSecondary) }
          }
          if token.type != "ens", !traits.isEmpty {
            section(L.t("expanded_state.unique_expanded.properties"), emoji: "🎨") {
              LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(traits.enumerated()), id: \.offset) { _, trait in
                  VStack(alignment: .leading, spacing: 6) {
                    RText(trait.0, .caption13, token: .labelSecondary)
                    RText(trait.1, .sub15Semibold)
                  }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(RColor.fillSecondary, in: RoundedRectangle(cornerRadius: 12))
                }
              }
            }
          }
          if case .number(let floorPrice) = token.floorPrice {
            HStack {
              RText(L.t("nfts.sort.floor_price"), .sub15, token: .labelSecondary)
              Spacer()
              RText("\(floorPrice.formatted()) ETH", .sub15Semibold)
            }
          }
          if token.type == "ens", !ensRecords.isEmpty {
            section(L.t("expanded_state.unique_expanded.profile_info"), emoji: "🤿") {
              VStack(alignment: .leading, spacing: 15) {
                ForEach(Array(ensRecords.enumerated()), id: \.offset) { _, record in
                  VStack(alignment: .leading, spacing: 4) { RText(record.0, .caption13, token: .labelSecondary); RText(record.1, .sub15) }
                }
              }
            }
          }
          if token.type == "ens", let config = ensConfiguration {
            section(L.t("expanded_state.unique_expanded.configuration"), emoji: "⚙️") {
              VStack(alignment: .leading, spacing: 15) {
                if canEditENS, app.account?.ens?.caseInsensitiveCompare(token.name ?? "") != .orderedSame {
                  Button(L.t("expanded_state.unique_expanded.set_primary_name")) { editingENS = true }
                    .buttonStyle(.pressAnimation(scaleTo: 0.96))
                }
                if let registrant = config.registrant {
                  HStack {
                    RText(L.t("expanded_state.unique_expanded.owner"), .sub15, token: .labelSecondary)
                    Spacer()
                    RText(AccountProfile.abbreviateAddress(registrant, truncationLength: 4, firstSectionLength: 6), .sub15Semibold)
                  }
                }
                if let owner = config.owner {
                  HStack {
                    RText(L.t("expanded_state.unique_expanded.manager"), .sub15, token: .labelSecondary)
                    Spacer()
                    RText(AccountProfile.abbreviateAddress(owner, truncationLength: 4, firstSectionLength: 6), .sub15Semibold)
                  }
                }
              }
            }
          }
          if let description = token.collectionDescription, !description.isEmpty {
            section(L.t("expanded_state.unique_expanded.about", ["assetFamilyName": token.collectionName ?? ""]), emoji: "") {
              VStack(alignment: .leading, spacing: 26) {
                Text(description).font(.custom(RainbowWeight.medium.rawValue, size: 18)).foregroundStyle(RColor.labelSecondary)
                if let raw = token.collectionUrl, let url = URL(string: raw) { Link(url.host ?? raw, destination: url) }
              }
            }
          }
        }
        .padding(.bottom, 42)
      }
      .padding(.horizontal, 24)
    }
    .rainbowColorMode(.darkTinted)
    .rainbowAccentColor(actionColor)
    .background {
      GeometryReader { geometry in
        NFTArtworkImage(uri: token.images.highResUrl ?? token.images.lowResUrl) {
          $0.resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height).clipped()
        } placeholder: { _ in RColor.surfacePrimary }
        .blur(radius: 35)
        .overlay(Color.black.opacity(0.6))
      }.ignoresSafeArea()
    }
    .preferredColorScheme(.dark)
    .sheet(isPresented: $editingENS) {
      if let name = token.name { RegisterENSFlow(editing: name) }
    }
    .accessibilityIdentifier("unique-token-expanded-state")
    .onDisappear {
      if sendAfterDismiss { router.presentSend(SendPrefill(nft: token)) }
    }
    .task {
      networks = (try? await BackendNetworksClient().fetchNetworks()) ?? []
      if let raw = token.images.lowResUrl, let url = URL(string: raw) {
        dominantColor = await AssetColor.persistentDominantColor(imageURL: url)
      }
      if token.type == "ens", let name = token.name {
        let resolver = EnsResolver()
        ensConfiguration = try? await resolver.configuration(forName: name)
        for key in ["name", "description", "url", "com.twitter", "email", "com.github"] {
          if let value = try? await resolver.text(forName: name, key: key), !value.isEmpty { ensRecords.append((key, value)) }
        }
      }
    }
  }

  private func section<Content: View>(_ title: String, emoji: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      RText("\(emoji) \(title)", RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy))
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct NFTExpandedMedia: View {
  let token: UniqueToken
  @State private var gif: UIImage?
  private var animatedURL: URL? { token.images.animatedUrl.flatMap(URL.init(string:)) }
  private var imageURI: String? { token.images.highResUrl ?? token.images.lowResUrl }
  private var isGIF: Bool {
    (token.images.animatedMimeType ?? token.images.mimeType ?? "").lowercased().contains("gif") || (token.images.animatedUrl ?? imageURI ?? "").lowercased().contains(".gif")
  }
  var body: some View {
    ZStack {
      RColor.fill
      if let url = animatedURL, token.images.animatedMimeType?.lowercased().contains("video") == true {
        NFTLoopingVideo(url: url)
      } else if let gif {
        NFTAnimatedImage(image: gif)
      } else {
        NFTArtworkImage(uri: imageURI) { $0.resizable().scaledToFit() } placeholder: { _ in Color.clear }
      }
    }
    .task(id: token.uniqueId) {
      guard isGIF, let raw = token.images.animatedUrl ?? imageURI, let url = URL(string: raw) else { return }
      let data: Data?
      if url.scheme == "data" { data = try? Data(contentsOf: url) }
      else { data = try? await URLSession.shared.data(from: url).0 }
      guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return }
      var frames: [UIImage] = []
      var duration = 0.0
      for index in 0..<CGImageSourceGetCount(source) {
        guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
        frames.append(UIImage(cgImage: image))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gifProperties = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        duration += (gifProperties?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gifProperties?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
      }
      if !frames.isEmpty { gif = UIImage.animatedImage(with: frames, duration: max(duration, 0.1)) }
    }
  }
}

private struct NFTAnimatedImage: UIViewRepresentable {
  let image: UIImage
  func makeUIView(context: Context) -> UIImageView { let view = UIImageView(); view.contentMode = .scaleAspectFit; return view }
  func updateUIView(_ view: UIImageView, context: Context) { view.image = image; view.startAnimating() }
}

private struct NFTLoopingVideo: UIViewRepresentable {
  let url: URL
  final class Coordinator {
    let player = AVQueuePlayer()
    var looper: AVPlayerLooper?
  }
  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> VideoView {
    let view = VideoView()
    context.coordinator.player.isMuted = true
    context.coordinator.looper = AVPlayerLooper(player: context.coordinator.player, templateItem: AVPlayerItem(url: url))
    view.playerLayer.player = context.coordinator.player
    context.coordinator.player.play()
    return view
  }
  func updateUIView(_ view: VideoView, context: Context) {}
  static func dismantleUIView(_ view: VideoView, coordinator: Coordinator) { coordinator.player.pause(); coordinator.looper = nil }
  final class VideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
  }
}
