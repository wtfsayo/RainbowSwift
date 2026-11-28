import Foundation

// src/features/currency/supportedCurrencies.ts and src/languages/en_US.json
struct NativeCurrency: Hashable, Identifiable {
  let code: String
  let symbol: String
  let decimals: Int
  let emoji: String
  let label: String
  var trimsTrailingZeros = false
  var symbolFollowsAmount = false
  var id: String { code }

  static let all: [NativeCurrency] = [
    .init(code: "ETH", symbol: "Ξ", decimals: 18, emoji: "🔷", label: "Ethereum", trimsTrailingZeros: true),
    .init(code: "USD", symbol: "$", decimals: 2, emoji: "🇺🇸", label: "United States Dollar"),
    .init(code: "EUR", symbol: "€", decimals: 2, emoji: "🇪🇺", label: "Euro"),
    .init(code: "GBP", symbol: "£", decimals: 2, emoji: "🇬🇧", label: "British Pound"),
    .init(code: "AUD", symbol: "A$", decimals: 2, emoji: "🇦🇺", label: "Australian Dollar"),
    .init(code: "CNY", symbol: "¥", decimals: 2, emoji: "🇨🇳", label: "Chinese Yuan"),
    .init(code: "KRW", symbol: "₩", decimals: 0, emoji: "🇰🇷", label: "South Korean Won"),
    .init(code: "RUB", symbol: "₽", decimals: 2, emoji: "🇷🇺", label: "Russian Ruble", symbolFollowsAmount: true),
    .init(code: "INR", symbol: "₹", decimals: 2, emoji: "🇮🇳", label: "Indian Rupee"),
    .init(code: "JPY", symbol: "¥", decimals: 0, emoji: "🇯🇵", label: "Japanese Yen"),
    .init(code: "TRY", symbol: "₺", decimals: 2, emoji: "🇹🇷", label: "Turkish Lira"),
    .init(code: "CAD", symbol: "CA$", decimals: 2, emoji: "🇨🇦", label: "Canadian Dollar"),
    .init(code: "NZD", symbol: "NZ$", decimals: 2, emoji: "🇳🇿", label: "New Zealand Dollar"),
    .init(code: "ZAR", symbol: "R", decimals: 2, emoji: "🇿🇦", label: "South African Rand"),
  ]
  static let usd = all[1]
  static var selected: NativeCurrency {
    get { all.first { $0.code == Preference<String>.nativeCurrency.value } ?? .usd }
    set { Preference<String>.nativeCurrency.set(newValue.code) }
  }
}
