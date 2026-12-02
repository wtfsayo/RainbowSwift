// Port of src/features/rnbw-membership/screens/rnbw-membership-tiers-sheet/RnbwMembershipTiersSheet.tsx
import SwiftUI

struct MembershipTiersSheet: View {
  let store: MembershipStore
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.panModalDismiss) private var close
  @State private var page = 0
  @State private var pageHeights: [Int: CGFloat] = [:]

  private var pageHeight: CGFloat { pageHeights[page] ?? 400 }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottom) {
        Color.clear.contentShape(Rectangle()).onTapGesture { close() }
        ScrollView {
          VStack(spacing: 0) {
            TabView(selection: $page) {
              ForEach(Array(store.tiers.enumerated()), id: \.element.id) { index, tier in
                VStack(spacing: 32) {
                  MembershipBadge(tier: tier, height: 42)
                  VStack(spacing: 20) {
                    RText(L.t("rnbw_membership.shared.tier_label", ["tierName": tier.name]), .heading34, weight: .heavy, align: .center)
                    HStack(spacing: 4) {
                      RText("\(AmountFormatting.plainString(Decimal(tier.cashbackBps) / 100))%", .body17, weight: .heavy)
                      RText(L.t("rnbw_membership.shared.fee_cashback"), .body17, weight: .semibold, token: .labelTertiary)
                    }
                  }
                  MembershipProgress(tier: tier, index: index, count: store.tiers.count, progress: 0)
                  VStack(spacing: 16) {
                    membershipRow(L.t("rnbw_membership.shared.fee_cashback"), "\(AmountFormatting.plainString(Decimal(tier.cashbackBps) / 100))%")
                    Divider()
                    membershipRow(L.t("rnbw_membership.membership_tiers_sheet.stake_to_unlock"), "\(membershipNumber(AmountFormatting.decimalAmount(raw: tier.minStakeAmount, decimals: 18) ?? 0)) RNBW")
                  }.padding(.horizontal, 8)
                }
                .padding(.horizontal, 32).padding(.bottom, 42)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                  pageHeights[index] = height
                }
                .tag(index)
              }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .frame(height: pageHeight)
          }
          .panModalContent()
          .padding(.top, 53).padding(.bottom, 20)
          .background {
            LinearGradient(colors: tierBackground, startPoint: .top, endPoint: .init(x: 0.5, y: 0.31))
              .background(colorScheme == .dark ? RColor.browserCardNoImage : RColor.surfacePrimary)
          }
          .overlay(alignment: .top) {
            Capsule().fill(RColor.labelTertiary).frame(width: 36, height: 5).padding(.top, 14)
              .frame(maxWidth: .infinity).contentShape(Rectangle()).panModalDragRegion()
          }
          .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: max(0, min(geometry.size.height - max(bottomInset, 8), pageHeight + 73)))
        .padding(.horizontal, 8).padding(.bottom, max(bottomInset, 8))
      }
    }
    .onAppear { page = store.tierIndex }
  }

  private var tierBackground: [Color] {
    store.tiers[min(page, store.tiers.count - 1)].backgroundColors(dark: colorScheme == .dark)
  }
}

extension MembershipTier {
  func badgeColors(dark: Bool) -> [Color] {
  switch appearance {
  case .silver: return dark ? RColor.Rnbw.Tier.silverBadgeDark : RColor.Rnbw.Tier.silverBadgeLight
  case .gold: return RColor.RnbwButton.fill
  case .diamond: return dark ? RColor.Rnbw.Tier.diamondDark : RColor.Rnbw.Tier.diamondLight
  case .black: return RColor.Rnbw.Tier.black
  default: return RColor.Rnbw.Tier.basicBadge
  }
  }

  func progressColors(dark: Bool) -> [Color] {
  switch appearance {
  case .silver: return RColor.Rnbw.Tier.silverProgress
  case .gold: return RColor.Rnbw.Tier.goldProgress
  case .diamond: return dark ? RColor.Rnbw.Tier.diamondDark : RColor.Rnbw.Tier.diamondLight
  case .black: return RColor.Rnbw.Tier.black
  default: return RColor.Rnbw.Tier.basicProgress
  }
}
}

struct MembershipBadge: View {
  @Environment(\.colorScheme) private var colorScheme
  let tier: MembershipTier
  let height: CGFloat
  var borderWidth: CGFloat = 2
  private var dark: Bool { colorScheme == .dark }
  var body: some View {
    RText(tier.name.localizedUppercase, height == 36 ? .body17 : .heading22, weight: .heavy, color: .white)
      .overlay {
        LinearGradient(colors: tier.textColors(dark: dark), startPoint: .top, endPoint: .bottom)
          .mask(RText(tier.name.localizedUppercase, height == 36 ? .body17 : .heading22, weight: .heavy))
          .padding(.vertical, -8)
      }
      .padding(.horizontal, height == 36 ? 14 : 16)
      .frame(height: height)
      .background {
        // TierBadge.tsx:94-111 draws the opaque gradient after the inner-shadow view.
        Capsule().fill(LinearGradient(colors: tier.badgeColors(dark: dark), startPoint: .top, endPoint: .bottom))
          .overlay {
            if tier.appearance == .black {
              Capsule().fill(LinearGradient(colors: RColor.Rnbw.Tier.blackRainbow, startPoint: .leading, endPoint: .trailing))
                .blendMode(.hardLight).opacity(0.5)
            }
          }
      }
      // TierBadge.tsx:19-24,76-94; tierVisuals.ts:198-199,229-235.
      .overlay(Capsule().strokeBorder(LinearGradient(colors: tier.borderColors(dark: dark), startPoint: .top, endPoint: .bottom), lineWidth: borderWidth))
      .shadow(color: tier.appearance == .basic && !dark ? RColor.Rnbw.basicBadgeLightShadow : (dark && tier.appearance != .basic && tier.appearance != .black ? .clear : RColor.Rnbw.badgeShadow),
              radius: tier.appearance == .basic && !dark ? 9 : 6, x: 0, y: tier.appearance == .basic && !dark ? 8 : 4)
      .shadow(color: tier.glow(dark: dark).color.opacity(tier.glow(dark: dark).opacity), radius: 30)
  }
}

extension MembershipTier {
  func backgroundColors(dark: Bool) -> [Color] {
    let color: Color
    switch appearance {
    case .silver: color = dark ? RColor.Rnbw.Tier.silverBackgroundDark : RColor.Rnbw.Tier.silverBackgroundLight
    case .gold: color = RColor.Rnbw.learnGradientDark
    case .diamond: color = dark ? RColor.Rnbw.Tier.diamondBackgroundDark : RColor.Rnbw.Tier.diamondBackgroundLight
    case .black: return [.clear, .clear]
    case .basic: color = RColor.cashIntroBlue
    }
    return [color.opacity(dark ? 0.16 : 0.4), color.opacity(0)]
  }

  func textColors(dark: Bool) -> [Color] {
    switch appearance {
    case .silver: dark ? RColor.Rnbw.Tier.silverTextDark : RColor.Rnbw.Tier.silverTextLight
    case .gold: RColor.RnbwButton.text
    case .diamond: dark ? RColor.Rnbw.Tier.diamondTextDark : RColor.Rnbw.Tier.diamondTextLight
    default: [.white, .white]
    }
  }

  /// tierVisuals.ts badge `border`: light is black @ 0.02/0.05 for every tier but BLACK (:198, :231-:280); dark is the tier tint @ 0.5/0.3.
  func borderColors(dark: Bool) -> [Color] {
    if appearance == .black { return [.clear, .clear] }
    guard dark else { return [RColor.Rnbw.black05, RColor.Rnbw.black02] }
    let tint: Color
    switch appearance {
    case .silver: tint = RColor.Rnbw.Tier.silverBorder
    case .gold: tint = RColor.Rnbw.Tier.goldBorder
    case .diamond: tint = RColor.Rnbw.Tier.diamondDark[0]
    default: tint = RColor.Rnbw.Tier.basicBorder
    }
    return [tint.opacity(0.3), tint.opacity(0.5)]
  }

  /// tierVisuals.ts badge glow shadow: SILVER :243-:244, GOLD :256-:257, DIAMOND :269-:270 (light, dark).
  func glow(dark: Bool) -> (color: Color, opacity: Double) {
    switch appearance {
    case .silver: return (dark ? RColor.Rnbw.Tier.silverGlowDark : RColor.Rnbw.Tier.silverGlowLight, 0.6)
    case .gold: return (dark ? RColor.Rnbw.Tier.goldGlowDark : RColor.Rnbw.Tier.goldGlowLight, dark ? 0.6 : 0.4)
    case .diamond: return (RColor.Rnbw.Tier.diamondBackgroundDark, dark ? 0.6 : 0.3)
    default: return (.clear, 0.6)
    }
  }
}

struct MembershipProgress: View {
  @Environment(\.colorScheme) private var colorScheme
  let tier: MembershipTier
  let index: Int
  let count: Int
  let progress: Double
  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width
      let segment = (width - 24) / CGFloat(max(count - 1, 1))
      let fill = min(width, 24 + (CGFloat(index) + CGFloat(progress)) * segment)
      ZStack(alignment: .leading) {
        Capsule().fill(colorScheme == .dark ? RColor.Rnbw.Tier.progressTrackDark : RColor.surfaceSecondary)
        HStack(spacing: 0) {
          ForEach(0..<max(count, 1), id: \.self) { index in
            if index > 0 { Spacer(minLength: 0) }
            Circle().fill(colorScheme == .dark ? RColor.Rnbw.white05 : RColor.Rnbw.Tier.progressMarkerLight).frame(width: 8, height: 8)
          }
        }.padding(.horizontal, 12)
        Capsule().fill(LinearGradient(colors: tier.progressColors(dark: colorScheme == .dark), startPoint: .top, endPoint: .bottom)).frame(width: fill)
          .shadow(color: tier.level == MembershipTierLevel.basic.rawValue ? RColor.Rnbw.Tier.basicProgressShadow : .clear, radius: 2.5)
        Capsule().fill(RColor.Rnbw.white55).frame(width: max(0, fill - 10), height: 5).blur(radius: 2).offset(x: 5, y: -4)
      }
    }.frame(height: 24)
  }
}
