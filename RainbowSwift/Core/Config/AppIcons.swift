// Port of src/features/app-icon/models/appIcons.ts
import Foundation
import WalletCore
import OSLog

extension Preference where Value == Bool {
  static func unlockedAppIcon(_ id: String) -> Self { Self(key: "unlockableAppIcons.\(id)", defaultValue: false) }
}

struct SettingsAppIcon: Identifiable {
  struct Gate {
    let chain: Int
    let checker: String
    let contracts: [String]
  }

  let id: String
  let name: String
  let accent: UInt32
  let gates: [Gate]
  var showsUnlockNotification = false

  static let all: [SettingsAppIcon] = [
    .init(id: "og", name: "OG", accent: RColor.iconNavy, gates: []),
    .init(id: "pixel", name: "Pixel", accent: RColor.iconNavy, gates: []),
    .init(id: "optimism", name: "Optimism", accent: RColor.iconOptimism, gates: [.init(chain: 10, checker: "0x5A9D9FFBd5a22f2790AF726550920B845c3A6B35", contracts: ["0x81b30ff521D1fEB67EDE32db726D95714eb00637"])]),
    .init(id: "smol", name: "SMOL", accent: RColor.iconSmol, gates: [.init(chain: 42161, checker: "0x5A9D9FFBd5a22f2790AF726550920B845c3A6B35", contracts: ["0x6325439389e0797ab35752b4f43a14c004f22a9c", "0xa7f1462e0ecdeebdee4faf6681148ca96db78777", "0x17dacad7975960833f374622fad08b90ed67d1b5", "0xf6cc57c45ce730496b4d3df36b9a4e4c3a1b9754", "0xae0d0c4cc3335fd49402781e406adf3f02d41bca", "0xa1e417c09211b9ec12ea25f97429d0772749bbf2"])]),
    .init(id: "zora", name: "Zora", accent: RColor.iconNavy, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0x7492e30d60d96c58ed0f0dc2fe536098c620c4c0"])]),
    .init(id: "golddoge", name: "GOLDDOGE", accent: RColor.iconDoge, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0x1cad624e9db9a1c26187e5d49e0077ff9d90cbe2"])]),
    .init(id: "raindoge", name: "RAINDOGE", accent: RColor.iconDoge, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0x6d60e6c4038b20cbba263ff842fec852f0550041"])]),
    .init(id: "pooly", name: "Rainbow Pooly", accent: RColor.iconPooly, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0x86fa5a5927fbaa82218743607765ec0f63e46bfa", "0x90b3832e2f2ade2fe382a911805b6933c056d6ed"])]),
    .init(id: "finiliar", name: "Rainbow Finiliar", accent: RColor.iconFiniliar, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0x5a0121a0a21232ec0d024dab9017314509026480", "0xc5f18a7bf825c2b0433102da5bc79c9edfc3fa89"]), .init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x34e817d631b7fb79a54638c01c03421d124e35a7"])]),
    .init(id: "zorb", name: "Rainbow Zorb Energy", accent: RColor.iconZorb, gates: [.init(chain: 7777777, checker: "0x75efed6B8AF6B0490c2899e489c58EF26E3D0898", contracts: ["0x12e4527e2807978a49469f8d757abf5e07b32b8f"])]),
    .init(id: "poolboy", name: "Rainbow Poolboy", accent: RColor.iconPoolboy, gates: [.init(chain: 1, checker: "0xc4A8619B3980d84F6d59d416d415007A1217fEc8", contracts: ["0xf25298fa62a2eb94fc06626966f6f21399b4c508"])]),
    .init(id: "adworld", name: "Rainbow World", accent: RColor.iconWorld, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x87073e9a3f85bb59821bb01acf0e8fde92891e4e"])]),
    .init(id: "farcaster", name: "Rainbowcast", accent: RColor.iconFarcaster, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x76843c8f8a369d29c719141a065ff561abe2420b"])]),
    .init(id: "redacted", name: "Redacted Rainbow", accent: RColor.iconNavy, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x8C3f001A893f3B561dBCaa80f075ecc7A5B92690"])], showsUnlockNotification: true),
    .init(id: "baggy", name: "Rainbow Baggy", accent: RColor.iconBaggy, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x6FaC772b0d65E475CE22288c066a1B4ea06c4223"])], showsUnlockNotification: true),
    .init(id: "chonks", name: "The Chonkiest Icon", accent: RColor.Values.action.light, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0xA19d830dA98892343FE650E77ED8a1bABf4DEAcB"])], showsUnlockNotification: true),
    .init(id: "mog", name: "Rainbow Mogs", accent: RColor.Values.action.light, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0xf460cB40243B7562D9393383A0C6301e4C542D1b"])], showsUnlockNotification: true),
    .init(id: "rnbw", name: "Golden $RNBW", accent: RColor.iconRnbw, gates: [.init(chain: 8453, checker: "0xa5d7b264ad7039F54A670c27Fe5A64CAd0FE0cCe", contracts: ["0x94515a42bA976435d2D4fD9CF3BF0B36e9EDcCE8"])], showsUnlockNotification: true),
  ]

  var unlocked: Bool { gates.isEmpty || Preference<Bool>.unlockedAppIcon(id).value }

  static func checkUnlocks(wallets: [Account]) async -> SettingsAppIcon? {
    let addresses = wallets.filter { !$0.isReadOnly }.map(\.address).filter(AddressValidation.isValidAddress)
    guard !addresses.isEmpty else { return nil }
    func word(_ value: Int) -> String { let hex = String(value, radix: 16); return String(repeating: "0", count: 64 - hex.count) + hex }
    func addressWord(_ address: String) -> String { String(repeating: "0", count: 24) + address.dropFirst(2).lowercased() }
    let selector = Hash.keccak256(data: Data("areOwners(address[],address[])".utf8)).prefix(4).hexString
    for icon in all where !icon.gates.isEmpty && !icon.unlocked {
      for gate in icon.gates {
        guard let network = TransferNetwork.broadcasting(chainId: gate.chain) else { continue }
        let contracts = gate.contracts
        let data = "0x" + selector + word(64) + word(96 + contracts.count * 32) + word(contracts.count) + contracts.map(addressWord).joined() + word(addresses.count) + addresses.map(addressWord).joined()
        let result: String
        do {
          result = try await network.rpc.ethCall(to: gate.checker, data: data)
        } catch {
          Logger().error("[unlockableAppIconCheck]: \(error.localizedDescription, privacy: .public)")
          continue
        }
        guard let value = Decimal(hexQuantity: result), value > 0 else { continue }
        Preference<Bool>.unlockedAppIcon(icon.id).set(true)
        if icon.showsUnlockNotification { return icon }
        break
      }
    }
    return nil
  }
}
