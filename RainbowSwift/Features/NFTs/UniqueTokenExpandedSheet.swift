// Port of src/components/expanded-state/UniqueTokenExpandedState.tsx
// Sheet: handle, 24pt horizontal inset, zoomable artwork, 30pt section spacing.
// Header: share row, 42pt gap, 23/27 heavy title and collection row, 15pt gaps.
// Description, properties, ENS profile and collection information use 30pt separation.
// UniqueTokenExpandedStateHeader.tsx:209-243,251-301,320-355,373-415; Tag.js:86-96,155-187; saveToCameraRoll.ts:66-81.
// graphql/queries/arc.graphql:198-230; handlers/imgix.ts:13-19,38-42; utils/getFullResUrl.ts:6-10.
import SwiftUI
import UIKit
import AVFoundation
import ImageIO
import Photos
import CryptoKit

struct UniqueTokenExpandedSheet: View {
  let token: UniqueToken
  let ownerAddress: String
  let store: NFTStore
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var networks: [BackendNetwork] = []
  @State private var ensRecords: [(String, String)] = []
  @State private var ensCoins: [(String, String)] = []
  @State private var hasENSProfileRecords = false
  @State private var ensRecordsLoading = false
  @State private var ensConfigurationLoading = false
  @State private var primaryName: String?
  @State private var confirmingPrimary = false
  @State private var ownerName: String?
  @State private var registrantName: String?
  @State private var editingRecord: String?
  @State private var headerImage: URL?
  @State private var showingHeader = false
  @State private var ensConfiguration: EnsResolver.Configuration?
  @State private var sendAfterDismiss = false
  @State private var dominantColor: Color?
  @State private var editingENS = false
  @State private var zoom: CGFloat = 1
  @State private var photoError: String?
  @State private var explanation: ExplainType?

  private var canEditENS: Bool {
    token.type == "ens" && app.account?.isReadOnly == false && ExperimentalFlags.isOn(.profiles) &&
      app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame &&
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
  private func traitURL(_ trait: (String, String)) -> URL? {
    guard token.type != "poap", let slug = token.marketplaceUrl else { return nil }
    return URL(string: "https://opensea.io/collection/\(slug)?search[stringTraits][0][name]=\(trait.0)&search[stringTraits][0][values][0]=\(trait.1)")
  }

  private func saveImage() {
    guard let raw = token.images.highResUrl else { return }
    let fullResolution = raw.hasPrefix("https://lh3.googleusercontent.com/") ? raw.replacingOccurrences(of: "=s[0-9]+$", with: "=s0", options: .regularExpression) : raw
    let environment = ProcessInfo.processInfo.environment
    guard let domain = environment["IMGIX_DOMAIN"], !domain.isEmpty,
          let token = environment["IMGIX_TOKEN"], !token.isEmpty else {
      photoError = ""
      return
    }
    let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    guard let encoded = fullResolution.addingPercentEncoding(withAllowedCharacters: allowed) else {
      photoError = ""
      return
    }
    let path = "/\(encoded)?fm=png"
    let signature = Insecure.MD5.hash(data: Data((token + path).utf8)).map { String(format: "%02x", $0) }.joined()
    let host = remoteConfig.bool("image_cdn_enabled") ? "img.p.rainbow.me" : domain
    guard let url = URL(string: "https://\(host)\(path)&s=\(signature)") else {
      photoError = ""
      return
    }
    Task {
      do {
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let image = UIImage(data: data) else { throw URLError(.cannotDecodeContentData) }
        try await PHPhotoLibrary.shared().performChanges {
          PHAssetChangeRequest.creationRequestForAsset(from: image)
        }
      } catch {
        photoError = error.localizedDescription
      }
    }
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
          VStack(alignment: .leading, spacing: 42) {
          HStack {
            if app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame, app.account?.isReadOnly == false {
              let showcased = store.showcaseTokens.contains { $0.caseInsensitiveCompare(token.id) == .orderedSame }
              Button {
                Task { await store.toggleShowcase(token) }
              } label: {
                Label(L.t(showcased ? "expanded_state.unique_expanded.in_showcase" : "expanded_state.unique_expanded.showcase"),
                      systemImage: showcased ? "star.fill" : "star")
              }
            }
            Spacer()
            if let shareURL { ShareLink(item: shareURL) { Label(L.t("button.share"), systemImage: "square.and.arrow.up") } }
          }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top) {
              RText(title, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy))
              Spacer()
              Menu {
                if app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame, app.account?.isReadOnly == false {
                  let hidden = store.hiddenTokens.contains(token.id)
                  Button(L.t(hidden ? "expanded_state.unique_expanded.unhide" : "expanded_state.unique_expanded.hide"), systemImage: hidden ? "eye" : "eye.slash") {
                    Task { await store.toggleHidden(token) }
                    dismiss()
                  }
                }
                if token.type != "ens", token.images.mimeType?.contains("image/svg") != true {
                  Button(L.t("expanded_state.unique_expanded.save_to_photos"), systemImage: "photo.on.rectangle.angled") { saveImage() }
                }
                Button(L.t("expanded_state.unique_expanded.copy_token_id"), systemImage: "square.on.square") { UIPasteboard.general.string = token.tokenId }
                if isMainnet, let shareURL {
                  Button(L.t("expanded_state.unique_expanded.view_on_web"), systemImage: "safari.fill") { openURL(shareURL) }
                }
                if let explorerURL {
                  Button(L.t("expanded_state.unique_expanded.view_on_block_explorer", ["blockExplorerName": network?.defaultExplorer?.label ?? ""]), systemImage: "link") { openURL(explorerURL) }
                }
                if isMainnet, let contract = token.contractAddress {
                  Menu(L.t("expanded_state.unique_expanded.view_on_marketplace")) {
                    if let url = URL(string: "https://opensea.io/assets/\(contract)/\(token.tokenId)") {
                      Button("OpenSea") { openURL(url) }
                    }
                    if let url = URL(string: "https://looksrare.org/collections/\(contract)/\(token.tokenId)") {
                      Button("LooksRare") { openURL(url) }
                    }
                  }
                }
              } label: {
                RText("􀍡", RainbowType(size: 23, lineHeight: 27, tracking: 0, weight: .heavy), color: actionColor, align: .center).frame(width: 44, height: 44)
              }
              .accessibilityIdentifier("unique-token-expanded-state-context-menu-button")
            }
            if let collection = token.collectionName {
              Menu {
                if token.type != "poap", let raw = token.marketplaceUrl, let url = URL(string: raw) {
                  Button(L.t("expanded_state.unique_expanded.view_collection"), systemImage: "rectangle.grid.2x2.fill") { openURL(url) }
                }
                if let raw = token.websiteUrl ?? token.collectionUrl, let url = URL(string: raw) {
                  Button(L.t("expanded_state.unique_expanded.collection_website"), systemImage: "safari.fill") { openURL(url) }
                }
                if let raw = token.twitterUrl, let url = URL(string: raw) {
                  Button(L.t("expanded_state.unique_expanded.twitter"), systemImage: "at.circle.fill") { openURL(url) }
                }
                if let raw = token.discordUrl, let url = URL(string: raw) {
                  Button(L.t("expanded_state.unique_expanded.discord"), systemImage: "ellipsis.bubble.fill") { openURL(url) }
                }
              } label: {
                HStack(spacing: 6) {
                  if let uri = token.collectionImageUrl {
                    NFTArtworkImage(uri: uri) { $0.resizable().scaledToFill() } placeholder: { _ in Color.clear }
                      .frame(width: 30, height: 30).clipShape(Circle())
                  }
                  RText(collection, .deprecated16, weight: .bold, token: .labelSecondary)
                  RText("􀆊", .deprecated16, weight: .bold, token: .labelSecondary)
                }
              }
            }
          }
          }
          HStack(spacing: 15) {
            if canEditENS {
              Button { editingRecord = nil; editingENS = true } label: {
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
          if !isMainnet {
            Button {
              explanation = .network(name: network?.label ?? token.network ?? "", icon: network?.icons?.badgeURL.flatMap(URL.init(string:)))
            } label: {
              HStack(spacing: 8) {
                if let badge = network?.icons?.badgeURL.flatMap(URL.init(string:)) {
                  AsyncImage(url: badge) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .frame(width: 32, height: 32)
                    .offset(x: 0, y: 2)
                    .frame(width: 20, height: 20)
                    .clipShape(Circle())
                }
                RText(L.t("expanded_state.asset.l2_disclaimer", ["symbol": "NFT", "network": network?.label ?? token.network ?? ""]), .deprecated14, weight: .bold, token: .secondary60)
                  .frame(maxWidth: .infinity, alignment: .leading)
                RText("􀅵", .deprecated14, weight: .heavy, color: RColor.Legacy.blueGreyDark.opacity(0.3))
              }.padding(10).background(RadialGradient(colors: RColor.Gradients.lightGreyWhite, center: .bottomLeading, startRadius: 0, endRadius: 600), in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(.pressAnimation(scaleTo: 0.95))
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
                  if let url = traitURL(trait) {
                    Menu {
                      Button(L.t("expanded_state.unique_expanded.view_all_with_property"), systemImage: "magnifyingglass.circle.fill") { openURL(url) }
                    } label: {
                      VStack(alignment: .leading, spacing: 6) {
                        RText(trait.0, .caption13, token: .labelSecondary)
                        RText(trait.1, .sub15Semibold)
                      }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(RColor.fillSecondary, in: RoundedRectangle(cornerRadius: 12))
                    }
                  } else {
                    VStack(alignment: .leading, spacing: 6) {
                      RText(trait.0, .caption13, token: .labelSecondary)
                      RText(trait.1, .sub15Semibold)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(RColor.fillSecondary, in: RoundedRectangle(cornerRadius: 12))
                  }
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
          if token.type == "ens", hasENSProfileRecords {
            section(L.t("expanded_state.unique_expanded.profile_info"), emoji: "🤿", showEdit: canEditENS) {
              VStack(alignment: .leading, spacing: 16) {
                if ensRecordsLoading {
                  ForEach(0..<4, id: \.self) { _ in ensRowSkeleton }
                } else {
                  ForEach(Array(ensRecords.filter { ["header", "name", "description"].contains($0.0) }.enumerated()), id: \.offset) { _, record in
                    ensProfileRow(record.0, value: record.1, isAddress: false)
                  }
                  ForEach(Array(ensCoins.enumerated()), id: \.offset) { _, record in
                    ensProfileRow(record.0, value: record.1, isAddress: true)
                  }
                  ForEach(Array(ensRecords.filter { !["header", "name", "description"].contains($0.0) }.enumerated()), id: \.offset) { _, record in
                    ensProfileRow(record.0, value: record.1, isAddress: false)
                  }
                }
              }
            }
          }
          if token.type == "ens" {
            section(L.t("expanded_state.unique_expanded.configuration"), emoji: "⚙️") {
              VStack(alignment: .leading, spacing: 15) {
                if ensConfigurationLoading {
                  ForEach(0..<2, id: \.self) { _ in ensRowSkeleton }
                } else if let config = ensConfiguration {
                  if ExperimentalFlags.isOn(.profiles), app.account?.isReadOnly == false,
                     app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame,
                     ensCoins.first(where: { $0.0 == "ETH" })?.1.caseInsensitiveCompare(app.account?.address ?? "") == .orderedSame {
                    HStack {
                      Button { explanation = .ensPrimaryName } label: {
                        HStack(spacing: 4) {
                          RText(L.t("expanded_state.unique_expanded.set_primary_name"), .deprecated16, weight: .bold, token: .secondary60)
                          RText("􀅵", .deprecated16, weight: .bold, color: RColor.Legacy.blueGreyDark.opacity(0.25))
                        }
                      }
                      Spacer()
                      Toggle("", isOn: Binding(get: { primaryName?.caseInsensitiveCompare(token.name ?? "") == .orderedSame },
                                               set: { _ in confirmingPrimary = true }))
                        .labelsHidden().disabled(primaryName?.caseInsensitiveCompare(token.name ?? "") == .orderedSame)
                        .tint(actionColor)
                        .accessibilityIdentifier("ens-reverse-record-switch")
                    }
                  }
                  if let registrant = config.registrant {
                    ensConfigurationRow(L.t("expanded_state.unique_expanded.owner"), value: registrantName ?? AccountProfile.abbreviateAddress(registrant, truncationLength: 4, firstSectionLength: 6), explanation: .ensOwner)
                  }
                  if let owner = config.owner {
                    ensConfigurationRow(L.t("expanded_state.unique_expanded.manager"), value: ownerName ?? AccountProfile.abbreviateAddress(owner, truncationLength: 4, firstSectionLength: 6), explanation: .ensManager)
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
    .alert(L.t("expanded_state.unique.save.failed_to_save_image"), isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { photoError = nil }
    } message: { Text(photoError ?? "") }
    .sheet(isPresented: $editingENS) {
      if let name = token.name { RegisterENSFlow(editing: name, focus: editingRecord) }
    }
    .sheet(isPresented: $confirmingPrimary) {
      if let name = token.name {
        RegisterENSFlow(settingPrimary: name, avatarURL: token.images.lowResUrl.flatMap(URL.init(string:))) { primaryName = name }
          .presentationDetents([.height(token.images.lowResUrl == nil ? 290 : 360)])
      }
    }
    .sheet(isPresented: $showingHeader) {
      if let headerImage {
        AsyncImage(url: headerImage) { $0.resizable().scaledToFit() } placeholder: { ProgressView() }
          .background(Color.black.ignoresSafeArea())
      }
    }
    .onChange(of: editingENS) { _, isEditing in
      if !isEditing, token.type == "ens", let name = token.name {
        Task {
          ensRecordsLoading = true
          if let records = try? await ENSRecordsService.fetch(name: name) { await applyENSRecords(records) }
          ensRecordsLoading = false
        }
      }
    }
    .explainSheet(item: $explanation)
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
        ensConfigurationLoading = true
        ensRecordsLoading = true
        async let configuration = try? EnsResolver().configuration(forName: name)
        async let records = try? ENSRecordsService.fetch(name: name)
        ensConfiguration = await configuration
        ensConfigurationLoading = false
        if let address = app.account?.address { primaryName = try? await EnsResolver().name(forAddress: address) }
        if let owner = ensConfiguration?.owner { ownerName = try? await EnsResolver().name(forAddress: owner) }
        if let registrant = ensConfiguration?.registrant { registrantName = try? await EnsResolver().name(forAddress: registrant) }
        if let records = await records { await applyENSRecords(records) }
        ensRecordsLoading = false
      }
    }
  }

  private func applyENSRecords(_ records: ENSRecords) async {
    hasENSProfileRecords = records.text.keys.contains { $0 != "avatar" }
    if let header = records.text["header"] {
      headerImage = try? await EnsResolver().imageURL(record: header)
    } else {
      headerImage = nil
    }
    let priority = ["header", "name", "description"]
    let keys = records.text.keys.filter { $0 != "avatar" && $0 != "me.rainbow.displayName" }
      .sorted { left, right in
        let l = priority.firstIndex(of: left) ?? priority.count
        let r = priority.firstIndex(of: right) ?? priority.count
        return l == r ? left < right : l < r
      }
    ensRecords = keys.compactMap { key in records.text[key].map { (key, $0) } }
    ensCoins = records.coins.keys.sorted().compactMap { key in
      let label = switch key { case 0: "BTC"; case 2: "LTC"; case 3: "DOGE"; case 60: "ETH"; default: String(key) }
      return records.coins[key].map { (label, $0) }
    }
  }

  private var ensRowSkeleton: some View {
    HStack(spacing: 24) {
      ENSInfoSkeleton(width: 100)
      Spacer(minLength: 0)
      ENSInfoSkeleton(width: 150)
    }
    .accessibilityHidden(true)
  }

  private func ensConfigurationRow(_ label: String, value: String, explanation type: ExplainType) -> some View {
    HStack(spacing: 24) {
      Button { explanation = type } label: {
        HStack(spacing: 4) {
          RText(label, .deprecated16, weight: .bold, token: .secondary60)
          RText("􀅵", .deprecated16, weight: .bold, color: RColor.Legacy.blueGreyDark.opacity(0.25))
        }
      }
      Spacer(minLength: 0)
      RText(value, .deprecated16, weight: .bold, color: actionColor)
        .padding(10)
        .background(actionColor.opacity(16.0 / 255), in: RoundedRectangle(cornerRadius: 16))
    }
  }

  private func ensProfileRow(_ key: String, value: String, isAddress: Bool) -> some View {
    let prefix: [String: String] = ["com.twitter": "https://x.com/", "com.github": "https://github.com/",
      "com.instagram": "https://instagram.com/", "com.reddit": "https://reddit.com/", "org.telegram": "https://t.me/"]
    let urlString = value.hasPrefix("http") ? value : (prefix[key].map { $0 + value.replacingOccurrences(of: "@", with: "") }
      ?? (["url", "website"].contains(key) ? "https://" + value : ""))
    let url = URL(string: urlString)
    let icon = [
      "com.twitter": "X", "com.github": "GitHub", "com.instagram": "Instagram",
      "com.snapchat": "Snapchat", "com.discord": "Discord", "com.reddit": "Reddit",
      "org.telegram": "Telegram", "BTC": "BTC", "LTC": "LTC", "DOGE": "DOGE"
    ][key]
    return HStack(spacing: 24) {
      RText(isAddress ? "\(key) address" : (ENSRecordField.all.first { $0.key == key }?.label ?? key.capitalized), .deprecated16, weight: .bold, token: .secondary60)
      Spacer()
      if key == "header", let headerImage {
        Button { showingHeader = true } label: {
          AsyncImage(url: headerImage) { $0.resizable().scaledToFill() } placeholder: { ProgressView() }
            .frame(width: 150, height: 75).clipShape(RoundedRectangle(cornerRadius: 16))
        }
      } else {
      Menu {
        if canEditENS && !isAddress && ENSRecordField.all.contains(where: { $0.key == key }) {
          Button(L.t("expanded_state.unique_expanded.edit"), systemImage: "square.and.pencil") { editingRecord = key; editingENS = true }
        }
        if let url, url.scheme == "https" || url.scheme == "http" {
          Button(L.t("expanded_state.unique_expanded.view_on_platform", ["platform": key]), systemImage: "arrow.up.forward.app.fill") { openURL(url) }
        }
        Button(L.t("expanded_state.unique_expanded.copy"), systemImage: "square.on.square") { UIPasteboard.general.string = value }
      } label: {
        HStack(spacing: 6) {
          if let icon {
            Image("ENSRecord\(icon)").renderingMode(.template).resizable().scaledToFit()
              .frame(width: 18, height: 18).foregroundStyle(RColor.label).accessibilityHidden(true)
          }
          RText(isAddress ? AccountProfile.abbreviateAddress(value, truncationLength: 4, firstSectionLength: 4) : value, .deprecated16, weight: .bold)
        }
        .padding(10)
        .background(RColor.label.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
      }
      }
    }
  }

  private func section<Content: View>(_ title: String, emoji: String, showEdit: Bool = false, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      HStack {
        RText("\(emoji) \(title)", RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy))
        Spacer()
        if showEdit {
          Button(L.t("expanded_state.unique_expanded.edit")) { editingRecord = nil; editingENS = true }
            .font(.custom(RainbowWeight.bold.rawValue, size: 18))
        }
      }
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct ENSInfoSkeleton: View {
  let width: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var phase: CGFloat = -1.5

  var body: some View {
    ZStack {
      RColor.Legacy.blueGreyDark.opacity(0.04)
      if !reduceMotion {
        LinearGradient(colors: [.clear, RColor.Legacy.blueGreyDark.opacity(0.06), .clear], startPoint: .trailing, endPoint: .leading)
          .offset(x: phase * width)
      }
    }
    .frame(width: width, height: 24)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .onAppear {
      guard !reduceMotion else { return }
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
        phase = 1.5
      }
    }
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
