// Port of src/features/debug/screens/WalletDiagnosticsSheet.tsx
// SimpleSheet surfacePrimaryElevated, padding 20
// |- Title 30 heavy, vertical padding 24
// |- UUID: title 20 heavy, description 13 semibold, gap 10; value 20 semibold, bottom 36
// |- App State: title/description gap 10, share action, bottom 36
// `- Wallet details: 20 heavy, wallet rows, Got it action, bottom 16
import SwiftUI
import UIKit

struct WalletDiagnosticsSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var copied = false
  @State private var secretStatus: [UUID: String] = [:]
  @State private var shareFile: DiagnosticsShareFile?
  @State private var shareError: String?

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
          Task { try? await Task.sleep(for: .seconds(2)); copied = false }
        } label: {
          RText(deviceID ?? "Unavailable", .title20, weight: .semibold)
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
        RText("App \(appVersion) · iOS \(UIDevice.current.systemVersion)", .caption13, color: RColor.labelQuaternary)
          .padding(.bottom, 16)
        ForEach(app.wallets) { wallet in
          VStack(alignment: .leading, spacing: 8) {
            RText(wallet.displayName, .body17Semibold)
            Text(wallet.address).font(.custom(RainbowWeight.medium.rawValue, size: 14))
              .foregroundStyle(RColor.labelSecondary).textSelection(.enabled)
            RText(wallet.isReadOnly ? "Watch-only" : "Keychain: \(secretStatus[wallet.id] ?? "Unknown")", .caption13, color: RColor.labelTertiary)
            RColor.separator.frame(height: 1 / UIScreen.main.scale).padding(.vertical, 8)
          }
        }
        Button { dismiss() } label: { actionLabel(L.t("button.got_it"), filled: false) }
          .buttonStyle(.pressAnimation()).padding(.bottom, 16)
      }.padding(20)
    }
    .background(RColor.surfacePrimaryElevated)
    .overlay { Toast(text: L.t("wallet.diagnostics.uuid_copied"), isVisible: copied) }
    .onAppear(perform: loadStatuses)
    .presentationDragIndicator(.visible)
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
      RText(description, .caption13, weight: .semibold, color: RColor.labelQuaternary)
    }.padding(.bottom, 16)
  }

  private func actionLabel(_ title: String, filled: Bool) -> some View {
    RText(title, .body17, weight: .heavy, color: filled ? .white : RColor.Legacy.appleBlue)
      .frame(maxWidth: .infinity).frame(height: 60)
      .background(filled ? RColor.Legacy.appleBlue : RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
  }

  private func loadStatuses() {
    for wallet in app.wallets where !wallet.isReadOnly {
      do {
        secretStatus[wallet.id] = try WalletService.shared.hasSecret(for: wallet.groupID ?? wallet.id) ? "Present" : "Missing"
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
