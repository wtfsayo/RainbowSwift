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
//   SwipeNavigator.tsx:149-166,312-330,353-420: browser uses an opaque black layer over the
//   shared blur and gradients; its bottom fade is transparent. Rewards hides that fade entirely.
//   Other routes: variable blur intensity 16/saturation 1.5, rgba(57,58,64,0.36 → 0.32),
//   white 0.02 → 0 overlay, separatorSecondary border 4/3 and black shadow y12/radius18/0.6 in dark mode.
//   Light mode uses white gradients, a white border and a lighter shadow.
//   The pill is 44pt high with accent opacity 0.2 dark / 0.1 light; icons sit in 4pt horizontal padding.
// BaseTabIcon: Box full height, paddingTop 4 → ButtonPressAnimation scaleTo 0.75, haptic
//              → Box height 44 centered → TabBarIcon 28
//
// Tabs: SwipeNavigator.tsx:118-141, 686-703 and features/sports/ui/useShowSportsTab.ts:4-5.
// Sports requires Polymarket and is suppressed in IS_TEST, where Profile uses the Activity clock icon.
// RN also enables Membership in IS_TEST.
// ActivityTabIcon.tsx:24-56 replaces the Profile icon with an accent spinner and pending count outside IS_TEST.
// SwipeNavigator.tsx:157 springs the pill with snappyMediumSpringConfig. animationConfigs.ts:84-90 means to zero configs
// in IS_TEST but discards buildTestSafeConfig's result, so RN animates the pill in tests too (video-measured, ~300ms).
// Tab presses set position without animation (scenes: swipeEnabled false, animationEnabled false).

enum RainbowTab: Int, CaseIterable, Identifiable {
  case wallet, discover, browser, activity, sports, rnbw

  var id: Int { rawValue }
  // RN features/sports/ui/useShowSportsTab.ts hides Sports in tests.
  static var showsSports: Bool {
    !AppEnvironment.isTest &&
      (RemoteConfigStore.shared.bool("polymarket_enabled") || ExperimentalFlags.isOn(.polymarket))
  }

  // RN navigation/SwipeNavigator.tsx enables Membership during tests.
  static var showsMembership: Bool {
    AppEnvironment.isTest || ExperimentalFlags.isOn(.rnbwMembership) ||
      RemoteConfigStore.shared.bool("rnbw_membership_enabled")
  }

  static var showsRnbw: Bool {
    showsMembership || ExperimentalFlags.isOn(.rnbwRewards) ||
      RemoteConfigStore.shared.bool("rnbw_rewards_enabled")
  }


  /// TAB_BAR_ICONS asset base name.
  var icon: String {
    switch self {
    case .wallet: "TabHome"
    case .discover: "TabDiscover"
    case .browser: "TabDappBrowser"
    case .activity: "TabActivity"
    case .sports: "TabSports"
    case .rnbw: Self.showsMembership ? "TabMembership" : "TabPoints"
    }
  }

  /// hasTransparentInnerFill = tabDiscover | tabPoints | tabDappBrowser
  var hasTransparentInnerFill: Bool { self == .discover || self == .browser || (self == .rnbw && icon == "TabPoints") }

  /// Icon.js registers `<icon>InnerFill` / `<icon>Inner` for these; tabSports has neither, so its
  /// masked fill layers render nothing (Icon falls back to an empty Flex).
  var hasInnerLayers: Bool { self != .sports && !(self == .rnbw && icon == "TabMembership") }

  func backgroundColor(isDark: Bool) -> Color {
    switch self {
    case .wallet, .activity: isDark ? RColor.shellDarkSurface : .white
    case .discover, .browser: isDark ? .black : RColor.shellBrowserSurface
    case .sports: isDark ? RColor.Polymarket.sportsBackgroundDark : RColor.Polymarket.sportsBackgroundLight
    case .rnbw: icon == "TabMembership" ? (isDark ? RColor.shellDarkSurface : .white) : (isDark ? .black : RColor.shellBrowserSurface)
    }
  }

  var accessibilityName: String {
    switch self {
    case .wallet: "Wallet"
    case .discover: "Discover"
    case .browser: "Browser"
    case .activity: "Activity"
    case .sports: "Sports"
    case .rnbw: icon == "TabMembership" ? "Membership" : "Rewards"
    }
  }

  var routeName: String {
    switch self {
    case .wallet: "WalletScreen"
    case .discover: "DiscoverScreen"
    case .browser: "DappBrowserScreen"
    case .activity: "ProfileScreen"
    case .sports: "SportsScreen"
    case .rnbw: icon == "TabMembership" ? "RnbwMembershipScreen" : "RnbwRewardsScreen"
    }
  }
}

enum TabBarMetrics {
  static let baseHeight: CGFloat = 52
  static let innerPadding: CGFloat = 4
  static let pillHeight: CGFloat = 44
  static let iconSize: CGFloat = 28

  // RN deviceUtils.ts:5-6,47 snapshots the window width at module load.
  private static var capturedWidth: CGFloat?
  static var initialWidth: CGFloat {
    if let capturedWidth { return capturedWidth }
    let width = windowWidth
    if width > 0 { capturedWidth = width }
    return width
  }
  static let initialInset: CGFloat = safeBottom + 6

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
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  let accent: Color
  let discoverSearch: DiscoverSearchIntent
  @AppStorage(.experimental(.rnbwRewards)) private var rewards: Bool
  @AppStorage(.experimental(.rnbwMembership)) private var membership: Bool
  @AppStorage(.experimental(.dappBrowser)) private var dappBrowser: Bool
  @State private var browser = BrowserStore.shared
  @State private var lastPress: Date?
  /// The tab the pill sits under, sprung explicitly: an implicit `.animation(value:)` on the pill never ran for
  /// tab presses (video-measured: the pill jumped in one frame while RN springs over ~300ms).
  @State private var pillTab: RainbowTab?

  private var tabs: [RainbowTab] {
    let showRnbw = RainbowTab.showsRnbw
    let showSports = RainbowTab.showsSports
    var routes: [RainbowTab] = [.wallet]
    if remoteConfig.bool("discover_enabled") { routes.append(.discover) }
    if dappBrowser || remoteConfig.bool("dapp_browser") { routes.append(.browser) }
    routes.append(showSports ? .sports : .activity)
    if showRnbw { routes.append(.rnbw) }
    return routes
  }

  var body: some View {
    // Focus comes from the observed router (not an input): SwiftUI kept rendering this bar from its first selection
    // when the focused tab was passed in. RN SwipeNavigator.tsx:110,125-127 uses live width for tabs.
    let focused = router.selectedTab
    let safeBottom = TabBarMetrics.safeBottom
    let inset = TabBarMetrics.initialInset
    let barWidth = TabBarMetrics.initialWidth - inset * 2
    let tabWidth = (TabBarMetrics.windowWidth - inset * 2 - TabBarMetrics.innerPadding * 2) / CGFloat(tabs.count)
    let pillWidth = (barWidth - TabBarMetrics.innerPadding * 2) / 5
    let pillX = (tabWidth - pillWidth) / 2 + TabBarMetrics.innerPadding + tabWidth * CGFloat(tabs.firstIndex(of: pillTab ?? focused) ?? 0)
    let totalHeight = TabBarMetrics.baseHeight + safeBottom + 6
    let isDark = colorMode?.isDark ?? (scheme == .dark)
    let showBrowserControls = focused == .browser && (browser.active.canGoBack || browser.active.canGoForward)
    let expandedWidth = barWidth + (showBrowserControls ? TabBarMetrics.pillHeight * 2 - tabWidth : 0)

    ZStack(alignment: .bottom) {
      (focused == .browser || (focused == .rnbw && focused.icon == "TabPoints") ? Color.clear : focused.backgroundColor(isDark: isDark))
        .frame(height: totalHeight)
        .mask(EasingGradient(startOpacity: 0, endOpacity: 0.92))
        .allowsHitTesting(false)

      ZStack(alignment: .topLeading) {
        RainbowBlurView(style: .regular, intensity: 16, saturation: 1.5,
                        variable: .init(start: UnitPoint(x: 0.5, y: 1.2), end: UnitPoint(x: 0.5, y: 0), feather: 8))
        LinearGradient(
          colors: isDark
            ? [RColor.shellTabGlassDarkTop, RColor.shellTabGlassDarkBottom]
            : [RColor.numberPadLightFill, RColor.shellWhiteAlpha0_52],
          startPoint: .top, endPoint: .bottom
        )
        if isDark {
          LinearGradient(colors: [RColor.shellWhiteAlpha0_02, RColor.shellWhiteAlpha0], startPoint: .top, endPoint: .bottom)
        }
        if focused == .browser {
          isDark ? Color.black : RColor.shellBrowserSurface
        }

        RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2 - TabBarMetrics.innerPadding, style: .continuous)
          .fill(accent.opacity(showBrowserControls ? 0 : (isDark ? 0.2 : 0.1)))
          .frame(width: pillWidth, height: TabBarMetrics.pillHeight)
          .offset(x: pillX, y: TabBarMetrics.innerPadding)
          // SwipeNavigator.tsx:157 springs translateX with snappyMediumSpringConfig (see onChange below).

        HStack(spacing: 0) {
          ForEach(tabs) { tab in
            Group {
            if tab == .browser && showBrowserControls {
              HStack(spacing: 0) {
                browserButton("\u{100189}", enabled: browser.active.canGoBack, isDark: isDark) {
                  browser.active.webView.goBack()
                }
                browserButton("\u{10018A}", enabled: browser.active.canGoForward, isDark: isDark) {
                  browser.active.webView.goForward()
                }
              }
              .background(accent.opacity(0.06), in: Capsule())
              .overlay(Capsule().strokeBorder(accent.opacity(isDark ? 0.08 : 0.04), lineWidth: 4 / 3))
              .padding(.top, TabBarMetrics.innerPadding)
              .frame(maxHeight: .infinity, alignment: .top)
            } else {
              BaseTabIcon(tab: tab, isFocused: tab == focused, accent: accent, onPress: {
                let now = Date()
                if tab == .discover, focused == .discover, let lastPress, now.timeIntervalSince(lastPress) < 0.4 {
                  discoverSearch.requested = true
                  return
                }
                router.press(tab)
                lastPress = now
              }, onLongPress: {
                if tab == .wallet {
                  router.present(.changeWallet)
                } else if tab == .discover {
                  if focused != .discover { router.press(.discover) }
                  discoverSearch.requested = true
                }
              })
            }
            }
            .frame(width: tab == .browser && showBrowserControls ? TabBarMetrics.pillHeight * 2 : tabWidth)
          }
        }
        .padding(.horizontal, TabBarMetrics.innerPadding)
      }
      .frame(width: expandedWidth, height: TabBarMetrics.baseHeight)
      // SwipeNavigator.tsx:505-508 uses slowFadeConfig for the browser slot width.
      .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.3), value: showBrowserControls)
      .clipShape(RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2, style: .continuous)
          .strokeBorder(isDark ? RColor.shellPaleBorder : RColor.shellWhiteAlpha0_64, lineWidth: 4 / 3)
      }
      .shadow(color: RColor.shellBlack.opacity(isDark ? 0.6 : (focused == .browser ? 0 : 0.16)), radius: 18, x: 0, y: 12)
      .modifier(BrowserTabViewHide(progress: focused == .browser ? browser.tabViewProgress : 0))
      .padding(.bottom, totalHeight - TabBarMetrics.baseHeight)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    .ignoresSafeArea(edges: .bottom)
    // SwipeNavigator.tsx:157, animationConfigs.ts:48 snappyMediumSpringConfig { damping 70, mass 0.8, stiffness 500 }.
    .onChange(of: focused) { _, tab in
      withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70)) { pillTab = tab }
    }
  }

  private func browserButton(_ icon: String, enabled: Bool, isDark: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      RText(icon, RainbowType(size: 18, lineHeight: 22, tracking: 0, weight: .bold), weight: .bold, color: accent, align: .center)
        .frame(width: 44, height: 44)
        .opacity(enabled ? 1 : (isDark ? 0.2 : 0.28))
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.75))
    .disabled(!enabled)
    .accessibilityLabel(icon == "\u{100189}" ? "Back" : "Forward")
  }
}

// MARK: - BaseTabIcon

private struct BaseTabIcon: View {
  @Environment(ActivityStore.self) private var activity
  let tab: RainbowTab
  let isFocused: Bool
  let accent: Color
  let onPress: () -> Void
  let onLongPress: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Button(action: onPress) {
        Group {
          // RN ActivityTabIcon.tsx:24-56 suppresses the pending indicator in tests.
          if tab == .activity && !AppEnvironment.isTest && !activity.pendingTransactions.isEmpty {
            ActivityTabIcon(count: activity.pendingTransactions.count, accent: accent)
          } else {
            TabBarIcon(icon: tab.icon, hasTransparentInnerFill: tab.hasTransparentInnerFill,
                       hasInnerLayers: tab.hasInnerLayers, isFocused: isFocused, accent: accent)
          }
        }
        .frame(height: TabBarMetrics.pillHeight)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.75))
      .onLongPressGesture(perform: onLongPress)
      .accessibilityLabel(tab.accessibilityName)
      .accessibilityIdentifier("tab-bar-icon-\(tab.routeName)")
      .accessibilityAddTraits(isFocused ? .isSelected : [])
      Spacer(minLength: 0)
    }
    .padding(.top, TabBarMetrics.innerPadding)
    .frame(maxHeight: .infinity)
  }
}

// ActivityTabIcon.tsx:24-56; AnimatedSpinner.tsx:22-27,54-58,70-78,98-102.
private struct ActivityTabIcon: View {
  let count: Int
  let accent: Color
  @State private var rotation = false
  @State private var visible = false

  private var textType: RainbowType {
    if count < 10 { return .sub15 }
    if count < 20 { return RainbowType(size: 12, lineHeight: 16, tracking: 0.54, weight: .heavy) }
    return .mini11
  }

  var body: some View {
    ZStack {
      Image("TabSpinner")
        .resizable()
        .renderingMode(.template)
        .foregroundStyle(accent)
        .rotationEffect(.degrees(rotation ? 360 : 0))
        .scaleEffect(visible ? 1 : 0)
        .opacity(visible ? 1 : 0)
      RText("\(count)", textType, weight: .heavy, color: accent, align: .center)
    }
    .frame(width: TabBarMetrics.iconSize, height: TabBarMetrics.iconSize)
    .accessibilityIdentifier("transactions-pending-tab-icon")
    .onAppear {
      withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { rotation = true }
      // AnimatedSpinner.tsx:22,70-87 uses the default withTiming easing for entry.
      withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: 0.3)) { visible = true }
    }
  }
}

// MARK: - TabBarIcon (src/components/tab-bar/TabBarIcon.tsx)
// Discrete states of the reanimatedPosition interpolation (focused = index, unfocused = |Δ| ≥ 0.7):
//   outline (icon):           focused accent, unfocused white70 dark / grey70 light
//   InnerFill:                focused accent (#1F2020 dark / #FEFEFE light when transparent-inner), opacity 1 / 0
//   transparent-inner tint:   accent @ 0.25 when focused
//   Inner (non-transparent):  focused #171819 dark / #FEFEFE light, unfocused outline, overlaid by outline color @ 0.25
//   shadows: black y 2 radius 3 @ 0.2 (focused) and black @ 0.02 (focused)

struct TabBarIcon: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  let icon: String
  let hasTransparentInnerFill: Bool
  var hasInnerLayers = true
  let isFocused: Bool
  let accent: Color


  var body: some View {
    let size = TabBarMetrics.iconSize
    let isDark = colorMode?.isDark ?? (scheme == .dark)
    let outline = isDark ? RColor.shellTabOutlineDark : RColor.shellTabOutlineLight
    let iconColor = isFocused ? accent : outline
    ZStack {
      // InnerFill
      if hasInnerLayers {
        ZStack {
          (isFocused ? (hasTransparentInnerFill ? (isDark ? RColor.shellTabTransparentInnerDark : RColor.shellTabInnerLight) : accent) : outline)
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
          isFocused ? (isDark ? RColor.shellTabInnerDark : RColor.shellTabInnerLight) : outline
          iconColor.opacity(0.25)
        }
        .mask(asset(icon + "Inner"))
      }
    }
    .frame(width: size, height: size)
    .shadow(color: (isDark ? RColor.shellBlack : accent).opacity(isFocused ? 0.2 : 0), radius: 3, x: 0, y: 2)
    .shadow(color: RColor.shellBlack.opacity(isFocused ? 0.02 : 0), radius: 3, x: 0, y: 2)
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
        return .init(color: RColor.shellBlack.opacity(startOpacity + (endOpacity - startOpacity) * eased), location: t)
      },
      startPoint: .top, endPoint: .bottom
    )
  }
}

// SwipeNavigator.tsx:169-190 hideForBrowserTabViewStyle: opacity 1 - progress/75, translateY 0→28, no touches once fading.
private struct BrowserTabViewHide: AnimatableModifier {
  var progress: CGFloat
  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    content
      .opacity(max(0, 1 - progress / 75))
      .offset(y: 28 * min(1, max(0, progress / 100)))
      .allowsHitTesting(progress <= 0)
  }
}
