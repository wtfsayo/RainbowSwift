// Port of src/screens/Airdrops/AirdropsSheet.tsx
import SwiftUI

struct AirdropsSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.panModalBottomInset) private var bottomInset
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var store = AirdropsStore()
  @State private var selected: Airdrop?
  @State private var selectedAsset: WalletAsset?
  @State private var networks: [Int: BackendNetwork] = [:]
  @State private var networkError: String?

  var body: some View {
    VStack(spacing: 0) {
      ZStack(alignment: .topTrailing) {
        VStack(spacing: 24) {
          Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
            .padding(.top, 10).padding(.bottom, -17)
          RText(L.t("token_launcher.airdrops_sheet.title"), .title20, weight: .heavy)
          RColor.separator.opacity(0.025).frame(height: 1).padding(.horizontal, 26)
        }.padding(.top, 22)
        Button { dismiss() } label: {
          RText("\u{100184}", RainbowType(size: 14, lineHeight: 14, tracking: 0, weight: .black), weight: .black, token: .labelSecondary)
            .frame(width: 34, height: 34)
            .rainbowBackground(.fillQuaternary, in: Circle())
        }.buttonStyle(.pressAnimation(scaleTo: 0.8)).padding(.top, 22).padding(.trailing, 24)
          .accessibilityLabel("Close")
      }
      if store.isLoading && store.airdrops.isEmpty {
        Spacer(); ProgressView(); Spacer()
      } else if store.airdrops.isEmpty {
        Spacer()
        VStack(spacing: 20) {
          RText("\u{1013A2}", .heading44, weight: .heavy, color: (colorMode?.isDark ?? (colorScheme == .dark)) ? Color.white10 : .white)
            .frame(width: 76, height: 76)
            .rainbowBackground((colorMode?.isDark ?? (colorScheme == .dark)) ? .fillSecondary : .fill, in: Circle())
          RText(L.t("token_launcher.airdrops_sheet.empty_state_title"), .heading22, weight: .heavy, resolvedColor: { [self] mode, contextAccent in RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent).opacity(0.2) })
          if let error = store.error { RText(error.localizedDescription, .caption13, color: RColor.negative, align: .center) }
          if let networkError { RText(networkError, .caption13, color: RColor.negative, align: .center) }
        }
        Spacer()
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            Color.clear.frame(height: 10)
            ForEach(store.airdrops) { item in
              Button { selected = item } label: { row(item) }
                .buttonStyle(.pressAnimation(scaleTo: 0.95))
                .task { if item.id == store.airdrops.last?.id { await store.loadNextPage() } }
            }
            Color.clear.frame(height: 44)
          }
        }.refreshable { await store.refresh() }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 42))
    .padding(.horizontal, 8)
    .padding(.top, max(topInset, 20))
    .padding(.bottom, bottomInset)
    .task(id: model.account?.address) {
      guard let address = model.account?.address else { return }
      do {
        let result = try await BackendNetworksClient().fetchNetworks()
        networks = Dictionary(result.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        await store.load(address: address, currency: NativeCurrency.selected.code, chainIDs: result.map(\.id))
      } catch { networkError = error.localizedDescription }
    }
    .panModalSheet(item: $selected, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { item in
      ClaimAirdropSheet(airdrop: item, network: networks[item.claimable.network], onViewToken: {
        selectedAsset = WalletAsset(token: item.asset.assetCode, chainId: item.claimable.network,
          chainName: networks[item.claimable.network]?.label, symbol: item.asset.symbol, name: item.asset.name,
          decimals: item.asset.decimals, iconURL: item.asset.iconURL.flatMap(URL.init(string:)),
          primaryColor: item.asset.colors?.primary)
        AssetCandleCache.prefetch(selectedAsset)
      }) { store.markClaimed(item.id) }
      .expandedAssetSheet(item: $selectedAsset) { asset in
        ExpandedAssetSheet(asset: asset, hideClaimSection: true) { selectedAsset = nil }
      }
    }
  }

  private func row(_ item: Airdrop) -> some View {
    HStack(spacing: 12) {
      RainbowCoinIcon(icon: item.asset.iconURL.flatMap(URL.init(string:)) ?? URL(string: item.claimable.dapp.iconURL),
                      symbol: item.asset.symbol, chainBadge: item.claimable.network == 1 ? nil : networks[item.claimable.network]?.icons?.badgeURL.flatMap(URL.init(string:)))
      VStack(alignment: .leading, spacing: 11) {
        RText(item.asset.symbol, .body17, weight: .bold, numberOfLines: 1)
        RText(item.asset.name, .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
      }
      Spacer(minLength: 0)
      RText(AmountFormatting.nativeDisplay(item.claimable.totalValue, currency: currency), .body17, weight: .bold,
            resolvedColor: { [self] mode, contextAccent in item.claimable.totalValue == 0 ? RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) : RForeground.label.resolve(mode: mode, accent: contextAccent) })
        .padding(.horizontal, 8).frame(height: 28)
        .rainbowBackground(.fillQuaternary, in: RoundedRectangle(cornerRadius: 12))
    }.padding(.horizontal, 24).frame(height: 64).contentShape(Rectangle())
  }
}
