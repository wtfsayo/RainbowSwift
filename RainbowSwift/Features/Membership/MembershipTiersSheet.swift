// Port of src/features/rnbw-membership/screens/rnbw-membership-tiers-sheet/RnbwMembershipTiersSheet.tsx
// Panel: top 53 bottom 20; pager page horizontal 32 bottom 42, gap 32
// ├── tier badge height 42, padding horizontal 16
// ├── centered tier title 34pt and cashback 17pt, gap 20
// ├── progress bar height 24
// └── cashback / stake-to-unlock rows 17pt, separator, gap 16; step indicators
import SwiftUI

struct MembershipTiersSheet: View {
  let store: MembershipStore
  @State private var page = 0

  var body: some View {
    VStack(spacing: 0) {
      TabView(selection: $page) {
        ForEach(Array(store.tiers.enumerated()), id: \.element.id) { index, tier in
          VStack(spacing: 32) {
            MembershipBadge(tier: tier, height: 42)
            VStack(spacing: 20) {
              RText("\(tier.name) Tier", .heading34, weight: .heavy, align: .center)
              HStack(spacing: 4) {
                RText("\(tier.cashbackBps / 100)%", .body17, weight: .heavy)
                RText("Fee Cashback", .body17, weight: .semibold, color: RColor.labelTertiary)
              }
            }
            MembershipProgress(tier: tier, index: index, count: store.tiers.count, progress: 0)
            VStack(spacing: 16) {
              membershipRow("Fee Cashback", "\(tier.cashbackBps / 100)%")
              Divider()
              membershipRow("Stake to unlock", "\(membershipNumber(AmountFormatting.decimalAmount(raw: tier.minStakeAmount, decimals: 18))) RNBW")
            }.padding(.horizontal, 8)
            Spacer(minLength: 0)
          }.padding(.horizontal, 32).padding(.bottom, 42).tag(index)
        }
      }.tabViewStyle(.page(indexDisplayMode: .always))
    }
    .padding(.top, 53).padding(.bottom, 20)
    .background {
      LinearGradient(colors: [membershipColors(store.tiers[min(page, store.tiers.count - 1)]).first!.opacity(0.16), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.31))
        .background(Color(hex: 0x090909))
    }
    .presentationDetents([.height(550)])
    .onAppear { page = store.tierIndex }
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
    RText(tier.name, height == 36 ? .body17 : .heading22, weight: .heavy,
          color: tier.name == "Basic" || tier.name == "Black" ? .white : Color(hex: 0x313131))
      .padding(.horizontal, height == 36 ? 14 : 16)
      .frame(height: height)
      .background(LinearGradient(colors: membershipColors(tier), startPoint: .top, endPoint: .bottom), in: Capsule())
      .overlay(Capsule().stroke(.white.opacity(0.3), lineWidth: 2))
  }
}

struct MembershipProgress: View {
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
        Capsule().fill(Color(hex: 0x242529))
        HStack {
          ForEach(0..<max(count, 1), id: \.self) { _ in
            Circle().fill(.white.opacity(0.14)).frame(width: 4, height: 4)
            if count > 1 { Spacer(minLength: 0) }
          }
        }.padding(.horizontal, 12)
        Capsule().fill(LinearGradient(colors: membershipColors(tier), startPoint: .top, endPoint: .bottom)).frame(width: fill)
        Capsule().fill(.white.opacity(0.55)).frame(width: max(0, fill - 10), height: 5).blur(radius: 2).offset(x: 5, y: -4)
      }
    }.frame(height: 24)
  }
}
