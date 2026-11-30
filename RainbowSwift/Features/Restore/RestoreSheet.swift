// Port of src/screens/RestoreSheet.tsx
// RestoreSheet.tsx:27-40: surfaceSecondary sheet, navigation stack.
// ChooseBackupStep.tsx:47-143: inset 19/top 12, 72pt image, title, menu rows with 18pt corners and
// 44pt between menus. RestoreCloudStep.tsx: password step, decrypt, restore, then onboarding / wallet screen.
import SwiftUI

struct RestoreSheet: View {
  /// Called after wallets were restored (the sheet dismisses itself first); hosts use it to dismiss their own presentation.
  var onRestored: (() -> Void)?
  @Environment(\.dismiss) private var dismiss
  @State private var phase: Phase = .loading
  @State private var path: [String] = []
  @State private var isRestoring = false
  private enum Phase { case loading, loaded([CloudBackupFile]), failed }

  init(onRestored: (() -> Void)? = nil) {
    self.onRestored = onRestored
  }

  private var files: [CloudBackupFile] {
    if case .loaded(let files) = phase { files } else { [] }
  }

  var body: some View {
    NavigationStack(path: $path) {
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          VStack(alignment: .leading, spacing: 8) {
            Image("WalletsAndBackup").resizable().frame(width: 72, height: 72)
              .padding(.leading, -12).padding(.top, 8).padding(.bottom, -24)
            Text(L.t("back_up.cloud.choose_backup"))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
              .tracking(0.6).foregroundStyle(RColor.Legacy.dark)
              .padding(.top, 15).padding(.bottom, 12)
          }.padding(.bottom, 16)
          content
        }.padding(.horizontal, 19).padding(.top, 12)
      }
      .rainbowBackground(.surfaceSecondary)
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: String.self) { name in
        if let file = files.first(where: { $0.name == name }) {
          RestorePasswordStep(file: file, onRestoringChange: { isRestoring = $0 }) {
            dismiss()
            onRestored?()
          }
        }
      }
      .task { await refresh() }
    }
    .panModalDismissDisabled(isRestoring)
  }

  @ViewBuilder private var content: some View {
    switch phase {
    case .loading:
      HStack {
        ProgressView()
        Text(L.t("back_up.cloud.fetching_backups", ["cloudPlatformName": "iCloud"]))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 18))
          .foregroundStyle(RColor.Legacy.blueGreyDark)
      }.frame(maxWidth: .infinity).padding(.top, 40)
    case .failed:
      VStack(alignment: .leading, spacing: 44) {
        menuRow(L.t("back_up.cloud.failed_to_fetch_backups"), height: 60)
        refreshRow(L.t("back_up.cloud.retry"))
      }
    case .loaded(let files) where files.isEmpty:
      VStack(spacing: 44) {
        menuRow(L.t("back_up.cloud.no_backups"))
        refreshRow(L.t("back_up.cloud.refresh"))
      }
    case .loaded(let files):
      VStack(alignment: .leading, spacing: 44) {
        VStack(alignment: .leading, spacing: 0) {
          fileRow(files[0], title: L.t("back_up.cloud.most_recent_backup"), icon: "􀣔")
          RText(L.t("back_up.cloud.latest_backup", ["date": files[0].lastModified.map { Self.backupFormatter.string(from: $0) } ?? "Unknown Date"]),
                RainbowType(size: 14, lineHeight: 19, tracking: 0, weight: .regular), token: .secondary60)
            .padding(.horizontal, 16).padding(.top, 17)
        }
        VStack(alignment: .leading, spacing: 24) {
          VStack(alignment: .leading, spacing: 8) {
            RText(L.t("back_up.cloud.older_backups"),
                  RainbowType(size: 16, lineHeight: 22, tracking: 0, weight: .bold), token: .secondary60)
              .padding(.horizontal, 16).padding(.bottom, 12)
            VStack(spacing: 0) {
              ForEach(Array(files.dropFirst().enumerated()), id: \.element.id) { index, file in
                if index > 0 { Capsule().rainbowForeground(.divider60).frame(height: 2) }
                fileRow(file, title: L.t("back_up.cloud.older_backups_title", [
                  "date": Self.dateFormatter.string(from: file.date), "time": Self.timeFormatter.string(from: file.date),
                ]), surface: false)
              }
              if files.count == 1 { menuRow(L.t("back_up.cloud.no_older_backups"), surface: false) }
            }
            .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
            .rainbowShadow(RShadow.s12)
          }
          refreshRow(L.t("back_up.cloud.refresh"))
        }
      }
    }
  }

  private func refreshRow(_ title: String) -> some View {
    Button { Task { await refresh() } } label: { menuRow(title) }
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func fileRow(_ file: CloudBackupFile, title: String, icon: String? = nil, surface: Bool = true) -> some View {
    Button { path.append(file.name) } label: {
      HStack(spacing: 8) {
        if let icon { RText(icon, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .blue) }
        RText(title, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .blue)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
      .background(surface ? RColor.surfaceSecondaryElevated : .clear, in: RoundedRectangle(cornerRadius: 18))
      .rainbowShadow(surface ? RShadow.s12 : [])
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func menuRow(_ title: String, height: CGFloat = 52, surface: Bool = true) -> some View {
    HStack {
      RText(title, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60)
      Spacer()
    }
    .padding(.horizontal, 16).frame(height: height)
    .background(surface ? RColor.surfaceSecondaryElevated : .clear, in: RoundedRectangle(cornerRadius: 18))
    .rainbowShadow(surface ? RShadow.s12 : [])
    .contentShape(Rectangle())
  }

  private func refresh() async {
    phase = .loading
    guard await CloudBackupService.isAvailable() else {
      phase = .failed
      return
    }
    let result = await Task.detached { () -> Result<[CloudBackupFile], Error> in
      return Result { try CloudBackupService.list() }
    }.value
    switch result {
    case .success(let files):
      phase = .loaded(files)
    case .failure: phase = .failed
    }
  }

  private static let backupFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "M/d/yy 'at' h:mm a"
    return formatter
  }()
  private static let dateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "M/d/yy"
    return formatter
  }()
  private static let timeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    return formatter
  }()
}

// RestoreCloudStep.tsx:107-267
struct RestorePasswordStep: View {
  let file: CloudBackupFile
  let onRestored: () -> Void
  var onRestoringChange: (Bool) -> Void

  init(file: CloudBackupFile, onRestoringChange: @escaping (Bool) -> Void = { _ in },
       onRestored: @escaping () -> Void) {
    self.file = file
    self.onRestoringChange = onRestoringChange
    self.onRestored = onRestored
  }
  @Environment(AppModel.self) private var app
  @Environment(\.onboardingNotificationHandoff) private var notificationHandoff
  @State private var password = ""
  @State private var incorrectPassword = false
  @State private var isRestoring = false
  @State private var failure: String?
  @FocusState private var focused: Bool

  private var trimmed: String { password.trimmingCharacters(in: .whitespacesAndNewlines) }

  private var validPassword: Bool { isCloudBackupPasswordValid(password) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        VStack(alignment: .leading, spacing: 8) {
          Image("WalletsAndBackup").resizable().frame(width: 72, height: 72)
            .padding(.leading, -12).padding(.top, 8).padding(.bottom, -24)
          VStack(alignment: .leading, spacing: 4) {
            Text(L.t("back_up.cloud.password.enter_backup_password"))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
              .tracking(0.6).foregroundStyle(RColor.Legacy.dark)
              .padding(.top, 12)
            Text(L.t("back_up.cloud.password.to_restore_from_backup"))
              .font(.custom(RainbowWeight.medium.rawValue, size: 16))
              .lineSpacing(6)
              .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.5))
              .fixedSize(horizontal: false, vertical: true)
          }
        }.padding(.bottom, 16)

        BackupPasswordField(
          placeholder: L.t("back_up.restore_cloud.backup_password_placeholder"), text: $password,
          isInvalid: incorrectPassword, isEditable: !isRestoring, contentType: .password, submitLabel: .next
        ) { if validPassword { restore() } }
          .focused($focused)
          .onChange(of: password) { incorrectPassword = false }

        BackupRainbowButton(
          label: isRestoring ? L.t("back_up.cloud.restoration_in_progress")
            : L.t("back_up.cloud.restore_from_platform", ["cloudPlatformName": "iCloud"]),
          enabled: validPassword && !isRestoring, isLoading: isRestoring,
          action: restore
        ).padding(.top, 16)
      }
      .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
    }
    .scrollDismissesKeyboard(.interactively)
    .rainbowBackground(.surfaceSecondary)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(isRestoring)
    .interactiveDismissDisabled(isRestoring)
    .panModalDismissDisabled(isRestoring)
    .onChange(of: isRestoring) { _, value in onRestoringChange(value) }
    .task {
      focused = true
      do {
        if let saved = try LocalBackupPassword.load(), password.isEmpty { password = saved }
      } catch {
        failure = error.localizedDescription
      }
    }
    .alert(L.t("back_up.restore_cloud.error_while_restoring"), isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: {
      Text(failure ?? "")
    }
  }

  private func restore() {
    guard validPassword, !isRestoring else { return }
    isRestoring = true
    focused = false
    let password = trimmed
    let file = file
    Task { @MainActor in
      defer { isRestoring = false }
      do {
        let parsed = try await Task.detached {
          try CloudBackupPayload.parse(CloudBackupService.read(file, password: password))
        }.value
        let previousIDs = Set(app.wallets.map(\.id))
        let previousCloud = Set(app.wallets.filter { $0.backedUp == true && $0.backupType == BackupProvider.cloud.rawValue }.map(\.id))
        let previousManual = Set(app.wallets.filter { $0.backedUp == true && $0.backupType == BackupProvider.manual.rawValue }.map(\.id))
        let hadWallets = !previousIDs.isEmpty
        _ = try await CloudBackupPayload.restore(parsed, into: app)
        try LocalBackupPassword.save(password)
        let restoredIDs = Set(app.wallets.map(\.id)).subtracting(previousIDs)
        app.markBackedUp(restoredIDs, type: .cloud, date: file.date, file: file.name)
        app.markBackedUp(previousCloud, type: .cloud, date: file.date, file: file.name)
        app.markBackedUp(previousManual, type: .manual, date: file.date, file: file.name)
        BackupsStore.backupProvider = .cloud
        // RestoreCloudStep.tsx:122-126: first wallets continue onboarding; otherwise return to the wallet screen.
        if !hadWallets, await app.navigateAfterOnboarding() { notificationHandoff() }
        onRestored()
      } catch CloudBackupError.decryptionFailed {
        incorrectPassword = true
      } catch {
        failure = error.localizedDescription
      }
    }
  }
}
