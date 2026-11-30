// Port of src/features/backup/components/BackupSheet.tsx
// BackupSheet.tsx:19-55: manual / cloud prompt; record prompt on dismissal
// ManualBackupPrompt.tsx:45-102 / CloudBackupPrompt.tsx:50-124
// +-- inset horizontal 24, vertical 44
// |   +-- icon 72, gap 8, heading 26 bold, bottom 44
// |   +-- separator 1 / action 20 bold, vertical 24, scale .95
// |   +-- separator 1 / later 20 bold, vertical 24, scale .95 / separator 1
import SwiftUI
@MainActor @Observable final class WalletBackupPromptRequest {
  static let shared = WalletBackupPromptRequest()
  var pending = false
}


enum BackupPromptVariant {
  case cloud, manual
}

struct BackupPrompt: View {
  let variant: BackupPromptVariant
  let onDone: () -> Void
  let onBackup: (() -> Void)?
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismissThen) private var dismissThen
  @State private var latestBackup: Result<Date?, Error>?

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
            else if let account = app.account {
              dismissThen { router.dismissThen { router.selectedTab = .wallet; router.presentSettings(.secretWarning(account)) } }
            }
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
            guard let account = app.account else { return }
            dismissThen { router.dismissThen { router.selectedTab = .wallet; router.presentSettings(.backup(account, addToCurrentBackup: true)) } }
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
          if case .success(let date?)? = latestBackup {
            RText(L.t("back_up.cloud.latest_backup", ["date": Self.formatBackupDate(date)]), .sub15, weight: .medium, token: .labelTertiary)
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
      let result = await Task.detached {
        Result { try CloudBackupService.list().compactMap(\.lastModified).max() }
      }.value
      latestBackup = result
      if case .failure(let error) = result {
        Log.error("[backup] Failed to list backups: \(error.localizedDescription)")
      }
    }
  }

  private static let backupDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "M/d/yy 'at' h:mm a"
    return formatter
  }()
  private static func formatBackupDate(_ date: Date) -> String {
    backupDateFormatter.string(from: date)
  }
}

// BackupWalletPrompt.tsx:9-29 / BackupOptionRow.tsx:34-78.
struct BackupChoicePrompt: View {
  let onDone: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismissThen) private var dismissThen
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @State private var cloudBackupsState = CloudBackupsState.shared

  private var cloudOptionUsesPrimaryLabel: Bool {
    switch cloudBackupsState.status {
    case .failedToInitialize, .notAvailable, .ready: return true
    default: return false
    }
  }

  private var cloudOptionDisabled: Bool {
    switch cloudBackupsState.status {
    case .ready, .notAvailable: return false
    default: return true
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText(L.t("back_up.cloud.how_would_you_like_to_backup"), .heading26, weight: .bold, align: .center)
        .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.bottom, 44)
      RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
      Button {
        guard let account = app.account else { return }
        dismissThen { router.dismissThen { router.selectedTab = .wallet; router.presentSettings(.backup(account, addToCurrentBackup: false)) } }
      } label: {
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 12) {
            Image("WalletsAndBackup").resizable().frame(width: 72, height: 72).padding(.horizontal, -12).padding(.bottom, -8)
            RText(
              L.t(cloudOptionUsesPrimaryLabel ? "back_up.cloud.cloud_backup" : "back_up.cloud.statuses.syncing"),
              RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy),
              weight: .heavy,
              token: cloudOptionUsesPrimaryLabel ? .label : .yellow
            )
            (Text(L.t("back_up.cloud.recommended_for_beginners"))
              .font(.custom(RainbowWeight.bold.rawValue, size: 14))
              .foregroundColor(RForeground.action.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light)))
             + Text(" " + L.t("back_up.cloud.choose_backup_cloud_description", ["cloudPlatform": "iCloud"]))
              .font(.custom(RainbowWeight.medium.rawValue, size: 14))
              .foregroundColor(RForeground.labelSecondary.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light))))
              .tracking(RainbowType.deprecated14.tracking)
              .modifier(CapsizeTrim(size: 14, lineHeight: 19))
          }
          Spacer(minLength: 0)
          Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 7, height: 16).foregroundStyle(RColor.Legacy.dark)
        }.padding(.top, 24).padding(.bottom, 36).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
        .disabled(cloudOptionDisabled)
      RColor.separatorSecondary.frame(height: 1).padding(.horizontal, -24)
      Button {
        guard let account = app.account else { return }
        dismissThen { router.dismissThen { router.selectedTab = .wallet; router.presentSettings(.secretWarning(account)) } }
      } label: {
        HStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 12) {
            Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72).padding(.horizontal, -12).padding(.bottom, -8)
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
  }
}
