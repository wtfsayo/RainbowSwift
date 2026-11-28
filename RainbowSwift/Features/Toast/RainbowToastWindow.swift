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
    // RN RainbowToast.tsx:146-148 avoids FullWindowOverlay in tests.
    if AppEnvironment.isTest {
      content.overlay(alignment: .top) {
        RainbowToastDisplay().environment(app).environment(router).environment(activity).environment(config)
      }
    } else {
      content.background(OverlayWindowInstaller(theme: theme, makeWindow: { ToastPassthroughWindow(windowScene: $0) },
        content: AnyView(RainbowToastDisplay().environment(app).environment(router).environment(activity).environment(config)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))).frame(width: 0, height: 0))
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

