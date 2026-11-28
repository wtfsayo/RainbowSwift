// Port of src/screens/Airdrops/ClaimAirdropSheet.tsx
// Panel: height 593, inset 8, radius 42; header top 32, 20 heavy, separator
// inset 30. Coin 96; value 44 black; amount pill height 44 radius 22;
// creator 13; footer separator, hold button height 48, 400ms hold, gap 16.
import SwiftUI

struct ClaimAirdropSheet: View {
  let airdrop: Airdrop
  var network: BackendNetwork?
  var hideViewTokenButton = false
  var onClaimed: () -> Void = {}
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var gas: Decimal?
  @State private var price: Decimal?
  @State private var enoughGas = false
  @State private var isClaiming = false
  @State private var submitted = false
  @State private var broadcastStarted = false
  @State private var error: String?
  @State private var selectedAsset: WalletAsset?

  private var canClaim: Bool {
    airdrop.claimable.network == 1 && TransferNetwork.broadcasting(chainId: 1) != nil &&
      airdrop.claimable.actionType == "transaction" && model.account?.isReadOnly == false
  }

  var body: some View {
    VStack(spacing: 20) {
      VStack(spacing: 24) {
        Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5)
        RText(L.t("token_launcher.claim_airdrop_sheet.title", ["symbol": airdrop.asset.symbol]), .title20, weight: .heavy, numberOfLines: 1)
        RColor.separatorSecondary.frame(height: 1)
      }.padding(.horizontal, 30).padding(.top, 10)
      RainbowCoinIcon(icon: airdrop.asset.iconURL.flatMap(URL.init(string:)), symbol: airdrop.asset.symbol, size: 96)
      RText(AmountFormatting.nativeDisplay(airdrop.claimable.totalValue), .heading44, weight: .black)
      if let amount = airdrop.claimable.assets.first {
        RText(AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: amount.amount, decimals: amount.asset.decimals), decimals: 18, symbol: airdrop.asset.symbol), .title20, weight: .heavy)
          .padding(.horizontal, 16).frame(height: 44).background(RColor.fill, in: Capsule())
      }
      if let creator = airdrop.claimable.creatorAddress {
        RText("\(L.t("token_launcher.claim_airdrop_sheet.gifted_to")) \(L.t("token_launcher.claim_airdrop_sheet.you")) \(L.t("token_launcher.claim_airdrop_sheet.by")) \(AccountProfile.abbreviateAddress(creator))", .caption13, weight: .semibold, token: .labelQuaternary)
      }
      RColor.separatorSecondary.frame(height: 1).padding(.horizontal, 30)
      if submitted {
        Button(L.t("button.done")) { dismiss() }.buttonStyle(.pressAnimation(scaleTo: 0.925))
        RText(L.t("token_launcher.claim_airdrop_sheet.successfully_claimed"), .caption13, weight: .heavy)
      } else if canClaim && !broadcastStarted {
        RText(L.t(isClaiming ? "token_launcher.claim_airdrop_sheet.claiming" : (!enoughGas && gas != nil ? "claimables.panel.insufficient_funds" : "token_launcher.claim_airdrop_sheet.hold_to_claim")), .title20, weight: .heavy, color: .black)
          .frame(maxWidth: .infinity).frame(height: 48).background(Color.white, in: Capsule())
          .opacity(enoughGas && !isClaiming ? 1 : 0.5)
          .contentShape(Capsule())
          .onLongPressGesture(minimumDuration: 0.4) { if enoughGas && !isClaiming { Task { await claim() } } }
          .accessibilityAddTraits(.isButton)
      } else {
        RText("Claim unavailable", .body17, weight: .semibold, token: .labelTertiary)
      }
      if !hideViewTokenButton {
        Button(L.t("token_launcher.claim_airdrop_sheet.view_coin")) {
          selectedAsset = WalletAsset(token: airdrop.asset.assetCode, chainId: airdrop.claimable.network,
            chainName: network?.label, symbol: airdrop.asset.symbol, name: airdrop.asset.name,
            decimals: airdrop.asset.decimals, iconURL: airdrop.asset.iconURL.flatMap(URL.init(string:)),
            primaryColor: airdrop.asset.colors?.primary)
        }
        .frame(maxWidth: .infinity).frame(height: 48)
        .background(Color.white.opacity(0.08), in: Capsule())
        .buttonStyle(.pressAnimation(scaleTo: 0.925))
      }
      if let gas, let price, !submitted {
        RText("\(AmountFormatting.significantDecimals(gas * price / Decimal(string: "1000000000000000000")!, decimals: 18)) ETH \(L.t("token_launcher.claim_airdrop_sheet.to_claim_on", ["network": network?.label ?? "Ethereum"]))", .caption13, weight: .bold, color: enoughGas ? RForeground.labelTertiary.resolve(mode: .dark) : RColor.negative)
      }
      if let error { RText(error, .caption13, color: RColor.negative, align: .center) }
      Spacer(minLength: 0)
    }
    .rainbowColorMode(.dark)
    .padding(.horizontal, 24).frame(maxWidth: .infinity).frame(height: 593)
    .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 42))
    .task { await estimate() }
    .expandedAssetSheet(item: $selectedAsset) { asset in
      ExpandedAssetSheet(asset: asset, hideClaimSection: true) { selectedAsset = nil }
    }
  }

  private func action() throws -> (String, Data) {
    guard let action = airdrop.claimable.actions?.first, (action.chainID ?? 1) == 1,
          let to = action.addressTo, AddressValidation.isValidAddress(to),
          let calldata = action.calldata, let data = Data(hexString: calldata) else { throw RPCError.badResponse }
    return (to, data)
  }

  @MainActor private func estimate() async {
    guard canClaim, let address = model.account?.address else { return }
    do {
      guard let network = TransferNetwork.broadcasting(chainId: 1) else { throw RPCError.badResponse }
      guard try await network.rpc.chainID() == network.chainID else { throw RPCError.badResponse }
      let (to, data) = try action()
      let estimated = try await network.rpc.estimateGas(from: address, to: to, value: 0, data: data)
      let gasPrice = try await network.rpc.gasPrice()
      let balance = try await network.rpc.balance(address: address)
      gas = estimated
      price = gasPrice
      enoughGas = estimated > 0 && estimated <= Decimal(Int.max) && balance >= estimated * gasPrice
    } catch { self.error = error.localizedDescription }
  }

  @MainActor private func claim() async {
    guard canClaim, enoughGas, !isClaiming, !broadcastStarted, let address = model.account?.address else { return }
    isClaiming = true
    error = nil
    defer { isClaiming = false }
    do {
      guard let network = TransferNetwork.broadcasting(chainId: 1) else { throw RPCError.badResponse }
      guard network.chainID == 1, try await network.rpc.chainID() == network.chainID else { throw RPCError.badResponse }
      let (to, data) = try action()
      let estimated = try await network.rpc.estimateGas(from: address, to: to, value: 0, data: data)
      let gasPrice = try await network.rpc.gasPrice()
      let balance = try await network.rpc.balance(address: address)
      guard estimated > 0, estimated <= Decimal(Int.max), balance >= estimated * gasPrice else { throw RPCError.badResponse }
      let nonce = try await network.rpc.nonce(address: address)
      guard canClaim, model.account?.address.lowercased() == address.lowercased(),
            try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
      let input = try TransferSigner.contractCallInput(to: to, valueWei: "0", data: data,
        fee: .legacy(AmountFormatting.plainString(gasPrice)), gasLimit: NSDecimalNumber(decimal: estimated).intValue,
        nonce: nonce, chainId: network.chainID)
      let signed = try await WalletService.shared.sign(input)
      guard try await network.rpc.chainID() == network.chainID else { throw RPCError.badResponse }
      broadcastStarted = true
      let hash = try await network.rpc.sendRawTransaction(signedHex: signed)
      while !Task.isCancelled {
        if let receipt = try await network.rpc.transactionReceipt(hash: hash) {
          guard receipt.status else { throw RPCError.badResponse }
          submitted = true
          onClaimed()
          return
        }
        try await Task.sleep(for: .seconds(2))
      }
    } catch { self.error = error.localizedDescription }
  }
}
