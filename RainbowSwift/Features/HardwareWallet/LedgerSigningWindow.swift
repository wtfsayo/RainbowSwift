// Port of src/features/hardware-wallet/navigation/HardwareWalletTxNavigator.tsx
// └── Full-window hardware transaction navigator → 534pt cool modal → signing states.
import SwiftUI
import UIKit

struct LedgerSigningWindowInstaller: UIViewRepresentable {
  let theme: String

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> Anchor {
    let view = Anchor()
    view.isUserInteractionEnabled = false
    view.onWindowChange = { [weak view, weak coordinator = context.coordinator] in
      guard let scene = view?.window?.windowScene else { return }
      coordinator?.install(scene: scene)
    }
    context.coordinator.theme = theme
    return view
  }

  func updateUIView(_ view: Anchor, context: Context) {
    context.coordinator.theme = theme
    if let scene = view.window?.windowScene { context.coordinator.install(scene: scene) }
  }

  static func dismantleUIView(_ view: Anchor, coordinator: Coordinator) {
    coordinator.window?.isHidden = true
    coordinator.window = nil
  }

  final class Anchor: UIView {
    var onWindowChange: (() -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); onWindowChange?() }
  }

  @MainActor final class Coordinator {
    var theme = "system"
    var window: UIWindow?
    func install(scene: UIWindowScene) {
      if window?.windowScene !== scene {
        window?.isHidden = true
        let next = SigningWindow(windowScene: scene)
        next.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 2)
        next.backgroundColor = .clear
        let host = UIHostingController(rootView: LedgerSigningWindowContent())
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        next.rootViewController = host
        next.isHidden = false
        window = next
      }
      window?.overrideUserInterfaceStyle = theme == "dark" ? .dark : theme == "light" ? .light : .unspecified
    }
  }
}

private final class SigningWindow: UIWindow {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard LedgerSigningState.shared.presented else { return nil }
    return super.hitTest(point, with: event)
  }
}

private struct LedgerSigningWindowContent: View {
  @ObservedObject private var state = LedgerSigningState.shared
  var body: some View {
    // Routes.ios.tsx:249-252; config.tsx:373-383 leaves scroll interaction at its native default.
    Color.clear.panModalSheet(isPresented: $state.presented, onDismiss: { state.cancel() },
      longFormHeight: .fixed(534), backdropOpacity: 1, background: RColor.surfaceSecondary,
      handleStyle: .sheet, transitionDuration: 0.2, springDamping: 1) {
        LedgerSigningSheet(state: state)
      }
  }
}
