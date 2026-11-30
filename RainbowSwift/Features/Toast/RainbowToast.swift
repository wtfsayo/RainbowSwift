// Port of src/components/rainbow-toast/RainbowToast.tsx
// RainbowToastDisplay: safe-area top + 10 → up to three overlapping 52pt capsules
// ├── icon 28 + title 15pt heavy / subtitle 13pt bold
// └── tap → expanded backdrop and 66pt transaction rows; horizontal swipe dismisses
// useRainbowToastsStore.ts:61-124: nonce/chain identity, resettable timer, deferred removal.
import SwiftUI
import Observation

struct RainbowToast: Identifiable {
  let id: String
  var transaction: PendingSend
}

@MainActor @Observable final class RainbowToastStore {
  static let shared = RainbowToastStore()
  private(set) var toasts: [RainbowToast] = []
  var expanded = false
  @ObservationIgnored var hitRegions: [CGRect] = []
  var showingDetails = false
  private var timers: [String: Task<Void, Never>] = [:]
  private var deferred: Set<String> = []
  private var swipeRemovals: [String: UUID] = [:]

  func handleTransaction(_ transaction: PendingSend) {
    let id = "\(transaction.relayExecutionID ?? transaction.nonce.map(String.init) ?? transaction.hash)-\(transaction.chainID)"
    timers[id]?.cancel()
    swipeRemovals[id] = nil
    toasts.removeAll { $0.id == id }
    toasts.insert(RainbowToast(id: id, transaction: transaction), at: 0)
    timers[id] = Task { [weak self] in
      // RN components/rainbow-toast/constants.ts uses a longer timeout in tests.
      do { try await Task.sleep(for: .seconds(AppEnvironment.isTest ? 15 : 4)) } catch { return }
      self?.expire(id)
    }
  }

  private func expire(_ id: String) {
    timers[id] = nil
    if expanded { deferred.insert(id) } else { remove(id) }
  }

  func closeExpanded() {
    expanded = false
    for id in deferred { remove(id) }
    deferred.removeAll()
  }
  func beginSwipe(_ id: String) -> UUID {
    let token = UUID()
    // RainbowToast.tsx:243-260 marks removal before the swipe animation.
    swipeRemovals[id] = token
    timers.removeValue(forKey: id)?.cancel()
    return token
  }

  func finishSwipe(_ id: String, token: UUID) {
    guard swipeRemovals[id] == token else { return }
    remove(id)
  }


  func remove(_ id: String) {
    timers.removeValue(forKey: id)?.cancel()
    swipeRemovals[id] = nil
    toasts.removeAll { $0.id == id }
    deferred.remove(id)
    if toasts.isEmpty { expanded = false }
  }

  func removeAll() {
    timers.values.forEach { $0.cancel() }
    timers.removeAll()
    swipeRemovals.removeAll()
    deferred.removeAll()
    toasts.removeAll()
    expanded = false
  }
}

struct RainbowToastDisplay: View {
  @Environment(AppModel.self) private var app
  @Environment(ActivityStore.self) private var activity
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var config
  @AppStorage(.experimental(.rainbowToasts)) private var experimental: Bool
  @State private var store = RainbowToastStore.shared
  @State private var selected: PendingSend?
  @State private var retrySwap: (generation: Int, prefill: SwapPrefill)?
  @State private var verticalOffset: CGFloat = 0
  @State private var verticalOpacity = 1.0
  @State private var verticalGestureActive = false
  @State private var verticalGestureFailed = false
  @State private var networks = BackendNetworksStore.currentNetworks

  var body: some View {
    Group {
      // RN useRainbowToastEnabled.ts forces toast visibility in tests.
      if AppEnvironment.isTest || experimental || config.bool("rainbow_toasts_enabled") {
        if store.expanded {
          expanded
            // RainbowToastExpandedDisplay.tsx:66-74; useVerticalDismissPanGesture.ts:6-14.
            .transition(.asymmetric(
              insertion: .offset(y: -20).combined(with: .opacity)
                .animation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14)),
              removal: .offset(y: -20).combined(with: .opacity)
                .animation(.interpolatingSpring(mass: 0.8, stiffness: 250, damping: 20))
            ))
        } else { stack }
      }
    }
    .onPreferenceChange(ToastHitRegions.self) { store.hitRegions = $0 }
    .onChange(of: app.account?.address) { _, _ in store.removeAll() }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      let sends = PendingSendStore.shared.updates()
      let purchases = PendingCashPurchaseStore.shared.updates()
      await withTaskGroup(of: Void.self) { group in
        group.addTask { @MainActor in
          for await transaction in sends {
            guard transaction.from.caseInsensitiveCompare(address) == .orderedSame else { continue }
            store.handleTransaction(transaction)
          }
        }
        group.addTask { @MainActor in
          for await purchase in purchases {
            guard purchase.walletAddress.caseInsensitiveCompare(address) == .orderedSame,
                  let transaction = purchase.toastTransaction else { continue }
            store.handleTransaction(transaction)
          }
        }
      }
    }
    .onChange(of: selected?.id) { _, id in store.showingDetails = id != nil }
    // RainbowToast.tsx:154-161,194-208.
    .animation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14), value: store.toasts.map(\.id))
    .animation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14), value: store.expanded)
    // Routes.ios.tsx:289; config.tsx:169-176 leaves scroll interaction at its native default.
    .panModalSheet(item: $selected, onDismiss: {
      if let retry = retrySwap {
        retrySwap = nil
        router.retrySwap(after: retry.generation, prefill: retry.prefill)
      }
    }, longFormHeight: .content, handleStyle: .slackBlur) { transaction in
      let row = ActivityRowModel(source: .pending(transaction))
      let current = activity.rows.first(where: { $0.id == row.id }) ?? row
      TransactionDetailsSheet(row: current) {
        retrySwap = (router.notificationOverlay.generation, current.swapRetryPrefill(assets: app.assetStore.userAssets ?? []))
        selected = nil
      }
    }
  }

  private var stack: some View {
    ZStack(alignment: .top) {
      ForEach(Array(store.toasts.prefix(3).enumerated()), id: \.element.id) { index, toast in
        ToastCapsule(toast: toast, row: platformRow(for: toast), network: network(for: toast), index: index, beginSwipe: { store.beginSwipe(toast.id) }, finishSwipe: { store.finishSwipe(toast.id, token: $0) }, dismiss: { store.remove(toast.id) }, expand: { store.expanded = true })
          // RN RainbowToast.tsx:420-427 separates test toasts for observation.
          .scaleEffect(AppEnvironment.isTest ? 1 : 1 - CGFloat(index) * 0.025)
          .offset(y: CGFloat(index) * (index > 1 ? 3.5 : 4) + (AppEnvironment.isTest ? CGFloat(index) * 52 : 0))
          .zIndex(Double(3 - index))
          .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .offset(y: verticalOffset)
    .opacity(verticalOpacity)
    .opacity(store.showingDetails ? 0 : 1)
    .allowsHitTesting(!store.showingDetails)
    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.showingDetails)
    .simultaneousGesture(verticalDismiss(height: UIScreen.main.bounds.height, sensitivity: 0.5, upwardMultiplier: 2) { store.removeAll() })
    .padding(.top, 10)
    .frame(maxWidth: .infinity, alignment: .top)
  }

  private var expanded: some View {
    ZStack(alignment: .top) {
      RColor.shellBlackAlpha0_7.ignoresSafeArea().onTapGesture { store.closeExpanded() }
      VStack(spacing: 0) {
        ForEach(store.toasts) { toast in
          Button {
            store.closeExpanded()
            selected = toast.transaction
          } label: {
            ToastExpandedRow(toast: toast, row: platformRow(for: toast), network: network(for: toast), assets: app.assetStore.userAssets)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("toast-expanded-\(toast.id)")
        }
      }
      .padding(8)
      .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
      .padding(.horizontal, 20)
      .padding(.top, 20)
      .offset(y: verticalOffset)
      .simultaneousGesture(verticalDismiss(height: CGFloat(store.toasts.count * 66 + 16), sensitivity: 1, upwardMultiplier: 1.5) { store.closeExpanded() })
    }
    .opacity(verticalOpacity)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  private func verticalDismiss(height: CGFloat, sensitivity: CGFloat, upwardMultiplier: CGFloat, dismiss: @escaping () -> Void) -> some Gesture {
    DragGesture(minimumDistance: 10)
      .onChanged { value in
        if !verticalGestureActive {
          guard !verticalGestureFailed else { return }
          if abs(value.translation.width) > 30 {
            verticalGestureFailed = true
            return
          }
          guard abs(value.translation.height) > 10 else { return }
          verticalGestureActive = true
        }
        let y = value.translation.height
        verticalOffset = y > 0 ? y * 0.05 + y * 0.95 / (1 + y * 0.01) : y
      }
      .onEnded { value in
        let activated = verticalGestureActive
        verticalGestureActive = false
        verticalGestureFailed = false
        guard activated else {
          withAnimation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14)) { verticalOffset = 0 }
          return
        }
        let adjusted = verticalOffset < 0 ? verticalOffset * upwardMultiplier : verticalOffset
        let score = abs(adjusted) / height + abs(value.velocity.height) / 1000
        if score > sensitivity {
          withAnimation(.interpolatingSpring(mass: 0.8, stiffness: 250, damping: 20)) {
            verticalOffset = -100
            verticalOpacity = 0
          } completion: {
            dismiss()
            verticalOffset = 0
            verticalOpacity = 1
          }
        } else {
          withAnimation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14)) { verticalOffset = 0 }
        }
      }
  }

  private func network(for toast: RainbowToast) -> BackendNetwork? {
    platformRow(for: toast)?.network ?? networks.first { $0.id == toast.transaction.chainID }
  }

  private func platformRow(for toast: RainbowToast) -> PlatformActivityRowModel? {
    activity.rows.compactMap { row in
      if case .platform(let platform) = row.source,
         platform.transaction.chainId.value == toast.transaction.chainID,
         platform.transaction.hash.caseInsensitiveCompare(toast.transaction.hash) == .orderedSame { return platform }
      return nil
    }.first
  }
}

private struct ToastCapsule: View {
  let toast: RainbowToast
  let row: PlatformActivityRowModel?
  let network: BackendNetwork?
  let index: Int
  let beginSwipe: () -> UUID
  let finishSwipe: (UUID) -> Void
  let dismiss: () -> Void
  let expand: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @State private var drag: CGFloat = 0
  @State private var shimmer = false
  @State private var swipeToken: UUID?
  @GestureState private var pressed = false

  var body: some View {
    GeometryReader { geometry in
      HStack(spacing: 12) {
        ToastIcon(transaction: toast.transaction, row: row, network: network, size: 28)
        VStack(alignment: .leading, spacing: 4) {
          RText(toast.title, RainbowType(size: 15, lineHeight: 20, tracking: 0.44, weight: .heavy),
                color: colorScheme == .dark ? .white : RColor.shellShadowGrey, numberOfLines: 1)
          RText(subtitle, RainbowType(size: 13, lineHeight: 18, tracking: 0.51, weight: .bold),
                color: toast.transaction.resolution == "failed" ? RColor.Legacy.red : (colorScheme == .dark ? Color.white : RColor.shellShadowGrey).opacity(0.5),
                numberOfLines: 1)
        }
        .frame(maxWidth: 200, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
      }
      .opacity((pressed ? 0.6 : 0.9) * (1 - 0.1 * Double(min(index, 2))))
      .padding(.leading, 16).padding(.trailing, 20)
      .frame(height: 52)
      .background {
        RainbowBlurView(
          style: .regular,
          intensity: 16,
          saturation: 1.5,
          variable: .init(start: UnitPoint(x: 0.5, y: 1.2), end: UnitPoint(x: 0.5, y: 0), feather: 8)
        )
          .frame(height: 57, alignment: .top)
          .frame(height: 52, alignment: .top)
          .clipShape(Capsule())
          .overlay {
            LinearGradient(
              colors: colorScheme == .dark
                ? [RColor.shellToastGlassDarkTop,
                   RColor.shellToastGlassDarkBottom]
                : [RColor.numberPadLightFill, RColor.shellWhiteAlpha0_54],
              startPoint: .top, endPoint: .bottom
            )
            .clipShape(Capsule())
          }
      }
      .overlay {
        if toast.transaction.resolution == nil {
          GeometryReader { proxy in
            LinearGradient(colors: [.clear, RColor.shellWhiteAlpha0_08, .clear], startPoint: .leading, endPoint: .trailing)
              .frame(width: proxy.size.width)
              .offset(x: shimmer ? proxy.size.width * 1.5 : -proxy.size.width * 1.5)
          }
          .clipShape(Capsule())
          .allowsHitTesting(false)
          .onAppear { withAnimation(.linear(duration: 2.5).repeatForever(autoreverses: false)) { shimmer = true } }
        }
      }
      .overlay(Capsule().strokeBorder(colorScheme == .dark ? RColor.separatorSecondary : RColor.numberPadLightFill, lineWidth: 1))
      .shadow(color: RColor.shellBlack.opacity(0.45 - 0.125 * Double(min(index, 2))),
              radius: 8 - 3 * CGFloat(min(index, 2)), x: 0, y: 4 - 1.5 * CGFloat(min(index, 2)))
      .contentShape(Capsule())
      .scaleEffect(pressed ? 0.95 : 1)
      .animation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14), value: pressed)
      .onTapGesture(perform: expand)
      .offset(x: drag)
      .opacity(max(0, 1 - abs(drag) / (UIScreen.main.bounds.width / 2)))
      .gesture(DragGesture(minimumDistance: 10).onChanged { value in
        if abs(value.translation.width) > abs(value.translation.height) { drag = value.translation.width }
      }.onEnded { value in
        let width = UIScreen.main.bounds.width
        if abs(value.translation.width) > width * 0.1 && abs(value.velocity.width) >= 80 {
          guard swipeToken == nil else { return }
          let token = beginSwipe()
          swipeToken = token
          // RainbowToast.tsx:243-265.
          withAnimation(.interpolatingSpring(mass: 1, stiffness: 150, damping: 35), completionCriteria: .removed) {
            drag = value.translation.width > 0 ? width : -width
          } completion: {
            finishSwipe(token)
            if swipeToken == token { swipeToken = nil }
          }
        } else {
          withAnimation(.interpolatingSpring(mass: 1, stiffness: 121.6, damping: 14)) { drag = 0 }
        }
      })
      .simultaneousGesture(DragGesture(minimumDistance: 0).updating($pressed) { _, state, _ in state = true })
      .accessibilityElement(children: .contain)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction(named: Text("Dismiss")) { dismiss() }
      .accessibilityIdentifier("toast-\(toast.id)")
      .background {
        GeometryReader { proxy in
          Color.clear.preference(key: ToastHitRegions.self, value: [proxy.frame(in: .global)])
        }
      }
      .frame(maxWidth: .infinity)
    }
    .frame(height: 52)
    .onDisappear {
      if let token = swipeToken {
        finishSwipe(token)
        swipeToken = nil
      }
    }
  }

  private var subtitle: String {
    if ["send", "swap", "purchase"].contains(toast.transaction.action) { return toast.subtitle }
    return row?.transaction.meta?.contractName ?? (row?.type == "contract_interaction" ? row?.tag : row?.description) ?? toast.subtitle
  }
}

private struct ToastIcon: View {
  let transaction: PendingSend
  let row: PlatformActivityRowModel?
  let network: BackendNetwork?
  let size: CGFloat
  @Environment(\.colorScheme) private var colorScheme
  @State private var shimmer = false

  var body: some View {
    let base = transaction.action != "send" && transaction.action != "swap"
    let radius = base ? 10.0 : size / 2
    if let resolution = transaction.resolution {
      let color = resolution == "failed" ? RColor.Legacy.red : RColor.Legacy.green
      let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
      RText(resolution == "failed" ? "􀅎" : "􀆅",
            RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .bold), color: .white)
        .frame(width: base ? 28 : size, height: base ? 28 : size)
        .background(color.opacity(0.85), in: shape)
        .overlay(shape.strokeBorder(color, lineWidth: 2))
        .shadow(color: color.opacity(0.4), radius: 8, x: 0, y: 3)
    } else if let output = transaction.swapOutput {
      HStack(spacing: -5.6) {
        RainbowCoinIcon(icon: transaction.iconURL, symbol: transaction.symbol, size: size)
        RainbowCoinIcon(icon: output.iconURL, symbol: output.symbol, size: size)
      }
      .frame(width: size == 25 ? 50.4 : nil, height: size == 25 ? 28 : nil, alignment: .topLeading)
    } else if base {
      let image = row?.transaction.meta?.contractIconUrl.flatMap(URL.init(string:)) ?? transaction.iconURL ?? row?.transaction.meta?.asset?.iconUrl.flatMap(URL.init(string:)) ?? row?.transaction.changes?.first?.asset?.imageUrl.flatMap(URL.init(string:))
      Group {
        if let image {
          AsyncImage(url: image) { image in image.resizable().scaledToFill() } placeholder: { shimmerPlaceholder }
        } else {
          shimmerPlaceholder
        }
      }
      .frame(width: size, height: size)
      .clipShape(RoundedRectangle(cornerRadius: transaction.action == "claim" ? size / 2 : 10, style: .continuous))
    } else if let image = transaction.iconURL {
      RainbowCoinIcon(icon: image, symbol: transaction.symbol, size: size)
        .overlay(alignment: .bottomTrailing) {
          if transaction.chainID != 1, let url = network?.icons?.badgeURL.flatMap(URL.init(string:)) {
            chainImage(url, size: 16).offset(x: -8, y: 2)
          }
        }
    } else if let url = network?.icons?.badgeURL.flatMap(URL.init(string:)) {
      chainImage(url, size: size)
    }
  }

  private var shimmerPlaceholder: some View {
    GeometryReader { proxy in
      LinearGradient(colors: [.clear, RColor.shellWhiteAlpha0_2, .clear], startPoint: .leading, endPoint: .trailing)
        .frame(width: proxy.size.width)
        .offset(x: shimmer ? proxy.size.width : -proxy.size.width)
    }
    .onAppear { withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: false)) { shimmer = true } }
  }

  private func chainImage(_ url: URL, size: CGFloat) -> some View {
    let image = AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
      .frame(width: size * 1.6, height: size * 1.6)
      .offset(x: -size * 0.3, y: -size * 0.2)
      .frame(width: size, height: size, alignment: .topLeading)
    return Group {
      if colorScheme == .dark {
        image.clipShape(Circle())
      } else {
        image
      }
    }
  }
}

private struct ToastExpandedRow: View {
  let toast: RainbowToast
  let row: PlatformActivityRowModel?
  let network: BackendNetwork?
  let assets: [WalletAsset]?
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  var body: some View {
    let values = row?.values(currency: currency) ?? toast.transaction.activityValues(assets: assets, currency: currency)
    let bottomValue = values.1.split(separator: " ").filter { part in !part.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) }.joined(separator: " ")
    HStack(spacing: 18) {
      ToastIcon(transaction: toast.transaction, row: row, network: network,
                size: toast.transaction.action == "swap" && toast.transaction.resolution == nil ? 25 : 34)
        .frame(width: 34, height: 34)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 4) {
          if toast.transaction.resolution == nil {
            ProgressView().controlSize(.mini).tint(RColor.Legacy.appleBlue).frame(width: 11, height: 11)
          }
          RText(toast.title, RainbowType(size: 13, lineHeight: 17, tracking: 0, weight: .semibold), color: toast.transaction.resolution == nil ? RColor.Legacy.appleBlue : RColor.labelTertiary, numberOfLines: 1)
          Spacer(minLength: 8)
          RText(values.0, RainbowType(size: 13, lineHeight: 17, tracking: 0, weight: .medium), token: .labelTertiary, numberOfLines: 1)
        }
        HStack {
          RText(description, .body17, weight: .medium, token: .label, numberOfLines: 1)
          Spacer(minLength: 8)
          RText(bottomValue, RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .medium), token: .labelSecondary, numberOfLines: 1)
        }
      }
    }
    .padding(.horizontal, 22)
    .frame(height: 66)
  }

  private var description: String {
    if let output = toast.transaction.swapOutput { return "\(toast.transaction.symbol) 􀄫 \(output.symbol)" }
    if toast.transaction.action == "send" { return toast.transaction.symbol }
    if toast.transaction.action == "purchase" { return toast.subtitle }
    return row?.transaction.meta?.contractName ?? (row?.type == "contract_interaction" ? row?.tag : row?.description) ?? toast.subtitle
  }
}

private extension RainbowToast {
  var title: String {
    let action: String
    switch transaction.action {
    case "ens_commit", "ens_registration", "ens_renewal", "ens_records", "ens_set_name":
      action = "contract_interaction"
    default:
      action = transaction.action
    }
    let status = transaction.resolution == "confirmed" ? "confirmed" : transaction.resolution == "failed" ? "failed" : "pending"
    return L.t("transactions.type.\(action).\(status)")
  }

  var subtitle: String {
    if let output = transaction.swapOutput { return "\(transaction.symbol) 􀄫 \(output.symbol)" }
    if transaction.assetType == "nft" { return transaction.assetName }
    if transaction.action != "send" { return transaction.assetName }
    return AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: transaction.amountUnits, decimals: transaction.decimals) ?? 0, decimals: transaction.decimals, symbol: transaction.symbol)
  }
}
