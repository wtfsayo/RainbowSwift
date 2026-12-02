// Port of src/features/rnbw-membership/screens/rnbw-membership-screen/RnbwMembershipScreen.tsx
// RnbwMembershipScreen.tsx:46-66; RnbwStakingCard.tsx:31-138;
// RnbwStakingEarningsCard.tsx:16-74; MembershipTierCard.tsx:18-69.
// useRnbwStakingBalance.ts:18-20 and useRnbwStakingEarnings.ts:18-20 default missing data to zero.
import SwiftUI

struct MembershipScreen: View {
  let destination: AppRouter.MembershipDestination?

  init(destination: AppRouter.MembershipDestination? = nil) {
    self.destination = destination
  }

  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.displayScale) private var displayScale
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var store = MembershipStore()
  @State private var showTiers = false
  @State private var showUnstake = false
  @State private var showStakingLearn = false
  @State private var showRewardsClaim = false
  @State private var pendingRewardsClaim = false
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
                      amount: rewards.tokenAmount,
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
    .background(colorScheme == .dark ? RColor.Rnbw.darkBackground : RColor.Polymarket.fundingBackgroundLight)
    .accessibilityIdentifier("rnbw-membership-screen")
    .onAppear {
      switch destination {
      case .tiers: showTiers = true
      case .unstake: showUnstake = true
      case .stakingLearn: showStakingLearn = true
      case .rewardsClaim:
        if store.rewards == nil { pendingRewardsClaim = true } else { presentRewardsClaim() }
      case nil: break
      }
    }
    .task(id: app.account?.address) { await refresh() }
    .refreshable { await refresh() }
    .panModalSheet(isPresented: $showTiers, longFormHeight: .full, topOffset: 0,
                   cornerRadius: 0, backdropOpacity: 0.8, background: .clear, showsHandle: false,
                   transitionDuration: 0.3, springDamping: 1) {
      MembershipTiersSheet(store: store)
    }
    .panModalSheet(isPresented: $showUnstake, longFormHeight: .full, topOffset: 0,
                   cornerRadius: 0, backdropOpacity: 0.7, background: .clear, showsHandle: false,
                   transitionDuration: 0.3, springDamping: 1) {
      MembershipBottomPanel {
        RnbwUnstakeSheet { address in
          guard app.account?.address == address else { return }
          await store.load(address: address, currency: NativeCurrency.selected.code.lowercased())
        }
      }
    }
    .panModalSheet(isPresented: $showStakingLearn, longFormHeight: .full, topOffset: 0,
                   cornerRadius: screenCornerRadius, backdropOpacity: 1, background: .clear, showsHandle: false,
                   transitionDuration: 0.3, springDamping: 1) {
      RnbwStakingLearnScreen()
    }
    .panModalSheet(isPresented: $showRewardsClaim, onDismiss: { Task { await refresh() } },
                   longFormHeight: .full, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.7,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      MembershipBottomPanel {
        RewardsClaimSheet(balance: claimBalance)
      }
    }
  }

  private func refresh() async {
    if let address = app.account?.address {
      await store.load(address: address, currency: NativeCurrency.selected.code.lowercased())
      if pendingRewardsClaim, store.rewards != nil {
        pendingRewardsClaim = false
        presentRewardsClaim()
      }
    }
  }

  private func presentRewardsClaim() {
    guard let balance = store.rewards else { return }
    claimBalance = balance
    showRewardsClaim = true
  }

  private func claimCard(title: String, amount: String, value: String, action: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 20) {
      RText(title, .heading22, weight: .heavy)
      HStack(spacing: 10) {
        Image("RnbwCoin").resizable().frame(width: 48, height: 48)
        VStack(alignment: .leading, spacing: 10) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: value) ?? 0, currency: currency), .heading22, weight: .heavy)
          RText("\(amount) RNBW", .body17, weight: .bold, token: .labelTertiary)
        }
        Spacer()
        Button(action: action) {
          let label = L.t("button.claim")
          RText(label, .heading22, weight: .heavy, color: .clear)
            .overlay {
              // The mask is bounded by the gradient's frame; extend it so descenders ("y") are not cut off.
              LinearGradient(colors: RColor.RnbwButton.text, startPoint: .top, endPoint: .bottom)
                .mask(RText(label, .heading22, weight: .heavy))
                .padding(.vertical, -8)
            }
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(LinearGradient(colors: RColor.RnbwButton.fill, startPoint: .top, endPoint: .bottom)))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }.membershipCard(horizontal: 20, vertical: 20)
  }

  private func airdropAmount(_ value: String) -> String {
    guard let amount = Decimal(string: value) else { return value }
    return RnbwFormatting.amount(amount, small: "<0.01")
  }

  private var availableRnbw: Decimal {
    let wallet = app.assetStore.userAssets?.first {
      $0.chainId == StakingStore.chainID && $0.address.lowercased() == StakingStore.token
    }?.amount ?? 0
    return wallet + (AmountFormatting.decimalAmount(raw: store.rewards?.claimableRnbw ?? "0", decimals: 18) ?? 0)
  }

  private func stakingCard(_ position: StakingPosition?) -> some View {
    let hasPosition = (Decimal(string: position?.stakedRnbw ?? "0") ?? 0) > 0
    let canStake = availableRnbw >= 1
    return VStack(alignment: .leading, spacing: 16) {
      RText(L.t("rnbw_membership.staking_card.stake"), .heading22, weight: .heavy)
      VStack(spacing: 24) {
        VStack(spacing: 20) {
          Image("RnbwCoin").resizable().frame(width: 80, height: 80)
          VStack(spacing: 16) {
            RText(AmountFormatting.nativeDisplay(Decimal(string: position?.stakedValueInCurrency ?? "0") ?? 0, currency: currency), .heading44, weight: .heavy)
            RText("\(stakingAmount(AmountFormatting.decimalAmount(raw: position?.stakedRnbw ?? "0", decimals: position?.decimals ?? 18) ?? 0, decimals: 1)) RNBW", .body17, weight: .bold, token: .labelTertiary)
          }
        }.frame(maxWidth: .infinity)
        VStack(spacing: 12) {
          HStack(spacing: 10) {
            if hasPosition {
              Button {
                guard router.allowsWalletAction(inSheet: router.sheet == .membership(nil), isReadOnly: app.account?.isReadOnly) else { return }
                showUnstake = true
              } label: {
                RText(L.t("rnbw_membership.staking_card.unstake"), .heading22, weight: .heavy, token: .label)
                  .frame(maxWidth: .infinity).frame(height: 44).background(RColor.fill, in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            Button {
              if canStake {
                guard router.allowsWalletAction(inSheet: router.sheet == .membership(nil), isReadOnly: app.account?.isReadOnly) else { return }
                if hasPosition { router.present(.staking) } else { showStakingLearn = true }
              } else {
                let asset = app.assetStore.userAssets?.first { $0.chainId == StakingStore.chainID && $0.address.lowercased() == StakingStore.token } ?? WalletAsset(token: StakingStore.token, chainId: StakingStore.chainID, chainName: "Base", symbol: "RNBW", name: "Rainbow", decimals: 18, iconURL: StakingStore.iconURL, primaryColor: RColor.Rnbw.assetPrimaryColor)
                router.presentSwap(SwapPrefill(inputAsset: nil, outputAsset: asset))
              }
            } label: {
              let label = L.t(canStake ? (hasPosition ? "button.add" : "rnbw_membership.staking_card.enable_staking") : "rnbw_membership.staking_card.buy")
              RText(label, .heading22, weight: .heavy, color: .clear)
                .overlay {
                  LinearGradient(colors: RColor.RnbwButton.text, startPoint: .top, endPoint: .bottom)
                    .mask(RText(label, .heading22, weight: .heavy))
                    .padding(.vertical, -8)
                }
                .frame(maxWidth: .infinity).frame(height: 44)
                .background {
                  Capsule().fill(LinearGradient(colors: RColor.RnbwButton.fill, startPoint: .top, endPoint: .bottom))
                    .overlay {
                      Capsule().fill(LinearGradient(colors: [.clear, RColor.RnbwButton.highlight[1], .clear], startPoint: UnitPoint(x: 0.25, y: 0.5), endPoint: UnitPoint(x: 0.75, y: 0.5)))
                    }
                }
                .overlay(Capsule().strokeBorder(LinearGradient(colors: RColor.RnbwButton.border, startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: colorScheme == .dark ? RColor.RnbwButton.glowDark : .clear, radius: 15)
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
    // NotchedMembershipCard.tsx:90-102,128-160; membershipCardVisuals.ts:3-22.
    .background {
      if badgeWidth > 0 {
        let shape = MembershipNotchedCard(notchWidth: badgeWidth + 24)
        if colorScheme == .dark {
          shape.fill(RColor.Rnbw.membershipCardDark.shadow(.inner(color: RColor.Rnbw.membershipCardInnerShadow, radius: 2.5, x: 0, y: 1)))
            .overlay(shape.stroke(RColor.Rnbw.membershipCardCutoutDark, lineWidth: 4 / 3))
        } else {
          shape.fill(Color.white)
            .shadow(color: RColor.Rnbw.black05, radius: 9, x: 0, y: 6)
            .overlay(shape.stroke(RColor.Rnbw.membershipCardCutoutLight, lineWidth: 4 / 3))
        }
      }
    }
    .overlay(alignment: .top) {
      Button { showTiers = true } label: {
        // The badge sits in an overlay behind a ButtonStyle, where a PreferenceKey never reached the card
        // (badgeWidth stayed 0); measure it directly. RnbwStakingCard.tsx:28-54 measures the badge with onLayout.
        MembershipBadge(tier: store.tier, height: 36, borderWidth: 4 / 3)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            badgeWidth = (width * displayScale).rounded() / displayScale
          }
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.86))
      // NotchedMembershipCard.tsx:179-188,374-380: centered in a 56pt slot at y = 18 - 56.
      .offset(y: -28)
    }
  }

  private func stakingAmount(_ value: Decimal, decimals: Int) -> String {
    RnbwFormatting.amount(value, decimals: decimals)
  }

  private func earningsCard(_ position: StakingPosition?) -> some View {
    let cashback = AmountFormatting.decimalAmount(raw: position?.pnl?.totalCashbackReceived ?? "0", decimals: position?.decimals ?? 18) ?? 0
    let exit = AmountFormatting.decimalAmount(raw: position?.pnl?.exchangeRateGain ?? "0", decimals: position?.decimals ?? 18) ?? 0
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

// NotchedMembershipCard.tsx:197-337: rounded card minus the tangent-arc notch.
private struct MembershipNotchedCard: Shape {
  let notchWidth: CGFloat

  func path(in rect: CGRect) -> Path {
    let cardRadius: CGFloat = 32
    let notchHeight: CGFloat = 56
    let depth: CGFloat = 18
    let designRadius: CGFloat = 12
    let lowerRadius = notchHeight / 2
    let intersection = sqrt(notchHeight * depth - depth * depth)
    let shoulderRadius = designRadius * (2 * intersection + designRadius) / (2 * depth)
    let lowerY = rect.minY + depth - lowerRadius
    let halfSpan = notchWidth / 2 - lowerRadius
    let shoulderOffset = sqrt(pow(lowerRadius + shoulderRadius, 2) - pow(depth - lowerRadius - shoulderRadius, 2))
    let leftLower = CGPoint(x: rect.midX - halfSpan, y: lowerY)
    let rightLower = CGPoint(x: rect.midX + halfSpan, y: lowerY)
    let leftShoulder = CGPoint(x: leftLower.x - shoulderOffset, y: rect.minY + shoulderRadius)
    let rightShoulder = CGPoint(x: rightLower.x + shoulderOffset, y: rect.minY + shoulderRadius)
    let leftShoulderAngle = atan2(leftLower.y - leftShoulder.y, leftLower.x - leftShoulder.x)
    let rightShoulderAngle = atan2(rightLower.y - rightShoulder.y, rightLower.x - rightShoulder.x)
    let leftLowerAngle = atan2(leftShoulder.y - leftLower.y, leftShoulder.x - leftLower.x)
    let rightLowerAngle = atan2(rightShoulder.y - rightLower.y, rightShoulder.x - rightLower.x)

    var path = Path()
    path.move(to: CGPoint(x: rect.minX + cardRadius, y: rect.minY))
    path.addLine(to: CGPoint(x: leftShoulder.x, y: rect.minY))
    addArc(to: &path, center: leftShoulder, radius: shoulderRadius, from: -.pi / 2, to: leftShoulderAngle)
    addArc(to: &path, center: leftLower, radius: lowerRadius, from: leftLowerAngle, to: .pi / 2)
    path.addLine(to: CGPoint(x: rightLower.x, y: rect.minY + depth))
    addArc(to: &path, center: rightLower, radius: lowerRadius, from: .pi / 2, to: rightLowerAngle)
    addArc(to: &path, center: rightShoulder, radius: shoulderRadius, from: rightShoulderAngle, to: -.pi / 2)
    path.addLine(to: CGPoint(x: rect.maxX - cardRadius, y: rect.minY))
    addArc(to: &path, center: CGPoint(x: rect.maxX - cardRadius, y: rect.minY + cardRadius), radius: cardRadius, from: -.pi / 2, to: 0)
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cardRadius))
    addArc(to: &path, center: CGPoint(x: rect.maxX - cardRadius, y: rect.maxY - cardRadius), radius: cardRadius, from: 0, to: .pi / 2)
    path.addLine(to: CGPoint(x: rect.minX + cardRadius, y: rect.maxY))
    addArc(to: &path, center: CGPoint(x: rect.minX + cardRadius, y: rect.maxY - cardRadius), radius: cardRadius, from: .pi / 2, to: .pi)
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cardRadius))
    addArc(to: &path, center: CGPoint(x: rect.minX + cardRadius, y: rect.minY + cardRadius), radius: cardRadius, from: .pi, to: 3 * .pi / 2)
    path.closeSubpath()
    return path
  }

  private func addArc(to path: inout Path, center: CGPoint, radius: CGFloat, from start: CGFloat, to end: CGFloat) {
    let factor = 4 / 3 * tan((end - start) / 4)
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
      .background(colorScheme == .dark ? RColor.Rnbw.membershipCardDark : .white, in: RoundedRectangle(cornerRadius: 32))
      .overlay(RoundedRectangle(cornerRadius: 32).strokeBorder(colorScheme == .dark ? RColor.Rnbw.membershipCardBorder : RColor.Rnbw.white00, lineWidth: 1))
  }
}

extension View {
  fileprivate func membershipCard(horizontal: CGFloat, vertical: CGFloat) -> some View {
    modifier(MembershipCardModifier(horizontal: horizontal, vertical: vertical))
  }
}

private struct MembershipBottomPanel<Content: View>: View {
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.panModalDismiss) private var close
  @ViewBuilder var content: () -> Content

  var body: some View {
    ZStack(alignment: .bottom) {
      Color.clear.contentShape(Rectangle()).onTapGesture { close() }
      content()
        .overlay(alignment: .top) {
          Capsule().fill(RColor.labelTertiary).frame(width: 36, height: 5).padding(.top, 14)
            .frame(maxWidth: .infinity).contentShape(Rectangle()).panModalDragRegion()
        }
        .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        .padding(.horizontal, 8).padding(.bottom, max(bottomInset, 8))
    }
  }
}
