// Port of src/screens/QRScannerScreen.tsx
// root: trueBlack, full screen; navbar at safe-area top, title "Scan to Connect"
// |- close and torch: 36 x 36, icon 20 semibold; enabled torch #FFDA24
// |- back camera, QR metadata only; outside scan window black 90%
// |  `- window: screen width - 20 high, 10px side strips, inset 16, radius 24
// |     and yellow 6px corner marks, radius 40, length 60 (CameraMaskSvg)
// `- permission: centered camera 43, title margin 20.5/8, subtitle,
//    settings button marginTop 22, padding 20, press scale 1.08
import SwiftUI
import AVFoundation
import UIKit

struct QRScannerScreen: View {
  var onScan: (String) -> Void

  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  @State private var permission = AVCaptureDevice.authorizationStatus(for: .video)
  @State private var torch = false
  @State private var scanning = true
  @State private var alert: ScannerAlert?
  @State private var cameraAvailable = AVCaptureDevice.default(for: .video) != nil

  private enum ScannerAlert: Identifiable {
    case invalid, walletConnect(String)
    var id: String {
      switch self { case .invalid: return "invalid"; case .walletConnect(let message): return message }
    }
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        Color.black.ignoresSafeArea()
        if permission == .authorized {
          if cameraAvailable {
            ScannerCamera(active: scenePhase == .active && scanning, torch: torch, onCode: handleCode, onFailure: {
              cameraAvailable = false
            })
            .ignoresSafeArea()
            scannerMask(width: geometry.size.width)
              .ignoresSafeArea()
              .allowsHitTesting(false)
          } else {
            Text(L.t("wallet.qr.error_mounting_camera"))
              .font(.custom(RainbowWeight.semibold.rawValue, size: 16))
              .foregroundStyle(Color.red)
          }
        } else {
          authorizationView
        }
        VStack {
          HStack {
            Button { torch = false; dismiss() } label: {
              Image(systemName: "xmark").font(.system(size: 20, weight: .semibold))
                .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L.t("button.close"))
            Spacer()
            RText(L.t("wallet.qr.scan_to_connect"), .body17Semibold)
            Spacer()
            Button { torch.toggle() } label: {
              Image(systemName: torch ? "bolt.fill" : "bolt.slash.fill")
                .font(.system(size: 20, weight: .semibold))
                .rainbowForeground(torch ? .accent : .label)
                .frame(width: 44, height: 44)
            }
            .rainbowAccentColor(Color(hex: 0xFFDA24))
            .accessibilityLabel(torch ? "Turn flashlight off" : "Turn flashlight on")
          }
          .foregroundStyle(RColor.label)
          .padding(.horizontal, 16)
          Spacer()
        }
      }
    }
    .rainbowColorMode(.darkTinted)
    .preferredColorScheme(.dark)
    .task { await requestPermission() }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active { permission = AVCaptureDevice.authorizationStatus(for: .video) }
      else { torch = false }
    }
    .onDisappear { torch = false }
    .alert(item: $alert) { value in
      switch value {
      case .invalid:
        return Alert(title: Text(L.t("wallet.qr.unrecognized_qr_code_title")), message: Text(L.t("wallet.qr.sorry_could_not_be_recognized")), dismissButton: .default(Text(L.t("button.okay")), action: { scanning = true }))
      case .walletConnect(let message):
        return Alert(title: Text(L.t("walletconnect.connection_failed")), message: Text(message), dismissButton: .default(Text(L.t("button.okay")), action: { scanning = true }))
      }
    }
  }

  private var authorizationView: some View {
    VStack(spacing: 0) {
      Image(systemName: "camera.fill")
        .font(.system(size: 43))
        .foregroundStyle(Color(hex: 0x00E0A9).opacity(0.5))
        .frame(width: 43, height: 43)
      Text(L.t("wallet.qr.scan_to_pay_or_connect"))
        .font(.custom(RainbowWeight.bold.rawValue, size: 20))
        .tracking(0.6)
        .foregroundStyle(RColor.label)
        .padding(.top, 20.5)
        .padding(.bottom, 8)
      Text(L.t("wallet.qr.camera_access_needed"))
        .font(.custom(RainbowWeight.semibold.rawValue, size: 15))
        .tracking(0.6)
        .rainbowForeground(.secondary60)
        .multilineTextAlignment(.center)
      Button {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      } label: {
        Text(L.t("wallet.qr.enable_camera_access"))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
          .tracking(0.6)
          .foregroundStyle(Color(hex: 0x00E0A9))
          .padding(20)
      }
      .buttonStyle(.pressAnimation(scaleTo: 1.08))
      .padding(.top, 22)
    }
    .padding(.horizontal, 24)
  }

  private func scannerMask(width: CGFloat) -> some View {
    GeometryReader { proxy in
      let side = max(0, width - 20)
      let hole = CGRect(x: (proxy.size.width - side) / 2 + 16, y: (proxy.size.height - side) / 2 + 16, width: max(0, side - 32), height: max(0, side - 32))
      ZStack {
        Path { path in
          path.addRect(CGRect(origin: .zero, size: proxy.size))
          path.addRoundedRect(in: hole, cornerSize: CGSize(width: 24, height: 24))
        }
        .fill(Color.black.opacity(0.9), style: FillStyle(eoFill: true))
        ScannerCorners()
          .stroke(Color(hex: 0xFFDA24), style: StrokeStyle(lineWidth: 6, lineCap: .round))
          .frame(width: side - 6, height: side - 6)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  @MainActor private func requestPermission() async {
    if permission == .notDetermined {
      _ = await AVCaptureDevice.requestAccess(for: .video)
    }
    permission = AVCaptureDevice.authorizationStatus(for: .video)
    cameraAvailable = AVCaptureDevice.default(for: .video) != nil
  }

  private func handleCode(_ value: String) {
    guard scanning, !value.isEmpty else { return }
    scanning = false
    if let uri = value.hasPrefix("wc:") ? value : URL(string: value).flatMap(DeepLinks.walletConnectURI(from:)) {
      UINotificationFeedbackGenerator().notificationOccurred(.success)
      torch = false
      Task {
        do { try await WalletConnectService.shared.pair(uri: uri); dismiss() }
        catch { alert = .walletConnect(error.localizedDescription) }
      }
      return
    }
    var result = value
    if let components = URLComponents(string: value), components.scheme == "https", let range = components.path.range(of: "/profile/") {
      result = String(components.path[range.upperBound...])
    }
    if value.hasPrefix("ethereum:") || AddressValidation.looksLikeAddress(result) || (!result.hasPrefix("0x") && AddressValidation.getNameService(result) != nil) {
      UINotificationFeedbackGenerator().notificationOccurred(.success)
      torch = false
      onScan(result)
    } else {
      UINotificationFeedbackGenerator().notificationOccurred(.error)
      alert = .invalid
    }
  }
}

private struct ScannerCorners: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let r: CGFloat = 37
    let length: CGFloat = 57
    for transform in [CGAffineTransform.identity,
                      CGAffineTransform(translationX: rect.width, y: 0).scaledBy(x: -1, y: 1),
                      CGAffineTransform(translationX: 0, y: rect.height).scaledBy(x: 1, y: -1),
                      CGAffineTransform(translationX: rect.width, y: rect.height).scaledBy(x: -1, y: -1)] {
      var corner = Path()
      corner.move(to: CGPoint(x: 0, y: length))
      corner.addLine(to: CGPoint(x: 0, y: r))
      corner.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
      corner.addLine(to: CGPoint(x: length, y: 0))
      path.addPath(corner, transform: transform)
    }
    return path
  }
}

private struct ScannerCamera: UIViewRepresentable {
  var active: Bool
  var torch: Bool
  var onCode: (String) -> Void
  var onFailure: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode, onFailure: onFailure) }
  func makeUIView(context: Context) -> PreviewView {
    let view = PreviewView()
    view.preview.session = context.coordinator.session
    view.preview.videoGravity = .resizeAspectFill
    context.coordinator.configure()
    return view
  }
  func updateUIView(_ view: PreviewView, context: Context) {
    context.coordinator.onCode = onCode
    context.coordinator.onFailure = onFailure
    context.coordinator.update(active: active, torch: torch)
  }
  static func dismantleUIView(_ view: PreviewView, coordinator: Coordinator) {
    coordinator.update(active: false, torch: false)
  }

  final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
  }

  final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "rainbow.qr.camera")
    private var device: AVCaptureDevice?
    var onCode: (String) -> Void
    var onFailure: () -> Void

    init(onCode: @escaping (String) -> Void, onFailure: @escaping () -> Void) {
      self.onCode = onCode
      self.onFailure = onFailure
    }

    func configure() {
      queue.async {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) else {
          DispatchQueue.main.async { self.onFailure() }
          return
        }
        let output = AVCaptureMetadataOutput()
        guard self.session.canAddOutput(output) else {
          DispatchQueue.main.async { self.onFailure() }
          return
        }
        self.session.beginConfiguration()
        self.session.addInput(input)
        self.session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        self.session.commitConfiguration()
        self.device = device
      }
    }

    func update(active: Bool, torch: Bool) {
      queue.async {
        if let device = self.device, device.hasTorch {
          do {
            try device.lockForConfiguration()
            device.torchMode = active && torch ? .on : .off
            device.unlockForConfiguration()
          } catch { }
        }
        if active && !self.session.isRunning { self.session.startRunning() }
        else if !active && self.session.isRunning { self.session.stopRunning() }
      }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
      guard let code = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let value = code.stringValue else { return }
      onCode(value)
    }
  }
}
