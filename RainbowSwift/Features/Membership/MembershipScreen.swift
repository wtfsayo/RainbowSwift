// Port of src/features/rnbw-membership/screens/rnbw-membership-screen/RnbwMembershipScreen.tsx
// RnbwMembershipScreen.tsx:46-66; RnbwStakingCard.tsx:31-138;
// RnbwStakingEarningsCard.tsx:16-74; MembershipTierCard.tsx:18-69.
// useRnbwStakingBalance.ts:18-20 and useRnbwStakingEarnings.ts:18-20 default missing data to zero.
import SwiftUI

struct MembershipScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = MembershipStore()
  @State private var showTiers = false
  @State private var showUnstake = false
  @State private var showStakingLearn = false
  @State private var showRewardsClaim = false
  @State private var claimBalance = RewardsBalance(claimableRnbw: "0", claimableValueInCurrency: "0", decimals: 18, hasPendingClaim: false)
  @State private var badgeWidth: CGFloat = 0

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        HStack {
          if let account = app.account {
            Button { router.present(.changeWallet) } label: {
              ZStack {
                if let url = account.avatarURL {
                  AccountAvatarImage(url: url) { RColor.surfacePrimary }
                    .clipShape(Circle())
                } else {
                  Circle().fill(account.accentColor)
                  Text(account.emoji.uppercased()).font(.system(size: 20))
                }
              }.frame(width: 36, height: 36).frame(width: 44, height: 44)
            }.buttonStyle(.pressAnimation(scaleTo: 0.86))
          }
          Spacer()
        }.frame(height: 60)
        VStack(spacing: 16) {
          if store.isLoading && store.position == nil {
            ForEach([CGFloat(319), 195, 183], id: \.self) { height in
              BlockSkeleton().frame(height: height)
                .membershipCard(horizontal: 0, vertical: 0)
            }
          } else {
            stakingCard(store.position)
            earningsCard(store.position)
            Button { showTiers = true } label: { tierCard }
              .buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
          if let rewards = store.rewards, rewards.claimableRnbw != "0" {
            claimCard(title: L.t("rnbw_membership.claim_card.rewards"),
                      amount: RewardsBalance(claimableRnbw: rewards.claimableRnbw, claimableValueInCurrency: rewards.claimableValueInCurrency, decimals: rewards.decimals, hasPendingClaim: rewards.hasPendingClaim).tokenAmount,
                      value: rewards.claimableValueInCurrency) { presentRewardsClaim() }
          }
          if let airdrop = store.airdrop, airdrop.available.amountInDecimal != "0" {
            claimCard(title: L.t("rnbw_membership.claim_card.airdrop"),
                      amount: airdropAmount(airdrop.available.amountInDecimal), value: airdrop.available.value) {
              router.present(.rnbwAirdrop)
            }
          }
        }
      }
      .padding(.horizontal, 20).padding(.bottom, 80)
    }
    .background(colorScheme == .dark ? Color(hex: 0x090909) : Color(hex: 0xF5F5F7))
    .accessibilityIdentifier("rnbw-membership-screen")
    .onAppear {
      switch router.membershipDestination {
      case .tiers: showTiers = true
      case .unstake: showUnstake = true
      case .stakingLearn: showStakingLearn = true
      case .rewardsClaim: presentRewardsClaim()
      case nil: break
      }
      router.membershipDestination = nil
    }
    .task(id: app.account?.address) { await refresh() }
    .refreshable { await refresh() }
    .sheet(isPresented: $showTiers) { MembershipTiersSheet(store: store) }
    .sheet(isPresented: $showUnstake) {
      RnbwUnstakeSheet { address in
        for attempt in 0..<5 {
          guard app.account?.address == address else { return }
          await store.load(address: address, currency: NativeCurrency.selected.code.lowercased())
          if store.position?.hasPosition == false { return }
          if attempt < 4 { try? await Task.sleep(for: .seconds(1)) }
        }
      }
    }
    .sheet(isPresented: $showStakingLearn) {
      RnbwStakingLearnScreen()
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
    .sheet(isPresented: $showRewardsClaim, onDismiss: { Task { await refresh() } }) {
      RewardsClaimSheet(balance: claimBalance)
    }
  }

  private func refresh() async {
    if let address = app.account?.address { await store.load(address: address, currency: NativeCurrency.selected.code.lowercased()) }
  }

  private func presentRewardsClaim() {
    if let rewards = store.rewards {
      claimBalance = RewardsBalance(claimableRnbw: rewards.claimableRnbw,
        claimableValueInCurrency: rewards.claimableValueInCurrency, decimals: rewards.decimals,
        hasPendingClaim: rewards.hasPendingClaim)
    } else if let address = app.account?.address,
              let cached = WalletDataCache.load(RewardsBalance.self, name: "rewards", address: address,
                                                currency: NativeCurrency.selected.code, version: 1) {
      claimBalance = cached
    } else {
      claimBalance = RewardsBalance(claimableRnbw: "0", claimableValueInCurrency: "0", decimals: 18, hasPendingClaim: false)
    }
    showRewardsClaim = true
  }

  private func claimCard(title: String, amount: String, value: String, action: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 20) {
      RText(title, .heading22, weight: .heavy)
      HStack(spacing: 10) {
        Image("RnbwCoin").resizable().frame(width: 48, height: 48)
        VStack(alignment: .leading, spacing: 10) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: value) ?? 0), .heading22, weight: .heavy)
          RText("\(amount) RNBW", .body17, weight: .bold, token: .labelTertiary)
        }
        Spacer()
        Button(action: action) {
          let label = L.t("button.claim")
          RText(label, .heading22, weight: .heavy, color: .clear)
            .overlay {
              LinearGradient(colors: RColor.RnbwButton.text, startPoint: .top, endPoint: .bottom)
                .mask(RText(label, .heading22, weight: .heavy))
            }
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE380), Color(hex: 0xE3A700)], startPoint: .top, endPoint: .bottom)))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }.membershipCard(horizontal: 20, vertical: 20)
  }

  private func airdropAmount(_ value: String) -> String {
    guard var amount = Decimal(string: value) else { return value }
    if amount == 0 { return "0" }
    if amount < Decimal(string: "0.01")! { return "<0.01" }
    var truncated = Decimal()
    NSDecimalRound(&truncated, &amount, 1, .down)
    if truncated == 0 { return "<0.01" }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }

  private var availableRnbw: Decimal {
    let wallet = app.userAssets?.first {
      $0.chainId == 8453 && $0.address.lowercased() == "0xa53887f7e7c1bf5010b8627f1c1ba94fe7a5d6e0"
    }?.amount ?? 0
    return wallet + AmountFormatting.decimalAmount(raw: store.rewards?.claimableRnbw ?? "0", decimals: 18)
  }

  private func stakingCard(_ position: MembershipPosition?) -> some View {
    let hasPosition = (Decimal(string: position?.stakedRnbw ?? "0") ?? 0) > 0
    let canStake = availableRnbw >= 1
    return VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.staking_card.stake"), .heading22, weight: .heavy)
      VStack(spacing: 24) {
        VStack(spacing: 20) {
          Image("RnbwCoin").resizable().frame(width: 80, height: 80)
          VStack(spacing: 16) {
            RText(AmountFormatting.nativeDisplay(Decimal(string: position?.stakedValueInCurrency ?? "0") ?? 0), .heading44, weight: .heavy)
            RText("\(stakingAmount(AmountFormatting.decimalAmount(raw: position?.stakedRnbw ?? "0", decimals: position?.decimals ?? 18), decimals: 1)) RNBW", .body17, weight: .bold, token: .labelTertiary)
          }
        }.frame(maxWidth: .infinity)
        VStack(spacing: 12) {
          HStack(spacing: 10) {
            if hasPosition {
              Button {
                guard router.allowsWalletAction(inSheet: router.sheet == .membership, isReadOnly: app.account?.isReadOnly) else { return }
                showUnstake = true
              } label: {
                RText(L.t("rnbw_membership.staking_card.unstake"), .heading22, weight: .heavy, token: .label)
                  .frame(maxWidth: .infinity).frame(height: 44).background(RColor.fill, in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            Button {
              if canStake {
                guard router.allowsWalletAction(inSheet: router.sheet == .membership, isReadOnly: app.account?.isReadOnly) else { return }
                if hasPosition { router.present(.staking) } else { showStakingLearn = true }
              } else {
                let asset = app.userAssets?.first { $0.chainId == 8453 && $0.address.lowercased() == "0xa53887f7e7c1bf5010b8627f1c1ba94fe7a5d6e0" } ?? WalletAsset(token: "0xa53887f7e7c1bf5010b8627f1c1ba94fe7a5d6e0", chainId: 8453, chainName: "Base", symbol: "RNBW", name: "Rainbow", decimals: 18, iconURL: StakingStore.iconURL, primaryColor: "#F2C745")
                router.presentSwap(SwapPrefill(inputAsset: nil, outputAsset: asset))
              }
            } label: {
              let label = L.t(canStake ? (hasPosition ? "button.add" : "rnbw_membership.staking_card.enable_staking") : "rnbw_membership.staking_card.buy")
              RText(label, .heading22, weight: .heavy, color: .clear)
                .overlay {
                  LinearGradient(colors: RColor.RnbwButton.text, startPoint: .top, endPoint: .bottom)
                    .mask(RText(label, .heading22, weight: .heavy))
                }
                .frame(maxWidth: .infinity).frame(height: 44)
                .background {
                  Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE380), Color(hex: 0xE3A700)], startPoint: .top, endPoint: .bottom))
                    .overlay {
                      Capsule().fill(LinearGradient(colors: [.clear, Color(hex: 0xFFE67E).opacity(0.5), .clear], startPoint: UnitPoint(x: 0.25, y: 0.5), endPoint: UnitPoint(x: 0.75, y: 0.5)))
                    }
                }
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [Color(hex: 0xB5910D).opacity(0.1125), Color(hex: 0xB5910D).opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: colorScheme == .dark ? Color(hex: 0xFFDD20).opacity(0.3) : .clear, radius: 15)
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
          HStack(spacing: 4) {
            if !canStake {
              RText(L.t("rnbw_membership.staking_card.buy_more"), .sub15, weight: .semibold, token: .labelQuaternary)
            }
            Image("RnbwCoin").resizable().frame(width: 18, height: 18)
            RText(canStake ? stakingAmount(availableRnbw, decimals: 2) : "RNBW", .sub15, weight: .bold, token: .labelSecondary)
            RText(L.t(canStake ? (hasPosition ? "rnbw_membership.staking_card.available_to_add" : "rnbw_membership.staking_card.available_to_stake") : (hasPosition ? "rnbw_membership.staking_card.to_add_to_stake" : "rnbw_membership.staking_card.to_stake")), .sub15, weight: .semibold, token: .labelQuaternary)
          }
        }
      }
    }
    .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      MembershipNotchedCard(notchWidth: badgeWidth + 24)
        .fill(colorScheme == .dark ? Color(hex: 0x121416) : .white, style: FillStyle(eoFill: true))
        .clipped()
    }
    .overlay {
      MembershipNotchedCard(notchWidth: badgeWidth + 24)
        .stroke(.white.opacity(colorScheme == .dark ? 0.03 : 0), lineWidth: 1)
        .clipped()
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
  }

  private func stakingAmount(_ value: Decimal, decimals: Int) -> String {
    guard value != 0 else { return "0" }
    var amount = value
    var truncated = Decimal()
    NSDecimalRound(&truncated, &amount, decimals, .down)
    guard truncated >= Decimal(string: "0.01")! else { return "< 0.01" }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }

  private func earningsCard(_ position: MembershipPosition?) -> some View {
    let cashback = AmountFormatting.decimalAmount(raw: position?.pnl.totalCashbackReceived ?? "0", decimals: position?.decimals ?? 18)
    let exit = AmountFormatting.decimalAmount(raw: position?.pnl.exchangeRateGain ?? "0", decimals: position?.decimals ?? 18)
    let total = cashback + exit
    let formatted = total == 0 ? "0" : AmountFormatting.grouped(total, fractionDigits: 5)
    let decimalIndex = formatted.lastIndex(of: ".") ?? formatted.endIndex
    let whole = String(formatted[..<decimalIndex])
    let suffix = String(formatted[decimalIndex...])
    return VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.staking_earnings_card.lifetime_earnings"), .body17, weight: .bold, token: .labelTertiary)
      HStack(spacing: 8) {
        Image("RnbwCoin").resizable().frame(width: 40, height: 40)
        (Text(whole).font(RainbowType.heading34.font).foregroundColor(total == 0 ? RColor.labelQuaternary : RColor.label)
         + Text(suffix).font(RainbowType.heading26.font).foregroundColor(RColor.labelQuaternary))
      }
      Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
      VStack(spacing: 14) {
        earningsRow(L.t("rnbw_membership.shared.fee_cashback"), cashback)
        Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
        earningsRow(L.t("rnbw_membership.staking_earnings_card.exit_fee_rewards"), exit)
      }
    }.membershipCard(horizontal: 24, vertical: 24)
  }

  private func earningsRow(_ label: String, _ value: Decimal) -> some View {
    HStack {
      RText(label, .body17, weight: .bold)
      Spacer(minLength: 8)
      RText("\(earningsAmount(value)) RNBW", .body17, weight: .bold, resolvedColor: { [self] mode, contextAccent in value == 0 ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RColor.positive })
    }
  }

  private func earningsAmount(_ value: Decimal) -> String {
    guard value != 0 else { return "0" }
    var amount = value
    var truncated = Decimal()
    NSDecimalRound(&truncated, &amount, 2, .down)
    guard truncated >= Decimal(string: "0.01")! else { return "< 0.01" }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }

  private var tierCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.shared.tier_label", ["tierName": store.tier.name]), .heading22, weight: .heavy)
      MembershipProgress(tier: store.tier, index: store.tierIndex, count: store.tiers.count, progress: store.progress)
      VStack(spacing: 16) {
        membershipRow(L.t("rnbw_membership.shared.fee_cashback"), "\(AmountFormatting.plainString(Decimal(store.tier.cashbackBps) / 100))%")
        Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
        membershipRow(L.t("rnbw_membership.membership_tier_card.stake_to_next_tier"), "\(membershipNumber(store.nextStake)) RNBW")
      }.padding(.horizontal, 4)
    }.membershipCard(horizontal: 20, vertical: 24)
      .overlay(alignment: .topTrailing) {
        RText("\u{100174}", .body17, weight: .bold, token: .labelQuaternary)
          .padding(.top, 24).padding(.trailing, 20)
      }
  }
}

func membershipNumber(_ value: Decimal) -> String {
  AmountFormatting.grouped(value, fractionDigits: min(5, AmountFormatting.decimalPlaces(value)))
}

func membershipRow(_ label: String, _ value: String) -> some View {
  HStack {
    RText(label, .body17, weight: .semibold, token: .labelTertiary)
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
    var path = Path(roundedRect: rect, cornerRadius: 32)
    let width = min(rect.width, max(56, notchWidth))
    let lowerRadius: CGFloat = 28
    let depth: CGFloat = 18
    let shoulderRadius = 12 * (2 * sqrt(56 * depth - depth * depth) + 12) / (2 * depth)
    let lowerY = rect.minY + depth - lowerRadius
    let halfSpan = width / 2 - lowerRadius
    let shoulderOffset = sqrt(pow(lowerRadius + shoulderRadius, 2) - pow(depth - lowerRadius - shoulderRadius, 2))
    let leftLower = CGPoint(x: rect.midX - halfSpan, y: lowerY)
    let rightLower = CGPoint(x: rect.midX + halfSpan, y: lowerY)
    let leftShoulder = CGPoint(x: leftLower.x - shoulderOffset, y: rect.minY + shoulderRadius)
    let rightShoulder = CGPoint(x: rightLower.x + shoulderOffset, y: rect.minY + shoulderRadius)
    let shoulderAngle = atan2(leftLower.y - leftShoulder.y, leftLower.x - leftShoulder.x)
    let lowerAngle = shoulderAngle + .pi
    path.move(to: CGPoint(x: leftShoulder.x, y: rect.minY - 56))
    path.addLine(to: CGPoint(x: leftShoulder.x, y: rect.minY))
    addArc(to: &path, center: leftShoulder, radius: shoulderRadius, from: -.pi / 2, to: shoulderAngle)
    addArc(to: &path, center: leftLower, radius: lowerRadius, from: lowerAngle, to: .pi / 2)
    path.addLine(to: CGPoint(x: rightLower.x, y: rect.minY + depth))
    addArc(to: &path, center: rightLower, radius: lowerRadius, from: .pi / 2, to: .pi - lowerAngle)
    addArc(to: &path, center: rightShoulder, radius: shoulderRadius, from: -.pi - shoulderAngle, to: -.pi / 2)
    path.addLine(to: CGPoint(x: rightShoulder.x, y: rect.minY - 56))
    path.closeSubpath()
    return path
  }

  private func addArc(to path: inout Path, center: CGPoint, radius: CGFloat, from start: CGFloat, to end: CGFloat) {
    let delta = end - start
    let factor = 4 / 3 * tan(delta / 4)
    let startPoint = CGPoint(x: center.x + radius * cos(start), y: center.y + radius * sin(start))
    let endPoint = CGPoint(x: center.x + radius * cos(end), y: center.y + radius * sin(end))
    path.addCurve(to: endPoint,
                  control1: CGPoint(x: startPoint.x - radius * sin(start) * factor, y: startPoint.y + radius * cos(start) * factor),
                  control2: CGPoint(x: endPoint.x + radius * sin(end) * factor, y: endPoint.y - radius * cos(end) * factor))
  }
}

private struct MembershipCardModifier: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let horizontal: CGFloat
  let vertical: CGFloat
  func body(content: Content) -> some View {
    content.padding(.horizontal, horizontal).padding(.vertical, vertical)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(colorScheme == .dark ? Color(hex: 0x121416) : .white, in: RoundedRectangle(cornerRadius: 32))
      .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(.white.opacity(colorScheme == .dark ? 0.03 : 0), lineWidth: 1))
  }
}

extension View {
  fileprivate func membershipCard(horizontal: CGFloat, vertical: CGFloat) -> some View {
    modifier(MembershipCardModifier(horizontal: horizontal, vertical: vertical))
  }
}
