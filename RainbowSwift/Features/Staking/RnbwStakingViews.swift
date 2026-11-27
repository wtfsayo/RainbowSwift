// Port of src/features/rnbw-staking/screens/rnbw-staking-learn-screen/RnbwStakingLearnScreen.tsx
// Learn: #090909, 300px gold gradient, horizontal 32; heading gap 24, reasons gap 42,
// icon width 62, icon/text gap 20, bottom action 48. Unstake: warning inset 20,
// top 52, sign 81x58, gap 24/20/32, buttons 48; detail top 33, rows 44.
import SwiftUI

struct RnbwStakingLearnScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = StakingStore()
  @State private var showStake = false

  var body: some View {
    Group {
      if showStake {
        RnbwStakingScreen()
      } else {
    ZStack(alignment: .top) {
      (colorScheme == .dark ? Color(hex: 0x090909) : Color(hex: 0xFEFEFE)).ignoresSafeArea()
      LinearGradient(colors: [(colorScheme == .dark ? Color(hex: 0xFADB71) : Color(hex: 0xEFC035)).opacity(0.2), .clear], startPoint: .top, endPoint: .bottom)
        .frame(height: 300).ignoresSafeArea(edges: .top)
      if let fee = store.exitFeePercentage {
        VStack(spacing: 0) {
          Capsule().fill(RColor.labelTertiary).frame(width: 36, height: 5).padding(.top, 6)
          ScrollView {
            VStack(spacing: 64) {
              VStack(spacing: 24) {
                RText(L.t("rnbw_staking.learn_screen.introducing"), .body17, weight: .heavy, color: Color(hex: 0xD7A921), align: .center)
                RText(L.t("rnbw_staking.learn_screen.title"), .heading44, weight: .heavy, align: .center)
                RText(L.t("rnbw_staking.learn_screen.description"), RainbowType(size: 20, lineHeight: 27, tracking: 0.36, weight: .semibold), token: .labelTertiary, align: .center)
              }
              VStack(spacing: 42) {
                reason(L.t("rnbw_staking.learn_screen.fee_cashback"), L.t("rnbw_staking.learn_screen.fee_cashback_subtitle")) {
                  RainbowCoinIcon(icon: StakingStore.iconURL, symbol: "RNBW", size: 52)
                    .overlay(alignment: .topTrailing) { RText("\u{1003A0}", .caption13, weight: .heavy, color: colorScheme == .dark ? Color(hex: 0x968316) : Color(hex: 0xEFC340)).frame(width: 26, height: 26).background(colorScheme == .dark ? Color(hex: 0x090909) : Color(hex: 0xFEFEFE), in: Circle()).offset(x: 8, y: -8) }
                }
                reason(L.t("rnbw_staking.learn_screen.exit_fee_title", ["exitFeePercentage": fee]), L.t("rnbw_staking.learn_screen.exit_fee_subtitle", ["exitFeePercentage": fee])) {
                  StakingPenaltySign(fee: fee, small: true)
                }
                reason(L.t("rnbw_staking.learn_screen.stay_in_to_earn_more"), L.t("rnbw_staking.learn_screen.stay_in_to_earn_more_subtitle")) {
                  ZStack(alignment: .bottom) {
                    Capsule().fill(RColor.fill).frame(width: 28, height: 63)
                    Capsule().fill(RColor.positive).frame(width: 28, height: 31)
                    RText("52%", .caption13, weight: .heavy, color: RColor.positive).padding(6)
                      .background(colorScheme == .dark ? Color(hex: 0x383A40) : .white, in: RoundedRectangle(cornerRadius: 10)).offset(x: 25, y: -19)
                  }.frame(width: 62, alignment: .leading)
                }
              }
            }.padding(.top, 40).padding(.bottom, 30)
          }
          Button { showStake = true } label: {
            RText(L.t("rnbw_staking.learn_screen.enable_staking"), .heading22, weight: .heavy, color: RColor.RnbwButton.text[0]).frame(maxWidth: .infinity).frame(height: 48)
              .modifier(RnbwPrimaryButtonSurface())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.bottom, 8)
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
      .background { Capsule().fill(LinearGradient(colors: RColor.RnbwButton.fill, startPoint: .top, endPoint: .bottom)).opacity(fillOpacity) }
      .overlay(Capsule().strokeBorder(LinearGradient(colors: RColor.RnbwButton.border, startPoint: .top, endPoint: .bottom), lineWidth: 1))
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
        .background(colorScheme == .dark ? Color(hex: 0x090909) : Color(hex: 0xFFFEFC), in: RoundedRectangle(cornerRadius: small ? 14 : 18))
        .overlay(RoundedRectangle(cornerRadius: small ? 14 : 18).stroke(Color.red60, lineWidth: small ? 3.33 : 4.33))
      LinearGradient(colors: [colorScheme == .dark ? .white.opacity(0.6) : .black, .clear], startPoint: .top, endPoint: .bottom)
        .frame(width: 8, height: small ? 16 : 24)
    }
  }
}

struct RnbwStakingScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = StakingStore()
  @State private var amount = ""
  @State private var processing = false
  @State private var error: String?
  @State private var completed = false

  private var asset: WalletAsset? { model.userAssets?.first { $0.chainId == StakingStore.chainID && $0.address.lowercased() == StakingStore.token } }
  private var parsedAmount: Decimal? { Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) }
  private var available: Bool { TransferNetwork.broadcasting(chainId: StakingStore.chainID) != nil && model.account?.isReadOnly == false }
  private var canStake: Bool {
    guard let value = parsedAmount, let balance = asset?.amount else { return false }
    return available && value >= 1 && value <= balance && AmountFormatting.decimalPlaces(value) <= 18 && !processing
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
      RainbowCoinIcon(icon: StakingStore.iconURL, symbol: "RNBW", size: 80)
      TextField("0", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.center)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 44)).accessibilityLabel("RNBW amount")
      if let asset { RText("Available: \(asset.balanceDisplay)", .body17, token: .labelTertiary) }
      RText(L.t("rnbw_staking.deposit.minimum_amount"), .caption13, token: .labelTertiary)
      Spacer()
      if let error { RText(error, .caption13, color: RColor.negative, align: .center) }
      if completed {
        Button(L.t("button.done")) { dismiss() }.frame(maxWidth: .infinity).frame(height: 48)
      } else if !available {
        RText("Staking is unavailable on this network", .body17, token: .labelTertiary, align: .center)
      } else {
        RText(L.t(processing ? "rnbw_staking.deposit.confirm_button_loading" : "rnbw_staking.deposit.confirm_button"), .heading22, weight: .heavy, color: RColor.RnbwButton.text[0])
          .frame(maxWidth: .infinity).frame(height: 48).modifier(RnbwPrimaryButtonSurface(fillOpacity: canStake ? 1 : 0.4))
          .contentShape(Capsule()).onLongPressGesture(minimumDuration: 1) { if canStake { Task { await submit() } } }
          .accessibilityAddTraits(.isButton)
      }
    }.padding(.horizontal, 20).padding(.bottom, 20)
      .background((colorScheme == .dark ? Color(hex: 0x090909) : .white).ignoresSafeArea())
  }

  @MainActor private func submit() async {
    guard canStake, let address = model.account?.address, let value = parsedAmount else { return }
    processing = true
    error = nil
    defer { processing = false }
    do { try await store.stake(amount: value, address: address); completed = true }
    catch { self.error = error.localizedDescription }
  }
}

struct RnbwUnstakeSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var store = StakingStore()
  @State private var confirmed = false
  @State private var processing = false
  @State private var error: String?
  @State private var completed = false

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
                RText(AmountFormatting.plainString(values.balance), .heading44, weight: .heavy)
                RText(AmountFormatting.nativeDisplay(Decimal(string: position.stakedValueInCurrency) ?? 0), .body17, weight: .bold, token: .labelTertiary)
              }
            }.padding(.top, 44)
            VStack(spacing: 0) {
              row(L.t("rnbw_staking.unstake_sheet.exit_fee"), "\(fee)%")
              row(L.t("rnbw_staking.unstake_sheet.receive"), "\(AmountFormatting.plainString(values.receive)) RNBW")
              row(L.t("rnbw_staking.unstake_sheet.total_return"), "\(values.netReturn > 0 ? "+" : "")\(AmountFormatting.plainString(values.netReturn)) RNBW", color: values.netReturn > 0 ? RColor.positive : RColor.negative)
            }.padding(.horizontal, 16).padding(.top, 48)
            if let error { RText(error, .caption13, color: RColor.negative).padding(.top, 12) }
            if completed {
              Button(L.t("button.done")) { dismiss() }.frame(height: 48).padding(.top, 32)
            } else if TransferNetwork.broadcasting(chainId: StakingStore.chainID) == nil || model.account?.isReadOnly != false {
              RText("Unstaking is unavailable on this network", .body17, token: .labelTertiary).padding(.top, 32)
            } else {
              RText(L.t(processing ? "rnbw_staking.unstake_sheet.unstaking" : "rnbw_staking.unstake_sheet.hold_to_unstake"), .heading22, weight: .heavy, color: RColor.RnbwButton.text[0])
                .frame(maxWidth: .infinity).frame(height: 48).modifier(RnbwPrimaryButtonSurface())
                .contentShape(Capsule()).onLongPressGesture(minimumDuration: 1) { if !processing && position.hasPosition { Task { await submit() } } }
                .accessibilityAddTraits(.isButton).padding(.top, 32)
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
  }

  private func row(_ label: String, _ value: String, color: Color = RColor.label) -> some View {
    HStack { RText(label, .body17, weight: .semibold, token: .labelTertiary); Spacer(); RText(value, .body17, weight: .bold, color: color) }
      .frame(height: 44).overlay(alignment: .top) { RColor.separatorSecondary.frame(height: 1) }
  }
  private func load() async { if let address = model.account?.address { await store.load(address: address) } }
  @MainActor private func submit() async {
    guard !processing, let address = model.account?.address else { return }
    processing = true
    error = nil
    defer { processing = false }
    do { try await store.unstake(address: address); completed = true }
    catch { self.error = error.localizedDescription }
  }
}
