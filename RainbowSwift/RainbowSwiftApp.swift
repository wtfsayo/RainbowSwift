import SwiftUI

@main
struct RainbowSwiftApp: App {
  @State private var app = AppModel()

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(app)
        .preferredColorScheme(.dark)
        .tint(RColor.accent)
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
          WelcomeView()
        }
      }
      .animation(.easeInOut(duration: 0.3), value: app.hasWallet)
  }
}

// MARK: - Root tab shell (Rainbow's 3-tab layout)

enum Tab: Int, CaseIterable {
  case wallet, discover, profile

  var label: String {
    switch self {
    case .wallet: "Wallet"
    case .discover: "Discover"
    case .profile: "Profile"
    }
  }

  var icon: String {
    switch self {
    case .wallet: "wallet.pass.fill"
    case .discover: "safari.fill"
    case .profile: "person.crop.circle.fill"
    }
  }
}

struct MainTabView: View {
  @Environment(AppModel.self) private var app
  @State private var selectedTab: Tab = .wallet
  @State private var showSend = false
  @State private var showReceive = false

  var body: some View {
    ZStack(alignment: .bottom) {
      Group {
        switch selectedTab {
        case .wallet: WalletView(onSend: { showSend = true }, onReceive: { showReceive = true })
        case .discover: DiscoverView()
        case .profile: ProfileView()
        }
      }
      .padding(.bottom, 88)

      TabBarView(selectedTab: $selectedTab)
    }
    .ignoresSafeArea(.keyboard)
    .background(RColor.background.ignoresSafeArea())
    .sheet(isPresented: $showSend) {
      SendFlowView()
        .environment(app)
    }
    .sheet(isPresented: $showReceive) {
      ReceiveView()
        .environment(app)
    }
  }
}

struct TabBarView: View {
  @Binding var selectedTab: Tab
  @Environment(AppModel.self) private var app

  // Rainbow spec (SwipeNavigator.tsx + tab-bar/dimensions.ts):
  //   BASE_TAB_BAR_HEIGHT 52, width = screen - 2*(safeBottom+6), radius 26,
  //   blur intensity 16 + rgba(57,58,64,0.36..0.32) fill, border separatorSecondary 4/3pt,
  //   active pill 44pt tall (radius 22, inset 4) filled accent @ 0.2, icons 28pt.
  var body: some View {
    GeometryReader { geo in
      let bottomInset = geo.safeAreaInsets.bottom
      let inset = bottomInset + 6
      let width = geo.size.width - inset * 2
      let tabWidth = (width - 8) / CGFloat(Tab.allCases.count)

      HStack(spacing: 0) {
        ForEach(Array(Tab.allCases.enumerated()), id: \.element) { index, tab in
          Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) { selectedTab = tab }
          } label: {
            Image(systemName: tab.icon)
              .font(.system(size: 28, weight: .semibold))
              .foregroundColor(selectedTab == tab ? accent : Color.white.opacity(0.7))
              .frame(width: tabWidth, height: 44)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(tab.label)
          .accessibilityIdentifier(tab.label)
        }
      }
      .padding(.horizontal, 4)
      .frame(width: width, height: 52)
      .background {
        ZStack {
          RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(.ultraThinMaterial)
          LinearGradient(
            colors: [Color(red: 57/255, green: 58/255, blue: 64/255).opacity(0.36),
                     Color(red: 57/255, green: 58/255, blue: 64/255).opacity(0.32)],
            startPoint: .top, endPoint: .bottom
          )
          .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
          // Active pill
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(accent.opacity(0.2))
            .frame(width: tabWidth, height: 44)
            .offset(x: -width/2 + 4 + tabWidth/2 + tabWidth * CGFloat(Tab.allCases.firstIndex(of: selectedTab) ?? 0))
        }
      }
      .overlay {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
          .strokeBorder(RColor.separatorSecondary, lineWidth: 4/3)
      }
      .position(x: geo.size.width / 2, y: geo.size.height - bottomInset - 6 - 26)
    }
    .ignoresSafeArea()
  }

  private var accent: Color {
    app.account?.accentColor ?? .blue50
  }
}
