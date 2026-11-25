// Port of src/features/rnbw-membership/screens/rnbw-membership-tiers-sheet/RnbwMembershipTiersSheet.tsx
// Panel: top 53 bottom 20; pager page horizontal 32 bottom 42, gap 32
// ├── tier badge height 42, padding horizontal 16
// ├── centered tier title 34pt and cashback 17pt, gap 20
// ├── progress bar height 24
// └── cashback / stake-to-unlock rows 17pt, separator, gap 16; step indicators
import SwiftUI

struct MembershipTiersSheet: View {
  let store: MembershipStore
  @Environment(\.colorScheme) private var colorScheme
  @State private var page = 0

  var body: some View {
    VStack(spacing: 0) {
      TabView(selection: $page) {
        ForEach(Array(store.tiers.enumerated()), id: \.element.id) { index, tier in
          VStack(spacing: 32) {
            MembershipBadge(tier: tier, height: 42)
            VStack(spacing: 20) {
              RText(L.t("rnbw_membership.shared.tier_label", ["tierName": tier.name]), .heading34, weight: .heavy, align: .center)
              HStack(spacing: 4) {
                RText("\(tier.cashbackBps / 100)%", .body17, weight: .heavy)
                RText(L.t("rnbw_membership.shared.fee_cashback"), .body17, weight: .semibold, color: RColor.labelTertiary)
              }
            }
            MembershipProgress(tier: tier, index: index, count: store.tiers.count, progress: 0)
            VStack(spacing: 16) {
              membershipRow(L.t("rnbw_membership.shared.fee_cashback"), "\(tier.cashbackBps / 100)%")
              Divider()
              membershipRow(L.t("rnbw_membership.membership_tiers_sheet.stake_to_unlock"), "\(membershipNumber(AmountFormatting.decimalAmount(raw: tier.minStakeAmount, decimals: 18))) RNBW")
            }.padding(.horizontal, 8)
            Spacer(minLength: 0)
          }.padding(.horizontal, 32).padding(.bottom, 42).tag(index)
        }
      }.tabViewStyle(.page(indexDisplayMode: .always))
    }
    .padding(.top, 53).padding(.bottom, 20)
    .background {
      LinearGradient(colors: tierBackground, startPoint: .top, endPoint: .init(x: 0.5, y: 0.31))
        .background(colorScheme == .dark ? Color(hex: 0x191A1C) : .white)
    }
    .presentationDetents([.height(550)])
    .onAppear { page = store.tierIndex }
  }

  private var tierBackground: [Color] {
    let tier = store.tiers[min(page, store.tiers.count - 1)]
    let dark = colorScheme == .dark
    let color: Color
    switch tier.level {
    case "STAKING_TIER_LEVEL_SILVER": color = Color(hex: dark ? 0xCFCFCF : 0xE6E6E6)
    case "STAKING_TIER_LEVEL_GOLD": color = Color(hex: 0xFADB71)
    case "STAKING_TIER_LEVEL_DIAMOND": color = Color(hex: dark ? 0x42D2EB : 0xD1E9F0)
    case "STAKING_TIER_LEVEL_BLACK": return [.clear, .clear]
    default: color = Color(hex: 0x0086FF)
    }
    return [color.opacity(dark ? 0.16 : 0.4), color.opacity(0)]
  }
}

func membershipColors(_ tier: MembershipTier) -> [Color] {
  switch tier.level {
  case "STAKING_TIER_LEVEL_SILVER": return [Color(hex: 0xD6D6D6), Color(hex: 0x828282)]
  case "STAKING_TIER_LEVEL_GOLD": return [Color(hex: 0xFFE380), Color(hex: 0xE3A700)]
  case "STAKING_TIER_LEVEL_DIAMOND": return [Color(hex: 0xD5DCE3), Color(hex: 0x9AA7B0)]
  case "STAKING_TIER_LEVEL_BLACK": return [Color(hex: 0x444444), .black]
  default: return [Color(hex: 0x2B80F4), Color(hex: 0x1661C9)]
  }
}

struct MembershipBadge: View {
  let tier: MembershipTier
  let height: CGFloat
  var body: some View {
    RText(tier.name, height == 36 ? .body17 : .heading22, weight: .heavy, color: .white)
      .overlay {
        LinearGradient(colors: textColors, startPoint: .top, endPoint: .bottom)
          .mask(RText(tier.name, height == 36 ? .body17 : .heading22, weight: .heavy))
      }
      .padding(.horizontal, height == 36 ? 14 : 16)
      .frame(height: height)
      .background {
        Capsule().fill(LinearGradient(colors: membershipColors(tier), startPoint: .top, endPoint: .bottom))
          .overlay {
            if tier.level == "STAKING_TIER_LEVEL_BLACK" {
              Capsule().fill(LinearGradient(colors: [Color(hex: 0xA78BFF), Color(hex: 0x8AD7FF), Color(hex: 0x70D59E), Color(hex: 0xFADA5D), Color(hex: 0xFF9C92), Color(hex: 0xFBAFD0)], startPoint: .leading, endPoint: .trailing))
                .blendMode(.hardLight).opacity(0.5)
            }
          }
      }
      .overlay(Capsule().stroke(LinearGradient(colors: [borderColor.opacity(0.3), borderColor.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
      .shadow(color: glowColor.opacity(0.6), radius: 15)
  }

  private var textColors: [Color] {
    switch tier.level {
    case "STAKING_TIER_LEVEL_SILVER": [Color(hex: 0x111111), Color(hex: 0x585858)]
    case "STAKING_TIER_LEVEL_GOLD": [Color(hex: 0x4F3605), Color(hex: 0x90630E)]
    case "STAKING_TIER_LEVEL_DIAMOND": [Color(hex: 0x314145), Color(hex: 0x1D5D67)]
    default: [.white, .white]
    }
  }

  private var borderColor: Color {
    switch tier.level {
    case "STAKING_TIER_LEVEL_SILVER": Color(hex: 0xEBEBEB)
    case "STAKING_TIER_LEVEL_GOLD": Color(hex: 0xFFF4CC)
    case "STAKING_TIER_LEVEL_DIAMOND": Color(hex: 0xD5DCE3)
    case "STAKING_TIER_LEVEL_BLACK": .clear
    default: Color(hex: 0x69A8FF)
    }
  }

  private var glowColor: Color {
    switch tier.level {
    case "STAKING_TIER_LEVEL_SILVER": Color(hex: 0xB2B2B2)
    case "STAKING_TIER_LEVEL_GOLD": Color(hex: 0xFFDD20)
    case "STAKING_TIER_LEVEL_DIAMOND": Color(hex: 0x42D2EB)
    default: .clear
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
        Capsule().fill(colorScheme == .dark ? Color(hex: 0x242529) : RColor.surfaceSecondary)
        HStack {
          ForEach(0..<max(count, 1), id: \.self) { _ in
            Circle().fill(colorScheme == .dark ? .white.opacity(0.05) : Color(hex: 0xE3E3E3)).frame(width: 4, height: 4)
            if count > 1 { Spacer(minLength: 0) }
          }
        }.padding(.horizontal, 12)
        Capsule().fill(LinearGradient(colors: membershipColors(tier), startPoint: .top, endPoint: .bottom)).frame(width: fill)
        Capsule().fill(.white.opacity(0.55)).frame(width: max(0, fill - 10), height: 5).blur(radius: 2).offset(x: 5, y: -4)
      }
    }.frame(height: 24)
  }
}
