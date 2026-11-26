import SwiftUI

@main
struct RainbowSwiftApp: App {
  @State private var app: AppModel
  @State private var router = AppRouter()
  @State private var activity = ActivityStore()
  @State private var remoteConfig = RemoteConfigStore.shared
  @AppStorage("theme") private var theme = "system"

  init() {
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
        .modifier(RainbowToastMount(activity: activity, config: remoteConfig, theme: theme))
        .task { await remoteConfig.run() }
        .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        .tint(Color.blue50)
    }
  }
}

struct RootView: View {
  @Environment(ActivityStore.self) private var activity
  @Environment(AppModel.self) private var app
  @AppStorage("onboarding.notification.pending") private var notificationPending = false

  var body: some View {
    Group {
      if app.onboardingComplete {
        MainTabView()
      } else {
        OnboardingFlow()
      }
    }
    .animation(.easeInOut(duration: 0.3), value: app.onboardingComplete)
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
    .animation(.spring(response: 0.3, dampingFraction: 1), value: notificationPending)
    .onReceive(NotificationCenter.default.publisher(for: .pendingSendSaved)) { notification in
      if let transaction = notification.object as? PendingSend { activity.pendingSendSaved(transaction) }
    }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { activity.clearAccount(); return }
      await activity.refresh(address: address)
    }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      while !Task.isCancelled {
        if await activity.pollPending(address: address) {
          await app.refreshUserAssets()
          guard !Task.isCancelled else { return }
          await activity.refresh(address: address)
        }
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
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
    .onChange(of: router.sheet) { _, sheet in
      if sheet == .activity { activityDragOffset = 0 }
    }
    .background(router.selectedTab.backgroundColor(isDark: colorScheme == .dark).ignoresSafeArea())
    .sheet(item: route(fullScreen: false), content: present)
    .fullScreenCover(item: route(fullScreen: true), content: present)
    .onAppear { router.isReadOnlyWallet = app.account?.isReadOnly == true }
    .onChange(of: app.account?.isReadOnly) { _, isReadOnly in
      router.isReadOnlyWallet = isReadOnly == true
    }
    .watchingModeAlert(inSheet: false)
  }

  /// Router binding filtered by presentation style, so one `router.sheet` drives both sheets and full-screen routes.
  private func route(fullScreen: Bool) -> Binding<AppRouter.Sheet?> {
    Binding(get: { router.sheet.flatMap { $0 != .activity && $0.isFullScreen == fullScreen ? $0 : nil } }, set: { router.sheet = $0 })
  }

  private func present(_ sheet: AppRouter.Sheet) -> some View {
    Group {
      switch sheet {
      case .send: SendSheet()
      case .receive: ReceiveModal()
      case .changeWallet: ChangeWalletSheet().presentationBackground(.clear)
      case .settings: SettingsSheet()
      case .activity: EmptyView()
      case .swap: SwapScreen()
      case .perps: PerpsNavigator()
      case .polymarket: PolymarketNavigator()
      case .rewards: RewardsScreen()
      case .membership: MembershipScreen()
      case .staking: RnbwStakingScreen()
      case .airdrops: AirdropsSheet()
      case .rnbwAirdrop: RnbwAirdropScreen()
      case .connectedApps:
        ConnectedAppsSheet()
          .presentationDetents([.height(83)])
          .presentationCornerRadius(30)
          .presentationDragIndicator(.hidden)
      case .importWallet:
        ImportOrWatchWalletSheet(type: .import) { _ in router.sheet = nil }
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
    content.alert(L.t("wallet.alert.this_wallet_in_watching_mode"), isPresented: Binding(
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
  }
}

extension View {
  func watchingModeAlert(inSheet: Bool) -> some View {
    modifier(WatchingModeAlert(inSheet: inSheet))
  }
}

// ConnectedDappsSheet.js:19-26,51-69: fixed handle, title, divider, and 60pt empty list.
private struct ConnectedAppsSheet: View {
  var body: some View {
    VStack(spacing: 0) {
      RText(L.t("walletconnect.connected_apps"),
            RainbowType(size: 18, lineHeight: 22, tracking: 0.5, weight: .heavy),
            color: RColor.Legacy.dark, align: .center)
        .padding(.top, 18)
        .padding(.bottom, 16)
      RColor.Legacy.rowDividerExtraLight.frame(height: 1).padding(.horizontal, 19)
      RText(L.t("walletconnect.no_connected_apps"), .caption13Semibold, token: .labelSecondary, align: .center)
        .padding(.top, 10)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .overlay(alignment: .top) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
        .padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true)
    }
  }
}
