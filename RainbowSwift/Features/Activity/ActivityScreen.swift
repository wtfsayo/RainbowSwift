// Port of src/screens/ProfileScreen.tsx
// ProfileScreen.tsx:24-41, ActivitySheetScreen.tsx:18-53,
// and src/components/navbar/Navbar.tsx:27-28,46-57,60-103. The sheet has a 10pt top inset
// and no close button; it is dismissed by dragging.
// ActivityList.tsx:44-75,200-205 and useAccountTransactions.ts:12,44: explicit 30-item footer.
import SwiftUI

struct ActivityScreen: View {
  var isTab = false
  var onSheetDragChanged: ((CGFloat) -> Void)?
  var onSheetDragEnded: ((CGFloat, CGFloat) -> Void)?
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(ActivityStore.self) private var store
  @AppStorage(.nativeCurrency) private var currencyCode: String
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var selectedTransaction: ActivityRowModel?
  @State private var showChangeWallet = false
  @State private var scrollOffset: CGFloat = 0
  @State private var sheetDragStartedAtTop: Bool?
  @State private var retrySwap: (generation: Int, prefill: SwapPrefill)?

  var body: some View {
    VStack(spacing: 0) {
      if isTab { header }
      if !store.hasLoaded && store.isLoading && store.rows.isEmpty {
        VStack(spacing: 0) {
          if !isTab { Color.clear.frame(height: 68) }
          ForEach(0..<4, id: \.self) { _ in
            BlockSkeleton()
              .frame(height: 44).padding(.horizontal, 20).padding(.vertical, 3)
          }
          Spacer()
        }
      } else {
        ScrollView {
          VStack(spacing: 0) {
            if !isTab {
              GeometryReader { geometry in
                Color.clear.preference(key: ActivityScrollOffsetKey.self,
                                       value: -geometry.frame(in: .named("activity-scroll")).minY)
              }
              .frame(height: 0)
              Color.clear.frame(height: 68)
            }
            LazyVStack(spacing: 0) {
            if isTab && store.sections.isEmpty && store.hasLoaded {
              emptyState
            }
            ForEach(store.sections) { section in
              RText(section.title, .title20, weight: .bold, token: .primary, numberOfLines: 1)
                .frame(maxWidth: .infinity, minHeight: 59, alignment: .bottomLeading)
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
                .frame(height: 59, alignment: .bottom)
              ForEach(section.rows) { row in
                Button { selectedTransaction = row } label: {
                  TransactionRow(row: row)
                    .contentShape(Rectangle())
                }
                  .buttonStyle(.pressAnimation(scaleTo: 0.96))
                  .accessibilityIdentifier("transaction-row")
              }
            }
            if store.hasNextPage {
              Button { Task { await store.loadNextPage() } } label: {
                Group {
                  if store.isLoading {
                    ProgressView().tint(RColor.labelTertiary)
                  } else {
                    RText("Show 30 more transactions...", .deprecated14, weight: .bold, resolvedColor: { [self] mode, contextAccent in RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent).opacity(0.5) })
                  }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 10)
                .frame(height: 40)
                .contentShape(Rectangle())
              }
              .buttonStyle(.pressAnimation(scaleTo: 0.96))
              .disabled(store.isLoading)
            }
            if store.isLoading && store.hasLoaded && !store.hasNextPage { ProgressView().tint(RColor.labelTertiary).frame(height: 40) }
            if let error = store.error, !store.sections.isEmpty {
              Text(error).font(.custom(RainbowWeight.medium.rawValue, size: 14))
                .foregroundStyle(RColor.labelSecondary).multilineTextAlignment(.center).padding(20)
            }
          }
            }
          .padding(.bottom, store.rows.isEmpty ? 0 : 90)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .coordinateSpace(name: "activity-scroll")
        .accessibilityIdentifier("wallet-activity-list")
        .onPreferenceChange(ActivityScrollOffsetKey.self) { scrollOffset = $0 }
      }
    }
    .simultaneousGesture(
      DragGesture(coordinateSpace: .global)
        .onChanged { value in
          guard !isTab, onSheetDragChanged != nil else { return }
          if sheetDragStartedAtTop == nil {
            sheetDragStartedAtTop = scrollOffset <= 0 && abs(value.translation.height) > abs(value.translation.width)
          }
          if sheetDragStartedAtTop == true { onSheetDragChanged?(max(0, value.translation.height)) }
        }
        .onEnded { value in
          if sheetDragStartedAtTop == true {
            onSheetDragEnded?(max(0, value.translation.height), value.velocity.height)
          }
          sheetDragStartedAtTop = nil
        }
    )
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(isTab ? "profile-screen" : "")
    .overlay(alignment: .top) {
      if !isTab {
        let progress = min(max(scrollOffset / 200, 0), 1)
        header
          .padding(.top, 10)
          .offset(y: -30 * progress)
          .opacity(1 - progress)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .navigationBarBackButtonHidden(true)
    .panModalSheet(isPresented: $showChangeWallet, topOffset: 0, cornerRadius: 0, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { ChangeWalletSheet() }
    // Routes.ios.tsx:289; config.tsx:169-176 leaves scroll interaction at its native default.
    .panModalSheet(item: $selectedTransaction, onDismiss: {
      if let address = app.account?.address { Task { await store.refresh(address: address) } }
      if let retry = retrySwap {
        retrySwap = nil
        router.retrySwap(after: retry.generation, prefill: retry.prefill)
      }
    }, longFormHeight: .content, cornerRadius: 39, backdropOpacity: 0.7, background: RColor.surfacePrimaryElevated, handleStyle: .slackBlur) { row in
      let current = store.rows.first(where: { $0.id == row.id }) ?? row
      TransactionDetailsSheet(row: current) {
        retrySwap = (router.notificationOverlay.generation, current.swapRetryPrefill(assets: app.assetStore.userAssets ?? []))
        selectedTransaction = nil
      }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transaction-details-sheet")
    }
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)|\(scenePhase)") {
      guard scenePhase == .active, let address = app.account?.address else { return }
      await store.refresh(address: address)
      while !Task.isCancelled {
        // RN resources/transactions/consolidatedTransactions.ts:15.
        do { try await Task.sleep(for: .seconds(30)) } catch { break }
        await store.refresh(address: address)
      }
    }
  }

  private var header: some View {
    ZStack {
      RText(L.t(isTab ? "profile.title" : "activity_list.title"), .title20, weight: .heavy, token: .label)
      HStack {
        if let account = app.account {
          Button {
            if isTab { router.present(.changeWallet) } else { showChangeWallet = true }
          } label: {
            ZStack {
              if let url = account.avatarURL {
                AccountAvatarImage(url: url) { RColor.surfacePrimary }
                .clipShape(Circle())
              } else {
                Circle().fill(account.accentColor)
                Text(account.emoji.uppercased()).font(.system(size: 20))
              }
            }
            .frame(width: 36, height: 36)
            .frame(width: 44, height: 44)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
          .accessibilityLabel("Change wallet")
        }
        Spacer()
      }
    }
    .frame(height: 60)
    .padding(.horizontal, 16)
  }

  private var emptyState: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        Text("🏝").font(.system(size: 34))
        Text(L.t("activity_list.empty_state.default_label"))
          .font(.custom(RainbowWeight.bold.rawValue, size: 16))
          .tracking(0.3)
          .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(colorScheme == .dark ? 0.4 : 0.3))
          .multilineTextAlignment(.center)
          .frame(width: 200)
      }
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .frame(height: max(0, UIScreen.main.bounds.height - 2 * (60 + (UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
      .first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0))))
  }
}

private struct ActivityScrollOffsetKey: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
