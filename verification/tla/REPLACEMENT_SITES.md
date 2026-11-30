# Sheet navigation call-site inventory

The router now keeps `sheets` as a stack: `App/AppRouter.swift:147-200` navigates by pushing or reusing the last matching ID, pops on dismissal, and replaces only on explicit `replace`. `RainbowSwiftApp.swift` recursively presents level `i+1` from level `i`. This replaces the former single-slot implementation; the previous root-replacement findings no longer describe the current source.

Paths below are relative to `RainbowSwift/RainbowSwift` for the port and `rainbow/src` for RN. RN `handleAction` dispatches NAVIGATE (`navigation/Navigation.tsx:101-104,265-270`); `react-native-cool-modals/createNativeStackRouter.ts:13-14,58-64` delegates to StackRouter. When a route name is absent, it is pushed; an existing one is focused and routes above it are removed (`tmp/rn-build/rainbow-v2.0.50/node_modules/@react-navigation/routers/src/StackRouter.tsx:349-465`).

| Concrete entry/action | Port call site and modeled root action | RN action and source |
| --- | --- | --- |
| Wallet → Membership → account avatar | `Features/Membership/MembershipScreen.swift:32-33`: navigate membership → changeWallet | `features/rnbw-membership/screens/rnbw-membership-screen/RnbwMembershipScreen.tsx:59`, `components/AccountImage.tsx:17-22`: navigate change wallet |
| Membership → claim available airdrop | `Features/Membership/MembershipScreen.swift:64-68`: navigate membership → airdrop | `features/rnbw-membership/screens/rnbw-membership-screen/components/RnbwAirdropClaimCard.tsx:17-28`: navigate airdrop |
| Membership → Add stake, existing position and sufficient balance | `Features/Membership/MembershipScreen.swift:170-171,193-196`: navigate membership → staking | `features/rnbw-membership/screens/rnbw-membership-screen/components/RnbwStakingCard.tsx:79-92,150-155`: navigate staking |
| Membership → Buy RNBW, insufficient balance | `Features/Membership/MembershipScreen.swift:193-200`: navigate membership → swap | `features/rnbw-membership/screens/rnbw-membership-screen/components/RnbwStakingCard.tsx:90-102`, `features/rnbw-membership/utils/navigateToBuyRnbw.ts:4-8`, `__swaps__/screens/Swap/navigateToSwaps.ts:61-81`: navigate Swap over membership tab |
| Rewards → account avatar | `Features/Rewards/RewardsScreen.swift:34-40`: navigate rewards → changeWallet | `features/rnbw-rewards/screens/rnbw-rewards-screen/RnbwRewardsScreen.tsx:88`, `components/AccountImage.tsx:17-22`: navigate change wallet |
| Prediction markets → Fund Wallet, zero balance and no assets | `Features/Polymarket/Browse/PolymarketNavigator.swift:349-351,379-383`: navigate polymarket → cash or fiatOnRamp | `features/polymarket/components/PolymarketAccountBalanceCard.tsx:94-102`, `features/cash/navigation/useAddCashRoute.ts:20-27`: navigate add-cash route |
| Root Profile or preview → Send for eligible non-owned profile | `Features/Profile/ProfileSheet.swift:288-300,331-333`: navigate profile → send | `features/ens/components/profile/ActionButtons/SendButton.tsx:9-20`: navigate send |
| Root Settings or Register ENS → locally presented profile → eligible non-owned profile → Send | `Features/Settings/SettingsSheet.swift:252-255`, `Features/ENS/RegisterENSFlow.swift:255-258`, `Features/Profile/ProfileSheet.swift:331-333`: navigate outer root → send | `features/ens/components/profile/ActionButtons/SendButton.tsx:9-20`: navigate send |
| Root Airdrops → claim → View Token → asset → Buy ETH | `Features/Airdrops/AirdropsSheet.swift:75-85`, `Features/ExpandedAsset/ExpandedAssetSheet.swift:153,180-187`: navigate airdrops → cash/fiatOnRamp | `screens/expandedAssetSheet/components/SheetFooter.tsx:96`, `components/sheet/sheet-action-buttons/BuyActionButton.tsx:24-32`: navigate add cash |
| Root Profile → NFT → Send | `Features/Profile/ProfileSheet.swift:208-211`, `Features/NFTs/UniqueTokenExpandedSheet.swift:589-593,394-395`: locally dismiss NFT, navigate profile → send | `components/expanded-state/UniqueTokenExpandedState.tsx:520`, `features/transfer/components/SendActionButton.tsx:19-25`: navigate send |
| Root Profile → Edit ENS / NFT Edit ENS → finish with Sports enabled | `Features/Profile/ProfileSheet.swift:213-220`, `Features/NFTs/UniqueTokenExpandedSheet.swift:356-363`, `Features/ENS/RegisterENSFlow.swift:810-824`: local completion, then navigate profile → activity | `features/ens/screens/ENSConfirmRegisterSheet.tsx:148-150`: goBack then navigate PROFILE_SCREEN |

The extracted-code checker covers each of the 11 root parent/child categories above as navigate parent → navigate child → back. It collapses locally presented descendants and does **not** establish physical presentation equivalence for their deeper SwiftUI/UIKit hierarchies. In particular the claim→asset→cash and profile→NFT→send intermediate local sheets are not part of the extracted root-router stack. The generic 3-ID search includes `replace`, goBack, and navigation to an existing ID. Feature flags and account state gate several concrete paths.

Marketing notifications are a separate entry point. They now dispatch the selected route directly (`App/NotificationRouting.swift:137-140`) like RN (`notifications/NotificationsHandler.tsx:153-162`). The independent `identity.py` check tests the distinct `PROFILE_SHEET` and `PROFILE_PREVIEW_SHEET` notification routes against actual Swift route IDs and RN StackRouter.

## Replace and explicit handoffs

| Port | RN equivalent |
| --- | --- |
| Change wallet → Add another wallet: `Features/ChangeWallet/ChangeWalletSheet.swift:130-134` sets the wallet tab and calls `router.replace(.addWallet)`. | `screens/change-wallet/ChangeWalletSheet.tsx:386-395` likewise uses `replace(ADD_WALLET_NAVIGATOR)`. |
| Backup prompt → Settings: `Features/Backup/BackupPrompt.swift:50-53,75-77,152-154,180-182` sequences dismissal then `presentSettings`. | Manual path: `features/backup/components/ManualBackupPrompt.tsx:22-33` calls goBack then navigate. Cloud path needs separate verification. |
| App icon unlock → Settings: `RainbowSwiftApp.swift:525-526` uses `presentAfterDismiss`. | `features/app-icon/screens/AppIconUnlockSheet.tsx:29,37-40` calls goBack then navigate. |
| Wallet error → Restore: `RainbowSwiftApp.swift:546-547` uses `presentAfterDismiss`. | `components/wallet-error/WalletErrorSheet.tsx:58-67` uses `replace(ADD_WALLET_NAVIGATOR)`; the named destinations differ and are not claimed equivalent. |
| Root Register ENS → Activity: `Features/ENS/RegisterENSFlow.swift:810-824` uses `router.dismissThen` absent a local `afterDismiss`. | `features/ens/screens/ENSConfirmRegisterSheet.tsx:148-150` calls goBack then navigate PROFILE_SCREEN. |

Asset → Swap remains locally nested (`Features/ExpandedAsset/ExpandedAssetSheet.swift:262-265,539-565`), not a router stack call. The user-reported ETH asset→Buy→dismiss path was observed to return to the asset on both apps. Static router parity does not prove nested gesture or view presentation behavior.
