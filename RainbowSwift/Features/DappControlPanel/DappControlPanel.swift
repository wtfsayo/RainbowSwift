// Port of src/features/dapp-browser/screens/ControlPanel.tsx
// ControlPanel.tsx:79–81,139–168,355–385,429–474,694–772,1030–1192.
import SwiftUI

struct DappControlPanel: View {
  let origin: URL?
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppRouter.self) private var router
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.dismiss) private var dismiss
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var browser = BrowserStore.shared
  @State private var showingWallets = false
  @State private var showingNetwork = false
  @State private var selectedChainID = 1
  @State private var networks = BackendNetworksStore.currentNetworks
  @State private var connectedAddress: String?
  @State private var selectedAddress: String?
  @State private var balances: [String: Decimal] = [:]
  @State private var totalBalances: [String: Decimal] = [:]
  @State private var dragOffset: CGFloat = 0
  private var selectedNetwork: BackendNetwork? { networks.first { $0.id == selectedChainID } }

  private var host: String { origin?.host ?? origin?.absoluteString ?? "" }
  private var site: BrowserSite {
    BrowserSite(name: browser.active.title, url: origin?.absoluteString ?? "", image: browser.active.favicon)
  }
  private var favorite: Bool { origin.map { browser.isFavorite($0.absoluteString) } ?? false }
  private var selected: Account? {
    app.wallets.first { $0.address.lowercased() == selectedAddress?.lowercased() } ?? app.account
  }
  private var sortedWallets: [Account] {
    let signing = app.wallets.filter { !$0.isReadOnly && $0.ledgerDeviceID == nil }
    let bluetooth = app.wallets.filter { !$0.isReadOnly && $0.ledgerDeviceID != nil }
    let readOnly = app.wallets.filter(\.isReadOnly)
    let byBalance: (Account, Account) -> Bool = {
      (totalBalances[$0.address] ?? 0) > (totalBalances[$1.address] ?? 0)
    }
    return signing.sorted(by: byBalance) + bluetooth.sorted(by: byBalance) + readOnly
  }
  private var accent: Color { selected?.id == app.account?.id ? app.accentColor : (selected?.accentColor ?? .blue50) }
  private var rowFill: Color { colorScheme == .dark ? Color.white10 : RColor.shellBrowserSurface }
  private var connectionColor: Color {
    let token: RForeground = connectedAddress == nil ? .green : .red
    return token.resolve(mode: colorScheme == .dark ? .dark : .light)
  }

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .bottom) {
        // navigation/config.tsx:197–207; ControlPanel.tsx:1152–1189.
        RColor.shellBlackAlpha0_7.onTapGesture { dismiss() }
          .accessibilityHidden(true)
        Group {
          if showingWallets { walletPanel(maxListHeight: geo.size.height + bottomInset - 182 - 65 - 56) }
          else if showingNetwork { networkPanel }
          else { homePanel.frame(height: origin == nil ? 266 : 334, alignment: .top) }
        }
        .background(RColor.listPanelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        .overlay {
          if colorScheme == .dark {
            RoundedRectangle(cornerRadius: 42, style: .continuous)
              .strokeBorder(RColor.shellBlackAlpha0_4, lineWidth: 2 / 3)
              .overlay(RoundedRectangle(cornerRadius: 42 - 2 / 3, style: .continuous)
                .strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3).padding(2 / 3))
              .allowsHitTesting(false)
          }
        }
        .offset(y: max(0, dragOffset))
        .padding(.horizontal, 8)
        .padding(.bottom, max(bottomInset + 5, 8))
      }
      .ignoresSafeArea()
      // navigation/config.tsx:63–65,197–205, matching the other floating wallet panels.
      .simultaneousGesture(DragGesture(minimumDistance: 10)
        .onChanged { dragOffset = $0.translation.height }
        .onEnded { value in
          if value.translation.height > 60 || value.predictedEndTranslation.height > 200 { dismiss() }
          else { withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 } }
        })
    }
    .accessibilityAction(.escape) { dismiss() }
    .onAppear {
      if let origin { connectedAddress = DappProvider.shared.connectedAddress(for: origin) }
      selectedAddress = connectedAddress ?? DappProvider.shared.panelAddress(for: origin) ?? app.account?.address
      selectedChainID = DappProvider.shared.panelChainID(for: origin)
    }
    .task { if let fetched = try? await BackendNetworksClient().fetchNetworks() { networks = fetched } }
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
        }.frame(height: 44).padding(.horizontal, 8)
      }
      HStack(alignment: .top) {
        action(L.t("dapp_browser.control_panel.swap"), icon: "\u{100585}", color: accent) { openSwap() }
        Spacer(minLength: 0)
        action(L.t("dapp_browser.control_panel.bridge"), icon: "\u{100139}", color: accent) { openSwap() }
        Spacer(minLength: 0)
        action(L.t(connectedAddress == nil ? "dapp_browser.control_panel.connect" : "dapp_browser.control_panel.disconnect"), icon: connectedAddress == nil ? "\u{1002E6}" : "\u{1002EA}", color: connectionColor, tinted: true) { toggleConnection() }
          .accessibilityIdentifier("connect-button")
          .disabled(origin == nil).opacity(origin == nil ? 0.35 : 1)
        Spacer(minLength: 0)
        action(L.t(favorite ? "dapp_browser.control_panel.undo_favorite" : "dapp_browser.control_panel.favorite"), icon: favorite ? "\u{1002C7}" : "\u{1002C2}", color: accent) { browser.toggleFavorite(site) }
          .disabled(origin == nil).opacity(origin == nil ? 0.35 : 1)
      }.padding(.horizontal, 8)
      VStack(spacing: 12) {
        Button { showingWallets = true } label: {
          row(title: selected.map(walletLabel) ?? "", subtitle: selected.map(walletSubtitle)) {
            if let selected { avatar(selected, size: 36) }
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.94))
        .task(id: selected?.address) { if let selected { await loadBalance(selected) } }
        Button { showingNetwork = true } label: {
          row(title: selectedNetwork?.label ?? TransferNetwork.mainnet.name, subtitle: L.t(connectedAddress == nil ? "dapp_browser.control_panel.not_connected" : "dapp_browser.control_panel.connected")) {
            networkIcon(selectedNetwork)
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.94))
      }
    }.padding(.top, 28).padding(.horizontal, 20).padding(.bottom, 20)
  }
  private func walletPanel(maxListHeight: CGFloat) -> some View {
    VStack(spacing: 0) {
      panelHeader(L.t("dapp_browser.control_panel.switch_wallet")) { showingWallets = false }
      ScrollView {
        VStack(spacing: 0) {
          ForEach(sortedWallets) { wallet in
            Button {
              if connectedAddress != nil, let origin {
                guard DappProvider.shared.setPanelConnection(wallet.address, origin: origin, pageURL: browser.active.url, webView: browser.active.webView) else { return }
                connectedAddress = wallet.address
              }
              selectedAddress = wallet.address
              DappProvider.shared.setPanelAddress(wallet.address, for: origin)
              showingWallets = false
            } label: {
              HStack(spacing: 12) {
                avatar(wallet, size: 36)
                VStack(alignment: .leading, spacing: 8) {
                  RText(walletLabel(wallet), .body17, weight: wallet.id == selected?.id ? .bold : .semibold, resolvedColor: { [self] mode, contextAccent in wallet.id == selected?.id ? accent : RForeground.label.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
                  RText(walletSubtitle(wallet), .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
                }
                Spacer()
              }.padding(.horizontal, 10).frame(height: 56)
                .background(wallet.id == selected?.id ? rowFill : .clear, in: RoundedRectangle(cornerRadius: 28))
            }.buttonStyle(.pressAnimation(scaleTo: 0.94))
            .task(id: wallet.address) { await loadBalance(wallet) }
          }
        }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14)
      }.frame(height: min(CGFloat(app.wallets.count) * 56 + 22, max(56, maxListHeight)))
    }
  }
  private var networkPanel: some View {
    VStack(spacing: 0) {
      panelHeader(L.t("dapp_browser.control_panel.switch_network")) { showingNetwork = false }
      ScrollView {
        VStack(spacing: 0) {
          ForEach(networks.filter { !$0.testnet }, id: \.id) { network in
            Button {
              selectedChainID = network.id
              if let origin { DappProvider.shared.setPanelChainID(network.id, origin: origin, pageURL: browser.active.url, webView: browser.active.webView) }
              showingNetwork = false
            } label: {
              HStack(spacing: 12) {
                networkIcon(network)
                VStack(alignment: .leading, spacing: 8) {
                  RText(network.label, .body17, weight: network.id == selectedChainID ? .bold : .semibold,
                        color: network.id == selectedChainID ? accent : RColor.label)
                  RText(L.t(connectedAddress != nil && network.id == selectedChainID ? "dapp_browser.control_panel.connected" : "dapp_browser.control_panel.not_connected"), .caption13, weight: .bold, token: .labelQuaternary)
                }
                Spacer()
              }.padding(.horizontal, 10).frame(height: 56)
                .background(network.id == selectedChainID ? rowFill : .clear, in: RoundedRectangle(cornerRadius: 28))
            }.buttonStyle(.pressAnimation(scaleTo: 0.94))
          }
        }.padding(14)
      }.frame(maxHeight: UIScreen.main.bounds.height - 280)
    }
  }
  private func panelHeader(_ title: String, back: @escaping () -> Void) -> some View {
    ZStack {
      RText(title, .title20, weight: .heavy)
      HStack { Button(action: back) { RText("􀆉", .title20, weight: .bold, color: accent).frame(width: 52, height: 52) }.buttonStyle(.pressAnimation(scaleTo: 0.8)); Spacer() }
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
      RText("􀆊", .body17, weight: .heavy, color: accent).frame(width: 24, height: 24)
    }.padding(.leading, 12).padding(.trailing, 16).frame(height: 60)
      .background(rowFill, in: RoundedRectangle(cornerRadius: 30))
      .overlay {
        RoundedRectangle(cornerRadius: 30).strokeBorder(
          (colorScheme == .dark ? RColor.shellControlDividerDark : RColor.shellControlDividerLight),
          lineWidth: 4 / 3)
      }
  }
  private func action(_ title: String, icon: String, color: Color, tinted: Bool = false, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      VStack(spacing: 10) {
        RText(icon, RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy), weight: .heavy,
              color: tinted && colorScheme == .dark ? color : (RAccentColor(color).contrastWithWhite < 2 && !tinted ? Color.black : Color.white),
              align: .center)
          .shadow(color: tinted ? color.opacity(0.8) : .clear, radius: 16)
          .frame(width: 44, height: 44)
          .background(tinted ? color.opacity(colorScheme == .dark ? 0.16 : 0.9) : color, in: Circle())
          .overlay { if tinted { Circle().strokeBorder(color.opacity(colorScheme == .dark ? 0.08 : 0.3), lineWidth: 4 / 3) } }
          .accessibilityHidden(true)
        RText(title, RainbowType(size: 12, lineHeight: 16, tracking: 0.5, weight: .bold), token: .labelQuaternary, numberOfLines: 1)
          .fixedSize()
      }.frame(width: 44)
    }.buttonStyle(.pressAnimation(scaleTo: 0.82))
  }
  private var siteIcon: some View {
    ZStack {
      RColor.fillTertiary
      if let image = site.image, let url = URL(string: image) {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      }
    }.frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12))
  }
  // ControlPanel.tsx:150–165; useWalletsWithBalancesAndNames.ts:22–34.
  private func walletLabel(_ wallet: Account) -> String {
    var label = wallet.label ?? ""
    if let first = label.first, first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }) {
      label = String(label.dropFirst()).trimmingCharacters(in: .whitespaces)
    }
    return label.isEmpty || label == wallet.address
      ? AccountProfile.abbreviateAddress(wallet.address, truncationLength: 6, firstSectionLength: 4) : label
  }

  private func walletSubtitle(_ wallet: Account) -> String {
    if wallet.isReadOnly { return L.t("wallet.change_wallet.watching") }
    guard let total = balances[wallet.address] else { return L.t("wallet.change_wallet.loading_balance") }
    return AmountFormatting.nativeDisplay(total, currency: currency)
  }

  private func loadBalance(_ wallet: Account) async {
    guard !wallet.isReadOnly, balances[wallet.address] == nil,
          // useWalletSummaryStore.ts:51-53: one summary query keyed by every wallet address.
          let total = try? await WalletSummaryClient().balance(address: wallet.address, addresses: app.wallets.map(\.address), currency: NativeCurrency.selected.code) else { return }
    guard !Task.isCancelled else { return }
    totalBalances[wallet.address] = total
    let hiddenCoins = CoinListPreferences.shared.hidden(for: wallet.address)
    var hidden: Decimal = 0
    if !hiddenCoins.isEmpty {
      if wallet.id == app.account?.id, let assets = app.assetStore.userAssets {
        hidden = assets.reduce(0) { $0 + (hiddenCoins.contains($1.id) ? $1.nativeValue : 0) }
      } else {
        let chains = BackendNetworksStore.currentNetworks
        guard let assets = try? await PlatformClient().fetchUserAssets(address: wallet.address, currency: NativeCurrency.selected.code, chainIds: chains.map(\.id)) else { return }
        for item in assets where hiddenCoins.contains("\(item.asset.address)_\(item.asset.chainId.value)") {
          hidden += Decimal(string: item.value) ?? 0
        }
      }
    }
    guard !Task.isCancelled else { return }
    balances[wallet.address] = total - hidden
  }

  // ChainImage.tsx:38–53,63–70,103–120.
  private func networkIcon(_ network: BackendNetwork?) -> some View {
    let size: CGFloat = 36
    let extra = size * 0.6
    return AsyncImage(url: network?.icons?.badgeURL.flatMap(URL.init(string:))) { image in
      image.resizable().scaledToFit()
    } placeholder: { Color.clear }
      .frame(width: size + extra, height: size + extra)
      .offset(x: -extra / 2, y: -extra / 3)
      .frame(width: size, height: size, alignment: .topLeading)
      .clipShape(RoundedRectangle(cornerRadius: colorScheme == .dark ? size / 2 : 0))
  }

  private func avatar(_ account: Account, size: CGFloat) -> some View {
    Group {
      if let url = account.avatarURL {
        AccountAvatarImage(url: url) { RColor.fillTertiary }
      } else {
        Text(account.emoji).font(.system(size: 18, weight: .heavy))
          .frame(width: size, height: size).background(account.accentColor)
      }
    }.frame(width: size, height: size).clipShape(Circle())
  }
  private func toggleConnection() {
    guard let origin else { return }
    let address = connectedAddress == nil ? selected?.address : nil
    guard DappProvider.shared.setPanelConnection(address, origin: origin, pageURL: browser.active.url, webView: browser.active.webView) else { return }
    if address == nil { DappProvider.shared.setPanelAddress(nil, for: origin) }
    connectedAddress = address
  }
  private func openSwap() {
    guard let wallet = selected else { return }
    guard router.allowsWalletAction(inSheet: true, isReadOnly: wallet.isReadOnly) else { return }
    app.select(wallet)
    dismiss()
    router.presentSwap(nil)
  }
}
