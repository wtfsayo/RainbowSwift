// Port of src/features/cash/screens/payment-methods-sheet/PaymentMethodsSheet.tsx
// Payment methods panel: heading, linked card menu, remove confirmation and error.
import SwiftUI

struct CashPaymentMethodsSheet: View {
  let onClose: () -> Void
  @State private var accounts = CashAccountStore.shared
  @State private var confirming = false
  @State private var removing = false
  @State private var showError = false

  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("cash.payment_methods.title"), .title20, weight: .heavy, align: .center)
      RColor.separator.frame(height: 1)
      if let card = accounts.selectedCard {
        HStack(spacing: 16) {
          Image("VisaBadgeLarge").resizable().frame(width: 25, height: 8)
            .frame(width: 36, height: 26)
            .background(Color(red: 27 / 255, green: 51 / 255, blue: 195 / 255), in: RoundedRectangle(cornerRadius: 8))
          VStack(alignment: .leading, spacing: 10) {
            RText(card.brand, .body17, weight: .bold)
            RText("*\(card.lastFourDigits)", .caption13, weight: .bold, token: .labelQuaternary)
          }
          Spacer()
          Menu {
            Button(role: .destructive) { confirming = true } label: { Label(L.t("cash.payment_methods.remove_card"), systemImage: "trash") }
          } label: { RText("􀍠", .body17, weight: .heavy, token: .blue, align: .center).frame(width: 36, height: 36) }
            .accessibilityIdentifier("cash-payment-methods-card-menu-\(card.id)")
        }.padding(.horizontal, 10)
      }
    }.padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 24)
      .accessibilityIdentifier("cash-payment-methods-sheet")
      .fullScreenCover(isPresented: $confirming) {
        CashStatusOverlay(
          icon: "􀇾", iconColor: .red,
          title: L.t("cash.payment_methods.remove_title"),
          description: L.t("cash.payment_methods.remove_description", ["card": accounts.selectedCard?.brand ?? ""]),
          primaryLabel: L.t("cash.payment_methods.keep_card"), primaryID: "cash-remove-card-keep",
          primaryAction: { confirming = false }, primaryDisabled: removing,
          secondaryLabel: L.t("cash.payment_methods.remove_card"), secondaryID: "cash-remove-card-confirm",
          secondaryAction: { Task { await remove() } }, secondaryLoading: removing,
          identifier: "cash-remove-card-sheet"
        )
        .presentationBackground(.clear)
        .interactiveDismissDisabled()
      }
      .alert(L.t("cash.payment_methods.remove_error_title"), isPresented: $showError) {
        Button("OK", role: .cancel) {}
      } message: { Text(L.t("cash.payment_methods.remove_error_description")) }
      .interactiveDismissDisabled(removing)
  }
  private func remove() async {
    guard !removing, let card = accounts.selectedCard else { return }
    removing = true
    defer { removing = false }
    do {
      let token = try await CashAuthentication.shared.accessToken()
      try await CashRampClient().deleteCard(token: token, cardID: card.id)
      accounts.removeCard(id: card.id)
      if accounts.selectedCard == nil { onClose() }
      confirming = false
    } catch {
      confirming = false
      showError = true
    }
  }
}
