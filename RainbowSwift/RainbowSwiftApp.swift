import SwiftUI

@main
struct RainbowSwiftApp: App {
  @UIApplicationDelegateAdaptor(NotificationAppDelegate.self) private var notificationAppDelegate
  @State private var app: AppModel
  @State private var router = AppRouter()
  @State private var activity = ActivityStore()
  @State private var remoteConfig = RemoteConfigStore.shared
  @State private var walletConnect = WalletConnectService.shared
  @State private var deepLinkError: String?
  @AppStorage("theme") private var theme = "system"
  @Environment(\.scenePhase) private var scenePhase

  init() {
    KeyboardFrameTracker.shared.start()
    let model = AppModel()
    // UI tests: `-UITestFreshInstall YES` starts from a clean install (RN e2e reinstalls the app per test);
    // `-UITestWatchAddress 0x…` then lands in the wallet watching that address.
    let defaults = UserDefaults.standard
    if defaults.bool(forKey: "UITestFreshInstall") {
      for wallet in model.wallets { try? model.remove(wallet) }
      // A reinstall also drops every persisted preference (language, theme, pinned coins…); launch arguments live in
      // the argument domain and survive this.
      if let domain = Bundle.main.bundleIdentifier { defaults.removePersistentDomain(forName: domain) }
      if let address = defaults.string(forKey: "UITestWatchAddress") {
        model.watch(address: address)
        model.completeOnboarding()
      }
    }
    _app = State(initialValue: model)
  }

  var body: some Scene {
    WindowGroup {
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
        .background(NotificationActivityWindowInstaller(app: app, router: router, activity: activity, config: remoteConfig, theme: theme).frame(width: 0, height: 0))
        .onOpenURL { url in
          Task { @MainActor in
            do {
              if let uri = DeepLinks.walletConnectURI(from: url) {
                try await WalletConnectService.shared.pair(uri: uri)
              } else {
                try DeepLinks.handleTestURL(url, app: app, router: router)
              }
            } catch { deepLinkError = error.localizedDescription }
          }
        }
        .alert("Unable to open link", isPresented: Binding(get: { deepLinkError != nil }, set: { if !$0 { deepLinkError = nil } })) {
          Button("OK") { deepLinkError = nil }
        } message: { Text(deepLinkError ?? "") }
        .task {
          NotificationHandler.shared.configure(app: app, router: router)
          DappProvider.shared.updateAccount(app.account)
          do { try walletConnect.configure() } catch { walletConnect.errorMessage = error.localizedDescription }
        }
        .task { try? await CloudBackupsState.shared.refresh() }
        .onChange(of: scenePhase) { _, phase in
          if phase == .active { Task { try? await CloudBackupsState.shared.refresh() } }
        }
        .onChange(of: app.account) { _, account in
          DappProvider.shared.updateAccount(account)
          NotificationHandler.shared.walletReadinessChanged()
        }
        .onChange(of: app.onboardingComplete) { _, _ in NotificationHandler.shared.walletReadinessChanged() }
        .sheet(item: Binding(get: { walletConnect.proposals.first }, set: { _ in })) { proposal in
          WalletConnectApprovalSheet(proposal: proposal).environment(app)
        }
        .sheet(item: Binding(get: { walletConnect.requestQueue.current }, set: { _ in })) { request in
          DappRequestPresenter(request: request, queue: walletConnect.requestQueue).environment(app)
            .id(request.id).interactiveDismissDisabled()
        }
        .sheet(item: Binding(get: {
          walletConnect.proposals.isEmpty && walletConnect.requestQueue.current == nil ? walletConnect.notice : nil
        }, set: { value in
          if value == nil && walletConnect.proposals.isEmpty && walletConnect.requestQueue.current == nil {
            walletConnect.dismissNotice()
          }
        }), onDismiss: { walletConnect.noticeDidDismiss() }) { notice in
          WalletConnectNoticeSheet(notice: notice)
        }
        .alert("WalletConnect", isPresented: Binding(get: { walletConnect.errorMessage != nil }, set: { if !$0 { walletConnect.errorMessage = nil } })) {
          Button(L.t("button.ok")) { walletConnect.errorMessage = nil }
        } message: { Text(walletConnect.errorMessage ?? "") }
        .task { await remoteConfig.run() }
        .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        .tint(Color.blue50)
    }
  }
}

private struct NotificationActivityWindowInstaller: UIViewRepresentable {
  let app: AppModel
  let router: AppRouter
  let activity: ActivityStore
  let config: RemoteConfigStore
  let theme: String

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> Anchor {
    let view = Anchor()
    view.isUserInteractionEnabled = false
    view.onWindowChange = { [weak view, weak coordinator = context.coordinator] in
      guard let scene = view?.window?.windowScene else { return }
      coordinator?.install(scene: scene, app: app, router: router, activity: activity, config: config, theme: theme)
    }
    return view
  }

  func updateUIView(_ view: Anchor, context: Context) {
    if let scene = view.window?.windowScene {
      context.coordinator.install(scene: scene, app: app, router: router, activity: activity, config: config, theme: theme)
    }
  }

  static func dismantleUIView(_ view: Anchor, coordinator: Coordinator) {
    coordinator.window?.isHidden = true
    coordinator.window = nil
  }

  final class Anchor: UIView {
    var onWindowChange: (() -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); onWindowChange?() }
  }

  @MainActor final class Coordinator {
    var window: NotificationActivityWindow?

    func install(scene: UIWindowScene, app: AppModel, router: AppRouter, activity: ActivityStore, config: RemoteConfigStore, theme: String) {
      if window?.windowScene !== scene {
        window?.isHidden = true
        let next = NotificationActivityWindow(windowScene: scene)
        next.router = router
        next.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        next.backgroundColor = .clear
        let host = UIHostingController(rootView: NotificationActivityWindowContent()
          .environment(app).environment(router).environment(activity).environment(config))
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        next.rootViewController = host
        next.isHidden = false
        window = next
      }
      window?.overrideUserInterfaceStyle = theme == "dark" ? .dark : theme == "light" ? .light : .unspecified
    }
  }
}

private final class NotificationActivityWindow: UIWindow {
  weak var router: AppRouter?

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard router?.notificationActivityPresented == true || router?.notificationTransaction != nil else { return nil }
    return super.hitTest(point, with: event)
  }
}

private struct NotificationActivityWindowContent: View {
  @Environment(AppRouter.self) private var router
  @State private var dragOffset: CGFloat = 0
  @State private var retrySwapGeneration: Int?

  var body: some View {
    GeometryReader { geometry in
      let topOffset = geometry.safeAreaInsets.top + 15
      let sheetHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom - topOffset
      ZStack(alignment: .top) {
        if router.notificationActivityPresented {
          Color.black.opacity(0.8)
            .ignoresSafeArea()
            .onTapGesture { router.notificationActivityPresented = false }
            .transition(.opacity)
          ActivityScreen(
            onSheetDragChanged: { dragOffset = $0 },
            onSheetDragEnded: { offset, velocity in
              if (abs(velocity) > 300 && velocity > 0) || (abs(velocity) <= 300 && offset >= sheetHeight / 2) {
                router.notificationActivityPresented = false
              } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 }
              }
            }
          )
          .accessibilityIdentifier(AppRouter.Sheet.activity.accessibilityIdentifier)
          .accessibilityAction(.escape) { router.notificationActivityPresented = false }
          .frame(height: sheetHeight)
          .clipShape(RoundedRectangle(cornerRadius: 39, style: .continuous))
          .offset(y: topOffset + dragOffset)
          .transition(.move(edge: .bottom))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .ignoresSafeArea()
    }
    .animation(.spring(response: 0.3, dampingFraction: 1), value: router.notificationActivityPresented)
    .onChange(of: router.notificationActivityPresented) { _, presented in
      if presented { dragOffset = 0 }
    }
    .panModalSheet(item: Binding(get: { router.notificationTransaction }, set: { router.notificationTransaction = $0 }), onDismiss: {
      if let generation = retrySwapGeneration {
        retrySwapGeneration = nil
        guard generation == router.notificationGeneration else { return }
        router.selectedTab = .wallet
        router.presentSwap(nil)
      }
    }, longFormHeight: .content, cornerRadius: 39, backdropOpacity: 0.7,
       background: RColor.surfacePrimaryElevated, handleStyle: .slackBlur) { row in
      TransactionDetailsSheet(row: row) {
        retrySwapGeneration = router.notificationGeneration
        router.notificationTransaction = nil
      }
      .accessibilityIdentifier("transaction-details-sheet")
    }
  }
}

struct RootView: View {
  @Environment(ActivityStore.self) private var activity
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var revokeRequest: RevokeDelegationRequest?
  @State private var delegationNetworks = Dictionary(uniqueKeysWithValues: ((try? BackendNetworksClient.bundledNetworks()) ?? []).map { ($0.id, $0) })
  @AppStorage("connectedToAnvil") private var connectedToAnvil = false
  @AppStorage("onboarding.notification.pending") private var notificationPending = false

  var body: some View {
    Group {
      if app.onboardingComplete {
        MainTabView()
      } else {
        OnboardingFlow()
      }
    }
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
      if AppEnvironment.isTest {
        DevButton {
          connectedToAnvil.toggle()
          router.sheet = nil
          router.selectedTab = .wallet
        }.ignoresSafeArea()
      }
    }
    .shouldRevokeDelegation(account: app.account) { request in
      revokeRequest = request
    }
    .fullScreenCover(item: $revokeRequest) { request in
      RevokeDelegationPanel(request: request, networks: delegationNetworks,
        service: DelegationExecutionRevokeService(service: DelegationExecutionService(remoteConfig: remoteConfig), wallet: app.walletService),
        gas: DelegationMeteorologyGasSource())
        .presentationBackground(.clear)
        .task {
          if let loaded = try? await BackendNetworksClient().fetchNetworks() {
            delegationNetworks = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
          }
        }
    }
    .task(id: connectedToAnvil) {
      if app.account != nil { await app.refreshUserAssets() }
    }
    .modifier(SessionEntryPromptSync())
    .animation(.spring(response: 0.3, dampingFraction: 1), value: notificationPending)
    .onReceive(NotificationCenter.default.publisher(for: .pendingSendSaved)) { notification in
      if let transaction = notification.object as? PendingSend { activity.pendingSendSaved(transaction) }
    }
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
              await app.refreshUserAssets()
              await activity.refresh(address: address)
            }
          }
          delay = 1
        } catch {
          delay += 1
        }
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
  @AppStorage("experimental.RNBW Membership") private var membership = false
  @AppStorage("experimental.RNBW Rewards") private var rewards = false
  @State private var activityDragOffset: CGFloat = 0

  var body: some View {
    ZStack(alignment: .bottom) {
      // sceneContainerStyle backgroundColor transparent; each scene paints its own background.
      Group {
        switch router.selectedTab {
        case .wallet:
          WalletView(onOpenActivity: { router.present(.activity) })
        case .discover:
          DiscoverScreen()
        case .browser:
          // The browser toolbar sits above the floating tab bar (TAB_BAR_HEIGHT above the safe area).
          DappBrowserScreen()
            .safeAreaPadding(.bottom, TabBarMetrics.baseHeight + 6)
        case .activity:
          ActivityScreen(isTab: true)
        case .sports:
          SportsScreen()
        case .rnbw:
          if membership || remoteConfig.bool("rnbw_membership_enabled") || AppEnvironment.isTest {
            MembershipScreen().accessibilityIdentifier("rnbw-membership-screen")
          } else {
            RewardsScreen().accessibilityIdentifier("rnbw-rewards-screen")
          }
        }
      }
      .transaction { $0.animation = nil } // animationEnabled: false

      SwipeNavigatorTabBar(accent: app.accentColor)
      .onChange(of: membership || rewards || remoteConfig.bool("rnbw_membership_enabled") || remoteConfig.bool("rnbw_rewards_enabled")) { _, enabled in
        if !enabled && !AppEnvironment.isTest && router.selectedTab == .rnbw { router.selectedTab = .wallet }
      }
    }
    .ignoresSafeArea(.keyboard)
    // config.tsx:63-91,564-573: shadowBlack at 0.8, 39pt corners, safe-area top + 15,
    // 0.3s damping 1; tap and downward pan dismiss.
    .overlay {
      GeometryReader { geometry in
        let topOffset = geometry.safeAreaInsets.top + 15
        let sheetHeight = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom - topOffset
        ZStack(alignment: .top) {
          if router.sheet == .activity {
            Color.black.opacity(0.8)
              .ignoresSafeArea()
              .onTapGesture { router.sheet = nil }
              .transition(.opacity)
            ActivityScreen(
              onSheetDragChanged: { activityDragOffset = $0 },
              onSheetDragEnded: { offset, velocity in
                if (abs(velocity) > 300 && velocity > 0) || (abs(velocity) <= 300 && offset >= sheetHeight / 2) {
                  router.sheet = nil
                } else {
                  withAnimation(.spring(response: 0.3, dampingFraction: 1)) { activityDragOffset = 0 }
                }
              }
            )
            .accessibilityIdentifier(AppRouter.Sheet.activity.accessibilityIdentifier)
            .accessibilityAction(.escape) { router.sheet = nil }
            .frame(height: sheetHeight)
            .clipShape(RoundedRectangle(cornerRadius: 39, style: .continuous))
            .offset(y: topOffset + activityDragOffset)
            .transition(.move(edge: .bottom))
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
      }
      .animation(.spring(response: 0.3, dampingFraction: 1), value: router.sheet == .activity)
    }
    .onChange(of: router.sheet) { old, sheet in
      if sheet == .activity { activityDragOffset = 0 }
      // The activity overlay and the swap pan modal aren't `.sheet`s, so their dismissal runs the handoff here.
      if sheet == nil, old == .activity || old == .swap { router.sheetDidDismiss() }
    }
    .background(router.selectedTab.backgroundColor(isDark: colorScheme == .dark).ignoresSafeArea())
    // AppRouter.presentAfterDismiss: RN goBack → navigate handoffs present the next route once this one is gone.
    .sheet(item: route(fullScreen: false), onDismiss: router.sheetDidDismiss, content: present)
    .fullScreenCover(item: route(fullScreen: true), onDismiss: router.sheetDidDismiss, content: present)
    // navigation/config.tsx:252-263: swap uses a full-height PanModal, .3s and damping 1.
    .panModalSheet(isPresented: swapPresented, longFormHeight: .full, topOffset: 0, cornerRadius: 0,
                   backdropOpacity: 0.9, background: .clear, showsHandle: false,
                   transitionDuration: 0.3, springDamping: 1) {
      present(.swap)
    }
    .onAppear { router.isReadOnlyWallet = app.account?.isReadOnly == true }
    .onChange(of: app.account?.isReadOnly) { _, isReadOnly in
      router.isReadOnlyWallet = isReadOnly == true
    }
    .watchingModeAlert(inSheet: false)
  }

  /// Router binding filtered by presentation style, so one `router.sheet` drives both sheets and full-screen routes.
  private func route(fullScreen: Bool) -> Binding<AppRouter.Sheet?> {
    Binding(get: { router.sheet.flatMap { $0 != .activity && $0 != .swap && $0.isFullScreen == fullScreen ? $0 : nil } }, set: { router.sheet = $0 })
  }

  private var swapPresented: Binding<Bool> {
    Binding(get: { router.sheet == .swap }, set: { if !$0 && router.sheet == .swap { router.sheet = nil } })
  }

  private func present(_ sheet: AppRouter.Sheet) -> some View {
    Group {
      switch sheet {
      case .send: SendSheet()
      case .receive: ReceiveModal()
      case .changeWallet: ChangeWalletSheet().presentationBackground(.clear)
      case .settings: SettingsSheet(route: router.settingsRoute)
      case .activity: EmptyView()
      case .swap: SwapScreen()
      case .perps: PerpsNavigator()
      case .polymarket: PolymarketNavigator()
      case .rewards: RewardsScreen()
      case .membership: MembershipScreen()
      case .staking: RnbwStakingScreen()
      case .airdrops: AirdropsSheet()
      case .rnbwAirdrop: RnbwAirdropScreen()
      case .registerENS:
        switch (router.notificationENSMode, router.notificationENSName) {
        case ("EDIT", let name?): RegisterENSFlow(editing: name, focus: router.notificationENSFocus)
        case ("RENEW", let name?): RegisterENSFlow(renewing: name, expiry: nil, avatarURL: router.notificationENSAvatar)
        case ("SET_NAME", let name?): RegisterENSFlow(settingPrimary: name, avatarURL: router.notificationENSAvatar) {
          Task { await app.refreshUserAssets() }
        }
        case ("SEARCH", _): RegisterENSFlow(initialName: router.notificationENSName ?? "")
        default: RegisterENSFlow()
        }
      case .rewardsEstimate: RewardsEstimateSheet(estimatedAmount: router.rewardsEstimatedAmount)
      case .restore: RestoreSheet()
      case .notificationPermission:
        GeometryReader { geometry in
          NotificationPermissionScreen(onDone: { router.sheet = nil }, safeAreaBottom: geometry.safeAreaInsets.bottom)
        }
      case .walletError:
        WalletErrorSheet { router.presentAfterDismiss(.restore) }
      case .polymarketDescription:
        PolymarketMarketDescriptionSheet(description: router.polymarketDescription)
      case .profile:
        ProfileSheet(addressOrName: router.notificationProfileAddress, isPreview: router.notificationProfilePreview)
      case .addWallet:
        AddWalletNavigator(isFirstWallet: false, onImported: { _ in router.sheet = nil }, onGroupCreated: { router.sheet = nil })
      case .chooseWalletGroup:
        ChooseWalletGroup { router.sheet = nil }
      case .pairHardware:
        PairHardwareWalletSheet()
      case .learn:
        if let url = router.learnURL { LearnWebViewScreen(url: url) }
      case .spotExcluded:
        SpotPnlExcludedTokensSheet()
      case .externalLink:
        if let url = router.learnURL {
          ExternalLinkWarningSheet(url: url) { UIApplication.shared.open(url) }
        }
      case .wcNotice:
        if let notice = router.notificationWCNotice { WalletConnectNoticeSheet(notice: notice) }
      case .cash:
        if let account = app.account {
          CashFlowScreen(walletAddress: account.address, walletService: app.walletService,
                         signupEnabled: remoteConfig.bool("cash_signup_enabled"),
                         isHardwareWallet: account.ledgerDeviceID != nil,
                         reviewDelay: ((remoteConfig.value("cash_kyc_review_delay_ms") as? NSNumber)?.doubleValue ?? 60000) / 1000,
                         initialScreen: router.cashInitialScreen, showPaymentMethods: router.cashShowPaymentMethods,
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
          .presentationDetents([.height(CGFloat(83 + 80 * min(WalletConnectService.shared.sessions.count, 7)))])
          .presentationCornerRadius(30)
          .presentationDragIndicator(.hidden)
      case .noNeedWC:
        NoNeedWCSheet()
      case .importWallet:
        ImportOrWatchWalletSheet(type: router.importWalletWatch ? .watch : .import) { _ in router.sheet = nil }
          .overlay(alignment: .top) {
            Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
              .padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true)
          }
          .presentationDetents([.large])
          .presentationDragIndicator(.hidden)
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
  @Environment(\.dismiss) private var dismiss
  let inSheet: Bool

  func body(content: Content) -> some View {
    content.background {
      Color.clear.alert(L.t("wallet.alert.this_wallet_in_watching_mode"), isPresented: Binding(
        get: { router.watchingAlertPresented && router.watchingAlertInSheet == inSheet },
        set: { if !$0 { router.watchingAlertPresented = false } }
      )) {
        Button(L.t("wallet.alert.finish_importing")) {
          if inSheet {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.present(.importWallet) }
          } else {
            router.present(.importWallet)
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

