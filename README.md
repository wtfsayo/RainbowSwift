# RainbowSwift

Native SwiftUI iOS port of Rainbow wallet (React Native v2.0.50).

Feature files under `RainbowSwift/Features/` start with a `// Port of <path>` header pointing to the corresponding file in `rainbow-me/rainbow`.

## Requirements

- Xcode with the iOS 17.0+ SDK (Swift 5)
- CocoaPods (`TrustWalletCore` 3.1.36)
- XcodeGen (only needed if you edit `project.yml` and regenerate `RainbowSwift.xcodeproj`)

Swift Package Manager dependencies (`ReownWalletKit`, `FirebaseMessaging`, `ENSNormalize`, `swift-markdown`) are declared in `project.yml` and resolved by Xcode.

## Building

Install pods and open the workspace:

```sh
pod install
open RainbowSwift.xcworkspace
```

Select the `RainbowSwift` scheme and run on an iOS Simulator. Simulator builds are ad-hoc signed in `project.yml` so Keychain wallet storage works without a developer team.

### Environment keys

A pre-build phase runs `scripts/sync-env.sh`, which reads `../rainbow/.env` (or `RAINBOW_ENV_FILE`) and writes the git-ignored `RainbowSwift/Generated/Env.swift`. If `.env` is missing, keys default to empty strings so the project still builds and runs, while keyed backend features report a missing key at runtime.

### Local Anvil fork

For local transaction and swap testing against a mainnet fork:

```sh
./scripts/anvil-fork.sh
```

This starts `anvil` on port `8545` (override upstream RPC with `FORK_URL` and port with `PORT`).

## Project layout

- `RainbowSwift/App/`: app entry point, `AppModel`, `AppRouter`, deep links, notification routing, tab bar
- `RainbowSwift/Core/`: accounts, assets, cloud backup, chains, config, dApp provider, delegation, gas, hardware wallet, ENS/identity, networking, platform API, transactions
- `RainbowSwift/DesignSystem/`: color tokens, typography, `PanModalSheet`, `RainbowBlurView`, `RainbowCoinIcon`, charts, skeletons, toasts
- `RainbowSwift/Features/`: SwiftUI screens and sheets ported from React Native
- `UnitTests/`, `UITests/`: unit and UI test targets
- `scripts/`: `sync-env.sh`, `check-secrets.sh`, `check-port-headers.sh`, `anvil-fork.sh`, `update-backend-networks.js`, `export-test-shots.sh`
- `verification/`: formal and differential parity checks (`lean`, `smt`, `tla`, `fuzz`, `empirical`)
- `docs/screen-map.md`: screen and route mapping against the React Native app

## Verification

- `./scripts/check-secrets.sh` checks tracked files and git history against a local `.env` file.
- `./scripts/check-port-headers.sh` checks that every file in `RainbowSwift/Features/` cites an existing source path in `../rainbow`.
- `verification/lean/run.sh`, `verification/smt/run.sh`, `verification/tla/run.sh`, and `verification/fuzz/run.sh` run the formal and differential parity checks (see each directory's README for tool prerequisites).

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).
