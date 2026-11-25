// Port of src/screens/WelcomeScreen/WelcomeScreen.tsx
// WelcomeScreen
// ├── Get a new wallet -> initialize wallet -> navigateAfterOnboarding
// └── I already have one -> AddWalletSheet -> ImportOrWatchWalletSheet
import SwiftUI

struct OnboardingFlow: View {
  @Environment(AppModel.self) private var app
  @State private var showingWalletSheet = false
  @State private var path: [ImportOrWatchWalletSheet.WalletType] = []
  @State private var errorMessage: String?

  var body: some View {
    WelcomeScreen {
      do {
        try app.createWallet()
        app.completeOnboarding()
      } catch {
        errorMessage = error.localizedDescription
      }
    } onAlreadyHaveWallet: {
      path = []
      showingWalletSheet = true
    }
    .sheet(isPresented: $showingWalletSheet) {
      NavigationStack(path: $path) {
        AddWalletSheet { path.append($0) }
          .navigationBarTitleDisplayMode(.inline)
          .navigationDestination(for: ImportOrWatchWalletSheet.WalletType.self) { type in
            ImportOrWatchWalletSheet(type: type)
              .navigationBarTitleDisplayMode(.inline)
          }
      }
      .presentationDragIndicator(.visible)
      .presentationDetents([.large])
    }
    .alert(L.t("wallet.new.alert.oops"), isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { errorMessage = nil }
    } message: {
      Text(errorMessage ?? "")
    }
  }
}
