// Port of src/screens/SettingsSheet/components/SettingsSection.tsx
// SettingsSheet / SimpleSheet (surfaceSecondary, iOS top inset 12)
// └── MenuContainer (horizontal 19, stack 36, footer top 32)
//     ├── Menu (card radius 18, shadow 12, separator)
//     │   ├── Wallets & Backup / Currency / Theme / Privacy / App Icon (height 60)
//     │   └── ImageIcon 60, left slot 46, horizontal inset 16, arrow 7×16
//     ├── Menu (radius 18): Support / Share / Learn / X / Review (height 52)
//     └── AppVersionStamp (14/19 bold)
// CurrencySection: MenuItem height 52, flags and selected checkmark.
// SecretWarning: inset 24, top 104, heading gap 20, warning rows gap 36;
// SecretDisplayCard: radius 25, horizontal 24, height 240 (phrase) / 120 (key).
// Theme: System / Light / Dark context menu; Language: 52pt rows and selected check.
// Backup status: 72pt header icon, title and description; wallet rows show warning.
// AppVersionStamp: 15 presses, reset after 3 seconds without a press.
import SwiftUI
import UIKit
import LocalAuthentication

import UniformTypeIdentifiers
struct SettingsSheet: View {
  private let backupGroupID: UUID?

  init(backupGroupID: UUID? = nil) {
    self.backupGroupID = backupGroupID
  }
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var path: [Page] = []
  @State private var secretKind: SecretKind = .phrase
  @State private var secret: String?
  @State private var authenticationError = false
  @State private var backupAccount: Account?
  @State private var hasPhrase = false
  @State private var isBackingUp = false
  @State private var iconError = false
  @State private var restartNotice = false
  @State private var mailError = false
  @State private var selectedIcon = UIApplication.shared.alternateIconName
  @State private var diagnosticsPresented = false
  @State private var versionTapCount = 0
  @State private var versionLastTap: Date?
  @State private var backupRevision = 0
  @State private var experimentalRevision = 0
  @AppStorage("languageSettings") private var languageSettings = true
  @AppStorage("doNotTrack") private var doNotTrack = false
  @AppStorage("RPC_FORK") private var rpcFork = false
  @AppStorage("nativeCurrency") private var currencyCode = "USD"
  @Environment(\.scenePhase) private var scenePhase

  private enum Page: Hashable { case backup, walletBackup, manualBackup, currency, language, warning, secret, privacy, appIcon, developer, network, support, supportCategories }
  private enum SecretKind { case phrase, key }
  private let itemType = RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .semibold)

  var body: some View {
    NavigationStack(path: $path) {
      Group {
        if backupGroupID != nil {
          walletBackup
        } else {
          menu
        }
      }
        .navigationTitle(backupGroupID == nil ? "Settings" : (backupAccount?.displayName ?? "Wallet"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarTrailing) {
            Button("Done") { dismiss() }.fontWeight(.semibold)
          }
        }
        .navigationDestination(for: Page.self) { page in
          switch page {
          case .backup: backup.navigationTitle("Wallets & Backup")
          case .walletBackup: walletBackup.navigationTitle(backupAccount?.displayName ?? "Wallet")
          case .manualBackup:
            ManualBackupPrompt(onBackup: {
              secretKind = .phrase
              isBackingUp = true
              path.append(.warning)
            }, onAlreadyBackedUp: { path.removeLast() })
              .navigationTitle(backupAccount?.displayName ?? "Wallet")
          case .currency: currency.navigationTitle("Currency")
          case .language: language.navigationTitle("Language")
          case .warning: warning.navigationTitle(backupAccount?.displayName ?? "Wallet")
          case .secret: secretView.navigationTitle(backupAccount?.displayName ?? "Wallet")
          case .privacy: privacy.navigationTitle("Privacy")
          case .appIcon: appIcons.navigationTitle("App Icon")
          case .developer: developer.navigationTitle("Developer Settings")
          case .network: network.navigationTitle("Network")
          case .support: support.navigationTitle("Support and Feedback")
          case .supportCategories: supportCategories.navigationTitle("Contact Support")
          }
        }
    }
    .tint(RColor.Legacy.appleBlue)
    .sheet(isPresented: $diagnosticsPresented) { WalletDiagnosticsSheet() }
    .preferredColorScheme(.dark)
    .onAppear {
      guard let backupGroupID, let account = app.wallets.first(where: { $0.id == backupGroupID }) else { return }
      backupAccount = account
      let service = WalletService()
      service.selectSecret(for: account.id)
      hasPhrase = !service.mnemonic.isEmpty
    }
    .onChange(of: scenePhase) { _, phase in
      if phase != .active { secret = nil; if path.last == .secret { path.removeLast() } }
    }
    .alert("Unable to change app icon", isPresented: $iconError) { Button("OK", role: .cancel) {} }
    .alert("Restart Rainbow", isPresented: $restartNotice) {
      Button("OK", role: .cancel) {}
    } message: { Text("Close and reopen Rainbow for this change to take effect.") }
    .alert("Error launching email client", isPresented: $mailError) {
      Button("Copy email address") { UIPasteboard.general.string = "support@rainbow.me" }
      Button("Cancel", role: .cancel) {}
    }
  }

  private var menu: some View {
    ScrollView {
      VStack(spacing: 36) {
        group {
          row("Wallets & Backup", image: "WalletsAndBackup", warning: hasUnbackedWallets, arrow: true, height: 60) { path.append(.backup) }
          separator
          row("Currency", image: "settingsCurrencyDark", selection: currencyCode, arrow: true, height: 60) { path.append(.currency) }
          separator
          Menu {
            Label("System", systemImage: "gear").disabled(true)
            Label("Light", systemImage: "sun.max").disabled(true)
            Label("Dark", systemImage: "checkmark")
          } label: {
            rowContents("Theme", image: "settingsDarkModeDark", selection: "Dark", chevron: true, height: 60)
          }
          if app.account?.isReadOnly == false {
            separator
            row("Privacy", image: "settingsPrivacyDark", arrow: true, height: 60) { path.append(.privacy) }
          }
          if languageSettings {
            separator
            row("Language", emoji: "🌐", selection: "English", arrow: true, height: 60) { path.append(.language) }
          }
          separator
          row("App Icon", image: "settingsAppIconDark", arrow: true, height: 60) { path.append(.appIcon) }
          separator
          row("Developer Settings", emoji: "🛠️", arrow: true, height: 60) { path.append(.developer) }
        }
        group {
          row("Support and Feedback", emoji: "💬", arrow: true, height: 52) { path.append(.support) }
          separator
          ShareLink(item: "👋️ Hey friend! You should download Rainbow, it's my favorite Ethereum wallet 🌈️🌈️🌈️🌈️🌈️🌈️🌈️🌈️🌈️🌈️ https://rainbow.me") {
            rowContents("Share Rainbow", emoji: "🌈", height: 52)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          separator
          row("Learn about Ethereum", emoji: "🧠", height: 52) { open("https://learn.rainbow.me?utm_medium=referral&utm_source=rainbow-app&campaign=settings") }
          separator
          row("Follow us on X", emoji: "𝕏", height: 52) { open("https://x.com/rainbowdotme") }
          separator
          row("Review Rainbow", emoji: "❤️", height: 52) { open("itms-apps://itunes.apple.com/us/app/appName/id1457119021?mt=8&action=write-review") }
        }
      }
      .padding(.horizontal, 19)
      .padding(.top, 12)
      Button {
        let now = Date()
        if let start = versionLastTap, now.timeIntervalSince(start) <= 3 {
          versionTapCount += 1
        } else {
          versionTapCount = 1
          versionLastTap = now
        }
        if versionTapCount == 15 {
          versionTapCount = 0
          versionLastTap = nil
          diagnosticsPresented = true
        }
      } label: {
        RText("\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · internal", .deprecated14, color: RColor.secondary60.opacity(0.5))
          .padding(.horizontal, 40).padding(.vertical, 10).contentShape(Rectangle())
      }.buttonStyle(.plain).padding(.top, 22).padding(.bottom, 14)
    }
    .background(RColor.surfacePrimary)
  }

  private var backup: some View {
    ScrollView {
      group {
        ForEach(Array(app.wallets.enumerated()), id: \.element.id) { index, account in
          if index > 0 { separator }
          row(account.displayName, emoji: account.emoji, selection: !account.isReadOnly && !isBackedUp(account) ? "Not backed up" : nil, arrow: true, height: 60) {
            backupAccount = account
            let service = WalletService()
            service.selectSecret(for: account.id)
            hasPhrase = !service.mnemonic.isEmpty
            path.append(.walletBackup)
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var walletBackup: some View {
    ScrollView {
      if let account = backupAccount {
        if !account.isReadOnly {
          let backedUp = isBackedUp(account)
          let kind = hasPhrase ? "secret phrase" : "private key"
          group {
            VStack(spacing: 16) {
              if backedUp {
                Image("ManuallyBackedUp").resizable().frame(width: 72, height: 72)
              } else {
                Image(systemName: "exclamationmark.triangle.fill")
                  .font(.system(size: 40)).foregroundStyle(Color.red50).frame(width: 72, height: 72)
              }
              RText(backedUp ? "Backed up manually" : "Not backed up", itemType, weight: .heavy, align: .center)
              RText(backedUp
                    ? "You opted to save this \(kind) yourself. Make sure you have it stored in a secure location."
                    : "This \(kind) isn't backed up. Back up now so you can restore it if you lose your device or get a new one.",
                    .caption14, color: RColor.secondary60, align: .center)
            }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
          }.padding(.horizontal, 19).padding(.top, 12)
        }
        group {
          row(account.displayName, emoji: account.emoji, height: 60, action: nil)
          if !account.isReadOnly {
            separator
            row("Back Up Manually", arrow: true, height: 52) {
              if hasPhrase {
                path.append(.manualBackup)
              } else {
                secretKind = .key
                isBackingUp = true
                path.append(.warning)
              }
            }
            if hasPhrase {
              separator
              row("View Secret Phrase", arrow: true, height: 52) { isBackingUp = false; secretKind = .phrase; path.append(.warning) }
            }
            separator
            row("View Private Key", arrow: true, height: 52) { isBackingUp = false; secretKind = .key; path.append(.warning) }
          }
        }.padding(.horizontal, 19).padding(.top, 12)
      }
    }.background(RColor.surfacePrimary)
  }

  private var currency: some View {
    ScrollView {
      group {
        ForEach(Array(NativeCurrency.all.enumerated()), id: \.element.code) { index, currency in
          if index > 0 { separator }
          Button {
            NativeCurrency.selected = currency
            currencyCode = currency.code
          } label: {
            HStack(spacing: 0) {
              Text(currency.emoji).font(.system(size: 18)).frame(width: 46, alignment: .leading).padding(.leading, 7)
              RText(currency.label, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
              Spacer(minLength: 8)
              if currency.code == currencyCode { Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue) }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var language: some View {
    let languages = ["English", "中文", "हिंदी", "Español", "Français", "العربية",
                     "Português brasileiro", "Русский", "Bahasa Indonesia", "日本語",
                     "Türkçe", "한국어", "ภาษาไทย"]
    return ScrollView {
      group {
        ForEach(Array(languages.enumerated()), id: \.offset) { index, name in
          if index > 0 { separator }
          HStack {
            RText(name, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
            Spacer()
            if index == 0 { Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue) }
          }.padding(.horizontal, 16).frame(height: 52)
            .opacity(index == 0 ? 1 : 0.5)
            .accessibilityLabel(index == 0 ? "\(name), selected" : "\(name), unavailable")
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private func isBackedUp(_ account: Account) -> Bool {
    _ = backupRevision
    let defaults = UserDefaults.standard
    return defaults.bool(forKey: "manualBackup.\((account.groupID ?? account.id).uuidString)")
      || app.wallets.contains { wallet in
        wallet.groupID != nil && wallet.groupID == account.groupID
          && defaults.bool(forKey: "manualBackup.\(wallet.id.uuidString)")
      }
  }

  private var hasUnbackedWallets: Bool {
    app.wallets.contains { !$0.isReadOnly && !isBackedUp($0) }
  }

  private var privacy: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        group {
          Toggle(isOn: Binding(get: { !doNotTrack }, set: { doNotTrack = !$0 })) {
            RText("Analytics", itemType, color: RColor.Legacy.sky)
          }.tint(.green).padding(.horizontal, 16).frame(height: 52)
        }
        RText("Help Rainbow improve its products and services by allowing analytics of usage data. Collected data is not associated with you or your account. When disabled, only essential crash diagnostics are collected.", .caption13, color: RColor.labelSecondary)
          .padding(.horizontal, 16)
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var appIcons: some View {
    ScrollView {
      group {
        ForEach(["og", "pixel"], id: \.self) { icon in
          if icon == "pixel" { separator }
          Button {
            guard UIApplication.shared.supportsAlternateIcons else { iconError = true; return }
            UIApplication.shared.setAlternateIconName(icon == "og" ? nil : icon) { error in
              DispatchQueue.main.async {
                if error != nil { iconError = true }
                else { selectedIcon = UIApplication.shared.alternateIconName }
              }
            }
          } label: {
            HStack(spacing: 12) {
              if let image = UIImage(named: icon) {
                Image(uiImage: image).resizable().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 8))
              }
              RText(icon == "og" ? "OG" : "Pixel", itemType, color: RColor.Legacy.sky)
              Spacer()
              if (selectedIcon ?? "og") == icon {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue)
              }
            }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var developer: some View {
    let _ = experimentalRevision
    return ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        group {
          Toggle(isOn: $rpcFork) {
            RText("Mainnet fork via anvil", itemType, color: RColor.Legacy.sky)
          }
          .tint(.green).padding(.horizontal, 16).frame(height: 52)
          .onChange(of: rpcFork) { _, _ in restartNotice = true }
          separator
          row("Network", emoji: "🌐", arrow: true, height: 52) { path.append(.network) }
          separator
          row("Reset Experimental Config", emoji: "🤷", height: 52) {
            for flag in ExperimentalFlags.Flag.allCases { UserDefaults.standard.removeObject(forKey: flag.key) }
            experimentalRevision += 1
          }
        }
        RText("Feature Flags", .sub15Semibold, color: RColor.labelSecondary).padding(.horizontal, 16)
        group {
        ForEach(Array(ExperimentalFlags.Flag.allCases.filter(\.visible).sorted { $0.rawValue < $1.rawValue }.enumerated()), id: \.element) { index, flag in
          if index > 0 { separator }
          Button {
            ExperimentalFlags.set(flag, to: !ExperimentalFlags.isOn(flag))
            experimentalRevision += 1
            if flag.needsRestart { restartNotice = true }
          } label: {
            HStack {
              RText(flag.rawValue, itemType, color: RColor.Legacy.sky)
              Spacer()
              if ExperimentalFlags.isOn(flag) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue)
              }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var network: some View {
    ScrollView {
      group {
        ForEach([false, true], id: \.self) { fork in
          if fork { separator }
          Button {
            if rpcFork != fork {
              rpcFork = fork
              restartNotice = true
            }
          } label: {
            HStack {
              RText(fork ? TransferNetwork.localFork.name : TransferNetwork.sepolia.name, itemType, color: RColor.Legacy.sky)
              Spacer()
              if rpcFork == fork { Image(systemName: "checkmark.circle.fill").foregroundStyle(RColor.Legacy.appleBlue) }
            }.padding(.horizontal, 16).frame(height: 52).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var support: some View {
    ScrollView {
      VStack(spacing: 24) {
        Button { path.append(.supportCategories) } label: {
          VStack(spacing: 16) {
            HStack(spacing: 10) {
              Text("🙋").font(.system(size: 20))
              RText("Contact Support", .title20, weight: .heavy)
            }
            RText("Personalized email support for issues, questions, or urgent concerns", .sub15, color: RColor.labelTertiary, align: .center)
            RText("Get Started  →", .body17Semibold, color: RColor.Legacy.appleBlue)
              .padding(.vertical, 12).padding(.horizontal, 16)
              .background(RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
          }.frame(maxWidth: .infinity).padding(20)
            .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.pressAnimation(scaleTo: 0.98))
        group {
          row("Share Feedback", emoji: "💡", height: 60) { sendMail(category: nil) }
          separator
          row("FAQs & Guides", emoji: "📚", height: 52) { open("https://rainbow.me/support") }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private var supportCategories: some View {
    let categories: [(String, String, String, String)] = [
      ("☁️", "Backup & Recovery", "Restore, create backups", "Backup & Recovery"),
      ("🚀", "Getting Started", "Setup, basics, networks", "Getting Started"),
      ("💰", "Tokens & Transactions", "Missing tokens, balances", "Tokens & Transactions"),
      ("🔄", "Bridge & Swap", "Cross-chain, swap issues", "Bridge & Swap"),
      ("⭐", "Rewards", "Rewards, airdrops, launches", "Rewards"),
      ("🚨", "Security Concerns", "Compromised wallet, lost phrase", "Security"),
      ("🤝", "Partnership Inquiry", "Business, integrations", "Partnership"),
      ("❓", "Something Else", "Other questions", "Other")
    ]
    return ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        RText("What do you need help with?", .sub15Semibold, color: RColor.labelSecondary)
          .padding(.horizontal, 16)
        group {
          ForEach(Array(categories.enumerated()), id: \.offset) { index, category in
            if index > 0 { separator }
            Button { sendMail(category: category.3) } label: {
              HStack(spacing: 0) {
                Text(category.0).font(.system(size: 18)).frame(width: 46, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                  RText(category.1, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
                  RText(category.2, .caption13, color: RColor.labelSecondary, numberOfLines: 1)
                }
                Spacer(minLength: 0)
              }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
        }
      }.padding(.horizontal, 19).padding(.top, 12)
    }.background(RColor.surfacePrimary)
  }

  private func sendMail(category: String?) {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    let subject = category.map { "🌈 Help [\($0)] - iOS \(version)" } ?? "🌈 Feedback - iOS \(version)"
    var components = URLComponents()
    components.scheme = "mailto"
    components.path = "support@rainbow.me"
    let addresses = app.wallets.map(\.address).joined(separator: ", ")
    let debug = "\n\n\n---\nDebug Info (please do not delete):\nApp: \(version)\nPlatform: iOS\nDevice: \(UIDevice.current.model)\nOS: iOS \(UIDevice.current.systemVersion)\nDevice ID: unknown\nWallets: \(addresses.isEmpty ? "none" : addresses)"
    components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: debug)]
    guard let url = components.url else { mailError = true; return }
    openURL(url) { accepted in if !accepted { mailError = true } }
  }

  private var kindName: String { secretKind == .phrase ? "Secret Phrase" : "Private Key" }

  private var warning: some View {
    VStack {
      ScrollView {
        VStack(spacing: 44) {
          VStack(spacing: 20) {
            Image(systemName: "eye.slash.fill").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.orange50)
            RText("View your \(kindName)", .title20, align: .center)
          }
          VStack(spacing: 36) {
            warningRow("exclamationmark.triangle.fill", color: .orange50, text: "Never share your \(kindName) or enter it into apps or websites.")
            warningRow("person.fill", color: .red50, text: "Anyone who has your \(kindName) can access your entire wallet.")
            warningRow("eye.slash.fill", color: .pink50, text: "Make sure nobody can see your screen when viewing your \(kindName).")
            warningRow("questionmark.bubble.fill", color: .blue50, text: "Rainbow Support will never ask you for your \(kindName).")
          }
        }.padding(.horizontal, 24).padding(.top, 104)
      }
      TintButton(title: "Show \(kindName)", accent: .red50, height: 52) { Task { await reveal() } }
        .padding(.horizontal, 24).padding(.bottom, 20)
    }
    .background(RColor.surfacePrimary)
    .alert("For your eyes only", isPresented: $authenticationError) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("You need to authenticate in order to access your recovery \(kindName)")
    }
  }

  private func warningRow(_ icon: String, color: Color, text: String) -> some View {
    HStack(alignment: .top, spacing: 13) {
      Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(color).frame(width: 50)
      RText(text, .sub15Semibold, color: RColor.labelSecondary).frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @MainActor private func reveal() async {
    guard let account = backupAccount, !account.isReadOnly else { return }
    let context = LAContext()
    do {
      let authenticated = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "You need to authenticate in order to access your recovery \(kindName)")
      guard authenticated, backupAccount?.id == account.id else { return }
      let service = WalletService()
      service.selectSecret(for: account.id)
      guard try service.ethereumAddress().lowercased() == account.address.lowercased() else {
        authenticationError = true
        return
      }
      if secretKind == .phrase {
        let phrase = service.mnemonic
        guard !phrase.isEmpty else { authenticationError = true; return }
        secret = phrase
      } else {
        secret = try service.signingKey().data.hexString
      }
      path.append(.secret)
    } catch { authenticationError = true }
  }

  private var secretView: some View {
    ScrollView {
      if let secret {
        VStack(spacing: 20) {
          Image(systemName: secretKind == .phrase ? "eye.slash.fill" : "key.fill")
            .font(.system(size: 34, weight: .bold)).foregroundStyle(Color.orange50)
          RText("Your \(kindName)", .title20, align: .center)
          RText(secretKind == .phrase ? "These words are the keys to your wallet. Make sure you save them in a secure location." : "Anyone who has this key can access your wallet! You should never share it.", .sub15Semibold, color: RColor.labelTertiary, align: .center)
            .padding(.top, 16)
          Button { UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: secret]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]) } label: {
            RText("􀐅 Copy to Clipboard", .deprecated16, weight: .bold, color: RColor.Legacy.appleBlue)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.vertical, 16)
          Group {
            if secretKind == .phrase {
              let words = secret.split(separator: " ").map(String.init)
              HStack(alignment: .top, spacing: 20) {
                wordColumn(words, start: 0, end: words.count / 2)
                Rectangle().fill(RColor.separatorSecondary).frame(width: 1)
                wordColumn(words, start: words.count / 2, end: words.count)
              }
            } else {
              Text(secret).font(.custom(RainbowWeight.semibold.rawValue, size: 16)).textSelection(.enabled).multilineTextAlignment(.center)
            }
          }
          .frame(maxWidth: .infinity).frame(height: secretKind == .phrase ? 240 : 120)
          .padding(.horizontal, 24)
          .background(RoundedRectangle(cornerRadius: 25).fill(RColor.surfaceSecondaryElevated))
          if isBackingUp {
            TintButton(title: secretKind == .phrase ? "I've saved these words" : "I've saved this key", accent: RColor.Legacy.appleBlue, height: 52) {
              guard let account = backupAccount else { return }
              UserDefaults.standard.set(true, forKey: "manualBackup.\((account.groupID ?? account.id).uuidString)")
              backupRevision += 1
              self.secret = nil
              isBackingUp = false
              if let index = path.lastIndex(of: .walletBackup) {
                path.removeSubrange((index + 1)..<path.endIndex)
              } else {
                dismiss()
              }
            }
          }
        }.padding(.horizontal, 24).padding(.top, 62)
      }
    }.background(RColor.surfacePrimary)
      .onDisappear { secret = nil }
  }

  private func wordColumn(_ words: [String], start: Int, end: Int) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      ForEach(start..<end, id: \.self) { index in
        HStack(spacing: 6) {
          RText(String(format: "%02d", index + 1), RainbowType(size: 12, lineHeight: 16, tracking: 0.5, weight: .medium), color: RColor.labelTertiary)
          RText(words[index], .sub15, color: RColor.label)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0, content: content)
      .background(RoundedRectangle(cornerRadius: 18).fill(RColor.surfaceSecondaryElevated).rainbowShadow(RShadow.s12))
  }

  private var separator: some View { RColor.separatorSecondary.frame(height: 1 / UIScreen.main.scale) }

  private func row(_ title: String, image: String? = nil, emoji: String? = nil, selection: String? = nil, warning: Bool = false, arrow: Bool = false, chevron: Bool = false, height: CGFloat, action: (() -> Void)?) -> some View {
    Group {
      if let action {
        Button(action: action) { rowContents(title, image: image, emoji: emoji, selection: selection, warning: warning, arrow: arrow, chevron: chevron, height: height) }
          .buttonStyle(.pressAnimation(scaleTo: 0.96))
      } else {
        rowContents(title, image: image, emoji: emoji, selection: selection, warning: warning, arrow: arrow, chevron: chevron, height: height)
      }
    }
  }

  private func rowContents(_ title: String, image: String? = nil, emoji: String? = nil, selection: String? = nil, warning: Bool = false, arrow: Bool = false, chevron: Bool = false, height: CGFloat) -> some View {
    HStack(spacing: 0) {
      if let image {
        Image(image).resizable().frame(width: 60, height: 60).offset(x: -12, y: 8).frame(width: 46, alignment: .leading)
      } else if let emoji {
        Text(emoji).font(.system(size: 18)).padding(.leading, 7).frame(width: 46, alignment: .leading)
      }
      RText(title, itemType, color: RColor.Legacy.sky, numberOfLines: 1)
      Spacer(minLength: 8)
      if let selection { RText(selection, itemType, color: RColor.secondary60) }
      if warning {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.red50)
          .frame(width: 44, height: 44).accessibilityLabel("Not backed up")
      }
      if arrow { Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.secondary60).padding(.leading, 9) }
      if chevron { Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.secondary60).padding(.leading, 9) }
    }.padding(.horizontal, 16).frame(height: height).contentShape(Rectangle())
  }

  private func open(_ value: String) { if let url = URL(string: value) { openURL(url) } }
}
