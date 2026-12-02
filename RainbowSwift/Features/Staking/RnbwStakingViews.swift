// Port of src/features/rnbw-staking/screens/rnbw-staking-learn-screen/RnbwStakingLearnScreen.tsx
import SwiftUI

struct RnbwStakingLearnScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.panModalBottomInset) private var bottomInset
  @State private var store = StakingStore()
  @State private var showStake = false

  var body: some View {
    Group {
      if showStake {
        RnbwStakingScreen()
      } else {
    ZStack(alignment: .top) {
      (colorScheme == .dark ? RColor.Rnbw.darkBackground : RColor.Rnbw.learnBackgroundLight).ignoresSafeArea()
      LinearGradient(colors: [(colorScheme == .dark ? RColor.Rnbw.learnGradientDark : RColor.Rnbw.learnGradientLight).reinterpretedAsSRGB().opacity(0.2), .clear], startPoint: .top, endPoint: .bottom)
        .frame(height: 300).ignoresSafeArea(edges: .top)
      if let fee = store.exitFeePercentage {
        VStack(spacing: 0) {
          Color.clear.frame(height: topInset + 40)
          ScrollView {
            VStack(spacing: 64) {
              VStack(spacing: 24) {
                RText(L.t("rnbw_staking.learn_screen.introducing"), .body17, weight: .heavy, color: RColor.Rnbw.learnTitle, align: .center)
                RText(L.t("rnbw_staking.learn_screen.title"), .heading44, weight: .heavy, align: .center)
                RText(L.t("rnbw_staking.learn_screen.description"), RainbowType(size: 20, lineHeight: 27, tracking: 0.36, weight: .semibold), token: .labelTertiary, align: .center)
              }
              VStack(spacing: 42) {
                reason(L.t("rnbw_staking.learn_screen.fee_cashback"), L.t("rnbw_staking.learn_screen.fee_cashback_subtitle")) {
                  RainbowCoinIcon(icon: StakingStore.iconURL, symbol: "RNBW", size: 52)
                    .overlay(alignment: .topTrailing) { RText("\u{1003A0}", .caption13, weight: .heavy, color: colorScheme == .dark ? RColor.Rnbw.learnBadgeDark : RColor.Rnbw.learnBadgeLight).frame(width: 26, height: 26).background(colorScheme == .dark ? RColor.Rnbw.darkBackground : RColor.Rnbw.learnBackgroundLight, in: Circle()).offset(x: 8, y: -8) }
                }
                reason(L.t("rnbw_staking.learn_screen.exit_fee_title", ["exitFeePercentage": fee]), L.t("rnbw_staking.learn_screen.exit_fee_subtitle", ["exitFeePercentage": fee])) {
                  StakingPenaltySign(fee: fee, small: true)
                }
                reason(L.t("rnbw_staking.learn_screen.stay_in_to_earn_more"), L.t("rnbw_staking.learn_screen.stay_in_to_earn_more_subtitle")) {
                  ZStack(alignment: .bottom) {
                    Capsule().fill(RColor.fill).frame(width: 28, height: 63)
                    Capsule().fill(RColor.positive).frame(width: 28, height: 31)
                    RText("52%", .caption13, weight: .heavy, color: RColor.positive).padding(6)
                      .background(colorScheme == .dark ? RColor.Rnbw.learnCalloutDark : .white, in: RoundedRectangle(cornerRadius: 10)).offset(x: 25, y: -19)
                  }.frame(width: 62, alignment: .leading)
                }
              }
            }.padding(.bottom, 30).panModalContent()
          }
          Button { showStake = true } label: {
            RText(L.t("rnbw_staking.learn_screen.enable_staking"), .heading22, weight: .heavy, color: RColor.RnbwButton.text[0]).frame(maxWidth: .infinity).frame(height: 48)
              .modifier(RnbwPrimaryButtonSurface())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.bottom, bottomInset + 8)
        }.padding(.horizontal, 32)
      } else if store.loading {
        ProgressView().tint(RColor.labelSecondary).frame(maxHeight: .infinity)
      } else if let error = store.error {
        VStack(spacing: 16) {
          RText(error, .body17, token: .labelTertiary, align: .center)
          Button("Try again") { Task { await load() } }
        }.padding(32).frame(maxHeight: .infinity)
      }
    }
    .overlay(alignment: .top) {
      Capsule().fill(RColor.labelTertiary).frame(width: 36, height: 5)
        .padding(.top, topInset + 6).frame(maxWidth: .infinity)
        .contentShape(Rectangle()).panModalDragRegion()
    }
    .task(id: model.account?.address) { await load() }
      }
    }
  }

  private func load() async { if let address = model.account?.address { await store.load(address: address) } }

  private func reason<Icon: View>(_ title: String, _ subtitle: String, @ViewBuilder icon: () -> Icon) -> some View {
    HStack(alignment: .top, spacing: 20) {
      icon().frame(width: 62, alignment: .leading)
      VStack(alignment: .leading, spacing: 12) {
        RText(title, .title20, weight: .heavy)
        RText(subtitle, RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold), token: .labelTertiary)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// RnbwButton primary surface (rnbwButtonTheme.ts:31-64), the button RN renders on the learn, stake and unstake screens.
private struct RnbwPrimaryButtonSurface: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  var fillOpacity = 1.0
  func body(content: Content) -> some View {
    content
      // src/features/rnbw-membership/components/RnbwButton/RnbwButtonSurface.tsx:58-64.
      .background { Capsule().fill(LinearGradient(colors: RColor.RnbwButton.fill.map { $0.reinterpretedAsSRGB() }, startPoint: .top, endPoint: .bottom)).opacity(fillOpacity) }
      .overlay(Capsule().strokeBorder(LinearGradient(colors: RColor.RnbwButton.border.map { $0.reinterpretedAsSRGB() }, startPoint: .top, endPoint: .bottom), lineWidth: 1))
      .shadow(color: colorScheme == .dark ? RColor.RnbwButton.glowDark : .clear, radius: 15)
  }
}

private struct StakingPenaltySign: View {
  @Environment(\.colorScheme) private var colorScheme
  let fee: String
  var small = false
  var body: some View {
    VStack(spacing: 0) {
      RText("\(fee)%", small ? .title20 : .heading26, weight: .heavy)
        .frame(width: small ? 62 : 81, height: small ? 42 : 58)
        .background(colorScheme == .dark ? RColor.Rnbw.darkBackground : RColor.Rnbw.penaltyBackgroundLight, in: RoundedRectangle(cornerRadius: small ? 14 : 18))
        .overlay(RoundedRectangle(cornerRadius: small ? 14 : 18).stroke(Color.red60, lineWidth: small ? 3.33 : 4.33))
      LinearGradient(colors: [colorScheme == .dark ? RColor.Rnbw.penaltyStemDark : .black, .clear], startPoint: .top, endPoint: .bottom)
        .frame(width: 8, height: small ? 16 : 24)
    }
  }
}

struct RnbwStakingScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var store = StakingStore()
  @State private var rewards = RewardsStore()
  @State private var flow = FundingDirectDepositFlow()

  private var asset: WalletAsset? { model.assetStore.userAssets?.first { $0.chainId == StakingStore.chainID && $0.address.lowercased() == StakingStore.token } }
  private var rewardAmount: Decimal {
    guard let balance = rewards.balance, !balance.hasPendingClaim,
          let raw = Decimal(string: balance.claimableRnbw) else { return 0 }
    return raw / pow(Decimal(10), balance.decimals)
  }
  private var source: WalletAsset {
    let rewardValue = rewards.balance.flatMap { Decimal(string: $0.claimableValueInCurrency) } ?? 0
    let price = rewardAmount > 0 && rewardValue > 0 ? rewardValue / rewardAmount : nil
    var source = WalletAsset(token: StakingStore.token, chainId: StakingStore.chainID,
      chainName: asset?.chainName ?? "Base", symbol: asset?.symbol ?? "RNBW", name: asset?.name ?? "RNBW",
      decimals: asset?.decimals ?? 18, iconURL: asset?.iconURL ?? StakingStore.iconURL,
      primaryColor: asset?.primaryColor, priceUSD: (price ?? asset?.priceUSD.map { Decimal($0) } ?? asset?.nativePrice).map { NSDecimalNumber(decimal: $0).doubleValue })
    source.nativePrice = price ?? asset?.nativePrice
    return source
  }
  private var stakeable: Decimal { (asset?.amount ?? 0) + rewardAmount }
  private var parsedAmount: Decimal? { flow.amount }
  private var available: Bool { TransferNetwork.broadcasting(chainId: StakingStore.chainID) != nil && model.account?.isReadOnly == false }
  private var canStake: Bool {
    available && flow.amount >= 1 && flow.canSubmitDirect
  }
  private var submitLabel: String {
    if (parsedAmount ?? 0) <= 0 { return L.t("rnbw_staking.deposit.confirm_button_zero_amount") }
    if (parsedAmount ?? 0) > stakeable { return L.t("rnbw_staking.deposit.confirm_button_over_balance") }
    if (parsedAmount ?? 0) < 1 { return L.t("rnbw_staking.deposit.minimum_amount") }
    if flow.status == .error { return L.t("rnbw_staking.deposit.confirm_button_error") }
    if flow.insufficientDirectGas { return L.t("rnbw_staking.deposit.insufficient_gas") }
    if flow.isSubmitting { return L.t("rnbw_staking.deposit.confirm_button_loading") }
    return L.t("rnbw_staking.deposit.confirm_button")
  }

  var body: some View {
    VStack(spacing: 24) {
      HStack {
        Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
        Spacer()
        RText(L.t("rnbw_staking.deposit.title"), .title20, weight: .heavy)
        Spacer()
        Color.clear.frame(width: 44, height: 44)
      }
      Spacer()
      VStack(spacing: 20) {
        HStack(spacing: 10) {
          RainbowCoinIcon(icon: StakingStore.iconURL, symbol: "RNBW", size: 40)
          VStack(alignment: .leading, spacing: 12) {
            RText("RNBW", .body17, weight: .bold, color: RColor.RnbwButton.text[0])
            RText("\(AmountFormatting.plainString(stakeable)) RNBW", .caption13, weight: .bold, token: .labelQuaternary)
          }
          Spacer()
        }
        Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
        Spacer(minLength: 0)
        RText(flow.primaryText, .balance, weight: .heavy, color: RColor.RnbwButton.text[0], numberOfLines: 1, align: .center)
          .minimumScaleFactor(0.5).monospacedDigit()
        Button { flow.toggleField() } label: {
          RText(flow.secondaryText, .body17, weight: .bold, token: .labelSecondary).monospacedDigit()
        }
        Spacer(minLength: 0)
      }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 40))
      FundingDepositSlider(progress: flow.sliderProgress, hasBalance: stakeable > 0, icon: StakingStore.iconURL,
        symbol: "RNBW", color: RColor.RnbwButton.text[0], onChange: { flow.applySlider($0) }, onMax: { flow.pressMax() })
      FundingNumberPad { flow.type($0) }
      RText(L.t("rnbw_staking.deposit.minimum_amount"), .caption13, token: .labelTertiary)
      Spacer()
      if !available {
        RText("Staking is unavailable on this network", .body17, token: .labelTertiary, align: .center)
      } else {
        HStack(spacing: 12) {
          FundingGasButton(suggestions: flow.gasSuggestions, speed: $flow.gasSpeed,
            feeText: flow.estimatedFeeText, isLoading: flow.directQuote == nil,
            isSponsored: flow.directQuote?.sponsored == true)
          Rectangle().fill(RColor.separatorTertiary).frame(width: 1, height: 32)
          DelegationHoldToActivateButton(backgroundColor: .clear, disabledBackgroundColor: .clear,
            disabled: !canStake, disableShimmerAnimation: true, isProcessing: flow.isSubmitting,
            label: submitLabel, processingLabel: L.t("rnbw_staking.deposit.confirm_button_loading"),
            showBiometryIcon: canStake, isHardwareWallet: model.account?.ledgerDeviceID != nil,
            height: 48, textColor: RColor.RnbwButton.text[0]) { Task { await submit() } }
            .modifier(RnbwPrimaryButtonSurface(fillOpacity: canStake ? 1 : 0.4))
        }
        if flow.directQuote?.sponsoredReview != nil {
          SmartWalletActivationCallout(wallet: model.account, chainId: StakingStore.chainID) { account, chainID in
            await DelegationExecutionService(remoteConfig: remoteConfig).willDelegate(account: account, chainId: chainID)
          }
        }
      }
    }.padding(.horizontal, 20).padding(.top, topInset).padding(.bottom, bottomInset + 20)
      .background((colorScheme == .dark ? RColor.Rnbw.darkBackground : .white).ignoresSafeArea())
      .alert(flow.alert?.title ?? "", isPresented: Binding(get: { flow.alert != nil }, set: { if !$0 { flow.alert = nil } }), presenting: flow.alert) { _ in
        Button(L.t("button.close"), role: .cancel) {}
      } message: { content in
        Text(content.message)
      }
      .task(id: model.account?.address) {
        guard let address = model.account?.address else { return }
        flow.resetForAccountChange()
        flow.displayCurrency = .usd
        await rewards.load(address: address, currency: NativeCurrency.selected.code)
        guard model.account?.address == address else { return }
        flow.configureFixedSource(source, balance: stakeable)
      }
      .onChange(of: stakeable) { _, balance in
        flow.configureFixedSource(source, balance: balance)
      }
      .onChange(of: source) { _, source in
        flow.configureFixedSource(source, balance: stakeable)
      }
      .task(id: flow.asset?.chainId) { await flow.refreshGas(app: model) }
      .task(id: "\(model.account?.address ?? "")|\(flow.amount)|\(stakeable)") {
        await flow.refreshDirectQuote(owner: model.account?.address, minimum: 1, quoteProvider: stakeQuote)
      }
  }

  @MainActor private func stakeQuote(address: String, amount: Decimal) async throws -> FundingDirectDepositFlow.DirectQuote {
    let walletAmount = rewardAmount >= 1 && amount >= rewardAmount ? amount - rewardAmount : amount
    if walletAmount == 0 {
      return .init(gasLimit: 0, nativeBalance: 0, sponsored: false)
    }
    let quote = try await store.estimateStakeGas(amount: walletAmount, address: address)
    guard quote.limit > 0, quote.limit <= Decimal(Int.max) else { throw RPCError.badResponse }
    let review: SponsoredCallsReview?
    if let account = model.account, account.address == address {
      // depositConfig.ts:59-64 propagates quote preparation errors.
      review = try await store.prepareSponsoredStake(account: account, walletAmount: walletAmount, remoteConfig: remoteConfig)
    } else {
      review = nil
    }
    return .init(gasLimit: NSDecimalNumber(decimal: quote.limit).intValue, nativeBalance: quote.balance,
                 sponsored: review != nil, sponsoredReview: review)
  }

  @MainActor private func submit() async {
    guard canStake else { return }
    let success = await flow.submitDirect(app: model, minimum: 1,
      errorTitle: L.t("rnbw_staking.deposit.execution_error_title"),
      insufficientGas: L.t("rnbw_staking.deposit.insufficient_gas"),
      quoteProvider: stakeQuote) { address, amount in
        guard let suggestions = flow.gasSuggestions else { throw RPCError.badResponse }
        try await store.stake(amount: amount, address: address, fee: suggestions.fee(flow.gasSpeed),
                              maxFeePerGas: suggestions.maxFeePerGas(flow.gasSpeed),
                              sponsoredReview: flow.directQuote?.sponsoredReview, remoteConfig: remoteConfig) {
          let rewards = RewardsStore()
          await rewards.load(address: address, currency: NativeCurrency.selected.code)
          if let error = rewards.error { throw error }
          guard let balance = rewards.balance else { throw RPCError.badResponse }
          return balance
        }
      }
    if success {
      await model.assetStore.refresh(account: { model.account })
      dismiss()
    }
  }
}

struct RnbwUnstakeSheet: View {
  var onConfirmed: @MainActor (String) async -> Void
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var store = StakingStore()
  @State private var confirmed = false
  @State private var processing = false
  @State private var error: String?
  @State private var gasReady = false
  @State private var sponsoredReview: SponsoredCallsReview?
  @State private var preparedAddress: String?
  @State private var preparedAt: Date?

  private var canUseSponsoredUnstake: Bool {
    remoteConfig.bool("sponsored_rnbw_unstaking_enabled") &&
      DelegationExecutionService(remoteConfig: remoteConfig).canUseDelegatedExecution(account: model.account)
  }

  private func formattedBalance(_ balance: Decimal) -> String {
    RnbwFormatting.amount(balance)
  }

  var body: some View {
    VStack {
      if let fee = store.exitFeePercentage, let bps = store.exitFeeBps, let position = store.position {
        if confirmed {
          let values = position.amounts(exitFeeBps: bps)
          VStack(spacing: 0) {
            RText(L.t("rnbw_staking.unstake_sheet.unstake_title", ["symbol": "RNBW"]), .title20, weight: .heavy)
            VStack(spacing: 24) {
              RainbowCoinIcon(icon: StakingStore.iconURL, symbol: "RNBW", size: 80)
              VStack(spacing: 12) {
                RText(formattedBalance(values.balance), .heading44, weight: .heavy)
                RText(AmountFormatting.nativeDisplay(Decimal(string: position.stakedValueInCurrency) ?? 0, currency: currency), .body17, weight: .bold, token: .labelTertiary)
              }
            }.padding(.top, 44)
            VStack(spacing: 0) {
              row(L.t("rnbw_staking.unstake_sheet.exit_fee"), "\(fee)%")
              row(L.t("rnbw_staking.unstake_sheet.receive"), "\(AmountFormatting.grouped(values.receive, fractionDigits: 0)) RNBW")
              row(L.t("rnbw_staking.unstake_sheet.total_return"), "\(values.netReturn > 0 ? "+" : "")\(AmountFormatting.grouped(AmountFormatting.round(values.netReturn, places: 4), fractionDigits: 0)) RNBW", color: values.netReturn > 0 ? RColor.positive : RColor.negative)
            }.padding(.horizontal, 16).padding(.top, 48)
            if let error { RText(error, .caption13, color: RColor.negative).padding(.top, 12) }
            if TransferNetwork.broadcasting(chainId: StakingStore.chainID) == nil || model.account?.isReadOnly != false {
              RText("Unstaking is unavailable on this network", .body17, token: .labelTertiary).padding(.top, 32)
            } else {
              DelegationHoldToActivateButton(backgroundColor: .clear, disabledBackgroundColor: .clear,
                disabled: !gasReady || !position.hasPosition, disableShimmerAnimation: true,
                isProcessing: processing, label: L.t("rnbw_staking.unstake_sheet.hold_to_unstake"),
                processingLabel: L.t("rnbw_staking.unstake_sheet.unstaking"), showBiometryIcon: true,
                isHardwareWallet: model.account?.ledgerDeviceID != nil, height: 48,
                textColor: RColor.RnbwButton.text[0]) { Task { await submit() } }
                .modifier(RnbwPrimaryButtonSurface(fillOpacity: gasReady ? 1 : 0.4)).padding(.top, 32)
              if canUseSponsoredUnstake {
                SmartWalletActivationCallout(wallet: model.account, chainId: StakingStore.chainID) { account, chainID in
                  await DelegationExecutionService(remoteConfig: remoteConfig).willDelegate(account: account, chainId: chainID)
                }.padding(.top, 8)
              }
            }
          }.padding(.top, 33)
        } else {
          VStack(spacing: 32) {
            VStack(spacing: 24) {
              StakingPenaltySign(fee: fee)
              VStack(spacing: 20) {
                RText(L.t("rnbw_staking.unstake_sheet.exit_fee"), .heading34, weight: .heavy, align: .center)
                RText(L.t("rnbw_staking.unstake_sheet.warning_description", ["exitFeePercentage": fee]), RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold), token: .labelTertiary, align: .center)
              }
            }
            if let error { RText(error, .caption13, color: RColor.negative, align: .center) }
            VStack(spacing: 16) {
              Button { confirmed = true } label: {
                RText(L.t("button.continue"), .heading22, weight: .heavy, color: .red60).frame(maxWidth: .infinity).frame(height: 48)
                  .background(Color.red60.opacity(0.16), in: Capsule()).overlay(Capsule().stroke(Color.red60.opacity(0.1), lineWidth: 2))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              Button { dismiss() } label: { RText(L.t("button.cancel"), .heading22, weight: .heavy).frame(height: 48) }
                .buttonStyle(.pressAnimation())
            }
          }.padding(.top, 52)
        }
      } else if store.loading {
        ProgressView().tint(RColor.labelSecondary).frame(height: 400)
      } else if let error = store.error {
        VStack(spacing: 16) {
          RText(error, .body17, token: .labelTertiary, align: .center)
          Button("Try again") { Task { await load() } }
        }.frame(height: 400)
      }
    }.padding(.horizontal, 20).padding(.bottom, 20).frame(maxWidth: .infinity)
      .background(RColor.surfaceSecondaryElevated)
      .task(id: model.account?.address) { await load() }
      .task(id: "\(model.account?.address ?? "")|\(confirmed)|\(canUseSponsoredUnstake)") {
        sponsoredReview = nil
        preparedAddress = nil
        preparedAt = nil
        guard confirmed, canUseSponsoredUnstake, let account = model.account else { return }
        // RnbwUnstakeSheet.tsx:181-186 falls back to manual execution if preparation fails.
        let review = try? await store.prepareSponsoredUnstake(account: account, remoteConfig: remoteConfig)
        guard !Task.isCancelled, model.account?.address == account.address else { return }
        sponsoredReview = review
        preparedAddress = account.address
        preparedAt = review == nil ? nil : Date()
      }
  }

  private func row(_ label: String, _ value: String, color: Color = RColor.label) -> some View {
    HStack { RText(label, .body17, weight: .semibold, token: .labelTertiary); Spacer(); RText(value, .body17, weight: .bold, color: color) }
      .frame(height: 44).overlay(alignment: .top) { RColor.separatorSecondary.frame(height: 1) }
  }
  private func load() async {
    guard let address = model.account?.address else { return }
    await store.load(address: address)
    if let network = TransferNetwork.broadcasting(chainId: StakingStore.chainID) {
      gasReady = (try? await network.rpc.gasPrice()) != nil
    }
  }
  @MainActor private func submit() async {
    guard !processing, let address = model.account?.address, let displayedFee = store.exitFeeBps else { return }
    processing = true
    error = nil
    defer { processing = false }
    do {
      await store.load(address: address)
      guard model.account?.address == address else { return }
      guard let fee = store.exitFeeBps, store.position != nil else {
        self.error = store.error
        return
      }
      guard fee == displayedFee else {
        self.error = "[unstakeRnbw]: Exit fee percentage changed"
        confirmed = false
        return
      }
      let review: SponsoredCallsReview?
      if canUseSponsoredUnstake, let account = model.account {
        if preparedAddress == address, let sponsoredReview, let preparedAt, Date().timeIntervalSince(preparedAt) < 12 {
          review = sponsoredReview
        } else {
          review = try? await store.prepareSponsoredUnstake(account: account, remoteConfig: remoteConfig)
        }
      } else {
        review = nil
      }
      guard model.account?.address == address else { return }
      guard let account = model.account else { return }
      var submitted = false
      do {
        try await store.unstake(account: account, review: review, remoteConfig: remoteConfig) {
          submitted = true
          dismiss()
        }
        await onConfirmed(address)
        await model.assetStore.refresh(account: { model.account })
      } catch {
        if submitted {
          NSLog("Unstake confirmation failed: %@", error.localizedDescription)
        } else {
          throw error
        }
      }
    }
    catch { self.error = error.localizedDescription }
  }
}
