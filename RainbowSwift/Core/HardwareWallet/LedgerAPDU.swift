import Foundation

// @ledgerhq/devices/lib/ble/{sendAPDU,receiveAPDU}.js and hw-app-eth/lib/Eth.js.
enum LedgerError: LocalizedError {
  case invalidPath, invalidData, invalidFrame, invalidSequence, disconnected, busy
  case bluetoothUnavailable, serviceNotFound, characteristicNotFound
  case status(UInt16)

  var errorDescription: String? {
    switch self {
    case .invalidPath: return "Invalid Ledger derivation path"
    case .invalidData: return "Invalid Ledger response"
    case .invalidFrame: return "Invalid Ledger Bluetooth frame"
    case .invalidSequence: return "Ledger Bluetooth frame out of sequence"
    case .disconnected: return "Ledger disconnected"
    case .busy: return "Ledger is busy"
    case .bluetoothUnavailable: return "Bluetooth is unavailable"
    case .serviceNotFound: return "Ledger Bluetooth service not found"
    case .characteristicNotFound: return "Ledger Bluetooth characteristic not found"
    case .status(0x6985): return "Request rejected on Ledger"
    case .status(0x6a80): return "Enable blind signing in the Ethereum app on your Ledger"
    case .status(0x6511), .status(0x6d00), .status(0x6e00): return L.t("hardware_wallets.errors.no_eth_app")
    case .status(0x6b0c): return L.t("hardware_wallets.errors.off_or_locked")
    case .status(let code): return String(format: "Ledger error 0x%04X", code)
    }
  }
}

enum LedgerAPDU {
  static func path(_ string: String) throws -> Data {
    var components = string.split(separator: "/", omittingEmptySubsequences: false)
    if components.first == "m" { components.removeFirst() }
    guard !components.isEmpty, components.count <= 10 else { throw LedgerError.invalidPath }
    var result = Data([UInt8(components.count)])
    for component in components {
      let hardened = component.hasSuffix("'")
      let digits = hardened ? component.dropLast() : component[...]
      guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
            let number = UInt32(digits), number < 0x80000000 else { throw LedgerError.invalidPath }
      append32(number | (hardened ? 0x80000000 : 0), to: &result)
    }
    return result
  }

  static func append32(_ value: UInt32, to data: inout Data) {
    data.append(contentsOf: [UInt8(truncatingIfNeeded: value >> 24), UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)])
  }

  static func command(_ ins: UInt8, p1: UInt8 = 0, p2: UInt8 = 0, data: Data) throws -> Data {
    guard data.count <= 255 else { throw LedgerError.invalidData }
    return Data([0xe0, ins, p1, p2, UInt8(data.count)]) + data
  }

  static func address(path: String, display: Bool = false) throws -> Data {
    try command(0x02, p1: display ? 1 : 0, data: self.path(path))
  }

  static func typedMessage(path: String, domain: Data, message: Data) throws -> Data {
    guard domain.count == 32, message.count == 32 else { throw LedgerError.invalidData }
    return try command(0x0c, data: self.path(path) + domain + message)
  }

  static func transactionChunks(path: String, encoding: LedgerTransaction.Encoding) throws -> [Data] {
    try chunks(path: path, payload: encoding.payload, instruction: 0x04, finalChunkStart: encoding.finalChunkStart)
  }

  static func chunks(path: String, payload: Data, instruction: UInt8) throws -> [Data] {
    try chunks(path: path, payload: payload, instruction: instruction, finalChunkStart: nil)
  }

  private static func chunks(path: String, payload: Data, instruction: UInt8, finalChunkStart: Int?) throws -> [Data] {
    guard instruction == 0x04 || instruction == 0x08, !payload.isEmpty,
          payload.count <= Int(UInt32.max) else { throw LedgerError.invalidData }
    var prefix = try self.path(path)
    if instruction == 0x08 { append32(UInt32(payload.count), to: &prefix) }
    guard prefix.count < 150 else { throw LedgerError.invalidPath }
    var result = [Data]()
    var offset = 0
    while offset < payload.count {
      let first = offset == 0
      var count = min(payload.count - offset, 150 - (first ? prefix.count : 0))
      if let marker = finalChunkStart, offset + count >= marker {
        count = payload.count - offset
      }
      let part = payload.subdata(in: offset..<(offset + count))
      result.append(try command(instruction, p1: first ? 0 : 0x80, data: first ? prefix + part : part))
      offset += count
    }
    return result
  }

  static func frames(_ apdu: Data, mtu: Int) throws -> [Data] {
    guard !apdu.isEmpty, apdu.count <= 65535, mtu > 5 else { throw LedgerError.invalidData }
    var frames = [Data](), offset = 0, sequence = 0
    while offset < apdu.count {
      guard sequence <= 65535 else { throw LedgerError.invalidData }
      let first = sequence == 0
      let length = min(apdu.count - offset, mtu - (first ? 5 : 3))
      var frame = Data([5, UInt8(sequence >> 8), UInt8(sequence & 255)])
      if first { frame.append(contentsOf: [UInt8(apdu.count >> 8), UInt8(apdu.count & 255)]) }
      frame.append(apdu.subdata(in: offset..<(offset + length)))
      frames.append(frame)
      sequence += 1
      offset += length
    }
    return frames
  }

  struct Receiver {
    private var sequence = 0
    private var expected = 0
    private var bytes = Data()
    mutating func receive(_ frame: Data) throws -> Data? {
      let frame = [UInt8](frame)
      guard frame.count >= 3, frame[0] == 5 else { throw LedgerError.invalidFrame }
      guard Int(frame[1]) * 256 + Int(frame[2]) == sequence else { throw LedgerError.invalidSequence }
      let header = sequence == 0 ? 5 : 3
      guard frame.count >= header else { throw LedgerError.invalidFrame }
      if sequence == 0 { expected = Int(frame[3]) * 256 + Int(frame[4]) }
      bytes.append(contentsOf: frame.dropFirst(header))
      guard bytes.count <= expected else { throw LedgerError.invalidFrame }
      sequence += 1
      return bytes.count == expected ? bytes : nil
    }
  }

  static func response(_ data: Data) throws -> Data {
    guard data.count >= 2 else { throw LedgerError.invalidData }
    let bytes = [UInt8](data)
    let status = UInt16(bytes[bytes.count - 2]) << 8 | UInt16(bytes[bytes.count - 1])
    guard status == 0x9000 else { throw LedgerError.status(status) }
    return Data(bytes.dropLast(2))
  }

  static func signature(_ data: Data) throws -> LedgerSignature {
    guard data.count == 65 else { throw LedgerError.invalidData }
    let bytes = [UInt8](data)
    return LedgerSignature(v: bytes[0], r: Data(bytes[1..<33]), s: Data(bytes[33..<65]))
  }

  static func parseAddress(_ data: Data) throws -> String {
    let bytes = [UInt8](data)
    guard let publicKeyLength = bytes.first else { throw LedgerError.invalidData }
    let lengthOffset = 1 + Int(publicKeyLength)
    guard lengthOffset < bytes.count else { throw LedgerError.invalidData }
    let end = lengthOffset + 1 + Int(bytes[lengthOffset])
    guard end <= bytes.count, bytes[lengthOffset] == 40,
          let address = String(bytes: bytes[(lengthOffset + 1)..<end], encoding: .ascii),
          address.allSatisfy({ $0.isHexDigit }) else { throw LedgerError.invalidData }
    return "0x" + address
  }
}

struct LedgerSignature {
  let v: UInt8
  let r: Data
  let s: Data
}
