// Port of src/features/currency/stores/currencyConversionStore.ts
import Foundation
import Observation

@MainActor @Observable final class CurrencyConversionStore {
  static let shared = CurrencyConversionStore()
  private static let cacheTime: TimeInterval = 24 * 60 * 60
  private static let staleTime: TimeInterval = 10 * 60

  private struct Entry: Codable {
    let rate: Decimal
    let fetchedAt: Date
  }

  private struct RateResponse: Decodable {
    struct Result: Decodable { let conversionRate: String }
    let result: Result
  }

  private var entries: [String: Entry]

  private init() {
    let data = Preference<Data?>.currencyConversion.value
    let saved = data.flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    entries = saved.filter { Date().timeIntervalSince($0.value.fetchedAt) < Self.cacheTime && $0.value.rate > 0 }
  }

  func rate(for currency: String) -> Decimal? {
    let code = currency.uppercased()
    return code == "USD" ? 1 : entries[code]?.rate
  }

  func poll(currency: String) async {
    let code = currency.uppercased()
    guard code != "USD" else { return }
    await refresh(currency: code)
    while !Task.isCancelled {
      let fetchedAt = entries[code]?.fetchedAt
      // RN currencyConversionStore.ts:31-39 schedules subscribed queries at staleTime.
      let remaining = fetchedAt.map { Self.staleTime - Date().timeIntervalSince($0) } ?? 0
      let delay = remaining > 0 ? remaining : Self.staleTime
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      await refresh(currency: code)
    }
  }

  func refresh(currency: String) async {
    let code = currency.uppercased()
    guard code != "USD" else { return }
    if let entry = entries[code], Date().timeIntervalSince(entry.fetchedAt) < Self.staleTime { return }
    do {
      let rate: Decimal = try await QueryRetry.run {
        let response: RateResponse = try await PlatformClient().get("/rates/GetConversionRate", query: [
          URLQueryItem(name: "fromCurrency", value: "usd"),
          URLQueryItem(name: "toCurrency", value: code.lowercased())
        ])
        guard let rate = Decimal(string: response.result.conversionRate), rate > 0, !rate.isNaN else {
          throw URLError(.cannotParseResponse)
        }
        return rate
      }
      guard !Task.isCancelled else { return }
      entries[code] = Entry(rate: rate, fetchedAt: Date())
      if let data = try? JSONEncoder().encode(entries) {
        Preference<Data?>.currencyConversion.set(data)
      }
    } catch {
      // Keep the cached rate when a refresh fails.
    }
  }
}
