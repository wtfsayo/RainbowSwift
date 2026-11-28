// Port of src/features/sandbox/ui/components/SandboxDiagnosticsOverlay.tsx
import SwiftUI
import WebKit

struct SandboxDiagnosticsOverlay: View {
  @State private var store = SandboxDiagnosticsStore.shared

  static var isAvailable: Bool {
    // RN App.tsx:90 exposes diagnostics in test mode.
    if AppEnvironment.isTest { return true }
    #if targetEnvironment(simulator)
    return true
    #else
    if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil { return true }
    return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    #endif
  }

  var body: some View {
    if store.isOpen {
      GeometryReader { _ in
        ZStack {
          RColor.shellBlackAlpha0_4.ignoresSafeArea()
          VStack(alignment: .leading, spacing: 0) {
            RText("Sandbox diagnostics", .title20, weight: .bold)
            VStack(spacing: 0) {
              ForEach(SandboxCaseID.allCases) { id in
                SandboxCaseRow(id: id, store: store)
                if id != SandboxCaseID.allCases.last { RColor.separatorTertiary.frame(height: 1) }
              }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            HStack(spacing: 12) {
              Button { store.runAll() } label: {
                RText("Run all", .sub15, weight: .semibold, token: .white)
                  .frame(maxWidth: .infinity).padding(.vertical, 12)
                  .rainbowBackground(.accent, in: RoundedRectangle(cornerRadius: 10))
              }.accessibilityIdentifier("sandbox-run-all")
              Button { store.close() } label: {
                RText("Close", .sub15, weight: .semibold)
                  .frame(maxWidth: .infinity).padding(.vertical, 12)
                  .rainbowBackground(.fillSecondary, in: RoundedRectangle(cornerRadius: 10))
              }.accessibilityIdentifier("sandbox-close")
            }.buttonStyle(.plain).padding(.top, 16)
          }
          .padding(20)
          .fixedSize(horizontal: false, vertical: true)
          .rainbowBackground(.surfacePrimary, in: RoundedRectangle(cornerRadius: 16))
          .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }.ignoresSafeArea()
    }
  }
}


private struct SandboxCaseRow: View {
  let id: SandboxCaseID
  let store: SandboxDiagnosticsStore

  private var label: String {
    switch id {
    case .httpAllowed: return "HTTP: allowed host reachable"
    case .httpBlocked: return "HTTP: blocked host unreachable"
    case .webviewAllowed: return "WebView: allowed page loads"
    case .webviewBlocked: return "WebView: blocked navigation prevented"
    }
  }

  var body: some View {
    if let item = store.cases[id] {
      Button { store.runCase(id) } label: {
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 2) {
            RText(label, .sub15, weight: .medium)
            if let detail = item.detail { RText(detail, .mini11, weight: .regular, token: .labelQuaternary) }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12).layoutPriority(1)
          RText(item.status.rawValue.uppercased(), .caption13, weight: .bold,
                token: item.status == .pass ? .green : item.status == .fail ? .red : .labelTertiary)
            .fixedSize()
        }.padding(.vertical, 12).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityIdentifier("sandbox-case-\(id.rawValue)-\(item.status.rawValue)")
    }
  }
}

