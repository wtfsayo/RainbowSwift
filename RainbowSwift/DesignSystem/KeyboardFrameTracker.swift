import Observation
import UIKit

/// Current software-keyboard frame in screen coordinates, tracked app-wide from launch.
///
/// react-native-keyboard-controller's KeyboardAvoidingView (KeyboardFixedOpenLayout.tsx:30) reads the keyboard's current
/// state on mount. A view that only listens for frame-change notifications misses a keyboard that was already up when
/// it appeared (e.g. the watch/import input keeps it open while the profile modal presents), so the frame lives here.
@MainActor @Observable
final class KeyboardFrameTracker {
  static let shared = KeyboardFrameTracker()

  /// Top edge of the keyboard; the screen's bottom when hidden.
  private(set) var top: CGFloat = UIScreen.main.bounds.maxY
  private(set) var animationDuration: Double = 0.25

  private var observers: [NSObjectProtocol] = []

  private init() {
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
      guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
      let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
      MainActor.assumeIsolated { self?.update(top: frame.minY, duration: duration) }
    })
    observers.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] note in
      let duration = note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
      MainActor.assumeIsolated { self?.update(top: UIScreen.main.bounds.maxY, duration: duration) }
    })
  }

  /// Starts tracking; call once at launch so the frame is known before any screen needs it.
  func start() {}

  private func update(top: CGFloat, duration: Double) {
    animationDuration = duration
    self.top = top
  }
}
