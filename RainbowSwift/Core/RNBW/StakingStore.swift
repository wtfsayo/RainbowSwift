// Port of src/features/rnbw-staking/utils/stakeRnbw.ts
// src/features/rnbw-staking/utils/{stakeRnbw,unstakeRnbw,estimateStakeGasLimit}.ts
import Foundation
import WalletCore

struct StakingPosition: Decodable {
  struct Pnl: Decodable {
    let exchangeRateGain: String
    let totalCashbackReceived: String
  }
  struct SessionPnl: Decodable {
    let exchangeRateGain: String
  }
  let decimals: Int
  let hasPosition: Bool
  let stakedRnbw: String
  let stakedValueInCurrency: String
  let sessionPnl: SessionPnl?
  let pnl: Pnl?
  let allTiers: [MembershipTier]?
  let tier: MembershipTier?
  let poolShares: String?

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
  private var loadGeneration = 0

  var exitFeePercentage: String? {
    exitFeeBps.map { AmountFormatting.plainString($0 / 100) }
  }

  func load(address: String) async {
    guard !Task.isCancelled,
          WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
    // RN rnbwStakingPositionStore.ts:45-64 keys the query by wallet and currency.
    loadGeneration &+= 1
    let generation = loadGeneration
    loading = true
    error = nil
    position = nil
    exitFeeBps = nil
    defer { if generation == loadGeneration { loading = false } }
    do {
      async let positionResponse: StakingPosition = RnbwClient().position(address: address, currency: NativeCurrency.selected.code)
      let rpc = TransferNetwork.broadcasting(chainId: Self.chainID)?.rpc ?? EthereumRPC(endpoint: URL(string: "https://base-rpc.publicnode.com")!)
      let selector = "0x" + Data(Hash.keccak256(data: Data("exitFeeBps()".utf8)).prefix(4)).hexString
      async let rawFee = rpc.ethCall(to: Self.contract, data: selector)
      let (response, fee) = try await (positionResponse, rawFee)
      guard !Task.isCancelled, generation == loadGeneration,
            WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
      guard let bps = Decimal(hexQuantity: fee), bps >= 0, bps <= 10_000 else { throw RPCError.badResponse }
      position = response
      exitFeeBps = bps
    } catch {
      guard !Task.isCancelled, generation == loadGeneration,
            WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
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

  // Port of src/features/rnbw-staking/utils/estimateStakeGasLimit.ts
  func estimateStakeGas(amount: Decimal, address: String) async throws -> (limit: Decimal, balance: Decimal, price: Decimal) {
    guard amount > 0, let network = TransferNetwork.broadcasting(chainId: Self.chainID),
          let owner = Data(hexString: String(address.dropFirst(2))),
          let spender = Data(hexString: String(Self.contract.dropFirst(2))) else { throw TransferError.invalidAmount }
    let units = Data.bigEndianDecimal(Units.baseUnits(amount, decimals: 18))
    let allowanceData = try Self.callData("allowance(address,address)", words: [owner, spender])
    let allowanceHex = try await network.rpc.ethCall(to: Self.token, data: "0x" + allowanceData.hexString)
    guard let allowance = Decimal(hexQuantity: allowanceHex),
          let requested = Decimal(string: Units.baseUnits(amount, decimals: 18)) else { throw RPCError.badResponse }
    let stakeData = try Self.callData("stake(uint256)", words: [units])
    // RN estimateStakeGasLimit.ts:25-32 falls back when the RPC estimate fails.
    var gas = (try? await network.rpc.estimateGas(from: address, to: Self.contract, value: 0, data: stakeData)) ?? 200_000
    if allowance < requested {
      let approval = try Self.callData("approve(address,uint256)", words: [spender, units])
      gas += await GasPolicy.approvalLimit(rpc: network.rpc, from: address, token: Self.token, data: approval)
    }
    async let price = network.rpc.gasPrice()
    async let balance = network.rpc.balance(address: address)
    return try await (gas, balance, price)
  }

  // Port of src/features/rnbw-staking/utils/prepareStakeRnbw.ts and stakeRnbwCalls.ts.
  func prepareSponsoredStake(account: Account, walletAmount: Decimal, remoteConfig: RemoteConfigStore) async throws -> SponsoredCallsReview? {
    let service = DelegationExecutionService(remoteConfig: remoteConfig)
    guard walletAmount > 0, service.canUseDelegatedExecution(account: account) else { return nil }
    let calls = try await stakeCalls(amount: walletAmount, address: account.address)
    return try await service.prepareSponsoredCalls(account: account, chainId: Self.chainID, calls: calls)
  }

  private func stakeCalls(amount: Decimal, address: String) async throws -> [RelayCall] {
    guard let network = TransferNetwork.broadcasting(chainId: Self.chainID),
          let owner = Data(hexString: String(address.dropFirst(2))),
          let spender = Data(hexString: String(Self.contract.dropFirst(2))) else { throw RPCError.badResponse }
    let raw = Units.baseUnits(amount, decimals: 18)
    let units = Data.bigEndianDecimal(raw)
    let allowanceData = try Self.callData("allowance(address,address)", words: [owner, spender])
    let allowanceHex = try await network.rpc.ethCall(to: Self.token, data: "0x" + allowanceData.hexString)
    guard let allowance = Decimal(hexQuantity: allowanceHex), let requested = Decimal(string: raw) else { throw RPCError.badResponse }
    var calls: [RelayCall] = []
    if allowance < requested {
      calls.append(RelayCall(to: Self.token, value: "0x0",
        data: "0x" + (try Self.callData("approve(address,uint256)", words: [spender, units])).hexString))
    }
    calls.append(RelayCall(to: Self.contract, value: "0x0",
      data: "0x" + (try Self.callData("stake(uint256)", words: [units])).hexString))
    return calls
  }

  func stake(amount: Decimal, address: String, fee: TransferSigner.Fee? = nil, maxFeePerGas: Decimal? = nil,
             sponsoredReview: SponsoredCallsReview? = nil, remoteConfig: RemoteConfigStore? = nil,
             loadRewards: () async throws -> RewardsBalance) async throws {
    guard pendingTransactionHash == nil, amount >= 1, let network = TransferNetwork.broadcasting(chainId: Self.chainID),
          AddressValidation.isValidAddress(address),
          let owner = Data(hexString: String(address.dropFirst(2))),
          let spender = Data(hexString: String(Self.contract.dropFirst(2))) else {
      throw TransferError.invalidAmount
    }
    let balance = try await loadRewards()
    guard let rawRewards = Decimal(string: balance.claimableRnbw) else { throw RPCError.badResponse }
    let claimable = balance.hasPendingClaim ? 0 : rawRewards / pow(Decimal(10), balance.decimals)
    let claimToStaking = claimable >= 1 && amount >= claimable
    let requiredWallet = amount >= claimable ? amount - claimable : amount
    if requiredWallet > 0 {
      let balanceCall = try Self.callData("balanceOf(address)", words: [owner])
      let walletHex = try await network.rpc.ethCall(to: Self.token, data: "0x" + balanceCall.hexString)
      guard let walletRaw = Decimal(hexQuantity: walletHex),
            let requiredRaw = Decimal(string: Units.baseUnits(requiredWallet, decimals: 18)),
            walletRaw >= requiredRaw else { throw TransferError.invalidAmount }
    }
    if claimable > 0 {
      if claimToStaking {
        try await RewardsClaim.stakeRewards(address: address, currency: NativeCurrency.selected.code)
      } else {
        let prepared = try await RewardsClaim.prepare(address: address)
        try await RewardsClaim.submit(prepared: prepared, currency: NativeCurrency.selected.code)
      }
    }
    let walletStake = claimToStaking ? amount - claimable : amount
    if walletStake == 0 { return }
    if let sponsoredReview, let remoteConfig {
      let expected = try await stakeCalls(amount: walletStake, address: address)
      let matches = sponsoredReview.sourceCalls.count == expected.count &&
        zip(sponsoredReview.sourceCalls, expected).allSatisfy { actual, intended in
          actual.to.lowercased() == intended.to.lowercased() &&
          actual.data.lowercased() == intended.data.lowercased() && Decimal(hexQuantity: actual.value) == 0
        }
      if matches {
        guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw RPCError.badResponse }
        let service = DelegationExecutionService(remoteConfig: remoteConfig)
        let status = try await service.execute(sponsoredReview, wallet: WalletService.shared)
        pendingTransactionHash = status.executionId
        defer { pendingTransactionHash = nil }
        try await service.waitForConfirmation(executionId: status.executionId)
        return
      }
    }
    let raw = Units.baseUnits(walletStake, decimals: 18)
    let units = Data.bigEndianDecimal(raw)
    let allowanceData = try Self.callData("allowance(address,address)", words: [owner, spender])
    let allowanceHex = try await network.rpc.ethCall(to: Self.token, data: "0x" + allowanceData.hexString)
    guard let allowance = Decimal(hexQuantity: allowanceHex), let requested = Decimal(string: raw) else {
      throw RPCError.badResponse
    }
    if allowance < requested {
      let approval = try Self.callData("approve(address,uint256)", words: [spender, units])
      try await send(to: Self.token, data: approval, address: address, network: network, fee: fee, maxFeePerGas: maxFeePerGas)
    }
    let stakeCall = try Self.callData("stake(uint256)", words: [units])
    try await send(to: Self.contract, data: stakeCall, address: address, network: network, fee: fee, maxFeePerGas: maxFeePerGas)
  }

  // Port of src/features/rnbw-staking/utils/prepareUnstakeRnbw.ts
  func prepareSponsoredUnstake(account: Account, remoteConfig: RemoteConfigStore) async throws -> SponsoredCallsReview? {
    let service = DelegationExecutionService(remoteConfig: remoteConfig)
    guard remoteConfig.bool("sponsored_rnbw_unstaking_enabled"), service.canUseDelegatedExecution(account: account) else { return nil }
    let data = try Self.callData("unstakeAll()")
    let call = RelayCall(to: Self.contract, value: "0x0", data: "0x" + data.hexString)
    return try await service.prepareSponsoredCalls(account: account, chainId: Self.chainID, calls: [call])
  }

  private func executeSponsoredUnstake(_ review: SponsoredCallsReview, account: Account, remoteConfig: RemoteConfigStore) async throws -> String {
    let callData = "0x" + (try Self.callData("unstakeAll()")).hexString
    guard pendingTransactionHash == nil, review.sourceCalls.count == 1,
          let call = review.sourceCalls.first, call.to.lowercased() == Self.contract.lowercased(),
          call.data.lowercased() == callData.lowercased(), Decimal(hexQuantity: call.value) == 0,
          try WalletService.shared.ethereumAddress().lowercased() == account.address.lowercased() else {
      throw RPCError.badResponse
    }
    let service = DelegationExecutionService(remoteConfig: remoteConfig)
    let status = try await service.execute(review, wallet: WalletService.shared)
    pendingTransactionHash = status.executionId
    return status.executionId
  }

  func unstake(account: Account, review: SponsoredCallsReview?, remoteConfig: RemoteConfigStore,
               onSubmitted: () -> Void) async throws {
    let originalShares = position?.poolShares
    if let review {
      let executionID = try await executeSponsoredUnstake(review, account: account, remoteConfig: remoteConfig)
      onSubmitted()
      defer { pendingTransactionHash = nil }
      try await DelegationExecutionService(remoteConfig: remoteConfig).waitForConfirmation(executionId: executionID)
    } else {
      guard pendingTransactionHash == nil, let network = TransferNetwork.broadcasting(chainId: Self.chainID) else { throw RPCError.badResponse }
      let data = try Self.callData("unstakeAll()")
      let hash = try await send(to: Self.contract, data: data, address: account.address, network: network, waitForReceipt: false)
      onSubmitted()
      try await waitForConfirmation(hash: hash, network: network)
    }
    await load(address: account.address)
    let generation = loadGeneration
    // pollForStakingUpdate.ts:6-23 polls indexed shares once per second, at most five times.
    for attempt in 0..<5 {
      try Task.checkCancellation()
      do {
        let indexed: StakingPosition = try await RnbwClient().position(address: account.address, currency: NativeCurrency.selected.code.lowercased())
        guard !Task.isCancelled, generation == loadGeneration,
              WalletDataCache.selectedAddress?.caseInsensitiveCompare(account.address) == .orderedSame else { return }
        position = indexed
        if let originalShares, let currentShares = indexed.poolShares, currentShares != originalShares { break }
        if !indexed.hasPosition { break }
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        Log.warn("[staking] position refresh failed: \(error.localizedDescription)")
      }
      if attempt < 4 { try await Task.sleep(for: .seconds(1)) }
    }
  }

  @discardableResult private func send(to: String, data: Data, address: String, network: TransferNetwork,
                                       waitForReceipt: Bool = true, fee: TransferSigner.Fee? = nil,
                                       maxFeePerGas: Decimal? = nil) async throws -> String {
    guard network.chainID == Self.chainID, try await network.rpc.chainID() == network.chainID,
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else {
      throw RPCError.badResponse
    }
    let gas = try await network.rpc.estimateGas(from: address, to: to, value: 0, data: data)
    let price: Decimal
    if let maxFeePerGas { price = maxFeePerGas } else { price = try await network.rpc.gasPrice() }
    let balance = try await network.rpc.balance(address: address)
    guard gas > 0, gas <= Decimal(Int.max), balance >= gas * price else { throw RPCError.badResponse }
    let nonce = try await network.rpc.nonce(address: address)
    let input = try TransferSigner.contractCallInput(to: to, valueWei: "0", data: data,
      fee: fee ?? .legacy(AmountFormatting.plainString(price)), gasLimit: NSDecimalNumber(decimal: gas).intValue,
      nonce: nonce, chainId: network.chainID)
    let signed = try await WalletService.shared.sign(input)
    guard try await network.rpc.chainID() == network.chainID,
          try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw RPCError.badResponse }
    let hash = try await network.rpc.sendRawTransaction(signedHex: signed)
    pendingTransactionHash = hash
    if !waitForReceipt { return hash }
    try await waitForConfirmation(hash: hash, network: network)
    return hash
  }


  private func waitForConfirmation(hash: String, network: TransferNetwork) async throws {
    defer { pendingTransactionHash = nil }
    // RN waitForWalletTransactions.ts:19 waits for the transaction receipt.
    while !Task.isCancelled {
      if let receipt = try await network.rpc.transactionReceipt(hash: hash) {
        guard receipt.status else { throw RPCError.badResponse }
        return
      }
      try await Task.sleep(for: .seconds(2))
    }
    throw CancellationError()
  }
}
