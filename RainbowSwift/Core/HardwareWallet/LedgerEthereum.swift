import Foundation

// hw-app-eth/lib/Eth.js:103-133,148-245,300-327; modules/EIP712/index.js:441-464.
@MainActor
struct LedgerEthereum {
  let transport: LedgerBluetooth
  let path: String

  init(path: String, transport: LedgerBluetooth = .shared) {
    self.path = path
    self.transport = transport
  }

  func address(display: Bool = false) async throws -> String {
    try LedgerAPDU.parseAddress(await transport.exchange(LedgerAPDU.address(path: path, display: display)))
  }

  func signTransaction(_ transaction: LedgerTransaction) async throws -> LedgerSignature {
    if let resolution = await LedgerResolution.attempt(operation: { try await LedgerResolution.resolve(transaction) }) {
      for plugin in resolution.plugins { try await provision(0x16, plugin, ignored: [0x6a80, 0x6984, 0x6d00]) }
      for plugin in resolution.externalPlugins { try await provision(0x12, plugin, ignored: [0x6a80, 0x6984, 0x6d00]) }
      for nft in resolution.nfts { try await provision(0x14, nft, ignored: []) }
      for token in resolution.tokens { try await provision(0x0a, token, ignored: [0x6d00]) }
    }
    return try await sign(LedgerAPDU.chunks(path: path, payload: transaction.unsigned, instruction: 0x04, legacySignatureOffset: transaction.legacySignatureOffset))
  }

  private func provision(_ instruction: UInt8, _ payload: Data, ignored: Set<UInt16>) async throws {
    do {
      _ = try await transport.exchange(LedgerAPDU.command(instruction, data: payload))
    } catch LedgerError.status(let status) where ignored.contains(status) {
      return
    }
  }

  func signPersonalMessage(_ message: Data) async throws -> LedgerSignature {
    try await sign(LedgerAPDU.chunks(path: path, payload: message, instruction: 0x08))
  }

  func signEIP712HashedMessage(domain: Data, message: Data) async throws -> LedgerSignature {
    let command = try LedgerAPDU.typedMessage(path: path, domain: domain, message: message)
    return try LedgerAPDU.signature(await transport.exchange(command))
  }

  private func sign(_ commands: [Data]) async throws -> LedgerSignature {
    var response = Data()
    for command in commands { response = try await transport.exchange(command) }
    return try LedgerAPDU.signature(response)
  }
}
