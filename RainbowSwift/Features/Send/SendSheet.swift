// Port of src/features/transfer/screens/SendSheet.tsx
import SwiftUI
import UIKit
import WalletCore

private enum SendRecipientPolicy {
  private struct TokenList: Decodable {
    struct Token: Decodable { let address: String }
    let tokens: [Token]
  }

  private static let knownTokenContracts: Set<String>? = {
    guard let url = Bundle.main.url(forResource: "rainbow-token-list", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let list = try? JSONDecoder().decode(TokenList.self, from: data) else { return nil }
    return Set(list.tokens.map { $0.address.lowercased() })
  }()

  static func isContract(_ address: String, transferContract: String?) -> Bool? {
    guard let knownTokenContracts else { return nil }
    return address.caseInsensitiveCompare(transferContract ?? "") == .orderedSame || knownTokenContracts.contains(address.lowercased())
  }
}

struct SendSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  private let prefill: SendPrefill?

  init(prefill: SendPrefill? = nil) { self.prefill = prefill }

  @State private var recipient = ""
  @State private var resolved: String?
  @State private var selected: WalletAsset?
  @State private var validatedRecipient: String?
  @State private var resolvingRecipient = false
  @State private var recipientResolutionError: String?
  @State private var tokenColor: Color = RColor.Legacy.blueGreyDark
  @State private var selectedNFT: UniqueToken?
  @State private var nftStore = NFTStore()
  @State private var amount = ""
  @State private var usd = ""
  @State private var maxEnabled = false
  @State private var maxRequest = 0
  @State private var showNativeBalance = true
  @State private var showWalletError = false
  @State private var showRestore = false
  @State private var restoreAfterError = false
  @State private var backupAfterRestore = false
  @State private var showBackupPrompt = false
  @State private var gasSuggestions: GasSuggestions?
  @State private var gasSpeed: GasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @State private var gasEstimate: GasPolicy.Estimate?
  private var gasLimit: Int? {
    get { gasEstimate?.limit }
    nonmutating set { gasEstimate = newValue.map { .measured($0) } }
  }
  @State private var l1Fee: Decimal?
  @State private var gasLimitAssetID: String?
  @State private var lastGasLimit: Int?
  private enum GasBalance {
    case live(Decimal)
    case cached(Decimal)

    var value: Decimal {
      switch self {
      case .live(let value), .cached(let value): return value
      }
    }
  }
  @State private var gasBalanceState: GasBalance?
  private var gasBalance: Decimal? {
    get { gasBalanceState?.value }
    nonmutating set { gasBalanceState = newValue.map { .live($0) } }
  }
  @State private var sponsoredReview: SponsoredCallsReview?
  @State private var sponsoredResolvedKey: String?
  @State private var sponsorshipSupported = false
  @State private var confirmation: SendQuote?
  @State private var explanation: ExplainContent?
  @State private var sending = false
  @State private var dismissAfterSend = false
  @State private var error: String?
  @State private var sponsorshipUnavailable = false
  @State private var contacts = ContactsStore.shared
  @State private var editingContact: Contact?
  @State private var savedContact: Contact?
  @State private var recipientAvatarURL: URL?
  @State private var showingContactProfile = false
  @State private var showingContactActions = false
  @State private var invalidPaste = false
  @State private var hasClipboardData = false
  @FocusState private var recipientFocused: Bool
  @State private var removingContact: Contact?
  @State private var openContact: String?
  private enum AmountField: Hashable { case token, usd }
  @State private var focusedField: AmountField?
  @State private var keyboardVisible = false
  @State private var smallBalancesOpen = false
  @State private var confirmationFeeID = ""
  @State private var confirmationGasChecking = false
  private let coinPreferences = CoinListPreferences.shared

  private var groupedSendAssets: (above: [WalletAsset], below: [WalletAsset]) {
    WalletAssetGrouping.group(
      (app.assetStore.userAssets ?? []).filter { !coinPreferences.hidden.contains($0.id) },
      pinned: coinPreferences.pinned, currency: NativeCurrency.selected.code
    )
  }

  private var assetPickerVisible: Bool {
    canSelectAsset && selected == nil && selectedNFT == nil &&
      !(app.assetStore.userAssets?.isEmpty == true && nftStore.collections.isEmpty)
  }

  private var gasEstimateID: String {
    GasSuggestions.estimateID(speed: gasSpeed, custom: customFee, suggestions: gasSuggestions)
  }
  private var sponsorshipNetwork: BackendNetwork? {
    guard remoteConfig.bool("sponsored_sends_enabled"), let asset = selected, resolved != nil,
          let account = app.account, DelegationExecutionService(remoteConfig: remoteConfig).canUseDelegatedExecution(account: account),
          TransferNetwork.broadcasting(chainId: asset.chainId) != nil else { return nil }
    return BackendNetworksStore.shared.networks.first { $0.id == asset.chainId && BackendNetworksStore.shared.isSponsorshipEligible($0.id) }
  }

  private var sponsorshipKey: String {
    "\(app.account?.address.lowercased() ?? "")|\(selected?.id ?? "")|\(resolved?.lowercased() ?? "")|\(amount)|\(sponsorshipNetwork?.id ?? 0)"
  }

  private var isSponsored: Bool {
    sponsorshipNetwork != nil && sponsoredResolvedKey == sponsorshipKey && sponsoredReview != nil
  }


  private func currentGasPrice(_ quote: SendQuote) -> Decimal {
    guard let gasSuggestions else { return quote.gasPrice }
    return gasSuggestions.selectedFee(speed: gasSpeed, custom: customFee).max
  }

  private func currentGasPriority(_ quote: SendQuote) -> Decimal {
    guard let gasSuggestions else { return quote.priority }
    return gasSuggestions.selectedFee(speed: gasSpeed, custom: customFee).priority
  }

  private struct SendQuote: Identifiable {
    let id = UUID()
    let asset: WalletAsset
    let amount: String
    let recipient: String
    let recipientAddress: String
    let owner: String
    let isOwnWallet: Bool
    let gasPrice: Decimal
    let gasLimit: Int
    let priority: Decimal
    let l1Fee: Decimal
    var sponsored: SponsoredCallsReview? = nil
  }

  var body: some View {
    VStack(spacing: 0) {
      Capsule().fill(RColor.secondary60).frame(width: 36, height: 5).padding(.top, 8)
      if UIScreen.main.bounds.height > 568 {
        RText(L.t("contacts.send_header"), .body17, weight: .heavy, token: .label).padding(.top, 8)
      }
      HStack(spacing: 4) {
        Text(L.t("contacts.to_header") + ":")
          .font(.custom(RainbowWeight.bold.rawValue, size: 18))
          .tracking(0.6)
          .foregroundStyle(RColor.secondary60)
        // AddressField.js:16-24,80-84; useDimensions.ts:5-13,33-43.
        TextField(L.t(UIScreen.main.bounds.height <= 568 ? "fields.address.short_placeholder" : "fields.address.long_placeholder"), text: $recipient)
          .font(.custom(RainbowWeight.bold.rawValue, size: 18))
          .tracking(0.6)
          .foregroundStyle(recipientDisplayName == nil ? (resolved == nil ? RColor.label : RColor.Legacy.appleBlue) : .clear)
          .textInputAutocapitalization(.never).autocorrectionDisabled()
          .focused($recipientFocused)
          .onChange(of: recipientFocused) { _, focused in
            if focused {
              DispatchQueue.main.async {
                if recipientFocused {
                  UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.selectAll(_:)), to: nil, from: nil, for: nil)
                }
              }
            }
          }
          .accessibilityLabel("Recipient address or ENS name")
          .accessibilityIdentifier("send-asset-form-field")
          .overlay(alignment: .leading) {
            if let name = recipientDisplayName {
              Text(name)
                .font(.custom(RainbowWeight.bold.rawValue, size: 18))
                .tracking(0.6)
                .foregroundStyle(RColor.Legacy.appleBlue)
                .lineLimit(1)
                .allowsHitTesting(false)
            }
          }
        if resolvingRecipient {
          ProgressView().tint(RColor.Legacy.blueGreyDark.opacity(0.3))
        }
        if let address = resolved {
          let contact = savedContact?.address.caseInsensitiveCompare(address) == .orderedSame ? savedContact : contacts.contact(for: address)
          Button {
            editingContact = contact
            if contact == nil { showingContactProfile = true } else { showingContactActions = true }
          } label: {
            HStack(spacing: 4) {
              RText(contact == nil ? "\u{10026F}" : "\u{100361}", RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), weight: .heavy, color: RColor.Legacy.appleBlue)
              if contact == nil {
                Text(L.t("button.save")).font(.custom(RainbowWeight.heavy.rawValue, size: 18)).tracking(0.6)
              }
            }.foregroundStyle(RColor.Legacy.appleBlue)
          }
          .accessibilityIdentifier(contact == nil ? "add-contact-button" : "edit-contact-button")
          .buttonStyle(.pressAnimation())
        // PasteAddressButton.js:16-18,34-42; useClipboard.ts:29-38.
        } else if hasClipboardData {
          Button {
            let value = UIPasteboard.general.string ?? ""
            if AddressValidation.isValidAddressOrDomainFormat(value) {
              recipient = value.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
              invalidPaste = true
              // RN hooks/useInvalidPaste.ts:17-23.
              Task { try? await Task.sleep(for: .seconds(2)); invalidPaste = false }
            }
          } label: {
            HStack(spacing: 4) {
              RText("\u{10070D}", RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), weight: .heavy, color: RColor.Legacy.appleBlue)
              Text(L.t("button.paste_address")).font(.custom(RainbowWeight.heavy.rawValue, size: 18)).tracking(0.6)
            }.foregroundStyle(RColor.Legacy.appleBlue)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.86))
          .accessibilityIdentifier("paste-address-button")
        }
      }.padding(.horizontal, 19).padding(.top, 23).padding(.bottom, 19)
      if (selected == nil && selectedNFT == nil) || !canSelectAsset || UIScreen.main.bounds.height <= 568 {
        RDivider(inset: EdgeInsets(top: 0, leading: 19, bottom: 0, trailing: 19), color: RColor.Legacy.rowDividerExtraLight)
      }
      if canSelectAsset, let nft = selectedNFT {
        SendNFTFlow(token: nft, recipient: resolved, recipientLabel: recipient, clear: { selectedNFT = nil },
                    validateRecipient: { validateRecipient(contract: nil) })
      } else if canSelectAsset, let asset = selected {
        VStack(spacing: 0) {
          Button { selected = nil; gasLimit = nil } label: {
            HStack(spacing: 10) {
              RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: nil, size: 40, chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
              VStack(alignment: .leading, spacing: 5) {
                RText(asset.name, .deprecated16, weight: .semibold, token: focusedField == nil ? .label : .secondary60)
                RText("\(showNativeBalance ? AmountFormatting.nativeDisplay(asset.nativeValue, currency: currency) : asset.balanceDisplay) available", .deprecated14, weight: .bold, token: .secondary60)
              }
              Spacer()
              RText("􀁴", RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), weight: .heavy, color: RColor.Legacy.appleBlue)
            }.padding(.horizontal, 15).frame(height: 70)
              .background(RColor.fill.opacity(0.4), in: RoundedRectangle(cornerRadius: 20))
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          Spacer(minLength: 35)
          VStack(spacing: 15) {
            amountField(title: asset.symbol, field: .token, value: $amount, changed: updateUSD)
            amountField(title: NativeCurrency.selected.code, field: .usd, value: $usd, changed: updateAmount)
          }
          Spacer(minLength: 35)
          if TransferNetwork.broadcasting(chainId: asset.chainId) == nil {
            RText("The network specified in this request is not supported by Rainbow.", .deprecated14, weight: .bold, token: .secondary60)
          }
          Button { Task { await prepare() } } label: {
            HStack(spacing: 4) {
              if reviewState.enabled {
                RText("􀕹", RainbowType(size: 20, lineHeight: 24, tracking: 0.6, weight: .heavy), weight: .heavy, color: RColor.label)
              }
              Text(reviewState.label)
            }
            .font(.custom(RainbowWeight.heavy.rawValue, size: 20))
            .foregroundStyle(RColor.label).frame(maxWidth: .infinity).frame(height: 52)
          }
            .background(tokenColor, in: Capsule())
            .buttonStyle(.pressAnimation(scaleTo: 0.96))
            .disabled(!reviewState.enabled)
          if sponsorshipNetwork != nil {
            SmartWalletActivationCallout(wallet: app.account, chainId: asset.chainId) { account, chainId in
              await DelegationExecutionService(remoteConfig: remoteConfig).willDelegate(account: account, chainId: chainId)
            }
            .padding(.top, 16)
          }
          if sponsorshipNetwork != nil && (sponsoredResolvedKey != sponsorshipKey || isSponsored) {
            Color.clear.frame(height: 18).padding(.top, 19)
          } else {
            SendGasButton(suggestions: gasSuggestions, speed: $gasSpeed, gasLimit: gasLimit, customFee: customFee,
                          ethPrice: app.assetStore.nativeAssetPrice(chainId: asset.chainId), l1Fee: l1Fee, chainId: asset.chainId) { editingGas = true }
              .padding(.top, 19)
          }
        }.padding(.horizontal, 19).padding(.bottom, keyboardVisible ? 63 : 19)
      } else if !canSelectAsset {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            let matchingContacts = contacts.contacts
              .filter { recipient.isEmpty || $0.nickname.localizedCaseInsensitiveContains(recipient) }
              .sorted { $0.nickname.localizedCaseInsensitiveCompare($1.nickname) == .orderedAscending }
            if !matchingContacts.isEmpty {
              RText("􀉮 " + L.t("contacts.contacts_title"), .deprecated14, weight: .bold, token: .secondary60)
                .frame(height: 40, alignment: .bottom).padding(.bottom, 7)
              ForEach(matchingContacts) { contact in
                SendSwipeableContact(id: contact.id, openContact: $openContact, edit: {
                  editingContact = contact; showingContactProfile = true
                }, delete: {
                  removingContact = contact
                }) {
                  Button { recipient = contact.address } label: {
                    contactRow(name: contact.nickname, address: contact.address, colorIndex: contact.colorIndex)
                  }.buttonStyle(.pressAnimation(scaleTo: 0.98))
                }
              }
            }
            let wallets = app.wallets.filter {
              $0.id != app.account?.id &&
              (recipient.isEmpty || $0.displayName.localizedCaseInsensitiveContains(recipient))
            }
            ForEach([false, true], id: \.self) { watching in
              let group = wallets.filter { $0.isReadOnly == watching && (watching || contacts.contact(for: $0.address) == nil) }
              if !group.isEmpty {
                RText((watching ? (colorScheme == .dark ? "􀨭 " : "􀦧 ") : "􀢲 ") + L.t(watching ? "contacts.watching" : "contacts.my_wallets"), .deprecated14, weight: .bold, token: .secondary60)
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
        .overlay {
          if contacts.contacts.filter({ recipient.isEmpty || $0.nickname.localizedCaseInsensitiveContains(recipient) }).isEmpty &&
              app.wallets.filter({ $0.id != app.account?.id && (recipient.isEmpty || $0.displayName.localizedCaseInsensitiveContains(recipient)) }).isEmpty {
            VStack {
              SendEmptyIcon().fill(RColor.Legacy.blueGreyDark.opacity(0.06)).frame(width: 91, height: 88)
                .padding(.top, 125)
              Spacer()
            }.allowsHitTesting(false)
          }
        }
      } else if app.assetStore.userAssets?.isEmpty == true && nftStore.collections.isEmpty {
        Color.clear
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(groupedSendAssets.above) { asset in
              SendAssetRow(asset: asset) { selected = asset; amount = ""; usd = ""; gasLimit = nil; recipientFocused = false; focusedField = .usd }
                .accessibilityIdentifier("send-asset")
            }
            if !groupedSendAssets.below.isEmpty {
              Button {
                // SendAssetList.js:185-186 animates the disclosure layout and opacity.
                withAnimation(.easeInOut(duration: 0.2)) { smallBalancesOpen.toggle() }
              } label: {
                HStack(spacing: 6) {
                  Text(L.t(smallBalancesOpen ? "button.less" : "button.all"))
                    .font(.custom(RainbowWeight.bold.rawValue, size: 15))
                  Image("CoinDividerArrow").renderingMode(.template)
                    .rotationEffect(.degrees(smallBalancesOpen ? -90 : 0))
                }
                .foregroundStyle(RColor.secondary60)
                .padding(.horizontal, 10).frame(height: 30)
                .background(RColor.Legacy.blueGreyDark.opacity(0.06), in: Capsule())
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
              }
              .buttonStyle(.pressAnimation(scaleTo: 0.9))
              if smallBalancesOpen {
                ForEach(groupedSendAssets.below) { asset in
                  SendAssetRow(asset: asset) { selected = asset; amount = ""; usd = ""; gasLimit = nil; recipientFocused = false; focusedField = .usd }
                    .accessibilityIdentifier("send-shitcoin")
                }
                .transition(.opacity)
              }
            }
            SendNFTPicker(store: nftStore) { token in selectedNFT = token; recipientFocused = false }
          }.padding(.horizontal, 19).padding(.top, 8)
        }
        .accessibilityIdentifier("send-asset-list")
        // FlyInAnimation.tsx:21-30; SendAssetList.js:281-293.
        .transition(.asymmetric(
          insertion: .offset(y: 16).combined(with: .opacity)
            .animation(.timingCurve(0.4, 0, 0.22, 1, duration: 0.1).delay(0.033)),
          removal: .opacity.animation(.timingCurve(0.4, 0, 0.22, 1, duration: 0.033))
        ))
      }
    }
    .animation(.default, value: assetPickerVisible)
    .ignoresSafeArea(.container, edges: keyboardVisible ? [] : .bottom)
    .background(RColor.surfacePrimary)
    .onAppear { hasClipboardData = UIPasteboard.general.hasStrings }
    .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
      hasClipboardData = UIPasteboard.general.hasStrings
    }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
      hasClipboardData = UIPasteboard.general.hasStrings
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
      guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
            let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .flatMap(\.windows).first(where: \.isKeyWindow) else { return }
      let overlap = window.bounds.intersection(window.convert(frame, from: nil))
      keyboardVisible = !overlap.isNull && overlap.height > window.safeAreaInsets.bottom
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
      keyboardVisible = false
    }
    .overlay {
      if resolved != nil && selected == nil && selectedNFT == nil &&
          app.assetStore.userAssets?.isEmpty == true && nftStore.collections.isEmpty {
        VStack(spacing: 16) {
          Text("👻").font(.system(size: 26))
          VStack(spacing: 12) {
            RText(L.t("exchange.no_results.nothing_to_send"), .body17, weight: .bold, token: .label)
            RText(L.t("exchange.no_results.description_no_assets", ["action": "send"]),
                  .sub15, weight: .semibold, token: .labelSecondary, align: .center)
          }
        }
        .padding(.horizontal, 50).offset(y: -27)
        .allowsHitTesting(false)
      }
    }
    .overlay { Toast(text: "􀉾 \(L.t("toasts.invalid_paste"))", isVisible: invalidPaste) }
    .accessibilityHidden(showingContactProfile)
    .overlay {
      if showingContactProfile, let address = editingContact?.address ?? resolved {
        ZStack {
          RColor.Wallet.black70.ignoresSafeArea()
            .onTapGesture { showingContactProfile = false }
          ContactProfileSheet(address: address, ens: editingContact?.ens ?? (AddressValidation.getNameService(recipient) == .ens ? recipient : nil),
                              existing: editingContact, store: contacts, initialAvatarURL: recipientAvatarURL) { contact in
            if let contact { savedContact = contact }
            showingContactProfile = false
          }
            .frame(maxWidth: UIScreen.main.bounds.width - 110)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .padding(.top, 60)
        }
      }
    }
    .task(id: app.account?.address) {
      coinPreferences.load(address: app.account?.address ?? "")
      if let address = app.account?.address {
        await nftStore.load(address: address)
        // useSendableUniqueTokens.ts:8-23 fetches before the recipient is resolved.
        // Load each collection as it arrives, including every paginated family.
        var loaded: Set<String> = []
        while !Task.isCancelled {
          for collection in nftStore.collections where loaded.insert(collection.id.lowercased()).inserted {
            await nftStore.loadCollection(id: collection.id)
          }
          guard let cursor = nftStore.nextPageKey else { break }
          await nftStore.loadNextPage()
          if nftStore.nextPageKey == cursor { break }
        }
      }
    }
    .task(id: "\(recipient)|\(destinationChainId)") { await resolveRecipient() }
    // interactions.ts:164-175 caches the recipient query; start it while the send form is open.
    .task(id: "\(app.account?.address ?? "")|\(resolved ?? "")|\(currencyCode)") {
      guard let from = app.account?.address, let to = resolved, !from.isEmpty, !to.isEmpty else { return }
      _ = await SendInteractionsCache.load(from: from, to: to, currency: currencyCode)
    }
    .onChange(of: canSelectAsset) { _, canSelect in
      if canSelect && (selected == nil || selectedNFT != nil) {
        recipientFocused = false
      }
    }
    .task(id: recipient) {
      recipientAvatarURL = nil
      guard AddressValidation.getNameService(recipient) == .ens else { return }
      // RN features/transfer/screens/SendSheet.tsx:576-580 ignores avatar lookup failures.
      guard let url = try? await EnsResolver().avatarURL(forName: recipient), !Task.isCancelled else { return }
      recipientAvatarURL = url
    }
    .task(id: "\(selected?.id ?? "")|\(colorScheme)") {
      tokenColor = RColor.Legacy.blueGreyDark
      if let asset = selected {
        let color = await SendAssetColor.rgb(for: asset, isDark: colorScheme == .dark).color
        if !Task.isCancelled { tokenColor = color }
      }
    }
    .onChange(of: selected?.id) { _, _ in
      maxEnabled = false
      showNativeBalance = true
    }
    .task(id: "\(maxEnabled)|\(maxRequest)|\(selected?.id ?? "")|\(resolved ?? "")|\(app.account?.address ?? "")|\(gasEstimateID)|\(sponsorshipSupported)") {
      if maxEnabled { await setMax() }
    }
    .task(id: "\(app.account?.address ?? "")|\(sponsorshipNetwork?.id ?? 0)") {
      await updateSponsorshipSupport()
    }
    .task(id: sponsorshipKey) {
      await prepareSponsorship()
    }
    .task(id: selected?.id) {
      gasSuggestions = nil
      guard let asset = selected, let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { return }
      while !Task.isCancelled {
        do {
          let suggestions = try await GasSuggestions.fetch(network: network)
          if !Task.isCancelled { gasSuggestions = suggestions }
        } catch {
          if !Task.isCancelled { gasSuggestions = nil }
        }
        // RN features/gas/redux/gas.ts:459-473.
        try? await Task.sleep(for: GasPolicy.pollingInterval(chainID: network.chainID))
      }
    }
    .task(id: "\(selected?.id ?? "")|\(resolved ?? "")|\(app.account?.address ?? "")|\(amount)|\(maxEnabled)|\(sponsorshipSupported)") {
      guard !maxEnabled || selected?.isNativeAsset != true || sponsorshipSupported else { return }
      let previousLimit = gasLimitAssetID == selected?.id ? lastGasLimit : nil
      gasLimit = nil
      l1Fee = nil
      gasBalance = nil
      guard let asset = selected, let network = TransferNetwork.broadcasting(chainId: asset.chainId), let to = resolved, let account = app.account,
            let value = Decimal(string: amount), value > 0, asset.decimals >= 0, asset.decimals <= 38 else { return }
      do {
        // RN features/transfer/screens/SendSheet.tsx:184 debounces the asset amount.
        try await Task.sleep(for: .milliseconds(300))
        let units = Units.baseUnits(value, decimals: asset.decimals)
        guard let amountUnits = Decimal(string: units) else { return }
        let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
        let destination = asset.isNativeAsset ? to : asset.address
        let transferValue = asset.isNativeAsset ? amountUnits : 0
        let estimate = await GasPolicy.estimate(previous: previousLimit, chainID: asset.chainId) {
          try await estimateGas(rpc: network.rpc, from: account.address, to: destination, value: transferValue, data: data)
        }
        guard !Task.isCancelled else { return }
        if case let .fallback(_, error) = estimate {
          // web3.ts:270-275 and gas.ts:193 use a fallback without presenting an error.
          NSLog("Send gas estimate failed, using fallback: %@", String(describing: error))
        }
        let limit = estimate.limit
        let fee = try await GasL1Fee.calculateL1Fee(network: network, from: account.address, to: destination, value: transferValue, data: data, gasLimit: limit)
        let balance: GasBalance
        do {
          balance = .live(try await network.rpc.balance(address: account.address))
        } catch {
          guard !Task.isCancelled else { return }
          // useMaxSendableBalance.ts:20-23 uses the account asset balance.
          NSLog("Send balance unavailable, using cached balance: %@", String(describing: error))
          balance = .cached((app.assetStore.userAssets?.first { $0.chainId == asset.chainId && $0.isNativeAsset }?.amount ?? 0) * pow(10, 18))
        }
        if !Task.isCancelled { gasEstimate = estimate; lastGasLimit = limit; gasLimitAssetID = asset.id; l1Fee = fee; gasBalanceState = balance }
      } catch {
        if !Task.isCancelled { NSLog("Send gas preparation failed: %@", String(describing: error)) }
      }
    }
    .onAppear {
      applyPrefill()
      if recipient.isEmpty { recipientFocused = true }
    }
    .watchingModeAlert(inSheet: true)
    .alert(sponsorshipUnavailable ? L.t("wallet.transaction.alert.failed_transaction") : "Unable to send",
           isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil; sponsorshipUnavailable = false } })) {
      Button("OK", role: .cancel) { error = nil; sponsorshipUnavailable = false }
    } message: { Text(error ?? "") }
    .confirmationDialog("", isPresented: $showingContactActions, titleVisibility: .hidden) {
      Button(L.t("contacts.options.delete"), role: .destructive) { removingContact = editingContact }
      Button(L.t("contacts.options.edit")) { showingContactProfile = true }
      // SendHeader.tsx:162 uses the capitalized contact-menu label.
      Button(L.t("wallet.settings.copy_address_capitalized")) { UIPasteboard.general.string = resolved }
      Button(L.t("contacts.options.cancel"), role: .cancel) {}
    }
    .confirmationDialog("", isPresented: Binding(get: { removingContact != nil }, set: { if !$0 { removingContact = nil } }), titleVisibility: .hidden) {
      Button(L.t("contacts.options.delete"), role: .destructive) {
        if let contact = removingContact { contacts.remove(address: contact.address); savedContact = nil }
        removingContact = nil
      }
      Button(L.t("contacts.options.cancel"), role: .cancel) { removingContact = nil }
    } message: {
      if let contact = removingContact { Text("Are you sure you want to delete \"\(contact.nickname)\" from your contacts?") }
    }
    .explainSheet(item: $explanation)
    .panModalSheet(isPresented: $showWalletError, onDismiss: {
      if restoreAfterError { restoreAfterError = false; showRestore = true }
    }, longFormHeight: .fixed(370 + (UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
      .first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0)), background: RColor.surfaceSecondary, handleStyle: .sheet) {
      WalletErrorSheet(onRestore: { restoreAfterError = true })
    }
    .panModalSheet(isPresented: $showRestore, onDismiss: {
      if backupAfterRestore { backupAfterRestore = false; showBackupPrompt = true }
    }, backdropOpacity: 1, background: RColor.surfaceSecondary, showsHandle: false, transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: false) {
      AddWalletNavigator(isFirstWallet: true, onImported: { completion in
        backupAfterRestore = completion == .backupCloud
        showRestore = false
      }, onGroupCreated: { showRestore = false })
    }
    .panModalSheet(isPresented: $showBackupPrompt, onDismiss: {
      BackupsStore.recordPromptDismissal()
    }, longFormHeight: .fixed(424), background: RColor.surfaceSecondary, handleStyle: .sheet) {
      BackupPrompt(variant: .cloud) { showBackupPrompt = false }
    }
    .panModalSheet(isPresented: $editingGas, longFormHeight: .content, backdropOpacity: 1,
                   background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
      if let suggestions = gasSuggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: gasLimit, initial: customFee,
                       ethPrice: selected.flatMap { app.assetStore.nativeAssetPrice(chainId: $0.chainId) }, l1Fee: l1Fee,
                       chainId: selected?.chainId ?? 1, asset: selected, speed: $gasSpeed) { fee in
          customFee = fee
        }
      }
    }
    .panModalSheet(item: $confirmation, onDismiss: {
      if dismissAfterSend { dismissAfterSend = false; dismiss() }
    }, longFormHeight: .content, backdropOpacity: 0.7,
                   background: RColor.surfacePrimary, handleStyle: .sheet) { quote in
      SendConfirmation(asset: quote.asset, amount: quote.amount, recipient: quote.recipient, recipientAddress: quote.recipientAddress,
                       fromAddress: quote.owner, isOwnWallet: quote.isOwnWallet,
                       fee: AmountFormatting.plainString((currentGasPrice(quote) * Decimal(quote.gasLimit) + quote.l1Fee) / pow(10, 18)),
                       sending: sending, networkName: quote.asset.chainName ?? "Ethereum", prefetchedAvatarURL: recipientAvatarURL,
                       gasEstimating: confirmationGasChecking || confirmationFeeID != gasEstimateID) {
        Task { await broadcast(quote) }
      }
      .task(id: gasEstimateID) { await validateConfirmationGas(quote) }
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

  private func amountField(title: String, field: AmountField, value: Binding<String>, changed: @escaping (String) -> Void) -> some View {
    HStack {
      SendAmountTextField(
        value: Binding(get: { value.wrappedValue }, set: { newValue in
          maxEnabled = false
          value.wrappedValue = newValue
          changed(newValue)
        }),
        isFocused: Binding(
          get: { focusedField == field },
          set: { focused in
            if focused { focusedField = field; showNativeBalance = field == .usd }
            else if focusedField == field { focusedField = nil }
          }
        ),
        placeholder: field == .usd && NativeCurrency.selected.decimals == 2 ? "0.00" : "0",
        color: field == .usd ? RColor.secondary60 : tokenColor,
        maximumFractionDigits: field == .usd ? NativeCurrency.selected.decimals : nil,
        maximumIntegerDigits: field == .usd ? (NativeCurrency.selected.code == "ETH" ? 11 : 12) : nil,
        decimalSeparator: field == .usd && NativeCurrency.selected.code == "RUB" ? "," : "."
      )
        .frame(height: 40)
        .accessibilityLabel("Amount in \(title)")
        .accessibilityIdentifier(field == .usd ? "selected-asset-field-native-input" : "selected-asset-field-input")
      if focusedField == field && confirmation == nil {
        Button(L.t("wallet.transaction.max")) { maxEnabled = true; maxRequest += 1 }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 14))
          .foregroundStyle(field == .usd ? RColor.Legacy.blueGreyDark.opacity(0.6) : tokenColor)
          .padding(.horizontal, 10).frame(height: 28)
          .background((field == .usd ? RColor.Legacy.blueGreyDark : tokenColor).opacity(0.12), in: Capsule())
          .buttonStyle(.pressAnimation(scaleTo: 0.86))
      }
      Text(String(title.prefix(6)))
        .font(.custom(RainbowWeight.medium.rawValue, size: 30))
        .foregroundStyle(field == .usd ? RColor.secondary60 : tokenColor)
    }
    .padding(.horizontal, 19).frame(height: 59)
    .background {
      let color = field == .usd ? RColor.Legacy.blueGreyDark : tokenColor
      Capsule().fill(LinearGradient(colors: [.clear, color.opacity(0.06)], startPoint: .leading, endPoint: .trailing))
    }
  }

  private func updateUSD(_ text: String) {
    guard let price = selected?.priceUSD, let value = Decimal(string: text), price > 0 else { usd = ""; return }
    let decimals = NativeCurrency.selected.decimals
    let converted = AmountFormatting.round(value * Decimal(price), places: decimals)
    let next = AmountFormatting.grouped(converted, fractionDigits: decimals).replacingOccurrences(of: ",", with: "").replacingOccurrences(of: ".", with: NativeCurrency.selected.code == "RUB" ? "," : ".")
    if usd != next { usd = next }
  }
  private func updateAmount(_ text: String) {
    guard let asset = selected, let price = asset.priceUSD, let value = Decimal(string: text.replacingOccurrences(of: ",", with: ".")), price > 0,
          (0...38).contains(asset.decimals) else { amount = ""; return }
    var converted = value / Decimal(price)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &converted, asset.decimals, .down)
    let nativeString = AmountFormatting.plainString(value)
    let nativeDecimals = nativeString.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.count ?? 0
    var formatted = Decimal()
    NSDecimalRound(&formatted, &rounded, max(8, nativeDecimals), .plain)
    let next = AmountFormatting.plainString(formatted)
    if amount != next { amount = next }
  }

  /// Seeds recipient / asset / amount from RN-style SEND_SHEET params (scanner EIP-681, asset sheet send).
  private func applyPrefill() {
    guard let prefill else { return }
    selectedNFT = prefill.nft
    if let recipient = prefill.recipient { self.recipient = recipient }
    if let address = prefill.assetAddress?.lowercased() {
      selected = app.assetStore.userAssets?.first { $0.address.lowercased() == address && (prefill.chainId == nil || $0.chainId == prefill.chainId) }
    }
    if let value = prefill.amount, selected != nil {
      amount = AmountFormatting.plainString(value)
      updateUSD(amount)
    }
  }

  // SendHeader.tsx:118-129: contacts take precedence over the user's wallet label or ENS.
  private var recipientDisplayName: String? {
    guard let address = resolved else { return nil }
    let contact = savedContact?.address.caseInsensitiveCompare(address) == .orderedSame
      ? savedContact : contacts.contact(for: address)
    let wallet = app.wallets.first { $0.address.caseInsensitiveCompare(address) == .orderedSame }
    let name = contact?.nickname ?? wallet?.label ?? wallet?.ens
    if let name, !name.isEmpty, name != recipient { return name }
    // AddressField.js:37,79 abbreviates a full hexadecimal address in the header.
    if !recipientFocused && AddressValidation.isValidAddress(recipient) {
      return AccountProfile.abbreviateAddress(recipient, truncationLength: 4, firstSectionLength: 4)
    }
    return nil
  }
  private var canSelectAsset: Bool {
    let input = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
    return !input.isEmpty && validatedRecipient == input
  }

  private var destinationChainId: Int {
    if let selected { return selected.chainId }
    return selectedNFT?.network.flatMap(Int.init) ?? BackendNetworksStore.resolve(selectedNFT?.network)?.id ?? 1
  }

  private var reviewState: (enabled: Bool, label: String) {
    if let recipientResolutionError { return (false, L.t(recipientResolutionError)) }
    guard resolved != nil else { return (false, L.t("button.confirm_exchange.loading")) }
    guard let asset = selected, let value = Decimal(string: amount), value > 0 else {
      return (false, L.t("button.confirm_exchange.enter_amount"))
    }
    if sponsorshipNetwork != nil && sponsoredResolvedKey != sponsorshipKey {
      return (false, L.t("button.confirm_exchange.loading"))
    }
    if isSponsored {
      return value > asset.amount
        ? (false, L.t("button.confirm_exchange.insufficient_funds"))
        : (true, L.t("button.confirm_exchange.review"))
    }
    guard TransferNetwork.broadcasting(chainId: asset.chainId) != nil,
          let suggestions = gasSuggestions, let limit = gasLimit, let l1Fee, let gasBalance else {
      return (false, L.t("button.confirm_exchange.loading"))
    }
    let price = gasSpeed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: gasSpeed)
    let cost = price * Decimal(limit) + l1Fee
    if gasBalance < cost {
      let symbol = app.assetStore.userAssets?.first { $0.chainId == asset.chainId && $0.isNativeAsset }?.symbol ?? ""
      return (false, L.t("button.confirm_exchange.insufficient_token", ["tokenName": symbol]))
    }
    let basePrice = gasSpeed == .custom ? (customFee?.base ?? suggestions.maxBaseFee(for: .normal)) : suggestions.maxBaseFee(for: gasSpeed)
    if basePrice <= Decimal(string: "0.00000000001")! {
      return (false, L.t("button.confirm_exchange.invalid_fee"))
    }
    let maxAmount = asset.isNativeAsset ? max(0, gasBalance - cost) / pow(10, asset.decimals) : asset.amount
    if value > maxAmount { return (false, L.t("button.confirm_exchange.insufficient_funds")) }
    return (true, L.t("button.confirm_exchange.review"))
  }


  @MainActor private func resolveRecipient() async {
    let query = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
    resolved = nil
    recipientResolutionError = nil
    resolvingRecipient = false
    if validatedRecipient != query { validatedRecipient = nil }
    if AddressValidation.isValidAddress(query) { resolved = query; validatedRecipient = query; return }
    guard let service = AddressValidation.getNameService(query) else { return }
    do {
      // RN features/transfer/screens/SendSheet.tsx:183.
      try await Task.sleep(for: .milliseconds(500))
      resolvingRecipient = true
      let result: String?
      switch service {
      case .ens: result = try await EnsResolver().address(forName: query, chainId: destinationChainId)
      case .unstoppable: result = try await UnstoppableResolver().address(forName: query)
      }
      guard !Task.isCancelled, recipient.trimmingCharacters(in: .whitespacesAndNewlines) == query else { return }
      resolved = result
      if result == nil {
        recipientResolutionError = "modal.invalid_address"
      } else {
        validatedRecipient = query
      }
      resolvingRecipient = false
    } catch {
      if !Task.isCancelled {
        resolved = nil
        recipientResolutionError = "error_boundary.something_went_wrong"
        resolvingRecipient = false
      }
    }
  }
  @MainActor private func updateSponsorshipSupport() async {
    sponsorshipSupported = false
    guard let account = app.account, let chainId = sponsorshipNetwork?.id,
          let network = TransferNetwork.broadcasting(chainId: chainId) else { return }
    do {
      let status = try await DelegationStatusClient().network(address: account.address, chainId: chainId)
      let rpc = DelegationRPC(network: network)
      let onchain = try await rpc.delegatedContract(account: account.address)
      guard let authority = DelegationExecutionService.authority(status: status, chainId: chainId, onchain: onchain) else { return }
      try await rpc.verifyRuntime(contract: authority.address)
      if !Task.isCancelled { sponsorshipSupported = true }
    } catch {
      if !Task.isCancelled { Log.warn("[send] sponsorship support unavailable: \(error.localizedDescription)") }
    }
  }

  @MainActor private func prepareSponsorship() async {
    let key = sponsorshipKey
    sponsoredReview = nil
    sponsoredResolvedKey = nil
    guard let network = sponsorshipNetwork, let asset = selected, let to = resolved, let account = app.account,
          let value = Decimal(string: amount), value > 0, (0...38).contains(asset.decimals) else { return }
    do {
      // RN features/transfer/screens/SendSheet.tsx:184,252 debounces the sponsored amount.
      try await Task.sleep(for: .milliseconds(300))
      let units = Units.baseUnits(value, decimals: asset.decimals)
      guard Decimal(string: units).map({ $0 / pow(10, asset.decimals) == value }) == true else {
        if !Task.isCancelled { sponsoredResolvedKey = key }
        return
      }
      let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
      let call = RelayCall(to: asset.isNativeAsset ? to : asset.address, value: asset.isNativeAsset ? units : "0", data: "0x" + data.hexString)
      let review = try await DelegationExecutionService(remoteConfig: remoteConfig).prepareSponsoredCalls(account: account, network: network, calls: [call])
      guard !Task.isCancelled, key == sponsorshipKey else { return }
      sponsoredReview = review
      sponsoredResolvedKey = key
    } catch {
      guard !Task.isCancelled, key == sponsorshipKey else { return }
      Log.warn("[send] sponsored preparation unavailable: \(error.localizedDescription)")
      sponsoredResolvedKey = key
    }
  }


  @MainActor private func setMax() async {
    guard let asset = selected else { return }
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { error = "The network specified in this request is not supported by Rainbow."; return }
    if !asset.isNativeAsset || sponsorshipSupported {
      amount = AmountFormatting.plainString(asset.amount)
      updateUSD(amount)
      return
    }
    gasLimit = nil
    l1Fee = nil
    gasBalance = nil
    guard let address = resolved, let account = app.account else { return }
    do {
      guard let suggestions = gasSuggestions else { return }
      let price = gasSpeed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: gasSpeed)
      let balance = try await network.rpc.balance(address: account.address)
      var available = balance
      var value = Decimal()
      NSDecimalRound(&value, &available, 0, .down)
      if value <= 0 {
        guard !Task.isCancelled, maxEnabled, selected?.id == asset.id, resolved == address,
              app.account?.address == account.address else { return }
        gasBalance = balance
        amount = "0"
        updateUSD(amount)
        return
      }
      while !Task.isCancelled {
        let estimate = try await estimateGas(rpc: network.rpc, from: account.address, to: address, value: value, data: Data())
        let fee = try await GasL1Fee.calculateL1Fee(network: network, from: account.address, to: address, value: value, data: Data(), gasLimit: estimate)
        guard !Task.isCancelled, maxEnabled, selected?.id == asset.id, resolved == address,
              app.account?.address == account.address else { return }
        available = max(0, balance - price * Decimal(estimate) - fee)
        var affordable = Decimal()
        NSDecimalRound(&affordable, &available, 0, .down)
        if value <= affordable || affordable == 0 {
          gasLimit = estimate; lastGasLimit = estimate; gasLimitAssetID = asset.id; l1Fee = fee; gasBalance = balance
          amount = AmountFormatting.plainString((affordable == 0 ? affordable : value) / pow(10, asset.decimals))
          updateUSD(amount)
          return
        }
        value = affordable
      }
    } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }

  @MainActor private func prepare() async {
    guard let account = app.account else { return }
    guard router.allowsWalletAction(inSheet: true) else { return }
    guard let asset = selected, let to = resolved else { error = "Enter a valid recipient and select an asset."; return }
    // RN features/transfer/screens/SendSheet.tsx:499-505 blurs both inputs when Review is pressed.
    focusedField = nil
    recipientFocused = false
    guard validateRecipient(contract: asset.isNativeAsset ? nil : asset.address) else { return }
    guard let network = TransferNetwork.broadcasting(chainId: asset.chainId) else { error = "The network specified in this request is not supported by Rainbow."; return }
    guard !amount.isEmpty, amount.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
          amount.filter({ $0 == "." }).count <= 1,
          let value = Decimal(string: amount), value > 0, value <= asset.amount,
          asset.decimals >= 0, asset.decimals <= 38 else { error = "Enter an amount within your balance."; return }
    let units = Units.baseUnits(value, decimals: asset.decimals)
    guard Decimal(string: units).map({ $0 / pow(10, asset.decimals) == value }) == true else { error = "Amount has too many decimal places."; return }
    if isSponsored, let review = sponsoredReview {
      confirmationFeeID = gasEstimateID
      confirmation = SendQuote(asset: asset, amount: amount, recipient: contacts.contact(for: to)?.nickname ?? app.wallets.first(where: { $0.address.caseInsensitiveCompare(to) == .orderedSame })?.displayName ?? recipient,
                               recipientAddress: to, owner: account.address,
                               isOwnWallet: app.wallets.contains { $0.address.caseInsensitiveCompare(to) == .orderedSame && !$0.isReadOnly },
                               gasPrice: 0, gasLimit: 0, priority: 0, l1Fee: 0, sponsored: review)
      return
    }
    do {
      let data = asset.isNativeAsset ? Data() : try TransferSigner.erc20TransferData(to: to, amountUnits: units)
      guard let amountUnits = Decimal(string: units) else { throw RPCError.badResponse }
      let suggestions = try await GasSuggestions.fetch(network: network)
      let speed = gasSpeed
      let destination = asset.isNativeAsset ? to : asset.address
      let transferValue = asset.isNativeAsset ? amountUnits : 0
      async let limit = estimateGas(rpc: network.rpc, from: account.address, to: destination, value: transferValue, data: data)
      async let balance = network.rpc.balance(address: account.address)
      let (l, b) = try await (limit, balance)
      let fee = try await GasL1Fee.calculateL1Fee(network: network, from: account.address, to: destination, value: transferValue, data: data, gasLimit: l)
      let p = speed == .custom ? (customFee.map { $0.base + $0.priority } ?? suggestions.maxFee(for: .normal)) : suggestions.maxFee(for: speed)
      let priority = speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed)
      guard app.account?.address == account.address, selected?.id == asset.id, resolved == to, Decimal(string: amount) == value, gasSpeed == speed else { return }
      let cost = p * Decimal(l) + fee + (asset.isNativeAsset ? amountUnits : 0)
      guard b >= cost else { error = "Insufficient ETH for the amount and network fee."; return }
      gasSuggestions = suggestions; gasLimit = l; l1Fee = fee
      confirmationFeeID = ""
      confirmation = SendQuote(asset: asset, amount: amount, recipient: contacts.contact(for: to)?.nickname ?? app.wallets.first(where: { $0.address.caseInsensitiveCompare(to) == .orderedSame })?.displayName ?? recipient,
                               recipientAddress: to, owner: account.address,
                               isOwnWallet: app.wallets.contains { $0.address.caseInsensitiveCompare(to) == .orderedSame && !$0.isReadOnly },
                               gasPrice: p, gasLimit: l, priority: priority, l1Fee: fee)
    } catch { self.error = error.localizedDescription }
  }

  private func validateRecipient(contract: String?) -> Bool {
    guard let address = resolved, let isContract = SendRecipientPolicy.isContract(address, transferContract: contract) else {
      error = "Unable to validate recipient."
      return false
    }
    if isContract {
      explanation = .sendingToContract
      return false
    }
    if let wallet = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }),
       WalletService.shared.isDamaged(wallet) {
      showWalletError = true
      return false
    }
    return true
  }

  @MainActor private func validateConfirmationGas(_ quote: SendQuote) async {
    let id = gasEstimateID
    if quote.sponsored != nil {
      confirmationFeeID = id
      confirmationGasChecking = false
      return
    }
    confirmationGasChecking = true
    do {
      guard let network = TransferNetwork.broadcasting(chainId: quote.asset.chainId),
            let amount = Decimal(string: Units.baseUnits(Decimal(string: quote.amount) ?? 0, decimals: quote.asset.decimals)) else { throw RPCError.badResponse }
      let balance = try await network.rpc.balance(address: quote.owner)
      guard !Task.isCancelled, id == gasEstimateID else { return }
      let cost = currentGasPrice(quote) * Decimal(quote.gasLimit) + quote.l1Fee + (quote.asset.isNativeAsset ? amount : 0)
      guard balance >= cost else {
        confirmation = nil
        error = "Insufficient ETH for the amount and network fee."
        return
      }
      confirmationFeeID = id
      confirmationGasChecking = false
    } catch {
      guard !Task.isCancelled, id == gasEstimateID else { return }
      confirmation = nil
      self.error = error.localizedDescription
    }
  }

  @MainActor private func broadcast(_ quote: SendQuote) async {
    guard !sending, !confirmationGasChecking, confirmationFeeID == gasEstimateID, let account = app.account, !account.isReadOnly,
          account.address == quote.owner, selected?.id == quote.asset.id, resolved == quote.recipientAddress,
          amount == quote.amount, let value = Decimal(string: quote.amount), value > 0,
          let network = TransferNetwork.broadcasting(chainId: quote.asset.chainId) else { return }
    let asset = quote.asset, to = quote.recipientAddress, price = currentGasPrice(quote), priority = currentGasPriority(quote), limit = quote.gasLimit
    sending = true
    defer { sending = false }
    do {
      if let review = quote.sponsored {
        guard isSponsored, sponsoredReview?.executionId == review.executionId else { return }
        let service = DelegationExecutionService(remoteConfig: remoteConfig)
        let status = try await service.execute(review, wallet: app.walletService)
        let units = Units.baseUnits(value, decimals: asset.decimals)
        PendingSendStore.save(PendingSend(hash: status.originHash ?? status.executionId, from: account.address, to: to,
          contract: asset.isNativeAsset ? nil : asset.address, amountUnits: units, gasLimit: nil, nonce: nil,
          chainID: asset.chainId, symbol: asset.symbol, assetName: asset.name, iconURL: asset.iconURL,
          decimals: asset.decimals, createdAt: Date(), action: "send", maxFee: nil, priorityFee: nil,
          relayExecutionID: status.executionId, relayDestinationTxHashes: status.destinationHashes))
        dismissAfterSend = true
        confirmation = nil
        await app.assetStore.refresh(account: { app.account })
        return
      }
      guard let gasSuggestions else { return }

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
      let isEIP1559 = gasSuggestions.isEIP1559
      let fee: TransferSigner.Fee = isEIP1559
        ? .eip1559(maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority))
        : .legacy(AmountFormatting.plainString(price))
      let input = try asset.isNativeAsset
        ? TransferSigner.nativeInput(to: to, amountUnits: units, fee: fee, gasLimit: limit, nonce: n, chainId: c)
        : TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: call.data, fee: fee, gasLimit: limit, nonce: n, chainId: c)
      let signed = try await WalletService.shared.sign(input)
      let hash = try await rpc.sendRawTransaction(signedHex: signed)
      PendingSendStore.save(PendingSend(hash: hash, from: account.address, to: to, contract: asset.isNativeAsset ? nil : asset.address,
                                        amountUnits: units, gasLimit: limit, nonce: n, chainID: c,
                                        symbol: asset.symbol, assetName: asset.name, iconURL: asset.iconURL, decimals: asset.decimals,
                                        createdAt: Date(), action: "send",
                                        maxFee: AmountFormatting.plainString(price), priorityFee: AmountFormatting.plainString(priority), gasPricingType: isEIP1559 ? "eip1559" : "legacy", legacyGasPrice: isEIP1559 ? nil : AmountFormatting.plainString(price),
                                        call: call))
      dismissAfterSend = true
      confirmation = nil
      await app.assetStore.refresh(account: { app.account })
    } catch {
      let sponsorshipFailure: Bool
      switch error {
      case RainbowRelayClient.Failure.http(_, let code, _):
        sponsorshipFailure = code == "INSUFFICIENT_SPONSOR_BALANCE"
      case DelegationExecutionService.Failure.terminalExecution:
        sponsorshipFailure = true
      default:
        sponsorshipFailure = false
      }
      if quote.sponsored != nil && sponsorshipFailure {
        BackendNetworksStore.shared.disableSponsorshipUntilNextFetch(asset.chainId)
        sponsorshipUnavailable = true
        self.error = L.t("send.sponsorship_unavailable")
      } else {
        self.error = error.localizedDescription
      }
      confirmation = nil
    }
  }

  // web3.ts:299-368, 666-687; useSendSubmit.ts:497-523.
  private func estimateGas(rpc: EthereumRPC, from: String, to: String, value: Decimal, data: Data) async throws -> Int {
    if data.isEmpty {
      guard let code = try await rpcResult(rpc, method: "eth_getCode", params: [to, "latest"]) as? String else { throw RPCError.badResponse }
      if code == "0x" { return 21_000 }
    }
    let estimate = try await rpc.estimateGas(from: from, to: to, value: value, data: data)
    guard estimate > 0, estimate < Decimal(Int.max / 2) else { throw RPCError.badResponse }
    if data.isEmpty { return NSDecimalNumber(decimal: estimate).intValue }
    guard let block = try await rpcResult(rpc, method: "eth_getBlockByNumber", params: ["latest", false]) as? [String: Any],
          let rawLimit = block["gasLimit"] as? String, let blockLimit = Decimal(hexQuantity: rawLimit) else { throw RPCError.badResponse }
    var cappedInput = blockLimit * Decimal(9) / 10
    var paddedInput = estimate * Decimal(11) / 10
    var cap = Decimal(), padded = Decimal()
    NSDecimalRound(&cap, &cappedInput, 0, .plain)
    NSDecimalRound(&padded, &paddedInput, 0, .plain)
    let result = estimate > cap ? estimate : min(cap, padded)
    guard result > 0, result < Decimal(Int.max) else { throw RPCError.badResponse }
    return NSDecimalNumber(decimal: result).intValue
  }

  private func rpcResult(_ rpc: EthereumRPC, method: String, params: [Any]) async throws -> Any {
    var request = URLRequest(url: rpc.endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let body = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          body["error"] == nil, let result = body["result"] else { throw RPCError.badResponse }
    return result
  }

}

private struct SendSwipeableContact<Content: View>: View {
  let id: String
  @Binding var openContact: String?
  let edit: () -> Void
  let delete: () -> Void
  @ViewBuilder let content: () -> Content
  @GestureState private var translation: CGFloat = 0

  var body: some View {
    let open = openContact == id
    ZStack(alignment: .trailing) {
      HStack(spacing: 0) {
        action("SendContactEdit", title: L.t("button.edit"), perform: edit)
        action("SendContactDelete", title: L.t("button.delete"), perform: delete)
      }.frame(width: 120)
      content()
        .background(RColor.surfacePrimary)
        .offset(x: min(0, max(-120, (open ? -120 : 0) + translation / 2)))
        .gesture(DragGesture(minimumDistance: 10)
          .updating($translation) { value, state, _ in state = value.translation.width }
          .onEnded { value in
            withAnimation { openContact = value.translation.width < 0 ? id : nil }
          })
        .onLongPressGesture { withAnimation { openContact = id } }
    }
    .clipped()
  }

  private func action(_ image: String, title: String, perform: @escaping () -> Void) -> some View {
    Button {
      openContact = nil
      perform()
    } label: {
      VStack(spacing: 3) {
        Image(image).resizable().scaledToFit().frame(width: 35, height: 35)
        Text(title).font(.custom(RainbowWeight.semibold.rawValue, size: 12))
          .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.4)).lineLimit(1)
      }.frame(maxWidth: .infinity, minHeight: 59)
    }.buttonStyle(.pressAnimation(scaleTo: 0.9))
  }
}

// SendEmptyState.js:13; SendIcon.js:9-11.
private struct SendEmptyIcon: Shape {
  func path(in rect: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: 22.252, y: 19.701))
    p.addCurve(to: CGPoint(x: 20.769, y: 21.641), control1: CGPoint(x: 22.993, y: 21.133), control2: CGPoint(x: 22.331, y: 22.002))
    p.addLine(to: CGPoint(x: 14.364, y: 20.158))
    p.addCurve(to: CGPoint(x: 12.787, y: 18.387), control1: CGPoint(x: 13.584, y: 19.978), control2: CGPoint(x: 12.879, y: 19.196))
    p.addLine(to: CGPoint(x: 11.769, y: 9.388))
    p.addCurve(to: CGPoint(x: 10.797, y: 9.388), control1: CGPoint(x: 11.498, y: 6.994), control2: CGPoint(x: 11.064, y: 6.986))
    p.addLine(to: CGPoint(x: 9.796, y: 18.387))
    p.addCurve(to: CGPoint(x: 8.218, y: 20.158), control1: CGPoint(x: 9.707, y: 19.185), control2: CGPoint(x: 8.999, y: 19.978))
    p.addLine(to: CGPoint(x: 1.796, y: 21.641))
    p.addCurve(to: CGPoint(x: 0.305, y: 19.701), control1: CGPoint(x: 0.232, y: 22.002), control2: CGPoint(x: -0.442, y: 21.146))
    p.addLine(to: CGPoint(x: 9.937, y: 1.079))
    p.addCurve(to: CGPoint(x: 12.62, y: 1.079), control1: CGPoint(x: 10.678, y: -0.353), control2: CGPoint(x: 11.873, y: -0.366))
    p.closeSubpath()
    return p.applying(CGAffineTransform(scaleX: rect.width / 23, y: rect.height / 22))
  }
}

// SendAssetFormField.js:92-106 and ExchangeInput.js:115-137 retain the native text editing menu.
private struct SendAmountTextField: UIViewRepresentable {
  @Binding var value: String
  @Binding var isFocused: Bool
  let placeholder: String
  let color: Color
  let maximumFractionDigits: Int?
  let maximumIntegerDigits: Int?
  let decimalSeparator: Character

  final class Field: UITextField {
    var wantsFocus = false
    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window != nil && wantsFocus && !isFirstResponder { becomeFirstResponder() }
    }
  }

  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: SendAmountTextField
    init(_ parent: SendAmountTextField) { self.parent = parent }
    @objc func changed(_ field: UITextField) { parent.value = field.text ?? "" }
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString replacement: String) -> Bool {
      guard let current = textField.text, let textRange = Range(range, in: current) else { return false }
      let next = current.replacingCharacters(in: textRange, with: replacement)
      guard next.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == parent.decimalSeparator) }) else { return false }
      let parts = next.split(separator: parent.decimalSeparator, omittingEmptySubsequences: false)
      guard parts.count <= 2 else { return false }
      if let maximum = parent.maximumIntegerDigits, parts[0].count > maximum { return false }
      if let maximum = parent.maximumFractionDigits {
        if maximum == 0 && parts.count > 1 { return false }
        if parts.count > 1 && parts[1].count > maximum { return false }
      }
      return true
    }
    func textFieldDidBeginEditing(_ textField: UITextField) {
      if !parent.isFocused { parent.isFocused = true }
    }
    func textFieldDidEndEditing(_ textField: UITextField) {
      if parent.isFocused { parent.isFocused = false }
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIView(context: Context) -> Field {
    let field = Field()
    field.keyboardType = .decimalPad
    field.autocorrectionType = .no
    field.textContentType = nil
    field.font = UIFont(name: RainbowWeight.semibold.rawValue, size: 30)
    field.delegate = context.coordinator
    field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
    return field
  }

  func updateUIView(_ field: Field, context: Context) {
    context.coordinator.parent = self
    if field.text != value { field.text = value }
    field.placeholder = placeholder
    field.textColor = UIColor(color)
    field.tintColor = UIColor(color)
    field.wantsFocus = isFocused
    if isFocused && field.window != nil && !field.isFirstResponder { field.becomeFirstResponder() }
    else if !isFocused && field.isFirstResponder { field.resignFirstResponder() }
  }
}
