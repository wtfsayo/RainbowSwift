// Port of src/features/wallet-connect/screens/ConnectedDappsSheet.js
// Sheet: fixed handle, title, divider, connected app list or 60pt empty state.
import SwiftUI
import ReownWalletKit

struct ConnectedAppsSheet: View {
  @State private var walletConnect = WalletConnectService.shared
  @State private var error: String?
  var body: some View {
    VStack(spacing: 0) {
      RText(L.t("walletconnect.connected_apps"),
            RainbowType(size: 18, lineHeight: 22, tracking: 0.5, weight: .heavy),
            color: RColor.Legacy.dark, align: .center)
        .padding(.top, 18)
        .padding(.bottom, 16)
      RColor.Legacy.rowDividerExtraLight.frame(height: 1).padding(.horizontal, 19)
      if walletConnect.sessions.isEmpty {
        RText(L.t("walletconnect.no_connected_apps"), .caption13Semibold, token: .labelSecondary, align: .center)
          .padding(.top, 10)
      } else {
        ScrollView {
          VStack(spacing: 0) {
            ForEach(walletConnect.sessions, id: \.topic) { session in
              HStack(spacing: 12) {
                AsyncImage(url: session.peer.icons.first.flatMap(URL.init(string:))) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  RText(session.peer.name.isEmpty ? "?" : session.peer.name.split(separator: " ").compactMap(\.first).map(String.init).joined(), .sub15, weight: .semibold, color: .white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(RColor.Legacy.dark)
                }
                .frame(width: 50, height: 50).background(RColor.fill).clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 5) {
                  RText(session.peer.name, .sub15, weight: .heavy, numberOfLines: 1)
                  RText(session.accounts.first?.address ?? "", .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1)
                }
                Spacer()
              }
              .padding(.horizontal, 15).frame(height: 80)
              .contentShape(Rectangle())
              .contextMenu {
                Button(L.t("walletconnect.menu_options.disconnect"), role: .destructive) {
                  Task {
                    do { try await walletConnect.disconnect(session) }
                    catch { self.error = error.localizedDescription }
                  }
                }
              }
              .accessibilityIdentifier("wallet_connect_v2_list_item")
            }
          }
        }
      }
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .overlay(alignment: .top) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
        .padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true)
    }
    .alert("WalletConnect", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok")) { error = nil }
    } message: { Text(error ?? "") }
  }
}
