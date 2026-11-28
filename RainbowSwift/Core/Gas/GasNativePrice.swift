import Foundation
// MARK: - Native price

/// createExternalTokenStore.ts: the chain's native asset price in USD, from wallet holdings or the metadata API.
enum GasNativePrice {
  static func fetch(chainID: Int) async -> Double? {
    guard let native = (try? BackendNetworksClient.bundledNetworks())?.first(where: { $0.id == chainID })?.nativeAsset else { return nil }
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { price { value } } }"
    let token = (try? await ExternalTokenCache.fetch(address: native.address, chainID: chainID, currency: "USD", query: query))
      ?? ExternalTokenCache.cached(address: native.address, chainID: chainID, currency: "USD", query: query)
    guard let price = token?["price"] as? [String: Any] else { return nil }
    return (price["value"] as? NSNumber)?.doubleValue ?? Double(price["value"] as? String ?? "")
  }
}
