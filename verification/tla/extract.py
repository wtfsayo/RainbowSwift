#!/usr/bin/env python3
"""Fail closed on source drift; extract source evidence and emit model facts."""
import hashlib
import pathlib
import sys

here = pathlib.Path(__file__).resolve().parent
repo = here.parents[1]
workspace = repo.parent
out = pathlib.Path(sys.argv[1])
sources = {
    repo / 'RainbowSwift/App/AppRouter.swift': '9f94dc7232668b05ab53885fb8e2428ca737344ba5174e17d2038758ff4e4aa1',
    repo / 'RainbowSwift/DesignSystem/PanModalSheet.swift': 'b4c9dc936b9e0892582a2985a227e3d2015c66cec8e332d9f91f67ae7124542b',
    repo / 'RainbowSwift/DesignSystem/SheetDismissal.swift': '067c084f589c25a70787c7e86e9a4c3fdc826c8e75f71d7ad0c081f2d7689ce0',
    repo / 'RainbowSwift/Core/Notifications/NotificationOverlayCoordinator.swift': '7340a9f7e0ede37406aa5262782854a8fe14c174af0232f70872c50129fb637d',
    repo / 'RainbowSwift/RainbowSwiftApp.swift': '2f9cf4749684e6d5e2ed2fcc061b662f9eb0d97f34c6ad41af90bdd7c53d99b1',
    repo / 'RainbowSwift/App/NotificationRouting.swift': '624093113febbd3da348b46c78b39a396bcd894a365d86c0af8d99268eaa2129',
    workspace / 'rainbow/src/notifications/NotificationsHandler.tsx': '2796e600236e25d84ea372612517e8d0534068740feda869a70417445fe5dab5',
    workspace / 'rainbow/src/navigation/Navigation.tsx': '58b37098d93e94239074fd5ca893ab20846a11cb0d4b7cc3b1d50eac4d321483',
    repo / 'RainbowSwift/Features/ExpandedAsset/ExpandedAssetSheet.swift': 'db93526ed3beee01df894cea2a575dae8bcb9e9de282626a8e400f1dfd0885ef',
    repo / 'RainbowSwift/Features/Discover/DiscoverScreen.swift': '999ef42e1fa0618bcefe965bb59c997227dddadb229a9d69911193cbb3b1e670',
    repo / 'RainbowSwift/Features/Membership/MembershipScreen.swift': 'b212c0641dd2bbfd80941127ee1feb819ff5abfc7123695588d0935ae742f44d',
    repo / 'RainbowSwift/Features/Wallet/WalletView.swift': 'd778c811281f6a8befd2695dbcb8bff6ac67960784b6b59aaee924a77095b62b',
    repo / 'RainbowSwift/Features/ChangeWallet/ChangeWalletSheet.swift': '2bf882a17facd8fe8a72e5812aef27ac08614a3a1fb8915b42b75a8a33da591f',
    workspace / 'rainbow/src/screens/change-wallet/ChangeWalletSheet.tsx': 'a7b6bb0691b00dc5c5ec86249490101c2ffa5e1771d73d499218dbd09ad902aa',
    workspace / 'rainbow/src/features/rnbw-membership/screens/rnbw-membership-screen/components/RnbwStakingCard.tsx': '7c342043a11a73912771ce782ab98c7076b3da0b62ac203ce4f25692fce40db5',
    workspace / 'rainbow/src/features/rnbw-membership/utils/navigateToBuyRnbw.ts': 'ca3f988f15baccca119c55acd3436a75610a6ed97a0e15844099400e3a1fad87',
    workspace / 'rainbow/src/components/asset-list/RecyclerAssetList2/cards/RnbwFeatureCard.tsx': '85da516d74c29c4a3405422812c775497611ced2dff4b8e57da1f92e7076a744',
    workspace / 'rainbow/src/__swaps__/screens/Swap/navigateToSwaps.ts': 'c5d566b251df3f1eaecde4bf7350b7a79316b4f5a3f629f7bdcae63045751bfd',
    workspace / 'tmp/rn-build/rainbow-v2.0.50/ios/Pods/PanModal/PanModal/Controller/PanModalPresentationController.swift': 'ccb33d2b6d734931fd0925d80700874ea89ed8b7405ab55b50b47c9e2fb8e27e',
    workspace / 'tmp/rn-build/rainbow-v2.0.50/node_modules/@react-navigation/routers/src/StackRouter.tsx': 'd0f330df6b1377593b451389c5147e6a3968d214e4aa4d9bef01f42c84d26e72',
    workspace / 'rainbow/src/navigation/Routes.ios.tsx': 'e0bf2d2c76ef74ef2bb262e20fa6ae9a453495d8f9330935f3c01c3930fdae4d',
}
texts = {}
for path, expected in sources.items():
    data = path.read_bytes()
    actual = hashlib.sha256(data).hexdigest()
    if actual != expected:
        sys.exit(f'Source drift: {path}\nExpected {expected}, got {actual}; re-review the model before updating.')
    texts[path.name] = data.decode()

pan = texts['PanModalSheet.swift']
start = pan.index('struct PanModalBodyPan:')
end = pan.index('// PanModalPresentationController.swift:453', start)
body = pan[start:end]
status = pan[end:]
# Both window-level recognizers reject touches and callbacks from a non-topmost host.
topmost = body.count('isTopmostPresentation(probe)') >= 2 and status.count('isTopmostPresentation(probe)') >= 2
asset = texts['ExpandedAssetSheet.swift']
membership = texts['MembershipScreen.swift']
asset_nested = '.panModalSheet(item: $swapSelection' in asset and 'swapSelection = AssetSwapSelection' in asset
membership_root = 'router.presentSwap(SwapPrefill(inputAsset: nil, outputAsset: asset))' in membership
change_wallet_replace = 'router.replace(.addWallet)' in texts['ChangeWalletSheet.swift'] and 'replace(Routes.ADD_WALLET_NAVIGATOR' in texts['ChangeWalletSheet.tsx']
router = texts['AppRouter.swift']
root = texts['RainbowSwiftApp.swift']
stack_router = all(token in router for token in (
    'sheets.lastIndex(of: route)', 'sheets.removeSubrange((index + 1)...)',
    'sheets.append(route)', 'sheets[sheets.count - 1] = route',
    'sheets.removeSubrange(level...)'))
recursive_host = 'RootSheetPresenter(level: level + 1' in root and 'router.sheet(at: level)' in root
port_notifications = texts['NotificationRouting.swift']
rn_notifications = texts['NotificationsHandler.tsx']
marketing_block = port_notifications.split('case "marketing":', 1)[1].split('case "wc":', 1)[0]
notification_handoff = ('action(route, props, router)' in marketing_block and 'dismissThen' not in marketing_block and 'Navigation.handleAction((Routes as any)[data.route]' in rn_notifications)
gesture_kernel = all(token in pan for token in (
    'let delta = value - (lastDragTranslation ?? 0)',
    'let proposed = unresisted + delta',
    'dragOffset = max(next, min(anchoredOffset, resistance))',
    'dragOffset <= min(anchoredOffset, resistance) && velocity < 0',
    'abs(velocity) - 1000 * (1 - 0.7) > 0',
))
if not all((topmost, asset_nested, membership_root, gesture_kernel, stack_router, recursive_host, notification_handoff, change_wallet_replace)):
    sys.exit('A source fact required by the abstraction is missing; re-review the model.')
(out / 'SourceFacts.tla').write_text(
    '---------------- MODULE SourceFacts ----------------\n'
    + 'HasTopmostGuard == ' + ('TRUE' if topmost else 'FALSE') + '\n'
    + 'AssetSwapIsNested == ' + ('TRUE' if asset_nested else 'FALSE') + '\n'
    + 'StackRouterSource == ' + ('TRUE' if stack_router else 'FALSE') + '\n'
    + 'NotificationNavigatesDirectly == ' + ('TRUE' if notification_handoff else 'FALSE') + '\n'
    + 'UpdatedGestureKernel == ' + ('TRUE' if gesture_kernel else 'FALSE') + '\n'
    + '===================================================\n'
)
# Preserve the exact source in the temporary run directory, rather than a hand copy.
for path in sources:
    (out / ('extracted-' + path.name)).write_text(texts[path.name])
print('Source revisions verified; extracted', len(sources), 'files; topmost guard:', topmost)
