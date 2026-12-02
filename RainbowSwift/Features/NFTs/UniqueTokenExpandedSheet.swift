// Port of src/components/expanded-state/UniqueTokenExpandedState.tsx
// UniqueTokenExpandedStateHeader.tsx:209-243,251-301,320-355,373-415; Tag.js:86-96,155-187; saveToCameraRoll.ts:66-81.
// graphql/queries/arc.graphql:198-230; handlers/imgix.ts:13-19,38-42; utils/getFullResUrl.ts:6-10.
import SwiftUI
import UIKit
import AVFoundation
import ImageIO
import Photos
import CryptoKit
import Markdown
import WebKit

// Port of src/utils/handleNFTImages.ts and src/hooks/usePersistentDominantColorFromImage.ts.
struct NFTImageURLs {
  let highRes: String?
  let lowRes: String?
  let measured: URL?

  init(images: UniqueToken.Images, imageCDNEnabled: Bool) {
    let raw = images.lowResUrl ?? images.highResUrl
    guard let raw, !raw.isEmpty else {
      highRes = nil
      lowRes = nil
      measured = nil
      return
    }
    let scale = UIScreen.main.scale
    let cardSize = floor(ceil((UIScreen.main.bounds.width - 53) / 2) * scale / 3)
    let fullSize = UIScreen.main.bounds.width * scale * 3
    let gif = images.mimeType == "image/gif"
    let google = "https://lh3.googleusercontent.com/"
    func sign(_ uri: String, width: CGFloat, format: String? = nil) -> String {
      let domain = Env.imgixDomain
      let token = Env.imgixToken
      guard URL(string: uri)?.host != nil, !domain.isEmpty, !token.isEmpty else { return uri }
      let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
      guard let encoded = uri.addingPercentEncoding(withAllowedCharacters: allowed) else { return uri }
      let formatQuery = format.map { "&fm=\($0)" } ?? ""
      let path = "/\(encoded)?w=\(Int((width * scale).rounded()))\(formatQuery)"
      let signature = Insecure.MD5.hash(data: Data((token + path).utf8)).map { String(format: "%02x", $0) }.joined()
      let host = imageCDNEnabled ? "img.p.rainbow.me" : domain
      return "https://\(host)\(path)&s=\(signature)"
    }
    highRes = raw.hasPrefix(google)
      ? raw.replacingOccurrences(of: "=s[0-9]+$", with: "=s\(Int(fullSize))", options: .regularExpression)
      : sign(raw, width: gif ? cardSize : fullSize)
    let format = gif || (images.lowResUrl == nil && (images.mimeType == nil || images.mimeType == "image/svg+xml")) ? "png" : nil
    let low = images.lowResUrl?.hasPrefix(google) == true && !gif ? images.lowResUrl! : sign(raw, width: cardSize, format: format)
    lowRes = low
    measured = URL(string: sign(low, width: 40))
  }

  func dominantColor() async -> Color? {
    guard let lowRes, let url = URL(string: lowRes), let measured else { return nil }
    return await AssetColor.persistentDominantColor(imageURL: url, measuredURL: measured)
  }
}

struct UniqueTokenExpandedSheet: View {
  let token: UniqueToken
  let ownerAddress: String
  let store: NFTStore
  let presentingColorScheme: ColorScheme
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var ensRecords: [(String, String)] = []
  @State private var ensCoins: [(String, String)] = []
  @State private var hasENSProfileRecords = false
  @State private var ensProfile = ENSProfileLoadState()
  private var ensRecordsLoading: Bool { ensProfile.recordsLoading }
  private var ensConfigurationLoading: Bool { ensProfile.configurationLoading }
  @State private var ensRegistrationDate: Date?
  @State private var ensRegistrationLoading = true
  @State private var showExpiryDistance = true
  @State private var renewingENS = false
  @State private var primaryName: String?
  @State private var confirmingPrimary = false
  @State private var ownerName: String?
  @State private var registrantName: String?
  @State private var editingRecord: String?
  @State private var headerImage: URL?
  @State private var showingHeader = false
  private var ensConfiguration: EnsResolver.Configuration? { ensProfile.configuration }
  @State private var sendAfterDismiss = false
  @State private var dominantColor: Color?
  @State private var editingENS = false
  @State private var ensDismissCompletion: (() -> Void)?
  @State private var focusedArtwork = false
  @State private var zoom: CGFloat = 1
  @State private var zoomStart: CGFloat = 1
  @State private var pan: CGSize = .zero
  @State private var panStart: CGSize = .zero
  @State private var pinchBlocksExit = false
  @State private var photoError: String?
  @State private var explanation: ExplainContent?
  @State private var imageAspectRatio: CGFloat = 1

  private var imageURLs: NFTImageURLs {
    NFTImageURLs(images: token.images, imageCDNEnabled: remoteConfig.bool("image_cdn_enabled"))
  }

  private var artworkAspectRatio: CGFloat {
    token.images.animatedUrl != nil && token.images.animatedMimeType?.lowercased().contains("model") == true ? 0.88 : imageAspectRatio
  }

  private var canEditENS: Bool {
    token.type == "ens" && app.account?.isReadOnly == false && ExperimentalFlags.isOn(.profiles) &&
      app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame &&
      ensConfiguration?.owner?.caseInsensitiveCompare(app.account?.address ?? "") == .orderedSame
  }
  private var canSetPrimaryName: Bool {
    guard ExperimentalFlags.isOn(.profiles), let account = app.account, !account.isReadOnly else { return false }
    guard account.address.caseInsensitiveCompare(ownerAddress) == .orderedSame else { return false }
    let ethRecord: String? = ensCoins.first(where: { $0.0 == "ETH" })?.1
    return ethRecord?.caseInsensitiveCompare(account.address) == .orderedSame
  }
  /// UniqueTokenExpandedState.tsx:307 `usePersistentDominantColorFromImage(...) ?? colors.paleBlue` (colors.ts:131, '#579DFF').
  private var actionColor: Color { dominantColor ?? RColor.welcomeLink }
  private var actionTextColor: Color {
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let components = UIColor(actionColor).cgColor.converted(to: space, intent: .defaultIntent, options: nil)?.components ?? [0, 0, 0, 1]
    let red = components[0], green = components[1], blue = components[2]
    func linear(_ component: CGFloat) -> CGFloat {
      component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }
    let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    return 1.05 / (luminance + 0.05) < 2.125 ? RColor.Wallet.darkSlate : .white
  }

  private var title: String {
    if let name = token.name, !name.isEmpty { return name }
    if let collection = token.collectionName, !collection.isEmpty { return "\(collection) #\(token.tokenId)" }
    return token.uniqueId
  }
  private var network: BackendNetwork? {
    BackendNetworksStore.currentNetworks.first { String($0.id) == token.network || $0.name.caseInsensitiveCompare(token.network ?? "") == .orderedSame }
  }
  private var explorerURL: URL? {
    guard let base = network?.defaultExplorer?.url, let contract = token.contractAddress else { return nil }
    var parts = URLComponents(string: "\(base)/token/\(contract)")
    parts?.queryItems = [URLQueryItem(name: "a", value: token.tokenId)]
    return parts?.url
  }
  private var isMainnet: Bool { token.network?.lowercased() == "mainnet" || token.network == "1" || token.network?.lowercased() == "ethereum" }
  private var marketplace: (name: String, url: URL)? {
    if let name = token.marketplaceName, !name.isEmpty,
       let raw = token.marketplaceUrl, !raw.isEmpty, let url = URL(string: raw) {
      return (name, url)
    }
    guard let network = token.network, !network.isEmpty,
          let contract = token.contractAddress, !contract.isEmpty, !token.tokenId.isEmpty,
          let url = URL(string: "https://opensea.io/item/\(network)/\(contract)/\(token.tokenId)") else { return nil }
    return ("OpenSea", url)
  }

  private var shareURL: URL? {
    guard isMainnet else { return marketplace?.url }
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
  private func traitURL(_ trait: (name: String, text: String, original: String, lowercase: Bool)) -> URL? {
    guard token.type != "poap", let slug = token.marketplaceUrl else { return nil }
    return URL(string: "https://opensea.io/collection/\(slug)?search[stringTraits][0][name]=\(trait.name)&search[stringTraits][0][values][0]=\(trait.original)")
  }

  private func saveImage() {
    guard let raw = token.images.highResUrl else { return }
    let fullResolution = raw.hasPrefix("https://lh3.googleusercontent.com/") ? raw.replacingOccurrences(of: "=s[0-9]+$", with: "=s0", options: .regularExpression) : raw
    let domain = Env.imgixDomain
    let token = Env.imgixToken
    guard !domain.isEmpty, !token.isEmpty else {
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
  private var traits: [(name: String, text: String, original: String, lowercase: Bool)] {
    let ranks = ["boost_number": 1, "boost_percentage": 2, "date": 3]
    return (token.traits ?? []).compactMap { trait -> (name: String, text: String, original: String, lowercase: Bool)? in
      guard let name = trait.trait_type, !name.isEmpty, let value = trait.value else { return nil }
      var text: String
      switch value {
      case .string(let value): text = value
      case .number(let value):
        if name == "date" {
          text = traitDate(Date(timeIntervalSince1970: value))
        } else {
          text = value.formatted(.number.grouping(.never))
        }
      case .bool(let value): text = String(value)
      default: return nil
      }
      guard !text.isEmpty, !text.hasPrefix("http://") else { return nil }
      let original = text
      let parser = Self.traitDateParser
      var lowercase = false
      if name != "date" {
        if let date = parser.date(from: text) {
          text = traitDate(date)
        } else if name == "boost_percentage" {
          text = "+\(text)%"
        } else if name == "boost_number" {
          text = "+\(text)"
        } else if text.lowercased().hasPrefix("https://") {
          text = String(text.lowercased().dropFirst(8))
          lowercase = true
        }
      }
      return (name, text, original, lowercase)
    }.sorted {
      let left = ranks[$0.name] ?? 0, right = ranks[$1.name] ?? 0
      return left == right ? $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending : left < right
    }
  }

  private static let traitDateParser: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "dd-MMM-yyyy"
    return formatter
  }()
  private static let traitMonthFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "MMM"
    return formatter
  }()
  private static let traitOrdinalFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .ordinal
    return formatter
  }()

  private func traitDate(_ date: Date) -> String {
    let day = Calendar.current.component(.day, from: date)
    return "\(Self.traitMonthFormatter.string(from: date)) \(Self.traitOrdinalFormatter.string(from: NSNumber(value: day)) ?? String(day)), \(Calendar.current.component(.year, from: date))"
  }

  private func markdown(_ text: String) -> some View {
    NFTMarkdown(text: text)
  }
  private func enterArtworkFocus() {
    withAnimation(.interpolatingSpring(mass: 1.5, stiffness: 600, damping: 40, initialVelocity: 0)) {
      focusedArtwork = true
    }
  }

  private func exitArtworkFocus() {
    withAnimation(.interpolatingSpring(mass: 2, stiffness: 800, damping: 68, initialVelocity: 0)) {
      focusedArtwork = false
      zoom = 1
      zoomStart = 1
      pan = .zero
      panStart = .zero
    }
  }

  private func constrainArtworkPan(width: CGFloat, height: CGFloat, viewport: CGSize) {
    let x = max(0, (width * zoom - viewport.width) / 2)
    let y = max(0, (height * zoom - viewport.height) / 2)
    withAnimation(.timingCurve(0.4, 0, 0.22, 1, duration: 0.3)) {
      pan = CGSize(width: min(x, max(-x, pan.width)), height: min(y, max(-y, pan.height)))
      panStart = pan
    }
  }


  private var sectionDivider: some View {
    RColor.Wallet.white01.frame(height: 1)
  }

  var body: some View {
    PanModalScrollView {
      VStack(alignment: .leading, spacing: 30) {
        Capsule().fill(RColor.Wallet.white24).frame(width: 36, height: 5)
          .frame(maxWidth: .infinity)
          .padding(.top, (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.top ?? 0) + 17)
        media
        VStack(alignment: .leading, spacing: 30) {
          header
          actions
          networkAndExpiry
          // UniqueTokenExpandedState.tsx:537-555 retains the empty NFT info row and its section spacing.
          descriptionSection
            .padding(.top, token.type == "nft" && token.description?.isEmpty == false ? 52 : 0)
          traitsSection
          ensProfileSection
          ensConfigurationSection
          aboutSection
        }
        .padding(.bottom, 42)
      }
      .padding(.horizontal, 24)
    }
    .overlay {
      artworkOverlay
    }
    .rainbowColorMode(.darkTinted)
    .rainbowAccentColor(actionColor)
    .background {
      ZStack {
        Color.black
        GeometryReader { geometry in
          ZStack {
            token.backgroundColor.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }
              .map(Color.init(hex:)) ?? actionColor
            NFTArtworkImage(uri: imageURLs.highRes) {
              $0.resizable().scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            } placeholder: { _ in Color.clear }
          }
          .frame(width: geometry.size.width, height: geometry.size.height)
          .clipped()
        }
        RainbowBlurView(style: .light, intensity: 100)
        // SlackSheet.tsx:64,86,94 applies the same 40% background to the container,
        // wrapper and scroll view; these are ordinary view colors, not Skia/gradient colors.
        ForEach(0..<3, id: \.self) { _ in
          Color(uiColor: UIColor(RColor.uniqueTokenExpandedSheet).resolvedColor(with: UITraitCollection(userInterfaceStyle: presentingColorScheme == .dark ? .dark : .light)))
        }
      }.ignoresSafeArea()
    }
    .preferredColorScheme(.dark)
    .alert(L.t("expanded_state.unique.save.failed_to_save_image"), isPresented: Binding(get: { photoError != nil }, set: { if !$0 { photoError = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { photoError = nil }
    } message: { SwiftUI.Text(photoError ?? "") }
    .panModalSheet(isPresented: $editingENS, onDismiss: { let completion = ensDismissCompletion; ensDismissCompletion = nil; completion?() }, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      if let name = token.name { RegisterENSFlow(editing: name, focus: editingRecord, afterDismiss: { ensDismissCompletion = $0 }) }
    }
    .panModalSheet(isPresented: $renewingENS, onDismiss: { let completion = ensDismissCompletion; ensDismissCompletion = nil; completion?() }, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      if let name = token.name {
        RegisterENSFlow(renewing: String(name.split(separator: " ").first ?? Substring(name)),
                        expiry: ensConfiguration?.expiry, avatarURL: token.images.lowResUrl.flatMap(URL.init(string:)),
                        afterDismiss: { ensDismissCompletion = $0 })
      }
    }
    .panModalSheet(isPresented: $confirmingPrimary, backdropOpacity: 1, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      if let name = token.name {
        RegisterENSFlow(settingPrimary: name, avatarURL: token.images.lowResUrl.flatMap(URL.init(string:))) { primaryName = name }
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
          if let records = await ensProfile.loadRecords(name: name) { await applyENSRecords(records) }
        }
      }
    }
    .onChange(of: renewingENS) { _, isRenewing in
      if !isRenewing, let name = token.name {
        Task {
          await ensProfile.loadConfiguration(name: name)
        }
      }
    }
    .explainSheet(item: $explanation)
    .watchingModeAlert(inSheet: true)
    .accessibilityIdentifier("unique-token-expanded-state")
    .onDisappear {
      if sendAfterDismiss { router.presentSend(SendPrefill(nft: token)) }
    }
    .task(id: imageURLs.lowRes) {
      dominantColor = nil
      let color = await imageURLs.dominantColor()
      if !Task.isCancelled { dominantColor = color }
    }
    .task(id: token.images.lowResUrl) {
      if let raw = token.images.lowResUrl, let url = URL(string: raw),
         let data = try? await URLSession.shared.data(from: url).0,
         let image = UIImage(data: data), image.size.height > 0 {
        imageAspectRatio = image.size.width / image.size.height
      }
    }
    .task {
      if token.type == "ens", let name = token.name {
        await ensProfile.loadConfiguration(name: name)
        if let address = app.account?.address { primaryName = try? await EnsResolver().name(forAddress: address) }
        if let owner = ensConfiguration?.owner { ownerName = try? await EnsResolver().name(forAddress: owner) }
        if let registrant = ensConfiguration?.registrant { registrantName = try? await EnsResolver().name(forAddress: registrant) }
      }
    }
    .task {
      if token.type == "ens", let name = token.name {
        let label = name.lowercased().hasSuffix(".eth") ? String(name.dropLast(4)) : name
        ensRegistrationDate = try? await ENSRegistrationMetadata.fetch(name: label)
      }
      ensRegistrationLoading = false
    }
    .task {
      if token.type == "ens", let name = token.name {
        if let records = await ensProfile.loadRecords(name: name) { await applyENSRecords(records) }
      }
    }
  }

  private var media: some View {
        GeometryReader { geometry in
          let width: CGFloat = artworkAspectRatio < 1 ? min(geometry.size.width, UIScreen.main.bounds.height / 2 * artworkAspectRatio) : geometry.size.width
          NFTExpandedMedia(token: token, imageURLs: imageURLs, imageColor: actionColor)
            .frame(width: width, height: width / artworkAspectRatio)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            // ZoomableWrapper.tsx:38-49: Container shadow shadowBlack, offset 0/20, opacity 0.4, radius 30.
            .shadow(color: RColor.shellBlack.opacity(0.4), radius: 30, x: 0, y: 20)
            .scaleEffect(focusedArtwork ? 1 : zoom)
            .offset(focusedArtwork ? .zero : pan)
            .opacity(focusedArtwork ? 0 : 1)
            .contentShape(Rectangle())
            .onTapGesture { if token.images.animatedMimeType?.lowercased().contains("video") != true { enterArtworkFocus() } }
            .simultaneousGesture(MagnifyGesture()
              .onChanged { value in
                guard token.images.animatedMimeType?.lowercased().contains("video") != true else { return }
                zoom = value.magnification
                let x: CGFloat = (0.5 - value.startAnchor.x) * width * (zoom - 1)
                let y: CGFloat = (0.5 - value.startAnchor.y) * width / artworkAspectRatio * (zoom - 1)
                pan = CGSize(width: x, height: y)
              }
              .onEnded { _ in
                if width * zoom >= UIScreen.main.bounds.width,
                   token.images.animatedMimeType?.lowercased().contains("video") != true {
                  let viewport = UIScreen.main.bounds.size
                  let fullWidth = min(viewport.width, viewport.height * artworkAspectRatio)
                  zoom = min(4, zoom * width / fullWidth)
                  zoomStart = zoom
                  let panScale = fullWidth / width
                  let maxX = max(0, (width * zoom - viewport.width) / 2) / panScale
                  let maxY = max(0, (width / artworkAspectRatio * zoom - viewport.height) / 2) / panScale
                  pan = CGSize(width: min(maxX, max(-maxX, pan.width)) * panScale, height: min(maxY, max(-maxY, pan.height)) * panScale)
                  panStart = pan
                  enterArtworkFocus()
                } else {
                  withAnimation(.interpolatingSpring(mass: 2, stiffness: 800, damping: 68)) {
                    zoom = 1
                    pan = .zero
                  }
                }
              })
            .frame(maxWidth: .infinity)
        }
        .frame(height: artworkAspectRatio < 1
          ? min((UIScreen.main.bounds.width - 48) / artworkAspectRatio, UIScreen.main.bounds.height / 2)
          : (UIScreen.main.bounds.width - 48) / artworkAspectRatio)
  }

  private var header: some View {
          VStack(alignment: .leading, spacing: 42) {
          HStack {
            if app.account?.address.caseInsensitiveCompare(ownerAddress) == .orderedSame, app.account?.isReadOnly == false {
              let showcased = store.showcaseTokens.contains { $0.caseInsensitiveCompare(token.id) == .orderedSame }
              Button {
                Task { await store.toggleShowcase(token) }
              } label: {
                RText("\(showcased ? "􀁏" : "􀁍") \(L.t(showcased ? "expanded_state.unique_expanded.in_showcase" : "expanded_state.unique_expanded.showcase"))", .deprecated16, weight: .heavy, color: actionColor)
              }
            }
            Spacer()
            if let shareURL {
              ShareLink(item: shareURL) {
                RText("􀈂 \(L.t("button.share"))", .deprecated16, weight: .heavy, color: actionColor)
              }
            }
          }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 16))
          // Header.tsx:362-423 spaces cap-height text boxes by 15pt.
          VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top, spacing: 24) {
              RText(title, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy))
                .frame(maxWidth: .infinity, alignment: .leading)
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
                // UniqueTokenExpandedStateHeader.tsx:277-286 supplies discoverability subtitles.
                Button {
                  UIPasteboard.general.string = token.tokenId
                } label: {
                  SwiftUI.Text(L.t("expanded_state.unique_expanded.copy_token_id"))
                  SwiftUI.Text(token.tokenId.count > 15 ? "\(token.tokenId.prefix(15))..." : token.tokenId)
                  Image(systemName: "square.on.square")
                }
                if isMainnet, let shareURL {
                  Button { openURL(shareURL) } label: {
                    SwiftUI.Text(L.t("expanded_state.unique_expanded.view_on_web"))
                    SwiftUI.Text("rainbow.me")
                    Image(systemName: "safari.fill")
                  }
                }
                if let explorerURL {
                  Button(L.t("expanded_state.unique_expanded.view_on_block_explorer", ["blockExplorerName": network?.defaultExplorer?.label ?? ""]), systemImage: "link") { openURL(explorerURL) }
                }
                if isMainnet, let contract = token.contractAddress {
                  // UniqueTokenExpandedStateHeader.tsx:89-105 uses marketplace asset icons.
                  Menu(L.t("expanded_state.unique_expanded.view_on_marketplace")) {
                    if let url = URL(string: "https://opensea.io/assets/\(contract)/\(token.tokenId)") {
                      Button { openURL(url) } label: { SwiftUI.Label("OpenSea", image: "opensea") }
                    }
                    if let url = URL(string: "https://looksrare.org/collections/\(contract)/\(token.tokenId)") {
                      Button { openURL(url) } label: { SwiftUI.Label("LooksRare", image: "looksrare") }
                    }
                  }
                }
              } label: {
                RText("􀍡", RainbowType(size: 23, lineHeight: 27, tracking: 0, weight: .heavy), color: actionColor, align: .center)
                  // Header.tsx:358-385 adds 15pt hit slop around the trimmed text.
                  .frame(width: 27).padding(15).contentShape(Rectangle()).padding(-15)
              }
              .accessibilityIdentifier("unique-token-expanded-state-context-menu-button")
            }
            if let collection = token.collectionName {
              Menu {
                if token.type != "poap", let url = marketplace?.url {
                  Button { openURL(url) } label: {
                    SwiftUI.Text(L.t("expanded_state.unique_expanded.view_collection"))
                    SwiftUI.Text(token.marketplaceName ?? "")
                    Image(systemName: "rectangle.grid.2x2.fill")
                  }
                }
                if let raw = token.websiteUrl ?? token.collectionUrl, let url = URL(string: raw) {
                  Button { openURL(url) } label: {
                    SwiftUI.Text(L.t("expanded_state.unique_expanded.collection_website"))
                    if let host = url.host { SwiftUI.Text(host) }
                    Image(systemName: "safari.fill")
                  }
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
                      .frame(width: 20, height: 20).clipShape(Circle())
                      .padding(.vertical, -6)
                  }
                  RText(collection, .deprecated16, weight: .bold, token: .secondary50)
                  RText("􀆊", .deprecated16, weight: .bold, token: .secondary50)
                }
              }
            }
          }
          }
  }

  private var actions: some View {
          HStack(spacing: 15) {
            if token.type == "nft" || token.type == "ens" {
            if canEditENS {
              Button { editingRecord = nil; editingENS = true } label: {
                RText("􀉮 \(L.t("expanded_state.unique_expanded.edit"))", .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).frame(height: 46).background(actionColor, in: Capsule())
                  .shadow(color: RColor.Wallet.black30, radius: 30, x: 0, y: 10)
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            } else if let raw = token.websiteUrl, raw.contains("party.app"), let url = URL(string: raw) {
              Button { openURL(url) } label: {
                HStack(spacing: 0) {
                  Image("NFTPartyLogo").resizable().scaledToFit().frame(width: 25, height: 25)
                  RText("Party", .title20, weight: .heavy, color: actionTextColor)
                }
                .frame(maxWidth: .infinity).frame(height: 46).background(actionColor, in: Capsule())
                .shadow(color: RColor.Wallet.black30, radius: 30, x: 0, y: 10)
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            } else if let marketplace {
              Button { openURL(marketplace.url) } label: {
                RText("􀮶 \(token.isSendable == true ? marketplace.name : L.t("expanded_state.unique_expanded.view_on_marketplace_name", ["marketplaceName": marketplace.name]))", .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).frame(height: 46).background(actionColor, in: Capsule())
                  .shadow(color: RColor.Wallet.black30, radius: 30, x: 0, y: 10)
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            if token.isSendable == true {
              Button {
                guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
                sendAfterDismiss = true
                dismiss()
              } label: {
                RText(L.t("button.send"), .title20, weight: .heavy, color: actionTextColor)
                  .frame(maxWidth: .infinity).frame(height: 46).background(actionColor, in: Capsule())
                  .shadow(color: RColor.Wallet.black40, radius: 30, x: 0, y: 10)
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              .accessibilityIdentifier("send-action-button")
            }
            }
          }
  }

  @ViewBuilder private var networkAndExpiry: some View {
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
          if token.type == "ens" {
            ensDates
          }
  }

  private var ensDates: some View {
    HStack(alignment: .top, spacing: 10) {
      VStack(alignment: .leading, spacing: 6) {
        RText(L.t("ens.registered_on"), .deprecated16, weight: .bold, token: .labelSecondary)
        ensDateValue(ensRegistrationDate, loading: ensRegistrationLoading)
      }.frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 6) {
        RText(L.t(showExpiryDistance ? "expanded_state.unique_expanded.expires_in" : "expanded_state.unique_expanded.expires_on"),
              .deprecated16, weight: .bold, token: .labelSecondary)
        HStack(spacing: 4) {
          Button { showExpiryDistance.toggle() } label: {
            if ensConfigurationLoading {
              Skeleton { RoundedRectangle(cornerRadius: 4) }.frame(width: 50, height: 16)
            } else {
              RText(ensConfiguration?.expiry.map { showExpiryDistance ? expiryDistance($0) : ensDate($0) } ?? "—",
                    .deprecated16, weight: .heavy)
            }
          }
          if !ensConfigurationLoading, app.account?.isReadOnly == false, ExperimentalFlags.isOn(.profiles) {
            Button { renewingENS = true } label: {
              RText("􀌆", .deprecated16, weight: .heavy, color: actionColor)
            }.accessibilityIdentifier("unique-token-expanded-state-extend-duration")
          }
        }
      }.frame(maxWidth: .infinity, alignment: .trailing)
    }
  }

  @ViewBuilder private func ensDateValue(_ date: Date?, loading: Bool) -> some View {
    if loading {
      Skeleton { RoundedRectangle(cornerRadius: 4) }.frame(width: 50, height: 16)
    } else {
      RText(date.map(ensDate) ?? "—", .deprecated16, weight: .heavy)
    }
  }

  private func ensDate(_ date: Date) -> String {
    date.formatted(.dateTime.month(.abbreviated).day().year())
  }

  private func expiryDistance(_ date: Date) -> String {
    let seconds = abs(date.timeIntervalSinceNow)
    let unit: Calendar.Component
    let divisor: Double
    switch seconds {
    case ..<60: (unit, divisor) = (.second, 1)
    case ..<3600: (unit, divisor) = (.minute, 60)
    case ..<86400: (unit, divisor) = (.hour, 3600)
    case ..<2_592_000: (unit, divisor) = (.day, 86400)
    case ..<31_536_000: (unit, divisor) = (.month, 2_592_000)
    default: (unit, divisor) = (.year, 31_536_000)
    }
    var components = DateComponents()
    components.setValue(Int((seconds / divisor).rounded()), for: unit)
    let formatter = DateComponentsFormatter()
    formatter.unitsStyle = .full
    return formatter.string(from: components) ?? "—"
  }

  @ViewBuilder private var descriptionSection: some View {
          if token.type != "ens", let description = token.description, !description.isEmpty {
            section(L.t("expanded_state.unique_expanded.description"), emoji: "📖") { markdown(description) }
          }
  }

  @ViewBuilder private var traitsSection: some View {
          if token.type != "ens", !traits.isEmpty {
            if token.description?.isEmpty == false { sectionDivider }
            section(L.t("expanded_state.unique_expanded.properties"), emoji: "🎨") {
              NFTTraitFlow(spacing: 10) {
                ForEach(Array(traits.enumerated()), id: \.offset) { _, trait in
                  if trait.name != "date", traitURL(trait) != nil || trait.original.lowercased().hasPrefix("https://") {
                    Menu {
                      if let url = traitURL(trait) {
                        // components/unique-token/Tag.js:28-37 identifies the marketplace in the subtitle.
                        Button { openURL(url) } label: {
                          SwiftUI.Text(L.t("expanded_state.unique_expanded.view_all_with_property"))
                          if let name = token.marketplaceName { SwiftUI.Text(name) }
                          Image(systemName: "magnifyingglass.circle.fill")
                        }
                      }
                      if trait.original.lowercased().hasPrefix("https://"), let url = URL(string: trait.original) {
                        Button(L.t("expanded_state.unique_expanded.open_in_web_browser"), systemImage: "safari.fill") { openURL(url) }
                      }
                    } label: { traitTag(trait) }
                  } else {
                    traitTag(trait)
                  }
                }
              }
            }
          }
  }

  @ViewBuilder private var ensProfileSection: some View {
          if token.type == "ens", hasENSProfileRecords {
            if ensConfiguration?.expiry != nil { sectionDivider }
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
  }

  @ViewBuilder private var ensConfigurationSection: some View {
          if token.type == "ens" {
            if hasENSProfileRecords || ensConfiguration?.expiry != nil { sectionDivider }
            section(L.t("expanded_state.unique_expanded.configuration"), emoji: "⚙️") {
              VStack(alignment: .leading, spacing: 15) {
                if ensConfigurationLoading {
                  ForEach(0..<2, id: \.self) { _ in ensRowSkeleton }
                } else if let config = ensConfiguration {
                  if canSetPrimaryName {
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
                    ensConfigurationRow(L.t("expanded_state.unique_expanded.owner"), value: registrantName ?? AccountProfile.abbreviateAddress(registrant, truncationLength: 4, firstSectionLength: 4), explanation: .ensOwner)
                  }
                  if let owner = config.owner {
                    ensConfigurationRow(L.t("expanded_state.unique_expanded.manager"), value: ownerName ?? AccountProfile.abbreviateAddress(owner, truncationLength: 4, firstSectionLength: 4), explanation: .ensManager)
                  }
                }
              }
            }
          }
  }

  @ViewBuilder private var aboutSection: some View {
          if let description = token.collectionDescription, !description.isEmpty {
            if (token.type != "ens" && (token.description?.isEmpty == false || !traits.isEmpty)) || token.type == "ens" { sectionDivider }
            section(L.t("expanded_state.unique_expanded.about", ["assetFamilyName": token.collectionName ?? ""]), emoji: "", imageURL: token.collectionImageUrl) {
              VStack(alignment: .leading, spacing: 26) {
                markdown(description)
                if let raw = token.collectionUrl, let url = URL(string: raw) {
                  let host = token.websiteUrl.flatMap { URL(string: $0)?.host }
                  let display = host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
                  let fallback = raw.components(separatedBy: "://").dropFirst(raw.contains("://") ? 1 : 0).first ?? raw
                  let withoutWWW = fallback.range(of: "www.").map { fallback.replacingCharacters(in: $0, with: "") } ?? fallback
                  Link(display.flatMap { $0.isEmpty ? nil : $0 } ?? (withoutWWW.hasSuffix("/") ? String(withoutWWW.dropLast()) : withoutWWW), destination: url)
                }
              }
            }
          }
  }

  @ViewBuilder private var artworkOverlay: some View {
      if focusedArtwork {
        GeometryReader { geometry in
          let width: CGFloat = min(geometry.size.width, geometry.size.height * artworkAspectRatio)
          let height: CGFloat = width / artworkAspectRatio
          ZStack {
            RColor.Wallet.black90.ignoresSafeArea().onTapGesture { exitArtworkFocus() }
            NFTExpandedMedia(token: token, imageURLs: imageURLs, imageColor: actionColor)
              .frame(width: width, height: height)
              .scaleEffect(zoom)
              .offset(pan)
              .gesture(MagnifyGesture()
                .onChanged { value in
                  if zoomStart <= 1 && value.magnification > 1 { pinchBlocksExit = true }
                  zoom = min(4, zoomStart * value.magnification)
                  let growth: CGFloat = zoomStart * (value.magnification - 1)
                  let dx: CGFloat = (0.5 - value.startAnchor.x) * width * growth
                  let dy: CGFloat = (0.5 - value.startAnchor.y) * height * growth
                  pan = CGSize(width: panStart.width + dx, height: panStart.height + dy)
                }
                .onEnded { _ in
                  if zoom < 1 && zoomStart <= 1 && !pinchBlocksExit {
                    exitArtworkFocus()
                  } else {
                    zoom = max(1, zoom)
                    zoomStart = zoom
                    constrainArtworkPan(width: width, height: height, viewport: geometry.size)
                  }
                  pinchBlocksExit = false
                })
              .simultaneousGesture(DragGesture()
                .onChanged { pan = CGSize(width: panStart.width + $0.translation.width, height: panStart.height + $0.translation.height) }
                .onEnded {
                  if zoom == 1 && abs($0.predictedEndTranslation.height) > 250 { exitArtworkFocus() }
                  else { constrainArtworkPan(width: width, height: height, viewport: geometry.size) }
                })
              .onTapGesture(count: 2, coordinateSpace: .local) { location in
                withAnimation(.timingCurve(0.4, 0, 0.22, 1, duration: 0.3)) {
                  zoom = zoom > 1 ? 1 : min(4, max(2.5, geometry.size.height / height))
                  zoomStart = zoom
                  let x: CGFloat = max(0, (width * zoom - geometry.size.width) / 2)
                  let y: CGFloat = max(0, (height * zoom - geometry.size.height) / 2)
                  pan = zoom == 1 ? .zero : CGSize(
                    width: min(x, max(-x, (width / 2 - location.x) * zoom)),
                    height: min(y, max(-y, (height / 2 - location.y) * zoom)))
                  panStart = pan
                }
              }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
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

  private func ensConfigurationRow(_ label: String, value: String, explanation type: ExplainContent) -> some View {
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
    // features/ens/hooks/useENSRecordDisplayProperties.tsx:73-88 strips www from subtitle hosts.
    let displayHost = url?.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
    let recordLabel = ENSRecordField.all.first { $0.key == key }?.label ?? (key.contains(".") ? key : key.capitalized)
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
          // features/ens/hooks/useENSRecordDisplayProperties.tsx:133-150 labels URL values as Web.
          Button { openURL(url) } label: {
            SwiftUI.Text(L.t("expanded_state.unique_expanded.view_on_platform", ["platform": value.hasPrefix("http") ? "Web" : recordLabel]))
            if let displayHost { SwiftUI.Text(displayHost) }
            Image(systemName: "arrow.up.forward.app.fill")
          }
        }
        Button { UIPasteboard.general.string = value } label: {
          SwiftUI.Text(L.t("expanded_state.unique_expanded.copy"))
          SwiftUI.Text(displayHost ?? value)
          Image(systemName: "square.on.square")
        }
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

  private func traitTag(_ trait: (name: String, text: String, original: String, lowercase: Bool)) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      SwiftUI.Text(traitTitle(trait.name)).font(.custom(RainbowWeight.heavy.rawValue, size: 10))
        .foregroundStyle(actionColor)
      SwiftUI.Text(trait.lowercase ? trait.text : trait.text.prefix(1).uppercased() + String(trait.text.dropFirst()))
        .font(.custom(RainbowWeight.semibold.rawValue, size: 15))
    }
    .padding(.vertical, 8).padding(.horizontal, 10)
    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(actionColor, lineWidth: 2))
  }

  private func traitTitle(_ name: String) -> String {
    name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
      .replacingOccurrences(of: "['’]", with: "", options: .regularExpression)
      .replacingOccurrences(of: "(\\d*(?:1ST|2ND|3RD|[04-9]TH))(?=[a-z])", with: "$1 ", options: .regularExpression)
      .replacingOccurrences(of: "(\\p{Ll})(\\p{Lu})", with: "$1 $2", options: .regularExpression)
      .replacingOccurrences(of: "(\\p{Lu})(\\p{Lu}\\p{Ll})", with: "$1 $2", options: .regularExpression)
      .replacingOccurrences(of: "(\\p{L})(\\d)|(?!(?:1st|2nd|3rd|[04-9]th)(?=\\b|[A-Z_])|(?:1ST|2ND|3RD|[04-9]TH)(?=\\b|[a-z_]))(\\d)(\\p{L})", with: "$1$3 $2$4", options: .regularExpression)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
      .uppercased()
  }

  private func section<Content: View>(_ title: String, emoji: String, imageURL: String? = nil, showEdit: Bool = false, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      HStack {
        HStack(spacing: 8) {
          if let imageURL {
            NFTArtworkImage(uri: imageURL) { $0.resizable().scaledToFill() } placeholder: { _ in Color.clear }
              .frame(width: 24, height: 24).clipShape(Circle())
          } else if !emoji.isEmpty {
            RText(emoji, RainbowType(size: 23, lineHeight: 27, tracking: 0, weight: .heavy)).frame(width: 24)
          } else {
            Color.clear.frame(width: 24, height: 24)
          }
          RText(title, RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy))
        }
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

private struct NFTTraitFlow: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    return CGSize(width: width, height: positions(subviews, width: width).height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let layout = positions(subviews, width: bounds.width)
    for (index, point) in layout.points.enumerated() {
      subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }

  private func positions(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
    var points: [CGPoint] = []
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width {
        x = 0
        y += rowHeight + spacing
        rowHeight = 0
      }
      points.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (points, y + rowHeight)
  }
}
}

private struct NFTMarkdown: View {
  let text: String

  var body: some View {
    NFTMarkdownBlocks(nodes: Array(Document(parsing: text).children), spacing: 22)
      .font(.custom(RainbowWeight.regular.rawValue, size: 18))
      .foregroundStyle(RForeground.secondary50.resolve(mode: .darkTinted))
  }
}

private struct NFTMarkdownBlocks: View {
  let nodes: [any Markup]
  let spacing: CGFloat

  var body: some View {
    VStack(alignment: .leading, spacing: spacing) {
      ForEach(Array(nodes.enumerated()), id: \.offset) { _, node in
        NFTMarkdownBlock(node: node)
      }
    }
  }
}

private struct NFTMarkdownBlock: View {
  let node: any Markup

  var body: some View {
    if let heading = node as? Heading {
      inline(heading.children.map { $0.format() }.joined())
        .font(.custom((heading.level % 3 == 1 ? RainbowWeight.heavy : heading.level % 3 == 2 ? RainbowWeight.bold : RainbowWeight.semibold).rawValue, size: 18))
        .modifier(CapsizeTrim(size: 18, lineHeight: 27))
    } else if node is Paragraph {
      inline(node.children.map { $0.format() }.joined())
        .modifier(CapsizeTrim(size: 18, lineHeight: 27))
    } else if node is UnorderedList || node is OrderedList {
      let ordered = node is OrderedList
      let first = node.format().trimmingCharacters(in: .whitespacesAndNewlines)
      let start = Int(first.prefix { $0.isNumber }) ?? 1
      VStack(alignment: .leading, spacing: 19) {
        ForEach(Array(node.children.enumerated()), id: \.offset) { index, item in
          HStack(alignment: .top, spacing: 4) {
            SwiftUI.Text(ordered ? "\(start + index)." : "·").monospacedDigit().tracking(0.6)
              .modifier(CapsizeTrim(size: 18, lineHeight: 27))
            AnyView(NFTMarkdownBlocks(nodes: Array(item.children), spacing: 19))
          }
        }
      }
    } else if node is Markdown.Table.Head || node is Markdown.Table.Row {
      HStack(alignment: .top, spacing: 0) {
        ForEach(Array(node.children.enumerated()), id: \.offset) { _, cell in
          inline(cell.children.map { $0.format() }.joined())
            .modifier(CapsizeTrim(size: 18, lineHeight: 27))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    } else if let code = node as? CodeBlock {
      SwiftUI.Text(code.code.trimmingCharacters(in: .newlines)).font(.system(size: 18, design: .monospaced)).tracking(0.6)
        .modifier(CapsizeTrim(size: 18, lineHeight: 27))
    } else if node is ThematicBreak {
      EmptyView()
    } else {
      AnyView(NFTMarkdownBlocks(nodes: Array(node.children), spacing: 19))
    }
  }

  private func inline(_ text: String) -> SwiftUI.Text {
    SwiftUI.Text((try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)).tracking(0.6)
  }
}

private struct ENSInfoSkeleton: View {
  let width: CGFloat
  @State private var phase: CGFloat = -1.5

  var body: some View {
    ZStack {
      RColor.Legacy.blueGreyDark.opacity(0.04)
      LinearGradient(colors: [.clear, RColor.Legacy.blueGreyDark.opacity(0.06), .clear], startPoint: .trailing, endPoint: .leading)
        .offset(x: phase * width)
    }
    .frame(width: width, height: 24)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .onAppear {
      withAnimation(.timingCurve(0.76, 0, 0.24, 1, duration: 2.5).repeatForever(autoreverses: false)) {
        phase = 1.5
      }
    }
  }
}

private struct NFTExpandedMedia: View {
  let token: UniqueToken
  let imageURLs: NFTImageURLs
  let imageColor: Color
  @Environment(\.colorScheme) private var colorScheme
  @State private var gif: UIImage?
  @State private var loading = true
  private var animatedURL: URL? { token.images.animatedUrl.flatMap(URL.init(string:)) }
  private var imageURI: String? { imageURLs.highRes ?? imageURLs.lowRes }
  private var isGIF: Bool {
    (token.images.animatedMimeType ?? token.images.mimeType ?? "").lowercased().contains("gif") || (token.images.animatedUrl ?? imageURI ?? "").lowercased().contains(".gif")
  }
  private var background: Color {
    token.backgroundColor.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }
      .map(Color.init(hex:)) ?? imageColor
  }
  private var fallbackTextColor: Color {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    UIColor(background).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    func linear(_ value: CGFloat) -> CGFloat {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    let light = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) > 0.5
    if colorScheme == .dark {
      return light ? RColor.Wallet.white25 : RColor.Legacy.blueGreyDark.opacity(0.25)
    }
    return light ? RColor.Legacy.blueGreyDark.opacity(0.5) : Color.white
  }
  private var fallbackName: String {
    if let name = token.name, !name.isEmpty { return name }
    if let collection = token.collectionName, !collection.isEmpty { return "\(collection) #\(token.uniqueId)" }
    return "\(token.contractAddress ?? "")_\(token.tokenId)"
  }

  private var stillImage: some View {
    ZStack {
      background
      NFTArtworkImage(uri: imageURI) { image in
        image.resizable().scaledToFit()
      } placeholder: { failed in
        if let lowRes = imageURLs.lowRes, lowRes != imageURI {
          NFTArtworkImage(uri: lowRes) { $0.resizable().scaledToFit() } placeholder: { lowFailed in
            if failed && lowFailed { RText(fallbackName, .sub15, color: fallbackTextColor, align: .center) }
          }
        } else if failed {
          RText(fallbackName, .sub15, color: fallbackTextColor, align: .center)
        }
      }
    }
  }
  var body: some View {
    ZStack {
      RColor.fill
      if let url = animatedURL, let mime = token.images.animatedMimeType?.lowercased(), mime.contains("video") || mime.contains("model") {
        if mime.contains("video") {
          NFTLoopingVideo(url: url, loading: $loading)
        } else {
          NFTModelViewer(url: url, loading: $loading)
        }
        if loading {
          NFTArtworkImage(uri: imageURI) { $0.resizable().scaledToFill() } placeholder: { _ in Color.clear }
          VStack {
            Spacer()
            HStack { Spacer(); ProgressView().tint(.white).padding(10) }
          }
        }
      } else if let gif {
        NFTAnimatedImage(image: gif)
      } else {
        stillImage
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
  @Binding var loading: Bool
  final class Coordinator {
    let player = AVQueuePlayer()
    var looper: AVPlayerLooper?
    var observation: NSKeyValueObservation?
  }
  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> VideoView {
    let view = VideoView()
    let item = AVPlayerItem(url: url)
    let loading = $loading
    context.coordinator.player.isMuted = true
    context.coordinator.looper = AVPlayerLooper(player: context.coordinator.player, templateItem: item)
    view.playerLayer.player = context.coordinator.player
    view.playerLayer.videoGravity = .resizeAspectFill
    context.coordinator.observation = view.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
      if layer.isReadyForDisplay { DispatchQueue.main.async { withAnimation(.easeInOut(duration: 0.225)) { loading.wrappedValue = false } } }
    }
    context.coordinator.player.play()
    return view
  }
  func updateUIView(_ view: VideoView, context: Context) {}
  static func dismantleUIView(_ view: VideoView, coordinator: Coordinator) { coordinator.player.pause(); coordinator.looper = nil; coordinator.observation = nil }
  final class VideoView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
  }
}

private struct NFTModelViewer: UIViewRepresentable {
  let url: URL
  @Binding var loading: Bool

  final class Coordinator: NSObject, WKScriptMessageHandler {
    var loading: Binding<Bool>
    var progress = 0.0
    var visible = false
    init(loading: Binding<Bool>) { self.loading = loading }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
      guard let data = (message.body as? String)?.data(using: .utf8),
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let type = object["type"] as? String else { return }
      if type == "progress", let value = object["payload"] as? Double { progress = value }
      if type == "model-visibility", let value = object["payload"] as? Bool { visible = value }
      withAnimation(.easeInOut(duration: 0.12)) { loading.wrappedValue = !(visible && progress == 1) }
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator(loading: $loading) }
  func makeUIView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.userContentController.add(context.coordinator, name: "model")
    let view = WKWebView(frame: .zero, configuration: config)
    view.isOpaque = false
    view.backgroundColor = .clear
    view.scrollView.isScrollEnabled = false
    let json = (try? JSONSerialization.data(withJSONObject: url.absoluteString, options: .fragmentsAllowed))
      .flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    view.loadHTMLString("""
      <!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
      <script type="module" src="https://unpkg.com/@google/model-viewer@0.6.0/dist/model-viewer.js"></script>
      <script nomodule src="https://unpkg.com/@google/model-viewer@0.6.0/dist/model-viewer-legacy.js"></script>
      <title>GLBModelViewer</title><style>
      * { margin:0; padding:0; } html, body { height:100%; width:100%; }
      model-viewer { width:100%; height:100%; }</style></head><body>
      <model-viewer src=\(json) alt="" auto-rotate camera-controls autoplay shadow-intensity="1">
      <div slot="progress-bar"></div></model-viewer><script>
      function send(type,payload) { window.webkit.messageHandlers.model.postMessage(JSON.stringify({type:type,payload:payload})); }
      var modelViewer = document.querySelector("model-viewer");
      modelViewer.addEventListener("progress", function(e) { send("progress",e.detail.totalProgress); });
      modelViewer.addEventListener("model-visibility", function(e) { send("model-visibility",!!e.detail.visible); });
      </script></body></html>
      """, baseURL: nil)
    return view
  }
  func updateUIView(_ view: WKWebView, context: Context) {}
  static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
    view.configuration.userContentController.removeScriptMessageHandler(forName: "model")
    view.stopLoading()
  }
}
