// Port of src/screens/ImportOrWatchWalletSheet.tsx
// surfaceSecondary sheet
// ├── header: top 38, horizontal 20, title 26 bold; import description 15/135% semibold, gap 20
// ├── centered multiline input: width 232, 17/135% semibold, purple60 when valid
// ├── bottom-right: inset 20, Paste / Continue pill 88x36, purple60 or white20
// └── busy overlay; modal route for profile with 80pt additional keyboard padding
// ImportOrWatchWalletSheet.tsx:30-35,66-106: purple60 valid text, centered multiline input, keyboard traits.
// useImportingWallet.ts:98-108,146-155,214-233,270-282: resolve ENS avatar for the profile.
import SwiftUI
import UIKit
import WalletCore

struct ImportOrWatchWalletSheet: View {
  enum WalletType: Hashable { case `import`, watch, create }
  enum ImportCompletion { case imported, backupCloud }
  let type: WalletType
  let onComplete: (ImportCompletion) -> Void

  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @AppStorage(.experimental(.profiles)) private var profilesEnabled: Bool
  @State private var input = ""
  @State private var busy = false
  @State private var profile: PendingProfile?
  @State private var pendingImport: (profile: PendingProfile, name: String)?
  @State private var importing = false
  @State private var pendingAvatar: (emoji: String, colorIndex: Int)?
  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showingAlert = false
  @State private var wasOnboarding = false
  @State private var didCaptureFlowContext = false
  @State private var completion: ImportCompletion?
  @State private var hasRefocused = false
  @State private var isVisible = false
  @State private var inputFocused = false
  @State private var keyboardHeight: CGFloat = {
    let height = UIScreen.main.bounds.height
    switch height {
    case 568, 667: return 216
    case 736: return 226
    case 812, 844, 852, 874: return 291
    case 896: return 301
    case 956: return 318
    default: return floor(height / 3)
    }
  }()

  private struct PendingProfile: Identifiable {
    enum Source { case address(String), mnemonic(String), privateKey(String) }
    let id = UUID()
    let address: String
    let name: String
    let avatarURL: URL?
    let source: Source
  }

  private var valid: Bool { input != app.account?.address && AddressValidation.isValidWallet(input) }
  private var title: String { L.t(type == .import ? "wallet.new.import_or_watch_wallet_sheet.import.title" : "wallet.new.import_or_watch_wallet_sheet.watch.title") }
  private var placeholder: String { L.t(type == .import ? "wallet.new.import_or_watch_wallet_sheet.import.placeholder" : "wallet.new.import_or_watch_wallet_sheet.watch.placeholder") }

  var body: some View {
    GeometryReader { geometry in
      let keyboardInset = max(0, keyboardHeight - geometry.safeAreaInsets.bottom)
    ZStack {
      RColor.surfaceSecondary.ignoresSafeArea()
      VStack(spacing: 20) {
        RText(title, .heading26, weight: .bold, align: .center)
        if type == .import {
          RText(L.t("wallet.new.import_or_watch_wallet_sheet.import.description"), .sub15, weight: .semibold, token: .labelTertiary, align: .center)
        }
        Spacer()
      }
      .padding(.top, 38).padding(.horizontal, 20)
      ImportWalletInput(text: $input, focused: $inputFocused, placeholder: placeholder, valid: valid) {
        if valid { begin() }
      }
      .frame(width: 232)
      .accessibilityIdentifier("import-sheet-input")
      .overlay {
        if input.isEmpty {
          RText(placeholder, RainbowType(size: 17, lineHeight: 22.95, tracking: RainbowType.body17Semibold.tracking, weight: .semibold), token: .labelTertiary, align: .center)
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .offset(y: -8.5 - keyboardInset / 2)
      VStack {
        Spacer()
        HStack {
          Spacer()
          Button {
            if input.isEmpty {
              input = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
              begin()
            }
          } label: {
            RText(input.isEmpty ? "􀉃 \(L.t("wallet.new.import_or_watch_wallet_sheet.paste"))" : L.t("wallet.new.import_or_watch_wallet_sheet.continue"), .sub15, weight: .bold,
                  resolvedColor: { [self] mode, contextAccent in !input.isEmpty && !valid ? RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) : (input.isEmpty ? .purple60 : RForeground.label.resolve(mode: mode, accent: contextAccent)) })
            .rainbowColorMode(valid && !input.isEmpty ? RAccentColor(.purple60).mode : (colorScheme == .dark ? .dark : .light))
            .rainbowAccentColor(Color.purple60.opacity(input.isEmpty ? 0.1 : 1))
            .frame(width: 88, height: 36)
            .background(input.isEmpty ? Color.purple60.opacity(0.1) : (valid ? Color.purple60 : RColor.fillSecondary), in: Capsule())
            .rainbowShadow(!input.isEmpty && valid ? [
              ShadowLayer(x: 0, y: 4, blur: 12, color: colorScheme == .dark ? .black : .purple60, opacity: 0.24),
              ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
            ] : [])
          }
          .buttonStyle(.pressAnimation())
          .disabled((!input.isEmpty && !valid) || busy)
          .accessibilityIdentifier("import-sheet-button")
        }
        .padding(20)
        .padding(.bottom, keyboardInset)
      }
      if busy {
        Color.black.opacity(0.7).ignoresSafeArea()
        HStack(spacing: 8) {
          ProgressView()
            .tint(RColor.Legacy.blueGreyDark)
            .frame(width: importing ? 25 : nil, height: importing ? 25 : nil)
          if importing {
            RText(L.t("loading.importing_wallet"), .title20, weight: .semibold, color: RColor.Legacy.blueGreyDark)
          }
        }
        .padding(.top, 19).padding(.horizontal, 19).padding(.bottom, 22)
        .background(.ultraThinMaterial)
        .background(RColor.Legacy.blueGreyDark.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 20))
      }
    }
    }
    .ignoresSafeArea(.keyboard)
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { notification in
      if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, frame.height > 0 {
        keyboardHeight = floor(frame.height)
      }
    }
    .fullScreenCover(item: $profile, onDismiss: {
      if let pendingImport {
        self.pendingImport = nil
        finish(pendingImport.profile, name: pendingImport.name)
      }
    }) { profile in
      WalletProfileModal(address: profile.address, initialName: profile.name, initialAvatarURL: profile.avatarURL, additionalKeyboardPadding: true, onAvatarChange: { emoji, color in
        pendingAvatar = (emoji, color)
      }) { name in
        guard !busy else { return }
        busy = true
        importing = true
        pendingImport = (profile, name)
        self.profile = nil
      } onCancel: {
        self.profile = nil
        pendingAvatar = nil
      }
      .presentationBackground(.clear)
    }
    .alert(alertTitle, isPresented: $showingAlert) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: {
      if !alertMessage.isEmpty { Text(alertMessage) }
    }
    .onAppear {
      isVisible = true
      if !didCaptureFlowContext {
        wasOnboarding = !app.onboardingComplete
        didCaptureFlowContext = true
      }
    }
    .task(id: profile?.id) {
      guard profile == nil, completion == nil, !busy else { return }
      do {
        try await Task.sleep(for: .milliseconds(500))
        if !busy { inputFocused = true }
      } catch {}
    }
    .onChange(of: inputFocused) { _, focused in
      if !focused && isVisible && !hasRefocused && !busy && profile == nil && completion == nil {
        hasRefocused = true
        inputFocused = true
      }
    }
    .onDisappear {
      isVisible = false
      inputFocused = false
    }
  }

  private func begin() {
    guard valid, !busy else { return }
    let value = AddressValidation.sanitizeSeedPhrase(input)
    busy = true
    inputFocused = false
    Task { @MainActor in
      defer { busy = false }
      if let service = AddressValidation.getNameService(value) {
        switch service {
        case .ens:
          do {
            guard let address = try await EnsResolver().address(forName: value) else {
              showAlert(L.t("wallet.invalid_ens_name"))
              return
            }
            let avatarURL = await ensAvatarURL(for: value)
            profile = PendingProfile(address: address, name: value, avatarURL: avatarURL, source: .address(address))
          } catch {
            showAlert(L.t("wallet.sorry_cannot_add_ens"))
          }
        case .unstoppable:
          do {
            guard let address = try await UnstoppableResolver().address(forName: value) else {
              showAlert(L.t("wallet.invalid_unstoppable_name"))
              return
            }
            profile = PendingProfile(address: address, name: value, avatarURL: nil, source: .address(address))
          } catch {
            showAlert(L.t("wallet.sorry_cannot_add_unstoppable"))
          }
        }
      } else if AddressValidation.isValidAddress(value) {
        let name = (try? await EnsResolver().name(forAddress: value)) ?? ""
        let avatarURL = await ensAvatarURL(for: name)
        profile = PendingProfile(address: value, name: name, avatarURL: avatarURL, source: .address(value))
      } else if AddressValidation.looksLikeAddress(value) {
        showAlert(L.t("wallet.invalid_address_title"), message: L.t("wallet.invalid_address_message"))
      } else if AddressValidation.isValidSeedPhrase(value),
                let wallet = HDWallet(mnemonic: value, passphrase: "", check: true) {
        let key = wallet.getKey(coin: .ethereum, derivationPath: WalletService.evmDerivationPath)
        let address = CoinType.ethereum.deriveAddress(privateKey: key)
        let name = (try? await EnsResolver().name(forAddress: address)) ?? ""
        let avatarURL = await ensAvatarURL(for: name)
        profile = PendingProfile(address: address, name: name, avatarURL: avatarURL, source: .mnemonic(value))
      } else if AddressValidation.isValidPrivateKey(value),
                let data = Data(hexString: value.hasPrefix("0x") ? String(value.dropFirst(2)) : value),
                let key = PrivateKey(data: data) {
        let address = CoinType.ethereum.deriveAddress(privateKey: key)
        let name = (try? await EnsResolver().name(forAddress: address)) ?? ""
        let avatarURL = await ensAvatarURL(for: name)
        profile = PendingProfile(address: address, name: name, avatarURL: avatarURL, source: .privateKey(value))
      } else {
        showAlert(L.t("wallet.new.alert.oops"), message: "Unable to import this wallet.")
      }
    }
  }

  private func ensAvatarURL(for name: String) async -> URL? {
    guard profilesEnabled, !name.isEmpty, let record = try? await EnsResolver().text(forName: name, key: "avatar") else { return nil }
    return try? await EnsResolver().imageURL(record: record)
  }

  private func finish(_ profile: PendingProfile, name: String) {
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(17))
      defer { busy = false; importing = false }
      do {
        switch profile.source {
        case .address(let address): app.watch(address: address, name: name.isEmpty ? nil : name)
        case .mnemonic(let phrase): try await app.addSigningWallet(.mnemonic(phrase), imported: true)
        case .privateKey(let key): try await app.addSigningWallet(.privateKey(key), imported: true)
        }
        if !name.isEmpty { app.account?.label = name }
        if let pendingAvatar {
          app.account?.emoji = pendingAvatar.emoji
          app.account?.colorIndex = pendingAvatar.colorIndex
          app.account?.avatarURL = nil
        } else {
          app.account?.avatarURL = profilesEnabled ? profile.avatarURL : nil
        }
        let isSecret: Bool
        switch profile.source {
        case .address: isSecret = false
        case .mnemonic, .privateKey: isSecret = true
        }
        // hooks/useImportingWallet.ts:342 skips the backup prompt in RN test mode.
        let result: ImportCompletion = !wasOnboarding && isSecret && !AppEnvironment.isTest && BackupsStore.backupProvider == .cloud
          ? .backupCloud : .imported
        completion = result
        onComplete(result)
      } catch {
        showAlert(L.t("wallet.new.alert.oops"), message: error.localizedDescription)
      }
    }
  }

  private func showAlert(_ title: String, message: String = "") {
    alertTitle = title
    alertMessage = message
    showingAlert = true
  }
}

private struct ImportWalletInput: UIViewRepresentable {
  @Binding var text: String
  @Binding var focused: Bool
  let placeholder: String
  let valid: Bool
  let onSubmit: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIView(context: Context) -> UITextView {
    let view = UITextView()
    view.delegate = context.coordinator
    view.backgroundColor = .clear
    let font = UIFont(name: RainbowWeight.semibold.rawValue, size: 17) ?? .systemFont(ofSize: 17, weight: .semibold)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.minimumLineHeight = 17 * 1.35
    paragraph.maximumLineHeight = 17 * 1.35
    view.typingAttributes = [.font: font, .kern: RainbowType.body17Semibold.tracking, .paragraphStyle: paragraph]
    view.font = font
    view.textAlignment = .center
    view.textContainerInset = .zero
    view.textContainer.lineFragmentPadding = 0
    view.isScrollEnabled = false
    view.autocapitalizationType = .none
    view.autocorrectionType = .no
    view.spellCheckingType = .no
    view.enablesReturnKeyAutomatically = true
    view.returnKeyType = .done
    view.tintColor = UIColor(Color.purple60)
    return view
  }

  func updateUIView(_ view: UITextView, context: Context) {
    context.coordinator.parent = self
    if view.text != text { view.text = text }
    view.textColor = UIColor(valid ? Color.purple60 : RColor.label)
    view.accessibilityLabel = placeholder
    if focused && !view.isFirstResponder { view.becomeFirstResponder() }
    if !focused && view.isFirstResponder { view.resignFirstResponder() }
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
    let width = proposal.width ?? 232
    return CGSize(width: width, height: max(23, uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
  }

  final class Coordinator: NSObject, UITextViewDelegate {
    var parent: ImportWalletInput
    init(_ parent: ImportWalletInput) { self.parent = parent }
    func textViewDidChange(_ textView: UITextView) { parent.text = textView.text }
    func textViewDidBeginEditing(_ textView: UITextView) { parent.focused = true }
    func textViewDidEndEditing(_ textView: UITextView) { parent.focused = false }
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
      if text == "\n" {
        parent.onSubmit()
        return false
      }
      return true
    }
  }
}
