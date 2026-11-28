import Combine
import CoreBluetooth
import Foundation

@MainActor
protocol LedgerTransport: AnyObject {
  var statePublisher: Published<LedgerBluetooth.State>.Publisher { get }
  var deviceIDPublisher: Published<UUID?>.Publisher { get }
  var lastErrorPublisher: Published<String?>.Publisher { get }
  var adapterStatePublisher: Published<CBManagerState>.Publisher { get }
  func startDiscovery()
  func connect(deviceID: UUID?) async throws
  func disconnect()
  func exchange(_ apdu: Data) async throws -> Data
}

@MainActor
final class LedgerBluetooth: ObservableObject {
  static let shared: LedgerBluetooth = {
    // RN e2e-shims/speculos-transport-ble.ts replaces BLE in the test build.
    if AppEnvironment.isTest { return LedgerBluetooth(transport: SpeculosTransport()) }
    return LedgerBluetooth(transport: LedgerBLETransport())
  }()
  enum State: Equatable { case idle, scanning, connecting, ready, failed }
  @Published private(set) var state: State = .idle
  @Published private(set) var deviceID: UUID?
  @Published private(set) var lastError: String?
  @Published private(set) var adapterState: CBManagerState = .unknown
  private let transport: any LedgerTransport
  private var subscriptions = Set<AnyCancellable>()

  init(transport: any LedgerTransport) {
    self.transport = transport
    transport.statePublisher.sink { [weak self] in self?.state = $0 }.store(in: &subscriptions)
    transport.deviceIDPublisher.sink { [weak self] in self?.deviceID = $0 }.store(in: &subscriptions)
    transport.lastErrorPublisher.sink { [weak self] in self?.lastError = $0 }.store(in: &subscriptions)
    transport.adapterStatePublisher.sink { [weak self] in self?.adapterState = $0 }.store(in: &subscriptions)
  }

  func startDiscovery() { transport.startDiscovery() }
  func connect(deviceID: UUID? = nil) async throws { try await transport.connect(deviceID: deviceID) }
  func disconnect() { transport.disconnect() }
  func exchange(_ apdu: Data) async throws -> Data { try await transport.exchange(apdu) }
}
