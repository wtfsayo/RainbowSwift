// Port of src/features/hardware-wallet/navigation/PairHardwareWalletNavigator.tsx
// PairHardwareWalletIntroSheet.tsx:18-36 / Layout.tsx:9-17: top 55,
// bottom 54, horizontal 36, title 26, gap 20; ActionButton.tsx:11-25: purple action 56/inset 20.
// NanoXDeviceAnimation.tsx:25-33,152-153,265-273: cover image 216x292, centered in device height minus 100.
// PairHardwareWalletNavigator.tsx:47-64 / navigation/config.tsx:361-370: SimpleSheet cool modal.
import SwiftUI
import CoreBluetooth
import UIKit

struct PairHardwareWalletSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppModel.self) private var app
  @Environment(\.onboardingNotificationHandoff) private var notificationHandoff
  @AppStorage(.experimental(.profiles)) private var profilesEnabled: Bool
  @ObservedObject private var ledger = LedgerBluetooth.shared
  @State private var searching = false
  @State private var signingSetup = false
  @State private var busy = false
  @State private var errorMessage: String?
  @State private var bluetoothAlert: CBManagerState?
  @State private var deviceError: Bool?
  @State private var errorDeviceID: UUID?
  @State private var selectedDeviceID: UUID?
  @State private var profile: LedgerProfile?
  @State private var pendingAvatar: (emoji: String, colorIndex: Int)?
  @State private var completedImport = false
  @State private var wasOnboarding = false
  @State private var capturedContext = false

  private struct LedgerProfile: Identifiable {
    let id = UUID()
    let address: String
    let deviceID: UUID
    let path: String
    let name: String
    let avatarURL: URL?
  }

  var body: some View {
    GeometryReader { geometry in
      let scale: CGFloat = UIScreen.main.bounds.height <= 667 ? 0.9 : 1
      ZStack {
        if signingSetup {
          LedgerBlindSigningInstructions(label: "hardware_wallets.finish_importing", disabled: busy) { beginImport() }
        } else {
        RColor.surfaceSecondary.ignoresSafeArea()
        if searching {
          Image(colorScheme == .dark ? "dot-grid-dark" : "dot-grid-light")
            .resizable().frame(width: geometry.size.width * scale, height: geometry.size.width * scale)
            .opacity(colorScheme == .dark ? 0.5 : 1)
            .transition(.opacity)
        }
        LedgerCircles(connected: ledger.deviceID != nil)
          .frame(width: geometry.size.width * scale, height: geometry.size.width * 1.5 * scale)
          .offset(y: (UIScreen.main.bounds.height - 100 - geometry.size.height) / 2)
          .opacity(searching ? 1 : 0)
          .animation(.easeInOut(duration: 0.2), value: searching)
          .allowsHitTesting(false)
        Image("ledger-nano")
          .resizable()
          .scaledToFill()
          .frame(width: 216 * scale, height: 292 * scale)
          .clipped()
          .offset(y: (UIScreen.main.bounds.height - 100 - geometry.size.height) / 2)
        VStack {
          VStack(spacing: 20) {
            RText(L.t(searching ? (ledger.deviceID != nil ? "hardware_wallets.device_connected" : "hardware_wallets.looking_for_devices") : "hardware_wallets.pair_your_nano"), .heading26, weight: .bold, align: .center)
            VStack(spacing: 10) {
              RText(L.t(searching ? (ledger.deviceID != nil ? "hardware_wallets.almost_done" : "hardware_wallets.make_sure_bluetooth_enabled") : "hardware_wallets.connect_your_ledger"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
              if !searching {
                Button { if let url = URL(string: "https://www.ledger.com") { openURL(url) } } label: {
                  RText(L.t("hardware_wallets.learn_more_about_ledger"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), color: RColor.blue, align: .center)
                }.buttonStyle(.pressAnimation(scaleTo: 0.9))
              }
            }
          }.padding(.horizontal, 36).padding(.top, 55)
          Spacer()
          if searching {
            VStack(spacing: 16) {
              if ledger.deviceID != nil {
                Button { selectedDeviceID = ledger.deviceID; ledger.disconnect(); signingSetup = true } label: {
                  RText(L.t("button.next"), .title20, weight: .heavy, align: .center)
                    .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
                }.buttonStyle(.pressAnimation(scaleTo: 0.9)).padding(.horizontal, 20)
              }
              Button { ledger.disconnect(); withAnimation(.easeInOut(duration: 0.2)) { searching = false } } label: {
                RText(L.t("button.cancel"), .body17, weight: .heavy, token: .labelSecondary)
                  .frame(width: 91, height: 46).rainbowBackground(.fillSecondary, in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.9)).padding(.bottom, 5)
            }
          } else {
            Button {
              withAnimation(.easeInOut(duration: 0.2)) { searching = true }
              ledger.startDiscovery()
            } label: {
              RText(L.t("hardware_wallets.pair_a_new_ledger"), .title20, weight: .heavy, align: .center)
                .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
            }.buttonStyle(.pressAnimation(scaleTo: 0.9)).padding(.horizontal, 20)
          }
        }.padding(.bottom, 54 - geometry.safeAreaInsets.bottom)
        }
      }
    }
    .ignoresSafeArea(.keyboard)
    .rainbowBackgroundMode(.surfaceSecondary)
    .onAppear {
      if !capturedContext {
        wasOnboarding = !app.onboardingComplete
        capturedContext = true
      }
    }
    .onChange(of: ledger.adapterState) { _, state in
      guard searching && !signingSetup else { return }
      if state == .poweredOff || state == .unauthorized { bluetoothAlert = state }
    }
    .panModalSheet(isPresented: Binding(
      get: { deviceError != nil },
      set: { if !$0 { deviceError = nil; errorDeviceID = nil } }
    ), longFormHeight: .content, backdropOpacity: 1, background: RColor.surfaceSecondary,
       transitionDuration: 0.2, springDamping: 1) {
      LedgerDeviceError(openApp: deviceError ?? false).frame(height: 534).panModalContent()
    }
    // useLedgerConnect.ts:73-91 polls and reconnects every three seconds.
    .task(id: deviceError) {
      guard deviceError != nil, let id = errorDeviceID else { return }
      while !Task.isCancelled {
        do {
          try await Task.sleep(for: .seconds(3))
          try await ledger.connect(deviceID: id)
          _ = try await LedgerEthereum(path: WalletService.evmDerivationPath).address()
          deviceError = nil
          errorDeviceID = nil
          return
        } catch LedgerError.status(0x6511) {
          deviceError = true
        } catch LedgerError.status(0x6b0c) {
          deviceError = false
        } catch is CancellationError {
          return
        } catch {
          if Task.isCancelled { return }
        }
      }
    }
    .fullScreenCover(item: $profile, onDismiss: {
      if completedImport {
        // useImportingWallet.ts:323-327 (PairHardwareWalletSigningSheet passes flowContext): dismiss the add-wallet
        // stack, then onboarding imports route through navigateAfterOnboarding (notification permission or wallet).
        dismiss()
        if wasOnboarding { Task { if await app.navigateAfterOnboarding() { notificationHandoff() } } }
      }
    }) { profile in
      WalletProfileModal(address: profile.address, initialName: profile.name, initialAvatarURL: profile.avatarURL, additionalKeyboardPadding: true, onAvatarChange: { emoji, color in
        pendingAvatar = (emoji, color)
      }) { name in
        do {
          try app.importLedger(address: profile.address, deviceID: profile.deviceID, path: profile.path)
          if !name.isEmpty { app.account?.label = name }
          ImportedAccountProfile.apply(to: app, avatar: pendingAvatar, avatarURL: profile.avatarURL, profilesEnabled: profilesEnabled)
          completedImport = true
          self.profile = nil
        } catch {
          self.profile = nil
          errorMessage = error.localizedDescription
        }
      } onCancel: {
        self.profile = nil
        pendingAvatar = nil
      }
      .presentationBackground(.clear)
    }
    .onDisappear { if profile == nil && deviceError == nil { ledger.disconnect() } }
    .alert(L.t(bluetoothAlert == nil ? "hardware_wallets.pairing_error_alert.title" : "bluetooth.\(bluetoothAlert == .unauthorized ? "permissions_alert" : "powered_off_alert").title"), isPresented: Binding(
      get: { errorMessage != nil || bluetoothAlert != nil },
      set: { if !$0 { errorMessage = nil; bluetoothAlert = nil } }
    )) {
      if let bluetoothAlert {
        let key = bluetoothAlert == .unauthorized ? "permissions_alert" : "powered_off_alert"
        Button(L.t("bluetooth.\(key).open_settings")) {
          let urlString = bluetoothAlert == .unauthorized ? UIApplication.openSettingsURLString : "App-Prefs:Bluetooth"
          if let url = URL(string: urlString) { openURL(url) }
        }
        Button(L.t("bluetooth.\(key).cancel"), role: .cancel) {}
      } else {
        Button(L.t("button.ok"), role: .cancel) {}
      }
    } message: {
      if let bluetoothAlert {
        Text(L.t("bluetooth.\(bluetoothAlert == .unauthorized ? "permissions_alert" : "powered_off_alert").message"))
      } else {
        Text(errorMessage ?? "")
      }
    }
  }

  private func beginImport() {
    guard !busy, let deviceID = selectedDeviceID else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        let path = WalletService.evmDerivationPath
        try await ledger.connect(deviceID: deviceID)
        let address = try await LedgerEthereum(path: path).address()
        let name = await ImportedAccountProfile.name(for: address)
        let avatarURL = await ImportedAccountProfile.avatarURL(for: name, profilesEnabled: profilesEnabled)
        profile = LedgerProfile(address: address, deviceID: deviceID, path: path, name: name, avatarURL: avatarURL)
      } catch LedgerError.status(0x6511) {
        errorDeviceID = deviceID
        deviceError = true
      } catch LedgerError.status(0x6b0c) {
        errorDeviceID = deviceID
        deviceError = false
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

private struct LedgerCircles: View {
  private struct Particle {
    let color: Color
    let phase = Double.random(in: 0..<(2 * .pi))
    let direction = Bool.random() ? 1.0 : -1.0
    let xOffset = CGFloat.random(in: -48...48)
    let yOffset = CGFloat.random(in: -48...48)
  }

  @State private var particles: [Particle] = RColor.ledgerParticles.map { Particle(color: $0) }
  @State private var connection: Double = 0
  let connected: Bool

  // NanoXDeviceAnimation.tsx:197-233 animates seven overlapping circles into green over two seconds.
  var body: some View {
    Particles(particles: particles, connection: connection)
      .onAppear { if connected { connection = 1 } }
      .onChange(of: connected) { _, value in
        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 2)) {
          connection = value ? 1 : 0
        }
      }
  }

  private struct Particles: View, Animatable {
    let particles: [Particle]
    var connection: Double
    var animatableData: Double {
      get { connection }
      set { connection = newValue }
    }
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
      TimelineView(.animation(paused: scenePhase != .active)) { timeline in
        Canvas { context, size in
          // NanoXDeviceAnimation.tsx:131-149 blurs the circles over an opaque surface, covering the grid.
          context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(RColor.surfaceSecondary))
          let seconds = timeline.date.timeIntervalSinceReferenceDate
          let scalar = 0.5 - 0.4 * connection
          for particle in particles {
            let progress = particle.phase + particle.direction * seconds * 2 * .pi / 3
            let x = size.width / 2 + CGFloat(-scalar * 48 + cos(progress) * scalar * 96) + particle.xOffset
            let y = size.height / 2 + CGFloat(-scalar * 48 + sin(progress) * scalar * 96) + particle.yOffset
            let color = particle.color.reanimatedInterpolate(to: RColor.Legacy.green, t: connection)
            context.fill(Path(ellipseIn: CGRect(x: x - 48, y: y - 48, width: 96, height: 96)), with: .color(color.opacity(0.3)))
          }
        }
        .blur(radius: 36)
        .clipped()
      }
    }
  }
}

