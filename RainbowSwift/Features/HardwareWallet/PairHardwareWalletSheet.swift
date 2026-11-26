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
  @ObservedObject private var ledger = LedgerBluetooth.shared
  @State private var searching = false
  @State private var signingSetup = false
  @State private var busy = false
  @State private var errorMessage: String?

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        if signingSetup {
          signingInstructions
        } else {
        RColor.surfaceSecondary.ignoresSafeArea()
        if searching {
          Image(colorScheme == .dark ? "dot-grid-dark" : "dot-grid-light")
            .resizable().frame(width: geometry.size.width, height: geometry.size.width)
            .opacity(colorScheme == .dark ? 0.5 : 1)
            .transition(.opacity)
        }
        LedgerCircles(connected: ledger.state == .ready)
          .frame(width: geometry.size.width, height: geometry.size.width * 1.5)
          .opacity(searching ? 1 : 0)
          .animation(.easeInOut(duration: 0.2), value: searching)
          .allowsHitTesting(false)
        Image("ledger-nano")
          .resizable()
          .scaledToFill()
          .frame(width: 216, height: 292)
          .clipped()
          .offset(y: (UIScreen.main.bounds.height - 100 - geometry.size.height) / 2)
        VStack {
          VStack(spacing: 20) {
            RText(L.t(searching ? (ledger.state == .ready ? "hardware_wallets.device_connected" : "hardware_wallets.looking_for_devices") : "hardware_wallets.pair_your_nano"), .heading26, weight: .bold, align: .center)
            VStack(spacing: 10) {
              RText(L.t(searching ? (ledger.state == .ready ? "hardware_wallets.almost_done" : "hardware_wallets.make_sure_bluetooth_enabled") : "hardware_wallets.connect_your_ledger"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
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
              if ledger.state == .ready {
                Button { signingSetup = true } label: {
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
              Task { do { try await ledger.connect() } catch { if searching { errorMessage = error.localizedDescription } } }
            } label: {
              RText(L.t("hardware_wallets.pair_a_new_ledger"), .title20, weight: .heavy, align: .center)
                .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
            }.buttonStyle(.pressAnimation(scaleTo: 0.9)).padding(.horizontal, 20)
          }
        }.padding(.bottom, 54 - geometry.safeAreaInsets.bottom)
        }
      }
    }
    .rainbowBackgroundMode(.surfaceSecondary)
    .onDisappear { ledger.disconnect() }
    .alert(L.t("hardware_wallets.pairing_error_alert.title"), isPresented: Binding(
      get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
    )) {
      Button(L.t("button.ok"), role: .cancel) {}
    } message: { Text(errorMessage ?? "") }
  }

  private var signingInstructions: some View {
    VStack(spacing: 20) {
      RText(L.t("hardware_wallets.enable_blind_signing"), .heading26, weight: .bold, align: .center)
      RText(L.t("hardware_wallets.blind_signing_description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
      Button {
        if let url = URL(string: "https://www.ledger.com/academy/enable-blind-signing-why-when-and-how-to-stay-safe") { openURL(url) }
      } label: {
        RText(L.t("hardware_wallets.learn_more"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), color: RColor.blue)
      }
      VStack(alignment: .leading, spacing: 32) {
        ForEach(1...3, id: \.self) { index in
          HStack(alignment: .top, spacing: 20) {
            RText("\(index)", .body17, weight: .bold).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 6) {
              RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).title"), .body17, weight: .bold)
              RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary)
            }
          }
        }
      }.padding(.top, 44)
      Spacer()
      Button {
        guard !busy, let deviceID = ledger.deviceID else { return }
        busy = true
        Task {
          do {
            let path = "m/44'/60'/0'/0/0"
            let address = try await LedgerEthereum(path: path).address()
            try app.importLedger(address: address, deviceID: deviceID, path: path)
            app.completeOnboarding()
            dismiss()
          } catch { errorMessage = error.localizedDescription }
          busy = false
        }
      } label: {
        RText(L.t("hardware_wallets.finish_importing"), .title20, weight: .heavy, align: .center)
          .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
      }.disabled(busy).buttonStyle(.pressAnimation(scaleTo: 0.9))
    }
    .padding(.horizontal, 36).padding(.top, 55).padding(.bottom, 40)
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

  @State private var particles: [Particle] = [
    Particle(color: Color(hex: 0xFF0000)), Particle(color: Color(hex: 0x00FF00)), Particle(color: Color(hex: 0x0000FF)),
    Particle(color: Color(hex: 0x00FFFF)), Particle(color: Color(hex: 0xFF00FF)), Particle(color: Color(hex: 0xFFFF00)),
    Particle(color: Color(hex: 0xA020F0))
  ]
  @State private var connection: Double = 0
  let connected: Bool

  var body: some View {
    TimelineView(.animation) { timeline in
      Canvas { context, size in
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
    .onChange(of: connected) { _, value in
      withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 2)) {
        connection = value ? 1 : 0
      }
    }
  }
}

