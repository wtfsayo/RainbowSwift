import Foundation
import WalletCore

struct StakingPositionResponse: Decodable {
  let result: StakingPosition
}

struct StakingPosition: Decodable {
  struct Pnl: Decodable {
    let exchangeRateGain: String
  }
  let decimals: Int
  let hasPosition: Bool
  let stakedRnbw: String
  let stakedValueInCurrency: String
  let sessionPnl: Pnl?

  func amounts(exitFeeBps: Decimal) -> (balance: Decimal, receive: Decimal, netReturn: Decimal) {
    let raw = Decimal(string: stakedRnbw) ?? 0
    let gain = sessionPnl.flatMap { Decimal(string: $0.exchangeRateGain) } ?? 0
    let fee = raw * exitFeeBps / 10_000
    let divisor = pow(Decimal(10), decimals)
    return (raw / divisor, (raw - fee) / divisor, (gain - fee) / divisor)
  }
}

@MainActor @Observable
final class StakingStore {
  static let chainID = 8453
  static let token = "0xa53887f7e7c1bf5010b8627f1c1ba94fe7a5d6e0"
  static let contract = "0x288ea8Bcb51d53aD361D786EFa904C401904aF70"
  static let iconURL = URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1770040117/assets/base/0xa53887f7e7c1bf5010b8627f1c1ba94fe7a5d6e0.png")

  private(set) var position: StakingPosition?
  private(set) var exitFeeBps: Decimal?
  private(set) var error: String?
  private(set) var loading = false
  private(set) var pendingTransactionHash: String?

  var exitFeePercentage: String? {
    exitFeeBps.map { AmountFormatting.plainString($0 / 100) }
  }

  func load(address: String) async {
    loading = true
    error = nil
    position = nil
    exitFeeBps = nil
    defer { loading = false }
    do {
      async let positionResponse: StakingPositionResponse = PlatformClient().get("/staking/GetStakingPosition", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "chainId", value: String(Self.chainID)),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
        URLQueryItem(name: "includeTiers", value: "true"),
      ])
      let rpc = TransferNetwork.broadcasting(chainId: Self.chainID)?.rpc ?? EthereumRPC(endpoint: URL(string: "https://base-rpc.publicnode.com")!)
      let selector = "0x" + Data(Hash.keccak256(data: Data("exitFeeBps()".utf8)).prefix(4)).hexString
      async let rawFee = rpc.ethCall(to: Self.contract, data: selector)
      let (response, fee) = try await (positionResponse, rawFee)
      guard let bps = Decimal(hexQuantity: fee), bps >= 0, bps <= 10_000 else { throw RPCError.badResponse }
      position = response.result
      exitFeeBps = bps
    } catch {
      self.error = error.localizedDescription
    }
  }

  static func callData(_ signature: String, words: [Data] = []) throws -> Data {
    guard words.allSatisfy({ $0.count <= 32 }) else { throw TransferError.invalidAmount }
    return Data(Hash.keccak256(data: Data(signature.utf8)).prefix(4)) +
      words.reduce(into: Data()) { result, word in
        result.append(Data(repeating: 0, count: 32 - word.count))
        result.append(word)
      }
  }

  func stake(amount: Decimal, address: String) async throws {
    guard pendingTransactionHash == nil, amount >= 1, let network = TransferNetwork.broadcasting(chainId: Self.chainID),
          AddressValidation.isValidAddress(address),
          let owner = Data(hexString: String(address.dropFirst(2))),
          let spender = Data(hexString: String(Self.contract.dropFirst(2))) else {
      throw TransferError.invalidAmount
    }
    let raw = Units.baseUnits(amount, decimals: 18)
    let units = Data.bigEndianDecimal(raw)
    let allowanceData = try Self.callData("allowance(address,address)", words: [owner, spender])
    let allowanceHex = try await network.rpc.ethCall(to: Self.token, data: "0x" + allowanceData.hexString)
    guard let allowance = Decimal(hexQuantity: allowanceHex), let requested = Decimal(string: raw) else {
      throw RPCError.badResponse
    }
    if allowance < requested {
      let approval = try Self.callData("approve(address,uint256)", words: [spender, units])
      try await send(to: Self.token, data: approval, address: address, network: network)
    }
    let stakeCall = try Self.callData("stake(uint256)", words: [units])
    try await send(to: Self.contract, data: stakeCall, address: address, network: network)
  }

  func unstake(address: String) async throws {
    guard pendingTransactionHash == nil, let network = TransferNetwork.broadcasting(chainId: Self.chainID) else { throw RPCError.badResponse }
    let data = try Self.callData("unstakeAll()")
    try await send(to: Self.contract, data: data, address: address, network: network)
  }

  private func send(to: String, data: Data, address: String, network: TransferNetwork) async throws {
    guard network.chainID == Self.chainID, try await network.rpc.chainID() == network.chainID,
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else {
      throw RPCError.badResponse
    }
    let gas = try await network.rpc.estimateGas(from: address, to: to, value: 0, data: data)
    let price = try await network.rpc.gasPrice()
    let balance = try await network.rpc.balance(address: address)
    guard gas > 0, gas <= Decimal(Int.max), balance >= gas * price else { throw RPCError.badResponse }
    let nonce = try await network.rpc.nonce(address: address)
    let input = try TransferSigner.contractCallInput(to: to, valueWei: "0", data: data,
      fee: .legacy(AmountFormatting.plainString(price)), gasLimit: NSDecimalNumber(decimal: gas).intValue,
      nonce: nonce, chainId: network.chainID)
    let signed = try await TransferSigner.sign(input)
    guard try await network.rpc.chainID() == network.chainID,
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw RPCError.badResponse }
    let hash = try await network.rpc.sendRawTransaction(signedHex: signed)
    pendingTransactionHash = hash
    while !Task.isCancelled {
      if let receipt = try await network.rpc.transactionReceipt(hash: hash) {
        pendingTransactionHash = nil
        guard receipt.status else { throw RPCError.badResponse }
        return
      }
      try await Task.sleep(for: .seconds(2))
    }
    throw CancellationError()
  }
}
