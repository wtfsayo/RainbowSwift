// Port of src/features/cash/screens/cash-deposit-setup/CashDepositSetupScreen.tsx
// Setup: header and progress, phone, OTP, identity, SSN, review, passkey, card, outcome sheets.
import SwiftUI

struct CashDepositSetupScreen: View {
  let reviewDelay: TimeInterval
  let onClose: () -> Void
  let onComplete: () -> Void
  @Environment(\.scenePhase) private var scenePhase
  @State private var setup = CashSetupSession.shared
  @State private var cardLink = CashCardLink()
  @State private var cardNumber = ""
  @State private var expiry = ""
  @State private var cvc = ""
  @State private var zip = ""
  @State private var cardError = false
  @State private var cardBusy = false
  @State private var showDate = false
  @State private var selectedDate = Calendar.current.date(byAdding: .year, value: -18, to: Date()) ?? Date()
  @State private var showCancel = false
  @State private var editingReview = false
  @FocusState private var focusedField: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          RText(title, .heading26, weight: .heavy)
          if let subtitle { RText(subtitle, .body17, weight: .bold, token: .labelSecondary) }
          content
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 24)
      }
      Button(action: advance) {
        ZStack(alignment: .trailing) {
          RText(actionLabel, .title20, weight: .heavy, token: .white).frame(maxWidth: .infinity)
          if setup.busy || cardBusy { ProgressView().tint(.white).padding(.trailing, 16) }
        }.frame(height: 48).background(RColor.blue, in: Capsule())
      }.disabled(!canAdvance || setup.busy || cardBusy).opacity(!canAdvance || setup.busy || cardBusy ? 0.5 : 1)
        .accessibilityIdentifier("cash-setup-next")
    }
    .padding(.horizontal, 24).padding(.top, 24)
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .sheet(isPresented: $showDate) {
      VStack {
        DatePicker(L.t("cash.deposit_setup.identity.date_of_birth"), selection: $selectedDate, in: ...Calendar.current.date(byAdding: .day, value: -1, to: Date())!, displayedComponents: .date)
          .datePickerStyle(.wheel).labelsHidden().accessibilityIdentifier("cash-setup-dob-picker")
        Button("Done") { setup.birthDate = selectedDate; showDate = false }.accessibilityIdentifier("cash-setup-dob-picker-confirm")
      }.presentationDetents([.height(330)])
    }
    .confirmationDialog(L.t("cash.deposit_setup.cancel_sheet.title"), isPresented: $showCancel, titleVisibility: .visible) {
      Button(L.t("cash.deposit_setup.cancel_sheet.continue"), role: .cancel) {}
      Button(L.t("cash.deposit_setup.cancel_sheet.confirm"), role: .destructive) { setup.reset(); onClose() }
    } message: { Text(L.t("cash.deposit_setup.cancel_sheet.description")) }
    .overlay {
      if let notice = noticeBinding.wrappedValue {
        ZStack(alignment: .bottom) {
          Color.black.opacity(0.44).ignoresSafeArea()
          statusSheet(notice)
            .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .overlay(alignment: .top) {
              Capsule().fill(Color.white.opacity(0.3)).frame(width: 36, height: 5).padding(.top, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
        }.accessibilityElement(children: .contain)
          .accessibilityIdentifier(statusContainerID(notice) + "-overlay")
      }
    }
    .onChange(of: setup.notice) { _, notice in
      if notice != nil { focusedField = nil; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    }
    .alert(L.t("cash.deposit_setup.card_details.error_title"), isPresented: $cardError) {
      Button(L.t("cash.deposit_setup.card_details.edit_details"), role: .cancel) {}
    } message: { Text(L.t("cash.deposit_setup.card_details.error_description")) }
    .onChange(of: setup.code) { _, value in
      let digits = String(value.filter(\.isNumber).prefix(6))
      if digits != value { setup.code = digits }
      if digits.count == 6 { Task { await setup.verifyCode() } }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .background { cardNumber = ""; expiry = ""; cvc = ""; zip = "" }
    }
  }
  private var header: some View {
    HStack {
      if canGoBack {
        Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 17, weight: .heavy)).frame(width: 36, height: 36).background(RColor.fillTertiary, in: Circle()) }
          .disabled(setup.busy || setup.kycSubmitted).accessibilityIdentifier("cash-setup-back")
      } else { Color.clear.frame(width: 36, height: 36) }
      Spacer()
      if progress > 0 {
        GeometryReader { geometry in
          ZStack(alignment: .leading) {
            Capsule().fill(RColor.fillTertiary)
            Capsule().fill(RColor.blue).frame(width: geometry.size.width * progress)
          }
        }.frame(width: 96, height: 8)
      }
      Spacer()
      Button { showCancel = true } label: {
        RText(L.t("button.cancel"), .body17, weight: .bold).padding(.horizontal, 12).frame(height: 36).background(RColor.fillTertiary, in: Capsule())
      }
        .disabled(setup.busy || cardBusy).accessibilityIdentifier("cash-setup-cancel")
    }.foregroundStyle(RColor.label).frame(height: 36)
  }
  private var progress: CGFloat {
    switch setup.step {
    case .identity: return 0.2
    case .ssn: return 0.4
    case .review: return 0.6
    case .passkey: return 0.8
    case .allDone, .cardDetails, .cardAdded: return 1
    default: return 0
    }
  }
  private var title: String {
    let key: String
    switch setup.step {
    case .phone: key = setup.restoringAccess ? "phone.restore_access.title" : "phone.title"
    case .confirmPhone: key = "confirm_phone.title"
    case .identity: key = "identity.title"
    case .ssn: key = "ssn.title"
    case .review: key = "review.title"
    case .passkey: key = "passkey.title"
    case .allDone: key = "all_done.title"
    case .cardDetails: key = "card_details.title"
    case .cardAdded: key = "card_added.title"
    }
    return L.t("cash.deposit_setup." + key)
  }
  private var subtitle: String? {
    switch setup.step {
    case .phone: return L.t(setup.restoringAccess ? "cash.deposit_setup.phone.restore_access.subtitle" : "cash.deposit_setup.phone.subtitle")
    case .review: return L.t("cash.deposit_setup.review.subtitle")
    case .passkey: return L.t("cash.deposit_setup.passkey.subtitle")
    case .allDone: return L.t("cash.deposit_setup.all_done.description")
    case .cardAdded: return L.t("cash.deposit_setup.card_added.description")
    default: return nil
    }
  }
  @ViewBuilder private var content: some View {
    switch setup.step {
    case .phone:
      HStack(spacing: 12) {
        RText("+1", .body17, weight: .bold).padding(.horizontal, 16).frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
        CashPhoneInput(digits: $setup.phone, placeholder: L.t("cash.deposit_setup.phone.placeholder")) { setup.notice = nil }
          .padding(.horizontal, 16).frame(height: 45)
          .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
      }
      if setup.notice == .alreadyRegistered { RText(L.t("cash.deposit_setup.phone.already_registered"), .body17, weight: .semibold, token: .red) }
      if setup.notice == .error { RText(L.t("cash.deposit_setup.phone.error"), .body17, weight: .semibold, token: .red) }
    case .confirmPhone:
      field("", text: $setup.code, keyboard: .numberPad, id: "otp-input").textContentType(.oneTimeCode)
      Button(L.t("cash.deposit_setup.confirm_phone.resend_code")) { Task { await setup.resend() } }
        .disabled(setup.busy || Date() < setup.resendAfter).accessibilityIdentifier("cash-setup-resend-code")
      if setup.notice == .error { RText(L.t("cash.deposit_setup.confirm_phone.error"), .body17, weight: .semibold, token: .red) }
    case .identity:
      HStack(spacing: 12) {
        field("cash.deposit_setup.identity.first_name", text: $setup.firstName, id: "cash-setup-first-name-input").textContentType(.givenName)
        field("cash.deposit_setup.identity.last_name", text: $setup.lastName, id: "cash-setup-last-name-input").textContentType(.familyName)
      }
      RText(L.t("cash.deposit_setup.identity.date_of_birth"), .body17, weight: .bold)
      Button { showDate = true } label: {
        Text(setup.birthDate.map { $0.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()) } ?? L.t("cash.deposit_setup.identity.date_of_birth_placeholder"))
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
      }.accessibilityIdentifier("cash-setup-dob-input")
    case .ssn:
      HStack {
        RText("*** **", .body17, weight: .bold)
        TextField("", text: $setup.ssn).keyboardType(.numberPad).accessibilityIdentifier("cash-setup-ssn-input")
          .onChange(of: setup.ssn) { _, value in setup.ssn = String(value.filter(\.isNumber).prefix(4)) }
        Image(systemName: "lock.fill").foregroundStyle(RColor.blue)
      }.padding(.horizontal, 14).frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
      RText(L.t("cash.deposit_setup.ssn.helper"), .caption13, weight: .semibold, token: .labelQuaternary)
    case .review:
      VStack(spacing: 0) {
        reviewRow("name", "\(setup.firstName) \(setup.lastName)", edit: .identity)
        RColor.separatorTertiary.frame(height: 1)
        reviewRow("date_of_birth", setup.birthDate?.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()) ?? "", edit: .identity)
        RColor.separatorTertiary.frame(height: 1)
        reviewRow("ssn", "*** ** \(setup.ssn)", edit: .ssn)
      }.padding(.horizontal, 16).padding(.vertical, 4)
        .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
    case .passkey:
      Image(systemName: "key.fill").font(.system(size: 54, weight: .heavy)).foregroundStyle(RColor.blue).frame(maxWidth: .infinity, minHeight: 160)
    case .cardDetails:
      field("cash.deposit_setup.card_details.card_number", text: $cardNumber, keyboard: .numberPad, id: "cash-setup-card-number")
      HStack {
        field("cash.deposit_setup.card_details.expiry", text: $expiry, keyboard: .numberPad, id: "cash-setup-card-expiry")
          .onChange(of: expiry) { _, value in
            let digits = String(value.filter(\.isNumber).prefix(4))
            expiry = digits.count > 2 ? String(digits.prefix(2)) + "/" + String(digits.dropFirst(2)) : digits
          }
        SecureField(L.t("cash.deposit_setup.card_details.cvc"), text: $cvc).keyboardType(.numberPad)
          .font(.custom(RainbowWeight.bold.rawValue, size: 17)).padding(.horizontal, 16).frame(height: 45)
          .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20)).accessibilityIdentifier("cash-setup-card-cvc")
        field("cash.deposit_setup.card_details.zip", text: $zip, keyboard: .numberPad, id: "cash-setup-card-zip")
      }
      RText(L.t("cash.deposit_setup.card_details.only_visa"), .caption13, weight: .semibold, token: .labelQuaternary)
    case .allDone, .cardAdded: EmptyView()
    }
  }
  private func field(_ key: String, text: Binding<String>, keyboard: UIKeyboardType = .default, id: String) -> some View {
    TextField(key.isEmpty ? "" : L.t(key), text: text).keyboardType(keyboard)
      .font(.custom(RainbowWeight.bold.rawValue, size: 17)).padding(.horizontal, 16).frame(height: 45)
      .focused($focusedField, equals: id)
      .onAppear {
        if id == "cash-setup-phone-input" || id == "otp-input" || id == "cash-setup-first-name-input" { focusedField = id }
      }
      .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20)).accessibilityIdentifier(id)
  }
  private func reviewRow(_ key: String, _ value: String, edit: CashSetupSession.Step) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("cash.deposit_setup.review." + key), .caption13, weight: .semibold, token: .labelSecondary)
        RText(value, .body17, weight: .bold)
      }
      Spacer()
      Button { editingReview = true; setup.step = edit } label: {
        RText(L.t("cash.deposit_setup.review.edit"), .caption13, weight: .bold)
          .padding(.horizontal, 12).frame(height: 28).background(RColor.fillTertiary, in: Capsule())
      }.disabled(setup.busy || setup.kycSubmitted)
        .accessibilityIdentifier(key == "name" ? "cash-setup-review-edit-identity" : key == "date_of_birth" ? "cash-setup-review-edit-dob" : "cash-setup-review-edit-ssn")
    }.padding(.vertical, 12)
  }
  private var canGoBack: Bool { [.confirmPhone, .ssn, .review, .cardDetails].contains(setup.step) }
  private func back() {
    switch setup.step {
    case .confirmPhone: setup.step = .phone
    case .ssn: setup.step = .identity
    case .review: setup.step = .ssn
    case .cardDetails: setup.step = .allDone
    default: break
    }
  }
  private var actionLabel: String {
    switch setup.step {
    case .review: return L.t("cash.deposit_setup.review.confirm")
    case .passkey: return L.t("cash.deposit_setup.passkey.action")
    case .allDone: return L.t("cash.deposit_setup.all_done.add_bank_card")
    case .cardAdded: return L.t("cash.deposit_setup.finish")
    default: return L.t("cash.deposit_setup.next")
    }
  }
  private var canAdvance: Bool {
    switch setup.step {
    case .phone: return setup.phone.count == 10
    case .confirmPhone: return setup.code.count == 6
    case .identity: return !setup.firstName.isEmpty && !setup.lastName.isEmpty && setup.birthDate != nil
    case .ssn: return setup.identity != nil
    case .review: return setup.identity != nil
    case .cardDetails: return cardNumber.hasPrefix("4") && cardNumber.filter(\.isNumber).count >= 12 && expiry.count == 5 && (3...4).contains(cvc.count) && !zip.isEmpty
    default: return true
    }
  }
  private func advance() {
    switch setup.step {
    case .phone: Task { await setup.submitPhone(restoring: setup.restoringAccess) }
    case .confirmPhone: Task { await setup.verifyCode() }
    case .identity:
      setup.step = editingReview ? .review : .ssn
      editingReview = false
    case .ssn:
      setup.step = .review
      editingReview = false
    case .review: Task { await setup.submitReview(reviewDelay: reviewDelay) }
    case .passkey:
      let recovering: Bool
      if case .recovery = setup.challenge { recovering = true } else { recovering = false }
      Task {
        await setup.enrollPasskey()
        if recovering && setup.step == .allDone { onComplete() }
      }
    case .allDone: setup.step = .cardDetails
    case .cardDetails: submitCard()
    case .cardAdded: onComplete()
    }
  }
  private func submitCard() {
    guard !cardBusy else { return }
    cardBusy = true
    Task { @MainActor in
      defer { cardBusy = false; cvc = "" }
      do {
        _ = try await cardLink.link(card: .init(number: cardNumber, expiry: expiry, cvc: cvc, zip: zip))
        cardNumber = ""; expiry = ""; zip = ""; setup.step = .cardAdded
      } catch { cardError = true }
    }
  }
  private var noticeBinding: Binding<CashSetupSession.Notice?> {
    Binding(get: {
      if setup.notice == .alreadyRegistered || (setup.notice == .error && (setup.step == .phone || setup.step == .confirmPhone)) { return nil }
      return setup.notice
    }, set: { setup.notice = $0 })
  }
  private func statusSheet(_ notice: CashSetupSession.Notice) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Image(systemName: statusIcon(notice)).font(.system(size: 46, weight: .heavy))
        .foregroundStyle(notice == .approved ? RColor.positive : RColor.blue).frame(height: 64)
      RText(statusTitle(notice), .heading26, weight: .heavy).padding(.top, 32)
        .accessibilityIdentifier(statusContainerID(notice))
      RText(statusDescription(notice), .body17, weight: .bold, token: .labelQuaternary).padding(.top, 24)
      Button {
        setup.notice = nil
        switch notice {
        case .approved: setup.step = .passkey
        case .reviewing, .rejected, .unsupportedState, .recoveryLocked: onClose()
        case .existingAccount:
          Task { @MainActor in
            do { try await CashAuthentication.shared.signIn(nationalNumber: setup.phone); onComplete() }
            catch { setup.notice = .existingAccount }
          }
        case .passkeyError: Task { await setup.enrollPasskey() }
        case .identityMismatch: setup.step = .identity
        default: break
        }
      } label: {
        RText(statusAction(notice), .heading22, weight: .heavy, token: notice == .approved ? .white : .blue)
          .frame(maxWidth: .infinity).frame(height: 48)
          .background(notice == .approved ? RColor.blue : RColor.blue.opacity(0.12), in: Capsule())
      }.padding(.top, 32).accessibilityIdentifier(statusID(notice))
      if notice == .existingAccount {
        Button(L.t("cash.deposit_setup.phone.existing_account.recover")) {
          setup.notice = nil
          Task { await setup.submitPhone(restoring: true) }
        }.frame(maxWidth: .infinity).frame(height: 48)
          .accessibilityIdentifier("cash-setup-existing-account-recover")
      }
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 20)
  }
  private func statusIcon(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return "person.badge.key.fill"
    case .reviewing: return "clock.fill"
    default: return "xmark.circle.fill"
    }
  }
  private func statusContainerID(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return "cash-setup-kyc-success"
    case .reviewing: return "cash-setup-kyc-reviewing"
    case .existingAccount: return "cash-setup-existing-account"
    case .passkeyError: return "cash-setup-passkey-error"
    default: return "cash-setup-status"
    }
  }
  private func statusTitle(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return L.t("cash.deposit_setup.kyc.verified_title")
    case .reviewing: return L.t("cash.deposit_setup.kyc.reviewing_title")
    case .rejected: return L.t("cash.deposit_setup.kyc.rejected_title")
    case .unsupportedState: return L.t("cash.deposit_setup.kyc.state_not_supported_title_fallback")
    case .passkeyError: return L.t("cash.deposit_setup.passkey.error_title")
    case .existingAccount: return L.t("cash.deposit_setup.phone.existing_account.title")
    case .identityMismatch: return L.t("cash.deposit_setup.review.error_title")
    case .recoveryLocked: return L.t("cash.deposit_setup.recovery_locked.title")
    default: return L.t("cash.deposit_setup.review.submission_error_title")
    }
  }
  private func statusDescription(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return L.t("cash.deposit_setup.kyc.verified_description")
    case .reviewing: return L.t("cash.deposit_setup.kyc.reviewing_description")
    case .rejected: return L.t("cash.deposit_setup.kyc.rejected_description")
    case .unsupportedState: return L.t("cash.deposit_setup.kyc.state_not_supported_description_fallback")
    case .passkeyError: return L.t("cash.deposit_setup.passkey.error_description")
    case .existingAccount: return L.t("cash.deposit_setup.phone.existing_account.description")
    case .identityMismatch: return L.t("cash.deposit_setup.review.error_description")
    case .recoveryLocked: return L.t("cash.deposit_setup.recovery_locked.description")
    default: return L.t("cash.deposit_setup.review.submission_error_description")
    }
  }
  private func statusAction(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .reviewing: return L.t("cash.deposit_setup.kyc.reviewing_action")
    case .existingAccount: return L.t("cash.deposit_setup.phone.existing_account.sign_in")
    case .identityMismatch: return L.t("cash.deposit_setup.review.edit_details")
    case .passkeyError: return L.t("cash.deposit_setup.passkey.try_again")
    default: return L.t("button.continue")
    }
  }
  private func statusID(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return "cash-setup-kyc-success-continue"
    case .reviewing: return "cash-setup-kyc-reviewing-got-it"
    case .passkeyError: return "cash-setup-passkey-error-retry"
    case .existingAccount: return "cash-setup-existing-account-sign-in"
    default: return "cash-setup-status-action"
    }
  }
}

extension CashSetupSession.Notice: Identifiable {
  var id: String { String(describing: self) }
}
