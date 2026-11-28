// Port of src/features/cash/stores/cashBuyOrderStore.ts
import Foundation
import Observation
import os

// Port of src/features/cash/stores/cashBuyOrderStore.ts:103-355 and constants.ts:11-18.
@MainActor
@Observable final class CashBuyOrderStore {
  static let shared = CashBuyOrderStore()
  struct Spec: Codable, Equatable {
    let id: String
    let cardID: String
    let amount: String
    let address: String
    let expiresAt: Date
    let submittedAt: Date
  }
  enum State: Equatable {
    case idle, submitting(Spec), probing(Spec), paused(Spec), polling(Spec), notPlaced(Spec)
    case success, failed(paymentRejected: Bool), accessRefused(Spec), authRequired(Spec)
  }
  var isProcessing: Bool {
    switch state {
    case .submitting, .probing, .polling: return true
    default: return false
    }
  }
  var isPolling: Bool { if case .polling = state { return true }; return false }
  private struct Persisted: Codable { let spec: Spec; let polling: Bool }
  private struct WireAsset: Encodable { let asset = "CRYPTO_ASSET_USDC"; let network = "NETWORK_BASE" }
  private struct WireOrder: Encodable {
    let id: String
    let cardId: String
    let depositAmount: String
    let walletAddress: String
    let expireTime: String
    let cryptoAsset = WireAsset()
  }
  private struct WireResponse: Decodable {
    struct Order: Decodable {
      struct CryptoAmount: Decodable {
        struct Asset: Decodable { let asset: String; let network: String }
        let amount: String
        let asset: Asset
      }
      struct FiatAmount: Decodable { let amount: String; let currency: String }
      let status: String
      let failureReason: String?
      let transactionHash: String?
      let walletAddress: String?
      let cryptoAmount: CryptoAmount?
      let fiatAmount: FiatAmount?
      enum CodingKeys: String, CodingKey { case status, failureReason, transactionHash, walletAddress, cryptoAmount, fiatAmount }
      init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        status = try values.decode(String.self, forKey: .status)
        failureReason = try? values.decode(String.self, forKey: .failureReason)
        transactionHash = try? values.decode(String.self, forKey: .transactionHash)
        walletAddress = try? values.decode(String.self, forKey: .walletAddress)
        cryptoAmount = try? values.decode(CryptoAmount.self, forKey: .cryptoAmount)
        fiatAmount = try? values.decode(FiatAmount.self, forKey: .fiatAmount)
      }
    }
    let order: Order
  }
  private enum RequestError: Error { case unauthorized, forbidden, http(Int, Date?), badResponse }
  private(set) var state: State = .idle
  private(set) var paymentSettled = false
  private var generation = 0
  private var probeInFlight = false
  private var testOrderStep = 0
  private var serverClock: (date: Date, uptime: TimeInterval)?
  private let session: URLSession = .shared

  private init() {
    if let data = Preference<Data?>.cashPendingOrder.value {
      do {
        let persisted = try JSONDecoder().decode(Persisted.self, from: data)
        state = persisted.polling ? .polling(persisted.spec) : .paused(persisted.spec)
      } catch {
        Logger(subsystem: "me.rainbow", category: "Cash").error("Unable to decode pending cash order: \(error.localizedDescription, privacy: .public)")
      }
    }
  }
  private var serverNow: Date {
    guard let clock = serverClock else { return Date() }
    return clock.date.addingTimeInterval(ProcessInfo.processInfo.systemUptime - clock.uptime)
  }
  private func updateClock(_ date: Date?) {
    guard let date else { return }
    if serverClock == nil || date > serverNow { serverClock = (date, ProcessInfo.processInfo.systemUptime) }
  }
  private func save(_ spec: Spec, polling: Bool) {
    do {
      let data = try JSONEncoder().encode(Persisted(spec: spec, polling: polling))
      Preference<Data?>.cashPendingOrder.set(data)
    } catch {
      Logger(subsystem: "me.rainbow", category: "Cash").error("Unable to encode pending cash order: \(error.localizedDescription, privacy: .public)")
    }
  }
  private func clear() { Preference<Data?>.cashPendingOrder.remove() }
  private func dateHeader(_ response: HTTPURLResponse) -> Date? {
    guard let value = response.value(forHTTPHeaderField: "Date") else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    return formatter.date(from: value)
  }
  private func request(_ spec: Spec, token: String, create: Bool) async throws -> WireResponse? {
    let path = create ? "/ramp/orders/buy" : "/ramp/orders/\(spec.id)"
    guard let url = URL(string: Env.platformBaseURL + "/v1" + path) else { throw RequestError.badResponse }
    var request = URLRequest(url: url)
    request.httpMethod = create ? "POST" : "GET"
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    if create {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      let body = WireOrder(id: spec.id, cardId: spec.cardID, depositAmount: spec.amount, walletAddress: spec.address, expireTime: formatter.string(from: spec.expiresAt))
      request.httpBody = try JSONEncoder().encode(body)
    }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw RequestError.badResponse }
    let date = dateHeader(http)
    updateClock(date)
    switch http.statusCode {
    case 200..<300: break
    case 401: throw RequestError.unauthorized
    case 403: throw RequestError.forbidden
    default: throw RequestError.http(http.statusCode, date)
    }
    if create { return nil }
    return try JSONDecoder().decode(WireResponse.self, from: data)
  }
  private func active(_ spec: Spec) -> Bool {
    switch state {
    case .submitting(let current), .probing(let current), .paused(let current), .polling(let current), .authRequired(let current):
      return current == spec
    default: return false
    }
  }

  func submit(cardID: String, amount: String, address: String) async {
    switch state {
    case .submitting, .probing, .paused, .polling, .authRequired: return
    default: break
    }
    let retained: Spec?
    switch state {
    case .notPlaced(let spec), .accessRefused(let spec):
      retained = spec.cardID == cardID && spec.amount == amount && spec.address == address ? spec : nil
    default: retained = nil
    }
    let spec = Spec(id: retained?.id ?? UUID().uuidString.lowercased(), cardID: cardID, amount: amount, address: address,
                    expiresAt: serverNow.addingTimeInterval(60), submittedAt: Date())
    generation += 1
    let run = generation
    paymentSettled = false
    save(spec, polling: false)
    state = .submitting(spec)
    let token: String
    do { token = try await CashAuthentication.shared.accessToken() }
    catch { if generation == run { state = .authRequired(spec) }; return }
    // RN features/cash/services/rampClient.ts:400-478 simulates test orders.
    if CashTestMode.enabled {
      testOrderStep = 0
      state = .polling(spec)
      save(spec, polling: true)
      return
    }
    var replay = 0
    while generation == run && active(spec) {
      if replay > 0 {
        let backoff = TimeInterval(replay)
        if serverNow.addingTimeInterval(backoff + 2) >= spec.expiresAt { break }
        // RN features/cash/stores/cashBuyOrderStore.ts:199.
        do { try await Task.sleep(for: .seconds(backoff)) } catch { return }
        guard generation == run, active(spec) else { return }
      }
      do {
        _ = try await request(spec, token: token, create: true)
        guard generation == run, active(spec) else { return }
        state = .polling(spec); save(spec, polling: true)
        return
      } catch RequestError.unauthorized {
        guard generation == run, active(spec) else { return }
        if case .polling = state { return }
        if replay == 0 { state = .authRequired(spec) } else { state = .paused(spec) }
        return
      } catch RequestError.forbidden {
        guard generation == run, active(spec) else { return }
        if case .polling = state { return }
        if replay == 0 { state = .accessRefused(spec) } else { state = .paused(spec) }
        return
      } catch RequestError.http(let status, _) where status >= 400 && status < 500 && status != 408 && status != 429 {
        guard generation == run, active(spec) else { return }
        if case .polling = state { return }
        if replay == 0 { state = .failed(paymentRejected: false); clear() } else { state = .paused(spec) }
        return
      } catch { replay += 1 }
    }
    guard generation == run, active(spec) else { return }
    let creationClosed = ceil(spec.expiresAt.timeIntervalSince1970 + 2)
    let wait = creationClosed - serverNow.timeIntervalSince1970
    // RN features/cash/stores/cashBuyOrderStore.ts:250.
    if wait > 0 { do { try await Task.sleep(for: .seconds(wait)) } catch { return } }
    guard generation == run, active(spec) else { return }
    await probe(spec)
  }
  func resume() async {
    switch state {
    case .submitting(let spec), .probing(let spec), .paused(let spec), .authRequired(let spec), .polling(let spec): await probe(spec)
    default: break
    }
  }
  func pollWhileNeeded() async {
    while !Task.isCancelled {
      guard case .polling(let spec) = state else { return }
      await resume()
      guard case .polling = state else { return }
      let interval: TimeInterval = Date().timeIntervalSince(spec.submittedAt) < 300 ? 2 : 15
      // RN features/cash/screens/add-cash-sheet/AddCashSheet.tsx:450-453.
      do { try await Task.sleep(for: .seconds(interval)) } catch { return }
    }
  }

  private func probe(_ spec: Spec) async {
    guard !probeInFlight else { return }
    probeInFlight = true
    defer { probeInFlight = false }
    guard let token = CashAccountStore.shared.cachedAccessToken else { state = .authRequired(spec); return }
    if CashTestMode.enabled {
      testOrderStep += 1
      if testOrderStep < 3 {
        state = .polling(spec)
      } else {
        let purchase = PendingCashPurchase(hash: "mock-tx-\(spec.id)", walletAddress: spec.address, cryptoAmount: spec.amount,
                                           fiatAmount: spec.amount, fiatCurrency: "USD", chainID: 8453,
                                           createdAt: Date(), resolution: nil, resolvedAt: nil)
        PendingCashPurchaseStore.save(purchase)
        state = .success
        clear()
      }
      return
    }
    let run = generation
    if case .polling = state {
      save(spec, polling: true)
    } else {
      state = .probing(spec); save(spec, polling: false)
    }
    do {
      guard let result = try await request(spec, token: token, create: false), generation == run, active(spec) else { return }
      switch result.order.status {
      case "ORDER_STATUS_COMPLETED":
        let order = result.order
        if let hash = order.transactionHash, !hash.isEmpty,
           let address = order.walletAddress, AddressValidation.isValidWallet(address),
           let amount = order.cryptoAmount, amount.asset.asset == "CRYPTO_ASSET_USDC",
           let quantity = Decimal(string: amount.amount), quantity > 0,
           let chainID = CashPurchaseNetwork(wireName: amount.asset.network)?.chainID {
          let purchase = PendingCashPurchase(hash: hash, walletAddress: address, cryptoAmount: amount.amount,
                                             fiatAmount: order.fiatAmount?.amount, fiatCurrency: order.fiatAmount?.currency,
                                             chainID: chainID, createdAt: Date(), resolution: nil, resolvedAt: nil)
          PendingCashPurchaseStore.save(purchase)
        } else {
          // RN cashBuyOrderStore.ts:131-143 logs an enqueue failure but still completes the order.
          Logger(subsystem: "me.rainbow", category: "Cash").error("Unable to enqueue completed cash purchase")
        }
        state = .success; clear()
      case "ORDER_STATUS_FAILED": state = .failed(paymentRejected: result.order.failureReason == "ORDER_FAILURE_REASON_PAYMENT_REJECTED"); clear()
      case "ORDER_STATUS_PENDING", "ORDER_STATUS_PROCESSING":
        paymentSettled = result.order.status == "ORDER_STATUS_PROCESSING"
        state = .polling(spec); save(spec, polling: true)
      default: state = .paused(spec)
      }
    } catch RequestError.unauthorized { if generation == run && active(spec) { CashAccountStore.shared.clearToken(); state = .authRequired(spec) } }
    catch RequestError.http(404, let date) {
      guard generation == run, active(spec) else { return }
      if let date, date.timeIntervalSince1970 >= ceil(spec.expiresAt.timeIntervalSince1970 + 2) { state = .notPlaced(spec); clear() }
      else { state = .paused(spec) }
    } catch { if generation == run && active(spec) { state = .paused(spec) } }
  }
  func reset() {
    switch state {
    case .submitting, .probing, .paused, .polling, .authRequired: return
    default: generation += 1; state = .idle; clear()
    }
  }
}
