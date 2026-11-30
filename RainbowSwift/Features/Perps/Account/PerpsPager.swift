// Port of src/features/perps/screens/PerpsNavigator.tsx
import SwiftUI
import UIKit

private enum PerpsPage: Int, Hashable {
  case account, search, newPosition
}

struct PerpsPager: View {
  @Environment(AppModel.self) private var app
  @Environment(PerpsStore.self) private var store
  @Environment(PerpsPollingState.self) private var polling
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalTopInset) private var topInset
  var destination: AppRouter.PerpsDestination?
  var initialPosition: String? = nil
  @Binding var requestedPosition: String?
  var onOpenMarket: (String, PerpsMarket?) -> Void
  @State private var page: PerpsPage = .account
  @State private var history: [PerpsPage] = []
  @State private var future: [PerpsPage] = []
  @State private var keyboard = KeyboardFrameTracker.shared
  @State private var drag: CGFloat = 0
  @State private var choosingPosition = false
  @State private var selectedSymbol: String?
  @State private var positionReset = 0
  @State private var didInitializeDestination = false
  @State private var query = ""
  @FocusState private var searchFocused: Bool
  @State private var showingHistory = false

  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        navbar
        GeometryReader { pager in
          ZStack(alignment: .bottom) {
            ZStack {
              PerpsAccountScreen(onSearch: { choose in
                choosingPosition = choose
                navigate(.search)
              }, onOpenMarket: onOpenMarket)
              .offset(x: offset(for: .account, width: pager.size.width))
              .allowsHitTesting(page == .account)
              .accessibilityHidden(page != .account)

              PerpsSearchScreen(
                choosePosition: choosingPosition,
                onPositionCreated: nil,
                externalQuery: $query,
                onBack: { goBack(fallback: .account) },
                onSelectMarket: { symbol in
                  // hlNewPositionStore.ts:84-89 resets the form on every market selection.
                  positionReset += 1
                  selectedSymbol = symbol
                  navigate(.newPosition)
                },
                onOpenMarket: onOpenMarket,
                hideFooter: true
              )
              .offset(x: offset(for: .search, width: pager.size.width))
              .allowsHitTesting(page == .search)
              .accessibilityHidden(page != .search)

              if let selectedSymbol {
                PerpsNewPositionScreen(symbol: selectedSymbol, onSuccess: {
                  navigate(.account)
                }, onBack: {
                  goBack(fallback: .search)
                })
                .id(positionReset)
                .offset(x: offset(for: .newPosition, width: pager.size.width))
                .allowsHitTesting(page == .newPosition)
                .accessibilityHidden(page != .newPosition)
              }
            }
            .frame(width: pager.size.width, height: pager.size.height)
            .clipped()
            .contentShape(Rectangle())
            .background(PagerPanRecognizer(
              canBegin: { velocity in
                abs(velocity.x) > abs(velocity.y) &&
                  (velocity.x > 0 ? backTarget != nil : forwardTarget != nil)
              },
              onChange: { translation in
                drag = max(-pager.size.width, min(pager.size.width, translation))
              },
              onEnd: { translation, velocity, cancelled in
                finishGesture(translation: translation, velocity: velocity, width: pager.size.width, cancelled: cancelled)
              }
            ))

            if page == .search {
              searchFooter
                .offset(y: -max(0, geometry.frame(in: .global).maxY - keyboard.top + 6 - max(geometry.safeAreaInsets.bottom, 20)))
                .animation(.easeOut(duration: keyboard.animationDuration), value: keyboard.top)
                .transition(.opacity)
            }
          }
        }
      }
      .ignoresSafeArea(.keyboard, edges: .bottom)
    }
    .panModalSheet(isPresented: $showingHistory, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1, background: perpsBackground, transitionDuration: 0.3, springDamping: 1) { PerpsTradeHistoryScreen() }
    .onAppear {
      polling.isNewPositionScreenActive = page == .newPosition
      guard !didInitializeDestination else { return }
      didInitializeDestination = true
      if case .search = destination { navigate(.search) }
      if case .searchNewPosition = destination { choosingPosition = true; navigate(.search) }
      if let initialPosition { positionReset += 1; selectedSymbol = initialPosition; navigate(.newPosition) }
    }
    .onChange(of: requestedPosition) { _, symbol in
      guard let symbol else { return }
      positionReset += 1
      selectedSymbol = symbol
      navigate(.newPosition)
      requestedPosition = nil
    }
    .onDisappear { polling.isNewPositionScreenActive = false }
  }

  private var backTarget: PerpsPage? {
    if let previous = history.last, previous.rawValue < page.rawValue { return previous }
    return PerpsPage(rawValue: page.rawValue - 1)
  }

  private var forwardTarget: PerpsPage? {
    guard let next = future.last, next.rawValue > page.rawValue else { return nil }
    return next
  }

  private func offset(for item: PerpsPage, width: CGFloat) -> CGFloat {
    let target = drag > 0 ? backTarget : forwardTarget
    let movement = target == nil ? 0 : drag
    if item == page { return movement }
    if item == target { return (item.rawValue < page.rawValue ? -width : width) + movement }
    return item.rawValue < page.rawValue ? -width : width
  }

  private func finishGesture(translation: CGFloat, velocity: CGFloat, width: CGFloat, cancelled: Bool) {
    let target = translation > 0 ? backTarget : forwardTarget
    let direction: CGFloat = translation > 0 ? 1 : -1
    let commit = !cancelled && width > 0 && target != nil &&
      (velocity * direction > 300 || (velocity * direction >= -300 && abs(translation) >= width / 2))
    withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70, initialVelocity: 0)) { drag = 0 }
    guard commit, let target else { return }
    if history.last == target { goBack(fallback: target) }
    else if future.last == target { goForward() }
    else { navigate(target) }
  }

  private func navigate(_ destination: PerpsPage) {
    guard destination != page else { return }
    history.append(page)
    future.removeAll()
    changePage(destination)
  }

  private func goBack(fallback: PerpsPage) {
    let destination: PerpsPage
    if let previous = history.popLast() {
      future.append(page)
      destination = previous
    } else {
      future.removeAll()
      destination = fallback
      if fallback == .search { choosingPosition = true }
    }
    changePage(destination)
  }

  private func goForward() {
    guard let destination = future.popLast() else { return }
    history.append(page)
    changePage(destination)
  }

  private func changePage(_ destination: PerpsPage) {
    if page == .search && destination != .search {
      query = ""
      searchFocused = false
      UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 500, damping: 70, initialVelocity: 0)) { page = destination }
    polling.isNewPositionScreenActive = destination == .newPosition
  }

  private var title: String {
    switch page {
    case .account: return L.t("perps.common.title")
    case .search: return L.t(choosingPosition ? "perps.actions.new_position" : "perps.markets.title")
    case .newPosition: return L.t("perps.actions.new_position")
    }
  }

  private var navbar: some View {
    ZStack {
      HStack {
        avatar
        Spacer()
        if page == .account {
          Button { showingHistory = true } label: {
            ZStack {
              Color.clear.rainbowBackground(.fillTertiary, in: Circle())
              Circle().strokeBorder(RColor.separatorSecondary, lineWidth: 4.0 / 3.0)
              RText("\u{10042B}", RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .heavy), weight: .heavy, token: .label, align: .center)
            }.frame(width: 40, height: 40).padding(4)
          }
          .buttonStyle(.pressAnimation())
          .accessibilityLabel(L.t("perps.activity.title"))
          .accessibilityIdentifier("perps-history-button")
        } else {
          Color.clear.frame(width: 48, height: 48)
        }
      }.padding(.horizontal, 20)
      HStack(spacing: 10) {
        PerpsHyperliquidLogo()
        RText(title, RainbowType(size: 20, lineHeight: 24, tracking: 0.36, weight: .heavy), weight: .heavy, token: .label, align: .center)
      }
      .id(title)
      .transition(.opacity)
      .animation(.easeInOut(duration: 0.15), value: title)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 60)
    .padding(.top, topInset + 8)
    .overlay(alignment: .top) {
      Capsule()
        .fill(colorScheme == .dark ? RColor.cashGrabberP3Dark : RColor.cashGrabberP3Light)
        .frame(width: 36, height: 5)
        .frame(width: 120, height: 32, alignment: .top)
        .contentShape(Rectangle())
        .offset(y: topInset + 7)
        .accessibilityLabel(L.t("perps.common.close"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { dismiss() }
    }
    .panModalDragRegion()
  }

  private var avatar: some View {
    let accent = app.account?.accentColor ?? RColor.label
    return ZStack {
      if let url = app.account?.avatarURL {
        AccountAvatarImage(url: url) { RColor.Legacy.skeleton }.clipShape(Circle())
      } else {
        Circle().fill(accent)
        Text((app.account?.emoji ?? "").uppercased()).font(.system(size: 20))
      }
    }
    .frame(width: 36, height: 36)
    .rainbowShadow([
      ShadowLayer(x: 0, y: 4, blur: 12, color: colorScheme == .dark ? .black : accent, opacity: colorScheme == .dark ? 0.16 : 0.2),
      ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
    ])
    .padding(.trailing, 10)
  }

  private var searchFooter: some View {
    HStack(spacing: 12) {
      Button { goBack(fallback: .account) } label: {
        RText("\u{100BF6}", .title20, weight: .black, color: perpsGreen)
          .frame(width: 48, height: 48)
          .background(perpsGreen.opacity(0.12), in: Circle())
          .overlay(Circle().strokeBorder(perpsGreen.opacity(0.06), lineWidth: 2))
      }
      .buttonStyle(.pressAnimation())
      .accessibilityLabel(L.t("dapp_browser.menus.back"))
      HStack(spacing: 8) {
        RText("\u{1002AB}", .body17, weight: .heavy, color: perpsGreen)
        TextField("", text: $query, prompt: Text(L.t("perps.search.search_markets")).foregroundColor(perpsGreen.opacity(0.4)))
          .focused($searchFocused)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
          .foregroundStyle(perpsGreen)
          .tint(perpsGreen)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .submitLabel(.go)
        if searchFocused && !query.isEmpty {
          Button { query = "" } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(perpsGreen.opacity(0.4))
          }
          .accessibilityLabel("Clear")
        }
      }
      .padding(.horizontal, 16)
      .frame(height: 48)
      .background(perpsGreen.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(perpsGreen.opacity(0.06), lineWidth: 2))
    }
    .padding(.horizontal, 20)
    .padding(.top, 18)
    .padding(.bottom, 24)
    .background(colorScheme == .dark ? RColor.Perps.navigationDark : .white)
    .overlay(alignment: .top) {
      if colorScheme == .dark { perpsGreen.opacity(0.1).frame(height: 2) }
    }
  }
}

private struct PagerPanRecognizer: UIViewRepresentable {
  var canBegin: (CGPoint) -> Bool
  var onChange: (CGFloat) -> Void
  var onEnd: (CGFloat, CGFloat, Bool) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIView(context: Context) -> AttachmentView {
    let view = AttachmentView()
    view.isUserInteractionEnabled = false
    view.recognizer = context.coordinator.recognizer
    return view
  }

  func updateUIView(_ view: AttachmentView, context: Context) {
    context.coordinator.owner = self
  }

  static func dismantleUIView(_ view: AttachmentView, coordinator: Coordinator) {
    view.recognizer?.view?.removeGestureRecognizer(coordinator.recognizer)
  }

  final class AttachmentView: UIView {
    var recognizer: UIPanGestureRecognizer?

    override func didMoveToSuperview() {
      super.didMoveToSuperview()
      guard let recognizer else { return }
      if recognizer.view !== superview {
        recognizer.view?.removeGestureRecognizer(recognizer)
        superview?.addGestureRecognizer(recognizer)
      }
    }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var owner: PagerPanRecognizer
    lazy var recognizer: UIPanGestureRecognizer = {
      let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
      pan.maximumNumberOfTouches = 1
      pan.cancelsTouchesInView = false
      pan.delegate = self
      return pan
    }()

    init(_ owner: PagerPanRecognizer) { self.owner = owner }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
      return owner.canBegin(pan.velocity(in: pan.view))
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
      true
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
      let translation = pan.translation(in: pan.view).x
      switch pan.state {
      case .began, .changed:
        owner.onChange(translation)
      case .ended, .cancelled, .failed:
        owner.onEnd(translation, pan.velocity(in: pan.view).x, pan.state != .ended)
      default:
        break
      }
    }
  }
}
