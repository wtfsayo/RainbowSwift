// Port of src/react-native-cool-modals/NativeStackView.tsx and src/navigation/config.tsx
import SwiftUI
import Observation
import UIKit

enum PanModalHeight: Equatable {
  case full, content, fixed(CGFloat)
}

enum PanModalHandleStyle {
  case standard, sheet, slackBlur
}

@MainActor @Observable
final class PanModalKeyboardFrameTracker {
  static let shared = PanModalKeyboardFrameTracker()
  private(set) var frame: CGRect = .zero
  private var observers: [NSObjectProtocol] = []

  private init() {
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
      guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
      MainActor.assumeIsolated { self?.frame = frame }
    })
    observers.append(center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.frame = .zero }
    })
  }
}


private struct PanModalBottomInsetKey: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

private struct PanModalTopInsetKey: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

private struct PanModalDismissKey: EnvironmentKey {
  static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
  var panModalTopInset: CGFloat {
    get { self[PanModalTopInsetKey.self] }
    set { self[PanModalTopInsetKey.self] = newValue }
  }
  var panModalBottomInset: CGFloat {
    get { self[PanModalBottomInsetKey.self] }
    set { self[PanModalBottomInsetKey.self] = newValue }
  }
  var panModalDismiss: () -> Void {
    get { self[PanModalDismissKey.self] }
    set { self[PanModalDismissKey.self] = newValue }
  }
}

private struct PanModalContentHeightKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct PanModalRootHeightKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct PanModalShortHeightKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct PanModalDismissDisabledKey: PreferenceKey {
  static var defaultValue = false
  static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct PanModalDragRegionsKey: PreferenceKey {
  static var defaultValue: [CGRect] = []
  static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value.append(contentsOf: nextValue()) }
}


private struct PanModalContentModifier: ViewModifier {

  func body(content: Content) -> some View {
    content.background {
      GeometryReader { geometry in
        Color.clear
          .preference(key: PanModalContentHeightKey.self, value: geometry.size.height)
      }
    }
  }
}

private struct PanModalDragRegion: ViewModifier {
  func body(content: Content) -> some View {
    content.background {
      GeometryReader { geometry in
        Color.clear.preference(key: PanModalDragRegionsKey.self, value: [geometry.frame(in: .global)])
      }
    }
  }
}

struct PanModalScrollView<Content: View>: View {
  var topPaddingAfterMeasurement: CGFloat = 0
  @ViewBuilder var content: () -> Content

  var body: some View {
    ScrollView {
      content()
        .panModalContent()
        .padding(.top, topPaddingAfterMeasurement)
    }
  }
}

extension View {
  // Use for intrinsic content that is not contained in a PanModalScrollView.
  func panModalContent() -> some View { modifier(PanModalContentModifier()) }

  func panModalDragRegion() -> some View { modifier(PanModalDragRegion()) }

  func panModalShortFormHeight(_ height: CGFloat?) -> some View {
    preference(key: PanModalShortHeightKey.self, value: height ?? 0)
  }

  func panModalDismissDisabled(_ disabled: Bool) -> some View {
    preference(key: PanModalDismissDisabledKey.self, value: disabled)
  }

  func panModalSheet<Item: Identifiable, Sheet: View>(
    item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
    longFormHeight: PanModalHeight = .full, topOffset: CGFloat? = nil,
    cornerRadius: CGFloat = 39, backdropOpacity: Double = 0.7,
    background: Color = RColor.surfacePrimaryElevated, showsHandle: Bool = true, handleStyle: PanModalHandleStyle = .standard,
    allowsDragToDismiss: Bool = true, allowsTapToDismiss: Bool = true, interactWithScrollView: Bool = true,
    shortFormHeight: CGFloat? = nil,
    transitionDuration: Double = 0.35, springDamping: CGFloat = 0.8, avoidsKeyboard: Bool = true,
    @ViewBuilder content: @escaping (Item) -> Sheet
  ) -> some View {
    rainbowFullScreenCover(item: item, onDismiss: onDismiss) { presentedItem in
      PanModalPresentation(longFormHeight: longFormHeight, topOffset: topOffset, cornerRadius: cornerRadius,
                           backdropOpacity: backdropOpacity, background: background, showsHandle: showsHandle, handleStyle: handleStyle,
                           allowsDragToDismiss: allowsDragToDismiss, allowsTapToDismiss: allowsTapToDismiss,
                           interactWithScrollView: interactWithScrollView, shortFormHeight: shortFormHeight,
                           transitionDuration: transitionDuration, springDamping: springDamping, avoidsKeyboard: avoidsKeyboard,
                           canDismiss: { item.wrappedValue?.id == presentedItem.id }) { content(presentedItem) }
        .id(presentedItem.id)
        .transaction { $0.disablesAnimations = false }
        .presentationBackground(.clear)
    }
    .transaction { $0.disablesAnimations = true }
  }

  func panModalSheet<Sheet: View>(
    isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
    longFormHeight: PanModalHeight = .full, topOffset: CGFloat? = nil,
    cornerRadius: CGFloat = 39, backdropOpacity: Double = 0.7,
    background: Color = RColor.surfacePrimaryElevated, showsHandle: Bool = true, handleStyle: PanModalHandleStyle = .standard,
    allowsDragToDismiss: Bool = true, allowsTapToDismiss: Bool = true, interactWithScrollView: Bool = true,
    shortFormHeight: CGFloat? = nil,
    transitionDuration: Double = 0.35, springDamping: CGFloat = 0.8, avoidsKeyboard: Bool = true,
    @ViewBuilder content: @escaping () -> Sheet
  ) -> some View {
    rainbowFullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
      PanModalPresentation(longFormHeight: longFormHeight, topOffset: topOffset, cornerRadius: cornerRadius,
                           backdropOpacity: backdropOpacity, background: background, showsHandle: showsHandle, handleStyle: handleStyle,
                           allowsDragToDismiss: allowsDragToDismiss, allowsTapToDismiss: allowsTapToDismiss,
                           interactWithScrollView: interactWithScrollView, shortFormHeight: shortFormHeight,
                           transitionDuration: transitionDuration, springDamping: springDamping, avoidsKeyboard: avoidsKeyboard,
                           canDismiss: { isPresented.wrappedValue }, content: content)
        .transaction { $0.disablesAnimations = false }
        .presentationBackground(.clear)
    }
    .transaction { $0.disablesAnimations = true }
  }
}

private struct PanModalBackdropProgress: AnimatableModifier {
  var progress: CGFloat
  let targetOpacity: Double

  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    // effects.tsx:171-177 keeps the backdrop fully opaque from progress 0.975.
    content.opacity(targetOpacity * Double(min(1, max(0, progress / 0.975))))
  }
}

private struct PanModalPresentation<Content: View>: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.sheetDismissal) private var sheetDismissal
  @Environment(\.colorScheme) private var colorScheme
  let longFormHeight: PanModalHeight
  let topOffset: CGFloat?
  let cornerRadius: CGFloat
  let backdropOpacity: Double
  let background: Color
  let showsHandle: Bool
  let handleStyle: PanModalHandleStyle
  let allowsDragToDismiss: Bool
  let allowsTapToDismiss: Bool
  let interactWithScrollView: Bool
  let shortFormHeight: CGFloat?
  let transitionDuration: Double
  let springDamping: CGFloat
  let avoidsKeyboard: Bool
  let canDismiss: () -> Bool
  @ViewBuilder let content: () -> Content
  @State private var dragOffset: CGFloat = 0
  /// Gesture-relative state for RN's incremental applyTranslation (PanModalPresentationController.swift:53,611,736-760).
  @State private var lastDragTranslation: CGFloat?
  @State private var dragResistance: CGFloat?
  @GestureState private var backdropDragging = false
  @State private var contentHeight: CGFloat = 0
  @State private var rootHeight: CGFloat = 0
  @State private var measuredShortHeight: CGFloat = 0
  @State private var dismissDisabled = false
  @State private var expanded = false
  @State private var visible = false
  @State private var closing = false
  @State private var presentationGeneration = 0
  @State private var keyboard = KeyboardFrameTracker.shared
  @State private var windowFrame: CGRect = .zero
  @State private var windowSafeAreaInsets: UIEdgeInsets?
  @State private var dragRegions: [CGRect] = []
  @State private var keyboardFrame = PanModalKeyboardFrameTracker.shared

  var body: some View {
    GeometryReader { geometry in
      let overlap = windowFrame.intersection(keyboardFrame.frame)
      let keyboardOverlap = avoidsKeyboard && !overlap.isNull ? overlap.height : 0
      // PanModalPresentationController.swift:461-471 sizes its container from the full window;
      // LayoutHelpers.swift:72-73 places long form at the window's top safe-area inset.
      let topInset = windowSafeAreaInsets?.top ?? geometry.safeAreaInsets.top
      let bottomInset = windowSafeAreaInsets?.bottom ?? geometry.safeAreaInsets.bottom
      let maxHeight = max(0, geometry.size.height - (topOffset ?? topInset) - keyboardOverlap)
      let measuredHeight = contentHeight > 0 ? contentHeight : rootHeight
      let longHeight: CGFloat = {
        switch longFormHeight {
        case .full: return maxHeight
        case .content: return measuredHeight == 0 ? maxHeight : min(measuredHeight, maxHeight)
        case .fixed(let value): return min(max(0, value), maxHeight)
        }
      }()
      let shortHeight = measuredShortHeight > 0 ? measuredShortHeight : (shortFormHeight ?? 0)
      let height = !expanded && shortHeight > 0 ? min(shortHeight, longHeight) : longHeight
      let displayHeight = height + max(0, -dragOffset)
      let sheetOffset = max(0, dragOffset) + (visible ? 0 : displayHeight)
      let sheetProgress = displayHeight > 0 ? 1 - sheetOffset / displayHeight : 0
      let anchoredOffset = height - maxHeight
      let updateDrag: (CGFloat) -> Void = { value in
        guard allowsDragToDismiss && !dismissDisabled else { return }
        // PanModalPresentationController.swift:611: resistance starts at min(long form, current position).
        if lastDragTranslation == nil { dragResistance = min(height - longHeight, dragOffset) }
        let delta = value - (lastDragTranslation ?? 0)
        lastDragTranslation = value
        guard delta != 0 else { return }
        // PanModalPresentationController.swift:736-760 applies each translation increment: undo the asinh
        // resistance, add the delta, re-apply it, and clamp at the anchored position. Movement consumed by the
        // clamp is not remembered, so reversing at the clamp moves the sheet immediately.
        let resistance = dragResistance ?? (height - longHeight)
        let unresisted = dragOffset < resistance ? resistance + 12 * sinh((dragOffset - resistance) / 12) : dragOffset
        let proposed = unresisted + delta
        let next = proposed < resistance ? resistance + 12 * asinh((proposed - resistance) / 12) : proposed
        dragOffset = max(next, min(anchoredOffset, resistance))
      }
      let finishDrag: (CGFloat, CGFloat, Bool) -> Void = { _, velocity, completed in
        finish(velocity: velocity, completed: completed, height: height, longHeight: longHeight, anchoredOffset: anchoredOffset)
      }
      ZStack(alignment: .bottom) {
        // PanModalPresentationController.swift:453 adds the pan recognizer to the container view, so a drag that starts on
        // the dimmed backdrop moves and dismisses the sheet just like one on the sheet itself; a tap dismisses.
        Color.black.modifier(PanModalBackdropProgress(progress: sheetProgress, targetOpacity: backdropOpacity)).ignoresSafeArea()
          .contentShape(Rectangle())
          .onTapGesture { if allowsTapToDismiss && !dismissDisabled { close() } }
          .gesture(DragGesture(coordinateSpace: .global)
            .updating($backdropDragging) { _, active, _ in active = true }
            .onChanged { updateDrag($0.translation.height) }
            .onEnded { finishDrag($0.translation.height, $0.velocity.height, true) })
          .onChange(of: backdropDragging) { _, active in
            if !active && dragOffset != 0 && !closing { finishDrag(0, 0, false) }
          }
          .accessibilityLabel("Dismiss")
          .accessibilityAddTraits(.isButton)
        content()
          .environment(\.panModalTopInset, topInset)
          .environment(\.panModalBottomInset, bottomInset)
          .environment(\.panModalDismiss, { close() })
          .environment(\.dismissThen, { action in
            sheetDismissal?.dismissThen(action) { close() }
          })
          .background(GeometryReader { proxy in
            Color.clear.preference(key: PanModalRootHeightKey.self, value: proxy.size.height)
          })
          .frame(maxWidth: .infinity)
          .frame(height: displayHeight, alignment: .top)
          .background {
            background.contentShape(Rectangle()).onTapGesture {
              if background == .clear && allowsTapToDismiss && !dismissDisabled { close() }
            }
          }
          .overlay(alignment: .top) {
            // SheetHandleFixedToTop.tsx:9-17: SHEET_HANDLE_HEIGHT 5 + DEFAULT_PADDING_VERTICAL 6 * 2 = 17pt header.
            let handleHeight = topOffset == 0 && longFormHeight == .full ? topInset + 12 : 17
            VStack(spacing: 0) {
              ZStack(alignment: .bottom) {
                if showsHandle {
                  Capsule().fill(handleColor)
                    .frame(width: 36, height: 5)
                    .padding(.bottom, topOffset == 0 && longFormHeight == .full ? 0 : 6)
                }
              }
              .frame(maxWidth: .infinity).frame(height: handleHeight)
              .background(showsHandle && topOffset == 0 && longFormHeight == .full ? background : .clear)
              .contentShape(Rectangle())
              if showsHandle && topOffset == 0 && longFormHeight == .full {
                LinearGradient(colors: [background, .clear], startPoint: .top, endPoint: .bottom)
                  .frame(height: 32).allowsHitTesting(false)
              }
            }
            .allowsHitTesting(showsHandle)
          }
          .clipShape(UnevenRoundedRectangle(topLeadingRadius: cornerRadius, topTrailingRadius: cornerRadius))
          // PanModalPresentationController.swift:461-485 keeps a full-screen colored container
          // below the content, covering the bottom edge even during spring movement.
          .background(alignment: .bottom) {
            background.frame(height: geometry.size.height)
              .offset(y: geometry.size.height)
              .allowsHitTesting(false)
          }
          .background(PanModalBodyPan(
            enabled: allowsDragToDismiss && !dismissDisabled && !closing,
            interactWithScrollView: interactWithScrollView,
            expansion: max(0, longHeight - height),
            priorityRegions: dragRegions,
            windowFrameChanged: { frame in
              if windowFrame != frame { DispatchQueue.main.async { windowFrame = frame } }
            },
            windowInsetsChanged: { insets in
              if windowSafeAreaInsets != insets { DispatchQueue.main.async { windowSafeAreaInsets = insets } }
            },
            changed: updateDrag, ended: finishDrag
          ))
          .offset(y: sheetOffset - keyboardOverlap)
          .animation(.easeOut(duration: keyboard.animationDuration), value: keyboardOverlap)
          .onPreferenceChange(PanModalContentHeightKey.self) { contentHeight = $0 }
          .onPreferenceChange(PanModalRootHeightKey.self) { rootHeight = $0 }
          .onPreferenceChange(PanModalShortHeightKey.self) { measuredShortHeight = $0 }
          .onPreferenceChange(PanModalDismissDisabledKey.self) { dismissDisabled = $0 }
          .onPreferenceChange(PanModalDragRegionsKey.self) { dragRegions = $0 }
          .onChange(of: allowsDragToDismiss && !dismissDisabled) { _, allowed in
            if !allowed { withAnimation(animation) { dragOffset = 0 } }
          }
      }
      .background(PanModalStatusBarPan(
        enabled: allowsDragToDismiss && !dismissDisabled && !closing,
        changed: updateDrag,
        ended: finishDrag
      ))
      .ignoresSafeArea()
      .onAppear {
        if closing { closing = false }
        presentationGeneration += 1
        let generation = presentationGeneration
        DispatchQueue.main.async {
          guard presentationGeneration == generation, !closing else { return }
          withAnimation(animation) { visible = true }
        }
      }
      .onDisappear { presentationGeneration += 1 }
    }
    .ignoresSafeArea()
  }

  private func finish(velocity: CGFloat, completed: Bool, height: CGFloat, longHeight: CGFloat, anchoredOffset: CGFloat) {
    let resistance = dragResistance ?? (height - longHeight)
    lastDragTranslation = nil
    dragResistance = nil
    guard !closing else { return }
    guard allowsDragToDismiss && !dismissDisabled else {
      withAnimation(animation) { dragOffset = 0 }
      return
    }
    let position = -height + dragOffset
    let longPosition = -longHeight
    let shortPosition = -height
    // PanModalPresentationController.swift:710-711: cancellation never dismisses.
    if !completed {
      let targetLong = abs(position - longPosition) < abs(position - shortPosition)
      withAnimation(animation) {
        if targetLong { expanded = true }
        dragOffset = 0
      }
      return
    }
    // PanModalPresentationController.swift:795-800 releaseVelocity: upward velocity at the clamp is dropped;
    // otherwise it is attenuated by the derivative of the over-drag resistance.
    let velocity = dragOffset <= min(anchoredOffset, resistance) && velocity < 0
      ? 0 : (dragOffset < resistance ? velocity / cosh((dragOffset - resistance) / 12) : velocity)
    let target: Int
    // PanModalPresentationController.swift:758-760: |v| - 1000 * (1 - snapMovementSensitivity 0.7) > 0.
    if abs(velocity) - 1000 * (1 - 0.7) > 0 {
      if velocity < 0 {
        target = 0
      } else if position < shortPosition && abs(position - longPosition) < abs(position) {
        target = 1
      } else {
        target = 2
      }
    } else {
      let longDistance = abs(position - longPosition)
      let shortDistance = abs(position - shortPosition)
      let hiddenDistance = abs(position)
      target = hiddenDistance <= min(longDistance, shortDistance) ? 2 : (longDistance < shortDistance || longHeight == height ? 0 : 1)
    }
    if target == 2 {
      close()
    } else {
      withAnimation(animation) {
        if target == 0 { expanded = true }
        dragOffset = 0
      }
    }
  }

  private var handleColor: Color {
    switch handleStyle {
    case .standard: colorScheme == .dark ? Color.white.opacity(0.3) : Color.black.opacity(0.3)
    case .sheet: RColor.Legacy.blueGreyDark30
    case .slackBlur: RColor.Legacy.blueGreyDark30.opacity(0.7)
    }
  }

  private var animation: Animation {
    .spring(response: transitionDuration, dampingFraction: Double(springDamping))
  }

  private func close() {
    guard !closing else { return }
    closing = true
    let generation = presentationGeneration
    withAnimation(animation, completionCriteria: .removed) {
      visible = false
    } completion: {
      guard presentationGeneration == generation, canDismiss() else { return }
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { dismiss() }
    }
  }
}

private func isTopmostPresentation(_ view: UIView) -> Bool {
  guard let window = view.window, var controller = window.rootViewController else { return false }
  while let presented = controller.presentedViewController { controller = presented }
  return view.isDescendant(of: controller.view)
}

struct PanModalBodyPan: UIViewRepresentable {
  let enabled: Bool
  let interactWithScrollView: Bool
  let expansion: CGFloat
  let priorityRegions: [CGRect]
  let windowFrameChanged: (CGRect) -> Void
  var windowInsetsChanged: (UIEdgeInsets) -> Void = { _ in }
  let changed: (CGFloat) -> Void
  let ended: (CGFloat, CGFloat, Bool) -> Void

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> ProbeView {
    let view = ProbeView()
    view.isUserInteractionEnabled = false
    view.coordinator = context.coordinator
    return view
  }
  func updateUIView(_ view: ProbeView, context: Context) {
    let coordinator = context.coordinator
    if coordinator.enabled && !enabled { coordinator.cancelInteraction() }
    if coordinator.interactWithScrollView && !interactWithScrollView { coordinator.cancelScrollInteraction() }
    coordinator.enabled = enabled
    coordinator.interactWithScrollView = interactWithScrollView
    coordinator.expansion = expansion
    coordinator.priorityRegions = priorityRegions
    coordinator.windowFrameChanged = windowFrameChanged
    coordinator.windowInsetsChanged = windowInsetsChanged
    coordinator.changed = changed
    coordinator.ended = ended
    coordinator.setRecognizerEnabled(enabled)
    view.attach()
  }
  static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) { coordinator.detach() }

  final class ProbeView: UIView {
    weak var coordinator: Coordinator?
    override func didMoveToWindow() { super.didMoveToWindow(); attach() }
    override func layoutSubviews() { super.layoutSubviews(); attach() }
    func attach() { coordinator?.attach(self) }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var enabled = true
    var interactWithScrollView = true
    var expansion: CGFloat = 0
    var priorityRegions: [CGRect] = []
    var windowFrameChanged: (CGRect) -> Void = { _ in }
    var windowInsetsChanged: (UIEdgeInsets) -> Void = { _ in }
    var changed: (CGFloat) -> Void = { _ in }
    var ended: (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
    private weak var probe: ProbeView?
    private weak var window: UIWindow?
    private weak var touchedView: UIView?
    private weak var scrollView: UIScrollView?
    private var origin: CGFloat?
    private var ownsSheet = false
    private var lastOffset: CGFloat = 0
    private var cancelledForLongPress = false
    private var interactionGeneration = 0
    private lazy var pan: UIPanGestureRecognizer = {
      let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
      recognizer.maximumNumberOfTouches = 1
      recognizer.cancelsTouchesInView = false
      recognizer.delegate = self
      return recognizer
    }()

    func attach(_ view: ProbeView) {
      probe = view
      if window !== view.window {
        detach()
        probe = view
        window = view.window
        window?.addGestureRecognizer(pan)
      }
      if let window {
        windowFrameChanged(window.convert(window.bounds, to: window.screen.coordinateSpace))
        windowInsetsChanged(window.safeAreaInsets)
      }
    }
    func setRecognizerEnabled(_ enabled: Bool) {
      if pan.isEnabled != enabled { pan.isEnabled = enabled }
    }
    func cancelInteraction() {
      guard ownsSheet else { return }
      ownsSheet = false
      origin = nil
      interactionGeneration += 1
      let generation = interactionGeneration
      let callback = ended
      DispatchQueue.main.async { [weak self] in
        guard let self, self.window != nil, self.interactionGeneration == generation else { return }
        callback(0, 0, false)
      }
    }
    func cancelScrollInteraction() {
      if scrollView != nil { cancelInteraction() }
    }
    func detach() {
      cancelInteraction()
      interactionGeneration += 1
      window?.removeGestureRecognizer(pan)
      window = nil
      touchedView = nil
      scrollView = nil
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
      guard enabled, let probe, let window, isTopmostPresentation(probe) else { return false }
      let point = touch.location(in: window)
      guard point.y >= window.safeAreaInsets.top,
            probe.convert(probe.bounds, to: window).contains(point) else { return false }
      let prioritized = priorityRegions.contains { $0.contains(point) }
      var ancestor = touch.view
      var control = false
      var nearestScroll: UIScrollView?
      while let view = ancestor, view !== window {
        if view is UITextView { return false }
        if view is UIControl { control = true }
        if nearestScroll == nil, let scroll = view as? UIScrollView, scroll.isScrollEnabled,
           scroll.alwaysBounceVertical || scroll.contentSize.height > scroll.bounds.height + 1 ||
             scroll.contentSize.width <= scroll.bounds.width + 1 {
          nearestScroll = scroll
        }
        ancestor = view.superview
      }
      if nearestScroll == nil, !prioritized, !control, let hitView = touch.view, hitView !== window {
        nearestScroll = scrollView(at: point, in: hitView, window: window)
      }
      if let nearestScroll, !prioritized {
        guard interactWithScrollView else { return false }
        let top = -nearestScroll.adjustedContentInset.top
        guard expansion > 0 || nearestScroll.contentOffset.y <= top + 1 else { return false }
        scrollView = nearestScroll
      } else {
        guard !control else { return false }
        scrollView = nil
      }
      touchedView = touch.view
      cancelledForLongPress = false
      ownsSheet = false
      interactionGeneration += 1
      origin = nil
      lastOffset = 0
      return true
    }

    private func scrollView(at point: CGPoint, in view: UIView, window: UIWindow) -> UIScrollView? {
      guard !view.isHidden, view.alpha > 0.01, view.isUserInteractionEnabled,
            view.bounds.contains(view.convert(point, from: window)) else { return nil }
      for child in view.subviews.reversed() {
        if let scroll = scrollView(at: point, in: child, window: window) { return scroll }
      }
      guard let scroll = view as? UIScrollView, scroll.isScrollEnabled,
            scroll.alwaysBounceVertical || scroll.contentSize.height > scroll.bounds.height + 1 ||
              scroll.contentSize.width <= scroll.bounds.width + 1 else { return nil }
      return scroll
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      let velocity = pan.velocity(in: window)
      return enabled && velocity.y != 0 && abs(velocity.y) > abs(velocity.x) && !hasActiveLongPress
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

    private var hasActiveLongPress: Bool {
      var ancestor = touchedView
      while let view = ancestor, view !== window {
        if view.gestureRecognizers?.contains(where: {
          $0 is UILongPressGestureRecognizer && ($0.state == .began || $0.state == .changed)
        }) == true { return true }
        ancestor = view.superview
      }
      return false
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
      guard let probe, isTopmostPresentation(probe) else {
        cancelInteraction()
        return
      }
      if hasActiveLongPress && !cancelledForLongPress {
        cancelledForLongPress = true
        if ownsSheet { ended(0, 0, false); ownsSheet = false }
      }
      guard !cancelledForLongPress && enabled else { return }
      let translation = pan.translation(in: window).y
      switch pan.state {
      case .began:
        if let scrollView {
          let top = -scrollView.adjustedContentInset.top
          origin = scrollView.contentOffset.y <= top + 1 ? 0 : nil
        } else {
          origin = 0
        }
      case .changed:
        guard let scrollView else {
          ownsSheet = true
          lastOffset = translation
          changed(translation)
          return
        }
        guard interactWithScrollView else { return }
        let top = -scrollView.adjustedContentInset.top
        let velocity = pan.velocity(in: window)
        if origin == nil && scrollView.contentOffset.y <= top + 1 && velocity.y > 0 {
          origin = translation
        }
        guard let origin else { return }
        let offset = translation - origin
        if !ownsSheet {
          guard scrollView.contentOffset.y <= top + 1,
                offset > 0 || (offset < 0 && expansion > 0) else { return }
          ownsSheet = true
        }
        if offset <= 0 && expansion == 0 {
          changed(0)
          scrollView.contentOffset.y = max(top, top - offset)
          ownsSheet = false
          self.origin = nil
          return
        }
        lastOffset = offset
        changed(lastOffset)
        scrollView.contentOffset.y = top + max(0, -offset - expansion)
      case .ended, .cancelled, .failed:
        if ownsSheet { ended(lastOffset, pan.velocity(in: window).y, pan.state == .ended) }
        ownsSheet = false
        origin = nil
      default: break
      }
    }
  }
}

// PanModalPresentationController.swift:453 installs its recognizer on the full-screen container.
// SwiftUI's safe-area-sized host cannot hit-test the status bar, so observe that region on its window.
private struct PanModalStatusBarPan: UIViewRepresentable {
  let enabled: Bool
  let changed: (CGFloat) -> Void
  let ended: (CGFloat, CGFloat, Bool) -> Void

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> ProbeView {
    let view = ProbeView()
    view.isUserInteractionEnabled = false
    view.coordinator = context.coordinator
    return view
  }
  func updateUIView(_ view: ProbeView, context: Context) {
    if context.coordinator.enabled && !enabled { context.coordinator.cancelInteraction() }
    context.coordinator.enabled = enabled
    context.coordinator.changed = changed
    context.coordinator.ended = ended
    context.coordinator.setRecognizerEnabled(enabled)
    view.attach()
  }
  static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) { coordinator.detach() }

  final class ProbeView: UIView {
    weak var coordinator: Coordinator?
    override func didMoveToWindow() { super.didMoveToWindow(); attach() }
    func attach() { coordinator?.attach(self) }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var enabled = true
    var changed: (CGFloat) -> Void = { _ in }
    var ended: (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
    private weak var probe: ProbeView?
    private weak var window: UIWindow?
    private var ownsSheet = false
    private var interactionGeneration = 0
    private lazy var pan: UIPanGestureRecognizer = {
      let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
      recognizer.maximumNumberOfTouches = 1
      recognizer.cancelsTouchesInView = false
      recognizer.delegate = self
      return recognizer
    }()
    func attach(_ view: ProbeView) {
      probe = view
      guard window !== view.window else { return }
      detach()
      probe = view
      window = view.window
      window?.addGestureRecognizer(pan)
    }
    func setRecognizerEnabled(_ enabled: Bool) {
      if pan.isEnabled != enabled { pan.isEnabled = enabled }
    }
    func cancelInteraction() {
      guard ownsSheet else { return }
      ownsSheet = false
      interactionGeneration += 1
      let generation = interactionGeneration
      let callback = ended
      DispatchQueue.main.async { [weak self] in
        guard let self, self.window != nil, self.interactionGeneration == generation else { return }
        callback(0, 0, false)
      }
    }
    func detach() {
      cancelInteraction()
      interactionGeneration += 1
      window?.removeGestureRecognizer(pan)
      window = nil
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
      guard enabled, let window, let probe, isTopmostPresentation(probe) else { return false }
      guard touch.location(in: window).y < window.safeAreaInsets.top else { return false }
      interactionGeneration += 1
      return true
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      let velocity = pan.velocity(in: window)
      return enabled && abs(velocity.y) > abs(velocity.x)
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
      guard enabled, let probe, isTopmostPresentation(probe) else {
        cancelInteraction()
        return
      }
      let offset = pan.translation(in: window).y
      switch pan.state {
      case .changed:
        ownsSheet = true
        changed(offset)
      case .ended, .cancelled, .failed:
        if ownsSheet { ended(offset, pan.velocity(in: window).y, pan.state == .ended) }
        ownsSheet = false
      default: break
      }
    }
  }
}

