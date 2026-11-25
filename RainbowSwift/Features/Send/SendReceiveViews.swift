import SwiftUI
import CoreImage.CIFilterBuiltins

// MARK: - Send flow (token → amount → recipient → hold-to-confirm)

struct SendFlowView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss

  @State private var token: TokenAsset?
  @State private var amountText = ""
  @State private var addressText = ""
  @State private var stage: Stage = .pickToken
  @State private var sent = false

  enum Stage {
    case pickToken, amount, recipient, review
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        SheetGrabber()
        content
      }
      .background(RColor.surface.ignoresSafeArea())
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
            .font(RT.body17.font)
            .foregroundStyle(RColor.textSecondary)
        }
      }
    }
    .preferredColorScheme(.dark)
    .presentationDetents([.large])
  }

  @ViewBuilder
  private var content: some View {
    switch stage {
    case .pickToken: tokenPicker
    case .amount: amountEntry
    case .recipient: recipientEntry
    case .review:
      if sent { successView } else { reviewView }
    }
  }

  // MARK: Stage 1 — token picker

  private var tokenPicker: some View {
    VStack(spacing: 0) {
      header("Select a token", subtitle: "Choose what to send")
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(sendableAssets) { t in
            Button {
              token = t
              withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { stage = .amount }
            } label: {
              HStack(spacing: 12) {
                RainbowCoinIcon(icon: t.iconURL, symbol: t.symbol, size: 40)
                  .accessibilityIdentifier("send-asset-\(t.symbol)")
                VStack(alignment: .leading, spacing: 2) {
                  Text(t.name).rainbow(.body17).foregroundColor(.white)
                  Text(Format.token(t.balance, symbol: t.symbol)).rainbow(.caption13).foregroundColor(RColor.textSecondary)
                }
                Spacer()
                Text(Format.usd(t.value, compact: true)).rainbow(.body17).foregroundColor(RColor.textSecondary)
                Image(systemName: "chevron.right")
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundColor(RColor.textTertiary)
              }
              .padding(.horizontal, 24)
              .padding(.vertical, 10)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
  }

  // MARK: Stage 2 — amount

  private var amountEntry: some View {
    VStack(spacing: 0) {
      header("Send \(token?.name ?? "")", subtitle: "How much?")
      Spacer()

      HStack(alignment: .firstTextBaseline, spacing: 8) {
        TextField("0", text: $amountText)
          .font(RT.balance.font)
          .foregroundColor(.white)
          .keyboardType(.decimalPad)
          .multilineTextAlignment(.leading)
          .focused($amountFocused)
          .fixedSize()
        Text(token?.symbol ?? "")
          .rainbow(.heading44)
          .foregroundColor(RColor.textTertiary)
      }
      .padding(.horizontal, 40)

      if let token {
        Text("\(Format.token(token.balance, symbol: token.symbol)) available")
          .rainbow(.caption13)
          .foregroundColor(RColor.textSecondary)
          .padding(.top, 10)
      }

      Spacer()

      RainbowButton(title: insufficientFunds ? "Insufficient \(token?.symbol ?? "")" : "Next") {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { stage = .recipient }
      }
      .disabled((Double(amountText) ?? 0) <= 0 || insufficientFunds)
      .padding(.horizontal, 24)
      .padding(.bottom, 20)
    }
    .onAppear { amountFocused = true }
  }

  @FocusState private var amountFocused: Bool

  private var insufficientFunds: Bool {
    guard let token, let amount = Double(amountText) else { return false }
    return amount > token.balance
  }

  // MARK: Stage 3 — recipient

  private var recipientEntry: some View {
    VStack(spacing: 0) {
      header("Recipient", subtitle: "Send to an address")
      Spacer()

      TextField("Wallet address (0x…)", text: $addressText)
        .font(RT.mono17.font)
        .foregroundColor(.white)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RColor.fillSecondary))
        .overlay(
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(addressText.hasPrefix("0x") && addressText.count == 42 ? RColor.positive : .clear, lineWidth: 1.5)
        )
        .padding(.horizontal, 24)
        .focused($recipientFocused)

      HStack(spacing: 8) {
        Image(systemName: "doc.on.doc")
        Text("Paste")
      }
        .font(RT.caption13Semibold.font)
      .foregroundColor(RColor.textSecondary)
      .frame(height: 36)
      .padding(.horizontal, 16)
      .background(Capsule().fill(RColor.fillSecondary))
      .padding(.top, 16)
      .onTapGesture {
        if let s = UIPasteboard.general.string { addressText = s }
      }

      Spacer()

      RainbowButton(title: "Review") {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { stage = .review }
      }
      .disabled(!(addressText.hasPrefix("0x") && addressText.count == 42))
      .padding(.horizontal, 24)
      .padding(.bottom, 20)
    }
    .onAppear { recipientFocused = true }
  }

  @FocusState private var recipientFocused: Bool

  // MARK: Stage 4 — review + hold to send

  private var reviewView: some View {
    VStack(spacing: 0) {
      header("Review", subtitle: "Double-check the details")
        .task {
          do { fee = try await app.estimateTransferFee() } catch { feeError = true }
        }

      VStack(spacing: 0) {
        if let token {
          ReviewRow(label: "Asset", value: "\(token.name) (\(token.symbol))")
          ReviewRow(label: "Amount", value: "\(amountText) \(token.symbol)")
          ReviewRow(label: "To", value: Format.address(addressText), mono: true)
          ReviewRow(label: "Network", value: "Sepolia")
          ReviewRow(label: "Fee", value: feeDisplay)
        }
      }
      .padding(.horizontal, 24)

      Spacer()

      if let error = sendingState.error {
        Text(error)
          .rainbow(.caption13)
          .foregroundColor(RColor.negative)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 24)
          .padding(.bottom, 12)
      }
      HoldToConfirmButton(title: sendingState.isSending ? "Sending…" : "Hold to Send", duration: 0.9) {
        sendForReal()
      }
      .padding(.horizontal, 24)
      .padding(.bottom, 20)
    }
  }

  @State private var sendingState = SendingState()
  @State private var fee: AppModel.FeeQuote?
  @State private var feeError = false

  private var feeDisplay: String {
    if let fee {
      let usd = fee.usd < 0.01 ? "< $0.01" : Format.usd(fee.usd)
      let ether = fee.ether < 0.000001 ? "< 0.000001" : String(format: "%.6f", fee.ether)
      return "\(ether) ETH (\(usd))"
    }
    return feeError ? "Unavailable" : "Estimating…"
  }

  private struct SendingState {
    var isSending = false
    var error: String?
  }

  /// ETH (live) plus any token the wallet actually holds.
  private var sendableAssets: [TokenAsset] {
    [app.ethAsset] + app.tokens.filter { $0.balance > 0 }
  }

  private func sendForReal() {
    guard !sendingState.isSending,
          let token,
          let amount = Double(amountText) else { return }
    guard token.address == nil else {
      sendingState.error = "Only native ETH transfers are signed by this build."
      return
    }
    sendingState.isSending = true
    sendingState.error = nil
    Task {
      do {
        _ = try await app.sendEth(to: addressText, amountEther: amount)
        await MainActor.run {
          sendingState.isSending = false
          withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { sent = true }
        }
      } catch {
        await MainActor.run {
          sendingState.isSending = false
          sendingState.error = error.localizedDescription
        }
      }
    }
  }

  private var successView: some View {
    VStack(spacing: 0) {
      Spacer()
      ZStack {
        Circle().fill(RColor.positiveSoft).frame(width: 96, height: 96)
        Image(systemName: "paperplane.fill")
          .font(.system(size: 40, weight: .semibold))
          .foregroundColor(RColor.positive)
          .offset(y: -1)
      }
      Text("Sent!")
        .rainbow(.heading26)
        .foregroundColor(.white)
        .padding(.top, 20)
      Text("\(amountText) \(token?.symbol ?? "") sent to \(Format.address(addressText))")
        .rainbow(.sub15)
        .foregroundColor(RColor.textSecondary)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
        .padding(.horizontal, 40)
      Spacer()
      RainbowButton(title: "Done") { dismiss() }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }
  }

  private func header(_ title: String, subtitle: String) -> some View {
    VStack(spacing: 4) {
      Text(title).rainbow(.heading22).foregroundColor(.white)
      Text(subtitle).rainbow(.sub15).foregroundColor(RColor.textSecondary)
    }
    .padding(.vertical, 20)
  }
}

struct ReviewRow: View {
  let label: String
  let value: String
  var mono = false

  var body: some View {
    HStack {
      Text(label).rainbow(.sub15).foregroundColor(RColor.textSecondary)
      Spacer()
      Text(value)
        .rainbow(mono ? .mono17 : .body17Semibold)
        .foregroundColor(.white)
        .multilineTextAlignment(.trailing)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 14)
  }
}

// MARK: - Receive (address + QR)

struct ReceiveView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var copied = false

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        SheetGrabber()

        Spacer(minLength: 24)

        Text("Receive")
          .rainbow(.heading22)
          .foregroundColor(.white)

        Text("Only send Ethereum assets to this address.")
          .rainbow(.sub15)
          .foregroundColor(RColor.textSecondary)
          .padding(.top, 6)

        // QR code
        Group {
          if let address = app.account?.address, let qr = QRCode.generate(from: address.lowercased()) {
            Image(uiImage: qr)
              .interpolation(.none)
              .resizable()
              .scaledToFit()
              .frame(width: 200, height: 200)
              .padding(16)
              .background(.white)
              .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
          }
        }
        .padding(.top, 28)

        // Address
        Button {
          UIPasteboard.general.string = app.account?.address
          withAnimation { copied = true }
          Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { copied = false }
          }
        } label: {
          HStack(spacing: 8) {
            if copied {
              Image(systemName: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundColor(RColor.positive)
              Text("Address copied").rainbow(.caption13Semibold).foregroundColor(RColor.positive)
            } else {
              Image(systemName: "doc.on.doc").font(.system(size: 12, weight: .semibold))
              Text(app.account.map { Format.address($0.address) } ?? "…").rainbow(.mono17)
            }
          }
          .foregroundColor(RColor.textSecondary)
          .padding(.horizontal, 18)
          .padding(.vertical, 12)
          .background(Capsule().fill(RColor.fillSecondary))
        }
        .buttonStyle(.plain)
        .padding(.top, 24)

        Spacer()

        RainbowButton(title: "Close") { dismiss() }
          .padding(.horizontal, 24)
          .padding(.bottom, 20)
      }
      .background(RColor.surface.ignoresSafeArea())
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") { dismiss() }
            .font(RT.body17.font)
            .foregroundStyle(RColor.textSecondary)
        }
      }
    }
    .preferredColorScheme(.dark)
    .presentationDetents([.large])
  }
}

// MARK: - QR generation (CoreImage)

enum QRCode {
  static func generate(from string: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(string.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage?.scaled(by: 8) else { return nil }
    let context = CIContext()
    guard let cg = context.createCGImage(output, from: output.extent) else { return nil }
    return UIImage(cgImage: cg)
  }
}

extension CIImage {
  func scaled(by scale: CGFloat) -> CIImage {
    let w = extent.width * scale, h = extent.height * scale
    let transform = CGAffineTransform(scaleX: w / extent.width, y: h / extent.height)
    return transformed(by: transform)
  }
}
