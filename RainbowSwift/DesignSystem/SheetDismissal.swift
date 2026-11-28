import SwiftUI

@MainActor
final class SheetDismissal {
  private var completion: (() -> Void)?

  func dismissThen(_ action: @escaping () -> Void, dismiss: () -> Void) {
    completion = action
    dismiss()
  }

  func didDismiss() {
    let action = completion
    completion = nil
    action?()
  }

  func cancel() { completion = nil }
}

private struct SheetDismissalKey: EnvironmentKey {
  static let defaultValue: SheetDismissal? = nil
}

private struct DismissThenKey: EnvironmentKey {
  static let defaultValue: (@escaping () -> Void) -> Void = { $0() }
}

extension EnvironmentValues {
  var sheetDismissal: SheetDismissal? {
    get { self[SheetDismissalKey.self] }
    set { self[SheetDismissalKey.self] = newValue }
  }

  var dismissThen: (@escaping () -> Void) -> Void {
    get { self[DismissThenKey.self] }
    set { self[DismissThenKey.self] = newValue }
  }
}

private struct DismissalContent<Content: View>: View {
  @Environment(\.dismiss) private var dismiss
  let coordinator: SheetDismissal
  let content: Content

  var body: some View {
    content
      .environment(\.sheetDismissal, coordinator)
      .environment(\.dismissThen, { action in coordinator.dismissThen(action) { dismiss() } })
  }
}

private struct BooleanSheetModifier<Sheet: View>: ViewModifier {
  @Binding var isPresented: Bool
  let fullScreen: Bool
  let onDismiss: (() -> Void)?
  let sheet: () -> Sheet
  @State private var coordinator = SheetDismissal()

  func body(content: Content) -> some View {
    let dismissed = { onDismiss?(); coordinator.didDismiss() }
    if fullScreen {
      content.fullScreenCover(isPresented: $isPresented, onDismiss: dismissed) {
        DismissalContent(coordinator: coordinator, content: sheet())
      }
    } else {
      content.sheet(isPresented: $isPresented, onDismiss: dismissed) {
        DismissalContent(coordinator: coordinator, content: sheet())
      }
    }
  }
}

private struct ItemSheetModifier<Item: Identifiable, Sheet: View>: ViewModifier {
  @Binding var item: Item?
  let fullScreen: Bool
  let onDismiss: (() -> Void)?
  let sheet: (Item) -> Sheet
  @State private var coordinator = SheetDismissal()

  func body(content: Content) -> some View {
    let dismissed = { onDismiss?(); coordinator.didDismiss() }
    if fullScreen {
      content.fullScreenCover(item: $item, onDismiss: dismissed) { item in
        DismissalContent(coordinator: coordinator, content: sheet(item))
      }
    } else {
      content.sheet(item: $item, onDismiss: dismissed) { item in
        DismissalContent(coordinator: coordinator, content: sheet(item))
      }
    }
  }
}

extension View {
  func rainbowSheet<Sheet: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                @ViewBuilder content: @escaping () -> Sheet) -> some View {
    modifier(BooleanSheetModifier(isPresented: isPresented, fullScreen: false, onDismiss: onDismiss, sheet: content))
  }

  func rainbowSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                     @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
    modifier(ItemSheetModifier(item: item, fullScreen: false, onDismiss: onDismiss, sheet: content))
  }

  func rainbowFullScreenCover<Sheet: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                          @ViewBuilder content: @escaping () -> Sheet) -> some View {
    modifier(BooleanSheetModifier(isPresented: isPresented, fullScreen: true, onDismiss: onDismiss, sheet: content))
  }

  func rainbowFullScreenCover<Item: Identifiable, Sheet: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                               @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
    modifier(ItemSheetModifier(item: item, fullScreen: true, onDismiss: onDismiss, sheet: content))
  }
}
