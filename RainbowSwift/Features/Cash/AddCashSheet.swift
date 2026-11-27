// Port of src/features/cash/screens/add-cash-sheet/AddCashSheet.tsx
// Add cash: authentication gate, amount presets or keypad, funding row, hold to add, order states.
import SwiftUI

struct AddCashSheet: View {
  let walletAddress: String
  let walletService: WalletService
  @Binding var keypad: Bool
  let safeAreaInsets: EdgeInsets
  let addCashRate: Decimal
  let onAddCard: () -> Void
  let onRecover: () -> Void
  let onPaymentMethods: () -> Void
  let onClose: () -> Void
  @Environment(ActivityStore.self) private var activity
  @Environment(AppModel.self) private var app
  @Environment(\.rainbowAccentColor) private var accent
  @Environment(\.colorScheme) private var colorScheme
  @State private var accounts = CashAccountStore.shared
  @State private var orders = CashBuyOrderStore.shared
  @State private var amount = "50"
  @State private var authenticated = false
  @State private var loading = false
  @State private var showLinkWallet = false
  @State private var errorTitle = ""
  @State private var errorMessage = ""
  @State private var showError = false

  private let presets = [10, 25, 50, 100, 1000]
  var body: some View {
    VStack(spacing: 0) {
      if keypad {
        Capsule().fill(colorScheme == .dark ? Color(red: 245 / 255, green: 248 / 255, blue: 1).opacity(0.3) : Color(red: 59 / 255, green: 66 / 255, blue: 83 / 255).opacity(0.3))
          .frame(width: 36, height: 5).padding(.top, safeAreaInsets.top + 8).padding(.bottom, 8)
      }
      if !authenticated {
        authentication
      } else {
        HStack {
          accountAvatar
          Spacer()
          RText(L.t("cash.add_cash"), .heading22, weight: .heavy)
          Spacer()
          Color.clear.frame(width: 36, height: 36)
        }.padding(.horizontal, 24).padding(.top, keypad ? 8 : 28)
        if keypad { keypadContent } else { presetContent }
        orderContent
      }
    }
    .frame(maxWidth: .infinity, maxHeight: keypad ? .infinity : nil, alignment: .top)
    .alert(errorTitle, isPresented: $showError) { Button("OK", role: .cancel) {} } message: { Text(errorMessage) }
    .alert(L.t("cash.add_wallet.title"), isPresented: $showLinkWallet) {
      Button(L.t("cash.add_wallet.cancel"), role: .cancel) {}
      Button(L.t("cash.add_wallet.confirm")) { Task { await linkWalletAndSubmit() } }
    } message: { Text(L.t("cash.add_wallet.description", ["address": walletAddress])) }
    .task {
      if accounts.cachedAccessToken != nil { await authenticate() }
      while !Task.isCancelled {
        if case .polling(let spec) = orders.state {
          await orders.resume(activity: activity)
          if case .success = orders.state { onClose(); return }
          if case .failed(let rejected) = orders.state {
            presentError("cash.add_cash_screen.buy_error_title", rejected ? "cash.add_cash_screen.payment_rejected" : "cash.add_cash_screen.buy_error_generic")
          }
          let interval: Duration = Date().timeIntervalSince(spec.submittedAt) < 300 ? .seconds(2) : .seconds(15)
          try? await Task.sleep(for: interval)
        } else { try? await Task.sleep(for: .seconds(1)) }
      }
    }
  }
  private var authentication: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 48) {
        RText("􀟖", .heading44, weight: .heavy, token: .blue).frame(height: 64)
        VStack(alignment: .leading, spacing: 24) {
          RText(L.t("cash.add_cash_screen.reauth_title"), .heading26, weight: .heavy)
          RText(L.t("cash.add_cash_screen.reauth_description"), .body17, weight: .bold, token: .labelQuaternary)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 32).padding(.top, 52)
      VStack(spacing: 12) {
        Button { Task { await authenticate() } } label: {
          RText(L.t("cash.add_cash_screen.reauth_continue"), .heading22, weight: .heavy, token: .white)
            .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue, in: Capsule())
        }.disabled(loading).opacity(loading ? 0.5 : 1).accessibilityIdentifier("cash-reauth-continue")
        Button(action: onRecover) {
          RText(L.t("cash.add_cash_screen.reauth_recover_lost_passkey"), .body17, weight: .bold, color: RColor.blue)
            .frame(maxWidth: .infinity).frame(height: 48)
        }.disabled(loading).accessibilityIdentifier("cash-reauth-recover-lost-passkey")
      }.padding(.horizontal, 20).padding(.top, 44).padding(.bottom, 16)
    }
  }
  private func authenticate() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    do {
      let token = try await CashAuthentication.shared.accessToken()
      switch orders.state {
      case .paused, .probing, .submitting, .polling, .authRequired: await orders.resume(activity: activity)
      default: accounts.setCards(try await CashRampClient().cards(token: token))
      }
      authenticated = true
    } catch {
      presentError("cash.add_cash_screen.reauth_error_title", "cash.add_cash_screen.reauth_error_description")
    }
  }
  private var presetContent: some View {
    VStack(spacing: 0) {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
        ForEach(presets, id: \.self) { preset in
          Button { amount = String(preset) } label: {
            RText(preset == 1000 ? "$1k" : "$\(preset)", .heading22, weight: .heavy)
              .frame(maxWidth: .infinity).frame(height: 56)
              .background(RColor.cashAmountChip, in: RoundedRectangle(cornerRadius: 20))
              .overlay(RoundedRectangle(cornerRadius: 20).stroke(amount == String(preset) ? (accent?.color ?? RColor.blue) : .clear, lineWidth: 11 / 3))
          }.accessibilityIdentifier("cash-deposit-add-cash-amount-\(preset)")
        }
        Button { amount = "0"; keypad = true } label: {
          RText("􀍠", .heading22, weight: .heavy)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(RColor.cashAmountChip, in: RoundedRectangle(cornerRadius: 20))
        }.accessibilityIdentifier("cash-deposit-add-cash-amount-more")
      }.padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
      fundingRow
      action.padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 28)
    }
  }
  private var keypadContent: some View {
    VStack(spacing: 0) {
      VStack {
        Text("$" + formattedAmount)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 76))
          .foregroundStyle(RColor.label)
          .lineLimit(1).minimumScaleFactor(0.1)
          .padding(.horizontal, 32)
          .accessibilityIdentifier("cash-deposit-add-cash-amount-display")
      }
      .padding(.top, 20)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("cash-deposit-add-cash-amount-display-container")
      fundingRow
      NumberPad(style: .standard) { key in
        switch key {
        case .digit(let digit): input(String(digit))
        case .decimal: input(".")
        case .backspace: input("backspace")
        }
      }.padding(.top, 24).padding(.bottom, 8)
      action.padding(.horizontal, min(34, max(24, screenCornerRadius - 32)))
      HStack(spacing: 4) {
        RText(L.t("cash.add_cash_screen.money_is_added_in"), .caption13, weight: .semibold, token: .labelQuaternary)
        RainbowCoinIcon(icon: URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png"), symbol: "USDC", size: 12)
        RText(L.t("cash.add_cash_screen.usdc"), .caption13, weight: .semibold, token: .labelTertiary)
      }.padding(.top, 24).padding(.bottom, safeAreaInsets.bottom)
    }.frame(maxHeight: .infinity)
  }
  private var fundingRow: some View {
    Group {
      if let card = accounts.selectedCard {
        VStack(spacing: 0) {
          RColor.separatorTertiary.frame(height: 1).padding(.horizontal, 28).padding(.top, 12)
          HStack {
          Button(action: onPaymentMethods) {
            HStack(spacing: 8) {
              Image("VisaBadge").resizable().scaledToFit().frame(width: 21, height: 7)
                .frame(width: 32, height: 22).background(RColor.cashVisaBadge, in: RoundedRectangle(cornerRadius: 7))
              HStack(spacing: 2) {
                RText("Visa", .sub15, weight: .bold)
                RText("*" + card.lastFourDigits, .sub15, weight: .semibold, token: .labelQuaternary)
                RText("􀆏", .caption13, weight: .semibold, token: .labelQuaternary, align: .center).frame(width: 14).padding(.leading, 4)
              }
            }
          }.accessibilityIdentifier("cash-deposit-add-cash-add-from")
          Spacer()
          if let number = Decimal(string: amount), number >= 5 {
            HStack(spacing: 4) {
              RText(L.t("cash.add_cash_screen.receive"), .sub15, weight: .semibold, token: .labelQuaternary)
              RText("~" + formattedUSD(number * addCashRate), .sub15, weight: .bold, token: .labelTertiary)
            }
          } else if keypad {
            RText("\(L.t("cash.add_cash_screen.minimum")) $5", .sub15, weight: .semibold, token: .labelQuaternary).opacity(0.7)
          }
          }.padding(.horizontal, 28).padding(.top, 20)
        }
      } else {
        HStack(spacing: 3) {
          RText("􀍰", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .heavy), token: .labelQuinary, align: .center).frame(width: 24, height: 10)
          RText(L.t("cash.add_cash_screen.add_a_card_to_continue"), .sub15, weight: .bold, token: .labelQuaternary)
        }.padding(.leading, 10).padding(.trailing, 14).frame(height: 36)
          .overlay(Capsule().stroke(RColor.separator, lineWidth: 1))
          .padding(.top, 16).padding(.bottom, 4)
      }
    }
  }
  private var action: some View {
    Group {
      if accounts.selectedCard == nil {
        Button(action: onAddCard) {
          RText(L.t("cash.add_cash_screen.add_debit_card"), .heading22, weight: .heavy).frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue, in: Capsule())
        }.accessibilityIdentifier("cash-deposit-add-cash-add-card")
      } else {
        HStack(spacing: 8) {
          RText(L.t(validAmount ? "cash.add_cash_screen.hold_to_add" : "cash.add_cash_screen.enter_amount"), .heading22, weight: .heavy, token: validAmount ? .label : .labelTertiary)
        }
        .frame(maxWidth: .infinity).frame(height: 48).background(validAmount ? (accent?.color ?? RColor.blue) : (accent?.color ?? RColor.blue).opacity(0.1), in: Capsule())
        .contentShape(Capsule()).onLongPressGesture(minimumDuration: 0.5) { if validAmount && !loading { Task { await prepareOrder() } } }
        .accessibilityAddTraits(.isButton).accessibilityIdentifier("cash-deposit-add-cash-hold-to-add")
      }
    }
  }
  private var accountAvatar: some View {
    Group {
      if let account = app.account {
        if let url = account.avatarURL {
          AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
        } else {
          Text(account.emoji).font(.system(size: 16, weight: .heavy))
            .frame(width: 36, height: 36).background(account.accentColor, in: Circle())
        }
      }
    }.frame(width: 36, height: 36)
  }
  private var formattedAmount: String {
    var parts = amount.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
    if parts[0].count > 3 {
      parts[0].insert(",", at: parts[0].index(parts[0].endIndex, offsetBy: -3))
    }
    return parts.joined(separator: ".")
  }
  private func formattedUSD(_ value: Decimal) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.currencyCode = "USD"
    formatter.locale = Locale(identifier: "en_US")
    return formatter.string(from: NSDecimalNumber(decimal: value)) ?? ""
  }
  private var validAmount: Bool { guard let value = Decimal(string: amount) else { return false }; return value >= 5 && value <= Decimal(string: "9999.99")! }
  private func input(_ key: String) {
    if key == "backspace" { if !amount.isEmpty { amount.removeLast() }; if amount.isEmpty { amount = "0" }; return }
    if key == "." && amount.contains(".") { return }
    let value = amount == "0" && key != "." ? key : amount + key
    let parts = value.split(separator: ".", omittingEmptySubsequences: false)
    if parts.count <= 2 && (parts.count == 1 || parts[1].count <= 2), let number = Decimal(string: value), number <= Decimal(string: "9999.99")! { amount = value }
  }
  private func prepareOrder() async {
    guard accounts.selectedCard != nil else { return }
    loading = true
    defer { loading = false }
    do {
      let link = CashWalletLink(walletService: walletService)
      if try await link.isLinked(address: walletAddress) { await submit() }
      else { showLinkWallet = true }
    } catch { presentError("cash.add_cash_screen.wallet_check_error_title", "cash.add_cash_screen.wallet_check_error_generic") }
  }
  private func linkWalletAndSubmit() async {
    loading = true
    defer { loading = false }
    do { try await CashWalletLink(walletService: walletService).link(address: walletAddress); await submit() }
    catch { presentError("cash.add_wallet.error_title", "cash.add_wallet.error_description") }
  }
  private func submit() async {
    guard let card = accounts.selectedCard, validAmount else { return }
    await orders.submit(cardID: card.id, amount: amount, address: walletAddress, activity: activity)
    if case .failed = orders.state { presentError("cash.add_cash_screen.buy_error_title", "cash.add_cash_screen.buy_error_generic") }
  }
  private var orderContent: some View {
    Group {
      switch orders.state {
      case .submitting, .probing, .polling:
        VStack(spacing: 16) { ProgressView(); Text(L.t("cash.add_cash_screen.pending_title")); Text(L.t("cash.add_cash_screen.pending_description")) }.padding(24)
      case .paused:
        VStack(spacing: 16) {
          Text(L.t("cash.add_cash_screen.paused_title")); Text(L.t("cash.add_cash_screen.paused_description"))
          Button(L.t("cash.add_cash_screen.check_again")) { Task { await orders.resume(activity: activity) } }
        }.padding(24)
      case .authRequired:
        Button(L.t("cash.add_cash_screen.reauth_continue")) { authenticated = false }.padding(24)
      case .notPlaced:
        Text(L.t("cash.add_cash_screen.not_placed_description")).padding(24)
      default: EmptyView()
      }
    }
  }
  private func presentError(_ title: String, _ message: String) {
    errorTitle = L.t(title); errorMessage = L.t(message); showError = true
  }
}
