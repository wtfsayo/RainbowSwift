// Port of src/features/ens/navigation/RegisterENSNavigator.tsx
// RegisterENSNavigator
// +-- intro: top 19; headings 34/41 gap 17; marquee 100 (90 small)
// |   +-- info rows: icon 42, gap 13, row gap 36 (24 small); action inset 19
// +-- search: top 19 + 28, headings gap 16, input top 37, height 64, inset 19
// +-- assign: cover 126, avatar 70 overlaps 38, inset 19, section gap 30
// +-- confirm: height 600, top 19, title 26/30, label 16/22, inset 30, 3 steps
import SwiftUI

struct RegisterENSFlow: View {
  var initialName: String? = nil
  private var editName: String? = nil

  init(initialName: String? = nil) {
    self.initialName = initialName
  }

  init(editing name: String) {
    self.editName = name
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
  @State private var previewName: String?
  @State private var pending: [ENSCommitment] = []
  @State private var years = 1
  @State private var price: Decimal?
  @State private var confirmation: Confirmation = .details
  @State private var commitment: ENSCommitment?
  @State private var waitingSince: Date?
  @State private var error: String?

  private let service = ENSRegistration()
  private let yearSeconds = 31_536_000
  private let accent = Color(hex: 0x735CFF)

  private enum Page { case intro, search, assign, confirm }
  private enum SearchState { case idle, loading, available, taken, failed(String) }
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
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .foregroundStyle(RColor.label)
    .onAppear {
      if editName == nil, let initialName, query.isEmpty { query = initialName.replacingOccurrences(of: ".eth", with: ""); page = .search }
      refreshPending()
    }
    .onChange(of: selected) { oldValue, newValue in
      for key in oldValue.subtracting(newValue) { records.removeValue(forKey: key) }
    }
    .onChange(of: setReverseRecord) { _, value in
      if let commitment { UserDefaults.standard.set(value, forKey: reversePreferenceKey(commitment)) }
    }
    .task(id: app.account?.address) {
      if let editName { await beginEdit(editName) }
      else { await loadOwnedNames() }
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
          infoRow("arrow.up.right", L.t("profiles.intro.wallet_address_info.title"), L.t("profiles.intro.wallet_address_info.description"))
          infoRow("person.crop.circle", L.t("profiles.intro.portable_identity_info.title"), L.t("profiles.intro.portable_identity_info.description"))
          infoRow("lock.shield", L.t("profiles.intro.stored_on_blockchain_info.title"), L.t("profiles.intro.stored_on_blockchain_info.description"))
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
      Image(systemName: icon).font(.system(size: 28, weight: .bold)).rainbowForeground(.action).frame(width: 42)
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
      HStack(spacing: 0) {
        TextField("", text: $query, prompt: Text("name").foregroundColor(RColor.secondary60))
          .font(.custom(RainbowWeight.heavy.rawValue, size: 30)).autocorrectionDisabled()
          .textInputAutocapitalization(.never).accessibilityIdentifier("ens-search-input")
        RText(".eth", RainbowType(size: 30, lineHeight: 34, tracking: 0.6, weight: .heavy), token: .secondary60)
        if case .loading = search { ProgressView().padding(.leading, 8) }
      }
      .padding(.horizontal, 18).frame(height: 64)
      .overlay(RoundedRectangle(cornerRadius: 18).stroke(searchBorder, lineWidth: 3))
      .padding(.top, 37)
      searchResults
      Spacer(minLength: 12)
      switch search {
      case .available:
        action(L.t("profiles.search.continue"), color: RColor.Legacy.green) { page = .assign }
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

  private var searchBorder: Color {
    switch search { case .available: RColor.Legacy.green; case .taken: .orange50; default: RColor.Legacy.appleBlue }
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
        if let price { RText(L.t("profiles.search.price", ["content": "\(eth(price)) ETH"]), .deprecated16, weight: .bold, token: .secondary80) }
      }.padding(.top, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.top, 19)
    case .taken:
      RText(L.t("profiles.search.taken"), .deprecated16, weight: .bold, color: .orange50).padding(.top, 30)
    case .failed(let message):
      RText(message, .caption13, color: RColor.negative).padding(.top, 20)
    }
  }

  private func searchName() async {
    search = .idle
    price = nil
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
      search = available ? .available : .taken
    } catch is CancellationError { return }
    catch { if !Task.isCancelled { search = .failed(error.localizedDescription) } }
  }

  private var assignPage: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(spacing: 0) {
          ZStack {
            Rectangle().fill(accent.gradient)
            if let url = imageURL(records["header"]) {
              AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            }
          }.frame(height: 126).clipped()
          ZStack {
            Circle().fill(accent.opacity(0.1))
            if let url = imageURL(records["avatar"]) {
              AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
                .frame(width: 70, height: 70).clipShape(Circle())
            } else {
              RText("􀣵", RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: accent)
            }
          }.frame(width: 70, height: 70)
            .overlay(Circle().stroke(RColor.surfacePrimary, lineWidth: 4)).padding(.top, -38)
          RText(fullName, RainbowType(size: 26, lineHeight: 30, tracking: 0.6, weight: .heavy), token: .primary, numberOfLines: 1)
            .padding(.top, 19)
          RText(L.t(editing ? "profiles.edit.label" : "profiles.create.label"), .deprecated16, weight: .heavy, color: accent).padding(.top, 15)
          VStack(spacing: 0) {
            ForEach(ENSRecordField.all.filter { selected.contains($0.key) }) { field in
              HStack(alignment: .top, spacing: 10) {
                RText(field.label, .deprecated16, weight: .bold, token: .secondary80).frame(width: 92, alignment: .leading)
                TextField(field.placeholder, text: recordBinding(field), axis: field.key == "description" ? .vertical : .horizontal)
                  .font(.custom(RainbowWeight.medium.rawValue, size: 16)).autocorrectionDisabled()
                  .textInputAutocapitalization(.never)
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
      VStack(spacing: 19) {
        ENSRecordChips(selected: $selected, showAdditional: $showAdditional)
        HStack(spacing: 12) {
          action(L.t("profiles.create.back"), color: RColor.fill) { page = editing ? .intro : .search }
          action(L.t(!editing && records.values.allSatisfy(\.isEmpty) ? "profiles.create.skip" : "profiles.create.review"), color: accent) {
            error = nil
            if fieldsAreValid {
              setReverseRecord = app.account?.ens?.lowercased() != fullName.lowercased() && (records.values.contains { !$0.isEmpty } || editing)
              confirmation = editing ? .editing : .details
              page = .confirm
            }
          }
        }
      }.padding(19)
    }
    .accessibilityIdentifier("ens-assign-records-sheet")
  }

  private var confirmPage: some View {
    VStack(spacing: 0) {
      RText(fullName, RainbowType(size: 26, lineHeight: 30, tracking: 0.6, weight: .heavy), token: .primary, numberOfLines: 1)
      RText(stepTitle, .deprecated16, weight: .heavy, color: accent).padding(.top, 15)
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
        hold(L.t("profiles.confirm.hold_to_confirm")) { Task { await writePrimary() } }
      case .complete:
        action(L.t("button.done"), color: accent) { dismiss() }
      default: EmptyView()
      }
      if confirmation == .details || confirmation == .editing { action(L.t("profiles.create.back"), color: RColor.fill) { page = .assign }.padding(.top, 10) }
    }
    .padding(.top, 19).padding(.horizontal, 19).padding(.bottom, 30)
    .task(id: years) { await loadPrice() }
    .task(id: waitingSince) {
      guard let waitingSince else { return }
      let remaining = max(0, 60 - Date().timeIntervalSince(waitingSince))
      try? await Task.sleep(for: .seconds(remaining))
      if !Task.isCancelled && confirmation == .waiting { confirmation = .register }
    }
    .accessibilityIdentifier("ens-confirm-register-sheet")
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
          Button { years = max(1, years - 1) } label: { Image(systemName: "minus.circle.fill") }.disabled(years == 1)
          RText(years == 1 ? L.t("profiles.confirm.duration_singular") : L.t("profiles.confirm.duration_plural", ["content": String(years)]), .deprecated16, weight: .bold)
          Button { years = min(99, years + 1) } label: { Image(systemName: "plus.circle.fill") }.disabled(years == 99)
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
    switch confirmation {
    case .details: L.t("profiles.confirm.registration_details")
    case .editing: L.t("profiles.confirm.confirm_updates")
    case .committing: L.t("profiles.confirm.requesting_register")
    case .waiting: L.t("profiles.confirm.reserving_name")
    default: L.t("profiles.confirm.confirm_registration")
    }
  }

  private var fullName: String {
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
        estimatedFee = try? await service.estimatedNetworkFee(name: fullName, owner: owner, records: records.filter { !$0.value.isEmpty }, setReverseRecord: setReverseRecord)
      }
    } catch { self.error = error.localizedDescription }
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
    do {
      let resolver = EnsResolver(rpc: TransferNetwork.active.rpc)
      let keys = ENSRecordField.all.map(\.key).filter { !["BTC", "LTC", "DOGE", "contenthash"].contains($0) } + ["avatar", "header"]
      var fetched: [String: String] = [:]
      try await withThrowingTaskGroup(of: (String, String?).self) { group in
        for key in keys { group.addTask { (key, try await resolver.text(forName: name, key: key)) } }
        for key in ["BTC", "LTC", "DOGE"] { group.addTask { (key, try? await resolver.coinAddress(forName: name, key: key)) } }
        group.addTask { ("contenthash", try? await resolver.contenthash(forName: name)) }
        for try await (key, value) in group { fetched[key] = value }
      }
      editing = true
      commitment = nil
      query = name.replacingOccurrences(of: ".eth", with: "")
      initialRecords = fetched
      records = fetched
      selected = Set(ENSRecordField.all.filter { fetched[$0.key] != nil }.map(\.key))
        .union(["name", "description", "url", "com.twitter"])
      page = .assign
    } catch { ownedNamesError = error.localizedDescription }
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
    years = max(1, item.duration / yearSeconds)
    page = .confirm
    confirmation = .committing
    error = nil
    do {
      guard let node = EnsResolver.namehash(item.name) else { throw ENSRegistrationError.invalidName }
      let registry = "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e"
      let result = try await TransferNetwork.active.rpc.ethCall(to: registry, data: "0x02571be3" + node.dropFirst(2))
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
