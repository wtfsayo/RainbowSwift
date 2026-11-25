import SwiftUI
import UIKit

// Port of the SwipeNavigator tab bar (src/navigation/SwipeNavigator.tsx TabBar + BaseTabIcon,
// src/components/tab-bar/{TabBarIcon,dimensions}.ts, src/navigation/constants.ts), dark mode.
//
// Constants
//   BASE_TAB_BAR_HEIGHT 52, TAB_BAR_HEIGHT = 52 + safeBottom + 6
//   TAB_BAR_HORIZONTAL_INSET = safeBottom + 6, TAB_BAR_WIDTH = deviceWidth - 2 * inset
//   TAB_BAR_INNER_PADDING 4, TAB_BAR_PILL_HEIGHT 44, TAB_BAR_ICON_SIZE 28
//   TAB_BAR_PILL_WIDTH = (deviceWidth - 2 * inset - 8) / 5   (always fifths, independent of tab count)
//   tabWidth = (deviceWidth - 2 * inset - 8) / numberOfTabs
//   pill x = (tabWidth - PILL_WIDTH) / 2 + 4 + tabWidth * index, spring {damping 70, mass 0.8, stiffness 500}
//
// Tree
//   Fade: MaskedView(EasingGradient grey100 alpha 0 → 0.92, inOut quad, top → bottom), height TAB_BAR_HEIGHT,
//         filled with the active tab's background (wallet #12131A; discover/browser #000000)
//   Shadow wrapper: grey100, y 12, radius 18, opacity 0.6 (dark)
//   └── Box radius 26, border separatorSecondary 4/3, height 52, bottom (TAB_BAR_HEIGHT - 52), centered
//       ├── BlurGradient intensity 16, saturation 1.5, variable blur (y 1.2 → 0), transparent color
//       ├── LinearGradient rgba(57,58,64,0.36) → rgba(57,58,64,0.32)
//       ├── LinearGradient rgba(255,255,255,0.02) → 0 (dark only)
//       ├── Pill: radius 22, height 44, width PILL_WIDTH, top 4, accent @ 0.2
//       └── paddingHorizontal 4 → Columns of BaseTabIcon
// BaseTabIcon: Box full height, paddingTop 4 → ButtonPressAnimation scaleTo 0.75, haptic
//              → Box height 44 centered → TabBarIcon 28
//
// Tabs: remote config code defaults (src/features/config/stores/remoteConfig.ts) — discover_enabled,
//   dapp_browser and polymarket_enabled true; rnbw_rewards/membership false. tabRoutes:
//   [Wallet (tabHome), Discover (tabDiscover), Browser (tabDappBrowser), Sports (tabSports)].
//   With the sports tab shown, Activity (ProfileScreen) moves to the wallet navbar.
// Tab presses set position without animation (scenes: swipeEnabled false, animationEnabled false).

enum RainbowTab: Int, CaseIterable, Identifiable {
  case wallet, discover, browser, sports, rnbw

  var id: Int { rawValue }

  /// TAB_BAR_ICONS asset base name.
  var icon: String {
    switch self {
    case .wallet: "TabHome"
    case .discover: "TabDiscover"
    case .browser: "TabDappBrowser"
    case .sports: "TabSports"
    case .rnbw: ExperimentalFlags.isOn(.rnbwMembership) || RemoteConfigDefaults.rnbwMembership || AppEnvironment.isTest ? "TabMembership" : "TabPoints"
    }
  }

  /// hasTransparentInnerFill = tabDiscover | tabPoints | tabDappBrowser
  var hasTransparentInnerFill: Bool { self == .discover || self == .browser || (self == .rnbw && icon == "TabPoints") }

  /// Icon.js registers `<icon>InnerFill` / `<icon>Inner` for these; tabSports has neither, so its
  /// masked fill layers render nothing (Icon falls back to an empty Flex).
  var hasInnerLayers: Bool { self != .sports && !(self == .rnbw && icon == "TabMembership") }

  /// getTabBackgroundColor (dark)
  var backgroundColor: Color {
    switch self {
    case .wallet: Color(hex: 0x12131A)              // darkModeThemeColors.white
    case .discover, .browser: .black                // BROWSER_BACKGROUND_COLOR_DARK = grey100
    case .sports: Color(hex: 0x0B0B0B)              // SPORTS_BACKGROUND_COLOR_DARK
    case .rnbw: icon == "TabMembership" ? Color(hex: 0x12131A) : .black
    }
  }

  var accessibilityName: String {
    switch self {
    case .wallet: "Wallet"
    case .discover: "Discover"
    case .browser: "Browser"
    case .sports: "Sports"
    case .rnbw: icon == "TabMembership" ? "Membership" : "Rewards"
    }
  }
}

enum TabBarMetrics {
  static let baseHeight: CGFloat = 52
  static let innerPadding: CGFloat = 4
  static let pillHeight: CGFloat = 44
  static let iconSize: CGFloat = 28

  static var safeBottom: CGFloat {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.bottom }
      .first ?? 0
  }

  /// useDimensions().width — the key window's width (portrait-only app).
  static var windowWidth: CGFloat {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.width }
      .first ?? 0
  }

  /// TAB_BAR_HEIGHT
  static var height: CGFloat { baseHeight + safeBottom + 6 }
  static var horizontalInset: CGFloat { safeBottom + 6 }
}

struct SwipeNavigatorTabBar: View {
  @Environment(AppRouter.self) private var router
  let accent: Color
  @AppStorage("experimental.RNBW Rewards") private var rewards = false
  @AppStorage("experimental.RNBW Membership") private var membership = false

  private var tabs: [RainbowTab] {
    let showRnbw = rewards || membership || RemoteConfigDefaults.rnbwRewards || RemoteConfigDefaults.rnbwMembership || AppEnvironment.isTest
    return showRnbw ? RainbowTab.allCases : RainbowTab.allCases.filter { $0 != .rnbw }
  }

  var body: some View {
    // Focus comes from the observed router (not an input): SwiftUI kept rendering this bar from its first selection
    // when the focused tab was passed in, so the pill/icons never moved. Width comes from the window like
    // RN's useDimensions().
    let focused = router.selectedTab
    let safeBottom = TabBarMetrics.safeBottom
    let inset = safeBottom + 6
    let barWidth = TabBarMetrics.windowWidth - inset * 2
    let tabWidth = (barWidth - TabBarMetrics.innerPadding * 2) / CGFloat(tabs.count)
    let pillWidth = (barWidth - TabBarMetrics.innerPadding * 2) / 5
    let pillX = (tabWidth - pillWidth) / 2 + TabBarMetrics.innerPadding + tabWidth * CGFloat(focused.rawValue)
    let totalHeight = TabBarMetrics.baseHeight + safeBottom + 6

    ZStack(alignment: .bottom) {
      // Background fade
      focused.backgroundColor
        .frame(height: totalHeight)
        .mask(EasingGradient(startOpacity: 0, endOpacity: 0.92))
        .allowsHitTesting(false)

      // Bar
      ZStack(alignment: .topLeading) {
        VariableBlur()
        LinearGradient(
          colors: [Color(red: 57 / 255, green: 58 / 255, blue: 64 / 255).opacity(0.36),
                   Color(red: 57 / 255, green: 58 / 255, blue: 64 / 255).opacity(0.32)],
          startPoint: .top, endPoint: .bottom
        )
        LinearGradient(colors: [.white.opacity(0.02), .white.opacity(0)], startPoint: .top, endPoint: .bottom)

        RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2 - TabBarMetrics.innerPadding, style: .continuous)
          .fill(accent.opacity(0.2))
          .frame(width: pillWidth, height: TabBarMetrics.pillHeight)
          .offset(x: pillX, y: TabBarMetrics.innerPadding)
          .animation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70), value: focused)

        HStack(spacing: 0) {
          ForEach(tabs) { tab in
            BaseTabIcon(tab: tab, isFocused: tab == focused, accent: accent) {
              router.press(tab)
            }
            .frame(width: tabWidth)
          }
        }
        .padding(.horizontal, TabBarMetrics.innerPadding)
      }
      .frame(width: barWidth, height: TabBarMetrics.baseHeight)
      .clipShape(RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2, style: .continuous)
          .strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3)
      }
      .shadow(color: .black.opacity(0.6), radius: 18, x: 0, y: 12)
      .padding(.bottom, totalHeight - TabBarMetrics.baseHeight)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    .ignoresSafeArea(edges: .bottom)
  }
}

// MARK: - BaseTabIcon

private struct BaseTabIcon: View {
  let tab: RainbowTab
  let isFocused: Bool
  let accent: Color
  let onPress: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Button(action: onPress) {
        TabBarIcon(icon: tab.icon, hasTransparentInnerFill: tab.hasTransparentInnerFill,
                   hasInnerLayers: tab.hasInnerLayers, isFocused: isFocused, accent: accent)
          .frame(height: TabBarMetrics.pillHeight)
          .frame(maxWidth: .infinity)
          .contentShape(Rectangle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.75))
      .accessibilityLabel(tab.accessibilityName)
      .accessibilityIdentifier("tab-bar-icon-\(tab.accessibilityName)")
      .accessibilityAddTraits(isFocused ? .isSelected : [])
      Spacer(minLength: 0)
    }
    .padding(.top, TabBarMetrics.innerPadding)
    .frame(maxHeight: .infinity)
  }
}

// MARK: - TabBarIcon (src/components/tab-bar/TabBarIcon.tsx)
// Discrete states of the reanimatedPosition interpolation (focused = index, unfocused = |Δ| ≥ 0.7):
//   outline (icon):           focused accent, unfocused white70
//   InnerFill:                focused accent (#1F2020 when transparent-inner), opacity 1 / 0
//   transparent-inner tint:   accent @ 0.25 when focused
//   Inner (non-transparent):  focused #171819, unfocused white70, overlaid by outline color @ 0.25
//   shadows: black y 2 radius 3 @ 0.2 (focused) and black @ 0.02 (focused)

struct TabBarIcon: View {
  let icon: String
  let hasTransparentInnerFill: Bool
  var hasInnerLayers = true
  let isFocused: Bool
  let accent: Color

  private let outline = Color.white.opacity(0.7) // globalColors.white70 (dark)

  var body: some View {
    let size = TabBarMetrics.iconSize
    let iconColor = isFocused ? accent : outline
    ZStack {
      // InnerFill
      if hasInnerLayers {
        ZStack {
          (isFocused ? (hasTransparentInnerFill ? Color(hex: 0x1F2020) : accent) : outline)
          if hasTransparentInnerFill {
            accent.opacity(isFocused ? 0.25 : 0)
          }
        }
        .mask(asset(icon + "InnerFill"))
        .opacity(isFocused ? 1 : 0)
      }

      // Outline
      iconColor.mask(asset(icon))

      // Inner
      if hasInnerLayers && !hasTransparentInnerFill {
        ZStack {
          isFocused ? Color(hex: 0x171819) : outline
          iconColor.opacity(0.25)
        }
        .mask(asset(icon + "Inner"))
      }
    }
    .frame(width: size, height: size)
    .shadow(color: .black.opacity(isFocused ? 0.2 : 0), radius: 3, x: 0, y: 2)
    .shadow(color: .black.opacity(isFocused ? 0.02 : 0), radius: 3, x: 0, y: 2)
  }

  private func asset(_ name: String) -> some View {
    Image(name).resizable().renderingMode(.template).scaledToFit()
  }
}

// MARK: - EasingGradient (src/components/easing-gradient/EasingGradient.tsx)
// 16 steps, easing inOut(quad), top → bottom, alpha startOpacity → endOpacity.

struct EasingGradient: View {
  var startOpacity: Double
  var endOpacity: Double
  var steps = 16

  var body: some View {
    LinearGradient(
      stops: (0...steps).map { i in
        let t = Double(i) / Double(steps)
        let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
        return .init(color: .black.opacity(startOpacity + (endOpacity - startOpacity) * eased), location: t)
      },
      startPoint: .top, endPoint: .bottom
    )
  }
}

// MARK: - BlurGradient (variable blur, tab bar parameters)
// Native view (react-native-blur-view) uses blurRadius 16 and saturation 1.5 with variable strength from the
// bottom (y 1.2) to the top (y 0). Public UIKit has no radius/saturation-controlled blur, so this uses the
// system ultra-thin dark material masked with the same top → bottom ramp.

private struct VariableBlur: View {
  var body: some View {
    Rectangle()
      .fill(.ultraThinMaterial)
      .environment(\.colorScheme, .dark)
      .mask(
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 1 / 1.2)],
                       startPoint: .top, endPoint: .bottom)
      )
  }
}
