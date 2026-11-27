// Port of src/screens/WalletConnectApprovalSheet.tsx
// Sheet: vendor logo and name, connection prompt and URL, cancel/connect actions, wallet and networks.
import SwiftUI
import ReownWalletKit

struct WalletConnectApprovalSheet: View {
  var proposal: WalletConnectService.Proposal? = nil
  var request: DappRequest? = nil
  var queue: DappRequestQueue? = nil
  @Environment(AppModel.self) private var app
  @State private var submitting = false
  @State private var error: String?
  @State private var approvalAccount: Account?
  @State private var showingWallets = false
  @State private var showingNetworks = false
  @State private var selectedNetwork: Int?
  @State private var dappName: String?
  @State private var dappIcon: String?
  @State private var dappStatus: String?
  private let networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
  private var dappURL: String { proposal?.value.proposer.url ?? request?.origin.absoluteString ?? "" }
  private var displayName: String { proposal?.value.proposer.name ?? dappName ?? request?.origin.host ?? "" }
  private var iconURL: String? { proposal?.value.proposer.icons.first ?? dappIcon }
  private var isScam: Bool { proposal?.isScam == true || dappStatus?.lowercased() == "scam" }
  private var isConnect: Bool {
    guard let request else { return true }
    if case .connect = request.kind { return true }
    return false
  }
  private var chainNames: [String] {
    if let request { return ["eip155:\(request.chainID)"] }
    guard let proposal else { return [] }
    let namespaces = Array(proposal.value.requiredNamespaces.values) + Array((proposal.value.optionalNamespaces ?? [:]).values)
    let chains = namespaces.flatMap { $0.chains ?? [] }
    return Array(Set(chains.map(\.absoluteString))).sorted()
  }

  var body: some View {
    VStack(spacing: 0) {
      AsyncImage(url: iconURL.flatMap(URL.init(string:))) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        RText(displayName.isEmpty ? "?" : displayName.split(separator: " ").compactMap(\.first).map(String.init).joined(), .sub15, weight: .semibold, color: .white)
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(RColor.Legacy.dark)
      }
      .frame(width: 72, height: 72).background(RColor.fill).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.bottom, 24)
      RText(displayName, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
      RText(!isConnect && request != nil
        ? L.t("walletconnect.wants_to_connect_to_network", ["network": networks.first(where: { $0.id == request?.chainID })?.label ?? String(request?.chainID ?? 1)])
        : L.t("walletconnect.wants_to_connect"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60, align: .center).padding(.top, 12)
      HStack(spacing: 4) {
        if isScam { Image(systemName: "exclamationmark.triangle.fill") }
        if request?.isBrowser == true && dappStatus?.lowercased() == "verified" { Image(systemName: "checkmark.seal.fill") }
        RText(URL(string: dappURL)?.host ?? dappURL, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: isScam ? .red : .blue50)
      }.foregroundStyle(isScam ? Color.red : Color.blue).padding(.vertical, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 84)
      if isScam {
        VStack(alignment: .leading, spacing: 4) {
          RText(L.t("walletconnect.dapp_warnings.info_alert.title"), .sub15, weight: .heavy)
          RText(L.t("walletconnect.dapp_warnings.info_alert.description"), .caption13, weight: .semibold, token: .labelSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("malicious-dapp-warning")
      }
      HStack(spacing: 16) {
        Button(L.t("button.cancel")) { Task { await resolve(approved: false) } }
          .foregroundStyle(RColor.label).background(RColor.fill, in: RoundedRectangle(cornerRadius: 26))
        Button(L.t("button.connect")) { Task { await resolve(approved: true) } }
          .foregroundStyle(.white).background(isScam ? Color.red : Color.blue50, in: RoundedRectangle(cornerRadius: 26))
      }
      .buttonStyle(WalletConnectActionStyle())
      .disabled(submitting)
      .padding(.top, 24).padding(.bottom, 30)
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 8) {
          RText(L.t("wallet.wallet_title"), .caption13, weight: .bold, token: .labelTertiary)
          Button {
            if request == nil { showingWallets = true }
            else if case .connect = request?.kind { showingWallets = true }
          } label: {
            HStack(spacing: 5) {
              if let account = approvalAccount {
                Text(account.emoji).frame(width: 22, height: 22).background(account.accentColor, in: Circle())
                RText(account.displayName, .sub15, weight: .bold, numberOfLines: 1)
              }
              if isConnect { RText("􀁰", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .bold)) }
            }.frame(height: 38)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 8) {
          RText(L.t("walletconnect.approval_sheet_network"), .caption13, weight: .bold, token: .labelTertiary)
          Button { showingNetworks = true } label: {
            RText(request.flatMap { item in networks.first(where: { $0.id == (isConnect ? selectedNetwork ?? item.chainID : item.chainID) })?.label } ?? chainNames.joined(separator: ", "), .sub15, weight: .bold).lineLimit(1).frame(height: 38)
          }
        }
      }.padding(.bottom, 21)
    }
    .padding(.top, 17).padding(.horizontal, 24)
    .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
    .padding(.horizontal, 8).padding(.vertical, 20)
    .background(Color.black.opacity(0.7))
    .interactiveDismissDisabled()
    .onAppear {
      if selectedNetwork == nil { selectedNetwork = request?.chainID }
      if let address = request?.proposedAddress,
         let account = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) {
        approvalAccount = account
      } else if case .switchNetwork(let address) = request?.kind {
        approvalAccount = app.wallets.first { $0.address.caseInsensitiveCompare(address) == .orderedSame } ?? app.account
      } else if approvalAccount == nil { approvalAccount = app.account }
    }
    .task { await loadDappMetadata() }
    .fullScreenCover(isPresented: $showingWallets) {
      ChangeWalletSheet(currentAccountAddress: approvalAccount?.address, onChangeWallet: { approvalAccount = $0 }, watchOnly: true)
        .presentationBackground(.clear)
    }
    .sheet(isPresented: $showingNetworks) {
      NetworkSelector(selected: $selectedNetwork, onSelect: { _ in },
        allowedNetworks: request == nil ? chainNames.compactMap { Int($0.split(separator: ":").last ?? "") } : [],
        selectorTitle: chainNames.count > 1 ? L.t("walletconnect.approval_sheet_networks", ["length": String(chainNames.count)]) : L.t("walletconnect.approval_sheet_network"))
    }
    .alert("Oops!", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok")) { error = nil }
    } message: { Text(error ?? "") }
  }

  private func resolve(approved: Bool) async {
    submitting = true
    defer { submitting = false }
    do {
      if let request, let queue {
        if approved {
          if case .connect = request.kind, let account = approvalAccount {
            _ = try await DappProvider.shared.approveConnection(request: request, account: account, chainID: selectedNetwork ?? request.chainID)
          } else {
            _ = try await request.approve(nil)
          }
        } else { request.reject() }
        queue.finishCurrent()
      } else if let proposal {
        if approved {
          guard let account = approvalAccount else { throw WalletConnectService.ServiceError.invalidAccount }
          try await WalletConnectService.shared.approve(proposal, address: account.address)
        } else { try await WalletConnectService.shared.reject(proposal) }
      }
    } catch {
      self.error = error.localizedDescription
      if let queue, request != nil { queue.finishCurrent() }
    }
  }

  private func loadDappMetadata() async {
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Dapp: Decodable { let name: String?; let iconURL: String?; let status: String? }
        let dApp: Dapp?
      }
      let data: Payload?
    }
    guard let endpoint = URL(string: Env.metadataGraphQLURL) else { return }
    let url = proposal?.verifiedOrigin ?? dappURL
    var query = URLRequest(url: endpoint)
    query.httpMethod = "POST"
    query.setValue("application/json", forHTTPHeaderField: "Content-Type")
    query.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    query.httpBody = try? JSONSerialization.data(withJSONObject: [
      "query": "query getdApp($shortName: String!, $url: String!, $status: Boolean!) { dApp(shortName: $shortName, url: $url) { name iconURL status @include(if: $status) } }",
      "variables": ["shortName": "", "url": url, "status": true]
    ])
    guard let (data, _) = try? await URLSession.shared.data(for: query),
          let dapp = try? JSONDecoder().decode(Envelope.self, from: data).data?.dApp else { return }
    dappName = dapp.name
    dappIcon = dapp.iconURL
    dappStatus = dapp.status
  }
}

private struct WalletConnectActionStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
      .frame(maxWidth: .infinity).frame(height: 52)
      .opacity(configuration.isPressed ? 0.7 : 1)
  }
}
