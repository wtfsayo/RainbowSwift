// Port of src/screens/WelcomeScreen/WelcomeScreen.tsx
// WelcomeScreen.tsx:160-193, 200-205; onboardingNavigation.ts:5-15
// LoadingOverlay.tsx:22-55: black 70% fade, centered blurred radius-20 panel; spinner 25, gap 8, 20pt semibold.
// navigation/config.tsx:63-67,398-405: add-wallet cool modal uses an opaque black backdrop.
import SwiftUI
import OSLog

struct OnboardingFlow: View {
  @Environment(AppModel.self) private var app
  @Environment(\.onboardingNotificationHandoff) private var notificationHandoff
  @State private var showingWalletSheet = false
  @State private var errorMessage: String?
  @State private var isCreatingWallet = false
  @State private var importedWallet = false

  var body: some View {
    WelcomeScreen {
      guard !isCreatingWallet else { return }
      isCreatingWallet = true
    } onAlreadyHaveWallet: {
      showingWalletSheet = true
    }
    .overlay {
      if isCreatingWallet {
        GeometryReader { geometry in
          ZStack {
            RColor.shellBlackAlpha0_7.ignoresSafeArea()
            HStack(spacing: 8) {
              ProgressView()
                .tint(RColor.Legacy.blueGreyDark)
                .frame(width: 25, height: 25)
              RText(L.t("loading.creating_wallet"), .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark)
            }
            .padding(.top, 19)
            .padding(.horizontal, 19)
            .padding(.bottom, 22)
            .background(.ultraThinMaterial)
            .background(RColor.Legacy.blueGreyDark.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .offset(y: geometry.safeAreaInsets.top / 2)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .zIndex(1)
        .task {
          defer { isCreatingWallet = false }
          // RN WelcomeScreen.tsx:168-171 waits one frame for the loading overlay.
          try? await Task.sleep(for: .milliseconds(17))
          guard !Task.isCancelled else { return }
          do {
            try app.createWallet()
            if await app.navigateAfterOnboarding() { notificationHandoff() }
          } catch {
            Logger().error("[WelcomeScreen]: Error creating wallet: \(error.localizedDescription, privacy: .public)")
            errorMessage = error.localizedDescription
          }
        }
      }
    }
    .panModalSheet(isPresented: $showingWalletSheet, onDismiss: {
      if importedWallet {
        importedWallet = false
        Task { if await app.navigateAfterOnboarding() { notificationHandoff() } }
      }
    }, backdropOpacity: 1, background: RColor.surfaceSecondary, showsHandle: false,
       transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: false) {
      AddWalletNavigator(isFirstWallet: true) { _ in
        importedWallet = true
        showingWalletSheet = false
      }
    }
    .alert("Error creating wallet", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { errorMessage = nil }
    } message: {
      Text(errorMessage ?? "")
    }
  }
}
