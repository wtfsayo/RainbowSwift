import Foundation

// MARK: - Static display data (live data comes from EthereumRPC + WalletCore)

enum MockData {
  /// Non-ETH assets for display; the ETH row is replaced by the live Sepolia balance.
  static func otherAssets(ethBalance: Double) -> [TokenAsset] {
    [
      TokenAsset(id: "usdc", symbol: "USDC", name: "USD Coin",
                 address: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48", decimals: 6,
                 balance: 0, price: 1.0, priceChange24h: 0.01),
      TokenAsset(id: "uni", symbol: "UNI", name: "Uniswap",
                 address: "0x1f9840a85d5aF5bf1D1762F925BDADdC4201F984", decimals: 18,
                 balance: 0, price: 11.92, priceChange24h: -1.82),
      TokenAsset(id: "link", symbol: "LINK", name: "Chainlink",
                 address: "0x514910771AF9Ca656af840dff83E8264EcF986CA", decimals: 18,
                 balance: 0, price: 21.45, priceChange24h: 5.67),
    ]
  }

  static func trending() -> [TokenAsset] {
    [
      TokenAsset(id: "sol", symbol: "SOL", name: "Solana", address: nil, decimals: 9,
                 balance: 0, price: 187.20, priceChange24h: 6.9),
      TokenAsset(id: "doge", symbol: "DOGE", name: "Dogecoin", address: nil, decimals: 8,
                 balance: 0, price: 0.32, priceChange24h: 4.2),
      TokenAsset(id: "aave", symbol: "AAVE", name: "Aave",
                 address: "0x7Fc66500c84A76Ad7e9c93437bFc5Ac33E2DDaE9", decimals: 18,
                 balance: 0, price: 245.10, priceChange24h: -2.1),
    ]
  }
}
