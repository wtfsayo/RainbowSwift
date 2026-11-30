// Port of src/state/sync/SessionEntryPromptSync.tsx
import SwiftUI
import StoreKit

private enum SessionEntryPromptState {
  static var started = false
}

struct SessionEntryPromptSync: ViewModifier {
  @Environment(AppModel.self) private var app
  @Environment(\.requestReview) private var requestReview
  @Environment(AppRouter.self) private var router
  @State private var showBackup = false
  @State private var unlockedIcon: SettingsAppIcon?
  @State private var showIconSettings = false
  @State private var openSettingsAfterUnlock = false

  func body(content: Content) -> some View {
    content
      .task(id: "\(app.onboardingComplete):\(router.sheet?.id ?? ""):\(app.account?.id.uuidString ?? "")") {
        // RN state/sync/SessionEntryPromptSync.tsx suppresses prompts in tests.
        guard app.onboardingComplete, !AppEnvironment.isTest, !SessionEntryPromptState.started, router.sheet == nil,
              let account = app.account else { return }
        SessionEntryPromptState.started = true
        if BackupsStore.shouldPrompt(account: account, isDamaged: app.walletService.isDamaged(account)) {
          showBackup = true
          return
        }
        ReviewPrompt.handle(.viewedWalletScreen) { requestReview() }
        unlockedIcon = await SettingsAppIcon.checkUnlocks(wallets: app.wallets)
      }
      // Routes.ios.tsx:229,291; config.tsx:139-157,190-195 use the native scroll interaction default.
      .panModalSheet(isPresented: $showBackup, onDismiss: {
        BackupsStore.recordPromptDismissal()
        ReviewPrompt.handle(.viewedWalletScreen) { requestReview() }
      }, longFormHeight: .fixed(BackupsStore.backupProvider == nil ? 550 : 424),
         background: RColor.surfaceSecondary, handleStyle: .sheet) {
        if BackupsStore.backupProvider == .cloud {
          BackupPrompt(variant: .cloud) { showBackup = false }
        } else if BackupsStore.backupProvider == .manual {
          BackupPrompt(variant: .manual) { showBackup = false }
        } else {
          BackupChoicePrompt { showBackup = false }
        }
      }
      .panModalSheet(item: $unlockedIcon, onDismiss: {
        if openSettingsAfterUnlock { openSettingsAfterUnlock = false; showIconSettings = true }
      }, longFormHeight: .content, background: RColor.surfacePrimary,
         handleStyle: .sheet) { icon in
        AppIconUnlockSheet(icon: icon) {
          openSettingsAfterUnlock = true
          unlockedIcon = nil
        }
      }
      .panModalSheet(isPresented: $showIconSettings, backdropOpacity: 1, showsHandle: false,
                     springDamping: 1) { SettingsSheet(openAppIcons: true) }
  }
}

struct AppIconUnlockSheet: View {
  let icon: SettingsAppIcon
  let openSettings: () -> Void

  var body: some View {
    VStack(spacing: 36) {
      VStack(spacing: 24) {
        if let image = UIImage(named: icon.id) {
          Image(uiImage: image).resizable().frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .shadow(color: Color(hex: icon.accent).opacity(0.3), radius: 18, y: 4)
        }
        RText(L.t("app_icon_unlock_sheet.\(icon.id)_title"), .heading22, weight: .heavy, align: .center)
        RText(L.t("app_icon_unlock_sheet.\(icon.id)_description"), RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .regular), token: .labelTertiary, align: .center)
      }.padding(.horizontal, 20)
      Button(action: openSettings) {
        RText(L.t("app_icon_unlock_sheet.button"), .title20, weight: .heavy, color: Color(hex: icon.accent))
          .frame(maxWidth: .infinity).frame(height: 56)
          .background(Color(hex: icon.accent).opacity(0.06), in: Capsule())
      }.buttonStyle(.plain)
    }.padding(.horizontal, 20).padding(.top, 36).padding(.bottom, 20)
      .background(RColor.surfacePrimary)
      .panModalContent()
  }
}
