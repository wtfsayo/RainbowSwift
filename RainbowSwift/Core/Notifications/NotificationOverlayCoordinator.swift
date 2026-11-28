import SwiftUI
import Observation

@MainActor @Observable
final class NotificationOverlayCoordinator {
  var transaction: ActivityRowModel?
  var activityPresented = false
  private(set) var generation = 0
  private var dismissingGeneration: Int?
  private var actionsAfterDismiss: [() -> Void] = []

  @discardableResult func navigationBegan() -> Int {
    generation += 1
    dismissingGeneration = nil
    actionsAfterDismiss.removeAll()
    return generation
  }

  func dismissThen(_ action: @escaping () -> Void) -> Bool {
    let current = generation
    if dismissingGeneration == current {
      actionsAfterDismiss.append(action)
      return true
    }
    guard activityPresented || transaction != nil else { return false }
    dismissingGeneration = current
    actionsAfterDismiss = [action]
    withAnimation(.spring(response: 0.3, dampingFraction: 1), completionCriteria: .removed) {
      activityPresented = false
      transaction = nil
    } completion: { [self] in
      guard dismissingGeneration == current else { return }
      dismissingGeneration = nil
      let actions = actionsAfterDismiss
      actionsAfterDismiss.removeAll()
      actions.forEach { $0() }
    }
    return true
  }
}
