// Port of src/features/rnbw-membership/screens/rnbw-membership-screen/RnbwMembershipScreen.tsx
// ScrollView: safe top, navbar, horizontal padding 20, gap 16, bottom tab inset + 16
// ├── staking card: padding 24/24/16, badge 36, coin 80, amount 44pt
// ├── earnings: padding 24, gap 16, coin 40, rows 17pt
// └── tier card: padding horizontal 20 vertical 24, gap 16, progress 24
import SwiftUI

struct MembershipScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = MembershipStore()
  @State private var showTiers = false
  @State private var badgeWidth: CGFloat = 0

  var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        HStack {
          if let account = app.account {
            Button { router.present(.changeWallet) } label: {
              Text(account.emoji).font(.system(size: 24)).frame(width: 44, height: 44)
                .background(account.accentColor, in: Circle())
            }.buttonStyle(.pressAnimation(scaleTo: 0.86))
          }
          Spacer()
        }.padding(.bottom, 4)
        if store.isLoading && store.position == nil {
          ProgressView().frame(maxWidth: .infinity, minHeight: 319)
        } else if let position = store.position {
          stakingCard(position)
          earningsCard(position)
          Button { showTiers = true } label: { tierCard }
            .buttonStyle(.pressAnimation(scaleTo: 0.96))
        } else if store.error != nil {
          RText("Unable to load membership", .body17, color: RColor.labelSecondary)
        }
      }
      .padding(.horizontal, 20).padding(.bottom, 80)
    }
    .background(colorScheme == .dark ? Color(hex: 0x090909) : Color(hex: 0xF5F5F7))
    .task(id: app.account?.address) { await refresh() }
    .refreshable { await refresh() }
    .sheet(isPresented: $showTiers) { MembershipTiersSheet(store: store) }
  }

  private func refresh() async {
    if let address = app.account?.address { await store.load(address: address, currency: NativeCurrency.selected.code.lowercased()) }
  }

  private func stakingCard(_ position: MembershipPosition) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.staking_card.stake"), .heading22, weight: .heavy)
      VStack(spacing: 20) {
        Image("RnbwCoin").resizable().frame(width: 80, height: 80)
        VStack(spacing: 16) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: position.stakedValueInCurrency) ?? 0), .heading44, weight: .heavy)
          RText("\(membershipNumber(AmountFormatting.decimalAmount(raw: position.stakedRnbw, decimals: position.decimals))) RNBW", .body17, weight: .bold, color: RColor.labelTertiary)
        }
      }.frame(maxWidth: .infinity).padding(.vertical, 8)
    }
    .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      MembershipNotchedCard(notchWidth: badgeWidth + 24)
        .fill(colorScheme == .dark ? Color(hex: 0x121416) : .white, style: FillStyle(eoFill: true))
    }
    .overlay(alignment: .top) {
      Button { showTiers = true } label: {
        MembershipBadge(tier: store.tier, height: 36)
          .background(GeometryReader { geometry in
            Color.clear.preference(key: MembershipBadgeWidthKey.self, value: geometry.size.width)
          })
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.86))
      .offset(y: -28)
    }
    .onPreferenceChange(MembershipBadgeWidthKey.self) { badgeWidth = $0 }
    .padding(.top, 28)
  }

  private func earningsCard(_ position: MembershipPosition) -> some View {
    let cashback = AmountFormatting.decimalAmount(raw: position.pnl.totalCashbackReceived, decimals: position.decimals)
    let exit = AmountFormatting.decimalAmount(raw: position.pnl.exchangeRateGain, decimals: position.decimals)
    return VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.staking_earnings_card.lifetime_earnings"), .body17, weight: .bold, color: RColor.labelTertiary)
      HStack(spacing: 8) {
        Image("RnbwCoin").resizable().frame(width: 40, height: 40)
        RText(membershipNumber(cashback + exit), .heading34, weight: .bold)
      }
      Divider()
      membershipRow(L.t("rnbw_membership.shared.fee_cashback"), "\(membershipNumber(cashback)) RNBW")
      Divider()
      membershipRow(L.t("rnbw_membership.staking_earnings_card.exit_fee_rewards"), "\(membershipNumber(exit)) RNBW")
    }.membershipCard(horizontal: 24, vertical: 24)
  }

  private var tierCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack { RText(L.t("rnbw_membership.shared.tier_label", ["tierName": store.tier.name]), .heading22, weight: .heavy); Spacer(); Image(systemName: "chevron.right").foregroundStyle(RColor.labelTertiary) }
      MembershipProgress(tier: store.tier, index: store.tierIndex, count: store.tiers.count, progress: store.progress)
      membershipRow(L.t("rnbw_membership.shared.fee_cashback"), "\(store.tier.cashbackBps / 100)%")
      Divider()
      membershipRow(L.t("rnbw_membership.membership_tier_card.stake_to_next_tier"), "\(membershipNumber(store.nextStake)) RNBW")
    }.membershipCard(horizontal: 20, vertical: 24)
  }
}

func membershipNumber(_ value: Decimal) -> String {
  AmountFormatting.grouped(value, fractionDigits: min(5, AmountFormatting.decimalPlaces(value)))
}

func membershipRow(_ label: String, _ value: String) -> some View {
  HStack {
    RText(label, .body17, weight: .semibold, color: RColor.labelTertiary)
    Spacer(minLength: 8)
    RText(value, .body17, weight: .bold)
  }
}

private struct MembershipBadgeWidthKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct MembershipNotchedCard: Shape {
  let notchWidth: CGFloat
  func path(in rect: CGRect) -> Path {
    var path = Path(roundedRect: rect, cornerRadius: 24)
    let width = min(rect.width, max(56, notchWidth))
    path.addRoundedRect(in: CGRect(x: rect.midX - width / 2, y: -38, width: width, height: 56),
                        cornerSize: CGSize(width: 28, height: 28))
    return path
  }
}

private struct MembershipCardModifier: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let horizontal: CGFloat
  let vertical: CGFloat
  func body(content: Content) -> some View {
    content.padding(.horizontal, horizontal).padding(.vertical, vertical)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(colorScheme == .dark ? Color(hex: 0x121416) : .white, in: RoundedRectangle(cornerRadius: 24))
  }
}

extension View {
  fileprivate func membershipCard(horizontal: CGFloat, vertical: CGFloat) -> some View {
    modifier(MembershipCardModifier(horizontal: horizontal, vertical: vertical))
  }
}
