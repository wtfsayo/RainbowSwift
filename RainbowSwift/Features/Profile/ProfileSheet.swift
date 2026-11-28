// Port of src/screens/ProfileSheet.tsx
// ProfileSheetHeader: cover 126; avatar 70, overlaps cover 38; horizontal inset 19.
// Header stack 18; name / description / record tags stack 19; tags height 30, gap 10.
// Profile list: five 30pt skeleton rows, 15pt spacing; loaded NFT family rows and cards.
// Action row: 36pt round buttons, gap 8; record tags: 30pt capsules, icon 17, gap 6.
// First transaction: Etherscan ascending first transaction; "Since MMM yyyy" grey tag.
// Preview omits the separator, asset list, and image zoom.
import SwiftUI
import UIKit

struct ProfileSheet: View {
  let addressOrName: String
  var isPreview = false

  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @AppStorage("experimental.ENS Profiles") private var profilesEnabled = true
  @State private var linkedProfile: String?
  @State private var name: String?
  @State private var address: String?
  @State private var records: [String: String] = [:]
  @State private var loading = true
  @State private var error: String?
  @State private var nftStore = NFTStore()
  @State private var nftLoaded = false
  @State private var zoomedImage: ProfileZoomImage?
  @State private var selectedNFT: UniqueToken?
  @State private var dominantColor: Color?
  @State private var firstTransaction: Date?
  @State private var actionError: String?
  @State private var editingProfile = false
  @State private var avatarURL: URL?
  @State private var headerURL: URL?
  @State private var contacts = ContactsStore.shared
  @State private var showingContactEditor = false
  @State private var removingContact: Contact?
  @State private var emptyAddressWatching = false

  private var profileTarget: String { addressOrName }
  private var headerAddress: String? { profilesEnabled ? address : nil }

  private func descriptionText(_ description: String) -> AttributedString {
    var result = AttributedString(description)
    let regex = try! NSRegularExpression(pattern: "[^\\s]+\\.(eth|com|net|xyz|org|co|us|me)")
    for match in regex.matches(in: description, range: NSRange(description.startIndex..., in: description)) {
      guard let range = Range(match.range, in: description),
            let start = AttributedString.Index(range.lowerBound, within: result),
            let end = AttributedString.Index(range.upperBound, within: result) else { continue }
      let value = String(description[range])
      var components = URLComponents()
      components.scheme = "rainbow-profile-link"
      components.host = "link"
      components.queryItems = [URLQueryItem(name: "value", value: value)]
      result[start..<end].link = components.url
      result[start..<end].font = RainbowType(size: 16, lineHeight: 22, tracking: 0.6, weight: .regular).font
    }
    return result
  }

  private var ownedWallet: Account? {
    app.wallets.first { !$0.isReadOnly && $0.address.caseInsensitiveCompare(headerAddress ?? "") == .orderedSame }
  }
  private var watchedWallet: Account? {
    app.wallets.first { $0.isReadOnly && $0.address.caseInsensitiveCompare(headerAddress ?? "") == .orderedSame }
  }
  private var showHeaderLoading: Bool { loading || (!isPreview && error == nil && !nftLoaded) }

  private var contactDeletionName: String {
    guard let contact = removingContact else { return "" }
    var nickname = contact.nickname
    if let first = nickname.first, (first.unicodeScalars.contains(where: { scalar in
      switch scalar.value {
      case 0x10000...0x10FFFF, 0x2700...0x27BF, 0x2600...0x26FF,
           0x2190...0x21FF, 0x25AA...0x25AB, 0x25FB...0x25FE,
           0x23E9...0x23F3, 0x23F8...0x23FA,
           0x3299, 0x3297, 0x303D, 0x3030, 0x24C2, 0x203C, 0x2049,
           0x25B6, 0x25C0, 0x00A9, 0x00AE, 0x2122, 0x2139,
           0x2B05, 0x2B06, 0x2B07, 0x2B1B, 0x2B1C, 0x2B50, 0x2B55,
           0x231A, 0x231B, 0x2328, 0x23CF, 0x2934, 0x2935:
        return true
      default:
        return false
      }
    }) || String(first).range(of: "[#-9]\u{FE0F}?\u{20E3}", options: .regularExpression) != nil) {
      nickname = String(nickname.dropFirst(2))
    }
    return nickname.isEmpty ? contact.address : nickname
  }

  private static let keys = ["avatar", "header", "description", "name", "me.rainbow.displayName", "url", "com.twitter", "email", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit", "notice", "keywords"]
  private static let tags = ["name", "me.rainbow.displayName", "url", "com.twitter", "email", "com.instagram", "com.discord", "com.github", "BTC", "com.snapchat", "org.telegram", "com.reddit", "notice", "keywords", "LTC", "DOGE"]

  private var accent: Color {
    if showHeaderLoading { return RColor.separator }
    guard let address else { return RColor.Legacy.appleBlue }
    return dominantColor ?? RColor.avatarPalette[AccountProfile.addressHashedColorIndex(address)]
  }

  var body: some View {
    if let linkedProfile {
      ProfileSheet(addressOrName: linkedProfile)
    } else {
      profileContent
    }
  }

  private var profileContent: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        ZStack {
          RadialGradient(colors: [accent, accent.opacity(0.376)], center: .bottomLeading, startRadius: 0, endRadius: 400)
          if showHeaderLoading {
            Skeleton { Rectangle() }
          } else if let url = headerURL {
            imageButton(url: url, circular: false)
          }
        }
        .frame(height: 126).clipped()
        HStack {
          ZStack {
            Circle().fill(accent)
            if showHeaderLoading {
              Skeleton { Circle() }
            } else if let url = avatarURL {
              imageButton(url: url, circular: true)
                .clipShape(Circle())
            } else if let headerAddress {
              Text(AccountProfile.addressHashedEmoji(headerAddress)).font(.system(size: 35))
            }
          }
          .frame(width: 70, height: 70)
          .overlay(Circle().stroke(RColor.surfacePrimary, lineWidth: 4))
          Spacer()
          if !showHeaderLoading { actionButtons }
        }
        .padding(.horizontal, 19).padding(.top, -38)
        VStack(alignment: .leading, spacing: 19) {
          RText(name ?? profileTarget, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), token: .primary)
          if let description = records["description"] {
            Text(descriptionText(description))
              .font(RainbowType(size: 15, lineHeight: 21, tracking: 0.6, weight: .medium).font)
              .tracking(0.6)
              .foregroundStyle(RColor.secondary80)
              .tint(accent)
              .environment(\.openURL, OpenURLAction { url in
                guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                      let value = components.queryItems?.first(where: { $0.name == "value" })?.value else { return .discarded }
                if value.range(of: "[^\\s]+.eth", options: .regularExpression) != nil {
                  linkedProfile = value
                } else if let target = URL(string: (value.contains("https") ? "" : "https://") + value) {
                  openURL(target)
                }
                return .handled
              })
          }
          if showHeaderLoading {
            Skeleton {
              HStack(spacing: 10) {
                Capsule().frame(width: 140, height: 30)
                Capsule().frame(width: 140, height: 30)
                Capsule().frame(width: 140, height: 30)
                Capsule().frame(width: 140, height: 30)
              }
            }
            .frame(height: 30)
          } else if let error {
            RText(error, .caption13, color: RColor.negative)
          } else {
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 10) {
                ForEach(Self.tags, id: \.self) { key in
                  if let value = records[key], !(key == "me.rainbow.displayName" && records["name"] != nil) {
                    recordTag(key: key, value: value)
                  }
                }
                if let firstTransaction {
                  HStack(spacing: 6) {
                    RText("􀉉", .deprecated14, weight: .bold, token: .secondary80)
                    RText(L.t("profiles.records.since") + " " + firstTransaction.formatted(.dateTime.month(.abbreviated).year()), .deprecated14, token: .secondary80)
                  }
                  .padding(.horizontal, 10).frame(height: 30)
                  .background(LinearGradient(colors: [RColor.Legacy.blueGreyDark.opacity(0.02), RColor.Legacy.blueGreyDark.opacity(0.06)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                }
              }
            }
          }
          if !isPreview { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
        }
        .padding(.horizontal, 19).padding(.top, 18)
        if !isPreview {
          if nftLoaded, let address {
            NFTFamilies(store: nftStore, address: address, onSelect: nil)
          } else if error == nil {
            Skeleton {
              VStack(alignment: .leading, spacing: 15) {
                ForEach(0..<5, id: \.self) { _ in
                  HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 15).frame(width: 30, height: 30)
                    RoundedRectangle(cornerRadius: 15).frame(width: 200, height: 20)
                  }
                }
              }
              .padding(.horizontal, 19)
            }
            .frame(height: 210).padding(.top, 19)
          }
        }
      }
    }
    .rainbowAccentColor(accent)
    .rainbowBackground(.body)
    .alert("Unable to update wallet", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
      Button("OK", role: .cancel) { actionError = nil }
    } message: { Text(actionError ?? "") }
    .task(id: "\(profileTarget)|\(profilesEnabled)") { await load() }
    .fullScreenCover(item: $zoomedImage) { image in
      ProfileImageZoom(url: image.url)
    }
    .panModalSheet(item: $selectedNFT, longFormHeight: .full, topOffset: 0, cornerRadius: 30,
                   backdropOpacity: 1, background: .clear, showsHandle: false,
                   transitionDuration: 0.28, springDamping: 1) { token in
      if let address { UniqueTokenExpandedSheet(token: token, ownerAddress: address, store: nftStore, presentingColorScheme: colorScheme) }
    }
    .sheet(isPresented: $editingProfile, onDismiss: { Task { await load() } }) {
      if let name { RegisterENSFlow(editing: name) }
    }
    .accessibilityHidden(showingContactEditor)
    .overlay {
      if showingContactEditor {
        ZStack {
          Color.black.opacity(0.7).ignoresSafeArea()
            .onTapGesture { showingContactEditor = false }
          ContactProfileSheet(address: headerAddress ?? "", ens: name, store: contacts, initialAvatarURL: avatarURL) { _ in
            showingContactEditor = false
          }
          .frame(maxWidth: UIScreen.main.bounds.width - 110)
          .clipShape(RoundedRectangle(cornerRadius: 20))
          .padding(.top, 60)
        }
      }
    }
    .confirmationDialog(
      "Are you sure you want to delete \"\(contactDeletionName)\" from your contacts?",
      isPresented: Binding(get: { removingContact != nil }, set: { if !$0 { removingContact = nil } }),
      titleVisibility: .visible
    ) {
      Button(L.t("contacts.options.delete"), role: .destructive) {
        if let contact = removingContact { contacts.remove(address: contact.address) }
        removingContact = nil
      }
      Button(L.t("contacts.options.cancel"), role: .cancel) { removingContact = nil }
    }
  }

  private var actionButtons: some View {
    HStack(spacing: 8) {
      Menu {
        if let wallet = watchedWallet {
          Button(L.t("profiles.details.open_wallet"), systemImage: "iphone.and.arrow.forward") {
            app.select(wallet)
            router.selectedTab = .wallet
            app.dismissModalsToWallet += 1
            dismiss()
          }
        }
        Button(L.t("profiles.details.copy_address"), systemImage: "square.on.square") { UIPasteboard.general.string = headerAddress ?? "" }
        if let address = headerAddress, let contact = contacts.contact(for: address) {
          Button(L.t("profiles.details.remove_from_contacts"), systemImage: "person.crop.circle.badge.minus") {
            removingContact = contact
          }
        } else {
          Button(L.t("profiles.details.add_to_contacts"), systemImage: "person.crop.circle.badge.plus") {
            showingContactEditor = true
          }
        }
        Button(L.t("profiles.details.view_on_etherscan"), systemImage: "link") {
          if let address = headerAddress, !address.isEmpty,
             let url = URL(string: "https://etherscan.io/address/\(address)") {
            openURL(url)
          }
        }
        if let url = URL(string: "https://rainbow.me/\(name ?? profileTarget)") {
          ShareLink(item: url) { Label(L.t("profiles.details.share"), systemImage: "square.and.arrow.up") }
        }
      } label: {
        HStack(spacing: 2.25) {
          ForEach(0..<3) { _ in Circle().rainbowForeground(.secondary80).frame(width: 4, height: 4) }
        }
        .frame(width: 36, height: 36)
        .rainbowBackground(.body, in: Circle())
        .overlay(Circle().strokeBorder(lineWidth: 1.5).rainbowForeground(.divider100))
      }
      if let wallet = ownedWallet {
        Button {
          if let name {
            app.select(wallet)
            editingProfile = true
          }
        } label: {
          RText(L.t("profiles.actions.edit_profile"), RainbowType(size: 15, lineHeight: 21, tracking: 0.6, weight: .heavy), token: .secondary80)
            .padding(.horizontal, 11.25).frame(height: 36)
            .overlay(Capsule().stroke(RColor.separator, lineWidth: 1.5))
        }
        .buttonStyle(.pressAnimation())
      } else {
        if watchedWallet != nil || emptyAddressWatching {
          Menu {
            Button(L.t("profiles.actions.unwatch_ens", ["ensName": name ?? profileTarget]), role: .destructive) {
              if let wallet = watchedWallet {
                do { try app.remove(wallet) } catch { actionError = error.localizedDescription }
              } else {
                emptyAddressWatching = false
              }
            }
          } label: {
            RText(L.t("profiles.actions.watching"), RainbowType(size: 15, lineHeight: 21, tracking: 0.6, weight: .heavy), token: .secondary80)
              .padding(.horizontal, 11.25).frame(height: 36)
              .overlay(Capsule().stroke(RColor.separator, lineWidth: 1.5))
          }
        } else {
          Button {
            guard let address = headerAddress, !address.isEmpty else {
              emptyAddressWatching = true
              return
            }
            let selected = app.account
            app.watch(address: address, name: name)
            if let selected { app.select(selected) }
          } label: {
            RText("＋ " + L.t("profiles.actions.watch"), RainbowType(size: 15, lineHeight: 21, tracking: 0.6, weight: .heavy), token: .primary)
              .padding(.horizontal, 12).frame(height: 36)
              .rainbowBackground(.action, in: Capsule())
          }
          .buttonStyle(.pressAnimation())
        }
        if app.account?.isReadOnly == false {
          Button {
            router.presentSend(SendPrefill(recipient: profileTarget))
          } label: {
            RText("􀈠", RainbowType(size: 15, lineHeight: 21, tracking: 0, weight: .heavy), token: .primary)
              .frame(width: 36, height: 36)
              .rainbowBackground(.action, in: Circle())
          }
          .buttonStyle(.pressAnimation())
          .accessibilityLabel("Send")
        }
      }
    }
    .padding(.trailing, -4)
    .padding(.top, 34)
  }


  @ViewBuilder
  private func imageButton(url: URL, circular: Bool) -> some View {
    let image = AsyncImage(url: url) { image in
      image.resizable().scaledToFill()
    } placeholder: { Color.clear }
    if let token = nftForRecord(records[circular ? "avatar" : "header"]) {
      Button { selectedNFT = token } label: { image }
        .buttonStyle(.plain)
        .accessibilityLabel(circular ? "View profile picture NFT" : "View cover image NFT")
    } else if !isPreview {
      Button { zoomedImage = ProfileZoomImage(url: url) } label: { image }
        .buttonStyle(.plain)
        .accessibilityLabel(circular ? "View profile picture" : "View cover image")
    } else {
      image
    }
  }

  private func nftForRecord(_ record: String?) -> UniqueToken? {
    guard let record, ENSNFTRecord.isRecord(record) else { return nil }
    let parts = record.replacingOccurrences(of: "eip155:1/", with: "").split(whereSeparator: { $0 == ":" || $0 == "/" })
    guard parts.count >= 3 else { return nil }
    return nftStore.tokens.values.lazy.flatMap { $0 }.first {
      $0.contractAddress?.caseInsensitiveCompare(String(parts[1])) == .orderedSame &&
      $0.tokenId.caseInsensitiveCompare(String(parts[2])) == .orderedSame
    }
  }

  private func loadImageNFTs() async {
    let contracts = Set(["avatar", "header"].compactMap { key -> String? in
      guard let record = records[key], ENSNFTRecord.isRecord(record) else { return nil }
      let parts = record.replacingOccurrences(of: "eip155:1/", with: "").split(whereSeparator: { $0 == ":" || $0 == "/" })
      return parts.count >= 3 ? String(parts[1]).lowercased() : nil
    })
    guard !contracts.isEmpty else { return }
    while !Task.isCancelled {
      for collection in nftStore.collections where contracts.contains(where: { collection.id.lowercased().contains($0) }) {
        await nftStore.loadCollection(id: collection.id)
      }
      guard let cursor = nftStore.nextPageKey, nftStore.error == nil else { break }
      await nftStore.loadNextPage()
      if nftStore.nextPageKey == cursor { break }
    }
  }

  private func loadPreviewNFTs() async {
    guard isPreview, let address else { return }
    await nftStore.load(address: address)
    await loadImageNFTs()
    nftLoaded = true
  }

  private func recordURL(key: String, value: String) -> URL? {
    let links = [
      "com.twitter": "https://x.com/", "com.github": "https://github.com/",
      "com.instagram": "https://instagram.com/", "com.reddit": "https://reddit.com/",
      "org.telegram": "https://t.me/"
    ]
    if value.hasPrefix("https://") || value.hasPrefix("http://") { return URL(string: value) }
    if key == "url" { return URL(string: "https://" + value) }
    if let prefix = links[key] { return URL(string: prefix + value.replacingOccurrences(of: "@", with: "")) }
    return nil
  }

  private func recordTag(key: String, value: String) -> some View {
    let url = recordURL(key: key, value: value)
    let labels = [
      "url": "website", "com.twitter": "twitter", "com.github": "github",
      "com.instagram": "instagram", "com.reddit": "reddit", "org.telegram": "telegram"
    ]
    let platform = value.hasPrefix("http") ? "Web" : L.t("profiles.create.\(labels[key] ?? key)")
    let display: String = {
      if key == "url", let host = url?.host { return host.replacingOccurrences(of: "www.", with: "") }
      if value.hasPrefix("http"), let path = url?.path, path.count > 1 { return String(path.dropFirst()) }
      if ["BTC", "LTC", "DOGE"].contains(key), value.count > 8 {
        return String(value.prefix(4)) + "…" + String(value.suffix(4))
      }
      if ["com.discord", "com.github", "com.reddit", "com.instagram", "com.snapchat", "org.telegram", "com.twitter"].contains(key) {
        return value.replacingOccurrences(of: "@", with: "")
      }
      return value
    }()
    return HStack(spacing: 6) {
      if key == "url" { RText("􀤆", .deprecated14, weight: .bold, token: .action) }
      if key == "email" { RText("􀍕", .deprecated14, weight: .bold, token: .action) }
      if let icon = [
        "com.twitter": "X", "com.github": "GitHub", "com.instagram": "Instagram",
        "com.snapchat": "Snapchat", "com.discord": "Discord", "com.reddit": "Reddit",
        "org.telegram": "Telegram", "BTC": "BTC", "LTC": "LTC", "DOGE": "DOGE"
      ][key] {
        Image("ENSRecord\(icon)").renderingMode(.template).resizable().scaledToFit()
          .frame(width: 17, height: 17).accessibilityHidden(true)
      }
      RText(display, .deprecated14, token: .action)
    }
      .rainbowForeground(.action)
      .padding(.horizontal, 10).frame(height: 30)
      .background(LinearGradient(colors: [RColor.Legacy.appleBlue.opacity(0.02), RColor.Legacy.appleBlue.opacity(0.06)], startPoint: .leading, endPoint: .trailing), in: Capsule())
      .contextMenu {
        if let url {
          Button(L.t("expanded_state.unique_expanded.view_on_platform", ["platform": platform]), systemImage: "arrow.up.forward.app") { openURL(url) }
        }
        Button(L.t("expanded_state.unique_expanded.copy"), systemImage: "square.on.square") { UIPasteboard.general.string = value }
      }
  }

  private func load() async {
    loading = true
    error = nil
    records = [:]
    nftLoaded = false
    name = nil
    address = nil
    dominantColor = nil
    firstTransaction = nil
    avatarURL = nil
    headerURL = nil
    do {
      let resolver = EnsResolver()
      if AddressValidation.isValidAddress(profileTarget) {
        address = profileTarget
        if profilesEnabled { name = try await resolver.name(forAddress: profileTarget) }
      } else {
        if profilesEnabled { name = profileTarget }
        address = try await resolver.address(forName: profileTarget)
      }
      async let screenColor: Color? = screenAvatarColor(resolver: resolver)
      if !profilesEnabled {
        if isPreview { loading = false }
        if !isPreview {
          if let address { await nftStore.load(address: address) }
          nftLoaded = true
        }
        dominantColor = await screenColor
        loading = false
        return
      }
      if let name {
        try await withThrowingTaskGroup(of: (String, String?).self) { group in
          for key in Self.keys {
            group.addTask { (key, try await resolver.text(forName: name, key: key)) }
          }
          for key in ["BTC", "LTC", "DOGE"] {
            group.addTask { (key, try? await resolver.coinAddress(forName: name, key: key)) }
          }
          group.addTask { ("contenthash", try? await resolver.contenthash(forName: name)) }
          for try await (key, value) in group { records[key] = value }
        }
      }
      if address != nil {
        if let avatar = records["avatar"] { avatarURL = try? await resolver.imageURL(record: avatar) }
        if let header = records["header"] { headerURL = try? await resolver.imageURL(record: header) }
      }
      if isPreview { loading = false }
      async let previewNFTs: Void = loadPreviewNFTs()
      dominantColor = await screenColor
      if let address {
        firstTransaction = await fetchFirstTransaction(address: address)
      }
      if !isPreview, let address {
        await nftStore.load(address: address)
        await loadImageNFTs()
        nftLoaded = true
      }
      await previewNFTs
    } catch {
      self.error = error.localizedDescription
    }
    loading = false
  }

  private func screenAvatarColor(resolver: EnsResolver) async -> Color? {
    guard address != nil,
          let record = try? await resolver.text(forName: profileTarget, key: "avatar"),
          let url = try? await resolver.imageURL(record: record) else { return nil }
    return await AssetColor.dominantColor(imageURL: url)
  }

  private func fetchFirstTransaction(address: String) async -> Date? {
    var components = URLComponents(string: "https://api.etherscan.io/api")
    components?.queryItems = [
      URLQueryItem(name: "module", value: "account"),
      URLQueryItem(name: "action", value: "txlist"),
      URLQueryItem(name: "address", value: address),
      URLQueryItem(name: "startblock", value: "0"),
      URLQueryItem(name: "endblock", value: "99999999"),
      URLQueryItem(name: "sort", value: "asc"),
      URLQueryItem(name: "page", value: "1"),
      URLQueryItem(name: "offset", value: "1")
    ]
    guard let url = components?.url,
          let (data, _) = try? await URLSession.shared.data(from: url),
          let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let transactions = response["result"] as? [[String: Any]],
          let timestamp = transactions.first?["timeStamp"] as? String,
          let seconds = TimeInterval(timestamp) else { return nil }
    return Date(timeIntervalSince1970: seconds)
  }
}

private struct ProfileZoomImage: Identifiable {
  let id = UUID()
  let url: URL
}

private struct ProfileImageZoom: View {
  let url: URL
  @Environment(\.dismiss) private var dismiss
  @State private var scale: CGFloat = 1

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.black.ignoresSafeArea()
      AsyncImage(url: url) { image in
        image.resizable().scaledToFit()
          .scaleEffect(scale)
          .gesture(MagnifyGesture().onChanged { scale = max(1, $0.magnification) })
      } placeholder: { ProgressView() }
      Button { dismiss() } label: {
        Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white)
      }
      .padding(20)
      .accessibilityLabel("Close")
    }
  }
}
