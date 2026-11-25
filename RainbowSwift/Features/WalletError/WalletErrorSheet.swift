// Port of src/components/wallet-error/WalletErrorSheet.tsx
// SimpleSheet surfaceSecondary, height 370 + bottom inset, additional top padding
// |- Centered content: top 36, horizontal 40, gap 16, bottom 40
// |  |- Restore icon 40x48, title 26 bold, explanation 15/135% semibold
// `- Separator 1, optional Restore, separator 1, Dismiss, separator 1; actions padding 21
import SwiftUI
import LocalAuthentication

struct WalletErrorSheet: View {
  let onRestore: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var passcodeEnabled = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 16) {
        Image(systemName: "lock.rotation")
          .font(.system(size: 40)).foregroundStyle(RColor.label)
          .frame(width: 40, height: 48)
        RText("Restore your wallet", .heading26, weight: .bold, align: .center)
        RText(passcodeEnabled
              ? "It looks like you may have switched devices. To use your wallet, restore from a backup or reimport your secret recovery phrase."
              : "It looks like you may have disabled your passcode. To use your wallet, re-enable it in your device settings.",
              .sub15, weight: .semibold, color: RColor.labelTertiary, align: .center)
      }
      .padding(.top, 36).padding(.horizontal, 40).padding(.bottom, 40)
      if passcodeEnabled {
        RColor.separator.frame(height: 1)
        Button { dismiss(); onRestore() } label: {
          RText("Restore", .title20, weight: .bold, color: .blue50)
            .frame(maxWidth: .infinity).padding(21)
        }.buttonStyle(.pressAnimation())
      }
      RColor.separator.frame(height: 1)
      Button { dismiss() } label: {
        RText("Dismiss", .title20, weight: .bold, color: RColor.labelSecondary)
          .frame(maxWidth: .infinity).padding(21)
      }.buttonStyle(.pressAnimation())
      RColor.separator.frame(height: 1)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfaceSecondaryElevated)
    .presentationDetents([.height(370)])
    .presentationDragIndicator(.visible)
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { passcodeEnabled = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
    }
  }
}
