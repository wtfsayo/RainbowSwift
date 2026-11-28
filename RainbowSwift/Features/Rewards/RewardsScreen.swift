// Port of src/features/rnbw-rewards/screens/rnbw-rewards-screen/RnbwRewardsScreen.tsx
// Rewards screen: dark #0D0D0D → navbar “Rewards” → overview
//   overview: coin 108 at top 24 → balance gap 16 → claim gap 24
//   → earn card height 188, radius 32, horizontal inset 20, bottom 32.
// Claim panel: top 36, horizontal 24, bottom 20; title 20 → gap 36
//   → coin 80 → gap 16 → balance 44 / token 17 gap 12 → hold button.
import SwiftUI

struct RewardsScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @State private var scene: Scene = .loading
  @State private var airdrop: RnbwAirdropResponse.Result?
  @State private var preparing = false
  @State private var showError = false
  @State private var claimedAmount = ""
  private enum Scene { case loading, intro, eligibility, unavailable, airdropPrompt, airdropClaiming, airdropClaimed, overview, rewardsClaiming, rewardsClaimed }
  @State private var store = RewardsStore()
  @State private var floating = false
  @State private var statusIndex = 0
  @State private var scrollOffset: CGFloat = 0
  @State private var statusLongWait = false
  @State private var coinRotation = 0.0
  private var isStatusScene: Bool { scene == .eligibility || scene == .airdropClaiming || scene == .rewardsClaiming }
  private var statusLabels: [String] {
    switch scene {
    case .eligibility:
      return ["checking_historical_activity", "counting_your_points", "oh_i_see"]
    case .airdropClaiming:
      return ["claiming_airdrop", "submitting_transaction"]
    default:
      return ["claiming_rewards", "submitting_transaction"]
    }
  }
  private var hasClaimableAirdrop: Bool { airdrop.map { $0.available.amountInDecimal != "0" } ?? false }

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        if scene == .overview { RText("Rewards", .body17, weight: .bold) }
        HStack {
          Button { router.present(.changeWallet) } label: {
            ZStack {
              if let url = app.account?.avatarURL {
                AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
              } else {
                Circle().fill(app.account?.accentColor ?? RColor.label)
                Text((app.account?.emoji ?? "").uppercased()).font(.system(size: 20))
              }
            }.frame(width: 36, height: 36)
          }
          Spacer()
        }.padding(.horizontal, 20)
      }.frame(height: 44)
      if scene == .overview, let balance = store.balance {
        ScrollView {
          VStack(spacing: 0) {
            Color.clear.frame(width: 108, height: 108)
              .padding(.top, 24).padding(.bottom, 20)
            VStack(spacing: 24) {
              VStack(spacing: 16) {
                RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading54,
                      token: balance.hasClaimableRewards ? .label : .labelSecondary, align: .center)
                RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold,
                      token: balance.hasClaimableRewards ? .label : .labelSecondary, align: .center)
              }
              if balance.hasClaimableRewards {
                DelegationHoldToActivateButton(backgroundColor: .white, disabledBackgroundColor: .white,
                  disabled: false, isProcessing: preparing,
                  label: L.t("button.hold_to_authorize.hold_to_claim"),
                  processingLabel: L.t("button.hold_to_authorize.claiming"), showBiometryIcon: true,
                  isHardwareWallet: app.account?.ledgerDeviceID != nil, height: 56,
                  textColor: .black, progressColor: .black) {
                    guard router.allowsWalletAction(inSheet: router.sheet == .rewards, isReadOnly: app.account?.isReadOnly) else { return }
                    Task { await claimRewards() }
                  }
              }
              if hasClaimableAirdrop {
                VStack(spacing: 20) {
                  Color.white.opacity(0.0625).frame(height: 1)
                  RText(L.t("rnbw_rewards.how_to_earn.description"),
                        RainbowType(size: 15, lineHeight: 20.25, tracking: 0, weight: .semibold),
                        token: .labelTertiary, align: .center)
                }.padding(.horizontal, 16)
              }
            }
            Spacer(minLength: 80)
            if let airdrop, hasClaimableAirdrop {
              Button {
                if router.allowsWalletAction(inSheet: router.sheet == .rewards, isReadOnly: app.account?.isReadOnly) { scene = .airdropPrompt }
              } label: {
                VStack(alignment: .leading, spacing: 20) {
                  RText(L.t("rnbw_rewards.airdrop_card.your_airdrop").uppercased(), RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .heavy), weight: .heavy, token: .labelTertiary)
                  HStack(spacing: 12) {
                    Image("RnbwCoin").resizable().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 12) {
                      RText(AmountFormatting.nativeDisplay(Decimal(string: airdrop.available.value) ?? 0), .heading26, weight: .heavy)
                      RText("\(formattedTokenAmount(airdrop.available.amountInDecimal)) RNBW", .body17, weight: .semibold, token: .labelTertiary)
                    }
                  }
                }.padding(.vertical, 24).padding(.horizontal, 20).frame(maxWidth: .infinity, alignment: .leading)
                  .background {
                    RoundedRectangle(cornerRadius: 32).fill(RColor.ethereumBrand.opacity(0.06))
                      .overlay {
                        LinearGradient(stops: [
                          .init(color: RColor.Gradients.rnbwAirdropSummary[0], location: 0.11),
                          .init(color: RColor.Gradients.rnbwAirdropSummary[1], location: 0.4),
                          .init(color: RColor.Gradients.rnbwAirdropSummary[2], location: 0.64),
                          .init(color: RColor.Gradients.rnbwAirdropSummary[3], location: 0.9),
                        ], startPoint: .leading, endPoint: .trailing)
                          .frame(width: 448, height: 695).blur(radius: 40).opacity(0.15).offset(y: 55 + 347)
                      }.clipShape(RoundedRectangle(cornerRadius: 32))
                      .overlay(RoundedRectangle(cornerRadius: 32).stroke(RColor.ethereumBrand.opacity(0.06), lineWidth: 1))
                      .overlay(alignment: .bottomTrailing) {
                        ZStack(alignment: .bottomTrailing) {
                          Image("RnbwCoin").resizable().frame(width: 122, height: 122)
                            .rotationEffect(.degrees(-13.39)).opacity(0.7).blur(radius: 2).offset(x: 30, y: 40)
                          Image("RnbwCoin").resizable().frame(width: 31, height: 31)
                            .rotationEffect(.degrees(23.77)).blur(radius: 1).offset(x: -100, y: -14)
                        }.clipShape(RoundedRectangle(cornerRadius: 32))
                      }
                      .overlay(alignment: .topTrailing) {
                        Image("RnbwCoin").resizable().frame(width: 61, height: 61)
                          .rotationEffect(.degrees(11.11)).opacity(0.9).blur(radius: 1.5).offset(x: -59, y: -21)
                      }.allowsHitTesting(false)
                  }
              }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.bottom, 32)
            } else {
            VStack(spacing: 20) {
              RText(L.t("rnbw_rewards.how_to_earn.earn_rewards"), .heading26, weight: .heavy, align: .center)
              RText(L.t("rnbw_rewards.how_to_earn.description"),
                    RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold),
                    token: .labelSecondary, align: .center)
            }
            .padding(.top, 56)
            .padding(.horizontal, 36)
            .frame(maxWidth: .infinity)
            .frame(height: 188)
            .background {
              RoundedRectangle(cornerRadius: 32)
                .fill(Color.white.opacity(0.04))
                .overlay {
                  LinearGradient(colors: [Color(hex: 0xC73BF2), Color(hex: 0x40F5CC), Color(hex: 0x3887F2), Color(hex: 0xFFE636)],
                                 startPoint: .leading, endPoint: .trailing)
                    .blur(radius: 40).opacity(0.35).offset(y: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 32))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .overlay(alignment: .top) {
              HStack(spacing: 0) {
                rewardArt("Eth", size: 36).padding(.trailing, -6)
                rewardArt("Usdc", size: 48).padding(.trailing, -10)
                rewardArt("Bridge", size: 64).zIndex(2)
                rewardArt("Base", size: 48).padding(.leading, -10).zIndex(1)
                rewardArt("Btc", size: 36).padding(.leading, -6)
              }.offset(y: -32).allowsHitTesting(false)
            }
            .padding(.bottom, 32)
            }
          }
          .padding(.horizontal, 20)
          .background {
            GeometryReader { proxy in
              Color.clear.preference(key: RewardsScrollOffsetKey.self, value: proxy.frame(in: .named("rewardsScroll")).minY)
            }
          }
        }
        .coordinateSpace(name: "rewardsScroll")
        .onPreferenceChange(RewardsScrollOffsetKey.self) { scrollOffset = $0 }
        .refreshable { await load() }
      } else if scene != .overview && scene != .loading {
        flowScene
      } else if store.isLoading || scene == .loading {
        Spacer()
        ProgressView()
        Spacer()
      } else if store.error != nil {
        Spacer()
        Button("Try Again") { Task { await load() } }
        Spacer()
      } else {
        Spacer()
      }
    }
    .rainbowColorMode(.dark)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .overlay(alignment: .top) {
      if scene != .loading && (scene != .overview || store.balance != nil) {
        heroCoin
          .offset(y: 44 + heroTop + (scene == .overview ? scrollOffset : 0))
          .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: scene)
          .allowsHitTesting(false)
      }
    }
    .background {
      GeometryReader { geometry in
        ZStack(alignment: .topLeading) {
          Color(hex: 0x0D0D0D)
          ambientCoin(left: -67, top: 388, size: 108, opacity: 0.8, blur: 2, x: -16, y: 18, duration: 22, width: geometry.size.width)
          ambientCoin(left: -30, top: 236, size: 66, opacity: 0.8, blur: 1, x: 14, y: 18, duration: 16, width: geometry.size.width)
          ambientCoin(left: 63, top: -30, size: 86, opacity: 0.8, blur: 2, x: 16, y: -18, duration: 14, width: geometry.size.width)
          ambientCoin(left: 348, top: 126, size: 74, opacity: 0.9, blur: 1.5, x: -18, y: 15, duration: 18, width: geometry.size.width)
          ambientCoin(left: 300, top: 271, size: 42, opacity: 1, blur: 1, x: -16, y: -16, duration: 20, width: geometry.size.width)
          ambientCoin(left: 333, top: 408, size: 90, opacity: 0.7, blur: 2, x: 18, y: -15, duration: 15, width: geometry.size.width)
        }.clipped().ignoresSafeArea().allowsHitTesting(false)
      }
    }
    .onAppear { floating = true }
    .onChange(of: scene) { oldScene, newScene in
      let spin: (turns: Double, duration: Double)?
      switch (oldScene, newScene) {
      case (.airdropPrompt, .airdropClaiming), (.airdropClaimed, .overview), (.rewardsClaimed, .overview):
        spin = (0.5, 1.8)
      case (.eligibility, .airdropPrompt):
        spin = (2, 3)
      case (.overview, .rewardsClaiming):
        spin = (0.5, 3)
      default:
        spin = nil
      }
      if let spin {
        withAnimation(.timingCurve(0.2, 0.9, 0.2, 1, duration: spin.duration)) {
          coinRotation += spin.turns * 360
        }
      }
    }
    .task(id: app.account?.address) { await initialize() }
    .task(id: scene) {
      guard isStatusScene else { return }
      statusIndex = 0
      statusLongWait = false
      let started = Date()
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { return }
        statusIndex += 1
        statusLongWait = Date().timeIntervalSince(started) >= 10
      }
    }
    .task(id: scene) {
      guard scene == .rewardsClaimed else { return }
      try? await Task.sleep(for: .seconds(2))
      guard !Task.isCancelled, scene == .rewardsClaimed else { return }
      scene = .overview
    }
    .alert(L.t("rnbw_rewards.claim.claim_failed_title"), isPresented: $showError) {
      Button("OK", role: .cancel) { }
    } message: {
      Text(L.t("rnbw_rewards.claim.claim_failed_message"))
    }
  }

  private var heroCoin: some View {
    ZStack {
      Circle()
        .fill(RColor.Rewards.heroGlow.opacity(0.2))
        .frame(width: 224, height: 224)
        .blur(radius: 47)
        .opacity(scene == .eligibility ? 0 : 1)
      Image("RewardsRadialCircle")
        .resizable()
        .frame(width: 633, height: 633)
        .offset(y: -21.4225)
      Image("RnbwCoin")
        .resizable()
        .frame(width: 160, height: 160)
        .modifier(RewardsCoinSpin(angle: coinRotation))
        .shadow(color: .gray.opacity(0.27), radius: 17, y: 8)
      ZStack {
        if scene == .airdropClaimed || scene == .rewardsClaimed {
          ZStack {
            Circle().fill(RColor.Rewards.successBadge)
            Circle().stroke(Color.white.opacity(0.12), lineWidth: 2)
            Text("􀆅").font(.system(size: 26, weight: .heavy)).foregroundStyle(.white)
          }
          .frame(width: 52, height: 52)
          .shadow(radius: 24)
          .offset(x: 58, y: 54)
          .transition(.scale.combined(with: .opacity))
        }
      }
      .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.25).delay(0.25), value: scene)
    }
    .frame(width: 160, height: 160)
    .scaleEffect(heroSize / 160, anchor: .top)
  }

  private var heroSize: CGFloat {
    if isStatusScene { return 90 }
    return scene == .intro || scene == .airdropPrompt ? 160 : 108
  }

  private var heroTop: CGFloat {
    if isStatusScene { return 202 }
    return scene == .overview ? 24 : (scene == .intro || scene == .airdropPrompt ? 15 : 186)
  }

  private var flowScene: some View {
    ZStack(alignment: .top) {
      Group {
        if isStatusScene {
          VStack(spacing: 0) {
            ZStack {
              Circle().stroke(RColor.labelQuaternary.opacity(0.25), lineWidth: 3).frame(width: 112, height: 112)
              ProgressView().scaleEffect(3).frame(width: 112, height: 112)
            }.padding(.top, 191)
            RText(L.t("rnbw_rewards.loading_labels." + statusLabels[min(statusIndex, statusLabels.count - 1)]),
                  .title20, weight: .heavy, token: .labelTertiary, align: .center)
              .padding(.top, 21)
            Spacer()
            if statusLongWait {
              HStack(spacing: 12) {
                Image(systemName: "clock").foregroundStyle(RColor.labelQuaternary)
                RText(L.t("rnbw_rewards.longer_than_usual"), .sub15, weight: .bold, token: .labelQuaternary)
              }.frame(maxWidth: .infinity).frame(height: 100)
                .background(RColor.ethereumBrand.opacity(0.06), in: RoundedRectangle(cornerRadius: 32))
            }
          }.padding(.horizontal, 24).padding(.bottom, 32)
        } else {
          flowContent
            .id(scene)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: scene == .intro || scene == .airdropPrompt ? 24 : -24)).combined(with: .scale(scale: 0.96)),
                                    removal: .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96))))
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: scene)
  }

  @ViewBuilder private var flowContent: some View {
    switch scene {
    case .intro:
      VStack(spacing: 24) {
        Spacer()
        VStack(spacing: 20) {
          RText(L.t("rnbw_rewards.introduction.introducing"), .heading22, weight: .heavy, token: .labelQuaternary, align: .center)
          RText(L.t("rnbw_rewards.introduction.rainbow_token"), .heading34, weight: .heavy, align: .center)
        }
        (Text(L.t("rnbw_rewards.introduction.description_prefix"))
          .foregroundColor(RColor.Rewards.introText)
         + Text("$RNBW.").font(.custom(RainbowWeight.bold.rawValue, size: 17)).foregroundColor(.white)
         + Text(L.t("rnbw_rewards.introduction.description_suffix")).foregroundColor(RColor.Rewards.introText))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .multilineTextAlignment(.center)
          .modifier(CapsizeTrim(size: 17, lineHeight: 25.5))
        Button {
          if router.allowsWalletAction(inSheet: router.sheet == .rewards, isReadOnly: app.account?.isReadOnly) { Task { await checkEligibility() } }
        } label: {
          RText(L.t("rnbw_rewards.introduction.check_eligibility"), .heading22, weight: .heavy, color: .black)
            .frame(width: 250, height: 51).background(.white, in: Capsule())
        }
      }.padding(.horizontal, 40).padding(.bottom, 32)
    case .airdropPrompt:
      ZStack(alignment: .top) {
        VStack(spacing: 16) {
          RText(L.t("rnbw_rewards.claim.your_airdrop").uppercased(), .heading22, weight: .heavy, token: .labelQuaternary, align: .center)
          RText(AmountFormatting.nativeDisplay(Decimal(string: airdrop?.available.value ?? "0") ?? 0), .heading64, weight: .heavy, align: .center)
          RText("\(formattedTokenAmount(airdrop?.available.amountInDecimal ?? "0")) RNBW", .title20, weight: .bold, align: .center)
        }.padding(.top, 207)
        VStack(spacing: 24) {
          Spacer()
          RText(L.t("rnbw_rewards.claim.your_airdrop_description"), .body17, weight: .semibold, token: .labelTertiary, align: .center)
          VStack(spacing: 28) {
            DelegationHoldToActivateButton(backgroundColor: .white, disabledBackgroundColor: .white.opacity(0.3),
              disabled: false, isProcessing: preparing, label: L.t("button.hold_to_authorize.hold_to_claim"),
              processingLabel: L.t("button.hold_to_authorize.claiming"), showBiometryIcon: false,
              height: 51, textColor: .black, progressColor: .black) { Task { await claimAirdrop() } }.frame(width: 260)
            Button { showOverview() } label: {
              HStack(spacing: 8) {
                RText(L.t("rnbw_rewards.claim.claim_later"), .body17, weight: .bold, token: .labelTertiary)
                RText("􀆊", .caption13, weight: .bold, token: .labelQuaternary)
              }
            }
          }
        }.padding(.horizontal, 40).padding(.bottom, 32)
      }
    case .unavailable, .airdropClaimed, .rewardsClaimed:
      ZStack(alignment: .top) {
        VStack(spacing: 24) {
          if scene == .unavailable {
            let wasAirdropped = airdrop?.airdropped.amountInDecimal != "0"
            RText(L.t(wasAirdropped ? "rnbw_rewards.airdrop.already_claimed" : "rnbw_rewards.airdrop.no_airdrop"), RainbowType(size: 30, lineHeight: 36, tracking: 0, weight: .heavy), weight: .heavy, align: .center)
            RText(L.t(wasAirdropped ? "rnbw_rewards.airdrop.already_claimed_description" : "rnbw_rewards.airdrop.no_airdrop_description"), .body17, weight: .semibold, token: .labelTertiary, align: .center)
          } else {
            RText(L.t(scene == .airdropClaimed ? "rnbw_rewards.airdrop_claim_finished.airdrop_claimed" : "rnbw_rewards.rewards_claim_finished.rewards_claimed"), RainbowType(size: 30, lineHeight: 36, tracking: 0, weight: .heavy), weight: .heavy, align: .center)
            (Text(L.t(scene == .airdropClaimed ? "rnbw_rewards.airdrop_claim_finished.you_claimed" : "rnbw_rewards.rewards_claim_finished.you_claimed"))
              .foregroundColor(RColor.labelTertiary)
             + Text(" \(claimedAmount) RNBW")
              .font(.custom(RainbowWeight.bold.rawValue, size: 17))
              .foregroundColor(RColor.label))
              .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
              .multilineTextAlignment(.center)
              .modifier(CapsizeTrim(size: 17, lineHeight: 23))
          }
        }.padding(.horizontal, 40).padding(.top, scene == .rewardsClaimed ? 314 : 312)
        if scene != .rewardsClaimed {
          VStack { Spacer(); continueButton.padding(.horizontal, 42).padding(.bottom, 24) }
        }
      }
    default: EmptyView()
    }
  }

  private func formattedTokenAmount(_ raw: String) -> String {
    guard var value = Decimal(string: raw), value != 0 else { return "0" }
    var truncated = Decimal()
    NSDecimalRound(&truncated, &value, 1, .down)
    guard truncated >= Decimal(string: "0.01")! else { return "< 0.01" }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }

  private var continueButton: some View {
    Button { showOverview() } label: {
      RText(L.t("button.continue"), .heading22, weight: .heavy)
        .frame(maxWidth: .infinity).frame(height: 52)
        .background(Color(hex: 0xF5F8FF).opacity(0.06), in: Capsule())
    }
  }

  @MainActor private func initialize() async {
    guard let address = app.account?.address else { return }
    scene = .loading
    airdrop = nil
    do {
      let response: RnbwAirdropResponse = try await PlatformClient().get("/rewards/GetAirdropBalance", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
      ])
      guard app.account?.address == address else { return }
      airdrop = response.result
      let key = "rnbwRewardsAirdropFlow." + address.lowercased()
      let claimed = response.result.available.amountInDecimal != response.result.airdropped.amountInDecimal
      if UserDefaults.standard.bool(forKey: key) || claimed { showOverview() } else { scene = .intro }
      await load()
    } catch {
      guard app.account?.address == address else { return }
      if UserDefaults.standard.bool(forKey: "rnbwRewardsAirdropFlow." + address.lowercased()) {
        scene = .overview
        await load()
      } else {
        scene = .intro
      }
    }
  }

  @MainActor private func showOverview() {
    if let address = app.account?.address {
      UserDefaults.standard.set(true, forKey: "rnbwRewardsAirdropFlow." + address.lowercased())
    }
    scene = .overview
  }

  @MainActor private func checkEligibility() async {
    guard let address = app.account?.address else { return }
    scene = .eligibility
    let started = Date()
    do {
      let response: RnbwAirdropResponse = try await PlatformClient().get("/rewards/GetAirdropBalance", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
      ])
      await finishStatus(started: started, labelCount: 3)
      guard app.account?.address == address else { return }
      airdrop = response.result
      scene = hasClaimableAirdrop ? .airdropPrompt : .unavailable
    } catch {
      await finishStatus(started: started, labelCount: 3)
      guard app.account?.address == address else { return }
      scene = .intro
      showError = true
    }
  }

  @MainActor private func claimAirdrop() async {
    guard !preparing, let address = app.account?.address, let message = airdrop?.message else { return }
    preparing = true
    defer { preparing = false }
    var statusStarted: Date?
    do {
      let signature: String
      let prepareMessage = {
        guard !message.isEmpty, try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
        return Data(message.utf8)
      }
      if app.account?.ledgerDeviceID != nil {
        signature = try await WalletService.shared.signPersonalMessageAfterLedgerConnection(prepareMessage)
      } else {
        signature = try await WalletService.shared.signPersonalMessage(prepareMessage())
      }
      guard app.account?.address == address else { return }
      claimedAmount = formattedTokenAmount(airdrop?.airdropped.amountInDecimal ?? "0")
      scene = .airdropClaiming
      let started = Date()
      statusStarted = started
      try await RnbwAirdropClaim.submit(address: address, signature: signature, currency: NativeCurrency.selected.code)
      await finishStatus(started: started, labelCount: 2)
      guard app.account?.address == address else { return }
      scene = .airdropClaimed
      await app.refreshUserAssets()
      let response: RnbwAirdropResponse? = try? await PlatformClient().get("/rewards/GetAirdropBalance", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
      ])
      if app.account?.address == address, let response { airdrop = response.result }
    } catch {
      if let statusStarted { await finishStatus(started: statusStarted, labelCount: 2) }
      guard app.account?.address == address else { return }
      scene = .airdropPrompt
      showError = true
    }
  }

  @MainActor private func claimRewards() async {
    guard !preparing, let address = app.account?.address, store.balance != nil else { return }
    preparing = true
    defer { preparing = false }
    var statusStarted: Date?
    do {
      let prepared = try await RewardsClaim.prepare(address: address)
      guard app.account?.address == address else { return }
      scene = .rewardsClaiming
      let started = Date()
      statusStarted = started
      let result = try await RewardsClaim.submit(prepared: prepared, currency: NativeCurrency.selected.code)
      guard let raw = result.claimedRnbw, let decimals = result.decimals else { throw URLError(.badServerResponse) }
      claimedAmount = formattedTokenAmount(AmountFormatting.plainString(AmountFormatting.decimalAmount(raw: raw, decimals: decimals)))
      await finishStatus(started: started, labelCount: 2)
      guard app.account?.address == address else { return }
      scene = .rewardsClaimed
      Task {
        await app.refreshUserAssets()
        guard app.account?.address == address else { return }
        await load()
      }
    } catch {
      if let statusStarted { await finishStatus(started: statusStarted, labelCount: 2) }
      guard app.account?.address == address else { return }
      scene = .overview
      showError = true
    }
  }

  private func finishStatus(started: Date, labelCount: Int) async {
    let elapsed = Date().timeIntervalSince(started)
    let duration = max(Double(labelCount) * 2, ceil(elapsed / 2) * 2) + 0.5
    if duration > elapsed { try? await Task.sleep(for: .seconds(duration - elapsed)) }
  }

  private func load() async {
    guard let address = app.account?.address else { return }
    await store.load(address: address, currency: NativeCurrency.selected.code)
  }

  private func rewardArt(_ name: String, size: CGFloat) -> some View {
    Image("RewardsMethod\(name)").resizable().frame(width: size, height: size)
  }

  private func ambientCoin(left: CGFloat, top: CGFloat, size: CGFloat, opacity: Double, blur: CGFloat,
                           x: CGFloat, y: CGFloat, duration: Double, width: CGFloat) -> some View {
    let scale = width / 393
    return Image("RnbwCoin").resizable()
      .frame(width: size * scale, height: size * scale)
      .opacity(opacity).blur(radius: blur)
      .offset(x: left * scale + (floating ? x : 0),
              y: top * scale + (floating ? y : 0))
      .animation(.easeInOut(duration: duration).repeatForever(autoreverses: true), value: floating)
  }
}

private struct RewardsCoinSpin: AnimatableModifier {
  var angle: Double
  var animatableData: Double {
    get { angle }
    set { angle = newValue }
  }

  func body(content: Content) -> some View {
    content.layerEffect(
      ShaderLibrary.rewardsCoin(.float(Float(angle * .pi / 180)), .color(RColor.Rewards.coinEdge)),
      maxSampleOffset: CGSize(width: 160, height: 160)
    )
  }
}


private struct RewardsScrollOffsetKey: PreferenceKey {
  static var defaultValue: CGFloat { 0 }
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

// Port of src/features/rnbw-rewards/screens/rnbw-rewards-claim-sheet/RnbwRewardsClaimSheet.tsx
struct RewardsClaimSheet: View {
  let balance: RewardsBalance
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @State private var processing = false
  @State private var showError = false

  var body: some View {
    VStack(spacing: 36) {
      RText(L.t("rnbw_rewards.claim.claim_title"), .title20, weight: .heavy, align: .center)
      VStack(spacing: 16) {
        Image("RnbwCoin").resizable().frame(width: 80, height: 80)
        VStack(spacing: 12) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading44, weight: .heavy, align: .center)
          RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold, token: .labelTertiary, align: .center)
        }
      }
      DelegationHoldToActivateButton(backgroundColor: RColor.RnbwButton.text[0], disabledBackgroundColor: RColor.RnbwButton.text[0],
        disabled: false, isProcessing: processing,
        label: L.t("button.hold_to_authorize.hold_to_claim"), processingLabel: L.t("button.hold_to_authorize.claiming"),
        showBiometryIcon: false, isHardwareWallet: app.account?.ledgerDeviceID != nil,
        height: 48, textColor: RColor.surfacePrimary, progressColor: RColor.surfacePrimary) {
          guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
          Task { await claim() }
        }
    }.padding(.top, 36).padding(.horizontal, 24).padding(.bottom, 20)
      .frame(maxWidth: .infinity).background(RColor.surfaceSecondaryElevated)
      .alert(L.t("rnbw_rewards.claim.claim_failed_title"), isPresented: $showError) {
        Button("OK", role: .cancel) {}
      } message: { Text(L.t("rnbw_rewards.claim.claim_failed_message")) }
  }

  @MainActor private func claim() async {
    guard !processing, let address = app.account?.address else { return }
    processing = true
    defer { processing = false }
    do {
      let prepared = try await RewardsClaim.prepare(address: address)
      guard app.account?.address == address else { return }
      try await RewardsClaim.submit(prepared: prepared, currency: NativeCurrency.selected.code)
      guard app.account?.address == address else { return }
      await app.refreshUserAssets()
      dismiss()
    } catch { showError = true }
  }
}
