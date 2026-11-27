// Port of src/screens/claimables/ClaimPanel.tsx
// Panel header, then content top 44 bottom 24, gap 42. Single-token value: icon 40,
// gap 8, value 44 black. Claim control: 48 high, horizontal inset 18, radius 43.
import SwiftUI

struct ClaimClaimablePanel: View {
  let claimable: AddysClaimable
  let address: String
  var onClaimed: () -> Void = {}
  var onSponsoredSettled: () -> Void = {}
  @Environment(AppModel.self) private var model
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false
  @State private var submitted = false
  @State private var sponsoredPending = false
  @State private var hasBroadcast = false
  @State private var error: String?

  private var canClaim: Bool {
    (claimable.actionType == "sponsored" ||
      (claimable.network == 1 && (claimable.actionType == "transaction" || claimable.actionType == "multi_transaction"))) &&
      model.account?.isReadOnly == false && model.account?.address.lowercased() == address.lowercased()
  }

  var body: some View {
    VStack(spacing: 0) {
      ZStack {
        RText(headerTitle, .title20, weight: .heavy,
              token: claimable.actionType == "sponsored" && submitted ? .green : (claimable.actionType == "sponsored" && error != nil ? .red : .label))
        HStack {
          AsyncImage(url: URL(string: claimable.dapp.iconURL)) { image in image.resizable().scaledToFill() }
            placeholder: { RColor.fill }
            .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 10))
          Spacer()
        }
      }.padding(.horizontal, 24).padding(.top, 24)
      VStack(spacing: 42) {
        HStack(spacing: 8) {
          if let asset = claimable.assets.first {
            RainbowCoinIcon(icon: asset.asset.iconURL.flatMap(URL.init(string:)), symbol: asset.asset.symbol)
          }
          RText(AmountFormatting.nativeDisplay(claimable.totalValue), .heading44, weight: .black)
        }
        Group {
        if claimable.actionType == "sponsored" {
          if submitted {
            Button { dismiss() } label: {
              RText(L.t("button.done"), .title20, weight: .heavy)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(Color.blue50, in: Capsule())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          } else {
            DelegationHoldToActivateButton(backgroundColor: Color.blue50,
              disabledBackgroundColor: Color.blue50.opacity(0.2), isProcessing: busy,
              label: sponsoredLabel, processingLabel: L.t("claimables.panel.claim_in_progress"),
              showBiometryIcon: error == nil, height: 48, accessibilityID: "claim-button") {
                guard router.allowsWalletAction(inSheet: true, isReadOnly: model.account?.isReadOnly == true) else { return }
                Task { await claim() }
              }
          }
        } else {
          VStack(spacing: 12) {
            if busy { ProgressView() }
            if let error { RText(error, .caption13, color: RColor.negative) }
            if submitted {
              Button(L.t("button.done")) { dismiss() }
            } else if canClaim && !hasBroadcast {
              RText(L.t("claimables.panel.hold_to_claim"), .title20, weight: .heavy)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(Color.blue50, in: Capsule())
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: 1) {
                  guard !busy else { return }
                  Task { await claim() }
                }
                .accessibilityAddTraits(.isButton)
            }
          }
        }
        }
        .padding(.horizontal, 18)
      }.padding(.top, 44).padding(.bottom, 24)
    }
    .frame(maxWidth: .infinity)
    .background(RColor.surfaceSecondaryElevated)
    .watchingModeAlert(inSheet: true)
  }

  private var headerTitle: String {
    guard claimable.actionType == "sponsored" else { return L.t("claimables.panel.claim") }
    if submitted { return L.t(sponsoredPending ? "claimables.panel.tokens_on_the_way" : "claimables.panel.claimed") }
    if busy { return L.t("claimables.panel.claiming") }
    if error != nil { return L.t("claimables.panel.claiming_failed") }
    return L.t("claimables.panel.claim")
  }

  private var sponsoredLabel: String {
    if error != nil { return L.t("points.points.try_again") }
    guard let asset = claimable.assets.first else { return L.t("claimables.panel.claim") }
    let amount = AmountFormatting.balanceDisplay(
      AmountFormatting.decimalAmount(raw: asset.amount, decimals: asset.asset.decimals),
      decimals: asset.asset.decimals, symbol: asset.asset.symbol)
    return L.t("claimables.panel.claim_amount", ["amount": amount])
  }

  @MainActor private func claim() async {
    guard canClaim, !busy, let actions = claimable.actions, !actions.isEmpty else { return }
    busy = true
    error = nil
    defer {
      busy = false
      if claimable.actionType == "sponsored" { onSponsoredSettled() }
    }
    do {
      if claimable.actionType == "sponsored" {
        sponsoredPending = try await claimSponsored(actions[0])
        submitted = true
        onClaimed()
        return
      }
      let network = TransferNetwork.mainnet
      guard network.chainID == 1, try await network.rpc.chainID() == network.chainID else { throw RPCError.badResponse }
      guard actions.allSatisfy({ action in
        guard (action.chainID ?? claimable.network) == network.chainID,
              let to = action.addressTo, AddressValidation.isValidAddress(to),
              let calldata = action.calldata, Data(hexString: calldata) != nil else { return false }
        return true
      }) else { throw RPCError.badResponse }
      for action in actions {
        guard (action.chainID ?? claimable.network) == network.chainID,
              let to = action.addressTo, let calldata = action.calldata,
              let data = Data(hexString: calldata) else { throw RPCError.badResponse }
        let gas = try await network.rpc.estimateGas(from: address, to: to, value: 0, data: data)
        let gasPrice = try await network.rpc.gasPrice()
        let balance = try await network.rpc.balance(address: address)
        guard gas > 0, gas <= Decimal(Int.max), balance >= gas * gasPrice else { throw RPCError.badResponse }
        let nonce = try await network.rpc.nonce(address: address)
        guard canClaim, try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else {
          throw WalletError.invalidAddress
        }
        let input = try TransferSigner.contractCallInput(to: to, valueWei: "0", data: data,
          fee: .legacy(AmountFormatting.plainString(gasPrice)), gasLimit: NSDecimalNumber(decimal: gas).intValue,
          nonce: nonce, chainId: network.chainID)
        let signed = try await TransferSigner.sign(input)
        guard try await network.rpc.chainID() == network.chainID else { throw RPCError.badResponse }
        hasBroadcast = true
        let hash = try await network.rpc.sendRawTransaction(signedHex: signed)
        while !Task.isCancelled {
          if let receipt = try await network.rpc.transactionReceipt(hash: hash) {
            guard receipt.status else { throw RPCError.badResponse }
            break
          }
          try await Task.sleep(for: .seconds(2))
        }
        try Task.checkCancellation()
      }
      submitted = true
    } catch {
      self.error = error.localizedDescription
    }
  }

  @MainActor private func claimSponsored(_ action: AddysClaimable.Action) async throws -> Bool {
    guard canClaim, try WalletService.shared.ethereumAddress().lowercased() == address.lowercased(),
          let base = URL(string: Env.addysBaseURL), let rawURL = action.url,
          let url = URL(string: rawURL), url.scheme == "https",
          url.host?.lowercased() == base.host?.lowercased(), url.port == base.port,
          let method = action.method, method == "GET" || method == "POST",
          !Env.addysAPIKey.isEmpty else { throw URLError(.badURL) }
    if model.account?.ledgerDeviceID == nil {
      _ = try await WalletService.shared.signingKey()
    }
    guard canClaim, try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else {
      throw WalletError.invalidAddress
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    let payload = try JSONDecoder().decode(SponsoredClaimResponse.self, from: data).payload
    guard payload.success else { throw URLError(.badServerResponse) }
    return payload.claimTransactionStatus?.transactionHash == nil
  }
}

private struct SponsoredClaimResponse: Decodable {
  struct Payload: Decodable {
    struct TransactionStatus: Decodable {
      let transactionHash: String?
      enum CodingKeys: String, CodingKey { case transactionHash = "transaction_hash" }
    }
    let success: Bool
    let claimTransactionStatus: TransactionStatus?
    enum CodingKeys: String, CodingKey { case success; case claimTransactionStatus = "claim_transaction_status" }
  }
  let payload: Payload
}
