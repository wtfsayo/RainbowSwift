// Port of src/features/cash/screens/cash-sign-in/CashSignInScreen.tsx
import SwiftUI
import AuthenticationServices

struct CashSignInScreen: View {
  let onBack: () -> Void
  let onSignedIn: () -> Void
  @State private var phone = ""
  @State private var busy = false
  @State private var error = false
  @State private var refusal: Refusal?
  @State private var statusVisible = false
  private enum Refusal: Identifiable {
    case networkPolicy, unavailable
    var id: Self { self }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: onBack) {
        RText("􀆉", .body17, weight: .heavy, align: .center)
          .frame(width: 36, height: 36).background(RColor.fillTertiary, in: Circle())
      }
      .disabled(busy).accessibilityIdentifier("cash-sign-in-back")
      VStack(alignment: .leading, spacing: 24) {
        RText(L.t("cash.sign_in.title"), .heading26, weight: .heavy)
        RText(L.t("cash.sign_in.subtitle"), .body17, weight: .bold, token: .labelSecondary)
      }.padding(.top, 24)
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 12) {
          RText("+1", .body17, weight: .bold).padding(.horizontal, 16).frame(height: 45)
            .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
          CashPhoneInput(
            digits: $phone,
            placeholder: L.t("cash.sign_in.placeholder"),
            onEdit: { error = false },
            accessibilityID: "cash-sign-in-phone-input",
            isEnabled: !busy
          )
            .padding(.leading, 14).padding(.trailing, 16)
            .frame(maxWidth: .infinity).frame(height: 45)
            .background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
        }
        if error { RText(L.t("cash.sign_in.error"), .body17, weight: .semibold, token: .red) }
      }.padding(.top, 24)
      Spacer()
      Button(action: signIn) {
        ZStack(alignment: .trailing) {
          RText(L.t("cash.sign_in.action"), .title20, weight: .heavy, token: .white).frame(maxWidth: .infinity)
          if busy { ProgressView().tint(.white).padding(.trailing, 16) }
        }.frame(height: 48).background(RColor.blue, in: Capsule())
      }
      .disabled(busy || phone.count != 10).opacity(busy || phone.count != 10 ? 0.5 : 1)
      .accessibilityIdentifier("cash-sign-in-next")
    }
    .padding(.horizontal, 24).padding(.top, 24)
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .fullScreenCover(item: $refusal) { reason in
      let networkPolicy = reason == .networkPolicy
      let prefix = networkPolicy ? "cash.network_policy." : "cash.access_unavailable."
      CashStatusOverlay(
        visible: $statusVisible,
        icon: networkPolicy ? "􀖀" : "􀆪",
        iconColor: networkPolicy ? .blue : .labelQuaternary,
        title: L.t(prefix + "title"),
        description: L.t(prefix + "description"),
        primaryLabel: L.t(prefix + (networkPolicy ? "continue" : "got_it")),
        primaryID: networkPolicy ? "cash-network-policy-continue" : "cash-access-unavailable-dismiss",
        primaryAction: dismissRefusal,
        solidPrimary: networkPolicy,
        identifier: networkPolicy ? "cash-network-policy-warning" : "cash-access-unavailable"
      )
      .presentationBackground(.clear)
      .interactiveDismissDisabled()
    }
  }
  private func dismissRefusal() {
    // CashStatusHalfSheet.tsx:60-61,132-133.
    withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70), completionCriteria: .removed) {
      statusVisible = false
    } completion: {
      refusal = nil
    }
  }

  private func signIn() {
    guard !busy, phone.count == 10 else { return }
    busy = true
    let nationalNumber = phone
    Task { @MainActor in
      defer { busy = false }
      do {
        try await CashAuthentication.shared.signIn(nationalNumber: nationalNumber)
        onSignedIn()
      } catch let authorizationError as ASAuthorizationError where authorizationError.code == .canceled {
        self.error = false
      } catch CashUserClient.ServiceError.networkPolicy {
        dismissKeyboard()
        self.error = false
        refusal = .networkPolicy
      } catch CashUserClient.ServiceError.accessBlocked {
        dismissKeyboard()
        self.error = false
        refusal = .unavailable
      } catch {
        self.error = true
      }
    }
  }

  /// Blurs the phone field before presenting the refusal sheet (the input owns its own focus state).
  private func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }
}
