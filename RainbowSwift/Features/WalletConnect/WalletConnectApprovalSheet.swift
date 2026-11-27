// Port of src/screens/WalletConnectApprovalSheet.tsx
// Sheet: vendor logo and name, connection prompt and URL, cancel/connect actions, wallet and networks.
import SwiftUI
import ReownWalletKit

struct WalletConnectApprovalSheet: View {
  let proposal: WalletConnectService.Proposal
  @Environment(AppModel.self) private var app
  @State private var submitting = false
  @State private var error: String?
  private var metadata: AppMetadata { proposal.value.proposer }
  private var chainNames: [String] {
    let namespaces = Array(proposal.value.requiredNamespaces.values) + Array((proposal.value.optionalNamespaces ?? [:]).values)
    let chains = namespaces.flatMap { $0.chains ?? [] }
    return Array(Set(chains.map(\.absoluteString))).sorted()
  }

  var body: some View {
    VStack(spacing: 0) {
      AsyncImage(url: metadata.icons.first.flatMap(URL.init(string:))) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        RText(metadata.name.isEmpty ? "?" : metadata.name.split(separator: " ").compactMap(\.first).map(String.init).joined(), .sub15, weight: .semibold, color: .white)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(RColor.Legacy.dark)
      }
      .frame(width: 72, height: 72).background(RColor.fill).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.bottom, 24)
      RText(metadata.name, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
      RText(L.t("walletconnect.wants_to_connect"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60, align: .center).padding(.top, 12)
      RText(URL(string: metadata.url)?.host ?? metadata.url, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: app.account?.accentColor ?? .blue50).padding(.vertical, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 84)
      HStack(spacing: 16) {
        Button(L.t("button.cancel")) { Task { await resolve(approved: false) } }
          .foregroundStyle(RColor.label).background(RColor.fill, in: RoundedRectangle(cornerRadius: 26))
        Button(L.t("button.connect")) { Task { await resolve(approved: true) } }
          .foregroundStyle(.white).background(app.account?.accentColor ?? .blue50, in: RoundedRectangle(cornerRadius: 26))
      }
      .buttonStyle(WalletConnectActionStyle())
      .disabled(submitting)
      .padding(.top, 24).padding(.bottom, 30)
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 8) {
          RText(L.t("wallet.wallet_title"), .caption13, weight: .bold, token: .labelTertiary)
          Menu {
            ForEach(app.wallets) { wallet in Button(wallet.displayName) { app.select(wallet) } }
          } label: {
            HStack(spacing: 5) {
              if let account = app.account {
                Text(account.emoji).frame(width: 22, height: 22).background(account.accentColor, in: Circle())
                RText(account.displayName, .sub15, weight: .bold, numberOfLines: 1)
              }
              RText("􀁰", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .bold))
            }.frame(height: 38)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 8) {
          RText(L.t("walletconnect.approval_sheet_network"), .caption13, weight: .bold, token: .labelTertiary)
          Menu {
            ForEach(chainNames, id: \.self) { Text($0) }
          } label: { RText(chainNames.joined(separator: ", "), .sub15, weight: .bold).lineLimit(1).frame(height: 38) }
        }
      }.padding(.bottom, 21)
    }
    .padding(.top, 17).padding(.horizontal, 24)
    .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
    .padding(.horizontal, 8).padding(.vertical, 20)
    .background(Color.black.opacity(0.7))
    .interactiveDismissDisabled()
    .alert("Oops!", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok")) { error = nil }
    } message: { Text(error ?? "") }
  }

  private func resolve(approved: Bool) async {
    submitting = true
    defer { submitting = false }
    do {
      if approved {
        guard let account = app.account else { throw WalletConnectService.ServiceError.invalidAccount }
        try await WalletConnectService.shared.approve(proposal, address: account.address)
      } else { try await WalletConnectService.shared.reject(proposal) }
    } catch { self.error = error.localizedDescription }
  }
}

private struct WalletConnectActionStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
      .frame(maxWidth: .infinity).frame(height: 52)
      .opacity(configuration.isPressed ? 0.7 : 1)
  }
}
