// Port of src/screens/WalletScreen/WalletScreen.tsx
// Port of WalletScreen → RecyclerAssetList2 (src/components/asset-list/RecyclerAssetList2/index.tsx),
// laid out from the cell sequence in src/helpers/buildWalletSections.tsx (withBriefBalanceSection)
// and heights in core/ViewDimensions.tsx.
//
// Profile rows are wrapped in ProfileRowWrapper (marginTop -ProfileStickyHeaderHeight 52), which cancels
// the leading 52pt PROFILE_STICKY_HEADER cell. Content origin is the safe-area top, so the visual
// positions (from safe-area top) are:
//   PROFILE_AVATAR_ROW_SPACE_BEFORE 24 → PROFILE_AVATAR_ROW 80 → SPACE_AFTER 15
//   → PROFILE_NAME_ROW 16 → SPACE_AFTER 19
//   → [PROFILE_BALANCE_ROW 24 → SPACE_AFTER 24]           only when hasTokens || loading
//   → PROFILE_ACTION_BUTTONS_ROW 80
//   → hasTokens ? ACTION_BUTTONS_ROW_SPACE_AFTER 24 : BIG_EMPTY_WALLET_SPACER 32
//   → content: COIN cells (59) | LOADING_ASSETS ×5 (59) | empty-wallet cards
// Empty wallet: RECEIVE_CARD 174, EMPTY_WALLET_SPACER 20, ETH_CARD 284.3, EMPTY_WALLET_SPACER 20,
//   LEARN_CARD 185, BIG_EMPTY_WALLET_SPACER 32, DISCOVER_MORE_BUTTON 40 (discover enabled).
// ExternalScrollView adds paddingBottom 100 + safe-area bottom.
//
// NavbarOverlay (same file): navbar 60 at safe-area top, inset 20, QR (U+1003B9) left, menu (U+100360) right.
//   background (surfacePrimary): opacity 0 → 1 once scrolled past yOffset (= insets.top)
//   shadow black, radius 20, y 4, opacity 0 → 0.2 over [yOffset, yOffset + 19]
//   ProfileNameRow "header" title: opacity 0 → 1 over [yOffset, yOffset + 38]
// ProfileAvatarRow scroll: opacity 1 → 0, translateY 0 → 12, scale 1 → 0.5 over [1, navbarHeight + insets.top].
import SwiftUI
import UIKit

struct WalletView: View {
  @Environment(AppRouter.self) private var router
  var onOpenActivity: () -> Void

  @Environment(AppModel.self) private var app
  @State private var scrollY: CGFloat = 0
  @State private var toastVisible = false
  @State private var ethCard = EthCardLoader()
  @State private var smallBalancesOpen = false
  @State private var selectedAsset: WalletAsset?
  @State private var sendAfterAssetDismissal = false
  @Environment(\.openURL) private var openURL
  @AppStorage("nativeCurrency") private var currencyCode = NativeCurrency.usd.code

  private let navbarHeight: CGFloat = 60

  var body: some View {
    GeometryReader { geo in
      let safeTop = geo.safeAreaInsets.top
      ZStack(alignment: .top) {
        ScrollView {
          VStack(spacing: 0) {
            profileHeader(safeTop: safeTop)
            content
          }
          .padding(.bottom, 100 + geo.safeAreaInsets.bottom)
        }
        .modifier(ScrollOffsetReader(offset: $scrollY))
        .scrollIndicators(.hidden)
        .refreshable {
          await app.refreshUserAssets()
          await ethCard.load()
        }

        NavbarOverlay(
          accent: accent,
          name: app.account?.displayName ?? "",
          scrollY: scrollY,
          yOffset: safeTop,
          safeTop: safeTop,
          onPressQR: { router.present(.receive) },
          onSelectQRCode: { router.present(.receive) },
          onPressActivity: onOpenActivity,
          onPressSettings: { router.present(.settings) },
          onPressProfile: { router.present(.changeWallet) }
        )

        Toast(text: "\u{100063} Address Copied", isVisible: toastVisible)
      }
      .background(RColor.surfacePrimary.ignoresSafeArea())
    }
    .sheet(item: $selectedAsset, onDismiss: {
      if sendAfterAssetDismissal {
        sendAfterAssetDismissal = false
        router.present(.send)
      }
    }) { asset in
      ExpandedAssetSheet(asset: asset) {
        sendAfterAssetDismissal = true
        selectedAsset = nil
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("expanded-asset-sheet")
    }
    .task { await ethCard.load() }
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)") {
      smallBalancesOpen = false
      await app.refreshUserAssets()
    }
  }

  // MARK: - Profile header

  @ViewBuilder
  private func profileHeader(safeTop: CGFloat) -> some View {
    let collapse = min(max((scrollY - 1) / (navbarHeight + safeTop - 1), 0), 1)
    VStack(spacing: 0) {
      Color.clear.frame(height: 24)
      Button { router.present(.changeWallet) } label: {
        ProfileAvatarRow(accent: accent, emoji: app.account?.emoji ?? "")
      }
        .buttonStyle(.pressAnimation())
        .opacity(1 - collapse)
        .scaleEffect(1 - 0.5 * collapse)
        .offset(y: 12 * collapse)
        .frame(height: 80)
      Color.clear.frame(height: 15)
      ProfileNameRow(name: app.account?.displayName ?? "", onPress: { router.present(.changeWallet) }, onLongPress: copyAddress)
        .frame(height: 16)
      Color.clear.frame(height: 19)
      if showsBalanceRow {
        ProfileBalanceRow(balance: app.userAssets.map { assets in
          AmountFormatting.nativeDisplay(assets.reduce(Decimal.zero) { $0 + $1.nativeValue })
        })
          .frame(height: 24)
        Color.clear.frame(height: 24)
      }
      ProfileActionButtonsRow(
        accent: accent,
        onBuy: nil,
        onSwap: nil,
        onSend: { router.present(.send) },
        onCopy: copyAddress
      )
      .frame(height: 80)
      Color.clear.frame(height: hasTokens ? 24 : 32)
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    if hasTokens {
      ForEach(assetsAboveDivider) { asset in
        BalanceCoinRow(asset: asset) { selectedAsset = asset }
          .recyclerCell(height: 59)
      }
      CoinDivider(
        balance: assetsBelowDivider.reduce(Decimal.zero) { $0 + $1.nativeValue },
        hasSmallBalances: !assetsBelowDivider.isEmpty,
        isOpen: $smallBalancesOpen
      )
      if smallBalancesOpen && !assetsBelowDivider.isEmpty {
        Color.clear.frame(height: 13)
        ForEach(assetsBelowDivider) { asset in
          BalanceCoinRow(asset: asset) { selectedAsset = asset }
            .recyclerCell(height: 59)
        }
      }
    } else if isLoadingUserAssets {
      ForEach(0..<5, id: \.self) { _ in AssetListItemSkeleton() }
    } else {
      CardRowWrapper {
        ReceiveAssetsCard(accent: accent, onPressQRCode: { router.present(.receive) }, onPressCopy: copyAddress)
      }
      .recyclerCell(height: 174)
      Color.clear.frame(height: 20)
      CardRowWrapper {
        EthCard(
          price: ethCard.price,
          priceChange24h: ethCard.priceChange24h,
          chartPoints: ethCard.chartPoints,
          accent: accent,
          addCashEnabled: true, // production remote config f2c_enabled
          onPressBuy: {}        // add-cash flow not ported; same inert Buy as the header row
        )
      }
      .recyclerCell(height: 284.3)
      Color.clear.frame(height: 20)
      CardRowWrapper {
        RotatingLearnCard { url in openURL(url) }
      }
      .recyclerCell(height: 185)
      Color.clear.frame(height: 32)
      CardRowWrapper {
        DiscoverMoreButton(accent: accent, discoverEnabled: false, onPress: {})
      }
      .recyclerCell(height: 40)
    }
  }

  // MARK: - State

  private var accent: Color { app.account?.accentColor ?? .blue50 }

  private var ownedAssets: [WalletAsset] { app.userAssets ?? [] }

  // USD smallThreshold is $1: only values strictly above it are standard.
  // Show up to five standard assets; only if there are none, show the first five
  // small assets. Remaining standard assets precede small assets below the divider.
  private var assetsAboveDivider: [WalletAsset] {
    let standard = ownedAssets.filter { $0.nativeValue > 1 }
    return Array((standard.isEmpty ? ownedAssets : standard).prefix(5))
  }

  private var assetsBelowDivider: [WalletAsset] {
    let standard = ownedAssets.filter { $0.nativeValue > 1 }
    if standard.isEmpty { return Array(ownedAssets.dropFirst(5)) }
    return Array(standard.dropFirst(5)) + ownedAssets.filter { $0.nativeValue <= 1 }
  }

  private var hasTokens: Bool { !ownedAssets.isEmpty }
  private var isLoadingUserAssets: Bool { app.userAssets == nil }
  /// shouldHideBalanceRow = !isLoadingUserAssets && !isLoadingBalance && !hasTokens
  private var showsBalanceRow: Bool { hasTokens || isLoadingUserAssets }

  private func copyAddress() {
    guard let address = app.account?.address else { return }
    UIPasteboard.general.string = address
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    guard !toastVisible else { return }
    toastVisible = true
    Task {
      try? await Task.sleep(for: .seconds(2))
      toastVisible = false
    }
  }
}

/// RecyclerListView cell: the slot height is fixed (ViewDimensions), the child keeps its own
/// height and overflows visibly, so a 174.1pt card in a 174pt slot is never compressed.
private extension View {
  func recyclerCell(height: CGFloat) -> some View {
    fixedSize(horizontal: false, vertical: true)
      .frame(height: height, alignment: .top)
  }
}

/// RN `contentOffset.y` (Animated.event on the ExternalScrollView). Content top inset is 0, so the
/// offset equals contentOffset.y + contentInsets.top. Also hides iOS 26's automatic scroll-edge
/// blur, which a bare UIScrollView (no navigation bar) in the RN app never shows.
private struct ScrollOffsetReader: ViewModifier {
  @Binding var offset: CGFloat

  func body(content: Content) -> some View {
    if #available(iOS 26, *) {
      content
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in offset = y }
        .scrollEdgeEffectHidden(true, for: .top)
    } else if #available(iOS 18, *) {
      content
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in offset = y }
    } else {
      content
    }
  }
}

// MARK: - ProfileAvatarRow / EmojiAvatar
// (profile-header/ProfileAvatarRow.tsx) 80pt circle, accent background, emoji fontSize 48 (iOS).
// Shadows: {0, 2, blur 8, 0.08, shadowFar} + {0, 8, blur 24, 0.3, shadowFar (dark)}.
// Press: ButtonPressAnimation (default 0.86) → profile/change wallet (single-wallet build: no-op).

struct ProfileAvatarRow: View {
  let accent: Color
  let emoji: String

  var body: some View {
    ZStack {
      Circle().fill(accent)
      Text(emoji.uppercased()).font(.system(size: 48))
    }
    .frame(width: 80, height: 80)
    .rainbowShadow([
      ShadowLayer(x: 0, y: 2, blur: 8, color: .black, opacity: 0.08),
      ShadowLayer(x: 0, y: 8, blur: 24, color: .black, opacity: 0.3),
    ])
    .accessibilityIdentifier("avatar-button")
  }
}

// MARK: - ProfileNameRow (profile-header/ProfileNameRow.tsx)
// Row gap 4: Text 22pt bold label, 1 line, ellipsize middle | caretDownIcon 22×9 secondary60.
// ButtonPressAnimation scaleTo 0.84; long press copies the address (haptic + toast).

struct ProfileNameRow: View {
  let name: String
  var onPress: () -> Void = {}
  var onLongPress: () -> Void = {}

  var body: some View {
    Button(action: onPress) {
      HStack(spacing: 4) {
        Text(name)
          .font(.custom(RainbowWeight.bold.rawValue, size: 22))
          .tracking(0.34)
          .foregroundColor(RColor.label)
          .lineLimit(1)
          .truncationMode(.middle)
          .modifier(CapsizeTrim(size: 22, lineHeight: 28))
        Image(systemName: "chevron.down")
          .font(.system(size: 9, weight: .heavy))
          .foregroundColor(RColor.secondary60)
          .frame(width: 22, height: 9)
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.84))
    .padding(16) // Bleed/Inset HIT_SLOP 16
    .contentShape(Rectangle())
    .onLongPressGesture(perform: onLongPress)
    .padding(-16)
    .accessibilityIdentifier("profile-name-\(name)")
  }
}

// MARK: - ProfileBalanceRow (profile-header/ProfileBalanceRow.tsx)
// Box paddingHorizontal 36, height 24: AnimatedNumber 34pt heavy label (26pt when > 14 chars).
// Loading: Skeleton FakeText 200×24.

struct ProfileBalanceRow: View {
  let balance: String?

  var body: some View {
    if let balance {
      let type: RainbowType = balance.count > 14
        ? RainbowType(size: 26, lineHeight: 32, tracking: 0.36, weight: .heavy)
        : RainbowType(size: 34, lineHeight: 41, tracking: 0.38, weight: .heavy)
      RText(balance, type, weight: .heavy, color: RColor.label, align: .center)
        .contentTransition(.numericText())
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 36)
    } else {
      Skeleton { FakeText(width: 200, height: 24) }
        .frame(width: 200, height: 24)
    }
  }
}

// MARK: - ProfileActionButtonsRow (profile-header/ProfileActionButtonsRow.tsx)
// Inset horizontal 17 → Columns (equal): Buy (add_cash) U+10004C | Swap U+100585 | Send U+10021F | Copy U+100405.
// ActionButton: ButtonPressAnimation (default 0.86, disabled when no onPress)
//   Stack space 10, centered:
//   ├── Box 60×60 radius 60, accent background; shadows {0, 8, blur 24, 0.3, shadowFar} + {0, 2, blur 6, 0.04}
//   │   └── Text "icon 23px" bold label
//   └── Text 14px/19px (Deprecated) medium secondary80

struct ProfileActionButtonsRow: View {
  let accent: Color
  let onBuy: (() -> Void)?
  let onSwap: (() -> Void)?
  let onSend: () -> Void
  let onCopy: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      ActionButton(icon: "\u{10004C}", title: "Buy", accent: accent, onPress: onBuy)
      ActionButton(icon: "\u{100585}", title: "Swap", accent: accent, onPress: onSwap)
      ActionButton(icon: "\u{10021F}", title: "Send", accent: accent, onPress: onSend)
      ActionButton(icon: "\u{100405}", title: "Copy", accent: accent, onPress: onCopy)
    }
    .padding(.horizontal, 17)
  }
}

private struct ActionButton: View {
  let icon: String
  let title: String
  let accent: Color
  let onPress: (() -> Void)?

  private static let iconType = RainbowType(size: 23, lineHeight: 27, tracking: 0, weight: .bold)
  private static let labelType = RainbowType(size: 14, lineHeight: 19, tracking: 0.6, weight: .medium)

  var body: some View {
    Button { onPress?() } label: {
      VStack(spacing: 10) {
        ZStack {
          Circle().fill(accent)
          RText(icon, Self.iconType, weight: .bold, color: RColor.label, align: .center)
        }
        .frame(width: 60, height: 60)
        .rainbowShadow([
          ShadowLayer(x: 0, y: 8, blur: 24, color: .black, opacity: 0.3),
          ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.04),
        ])
        RText(title, Self.labelType, weight: .medium, color: RColor.secondary80, align: .center)
      }
      .frame(maxWidth: .infinity)
    }
    .buttonStyle(.pressAnimation())
    .disabled(onPress == nil)
    .accessibilityLabel(title)
    .accessibilityIdentifier("\(title.lowercased())-button")
  }
}

// MARK: - NavbarOverlay (RecyclerAssetList2/index.tsx) + Navbar + NavbarTextIcon

private struct NavbarOverlay: View {
  let accent: Color
  let name: String
  let scrollY: CGFloat
  let yOffset: CGFloat
  let safeTop: CGFloat
  let onPressQR: () -> Void
  let onSelectQRCode: () -> Void
  /// handleNavigateToActivity → Routes.PROFILE_SCREEN (shown while the sports tab replaces Activity)
  let onPressActivity: () -> Void
  let onPressSettings: () -> Void
  let onPressProfile: () -> Void

  var body: some View {
    let past = scrollY >= yOffset
    let shadowProgress = min(max((scrollY - yOffset) / 19, 0), 1)
    let titleProgress = min(max((scrollY - yOffset) / 38, 0), 1)

    ZStack(alignment: .top) {
      RColor.surfacePrimary
        .frame(height: safeTop + 60)
        .shadow(color: .black.opacity(0.2 * shadowProgress), radius: 20, x: 0, y: 4)
        .opacity(past ? 1 : 0)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)

      ZStack {
        HStack {
          Button(action: onPressQR) { NavbarTextIcon(icon: "\u{1003B9}", color: accent) }
            .buttonStyle(.pressAnimation())
            .accessibilityLabel("QR Scanner")
          Spacer()
          // showSportsTab: Box flexDirection row, gap 12 → [settings DropdownMenu, ActivityIcon]
          HStack(spacing: 12) {
            // Connected Apps is unavailable until its subsystem is ported.
            Menu {
              Button("Settings", systemImage: "gear", action: onPressSettings)
              Button("My QR Code", systemImage: "qrcode", action: onSelectQRCode)
              Button("Connected Apps", systemImage: "app.badge.checkmark") {}
                .disabled(true)
            } label: {
              NavbarTextIcon(icon: "\u{100360}", color: accent)
            }
            .accessibilityIdentifier("settings-menu")

            // ActivityIcon with no pending transactions: Navbar.TextIcon U+10042B
            Button(action: onPressActivity) { NavbarTextIcon(icon: "\u{10042B}", color: accent) }
              .buttonStyle(.pressAnimation())
              .accessibilityLabel("Activity")
              .accessibilityIdentifier("activity-button")
          }
        }
        .padding(.horizontal, 20)

        ProfileNameRow(name: name, onPress: onPressProfile)
          .opacity(titleProgress)
          .allowsHitTesting(titleProgress >= 1)
          .offset(y: -2)
      }
      .frame(height: 60)
    }
  }
}

/// NavbarTextIcon: 36×36, radius 18, background accent @ 0.2 (dark); inner shadow black 0.3 radius 3 y 2;
/// Text "icon 17px" bold, accent color, centered.
private struct NavbarTextIcon: View {
  let icon: String
  let color: Color

  var body: some View {
    ZStack {
      Circle().fill(color.opacity(0.2))
      RText(icon, RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .bold), weight: .bold, color: color, align: .center)
        .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 2)
    }
    .frame(width: 36, height: 36)
  }
}
