// Port of src/state/liveTokens/polymarketAdapter.ts
import Foundation
import Observation

// Port of src/state/liveTokens/polymarketAdapter.ts and liveTokensStore.ts.
@MainActor @Observable final class PolymarketLivePrices {
  private(set) var buy: [String: Double] = [:]
  private(set) var sell: [String: Double] = [:]

  func poll(tokenIDs: [String], interval: Duration = .seconds(2), includeBuy: Bool = true) async {
    let ids = Array(Set(tokenIDs.filter { !$0.isEmpty }))
    guard !ids.isEmpty else { return }
    // RN liveTokensStore.ts:21-27 polls active-route subscriptions at two or five seconds.
    while !Task.isCancelled {
      await refresh(ids, includeBuy: includeBuy)
      do { try await Task.sleep(for: interval) } catch { return }
    }
  }

  private func refresh(_ ids: [String], includeBuy: Bool) async {
    var request = URLRequest(url: URL(string: "https://clob.polymarket.com/prices")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let body = ids.flatMap { id in
      includeBuy ? [["token_id": id, "side": "BUY"], ["token_id": id, "side": "SELL"]] : [["token_id": id, "side": "SELL"]]
    }
    do {
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
      let (data, response) = try await URLSession.shared.data(for: request)
      guard (response as? HTTPURLResponse).map({ 200..<300 ~= $0.statusCode }) == true else { throw URLError(.badServerResponse) }
      let prices = try JSONDecoder().decode([String: [String: String]].self, from: data)
      guard !Task.isCancelled else { return }
      for (id, values) in prices {
        if let value = values["BUY"].flatMap(Double.init), value.isFinite { buy[id] = value }
        if let value = values["SELL"].flatMap(Double.init), value.isFinite { sell[id] = value }
      }
    } catch {
      // RN polymarketAdapter.ts:83-85 logs failures and retains previous prices.
      Log.warn("[polymarket] live prices failed: \(error.localizedDescription)")
    }
  }

}
