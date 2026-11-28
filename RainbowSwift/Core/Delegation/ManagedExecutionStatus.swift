// SDK readStatusSnapshot and Rainbow's managedExecutionStatus.ts / managedExecutionFailure.ts.
import CoreFoundation
import Foundation
enum RelaySettlement {
  static let interval: Duration = .seconds(2)
  static let recoveryAttempts = 6
  static let confirmationTimeout: Duration = .seconds(120)
  enum StatusFailure {
    case transient(Error)
    case permanent(Error)

    init(_ error: Error) {
      if error is URLError {
        self = .transient(error)
      } else if case .http(let code, _, _)? = error as? RainbowRelayClient.Failure,
                code == 408 || code == 429 || code >= 500 {
        self = .transient(error)
      } else {
        self = .permanent(error)
      }
    }

    var message: String {
      switch self {
      case .transient(let error), .permanent(let error): return error.localizedDescription
      }
    }
  }


  static func pending(executionId: String) -> ManagedExecutionStatus {
    ManagedExecutionStatus(pending: executionId)
  }
}


struct ManagedExecutionStatus {
  let executionId: String
  let status: String
  let originHash: String?
  let destinationHashes: [String]
  let failureMessage: String?
  let errorCode: String?
  init(pending executionId: String) {
    self.executionId = executionId
    status = "PENDING"
    originHash = nil
    destinationHashes = []
    failureMessage = nil
    errorCode = nil
  }

  init(executionId: String, update: [String: Any]) throws {
    let malformed = RainbowRelayClient.ExecutionFailure.invalidStatus
    guard let snapshot = update["status"] as? [String: Any], let state = snapshot["status"] as? String,
          ["PREPARED", "AWAITING_WALLET", "SUBMITTING", "PENDING", "CONFIRMED", "REVERTED", "FAILED"].contains(state),
          let time = snapshot["updatedAtMs"] as? NSNumber, CFGetTypeID(time) != CFBooleanGetTypeID(), time.doubleValue.isFinite else { throw malformed }
    func hashes(_ value: Any?) throws -> [String] {
      guard let set = value as? [String: Any], let chain = set["chainId"] as? NSNumber,
            CFGetTypeID(chain) != CFBooleanGetTypeID(), let hashes = set["txHashes"] as? [String],
            hashes.allSatisfy({ $0.hasPrefix("0x") && $0.dropFirst(2).allSatisfy(\.isHexDigit) }) else { throw malformed }
      return hashes
    }
    func optionalString(_ key: String) throws -> String? {
      guard let raw = snapshot[key], !(raw is NSNull) else { return nil }
      guard let value = raw as? String else { throw malformed }
      return value.isEmpty ? nil : value
    }
    self.executionId = executionId
    self.status = state
    if let raw = snapshot["onchain"], !(raw is NSNull) {
      guard let onchain = raw as? [String: Any], let type = onchain["type"] as? String,
            ["singlechain", "crosschain"].contains(type) else { throw malformed }
      originHash = try hashes(onchain["origin"]).first
      destinationHashes = type == "crosschain" ? try hashes(onchain["destination"]) : []
    } else {
      originHash = nil
      destinationHashes = []
    }
    let message = try optionalString("errorMessage"), code = try optionalString("errorCode")
    errorCode = code
    if state == "REVERTED" || state == "FAILED" {
      let base = state == "REVERTED" ? "Managed relay execution reverted" : "Managed relay execution failed"
      failureMessage = (message ?? code).map { base + ": " + $0 } ?? base
    } else { failureMessage = nil }
  }
}
