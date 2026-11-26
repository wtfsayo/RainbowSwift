import SwiftUI

@main
struct RainbowSwiftApp: App {
  @State private var app: AppModel
  @State private var router = AppRouter()
  @State private var activity = ActivityStore()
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
      GeometryReader { geometry in
        if notificationPending {
          ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            NotificationPermissionScreen {
              app.completeOnboarding()
              notificationPending = false
            }
            .clipShape(RoundedRectangle(cornerRadius: 39, style: .continuous))
            .padding(.top, geometry.safeAreaInsets.top)
          }
          .ignoresSafeArea()
          .transition(.move(edge: .bottom))
          .zIndex(1)
        }
      }
      .animation(.spring(response: 0.3, dampingFraction: 1), value: notificationPending)
      .allowsHitTesting(notificationPending)
    }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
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
  @State private var showActivity = false
  @AppStorage("experimental.RNBW Membership") private var membership = false
  @AppStorage("experimental.RNBW Rewards") private var rewards = false

  var body: some View {
    ZStack(alignment: .bottom) {
      // sceneContainerStyle backgroundColor transparent; each scene paints its own background.
      Group {
        switch router.selectedTab {
        case .wallet:
          NavigationStack {
            WalletView(onOpenActivity: { showActivity = true })
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showActivity) {
              ActivityScreen()
                .toolbar(.hidden, for: .navigationBar)
            }
          }
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier("scene-wallet")
        case .discover:
          DiscoverScreen()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("scene-discover")
        case .browser:
          // The browser toolbar sits above the floating tab bar (TAB_BAR_HEIGHT above the safe area).
          DappBrowserScreen()
            .safeAreaPadding(.bottom, TabBarMetrics.baseHeight + 6)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("scene-browser")
        case .sports:
          SportsScreen()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("scene-sports")
        case .rnbw:
          Group {
            if membership || RemoteConfigDefaults.rnbwMembership || AppEnvironment.isTest {
              MembershipScreen().accessibilityIdentifier("scene-membership")
            } else {
              RewardsScreen().accessibilityIdentifier("scene-rewards")
            }
          }.accessibilityElement(children: .contain)
        }
      }
      .transaction { $0.animation = nil } // animationEnabled: false

      SwipeNavigatorTabBar(accent: app.account?.accentColor ?? .blue50)
      .onChange(of: membership || rewards) { _, enabled in
        if !enabled && !AppEnvironment.isTest && router.selectedTab == .rnbw { router.selectedTab = .wallet }
      }
    }
    .ignoresSafeArea(.keyboard)
    .background(router.selectedTab.backgroundColor.ignoresSafeArea())
    .sheet(item: route(fullScreen: false), content: present)
    .fullScreenCover(item: route(fullScreen: true), content: present)
  }

  /// Router binding filtered by presentation style, so one `router.sheet` drives both sheets and full-screen routes.
  private func route(fullScreen: Bool) -> Binding<AppRouter.Sheet?> {
    Binding(get: { router.sheet.flatMap { $0.isFullScreen == fullScreen ? $0 : nil } }, set: { router.sheet = $0 })
  }

  private func present(_ sheet: AppRouter.Sheet) -> some View {
    Group {
      switch sheet {
      case .send: SendSheet()
      case .receive: ReceiveModal()
      case .changeWallet: ChangeWalletSheet()
      case .settings: SettingsSheet()
      case .swap: SwapScreen()
      case .perps: PerpsNavigator()
      case .polymarket: PolymarketNavigator()
      case .rewards: RewardsScreen()
      case .membership: MembershipScreen()
      case .staking: RnbwStakingScreen()
      case .airdrops: AirdropsSheet()
      case .rnbwAirdrop: RnbwAirdropScreen()
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(sheet.accessibilityIdentifier)
    .environment(app)
    .environment(router)
  }
}
