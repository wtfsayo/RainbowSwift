// Port of src/features/cash/screens/add-cash-sheet/AddCashSheet.tsx
// Add cash: authentication gate, amount presets or keypad, funding row, hold to add, order states.
import SwiftUI
import UIKit
import CoreImage

struct AddCashSheet: View {
  let walletAddress: String
  let walletService: WalletService
  @Binding var keypad: Bool
  @Binding var processing: Bool
  @Binding var keypadPresented: Bool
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
  @State private var authError = false
  @State private var recoveredSubmission: Date?
  @State private var showPending = false
  @State private var holdProgress = false

  private let presets = [10, 25, 50, 100, 1000]
  private var activeSpec: CashBuyOrderStore.Spec? {
    switch orders.state {
    case .submitting(let spec), .probing(let spec), .polling(let spec), .paused(let spec), .authRequired(let spec): return spec
    default: return nil
    }
  }
  private var isProcessing: Bool {
    if loading { return true }
    switch orders.state {
    case .submitting, .probing, .polling: return true
    default: return false
    }
  }
  private var resumeOrder: Bool { activeSpec != nil }
  private var showsKeypad: Bool {
    guard keypad, authenticated, !(showPending && isProcessing) else { return false }
    if case .paused = orders.state { return false }
    return true
  }
  private var orderPhase: String {
    switch orders.state {
    case .authRequired: return "auth"
    case .notPlaced: return "notPlaced"
    case .success: return "success"
    case .failed: return "failed"
    default: return "other"
    }
  }
  var body: some View {
    VStack(spacing: 0) {
      if !authenticated {
        authentication
      } else if case .paused = orders.state {
        pausedContent
      } else if showPending && isProcessing {
        pendingContent
      } else {
        if keypad {
          Capsule().fill(colorScheme == .dark ? Color(red: 245 / 255, green: 248 / 255, blue: 1).opacity(0.3) : Color(red: 59 / 255, green: 66 / 255, blue: 83 / 255).opacity(0.3))
            .frame(width: 36, height: 5).padding(.top, safeAreaInsets.top + 8).padding(.bottom, 8)
        }
        HStack {
          accountAvatar
          Spacer()
          RText(L.t("cash.add_cash"), .heading22, weight: .heavy)
          Spacer()
          Color.clear.frame(width: 36, height: 36)
        }.padding(.horizontal, 24).padding(.top, keypad ? 8 : 28)
        if keypad { keypadContent } else { presetContent }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: showsKeypad ? .infinity : nil, alignment: .top)
    .onChange(of: showsKeypad, initial: true) { _, value in keypadPresented = value }
    .onChange(of: loading) { _, value in processing = value }
    .onChange(of: orderPhase) { _, phase in
      switch phase {
      case "auth": authenticated = false
      case "notPlaced":
        presentError("cash.add_cash_screen.not_placed_title", "cash.add_cash_screen.not_placed_description")
      case "success": onClose()
      case "failed":
        if case .failed(let rejected) = orders.state {
          presentError("cash.add_cash_screen.buy_error_title", rejected ? "cash.add_cash_screen.payment_rejected" : "cash.add_cash_screen.buy_error_generic")
        }
      default: break
      }
      if (phase == "failed" || phase == "notPlaced"), !loading, accounts.selectedCard == nil {
        Task {
          do {
            let token = try await CashAuthentication.shared.accessToken()
            accounts.setCards(try await CashRampClient().cards(token: token))
          } catch { authenticated = false; authError = true }
        }
      }
    }
    .alert(errorTitle, isPresented: $showError) { Button("OK", role: .cancel) {} } message: { Text(errorMessage) }
    .alert(L.t("cash.add_wallet.title"), isPresented: $showLinkWallet) {
      Button(L.t("cash.add_wallet.cancel"), role: .cancel) {}
      Button(L.t("cash.add_wallet.confirm")) { Task { await linkWalletAndSubmit() } }
    } message: { Text(L.t("cash.add_wallet.description", ["address": walletAddress])) }
    .task {
      recoveredSubmission = activeSpec?.submittedAt
      if accounts.cachedAccessToken != nil { await authenticate() }
      var nextPoll = Date.distantPast
      while !Task.isCancelled {
        let delay = (RemoteConfigStore.shared.value("cash_pending_view_delay_ms") as? NSNumber)?.doubleValue ?? 30000
        showPending = activeSpec.map { Date().timeIntervalSince($0.submittedAt) * 1000 >= delay } ?? false
        if authenticated, case .polling(let spec) = orders.state, Date() >= nextPoll {
          await orders.resume(activity: activity)
          nextPoll = Date().addingTimeInterval(Date().timeIntervalSince(spec.submittedAt) < 300 ? 2 : 15)
        }
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }
  private var authentication: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 48) {
        RText("􀟖", .heading44, weight: .heavy, token: .blue).frame(height: 64)
        VStack(alignment: .leading, spacing: 24) {
          RText(L.t(authError ? "cash.add_cash_screen.reauth_error_title" : resumeOrder ? "cash.add_cash_screen.reauth_order_title" : "cash.add_cash_screen.reauth_title"), .heading26, weight: .heavy)
          RText(L.t(authError ? (resumeOrder ? "cash.add_cash_screen.reauth_order_error_description" : "cash.add_cash_screen.reauth_error_description") : resumeOrder ? "cash.add_cash_screen.reauth_order_description" : "cash.add_cash_screen.reauth_description"), .body17, weight: .bold, token: .labelQuaternary)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 32).padding(.top, 52)
      VStack(spacing: 12) {
        Button { Task { await authenticate() } } label: {
          RText(L.t(authError ? "cash.add_cash_screen.reauth_try_again" : "cash.add_cash_screen.reauth_continue"), .heading22, weight: .heavy, token: .white)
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
      case .paused, .probing, .submitting, .polling, .authRequired:
        await orders.resume(activity: activity)
        switch orders.state {
        case .failed, .notPlaced:
          if accounts.selectedCard == nil { accounts.setCards(try await CashRampClient().cards(token: token)) }
        default: break
        }
      default: accounts.setCards(try await CashRampClient().cards(token: token))
      }
      if case .authRequired = orders.state { authError = true; authenticated = false }
      else { authError = false; authenticated = true }
    } catch {
      authError = true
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
      }.disabled(isProcessing).padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
      fundingRow
      action.padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 28)
    }
  }
  private var keypadContent: some View {
    VStack(spacing: 0) {
      VStack {
        CashAnimatedNumber(value: "$" + formattedAmount, rollMode: .none)
          .frame(height: 108)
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
      }.disabled(isProcessing).padding(.top, 24).padding(.bottom, 8)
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
          }.disabled(isProcessing).accessibilityIdentifier("cash-deposit-add-cash-add-from")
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
        }.disabled(isProcessing).accessibilityIdentifier("cash-deposit-add-cash-add-card")
      } else {
        ZStack {
          GeometryReader { geometry in
            Capsule().fill((accent?.color ?? RColor.blue).opacity(0.3))
              .frame(width: holdProgress ? geometry.size.width : 0, alignment: .leading)
              .frame(maxWidth: .infinity, alignment: .leading)
          }.clipShape(Capsule())
          RText(isProcessing ? L.t("cash.add_cash_screen.adding_cash") : validAmount ? "􀎽  " + L.t("cash.add_cash_screen.hold_to_add") : L.t("cash.add_cash_screen.enter_amount"), .heading22, weight: .heavy, token: validAmount ? .label : .labelTertiary)
        }
        .frame(maxWidth: .infinity).frame(height: 48).background(validAmount ? (accent?.color ?? RColor.blue) : (accent?.color ?? RColor.blue).opacity(0.1), in: Capsule())
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: 0.5, pressing: { pressing in
          withAnimation(pressing ? .linear(duration: 0.5) : .easeOut(duration: 0.15)) { holdProgress = pressing && validAmount && !isProcessing }
        }, perform: { if validAmount && !isProcessing { Task { await prepareOrder() } } })
        .allowsHitTesting(validAmount && !isProcessing)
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
  }
  private var pendingContent: some View {
    let probing: Bool = {
      if case .probing = orders.state { return true }
      if case .submitting = orders.state { return activeSpec?.submittedAt == recoveredSubmission }
      return false
    }()
    let placed = recoveredSubmission != nil && activeSpec?.submittedAt == recoveredSubmission && orders.paymentSettled
    return VStack(spacing: 0) {
      accountAvatar.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 28)
      VStack(spacing: 23) {
        ZStack {
          ProgressView().tint(RColor.blue).scaleEffect(2)
          RText("$", .heading26, weight: .black, token: .white).frame(width: 52, height: 52).background(RColor.blue, in: Circle()).rotationEffect(.degrees(-4.7))
        }.frame(width: 64, height: 64)
        if !probing {
          VStack(spacing: 20) {
            RText(L.t(placed ? "cash.add_cash_screen.placed_title" : "cash.add_cash_screen.pending_title"), .heading26, weight: .heavy, align: .center)
            RText(L.t(placed ? "cash.add_cash_screen.placed_description" : "cash.add_cash_screen.pending_description"), .body17, weight: .bold, token: .labelQuaternary, align: .center)
          }
        }
      }.padding(.horizontal, 40).padding(.top, 44)
      supportButton.padding(.vertical, 44)
    }
  }
  private var pausedContent: some View {
    VStack(alignment: .leading, spacing: 0) {
      accountAvatar.padding(.horizontal, 24).padding(.top, 28)
      VStack(alignment: .leading, spacing: 24) {
        RText("􀇾", .heading44, weight: .heavy, color: RColor.Legacy.orange)
        RText(L.t("cash.add_cash_screen.paused_title"), .heading26, weight: .heavy)
        RText(L.t("cash.add_cash_screen.paused_description"), .body17, weight: .bold, token: .labelQuaternary)
      }.padding(.horizontal, 32).padding(.top, 44)
      VStack(spacing: 24) {
        Button { authenticated = false; Task { await authenticate() } } label: {
          RText(L.t("cash.add_cash_screen.check_again"), .heading22, weight: .heavy, token: .white)
            .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue, in: Capsule())
        }.accessibilityIdentifier("cash-deposit-add-cash-check-again")
        supportButton
      }.padding(.horizontal, 20).padding(.top, 44).padding(.bottom, 16)
    }
  }
  private var supportButton: some View {
    Button {
      if let url = URL(string: "https://rainbow.me/support") { UIApplication.shared.open(url) }
    } label: {
      RText(L.t("cash.add_cash_screen.contact_support"), .body17, weight: .heavy, token: .blue).frame(maxWidth: .infinity)
    }.accessibilityIdentifier("cash-deposit-add-cash-contact-support")
  }
  private func presentError(_ title: String, _ message: String) {
    errorTitle = L.t(title); errorMessage = L.t(message); showError = true
  }
}

// Port of SkiaAnimatedNumber.tsx:82-87, 149-199, 301-814 and AmountDisplay.tsx:32-45.
private struct CashAnimatedNumber: UIViewRepresentable {
  enum RollMode { case consistent, nearest, none }
  let value: String
  let rollMode: RollMode

  func makeUIView(context: Context) -> CashNumberCanvas {
    CashNumberCanvas(value: value, rollMode: rollMode)
  }

  func updateUIView(_ view: CashNumberCanvas, context: Context) {
    view.foregroundColor = UIColor(RColor.label)
    view.setValue(value, immediate: AppEnvironment.isTest)
  }
}

private final class CashNumberCanvas: UIView {
  private struct CharacterState {
    var key: String
    var character: String
    var digit: Bool
    var x: CGFloat
    var width: CGFloat
    var opacity: CGFloat = 1
    var scale: CGFloat = 1
    var offset: CGFloat = 0
  }
  private struct Transition {
    var from: CharacterState
    var to: CharacterState
  }

  private let rollMode: CashAnimatedNumber.RollMode
  private let font = UIFont(name: RainbowWeight.heavy.rawValue, size: 76) ?? .systemFont(ofSize: 76, weight: .heavy)
  private let imageContext = CIContext()
  private var value: String
  private var current: [CharacterState] = []
  private var transitions: [Transition] = []
  private var fromWidth: CGFloat = 0
  private var targetWidth: CGFloat = 0
  private var fromFitWidth: CGFloat = 0
  private var started: CFTimeInterval = 0
  private var displayLink: CADisplayLink?
  private let edgeMask = CAGradientLayer()
  var foregroundColor = UIColor.label { didSet { setNeedsDisplay() } }

  init(value: String, rollMode: CashAnimatedNumber.RollMode) {
    self.value = value
    self.rollMode = rollMode
    super.init(frame: .zero)
    isOpaque = false
    isAccessibilityElement = true
    accessibilityLabel = value
    edgeMask.colors = [UIColor.clear.cgColor, UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor]
    edgeMask.locations = [0, 0.1375, 0.8625, 1]
    layer.mask = edgeMask
    current = layout(value)
    targetWidth = totalWidth(current)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func layoutSubviews() {
    super.layoutSubviews()
    edgeMask.frame = bounds
    setNeedsDisplay()
  }

  private func layout(_ value: String) -> [CharacterState] {
    let characters = Array(value)
    var counts: [String: Int] = [:]
    var digits = 0
    var x: CGFloat = 0
    return characters.enumerated().map { index, char in
      let text = String(char)
      let digit = char.asciiValue.map { $0 >= 48 && $0 <= 57 } ?? false
      let key: String
      if digit {
        key = rollMode == .none ? "digit-\(digits)-\(text)" : "digit-\(digits)"
        digits += 1
      } else if char == "." || char == "," || (index != 0 && index != characters.count - 1) {
        let type = char == "." || char == "," ? "separator" : "unknown"
        let count = counts[text, default: 0]
        counts[text] = count + 1
        key = "\(type)-\(text)-\(count)"
      } else {
        key = "\(index == 0 ? "prefix" : "suffix")-\(text)"
      }
      let width = (text as NSString).size(withAttributes: [.font: font]).width
      let state = CharacterState(key: key, character: text, digit: digit, x: x, width: width,
                                 offset: digit ? -CGFloat(Int(text) ?? 0) * font.lineHeight : 0)
      x += width
      return state
    }
  }

  private func totalWidth(_ states: [CharacterState]) -> CGFloat {
    states.last.map { $0.x + $0.width } ?? 0
  }

  private func progress(at time: CFTimeInterval) -> CGFloat {
    guard displayLink != nil else { return 1 }
    let t = max(0, time - started)
    // Reanimated softerSpringConfig: mass 1.2, damping 50, stiffness 400.
    let root = sqrt(50.0 * 50.0 - 4.0 * 1.2 * 400.0)
    let r1 = (-50.0 + root) / 2.4
    let r2 = (-50.0 - root) / 2.4
    return CGFloat(1 - (r2 * exp(r1 * t) - r1 * exp(r2 * t)) / (r2 - r1))
  }

  private func interpolated(_ transition: Transition, _ p: CGFloat) -> CharacterState {
    let a = transition.from
    let b = transition.to
    var state = b
    state.x = a.x + (b.x - a.x) * p
    state.width = a.width + (b.width - a.width) * p
    state.opacity = a.opacity + (b.opacity - a.opacity) * p
    state.scale = a.scale + (b.scale - a.scale) * p
    state.offset = a.offset + (b.offset - a.offset) * p
    return state
  }

  func setValue(_ newValue: String, immediate: Bool) {
    guard newValue != value else { return }
    let p = progress(at: CACurrentMediaTime())
    let previous = transitions.isEmpty ? current : transitions.map { interpolated($0, p) }.filter { $0.opacity >= 0.01 }
    let previousWidth = transitions.isEmpty ? targetWidth : fromWidth + (targetWidth - fromWidth) * p
    let available = max(0, bounds.width - 64)
    let previousFit = transitions.isEmpty ? max(available, previousWidth) :
      max(available, previousWidth, fromFitWidth + (max(available, targetWidth) - fromFitWidth) * p)
    value = newValue
    accessibilityLabel = newValue
    current = layout(newValue)
    targetWidth = totalWidth(current)
    displayLink?.invalidate()
    displayLink = nil
    guard !immediate else {
      transitions = []
      setNeedsDisplay()
      return
    }
    let old = Dictionary(previous.map { ($0.key, $0) }, uniquingKeysWith: { _, last in last })
    let newKeys = Set(current.map(\.key))
    var next: [Transition] = current.map { target in
      var target = target
      if let source = old[target.key] {
        if target.digit && rollMode == .nearest {
          let distance = (-target.offset + source.offset) / font.lineHeight
          var delta = distance.truncatingRemainder(dividingBy: 10)
          if abs(delta) > 5 { delta += delta > 0 ? -10 : 10 }
          target.offset = source.offset - delta * font.lineHeight
        }
        return Transition(from: source, to: target)
      }
      var source = target
      source.opacity = 0
      source.scale = 0.8
      return Transition(from: source, to: target)
    }
    let removedDigits = previous.filter { $0.digit && !newKeys.contains($0.key) }.count
    let dissolve = previous.count - current.count > 2 && removedDigits > 2
    for source in previous where !newKeys.contains(source.key) {
      var target = source
      target.opacity = 0
      target.scale = 0.8
      if !dissolve {
        if let anchor = next.first(where: { old[$0.to.key].map { $0.x > source.x } ?? false }) {
          target.x += anchor.to.x - anchor.from.x
        } else if let anchor = next.filter({ old[$0.to.key].map { $0.x < source.x } ?? false }).max(by: { $0.from.x < $1.from.x }) {
          target.x += anchor.to.x - anchor.from.x + anchor.to.width - anchor.from.width
        }
      }
      next.append(Transition(from: source, to: target))
    }
    transitions = next
    fromWidth = previousWidth
    fromFitWidth = previousFit
    started = CACurrentMediaTime()
    let link = CADisplayLink(target: self, selector: #selector(tick))
    displayLink = link
    link.add(to: .main, forMode: .common)
    setNeedsDisplay()
  }

  @objc private func tick() {
    if progress(at: CACurrentMediaTime()) >= 0.999 {
      displayLink?.invalidate()
      displayLink = nil
      transitions = []
    }
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    let p = progress(at: CACurrentMediaTime())
    let states = transitions.isEmpty ? current : transitions.map { interpolated($0, p) }
    let width = transitions.isEmpty ? targetWidth : fromWidth + (targetWidth - fromWidth) * p
    let available = max(0, bounds.width - 64)
    let fitWidth = transitions.isEmpty ? max(available, width) :
      max(available, width, fromFitWidth + (max(available, targetWidth) - fromFitWidth) * p)
    let fit = fitWidth > 0 ? available / fitWidth : 1
    context.translateBy(x: 32 + (available - width * fit) / 2, y: bounds.height * (1 - fit) / 2)
    context.scaleBy(x: fit, y: fit)
    let y = (bounds.height - font.lineHeight) / 2
    for state in states where state.opacity >= 0.01 {
      context.saveGState()
      context.translateBy(x: state.x + (1 - state.scale) * state.width / 2,
                          y: y + (1 - state.scale) * font.lineHeight / 2)
      context.scaleBy(x: state.scale, y: state.scale)
      context.setAlpha(min(1, max(0, state.opacity)))
      if state.digit && rollMode != .none {
        let top = Int(floor((-y - state.offset) / font.lineHeight))
        let bottom = Int(ceil((bounds.height - y - state.offset) / font.lineHeight))
        for position in top...bottom {
          drawCharacter(String((position % 10 + 10) % 10), at: CGPoint(x: 0, y: state.offset + CGFloat(position) * font.lineHeight), opacity: state.opacity)
        }
      } else {
        drawCharacter(state.character, at: .zero, opacity: state.opacity)
      }
      context.restoreGState()
    }
  }

  private func drawCharacter(_ character: String, at point: CGPoint, opacity: CGFloat) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: foregroundColor]
    let blur = max(0, (1 - opacity) * 7)
    guard blur > 0.01 else {
      (character as NSString).draw(at: point, withAttributes: attributes)
      return
    }
    let size = (character as NSString).size(withAttributes: attributes)
    let outset = ceil(blur * 3)
    let image = UIGraphicsImageRenderer(size: CGSize(width: size.width + outset * 2, height: size.height + outset * 2)).image { _ in
      (character as NSString).draw(at: CGPoint(x: outset, y: outset), withAttributes: attributes)
    }
    guard let input = CIImage(image: image),
          let filter = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: input, kCIInputRadiusKey: blur * image.scale]),
          let output = filter.outputImage,
          let cgImage = imageContext.createCGImage(output, from: input.extent) else { return }
    UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
      .draw(at: CGPoint(x: point.x - outset, y: point.y - outset))
  }
}
