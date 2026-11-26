// Port of src/screens/RestoreSheet.tsx
// RestoreSheet.tsx:27-40: surfaceSecondary sheet, navigation stack.
// ChooseBackupStep.tsx:47-53,77-143: inset 19/top 12, 72pt image, title, 52pt menu rows with 18pt corners and
// 44pt between menus. RestoreCloudStep.tsx: password step, decrypt, restore, then onboarding / wallet screen.
// Files come from CloudBackupService; a row's trash button deletes that file after confirmation.
import SwiftUI

struct RestoreSheet: View {
  /// Called after wallets were restored (the sheet dismisses itself first); hosts use it to dismiss their own presentation.
  var onRestored: (() -> Void)?
  @Environment(\.dismiss) private var dismiss
  @State private var phase: Phase = .loading
  @State private var path: [String] = []
  @State private var pendingDelete: CloudBackupFile?
  @State private var deleteFailure: String?
  private enum Phase { case loading, loaded([CloudBackupFile]), failed(String) }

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
          RestorePasswordStep(file: file) {
            dismiss()
            onRestored?()
          }
        }
      }
      .task { await refresh() }
      .confirmationDialog(L.t("settings.confirm_delete_backups_description", ["cloudPlatform": "iCloud"]),
                          isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                          titleVisibility: .visible, presenting: pendingDelete) { file in
        Button(L.t("settings.confirm_delete_backups"), role: .destructive) { delete(file) }
        Button(L.t("button.cancel"), role: .cancel) {}
      }
      .alert(L.t("back_up.cloud.backup_failed"), isPresented: Binding(get: { deleteFailure != nil }, set: { if !$0 { deleteFailure = nil } })) {
        Button(L.t("button.ok"), role: .cancel) {}
      } message: {
        Text(deleteFailure ?? "")
      }
    }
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
    case .failed(let message):
      VStack(alignment: .leading, spacing: 44) {
        VStack(alignment: .leading, spacing: 8) {
          menuRow(L.t("back_up.cloud.failed_to_fetch_backups"))
          caption(message)
        }
        refreshRow(L.t("back_up.cloud.retry"))
      }
    case .loaded(let files) where files.isEmpty:
      VStack(spacing: 44) {
        menuRow(L.t("back_up.cloud.no_backups"))
        refreshRow(L.t("back_up.cloud.refresh"))
      }
    case .loaded(let files):
      VStack(alignment: .leading, spacing: 44) {
        VStack(alignment: .leading, spacing: 8) {
          fileRow(files[0], title: L.t("back_up.cloud.most_recent_backup"), icon: "icloud.and.arrow.down")
          caption(L.t("back_up.cloud.latest_backup", ["date": Self.format(files[0].date, "M/d/yy 'at' h:mm a")]))
        }
        VStack(alignment: .leading, spacing: 24) {
          VStack(alignment: .leading, spacing: 8) {
            caption(L.t("back_up.cloud.older_backups"))
            ForEach(files.dropFirst()) { file in
              fileRow(file, title: L.t("back_up.cloud.older_backups_title", [
                "date": Self.format(file.date, "M/d/yy"), "time": Self.time(file.date),
              ]))
            }
            if files.count == 1 { menuRow(L.t("back_up.cloud.no_older_backups")) }
          }
          refreshRow(L.t("back_up.cloud.refresh"))
        }
      }
    }
  }

  private func caption(_ text: String) -> some View {
    RText(text, RainbowType(size: 13, lineHeight: 18, tracking: 0.5, weight: .semibold), token: .labelTertiary)
      .padding(.horizontal, 16)
  }

  private func refreshRow(_ title: String) -> some View {
    Button { Task { await refresh() } } label: { menuRow(title) }
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func fileRow(_ file: CloudBackupFile, title: String, icon: String? = nil) -> some View {
    HStack(spacing: 0) {
      Button { path.append(file.name) } label: {
        HStack(spacing: 8) {
          if let icon { Image(systemName: icon).foregroundStyle(RColor.blue) }
          RText(title, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .blue)
          Spacer(minLength: 0)
        }
        .padding(.leading, 16).frame(height: 52).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      Button { pendingDelete = file } label: {
        Image(systemName: "trash").foregroundStyle(RColor.labelTertiary)
          .frame(width: 52, height: 52).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(L.t("button.delete"))
    }
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
    .rainbowShadow(RShadow.s12)
  }

  private func menuRow(_ title: String) -> some View {
    HStack {
      RText(title, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60)
      Spacer()
    }
    .padding(.horizontal, 16).frame(height: 52)
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
    .rainbowShadow(RShadow.s12)
    .contentShape(Rectangle())
  }

  private func refresh() async {
    phase = .loading
    let result = await Task.detached { () -> Result<[CloudBackupFile], Error> in
      guard CloudBackupService.available else { return .failure(CloudBackupError.unavailable) }
      return Result { try CloudBackupService.list() }
    }.value
    switch result {
    case .success(let files): phase = .loaded(files.sorted { $0.date > $1.date })
    case .failure(let error): phase = .failed(error.localizedDescription)
    }
  }

  private func delete(_ file: CloudBackupFile) {
    Task {
      do {
        try await Task.detached(operation: { try CloudBackupService.delete(file) }).value
      } catch {
        deleteFailure = error.localizedDescription
      }
      await refresh()
    }
  }

  private static func format(_ date: Date, _ pattern: String) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = pattern
    return formatter.string(from: date)
  }

  private static func time(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }
}

// RestoreCloudStep.tsx:107-267
private struct RestorePasswordStep: View {
  let file: CloudBackupFile
  let onRestored: () -> Void
  @Environment(AppModel.self) private var app
  @State private var password = ""
  @State private var incorrectPassword = false
  @State private var isRestoring = false
  @State private var failure: String?
  @FocusState private var focused: Bool

  private var trimmed: String { password.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var validPassword: Bool { isCloudBackupPasswordValid(trimmed) }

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
          isInvalid: incorrectPassword, isEditable: !isRestoring, contentType: .password, submitLabel: .done
        ) { if validPassword { restore() } }
          .focused($focused)
          .onChange(of: password) { incorrectPassword = false }
        if incorrectPassword {
          Text(L.t("back_up.restore_cloud.incorrect_password"))
            .font(.custom(RainbowWeight.medium.rawValue, size: 16))
            .foregroundStyle(RColor.Legacy.red)
            .padding(.top, 4)
        }

        BackupRainbowButton(
          label: isRestoring ? L.t("back_up.cloud.restoration_in_progress")
            : L.t("back_up.cloud.restore_from_platform", ["cloudPlatformName": "iCloud"]),
          systemImage: "icloud.and.arrow.down", enabled: validPassword && !isRestoring, isLoading: isRestoring,
          action: restore
        ).padding(.top, 16)
      }
      .padding(.horizontal, 24).padding(.top, 12)
    }
    .scrollDismissesKeyboard(.interactively)
    .rainbowBackground(.surfaceSecondary)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(isRestoring)
    .interactiveDismissDisabled(isRestoring)
    .task { focused = true }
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
    // RestoreCloudStep.tsx:92 trims the password; also accept the exact input in case the backup was created with edge whitespace.
    let candidates = password == trimmed ? [password] : [trimmed, password]
    let file = file
    Task { @MainActor in
      defer { isRestoring = false }
      do {
        let parsed = try await Task.detached { () throws -> CloudBackupPayload.Parsed in
          var decryptionError: Error = CloudBackupError.decryptionFailed
          for candidate in candidates {
            do {
              return try CloudBackupPayload.parse(try CloudBackupService.read(file, password: candidate))
            } catch CloudBackupError.decryptionFailed {
              decryptionError = CloudBackupError.decryptionFailed
            }
          }
          throw decryptionError
        }.value
        let previousIDs = Set(app.wallets.map(\.id))
        let previousCloud = Set(app.wallets.filter { $0.backedUp == true && $0.backupType == BackupProvider.cloud.rawValue }.map(\.id))
        let previousManual = Set(app.wallets.filter { $0.backedUp == true && $0.backupType == BackupProvider.manual.rawValue }.map(\.id))
        let hadWallets = !previousIDs.isEmpty
        _ = try await CloudBackupPayload.restore(parsed, into: app)
        let restoredIDs = Set(app.wallets.map(\.id)).subtracting(previousIDs)
        app.markBackedUp(restoredIDs, type: .cloud, date: file.date, file: file.name)
        app.markBackedUp(previousCloud, type: .cloud, date: file.date, file: file.name)
        app.markBackedUp(previousManual, type: .manual, date: file.date, file: file.name)
        BackupsStore.backupProvider = .cloud
        // RestoreCloudStep.tsx:122-126: first wallets continue onboarding; otherwise return to the wallet screen.
        if !hadWallets { await app.navigateAfterOnboarding() }
        onRestored()
      } catch CloudBackupError.decryptionFailed {
        incorrectPassword = true
      } catch {
        failure = error.localizedDescription
      }
    }
  }
}
