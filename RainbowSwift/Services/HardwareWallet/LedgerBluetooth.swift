import Foundation
import CoreBluetooth

// @ledgerhq/devices/lib/index.js:64-125, ble/{sendAPDU,receiveAPDU}.js;
// @ledgerhq/react-native-hw-transport-ble/lib/BleTransport.js:203-243,590-628.
@MainActor
final class LedgerBluetooth: NSObject, ObservableObject {
  static let shared = LedgerBluetooth()
  enum State: Equatable { case idle, scanning, connecting, ready, failed }
  @Published private(set) var state: State = .idle
  @Published private(set) var deviceID: UUID?
  @Published private(set) var lastError: String?
  @Published private(set) var adapterState: CBManagerState = .unknown

  private static let models = ["0004", "6004", "3004"]
  private static func uuid(_ model: String, _ characteristic: String) -> CBUUID {
    CBUUID(string: "13D63400-2C97-\(model)-\(characteristic)-4C6564676572")
  }
  private var central: CBCentralManager?
  private var peripheral: CBPeripheral?
  private var writeCharacteristic: CBCharacteristic?
  private var notifyCharacteristic: CBCharacteristic?
  private var model: String?
  private var mtu = 20
  private var readyContinuation: CheckedContinuation<Void, Error>?
  private var exchangeContinuation: CheckedContinuation<Data, Error>?
  private var receiver = LedgerAPDU.Receiver()
  private var outgoing = [Data]()
  private var writing = false
  private var waitingForMTU = false
  private var reconnectID: UUID?
  private var discovering = false
  private static let speculosID = UUID(uuidString: "5EC0105E-0000-4000-8000-000000000001")!
  private static let speculosURL = URL(string: "http://127.0.0.1:5001")!
  private var speculosDiscovery: Task<Void, Never>?
  private var speculosExchange: Task<Data, Error>?
  private var speculosGeneration = UUID()
  private var speculosConnecting = false

  private static func speculosPresent() async -> Bool {
    var request = URLRequest(url: speculosURL.appendingPathComponent("events").appending(queryItems: [
      URLQueryItem(name: "currentscreenonly", value: "true")
    ]))
    request.timeoutInterval = 1
    guard let (_, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse else { return false }
    return (200..<300).contains(http.statusCode)
  }

  private static func speculosAPDU(_ apdu: Data) async throws -> Data {
    var request = URLRequest(url: speculosURL.appendingPathComponent("apdu"))
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONEncoder().encode(["data": apdu.map { String(format: "%02x", $0) }.joined()])
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch {
      throw LedgerError.disconnected
    }
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw LedgerError.disconnected
    }
    guard let body = try? JSONDecoder().decode([String: String].self, from: data),
          let hex = body["data"], hex.utf8.count.isMultiple(of: 2) else { throw LedgerError.invalidData }
    let characters = Array(hex.utf8)
    var bytes = Data()
    for index in stride(from: 0, to: characters.count, by: 2) {
      guard let byte = UInt8(String(decoding: characters[index...index + 1], as: UTF8.self), radix: 16) else {
        throw LedgerError.invalidData
      }
      bytes.append(byte)
    }
    return try LedgerAPDU.response(bytes)
  }

  func startDiscovery() {
    disconnect()
    if AppEnvironment.isTest {
      discovering = true
      state = .scanning
      adapterState = .poweredOn
      speculosDiscovery = Task {
        while !Task.isCancelled {
          let present = await Self.speculosPresent()
          guard !Task.isCancelled else { return }
          if present {
            deviceID = Self.speculosID
            return
          }
          try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
      }
      return
    }
    discovering = true
    reconnectID = nil
    state = .scanning
    central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
  }

  func connect(deviceID: UUID? = nil) async throws {
    if state == .ready, deviceID == nil || self.deviceID == deviceID { return }
    if AppEnvironment.isTest {
      guard !speculosConnecting, speculosExchange == nil else { throw LedgerError.busy }
      disconnect()
      adapterState = .poweredOn
      state = .scanning
      lastError = nil
      speculosConnecting = true
      let generation = speculosGeneration
      let present = await Self.speculosPresent()
      guard generation == speculosGeneration else { throw LedgerError.disconnected }
      speculosConnecting = false
      guard present, deviceID == nil || deviceID == Self.speculosID else {
        fail(LedgerError.disconnected)
        throw LedgerError.disconnected
      }
      state = .connecting
      self.deviceID = Self.speculosID
      state = .ready
      return
    }
    guard readyContinuation == nil, exchangeContinuation == nil else { throw LedgerError.busy }
    disconnect()
    reconnectID = deviceID
    try await withCheckedThrowingContinuation { continuation in
      readyContinuation = continuation
      state = .scanning
      lastError = nil
      central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }
  }

  func disconnect() {
    if AppEnvironment.isTest {
      speculosGeneration = UUID()
      speculosDiscovery?.cancel()
      speculosDiscovery = nil
      speculosExchange?.cancel()
      speculosExchange = nil
      speculosConnecting = false
      discovering = false
      adapterState = .unknown
      deviceID = nil
      state = .idle
      return
    }
    discovering = false
    central?.stopScan()
    if let peripheral { central?.cancelPeripheralConnection(peripheral) }
    failPending(LedgerError.disconnected)
    peripheral = nil
    writeCharacteristic = nil
    notifyCharacteristic = nil
    central?.delegate = nil
    central = nil
    adapterState = .unknown
    deviceID = nil
    state = .idle
  }

  func exchange(_ apdu: Data) async throws -> Data {
    guard state == .ready, exchangeContinuation == nil, readyContinuation == nil else {
      throw state == .ready ? LedgerError.busy : LedgerError.disconnected
    }
    if AppEnvironment.isTest {
      guard speculosExchange == nil else { throw LedgerError.busy }
      let generation = speculosGeneration
      let task = Task { try await Self.speculosAPDU(apdu) }
      speculosExchange = task
      do {
        let response = try await task.value
        guard generation == speculosGeneration else { throw LedgerError.disconnected }
        speculosExchange = nil
        return response
      } catch {
        guard generation == speculosGeneration else { throw LedgerError.disconnected }
        speculosExchange = nil
        if case LedgerError.disconnected = error { fail(error) }
        throw error
      }
    }
    let frames = try LedgerAPDU.frames(apdu, mtu: mtu)
    return try await withCheckedThrowingContinuation { continuation in
      receiver = LedgerAPDU.Receiver()
      exchangeContinuation = continuation
      outgoing = frames
      writeNext()
    }
  }

  private func writeNext() {
    guard !writing, !outgoing.isEmpty, let peripheral, let writeCharacteristic else { return }
    writing = true
    peripheral.writeValue(outgoing.removeFirst(), for: writeCharacteristic, type: .withResponse)
  }

  private func failPending(_ error: Error) {
    let ready = readyContinuation; readyContinuation = nil
    let exchange = exchangeContinuation; exchangeContinuation = nil
    outgoing.removeAll()
    waitingForMTU = false
    writing = false
    ready?.resume(throwing: error)
    exchange?.resume(throwing: error)
  }

  private func fail(_ error: Error) {
    lastError = error.localizedDescription
    state = .failed
    failPending(error)
    if let peripheral { central?.cancelPeripheralConnection(peripheral) }
  }
}

extension LedgerBluetooth: CBCentralManagerDelegate {
  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    adapterState = central.state
    switch central.state {
    case .poweredOn:
      if discovering && deviceID != nil { return }
      if let id = reconnectID, let known = central.retrievePeripherals(withIdentifiers: [id]).first {
        peripheral = known
        known.delegate = self
        state = .connecting
        central.connect(known)
      } else {
        central.scanForPeripherals(withServices: Self.models.map { Self.uuid($0, "0000") })
      }
    case .unknown, .resetting: break
    default:
      if !discovering { fail(LedgerError.bluetoothUnavailable) }
    }
  }

  func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                      advertisementData: [String: Any], rssi RSSI: NSNumber) {
    guard reconnectID == nil || reconnectID == peripheral.identifier else { return }
    if discovering {
      guard deviceID == nil else { return }
      central.stopScan()
      deviceID = peripheral.identifier
      return
    }
    central.stopScan()
    self.peripheral = peripheral
    peripheral.delegate = self
    state = .connecting
    central.connect(peripheral)
  }

  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    peripheral.discoverServices(Self.models.map { Self.uuid($0, "0000") })
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
    fail(error ?? LedgerError.disconnected)
  }

  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
    if state != .idle { fail(error ?? LedgerError.disconnected) }
  }
}

extension LedgerBluetooth: CBPeripheralDelegate {
  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    if let error { fail(error); return }
    guard let service = peripheral.services?.first(where: { service in Self.models.contains { service.uuid == Self.uuid($0, "0000") } }),
          let model = Self.models.first(where: { service.uuid == Self.uuid($0, "0000") }) else {
      fail(LedgerError.serviceNotFound); return
    }
    self.model = model
    peripheral.discoverCharacteristics([Self.uuid(model, "0001"), Self.uuid(model, "0002")], for: service)
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
    if let error { fail(error); return }
    guard let model,
          let write = service.characteristics?.first(where: { $0.uuid == Self.uuid(model, "0002") && $0.properties.contains(.write) }),
          let notify = service.characteristics?.first(where: { $0.uuid == Self.uuid(model, "0001") && $0.properties.contains(.notify) }) else {
      fail(LedgerError.characteristicNotFound); return
    }
    writeCharacteristic = write
    notifyCharacteristic = notify
    peripheral.setNotifyValue(true, for: notify)
  }

  func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
    if let error { fail(error); return }
    guard characteristic == notifyCharacteristic, characteristic.isNotifying, let writeCharacteristic else {
      fail(LedgerError.characteristicNotFound); return
    }
    waitingForMTU = true
    writing = true
    peripheral.writeValue(Data([8, 0, 0, 0, 0]), for: writeCharacteristic, type: .withResponse)
  }

  func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
    if let error { fail(error); return }
    writing = false
    if !waitingForMTU { writeNext() }
  }

  func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
    if let error { fail(error); return }
    guard characteristic == notifyCharacteristic, let value = characteristic.value else { return }
    if waitingForMTU {
      let bytes = [UInt8](value)
      guard bytes.count >= 6, bytes[0] == 8 else { fail(LedgerError.invalidFrame); return }
      mtu = min(max(20, Int(bytes[5])), peripheral.maximumWriteValueLength(for: .withResponse))
      waitingForMTU = false
      deviceID = peripheral.identifier
      state = .ready
      let continuation = readyContinuation; readyContinuation = nil
      continuation?.resume()
      return
    }
    guard exchangeContinuation != nil else { return }
    do {
      if let data = try receiver.receive(value) {
        let response = try LedgerAPDU.response(data)
        let continuation = exchangeContinuation; exchangeContinuation = nil
        outgoing.removeAll()
        continuation?.resume(returning: response)
      }
    } catch {
      let continuation = exchangeContinuation; exchangeContinuation = nil
      outgoing.removeAll()
      continuation?.resume(throwing: error)
    }
  }
}
