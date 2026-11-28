// Port of src/__swaps__/utils/swaps.ts
import Foundation

enum SwapSlippage {
  static func defaultBips(chainId: Int, remoteConfig: RemoteConfigStore) -> Int {
    let configured = (remoteConfig.value("default_slippage_bips_chainId") as? [String: Any])?[String(chainId)] as? Int
    let fallback = chainId == 1 ? 100 : [56, 137].contains(chainId) ? 200 : 500
    return (configured ?? 0) > 0 ? configured! : fallback
  }
}
