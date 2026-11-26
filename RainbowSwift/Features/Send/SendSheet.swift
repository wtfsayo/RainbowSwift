// Port of src/features/transfer/screens/SendSheet.tsx
// SendFlowNavigator -> SendSheet: fixed sheet handle; SendHeader title marginTop 17;
// To: address field, paste/resolution; divider inset 19; contacts or SendAssetList;
// selected token: centered amount + USD inputs, max, send button and gas speed.
// SendConfirmationSheet: amount, token icon, recipient, fee, hold-to-send.
// L2 confirmation: network disclaimer (20px badge, 10px inset, 16px radius).
import SwiftUI
import UIKit

struct SendSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(AppRouter.self) private var router
  /// Explicit params when pushed over another sheet (expanded asset / NFT); app-level presentations use `router.sendPrefill`.
  private let prefill: SendPrefill?

  init(prefill: SendPrefill? = nil) { self.prefill = prefill }

  @State private var recipient = ""
  @State private var resolved: String?
  @State private var selected: WalletAsset?
  @State private var selectedNFT: UniqueToken?
  @State private var nftStore = NFTStore()
  @State private var amount = ""
  @State private var usd = ""
  @State private var gasPrice: Decimal?
  @State private var gasSuggestions: SendGasSuggestions?
  @State private var gasSpeed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @State private var confirmedPriority: Decimal?
  @State private var gasLimit: Int?
  @State private var l1Fee: Decimal?
  @State private var confirmation = false
  @State private var explanation: ExplainType?
  @State private var sending = false
  @State private var error: String?
  @State private var contacts = ContactsStore()
  @State private var editingContact: Contact?
  @State private var showingContactProfile = false
  @State private var removingContact: Contact?
  @State private var watching = false
  private enum AmountField: Hashable { case token, usd }
  @FocusState private var focusedField: AmountField?

  var body: some View {
    VStack(spacing: 0) {
      Capsule().fill(RColor.secondary60).frame(width: 36, height: 5).padding(.top, 8)
      RText(L.t("contacts.send_header"), .heading22, weight: .heavy, color: RColor.label).padding(.top, 17)
      HStack(spacing: 4) {
        RText(L.t("contacts.to_header") + ":", .deprecated16, weight: .bold, color: RColor.secondary60)
        TextField(L.t("fields.address.long_placeholder"), text: $recipient)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .textInputAutocapitalization(.never).autocorrectionDisabled()
          .accessibilityLabel("Recipient address or ENS name")
        if let address = resolved {
          Button {
            editingContact = contacts.contact(for: address)
            showingContactProfile = true
          } label: {
            Image(systemName: contacts.contact(for: address) == nil ? "person.badge.plus" : "person.crop.circle")
              .foregroundStyle(RColor.secondary60)
          }
          .accessibilityLabel(L.t(contacts.contact(for: address) == nil ? "contacts.options.add" : "contacts.options.edit"))
          .buttonStyle(.pressAnimation())
        }
        if resolved == nil {
          Button(L.t("button.paste")) { recipient = UIPasteboard.general.string ?? "" }
            .buttonStyle(.pressAnimation(scaleTo: 0.86))
        }
      }.padding(.horizontal, 19).padding(.vertical, 19)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.horizontal, 19)
      if let nft = selectedNFT {
        SendNFTFlow(token: nft, recipient: resolved, recipientLabel: recipient, clear: { selectedNFT = nil }) {
          if let address = app.account?.address { await nftStore.load(address: address) }
        }
      } else if let asset = selected {
        ScrollView {
          VStack(spacing: 15) {
            SendAssetRow(asset: asset) { selected = nil; gasLimit = nil }
            Spacer(minLength: 35)
            amountField(title: asset.symbol, value: $amount, changed: updateUSD)
            amountField(title: "USD", value: $usd, changed: updateAmount)
            Spacer(minLength: 35)
            SendGasButton(suggestions: gasSuggestions, speed: $gasSpeed, gasLimit: gasLimit, customFee: customFee,
                          ethPrice: app.nativeAssetPrice(chainId: asset.chainId), l1Fee: l1Fee, chainId: asset.chainId,
                          networkName: asset.chainName ?? "Ethereum") {
              editingGas = true
            }
            if TransferNetwork.broadcasting(chainId: asset.chainId) == nil {
              RText("The network specified in this request is not supported by Rainbow.", .deprecated14, weight: .bold, color: RColor.secondary60)
            }
            Button(L.t("button.confirm_exchange.review")) { Task { await prepare() } }
              .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
              .foregroundStyle(RColor.label).frame(maxWidth: .infinity).frame(height: 60)
              .background(Color.blue50, in: RoundedRectangle(cornerRadius: 20))
              .buttonStyle(.pressAnimation(scaleTo: 0.96))
              .disabled(TransferNetwork.broadcasting(chainId: asset.chainId) == nil)
          }.padding(.horizontal, 19).padding(.top, 10)
        }
      } else if resolved == nil {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            let matchingContacts = contacts.contacts
              .filter { recipient.isEmpty || $0.nickname.localizedCaseInsensitiveContains(recipient) }
              .sorted { $0.nickname.localizedCaseInsensitiveCompare($1.nickname) == .orderedAscending }
            if !matchingContacts.isEmpty {
              RText(L.t("contacts.contacts_title"), .deprecated14, weight: .bold, color: RColor.secondary60)
                .frame(height: 40, alignment: .bottom).padding(.bottom, 7)
              ForEach(matchingContacts) { contact in
                Button {
                  recipient = contact.address
                } label: {
                  contactRow(name: contact.nickname, address: contact.address, colorIndex: contact.colorIndex)
                }
                .buttonStyle(.pressAnimation(scaleTo: 0.98))
                .contextMenu {
                  Button(L.t("contacts.options.edit")) { editingContact = contact; showingContactProfile = true }
                  Button(L.t("contacts.options.delete"), role: .destructive) { removingContact = contact }
                }
              }
            }
            let wallets = app.wallets.filter {
              $0.id != app.account?.id &&
              (recipient.isEmpty || $0.displayName.localizedCaseInsensitiveContains(recipient))
            }
            ForEach([false, true], id: \.self) { watching in
              let group = wallets.filter { $0.isReadOnly == watching && contacts.contact(for: $0.address) == nil }
              if !group.isEmpty {
                RText(L.t(watching ? "contacts.watching" : "contacts.my_wallets"), .deprecated14, weight: .bold, color: RColor.secondary60)
                  .frame(height: 40, alignment: .bottom).padding(.bottom, 7)
                ForEach(group) { wallet in
                  Button {
                    recipient = wallet.address
                  } label: {
                    contactRow(name: wallet.displayName, address: wallet.address, colorIndex: wallet.colorIndex)
                  }.buttonStyle(.pressAnimation(scaleTo: 0.98))
                }
              }
            }
          }.padding(.horizontal, 19)
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(app.userAssets ?? []) { asset in
              SendAssetRow(asset: asset) { selected = asset; amount = ""; usd = ""; gasLimit = nil }
            }
            SendNFTPicker(store: nftStore) { token in selectedNFT = token }
          }.padding(.horizontal, 19)
        }
      }
    }
    .background(RColor.surfacePrimary)
    .task(id: app.account?.address) {
      if let address = app.account?.address { await nftStore.load(address: address) }
    }
    .task(id: recipient) { await resolveRecipient() }
    .task(id: selected?.id) {
      gasSuggestions = nil
      guard let asset = selected, let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { return }
      while !Task.isCancelled {
        do {
          let suggestions = try await SendGasSuggestions.fetch(network: network)
          if !Task.isCancelled { gasSuggestions = suggestions }
        } catch {
          if !Task.isCancelled { gasSuggestions = nil }
        }
        try? await Task.sleep(for: .seconds(15))
      }
    }
    .task(id: "\(selected?.id ?? "")|\(resolved ?? "")|\(amount)") {
      gasLimit = nil
      l1Fee = nil
      guard let asset = selected, let network = TransferNetwork.broadcasting(chainId: asset.chainId), let to = resolved, let account = app.account,
            let value = Decimal(string: amount), value > 0, asset.decimals >= 0, asset.decimals <= 38 else { return }
      do {
        try await Task.sleep(for: .milliseconds(300))
        let units = Units.baseUnits(value, decimals: asset.decimals)
        guard let amountUnits = Decimal(string: units) else { return }
        let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
        let destination = asset.isNativeAsset ? to : asset.address
        let transferValue = asset.isNativeAsset ? amountUnits : 0
        let limit = try await estimateGas(rpc: network.rpc, from: account.address, to: destination, value: transferValue, data: data)
        let fee = try await Self.calculateL1Fee(network: network, from: account.address, to: destination, value: transferValue, data: data, gasLimit: limit)
        if !Task.isCancelled { gasLimit = limit; l1Fee = fee }
      } catch {}
    }
    .onAppear {
      if app.account?.isReadOnly == true { watching = true }
      applyPrefill()
    }
    .onDisappear { router.clearSendPrefill() }
    .alert(L.t("wallet.alert.this_wallet_in_watching_mode"), isPresented: $watching) {
      Button(L.t("wallet.alert.nevermind"), role: .cancel) { dismiss() }
    } message: {
      Text(L.t("wallet.alert.looks_like_imported_public_address"))
    }
    .alert("Unable to send", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .confirmationDialog(L.t("contacts.options.delete"), isPresented: Binding(get: { removingContact != nil }, set: { if !$0 { removingContact = nil } }), titleVisibility: .visible) {
      Button(L.t("contacts.options.delete"), role: .destructive) {
        if let contact = removingContact { contacts.remove(address: contact.address) }
        removingContact = nil
      }
      Button(L.t("contacts.options.cancel"), role: .cancel) { removingContact = nil }
    } message: {
      if let contact = removingContact { Text("Are you sure you want to delete \"\(contact.nickname)\" from your contacts?") }
    }
    .sheet(isPresented: $showingContactProfile) {
      if let address = editingContact?.address ?? resolved {
        ContactProfileSheet(address: address, ens: editingContact?.ens ?? (AddressValidation.getNameService(recipient) == .ens ? recipient : nil),
                            existing: editingContact, store: contacts)
          .presentationDetents([.medium, .large])
      }
    }
    .explainSheet(item: $explanation)
    .sheet(isPresented: $editingGas) {
      if let suggestions = gasSuggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: gasLimit, initial: customFee,
                       ethPrice: selected.flatMap { app.nativeAssetPrice(chainId: $0.chainId) }, l1Fee: l1Fee,
                       chainId: selected?.chainId ?? TransferNetwork.active.chainID, speed: $gasSpeed) { fee in
          customFee = fee
        }
      }
    }
    .sheet(isPresented: $confirmation) {
      if let asset = selected, let gasPrice, let gasLimit, let l1Fee {
        SendConfirmation(asset: asset, amount: amount, recipient: contacts.contact(for: resolved ?? "")?.nickname ?? app.wallets.first(where: { $0.address.caseInsensitiveCompare(resolved ?? "") == .orderedSame })?.displayName ?? recipient, recipientAddress: resolved ?? recipient,
                         from: app.account?.displayName ?? "", fromAddress: app.account?.address ?? "", isOwnWallet: app.wallets.contains { $0.address.caseInsensitiveCompare(resolved ?? "") == .orderedSame && !$0.isReadOnly },
                         fee: AmountFormatting.plainString((gasPrice * Decimal(gasLimit) + l1Fee) / pow(10, 18)), sending: sending, networkName: asset.chainName ?? "Ethereum") {
          Task { await broadcast() }
        }
        .presentationDetents(asset.chainId == 8453 ? [.large] : [.medium, .large])
      }
    }
  }

  private func contactRow(name: String, address: String, colorIndex: Int) -> some View {
    HStack(spacing: 10) {
      Text(AccountProfile.addressHashedEmoji(address))
        .frame(width: 40, height: 40)
        .background(RColor.avatarPalette[colorIndex % RColor.avatarPalette.count], in: Circle())
      VStack(alignment: .leading, spacing: 0) {
        Text(name).font(.custom(RainbowWeight.medium.rawValue, size: 17)).foregroundStyle(RColor.label).lineLimit(1)
        Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4))
          .font(.custom(RainbowWeight.medium.rawValue, size: 14)).foregroundStyle(RColor.secondary60)
      }
      Spacer()
    }.frame(height: 59).contentShape(Rectangle())
  }

  private func amountField(title: String, value: Binding<String>, changed: @escaping (String) -> Void) -> some View {
    HStack {
      TextField("0", text: value).keyboardType(.decimalPad)
        .font(.custom(RainbowWeight.heavy.rawValue, size: 34))
        .accessibilityLabel("Amount in \(title)")
        .focused($focusedField, equals: title == "USD" ? .usd : .token)
        .onChange(of: value.wrappedValue) { _, newValue in
          if focusedField == (title == "USD" ? .usd : .token) { changed(newValue) }
        }
      RText(title, .title20, weight: .heavy, color: RColor.secondary60)
      Button(L.t("wallet.transaction.max")) { Task { await setMax() } }
        .buttonStyle(.pressAnimation(scaleTo: 0.86))
    }
  }

  private func updateUSD(_ text: String) {
    guard let price = selected?.priceUSD, let value = Decimal(string: text), price > 0 else { usd = ""; return }
    let next = AmountFormatting.plainString(value * Decimal(price))
    if usd != next { usd = next }
  }
  private func updateAmount(_ text: String) {
    guard let price = selected?.priceUSD, let value = Decimal(string: text), price > 0 else { return }
    // Programmatic changes are ignored by the field's focus-aware handler.
    let next = AmountFormatting.plainString(value / Decimal(price))
    if amount != next { amount = next }
  }

  /// Seeds recipient / asset / amount from RN-style SEND_SHEET params (scanner EIP-681, asset sheet send).
  private func applyPrefill() {
    guard let prefill = self.prefill ?? router.sendPrefill else { return }
    selectedNFT = prefill.nft
    if let recipient = prefill.recipient { self.recipient = recipient }
    if let address = prefill.assetAddress?.lowercased() {
      selected = app.userAssets?.first { $0.address.lowercased() == address && (prefill.chainId == nil || $0.chainId == prefill.chainId) }
    }
    if let value = prefill.amount, selected != nil {
      amount = AmountFormatting.plainString(value)
      updateUSD(amount)
    }
  }

  @MainActor private func resolveRecipient() async {
    let query = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
    resolved = nil
    if AddressValidation.isValidAddress(query) { resolved = query; return }
    guard let service = AddressValidation.getNameService(query) else { return }
    do {
      try await Task.sleep(for: .milliseconds(300))
      let result: String?
      switch service {
      case .ens: result = try await EnsResolver().address(forName: query)
      case .unstoppable: result = try await UnstoppableResolver().address(forName: query)
      }
      guard !Task.isCancelled, recipient.trimmingCharacters(in: .whitespacesAndNewlines) == query else { return }
      resolved = result
    } catch { if !Task.isCancelled { resolved = nil } }
  }

  @MainActor private func setMax() async {
    guard let asset = selected else { return }
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { error = "The network specified in this request is not supported by Rainbow."; return }
    if !asset.isNativeAsset {
      amount = AmountFormatting.plainString(asset.amount)
      updateUSD(amount)
      return
    }
    guard let address = resolved, let account = app.account else { error = "Enter a valid recipient first."; return }
    do {
      guard let suggestions = gasSuggestions else { throw RPCError.badResponse }
      let price = gasSpeed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: gasSpeed)
      let balance = try await network.rpc.balance(address: account.address)
      let estimate = try await estimateGas(rpc: network.rpc, from: account.address, to: address, value: 0, data: Data())
      let fee = try await Self.calculateL1Fee(network: network, from: account.address, to: address, value: balance, data: Data(), gasLimit: estimate)
      gasPrice = price; gasLimit = estimate; l1Fee = fee
      amount = AmountFormatting.plainString(max(0, balance - price * Decimal(estimate) - fee) / pow(10, 18))
      updateUSD(amount)
    } catch { self.error = error.localizedDescription }
  }

  @MainActor private func prepare() async {
    guard let account = app.account, !account.isReadOnly else { watching = true; return }
    guard let asset = selected, let to = resolved else { error = "Enter a valid recipient and select an asset."; return }
    if !asset.isNativeAsset && to.lowercased() == asset.address.lowercased() {
      explanation = .sendingToContract
      return
    }
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { error = "The network specified in this request is not supported by Rainbow."; return }
    guard !amount.isEmpty, amount.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
          amount.filter({ $0 == "." }).count <= 1,
          let value = Decimal(string: amount), value > 0, value <= asset.amount,
          asset.decimals >= 0, asset.decimals <= 38 else { error = "Enter an amount within your balance."; return }
    let units = Units.baseUnits(value, decimals: asset.decimals)
    guard Decimal(string: units).map({ $0 / pow(10, asset.decimals) == value }) == true else { error = "Amount has too many decimal places."; return }
    do {
      let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
      guard let amountUnits = Decimal(string: units) else { throw RPCError.badResponse }
      let suggestions = try await SendGasSuggestions.fetch(network: network)
      let speed = gasSpeed
      let destination = asset.isNativeAsset ? to : asset.address
      let transferValue = asset.isNativeAsset ? amountUnits : 0
      async let limit = estimateGas(rpc: network.rpc, from: account.address, to: destination, value: transferValue, data: data)
      async let balance = network.rpc.balance(address: account.address)
      let (l, b) = try await (limit, balance)
      let fee = try await Self.calculateL1Fee(network: network, from: account.address, to: destination, value: transferValue, data: data, gasLimit: l)
      let p = speed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: speed)
      let priority = speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed)
      guard app.account?.address == account.address, selected?.id == asset.id, resolved == to, Decimal(string: amount) == value, gasSpeed == speed else { return }
      let cost = p * Decimal(l) + fee + (asset.isNativeAsset ? amountUnits : 0)
      guard b >= cost else { error = "Insufficient ETH for the amount and network fee."; return }
      gasSuggestions = suggestions; gasPrice = p; gasLimit = l; l1Fee = fee
      confirmedPriority = priority; confirmation = true
    } catch { self.error = error.localizedDescription }
  }

  @MainActor private func broadcast() async {
    guard !sending, let account = app.account, !account.isReadOnly, let asset = selected,
          let network = TransferNetwork.broadcasting(chainId: asset.chainId), let to = resolved, let value = Decimal(string: amount), value > 0,
          let price = gasPrice, let priority = confirmedPriority, let limit = gasLimit else { return }
    sending = true
    defer { sending = false }
    do {
      let rpc = network.rpc
      async let nonce = rpc.nonce(address: account.address)
      async let chain = rpc.chainID()
      let (n, c) = try await (nonce, chain)
      guard c == network.chainID, c == asset.chainId, app.account?.address == account.address,
            try WalletService.shared.ethereumAddress().lowercased() == account.address.lowercased() else { throw WalletError.noWallet }
      let units = Units.baseUnits(value, decimals: asset.decimals)
      let call = PendingSend.Call(to: asset.isNativeAsset ? to : asset.address,
                                  value: asset.isNativeAsset ? units : "0",
                                  data: asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units))
      let fee = TransferSigner.Fee.eip1559(maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority))
      let input = try asset.isNativeAsset
        ? TransferSigner.nativeInput(to: to, amountUnits: units, fee: fee, gasLimit: limit, nonce: n, chainId: c)
        : TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: call.data, fee: fee, gasLimit: limit, nonce: n, chainId: c)
      let signed = try await TransferSigner.sign(input)
      let hash = try await rpc.sendRawTransaction(signedHex: signed)
      PendingSendStore.save(PendingSend(hash: hash, from: account.address, to: to, contract: asset.isNativeAsset ? nil : asset.address,
                                        amountUnits: units, gasLimit: limit, nonce: n, chainID: c,
                                        symbol: asset.symbol, assetName: asset.name, iconURL: asset.iconURL, decimals: asset.decimals,
                                        createdAt: Date(), action: "send",
                                        maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority),
                                        call: call))
      confirmation = false
      dismiss()
      await app.refreshUserAssets()
    } catch { confirmation = false; self.error = error.localizedDescription }
  }

  private func estimateGas(rpc: EthereumRPC, from: String, to: String, value: Decimal, data: Data) async throws -> Int {
    let estimate = try await rpc.estimateGas(from: from, to: to, value: value, data: data)
    guard estimate > 0, estimate < Decimal(Int.max / 2) else { throw RPCError.badResponse }
    var buffered = estimate * Decimal(11) / Decimal(10)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &buffered, 0, .up)
    return NSDecimalNumber(decimal: rounded).intValue
  }

  static func calculateL1Fee(network: TransferNetwork, from: String, to: String, value: Decimal, data: Data, gasLimit: Int) async throws -> Decimal {
    guard network.chainID == 8453 else { return 0 }
    guard let address = Data(hexString: String(to.dropFirst(2))), address.count == 20, value >= 0 else { throw RPCError.badResponse }
    let nonce = try await network.rpc.nonce(address: from)
    let fields = [Data.bigEndianInt(nonce), Data(), Data.bigEndianInt(gasLimit), address,
                  Data.bigEndianDecimal(AmountFormatting.plainString(value)), data]
    let payload = fields.reduce(into: Data()) { $0.append(rlpBytes($1)) }
    let serialized = rlpPrefix(length: payload.count, short: 0xc0, long: 0xf7) + payload
    func word(_ number: Int) -> Data {
      let bytes = Data.bigEndianInt(number)
      return Data(repeating: 0, count: 32 - bytes.count) + bytes
    }
    let padding = (32 - serialized.count % 32) % 32
    let call = Data([0x49, 0x94, 0x8e, 0x0e]) + word(32) + word(serialized.count) + serialized + Data(repeating: 0, count: padding)
    let result = try await network.rpc.ethCall(to: "0x420000000000000000000000000000000000000F", data: "0x" + call.hexString)
    guard let fee = Decimal(hexQuantity: result), fee >= 0 else { throw RPCError.badResponse }
    return fee
  }

  private static func rlpBytes(_ bytes: Data) -> Data {
    if bytes.count == 1, let byte = bytes.first, byte < 0x80 { return bytes }
    return rlpPrefix(length: bytes.count, short: 0x80, long: 0xb7) + bytes
  }

  private static func rlpPrefix(length: Int, short: UInt8, long: UInt8) -> Data {
    if length < 56 { return Data([short + UInt8(length)]) }
    let bytes = Data.bigEndianInt(length)
    return Data([long + UInt8(bytes.count)]) + bytes
  }
}
