import SwiftUI

// MARK: - Welcome (Rainbow's first-launch screen)

struct WelcomeView: View {
  @State private var showCreate = false
  @State private var showImport = false
  @Environment(AppModel.self) private var app

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 120)

      RainbowLogo()
        .padding(.bottom, 40)

      Text("Rainbow")
        .rainbow(.heading44)
        .foregroundColor(.white)

      Text("The Ethereum wallet that lives in your pocket.")
        .rainbow(.sub15)
        .foregroundColor(RColor.textSecondary)
        .multilineTextAlignment(.center)
        .padding(.top, 10)
        .padding(.horizontal, 40)

      Spacer()

      VStack(spacing: 12) {
        RainbowButton(title: "Create a new wallet") { showCreate = true }
        GhostButton(title: "I already have a wallet") { showImport = true }
      }
      .padding(.horizontal, 24)
      .padding(.bottom, 46)
    }
    .background(RColor.background.ignoresSafeArea())
    .sheet(isPresented: $showCreate) {
      CreateWalletView()
        .environment(app)
    }
    .sheet(isPresented: $showImport) {
      ImportWalletView()
        .environment(app)
    }
  }
}

// MARK: - Create wallet flow

struct CreateWalletView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var step: Step = .intro
  @State private var revealed = false

  enum Step {
    case intro, backup
  }

  var body: some View {
    VStack(spacing: 0) {
      SheetGrabber()

      Group {
        switch step {
        case .intro: introStep
        case .backup: backupStep
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(.horizontal, 24)
    }
    .background(RColor.surface.ignoresSafeArea())
    .presentationDetents([.large])
    .onAppear {
      if !app.hasWallet { try? app.createWallet() }
    }
  }

  private var introStep: some View {
    VStack(spacing: 0) {
      Spacer()
      Image(systemName: "faceid")
        .font(.system(size: 56, weight: .medium))
        .foregroundColor(RColor.accent)
      Text("Your new wallet\nis almost ready")
        .rainbow(.heading26)
        .foregroundColor(.white)
        .multilineTextAlignment(.center)
        .padding(.top, 20)
      Text("Rainbow will use Face ID to keep your wallet secure. You'll get a backup phrase next — write it down somewhere safe.")
        .rainbow(.sub15)
        .foregroundColor(RColor.textSecondary)
        .multilineTextAlignment(.center)
        .padding(.top, 12)
      Spacer()
      RainbowButton(title: "Continue") {
        withAnimation { step = .backup }
      }
      .padding(.bottom, 20)
    }
  }

  private var backupStep: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 24)
      Text("Backup phrase")
        .rainbow(.heading22)
        .foregroundColor(.white)
      Text("Write these 12 words down. Keep them offline and never share them.")
        .rainbow(.sub15)
        .foregroundColor(RColor.textSecondary)
        .multilineTextAlignment(.center)
        .padding(.top, 8)

      if revealed && !app.currentMnemonic.isEmpty {
        MnemonicGridView(words: app.currentMnemonic.split(separator: " ").map(String.init))
          .padding(.top, 24)
      } else {
        VStack(spacing: 12) {
          Image(systemName: "eye.slash")
            .font(.system(size: 40, weight: .medium))
            .foregroundColor(RColor.textTertiary)
          GhostButton(title: "Reveal backup phrase") {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { revealed = true }
          }
          .padding(.horizontal, 24)
        }
        .frame(maxHeight: .infinity)
      }

      Spacer()

      if revealed {
        RainbowButton(title: "I wrote it down") {
          app.completeOnboarding()
          dismiss()
        }
        .padding(.bottom, 20)
      }
    }
  }
}

struct MnemonicGridView: View {
  let words: [String]

  var body: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
      ForEach(Array(words.enumerated()), id: \.offset) { index, word in
        HStack(spacing: 6) {
          Text("\(index + 1)")
            .rainbow(.tiny10)
            .foregroundColor(RColor.textTertiary)
            .frame(width: 16, alignment: .trailing)
          Text(word)
            .rainbow(.sub15Semibold)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RColor.fillSecondary))
      }
    }
  }
}

// MARK: - Import wallet

struct ImportWalletView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var mnemonic = ""
  @FocusState private var focused: Bool

  var body: some View {
    VStack(spacing: 0) {
      SheetGrabber()

      VStack(spacing: 0) {
        Spacer(minLength: 24)
        Text("Import a wallet")
          .rainbow(.heading22)
          .foregroundColor(.white)
        Text("Enter your 12-word backup phrase.")
          .rainbow(.sub15)
          .foregroundColor(RColor.textSecondary)
          .padding(.top, 8)

        TextField("your twelve word backup phrase…", text: $mnemonic, axis: .vertical)
          .font(RT.body17.font)
          .foregroundColor(.white)
          .lineLimit(2...4)
          .padding(16)
          .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RColor.fillSecondary))
          .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
              .strokeBorder(focused ? RColor.accent : .clear, lineWidth: 1.5)
          )
          .focused($focused)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .padding(.top, 24)

        Spacer()
        RainbowButton(title: "Import wallet") {
          try? app.importWallet(mnemonic: mnemonic)
          app.completeOnboarding()
          dismiss()
        }
        .disabled(mnemonic.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").count < 12)
        .padding(.bottom, 20)
      }
      .padding(.horizontal, 24)
    }
    .background(RColor.surface.ignoresSafeArea())
    .presentationDetents([.large])
    .onAppear { focused = true }
  }
}
