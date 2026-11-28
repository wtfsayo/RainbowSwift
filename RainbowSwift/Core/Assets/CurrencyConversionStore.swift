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
  private(set) var refreshErrors: [String: String] = [:]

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
    while !Task.isCancelled {
      await refresh(currency: currency)
      // RN currencyConversionStore.ts:38 marks rates stale after ten minutes.
      do { try await Task.sleep(for: .seconds(60)) } catch { return }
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
      refreshErrors[code] = nil
      if let data = try? JSONEncoder().encode(entries) {
        Preference<Data?>.currencyConversion.set(data)
      }
    } catch {
      guard !Task.isCancelled else { return }
      refreshErrors[code] = error.localizedDescription
    }
  }
}
