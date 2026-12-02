// Port of src/features/cash/screens/cash-deposit-setup/CashDepositSetupScreen.tsx
import SwiftUI
import AuthenticationServices

struct CashDepositSetupScreen: View {
  let onClose: () -> Void
  let onComplete: () -> Void
  let onOtherMethods: () -> Void
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @State private var setup = CashSetupSession.shared
  @State private var cardLink = CashCardLink()
  @State private var cardNumber = ""
  @State private var expiry = ""
  @State private var cvc = ""
  @State private var zip = ""
  @State private var cardError = false
  @State private var accessUnavailable = false
  @State private var cardBusy = false
  @State private var showDate = false
  @State private var selectedDate = Date()
  @State private var showCancel = false
  @State private var resendNow = Date()
  @State private var keyboard = KeyboardFrameTracker.shared
  @FocusState private var focusedField: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if setup.step == .cardAdded || setup.step == .allDone {
        ZStack(alignment: .top) {
          if setup.step == .cardAdded {
            Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5).padding(.top, -20)
          } else {
            header
          }
          VStack(spacing: 24) {
            RText("􀁢", RainbowType(size: 46, lineHeight: 64, tracking: 0.37, weight: .heavy), token: .green, align: .center)
              .frame(width: 64, height: 64)
            VStack(spacing: 20) {
              RText(title, .heading30, weight: .heavy, align: .center)
              RText(subtitle ?? "", .body17, weight: .bold, token: .labelQuaternary, align: .center)
            }
          // SetupSuccessStepLayout.tsx:34-44 centers in the full screen, not above the action button.
          }.frame(maxWidth: .infinity, maxHeight: .infinity).offset(y: -44)
        }
      } else {
        header
        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            // SetupStepLayout.tsx:18-24 uses cap-height-trimmed heading metrics.
            CashSetupTitle(text: title).modifier(CapsizeTrim(size: 26, lineHeight: 32))
            if let subtitle { RText(subtitle, .body17, weight: .bold, token: .labelSecondary) }
            content
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 24)
        }
      }
      Button(action: advance) {
        ZStack(alignment: .trailing) {
          RText(actionLabel, .title20, weight: .heavy, token: .white).frame(maxWidth: .infinity)
          if setup.busy || cardBusy { ProgressView().tint(.white).padding(.trailing, 16) }
        }.frame(height: 48).background(RColor.blue, in: Capsule())
      }.disabled(!canAdvance || setup.busy || cardBusy).opacity(!canAdvance || setup.busy || cardBusy ? 0.5 : 1)
        .accessibilityIdentifier("cash-setup-next")
        // CashDepositSetupScreen.tsx:94-98 leaves 20pt between the CTA and the keyboard.
        .padding(.bottom, keyboard.top < UIScreen.main.bounds.maxY ? 20 : 0)
    }
    .padding(.horizontal, 24).padding(.top, 24)
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .overlay(alignment: .bottom) {
      if showDate {
        GeometryReader { geometry in
          ZStack(alignment: .bottom) {
            RColor.shellBlackAlpha0_35.ignoresSafeArea().onTapGesture { showDate = false }
            VStack(alignment: .trailing, spacing: 0) {
              Button { setup.birthDate = selectedDate; showDate = false } label: {
                RText(L.t("button.done"), .body17, weight: .bold, token: .blue)
              }.padding(.horizontal, 24).padding(.top, 16)
                .accessibilityIdentifier("cash-setup-dob-picker-confirm")
              DatePicker(L.t("cash.deposit_setup.identity.date_of_birth"), selection: $selectedDate, in: ...Calendar.current.date(byAdding: .day, value: -1, to: Date())!, displayedComponents: .date)
                .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity).frame(height: 216).accessibilityIdentifier("cash-setup-dob-picker")
            }.frame(maxWidth: .infinity).padding(.bottom, max(geometry.safeAreaInsets.bottom, 12))
              .background(RColor.surfacePrimaryElevated, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
          }.ignoresSafeArea(edges: .bottom)
        }
      }
    }
    .onChange(of: showCancel) { _, value in
      if value { focusedField = nil; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    }
    .overlay {
      if showCancel {
        // SetupCancelSheet.tsx:21-33 presents a dismissible warning status panel.
        ZStack(alignment: .bottom) {
          RColor.shellBlackAlpha0_44.ignoresSafeArea().onTapGesture { showCancel = false }
          cancelSheet
            .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .overlay(alignment: .top) {
              Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5).padding(.top, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
        }
      } else if cardBusy || cardError {
        ZStack(alignment: .bottom) {
          RColor.shellBlackAlpha0_44.ignoresSafeArea()
          cardStatusSheet
            .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .overlay(alignment: .top) {
              Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5).padding(.top, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
        }
      } else if let notice = noticeBinding.wrappedValue {
        ZStack(alignment: .bottom) {
          RColor.shellBlackAlpha0_44.ignoresSafeArea()
          statusSheet(notice)
            .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .overlay(alignment: .top) {
              Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5).padding(.top, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
        }.accessibilityElement(children: .contain)
          .accessibilityIdentifier(statusContainerID(notice) + "-overlay")
      } else if setup.step == .review && setup.busy {
        ZStack(alignment: .bottom) {
          RColor.shellBlackAlpha0_44.ignoresSafeArea()
          verifyingSheet
            .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .overlay(alignment: .top) {
              Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5).padding(.top, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
        }.accessibilityElement(children: .contain)
          .accessibilityIdentifier("cash-setup-kyc-verifying-overlay")
      }
    }
    .onChange(of: setup.step) { _, step in
      DispatchQueue.main.async {
        guard setup.step == step else { return }
        switch step {
        case .confirmPhone: focusedField = "otp-input"
        case .identity: focusedField = "cash-setup-first-name-input"
        case .ssn: focusedField = "cash-setup-ssn-input"
        default: focusedField = nil
        }
      }
    }
    .onChange(of: setup.notice) { _, notice in
      if notice != nil { focusedField = nil; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    }
    .alert(L.t("cash.access_unavailable.title"), isPresented: $accessUnavailable) {
      Button(L.t("cash.access_unavailable.got_it"), role: .cancel) {}
    } message: { Text(L.t("cash.access_unavailable.description")) }
    .onChange(of: cardError) { _, value in
      if value { focusedField = nil; UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
    }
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
        Button(action: back) { RText("􀆉", .body17, weight: .heavy, align: .center).frame(width: 36, height: 36).background(RColor.fillTertiary, in: Circle()) }
          .disabled(setup.busy || (setup.kycSubmitted && setup.step != .cardDetails)).accessibilityIdentifier("cash-setup-back")
      } else { Color.clear.frame(width: 36, height: 36) }
      Spacer()
      Button { cancel() } label: {
        RText(L.t("button.cancel"), .body17, weight: .bold).padding(.horizontal, 12).frame(height: 36).background(RColor.fillTertiary, in: Capsule())
      }
        .buttonStyle(.pressAnimation(scaleTo: 0.92))
        .disabled(setup.busy || cardBusy).accessibilityIdentifier("cash-setup-cancel")
    }.foregroundStyle(RColor.label).frame(height: 36)
      .overlay {
        if progress > 0 {
          GeometryReader { geometry in
            ZStack(alignment: .leading) {
              Capsule().fill(RColor.fillTertiary)
              Capsule().fill(RColor.blue).frame(width: geometry.size.width * progress)
            }
          }.frame(width: 96, height: 8).allowsHitTesting(false)
        }
      }
  }
  private var progress: CGFloat {
    switch setup.step {
    case .identity: return 0.2
    case .ssn: return 0.4
    case .review: return 0.6
    case .passkey: return 0.8
    case .allDone, .cardDetails, .cardAdded: return 0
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
      VStack(alignment: .leading, spacing: 16) {
        ZStack {
          let characters = Array(setup.code)
          HStack(spacing: 8) {
            ForEach(0..<6, id: \.self) { index in
              RText(index < characters.count ? String(characters[index]) : "", .heading22, weight: .heavy, token: setup.notice == .error ? .red : .label)
                .frame(maxWidth: .infinity).frame(height: 56)
                .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(setup.notice == .error ? RColor.negative : .clear, lineWidth: 2))
            }
          }.accessibilityHidden(true)
          TextField("", text: $setup.code)
            .keyboardType(.numberPad).textContentType(.oneTimeCode)
            .focused($focusedField, equals: "otp-input")
            .frame(maxWidth: .infinity).frame(height: 56)
            .opacity(0).accessibilityIdentifier("otp-input")
        }
        // ConfirmPhoneStep.tsx:19-23 and useVerifyPhoneFlow.ts:41-45 clear cooldown after submission.
        let seconds = setup.busy || setup.phoneVerified ? 0 : max(0, Int(ceil(setup.resendAfter.timeIntervalSince(resendNow))))
        let disabled = setup.busy || setup.phoneVerified || seconds > 0
        Button { Task { await setup.resend() } } label: {
          RText(L.t("cash.deposit_setup.confirm_phone.resend_code") + (seconds > 0 ? " (\(seconds))" : ""), .body17, weight: .bold, token: disabled ? .labelQuaternary : .blue)
        }
        .disabled(disabled).accessibilityIdentifier("cash-setup-resend-code")
        .task(id: "\(setup.resendAfter.timeIntervalSinceReferenceDate)|\(scenePhase)") {
          while !Task.isCancelled {
            resendNow = Date()
            guard setup.resendAfter > resendNow, scenePhase == .active else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
          }
        }
        if setup.notice == .error { RText(L.t("cash.deposit_setup.confirm_phone.error"), .body17, weight: .semibold, token: .red) }
      }
    case .identity:
      HStack(spacing: 12) {
        // IdentityStep.tsx:53-75 disables autocorrection for both name fields.
        field("cash.deposit_setup.identity.first_name", text: $setup.firstName, id: "cash-setup-first-name-input").textContentType(.givenName)
          .autocorrectionDisabled().textInputAutocapitalization(.words)
        field("cash.deposit_setup.identity.last_name", text: $setup.lastName, id: "cash-setup-last-name-input").textContentType(.familyName)
          .autocorrectionDisabled().textInputAutocapitalization(.words)
      }
      VStack(alignment: .leading, spacing: 12) {
        RText(L.t("cash.deposit_setup.identity.date_of_birth"), .body17, weight: .bold).padding(.leading, 14)
        Button {
          // useDatePicker.tsx:43-45 dismisses the keyboard before presenting the wheel.
          focusedField = nil
          UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
          let calendar = Calendar(identifier: .gregorian)
          let today = calendar.startOfDay(for: Date())
          let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
          var components = calendar.dateComponents([.year, .month, .day], from: yesterday)
          components.year = components.year.map { $0 - 18 }
          selectedDate = setup.birthDate ?? calendar.date(from: components) ?? yesterday
          showDate = true
        } label: {
          RText(setup.birthDate.map { $0.formatted(.dateTime.month(.twoDigits).day(.twoDigits).year()) } ?? L.t("cash.deposit_setup.identity.date_of_birth_placeholder"), .body17, weight: .bold, token: setup.birthDate == nil ? .labelQuaternary : .label)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
        }.accessibilityIdentifier("cash-setup-dob-input")
      }
    case .ssn:
      HStack {
        RText("*** **", .body17, weight: .bold, token: setup.ssn.isEmpty ? .labelQuaternary : .label)
        TextField("", text: $setup.ssn).keyboardType(.numberPad).focused($focusedField, equals: "cash-setup-ssn-input").accessibilityIdentifier("cash-setup-ssn-input")
          .onChange(of: setup.ssn) { _, value in setup.ssn = String(value.filter(\.isNumber).prefix(4)) }
        RText("􀞙", .body17, weight: .heavy, token: .blue)
      }.padding(.horizontal, 14).frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
      RText(L.t("cash.deposit_setup.ssn.helper"), .caption13, weight: .semibold, token: .labelQuaternary).padding(.leading, 14).padding(.top, -12)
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
      RText("􀟖", .heading44, weight: .heavy, token: .blue, align: .center).frame(maxWidth: .infinity, minHeight: 160)
    case .cardDetails:
      VStack(alignment: .leading, spacing: 0) {
        field("cash.deposit_setup.card_details.card_number", text: $cardNumber, keyboard: .numberPad, id: "cash-setup-card-number")
          .onChange(of: cardNumber) { _, value in
            let digits = Array(value.filter(\.isNumber).prefix(19))
            cardNumber = stride(from: 0, to: digits.count, by: 4).map { String(digits[$0..<min($0 + 4, digits.count)]) }.joined(separator: " ")
          }
          .overlay(alignment: .trailing) {
            if cardNumber.hasPrefix("4") {
              Image("VisaBadge").resizable().scaledToFit().frame(width: 19, height: 6)
                .frame(width: 28, height: 20).background(RColor.cashVisaBadgeP3, in: RoundedRectangle(cornerRadius: 6))
                .padding(.trailing, 16).allowsHitTesting(false)
            }
          }
        RText(L.t("cash.deposit_setup.card_details.only_visa"), .caption13, weight: .semibold, token: .labelSecondary)
          .padding(.leading, 4).padding(.top, 8).padding(.bottom, 4)
        HStack(spacing: 12) {
          field("cash.deposit_setup.card_details.expiry", text: $expiry, keyboard: .numberPad, id: "cash-setup-card-expiry")
            .onChange(of: expiry) { _, value in
              let digits = String(value.filter(\.isNumber).prefix(4))
              expiry = digits.count > 2 ? String(digits.prefix(2)) + "/" + String(digits.dropFirst(2)) : digits
            }
          SecureField(L.t("cash.deposit_setup.card_details.cvc"), text: $cvc).keyboardType(.numberPad)
            .font(.custom(RainbowWeight.bold.rawValue, size: 17)).padding(.horizontal, 16).frame(height: 45)
            .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20)).accessibilityIdentifier("cash-setup-card-cvc")
        }
        field("cash.deposit_setup.card_details.zip", text: $zip, keyboard: .numberPad, id: "cash-setup-card-zip")
          .padding(.top, 16)
      }
    case .allDone, .cardAdded: EmptyView()
    }
  }
  private func field(_ key: String, text: Binding<String>, keyboard: UIKeyboardType = .default, id: String) -> some View {
    TextField(key.isEmpty ? "" : L.t(key), text: text).keyboardType(keyboard)
      .font(.custom(RainbowWeight.bold.rawValue, size: 17)).padding(.horizontal, 16).frame(height: 45)
      .focused($focusedField, equals: id)
      .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20)).accessibilityIdentifier(id)
  }
  private func reviewRow(_ key: String, _ value: String, edit: CashSetupSession.Step) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("cash.deposit_setup.review." + key), .caption13, weight: .semibold, token: .labelSecondary)
        RText(value, .body17, weight: .bold)
      }
      Spacer()
      Button { setup.editReview(edit) } label: {
        RText(L.t("cash.deposit_setup.review.edit"), .caption13, weight: .bold)
          .padding(.horizontal, 12).frame(height: 28).background(RColor.fillTertiary, in: Capsule())
      }.disabled(setup.busy || setup.kycSubmitted)
        .accessibilityIdentifier(key == "name" ? "cash-setup-review-edit-identity" : key == "date_of_birth" ? "cash-setup-review-edit-dob" : "cash-setup-review-edit-ssn")
    }.padding(.vertical, 12)
  }
  private var canGoBack: Bool { setup.canGoBack }
  private func back() {
    if !setup.back() { cancel() }
  }
  private func cancel() {
    if CashAccountStore.shared.userID == nil || setup.restoringAccess {
      if setup.challenge != nil || setup.phoneVerified { showCancel = true }
      else { onClose() }
    } else {
      onComplete()
    }
  }
  private var validIdentity: Bool { setup.hasValidIdentityDetails }
  private var validCard: Bool {
    (try? BivoCardVault.validate(.init(number: cardNumber, expiry: expiry, cvc: cvc, zip: zip))) != nil
  }
  private var actionLabel: String {
    if setup.editingReview && (setup.step == .identity || setup.step == .ssn) { return L.t("button.done") }
    switch setup.step {
    case .confirmPhone: return L.t("cash.deposit_setup.confirm_phone.confirm")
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
    case .identity: return validIdentity
    case .ssn: return setup.identity != nil
    case .review: return setup.identity != nil
    case .cardDetails: return validCard
    default: return true
    }
  }
  private func advance() {
    switch setup.step {
    case .phone: Task { await setup.submitPhone(restoring: setup.restoringAccess) }
    case .confirmPhone: Task { await setup.verifyCode() }
    case .identity: setup.advanceIdentity()
    case .ssn: setup.advanceSSN()
    case .review: Task { await setup.submitReview() }
    case .passkey:
      let recovering: Bool
      if case .recovery = setup.challenge { recovering = true } else { recovering = false }
      Task {
        await setup.enrollPasskey()
        if recovering && setup.step == .allDone { onComplete() }
      }
    case .allDone: setup.addCardFromCompletion()
    case .cardDetails: submitCard()
    case .cardAdded: onComplete()
    }
  }
  private func submitCard() {
    guard !cardBusy else { return }
    focusedField = nil
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    cardBusy = true
    Task { @MainActor in
      defer { cardBusy = false }
      do {
        _ = try await cardLink.link(card: .init(number: cardNumber, expiry: expiry, cvc: cvc, zip: zip))
        cardNumber = ""; expiry = ""; cvc = ""; zip = ""; setup.cardAdded()
      } catch let error as ASAuthorizationError where error.code == .canceled {
        return
      } catch CashRampClient.RampError.accessBlocked {
        accessUnavailable = true
      } catch {
        cardLink.reset()
        cardError = true
      }
    }
  }
  private var cancelSheet: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText("􀇾", .heading44, weight: .heavy, token: .red).frame(height: 64)
      RText(L.t("cash.deposit_setup.cancel_sheet.title"), .heading26, weight: .heavy).padding(.top, 32)
      RText(L.t("cash.deposit_setup.cancel_sheet.description"), .body17, weight: .bold, token: .labelQuaternary).padding(.top, 24)
      Button { showCancel = false } label: {
        RText(L.t("cash.deposit_setup.cancel_sheet.continue"), .heading22, weight: .heavy, token: .blue)
          .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue.opacity(0.12), in: Capsule())
      }.padding(.top, 32).accessibilityIdentifier("cash-setup-cancel-continue")
      Button { showCancel = false; setup.reset(); onClose() } label: {
        RText(L.t("cash.deposit_setup.cancel_sheet.confirm"), .heading22, weight: .heavy, token: .red)
          .frame(maxWidth: .infinity).frame(height: 48)
      }.padding(.top, 16).accessibilityIdentifier("cash-setup-cancel-confirm")
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("cash-setup-cancel-sheet")
  }
  private var cardStatusSheet: some View {
    VStack(alignment: .leading, spacing: 0) {
      if cardBusy {
        RText("􀖇", .heading44, weight: .heavy, token: .blue).frame(height: 64)
      } else {
        RText("􀁠", .heading44, weight: .heavy, token: .red).frame(height: 64)
      }
      RText(L.t(cardBusy ? "cash.deposit_setup.card_details.adding_title" : "cash.deposit_setup.card_details.error_title"), .heading26, weight: .heavy)
        .padding(.top, 32)
      RText(L.t(cardBusy ? "cash.deposit_setup.card_details.adding_description" : "cash.deposit_setup.card_details.error_description"), .body17, weight: .bold, token: .labelQuaternary)
        .padding(.top, 24)
      if cardError {
        Button { cardError = false } label: {
          RText(L.t("cash.deposit_setup.card_details.edit_details"), .heading22, weight: .heavy, token: .blue)
            .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue.opacity(0.12), in: Capsule())
        }.padding(.top, 32).accessibilityIdentifier("cash-setup-card-error-edit")
        Button { cardError = false; cardLink.reset(); back() } label: {
          RText(L.t("button.cancel"), .heading22, weight: .heavy, token: .blue).frame(maxWidth: .infinity).frame(height: 48)
        }.padding(.top, 16).accessibilityIdentifier("cash-setup-card-error-cancel")
      }
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, cardBusy ? 32 : 20)
      .accessibilityIdentifier(cardBusy ? "cash-setup-card-adding" : "cash-setup-card-error")
  }
  private var verifyingSheet: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText("􀖇", .heading44, weight: .heavy, token: .blue).frame(height: 64)
      RText(L.t("cash.deposit_setup.kyc.verifying_title"), .heading26, weight: .heavy).padding(.top, 32)
      RText(L.t("cash.deposit_setup.kyc.verifying_description"), .body17, weight: .bold, token: .labelQuaternary).padding(.top, 24)
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 32)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("cash-setup-kyc-verifying")
  }
  private var noticeBinding: Binding<CashSetupSession.Notice?> {
    Binding(get: {
      if setup.notice == .alreadyRegistered || (setup.notice == .error && (setup.step == .phone || setup.step == .confirmPhone)) { return nil }
      return setup.notice
    }, set: { setup.notice = $0 })
  }
  private func statusSheet(_ notice: CashSetupSession.Notice) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      RText(statusIcon(notice), RainbowType(size: notice == .approved || notice == .reviewing || notice == .unsupportedState ? 54 : 46, lineHeight: 64, tracking: 0.37, weight: .heavy), color: notice == .approved ? RColor.positive : notice == .reviewing ? RColor.blue : notice == .unsupportedState ? RColor.labelQuaternary : RColor.negative).frame(height: 64)
      RText(statusTitle(notice), .heading26, weight: .heavy).padding(.top, 32)
        .accessibilityIdentifier(statusContainerID(notice))
      RText(statusDescription(notice), .body17, weight: .bold, token: .labelQuaternary).padding(.top, 24)
      Button {
        setup.notice = nil
        switch notice {
        case .approved: setup.acceptApproval()
        case .reviewing: onClose()
        case .rejected, .recoveryLocked:
          if let url = URL(string: "https://rainbow.me/support") { UIApplication.shared.open(url) }
          onClose()
        case .unsupportedState: onOtherMethods()
        case .existingAccount:
          Task { @MainActor in
            do { try await CashAuthentication.shared.signIn(nationalNumber: setup.phone); onComplete() }
            catch { setup.notice = .existingAccount }
          }
        case .passkeyError: Task { await setup.enrollPasskey() }
        case .identityMismatch: setup.returnToReview()
        case .error: Task { await setup.submitReview() }
        default: break
        }
      } label: {
        RText(statusAction(notice), .heading22, weight: .heavy, token: notice == .approved ? .white : .blue)
          .frame(maxWidth: .infinity).frame(height: 48)
          .background(notice == .approved ? RColor.blue : RColor.blue.opacity(0.12), in: Capsule())
      }.padding(.top, 32).accessibilityIdentifier(statusID(notice))
      if notice == .existingAccount {
        Button {
          setup.notice = nil
          Task { await setup.submitPhone(restoring: true) }
        } label: {
          RText(L.t("cash.deposit_setup.phone.existing_account.recover"), .heading22, weight: .heavy, token: .blue)
            .frame(maxWidth: .infinity).frame(height: 48)
        }.padding(.top, 16).accessibilityIdentifier("cash-setup-existing-account-recover")
      }
      if notice == .rejected || notice == .recoveryLocked || notice == .unsupportedState {
        Button { setup.notice = nil; onClose() } label: {
          RText(L.t("cash.deposit_setup.kyc.close"), .heading22, weight: .heavy, token: .blue)
            .frame(maxWidth: .infinity).frame(height: 48)
        }.padding(.top, 16)
      }
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 20)
  }
  private func statusIcon(_ notice: CashSetupSession.Notice) -> String {
    switch notice {
    case .approved: return "􀯧"
    case .reviewing: return "􀐫"
    case .unsupportedState: return "􀆪"
    default: return "􀁠"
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
    case .unsupportedState:
      if let regionName = setup.rejection?.regionName, !regionName.isEmpty {
        return L.t("cash.deposit_setup.kyc.state_not_supported_title", ["regionName": regionName])
      }
      return L.t("cash.deposit_setup.kyc.state_not_supported_title_fallback")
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
    case .unsupportedState:
      if let regionCode = setup.rejection?.regionCode, !regionCode.isEmpty {
        return L.t("cash.deposit_setup.kyc.state_not_supported_description", ["regionCode": regionCode])
      }
      return L.t("cash.deposit_setup.kyc.state_not_supported_description_fallback")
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
    case .rejected, .recoveryLocked: return L.t("cash.deposit_setup.kyc.contact_support")
    case .unsupportedState: return L.t("cash.deposit_intro.other_deposit_methods")
    case .error: return L.t("cash.deposit_setup.review.try_again")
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

private struct CashSetupTitle: UIViewRepresentable {
  let text: String

  func makeUIView(context: Context) -> UILabel {
    let label = UILabel()
    label.numberOfLines = 0
    label.lineBreakMode = .byWordWrapping
    label.lineBreakStrategy = []
    return label
  }

  func updateUIView(_ label: UILabel, context: Context) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byWordWrapping
    paragraph.lineBreakStrategy = []
    // typeHierarchy.ts:382-390 applies a 32pt line box to the 26pt heading.
    paragraph.minimumLineHeight = 32
    paragraph.maximumLineHeight = 32
    label.attributedText = NSAttributedString(string: text, attributes: [
      .font: UIFont(name: RainbowWeight.heavy.rawValue, size: 26) ?? UIFont.systemFont(ofSize: 26, weight: .heavy),
      .foregroundColor: UIColor(RColor.label),
      .kern: 0.36,
      .paragraphStyle: paragraph,
    ])
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
    guard let width = proposal.width else { return nil }
    return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
  }
}

extension CashSetupSession.Notice: Identifiable {
  var id: String { String(describing: self) }
}
