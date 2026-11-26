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
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.colorScheme) private var colorScheme
  @AppStorage("experimental.RNBW Membership") private var membership = false
  @AppStorage("experimental.RNBW Rewards") private var rewards = false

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
    Binding(get: { router.sheet.flatMap { $0.isFullScreen == fullScreen ? $0 : nil } }, set: { router.sheet = $0 })
  }

  private func present(_ sheet: AppRouter.Sheet) -> some View {
    Group {
      switch sheet {
      case .send: SendSheet()
      case .receive: ReceiveModal()
      case .changeWallet: ChangeWalletSheet().presentationBackground(.clear)
      case .settings: SettingsSheet()
      // activitySheetConfig (src/navigation/config.tsx:564-573): top inset + 15, radius 39, drag dismissal.
      case .activity:
        ActivityScreen()
          .presentationDetents([.height(activitySheetHeight)])
          .presentationCornerRadius(39)
          .presentationDragIndicator(.hidden)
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

  private var activitySheetHeight: CGFloat {
    guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else {
      return UIScreen.main.bounds.height - 15
    }
    return window.bounds.height - window.safeAreaInsets.top - window.safeAreaInsets.bottom - 15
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
