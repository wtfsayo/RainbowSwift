// Port of src/components/rainbow-toast/RainbowToast.tsx
// RainbowToastDisplay → FullWindowOverlay on iOS; IS_TEST renders in the normal view tree.
import SwiftUI
import UIKit

struct ToastHitRegions: PreferenceKey {
  static var defaultValue: [CGRect] = []
  static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value.append(contentsOf: nextValue()) }
}

struct RainbowToastMount: ViewModifier {
  let app: AppModel
  let router: AppRouter
  let activity: ActivityStore
  let config: RemoteConfigStore
  let theme: String

  func body(content: Content) -> some View {
    if AppEnvironment.isTest {
      content.overlay(alignment: .top) {
        RainbowToastDisplay().environment(app).environment(router).environment(activity).environment(config)
      }
    } else {
      content.background(ToastWindowInstaller(app: app, router: router, activity: activity, config: config, theme: theme)
        .frame(width: 0, height: 0))
    }
  }
}

private final class ToastPassthroughWindow: UIWindow {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let store = RainbowToastStore.shared
    guard store.expanded || store.showingDetails || store.hitRegions.contains(where: { $0.contains(point) }) else { return nil }
    return super.hitTest(point, with: event)
  }
}

private struct ToastWindowInstaller: UIViewRepresentable {
  let app: AppModel
  let router: AppRouter
  let activity: ActivityStore
  let config: RemoteConfigStore
  let theme: String

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeUIView(context: Context) -> AnchorView {
    let view = AnchorView()
    view.isUserInteractionEnabled = false
    view.onWindowChange = { [weak coordinator = context.coordinator, weak view] in
      guard let scene = view?.window?.windowScene else { return }
      coordinator?.install(scene: scene)
    }
    context.coordinator.update(app: app, router: router, activity: activity, config: config, theme: theme)
    return view
  }

  func updateUIView(_ view: AnchorView, context: Context) {
    context.coordinator.update(app: app, router: router, activity: activity, config: config, theme: theme)
    if let scene = view.window?.windowScene { context.coordinator.install(scene: scene) }
  }

  static func dismantleUIView(_ view: AnchorView, coordinator: Coordinator) {
    coordinator.window?.isHidden = true
    coordinator.window = nil
  }

  final class AnchorView: UIView {
    var onWindowChange: (() -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); onWindowChange?() }
  }

  @MainActor final class Coordinator {
    var app: AppModel?
    var router: AppRouter?
    var activity: ActivityStore?
    var config: RemoteConfigStore?
    var theme = "system"
    var window: ToastPassthroughWindow?

    func update(app: AppModel, router: AppRouter, activity: ActivityStore, config: RemoteConfigStore, theme: String) {
      self.app = app
      self.router = router
      self.activity = activity
      self.config = config
      self.theme = theme
    }

    func install(scene: UIWindowScene) {
      guard let app, let router, let activity, let config else { return }
      if window?.windowScene !== scene {
        window?.isHidden = true
        let next = ToastPassthroughWindow(windowScene: scene)
        next.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        next.backgroundColor = .clear
        // The toast window is a separate hierarchy, so every environment object its views read is injected here.
        let host = UIHostingController(rootView: AnyView(
          RainbowToastDisplay().environment(app).environment(router).environment(activity).environment(config)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ))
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
