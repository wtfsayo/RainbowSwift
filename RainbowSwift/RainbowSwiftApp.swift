import SwiftUI

@main
struct RainbowSwiftApp: App {
  @State private var app: AppModel
  @State private var router = AppRouter()

  init() {
    let model = AppModel()
    // UI tests: `-UITestFreshInstall YES` starts from a clean install (RN e2e reinstalls the app per test);
    // `-UITestWatchAddress 0x…` then lands in the wallet watching that address.
    let defaults = UserDefaults.standard
    if defaults.bool(forKey: "UITestFreshInstall") {
      for wallet in model.wallets { try? model.remove(wallet) }
      if let address = defaults.string(forKey: "UITestWatchAddress") { model.watch(address: address) }
    }
    _app = State(initialValue: model)
  }

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(app)
        .environment(router)
        .preferredColorScheme(.dark)
        .tint(Color.blue50)
    }
  }
}

struct RootView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    Group {
      if app.onboardingComplete {
        MainTabView()
      } else {
        OnboardingFlow()
      }
    }
    .animation(.easeInOut(duration: 0.3), value: app.onboardingComplete)
  }
}

// MARK: - Root tab shell (SwipeNavigator: scenes fill the screen, tab bar floats on top)

struct MainTabView: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @State private var selectedTab: RainbowTab = .wallet
  @State private var showActivity = false

  var body: some View {
    ZStack(alignment: .bottom) {
      // sceneContainerStyle backgroundColor transparent; each scene paints its own background.
      Group {
        switch selectedTab {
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
        }
      }
      .transaction { $0.animation = nil } // animationEnabled: false

      SwipeNavigatorTabBar(selection: $selectedTab, accent: app.account?.accentColor ?? .blue50)
    }
    .ignoresSafeArea(.keyboard)
    .background(selectedTab.backgroundColor.ignoresSafeArea())
    .sheet(item: Binding(get: { router.sheet }, set: { router.sheet = $0 })) { sheet in
      Group {
        switch sheet {
        case .send: SendSheet()
        case .receive: ReceiveModal()
        case .changeWallet: ChangeWalletSheet()
        case .settings: SettingsSheet()
        case .swap: SwapScreen()
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier(sheet.accessibilityIdentifier)
      .environment(app)
      .environment(router)
    }
  }
}
