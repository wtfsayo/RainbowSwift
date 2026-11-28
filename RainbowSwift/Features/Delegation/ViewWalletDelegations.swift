// Port of src/features/delegation/screens/ViewWalletDelegations.tsx
// (Routes.VIEW_WALLET_DELEGATIONS, a Settings sheet page).
// The parent pushes this view on the Settings NavigationStack and sets the nav title (route param `title`).
//
// MenuContainer: ScrollView, top 12, horizontal 19, Stack space 20                               MenuContainer.tsx:16-37
// ├── Smart Wallet status card (Menu surfaceSecondary radius 24, gradient border 1.667)           :276-338
// │   └── padding 20/36, gap 12: lock icon 36, title 20 heavy, status badge, description 288 wide
// ├── [rainbow delegations] separator + "Activated Networks" + Menu of 52pt rows                  :341-390
// ├── [third-party delegations] separator + "Other Smart Accounts" + Menu of 60pt rows            :393-455
// └── separator + toggle Menu (52pt row + trailing description)                                  :458-488
import SwiftUI

struct ViewWalletDelegations: View {
  let account: Account
  let networks: [Int: BackendNetwork]
  var nativeCurrency: NativeCurrency = .selected
  let revokeService: any DelegationRevokeService
  let gas: any DelegationGasSource
  /// `useDelegations(address)`: active delegations for the wallet; refreshed every 30 s (SDK useFreshDelegationStatus).
  let loadDelegations: (String) async throws -> [WalletDelegation]
  /// `delegation.isEnabled(address)`; `useDelegationDisabled` is its negation.
  let isEnabled: (String) -> Bool
  /// `delegation.enable(address)` / `delegation.disable(address)`.
  let setEnabled: @MainActor (Bool, String) -> Void
  /// Dev menu "Refresh Data": `delegation.willDelegate({ address, chainId, requireFreshStatus: true })` as pretty JSON.
  /// The dev items only exist in DEBUG builds, and "Refresh Data" only when this is non-nil.
  let refreshChainData: ((String, Int) async throws -> String)?

  @Environment(\.openURL) private var openURL
  @State private var snapshot = DelegationStatusClient.WalletSnapshot()
  private var delegations: [WalletDelegation] { snapshot.delegations }
  @State private var isSmartWalletDisabled: Bool
  @State private var revokeRequest: RevokeDelegationRequest?
  @State private var reloadToken = 0
  @State private var devAlert: DevAlert?

  init(
    account: Account,
    networks: [Int: BackendNetwork],
    nativeCurrency: NativeCurrency = .selected,
    revokeService: any DelegationRevokeService,
    gas: any DelegationGasSource,
    loadDelegations: @escaping (String) async throws -> [WalletDelegation] = { try await WalletDelegation.loadActive(address: $0) },
    isEnabled: @escaping (String) -> Bool = { DelegationExecutionService.isEnabled(address: $0) },
    setEnabled: @escaping @MainActor (Bool, String) -> Void = { DelegationExecutionService.setEnabled($0, address: $1) },
    refreshChainData: ((String, Int) async throws -> String)? = nil
  ) {
    self.account = account
    self.networks = networks
    self.nativeCurrency = nativeCurrency
    self.revokeService = revokeService
    self.gas = gas
    self.loadDelegations = loadDelegations
    self.isEnabled = isEnabled
    self.setEnabled = setEnabled
    self.refreshChainData = refreshChainData
    _isSmartWalletDisabled = State(initialValue: !isEnabled(account.address))
  }

  private struct DevAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
  }

  private var address: String { account.address }
  private var rainbowDelegations: [WalletDelegation] { delegations.filter(\.isRainbowDelegated) }
  private var thirdPartyDelegations: [WalletDelegation] { delegations.filter(\.isThirdPartyDelegated) }

  private func chainName(_ chainId: Int) -> String {
    if let label = networks[chainId]?.label, !label.isEmpty { return label }
    return "Chain \(chainId)"
  }


  // MARK: Body

  var body: some View {
    ScrollView {
      VStack(spacing: 20) {
        statusCard

        if !rainbowDelegations.isEmpty {
          sectionSeparator
          networkSection(title: L.t("wallet.delegations.activated_networks"), items: rainbowDelegations, thirdParty: false)
        }

        if !thirdPartyDelegations.isEmpty {
          sectionSeparator
          networkSection(title: L.t("wallet.delegations.other_smart_accounts"), items: thirdPartyDelegations, thirdParty: true)
        }

        sectionSeparator
        toggleSection
      }
      .padding(.horizontal, 19)
      .padding(.top, 12)
      .padding(.bottom, 12)
    }
    .task(id: ReloadKey(address: address, token: reloadToken)) { @MainActor in
      for await update in DelegationStatusClient.walletSnapshots(address: address, initial: snapshot, load: loadDelegations) {
        guard !Task.isCancelled else { return }
        snapshot = update
      }
    }
    .onAppear { isSmartWalletDisabled = !isEnabled(address) }
    .fullScreenCover(item: $revokeRequest, onDismiss: {
      isSmartWalletDisabled = !isEnabled(address)
      reloadToken += 1
    }) { request in
      RevokeDelegationPanel(request: request, networks: networks, nativeCurrency: nativeCurrency, service: revokeService, gas: gas)
        .presentationBackground(.clear)
    }
    .alert(item: $devAlert) { alert in
      Alert(title: Text(alert.title), message: Text(alert.message), dismissButton: .default(Text("OK")))
    }
  }

  private struct ReloadKey: Hashable {
    let address: String
    let token: Int
  }

  // MARK: Status card

  private static let borderColors = [
    Color(rnRed: 59, green: 127, blue: 255, opacity: 0.16),
    Color(rnRed: 183, green: 36, blue: 173, opacity: 0.16),
    Color(rnRed: 25, green: 0, blue: 45, opacity: 0.16),
  ]

  private var statusCard: some View {
    let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    return DelegationMenuCard(background: RColor.surfaceSecondary, radius: 24) {
      ZStack {
        LinearGradient(
          stops: [
            .init(color: Color(rnRed: 0, green: 68, blue: 195, opacity: 0.2), location: 0.096),
            .init(color: Color(rnRed: 87, green: 0, blue: 81, opacity: 0.2), location: 0.54),
            .init(color: Color(rnRed: 25, green: 0, blue: 45, opacity: 0.2), location: 0.82),
            .init(color: Color(rnRed: 0, green: 0, blue: 0, opacity: 0.2), location: 1),
          ],
          startPoint: .topLeading, endPoint: .bottomTrailing)

        VStack(spacing: 12) {
          lockIcon
          RText(L.t("wallet.delegations.smart_wallet"), .title20, weight: .heavy, token: .label, align: .center)
          SmartWalletStatusBadge(
            isActive: !isSmartWalletDisabled,
            text: L.t(isSmartWalletDisabled ? "wallet.delegations.not_active" : "wallet.delegations.active"))
          RText(L.t("wallet.delegations.smart_wallet_description"),
                RainbowType(size: 13, lineHeight: 17.55, tracking: 0.51, weight: .semibold),
                token: .labelQuaternary, align: .center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 288)
        }
        .padding(.vertical, 20).padding(.horizontal, 36)
        .frame(maxWidth: .infinity)
      }
      .overlay {
        shape.strokeBorder(
          LinearGradient(colors: Self.borderColors, startPoint: UnitPoint(x: 0, y: 0), endPoint: UnitPoint(x: 1.25, y: 1.25)),
          lineWidth: 1.667)
      }
      .clipShape(shape)
    }
  }

  private var lockIcon: some View {
    let borderWidth: CGFloat = 1.333
    return ZStack {
      LinearGradient(
        stops: [
          .init(color: Color(hex: 0x3B7FFF), location: 0.043),
          .init(color: Color(hex: 0xB724AD), location: 0.887),
          .init(color: Color(hex: 0x19002D), location: 1),
        ],
        startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0))
        .padding(borderWidth)
      RText("􀎡", RainbowType(size: 20, lineHeight: 20, tracking: 0, weight: .heavy), color: .white)
        .shadow(color: Color.black.opacity(0.15), radius: 4.0 / 2, x: 0, y: 1.5)
      RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: borderWidth)
    }
    .frame(width: 36, height: 36)
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .accessibilityHidden(true)
  }

  // MARK: Network sections

  private var sectionSeparator: some View {
    Rectangle().rainbowForeground(.separatorTertiary).frame(height: 1).padding(.horizontal, 8)
  }

  private func networkSection(title: String, items: [WalletDelegation], thirdParty: Bool) -> some View {
    VStack(alignment: .leading, spacing: 20) {
      RText(title, .sub15, weight: .bold, token: .labelSecondary)
        .padding(.horizontal, 10)
        .accessibilityAddTraits(.isHeader)
      DelegationMenuCard {
        // Stack separator (divider60) sits between fragments; each fragment carries its own inset separatorTertiary.
        ForEach(Array(items.enumerated()), id: \.element.chainId) { index, network in
          if index > 0 { Rectangle().rainbowForeground(.divider60).frame(height: 2) }
          VStack(spacing: 0) {
            networkRow(network, thirdParty: thirdParty)
            if index < items.count - 1 {
              Rectangle().rainbowForeground(.separatorTertiary).frame(height: 1).padding(.horizontal, 16)
            }
          }
        }
      }
    }
  }

  private func networkRow(_ network: WalletDelegation, thirdParty: Bool) -> some View {
    Menu {
      #if DEBUG
      Button { showChainState(network.chainId) } label: { Label("Show Chain State", systemImage: "info") }
      if refreshChainData != nil {
        Button { refreshData(network.chainId) } label: { Label("Refresh Data", systemImage: "arrow.trianglehead.2.counterclockwise") }
      }
      #endif
      Button(role: .destructive) { disableAccount(network.chainId) } label: { Label("Disable Account", systemImage: "xmark.circle") }
      if thirdParty {
        Button { viewOnExplorer(network.chainId) } label: { Label("View on Explorer", systemImage: "arrow.up.forward.square") }
      }
    } label: {
      DelegationMenuItem(
        size: thirdParty ? 60 : 52,
        title: chainName(network.chainId),
        titleWeight: .bold,
        label: thirdParty ? thirdPartyLabel(network) : nil,
        left: { DelegationChainIcon(url: networks[network.chainId]?.icons?.badgeURL.flatMap(URL.init(string:)), size: 28) },
        right: {
          RText("􀍡", RainbowType(size: 17, lineHeight: 17, tracking: 0, weight: .bold), token: .labelQuinary)
        })
    }
    .accessibilityLabel(chainName(network.chainId))
  }

  /// :429-444: `currentContract || revokeAddress` → "Delegated to <name || shortened address>", else the generic copy.
  private func thirdPartyLabel(_ network: WalletDelegation) -> String {
    let contract = [network.currentContract, network.revokeAddress].compactMap { $0 }.first { !$0.isEmpty }
    guard let contract else { return L.t("wallet.delegations.delegated_to_another_wallet") }
    let name = [network.currentContractName].compactMap { $0 }.first { !$0.isEmpty } ?? DelegationAddressFormat.display(contract)
    return L.t("wallet.delegations.delegated_to", ["name": name])
  }

  // MARK: Toggle

  private var toggleSection: some View {
    DelegationMenuCard(description: {
      RText(L.t(isSmartWalletDisabled ? "wallet.delegations.disabled_description" : "wallet.delegations.enabled_description"),
            .caption13, weight: .medium, token: .labelSecondary)
    }) {
      Button(action: toggleSmartWallet) {
        DelegationMenuItem(
          size: 52,
          hasSfSymbol: true,
          title: L.t(isSmartWalletDisabled ? "wallet.delegations.enable_smart_wallet" : "wallet.delegations.disable_smart_wallet"),
          isLink: true,
          left: {
            RText(isSmartWalletDisabled ? "􀁍" : "􀎽", RainbowType(size: 18, lineHeight: 18, tracking: 0, weight: .semibold), token: .action)
          },
          right: { EmptyView() })
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
    }
  }

  // MARK: Actions

  /// handleRevokeDelegation (:151-171).
  private func presentRevoke(chainId: Int, reason: DelegationRevokeReason) {
    guard let delegation = delegations.first(where: { $0.chainId == chainId }), delegation.hasActiveDelegation else { return }
    revokeRequest = RevokeDelegationRequest(
      account: account, delegationsToRevoke: [DelegationToRevoke(chainId: chainId)], revokeReason: reason)
  }

  /// "Disable Account" menu action: third-party chains use DISABLE_THIRD_PARTY, others DISABLE_SINGLE_NETWORK (:224-230).
  private func disableAccount(_ chainId: Int) {
    let delegation = delegations.first { $0.chainId == chainId }
    presentRevoke(chainId: chainId, reason: (delegation?.isThirdPartyDelegated ?? false) ? .disableThirdParty : .disableSingleNetwork)
  }

  /// openAddressInBlockExplorer: `<explorer>/address/<address>`.
  private func viewOnExplorer(_ chainId: Int) {
    guard let base = networks[chainId]?.defaultExplorer?.url,
          let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + address) else { return }
    openURL(url)
  }

  /// handleToggleSmartWallet (:181-215).
  private func toggleSmartWallet() {
    if isSmartWalletDisabled {
      setEnabled(true, address)
      isSmartWalletDisabled = false
      return
    }

    if let error = snapshot.refreshError {
      Log.warn("Delegation refresh failed; using the last revoke snapshot: \(error.localizedDescription)")
    }
    let toRevoke = rainbowDelegations.map { DelegationToRevoke(chainId: $0.chainId) }
    if toRevoke.isEmpty {
      setEnabled(false, address)
      isSmartWalletDisabled = true
      return
    }

    // The revoke panel disables the preference only after every chain was revoked.
    let accountAddress = address
    let persist = setEnabled
    revokeRequest = RevokeDelegationRequest(
      account: account, delegationsToRevoke: toRevoke, revokeReason: .disableSmartWallet,
      onSuccess: { persist(false, accountAddress) })
  }

  // MARK: Dev settings (IS_DEV only)

  private func showChainState(_ chainId: Int) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let json = delegations.first { $0.chainId == chainId }
      .flatMap { try? encoder.encode($0) }
      .flatMap { String(data: $0, encoding: .utf8) } ?? "undefined"
    devAlert = DevAlert(title: chainName(chainId), message: "Current Chain State: \(json)")
  }

  private func refreshData(_ chainId: Int) {
    guard let refreshChainData else { return }
    let name = chainName(chainId)
    Task { @MainActor in
      do {
        devAlert = DevAlert(title: "Refreshed Data for \(name)", message: try await refreshChainData(address, chainId))
      } catch {
        devAlert = DevAlert(title: "Error Refreshing Data for \(name)", message: error.localizedDescription)
      }
    }
  }
}

// MARK: - SmartWalletStatusBadge (:55-113)

private struct SmartWalletStatusBadge: View {
  let isActive: Bool
  let text: String
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let borderColors = [
      Color(rnRed: 59, green: 127, blue: 255, opacity: 0.16),
      Color(rnRed: 183, green: 36, blue: 173, opacity: 0.16),
      Color(rnRed: 25, green: 0, blue: 45, opacity: 0.16),
    ]
    // theme brightRed: #FF5252 dark, #FF7171 light (styles/colors.ts:24,104).
    let inactive = colorScheme == .dark ? Color(hex: 0xFF5252) : Color(hex: 0xFF7171)
    HStack(spacing: 4) {
      Text(text)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 13))
        .tracking(0.51)
        .rainbowForeground(isActive ? .labelSecondary : .labelTertiary)
        .lineLimit(1)
        .frame(height: 13)
        .offset(y: 1)
      ZStack {
        Circle().fill(isActive ? Color.green60 : inactive)
        Circle().strokeBorder(Color.white.opacity(0.15), lineWidth: 1.333)
        RText(isActive ? "􀆅" : "􀆄", RainbowType(size: 8, lineHeight: 8, tracking: 0, weight: .black), color: .white)
      }
      .frame(width: 16, height: 16)
    }
    .padding(.leading, 9).padding(.trailing, 5.5).padding(.vertical, 7)
    .overlay {
      RoundedRectangle(cornerRadius: 40, style: .continuous).strokeBorder(
        LinearGradient(colors: borderColors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.667)
    }
    .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text)
  }
}

// MARK: - Menu / MenuItem (screens/SettingsSheet/components/Menu.tsx, MenuItem.tsx)

/// `<Menu>`: Stack space 8; card Box (radius, 12px shadow) with a trailing description (paddingH 16, top 17).
private struct DelegationMenuCard<Content: View, Description: View>: View {
  var background: Color = RColor.surfaceSecondaryElevated
  var radius: CGFloat = 18
  @ViewBuilder let description: () -> Description
  @ViewBuilder let content: () -> Content

  init(background: Color = RColor.surfaceSecondaryElevated, radius: CGFloat = 18,
       @ViewBuilder description: @escaping () -> Description, @ViewBuilder content: @escaping () -> Content) {
    self.background = background
    self.radius = radius
    self.description = description
    self.content = content
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0, content: content)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(background).rainbowShadow(RShadow.s12))
        .rainbowBackgroundMode(.card)
      description().padding(.horizontal, 16).padding(.top, 17).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

extension DelegationMenuCard where Description == EmptyView {
  init(background: Color = RColor.surfaceSecondaryElevated, radius: CGFloat = 18, @ViewBuilder content: @escaping () -> Content) {
    self.init(background: background, radius: radius, description: { EmptyView() }, content: content)
  }
}

/// `<MenuItem>`: fixed height, horizontal 16, left slot (46 wide; 34 with a centered 28 SF symbol), title + label stack gap 8,
/// right slot after 8 + gap 9.
private struct DelegationMenuItem<Left: View, Right: View>: View {
  let size: CGFloat
  var hasSfSymbol = false
  let title: String
  var titleWeight: RainbowWeight = .semibold
  var isLink = false
  var label: String?
  @ViewBuilder let left: () -> Left
  @ViewBuilder let right: () -> Right

  private let itemType = RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold)

  var body: some View {
    HStack(spacing: 0) {
      HStack(spacing: 0) {
        if hasSfSymbol {
          left().frame(width: 28).frame(width: 34, alignment: .leading)
        } else {
          left().frame(width: 46, alignment: .leading)
        }
        VStack(alignment: .leading, spacing: 8) {
          RText(title, itemType, weight: titleWeight, token: isLink ? .action : .primary, numberOfLines: 1)
          if let label { RText(label, .deprecated14, weight: .medium, token: .secondary60) }
        }
      }
      Spacer(minLength: 8)
      HStack(spacing: 9, content: right).padding(.leading, 8)
    }
    .padding(.horizontal, 16)
    .frame(height: size)
    .frame(maxWidth: .infinity)
    .contentShape(Rectangle())
  }
}

// MARK: - ChainImage (features/network/components/ChainImage.tsx:17-100)

/// Container size×size, circle-clipped in dark mode; badge size×1.6 offset (-Δ/2, -Δ/3). Renders nothing without a badge URL.
private struct DelegationChainIcon: View {
  let url: URL?
  let size: CGFloat
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    if let url {
      let iconSize = size * 1.6
      let diff = iconSize - size
      let image = AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
        .frame(width: iconSize, height: iconSize)
        .offset(x: -(diff / 2), y: -(diff / 3))
        .frame(width: size, height: size, alignment: .topLeading)
      if colorScheme == .dark {
        image.clipShape(Circle())
      } else {
        image
      }
    } else {
      Color.clear.frame(width: size, height: size)
    }
  }
}
