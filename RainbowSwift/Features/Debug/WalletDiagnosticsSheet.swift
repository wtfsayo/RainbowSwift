// Port of src/features/debug/screens/WalletDiagnosticsSheet.tsx
// SimpleSheet surfacePrimaryElevated, padding 20
// |- Title 30 heavy, vertical padding 24
// |- UUID: title 20 heavy, description 13 semibold, gap 10; value 20 semibold, bottom 36
// |- App State: title/description gap 10, share action, bottom 36
// `- Wallet details: 20 heavy; key, label, address, masked secret, copy and restore; Got it bottom 16
//    Copy and restore use confirmation alerts; each keychain read requires device authentication.
import SwiftUI
import UIKit

struct WalletDiagnosticsSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var copied = false
  @State private var secretStatus: [UUID: String] = [:]
  @State private var shareFile: DiagnosticsShareFile?
  @State private var shareError: String?
  @State private var secrets: [UUID: String] = [:]
  @State private var visibleSecrets: Set<UUID> = []
  @State private var authenticating: UUID?
  @State private var copyWallet: Account?
  @State private var restoreWallet: Account?
  @State private var operationError: String?
  @Environment(\.scenePhase) private var scenePhase

  private var diagnosticWallets: [Account] {
    app.wallets.filter { !$0.isReadOnly && secretStatus[$0.id] == "Present" }
  }

  private var deviceID: String? { UIDevice.current.identifierForVendor?.uuidString }
  private var appVersion: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
    let build = info?["CFBundleVersion"] as? String ?? "Unknown"
    return "\(version) (\(build))"
  }

  private func makeStateDump() throws -> Data {
    let wallets: [[String: Any]] = app.wallets.map { wallet in
      ["address": wallet.address, "name": wallet.displayName, "readOnly": wallet.isReadOnly,
       "keychain": secretStatus[wallet.id] ?? "Unknown"]
    }
    let state: [String: Any] = ["appVersion": appVersion, "os": UIDevice.current.systemVersion, "wallets": wallets]
    return try JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        RText(L.t("wallet.diagnostics.sheet_title"), .heading30, weight: .heavy).padding(.vertical, 24)
        heading(L.t("wallet.diagnostics.uuid"), description: L.t("wallet.diagnostics.uuid_description"))
        Button {
          guard let deviceID else { return }
          UIPasteboard.general.string = deviceID
          UINotificationFeedbackGenerator().notificationOccurred(.success)
          copied = true
          // RN WalletDiagnosticsSheet.tsx:117 dismisses the copied toast after two seconds.
          Task { try? await Task.sleep(for: .seconds(2)); copied = false }
        } label: {
          RText(deviceID ?? L.t("wallet.diagnostics.loading"), .title20, weight: .semibold)
            .frame(maxWidth: .infinity).padding(.bottom, 36)
        }
        .buttonStyle(.pressAnimation())
        .disabled(deviceID == nil)

        heading(L.t("wallet.diagnostics.app_state_diagnostics_title"), description: L.t("wallet.diagnostics.app_state_diagnostics_description"))
        Button {
          do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("app_state_dump_\(UUID().uuidString).json")
            try makeStateDump().write(to: url, options: .atomic)
            shareFile = DiagnosticsShareFile(url: url)
          } catch {
            shareError = error.localizedDescription
          }
        } label: {
          actionLabel(L.t("wallet.diagnostics.share_application_state"), filled: true)
        }.buttonStyle(.pressAnimation()).padding(.bottom, 36)
        RText(L.t("wallet.diagnostics.wallet_details_title"), .title20, weight: .heavy).padding(.bottom, 16)
        ForEach(diagnosticWallets) { wallet in
          diagnosticRow(wallet)
        }
        Button { dismiss() } label: { actionLabel(L.t("button.got_it"), filled: false) }
          .buttonStyle(.pressAnimation()).padding(.bottom, 16)
      }.padding(20).panModalContent()
    }
    .rainbowBackground(.surfacePrimaryElevated)
    .overlay { Toast(text: L.t("wallet.diagnostics.uuid_copied"), isVisible: copied) }
    .onAppear(perform: loadStatuses)
    .onChange(of: scenePhase) { _, phase in
      if phase != .active {
        secrets.removeAll()
        visibleSecrets.removeAll()
      }
    }
    .onDisappear {
      secrets.removeAll()
      visibleSecrets.removeAll()
    }
    .alert(L.t("wallet.diagnostics.secret.reminder_title"), isPresented: Binding(
      get: { copyWallet != nil }, set: { if !$0 { copyWallet = nil } }
    )) {
      Button(L.t("wallet.diagnostics.secret.okay_i_understand")) {
        if let wallet = copyWallet, let secret = secrets[wallet.id] {
          UIPasteboard.general.string = secret
          UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        copyWallet = nil
      }
      Button(L.t("button.cancel"), role: .cancel) { copyWallet = nil }
    } message: {
      Text(L.t("wallet.diagnostics.secret.these_words_are_for_your_eyes_only"))
    }
    .alert(L.t("wallet.diagnostics.restore.heads_up_title"), isPresented: Binding(
      get: { restoreWallet != nil }, set: { if !$0 { restoreWallet = nil } }
    )) {
      Button(L.t("wallet.diagnostics.restore.yes_i_understand")) {
        if let wallet = restoreWallet, let secret = secrets[wallet.id] {
          do {
            if AddressValidation.isValidSeedPhrase(secret) {
              try app.importWallet(mnemonic: secret)
            } else {
              try app.importPrivateKey(secret)
            }
          } catch {
            operationError = error.localizedDescription
          }
        }
        restoreWallet = nil
      }
      Button(L.t("button.cancel"), role: .cancel) { restoreWallet = nil }
    } message: {
      Text(L.t("wallet.diagnostics.restore.this_action_will_completely_replace"))
    }
    .alert(L.t("button.ok"), isPresented: Binding(
      get: { operationError != nil }, set: { if !$0 { operationError = nil } }
    )) {
      Button(L.t("button.ok"), role: .cancel) { operationError = nil }
    } message: { Text(operationError ?? "") }
    .sheet(item: $shareFile) { file in
      DiagnosticsActivitySheet(url: file.url)
    }
    .alert("Unable to share application state", isPresented: Binding(
      get: { shareError != nil }, set: { if !$0 { shareError = nil } }
    )) {
      Button(L.t("button.ok"), role: .cancel) { shareError = nil }
    } message: { Text(shareError ?? "") }
  }

  private func heading(_ title: String, description: String) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      RText(title, .title20, weight: .heavy)
      RText(description, .caption13, weight: .semibold, token: .labelQuaternary)
    }.padding(.bottom, 16)
  }

  private func actionLabel(_ title: String, filled: Bool) -> some View {
    RText(title, .body17, weight: .heavy, color: filled ? .white : RColor.Legacy.appleBlue)
      .frame(maxWidth: .infinity).frame(height: 60)
      .background(filled ? RColor.Legacy.appleBlue : RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
  }

  private func diagnosticRow(_ wallet: Account) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      diagnosticValue("wallet.diagnostics.restore.key", wallet.id.uuidString)
      if let label = wallet.label ?? wallet.ens {
        diagnosticValue("wallet.diagnostics.restore.label", label)
      }
      diagnosticValue("wallet.diagnostics.restore.address", wallet.address)
      if let secret = secrets[wallet.id] {
        diagnosticValue("wallet.diagnostics.restore.type",
                        AddressValidation.isValidSeedPhrase(secret) ? "seedphrase" : "privateKey")
        Text(L.t("wallet.diagnostics.restore.secret") + ":")
          .font(.custom(RainbowWeight.bold.rawValue, size: 16)).tracking(0.6)
        HStack {
          if visibleSecrets.contains(wallet.id) {
            Text(secret).textSelection(.enabled)
              .font(.custom(RainbowWeight.regular.rawValue, size: 16))
              .foregroundStyle(RColor.Legacy.blueGreyDark)
          } else {
            Text(String(repeating: "•", count: 12))
              .foregroundStyle(RColor.Legacy.blueGreyDark)
          }
          Spacer()
          Button(L.t(visibleSecrets.contains(wallet.id) ? "button.hide" : "button.view")) {
            if !visibleSecrets.insert(wallet.id).inserted { visibleSecrets.remove(wallet.id) }
          }.buttonStyle(.pressAnimation())
          Button(L.t("wallet.diagnostics.secret.copy_secret")) { copyWallet = wallet }
            .font(.custom(RainbowWeight.bold.rawValue, size: 16))
            .foregroundStyle(.white)
            .padding(.horizontal, 15).padding(.vertical, 10)
            .background(RColor.Legacy.appleBlue, in: RoundedRectangle(cornerRadius: 15))
            .buttonStyle(.pressAnimation())
        }
        Button(L.t("wallet.diagnostics.restore.restore")) { restoreWallet = wallet }
          .font(.custom(RainbowWeight.bold.rawValue, size: 16))
          .foregroundStyle(.white)
          .padding(.horizontal, 15).padding(.vertical, 10)
          .background(RColor.Legacy.dpiMid, in: RoundedRectangle(cornerRadius: 15))
          .buttonStyle(.pressAnimation())
      } else {
        Button(L.t("button.view")) { authenticate(wallet) }
          .buttonStyle(.pressAnimation())
          .disabled(authenticating != nil)
      }
      RColor.separator.frame(height: 1 / UIScreen.main.scale).padding(.vertical, 8)
    }.padding(.bottom, 16)
  }

  private func diagnosticValue(_ key: String, _ value: String) -> some View {
    (Text(L.t(key) + ": ").font(.custom(RainbowWeight.bold.rawValue, size: 16))
     + Text(value).font(.custom(RainbowWeight.regular.rawValue, size: 16))
       .foregroundColor(RColor.Legacy.blueGreyDark50))
      .tracking(0.6)
  }

  private func authenticate(_ wallet: Account) {
    authenticating = wallet.id
    Task {
      defer { authenticating = nil }
      do {
        let service = WalletService()
        service.selectAccount(wallet)
        let secret: String
        switch try await service.authenticatedSecret() {
        case .mnemonic(let phrase): secret = phrase
        case .privateKey(let key): secret = key.data.hexString
        }
        guard scenePhase == .active else { return }
        secrets[wallet.id] = secret
      } catch is CancellationError {
        return
      } catch {
        operationError = error.localizedDescription
      }
    }
  }

  private func loadStatuses() {
    for wallet in app.wallets where !wallet.isReadOnly {
      do {
        secretStatus[wallet.id] = try app.walletService.hasSecret(for: wallet.id) ? "Present" : "Missing"
      } catch {
        secretStatus[wallet.id] = "Unavailable"
        Log.error("Wallet diagnostics: keychain query failed")
      }
    }
  }
}

private struct DiagnosticsShareFile: Identifiable {
  let id = UUID()
  let url: URL
}

private struct DiagnosticsActivitySheet: UIViewControllerRepresentable {
  let url: URL

  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    controller.completionWithItemsHandler = { _, _, _, _ in
      do { try FileManager.default.removeItem(at: url) }
      catch { Log.warn("Unable to remove shared diagnostics file: \(error.localizedDescription)") }
    }
    return controller
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
