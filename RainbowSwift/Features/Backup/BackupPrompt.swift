// Port of src/features/backup/components/BackupSheet.tsx
// BackupSheet.tsx:19-55: manual / cloud prompt; record prompt on dismissal
// ManualBackupPrompt.tsx:45-102 / CloudBackupPrompt.tsx:50-124
// +-- inset horizontal 24, vertical 44
// |   +-- icon 72, gap 8, heading 26 bold, bottom 44
// |   +-- separator 1 / action 20 bold, vertical 24, scale .95
// |   +-- separator 1 / later 20 bold, vertical 24, scale .95 / separator 1
import SwiftUI

enum BackupPromptVariant {
  case cloud, manual
}

struct BackupPrompt: View {
  let variant: BackupPromptVariant
  let onDone: () -> Void
  let onBackup: (() -> Void)?
  @Environment(AppModel.self) private var app
  @State private var cloudUnavailable = false
  @Environment(\.openURL) private var openURL
  @State private var showingBackup = false
  @State private var showingCloudBackup = false
  @State private var latestBackup: Date?
  @State private var cloudFailure: String?
  @State private var isBackingUpToCloud = false

  init(variant: BackupPromptVariant, onDone: @escaping () -> Void) {
    self.variant = variant
    self.onDone = onDone
    self.onBackup = nil
  }

  init(variant: BackupPromptVariant, onDone: @escaping () -> Void, onBackup: @escaping () -> Void) {
    self.variant = variant
    self.onDone = onDone
    self.onBackup = onBackup
  }

  var body: some View {
    Group {
      switch variant {
      case .manual:
        VStack(spacing: 0) {
          VStack(spacing: 8) {
            Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72)
            RText(L.t("back_up.manual.backup_manually_now"), .heading26, weight: .bold, align: .center)
          }.padding(.horizontal, 24).padding(.bottom, 44)
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
          Button {
            if let onBackup { onBackup() }
            else if app.account != nil { showingBackup = true }
          } label: {
            RText(L.t("back_up.manual.back_up_now"), .title20, weight: .bold, token: .action)
              .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
          Button(action: onDone) {
            RText(L.t("back_up.manual.already_backed_up"), .title20, weight: .bold, token: .labelSecondary)
              .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
        }.padding(.horizontal, 24).padding(.vertical, 44)
          .background(RColor.surfaceSecondary)
      case .cloud:
        VStack(spacing: 0) {
          VStack(spacing: 8) {
            Image("WalletsAndBackup").resizable().frame(width: 72, height: 72)
            RText(L.t("back_up.cloud.add_wallet_to_cloud_backups"), .heading26, weight: .bold, align: .center)
          }
          .padding(.horizontal, 24).padding(.bottom, 44)
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
          Button {
            guard let account = app.account, !isBackingUpToCloud else { return }
            guard CloudBackupService.available else { cloudUnavailable = true; return }
            isBackingUpToCloud = true
            Task { @MainActor in
              defer { isBackingUpToCloud = false }
              do {
                if let password = try LocalBackupPassword.load(), !password.isEmpty {
                  try await CloudBackupCreateSheet.createBackup(app: app, account: account, password: password)
                  onDone()
                } else {
                  showingCloudBackup = true
                }
              } catch {
                cloudFailure = error.localizedDescription
              }
            }
          } label: {
            HStack(spacing: 5) {
              RText("\u{1003BD}", .title20, weight: .bold, token: .action)
              RText(L.t("back_up.cloud.back_to_cloud_platform_now", ["cloudPlatform": "iCloud"]), .title20, weight: .bold, token: .action)
            }.rainbowForeground(.action)
              .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
          Button(action: onDone) {
            RText(L.t("back_up.cloud.mayber_later"), .title20, weight: .bold, token: .labelSecondary)
              .frame(maxWidth: .infinity).padding(.vertical, 24).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
          if let latestBackup {
            RText(L.t("back_up.cloud.latest_backup", ["date": Self.formatBackupDate(latestBackup)]), .sub15, weight: .medium, token: .labelTertiary)
              .frame(maxWidth: .infinity).padding(.vertical, 24)
          }
        }
        .padding(.horizontal, 24).padding(.vertical, 44)
        .background(RColor.surfaceSecondary)
      }
    }
    .rainbowBackgroundMode(.surfaceSecondary)
    .task {
      guard case .cloud = variant else { return }
      latestBackup = await Task.detached {
        (try? CloudBackupService.list())?.compactMap(\.lastModified).max()
      }.value
    }
    .sheet(isPresented: $showingBackup, onDismiss: onDone) {
      if let account = app.account {
        WalletBackupFlow(groupID: account.groupID ?? account.id)
      }
    }
    .sheet(isPresented: $showingCloudBackup) {
      CloudBackupCreateSheet(account: app.account, onSuccess: onDone)
    }
    .alert(L.t("back_up.cloud.backup_failed"), isPresented: Binding(get: { cloudFailure != nil }, set: { if !$0 { cloudFailure = nil } })) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: { Text(cloudFailure ?? "") }
    .alert(L.t("modal.back_up.alerts.cloud_not_enabled.label"), isPresented: $cloudUnavailable) {
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.show_me")) {
        if let url = URL(string: "https://support.apple.com/en-us/HT204025") { openURL(url) }
      }
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.no_thanks"), role: .cancel) {}
    } message: {
      Text(L.t("modal.back_up.alerts.cloud_not_enabled.description"))
    }
  }

  private static func formatBackupDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "M/d/yy 'at' h:mm a"
    return formatter.string(from: date)
  }
}

// BackupWalletPrompt.tsx:9-29 / BackupOptionRow.tsx:34-78.
struct BackupChoicePrompt: View {
  let onDone: () -> Void
  @Environment(AppModel.self) private var app
  @State private var showingBackup = false
  @State private var cloudUnavailable = false
  @State private var showingCloudBackup = false
  @Environment(\.openURL) private var openURL

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText(L.t("back_up.cloud.how_would_you_like_to_backup"), .heading26, weight: .bold, align: .center)
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.bottom, 44)
      RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
      Button {
        if CloudBackupService.available { showingCloudBackup = true }
        else { cloudUnavailable = true }
      } label: {
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 12) {
            Image("WalletsAndBackup").resizable().frame(width: 72, height: 72).padding(.bottom, -8)
            RText(L.t("back_up.cloud.cloud_backup"), RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), weight: .heavy)
            RText(L.t("back_up.cloud.recommended_for_beginners") + " " + L.t("back_up.cloud.choose_backup_cloud_description", ["cloudPlatform": "iCloud"]), .deprecated14, weight: .medium, token: .labelSecondary)
          }
          Spacer(minLength: 0)
          Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 7, height: 16).foregroundStyle(RColor.Legacy.dark)
        }.padding(.top, 24).padding(.bottom, 36).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
      RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
      Button {
        if app.account != nil { showingBackup = true }
      } label: {
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 12) {
            Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72).padding(.bottom, -8)
            RText(L.t("back_up.cloud.manual_backup"), RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), weight: .heavy)
            RText(L.t("back_up.cloud.choose_backup_manual_description"), .deprecated14, weight: .medium, token: .labelSecondary)
          }
          Spacer(minLength: 0)
          Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 7, height: 16).foregroundStyle(RColor.Legacy.dark)
        }.padding(.top, 24).padding(.bottom, 36).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
    }
    .padding(.horizontal, 24).padding(.vertical, 44)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfaceSecondary)
    .sheet(isPresented: $showingBackup, onDismiss: onDone) {
      if let account = app.account { SettingsSheet(route: .secretWarning(account)) }
    }
    .sheet(isPresented: $showingCloudBackup) { CloudBackupCreateSheet() }
    .alert(L.t("modal.back_up.alerts.cloud_not_enabled.label"), isPresented: $cloudUnavailable) {
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.show_me")) {
        if let url = URL(string: "https://support.apple.com/en-us/HT204025") { openURL(url) }
      }
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.no_thanks"), role: .cancel) {}
    } message: {
      Text(L.t("modal.back_up.alerts.cloud_not_enabled.description"))
    }
  }
}
