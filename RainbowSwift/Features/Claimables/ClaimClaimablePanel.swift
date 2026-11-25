// Port of src/screens/claimables/ClaimPanel.tsx
// Panel header, then content top 44 bottom 24, gap 42. Single-token value: icon 40,
// gap 8, value 44 black. Claim control: 48 high, horizontal inset 18, radius 43.
import SwiftUI

struct ClaimClaimablePanel: View {
  let claimable: AddysClaimable
  let address: String
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false
  @State private var submitted = false
  @State private var hasBroadcast = false
  @State private var error: String?

  private var canClaim: Bool {
    claimable.network == 1 && TransferNetwork.active.chainID == 1 &&
      (claimable.actionType == "transaction" || claimable.actionType == "multi_transaction") &&
      model.account?.isReadOnly == false && model.account?.address.lowercased() == address.lowercased()
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        AsyncImage(url: URL(string: claimable.dapp.iconURL)) { image in image.resizable().scaledToFill() }
          placeholder: { RColor.fill }
          .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 11))
        RText(L.t("claimables.panel.claim"), .title20, weight: .heavy)
        Spacer()
      }.padding(.horizontal, 24).padding(.top, 24)
      VStack(spacing: 42) {
        HStack(spacing: 8) {
          if let asset = claimable.assets.first {
            RainbowCoinIcon(icon: asset.asset.iconURL.flatMap(URL.init(string:)), symbol: asset.asset.symbol)
          }
          RText(AmountFormatting.nativeDisplay(claimable.totalValue), .heading44, weight: .black)
        }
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
        }.padding(.horizontal, 18)
      }.padding(.top, 44).padding(.bottom, 24)
    }
    .frame(maxWidth: .infinity)
    .background(RColor.surfaceSecondaryElevated)
  }

  @MainActor private func claim() async {
    guard canClaim, !busy, let actions = claimable.actions, !actions.isEmpty else { return }
    busy = true
    error = nil
    defer { busy = false }
    do {
      let network = TransferNetwork.active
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
}
