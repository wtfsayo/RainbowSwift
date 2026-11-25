# RN → SwiftUI screen and sheet map

Source: `rainbow/src/navigation/Routes.ios.tsx` plus nested navigators. Legend: ◑ ported, parity gaps (see unit reports), ✓ ported, ◐ phase F (in flight), ○ portable, ◇ read-only view portable, ✗ blocked.
Portable = buildable with Rainbow backend + public RPC + Sepolia, or a local anvil mainnet fork (scripts/anvil-fork.sh) for mainnet-only transactions; read-only = viewing works, actions need blocked subsystems.

## Root, tabs and top-level routes

| Route | Navigator | Component | Source | Status |
|---|---|---|---|---|
| SWIPE_LAYOUT | Routes.ios | SwipeNavigator | `./SwipeNavigator` | ✓ ported |
| WELCOME_SCREEN | Routes.ios | WelcomeScreen | `screens/WelcomeScreen/WelcomeScreen` | ✓ ported |
| AVATAR_BUILDER | Routes.ios | AvatarBuilder | `screens/AvatarBuilder` | ◑ ported, parity gaps |
| AVATAR_BUILDER_WALLET | Routes.ios | AvatarBuilder | `screens/AvatarBuilder` | ◑ ported, parity gaps |
| NOTIFICATION_PERMISSION_SCREEN | Routes.ios | NotificationPermissionScreen | `features/notifications/screens/NotificationPermissionScreen` | ✗ blocked (push service) |
| LEARN_WEB_VIEW_SCREEN | Routes.ios | LearnWebViewScreen | `screens/LearnWebViewScreen` | ◑ ported, parity gaps |
| RECEIVE_MODAL | Routes.ios | ReceiveModal | `screens/ReceiveModal` | ✓ ported |
| SETTINGS_SHEET | Routes.ios | SettingsSheet | `screens/SettingsSheet/SettingsSheet` | ◑ ported, parity gaps |
| EXPANDED_ASSET_SHEET | Routes.ios | ExpandedAssetSheet | `screens/ExpandedAssetSheet` | ◑ ported, parity gaps |
| POSITION_SHEET | Routes.ios | PositionSheet | `features/positions/screens/PositionSheet` | ◑ ported, parity gaps |
| SELECT_UNIQUE_TOKEN_SHEET | Routes.ios | SelectUniqueTokenSheet | `screens/SelectUniqueTokenSheet` | ◑ ported, parity gaps |
| SPEED_UP_AND_CANCEL_SHEET | Routes.ios | SpeedUpAndCancelSheet | `screens/SpeedUpAndCancelSheet` | ◑ ported, parity gaps (fork/Sepolia) |
| SEND_CONFIRMATION_SHEET | Routes.ios | SendConfirmationSheet | `features/transfer/screens/SendConfirmationSheet` | ◑ ported, parity gaps |
| EXPLAIN_SHEET | Routes.ios | ExplainSheet | `screens/ExplainSheet` | ◑ ported, parity gaps |
| EXTERNAL_LINK_WARNING_SHEET | Routes.ios | ExternalLinkWarningSheet | `screens/ExternalLinkWarningSheet` | ◑ ported, parity gaps |
| DIAGNOSTICS_SHEET | Routes.ios | WalletDiagnosticsSheet | `features/debug/screens/WalletDiagnosticsSheet` | ◑ ported, parity gaps |
| CHANGE_WALLET_SHEET | Routes.ios | ChangeWalletSheet | `screens/change-wallet/ChangeWalletSheet` | ◑ ported, parity gaps |
| CONNECTED_DAPPS | Routes.ios | ConnectedDappsSheet | `features/wallet-connect/screens/ConnectedDappsSheet` | ✗ blocked (WalletConnect) |
| CHECK_IDENTIFIER_SCREEN | Routes.ios | CheckIdentifierScreen | `screens/CheckIdentifierScreen` | ○ portable (biometrics) |
| BACKUP_SHEET | Routes.ios | BackupSheet | `features/backup/components/BackupSheet` | ◑ ported, parity gaps (manual; iCloud ✗) |
| MODAL_SCREEN | Routes.ios | ModalScreen | `screens/ModalScreen` | ○ portable |
| RESTORE_SHEET | Routes.ios | RestoreSheet | `screens/RestoreSheet` | ✗ blocked (iCloud) |
| CONFIRM_REQUEST | Routes.ios | SignTransactionSheet | `features/dapp-request/screens/SignTransactionSheet` | ◑ ported, parity gaps (browser; fork) |
| CUSTOM_GAS_SHEET | Routes.ios | CustomGasState | `features/gas/components/CustomGasState` | ◑ ported, parity gaps |
| QR_SCANNER_SCREEN | Routes.ios | QRScannerScreen | `screens/QRScannerScreen` | ◑ ported, parity gaps (camera; simulator shows permission state) |
| PAIR_HARDWARE_WALLET_NAVIGATOR | Routes.ios | PairHardwareWalletNavigator | `features/hardware-wallet/navigation/PairHardwareWalletNavigator` | ✗ blocked (Ledger BLE) |
| HARDWARE_WALLET_TX_NAVIGATOR | Routes.ios | HardwareWalletTxNavigator | `features/hardware-wallet/navigation/HardwareWalletTxNavigator` | ✗ blocked |
| ADD_WALLET_NAVIGATOR | Routes.ios | AddWalletNavigator | `./AddWalletNavigator` | ✓ ported |
| PORTAL | Routes.ios | Portal | `screens/Portal` | ○ portable |
| PROFILE_SCREEN | Routes.ios | ActivitySheetScreen | `screens/ActivitySheetScreen` | ◑ ported, parity gaps |
| REGISTER_ENS_NAVIGATOR | Routes.ios | RegisterENSNavigator | `features/ens/navigation/RegisterENSNavigator` | ◑ ported, parity gaps (fork; legacy contracts re-authorized in test only) |
| ENS_CONFIRM_REGISTER_SHEET | Routes.ios | ENSConfirmRegisterSheet | `features/ens/screens/ENSConfirmRegisterSheet` | ◑ ported, parity gaps |
| ENS_ADDITIONAL_RECORDS_SHEET | Routes.ios | ENSAdditionalRecordsSheet | `features/ens/screens/ENSAdditionalRecordsSheet` | ◑ ported, parity gaps |
| PROFILE_SHEET | Routes.ios | ProfileSheet | `screens/ProfileSheet` | ◑ ported, parity gaps |
| PROFILE_PREVIEW_SHEET | Routes.ios | ProfileSheet | `screens/ProfileSheet` | ◑ ported, parity gaps |
| SELECT_ENS_SHEET | Routes.ios | SelectENSSheet | `features/ens/screens/SelectENSSheet` | ◑ ported, parity gaps |
| SEND_SHEET_NAVIGATOR | Routes.ios | SendFlowNavigator | `features/transfer/navigation/SendFlowNavigator` | ◑ ported, parity gaps (Sepolia/fork) |
| NO_NEED_WC_SHEET | Routes.ios | NoNeedWCSheet | `screens/NoNeedWCSheet` | ○ portable |
| WALLET_CONNECT_APPROVAL_SHEET | Routes.ios | WalletConnectApprovalSheet | `screens/WalletConnectApprovalSheet` | ✗ blocked |
| WALLET_CONNECT_REDIRECT_SHEET | Routes.ios | WalletConnectRedirectSheet | `screens/WalletConnectRedirectSheet` | ✗ blocked |
| TRANSACTION_DETAILS | Routes.ios | TransactionDetails | `screens/transaction-details/TransactionDetails` | ◑ ported, parity gaps |
| OP_REWARDS_SHEET | Routes.ios | RewardsSheet | `screens/rewards/RewardsSheet` | ◇ read-only view portable |
| APP_ICON_UNLOCK_SHEET | Routes.ios | AppIconUnlockSheet | `features/app-icon/screens/AppIconUnlockSheet` | ○ portable |
| NETWORK_SELECTOR | Routes.ios | NetworkSelector | `features/network/screens/NetworkSelector` | ◑ ported, parity gaps |
| DAPP_BROWSER_CONTROL_PANEL | Routes.ios | ControlPanel | `features/dapp-browser/screens/ControlPanel` | ◑ ported, parity gaps |
| CLAIM_CLAIMABLE_PANEL | Routes.ios | ClaimClaimablePanel | `screens/claimables/ClaimPanel` | ◑ ported, parity gaps (fork; sponsored ✗) |
| REVOKE_DELEGATION_PANEL | Routes.ios | RevokeDelegationPanel | `features/delegation/screens/RevokeDelegationPanel` | ○ portable via anvil fork |
| SWAP | Routes.ios | SwapScreen | `__swaps__/screens/Swap/Swap` | ◑ ported, parity gaps (executes on anvil fork) |
| PERPS_DEPOSIT_SCREEN | Routes.ios | PerpsDepositScreen | `features/perps/screens/perps-deposit-withdraw-screen/PerpsDepositScreen` | ✗ blocked (trading) |
| POLYMARKET_DEPOSIT_SCREEN | Routes.ios | PolymarketDepositScreen | `features/polymarket/funding/screens/PolymarketDepositScreen` | ✗ blocked (trading) |
| PERPS_DETAIL_SCREEN | Routes.ios | PerpsDetailScreen | `features/perps/screens/perp-detail-screen/PerpDetailScreen` | ◑ ported, parity gaps |
| PERPS_WITHDRAWAL_SCREEN | Routes.ios | PerpsWithdrawalScreen | `features/perps/screens/perps-deposit-withdraw-screen/PerpsWithdrawalScreen` | ✗ blocked (trading) |
| POLYMARKET_WITHDRAWAL_SCREEN | Routes.ios | PolymarketWithdrawalScreen | `features/polymarket/funding/screens/PolymarketWithdrawalScreen` | ✗ blocked (trading) |
| FIAT_ON_RAMP_SHEET | Routes.ios | FiatOnRampSheet | `screens/FiatOnRamp` | ✗ blocked (paid providers) |
| EXPANDED_ASSET_SHEET_V2 | Routes.ios | ExpandedAssetSheetV2 | `screens/expandedAssetSheet/ExpandedAssetSheet` | ◑ ported, parity gaps (candlestick) |
| AIRDROPS_SHEET | Routes.ios | AirdropsSheet | `screens/Airdrops/AirdropsSheet` | ◑ ported, parity gaps |
| CLAIM_AIRDROP_SHEET | Routes.ios | ClaimAirdropSheet | `screens/Airdrops/ClaimAirdropSheet` | ◑ ported, parity gaps (mainnet claims on fork) |
| LOG_SHEET | Routes.ios | LogSheet | `features/debug/screens/LogSheet` | ◑ ported, parity gaps |
| TOKEN_LAUNCHER_SCREEN | Routes.ios | TokenLauncherScreen | `screens/token-launcher/TokenLauncherScreen` | ○ portable via anvil fork |
| PERPS_NAVIGATOR | Routes.ios | PerpsNavigator | `features/perps/screens/PerpsNavigator` | ◑ ported, parity gaps (read-only; trading disabled per source when unavailable) |
| PERPS_TRADE_HISTORY_SCREEN | Routes.ios | PerpsTradeHistoryScreen | `features/perps/screens/perps-trade-history/PerpsTradeHistoryScreen` | ◑ ported, parity gaps |
| CREATE_TRIGGER_ORDER_BOTTOM_SHEET | Routes.ios | CreateTriggerOrderBottomSheet | `features/perps/screens/CreateTriggerOrderBottomSheet` | ✗ blocked (trading) |
| CLOSE_POSITION_BOTTOM_SHEET | Routes.ios | ClosePositionBottomSheet | `features/perps/screens/ClosePositionBottomSheet` | ✗ blocked (trading) |
| PERPS_ADD_TO_POSITION_SHEET | Routes.ios | PerpsAddToPositionSheet | `features/perps/screens/perps-add-to-position-sheet/PerpsAddToPositionSheet` | ✗ blocked (trading) |
| PERPS_EXPLAIN_SHEET | Routes.ios | PerpsExplainSheet | `features/perps/screens/perps-explain-sheet/PerpsExplainSheet` | ◑ ported, parity gaps |
| PERPS_ABOUT_SHEET | Routes.ios | PerpsAboutSheet | `features/perps/screens/perps-about-sheet/PerpsAboutSheet` | ◑ ported, parity gaps |
| CASH_DEPOSIT_INTRO_PANEL | Routes.ios | CashDepositIntroPanel | `features/cash/screens/cash-deposit-intro-panel/CashDepositIntroPanel` | ✗ blocked (Cash/KYC) |
| CASH_DEPOSIT_SETUP_SCREEN | Routes.ios | CashDepositSetupScreen | `features/cash/screens/cash-deposit-setup/CashDepositSetupScreen` | ✗ blocked (Cash/KYC) |
| CASH_SETUP_CANCEL_SHEET | Routes.ios | SetupCancelSheet | `features/cash/screens/cash-deposit-setup/components/SetupCancelSheet` | ✗ blocked (Cash/KYC) |
| CASH_SIGN_IN_SCREEN | Routes.ios | CashSignInScreen | `features/cash/screens/cash-sign-in/CashSignInScreen` | ✗ blocked (Cash/KYC) |
| ADD_CASH_SHEET | Routes.ios | AddCashSheet | `features/cash/screens/add-cash-sheet/AddCashSheet` | ✗ blocked (Cash/KYC) |
| CASH_ADD_WALLET_SHEET | Routes.ios | AddWalletSheet | `features/cash/screens/add-wallet-sheet/AddWalletSheet` | ✗ blocked (Cash/KYC) |
| CASH_PAYMENT_METHODS_SHEET | Routes.ios | PaymentMethodsSheet | `features/cash/screens/payment-methods-sheet/PaymentMethodsSheet` | ✗ blocked (Cash/KYC) |
| PERPS_TRADE_DETAILS_SHEET | Routes.ios | PerpsTradeDetailsSheet | `features/perps/screens/perps-trade-details-sheet/PerpsTradeDetailsSheet` | ◑ ported, parity gaps |
| POLYMARKET_EVENT_SCREEN | Routes.ios | PolymarketEventScreen | `features/polymarket/screens/polymarket-event-screen/PolymarketEventScreen` | ◑ ported, parity gaps (read-only) |
| POLYMARKET_MANAGE_POSITION_SHEET | Routes.ios | PolymarketRedeemPositionSheet | `features/polymarket/screens/polymarket-redeem-position-sheet/PolymarketRedeemPositionSheet` | ✗ blocked (trading) |
| POLYMARKET_MARKET_SHEET | Routes.ios | PolymarketMarketSheet | `features/polymarket/screens/polymarket-market-sheet/PolymarketMarketSheet` | ◑ ported, parity gaps |
| POLYMARKET_MARKET_DESCRIPTION_SHEET | Routes.ios | PolymarketMarketDescriptionSheet | `features/polymarket/screens/polymarket-market-description-sheet/PolymarketMarketDescriptionSheet` | ◑ ported, parity gaps |
| POLYMARKET_NEW_POSITION_SHEET | Routes.ios | PolymarketNewPositionSheet | `features/polymarket/screens/polymarket-new-position-sheet/PolymarketNewPositionSheet` | ✗ blocked (trading) |
| POLYMARKET_ACCOUNT_SCREEN | Routes.ios | PolymarketAccountScreen | `features/polymarket/screens/polymarket-account-screen/PolymarketAccountScreen` | ◑ ported, parity gaps |
| POLYMARKET_NAVIGATOR | Routes.ios | PolymarketNavigator | `features/polymarket/screens/polymarket-navigator/PolymarketNavigator` | ◑ ported, parity gaps (read-only) |
| POLYMARKET_EXPLAIN_SHEET | Routes.ios | PolymarketExplainSheet | `features/polymarket/screens/polymarket-learn-sheet/PolymarketExplainSheet` | ◑ ported, parity gaps |
| POLYMARKET_SELL_POSITION_SHEET | Routes.ios | PolymarketSellPositionSheet | `features/polymarket/screens/polymarket-sell-position-sheet/PolymarketSellPositionSheet` | ✗ blocked (trading) |
| RNBW_AIRDROP_SCREEN | Routes.ios | RnbwAirdropScreen | `features/rnbw-airdrop/screens/rnbw-airdrop-screen/RnbwAirdropScreen` | ◑ ported, parity gaps (sponsored claim ✗) |
| RNBW_REWARDS_CLAIM_SHEET | Routes.ios | RnbwRewardsClaimSheet | `features/rnbw-rewards/screens/rnbw-rewards-claim-sheet/RnbwRewardsClaimSheet` | ○ portable via anvil fork |
| RNBW_REWARDS_ESTIMATE_SHEET | Routes.ios | RnbwRewardsEstimateSheet | `features/rnbw-rewards/screens/rnbw-rewards-estimate-sheet/RnbwRewardsEstimateSheet` | ◑ ported, parity gaps |
| RNBW_STAKING_LEARN_SCREEN | Routes.ios | RnbwStakingLearnScreen | `features/rnbw-staking/screens/rnbw-staking-learn-screen/RnbwStakingLearnScreen` | ◑ ported, parity gaps |
| RNBW_STAKING_SCREEN | Routes.ios | RnbwStakingScreen | `features/rnbw-staking/screens/rnbw-staking-screen/RnbwStakingScreen` | ◑ ported, parity gaps (Base fork) |
| RNBW_UNSTAKE_SHEET | Routes.ios | RnbwUnstakeSheet | `features/rnbw-staking/screens/rnbw-unstake-sheet/RnbwUnstakeSheet` | ◑ ported, parity gaps (Base fork) |
| WALLET_ERROR_SHEET | Routes.ios | WalletErrorSheet | `components/wallet-error/WalletErrorSheet` | ◑ ported, parity gaps |
| RNBW_MEMBERSHIP_TIERS_SHEET | Routes.ios | RnbwMembershipTiersSheet | `features/rnbw-membership/screens/rnbw-membership-tiers-sheet/RnbwMembershipTiersSheet` | ◑ ported, parity gaps |
| SPOT_PNL_SHEET | Routes.ios | SpotPnlSheet | `features/spot-pnl/ui/SpotPnlSheet` | ◇ read-only view portable (Codex indexing) |
| SPOT_PNL_EXCLUDED_TOKENS_SHEET | Routes.ios | SpotPnlExcludedTokensSheet | `features/spot-pnl/ui/SpotPnlExcludedTokensSheet` | ◑ ported, parity gaps |
| ADD_WALLET_SHEET | AddWalletNavigator | AddWalletSheet | `screens/AddWalletSheet` | ✓ ported |
| CHOOSE_WALLET_GROUP | AddWalletNavigator | ChooseWalletGroup | `screens/ChooseWalletGroup` | ◑ ported, parity gaps |
| IMPORT_OR_WATCH_WALLET_SHEET | AddWalletNavigator | ImportOrWatchWalletSheet | `screens/ImportOrWatchWalletSheet` | ✓ ported |
| WALLET_SCREEN | SwipeNavigator | WalletScreen | `screens/WalletScreen/WalletScreen` | ✓ ported |
| DISCOVER_SCREEN | SwipeNavigator | DiscoverScreen | `screens/DiscoverScreen` | ✓ ported (Firestore sections omitted) |
| DAPP_BROWSER_SCREEN | SwipeNavigator | DappBrowser | `features/dapp-browser/screens/DappBrowser` | ✓ ported (no injected provider) |
| SPORTS_SCREEN | SwipeNavigator | SportsScreen | `features/sports/ui/SportsScreen` | ◑ ported, parity gaps (read-only) |
| PROFILE_SCREEN | SwipeNavigator | ProfileScreen | `screens/ProfileScreen` | ◑ ported, parity gaps |
| RNBW_MEMBERSHIP_SCREEN | SwipeNavigator | RnbwMembershipScreen | `features/rnbw-membership/screens/rnbw-membership-screen/RnbwMembershipScreen` | ◑ ported, parity gaps |
| RNBW_REWARDS_SCREEN | SwipeNavigator | RnbwRewardsScreen | `features/rnbw-rewards/screens/rnbw-rewards-screen/RnbwRewardsScreen` | ◑ ported, parity gaps (claim via relayer ✗: real Base tx) |

## Nested navigators

| Navigator | Route(s) | Source | Status |
|---|---|---|---|
| SendFlowNavigator | SEND_SHEET | `features/transfer/screens (SendSheet)` | ◑ ported, parity gaps |
| SendFlowNavigator | MODAL_SCREEN | `screens/ModalScreen` | ○ portable |
| RegisterENSNavigator | ENS_INTRO_SHEET | `features/ens/screens/ENSIntroSheet` | ✗ blocked |
| RegisterENSNavigator | ENS_SEARCH_SHEET | `features/ens/screens/ENSSearchSheet` | ✗ blocked |
| RegisterENSNavigator | ENS_ASSIGN_RECORDS_SHEET | `features/ens/screens/ENSAssignRecordsSheet` | ✗ blocked |
| PairHardwareWalletNavigator | PAIR_HARDWARE_WALLET_INTRO/SEARCH/SIGNING_SHEET | `features/hardware-wallet/screens` | ✗ blocked |
| HardwareWalletTxNavigator | PAIR_HARDWARE_WALLET_AGAIN/ERROR_SHEET | `features/hardware-wallet/screens` | ✗ blocked |
| PerpsNavigator | PERPS_ACCOUNT/SEARCH/NEW_POSITION_SCREEN | `features/perps/screens` | ◇ read-only view portable |
| PolymarketNavigator | POLYMARKET_BROWSE_EVENTS/ACCOUNT/SEARCH_SCREEN | `features/polymarket/screens` | ◇ read-only view portable |
| SettingsSheet | SETTINGS_SECTION (main menu) | `screens/SettingsSheet/components/SettingsSection` | ◑ ported, parity gaps |
| SettingsSheet | SETTINGS_SECTION_BACKUP | `…/components/Backups/WalletsAndBackup` | ◑ ported, parity gaps |
| SettingsSheet | VIEW_WALLET_BACKUP / SECRET_WARNING / SHOW_SECRET | `…/components/Backups/*` | ◑ ported, parity gaps |
| SettingsSheet | VIEW_CLOUD_BACKUPS | `…/components/Backups/ViewCloudBackups` | ✗ blocked (iCloud) |
| SettingsSheet | SETTINGS_SECTION_CURRENCY | `…/components/CurrencySection` | ◑ ported, parity gaps |
| SettingsSheet | SETTINGS_SECTION_LANGUAGE | `…/components/LanguageSection` | ◑ ported, parity gaps (English strings only) |
| SettingsSheet | SETTINGS_SECTION_NETWORK | `…/components/NetworkSection` | ◑ ported, parity gaps (Sepolia / mainnet fork) |
| SettingsSheet | SETTINGS_SECTION_APP_ICON | `…/components/AppIconSection` | ◑ ported, parity gaps |
| SettingsSheet | SETTINGS_SECTION_PRIVACY | `…/components/PrivacySection` | ◑ ported, parity gaps (public showcase ✗: web backend) |
| SettingsSheet | SETTINGS_SECTION_NOTIFICATIONS / WALLET_NOTIFICATIONS_SETTINGS | `…/components/Notifications*` | ✗ blocked (push) |
| SettingsSheet | SETTINGS_SECTION_SUPPORT / SUPPORT_CATEGORY_PICKER | `…/components/support/*` | ◑ ported, parity gaps |
| SettingsSheet | SETTINGS_SECTION_DEV | `…/components/DevSection` | ◑ ported, parity gaps (fork toggle) |
| SettingsSheet | VIEW_WALLET_DELEGATIONS | `features/delegation/screens/ViewWalletDelegations` | ◇ read-only view portable |
| RestoreSheet | CHOOSE_BACKUP_SHEET / RESTORE_CLOUD_SHEET | `features/backup/components/*` | ✗ blocked (iCloud) |

## Platform notes

- Theme: System / Light / Dark from `palettes.ts` + `colors.ts` (dynamic RColor tokens).
- Forks: `scripts/anvil-fork.sh` (mainnet, :8545) and `CHAIN=base scripts/anvil-fork.sh` (Base, :8546); the app uses them with `-RPC_FORK YES`
  or Settings → Developer. Real mainnet / Base broadcasts never happen.
- Secrets: Keychain with USER_PRESENCE ACL when a passcode exists; every signing path authenticates through WalletService.
- Experimental flags + remote-config defaults (src/config/experimental.ts, remoteConfig.ts) gate RNBW tab/card, featured results, etc.
