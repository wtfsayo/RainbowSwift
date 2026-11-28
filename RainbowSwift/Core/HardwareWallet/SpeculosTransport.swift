import Combine
import CoreBluetooth
import Foundation

@MainActor
final class SpeculosTransport: ObservableObject, LedgerTransport {
  @Published private(set) var state: LedgerBluetooth.State = .idle
  @Published private(set) var deviceID: UUID?
  @Published private(set) var lastError: String?
  @Published private(set) var adapterState: CBManagerState = .unknown
  var statePublisher: Published<LedgerBluetooth.State>.Publisher { $state }
  var deviceIDPublisher: Published<UUID?>.Publisher { $deviceID }
  var lastErrorPublisher: Published<String?>.Publisher { $lastError }
  var adapterStatePublisher: Published<CBManagerState>.Publisher { $adapterState }

  private static let id = UUID(uuidString: "5EC0105E-0000-4000-8000-000000000001")!
  private static let url = URL(string: "http://127.0.0.1:5001")!
  private var discovery: Task<Void, Never>?
  private var exchangeTask: Task<Data, Error>?
  private var generation = UUID()
  private var connecting = false

  private static func present() async -> Bool {
    var request = URLRequest(url: url.appendingPathComponent("events").appending(queryItems: [
      URLQueryItem(name: "currentscreenonly", value: "true")
    ]))
    request.timeoutInterval = 1
    guard let (_, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse else { return false }
    return (200..<300).contains(http.statusCode)
  }

  private static func apdu(_ apdu: Data) async throws -> Data {
    var request = URLRequest(url: url.appendingPathComponent("apdu"))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(["data": apdu.map { String(format: "%02x", $0) }.joined()])
    let data: Data
    let response: URLResponse
    do { (data, response) = try await URLSession.shared.data(for: request) }
    catch { throw LedgerError.disconnected }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw LedgerError.disconnected }
    guard let body = try? JSONDecoder().decode([String: String].self, from: data),
          let hex = body["data"], hex.utf8.count.isMultiple(of: 2) else { throw LedgerError.invalidData }
    let characters = Array(hex.utf8)
    var bytes = Data()
    for index in stride(from: 0, to: characters.count, by: 2) {
      guard let byte = UInt8(String(decoding: characters[index...index + 1], as: UTF8.self), radix: 16) else { throw LedgerError.invalidData }
      bytes.append(byte)
    }
    return try LedgerAPDU.response(bytes)
  }

  func startDiscovery() {
    disconnect()
    state = .scanning
    adapterState = .poweredOn
    discovery = Task {
      while !Task.isCancelled {
        let present = await Self.present()
        guard !Task.isCancelled else { return }
        if present { deviceID = Self.id; return }
        // RN e2e-shims/speculos-transport-ble.ts:42-49 polls discovery every second.
        do { try await Task.sleep(nanoseconds: 1_000_000_000) }
        catch { return }
      }
    }
  }

  func connect(deviceID: UUID?) async throws {
    if state == .ready, deviceID == nil || self.deviceID == deviceID { return }
    guard !connecting, exchangeTask == nil else { throw LedgerError.busy }
    disconnect()
    adapterState = .poweredOn
    state = .scanning
    lastError = nil
    connecting = true
    let generation = generation
    let present = await Self.present()
    guard generation == self.generation else { throw LedgerError.disconnected }
    connecting = false
    guard present, deviceID == nil || deviceID == Self.id else {
      fail(LedgerError.disconnected)
      throw LedgerError.disconnected
    }
    state = .connecting
    self.deviceID = Self.id
    state = .ready
  }

  func disconnect() {
    generation = UUID()
    discovery?.cancel()
    discovery = nil
    exchangeTask?.cancel()
    exchangeTask = nil
    connecting = false
    adapterState = .unknown
    deviceID = nil
    state = .idle
  }

  func exchange(_ apdu: Data) async throws -> Data {
    guard state == .ready else { throw LedgerError.disconnected }
    guard exchangeTask == nil, !connecting else { throw LedgerError.busy }
    let generation = generation
    let task = Task { try await Self.apdu(apdu) }
    exchangeTask = task
    do {
      let response = try await task.value
      guard generation == self.generation else { throw LedgerError.disconnected }
      exchangeTask = nil
      return response
    } catch {
      guard generation == self.generation else { throw LedgerError.disconnected }
      exchangeTask = nil
      if case LedgerError.disconnected = error { fail(error) }
      throw error
    }
  }

  private func fail(_ error: Error) {
    lastError = error.localizedDescription
    state = .failed
  }
}
