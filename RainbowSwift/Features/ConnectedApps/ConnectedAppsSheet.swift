// Port of src/features/wallet-connect/screens/ConnectedDappsSheet.js
import SwiftUI
import ReownWalletKit

struct ConnectedAppsSheet: View {
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(AppModel.self) private var app
  @State private var networks = BackendNetworksStore.currentNetworks
  @State private var walletConnect = WalletConnectService.shared
  @State private var error: String?
  @State private var changingTopic: String?
  @State private var hasFocusDelayElapsed = false
  var body: some View {
    VStack(spacing: 0) {
      RText(L.t("walletconnect.connected_apps"),
            RainbowType(size: 18, lineHeight: 22, tracking: 0.5, weight: .heavy),
            color: RColor.Legacy.dark, align: .center)
        .padding(.top, 18)
        .padding(.bottom, 16)
      RColor.Legacy.rowDividerExtraLight.frame(height: 1).padding(.horizontal, 19)
      ScrollView {
        VStack(spacing: 0) {
          if walletConnect.sessions.isEmpty {
            RText(L.t("walletconnect.no_connected_apps"), .caption13Semibold, token: .labelSecondary, align: .center)
              .padding(.top, 6)
          }
            ForEach(walletConnect.sessions, id: \.topic) { session in
              // WalletConnectV2ListItem.tsx:86,124-127; walletConnectNetworks.ts:36-54.
              NativeContextMenu(title: session.peer.name.isEmpty ? "Unknown Dapp" : session.peer.name, primaryAction: true, actions: {
                [
                  UIAction(title: L.t("walletconnect.menu_options.disconnect"), image: UIImage(systemName: "xmark.square"), attributes: .destructive) { _ in
                    Task {
                      do { try await walletConnect.disconnect(session) }
                      catch { self.error = error.localizedDescription }
                    }
                  },
                  UIAction(title: L.t("walletconnect.menu_options.switch_wallet"), image: UIImage(systemName: "rectangle.stack.person.crop")) { _ in
                    changingTopic = session.topic
                  },
                ]
              }) {
              HStack(spacing: 12) {
                AsyncImage(url: session.peer.icons.first.flatMap(URL.init(string:))) { image in
                  image.resizable().scaledToFill()
                } placeholder: {
                  RText(session.peer.name.isEmpty ? "?" : session.peer.name.split(separator: " ").compactMap(\.first).map(String.init).joined(), .sub15, weight: .semibold, color: .white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(RColor.Legacy.dark)
                }
                .frame(width: 50, height: 50).background(RColor.fill).clipShape(RoundedRectangle(cornerRadius: 16.25))
                .shadow(color: RColor.Legacy.shadow.opacity(0.06), radius: 6, x: 0, y: 4)
                VStack(alignment: .leading, spacing: 5) {
                  RText(session.peer.name.isEmpty ? "Unknown Dapp" : session.peer.name, .sub15, weight: .heavy, numberOfLines: 1)
                  if let address = walletConnect.selectedAddress(for: session),
                     let account = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) {
                    HStack(spacing: 5) {
                      Group {
                        if let url = account.avatarURL {
                          AccountAvatarImage(url: url) { RColor.fillTertiary }
                        } else {
                          Text(account.emoji).font(.system(size: 12)).frame(width: 22, height: 22).background(account.accentColor)
                        }
                      }.frame(width: 22, height: 22).clipShape(Circle())
                      RText(account.displayName, .caption13, weight: .bold, token: .labelTertiary, numberOfLines: 1)
                    }
                  }
                }
                Spacer()
                let availableNetworks = networks.filter { network in
                  session.namespaces["eip155"]?.chains?.contains { $0.reference == String(network.id) } == true
                }.sorted { $0.id == 1 && $1.id != 1 }
                if !availableNetworks.isEmpty {
                  HStack(spacing: -4) {
                    ForEach(availableNetworks, id: \.id) { network in
                      AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in
                        image.resizable().scaledToFit()
                      } placeholder: { Color.clear }
                        .frame(width: 20, height: 20)
                    }
                  }
                  .padding(.horizontal, 12).padding(.vertical, 8)
                  .background(RadialGradient(colors: RColor.Gradients.lightGreyWhite, center: .bottomLeading, startRadius: 0, endRadius: 600), in: Capsule())
                }
              }
              .padding(.horizontal, 15).frame(height: 80)
              .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("wallet_connect_v2_list_item")
            }
        }
        .padding(.top, 4)
        .padding(.bottom, bottomInset)
      }
      .frame(height: CGFloat(80 * min(walletConnect.sessions.count, 7) + (walletConnect.sessions.isEmpty ? 60 : 20)))
    }
    .frame(maxWidth: .infinity, alignment: .top)
    // ConnectedDappsSheet.js:52-69 sizes the sheet to its title and visible rows.
    .padding(.bottom, bottomInset)
    .panModalContent()
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .overlay(alignment: .top) {
      Capsule().fill(RColor.Legacy.blueGreyDark30).frame(width: 36, height: 5)
        .padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true)
    }
    .panModalSheet(isPresented: Binding(get: { changingTopic != nil }, set: { if !$0 { changingTopic = nil } }), topOffset: 0, cornerRadius: 0, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      ChangeWalletSheet(
        currentAccountAddress: walletConnect.sessions.first(where: { $0.topic == changingTopic })?.namespaces["eip155"]?.accounts.first?.address,
        onChangeWallet: { account in
          guard let topic = changingTopic,
                let session = walletConnect.sessions.first(where: { $0.topic == topic }) else { return }
          Task {
            do { try await walletConnect.changeAccount(session, address: account.address) }
            catch { self.error = error.localizedDescription }
          }
        },
        watchOnly: true
      )
    }
    .task {
      if let updated = try? await BackendNetworksClient().fetchNetworks() { networks = updated }
    }
    // ConnectedDappsSheet.js:37-49 only checks focus when the session count changes.
    .task {
      try? await Task.sleep(for: .seconds(2))
      guard !Task.isCancelled else { return }
      hasFocusDelayElapsed = true
    }
    .onChange(of: walletConnect.sessions.count) { _, count in
      if count == 0 && hasFocusDelayElapsed { dismiss() }
    }
    .alert("WalletConnect", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok")) { error = nil }
    } message: { Text(error ?? "") }
  }
}
