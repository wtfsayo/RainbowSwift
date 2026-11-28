// Port of src/features/backup/components/BackupCloudStep.tsx
// (+ hooks/usePasswordValidation.ts)
// BackupCloudStep.tsx:104-186: inset 24, 72pt image (-12 sides, 8 top, -24 bottom), 26pt heavy title,
// description with red bold "not", 46pt password fields (gap 12), 46pt backup button.
// Saves RN's {createdAt, secrets} encrypted with the password through CloudBackupService; BackupsStore.backupProvider
// becomes .cloud only after the file is written.
import SwiftUI

private let cloudBackupPasswordMinLength = 8

func isCloudBackupPasswordValid(_ password: String) -> Bool {
  password.utf16.count >= cloudBackupPasswordMinLength
}

struct CloudBackupCreateSheet: View {
  var onSuccess: (() -> Void)?
  var account: Account?
  var addToCurrentBackup: Bool
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var password = ""
  @State private var confirmPassword = ""
  @State private var isBackingUp = false
  @State private var cloudUnavailable = false
  @State private var failure: String?
  @FocusState private var focus: Field?
  private enum Field { case password, confirm }

  init(account: Account? = nil, addToCurrentBackup: Bool = true, onSuccess: (() -> Void)? = nil) {
    self.account = account
    self.addToCurrentBackup = addToCurrentBackup
    self.onSuccess = onSuccess
  }

  // usePasswordValidation.ts:19-37
  private var validPassword: Bool { password == confirmPassword && isCloudBackupPasswordValid(password) }

  private var passwordsMismatch: Bool {
    isCloudBackupPasswordValid(password) && isCloudBackupPasswordValid(confirmPassword)
      && confirmPassword.utf16.count >= password.utf16.count && password != confirmPassword
  }

  private var validationLabel: String {
    if validPassword { return "" }
    if password.utf16.count < cloudBackupPasswordMinLength {
      return L.t("back_up.cloud.password.minimum_characters", ["minimumLength": "\(cloudBackupPasswordMinLength)"])
    }
    return passwordsMismatch ? L.t("back_up.cloud.password.passwords_dont_match") : ""
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        VStack(alignment: .leading, spacing: 8) {
          Image("WalletsAndBackup").resizable().frame(width: 72, height: 72)
            .padding(.leading, -12).padding(.top, 8).padding(.bottom, -24)
          VStack(alignment: .leading, spacing: 12) {
            Text(L.t("back_up.cloud.password.choose_a_password"))
              .font(.custom(RainbowWeight.heavy.rawValue, size: 26))
              .tracking(0.6).foregroundStyle(RColor.Legacy.dark)
              .padding(.top, 12)
            Text("\(L.t("back_up.cloud.password.a_password_youll_remember_part_one")) \(Text(L.t("back_up.cloud.password.not")).font(.custom(RainbowWeight.bold.rawValue, size: 16)).foregroundStyle(RColor.Legacy.red)) \(L.t("back_up.cloud.password.a_password_youll_remember_part_two"))")
              .font(.custom(RainbowWeight.medium.rawValue, size: 16))
              .lineSpacing(6)
              .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.5))
              .fixedSize(horizontal: false, vertical: true)
          }
        }.padding(.bottom, 16)

        VStack(spacing: 12) {
          BackupPasswordField(
            placeholder: L.t("back_up.cloud.password.backup_password"), text: $password,
            isInvalid: !password.isEmpty && !isCloudBackupPasswordValid(password) && focus != .password,
            isEditable: !isBackingUp, contentType: .newPassword, submitLabel: .next, testID: "password-input"
          ) { focus = .confirm }
            .focused($focus, equals: .password)
            .onChange(of: password) { confirmPassword = "" }
          if isCloudBackupPasswordValid(password) {
            BackupPasswordField(
              placeholder: L.t("back_up.cloud.password.confirm_placeholder"), text: $confirmPassword,
              isInvalid: passwordsMismatch, isEditable: !isBackingUp, contentType: nil, submitLabel: .done,
              testID: "confirm-password-input"
            ) { backUp() }
              .focused($focus, equals: .confirm)
          }
          if !validationLabel.isEmpty {
            Text(validationLabel)
              .font(.custom(RainbowWeight.medium.rawValue, size: 16))
              .foregroundStyle(passwordsMismatch ? RColor.Legacy.red : RColor.labelQuaternary)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }

        BackupRainbowButton(
          label: isBackingUp ? L.t("back_up.cloud.backing_up") : L.t("back_up.cloud.back_up_to_platform", ["cloudPlatformName": "iCloud"]),
          systemImage: "icloud.and.arrow.up", enabled: validPassword && !isBackingUp, isLoading: isBackingUp,
          testID: "backup-button", action: backUp
        ).padding(.top, 16)
      }
      .padding(.horizontal, 24).padding(.top, 12)
    }
    .scrollDismissesKeyboard(.interactively)
    .rainbowBackground(.surfaceSecondary)
    .interactiveDismissDisabled(isBackingUp)
    .task { focus = .password }
    .alert(L.t("back_up.cloud.backup_failed"), isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: {
      Text(failure ?? "")
    }
    .alert(L.t("modal.back_up.alerts.cloud_not_enabled.label"), isPresented: $cloudUnavailable) {
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.show_me")) {
        if let url = URL(string: "https://support.apple.com/en-us/HT204025") { openURL(url) }
      }
      Button(L.t("modal.back_up.alerts.cloud_not_enabled.no_thanks"), role: .cancel) {}
    } message: {
      Text(L.t("modal.back_up.alerts.cloud_not_enabled.description"))
    }
  }

  private func backUp() {
    guard validPassword, !isBackingUp else { return }
    isBackingUp = true
    focus = nil
    let password = password
    Task { @MainActor in
      defer { isBackingUp = false }
      guard await Task.detached(operation: { CloudBackupService.available }).value else {
        cloudUnavailable = true
        return
      }
      do {
        try await Self.createBackup(app: app, account: account, password: password, addToCurrentBackup: addToCurrentBackup)
        onSuccess?()
        dismiss()
      } catch {
        failure = error.localizedDescription
      }
    }
  }

  @MainActor
  static func createBackup(app: AppModel, account: Account?, password: String, addToCurrentBackup: Bool = true) async throws {
    let date = Date()
    let accounts = app.wallets.filter {
      !$0.isReadOnly && $0.ledgerDeviceID == nil &&
      (account == nil || $0.id == account?.id || (account?.groupID != nil && $0.groupID == account?.groupID))
    }
    let data = try await CloudBackupPayload.make(app: app, account: account, now: date)
    let existing = account != nil && addToCurrentBackup
      ? try await Task.detached { try CloudBackupService.list().first }.value : nil
    let file: String
    let backupDate: Date
    if account != nil, addToCurrentBackup, let existing {
      try await Task.detached { try CloudBackupService.addWallet(data, password: password, to: existing) }.value
      file = existing.name
      backupDate = existing.date
    } else {
      try await Task.detached { try CloudBackupService.save(data, password: password) }.value
      file = "backup_\(Int64((date.timeIntervalSince1970 * 1000).rounded())).json"
      backupDate = date
    }
    try LocalBackupPassword.save(password)
    app.markBackedUp(Set(accounts.map(\.id)), type: .cloud, date: backupDate, file: file)
    BackupsStore.backupProvider = .cloud
  }
}

// MARK: - Shared controls (PasswordField.tsx, RainbowButton backup type)

/// components/fields/PasswordField.tsx:36-110: 46pt, radius 16, padding 19 / 40, semibold large text, invalid badge.
struct BackupPasswordField: View {
  @Environment(\.colorScheme) private var colorScheme
  let placeholder: String
  @Binding var text: String
  var isInvalid = false
  var isEditable = true
  var contentType: UITextContentType? = .password
  var submitLabel: SubmitLabel = .done
  var testID: String?
  var onSubmit: () -> Void = {}

  var body: some View {
    ZStack(alignment: .trailing) {
      SecureField("", text: $text, prompt: Text(placeholder).foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.4)))
        .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
        .foregroundStyle(RColor.label)
        .textContentType(contentType)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(submitLabel)
        .onSubmit(onSubmit)
        .disabled(!isEditable)
        .padding(.leading, 19).padding(.trailing, 40)
        .accessibilityIdentifier(testID ?? "")
      if isInvalid {
        Image(systemName: "exclamationmark.circle.fill")
          .font(.system(size: 22)).foregroundStyle(RColor.Legacy.red)
          .background {
            Circle()
              .fill(.white)
              .shadow(
                color: colorScheme == .dark ? RColor.Legacy.shadow.opacity(0.1) : RColor.Legacy.red.opacity(0.4),
                radius: 6, x: 0, y: 4
              )
          }
          .padding(.trailing, 12).accessibilityHidden(true)
      }
    }
    .frame(height: 46)
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 16))
    .rainbowShadow(RShadow.s12)
  }
}

/// RainbowButton.tsx + RainbowButtonBackground.tsx `backup` type: 46pt capsule, #14C7FF → #7654FF → #930AFF;
/// disabled is a hairline-bordered capsule with 50% blueGreyDark label.
struct BackupRainbowButton: View {
  let label: String
  let systemImage: String
  var enabled: Bool
  var isLoading = false
  var testID: String?
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 5) {
        if isLoading { ProgressView().tint(.white) } else { RText("\u{1003BD}", .title20, weight: .heavy, color: enabled ? .white : RColor.Legacy.blueGreyDark.opacity(0.5)) }
        Text(label).lineLimit(1)
      }
      .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
      .tracking(0.6)
      .foregroundStyle(enabled || isLoading ? Color.white : RColor.Legacy.blueGreyDark.opacity(0.5))
      .frame(maxWidth: .infinity).frame(height: 46)
      .background {
        if enabled || isLoading {
          Capsule().fill(RadialGradient(
            gradient: Gradient(stops: [.init(color: Color(hex: 0x14C7FF), location: 0), .init(color: Color(hex: 0x7654FF), location: 0.774321),
                                       .init(color: Color(hex: 0x930AFF), location: 1)]),
            center: .center, startRadius: 0, endRadius: 260))
            // RainbowButtonBackground.tsx:72-82.
            .opacity(enabled ? 1 : 0.6)
            .overlay(Capsule().strokeBorder(RColor.Legacy.blueGreyDark, lineWidth: 1))
        } else {
          Capsule().strokeBorder(RColor.separatorSecondary, lineWidth: 1)
        }
      }
      .rainbowShadow(enabled ? RShadow.s12 : [])
      .contentShape(Capsule())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .disabled(!enabled)
    .accessibilityIdentifier(testID ?? "")
  }
}
