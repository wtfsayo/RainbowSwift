import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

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
// SwipeNavigator.tsx:157,188 and animationConfigs.ts:78-91: the tab pill's config is immediate in test mode.
// Tab presses set position without animation (scenes: swipeEnabled false, animationEnabled false).

enum RainbowTab: Int, CaseIterable, Identifiable {
  case wallet, discover, browser, activity, sports, rnbw

  var id: Int { rawValue }

  /// TAB_BAR_ICONS asset base name.
  var icon: String {
    switch self {
    case .wallet: "TabHome"
    case .discover: "TabDiscover"
    case .browser: "TabDappBrowser"
    case .activity: "TabActivity"
    case .sports: "TabSports"
    case .rnbw: ExperimentalFlags.isOn(.rnbwMembership) || RemoteConfigStore.shared.bool("rnbw_membership_enabled") || AppEnvironment.isTest ? "TabMembership" : "TabPoints"
    }
  }

  /// hasTransparentInnerFill = tabDiscover | tabPoints | tabDappBrowser
  var hasTransparentInnerFill: Bool { self == .discover || self == .browser || (self == .rnbw && icon == "TabPoints") }

  /// Icon.js registers `<icon>InnerFill` / `<icon>Inner` for these; tabSports has neither, so its
  /// masked fill layers render nothing (Icon falls back to an empty Flex).
  var hasInnerLayers: Bool { self != .sports && !(self == .rnbw && icon == "TabMembership") }

  func backgroundColor(isDark: Bool) -> Color {
    switch self {
    case .wallet, .activity: isDark ? Color(hex: 0x12131A) : .white
    case .discover, .browser: isDark ? .black : Color(hex: 0xF7F7F9)
    case .sports: isDark ? Color(hex: 0x0B0B0B) : Color(hex: 0xFEFFFF)
    case .rnbw: icon == "TabMembership" ? (isDark ? Color(hex: 0x12131A) : .white) : (isDark ? .black : Color(hex: 0xF7F7F9))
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
  @AppStorage("experimental.RNBW Rewards") private var rewards = false
  @AppStorage("experimental.RNBW Membership") private var membership = false

  private var tabs: [RainbowTab] {
    let showRnbw = rewards || membership || remoteConfig.bool("rnbw_rewards_enabled") || remoteConfig.bool("rnbw_membership_enabled") || AppEnvironment.isTest
    let showSports = (remoteConfig.bool("polymarket_enabled") || ExperimentalFlags.isOn(.polymarket)) && !AppEnvironment.isTest
    var routes: [RainbowTab] = [.wallet, .discover, .browser, showSports ? .sports : .activity]
    if showRnbw { routes.append(.rnbw) }
    return routes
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
    let pillX = (tabWidth - pillWidth) / 2 + TabBarMetrics.innerPadding + tabWidth * CGFloat(tabs.firstIndex(of: focused) ?? 0)
    let totalHeight = TabBarMetrics.baseHeight + safeBottom + 6
    let isDark = colorMode?.isDark ?? (scheme == .dark)

    ZStack(alignment: .bottom) {
      // Background fade
      (focused == .browser || (focused == .rnbw && focused.icon == "TabPoints") ? Color.clear : focused.backgroundColor(isDark: isDark))
        .frame(height: totalHeight)
        .mask(EasingGradient(startOpacity: 0, endOpacity: 0.92))
        .allowsHitTesting(false)

      // Bar
      ZStack(alignment: .topLeading) {
        VariableBlur()
        LinearGradient(
          colors: isDark
            ? [Color(rnRed: 57, green: 58, blue: 64, opacity: 0.36), Color(rnRed: 57, green: 58, blue: 64, opacity: 0.32)]
            : [Color.white.opacity(0.72), Color.white.opacity(0.52)],
          startPoint: .top, endPoint: .bottom
        )
        if isDark {
          LinearGradient(colors: [.white.opacity(0.02), .white.opacity(0)], startPoint: .top, endPoint: .bottom)
        }
        if focused == .browser {
          isDark ? Color.black : Color(hex: 0xF7F7F9)
        }

        RoundedRectangle(cornerRadius: TabBarMetrics.baseHeight / 2 - TabBarMetrics.innerPadding, style: .continuous)
          .fill(accent.opacity(isDark ? 0.2 : 0.1))
          .frame(width: pillWidth, height: TabBarMetrics.pillHeight)
          .offset(x: pillX, y: TabBarMetrics.innerPadding)
          .animation(AppEnvironment.isTest ? nil : .interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70), value: focused)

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
          .strokeBorder(isDark ? Color(hex: 0xF5F8FF).opacity(0.06) : Color.white.opacity(0.64), lineWidth: 4 / 3)
      }
      .shadow(color: .black.opacity(isDark ? 0.6 : (focused == .browser ? 0 : 0.16)), radius: 18, x: 0, y: 12)
      .padding(.bottom, totalHeight - TabBarMetrics.baseHeight)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    .ignoresSafeArea(edges: .bottom)
  }
}

// MARK: - BaseTabIcon

private struct BaseTabIcon: View {
  @Environment(ActivityStore.self) private var activity
  let tab: RainbowTab
  let isFocused: Bool
  let accent: Color
  let onPress: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Button(action: onPress) {
        Group {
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
      .accessibilityLabel(tab.accessibilityName)
      .accessibilityIdentifier("tab-bar-icon-\(tab.routeName)")
      .accessibilityValue(AppEnvironment.isTest ? tab.icon : "")
      .accessibilityAddTraits(isFocused ? .isSelected : [])
      Spacer(minLength: 0)
    }
    .padding(.top, TabBarMetrics.innerPadding)
    .frame(maxHeight: .infinity)
  }
}

// ActivityTabIcon.tsx:24-56; AnimatedSpinner.tsx:22-27,54-58,70-78,98-102.
private struct ActivityTabIcon: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        .rotationEffect(.degrees(rotation && !reduceMotion ? 360 : 0))
        .scaleEffect(visible || reduceMotion ? 1 : 0)
        .opacity(visible || reduceMotion ? 1 : 0)
      RText("\(count)", textType, weight: .heavy, color: accent, align: .center)
    }
    .frame(width: TabBarMetrics.iconSize, height: TabBarMetrics.iconSize)
    .accessibilityIdentifier("transactions-pending-tab-icon")
    .onAppear {
      guard !reduceMotion else { return }
      withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { rotation = true }
      withAnimation(.easeInOut(duration: 0.3)) { visible = true }
    }
    .onChange(of: reduceMotion) { _, reduced in
      if reduced {
        rotation = false
        visible = true
      } else {
        withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { rotation = true }
      }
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
    let outline = isDark ? Color(hex: 0xF5F8FF).opacity(0.56) : Color(rnRed: 27, green: 29, blue: 31, opacity: 0.5)
    let iconColor = isFocused ? accent : outline
    ZStack {
      // InnerFill
      if hasInnerLayers {
        ZStack {
          (isFocused ? (hasTransparentInnerFill ? Color(hex: isDark ? 0x1F2020 : 0xFEFEFE) : accent) : outline)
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
          isFocused ? Color(hex: isDark ? 0x171819 : 0xFEFEFE) : outline
          iconColor.opacity(0.25)
        }
        .mask(asset(icon + "Inner"))
      }
    }
    .frame(width: size, height: size)
    .shadow(color: (isDark ? Color.black : accent).opacity(isFocused ? 0.2 : 0), radius: 3, x: 0, y: 2)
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

// react-native-blur-view VariableBlurView: radius 16, saturation 1.5,
// points (0.5, 1.2) → (0.5, 0), feather 8, dimension-clamped.
private struct VariableBlur: UIViewRepresentable {
  func makeUIView(context: Context) -> TabBarBlurView { TabBarBlurView() }
  func updateUIView(_ view: TabBarBlurView, context: Context) {}
}

private final class TabBarBlurView: UIView {
  private let surface = UIView()
  private let transparentInput = UIView()
  private let effect = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
  private let blur = TabBarBlurView.filter("variableBlur")
  private let saturation = TabBarBlurView.filter("colorSaturate")
  private let imageContext = CIContext()
  private var maskSize = CGSize.zero

  init() {
    super.init(frame: .zero)
    clipsToBounds = true
    let pixel = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    transparentInput.layer.contents = pixel
    addSubview(surface)
    surface.addSubview(transparentInput)
    surface.addSubview(effect)
    effect.subviews.dropFirst().forEach { $0.isHidden = true }
    blur?.setValue(true, forKey: "inputNormalizeEdges")
    saturation?.setValue(1.5, forKey: "inputAmount")
    NotificationCenter.default.addObserver(self, selector: #selector(refreshFilters),
                                           name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  deinit { NotificationCenter.default.removeObserver(self) }

  override func layoutSubviews() {
    super.layoutSubviews()
    surface.frame = bounds
    effect.frame = surface.bounds
    let scale = max(window?.screen.scale ?? traitCollection.displayScale, 1)
    transparentInput.frame = surface.bounds.insetBy(dx: -2 / scale, dy: -2 / scale)
    guard bounds.width > 0, bounds.height > 0, bounds.size != maskSize else { return }
    maskSize = bounds.size
    let radius = min(16, bounds.height / 3)
    let feather = min(8, max(0, bounds.height / 3 - radius))
    let gradient = CIFilter.linearGradient()
    gradient.point0 = CGPoint(x: bounds.midX, y: bounds.height)
    gradient.point1 = CGPoint(x: bounds.midX, y: -0.2 * bounds.height)
    gradient.color0 = .black
    gradient.color1 = .clear
    guard let image = gradient.outputImage else { return }
    let softened = image.clampedToExtent().applyingGaussianBlur(sigma: feather)
    let rect = bounds.integral.offsetBy(dx: 0, dy: -round(feather * 1.25))
    guard let mask = imageContext.createCGImage(softened, from: rect) else { return }
    blur?.setValue(radius, forKey: "inputRadius")
    blur?.setValue(mask, forKey: "inputMaskImage")
    applyFilters()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    applyFilters()
    if let backdrop = findBackdrop(in: effect), let screen = window?.screen {
      backdrop.setValue(screen.scale, forKey: "scale")
    }
  }

  @objc private func refreshFilters() { applyFilters() }

  private func findBackdrop(in view: UIView) -> CALayer? {
    if let type = NSClassFromString("CABackdropLayer"), view.layer.isKind(of: type) { return view.layer }
    for child in view.subviews {
      if let layer = findBackdrop(in: child) { return layer }
    }
    return nil
  }

  private func applyFilters() {
    guard let backdrop = findBackdrop(in: effect), let blur, let saturation else { return }
    backdrop.filters = []
    surface.layer.filters = []
    surface.layer.filters = [blur, saturation]
  }

  private static func filter(_ type: String) -> NSObject? {
    guard let filterClass = NSClassFromString("CAFilter") as? NSObject.Type else { return nil }
    return filterClass.perform(NSSelectorFromString("filterWithType:"), with: type)?.takeUnretainedValue() as? NSObject
  }
}
