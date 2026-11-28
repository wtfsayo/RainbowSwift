// Port of src/react-native-cool-modals/NativeStackView.tsx and src/navigation/config.tsx
import SwiftUI
import UIKit

enum PanModalHeight: Equatable {
  case full, content
}

enum PanModalHandleStyle {
  case standard, sheet, slackBlur
}

private struct PanModalHandlers {
  var changed: (CGFloat) -> Void = { _ in }
  var ended: (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
}

private struct PanModalHandlersKey: EnvironmentKey {
  static let defaultValue = PanModalHandlers()
}

private struct PanModalBottomInsetKey: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

private struct PanModalDismissKey: EnvironmentKey {
  static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
  var panModalBottomInset: CGFloat {
    get { self[PanModalBottomInsetKey.self] }
    set { self[PanModalBottomInsetKey.self] = newValue }
  }
  var panModalDismiss: () -> Void {
    get { self[PanModalDismissKey.self] }
    set { self[PanModalDismissKey.self] = newValue }
  }
  fileprivate var panModalHandlers: PanModalHandlers {
    get { self[PanModalHandlersKey.self] }
    set { self[PanModalHandlersKey.self] = newValue }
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

private struct PanModalContentModifier: ViewModifier {
  @Environment(\.panModalHandlers) private var handlers

  func body(content: Content) -> some View {
    content.background {
      GeometryReader { geometry in
        PanModalScrollProbe(handlers: handlers)
          .preference(key: PanModalContentHeightKey.self, value: geometry.size.height)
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

  func panModalSheet<Item: Identifiable, Sheet: View>(
    item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
    longFormHeight: PanModalHeight = .full, topOffset: CGFloat? = nil,
    cornerRadius: CGFloat = 39, backdropOpacity: Double = 0.7,
    background: Color = RColor.surfacePrimaryElevated, showsHandle: Bool = true, handleStyle: PanModalHandleStyle = .standard,
    transitionDuration: Double = 0.35, springDamping: CGFloat = 0.8, avoidsKeyboard: Bool = false,
    @ViewBuilder content: @escaping (Item) -> Sheet
  ) -> some View {
    rainbowFullScreenCover(item: item, onDismiss: onDismiss) { item in
      PanModalPresentation(longFormHeight: longFormHeight, topOffset: topOffset, cornerRadius: cornerRadius,
                           backdropOpacity: backdropOpacity, background: background, showsHandle: showsHandle, handleStyle: handleStyle,
                           transitionDuration: transitionDuration, springDamping: springDamping, avoidsKeyboard: avoidsKeyboard) { content(item) }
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
    transitionDuration: Double = 0.35, springDamping: CGFloat = 0.8, avoidsKeyboard: Bool = false,
    @ViewBuilder content: @escaping () -> Sheet
  ) -> some View {
    rainbowFullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
      PanModalPresentation(longFormHeight: longFormHeight, topOffset: topOffset, cornerRadius: cornerRadius,
                           backdropOpacity: backdropOpacity, background: background, showsHandle: showsHandle, handleStyle: handleStyle,
                           transitionDuration: transitionDuration, springDamping: springDamping, avoidsKeyboard: avoidsKeyboard, content: content)
        .transaction { $0.disablesAnimations = false }
        .presentationBackground(.clear)
    }
    .transaction { $0.disablesAnimations = true }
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
  let transitionDuration: Double
  let springDamping: CGFloat
  let avoidsKeyboard: Bool
  @ViewBuilder let content: () -> Content
  @State private var dragOffset: CGFloat = 0
  @State private var contentHeight: CGFloat = 0
  @State private var rootHeight: CGFloat = 0
  @State private var visible = false
  @State private var closing = false
  @State private var keyboard = KeyboardFrameTracker.shared

  var body: some View {
    GeometryReader { geometry in
      let maxHeight = max(0, geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom - (topOffset ?? geometry.safeAreaInsets.top))
      let measuredHeight = contentHeight > 0 ? contentHeight : rootHeight
      let height = longFormHeight == .full || measuredHeight == 0 ? maxHeight : min(measuredHeight, maxHeight)
      ZStack(alignment: .bottom) {
        // PanModalPresentationController.swift:453 adds the pan recognizer to the container view, so a drag that starts on
        // the dimmed backdrop moves and dismisses the sheet just like one on the sheet itself; a tap dismisses.
        Color.black.opacity(visible ? backdropOpacity : 0).ignoresSafeArea()
          .contentShape(Rectangle())
          .onTapGesture { close() }
          .gesture(DragGesture(coordinateSpace: .global)
            .onChanged { dragOffset = max(0, $0.translation.height) }
            .onEnded { finish(offset: $0.translation.height, velocity: $0.velocity.height, completed: true, height: height) })
          .accessibilityLabel("Dismiss")
          .accessibilityAddTraits(.isButton)
        content()
          .environment(\.panModalBottomInset, geometry.safeAreaInsets.bottom)
          .environment(\.panModalDismiss, { close() })
          .environment(\.dismissThen, { action in
            sheetDismissal?.dismissThen(action) { close() }
          })
          .environment(\.panModalHandlers, PanModalHandlers(
            changed: { dragOffset = $0 },
            ended: { offset, velocity, completed in finish(offset: offset, velocity: velocity, completed: completed, height: height) }
          ))
          .background(GeometryReader { proxy in
            Color.clear.preference(key: PanModalRootHeightKey.self, value: proxy.size.height)
          })
          .frame(maxWidth: .infinity)
          .frame(height: height, alignment: .top)
          .background(background)
          .overlay(alignment: .top) {
            // SheetHandleFixedToTop.tsx:9-17: SHEET_HANDLE_HEIGHT 5 + DEFAULT_PADDING_VERTICAL 6 * 2 = 17pt header.
            let handleHeight = topOffset == 0 && longFormHeight == .full ? geometry.safeAreaInsets.top + 12 : 17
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
              .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { dragOffset = max(0, $0.translation.height) }
                .onEnded { finish(offset: $0.translation.height, velocity: $0.velocity.height, completed: true, height: height) })
              if showsHandle && topOffset == 0 && longFormHeight == .full {
                LinearGradient(colors: [background, .clear], startPoint: .top, endPoint: .bottom)
                  .frame(height: 32).allowsHitTesting(false)
              }
            }
          }
          .clipShape(UnevenRoundedRectangle(topLeadingRadius: cornerRadius, topTrailingRadius: cornerRadius))
          .offset(y: dragOffset + (visible ? 0 : height) - (avoidsKeyboard ? max(0, UIScreen.main.bounds.maxY - keyboard.top) : 0))
          .animation(.easeOut(duration: keyboard.animationDuration), value: avoidsKeyboard ? keyboard.top : 0)
          .onPreferenceChange(PanModalContentHeightKey.self) { contentHeight = $0 }
          .onPreferenceChange(PanModalRootHeightKey.self) { rootHeight = $0 }
      }
      .background(PanModalStatusBarPan(
        changed: { dragOffset = max(0, $0) },
        ended: { offset, velocity, completed in
          finish(offset: offset, velocity: velocity, completed: completed, height: height)
        }
      ))
      .ignoresSafeArea()
      .onAppear {
        DispatchQueue.main.async {
          guard !closing else { return }
          withAnimation(animation) { visible = true }
        }
      }
    }
    .ignoresSafeArea(.keyboard, edges: .bottom)
  }

  private func finish(offset: CGFloat, velocity: CGFloat, completed: Bool, height: CGFloat) {
    // PanModalPresentationController:650-700,758-760, snapMovementSensitivity = 0.7.
    if completed && (abs(velocity) > 300 ? velocity > 0 : offset >= height / 2) {
      close()
    } else {
      withAnimation(animation) { dragOffset = 0 }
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
    withAnimation(animation, completionCriteria: .removed) {
      visible = false
    } completion: {
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { dismiss() }
    }
  }
}

// PanModalPresentationController.swift:453 installs its recognizer on the full-screen container.
// SwiftUI's safe-area-sized host cannot hit-test the status bar, so observe that region on its window.
private struct PanModalStatusBarPan: UIViewRepresentable {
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
    context.coordinator.changed = changed
    context.coordinator.ended = ended
    view.attach()
  }
  static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) { coordinator.detach() }

  final class ProbeView: UIView {
    weak var coordinator: Coordinator?
    override func didMoveToWindow() { super.didMoveToWindow(); attach() }
    func attach() { coordinator?.attach(to: window) }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var changed: (CGFloat) -> Void = { _ in }
    var ended: (CGFloat, CGFloat, Bool) -> Void = { _, _, _ in }
    private weak var window: UIWindow?
    private lazy var pan: UIPanGestureRecognizer = {
      let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
      recognizer.maximumNumberOfTouches = 1
      recognizer.cancelsTouchesInView = false
      recognizer.delegate = self
      return recognizer
    }()
    func attach(to window: UIWindow?) {
      guard self.window !== window else { return }
      detach()
      self.window = window
      window?.addGestureRecognizer(pan)
    }
    func detach() {
      window?.removeGestureRecognizer(pan)
      window = nil
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
      guard let window else { return false }
      return touch.location(in: window).y < window.safeAreaInsets.top
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
      let offset = pan.translation(in: window).y
      switch pan.state {
      case .changed: changed(offset)
      case .ended, .cancelled, .failed: ended(offset, pan.velocity(in: window).y, pan.state == .ended)
      default: break
      }
    }
  }
}

private struct PanModalScrollProbe: UIViewRepresentable {
  let handlers: PanModalHandlers
  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeUIView(context: Context) -> ProbeView {
    let view = ProbeView()
    view.isUserInteractionEnabled = false
    view.coordinator = context.coordinator
    return view
  }
  func updateUIView(_ view: ProbeView, context: Context) {
    context.coordinator.handlers = handlers
    view.attach()
  }
  static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) { coordinator.detach() }

  final class ProbeView: UIView {
    weak var coordinator: Coordinator?
    override func didMoveToWindow() { super.didMoveToWindow(); attach() }
    override func layoutSubviews() { super.layoutSubviews(); attach() }
    func attach() {
      var ancestor = superview
      while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
      if let scrollView = ancestor as? UIScrollView { coordinator?.attach(to: scrollView) }
    }
  }

  final class Coordinator: NSObject {
    var handlers = PanModalHandlers()
    private weak var scrollView: UIScrollView?
    private var startTranslation: CGFloat?
    func attach(to scrollView: UIScrollView) {
      guard self.scrollView !== scrollView else { return }
      detach()
      self.scrollView = scrollView
      scrollView.panGestureRecognizer.addTarget(self, action: #selector(handlePan(_:)))
    }
    func detach() {
      scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(handlePan(_:)))
      scrollView = nil
      startTranslation = nil
    }
    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
      guard let scrollView else { return }
      // Window coordinates remain stationary while the sheet follows the finger.
      let space = scrollView.window
      let top = -scrollView.adjustedContentInset.top
      let translation = pan.translation(in: space).y
      switch pan.state {
      case .began:
        startTranslation = scrollView.contentOffset.y <= top + 1 ? 0 : nil
      case .changed:
        let velocity = pan.velocity(in: space)
        if startTranslation == nil, scrollView.contentOffset.y <= top + 1,
           velocity.y > 0, abs(velocity.y) > abs(velocity.x) { startTranslation = translation }
        if let startTranslation {
          let offset = max(0, translation - startTranslation)
          if offset > 0 { scrollView.contentOffset.y = top; handlers.changed(offset) }
        }
      case .ended, .cancelled, .failed:
        if let startTranslation { handlers.ended(max(0, translation - startTranslation), pan.velocity(in: space).y, pan.state == .ended) }
        startTranslation = nil
      default: break
      }
    }
  }
}
