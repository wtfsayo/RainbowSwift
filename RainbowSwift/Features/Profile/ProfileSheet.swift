// Port of src/screens/ProfileSheet.tsx
// ProfileSheetHeader: cover 126; avatar 70, overlaps cover 38; horizontal inset 19.
// Header stack 18; name / description / record tags stack 19; tags height 30, gap 10.
// Profile list: five 30pt skeleton rows, 15pt spacing; loaded coin rows height 59.
// Preview omits the separator, asset list, and image zoom.
import SwiftUI
import UIKit

struct ProfileSheet: View {
  let addressOrName: String
  var isPreview = false

  @Environment(AppRouter.self) private var router
  @Environment(\.openURL) private var openURL
  @State private var name: String?
  @State private var address: String?
  @State private var records: [String: String] = [:]
  @State private var loading = true
  @State private var error: String?
  @State private var assets: [WalletAsset]?
  @State private var assetError: String?
  @State private var selectedAsset: WalletAsset?
  @State private var zoomedImage: ProfileZoomImage?
  @State private var sendAfterAssetDismissal = false

  private static let keys = ["avatar", "header", "description", "name", "me.rainbow.displayName", "url", "com.twitter", "email", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit", "notice", "keywords"]
  private static let tags = Array(keys.dropFirst(3))

  private var accent: Color {
    guard let address else { return RColor.Legacy.appleBlue }
    return RColor.avatarPalette[AccountProfile.addressHashedColorIndex(address)]
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        ZStack {
          RadialGradient(colors: [accent, accent.opacity(0.376)], center: .bottomLeading, startRadius: 0, endRadius: 400)
          if loading {
            Skeleton { Rectangle() }
          } else if let url = imageURL(records["header"]) {
            imageButton(url: url, circular: false)
          }
        }
        .frame(height: 126).clipped()
        HStack {
          ZStack {
            Circle().fill(accent)
            if loading {
              Skeleton { Circle() }
            } else if let url = imageURL(records["avatar"]) {
              imageButton(url: url, circular: true)
                .clipShape(Circle())
            } else if let address {
              Text(AccountProfile.addressHashedEmoji(address)).font(.system(size: 35))
            }
          }
          .frame(width: 70, height: 70)
          .overlay(Circle().stroke(RColor.surfacePrimary, lineWidth: 4))
          Spacer()
        }
        .padding(.horizontal, 19).padding(.top, -38)
        VStack(alignment: .leading, spacing: 19) {
          RText(name ?? addressOrName, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), color: RColor.Legacy.sky)
          if let description = records["description"] {
            RText(description, RainbowType(size: 15, lineHeight: 21, tracking: 0.6, weight: .medium), color: RColor.secondary80)
          }
          if loading {
            Skeleton {
              HStack(spacing: 10) {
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
              }
            }
          }
          if !isPreview { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
        }
        .padding(.horizontal, 19).padding(.top, 18)
        if !isPreview {
          if let assets {
            ForEach(assets) { asset in
              BalanceCoinRow(asset: asset) { selectedAsset = asset }
                .frame(height: 59)
            }
          } else if let assetError {
            RText(assetError, .caption13, color: RColor.negative)
              .padding(.horizontal, 19).padding(.top, 19)
          } else if address != nil || loading {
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
    .background(RColor.surfacePrimary)
    .task(id: addressOrName) { await load() }
    .sheet(item: $selectedAsset, onDismiss: {
      if sendAfterAssetDismissal {
        sendAfterAssetDismissal = false
        router.present(.send)
      }
    }) { asset in
      ExpandedAssetSheet(asset: asset) {
        sendAfterAssetDismissal = true
        selectedAsset = nil
      }
    }
    .fullScreenCover(item: $zoomedImage) { image in
      ProfileImageZoom(url: image.url)
    }
  }

  @ViewBuilder
  private func imageButton(url: URL, circular: Bool) -> some View {
    let image = AsyncImage(url: url) { image in
      image.resizable().scaledToFill()
    } placeholder: { Color.clear }
    if isPreview {
      image
    } else {
      Button { zoomedImage = ProfileZoomImage(url: url) } label: { image }
        .buttonStyle(.plain)
        .accessibilityLabel(circular ? "View profile picture" : "View cover image")
    }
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
    let display: String = {
      if key == "url", let host = url?.host { return host.replacingOccurrences(of: "www.", with: "") }
      if value.hasPrefix("http"), let path = url?.path, path.count > 1 { return String(path.dropFirst()) }
      if ["com.discord", "com.github", "com.reddit", "com.instagram", "com.snapchat", "org.telegram", "com.twitter"].contains(key) {
        return value.replacingOccurrences(of: "@", with: "")
      }
      return value
    }()
    return RText(display, .deprecated14, color: RColor.Legacy.appleBlue)
      .padding(.horizontal, 10).frame(height: 30)
      .background(LinearGradient(colors: [RColor.Legacy.appleBlue.opacity(0), RColor.Legacy.appleBlue.opacity(0.15)], startPoint: .leading, endPoint: .trailing), in: Capsule())
      .contextMenu {
        if let url {
          Button("Open URL", systemImage: "arrow.up.forward.app") { openURL(url) }
        }
        Button("Copy", systemImage: "square.on.square") { UIPasteboard.general.string = value }
      }
  }

  private func imageURL(_ value: String?) -> URL? {
    guard let value else { return nil }
    if value.hasPrefix("ipfs://") { return URL(string: "https://cloudflare-ipfs.com/ipfs/" + value.dropFirst(7)) }
    if value.hasPrefix("ipns://") { return URL(string: "https://cloudflare-ipfs.com/ipns/" + value.dropFirst(7)) }
    if value.hasPrefix("/ipfs/") || value.hasPrefix("/ipns/") {
      return URL(string: "https://cloudflare-ipfs.com" + value)
    }
    guard let url = URL(string: value), url.scheme == "https" || url.scheme == "http" else { return nil }
    return url
  }

  private func load() async {
    loading = true
    error = nil
    records = [:]
    assets = nil
    assetError = nil
    name = nil
    address = nil
    do {
      let resolver = EnsResolver()
      if AddressValidation.isValidAddress(addressOrName) {
        address = addressOrName
        name = try await resolver.name(forAddress: addressOrName)
      } else {
        name = addressOrName
        address = try await resolver.address(forName: addressOrName)
      }
      if let name {
        try await withThrowingTaskGroup(of: (String, String?).self) { group in
          for key in Self.keys {
            group.addTask { (key, try await resolver.text(forName: name, key: key)) }
          }
          for try await (key, value) in group { records[key] = value }
        }
      }
      if !isPreview, let address {
        do {
          let networks = try await BackendNetworksClient().fetchNetworks()
          if let fetched = try await PlatformClient().fetchUserAssets(address: address, currency: "usd", chainIds: networks.map(\.id)) {
            let indexed = Dictionary(networks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            assets = fetched.map { WalletAsset($0, networks: indexed) }
          }
        } catch {
          assetError = error.localizedDescription
        }
      }
    } catch {
      self.error = error.localizedDescription
    }
    loading = false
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
