// Port of src/navigation/AddWalletNavigator.tsx
// One SimpleSheet modal (config.tsx addWalletNavigatorConfig: cool modal, 0.3s, damping 1) hosting a tab-bar-less pager
// (swipe disabled): ADD_WALLET_SHEET → CHOOSE_WALLET_GROUP | IMPORT_OR_WATCH_WALLET_SHEET, slid horizontally in place.
// AddWalletSheet.tsx:95-105 replaces this modal with PAIR_HARDWARE_WALLET_NAVIGATOR (no stacking), so dismissing pairing
// returns to the presenter, exactly like dismissing the add-wallet sheet.
// ├── pager: AddWalletSheet → ChooseWalletGroup (create) / ImportOrWatchWalletSheet (import, watch)
// └── replaced: PairHardwareWalletSheet
// SimpleSheet.tsx:29-43 / SlackSheet.tsx:232 / SheetHandleFixedToTop.tsx:9-31:
// 36x5 handle, 6pt from top; SheetHandle.tsx:11-24 dims it to 70% while scrollable.
import SwiftUI

struct AddWalletNavigator: View {
  var isFirstWallet: Bool
  /// Import/watch finished: the presenter dismisses this modal, then routes on (navigateAfterOnboarding / backup prompt).
  var onImported: (ImportOrWatchWalletSheet.ImportCompletion) -> Void
  /// A new wallet group was created from CHOOSE_WALLET_GROUP.
  var onGroupCreated: () -> Void = {}
  @State private var path: [ImportOrWatchWalletSheet.WalletType] = []
  @State private var pairingHardware = false

  var body: some View {
    Group {
      if pairingHardware {
        PairHardwareWalletSheet()
          .transition(.move(edge: .bottom))
      } else {
        NavigationStack(path: $path) {
          AddWalletSheet(isFirstWallet: isFirstWallet, onSelect: { path.append($0) }, onPairHardware: {
            // pairHardwareWalletNavigatorConfig: transitionDuration 0.2, springDamping 1.
            withAnimation(.spring(duration: 0.2, bounce: 0)) { pairingHardware = true }
          })
          .navigationBarTitleDisplayMode(.inline)
          .navigationDestination(for: ImportOrWatchWalletSheet.WalletType.self) { type in
            if type == .create {
              ChooseWalletGroup(onComplete: onGroupCreated)
                .navigationBarHidden(true)
            } else {
              ImportOrWatchWalletSheet(type: type, onComplete: onImported)
                .navigationBarHidden(true)
            }
          }
        }
      }
    }
    .rainbowBackgroundMode(.surfaceSecondary)
    .overlay(alignment: .top) {
      if !pairingHardware {
        Capsule()
          .fill(RColor.Legacy.blueGreyDark30.opacity(path.isEmpty || path.last == .create ? 0.7 : 1))
          .frame(width: 36, height: 5)
          .padding(.top, 6)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
    .presentationDragIndicator(pairingHardware ? .visible : .hidden)
    .presentationDetents([.large])
  }
}
