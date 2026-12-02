// Port of src/features/ens/navigation/RegisterENSNavigator.tsx
// RegisterENSNavigator
// +-- intro: top 19; headings 34/41 gap 17; marquee 100 (90 small)
// |   +-- info rows: icon 42, gap 13, row gap 36 (24 small); action inset 19
// +-- search: top 19 + 28, headings gap 16, ENSSearchInput top 37, height 64, inset 19
// +-- assign: ENSRegistrationCover 126, ENSRegistrationAvatar 70 overlaps 19 (Stack 19, Bleed 38), inset 19, section gap 30
// |   +-- bottom actions: body background, ENSBottomActionsShadow, ENSHideKeyboardButton above the keyboard
// +-- confirm: height 600, top 19, avatar 60 (shadow 15px light), title 26/30, label 16/22, inset 30, 3 steps
// All pages sit on the body background (ENSIntroSheet.tsx:159, ENSSearchSheet.tsx:88, ENSAssignRecordsSheet.tsx:143, ENSConfirmRegisterSheet.tsx:325)
import LocalAuthentication
import UIKit
import SwiftUI
import StoreKit
import OSLog

struct RegisterENSFlow: View {
  @AppStorage(.nativeCurrency) private var currencyCode: String
  @Environment(\.scenePhase) private var scenePhase
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  var initialName: String? = nil
  private var editName: String? = nil
  private var primaryNameToSet: String? = nil
  private var renewName: String? = nil
  private var renewExpiry: Date? = nil
  private var externalAvatarURL: URL? = nil
  private var initialFocusKey: String? = nil
  private var onPrimarySet: (() -> Void)? = nil
  private var afterDismiss: ((@escaping () -> Void) -> Void)?

  init(initialName: String? = nil, afterDismiss: ((@escaping () -> Void) -> Void)? = nil) {
    self.initialName = initialName
    self.afterDismiss = afterDismiss
  }

  init(editing name: String, focus key: String? = nil, afterDismiss: ((@escaping () -> Void) -> Void)? = nil) {
    self.editName = name
    self.initialFocusKey = key
    self.afterDismiss = afterDismiss
  }

  init(settingPrimary name: String, avatarURL: URL?, onComplete: @escaping () -> Void) {
    self.primaryNameToSet = name
    self.externalAvatarURL = avatarURL
    self.onPrimarySet = onComplete
  }

  init(renewing name: String, expiry: Date?, avatarURL: URL?, afterDismiss: ((@escaping () -> Void) -> Void)? = nil) {
    self.renewName = name
    self.renewExpiry = expiry
    self.externalAvatarURL = avatarURL
    self.afterDismiss = afterDismiss
  }
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.requestReview) private var requestReview
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage(.experimental(.polymarket)) private var polymarketEnabled: Bool
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var inheritedMode
  @State private var page: Page = .intro
  @State private var query = ""
  @State private var search: SearchState = .idle
  @State private var records: [String: String] = [:]
  @State private var selected: Set<String> = ["name", "description", "url", "com.twitter"]
  @State private var showAdditional = false
  @State private var showSelectName = false
  @State private var ownedNames: [String]?
  @State private var ownedNamesError: String?
  @State private var suggestedProfileExists = false
  @State private var editing = false
  @State private var initialRecords: [String: String] = [:]
  @State private var setReverseRecord = false
  @State private var estimatedFee: Decimal?
  @State private var gasSuggestions: GasSuggestions?
  @State private var gasSpeed: GasSpeed = .normal
  @State private var customGas: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @State private var replacement: ReplacementKind?
  @State private var gasLimit: Int?
  @State private var gasValue: Decimal = 0
  @State private var gasBalance: Decimal?
  @State private var previewName: String?
  @State private var pending: [ENSCommitment] = []
  @State private var pendingToDelete: ENSCommitment?
  @State private var years = 1
  @State private var price: Decimal?
  @State private var expirationDate: Date?
  @State private var registrationDate: Date?
  @State private var confirmation: Confirmation = .details
  @State private var commitment: ENSCommitment?
  @State private var waitingSince: Date?
  @State private var waitingClock = Date()
  @State private var error: String?
  @State private var recordsLoading = false
  @State private var uploading: Set<String> = []
  @State private var nftPreviews: [String: URL] = [:]
  @State private var nftStore = NFTStore()
  @State private var avatarAccent: Color?
  @State private var hasSeenExplainSheet = ENSProfilePreferences.seenOnchainDisclaimer
  @State private var explain: ExplainContent?
  @FocusState private var focusedField: String?

  private var service: ENSRegistration {
    ENSRegistration(network: .mainnet, gasSpeed: gasSpeed, customFee: customGas, gasSuggestions: gasSuggestions)
  }
  private let yearSeconds = 31_536_000
  private let defaultAccent = RColor.shellEnsAccent
  private var accent: Color { avatarAccent ?? defaultAccent }

  private var suggestedName: String? {
    guard let ownedNames else { return nil }
    if let primary = app.account?.ens,
       let owned = ownedNames.first(where: { $0.caseInsensitiveCompare(primary) == .orderedSame }) { return owned }
    return ownedNames.count == 1 ? ownedNames[0] : nil
  }

  private func abbreviatedSuggestedName(_ name: String) -> String {
    guard let dot = name.firstIndex(of: ".") else { return name }
    let label = name[..<dot]
    guard label.utf16.count > 17 else { return name }
    let units = Array(label.utf16)
    return String(decoding: units.prefix(11), as: UTF16.self) + "..."
      + String(decoding: units.suffix(4), as: UTF16.self) + name[dot...]
  }

  private enum Page { case intro, search, assign, confirm }
  private enum SearchState { case idle, loading, available, pending(ENSCommitment), taken, invalid(String), failed(String) }
  private enum Confirmation { case details, editing, committing, waiting, register, registering, renew, renewing, records, settingRecords, primary, settingPrimary, complete }

  var body: some View {
    Group {
      switch page {
      case .intro:
        if let editName {
          VStack(spacing: 16) {
            if let ownedNamesError {
              RText(ownedNamesError, .caption13, color: RColor.negative, align: .center)
              Button("Try again") { Task { await beginEdit(editName) } }
              Button("Cancel") { dismiss() }
            } else {
              ProgressView()
            }
          }
        } else {
          intro
        }
      case .search: searchPage
      case .assign: assignPage
      case .confirm: confirmPage
      }
    }
    .rainbowAccentColor(accent)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    // body (Deprecated) backgrounds of ENSIntroSheet.tsx:159, ENSSearchSheet.tsx:88, ENSAssignRecordsSheet.tsx:143, ENSConfirmRegisterSheet.tsx:325
    .rainbowBackground(.body)
    .foregroundStyle(RColor.label)
    .onAppear {
      if let primaryNameToSet {
        query = primaryNameToSet
        confirmation = .primary
        page = .confirm
      }
      if renewName != nil {
        confirmation = .renew
        page = .confirm
      }
      if editName == nil, primaryNameToSet == nil, renewName == nil, let initialName, query.isEmpty { query = initialName.replacingOccurrences(of: ".eth", with: ""); page = .search }
      refreshPending()
    }
    .onChange(of: confirmation) { _, value in
      if value == .complete { finishRegistration() }
    }
    .onChange(of: app.dismissModalsToWallet) { _, _ in dismiss() }
    .onChange(of: setReverseRecord) { _, value in
      if let current = commitment {
        do { commitment = try service.updateFlowState(current, reverseRecord: value) }
        catch { self.error = error.localizedDescription }
      }
    }
    .task(id: app.account?.address) {
      if let editName {
        await beginEdit(editName)
        if let initialFocusKey { selected.insert(initialFocusKey); focusedField = initialFocusKey }
      } else if primaryNameToSet == nil, renewName == nil { await loadOwnedNames() }
    }
    .task(id: suggestedName) {
      suggestedProfileExists = false
      guard let name = suggestedName else { return }
      do {
        let records = try await ENSRecordsService.profileRecords(name: name, textKeys: ENSRecordField.editorTextKeys)
        guard !Task.isCancelled else { return }
        suggestedProfileExists = records.values.contains { !$0.isEmpty }
      } catch is CancellationError {
        return
      } catch {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "RainbowSwift", category: "ENS").error("Suggested profile lookup failed: \(error.localizedDescription, privacy: .public)")
      }
    }
    .task(id: app.account?.address) {
      guard let address = app.account?.address.lowercased() else { return }
      while !Task.isCancelled {
        do {
          let registrations = try service.pendingCommitments().filter {
            $0.owner.lowercased() == address && $0.registerTransactionHash != nil
          }
          for registration in registrations {
            try await service.reconcileRegistration(registration)
          }
          guard !Task.isCancelled else { return }
          refreshPending()
          // RN useENSRegistrationStepHandler.tsx:123-131 polls pending confirmations.
          try await Task.sleep(for: .seconds(5))
        } catch is CancellationError {
          return
        } catch {
          self.error = error.localizedDescription
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
      }
    }
    .task(id: app.account?.address) {
      // ENSAssignRecordsSheet.tsx:54 `hasNFTs`: the wallet owns NFT collections.
      if let address = app.account?.address { await nftStore.load(address: address) }
    }
    // ENSAssignRecordsSheet.tsx:90-97: the accent follows the avatar's dominant color, else purple.
    .task(id: imageDisplayURL("avatar")) {
      guard let url = imageDisplayURL("avatar") else { avatarAccent = nil; return }
      if let color = await AssetColor.persistentDominantColor(imageURL: url) { avatarAccent = color }
    }
    .sheet(isPresented: $showSelectName) {
      SelectENSSheet(names: ownedNames ?? [], primaryName: app.account?.ens) { name in
        Task { await beginEdit(name) }
      }
    }
    .sheet(isPresented: $showAdditional) {
      ENSAdditionalRecordsSheet(selected: selectedBinding)
        .rainbowAccentColor(accent)
        .presentationDetents([.height(UIScreen.main.bounds.width > 400 ? 262 : UIScreen.main.bounds.width > 380 ? 292 : 322)])
    }
    .panModalSheet(isPresented: $editingGas, longFormHeight: .content,
                   backdropOpacity: 1, background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
      if let gasSuggestions {
        CustomGasSheet(suggestions: gasSuggestions, gasLimit: gasLimit, initial: customGas,
                       ethPrice: app.assetStore.nativeAssetPrice(), speed: $gasSpeed) {
          customGas = $0
          gasSpeed = .custom
        }
      }
    }
    .panModalSheet(item: $replacement, longFormHeight: .content, topOffset: 0, backdropOpacity: 0.6,
                   background: RColor.surfacePrimary, showsHandle: false, transitionDuration: 0.5) { kind in
      if let pendingCommit { ReplacementSheet(pending: pendingCommit, kind: kind) }
    }
    .panModalSheet(item: Binding(get: { previewName.map(ENSPreview.init) }, set: { previewName = $0?.name }),
                   longFormHeight: .full, cornerRadius: 39, backdropOpacity: 0.7,
                   showsHandle: false, shortFormHeight: 281, transitionDuration: 0.3, springDamping: 1) { item in
      ProfileSheet(addressOrName: item.name, isPreview: true)
    }
    .alert(L.t("profiles.pending_registrations.alert_title"), isPresented: Binding(
      get: { pendingToDelete != nil },
      set: { if !$0 { pendingToDelete = nil } }
    )) {
      Button(L.t("profiles.pending_registrations.alert_cancel"), role: .cancel) { pendingToDelete = nil }
      Button(L.t("profiles.pending_registrations.alert_confirm"), role: .destructive) {
        guard let item = pendingToDelete else { return }
        do {
          try service.discard(item)
          refreshPending()
        } catch { self.error = error.localizedDescription }
        pendingToDelete = nil
      }
    } message: {
      Text(L.t("profiles.pending_registrations.alert_message"))
    }
    .explainSheet(item: $explain)
  }

  private var intro: some View {
    GeometryReader { geometry in
      let small = geometry.size.height < 740
      VStack(spacing: 0) {
        VStack(spacing: 17) {
          RText(L.t("profiles.intro.create_your"), RainbowType(size: 34, lineHeight: 41, tracking: 0.6, weight: .heavy), token: .primary, align: .center)
          RText(L.t("profiles.intro.ens_profile"), RainbowType(size: 34, lineHeight: 41, tracking: 0.6, weight: .heavy), token: .action, align: .center)
        }
        .padding(.top, small ? 34 : 55)
        // ENSIntroSheet.tsx:174 hides the marquee under IS_TEST.
        if !AppEnvironment.isTest {
          ENSIntroMarquee(small: small) { previewName = $0 }
            .padding(.top, small ? 30 : 38)
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          .padding(.horizontal, 34).padding(.top, small ? 30 : 40)
        VStack(alignment: .leading, spacing: small ? 24 : 36) {
          infoRow("􀈠", L.t("profiles.intro.wallet_address_info.title"), L.t("profiles.intro.wallet_address_info.description"))
          infoRow("􀪽", L.t("profiles.intro.portable_identity_info.title"), L.t("profiles.intro.portable_identity_info.description"))
          infoRow("􀐙", L.t("profiles.intro.stored_on_blockchain_info.title"), L.t("profiles.intro.stored_on_blockchain_info.description"))
        }
        .frame(maxWidth: 300).padding(.top, small ? 30 : 38)
        Spacer(minLength: 20)
        if let ownedNames {
          if ownedNames.isEmpty {
            action("􀠎 " + L.t("profiles.intro.find_your_name"), color: RColor.Legacy.appleBlue) { startNewName() }
              .padding(.horizontal, 19).padding(.bottom, 15)
          } else {
            action(suggestedName.map { L.t(suggestedProfileExists ? "profiles.intro.edit_name" : "profiles.intro.use_name", ["name": abbreviatedSuggestedName($0)]) } ?? L.t("profiles.intro.use_existing_name"), color: RColor.Legacy.appleBlue) {
              if let suggestedName { Task { await beginEdit(suggestedName) } }
              else { showSelectName = true }
            }.padding(.horizontal, 19)
            if ownedNames.count > ((app.account?.ens).map { primary in ownedNames.contains { $0.caseInsensitiveCompare(primary) == .orderedSame } } == true ? 1 : 0) {
              Menu {
                Button(L.t("profiles.intro.my_ens_names"), systemImage: "rectangle.stack.badge.person.crop") { showSelectName = true }
                Button(L.t("profiles.intro.search_new_ens"), systemImage: "magnifyingglass") { startNewName() }
              } label: {
                RText(L.t("profiles.intro.choose_another_name"), .body17Semibold, weight: .bold, token: .action)
                  .frame(maxWidth: .infinity).frame(height: 52)
              }.padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 15)
            } else {
              action(L.t("profiles.intro.search_new_name"), color: RColor.fill) { startNewName() }
                .padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 15)
            }
          }
        } else if let ownedNamesError {
          RText(ownedNamesError, .caption13, color: RColor.negative, align: .center)
          action("Try again", color: RColor.fill) { Task { await loadOwnedNames() } }.padding(.top, 12)
        } else { ProgressView() }
      }
    }
    .accessibilityIdentifier("ens-intro-sheet")
  }

  private func infoRow(_ icon: String, _ title: String, _ description: String) -> some View {
    HStack(alignment: .top, spacing: 13) {
      RText(icon, RainbowType(size: 28, lineHeight: 33, tracking: 0, weight: .bold), token: .action).frame(width: 42)
      VStack(alignment: .leading, spacing: 12) {
        RText(title, .deprecated16, weight: .bold, token: .primary)
        RText(description, .deprecated14, weight: .medium, token: .secondary60)
      }
    }
  }

  private var searchPage: some View {
    VStack(spacing: 0) {
      VStack(spacing: 16) {
        RText("􀠎 " + L.t("profiles.search.header"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), token: .primary)
        RText(L.t("profiles.search.description"), RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .bold), token: .secondary60)
      }.padding(.top, 47)
      ENSSearchInput(text: $query, isLoading: isSearching, state: searchInputState, selectionColor: searchSelectionColor)
        .padding(.top, 37)
      searchResults
      Spacer(minLength: 12)
      switch search {
      case .available:
        action(L.t("profiles.search.continue"), color: RColor.Legacy.green) {
          guard let normalized = AddressValidation.normalizedASCIIName(searchInput) else { return }
          query = normalized
          page = .assign
        }
          .accessibilityIdentifier("ens-search-continue")
      case .pending(let item):
        action(L.t("profiles.search.finish"), color: accent) { Task { await resume(item) } }
          .accessibilityIdentifier("ens-search-continue")
      case .taken, .invalid:
        Button { query = "" } label: {
          RText(L.t("profiles.search.clear"), .title20, weight: .heavy, token: .secondary80)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(RForeground.secondary06.resolve(mode: inheritedMode ?? (colorScheme == .dark ? .dark : .light)), in: Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.9))
      default: EmptyView()
      }
    }
    .padding(.horizontal, 19).padding(.bottom, 19)
    .task(id: query) { await searchName() }
    .accessibilityIdentifier("ens-search-sheet")
  }

  /// SearchInput `selectionColor` (ENSSearchSheet.tsx:111): green when available, yellowOrange when registered, else appleBlue.
  private var searchSelectionColor: Color {
    switch search { case .available: RColor.Legacy.green; case .taken: RColor.Legacy.yellowOrange; default: RColor.Legacy.appleBlue }
  }

  /// SearchInput `state` (ENSSearchSheet.tsx:61-64): success when available, warning when registered.
  private var searchInputState: ENSSearchInputState? {
    switch search { case .available: .success; case .taken, .invalid: .warning; default: nil }
  }

  private var isSearching: Bool {
    if case .loading = search { return true }
    return false
  }

  @ViewBuilder private var searchResults: some View {
    switch search {
    case .idle:
      RText("🎲 " + L.t("profiles.search.3_char_min"), .deprecated16, weight: .bold, token: .secondary60).padding(.top, 29)
      if !pending.isEmpty {
        VStack(alignment: .leading, spacing: 19) {
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.vertical, 5)
          RText(L.t("profiles.pending_registrations.in_progress"), .deprecated14, weight: .bold, token: .secondary60)
          ForEach(pending) { item in
            HStack(spacing: 10) {
              if let avatar = item.records["avatar"] {
                ENSPendingAvatar(record: avatar)
              }
              RText(item.name, .deprecated16, weight: .heavy, token: .primary, numberOfLines: 1)
              Spacer()
              Button { Task { await resume(item) } } label: {
                RText(L.t("profiles.pending_registrations.finish"), .deprecated16, weight: .heavy, token: .action)
                  .padding(.horizontal, 10).frame(height: 30)
                  // src/features/ens/components/registration/PendingRegistrations.tsx, Expo gradient.
                  .background(LinearGradient(colors: [RColor.Legacy.appleBlue.reinterpretedAsSRGB().opacity(0.02), RColor.Legacy.appleBlue.reinterpretedAsSRGB().opacity(0.06)], startPoint: .bottomLeading, endPoint: .topTrailing), in: RoundedRectangle(cornerRadius: 16))
              }.buttonStyle(.pressAnimation())
              Button { pendingToDelete = item } label: {
                RText("􀈒", .deprecated16, weight: .bold, token: .secondary60)
                  .frame(width: 44, height: 44)
              }
              .accessibilityLabel(L.t("profiles.pending_registrations.alert_confirm"))
            }
          }
        }.padding(.top, 20)
      }
    case .loading: EmptyView()
    case .available:
      VStack(spacing: 19) {
        HStack {
          searchIndicator(L.t("profiles.search.available"), color: RColor.Legacy.green, availability: true)
          Spacer()
          if let price, let nativePrice = app.assetStore.nativeAssetPrice() {
            searchIndicator(L.t("profiles.search.price", ["content": AmountFormatting.nativeDisplay(price / Decimal(string: "1000000000000000000")! * Decimal(nativePrice), currency: currency)]), color: RColor.Legacy.blueGreyDark, availability: false)
              .accessibilityIdentifier("ens-registration-price")
          }
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 19)
        if let price, let estimatedFee, let nativePrice = app.assetStore.nativeAssetPrice() {
          RText(L.t("profiles.search.estimated_total_cost_1") + " " + AmountFormatting.nativeDisplay((price + estimatedFee) / Decimal(string: "1000000000000000000")! * Decimal(nativePrice), currency: currency) + " " + L.t("profiles.search.estimated_total_cost_2"), .deprecated16, weight: .bold, token: .secondary60)
            .accessibilityIdentifier("ens-registration-fees").frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15)
        } else {
          RText(L.t("profiles.search.loading_fees"), .deprecated16, weight: .bold, token: .secondary60)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15)
        }
      }.padding(.top, 19)
    case .pending:
      RText(L.t("profiles.search.already_registering_name"), .deprecated16, weight: .bold, token: .secondary60).padding(.top, 30)
    case .taken:
      VStack(spacing: 19) {
        HStack {
          searchIndicator(L.t("profiles.search.taken"), color: RColor.Legacy.lightOrange, availability: true)
          Spacer()
          if let expirationDate {
            searchIndicator(L.t("profiles.search.expiration", ["content": expirationDate.formatted(.dateTime.month(.abbreviated).day().year())]), color: RColor.Legacy.blueGreyDark, availability: false)
          }
        }
        if let registrationDate {
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 19)
          RText(L.t("profiles.search.registered_on", ["content": registrationDate.formatted(.dateTime.month(.wide).day().year())]), .deprecated16, weight: .bold, token: .secondary60)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 15)
        }
      }.padding(.top, 19)
    case .invalid(let hint):
      RText(hint, .deprecated16, weight: .bold, token: .secondary60, align: .center).padding(.horizontal, 30)
    case .failed(let message):
      RText(message, .caption13, color: RColor.negative).padding(.top, 20)
    }
  }

  private var searchInput: String {
    query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ".eth", with: "")
  }

  private func searchName() async {
    search = .idle
    price = nil
    estimatedFee = nil
    expirationDate = nil
    registrationDate = nil
    let input = searchInput
    guard input.utf16.count >= 3 else { return }
    let hint: String?
    if input.contains(".") {
      hint = L.t("profiles.search_validation.subdomains_not_supported")
    } else if input.unicodeScalars.count < 3 {
      hint = L.t("profiles.search_validation.invalid_length")
    } else if AddressValidation.normalizedASCIIName(input + ".eth") == nil {
      hint = L.t("profiles.search_validation.invalid_special_characters")
    } else {
      hint = nil
    }
    if let hint { search = .invalid(hint); return }
    let name = AddressValidation.normalizedASCIIName(input) ?? input
    do {
      // RN ENSSearchSheet.tsx:39 debounces the query by 200ms.
      try await Task.sleep(for: .milliseconds(200))
      try Task.checkCancellation()
      search = .loading
      let available = try await service.available(name)
      let cost = available ? try await service.rentPrice(name, duration: yearSeconds) : nil
      try Task.checkCancellation()
      price = cost
      if available, let item = pending.first(where: { $0.name.caseInsensitiveCompare(name + ".eth") == .orderedSame }) {
        search = .pending(item)
      } else {
        search = available ? .available : .taken
      }
      if available, case .available = search, let owner = app.account?.address {
        // RN createEnsGasEstimateStore.ts:50-52 disables automatic refetching.
        if let fee = try? await service.estimatedNetworkFee(name: name, owner: owner, records: [:], setReverseRecord: false) {
          try Task.checkCancellation()
          estimatedFee = fee
        }
      } else if !available {
        async let expiry = try? EnsResolver(rpc: TransferNetwork.mainnet.rpc).configuration(forName: name + ".eth")?.expiry
        async let registered = try? ENSRegistrationMetadata.fetch(name: name)
        let dates = await (expiry, registered)
        try Task.checkCancellation()
        expirationDate = dates.0
        registrationDate = dates.1
      }
    } catch is CancellationError { return }
    catch { if !Task.isCancelled { search = .failed(error.localizedDescription) } }
  }

  private var assignPage: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(spacing: 0) {
          ENSRegistrationCover(
            url: imageDisplayURL("header"),
            isLoading: recordsLoading,
            isUploading: uploading.contains("header"),
            actions: imageActions(for: "header")
          )
          // Stack space 19 then Bleed top 38 (ENSAssignRecordsSheet.tsx:151-153): the avatar overlaps the cover by 19.
          ENSRegistrationAvatar(url: imageDisplayURL("avatar"), isLoading: recordsLoading, actions: imageActions(for: "avatar"))
            .padding(.top, -19)
          RText(fullName, RainbowType(size: 26, lineHeight: 30, tracking: 0.6, weight: .heavy), token: .primary, numberOfLines: 1)
            .padding(.top, 19)
          // displayTitleLabel (ENSAssignRecordsSheet.tsx:84): hidden while edit-mode records load.
          if !recordsLoading {
            RText(L.t(editing ? "profiles.edit.label" : "profiles.create.label"), .deprecated16, weight: .heavy, color: accent).padding(.top, 15)
          }
          if recordsLoading {
            ENSRecordsFormSkeleton().padding(.horizontal, 19).padding(.top, 45)
          } else {
            VStack(spacing: 0) {
              ForEach(ENSRecordField.all.filter { selected.contains($0.key) }) { field in
                HStack(alignment: .top, spacing: 10) {
                  RText(field.label, .deprecated16, weight: .bold, token: .secondary80).frame(width: 92, alignment: .leading)
                  HStack(spacing: 0) {
                    if ["com.twitter", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit"].contains(field.key) {
                      RText("@", .deprecated16, weight: .medium, token: .secondary30)
                        .accessibilityHidden(true)
                    }
                    TextField(field.placeholder, text: recordBinding(field), axis: field.key == "description" ? .vertical : .horizontal)
                      .font(.custom(RainbowWeight.medium.rawValue, size: 16)).autocorrectionDisabled()
                      .textInputAutocapitalization(.never)
                      .focused($focusedField, equals: field.key)
                  }
                }.padding(.vertical, 19)
                if let message = field.validationError(records[field.key] ?? "") {
                  RText(message, .caption13, color: RColor.negative).frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.bottom, 10)
                }
                Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
              }
            }.padding(.horizontal, 19).padding(.top, 30)
          }
        }
        .padding(.bottom, 55)
        .panModalContent()
      }
      // Bottom actions stay hidden until the edit-mode records exist (ENSAssignRecordsSheet.tsx:250-256, :275).
      if !recordsLoading {
        VStack(spacing: 19) {
          ENSRecordChips(selected: selectedBinding, showAdditional: $showAdditional)
          HStack(spacing: 12) {
            action(L.t("profiles.create.back"), color: RColor.fill) { page = editing ? .intro : .search }
            // ENSAssignRecordsSheet.tsx:314-334: the skip button is disabled, and the review button replaced by cancel, while `disabled`.
            if !editing && records.values.allSatisfy(\.isEmpty) {
              Button { continueToConfirm() } label: {
                RText(L.t("profiles.create.skip"), .title20, weight: .heavy, token: .secondary80)
                  .frame(maxWidth: .infinity).frame(height: 56)
                  .background(RForeground.secondary06.resolve(mode: inheritedMode ?? (colorScheme == .dark ? .dark : .light)), in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.9))
                .disabled(assignActionsDisabled).opacity(assignActionsDisabled ? 0.5 : 1)
            } else if assignActionsDisabled {
              action(L.t("profiles.create.cancel"), color: RColor.fill) { if editName != nil { dismiss() } else { page = .intro } }
            } else {
              action(L.t("profiles.create.review"), color: accent) { continueToConfirm() }
                .disabled(!fieldsAreValid).opacity(fieldsAreValid ? 1 : 0.5)
            }
          }
        }
        .padding(19)
        // ENSAssignRecordsSheet.tsx:284 body-background actions with the Shadow cover (:290, :392-425) above them.
        .rainbowBackground(.body)
        .background(alignment: .top) { ENSBottomActionsShadow() }
        .zIndex(1)
      }
    }
    .overlay(alignment: .bottomTrailing) {
      if !recordsLoading {
        ENSHideKeyboardButton().padding(.trailing, 19).padding(.bottom, 19)
      }
    }
    .onChange(of: focusedField) { _, field in if field != nil { handleFocus() } }
    .accessibilityIdentifier("ens-assign-records-sheet")
  }

  private var confirmPage: some View {
    VStack(spacing: 0) {
      VStack(spacing: 15) {
        // ENSConfirmRegisterSheet.tsx:338-354: avatar 60, body background, shadow 15px light; header stack space 15
        if let url = imageDisplayURL("avatar") ?? externalAvatarURL { ENSAvatarCircle(url: url, size: 60) }
        RText(fullName, RainbowType(size: 26, lineHeight: 30, tracking: 0.6, weight: .heavy), token: .primary, numberOfLines: 1)
        RText(stepTitle, .deprecated16, weight: .heavy, color: accent)
      }
      confirmContent.padding(.horizontal, 30)
      Spacer(minLength: 20)
      if let error {
        RText(error, .caption13, color: RColor.negative, align: .center).padding(.horizontal, 19).padding(.bottom, 15)
      }
      switch confirmation {
      case .details:
        hold(gasLabel("profiles.confirm.hold_to_begin"), disabled: !canAuthorize || !sufficientRegistrationBalance) { Task { await begin() } }
      case .editing:
        hold(gasLabel("profiles.confirm.hold_to_confirm"), disabled: !canAuthorize) { Task { await saveEdits() } }
      case .register:
        hold(gasLabel("profiles.confirm.hold_to_register"), disabled: !canAuthorize) { Task { await register() } }
      case .renew:
        hold(gasLabel("profiles.confirm.hold_to_extend"), disabled: !canAuthorize || !sufficientRegistrationBalance) { Task { await renew() } }
          .accessibilityIdentifier("ens-transaction-action-RENEW")
      case .records:
        hold(gasLabel("profiles.confirm.hold_to_confirm"), disabled: !canAuthorize) { Task { await writeRecords() } }
      case .primary:
        hold(gasLabel("profiles.confirm.hold_to_confirm"), disabled: !canAuthorize) { Task { await writePrimary() } }
          .accessibilityIdentifier("ens-transaction-action-SET_NAME")
      case .complete:
        action(L.t("button.done"), color: accent) { dismiss() }
      default: EmptyView()
      }
      if authorizationStep != nil {
        SendGasButton(suggestions: gasSuggestions, speed: $gasSpeed, gasLimit: gasLimit,
                      customFee: customGas, ethPrice: app.assetStore.nativeAssetPrice()) { editingGas = true }
          .padding(.top, 10)
      }
      if confirmation == .committing, pendingCommit != nil {
        Button { replacement = .speedUp } label: {
          RText("🚀 " + L.t("profiles.confirm.speed_up"), .deprecated16, weight: .heavy, color: accent)
            .frame(minHeight: 44)
        }.buttonStyle(.pressAnimation())
      }
      if confirmation == .details || confirmation == .editing { action(L.t("profiles.create.back"), color: RColor.fill) { page = .assign }.padding(.top, 10) }
    }
    .padding(.top, 19).padding(.horizontal, 19).padding(.bottom, 30)
    .task(id: years) { await loadPrice() }
    .task(id: gasTaskID) { await refreshGas() }
    .accessibilityIdentifier("ens-confirm-register-sheet")
  }

  private var authorizationStep: ENSRegistration.EstimateStep? {
    switch confirmation {
    case .details: .commit
    case .editing, .records: .records
    case .register: .register
    case .renew: .renew
    case .primary: .primary
    default: nil
    }
  }

  private var pendingCommit: PendingSend? {
    guard let commitment else { return nil }
    if let nonce = commitment.commitTransactionNonce {
      return PendingSendStore.forAddress(commitment.owner).first { $0.chainID == 1 && $0.nonce == nonce }
    }
    return commitment.commitTransactionHash.flatMap { PendingSendStore.find(hash: $0, chainID: 1) }
  }

  private var gasTaskID: String {
    let entries = records.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
    return "\(page)-\(confirmation)-\(fullName)-\(years)-\(setReverseRecord)-\(gasSpeed.rawValue)-\(customGas?.base.description ?? "")-\(customGas?.priority.description ?? "")-\(app.account?.address ?? "")-\(entries)"
  }

  private var selectedGasPrice: Decimal? {
    guard let gasSuggestions, gasSuggestions.isEIP1559 else { return nil }
    let priority = gasSpeed == .custom ? customGas?.priority : gasSuggestions.priority(for: gasSpeed)
    let maximum = gasSpeed == .custom ? customGas.map { $0.base + $0.priority } : gasSuggestions.maxFee(for: gasSpeed)
    guard let priority, let maximum, let base = Decimal(string: gasSuggestions.data.currentBaseFee),
          priority >= 0, maximum > 0, maximum >= priority, maximum >= base else { return nil }
    return maximum
  }

  private var validGas: Bool { gasLimit != nil && selectedGasPrice != nil && gasBalance != nil }
  private var sufficientGas: Bool {
    guard let gasLimit, let gasBalance, let selectedGasPrice else { return false }
    return gasBalance >= gasValue + Decimal(gasLimit) * selectedGasPrice
  }
  private var sufficientRegistrationBalance: Bool {
    guard let price, let estimatedFee, let gasBalance else { return false }
    return gasBalance >= (price + estimatedFee) * Decimal(string: "1.1")!
  }
  private var canAuthorize: Bool {
    app.account != nil && app.account?.isReadOnly == false && validGas && sufficientGas
  }
  private func gasLabel(_ key: String) -> String {
    let insufficientTotal = (confirmation == .details || confirmation == .renew) && price != nil && estimatedFee != nil && !sufficientRegistrationBalance
    return L.t(validGas && (!sufficientGas || insufficientTotal) ? "profiles.confirm.insufficient_eth" : key)
  }

  private func refreshGas() async {
    gasLimit = nil
    gasBalance = nil
    estimatedFee = nil
    guard page == .confirm, let step = authorizationStep, let owner = app.account?.address else { return }
    let values = confirmation == .editing ? changedRecords : records.filter { !$0.value.isEmpty }
    // RN createEnsGasEstimateStore.ts:50-52 refetches on input changes, not a timer.
    do {
      async let fetched = GasSuggestions.fetch(network: .mainnet)
      async let balance = TransferNetwork.mainnet.rpc.balance(address: owner)
      async let estimate = service.estimateStep(step, name: fullName, owner: owner, duration: years * yearSeconds,
                                                records: values, reverse: setReverseRecord, commitment: commitment)
      let (fees, available, limits) = try await (fetched, balance, estimate)
      try Task.checkCancellation()
      gasSuggestions = fees
      gasBalance = available
      gasLimit = limits.step
      gasValue = limits.value
      let perGas = gasSpeed == .custom
        ? min((customGas?.base ?? 0) + (customGas?.priority ?? 0), (Decimal(string: fees.data.currentBaseFee) ?? 0) + (customGas?.priority ?? 0))
        : fees.estimatedFee(for: gasSpeed)
      estimatedFee = limits.total.map { Decimal($0) * perGas }
    } catch is CancellationError { return }
    catch {
      if Task.isCancelled { return }
      gasLimit = nil
      gasBalance = nil
      estimatedFee = nil
      self.error = error.localizedDescription
    }
  }

  // MARK: Avatar and cover images (RegistrationAvatar.tsx, RegistrationCover.tsx, ENSAssignRecordsSheet.tsx:118-137)

  /// ENSAssignRecordsSheet.tsx:128-137 `handleFocus`: the first field focus or avatar/cover tap shows the
  /// on-chain data warning once and remembers it.
  private func handleFocus() {
    guard !hasSeenExplainSheet else { return }
    explain = .ensOnChainDataWarning
    hasSeenExplainSheet = true
    ENSProfilePreferences.seenOnchainDisclaimer = true
  }

  /// useENSRegistrationImage.ts: an NFT record previews through its resolved or picked image, anything else through its URL.
  private func imageDisplayURL(_ key: String) -> URL? {
    guard let value = records[key], !value.isEmpty else { return nil }
    if ENSNFTRecord.isRecord(value) { return nftPreviews[key] }
    return imageURL(value)
  }

  /// The callbacks of RegistrationAvatar.tsx:63-121 / RegistrationCover.tsx:57-117 for `key` ("avatar" or "header").
  private func imageActions(for key: String) -> ENSImageActions {
    ENSImageActions(
      hasSeenExplainSheet: hasSeenExplainSheet,
      enableNFTs: !nftStore.collections.isEmpty,
      onShowExplainSheet: handleFocus,
      onSelectNFT: { token in
        let preview = key == "avatar" ? token.images.lowResUrl : (token.images.highResUrl ?? token.images.lowResUrl)
        nftPreviews[key] = preview.flatMap { URL(string: $0) }
        records[key] = ENSNFTRecord.stringify(token)
      },
      onRemove: {
        records.removeValue(forKey: key)
        nftPreviews.removeValue(forKey: key)
      },
      onUploading: { isUploading in
        if isUploading { uploading.insert(key) } else { uploading.remove(key) }
      },
      onUploaded: { url in
        nftPreviews.removeValue(forKey: key)
        records[key] = url
      },
      onUploadError: {
        nftPreviews.removeValue(forKey: key)
        records[key] = ""
      }
    )
  }

  /// useENSRegistrationForm.ts:124 `disabled`: an image is uploading, or an edit has no changes.
  private var assignActionsDisabled: Bool {
    !uploading.isEmpty || (editing && !hasChanges)
  }

  private var changedRecords: [String: String] {
    var changes: [String: String] = [:]
    for (key, value) in records where !value.isEmpty && initialRecords[key] != value { changes[key] = value }
    for (key, value) in initialRecords where !value.isEmpty && (records[key] ?? "").isEmpty { changes[key] = "" }
    return changes
  }

  private var hasChanges: Bool { !changedRecords.isEmpty }

  private var selectedBinding: Binding<Set<String>> {
    Binding(get: { selected }, set: { newValue in
      for key in selected.subtracting(newValue) { records.removeValue(forKey: key) }
      selected = newValue
    })
  }

  private func finishRegistration() {
    app.nftRefreshRequest += 1
    if let afterDismiss {
      afterDismiss { finishNavigation() }
    } else {
      router.dismissThen { finishNavigation() }
    }
    dismiss()
  }

  private func finishNavigation() {
    // useShowSportsTab.ts:5 disables Sports under IS_TEST.
    let showSports = !AppEnvironment.isTest && (remoteConfig.bool("polymarket_enabled") || polymarketEnabled)
    if showSports { router.present(.activity) }
    else { router.selectedTab = .activity }
    ReviewPrompt.handle(.ensNameRegistration) { requestReview() }
  }

  /// The Review / Skip press of ENSAssignRecordsSheet.tsx:314-334.
  private func continueToConfirm() {
    error = nil
    if fieldsAreValid {
      setReverseRecord = app.account?.ens?.lowercased() != fullName.lowercased() && (records.values.contains { !$0.isEmpty } || editing)
      confirmation = editing ? .editing : .details
      page = .confirm
    }
  }

  @ViewBuilder private var confirmContent: some View {
    switch confirmation {
    case .details:
      VStack(spacing: 30) {
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        RText("🧠 " + L.t("profiles.confirm.suggestion"), .deprecated14, weight: .bold, token: .secondary60)
        HStack {
          RText(L.t("profiles.confirm.registration_duration"), .deprecated16, weight: .bold, token: .secondary80)
          Spacer()
          ENSDurationButton(years: $years, increment: false)
          RText(years == 1 ? L.t("profiles.confirm.duration_singular") : L.t("profiles.confirm.duration_plural", ["content": String(years)]), .deprecated16, weight: .bold)
          ENSDurationButton(years: $years, increment: true)
        }
        reviewCostRow("profiles.confirm.registration_cost", value: fiat(price))
        reviewCostRow("profiles.confirm.estimated_fees", value: fiat(estimatedFee))
        reviewCostRow("profiles.confirm.estimated_total_eth", value: price.flatMap { price in estimatedFee.map { "\(eth(price + $0)) ETH" } })
        reviewCostRow("profiles.confirm.estimated_total", value: price.flatMap { price in estimatedFee.flatMap { fiat(price + $0) } }, emphasized: true)
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      }.padding(.top, 30)
    case .renew:
      renewalContent
    case .committing:
      VStack(spacing: 34) {
        registrationStepIndicator(1)
        ENSCommitHourglass(accent: accent)
        VStack(spacing: 19) {
          RText(L.t("profiles.confirm.transaction_pending"), .heading22, weight: .heavy, align: .center)
          RText(L.t("profiles.confirm.transaction_pending_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
        }
      }.padding(.top, 24)
    case .registering, .renewing, .settingRecords, .settingPrimary:
      VStack(spacing: 24) {
        ProgressView()
        RText(L.t("profiles.confirm.transaction_pending"), .heading22, weight: .heavy, align: .center)
        RText(L.t("profiles.confirm.transaction_pending_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
      }.padding(.top, 90)
    case .waiting:
      let seconds = max(0, 60 - Int(waitingClock.timeIntervalSince(waitingSince ?? waitingClock)))
      VStack(spacing: 34) {
          registrationStepIndicator(2)
          if seconds == 0 {
            // LargeCountdownClock.tsx:131-135 shows the checkmark when the countdown completes.
            CheckmarkAnimation()
          } else {
            ZStack {
              Circle().fill(RadialGradient(colors: [.clear, accent.opacity(0.06)], center: .center, startRadius: 0, endRadius: 51))
                .frame(width: 102, height: 102)
              Circle().trim(from: 0, to: CGFloat(seconds) / 60)
                .stroke(accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90)).frame(width: 120, height: 120)
              RText(String(seconds), RainbowType(size: 50, lineHeight: 57, tracking: 0, weight: .heavy), token: .primary)
                .monospacedDigit()
            }.frame(width: 132, height: 132)
          }
          VStack(spacing: 19) {
            RText(L.t("profiles.confirm.wait_one_minute"), .heading22, weight: .heavy)
            RText(L.t("profiles.confirm.wait_one_minute_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
          }
      }.padding(.top, 24)
        .task(id: "\(waitingSince?.timeIntervalSinceReferenceDate ?? 0)|\(scenePhase)") {
          while !Task.isCancelled {
            waitingClock = Date()
            guard let waitingSince, waitingClock.timeIntervalSince(waitingSince) < 60, scenePhase == .active else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
          }
        }
    case .primary where primaryNameToSet != nil:
      EmptyView()
    case .register, .records, .primary:
      VStack(spacing: 24) {
        if confirmation == .register { registrationStepIndicator(3) }
        RText(L.t("profiles.confirm.last_step") + " 💈", .heading22, weight: .heavy)
        RText(L.t("profiles.confirm.last_step_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
        if confirmation == .register {
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          reverseRecordControl
        }
      }.padding(.top, 90)
    case .editing:
      VStack(spacing: 24) {
        if app.account?.ens?.lowercased() != fullName.lowercased() {
          reverseRecordControl
        }
      }.padding(.top, 30)
    case .complete:
      RText("Registration complete", .heading22, weight: .heavy).padding(.top, 90)
    }
  }

  private var renewalContent: some View {
    VStack(spacing: 30) {
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      HStack {
        RText(L.t("profiles.confirm.extend_by"), .deprecated16, weight: .heavy, token: .primary)
        Spacer()
        ENSDurationButton(years: $years, increment: false)
        RText(years == 1 ? L.t("profiles.confirm.duration_singular") : L.t("profiles.confirm.duration_plural", ["content": String(years)]), .deprecated16, weight: .heavy)
        ENSDurationButton(years: $years, increment: true)
      }
      reviewCostRow("profiles.confirm.new_expiration_date", value: renewExpiry.map {
        $0.addingTimeInterval(TimeInterval(years * yearSeconds)).formatted(.dateTime.month(.abbreviated).day().year())
      } ?? "—")
      reviewCostRow("profiles.confirm.registration_cost", value: fiat(price))
      reviewCostRow("profiles.confirm.estimated_fees", value: fiat(estimatedFee))
      reviewCostRow("profiles.confirm.estimated_total", value: price.flatMap { price in estimatedFee.flatMap { fiat(price + $0) } }, emphasized: true)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
    }.padding(.top, 30)
  }

  private var reverseRecordControl: some View {
    HStack(spacing: 4) {
      RText(L.t("profiles.confirm.set_ens_name"), .deprecated16, weight: .bold, token: .secondary80)
      Button { explain = .ensPrimaryName } label: {
        RText("􀅵", .deprecated16, weight: .bold, token: .secondary30)
      }
      Spacer()
      Toggle(L.t("profiles.confirm.set_ens_name"), isOn: $setReverseRecord)
        .labelsHidden()
        .tint(accent)
        .disabled(!validGas || !sufficientGas)
    }
  }

  private var stepTitle: String {
    if renewName != nil { return L.t("profiles.confirm.extend_registration") }
    if primaryNameToSet != nil { return L.t("profiles.confirm.set_name_registration") }
    return switch confirmation {
    case .details: L.t("profiles.confirm.registration_details")
    case .editing: L.t("profiles.confirm.confirm_updates")
    case .committing: L.t("profiles.confirm.requesting_register")
    case .waiting: L.t("profiles.confirm.reserving_name")
    default: L.t("profiles.confirm.confirm_registration")
    }
  }

  private var fullName: String {
    if let primaryNameToSet { return primaryNameToSet }
    if let renewName { return renewName }
    if let editName { return editName }
    let label = query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ".eth", with: "")
    return label + ".eth"
  }

  private func recordBinding(_ field: ENSRecordField) -> Binding<String> {
    Binding(get: { records[field.key] ?? "" }, set: { records[field.key] = String($0.prefix(field.limit)) })
  }

  private var fieldsAreValid: Bool {
    ENSRecordField.all.allSatisfy { field in
      !selected.contains(field.key) || field.validationError(records[field.key] ?? "") == nil
    }
  }

  private func searchIndicator(_ text: String, color: Color, availability: Bool) -> some View {
    RText(text, RainbowType(size: UIScreen.main.bounds.width < 375 ? 18 : 20, lineHeight: UIScreen.main.bounds.width < 375 ? 27 : 24, tracking: 0, weight: .heavy), color: availability ? color : RForeground.secondary80.resolve(mode: inheritedMode ?? (colorScheme == .dark ? .dark : .light)))
      .padding(.horizontal, 15).frame(height: 40)
      // src/features/ens/components/registration/SearchResultGradientIndicator.tsx:45-49.
      .background(LinearGradient(colors: [color.reinterpretedAsSRGB().opacity(0), color.reinterpretedAsSRGB().opacity(0.06)], startPoint: .bottomLeading, endPoint: .topTrailing), in: Capsule())
  }

  private func fiat(_ wei: Decimal?) -> String? {
    guard let wei, let nativePrice = app.assetStore.nativeAssetPrice() else { return nil }
    return AmountFormatting.nativeDisplay(wei / Decimal(string: "1000000000000000000")! * Decimal(nativePrice), currency: currency)
  }

  private func reviewCostRow(_ key: String, value: String?, emphasized: Bool = false) -> some View {
    HStack {
      RText(L.t(key), .deprecated16, weight: emphasized ? .heavy : .bold, token: emphasized ? .primary : .secondary80)
      Spacer()
      if let value {
        RText(value, .deprecated16, weight: emphasized ? .heavy : .bold, token: emphasized ? .primary : .secondary80)
      } else {
        Skeleton { RoundedRectangle(cornerRadius: 4) }.frame(width: 72, height: 16)
      }
    }
  }

  private func registrationStepIndicator(_ step: Int) -> some View {
    TimelineView(.animation(paused: scenePhase != .active)) { timeline in
      let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3)
      let opacity = phase < 1 ? phase : phase < 2 ? 1 : 3 - phase
      let offset = phase < 1 ? -phase : phase < 2 ? -1.0 : phase - 3
      HStack(spacing: 9) {
        ForEach(1...3, id: \.self) { index in
          GeometryReader { geometry in
            Capsule().fill(accent.opacity(0.15))
              .overlay(alignment: .leading) {
                if index < step {
                  Capsule().fill(accent)
                } else if index == step {
                  Capsule().fill(accent)
                    .opacity(opacity)
                    .offset(x: geometry.size.width * CGFloat(offset))
                }
              }
              .clipShape(Capsule())
              .animation(.easeOut(duration: 0.3), value: step)
          }.frame(height: 4)
        }
      }.padding(10)
    }
  }

  private func action(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      RText(title, .body17Semibold, weight: .heavy, token: .label, align: .center)
        .frame(maxWidth: .infinity).frame(height: 52).background(color, in: RoundedRectangle(cornerRadius: 18))
    }.buttonStyle(.pressAnimation())
  }

  private func hold(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    ENSAuthorizeButton(title: title, color: accent, disabled: disabled,
                       showIcon: title != L.t("profiles.confirm.insufficient_eth"),
                       isHardwareWallet: app.account?.ledgerDeviceID != nil, action: action)
  }

  private func imageURL(_ value: String?) -> URL? {
    guard let value else { return nil }
    if value.hasPrefix("ipfs://") { return URL(string: "https://cloudflare-ipfs.com/ipfs/" + value.dropFirst(7)) }
    if value.hasPrefix("ipns://") { return URL(string: "https://cloudflare-ipfs.com/ipns/" + value.dropFirst(7)) }
    guard let url = URL(string: value), ["https", "http"].contains(url.scheme ?? "") else { return nil }
    return url
  }

  private func eth(_ wei: Decimal) -> String {
    AmountFormatting.plainString(wei / Decimal(string: "1000000000000000000")!)
  }

  private func loadPrice() async {
    guard page == .confirm, confirmation == .details || confirmation == .renew else { return }
    price = nil
    do {
      price = try await service.rentPrice(fullName, duration: years * yearSeconds)
    } catch is CancellationError { return }
    catch { self.error = error.localizedDescription }
  }

  private func renew() async {
    guard let owner = app.account?.address else { return }
    confirmation = .renewing
    error = nil
    do {
      _ = try await service.renew(name: fullName, owner: owner, duration: years * yearSeconds)
      app.nftRefreshRequest += 1
      dismiss()
    } catch {
      self.error = error.localizedDescription
      confirmation = .renew
    }
  }

  private func loadOwnedNames() async {
    guard let address = app.account?.address else { ownedNames = []; return }
    ownedNames = nil
    ownedNamesError = nil
    do { ownedNames = try await ENSOwnedNames().fetch(address: address) }
    catch { ownedNamesError = error.localizedDescription }
  }

  private func startNewName() {
    editing = false
    commitment = nil
    query = ""
    records = [:]
    initialRecords = [:]
    nftPreviews = [:]
    uploading = []
    selected = ["name", "description", "url", "com.twitter"]
    years = 1
    price = nil
    estimatedFee = nil
    setReverseRecord = false
    confirmation = .details
    page = .search
  }

  private func beginEdit(_ name: String) async {
    ownedNamesError = nil
    // useENSRegistrationForm.ts:54 isLoading: in edit mode the assign sheet is already shown, with skeleton
    // avatar/cover/fields (RegistrationAvatar.tsx:132, RegistrationCover.tsx:121, TextRecordsForm.tsx:54),
    // until the current records arrive.
    let previous = (editing: editing, query: query, page: page)
    editing = true
    commitment = nil
    query = name.replacingOccurrences(of: ".eth", with: "")
    nftPreviews = [:]
    uploading = []
    recordsLoading = true
    page = .assign
    do {
      let fetched = try await ENSRecordsService.profileRecords(name: name, textKeys: ENSRecordField.editorTextKeys)
      initialRecords = fetched
      let migrated = ENSRecordsService.migratedEditRecords(fetched)
      records = migrated
      let fields = Set(ENSRecordField.all.filter { migrated[$0.key] != nil }.map(\.key))
      selected = fields.isEmpty ? ["name", "description", "url", "com.twitter"] : fields
      recordsLoading = false
    } catch {
      recordsLoading = false
      editing = previous.editing
      query = previous.query
      page = previous.page
      ownedNamesError = error.localizedDescription
      return
    }
    await resolveNFTImagePreviews()
  }

  /// useENSRegistrationImage.ts:21-26: an NFT image record previews through its resolved image.
  private func resolveNFTImagePreviews() async {
    let resolver = EnsResolver(rpc: TransferNetwork.mainnet.rpc)
    for key in ["avatar", "header"] {
      guard let value = records[key], ENSNFTRecord.isRecord(value), nftPreviews[key] == nil,
            let url = try? await resolver.imageURL(record: value), records[key] == value else { continue }
      nftPreviews[key] = url
    }
  }

  private func saveEdits() async {
    confirmation = .settingRecords
    error = nil
    let changes = changedRecords
    do {
      let nonce = try await TransferNetwork.mainnet.rpc.nonce(address: WalletService.shared.ethereumAddress())
      _ = try await service.setRecords(name: fullName, records: changes, waitForReceipts: false, nonce: nonce)
      if setReverseRecord { await writePrimary(nonce: changes.isEmpty ? nonce : nonce + 1) }
      else { confirmation = .complete }
    } catch { self.error = error.localizedDescription; confirmation = .editing }
  }

  private func writePrimary(nonce: Int? = nil, afterRegistration: Bool = false) async {
    confirmation = .settingPrimary
    error = nil
    do {
      if primaryNameToSet != nil {
        _ = try await service.setPrimaryName(fullName, waitForReceipts: false, nonce: nonce)
        onPrimarySet?()
        dismiss()
        return
      }
      _ = try await service.setPrimaryName(fullName, waitForReceipts: false, nonce: nonce)
      confirmation = .complete
    } catch {
      if afterRegistration { confirmation = .complete }
      else { self.error = error.localizedDescription; confirmation = .primary }
    }
  }

  private func refreshPending() {
    do {
      let address = app.account?.address.lowercased()
      pending = try service.pendingCommitments()
        .filter { $0.owner.lowercased() == address && $0.commitTransactionHash != nil && $0.registerTransactionHash == nil }
        .sorted { ($0.commitConfirmedAt ?? .distantPast) < ($1.commitConfirmedAt ?? .distantPast) }
    } catch { self.error = error.localizedDescription }
  }

  private func resume(_ item: ENSCommitment) async {
    commitment = item
    waitingSince = nil
    setReverseRecord = item.reverseRecord ?? false
    query = item.name.replacingOccurrences(of: ".eth", with: "")
    records = item.records
    nftPreviews = [:]
    // The same resolver as edit mode previews NFT-record avatars of a pending registration.
    Task { await resolveNFTImagePreviews() }
    years = max(1, item.duration / yearSeconds)
    page = .confirm
    confirmation = .committing
    error = nil
    do {
      if let hash = item.registerTransactionHash {
        while !Task.isCancelled {
          let replacement = item.registerTransactionNonce.flatMap { nonce in
            PendingSendStore.forAddress(item.owner).first { $0.chainID == TransferNetwork.mainnet.chainID && $0.nonce == nonce }
          }
          let originalReceipt = try await TransferNetwork.mainnet.rpc.transactionReceipt(hash: hash)
          let replacementReceipt: TransactionReceipt?
          if let replacement, replacement.hash != hash {
            replacementReceipt = try await TransferNetwork.mainnet.rpc.transactionReceipt(hash: replacement.hash)
          } else { replacementReceipt = nil }
          if let receipt = originalReceipt ?? replacementReceipt {
            if !receipt.status { await watchCommitment(item); return }
            break
          }
          let trackedHash = replacement?.hash ?? hash
          if !(try await TransferNetwork.mainnet.rpc.transactionExists(hash: trackedHash)) {
            await watchCommitment(item)
            return
          }
          confirmation = .registering
          // RN useENSRegistrationStepHandler.tsx:123-131 polls pending confirmations.
          try await Task.sleep(for: .seconds(1))
        }
        if Task.isCancelled { return }
      }
      guard let node = EnsResolver.namehash(item.name) else { throw ENSRegistrationError.invalidName }
      let result = try await TransferNetwork.mainnet.rpc.ethCall(to: ENSRecordsService.registry, data: "0x02571be3" + node.dropFirst(2))
      guard result.hasPrefix("0x"), result.count == 66 else { throw ENSRegistrationError.invalidResponse }
      let registeredOwner = "0x" + result.suffix(40)
      if registeredOwner.lowercased() == item.owner.lowercased() {
        if item.records.isEmpty {
          if setReverseRecord {
            confirmation = .primary
          } else {
            try service.discard(item)
            confirmation = .complete
          }
        } else if item.recordsApplied == true {
          if setReverseRecord { confirmation = .primary }
          else {
            try service.discard(item)
            confirmation = .complete
          }
        } else {
          confirmation = .records
        }
      } else {
        await watchCommitment(item)
      }
    } catch {
      self.error = error.localizedDescription
      confirmation = .committing
    }
  }

  private func begin() async {
    guard let owner = app.account?.address else { return }
    confirmation = .committing
    error = nil
    do {
      let values = records.filter { !$0.value.isEmpty }
      commitment = try await service.commit(name: fullName, owner: owner, duration: years * yearSeconds, records: values)
      if let current = commitment { commitment = try service.updateFlowState(current, reverseRecord: setReverseRecord) }
      if let commitment { await watchCommitment(commitment) }
      refreshPending()
    } catch {
      self.error = error.localizedDescription
      confirmation = .details
      refreshPending()
    }
  }

  private func watchCommitment(_ item: ENSCommitment) async {
    var wasWaiting = false
    do {
      try await service.waitForCommitment(item) { confirmedAt, ready in
        if let confirmedAt {
          waitingSince = confirmedAt
          if commitment?.commitConfirmedAt != confirmedAt {
            commitment = try service.rememberConfirmation(commitment ?? item, at: confirmedAt)
          }
          if !ready {
            wasWaiting = true
            confirmation = .waiting
          } else if !wasWaiting {
            confirmation = .register
          }
        } else {
          confirmation = .committing
        }
      }
      if wasWaiting {
        // LargeCountdownClock.tsx:32-37 keeps the completed check visible for 1500 ms.
        let remaining = max(0, 61.5 - Date().timeIntervalSince(waitingSince ?? .now))
        try await Task.sleep(for: .seconds(remaining))
        confirmation = .register
      }
    } catch is CancellationError {
      return
    } catch {
      self.error = error.localizedDescription
    }
  }


  private func register() async {
    guard let commitment else { return }
    confirmation = .registering
    error = nil
    do {
      var submittedNonce: Int?
      _ = try await service.register(commitment, waitForReceipts: false) { submittedNonce = $0 }
      guard let nonce = submittedNonce else { throw ENSRegistrationError.invalidResponse }
      if commitment.records.isEmpty {
        if setReverseRecord { await writePrimary(nonce: nonce + 1, afterRegistration: true) }
        else { confirmation = .complete }
      } else {
        confirmation = .records
        await writeRecords(nonce: nonce + 1, afterRegistration: true)
      }
    } catch { self.error = error.localizedDescription; confirmation = .register }
  }

  private func writeRecords(nonce: Int? = nil, afterRegistration: Bool = false) async {
    guard let commitment else { return }
    confirmation = .settingRecords
    error = nil
    do {
      let recordsNonce: Int
      if let nonce { recordsNonce = nonce }
      else { recordsNonce = try await TransferNetwork.mainnet.rpc.nonce(address: commitment.owner) }
      _ = try await service.setRecords(name: commitment.name, records: commitment.records,
                                       waitForReceipts: false, nonce: recordsNonce, afterRegistration: afterRegistration)
      self.commitment = try service.updateFlowState(commitment, recordsApplied: true)
      if setReverseRecord { await writePrimary(nonce: recordsNonce + 1, afterRegistration: afterRegistration) }
      else { confirmation = .complete }
    } catch {
      if afterRegistration {
        if setReverseRecord, let nonce { await writePrimary(nonce: nonce + 1, afterRegistration: true) }
        else { confirmation = .complete }
      } else {
        self.error = error.localizedDescription
        confirmation = .records
      }
    }
  }
}

private struct ENSAuthorizeButton: View {
  let title: String
  let color: Color
  let disabled: Bool
  let showIcon: Bool
  let isHardwareWallet: Bool
  let action: () -> Void
  @Environment(\.scenePhase) private var scenePhase
  @State private var biometry: Biometry = .none
  @State private var progress: CGFloat = 0
  @State private var pressing = false

  private enum Biometry {
    case none, face, touch, passcode

    var allowsTap: Bool { self == .touch || self == .passcode }
    var symbol: String? {
      switch self {
      case .face: "􀎽"
      case .touch: "􀟒"
      case .passcode: "􀒲"
      case .none: nil
      }
    }
  }

  private var label: String {
    biometry.allowsTap ? title.replacingOccurrences(of: L.t("button.hold_to_authorize.hold_keyword"),
                                                    with: L.t("button.hold_to_authorize.tap_keyword")) : title
  }

  var body: some View {
    ZStack(alignment: .leading) {
      RoundedRectangle(cornerRadius: 18).fill(color.opacity(disabled ? 0.35 : 1))
      if !disabled {
        Circle().trim(from: 0, to: progress)
          .stroke(RColor.label, style: StrokeStyle(lineWidth: 3, lineCap: .round))
          .frame(width: 31, height: 31)
          .rotationEffect(.degrees(-90))
          .padding(.leading, 15)
          .opacity(Double(min(1, progress * 4)))
      }
      HStack(spacing: 8) {
        if showIcon {
          if isHardwareWallet {
            ENSLedgerIcon().stroke(RColor.label, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
              .frame(width: 21, height: 20)
          } else if let symbol = biometry.symbol {
            RText(symbol, .body17Semibold, weight: .heavy, token: .label)
          }
        }
        RText(label, .body17Semibold, weight: .heavy, token: .label, align: .center)
      }
      .frame(maxWidth: .infinity)
    }
    .frame(height: 52)
    .scaleEffect(pressing ? 0.97 : 1)
    .contentShape(Rectangle())
    .onTapGesture {
      if disabled {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
      } else if biometry.allowsTap {
        action()
      }
    }
    .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 30, pressing: { down in
      guard !disabled, !biometry.allowsTap else { return }
      withAnimation(.linear(duration: down ? 0.5 : 0.15)) {
        pressing = down
        progress = down ? 1 : 0
      }
    }, perform: {
      guard !disabled, !biometry.allowsTap else { return }
      UINotificationFeedbackGenerator().notificationOccurred(.success)
      action()
    })
    .accessibilityAddTraits(.isButton)
    .accessibilityLabel(label)
    .accessibilityAction {
      if disabled { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
      else { action() }
    }
    .onAppear { updateBiometry() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { updateBiometry() }
    }
  }

  private func updateBiometry() {
    let context = LAContext()
    if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
      switch context.biometryType {
      case .faceID: biometry = .face
      case .touchID: biometry = .touch
      default: biometry = .none
      }
    } else {
      biometry = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) ? .passcode : .none
    }
  }
}

private struct ENSLedgerIcon: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let x = rect.width / 21
    let y = rect.height / 20
    let corners: [(CGFloat, CGFloat)] = [(1, 1), (-1, 1), (1, -1), (-1, -1)]
    for (sx, sy) in corners {
      let originX: CGFloat = sx > 0 ? 1.9 : 19.1
      let originY: CGFloat = sy > 0 ? 1.4 : 18.6
      path.move(to: CGPoint(x: originX * x, y: (originY + sy * 3.5) * y))
      path.addLine(to: CGPoint(x: originX * x, y: (originY + sy * 2.1) * y))
      path.addQuadCurve(to: CGPoint(x: (originX + sx * 2.1) * x, y: originY * y),
                        control: CGPoint(x: originX * x, y: originY * y))
      path.addLine(to: CGPoint(x: (originX + sx * 4.5) * x, y: originY * y))
    }
    path.move(to: CGPoint(x: 9 * x, y: 7 * y))
    path.addLine(to: CGPoint(x: 9 * x, y: 13 * y))
    path.addLine(to: CGPoint(x: 12.4 * x, y: 13 * y))
    return path
  }
}

private struct ENSDurationButton: View {
  @Binding var years: Int
  let increment: Bool
  @State private var repeatTask: Task<Void, Never>?
  @State private var repeated = false

  private var disabled: Bool { increment ? years >= 99 : years <= 1 }

  var body: some View {
    Button {
      if !repeated { step() }
      repeated = false
    } label: {
      RText(increment ? "􀁍" : "􀁏", .deprecated16, weight: .heavy, token: disabled ? .secondary20 : .action)
    }
    .disabled(disabled)
    .simultaneousGesture(DragGesture(minimumDistance: 0)
      .onChanged { _ in
        guard repeatTask == nil, !disabled else { return }
        repeated = false
        repeatTask = Task { @MainActor in
          do {
            // RN RegistrationReviewRows.tsx:11-12 uses a 200ms hold and 69ms repeat.
            try await Task.sleep(for: .milliseconds(200))
            while !Task.isCancelled {
              try await Task.sleep(for: .milliseconds(69))
              repeated = true
              step()
              if disabled { break }
            }
          } catch {}
        }
      }
      .onEnded { _ in repeatTask?.cancel(); repeatTask = nil })
    .onChange(of: disabled) { _, value in
      if value { repeatTask?.cancel(); repeatTask = nil }
    }
    .onDisappear { repeatTask?.cancel(); repeatTask = nil }
  }

  private func step() {
    years = min(99, max(1, years + (increment ? 1 : -1)))
  }
}

private struct ENSPendingAvatar: View {
  let record: String
  @State private var url: URL?

  var body: some View {
    Group {
      if let url { ENSAvatarCircle(url: url, size: 30) }
    }
    .task(id: record) {
      url = nil
      url = try? await EnsResolver(rpc: TransferNetwork.mainnet.rpc).imageURL(record: record)
    }
  }
}

private struct ENSPreview: Identifiable {
  let name: String
  var id: String { name }
}
