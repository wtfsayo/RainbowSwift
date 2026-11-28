// Port of src/features/dapp-browser/components/Homepage.tsx
// Homepage.tsx:55-73,75-96,118-168,274-295,381-425,453-520.
// Homepage.tsx:128-130,235-236,279-280,356-377,432-447,561-564.
// Homepage sections use 24pt insets; trending cards bleed to the screen edge.
import SwiftUI
import UniformTypeIdentifiers

struct BrowserHomepage: View {
  let store: BrowserStore
  @Environment(\.colorScheme) private var colorScheme
  @State private var draggedSite: BrowserSite?

  var body: some View {
    GeometryReader { geometry in
      let width = max(1, (geometry.size.width - 60) / 2)
      ScrollView {
        VStack(alignment: .leading, spacing: 44) {
          if !store.trending.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
              sectionTitle(L.t("dapp_browser.homepage.trending"), icon: "􀙭", color: .red50)
              cards(store.trending, width: width, recent: false)
            }
          }
          VStack(alignment: .leading, spacing: 20) {
            sectionTitle(L.t("dapp_browser.homepage.favorites"), icon: "􀋃", color: .yellow50)
            if store.favorites.isEmpty {
              HStack {
                ForEach(0..<4, id: \.self) { index in
                  if index > 0 { Spacer(minLength: 0) }
                  RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(RColor.fillTertiary.opacity(colorScheme == .dark ? 0.6 : 0.5))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(colorScheme == .dark ? Color.white.opacity(0.024) : Color.black.opacity(0.01), lineWidth: 1))
                    .frame(width: 64, height: 64)
                }
              }
            } else {
              LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: max(0, (geometry.size.width - 48 - 4 * 64) / 3)), count: 4), alignment: .leading, spacing: 16) {
                ForEach(store.favorites) { site in
                  Button { store.open(site.url) } label: {
                    VStack(spacing: 0) {
                      siteIcon(site, size: 64)
                      RText(site.name, .caption13, weight: .bold, token: .labelSecondary, numberOfLines: 1, align: .center)
                        .frame(width: 88)
                        .padding(.top, 10)
                    }
                    .frame(width: 64)
                  }
                  .buttonStyle(.pressAnimation(scaleTo: 0.94))
                  .onDrag {
                    draggedSite = site
                    return NSItemProvider(object: site.url as NSString)
                  }
                  .onDrop(of: [.text], delegate: FavoriteDropDelegate(site: site, store: store, draggedSite: $draggedSite))
                  .contextMenu { Button(L.t("dapp_browser.menus.remove"), role: .destructive) { store.toggleFavorite(site) } }
                }
              }
            }
          }
          VStack(alignment: .leading, spacing: 20) {
            sectionTitle(L.t("dapp_browser.homepage.recents"), icon: "􀐫", color: .blue50)
            if store.recents.isEmpty {
              HStack(spacing: 12) {
                ForEach(0..<2, id: \.self) { _ in
                  RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [RColor.fillTertiary.opacity(colorScheme == .dark ? 0.048 : 0.025), .clear], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(colorScheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.02), lineWidth: 1))
                    .frame(width: width, height: 137)
                }
              }
            } else {
              cards(Array(store.recents.prefix(6)), width: width, recent: true)
            }
          }
        }
        .padding(.horizontal, 24)
        .padding(.top, 37)
        .padding(.bottom, 20)
      }
      .scrollIndicators(.hidden)
    }
    .background(colorScheme == .dark ? Color.black : Color(hex: 0xF7F7F9))
  }

  private func sectionTitle(_ title: String, icon: String, color: Color) -> some View {
    HStack(spacing: 6) {
      RText(icon, RainbowType(size: 15, lineHeight: 18, tracking: 0, weight: .heavy), color: color, align: .center)
      RText(title, .title20, weight: .heavy)
    }
  }

  private func cards(_ sites: [BrowserSite], width: CGFloat, recent: Bool) -> some View {
    ScrollView(.horizontal) {
      HStack(spacing: 12) {
        if !recent, let featured = store.featured, let target = featured.ctas?.first?.href {
          let site = BrowserSite(name: featured.title, url: featured.description, image: featured.imageUrl)
          Button {
            Task {
              await store.trackFeatured(featured, type: "CLICK")
              store.open(target)
            }
          } label: {
            VStack(alignment: .leading, spacing: 0) {
              siteIcon(site, size: 48)
              Spacer(minLength: 0)
              RText(site.name, .body17, weight: .heavy, numberOfLines: 2)
              RText(site.url, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1).padding(.top, 10)
            }
            .padding(20)
            .frame(width: width, height: 137, alignment: .leading)
            .background(RColor.surfacePrimaryElevated, in: RoundedRectangle(cornerRadius: 24))
          }.buttonStyle(.pressAnimation(scaleTo: 0.94))
        }
        ForEach(sites) { site in
          Button { store.open(site.url) } label: {
            VStack(alignment: .leading, spacing: 0) {
              siteIcon(site, size: 48)
                .offset(x: -8, y: -8)
              Spacer(minLength: 0)
              RText(site.name, .body17, weight: .heavy, numberOfLines: 2)
              RText(URL(string: site.url)?.host ?? site.url, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1)
                .padding(.top, 10)
            }
            .rainbowColorMode(.dark)
            .padding(20)
            .frame(width: width, height: 137, alignment: .leading)
            .background {
              if let image = site.image, let url = URL(string: image) {
                AsyncImage(url: url) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  RColor.surfacePrimaryElevated
                }
                .frame(width: width, height: 137)
                .clipped()
                .overlay {
                  BrowserCardBlur(style: colorScheme == .dark ? .regular : .light)
                  if colorScheme != .dark {
                    LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
                  }
                }
              } else {
                RColor.surfacePrimaryElevated
              }
            }
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.94))
          .overlay(alignment: .topTrailing) {
            if recent {
            Menu {
              let isFavorite = store.isFavorite(site.url)
              Button(L.t(isFavorite ? "dapp_browser.menus.undo_favorite" : "dapp_browser.menus.favorite"), systemImage: isFavorite ? "star.slash" : "star") {
                var favorite = site
                if !isFavorite { favorite.name = favoriteName(for: site.url) }
                store.toggleFavorite(favorite)
              }
              Button(L.t("dapp_browser.menus.remove"), systemImage: "trash") { store.recents.removeAll { $0.url == site.url } }
            } label: {
              RText("􀍠", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), token: .labelSecondary, align: .center)
                .frame(width: 24, height: 24)
                .rainbowBackground(.fillQuaternary, in: RoundedRectangle(cornerRadius: 12))
                .frame(width: 48, height: 48)
            }
            .accessibilityLabel(L.t("dapp_browser.menus.remove"))
            }
          }
        }
      }
      .padding(.horizontal, 24)
    }
    .padding(.horizontal, -24)
    .scrollIndicators(.hidden)
  }

  private func favoriteName(for url: String) -> String {
    var formatted = url
    if let host = URL(string: url)?.host {
      formatted = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    } else if formatted.hasSuffix("/") {
      formatted.removeLast()
    }
    let parts = formatted.components(separatedBy: ".")
    let index: Int
    if parts.count > 2 && parts[parts.count - 2].count <= 2 {
      index = parts.count - 3
    } else if parts.count >= 2 {
      index = parts.count - 2
    } else {
      return url
    }
    let name = parts[index]
    return name.prefix(1).uppercased() + name.dropFirst()
  }

  private func siteIcon(_ site: BrowserSite, size: CGFloat) -> some View {
    ZStack {
      RoundedRectangle(cornerRadius: size == 64 ? 16 : 12).fill(RColor.fillTertiary)
      if let image = site.image, let url = URL(string: image) {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: size, height: size).clipped()
      } else {
        RText("􀎭", RainbowType(size: 28, lineHeight: 32, tracking: 0, weight: .black), color: RColor.labelQuaternary.opacity(colorScheme == .dark ? 0.4 : 0.6), align: .center)
      }
    }
    .frame(width: size, height: size)
    .clipShape(RoundedRectangle(cornerRadius: size == 64 ? 16 : 12))
  }
}

private struct BrowserCardBlur: UIViewRepresentable {
  let style: UIBlurEffect.Style

  func makeUIView(context: Context) -> UIVisualEffectView {
    UIVisualEffectView(effect: UIBlurEffect(style: style))
  }

  func updateUIView(_ view: UIVisualEffectView, context: Context) {
    view.effect = UIBlurEffect(style: style)
  }
}

private struct FavoriteDropDelegate: DropDelegate {
  let site: BrowserSite
  let store: BrowserStore
  @Binding var draggedSite: BrowserSite?

  func dropEntered(info: DropInfo) {
    guard let draggedSite, draggedSite != site,
          let from = store.favorites.firstIndex(of: draggedSite),
          let to = store.favorites.firstIndex(of: site) else { return }
    withAnimation {
      store.favorites.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }
  }

  func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
  func performDrop(info: DropInfo) -> Bool { draggedSite = nil; return true }
}
