import SwiftUI
import UIKit

struct OverlayWindowInstaller: UIViewRepresentable {
  let theme: String
  let makeWindow: (UIWindowScene) -> UIWindow
  let content: AnyView

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> Anchor {
    let view = Anchor()
    view.isUserInteractionEnabled = false
    view.onWindowChange = { [weak view, weak coordinator = context.coordinator] in
      guard let scene = view?.window?.windowScene else { return }
      coordinator?.install(scene: scene)
    }
    context.coordinator.update(theme: theme, makeWindow: makeWindow, content: content)
    return view
  }

  func updateUIView(_ view: Anchor, context: Context) {
    context.coordinator.update(theme: theme, makeWindow: makeWindow, content: content)
    if let scene = view.window?.windowScene { context.coordinator.install(scene: scene) }
  }

  static func dismantleUIView(_ view: Anchor, coordinator: Coordinator) {
    coordinator.window?.isHidden = true
    coordinator.window = nil
    coordinator.host = nil
  }

  final class Anchor: UIView {
    var onWindowChange: (() -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); onWindowChange?() }
  }

  @MainActor final class Coordinator {
    var window: UIWindow?
    var host: UIHostingController<AnyView>?
    private var theme = "system"
    private var makeWindow: ((UIWindowScene) -> UIWindow)?
    private var content: AnyView?

    func update(theme: String, makeWindow: @escaping (UIWindowScene) -> UIWindow, content: AnyView) {
      self.theme = theme
      self.makeWindow = makeWindow
      self.content = content
      host?.rootView = content
      window?.overrideUserInterfaceStyle = theme == "dark" ? .dark : theme == "light" ? .light : .unspecified
    }

    func install(scene: UIWindowScene) {
      guard let makeWindow, let content else { return }
      if window?.windowScene !== scene {
        window?.isHidden = true
        let next = makeWindow(scene)
        next.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        next.backgroundColor = .clear
        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        next.rootViewController = host
        next.isHidden = false
        self.host = host
        window = next
      }
      window?.overrideUserInterfaceStyle = theme == "dark" ? .dark : theme == "light" ? .light : .unspecified
    }
  }
}
