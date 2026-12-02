// Port of src/screens/change-wallet/ChangeWalletSheet.tsx
// ChangeWalletSheet.tsx:58,78-95,114-130,525-603,621-665; layout.ts:3-6:
// Floating, content-sized panel, first-visit edit hint, wallet rows and footer.
// AddressRow.tsx:103-115,141-185; AddressAvatar.tsx:63-82; FeatureHintTooltip.tsx:26-31,143-150,230-293.
// AddressRow.tsx:95-96,121-133,187-188,237-242; SelectedAddressBadge.tsx:6-19.
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import OSLog

struct ChangeWalletSheet: View {
  var currentAccountAddress: String? = nil
  var onChangeWallet: ((Account) -> Void)? = nil
  var watchOnly = false
  var hideReadOnlyWallets = false
  private var visibleWallets: [Account] { app.wallets.filter { !hideReadOnlyWallets || !$0.isReadOnly } }
  private var pinnedWallets: [Account] {
    pinStore.pinnedAddresses.compactMap { address in visibleWallets.first { $0.address == address } }
  }
  private var unpinnedWallets: [Account] {
    visibleWallets.filter { !pinStore.pinnedAddresses.contains($0.address) }.sorted {
      (pinStore.unpinnedAddresses.firstIndex(of: $0.address) ?? -1) < (pinStore.unpinnedAddresses.firstIndex(of: $1.address) ?? -1)
    }
  }
  private func isSelected(_ wallet: Account) -> Bool {
    if let currentAccountAddress { return wallet.address.caseInsensitiveCompare(currentAccountAddress) == .orderedSame }
    return wallet.id == app.selectedAccountID
  }

  // ChangeWalletSheet.tsx:118-130 uses useLiveWalletBalance for the selected account.
  private func balanceText(_ wallet: Account) -> String? {
    if wallet.id == app.selectedAccountID,
       liveBalance.address == wallet.address, liveBalance.currency == currencyCode,
       let display = liveBalance.display {
      return display
    }
    return balances[wallet.id]
  }
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var editMode = false
  @State private var editing: Account?
  @State private var removing: Account?
  @State private var error: String?
  @State private var balances: [UUID: String] = [:]
  @AppStorage(.experimental(.notifications)) private var notificationsEnabled: Bool
  @State private var settingsDestination: WalletSettingsDestination?
  @State private var pinStore = WalletPinStore.shared
  @State private var liveBalance = WalletLiveBalance.shared
  @State private var draggingAddress: String?
  @State private var initialPinnedAddressCount: Int?
  @State private var showEditHint = false
  @State private var dragOffset: CGFloat = 0
  @State private var scrollState = WalletListScrollState()
  @State private var panelDragActive: Bool?

  var body: some View {
    GeometryReader { geo in
      // PinnedWalletsGrid.tsx:34-37,90-98,136,239-245: three columns, 26pt gaps and two 18pt text lines.
      let avatarSize = floor(min(105, (geo.size.width - 108) / 3))
      let gridRows = (pinnedWallets.count + 2) / 3
      let gridHeight: CGFloat = gridRows == 0 ? 20 : 48 + CGFloat(gridRows) * (avatarSize + 24 + 36) + CGFloat(gridRows - 1) * 26
      // layout.ts:4-6; WalletList.tsx:107-117,153-156: footer reserves 91 - 24pt.
      let deviceHeight = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
      let panelHeight = min(690, deviceHeight - 100, 58 + (visibleWallets.isEmpty ? 0 : gridHeight + CGFloat(unpinnedWallets.count) * 64 + (pinnedWallets.isEmpty || unpinnedWallets.isEmpty ? 0 : 79) + 67))
      ZStack(alignment: .bottom) {
        RColor.shellBlackAlpha0_7
          .ignoresSafeArea()
          .onTapGesture { dismiss() }
        VStack(spacing: 0) {
          ZStack(alignment: .trailing) {
            RText(L.t("wallet.change_wallet.wallets"), .title20, weight: .heavy)
              .frame(maxWidth: .infinity)
            Button {
              withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)) { showEditHint = false }
              editMode.toggle()
            } label: {
              RText(L.t(editMode ? "button.done" : "button.edit"), .body17, color: RColor.blue)
                .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.pressAnimation())
          }
          .frame(height: 14)
          .padding(.top, 32).padding(.bottom, 12)
          ScrollView {
            // A zero-spacing stack: ScrollView's implicit stack would add ~8pt above the list.
            VStack(spacing: 0) {
            WalletListScrollProbe(state: scrollState).frame(height: 0)
            // WalletList.tsx:128-137
            if !visibleWallets.isEmpty {
            VStack(spacing: 0) {
              if pinnedWallets.isEmpty {
                Color.clear.frame(height: 20)
              } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 26), count: 3), spacing: 26) {
                  ForEach(pinnedWallets) { wallet in
                    pinnedWallet(wallet, width: geo.size.width)
                  }
                  ForEach(0..<((3 - pinnedWallets.count % 3) % 3), id: \.self) { _ in
                    Circle().fill(RBackground.fillQuaternary.resolve(mode: colorScheme == .dark ? .dark : .light, accent: nil).color).frame(width: avatarSize)
                      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                  }
                }.padding(.top, 20).padding(.bottom, 28)
                if !unpinnedWallets.isEmpty {
                  RColor.separatorSecondary.frame(height: 1)
                  RText(L.t("wallet.change_wallet.all_wallets"), .body17, weight: .heavy)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 28)
                }
              }
              ForEach(unpinnedWallets) { wallet in
                reorderable(wallet, pinned: false) { row(wallet) }
              }
            }
            .padding(.bottom, 67)
              .transition(.opacity)
            }
            }
          }
          .animation(.linear(duration: 0.075), value: visibleWallets.isEmpty)
          .scrollIndicators(.visible)
          // WalletList.tsx:146: scrollIndicatorInsets bottom FOOTER_HEIGHT - 24.
          .contentMargins(.bottom, 67, for: .scrollIndicators)
          .overlay(alignment: .bottom) {
            HStack {
              Spacer()
              Button {
                // ChangeWalletSheet.tsx:391-394 replaces this route with ADD_WALLET_NAVIGATOR.
                router.selectedTab = .wallet
                router.replace(.addWallet)
              } label: {
                HStack(spacing: 5) {
                  RText("􀅼", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy), token: .label)
                  RText(L.t("button.add"), .body17, weight: .heavy)
                }
                .foregroundStyle(RColor.label)
                .padding(.horizontal, 16).frame(height: 44)
                .background(RColor.blue, in: Capsule())
              }
              .accessibilityIdentifier("add-another-wallet-button")
              .buttonStyle(.pressAnimation())
            }
            .padding(.top, 24).frame(height: 91, alignment: .top)
            .background(LinearGradient(colors: [.clear, RColor.listPanelBackground], startPoint: .top, endPoint: .bottom))
          }
        }
        .padding(.horizontal, 20)
        .frame(height: panelHeight)
        .background(RColor.listPanelBackground)
        // ListPanel.tsx:472-476 Panel: borderRadius PANEL_BORDER_RADIUS with overflow hidden.
        .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 42, style: .continuous)
            .strokeBorder(RColor.separatorSecondary, lineWidth: 1)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
          Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
            .padding(.top, 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .offset(y: max(dragOffset, 0))
        .overlay(alignment: .topTrailing) {
          if showEditHint {
            editHint(width: min(geo.size.width * 0.9, 350))
              .padding(.top, 69)
              .padding(.trailing, 6)
              // FeatureHintTooltip.tsx:159-172
              .transition(.asymmetric(
                insertion: .opacity.animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5)),
                removal: .opacity.animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.3))
              ))
          }
        }
        .padding(.horizontal, 8)
        // ListPanel.tsx:36 PANEL_BOTTOM_OFFSET = max(safeAreaBottom + 5, 8); the host ignores safe areas, so read the window's.
        .padding(.bottom, max(TabBarMetrics.safeBottom + 5, 8))
      }
      .ignoresSafeArea()
      .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .global)
        .onChanged { value in
          if panelDragActive == nil {
            let scroll = scrollState.scrollView
            let velocity = scroll?.panGestureRecognizer.velocity(in: scroll) ?? .zero
            let atTop = scroll.map { $0.contentOffset.y <= -$0.adjustedContentInset.top + 0.5 } ?? true
            let startedInList = scroll.map { $0.convert($0.bounds, to: nil).contains(value.startLocation) } ?? false
            panelDragActive = (!startedInList || atTop) && value.translation.height > 0
              && value.translation.height > abs(value.translation.width)
              && (!startedInList || velocity == .zero || (velocity.y > 0 && velocity.y > abs(velocity.x)))
          }
          if panelDragActive == true { dragOffset = max(0, value.translation.height) }
        }
        .onEnded { value in
          if panelDragActive == true && (value.translation.height > 60 || value.predictedEndTranslation.height > 200) {
            dismiss()
          } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 }
          }
          panelDragActive = nil
        }, including: editMode ? .subviews : .all)
    }
    .onAppear {
      if initialPinnedAddressCount == nil { initialPinnedAddressCount = pinStore.pinnedAddresses.count }
      if !pinStore.hasShownEditHintTooltip {
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5)) { showEditHint = true }
        pinStore.markEditHintShown()
      }
    }
    .overlay {
      if let wallet = editing {
        WalletProfileModal(address: wallet.address, initialName: wallet.label ?? "", submitTitle: L.t("button.done"),
                           initialEmoji: wallet.emoji, initialColorIndex: wallet.colorIndex,
                           onAvatarChange: { emoji, color in
          app.account?.emoji = emoji
          app.account?.colorIndex = color
        }) { name in
          app.rename(wallet, label: name)
          editing = nil
        } onCancel: { editing = nil }
      }
    }
    .panModalSheet(item: $settingsDestination, backdropOpacity: 1, showsHandle: false,
                   springDamping: 1) { destination in
      SettingsSheet(route: destination.route)
    }
    // ChangeWalletSheet.tsx:324-330 supplies the confirmation as a message, not a title.
    .confirmationDialog("", isPresented: Binding(
      get: { removing != nil }, set: { if !$0 { removing = nil } }
    ), titleVisibility: .hidden) {
      Button(L.t("wallet.action.remove"), role: .destructive) {
        if let wallet = removing {
          do { try app.remove(wallet); if app.account == nil { dismiss() } }
          catch { self.error = error.localizedDescription }
        }
        removing = nil
      }
      Button(L.t("button.cancel"), role: .cancel) { removing = nil }
    } message: { Text(L.t("wallet.action.remove_confirm")) }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .task(id: "\(app.wallets.map(\.id))|\(currencyCode)") { await loadBalances() }
    .task(id: "\(app.wallets.map(\.id))|\(hideReadOnlyWallets)|\(currencyCode)") {
      // ChangeWalletSheet.tsx:78-80,152-165 snapshots pins at sheet entry, but counts every wallet.
      if initialPinnedAddressCount == nil { initialPinnedAddressCount = pinStore.pinnedAddresses.count }
      do {
        try await pinStore.autoPin(wallets: visibleWallets, allAddresses: app.wallets.map(\.address),
                                   currency: currencyCode, initialPinnedAddressCount: initialPinnedAddressCount ?? 0)
      }
      catch is CancellationError { }
      catch { Log.warn("[wallet] Auto-pin failed: \(error.localizedDescription)") }
    }
  }

  private func row(_ wallet: Account) -> some View {
    Group {
      if editMode {
        rowContent(wallet)
      } else {
        NativeContextMenu(title: walletMenuTitle(wallet), actions: { walletMenuActions(wallet) }) {
          Button {
            selectWallet(wallet)
          } label: {
            rowContent(wallet)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }
    }
  }

  private func selectWallet(_ wallet: Account) {
    guard !isSelected(wallet) || (watchOnly && onChangeWallet != nil) else { return }
    if let onChangeWallet {
      if watchOnly { app.select(wallet) }
      onChangeWallet(wallet)
    } else if !watchOnly {
      app.select(wallet)
    }
    dismiss()
  }

  private func walletMenuTitle(_ wallet: Account, firstSectionLength: Int = 6) -> String {
    let label = walletNameWithoutEmoji(wallet.label ?? "")
    return label.isEmpty ? AccountProfile.abbreviateAddress(wallet.address, truncationLength: 4, firstSectionLength: firstSectionLength) : label
  }

  private func rowContent(_ wallet: Account) -> some View {
    HStack(spacing: 0) {
      if editMode {
        Image(systemName: "line.3.horizontal").foregroundStyle(RColor.labelQuaternary).padding(.trailing, 8)
      }
      Group {
        if let url = wallet.avatarURL {
          AccountAvatarImage(url: url) { RColor.Legacy.skeleton }
            .clipShape(Circle())
        } else {
          Text(wallet.emoji).font(.system(size: 17, weight: .heavy))
            .frame(width: 40, height: 40).background(wallet.accentColor, in: Circle())
        }
      }
      .frame(width: 40, height: 40)
      .rainbowShadow(RShadow.s12)
      VStack(alignment: .leading, spacing: 10) {
        RText(walletMenuTitle(wallet), .body17,
              resolvedColor: { [self] mode, contextAccent in isSelected(wallet) ? .blue50 : RForeground.label.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1)
          .accessibilityIdentifier("change-wallet-address-row-label-\(walletMenuTitle(wallet))")
        if let balance = balanceText(wallet) {
          RText(balance, .caption13, token: .labelSecondary, numberOfLines: 1)
        } else {
          RText(L.t("wallet.change_wallet.loading_balance"), .caption13, token: .labelSecondary, numberOfLines: 1)
        }
      }
      .padding(.leading, 10).padding(.trailing, 8)
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 10) {
        if wallet.isReadOnly {
          if editMode {
            RText("􀋮", RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .bold), token: .labelTertiary)
          } else {
            RText(L.t("wallet.change_wallet.watching"), .caption13, weight: .bold, token: .labelTertiary)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .background(RColor.Legacy.blueGreyDark.opacity(0.03), in: Capsule())
              .overlay(Capsule().strokeBorder(RColor.separatorTertiary, lineWidth: 1))
          }
        }
        if wallet.ledgerDeviceID != nil {
          if editMode {
            RText("􀤃", RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .bold), token: .labelTertiary)
          } else {
            HStack(spacing: 4) {
              RText("􀤃", RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .bold), token: .labelTertiary)
              RText(L.t("wallet.change_wallet.ledger"), .caption13, weight: .bold, token: .labelTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RColor.Legacy.blueGreyDark.opacity(0.03), in: Capsule())
            .overlay(Capsule().strokeBorder(RColor.separatorTertiary, lineWidth: 1))
          }
        }
        if !wallet.isReadOnly && !editMode && Self.showsDelegation && DelegationStatusClient.enabled(remoteConfig: remoteConfig) {
          WalletDelegationBadge(address: wallet.address)
        }
        if editMode {
          Button { pinStore.pin(wallet.address) } label: {
            RText("􀎧", RainbowType(size: 12, lineHeight: 15, tracking: 0, weight: .heavy), color: RColor.blue, align: .center)
              .frame(width: 28, height: 28).background(RColor.fill, in: Circle()).frame(width: 44, height: 44)
          }
          menu(wallet)
        } else if isSelected(wallet) {
          RText("􀆅", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), color: RForeground.label.resolve(mode: .dark), align: .center)
            .frame(width: 22, height: 22)
            .background(Color.blue50, in: Circle()).rainbowShadow(RShadow.s12)
        }
      }
    }
    // AddressRow.tsx:141-142: the 64pt row box top-aligns its content (Inline at the top, 24pt below).
    .frame(height: 64, alignment: .top).contentShape(Rectangle())
  }

  private func menu(_ wallet: Account) -> some View {
    NativeContextMenu(title: walletMenuTitle(wallet), primaryAction: true, actions: { walletMenuActions(wallet) }) {
      RText("􀍠", RainbowType(size: 12, lineHeight: 15, tracking: 0, weight: .heavy), token: .labelQuaternary, align: .center)
        .frame(width: 28, height: 28)
        .background(RColor.fill, in: Circle()).frame(width: 44, height: 44)
    }
  }

  @ViewBuilder
  private func reorderable<Content: View>(_ wallet: Account, pinned: Bool, @ViewBuilder content: () -> Content) -> some View {
    if editMode {
      content()
        .onDrag {
          // WalletList.tsx:81-84,91-94
          UIImpactFeedbackGenerator(style: .light).impactOccurred()
          draggingAddress = wallet.address
          return NSItemProvider(object: wallet.address as NSString)
        }
        .onDrop(of: [.text], delegate: WalletReorderDelegate(
          address: wallet.address, pinned: pinned, draggingAddress: $draggingAddress,
          store: pinStore, currentOrder: (pinned ? pinnedWallets : unpinnedWallets).map(\.address)))
    } else {
      content()
    }
  }

  private func pinnedWallet(_ wallet: Account, width: CGFloat) -> some View {
    pinnedWalletContent(wallet, width: width)
      .onDrag {
        guard editMode else { return NSItemProvider() }
        // WalletList.tsx:81-84,91-94
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        draggingAddress = wallet.address
        return NSItemProvider(object: wallet.address as NSString)
      }
      .onDrop(of: [.text], delegate: WalletReorderDelegate(
        address: wallet.address, pinned: true, draggingAddress: $draggingAddress,
        store: pinStore, currentOrder: pinnedWallets.map(\.address), enabled: editMode))
      .overlay {
        if !editMode {
          NativeContextMenu(title: walletMenuTitle(wallet), actions: { walletMenuActions(wallet) }) {
            Button { selectWallet(wallet) } label: {
              Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.92))
          }
        }
      }
  }

  private func pinnedWalletContent(_ wallet: Account, width: CGFloat) -> some View {
    let size = floor(min(105, (width - 108) / 3))
    return VStack(spacing: 12) {
        ZStack(alignment: .bottomTrailing) {
          Group {
            if let url = wallet.avatarURL {
              AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
            } else {
              Text(wallet.emoji).font(.system(size: 38, weight: .heavy))
                .frame(width: size, height: size).background(wallet.accentColor, in: Circle())
            }
          }
          .frame(width: size, height: size)
          .overlay(Circle().strokeBorder(isSelected(wallet) ? Color.blue50 : .clear, lineWidth: 4))
          if isSelected(wallet) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
              .foregroundStyle(.white).frame(width: 22, height: 22).background(Color.blue50, in: Circle())
              .padding(4)
          }
          if editMode {
            Button { pinStore.unpin(wallet.address) } label: {
              Image(systemName: "minus").font(.system(size: 12, weight: .heavy))
                .frame(width: 28, height: 28).background(.ultraThinMaterial, in: Circle())
            }.accessibilityLabel(L.t("wallet.action.remove"))
          }
        }
      // PinnedWalletsGrid.tsx:136-137
      .jiggle(enabled: editMode)
      HStack(spacing: 4) {
        if wallet.ledgerDeviceID != nil { RText("􀤃", .caption13, token: .labelTertiary) }
        if wallet.isReadOnly { RText("􀋮", .caption13, token: .labelTertiary) }
        if !wallet.isReadOnly && Self.showsDelegation && DelegationStatusClient.enabled(remoteConfig: remoteConfig) {
          WalletDelegationBadge(address: wallet.address, compact: true)
        }
        RText(walletMenuTitle(wallet, firstSectionLength: 4), .caption13, weight: .bold, token: .label, numberOfLines: 1)
          .truncationMode(.middle)
          .accessibilityIdentifier("change-wallet-address-row-label-\(walletMenuTitle(wallet, firstSectionLength: 4))")
      }
      if let balance = balanceText(wallet) {
        RText(balance, .caption13, token: .labelSecondary, numberOfLines: 1)
      } else {
        RText(L.t("wallet.change_wallet.loading_balance"), .caption13, token: .labelSecondary, numberOfLines: 1)
      }
    }.frame(maxWidth: .infinity).contentShape(Rectangle())
  }

  private func walletMenuActions(_ wallet: Account) -> [UIMenuElement] {
    var actions: [UIMenuElement] = [
      UIAction(title: L.t("wallet.change_wallet.address_menu.edit"), image: UIImage(systemName: "pencil")) { _ in app.select(wallet); editing = wallet },
      UIAction(title: L.t("wallet.change_wallet.address_menu.copy"), image: UIImage(systemName: "doc.fill")) { _ in UIPasteboard.general.string = wallet.address }
    ]
    if !wallet.isReadOnly {
      actions.append(UIAction(title: L.t("wallet.change_wallet.address_menu.settings"), image: UIImage(systemName: "key.fill")) { _ in
        settingsDestination = WalletSettingsDestination(route: .walletBackup(wallet))
      })
    }
    if notificationsEnabled {
      actions.append(UIAction(title: L.t("wallet.change_wallet.address_menu.notifications"), image: UIImage(systemName: "bell.fill")) { _ in
        settingsDestination = WalletSettingsDestination(route: .walletNotifications(wallet))
      })
    }
    actions.append(UIAction(title: L.t("wallet.change_wallet.address_menu.remove"), image: UIImage(systemName: "trash.fill"), attributes: .destructive) { _ in removing = wallet })
    return actions
  }

  private static var showsDelegation: Bool {
    #if DEBUG
    true
    #else
    Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    #endif
  }

  private func editHint(width: CGFloat) -> some View {
    HStack(alignment: .center, spacing: 12) {
      RText("\u{100371}", .body17, weight: .heavy, color: RColor.FeatureHint.accent)
        .frame(width: 36, height: 36)
        // src/components/tooltips/FeatureHintTooltip.tsx:262-263.
        .background(LinearGradient(colors: [RColor.FeatureHint.accent.reinterpretedAsSRGB().opacity(0x1F / 255.0), RColor.FeatureHint.accent.reinterpretedAsSRGB().opacity(0x14 / 255.0)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 0) {
        RText(L.t("wallet.change_wallet.edit_hint_tooltip.title"), .sub15, weight: .heavy, color: RColor.grey80, numberOfLines: 1)
        Spacer(minLength: 0)
        (Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.prefix")) +
         Text(" ") + Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.action")).foregroundColor(RColor.blue) +
         Text(" ") + Text(L.t("wallet.change_wallet.edit_hint_tooltip.subtitle.suffix")))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 13))
          .tracking(0.51)
          .foregroundStyle(RColor.grey60)
          .lineLimit(1)
          .modifier(CapsizeTrim(size: 13, lineHeight: 18))
      }
      .padding(.vertical, 4)
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: 36)
      Button {
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)) { showEditHint = false }
      } label: {
        RText("􀆄", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), color: RColor.grey60, align: .center)
          .frame(width: 28, height: 36)
      }
      .accessibilityLabel(L.t("button.dismiss"))
    }
    .padding(.horizontal, 16)
    .frame(width: width, height: 68)
    .background(RColor.FeatureHint.background, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(alignment: .topTrailing) {
      Path { path in
        path.move(to: CGPoint(x: 0, y: 10))
        path.addQuadCurve(to: CGPoint(x: 4, y: 6), control: CGPoint(x: 0, y: 10))
        path.addLine(to: CGPoint(x: 6, y: 4))
        path.addQuadCurve(to: CGPoint(x: 14, y: 4), control: CGPoint(x: 10, y: 0))
        path.addLine(to: CGPoint(x: 16, y: 6))
        path.addQuadCurve(to: CGPoint(x: 20, y: 10), control: CGPoint(x: 20, y: 10))
        path.closeSubpath()
      }
        .fill(RColor.FeatureHint.background)
        .frame(width: 20, height: 10)
        .offset(x: -26, y: -10)
        .allowsHitTesting(false)
    }
    .shadow(color: RColor.shellBlackAlpha0_3, radius: 25, y: 10)
  }

  private func loadBalances() async {
    let wallets = app.wallets
    let addresses = wallets.map(\.address)
    let cached = WalletSummaryClient().cachedBalances(addresses: addresses, currency: currencyCode)
    for wallet in wallets {
      if let total = cached[wallet.address.lowercased()] {
        // useWalletBalances.ts:64 / useLiveWalletBalance.ts:53 format with convertAmountToNativeDisplay.
        balances[wallet.id] = AmountFormatting.nativeSignificantDisplay(total, currency: currency)
      }
    }
    guard !wallets.isEmpty else { return }
    do {
      let totals = try await WalletSummaryClient().balances(addresses: addresses, currency: currencyCode)
      guard !Task.isCancelled else { return }
      // useWalletTransactionCounts.ts:18-38: reconsider pins when summary data arrives.
      try await pinStore.autoPin(wallets: visibleWallets, allAddresses: addresses, currency: currencyCode,
                                 initialPinnedAddressCount: initialPinnedAddressCount ?? pinStore.pinnedAddresses.count)
      for wallet in wallets {
        if let total = totals[wallet.address.lowercased()] {
          balances[wallet.id] = AmountFormatting.nativeSignificantDisplay(total, currency: currency)
        }
      }
    } catch {
      if Task.isCancelled { return }
      Logger().error("[ChangeWallet] Balance refresh failed: \(error as NSError, privacy: .public)")
    }
  }
}

private final class WalletListScrollState {
  weak var scrollView: UIScrollView?
}

private struct WalletListScrollProbe: UIViewRepresentable {
  let state: WalletListScrollState

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    DispatchQueue.main.async { attach(view) }
    return view
  }

  func updateUIView(_ view: UIView, context: Context) {
    DispatchQueue.main.async { attach(view) }
  }

  private func attach(_ view: UIView) {
    var ancestor = view.superview
    while let current = ancestor {
      if let scroll = current as? UIScrollView {
        state.scrollView = scroll
        return
      }
      ancestor = current.superview
    }
  }
}

private struct WalletSettingsDestination: Identifiable {
  let id = UUID()
  let route: SettingsRoute
}

private struct WalletDelegationBadge: View {
  let address: String
  var compact = false
  @State private var delegations: [WalletDelegation] = []

  var body: some View {
    let disabled = !DelegationExecutionService.isEnabled(address: address)
    let delegated = delegations.contains(where: \.isRainbowDelegated)
    let thirdParty = delegations.contains(where: \.isThirdPartyDelegated)
    let key = disabled ? "disabled" : delegated ? "delegated" : thirdParty ? "alt_delegation" : "not_delegated"
    Group {
      if compact {
        RText("􀋦", RainbowType(size: 10, lineHeight: 13, tracking: 0, weight: .bold),
              token: disabled ? .red : delegated ? .green : thirdParty ? .labelTertiary : .labelQuaternary)
      } else {
        RText(L.t("wallet.change_wallet.\(key)"), .caption13, weight: .bold, color: .white)
          .padding(.horizontal, 8).padding(.vertical, 6)
          .background(disabled ? Color.red60 : delegated ? Color.green60 : RColor.grey60, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white20.opacity(0.25), lineWidth: 1))
      }
    }
      .task(id: address) {
        while !Task.isCancelled {
          do {
            delegations = try await WalletDelegation.loadActive(address: address)
          } catch {
            if Task.isCancelled { return }
            Logger().error("[ChangeWallet] Delegation refresh failed: \(error.localizedDescription, privacy: .public)")
          }
          // RN SDK dist/index.js:11496-11508,11528-11530 refreshes delegations every 30 seconds.
          do { try await Task.sleep(for: .seconds(30)) } catch { return }
        }
      }
  }
}

private struct WalletReorderDelegate: DropDelegate {
  let address: String
  let pinned: Bool
  @Binding var draggingAddress: String?
  let store: WalletPinStore
  let currentOrder: [String]
  var enabled = true

  func validateDrop(info: DropInfo) -> Bool { enabled }

  func dropEntered(info: DropInfo) {
    guard let draggingAddress, draggingAddress != address,
          let from = currentOrder.firstIndex(of: draggingAddress),
          let to = currentOrder.firstIndex(of: address) else { return }
    var order = currentOrder
    order.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    // WalletList.tsx:91-94,135-140
    withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 800, damping: 36)) {
      if pinned { store.reorderPinned(order) }
      else { store.reorderUnpinned(order) }
    }
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }

  func performDrop(info: DropInfo) -> Bool {
    draggingAddress = nil
    return true
  }
}
