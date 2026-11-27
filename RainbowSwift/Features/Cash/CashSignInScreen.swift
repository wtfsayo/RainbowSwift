// Port of src/features/cash/screens/cash-sign-in/CashSignInScreen.tsx
// CashStepLayout: back button, title and subtitle, phone input, error, bottom action.
import SwiftUI
import AuthenticationServices

struct CashSignInScreen: View {
  let onBack: () -> Void
  let onSignedIn: (String, CashUserClient.Credential) -> Void
  @State private var phone = ""
  @State private var busy = false
  @State private var error = false
  @State private var passkeys = CashPasskeys()
  @State private var refusal: Refusal?
  private enum Refusal: Identifiable {
    case networkPolicy, unavailable
    var id: Self { self }
  }
  @FocusState private var focused: Bool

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
          TextField(L.t("cash.sign_in.placeholder"), text: $phone)
            .font(.custom(RainbowWeight.bold.rawValue, size: 17))
            .tracking(0.37).padding(.leading, 14).padding(.trailing, 16)
            .frame(height: 45).background(RColor.fillTertiary, in: RoundedRectangle(cornerRadius: 20))
            .keyboardType(.phonePad).textContentType(.telephoneNumber).focused($focused)
            .disabled(busy).accessibilityIdentifier("cash-sign-in-phone-input")
            .onChange(of: phone) { old, value in
              let normalized = value.filter(\.isNumber)
              if normalized.count > 10 { phone = old } else if error { error = false }
            }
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
      .disabled(busy || digits.count != 10).opacity(busy || digits.count != 10 ? 0.5 : 1)
      .accessibilityIdentifier("cash-sign-in-next")
    }
    .padding(.horizontal, 24).padding(.top, 24)
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .onAppear { focused = true }
    .fullScreenCover(item: $refusal) { reason in
      let networkPolicy = reason == .networkPolicy
      let prefix = networkPolicy ? "cash.network_policy." : "cash.access_unavailable."
      CashStatusOverlay(
        icon: networkPolicy ? "􀖀" : "􀆪",
        iconColor: networkPolicy ? .blue : .labelQuaternary,
        title: L.t(prefix + "title"),
        description: L.t(prefix + "description"),
        primaryLabel: L.t(prefix + (networkPolicy ? "continue" : "got_it")),
        primaryID: networkPolicy ? "cash-network-policy-continue" : "cash-access-unavailable-dismiss",
        primaryAction: { refusal = nil },
        solidPrimary: networkPolicy,
        identifier: networkPolicy ? "cash-network-policy-warning" : "cash-access-unavailable"
      )
      .presentationBackground(.clear)
      .interactiveDismissDisabled()
    }
  }
  private var digits: String { String(phone.filter(\.isNumber)) }
  private func signIn() {
    guard !busy, digits.count == 10 else { return }
    busy = true
    let nationalNumber = digits
    Task { @MainActor in
      defer { busy = false }
      do {
        let client = CashUserClient()
        let challenge = try await client.startLogin(nationalNumber: nationalNumber)
        let assertion = try await passkeys.assertion(optionsJSON: challenge.publicKeyOptionsJson)
        let login = try await client.finishLogin(challenge: challenge, assertionJSON: assertion)
        CashAccountStore.shared.setUserID(login.userId)
        let credential = try await client.finalizeAuth(login: login)
        CashAccountStore.shared.setToken(credential)
        onSignedIn(login.userId, credential)
      } catch let authorizationError as ASAuthorizationError where authorizationError.code == .canceled {
        self.error = false
      } catch CashUserClient.ServiceError.networkPolicy {
        focused = false
        self.error = false
        refusal = .networkPolicy
      } catch CashUserClient.ServiceError.accessBlocked {
        focused = false
        self.error = false
        refusal = .unavailable
      } catch {
        self.error = true
      }
    }
  }
}
