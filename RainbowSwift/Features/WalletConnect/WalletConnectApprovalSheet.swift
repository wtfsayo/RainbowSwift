// Port of src/screens/WalletConnectApprovalSheet.tsx
import SwiftUI
import ReownWalletKit

struct WalletConnectApprovalSheet: View {
  enum Input {
    case proposal(WalletConnectService.Proposal)
    case request(DappRequest, DappRequestQueue)
  }
  let input: Input
  private var proposal: WalletConnectService.Proposal? {
    if case let .proposal(proposal) = input { return proposal }
    return nil
  }
  private var request: DappRequest? {
    if case let .request(request, _) = input { return request }
    return nil
  }
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @State private var submitting = false
  @State private var resolved = false
  @State private var error: String?
  @State private var errorTitle = ""
  @State private var explanation: ExplainContent?
  @State private var approvalAccount: Account?
  @State private var showingWallets = false
  @State private var showingNetworks = false
  private let networkStore = BackendNetworksStore.shared
  @State private var dappStatus: String?
  private var networks: [BackendNetwork] { networkStore.networks }
  private var dappURL: String { proposal?.value.proposer.url ?? request?.origin.absoluteString ?? "" }
  private var displayName: String {
    [proposal?.value.proposer.name, request?.dappName, request?.origin.host]
      .compactMap { $0 }.first(where: { !$0.isEmpty }) ?? L.t("walletconnect.unknown_dapp")
  }
  private var iconURL: String? {
    [proposal?.value.proposer.icons.first, request?.dappImageURL?.absoluteString]
      .compactMap { $0 }.first(where: { !$0.isEmpty })
  }
  private var displayHost: String {
    guard let host = URL(string: dappURL)?.host else { return "" }
    let components = host.split(separator: ".", omittingEmptySubsequences: false)
    return components.count > 2 ? components.suffix(2).joined(separator: ".") : host
  }
  private var isScam: Bool { proposal?.isScam == true || dappStatus?.lowercased() == "scam" }
  private var isConnect: Bool {
    guard let request else { return true }
    if case .connect = request.kind { return true }
    return false
  }
  private var chainIDs: [Int] {
    if let request { return [request.chainID] }
    guard let proposal else { return [] }
    let namespaces = [proposal.value.requiredNamespaces["eip155"], proposal.value.optionalNamespaces?["eip155"]]
    let supported = Set(networks.map(\.id))
    var seen = Set<Int>()
    return namespaces.compactMap { $0 }.flatMap { $0.chains ?? [] }.compactMap { chain in
      guard chain.namespace == "eip155", let id = Int(chain.reference), supported.contains(id), seen.insert(id).inserted else { return nil }
      return id
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      AsyncImage(url: iconURL.flatMap(URL.init(string:))) { image in
        image.resizable().scaledToFill()
      } placeholder: {
        RText(displayName.isEmpty ? "?" : displayName.split(separator: " ").compactMap(\.first).map(String.init).joined(), .sub15, weight: .semibold, color: colorScheme == .dark ? .white : RColor.Legacy.blueGreyDark.opacity(0.5))
          .frame(maxWidth: .infinity, maxHeight: .infinity).background(RColor.surfacePrimary)
      }
      .frame(width: 60, height: 60).background(RColor.fill).clipShape(RoundedRectangle(cornerRadius: 18))
      .shadow(color: RColor.Legacy.shadow.opacity(0.14), radius: 5, x: 0, y: 6)
      .padding(.bottom, 24)
      RText(displayName, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
      RText(!isConnect && request != nil
        ? L.t("walletconnect.wants_to_connect_to_network", ["network": networks.first(where: { $0.id == request?.chainID })?.label ?? String(request?.chainID ?? 1)])
        : L.t("walletconnect.wants_to_connect"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .semibold), token: .secondary60, align: .center).padding(.top, 12)
      HStack(spacing: 4) {
        if isScam { Image(systemName: "exclamationmark.triangle.fill") }
        if request?.isBrowser == true && dappStatus?.lowercased() == "verified" { Image(systemName: "checkmark.seal.fill") }
        RText(displayHost, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: isScam ? .red : .blue50)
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
                Group {
                  if let url = account.avatarURL {
                    AccountAvatarImage(url: url) {
                      Text(account.emoji).frame(width: 20, height: 20).background(account.accentColor, in: Circle())
                    }.clipShape(Circle())
                  } else {
                    Text(account.emoji).frame(width: 22, height: 22).background(account.accentColor, in: Circle())
                  }
                }.frame(width: account.avatarURL == nil ? 22 : 20, height: account.avatarURL == nil ? 22 : 20)
                RText(account.displayName, RainbowType(size: 18, lineHeight: 27, tracking: 0, weight: .bold), numberOfLines: 1)
              }
              if isConnect { RText("􀁰", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .bold)) }
            }.frame(height: 38)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 8) {
          RText(chainIDs.count > 1 ? L.t("walletconnect.approval_sheet_networks", ["length": String(chainIDs.count)]) : L.t("walletconnect.approval_sheet_network"), .caption13, weight: .bold, token: .labelTertiary)
          if chainIDs.isEmpty {
            RText(L.t("walletconnect.none"), .sub15, weight: .bold).frame(height: 38)
          } else {
            Button { showingNetworks = true } label: {
              HStack(spacing: chainIDs.count > 1 ? -6 : 6) {
                ForEach(chainIDs.sorted { $0 == 1 && $1 != 1 }, id: \.self) { id in
                  AsyncImage(url: networks.first(where: { $0.id == id })?.icons?.badgeURL.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFit()
                  } placeholder: { Circle().fill(RColor.fill) }
                  .frame(width: 20, height: 20).clipShape(Circle())
                  .overlay(Circle().stroke(Color.white, lineWidth: chainIDs.count > 1 ? 2 : 0))
                }
                if chainIDs.count == 1, let id = chainIDs.first {
                  RText(networks.first(where: { $0.id == id })?.label ?? String(id), RainbowType(size: 18, lineHeight: 27, tracking: 0, weight: .bold), numberOfLines: 1)
                }
              }.frame(height: 38)
            }
          }
        }
      }.padding(.bottom, 21)
    }
    .padding(.top, 17).padding(.horizontal, 24)
    .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
    .padding(.horizontal, 8).padding(.vertical, 20)
    .background(RColor.shellBlackAlpha0_7)
    .panModalDismissDisabled(submitting)
    .onDisappear {
      guard !resolved, !submitting, !showingWallets, !showingNetworks, explanation == nil else { return }
      resolved = true
      switch input {
      case let .proposal(proposal):
        Task { await WalletConnectService.shared.rejectDismissedProposal(proposal) }
      case let .request(request, queue):
        queue.reject(request)
      }
    }
    .onAppear {
      if case let .connect(address?) = request?.kind,
         let account = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) {
        approvalAccount = account
      } else if case .switchNetwork(let address) = request?.kind {
        approvalAccount = app.wallets.first { $0.address.caseInsensitiveCompare(address) == .orderedSame } ?? app.account
      } else if approvalAccount == nil { approvalAccount = app.account }
    }
    .task { await loadDappMetadata() }
    .task { _ = try? await BackendNetworksClient().fetchNetworks() }
    .panModalSheet(isPresented: $showingWallets, topOffset: 0, cornerRadius: 0, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      ChangeWalletSheet(currentAccountAddress: approvalAccount?.address, onChangeWallet: { approvalAccount = $0 }, watchOnly: true)
    }
    .panModalSheet(isPresented: $showingNetworks, topOffset: 0, cornerRadius: 0, background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      NetworkSelector(selected: .constant(nil), onSelect: { _ in },
        allowedNetworks: isConnect && request != nil ? networks.filter { !$0.testnet }.map(\.id) : chainIDs, readOnly: true,
        selectorTitle: chainIDs.count > 1 ? L.t("walletconnect.approval_sheet_networks", ["length": String(chainIDs.count)]) : L.t("walletconnect.approval_sheet_network"))
    }
    .panModalSheet(item: $explanation, onDismiss: {
      if let proposal { WalletConnectService.shared.finishInvalidProposal(proposal) }
    }, longFormHeight: .fixed(432 + (UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
      .first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0) + (explanation?.extraHeight ?? 0)),
      handleStyle: .slackBlur) { ExplainSheet(content: $0) }
    .alert(errorTitle, isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("walletconnect.go_back")) { error = nil }
    } message: { Text(error ?? "") }
  }

  private func resolve(approved: Bool) async {
    guard !submitting, !resolved else { return }
    resolved = true
    submitting = true
    defer { submitting = false }
    do {
      switch input {
      case let .request(request, queue):
        if approved {
          if case .connect = request.kind, let account = approvalAccount {
            try await queue.approve(request, with: .connection(account: account, chainID: request.chainID))
          } else {
            try await queue.approve(request, with: .standard)
          }
        } else { queue.reject(request) }
      case let .proposal(proposal):
        if approved {
          guard let account = approvalAccount else { throw WalletConnectService.ServiceError.invalidAccount }
          try await WalletConnectService.shared.approve(proposal, address: account.address)
        } else { try await WalletConnectService.shared.reject(proposal) }
      }
    } catch {
      resolved = false
      if let serviceError = error as? WalletConnectService.ServiceError, case .invalidNamespaces(let message) = serviceError {
        explanation = .walletConnectInvalidNamespaces(message: message)
      } else if proposal != nil {
        errorTitle = L.t("walletconnect.connection_failed")
        self.error = L.t("walletconnect.failed_to_connect_to", ["appName": displayName])
      } else {
        errorTitle = L.t("walletconnect.connection_failed")
        self.error = error.localizedDescription
      }
    }
  }

  private func loadDappMetadata() async {
    struct Envelope: Decodable {
      struct Payload: Decodable {
        struct Dapp: Decodable { let status: String? }
        let dApp: Dapp?
      }
      let data: Payload?
    }
    let url = proposal?.verifiedOrigin ?? dappURL
    // RN WalletConnectApprovalSheet.tsx:177-181 uses metadata only when available.
    guard let envelope = try? await DappMetadataClient.graph(
      "query getdApp($shortName: String!, $url: String!, $status: Boolean!) { dApp(shortName: $shortName, url: $url) { status @include(if: $status) } }",
      variables: ["shortName": "", "url": url, "status": true],
      response: Envelope.self
    ) else { return }
    dappStatus = envelope.data?.dApp?.status
  }
}

private struct WalletConnectActionStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
      .frame(maxWidth: .infinity).frame(height: 52)
      .opacity(configuration.isPressed ? 0.7 : 1)
  }
}
