// Port of src/features/ens/navigation/RegisterENSNavigator.tsx
// RegisterENSNavigator
// +-- intro: top 19; headings 34/41 gap 17; marquee 100 (90 small)
// |   +-- info rows: icon 42, gap 13, row gap 36 (24 small); action inset 19
// +-- search: top 19 + 28, headings gap 16, ENSSearchInput top 37, height 64, inset 19
// +-- assign: ENSRegistrationCover 126, ENSRegistrationAvatar 70 overlaps 19 (Stack 19, Bleed 38), inset 19, section gap 30
// |   +-- bottom actions: body background, ENSBottomActionsShadow, ENSHideKeyboardButton above the keyboard
// +-- confirm: height 600, top 19, avatar 60 (shadow 15px light), title 26/30, label 16/22, inset 30, 3 steps
// All pages sit on the body background (ENSIntroSheet.tsx:159, ENSSearchSheet.tsx:88, ENSAssignRecordsSheet.tsx:143, ENSConfirmRegisterSheet.tsx:325)
import SwiftUI

struct RegisterENSFlow: View {
  var initialName: String? = nil
  private var editName: String? = nil
  private var primaryNameToSet: String? = nil
  private var externalAvatarURL: URL? = nil
  private var initialFocusKey: String? = nil
  private var onPrimarySet: (() -> Void)? = nil

  init(initialName: String? = nil) {
    self.initialName = initialName
  }

  init(editing name: String, focus key: String? = nil) {
    self.editName = name
    self.initialFocusKey = key
  }

  init(settingPrimary name: String, avatarURL: URL?, onComplete: @escaping () -> Void) {
    self.primaryNameToSet = name
    self.externalAvatarURL = avatarURL
    self.onPrimarySet = onComplete
  }
  @Environment(AppModel.self) private var app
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
  @State private var editing = false
  @State private var initialRecords: [String: String] = [:]
  @State private var setReverseRecord = false
  @State private var estimatedFee: Decimal?
  @State private var sufficientPrimaryFee = false
  @State private var previewName: String?
  @State private var pending: [ENSCommitment] = []
  @State private var years = 1
  @State private var price: Decimal?
  @State private var expirationDate: Date?
  @State private var registrationDate: Date?
  @State private var confirmation: Confirmation = .details
  @State private var commitment: ENSCommitment?
  @State private var waitingSince: Date?
  @State private var error: String?
  @State private var recordsLoading = false
  @State private var uploading: Set<String> = []
  @State private var nftPreviews: [String: URL] = [:]
  @State private var nftStore = NFTStore()
  @State private var avatarAccent: Color?
  @State private var hasSeenExplainSheet = ENSProfilePreferences.seenOnchainDisclaimer
  @State private var explain: ExplainType?
  @FocusState private var focusedField: String?

  private let service = ENSRegistration()
  private let yearSeconds = 31_536_000
  private let defaultAccent = Color(hex: 0x735CFF)
  private var accent: Color { avatarAccent ?? defaultAccent }

  private enum Page { case intro, search, assign, confirm }
  private enum SearchState { case idle, loading, available, pending(ENSCommitment), taken, failed(String) }
  private enum Confirmation { case details, editing, committing, waiting, register, registering, records, settingRecords, primary, settingPrimary, complete }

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
      if editName == nil, primaryNameToSet == nil, let initialName, query.isEmpty { query = initialName.replacingOccurrences(of: ".eth", with: ""); page = .search }
      refreshPending()
    }
    .onChange(of: selected) { oldValue, newValue in
      for key in oldValue.subtracting(newValue) { records.removeValue(forKey: key) }
    }
    .onChange(of: setReverseRecord) { _, value in
      if let commitment { UserDefaults.standard.set(value, forKey: reversePreferenceKey(commitment)) }
    }
    .task(id: app.account?.address) {
      if let editName {
        await beginEdit(editName)
        if let initialFocusKey { selected.insert(initialFocusKey); focusedField = initialFocusKey }
      } else if primaryNameToSet == nil { await loadOwnedNames() }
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
      ENSAdditionalRecordsSheet(selected: $selected)
        .rainbowAccentColor(accent)
        .presentationDetents([.height(322)])
    }
    .sheet(item: Binding(get: { previewName.map(ENSPreview.init) }, set: { previewName = $0?.name })) { item in
      ProfileSheet(addressOrName: item.name, isPreview: true)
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
            action(ownedNames.count == 1 ? L.t("profiles.intro.use_name", ["name": ownedNames[0]]) : L.t("profiles.intro.use_existing_name"), color: RColor.Legacy.appleBlue) {
              if ownedNames.count == 1 { Task { await beginEdit(ownedNames[0]) } }
              else { showSelectName = true }
            }.padding(.horizontal, 19)
            action(L.t("profiles.intro.search_new_name"), color: RColor.fill) { startNewName() }
              .padding(.horizontal, 19).padding(.top, 12).padding(.bottom, 15)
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
        action(L.t("profiles.search.continue"), color: RColor.Legacy.green) { page = .assign }
          .accessibilityIdentifier("ens-search-continue")
      case .pending(let item):
        action(L.t("profiles.search.finish"), color: accent) { Task { await resume(item) } }
          .accessibilityIdentifier("ens-search-continue")
      case .taken:
        Button { query = "" } label: {
          RText(L.t("profiles.search.clear"), .title20, weight: .heavy, token: .secondary80)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(RForeground.secondary06.resolve(mode: inheritedMode ?? (colorScheme == .dark ? .dark : .light)), in: Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.9))
      default: EmptyView()
      }
      action(L.t("profiles.create.back"), color: RColor.fill) { page = .intro }.padding(.top, 10)
    }
    .padding(.horizontal, 19).padding(.bottom, 19)
    .task(id: query) { await searchName() }
    .accessibilityIdentifier("ens-search-sheet")
  }

  /// SearchInput `selectionColor` (ENSSearchSheet.tsx:111): green when available, yellowOrange when registered, else appleBlue.
  private var searchSelectionColor: Color {
    switch search { case .available: RColor.Legacy.green; case .taken: Color(hex: 0xFFC400); default: RColor.Legacy.appleBlue }
  }

  /// SearchInput `state` (ENSSearchSheet.tsx:61-64): success when available, warning when registered.
  private var searchInputState: ENSSearchInputState? {
    switch search { case .available: .success; case .taken: .warning; default: nil }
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
        VStack(spacing: 10) {
          ForEach(pending) { item in
            Button(L.t("profiles.pending_registrations.finish") + " " + item.name) { Task { await resume(item) } }.rainbowForeground(.action)
          }
        }.padding(.top, 20)
      }
    case .loading: EmptyView()
    case .available:
      HStack {
        RText(L.t("profiles.search.available"), .deprecated16, weight: .bold, color: RColor.Legacy.green)
        Spacer()
        if let price, let nativePrice = app.nativeAssetPrice() {
          RText(L.t("profiles.search.price", ["content": AmountFormatting.nativeDisplay(price / Decimal(string: "1000000000000000000")! * Decimal(nativePrice))]), .deprecated16, weight: .bold, token: .secondary80)
            .accessibilityIdentifier("ens-registration-price")
        }
      }.padding(.top, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.top, 19)
      if let price, let estimatedFee, let nativePrice = app.nativeAssetPrice() {
        RText(L.t("profiles.search.estimated_total_cost_1") + " " + AmountFormatting.nativeDisplay((price + estimatedFee) / Decimal(string: "1000000000000000000")! * Decimal(nativePrice)) + " " + L.t("profiles.search.estimated_total_cost_2"), .deprecated16, weight: .bold, token: .secondary60)
          .accessibilityIdentifier("ens-registration-fees")
          .padding(.top, 19)
      } else {
        RText(L.t("profiles.search.loading_fees"), .deprecated16, weight: .bold, token: .secondary60).padding(.top, 19)
      }
    case .pending:
      RText(L.t("profiles.search.already_registering_name"), .deprecated16, weight: .bold, token: .secondary60).padding(.top, 30)
    case .taken:
      HStack {
        RText(L.t("profiles.search.taken"), .deprecated16, weight: .bold, color: .orange50)
        Spacer()
        if let expirationDate {
          RText(L.t("profiles.search.expiration", ["content": expirationDate.formatted(.dateTime.month(.abbreviated).day().year())]), .deprecated16, weight: .bold, token: .secondary80)
        }
      }.padding(.top, 30)
      if let registrationDate {
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.top, 19)
        RText(L.t("profiles.search.registered_on", ["content": registrationDate.formatted(.dateTime.month(.wide).day().year())]), .deprecated16, weight: .bold, token: .secondary60).padding(.top, 19)
      }
    case .failed(let message):
      RText(message, .caption13, color: RColor.negative).padding(.top, 20)
    }
  }

  private func searchName() async {
    search = .idle
    price = nil
    estimatedFee = nil
    expirationDate = nil
    registrationDate = nil
    let name = query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ".eth", with: "")
    guard name.count >= 3 else { return }
    do {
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
        while !Task.isCancelled {
          if let fee = try? await service.estimatedNetworkFee(name: name, owner: owner, records: [:], setReverseRecord: false) {
            try Task.checkCancellation()
            estimatedFee = fee
          }
          try await Task.sleep(for: .seconds(5))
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
                  TextField(field.placeholder, text: recordBinding(field), axis: field.key == "description" ? .vertical : .horizontal)
                    .font(.custom(RainbowWeight.medium.rawValue, size: 16)).autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($focusedField, equals: field.key)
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
      }
      // HideKeyboardButton: Inset bottom/right 19 above the keyboard (ENSAssignRecordsSheet.tsx:275-281).
      .overlay(alignment: .bottomTrailing) { ENSHideKeyboardButton().padding(.trailing, 19).padding(.bottom, 19) }
      // Bottom actions stay hidden until the edit-mode records exist (ENSAssignRecordsSheet.tsx:250-256, :275).
      if !recordsLoading {
        VStack(spacing: 19) {
          ENSRecordChips(selected: $selected, showAdditional: $showAdditional)
          HStack(spacing: 12) {
            action(L.t("profiles.create.back"), color: RColor.fill) { page = editing ? .intro : .search }
            // ENSAssignRecordsSheet.tsx:314-334: the skip button is disabled, and the review button replaced by cancel, while `disabled`.
            if !editing && records.values.allSatisfy(\.isEmpty) {
              action(L.t("profiles.create.skip"), color: accent) { continueToConfirm() }
                .disabled(assignActionsDisabled).opacity(assignActionsDisabled ? 0.5 : 1)
            } else if assignActionsDisabled {
              action(L.t("profiles.create.cancel"), color: RColor.fill) { if editName != nil { dismiss() } else { page = .intro } }
            } else {
              action(L.t("profiles.create.review"), color: accent) { continueToConfirm() }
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
        hold(L.t("profiles.confirm.hold_to_begin"), disabled: app.account == nil || app.account?.isReadOnly == true || price == nil) { Task { await begin() } }
      case .editing:
        hold(L.t("profiles.confirm.hold_to_confirm"), disabled: app.account == nil || app.account?.isReadOnly == true) { Task { await saveEdits() } }
      case .register:
        hold(L.t("profiles.confirm.hold_to_register")) { Task { await register() } }
      case .records:
        hold(L.t("profiles.confirm.hold_to_confirm")) { Task { await writeRecords() } }
      case .primary:
        hold(L.t("profiles.confirm.hold_to_confirm"), disabled: primaryNameToSet != nil && !sufficientPrimaryFee) { Task { await writePrimary() } }
          .accessibilityIdentifier("ens-transaction-action-SET_NAME")
        if primaryNameToSet != nil {
          if let estimatedFee { RText("\(eth(estimatedFee)) ETH", .caption13, token: .secondary60).padding(.top, 10) }
          else { ProgressView().padding(.top, 10) }
        }
      case .complete:
        action(L.t("button.done"), color: accent) { dismiss() }
      default: EmptyView()
      }
      if confirmation == .details || confirmation == .editing { action(L.t("profiles.create.back"), color: RColor.fill) { page = .assign }.padding(.top, 10) }
    }
    .padding(.top, 19).padding(.horizontal, 19).padding(.bottom, 30)
    .task(id: years) { await loadPrice() }
    .task {
      guard let name = primaryNameToSet, let owner = app.account?.address else { return }
      do {
        let estimate = try await service.estimatePrimaryNameFee(name: name, owner: owner)
        estimatedFee = estimate.fee
        sufficientPrimaryFee = estimate.sufficient
      } catch { self.error = error.localizedDescription }
    }
    .task(id: waitingSince) {
      guard let waitingSince else { return }
      let remaining = max(0, 60 - Date().timeIntervalSince(waitingSince))
      try? await Task.sleep(for: .seconds(remaining))
      if !Task.isCancelled && confirmation == .waiting { confirmation = .register }
    }
    .accessibilityIdentifier("ens-confirm-register-sheet")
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

  private var hasChanges: Bool {
    records.contains { initialRecords[$0.key] != $0.value } || initialRecords.keys.contains { records[$0] == nil }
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
          Button { years = max(1, years - 1) } label: {
            RText("􀁏", .deprecated16, weight: .heavy, token: years == 1 ? .secondary20 : .action)
          }.disabled(years == 1)
          RText(years == 1 ? L.t("profiles.confirm.duration_singular") : L.t("profiles.confirm.duration_plural", ["content": String(years)]), .deprecated16, weight: .bold)
          Button { years = min(99, years + 1) } label: {
            RText("􀁍", .deprecated16, weight: .heavy, token: .action)
          }.disabled(years == 99)
        }
        HStack {
          RText(L.t("profiles.confirm.registration_cost"), .deprecated16, weight: .bold, token: .secondary80)
          Spacer()
          if let price { RText("\(eth(price)) ETH", .deprecated16, weight: .bold) } else { ProgressView() }
        }
        HStack {
          RText(L.t("profiles.confirm.estimated_fees"), .deprecated16, weight: .bold, token: .secondary80)
          Spacer()
          if let estimatedFee { RText("\(eth(estimatedFee)) ETH", .caption13, token: .secondary60) }
          else { RText("Unavailable", .caption13, token: .secondary60) }
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
      }.padding(.top, 30)
    case .committing, .registering, .settingRecords, .settingPrimary:
      VStack(spacing: 24) {
        ProgressView()
        RText(L.t("profiles.confirm.transaction_pending"), .heading22, weight: .heavy, align: .center)
        RText(L.t("profiles.confirm.transaction_pending_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
      }.padding(.top, 90)
    case .waiting:
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let seconds = max(0, 60 - Int(context.date.timeIntervalSince(waitingSince ?? context.date)))
        VStack(spacing: 34) {
          RText("0:\(String(format: "%02d", seconds))", .heading54, weight: .heavy)
          RText(L.t("profiles.confirm.wait_one_minute"), .heading22, weight: .heavy)
          RText(L.t("profiles.confirm.wait_one_minute_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
        }.padding(.top, 60)
      }
    case .primary where primaryNameToSet != nil:
      EmptyView()
    case .register, .records, .primary:
      VStack(spacing: 24) {
        RText(L.t("profiles.confirm.last_step") + " 💈", .heading22, weight: .heavy)
        RText(L.t("profiles.confirm.last_step_description"), .deprecated16, weight: .semibold, token: .secondary60, align: .center)
        if confirmation == .register {
          Toggle(L.t("profiles.confirm.set_ens_name"), isOn: $setReverseRecord).tint(accent)
        }
      }.padding(.top, 90)
    case .editing:
      VStack(spacing: 24) {
        if app.account?.ens?.lowercased() != fullName.lowercased() {
          Toggle(L.t("profiles.confirm.set_ens_name"), isOn: $setReverseRecord).tint(accent)
        }
      }.padding(.top, 30)
    case .complete:
      RText("Registration complete", .heading22, weight: .heavy).padding(.top, 90)
    }
  }

  private var stepTitle: String {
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

  private func action(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      RText(title, .body17Semibold, weight: .heavy, token: .label, align: .center)
        .frame(maxWidth: .infinity).frame(height: 52).background(color, in: RoundedRectangle(cornerRadius: 18))
    }.buttonStyle(.pressAnimation())
  }

  private func hold(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
    RText(title, .body17Semibold, weight: .heavy, token: .label, align: .center)
      .frame(maxWidth: .infinity).frame(height: 52)
      .background(accent.opacity(disabled ? 0.35 : 1), in: RoundedRectangle(cornerRadius: 18))
      .contentShape(Rectangle())
      .onLongPressGesture(minimumDuration: 1) { if !disabled { action() } }
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { if !disabled { action() } }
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
    guard page == .confirm, confirmation == .details else { return }
    price = nil
    do {
      price = try await service.rentPrice(fullName, duration: years * yearSeconds)
      if let owner = app.account?.address {
        while !Task.isCancelled, page == .confirm, confirmation == .details {
          if let fee = try? await service.estimatedNetworkFee(name: fullName, owner: owner, records: records.filter { !$0.value.isEmpty }, setReverseRecord: setReverseRecord) {
            try Task.checkCancellation()
            estimatedFee = fee
          }
          try await Task.sleep(for: .seconds(5))
        }
      }
    } catch is CancellationError { return }
    catch { self.error = error.localizedDescription }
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
    let resolver = EnsResolver(rpc: TransferNetwork.mainnet.rpc)
    var fetched: [String: String] = [:]
    do {
      let keys = ENSRecordField.all.map(\.key).filter { !["BTC", "LTC", "DOGE", "contenthash"].contains($0) } + ["avatar", "header"]
      try await withThrowingTaskGroup(of: (String, String?).self) { group in
        for key in keys { group.addTask { (key, try await resolver.text(forName: name, key: key)) } }
        for key in ["BTC", "LTC", "DOGE"] { group.addTask { (key, try? await resolver.coinAddress(forName: name, key: key)) } }
        group.addTask { ("contenthash", try? await resolver.contenthash(forName: name)) }
        for try await (key, value) in group { fetched[key] = value }
      }
      initialRecords = fetched
      records = fetched
      selected = Set(ENSRecordField.all.filter { fetched[$0.key] != nil }.map(\.key))
        .union(["name", "description", "url", "com.twitter"])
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
    var changes: [String: String] = [:]
    for (key, value) in records where initialRecords[key] != value { changes[key] = value }
    for key in initialRecords.keys where records[key] == nil { changes[key] = "" }
    do {
      _ = try await service.setRecords(name: fullName, records: changes)
      if setReverseRecord { await writePrimary() } else { confirmation = .complete }
    } catch { self.error = error.localizedDescription; confirmation = .editing }
  }

  private func writePrimary() async {
    confirmation = .settingPrimary
    error = nil
    do {
      if primaryNameToSet != nil {
        _ = try await service.setPrimaryName(fullName)
        onPrimarySet?()
        dismiss()
        return
      }
      _ = try await service.setPrimaryName(fullName)
      if let commitment {
        try service.discard(commitment)
        UserDefaults.standard.removeObject(forKey: reversePreferenceKey(commitment))
        UserDefaults.standard.removeObject(forKey: recordsAppliedKey(commitment))
      }
      confirmation = .complete
    } catch { self.error = error.localizedDescription; confirmation = .primary }
  }

  private func refreshPending() {
    do {
      let address = app.account?.address.lowercased()
      pending = try service.pendingCommitments().filter { $0.owner.lowercased() == address }
    } catch { self.error = error.localizedDescription }
  }

  private func resume(_ item: ENSCommitment) async {
    commitment = item
    setReverseRecord = UserDefaults.standard.bool(forKey: reversePreferenceKey(item))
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
      guard let node = EnsResolver.namehash(item.name) else { throw ENSRegistrationError.invalidName }
      let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"
      let result = try await TransferNetwork.mainnet.rpc.ethCall(to: registry, data: "0x02571be3" + node.dropFirst(2))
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
        } else if UserDefaults.standard.bool(forKey: recordsAppliedKey(item)) {
          if setReverseRecord { confirmation = .primary }
          else {
            try service.discard(item)
            UserDefaults.standard.removeObject(forKey: recordsAppliedKey(item))
            confirmation = .complete
          }
        } else {
          confirmation = .records
        }
      } else {
        waitingSince = Date()
        confirmation = .waiting
      }
    } catch {
      self.error = error.localizedDescription
      confirmation = .register
    }
  }

  private func begin() async {
    guard let owner = app.account?.address else { return }
    confirmation = .committing
    error = nil
    do {
      let values = records.filter { !$0.value.isEmpty }
      commitment = try await service.commit(name: fullName, owner: owner, duration: years * yearSeconds, records: values)
      if let commitment { UserDefaults.standard.set(setReverseRecord, forKey: reversePreferenceKey(commitment)) }
      waitingSince = Date()
      confirmation = .waiting
      refreshPending()
    } catch {
      self.error = error.localizedDescription
      confirmation = .details
      refreshPending()
    }
  }

  private func reversePreferenceKey(_ commitment: ENSCommitment) -> String {
    "ens.reverse.\(commitment.id.uuidString)"
  }

  private func recordsAppliedKey(_ commitment: ENSCommitment) -> String {
    "ens.records.applied.\(commitment.id.uuidString)"
  }

  private func register() async {
    guard let commitment else { return }
    confirmation = .registering
    error = nil
    do {
      _ = try await service.register(commitment)
      if commitment.records.isEmpty {
        if setReverseRecord { await writePrimary() }
        else {
          try service.discard(commitment)
          UserDefaults.standard.removeObject(forKey: reversePreferenceKey(commitment))
          confirmation = .complete
        }
      }
      else {
        confirmation = .records
        await writeRecords()
      }
    } catch { self.error = error.localizedDescription; confirmation = .register }
  }

  private func writeRecords() async {
    guard let commitment else { return }
    confirmation = .settingRecords
    error = nil
    do {
      _ = try await service.setRecords(name: commitment.name, records: commitment.records)
      UserDefaults.standard.set(true, forKey: recordsAppliedKey(commitment))
      if setReverseRecord { await writePrimary() }
      else {
        try service.discard(commitment)
        UserDefaults.standard.removeObject(forKey: reversePreferenceKey(commitment))
        UserDefaults.standard.removeObject(forKey: recordsAppliedKey(commitment))
        confirmation = .complete
      }
    } catch { self.error = error.localizedDescription; confirmation = .records }
  }
}

private struct ENSPreview: Identifiable {
  let name: String
  var id: String { name }
}
