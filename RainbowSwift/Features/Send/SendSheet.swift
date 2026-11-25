// Port of src/features/transfer/screens/SendSheet.tsx
// SendFlowNavigator -> SendSheet: fixed sheet handle; SendHeader title marginTop 17;
// To: address field, paste/resolution; divider inset 19; contacts or SendAssetList;
// selected token: centered amount + USD inputs, max, send button and gas speed.
// SendConfirmationSheet: amount, token icon, recipient, fee, hold-to-send.
import SwiftUI
import UIKit

struct SendSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(AppRouter.self) private var router
  @State private var recipient = ""
  @State private var resolved: String?
  @State private var selected: WalletAsset?
  @State private var amount = ""
  @State private var usd = ""
  @State private var gasPrice: Decimal?
  @State private var gasSuggestions: SendGasSuggestions?
  @State private var gasSpeed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @State private var confirmedPriority: Decimal?
  @State private var gasLimit: Int?
  @State private var confirmation = false
  @State private var explanation: ExplainType?
  @State private var sending = false
  @State private var error: String?
  @State private var watching = false
  private enum AmountField: Hashable { case token, usd }
  @FocusState private var focusedField: AmountField?

  var body: some View {
    VStack(spacing: 0) {
      Capsule().fill(RColor.secondary60).frame(width: 36, height: 5).padding(.top, 8)
      RText("Send", .heading22, weight: .heavy, color: RColor.label).padding(.top, 17)
      HStack(spacing: 4) {
        RText("To:", .deprecated16, weight: .bold, color: RColor.secondary60)
        TextField("Name, ENS, or address", text: $recipient)
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .textInputAutocapitalization(.never).autocorrectionDisabled()
          .accessibilityLabel("Recipient address or ENS name")
        if resolved == nil {
          Button("Paste") { recipient = UIPasteboard.general.string ?? "" }
            .buttonStyle(.pressAnimation(scaleTo: 0.86))
        }
      }.padding(.horizontal, 19).padding(.vertical, 19)
      Rectangle().fill(RColor.separator).frame(height: 1).padding(.horizontal, 19)
      if let asset = selected {
        ScrollView {
          VStack(spacing: 15) {
            SendAssetRow(asset: asset) { selected = nil; gasLimit = nil }
            Spacer(minLength: 35)
            amountField(title: asset.symbol, value: $amount, changed: updateUSD)
            amountField(title: "USD", value: $usd, changed: updateAmount)
            Spacer(minLength: 35)
            SendGasButton(suggestions: gasSuggestions, speed: $gasSpeed, gasLimit: gasLimit, customFee: customFee,
                          ethPrice: app.nativeAssetPrice(chainId: asset.chainId)) {
              editingGas = true
            }
            Button("Review") { Task { await prepare() } }
              .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
              .foregroundStyle(RColor.label).frame(maxWidth: .infinity).frame(height: 60)
              .background(Color.blue50, in: RoundedRectangle(cornerRadius: 20))
              .buttonStyle(.pressAnimation(scaleTo: 0.96))
          }.padding(.horizontal, 19).padding(.top, 10)
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(app.userAssets ?? []) { asset in
              SendAssetRow(asset: asset) { selected = asset; amount = ""; usd = ""; gasLimit = nil }
            }
          }.padding(.horizontal, 19)
        }
      }
    }
    .background(RColor.surfacePrimary)
    .task(id: recipient) { await resolveRecipient() }
    .task(id: selected?.id) {
      gasSuggestions = nil
      guard selected?.chainId == TransferNetwork.active.chainID else { return }
      while !Task.isCancelled {
        do {
          let suggestions = try await SendGasSuggestions.fetch()
          if !Task.isCancelled { gasSuggestions = suggestions }
        } catch {
          if !Task.isCancelled { gasSuggestions = nil }
        }
        try? await Task.sleep(for: .seconds(15))
      }
    }
    .task(id: "\(selected?.id ?? "")|\(resolved ?? "")|\(amount)") {
      gasLimit = nil
      guard let asset = selected, asset.chainId == TransferNetwork.active.chainID, let to = resolved, let account = app.account,
            let value = Decimal(string: amount), value > 0, asset.decimals >= 0, asset.decimals <= 38 else { return }
      do {
        try await Task.sleep(for: .milliseconds(300))
        let units = Units.baseUnits(value, decimals: asset.decimals)
        guard let amountUnits = Decimal(string: units) else { return }
        let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
        let limit = try await estimateGas(from: account.address, to: asset.isNativeAsset ? to : asset.address,
                                          value: asset.isNativeAsset ? amountUnits : 0, data: data)
        if !Task.isCancelled { gasLimit = limit }
      } catch {}
    }
    .onAppear {
      if app.account?.isReadOnly == true { watching = true }
      applyPrefill()
    }
    .onDisappear { router.clearSendPrefill() }
    .alert("This wallet is currently in \"Watching\" mode!", isPresented: $watching) {
      Button("Nevermind", role: .cancel) { dismiss() }
    } message: {
      Text("It looks like you imported this wallet using only its public address. In order to control what's inside, you'll need to import the private key or secret phrase first.")
    }
    .alert("Unable to send", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .explainSheet(item: $explanation)
    .sheet(isPresented: $editingGas) {
      if let suggestions = gasSuggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: gasLimit, initial: customFee,
                       ethPrice: app.nativeAssetPrice()) { fee in
          customFee = fee
          gasSpeed = .custom
        }
      }
    }
    .sheet(isPresented: $confirmation) {
      if let asset = selected, let gasPrice, let gasLimit {
        SendConfirmation(asset: asset, amount: amount, recipient: recipient, recipientAddress: resolved ?? recipient,
                         from: app.account?.displayName ?? "", fee: AmountFormatting.plainString(gasPrice * Decimal(gasLimit) / pow(10, 18)), sending: sending) {
          Task { await broadcast() }
        }
        .presentationDetents([.medium, .large])
      }
    }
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
      Button("Max") { Task { await setMax() } }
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
    guard let prefill = router.sendPrefill else { return }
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
    guard AddressValidation.getNameService(query) == .ens else { return }
    do {
      try await Task.sleep(for: .milliseconds(300))
      let result = try await EnsResolver().address(forName: query)
      guard !Task.isCancelled, recipient.trimmingCharacters(in: .whitespacesAndNewlines) == query else { return }
      resolved = result
    } catch { if !Task.isCancelled { resolved = nil } }
  }

  @MainActor private func setMax() async {
    guard let asset = selected else { return }
    guard asset.chainId == TransferNetwork.active.chainID else { error = "Sending is only available on \(TransferNetwork.active.name)."; return }
    if !asset.isNativeAsset {
      amount = AmountFormatting.plainString(asset.amount)
      updateUSD(amount)
      return
    }
    guard let address = resolved, let account = app.account else { error = "Enter a valid recipient first."; return }
    do {
      guard let suggestions = gasSuggestions else { throw RPCError.badResponse }
      let price = gasSpeed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: gasSpeed)
      let balance = try await TransferNetwork.active.rpc.balance(address: account.address)
      let estimate = try await estimateGas(from: account.address, to: address, value: 0, data: Data())
      gasPrice = price; gasLimit = estimate
      amount = AmountFormatting.plainString(max(0, balance - price * Decimal(estimate)) / pow(10, 18))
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
    guard asset.chainId == TransferNetwork.active.chainID else { error = "Sending is only available on \(TransferNetwork.active.name)."; return }
    guard !amount.isEmpty, amount.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
          amount.filter({ $0 == "." }).count <= 1,
          let value = Decimal(string: amount), value > 0, value <= asset.amount,
          asset.decimals >= 0, asset.decimals <= 38 else { error = "Enter an amount within your balance."; return }
    let units = Units.baseUnits(value, decimals: asset.decimals)
    guard Decimal(string: units).map({ $0 / pow(10, asset.decimals) == value }) == true else { error = "Amount has too many decimal places."; return }
    do {
      let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
      guard let amountUnits = Decimal(string: units) else { throw RPCError.badResponse }
      let suggestions = try await SendGasSuggestions.fetch()
      let speed = gasSpeed
      async let limit = estimateGas(from: account.address, to: asset.isNativeAsset ? to : asset.address, value: asset.isNativeAsset ? amountUnits : 0, data: data)
      async let balance = TransferNetwork.active.rpc.balance(address: account.address)
      let (l, b) = try await (limit, balance)
      let p = speed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: speed)
      let priority = speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed)
      guard app.account?.address == account.address, selected?.id == asset.id, resolved == to, Decimal(string: amount) == value, gasSpeed == speed else { return }
      let cost = p * Decimal(l) + (asset.isNativeAsset ? amountUnits : 0)
      guard b >= cost else { error = "Insufficient ETH for the amount and network fee."; return }
      gasSuggestions = suggestions; gasPrice = p; gasLimit = l
      confirmedPriority = priority; confirmation = true
    } catch { self.error = error.localizedDescription }
  }

  @MainActor private func broadcast() async {
    guard !sending, let account = app.account, !account.isReadOnly, let asset = selected,
          asset.chainId == TransferNetwork.active.chainID, let to = resolved, let value = Decimal(string: amount), value > 0,
          let price = gasPrice, let priority = confirmedPriority, let limit = gasLimit else { return }
    sending = true
    defer { sending = false }
    do {
      let rpc = TransferNetwork.active.rpc
      async let nonce = rpc.nonce(address: account.address)
      async let chain = rpc.chainID()
      let (n, c) = try await (nonce, chain)
      guard c == TransferNetwork.active.chainID, app.account?.address == account.address,
            try WalletService.shared.ethereumAddress().lowercased() == account.address.lowercased() else { throw WalletError.noWallet }
      let units = Units.baseUnits(value, decimals: asset.decimals)
      let fee = TransferSigner.Fee.eip1559(maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority))
      let input = try asset.isNativeAsset
        ? TransferSigner.nativeInput(to: to, amountUnits: units, fee: fee, gasLimit: limit, nonce: n, chainId: c)
        : TransferSigner.tokenInput(contract: asset.address, to: to, amountUnits: units, fee: fee, gasLimit: limit, nonce: n, chainId: c)
      let signed = try TransferSigner.sign(input)
      let hash = try await rpc.sendRawTransaction(signedHex: signed)
      PendingSendStore.save(PendingSend(hash: hash, from: account.address, to: to, contract: asset.isNativeAsset ? nil : asset.address,
                                        amountUnits: units, gasLimit: limit, nonce: n, chainID: c,
                                        symbol: asset.symbol, assetName: asset.name, iconURL: asset.iconURL, decimals: asset.decimals,
                                        createdAt: Date(), action: "send",
                                        maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority)))
      confirmation = false
      dismiss()
      await app.refreshUserAssets()
    } catch { confirmation = false; self.error = error.localizedDescription }
  }

  private func estimateGas(from: String, to: String, value: Decimal, data: Data) async throws -> Int {
    let estimate = try await TransferNetwork.active.rpc.estimateGas(from: from, to: to, value: value, data: data)
    guard estimate > 0, estimate < Decimal(Int.max / 2) else { throw RPCError.badResponse }
    var buffered = estimate * Decimal(11) / Decimal(10)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &buffered, 0, .up)
    return NSDecimalNumber(decimal: rounded).intValue
  }
}
