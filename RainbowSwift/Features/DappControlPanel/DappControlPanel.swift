// Port of src/features/dapp-browser/screens/ControlPanel.tsx
// Panel: width screen - 16, radius 42, height 334, padding top 28 / horizontal 20 / bottom 20
// |- dapp: icon 44 radius 12, gap 14, title 20 heavy, URL 15 bold
// |- actions: gap 24 above; Swap / Bridge / Connect / Favorite, circle 44, label 12 bold, gap 10
// `- wallet + network: gap 12, rows height 60 radius 30, icon 36, gap 12, chevron
// Switch wallet: header height 65; rows height 56, avatar 36, selected background white10.
import SwiftUI

struct DappControlPanel: View {
  let origin: URL?
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @State private var browser = BrowserStore.shared
  @State private var showingWallets = false
  @State private var showingNetwork = false
  @State private var connectedAddress: String?

  private var host: String { origin?.host ?? origin?.absoluteString ?? "" }
  private var site: BrowserSite {
    browser.recents.first(where: { $0.url == origin?.absoluteString }) ?? BrowserSite(name: host, url: origin?.absoluteString ?? "", image: nil)
  }
  private var favorite: Bool { browser.favorites.contains { $0.url == origin?.absoluteString } }
  private var selected: Account? {
    app.wallets.first { $0.address.lowercased() == connectedAddress?.lowercased() } ?? app.account
  }
  private var accent: Color { selected?.accentColor ?? .blue50 }

  var body: some View {
    VStack(spacing: 0) {
      if showingWallets { walletPanel }
      else if showingNetwork { networkPanel }
      else { homePanel }
    }
    .background(colorScheme == .dark ? Color(hex: 0x191A1C) : .white, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(RColor.separatorSecondary, lineWidth: 2 / 3))
    .padding(.horizontal, 8)
    .onAppear { if let origin { connectedAddress = DappProvider.shared.connectedAddress(for: origin) } }
    .watchingModeAlert(inSheet: true)
  }

  private var homePanel: some View {
    VStack(spacing: 24) {
      if origin != nil {
        HStack(spacing: 14) {
          siteIcon
          VStack(alignment: .leading, spacing: 12) {
            RText(site.name, .title20, weight: .heavy, numberOfLines: 1)
            RText(host, .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
          }
          Spacer()
        }.padding(.horizontal, 8)
      }
      HStack(alignment: .top) {
        action(L.t("dapp_browser.control_panel.swap"), icon: "arrow.left.arrow.right", color: accent) { openSwap() }
        Spacer(minLength: 0)
        action(L.t("dapp_browser.control_panel.bridge"), icon: "arrow.up.arrow.down", color: accent) { openSwap() }
        Spacer(minLength: 0)
        action(L.t(connectedAddress == nil ? "dapp_browser.control_panel.connect" : "dapp_browser.control_panel.disconnect"), icon: connectedAddress == nil ? "link" : "link.badge.plus", color: connectedAddress == nil ? RColor.positive : RColor.negative, tinted: true) { toggleConnection() }
          .disabled(origin == nil).opacity(origin == nil ? 0.35 : 1)
        Spacer(minLength: 0)
        action(L.t(favorite ? "dapp_browser.control_panel.undo_favorite" : "dapp_browser.control_panel.favorite"), icon: favorite ? "star.fill" : "star", color: accent) { browser.toggleFavorite(site) }
          .disabled(origin == nil).opacity(origin == nil ? 0.35 : 1)
      }.padding(.horizontal, 8)
      VStack(spacing: 12) {
        Button { showingWallets = true } label: {
          row(title: selected?.displayName ?? "", subtitle: selected?.isReadOnly == true ? L.t("wallet.change_wallet.watching") : nil) {
            if let selected { avatar(selected, size: 36) }
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.94))
        Button { showingNetwork = true } label: {
          row(title: TransferNetwork.active.name, subtitle: L.t(connectedAddress == nil ? "dapp_browser.control_panel.not_connected" : "dapp_browser.control_panel.connected")) {
            Image(systemName: "network").font(.system(size: 20, weight: .bold)).foregroundStyle(accent).frame(width: 36, height: 36)
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.94))
      }
    }.padding(.top, 28).padding(.horizontal, 20).padding(.bottom, 20)
  }
  private var walletPanel: some View {
    VStack(spacing: 0) {
      panelHeader(L.t("dapp_browser.control_panel.switch_wallet")) { showingWallets = false }
      ScrollView {
        VStack(spacing: 0) {
          ForEach(app.wallets) { wallet in
            Button {
              app.select(wallet)
              if connectedAddress != nil, let origin {
                DappProvider.shared.connect(origin, address: wallet.address)
                connectedAddress = wallet.address
              }
              showingWallets = false
            } label: {
              HStack(spacing: 12) {
                avatar(wallet, size: 36)
                VStack(alignment: .leading, spacing: 8) {
                  RText(wallet.displayName, .body17, weight: .semibold, resolvedColor: { [self] mode, contextAccent in wallet.id == selected?.id ? accent : RForeground.label.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
                  if wallet.isReadOnly { RText(L.t("wallet.change_wallet.watching"), .caption13, weight: .bold, token: .labelQuaternary) }
                }
                Spacer()
                if wallet.id == selected?.id { Image(systemName: "checkmark").foregroundStyle(accent) }
              }.padding(.horizontal, 10).frame(height: 56)
                .background(wallet.id == selected?.id ? RColor.fill.opacity(0.5) : .clear, in: RoundedRectangle(cornerRadius: 28))
            }.buttonStyle(.pressAnimation(scaleTo: 0.94))
          }
        }.padding(.horizontal, 14).padding(.vertical, 8)
      }.frame(maxHeight: 440)
    }
  }
  private var networkPanel: some View {
    VStack(spacing: 0) {
      panelHeader(L.t("dapp_browser.control_panel.switch_network")) { showingNetwork = false }
      HStack(spacing: 12) {
        Image(systemName: "network").font(.system(size: 20, weight: .bold)).frame(width: 36, height: 36)
        VStack(alignment: .leading, spacing: 8) {
          RText(TransferNetwork.active.name, .body17, weight: .bold, color: accent)
          RText(L.t(connectedAddress == nil ? "dapp_browser.control_panel.not_connected" : "dapp_browser.control_panel.connected"), .caption13, weight: .bold, token: .labelQuaternary)
        }
        Spacer()
        Image(systemName: "checkmark").foregroundStyle(accent)
      }.padding(.horizontal, 10).frame(height: 56)
        .background(RColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: 28))
        .padding(14)
    }
  }
  private func panelHeader(_ title: String, back: @escaping () -> Void) -> some View {
    ZStack {
      RText(title, .title20, weight: .heavy)
      HStack { Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .bold)).foregroundStyle(accent).frame(width: 52, height: 52) }.buttonStyle(.pressAnimation(scaleTo: 0.8)); Spacer() }
    }.frame(height: 64).overlay(alignment: .bottom) { Rectangle().fill(RColor.separatorSecondary).frame(height: 1) }
  }
  private func row<Icon: View>(title: String, subtitle: String?, @ViewBuilder icon: () -> Icon) -> some View {
    HStack(spacing: 12) {
      icon().frame(width: 36, height: 36)
      VStack(alignment: .leading, spacing: 10) {
        RText(title, .body17, weight: .bold, color: accent, numberOfLines: 1)
        if let subtitle { RText(subtitle, .caption13, weight: .bold, token: .labelTertiary) }
      }
      Spacer()
      Image(systemName: "chevron.right").font(.system(size: 17, weight: .heavy)).foregroundStyle(accent).frame(width: 24, height: 24)
    }.padding(.leading, 12).padding(.trailing, 16).frame(height: 60)
      .background(RColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: 30))
  }
  private func action(_ title: String, icon: String, color: Color, tinted: Bool = false, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      VStack(spacing: 10) {
        Image(systemName: icon).font(.system(size: 20, weight: .heavy))
          .foregroundStyle(tinted ? color : (RAccentColor(color).contrastWithWhite < 2 ? Color.black : Color.white))
          .frame(width: 44, height: 44).background(tinted ? color.opacity(0.16) : color, in: Circle())
        RText(title, RainbowType(size: 12, lineHeight: 16, tracking: 0.5, weight: .bold), token: .labelQuaternary, numberOfLines: 1)
      }
    }.buttonStyle(.pressAnimation(scaleTo: 0.82))
  }
  private var siteIcon: some View {
    ZStack {
      RColor.fill
      if let image = site.image, let url = URL(string: image) {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      } else { Image(systemName: "globe").foregroundStyle(RColor.labelTertiary) }
    }.frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12))
  }
  private func avatar(_ account: Account, size: CGFloat) -> some View {
    Text(account.emoji).font(.system(size: size * 0.55)).frame(width: size, height: size).background(account.accentColor, in: Circle())
  }
  private func toggleConnection() {
    guard let origin else { return }
    if connectedAddress != nil {
      DappProvider.shared.disconnect(origin)
      connectedAddress = nil
    } else if let wallet = selected {
      DappProvider.shared.connect(origin, address: wallet.address)
      connectedAddress = wallet.address
    }
  }
  private func openSwap() {
    guard let wallet = selected else { return }
    guard router.allowsWalletAction(inSheet: true, isReadOnly: wallet.isReadOnly) else { return }
    app.select(wallet)
    router.isReadOnlyWallet = wallet.isReadOnly
    dismiss()
    router.present(.swap)
  }
}
