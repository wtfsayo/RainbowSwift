// Port of src/features/transfer/components/SendAssetFormCollectible.js
// SendAssetList -> family header 49, collectible row 59, artwork 40
// SendAssetFormCollectible -> selected row 70, centered artwork, horizontal inset 19
// SendConfirmationSheet -> inset 24, artwork 50, recipient, hold-to-send 56
import SwiftUI
import UIKit

struct SendNFTPicker: View {
  let store: NFTStore
  let onSelect: (UniqueToken) -> Void
  @State private var open: Set<String> = []

  var body: some View {
    VStack(spacing: 0) {
      ForEach(store.collections.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { collection in
        let key = collection.id.lowercased()
        let tokens = (store.tokens[key] ?? []).filter { $0.isSendable == true }
        if !tokens.isEmpty {
          Button {
            if open.contains(key) { open.remove(key) } else { open.insert(key) }
          } label: {
            HStack(spacing: 10) {
              RainbowCoinIcon(icon: collection.imageUrl.flatMap(URL.init(string:)), symbol: collection.name, size: 30)
              RText(collection.name, .sub15Semibold, numberOfLines: 1)
              Spacer()
              RText(String(tokens.count), .sub15, token: .labelSecondary)
              Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 8, height: 18)
                .foregroundStyle(RColor.Legacy.dark).rotationEffect(.degrees(open.contains(key) ? 90 : 0))
            }.frame(height: 49).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 1.05))
          if open.contains(key) {
            ForEach(tokens) { token in
              Button { onSelect(token) } label: {
                HStack(spacing: 12) {
                  NFTArtworkImage(uri: token.images.lowResUrl ?? token.images.highResUrl) { $0.resizable().scaledToFill() } placeholder: { _ in RColor.fill }
                    .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
                  VStack(alignment: .leading, spacing: 4) {
                    RText(token.name ?? "#\(token.tokenId)", .sub15Semibold, numberOfLines: 1)
                    RText(token.collectionName ?? "", .caption13, token: .labelSecondary, numberOfLines: 1)
                  }
                  Spacer()
                }.frame(height: 59).contentShape(Rectangle())
              }.buttonStyle(.pressAnimation(scaleTo: 0.98))
              .accessibilityIdentifier("send-collectible")
            }
          }
        }
      }
    }
    .task(id: store.collections.count) {
      for collection in store.collections { await store.loadCollection(collection) }
      if store.nextPageKey != nil { await store.loadNextPage() }
    }
  }
}

struct SendNFTFlow: View {
  let token: UniqueToken
  let recipient: String?
  let recipientLabel: String
  let clear: () -> Void
  let validateRecipient: () -> Bool
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var sending = false
  @State private var dismissAfterSend = false
  @State private var error: String?
  @State private var quote: Quote?
  @State private var preparedQuote: Quote?
  @State private var gasBalance: Decimal?
  @State private var suggestions: SendGasSuggestions?
  @State private var speed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @AppStorage("experimental.ENS Profiles") private var profilesEnabled = true
  @State private var ensRecords: ENSRecords?
  @State private var ensAvailableOptions: Set<ENSTransferOption> = []
  @State private var ensOptions: Set<ENSTransferOption> = []
  @State private var estimatedENSOptions: Set<ENSTransferOption> = []
  @State private var ensCalls: [ENSTransferCall] = []
  @State private var ensEstimating = false
  @State private var estimatedID = ""
  @State private var confirmationGas = false
  @State private var nftColor: Color = RColor.Legacy.appleBlue
  @State private var imageSize = CGSize(width: 512, height: 512)

  private struct Quote: Identifiable {
    let id = UUID()
    let recipient: String
    let owner: String
    let network: TransferNetwork
    let gasLimit: Int
    let maxFee: Decimal
    let priority: Decimal
    let l1Fee: Decimal
    let data: Data
  }

  private var network: BackendNetwork? {
    let resolvedNetwork = token.network
    return BackendNetworksStore.shared.networks.first { String($0.id) == resolvedNetwork || $0.name.caseInsensitiveCompare(resolvedNetwork ?? "") == .orderedSame || ($0.id == 1 && ["mainnet", "ethereum"].contains(resolvedNetwork?.lowercased() ?? "")) }
  }
  private var title: String { token.name ?? "\(token.collectionName ?? "NFT") #\(token.tokenId)" }
  private var ensName: String? { token.name?.split(whereSeparator: \.isWhitespace).first.map(String.init) }
  private var isENS: Bool { token.type == "ens" && profilesEnabled }

  private func maxFee(_ quote: Quote) -> Decimal {
    guard let suggestions else { return quote.maxFee }
    return speed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: speed)
  }

  private func priorityFee(_ quote: Quote) -> Decimal {
    guard let suggestions else { return quote.priority }
    return speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed)
  }

  private var ensEstimateID: String {
    ensOptions.map(\.rawValue).sorted().joined(separator: ",") + "|\(speed.rawValue)|\(customFee?.base.description ?? "")|\(customFee?.priority.description ?? "")|\(suggestions?.isEIP1559.description ?? "")|\(suggestions?.data.baseFeeSuggestion ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.normal ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.fast ?? "")|\(suggestions?.data.maxPriorityFeeSuggestions.urgent ?? "")|\(suggestions?.legacyPrices?.normal.description ?? "")|\(suggestions?.legacyPrices?.fast.description ?? "")|\(suggestions?.legacyPrices?.urgent.description ?? "")"
  }

  private var reviewState: (enabled: Bool, label: String) {
    guard let recipient, let quote = preparedQuote, quote.recipient == recipient, quote.owner == app.account?.address, let suggestions, let gasBalance else {
      return (false, L.t("button.confirm_exchange.loading"))
    }
    let fee = maxFee(quote)
    if gasBalance < fee * Decimal(quote.gasLimit) + quote.l1Fee {
      let symbol = app.userAssets?.first { $0.chainId == quote.network.chainID && $0.isNativeAsset }?.symbol ?? ""
      return (false, L.t("button.confirm_exchange.insufficient_token", ["tokenName": symbol]))
    }
    let base = speed == .custom ? (customFee?.base ?? suggestions.maxBaseFee(for: .normal)) : suggestions.maxBaseFee(for: speed)
    if base <= Decimal(string: "0.00000000001")! {
      return (false, L.t("button.confirm_exchange.invalid_fee"))
    }
    return (true, L.t("button.confirm_exchange.review"))
  }

  var body: some View {
    VStack(spacing: 15) {
      Button(action: clear) {
        HStack(spacing: 12) {
          artwork.frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
          VStack(alignment: .leading) {
            RText(title, .sub15Semibold, numberOfLines: 1)
            if let collection = token.collectionName { RText(collection, .caption13, token: .labelSecondary, numberOfLines: 1) }
          }
          Spacer()
          RText("􀁴", RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), weight: .heavy, color: nftColor)
        }.padding(.horizontal, 15).frame(height: 70).contentShape(Rectangle())
      }
      // SendAssetForm.js:105-110: ShadowStack backgroundColor colors.white (#FFFFFF / dark #12131A), scaleTo 0.925.
      .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 20))
      .buttonStyle(.pressAnimation(scaleTo: 0.925))
      Spacer(minLength: 20)
      artwork
        .frame(width: previewSize.width, height: previewSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 20))
      Spacer(minLength: 20)
      Button {
        if reviewState.enabled && validateRecipient() { quote = preparedQuote }
      } label: {
        HStack(spacing: 4) {
          if reviewState.enabled {
            RText("􀕹", RainbowType(size: 20, lineHeight: 24, tracking: 0.6, weight: .heavy), weight: .heavy, color: RColor.label)
          }
          Text(reviewState.label)
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
        .foregroundStyle(RColor.label).frame(maxWidth: .infinity).frame(height: 52)
      }
      .background(nftColor, in: Capsule())
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
      .disabled(!reviewState.enabled || sending)
      SendGasButton(suggestions: suggestions, speed: $speed, gasLimit: preparedQuote?.gasLimit, customFee: customFee,
                    ethPrice: network.flatMap { app.nativeAssetPrice(chainId: $0.id) }, l1Fee: preparedQuote?.l1Fee,
                    chainId: network?.id ?? 1, networkName: network?.label ?? "Ethereum") { editingGas = true }
    }
    .padding(.horizontal, 19).padding(.bottom, 53)
    .task(id: "\(token.id)|\(recipient ?? "")|\(network?.id ?? 0)|\(app.account?.address ?? "")|\(profilesEnabled)") {
      await prepare()
    }
    .task(id: token.id) {
      let urls = NFTImageURLs(images: token.images, imageCDNEnabled: remoteConfig.bool("image_cdn_enabled"))
      guard let image = urls.lowRes, let url = EnsResolver.resourceURL(image) else { return }
      async let color = urls.dominantColor()
      if let (data, _) = try? await URLSession.shared.data(from: url), let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 {
        imageSize = image.size
      }
      nftColor = await color ?? RColor.Legacy.appleBlue
    }
    .task(id: network?.id) {
      guard let id = network?.id, let network = TransferNetwork.broadcasting(chainId: id) else { return }
      while !Task.isCancelled {
        suggestions = try? await SendGasSuggestions.fetch(network: network)
        try? await Task.sleep(for: .seconds(15))
      }
    }
    .panModalSheet(isPresented: $editingGas, longFormHeight: .content, backdropOpacity: 1,
                   background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
      if let suggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: preparedQuote?.gasLimit, initial: customFee,
                       ethPrice: network.flatMap { app.nativeAssetPrice(chainId: $0.id) }, l1Fee: preparedQuote?.l1Fee, nft: token, speed: $speed) { customFee = $0 }
      }
    }
    .alert("Unable to send", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .panModalSheet(item: $quote, onDismiss: {
      if dismissAfterSend { dismissAfterSend = false; dismiss() }
    }, longFormHeight: .content, backdropOpacity: 0.7,
                   background: RColor.surfacePrimary, handleStyle: .sheet) { quote in
      SendConfirmation(nft: token, chainId: quote.network.chainID, badgeURL: network?.icons?.badgeURL.flatMap(URL.init(string:)),
                       recipient: recipientLabel.isEmpty ? quote.recipient : recipientLabel, recipientAddress: quote.recipient,
                       from: app.account?.displayName ?? "", fromAddress: quote.owner,
                       isOwnWallet: app.wallets.contains { $0.address.caseInsensitiveCompare(quote.recipient) == .orderedSame && !$0.isReadOnly },
                       fee: AmountFormatting.plainString((maxFee(quote) * Decimal(quote.gasLimit + ensCalls.reduce(0) { $0 + $1.gasLimit }) + quote.l1Fee) / pow(10, 18)),
                       insufficientGas: gasBalance.map { $0 < maxFee(quote) * Decimal(quote.gasLimit + ensCalls.reduce(0) { $0 + $1.gasLimit }) + quote.l1Fee } ?? false,
                       sending: sending, networkName: network?.label ?? quote.network.name,
                       ensAvailableOptions: ensAvailableOptions,
                       ensOptions: Binding(get: { ensOptions }, set: { ensOptions = $0; ensEstimating = true }),
                       ensEstimating: isENS && (ensEstimating || estimatedENSOptions != ensOptions || estimatedID != ensEstimateID), isENS: isENS,
                       ensGasContent: AnyView(SendGasButton(suggestions: suggestions,
                         speed: Binding(get: { speed }, set: { if speed != $0 { speed = $0; ensEstimating = true } }),
                         gasLimit: quote.gasLimit + ensCalls.reduce(0) { $0 + $1.gasLimit }, customFee: customFee,
                         ethPrice: app.nativeAssetPrice(chainId: quote.network.chainID), l1Fee: quote.l1Fee,
                         chainId: quote.network.chainID, networkName: network?.label ?? quote.network.name) { confirmationGas = true })) {
        Task { await broadcast(quote) }
      }
      .task(id: "\(isENS)|\(ensEstimateID)") {
        if isENS {
          await estimateENSOptions(quote)
        } else {
          ensCalls = []
          estimatedENSOptions = ensOptions
          estimatedID = ensEstimateID
          ensEstimating = false
        }
      }
      .panModalSheet(isPresented: $confirmationGas, longFormHeight: .content, backdropOpacity: 1,
                     background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
        if let suggestions {
          CustomGasSheet(suggestions: suggestions, gasLimit: quote.gasLimit + ensCalls.reduce(0) { $0 + $1.gasLimit },
                         initial: customFee, ethPrice: app.nativeAssetPrice(chainId: quote.network.chainID),
                         l1Fee: quote.l1Fee, nft: token, speed: $speed) {
            if customFee?.base != $0.base || customFee?.priority != $0.priority {
              customFee = $0
              ensEstimating = true
            }
          }
        }
      }
    }
  }

  private var previewSize: CGSize {
    let screen = UIScreen.main.bounds.size
    let maxWidth = screen.width - 38
    let maxHeight = screen.height - (screen.height >= 812 ? 440 : screen.height <= 568 ? 360 : 420)
    let scale = min(maxWidth / imageSize.width, maxHeight / imageSize.height)
    return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
  }

  private var artwork: some View {
    NFTArtworkImage(uri: token.images.highResUrl ?? token.images.lowResUrl) { $0.resizable().scaledToFit() } placeholder: { _ in RColor.fill }
  }

  @MainActor private func prepare() async {
    preparedQuote = nil
    gasBalance = nil
    guard let account = app.account, !account.isReadOnly, let recipient, let chainId = network?.id,
          let network = TransferNetwork.broadcasting(chainId: chainId), let contract = token.contractAddress,
          token.isSendable == true else { return }
    do {
      var records: ENSRecords?
      var available: Set<ENSTransferOption> = []
      if isENS {
        guard let name = ensName, network.chainID == 1 else { throw ENSRegistrationError.invalidName }
        async let loadedRecords = ENSRecordsService.fetch(name: name)
        async let loadedConfiguration = EnsResolver(rpc: network.rpc).configuration(forName: name)
        let (profile, configuration) = try await (loadedRecords, loadedConfiguration)
        records = profile
        if configuration?.owner?.caseInsensitiveCompare(account.address) == .orderedSame {
          if !profile.text.isEmpty || !profile.coins.isEmpty || profile.contenthash != nil { available.insert(.clearRecords) }
          if profile.coins[60]?.caseInsensitiveCompare(recipient) != .orderedSame { available.insert(.setAddress) }
        }
        if configuration?.registrant?.caseInsensitiveCompare(account.address) == .orderedSame,
           configuration?.owner?.caseInsensitiveCompare(recipient) != .orderedSame {
          available.insert(.transferControl)
        }
      }
      let data = try SendNFTCalldata.transfer(token: token, from: account.address, to: recipient)
      let suggestions = try await SendGasSuggestions.fetch(network: network)
      async let estimate = network.rpc.estimateGas(from: account.address, to: contract, value: 0, data: data)
      async let balance = network.rpc.balance(address: account.address)
      let (gas, funds) = try await (estimate, balance)
      guard gas > 0, gas < Decimal(Int.max / 2) else { throw RPCError.badResponse }
      let limit = NSDecimalNumber(decimal: gas).intValue
      let l1Fee = try await SendSheet.calculateL1Fee(network: network, from: account.address, to: contract, value: 0, data: data, gasLimit: limit)
      let fee = speed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: speed)
      let priority = speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed)
      guard !Task.isCancelled, app.account?.address == account.address, self.recipient == recipient else { return }
      self.suggestions = suggestions
      ensRecords = records
      ensAvailableOptions = available
      ensOptions = []
      estimatedID = ""
      estimatedENSOptions = []
      ensCalls = []
      ensEstimating = false
      gasBalance = funds
      preparedQuote = Quote(recipient: recipient, owner: account.address, network: network, gasLimit: limit, maxFee: fee, priority: priority, l1Fee: l1Fee, data: data)
    } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }

  @MainActor private func estimateENSOptions(_ quote: Quote) async {
    let options = ensOptions
    let estimateID = ensEstimateID
    ensEstimating = true
    do {
      let estimated: [ENSTransferCall]
      if let records = ensRecords, let name = ensName {
        estimated = try await ENSTransfer.estimate(name: name, records: records, recipient: quote.recipient,
                                                    owner: quote.owner, options: options, network: quote.network)
      } else {
        estimated = []
      }
      let funds = try await quote.network.rpc.balance(address: quote.owner)
      guard !Task.isCancelled, estimateID == ensEstimateID else { return }
      let totalGas = quote.gasLimit + estimated.reduce(0) { $0 + $1.gasLimit }
      guard funds >= maxFee(quote) * Decimal(totalGas) + quote.l1Fee else {
        self.quote = nil
        error = "Insufficient ETH for the network fee."
        return
      }
      gasBalance = funds
      ensCalls = estimated
      estimatedENSOptions = options
      estimatedID = estimateID
      ensEstimating = false
    } catch {
      guard !Task.isCancelled, estimateID == ensEstimateID else { return }
      self.quote = nil
      self.error = error.localizedDescription
    }
  }

  @MainActor private func broadcast(_ quote: Quote) async {
    guard (!isENS || (!ensEstimating && estimatedENSOptions == ensOptions && estimatedID == ensEstimateID)),
          !sending, let suggestions, let gasBalance, let contract = token.contractAddress, recipient == quote.recipient,
          app.account?.address == quote.owner, app.account?.isReadOnly == false,
          gasBalance >= maxFee(quote) * Decimal(quote.gasLimit + ensCalls.reduce(0) { $0 + $1.gasLimit }) + quote.l1Fee else { return }
    let selectedFee = maxFee(quote)
    let selectedPriority = priorityFee(quote)
    let isEIP1559 = suggestions.isEIP1559
    let fee: TransferSigner.Fee = isEIP1559
      ? .eip1559(maxFee: AmountFormatting.plainString(selectedFee), priorityFee: AmountFormatting.plainString(selectedPriority))
      : .legacy(AmountFormatting.plainString(selectedFee))
    sending = true
    defer { sending = false }
    do {
      let rpc = quote.network.rpc
      async let nonce = rpc.nonce(address: quote.owner)
      async let chain = rpc.chainID()
      let (n, c) = try await (nonce, chain)
      guard c == quote.network.chainID, TransferNetwork.broadcasting(chainId: c) != nil,
            try WalletService.shared.ethereumAddress().lowercased() == quote.owner.lowercased() else { throw WalletError.noWallet }
      var nextNonce = n
      for call in ensCalls {
        let input = try TransferSigner.contractCallInput(to: call.to, valueWei: "0", data: call.data,
          fee: fee,
          gasLimit: call.gasLimit, nonce: nextNonce, chainId: c)
        let signed = try await TransferSigner.sign(input)
        guard app.account?.address == quote.owner, recipient == quote.recipient,
              try await rpc.chainID() == c else { throw WalletError.noWallet }
        let hash = try await rpc.sendRawTransaction(signedHex: signed)
        PendingSendStore.save(PendingSend(hash: hash, from: quote.owner, to: call.to, contract: call.to,
                                          amountUnits: "0", gasLimit: call.gasLimit, nonce: nextNonce, chainID: c,
                                          symbol: "ETH", assetName: title, iconURL: nil, decimals: 18,
                                          createdAt: Date(), action: "contract_interaction",
                                          maxFee: AmountFormatting.plainString(selectedFee), priorityFee: AmountFormatting.plainString(selectedPriority), gasPricingType: isEIP1559 ? "eip1559" : "legacy", legacyGasPrice: isEIP1559 ? nil : AmountFormatting.plainString(selectedFee),
                                          call: PendingSend.Call(to: call.to, value: "0", data: call.data)))
        nextNonce += 1
      }
      let input = try TransferSigner.contractCallInput(to: contract, valueWei: "0", data: quote.data,
        fee: fee,
        gasLimit: quote.gasLimit, nonce: nextNonce, chainId: c)
      let signed = try await TransferSigner.sign(input)
      guard app.account?.address == quote.owner, recipient == quote.recipient,
            TransferNetwork.broadcasting(chainId: c) != nil,
            try await rpc.chainID() == c else { throw WalletError.noWallet }
      let hash = try await rpc.sendRawTransaction(signedHex: signed)
      PendingSendStore.save(PendingSend(hash: hash, from: quote.owner, to: quote.recipient, contract: contract,
                                        amountUnits: "1", gasLimit: quote.gasLimit, nonce: nextNonce, chainID: c,
                                        symbol: token.collectionName ?? "NFT", assetName: title,
                                        iconURL: (token.images.lowResUrl ?? token.images.highResUrl).flatMap(URL.init(string:)),
                                        decimals: 0, createdAt: Date(), action: "send",
                                        maxFee: AmountFormatting.plainString(selectedFee), priorityFee: AmountFormatting.plainString(selectedPriority), gasPricingType: isEIP1559 ? "eip1559" : "legacy", legacyGasPrice: isEIP1559 ? nil : AmountFormatting.plainString(selectedFee),
                                        call: PendingSend.Call(to: contract, value: "0", data: quote.data), assetType: "nft"))
      NFTStore.didSend(token, from: quote.owner)
      dismissAfterSend = true
      self.quote = nil
    } catch { self.quote = nil; self.error = error.localizedDescription }
  }
}

enum SendNFTCalldata {
  static func transfer(token: UniqueToken, from: String, to: String) throws -> Data {
    func address(_ value: String) throws -> Data {
      guard AddressValidation.isValidAddress(value), let data = Data(hexString: String(value.dropFirst(2))), data.count == 20 else { throw WalletError.invalidAddress }
      return Data(repeating: 0, count: 12) + data
    }
    let raw = token.tokenId
    let id: Data
    if raw.lowercased().hasPrefix("0x") {
      var hex = String(raw.dropFirst(2))
      guard !hex.isEmpty, hex.allSatisfy({ $0.isHexDigit }) else { throw TransferError.invalidAmount }
      if hex.count % 2 != 0 { hex = "0" + hex }
      guard let value = Data(hexString: hex) else { throw TransferError.invalidAmount }
      id = value
    } else {
      guard !raw.isEmpty, raw.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { throw TransferError.invalidAmount }
      id = Data.bigEndianDecimal(raw)
    }
    guard id.count <= 32 else { throw TransferError.invalidAmount }
    let tokenID = Data(repeating: 0, count: 32 - id.count) + id
    let mainnet = ["mainnet", "ethereum", "1"].contains(token.network?.lowercased() ?? "")
    let contract = token.contractAddress?.lowercased()
    if mainnet && contract == "0x06012c8cf97bead5deae237070f9587f8e7a266d" {
      return Data([0xa9, 0x05, 0x9c, 0xbb]) + (try address(to)) + tokenID
    }
    if mainnet && contract == "0xb47e3cd837ddf8e4c57f05d70ab865de6e193bbb" {
      return Data([0x8b, 0x72, 0xa2, 0xec]) + (try address(to)) + tokenID
    }
    let standard = (token.standard ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    let prefix: Data
    let suffix: Data
    switch standard {
    case "erc721": prefix = Data([0x23, 0xb8, 0x72, 0xdd]); suffix = Data()
    case "erc1155":
      prefix = Data([0xf2, 0x42, 0x43, 0x2a])
      suffix = Data(repeating: 0, count: 31) + Data([1]) + Data(repeating: 0, count: 31) + Data([160]) + Data(repeating: 0, count: 32)
    default: throw TransferError.invalidAmount
    }
    return prefix + (try address(from)) + (try address(to)) + tokenID + suffix
  }
}
