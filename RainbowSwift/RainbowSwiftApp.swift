import SwiftUI

@main
struct RainbowSwiftApp: App {
  @UIApplicationDelegateAdaptor(NotificationAppDelegate.self) private var notificationAppDelegate
  @State private var app: AppModel
  @State private var router: AppRouter
  @State private var activity = ActivityStore()
  @State private var remoteConfig = RemoteConfigStore.shared
  @State private var walletConnect = WalletConnectService.shared
  @State private var deepLinkError: String?
  @AppStorage(.theme) private var theme: String
  @Environment(\.scenePhase) private var scenePhase

  init() {
    EmuProxyURLProtocol.registerIfEnabled()
    _ = KeyboardFrameTracker.shared
    _ = PanModalKeyboardFrameTracker.shared
    let model = AppModel()
    TestLaunch.prepare(model)
    _app = State(initialValue: model)
    _router = State(initialValue: AppRouter(app: model))
  }

  var body: some Scene {
    WindowGroup {
      observedRootContent
        // Routes.ios.tsx:286-289,295; config.tsx:63-92 uses the native scroll interaction default.
        .panModalSheet(item: Binding<WalletConnectService.Proposal?>(get: {
          guard case .proposal(let proposal) = walletConnect.requestQueue.presentation(proposals: walletConnect.proposals, notice: walletConnect.notice) else { return nil }
          return proposal
        }, set: { _ in }), topOffset: 0, background: .clear, showsHandle: false) { proposal in
          WalletConnectApprovalSheet(input: .proposal(proposal)).environment(app)
        }
        .panModalSheet(item: Binding<DappRequest?>(get: {
          guard case .request(let request) = walletConnect.requestQueue.presentation(proposals: walletConnect.proposals, notice: walletConnect.notice) else { return nil }
          switch request.kind {
          case .connect, .switchNetwork: return request
          default: return nil
          }
        }, set: { _ in }), topOffset: 0, background: .clear, showsHandle: false) { request in
          DappRequestPresenter(request: request, queue: walletConnect.requestQueue).environment(app).id(request.id)
        }
        .sheet(item: Binding<DappRequest?>(get: {
          guard case .request(let request) = walletConnect.requestQueue.presentation(proposals: walletConnect.proposals, notice: walletConnect.notice) else { return nil }
          switch request.kind {
          case .connect, .switchNetwork: return nil
          default: return request
          }
        }, set: { _ in })) { request in
          DappRequestPresenter(request: request, queue: walletConnect.requestQueue).environment(app)
            .id(request.id).interactiveDismissDisabled()
        }
        .panModalSheet(item: Binding<WalletConnectService.Notice?>(get: {
          guard case .notice(let notice) = walletConnect.requestQueue.presentation(proposals: walletConnect.proposals, notice: walletConnect.notice) else { return nil }
          return notice
        }, set: { value in
          if value == nil, case .notice = walletConnect.requestQueue.presentation(proposals: walletConnect.proposals, notice: walletConnect.notice) {
            walletConnect.dismissNotice()
          }
        }), onDismiss: { walletConnect.noticeDidDismiss() }, longFormHeight: noticeHeight, topOffset: 0,
           showsHandle: false) { notice in
          WalletConnectNoticeSheet(notice: notice)
        }
        .alert("WalletConnect", isPresented: Binding(get: { walletConnect.errorMessage != nil }, set: { if !$0 { walletConnect.errorMessage = nil } })) {
          Button(L.t("button.ok")) { walletConnect.errorMessage = nil }
        } message: { Text(walletConnect.errorMessage ?? "") }
        .task { await remoteConfig.run() }
        .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        // No app-wide tint: RN sets no window tintColor, so native menus, alerts, switches and carets keep their
        // system colours (menu icons in label colour, alert buttons and carets systemBlue, switches systemGreen).
    }
  }

  private var noticeHeight: PanModalHeight {
    if case .error(let key) = walletConnect.notice {
      return .fixed(key == "request_unsupported_methods" ? 250 : 270)
    }
    return .content
  }

  private var observedRootContent: some View {
    rootContent
      .alert("Unable to open link", isPresented: Binding(get: { deepLinkError != nil }, set: { if !$0 { deepLinkError = nil } })) {
        Button("OK") { deepLinkError = nil }
      } message: { Text(deepLinkError ?? "") }
      .task {
        NotificationHandler.shared.configure(app: app, router: router)
        DappProvider.shared.updateAccount(app.account)
        do { try walletConnect.configure() } catch { walletConnect.errorMessage = error.localizedDescription }
      }
      .task { await refreshCloudBackups() }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active { Task { await refreshCloudBackups() } }
      }
      .onChange(of: app.account) { _, account in
        DappProvider.shared.updateAccount(account)
        NotificationHandler.shared.walletReadinessChanged()
      }
      .onChange(of: app.onboardingComplete) { _, _ in NotificationHandler.shared.walletReadinessChanged() }
  }

  private var rootContent: some View {
    RootView()
      .environment(app)
      .environment(router)
      .environment(activity)
      .environment(remoteConfig)
      .overlay {
        if SandboxDiagnosticsOverlay.isAvailable { SandboxDiagnosticsOverlay() }
      }
      .modifier(RainbowToastMount(app: app, router: router, activity: activity, config: remoteConfig, theme: theme))
      .background(LedgerSigningWindowInstaller(theme: theme).frame(width: 0, height: 0))
      .background(OverlayWindowInstaller(theme: theme, makeWindow: { scene in
        let window = NotificationActivityWindow(windowScene: scene)
        window.router = router
        return window
      }, content: AnyView(NotificationActivityWindowContent()
        .environment(app).environment(router).environment(activity).environment(remoteConfig))).frame(width: 0, height: 0))
      .onOpenURL { url in
        Task { @MainActor in
          do {
            if let uri = DeepLinks.walletConnectURI(from: url) {
              try await WalletConnectService.shared.pair(uri: uri)
            } else {
              try TestDeepLinkHandler.handle(url, app: app, router: router)
            }
          } catch { deepLinkError = error.localizedDescription }
        }
      }
  }

  private func refreshCloudBackups() async {
    do { try await CloudBackupsState.shared.refresh() }
    catch { Log.error("[backups] Failed to refresh: \(error.localizedDescription)") }
  }
}


private final class NotificationActivityWindow: UIWindow {
  weak var router: AppRouter?

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard router?.notificationOverlay.activityPresented == true || router?.notificationOverlay.transaction != nil else { return nil }
    return super.hitTest(point, with: event)
  }
}

private struct NotificationActivityWindowContent: View {
  @Environment(AppRouter.self) private var router
  @Environment(AppModel.self) private var app
  @State private var retrySwap: (generation: Int, prefill: SwapPrefill)?

  var body: some View {
    ActivityOverlay(isPresented: Binding(
      get: { router.notificationOverlay.activityPresented },
      set: { router.notificationOverlay.activityPresented = $0 }
    ))
    .panModalSheet(item: Binding(get: { router.notificationOverlay.transaction }, set: { router.notificationOverlay.transaction = $0 }), onDismiss: {
      if let retry = retrySwap {
        retrySwap = nil
        router.retrySwap(after: retry.generation, prefill: retry.prefill)
      }
    }, longFormHeight: .content, cornerRadius: 39, backdropOpacity: 0.7,
       background: RColor.surfacePrimaryElevated, handleStyle: .slackBlur) { row in
      TransactionDetailsSheet(row: row) {
        retrySwap = (router.notificationOverlay.generation, row.swapRetryPrefill(assets: app.assetStore.userAssets ?? []))
        router.notificationOverlay.transaction = nil
      }
      .accessibilityIdentifier("transaction-details-sheet")
    }
  }
}

private struct ActivityOverlay: View {
  @Binding var isPresented: Bool
  var onDismiss: (() -> Void)? = nil
  var childLevel: Int? = nil
  var bottomInset: CGFloat = 0
  @State private var visible = false
  @State private var dragOffset: CGFloat = 0

  var body: some View {
    GeometryReader { geometry in
      let topOffset = geometry.safeAreaInsets.top + 15
      let sheetHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom - topOffset
      ZStack(alignment: .top) {
        if visible {
          RColor.shellBlackAlpha0_8
            .ignoresSafeArea()
            .onTapGesture { isPresented = false }
            .transition(.opacity)
          ActivityScreen(
            onSheetDragChanged: { dragOffset = $0 },
            onSheetDragEnded: { offset, velocity in
              if (abs(velocity) > 300 && velocity > 0) || (abs(velocity) <= 300 && offset >= sheetHeight / 2) {
                isPresented = false
              } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 }
              }
            }
          )
          .modifier(RootSheetPresenter(level: childLevel ?? -1, bottomInset: bottomInset))
          .accessibilityIdentifier(AppRouter.Sheet.activity.accessibilityIdentifier)
          .accessibilityAction(.escape) { isPresented = false }
          .frame(height: sheetHeight)
          .clipShape(RoundedRectangle(cornerRadius: 39, style: .continuous))
          .offset(y: topOffset + dragOffset)
          .transition(.move(edge: .bottom))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .ignoresSafeArea()
    }
    .onChange(of: isPresented, initial: true) { _, presented in
      if presented {
        dragOffset = 0
        withAnimation(.spring(response: 0.3, dampingFraction: 1)) { visible = true }
      } else if visible {
        withAnimation(.spring(response: 0.3, dampingFraction: 1), completionCriteria: .removed) {
          visible = false
        } completion: {
          if !isPresented { onDismiss?() }
        }
      }
    }
  }
}

struct RootView: View {
  @Environment(ActivityStore.self) private var activity
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var revokeRequest: RevokeDelegationRequest?
  @State private var delegationNetworks = Dictionary(uniqueKeysWithValues: BackendNetworksStore.currentNetworks.map { ($0.id, $0) })
  @AppStorage(.connectedToAnvil) private var connectedToAnvil: Bool
  @State private var notificationPending = false

  var body: some View {
    Group {
      if app.onboardingComplete {
        MainTabView()
      } else {
        OnboardingFlow()
      }
    }
    .environment(\.onboardingNotificationHandoff, { notificationPending = true })
    .overlay {
      if notificationPending {
        GeometryReader { geometry in
          ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            NotificationPermissionScreen(onDone: {
              app.completeOnboarding()
              notificationPending = false
            }, safeAreaBottom: geometry.safeAreaInsets.bottom)
            .clipShape(RoundedRectangle(cornerRadius: 39, style: .continuous))
            .ignoresSafeArea(.container, edges: .bottom)
          }
        }
        .transition(.move(edge: .bottom))
        .zIndex(1)
      }
    }
    .overlay {
      // RN helpers/RainbowContext.tsx exposes the Anvil connection in tests.
      if AppEnvironment.isTest {
        DevButton {
          connectedToAnvil.toggle()
          router.dismissAll()
          router.selectedTab = .wallet
        }.ignoresSafeArea()
      }
    }
    .shouldRevokeDelegation(account: app.account) { request in
      revokeRequest = request
    }
    .panModalSheet(item: $revokeRequest, topOffset: 0, cornerRadius: 0, background: .clear,
                   showsHandle: false, transitionDuration: 0.3, springDamping: 1) { request in
      RevokeDelegationPanel(request: request, networks: delegationNetworks,
        service: DelegationExecutionRevokeService(service: DelegationExecutionService(remoteConfig: remoteConfig), wallet: app.walletService),
        gas: DelegationMeteorologyGasSource())
        .presentationBackground(.clear)
        .task {
          do {
            let loaded = try await BackendNetworksClient().fetchNetworks()
            delegationNetworks = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
          } catch {
            Log.error("[networks] Failed to refresh delegation networks: \(error.localizedDescription)")
          }
        }
    }
    .task(id: connectedToAnvil) {
      if app.account != nil { await app.assetStore.refresh(account: { app.account }) }
    }
    .modifier(SessionEntryPromptSync())
    .animation(.spring(response: 0.3, dampingFraction: 1), value: notificationPending)
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { activity.clearAccount(); return }
      await activity.refresh(address: address)
    }
    .task(id: "\(app.account?.address ?? ""):\(activity.hasPendingTransactions)") {
      guard let address = app.account?.address, activity.hasPendingTransactions else { return }
      var delay = 1
      while !Task.isCancelled {
        do {
          if try await activity.pollPending(address: address) {
            Task {
              await app.assetStore.refresh(account: { app.account })
              await activity.refresh(address: address)
            }
          }
          delay = 1
        } catch {
          delay += 1
        }
        // RN useTransactionWatcher.ts:18-25 polls pending transactions every second.
        do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      }
    }
  }
}

// MARK: - Root tab shell (SwipeNavigator: scenes fill the screen, tab bar floats on top)

struct MainTabView: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.colorScheme) private var colorScheme
  @AppStorage(.experimental(.rnbwMembership)) private var membership: Bool
  @AppStorage(.experimental(.rnbwRewards)) private var rewards: Bool
  @State private var discoverSearch = DiscoverSearchIntent()
  @State private var bottomInset: CGFloat = 0

  var body: some View {
    ZStack(alignment: .bottom) {
      // sceneContainerStyle backgroundColor transparent; each scene paints its own background.
      Group {
        switch router.selectedTab {
        case .wallet:
          WalletView(onOpenActivity: { router.present(.activity) })
        case .discover:
          DiscoverScreen(searchIntent: discoverSearch)
        case .browser:
          // The browser toolbar sits above the floating tab bar (TAB_BAR_HEIGHT above the safe area).
          DappBrowserScreen()
            .safeAreaPadding(.bottom, TabBarMetrics.baseHeight + 6)
        case .activity:
          ActivityScreen(isTab: true)
        case .sports:
          SportsScreen()
        case .rnbw:
          if RainbowTab.showsMembership {
            MembershipScreen().accessibilityIdentifier("rnbw-membership-screen")
          } else {
            RewardsScreen().accessibilityIdentifier("rnbw-rewards-screen")
          }
        }
      }
      .transaction { $0.animation = nil } // animationEnabled: false

      SwipeNavigatorTabBar(accent: app.accentColor, discoverSearch: discoverSearch)
      .onChange(of: membership || rewards || remoteConfig.bool("rnbw_membership_enabled") || remoteConfig.bool("rnbw_rewards_enabled")) { _, enabled in
        if !RainbowTab.showsRnbw && router.selectedTab == .rnbw { router.selectedTab = .wallet }
      }
    }
    .ignoresSafeArea(.keyboard)
    .background(router.selectedTab.backgroundColor(isDark: colorScheme == .dark).ignoresSafeArea())
    .background(GeometryReader { geometry in
      Color.clear.onAppear { bottomInset = geometry.safeAreaInsets.bottom }
        .onChange(of: geometry.safeAreaInsets.bottom) { _, value in bottomInset = value }
    })
    .modifier(RootSheetPresenter(level: 0, bottomInset: bottomInset))
    .watchingModeAlert(inSheet: false)
  }
}

private struct RootSheetPresenter: ViewModifier {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  let level: Int
  let bottomInset: CGFloat

  func body(content: Content) -> some View {
    content
      .overlay {
        ActivityOverlay(isPresented: Binding(
          get: { router.sheet(at: level) == .activity },
          set: { if !$0 { router.dismissSheet(at: level, matching: .activity) } }
        ), onDismiss: { router.sheetDidDismiss(at: level) }, childLevel: level + 1, bottomInset: bottomInset)
      }
      .rainbowSheet(item: route(kind: .sheet), onDismiss: { router.sheetDidDismiss(at: level) }, content: presentChild)
      .rainbowFullScreenCover(item: route(kind: .cover), onDismiss: { router.sheetDidDismiss(at: level) }, content: presentChild)
      .panModalSheet(item: route(kind: .pan), onDismiss: { router.sheetDidDismiss(at: level) },
                     longFormHeight: modalHeight, topOffset: modalTopOffset,
                     cornerRadius: modalCornerRadius, backdropOpacity: modalBackdrop,
                     background: modalBackground, showsHandle: modalShowsHandle,
                     handleStyle: modalHandleStyle, allowsDragToDismiss: modalDismissible,
                     allowsTapToDismiss: modalDismissible, interactWithScrollView: modalScrollInteraction,
                     shortFormHeight: modalShortHeight, transitionDuration: 0.3, springDamping: 1,
                     avoidsKeyboard: modalAvoidsKeyboard, content: presentChild)
  }

  private func presentChild(_ sheet: AppRouter.Sheet) -> AnyView {
    AnyView(present(sheet).modifier(RootSheetPresenter(level: level + 1, bottomInset: bottomInset)))
  }

  private enum RouteKind { case sheet, cover, pan }

  private func kind(_ sheet: AppRouter.Sheet) -> RouteKind {
    switch sheet {
    case .send: .sheet
    case .cash, .rewards, .membership: .cover
    default: .pan
    }
  }

  private func route(kind: RouteKind) -> Binding<AppRouter.Sheet?> {
    Binding(get: { router.sheet(at: level).flatMap { $0 != .activity && self.kind($0) == kind ? $0 : nil } },
            set: { value in
              if value == nil, let route = router.sheet(at: level), self.kind(route) == kind {
                router.dismissSheet(at: level, matching: route)
              }
            })
  }

  private var modalHeight: PanModalHeight {
    switch router.sheet(at: level) {
    case .walletError: .fixed(370 + bottomInset)
    case .externalLink: .fixed(380)
    case .wcNotice(.error(let key)): .fixed(key == "request_unsupported_methods" ? 250 : 270)
    // ConnectedDappsSheet.js:52-70 is a content-sized <Sheet> (rows + insets.bottom), not a full-height modal.
    case .wcNotice, .noNeedWC, .iconUnlock, .connectedApps: .content
    default: .full
    }
  }

  private var modalTopOffset: CGFloat? {
    switch router.sheet(at: level) {
    case .swap, .perps, .polymarket, .polymarketAccount, .staking, .rnbwAirdrop, .fiatOnRamp,
         .changeWallet, .airdrops, .rewardsEstimate, .polymarketDescription, .spotExcluded,
         .wcNotice, .noNeedWC: 0
    default: nil
    }
  }

  private var modalCornerRadius: CGFloat {
    switch router.sheet(at: level) {
    case .perps, .polymarket, .polymarketAccount, .staking, .rnbwAirdrop, .fiatOnRamp: screenCornerRadius
    case .swap, .changeWallet, .airdrops, .rewardsEstimate, .polymarketDescription, .spotExcluded: 0
    default: 39
    }
  }

  private var modalBackdrop: Double {
    switch router.sheet(at: level) {
    case .swap: 0.9
    case .perps, .polymarket, .polymarketAccount, .staking, .rnbwAirdrop, .fiatOnRamp, .receive, .settings,
         .registerENS, .addWallet, .chooseWalletGroup, .importWallet, .pairHardware, .learn, .notificationPermission: 1
    case .profile(_, false): 1
    default: 0.7
    }
  }

  private var modalBackground: Color {
    switch router.sheet(at: level) {
    case .swap, .changeWallet, .airdrops, .rewardsEstimate, .polymarketDescription, .spotExcluded: .clear
    // AddWalletNavigator.tsx:27-30: SimpleSheet and its container use surfaceSecondary.
    case .addWallet: RColor.surfaceSecondary
    // ReceiveModal.js:70-73: SimpleSheet backgroundColor rgba(0,0,0,0.85).
    case .receive: RColor.shellBlack.opacity(0.85)
    case .walletError: RColor.surfaceSecondaryElevated
    default: RColor.surfacePrimaryElevated
    }
  }

  private var modalShowsHandle: Bool {
    switch router.sheet(at: level) {
    case .walletError, .restore, .externalLink, .profile, .iconUnlock: true
    default: false
    }
  }

  private var modalHandleStyle: PanModalHandleStyle {
    if case .externalLink = router.sheet(at: level) { return .slackBlur }
    return .sheet
  }

  private var modalDismissible: Bool { router.sheet(at: level) != .notificationPermission }

  // config.tsx:63-92,210-222,252-263; RNCMScreen.m:65 defaults scroll interaction to true.
  private var modalScrollInteraction: Bool {
    switch router.sheet(at: level) {
    case .swap, .airdrops: false
    default: true
    }
  }

  private var modalAvoidsKeyboard: Bool {
    switch router.sheet(at: level) {
    case .swap, .perps, .addWallet, .importWallet: false
    default: true
    }
  }

  private var modalShortHeight: CGFloat? {
    if case .profile(_, true) = router.sheet(at: level) { return 281 }
    return nil
  }

  private func present(_ sheet: AppRouter.Sheet) -> some View {
    Group {
      switch sheet {
      case .send(let prefill): SendSheet(prefill: prefill)
      case .receive: ReceiveModal()
      case .changeWallet: ChangeWalletSheet()
      case .settings(let route): SettingsSheet(route: route)
      case .activity: EmptyView()
      case .swap(let prefill): SwapScreen(prefill: prefill)
      case .perps(let destination): PerpsNavigator(destination: destination)
      case .polymarket(let page, let destination, let category, let sportsScope):
        PolymarketNavigator(page: page, destination: destination, category: category, sportsScope: sportsScope)
      case .polymarketAccount:
        PolymarketNavigator(page: .portfolio, destination: nil, category: nil, sportsScope: nil)
      case .rewards: RewardsScreen()
      case .membership(let destination): MembershipScreen(destination: destination)
      case .iconUnlock(let icon):
        AppIconUnlockSheet(icon: icon) { router.presentAfterDismiss(.settings(.appIcon)) }
      case .staking: RnbwStakingScreen()
      case .airdrops: AirdropsSheet()
      case .rnbwAirdrop: RnbwAirdropScreen()
      case .registerENS(let mode, let name, let focus, let avatar):
        switch (mode, name) {
        case ("EDIT", let name?): RegisterENSFlow(editing: name, focus: focus)
        case ("RENEW", let name?): RegisterENSFlow(renewing: name, expiry: nil, avatarURL: avatar)
        case ("SET_NAME", let name?): RegisterENSFlow(settingPrimary: name, avatarURL: avatar) {
          Task { await app.assetStore.refresh(account: { app.account }) }
        }
        case ("SEARCH", _): RegisterENSFlow(initialName: name ?? "")
        default: RegisterENSFlow()
        }
      case .rewardsEstimate(let amount): RewardsEstimateSheet(estimatedAmount: amount)
      case .restore: RestoreSheet()
      case .notificationPermission:
        GeometryReader { geometry in
          NotificationPermissionScreen(onDone: { router.sheet = nil }, safeAreaBottom: geometry.safeAreaInsets.bottom)
        }
      case .walletError:
        WalletErrorSheet { router.presentAfterDismiss(.restore) }
      case .polymarketDescription(let description):
        PolymarketMarketDescriptionSheet(description: description)
      case .profile(let address, let isPreview):
        ProfileSheet(addressOrName: address, isPreview: isPreview)
      case .addWallet:
        AddWalletNavigator(isFirstWallet: false, onImported: { completion in
          router.dismissThen {
            router.selectedTab = .wallet
            if completion == .backupCloud { WalletBackupPromptRequest.shared.pending = true }
          }
        }, onGroupCreated: { router.sheet = nil })
      case .chooseWalletGroup:
        ChooseWalletGroup(onBack: { router.sheet = nil }, onComplete: { router.sheet = nil })
      case .pairHardware:
        PairHardwareWalletSheet()
      case .learn(let url):
        LearnWebViewScreen(url: url)
      case .spotExcluded:
        SpotPnlExcludedTokensSheet()
      case .externalLink(let url):
        ExternalLinkWarningSheet(url: url) { UIApplication.shared.open(url) }
      case .wcNotice(let notice):
        WalletConnectNoticeSheet(notice: notice)
      case .cash(let initialScreen, let showPaymentMethods):
        if let account = app.account {
          CashFlowScreen(walletAddress: account.address, walletService: app.walletService,
                         signupEnabled: remoteConfig.bool("cash_signup_enabled"),
                         isHardwareWallet: account.ledgerDeviceID != nil,
                         initialScreen: initialScreen, showPaymentMethods: showPaymentMethods,
                         onClose: { router.sheet = nil })
            .presentationBackground(.clear)
        }
      case .fiatOnRamp:
        if let account = app.account {
          GeometryReader { geo in
            FiatOnRampSheet(walletAddress: account.address, onClose: { router.sheet = nil }, safeAreaTop: geo.safeAreaInsets.top)
          }
        }
      case .connectedApps:
        ConnectedAppsSheet()
      case .noNeedWC:
        NoNeedWCSheet()
      case .importWallet(let watch):
        ImportOrWatchWalletSheet(type: watch ? .watch : .import) { _ in router.sheet = nil }
          .overlay(alignment: .top) {
            Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
              .padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true)
          }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(sheet.accessibilityIdentifier)
    .environment(app)
    .environment(router)
  }

}

private struct WatchingModeAlert: ViewModifier {
  @Environment(AppRouter.self) private var router
  @Environment(\.dismissThen) private var dismissThen
  let inSheet: Bool

  func body(content: Content) -> some View {
    content.background {
      Color.clear.alert(L.t("wallet.alert.this_wallet_in_watching_mode"), isPresented: Binding(
        get: { router.watchingAlertPresented && router.watchingAlertInSheet == inSheet },
        set: { if !$0 { router.watchingAlertPresented = false } }
      )) {
        Button(L.t("wallet.alert.finish_importing")) {
          if inSheet {
            dismissThen { router.dismissThen { router.present(.importWallet(watch: false)) } }
          } else {
            router.present(.importWallet(watch: false))
          }
        }
        Button(L.t("wallet.alert.nevermind"), role: .cancel) {}
      } message: {
        Text(L.t("wallet.alert.looks_like_imported_public_address"))
      }
      .tint(Color(uiColor: .label))
    }
  }
}

extension View {
  func watchingModeAlert(inSheet: Bool) -> some View {
    modifier(WatchingModeAlert(inSheet: inSheet))
  }
}

