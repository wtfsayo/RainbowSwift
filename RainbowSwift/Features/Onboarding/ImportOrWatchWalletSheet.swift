// Port of src/screens/ImportOrWatchWalletSheet.tsx
// surfaceSecondary sheet
// ├── header: top 38, horizontal 20, title 26 bold; import description 15/135% semibold, gap 20
// ├── centered multiline input: width 232, 17/135% semibold, purple60 when valid
// ├── bottom-right: inset 20, Paste / Continue pill 88x36, purple60 or white20
// └── busy overlay; modal route for profile with 80pt additional keyboard padding
// ImportOrWatchWalletSheet.tsx:39-59: focus after 500ms, dismiss on blur, refocus once.
// useImportingWallet.ts:98-111,317-350: profile route, dismiss navigator, then onboarding navigation.
import SwiftUI
import UIKit
import WalletCore

struct ImportOrWatchWalletSheet: View {
  enum WalletType: Hashable { case `import`, watch, create }
  enum ImportCompletion { case imported, backupCloud }
  let type: WalletType
  let onComplete: (ImportCompletion) -> Void

  @Environment(AppModel.self) private var app
  @State private var input = ""
  @State private var busy = false
  @State private var profile: PendingProfile?
  @State private var pendingAvatar: (emoji: String, colorIndex: Int)?
  @State private var alertTitle = ""
  @State private var alertMessage = ""
  @State private var showingAlert = false
  @State private var wasOnboarding = false
  @State private var didCaptureFlowContext = false
  @State private var completion: ImportCompletion?
  @State private var hasRefocused = false
  @State private var isVisible = false
  @FocusState private var inputFocused: Bool

  private struct PendingProfile: Identifiable {
    enum Source { case address(String), mnemonic(String), privateKey(String) }
    let id = UUID()
    let address: String
    let name: String
    let source: Source
  }

  private var valid: Bool { input != app.account?.address && AddressValidation.isValidWallet(input) }
  private var title: String { L.t(type == .import ? "wallet.new.import_or_watch_wallet_sheet.import.title" : "wallet.new.import_or_watch_wallet_sheet.watch.title") }
  private var placeholder: String { L.t(type == .import ? "wallet.new.import_or_watch_wallet_sheet.import.placeholder" : "wallet.new.import_or_watch_wallet_sheet.watch.placeholder") }

  var body: some View {
    ZStack {
      RColor.surfaceSecondary.ignoresSafeArea()
      VStack(spacing: 20) {
        RText(title, .heading26, weight: .bold, align: .center)
        if type == .import {
          RText(L.t("wallet.new.import_or_watch_wallet_sheet.import.description"), .sub15, weight: .semibold, color: RColor.labelTertiary, align: .center)
        }
        Spacer()
      }
      .padding(.top, 38).padding(.horizontal, 20)
      TextField("", text: $input, prompt: Text(placeholder).foregroundColor(RColor.labelTertiary), axis: .vertical)
        .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
        .tracking(RainbowType.body17Semibold.tracking)
        .foregroundStyle(valid ? Color.purple60 : RColor.label)
        .multilineTextAlignment(.center)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .tint(.purple60)
        .lineLimit(3...10)
        .frame(width: 232)
        .offset(y: -8.5)
        .focused($inputFocused)
        .submitLabel(.done)
        .onSubmit { if valid { begin() } }
        .accessibilityIdentifier("import-sheet-input")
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
            HStack(spacing: 3) {
              if input.isEmpty { Image(systemName: "doc.on.clipboard") }
              RText(L.t(input.isEmpty ? "wallet.new.import_or_watch_wallet_sheet.paste" : "wallet.new.import_or_watch_wallet_sheet.continue"), .sub15, weight: .bold,
                    color: !input.isEmpty && !valid ? RColor.labelSecondary : (input.isEmpty ? .purple60 : RColor.label))
            }
            .frame(width: 88, height: 36)
            .background(input.isEmpty ? Color.purple60.opacity(0.1) : (valid ? Color.purple60 : RColor.fillSecondary), in: Capsule())
          }
          .buttonStyle(.pressAnimation())
          .disabled((!input.isEmpty && !valid) || busy)
          .accessibilityIdentifier("import-sheet-button")
        }
        .padding(20)
      }
      if busy {
        Color.black.opacity(0.7).ignoresSafeArea()
        ProgressView()
          .tint(RColor.Legacy.dark)
          .padding(.top, 19).padding(.horizontal, 19).padding(.bottom, 22)
          .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
      }
    }
    .fullScreenCover(item: $profile, onDismiss: {
      if let completion { onComplete(completion) }
    }) { profile in
      WalletProfileModal(address: profile.address, initialName: profile.name, additionalKeyboardPadding: true, onAvatarChange: { emoji, color in
        pendingAvatar = (emoji, color)
      }) { name in
        finish(profile, name: name)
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
      guard profile == nil, completion == nil else { return }
      do {
        try await Task.sleep(for: .milliseconds(500))
        inputFocused = true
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
            profile = PendingProfile(address: address, name: value, source: .address(address))
          } catch {
            showAlert(L.t("wallet.sorry_cannot_add_ens"))
          }
        case .unstoppable:
          do {
            guard let address = try await UnstoppableResolver().address(forName: value) else {
              showAlert(L.t("wallet.sorry_cannot_add_unstoppable"))
              return
            }
            profile = PendingProfile(address: address, name: value, source: .address(address))
          } catch {
            showAlert(L.t("wallet.sorry_cannot_add_unstoppable"))
          }
        }
      } else if AddressValidation.isValidAddress(value) {
        let name = (try? await EnsResolver().name(forAddress: value)) ?? ""
        profile = PendingProfile(address: value, name: name, source: .address(value))
      } else if AddressValidation.looksLikeAddress(value) {
        showAlert(L.t("wallet.invalid_address_title"), message: L.t("wallet.invalid_address_message"))
      } else if AddressValidation.isValidSeedPhrase(value),
                let wallet = HDWallet(mnemonic: value, passphrase: "", check: true) {
        let key = wallet.getKey(coin: .ethereum, derivationPath: WalletService.evmDerivationPath)
        let address = CoinType.ethereum.deriveAddress(privateKey: key)
        let name = (try? await EnsResolver().name(forAddress: address)) ?? ""
        profile = PendingProfile(address: address, name: name, source: .mnemonic(value))
      } else if AddressValidation.isValidPrivateKey(value),
                let data = Data(hexString: value.hasPrefix("0x") ? String(value.dropFirst(2)) : value),
                let key = PrivateKey(data: data) {
        let address = CoinType.ethereum.deriveAddress(privateKey: key)
        let name = (try? await EnsResolver().name(forAddress: address)) ?? ""
        profile = PendingProfile(address: address, name: name, source: .privateKey(value))
      } else {
        showAlert(L.t("wallet.new.alert.oops"), message: "Unable to import this wallet.")
      }
    }
  }

  private func finish(_ profile: PendingProfile, name: String) {
    do {
      switch profile.source {
      case .address(let address): app.watch(address: address, name: name.isEmpty ? nil : name)
      case .mnemonic(let phrase): try app.importWallet(mnemonic: phrase)
      case .privateKey(let key): try app.importPrivateKey(key)
      }
      if !name.isEmpty { app.account?.label = name }
      if let pendingAvatar {
        app.account?.emoji = pendingAvatar.emoji
        app.account?.colorIndex = pendingAvatar.colorIndex
      }
      let isSecret: Bool
      switch profile.source {
      case .address: isSecret = false
      case .mnemonic, .privateKey: isSecret = true
      }
      completion = !wasOnboarding && isSecret && !AppEnvironment.isTest && BackupsStore.backupProvider == .cloud
        ? .backupCloud : .imported
      self.profile = nil
    } catch {
      self.profile = nil
      showAlert(L.t("wallet.new.alert.oops"), message: error.localizedDescription)
    }
  }

  private func showAlert(_ title: String, message: String = "") {
    alertTitle = title
    alertMessage = message
    showingAlert = true
  }
}
