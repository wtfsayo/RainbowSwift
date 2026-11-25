import SwiftUI

@main
struct RainbowSwiftApp: App {
  @State private var app = AppModel()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(app)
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
    .task {
      // UI tests: `-UITestWatchAddress 0x…` lands in the wallet watching that address.
      if app.account == nil, let address = UserDefaults.standard.string(forKey: "UITestWatchAddress") {
        app.watch(address: address)
      }
    }
  }
}

// MARK: - Root tab shell (SwipeNavigator: scenes fill the screen, tab bar floats on top)

struct MainTabView: View {
  @Environment(AppModel.self) private var app
  @State private var selectedTab: RainbowTab = .wallet
  @State private var showSend = false
  @State private var showReceive = false

  var body: some View {
    ZStack(alignment: .bottom) {
      // sceneContainerStyle backgroundColor transparent; each scene paints its own background.
      Group {
        switch selectedTab {
        case .wallet:
          WalletView(
            onSend: { showSend = true },
            onReceive: { showReceive = true },
            onOpenSettings: { selectedTab = .profile }
          )
        case .discover:
          DiscoverView()
        case .profile:
          ProfileView()
        }
      }
      .transaction { $0.animation = nil } // animationEnabled: false

      SwipeNavigatorTabBar(selection: $selectedTab, accent: app.account?.accentColor ?? .blue50)
    }
    .ignoresSafeArea(.keyboard)
    .background(selectedTab.backgroundColor.ignoresSafeArea())
    .sheet(isPresented: $showSend) {
      SendSheet()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("send-sheet")
        .environment(app)
    }
    .sheet(isPresented: $showReceive) {
      ReceiveModal()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("receive-modal")
        .environment(app)
    }
  }
}
