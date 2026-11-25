// Port of src/features/dapp-request/screens/SignTransactionSheet.tsx
// Request: radius 39, padding top 32 / horizontal 20 / bottom 24, gap 24
// |- dapp: 44x44 radius 12, inset 12, gap 12; name 20 heavy, request 15 bold
// |- simulation: radius card, collapsed height 56; unavailable text on API error
// |- message or details: gap 14; message header and copy, scroll max 176
// |- signing account: avatar 44, gap 12, signing with / free to sign
// `- Cancel / Confirm: height 52, gap 16; transaction gas below, gap 24
// Connect: src/screens/WalletConnectApprovalSheet.tsx; logo, title, URL, actions, wallet/network.
import SwiftUI
import UIKit

struct DappRequestSheet: View {
  let request: DappRequest
  let queue: DappRequestQueue
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @State private var submitting = false
  @State private var resolved = false
  @State private var error: String?
  @State private var copied = false
  @State private var detailsExpanded = false
  @State private var suggestions: SendGasSuggestions?
  @State private var gasLimit: Int?
  @State private var gasSpeed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var showingCustomGas = false
  @State private var gasError: String?

  private var host: String { request.origin.host ?? request.origin.absoluteString }
  private var isConnect: Bool { if case .connect = request.kind { return true }; return false }
  private var isMessage: Bool {
    switch request.kind { case .personalSign, .signTypedData: return true; default: return false }
  }
  private var signingAddress: String? {
    switch request.kind {
    case .personalSign(_, let address), .signTypedData(_, let address): return address
    case .sendTransaction(let transaction): return transaction.from
    case .connect: return app.account?.address
    }
  }
  private var signingAccount: Account? {
    app.wallets.first { $0.address.lowercased() == signingAddress?.lowercased() }
  }
  private var nativeAsset: WalletAsset? {
    guard app.account?.address.lowercased() == signingAddress?.lowercased() else { return nil }
    return app.userAssets?.first { $0.isNativeAsset && $0.chainId == TransferNetwork.active.chainID }
  }
  private var message: String {
    switch request.kind {
    case .personalSign(let data, _): return String(data: data, encoding: .utf8) ?? "0x" + data.hexString
    case .signTypedData(let json, _):
      guard let data = json.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data),
            let formatted = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: formatted, encoding: .utf8) else { return json }
      return text
    default: return ""
    }
  }
  private var rawMessage: String {
    if case .signTypedData(let json, _) = request.kind { return json }
    return message
  }

  var body: some View {
    ScrollView {
      if isConnect { connectContent } else { requestContent }
    }
    .scrollIndicators(.hidden)
    .background(Color.black.opacity(0.7))
    .interactiveDismissDisabled()
    .alert("Oops!", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button(L.t("button.ok"), role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .task(id: request.id) { await loadGas() }
    .sheet(isPresented: $showingCustomGas) {
      if let suggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: gasLimit, initial: customFee, ethPrice: nativeAsset?.priceUSD, speed: $gasSpeed) { fee in
          customFee = fee
          gasSpeed = .custom
        }
      }
    }
  }

  private var requestContent: some View {
    VStack(spacing: 24) {
      VStack(spacing: 24) {
        HStack(spacing: 12) {
          siteIcon(size: 44)
          VStack(alignment: .leading, spacing: 12) {
            RText(host, .title20, weight: .heavy, numberOfLines: 1)
            RText(L.t(isMessage ? "walletconnect.simulation.titles.message_request" : "walletconnect.simulation.titles.transaction_request"), .sub15, weight: .bold, color: RColor.labelTertiary)
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 12)
        VStack(spacing: 14) {
          simulationCard
          if isMessage { messageCard } else { transactionCard }
        }
        HStack(spacing: 12) {
          if let account = signingAccount { avatar(account, size: 44) }
          VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 3) {
              RText(L.t("walletconnect.simulation.profile_section.signing_with"), .sub15, weight: .semibold, color: RColor.labelTertiary)
              RText(signingAccount?.displayName ?? signingAddress ?? "", .sub15, weight: .bold, numberOfLines: 1)
            }
            RText(isMessage ? L.t("walletconnect.simulation.profile_section.free_to_sign") : "\(nativeAsset.map { $0.balanceDisplay + " " } ?? "")\(L.t("walletconnect.simulation.profile_section.on_network", ["network": TransferNetwork.active.name]))", .caption13, weight: .semibold, color: RColor.labelQuaternary)
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 12)
        actionRow(confirmLabel: L.t("walletconnect.simulation.buttons.confirm"))
      }
      .padding(.top, 32).padding(.horizontal, 20).padding(.bottom, 24)
      .background(colorScheme == .dark ? Color(hex: 0x191A1C) : RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
      if case .sendTransaction = request.kind {
        VStack(spacing: 4) {
          SendGasButton(suggestions: suggestions, speed: $gasSpeed, gasLimit: gasLimit, customFee: customFee, ethPrice: nativeAsset?.priceUSD) {
            showingCustomGas = true
          }
          if let gasError {
            RText(gasError, .caption13, color: RColor.labelTertiary)
            Button("Retry") { Task { await loadGas() } }.foregroundStyle(Color.blue50)
          }
        }.padding(.horizontal, 20)
      }
    }.padding(.horizontal, 8).padding(.vertical, 20)
  }

  private var simulationCard: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 12) {
        Image(systemName: "sparkles").frame(width: 24, height: 24)
        RText(L.t("walletconnect.simulation.simulation_card.titles.simulation_unavailable"), .body17, weight: .bold, color: RColor.labelQuaternary)
        Spacer()
      }
      RText(L.t(isPersonalSign ? "walletconnect.simulation.simulation_card.messages.unavailable_personal_sign" : "walletconnect.simulation.simulation_card.messages.tx_api_error"), .caption13, weight: .semibold, color: RColor.labelQuaternary)
        .opacity(isPersonalSign ? 0.6 : 1)
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
      .frame(minHeight: 56).background(RColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: 20))
  }
  private var isPersonalSign: Bool { if case .personalSign = request.kind { return true }; return false }

  private var messageCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        Image(systemName: "doc.text").frame(width: 24, height: 24)
        RText(L.t("walletconnect.simulation.message_card.title"), .body17, weight: .bold)
        Spacer()
        Button((copied ? "✓ " : "") + L.t("walletconnect.simulation.message_card.copy")) {
          UIPasteboard.general.string = rawMessage
          copied = true
          Task { try? await Task.sleep(for: .seconds(2)); copied = false }
        }.font(.custom(RainbowWeight.bold.rawValue, size: 15)).foregroundStyle(Color.blue50)
          .buttonStyle(.pressAnimation())
      }
      ScrollView { RText(message, .sub15, weight: .medium, color: RColor.labelTertiary).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
        .frame(maxHeight: 110)
    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
      .background(RColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: 20))
  }

  @ViewBuilder private var transactionCard: some View {
    if case .sendTransaction(let transaction) = request.kind {
      VStack(alignment: .leading, spacing: 24) {
        Button { detailsExpanded.toggle() } label: {
          HStack(spacing: 12) {
            Image(systemName: "list.bullet.rectangle").frame(width: 24, height: 24)
            RText(L.t("walletconnect.simulation.details_card.title"), .body17, weight: .bold, color: detailsExpanded ? RColor.label : .blue50)
            Spacer()
            Image(systemName: detailsExpanded ? "chevron.up" : "chevron.down").foregroundStyle(Color.blue50)
          }
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        if detailsExpanded {
          detail(L.t("walletconnect.simulation.details_card.types.chain"), TransferNetwork.active.name)
          if let to = transaction.to { detail(L.t("walletconnect.simulation.details_card.types.to"), to) }
          if let value = transaction.value { detail("Value", value) }
          if let data = transaction.data, data != "0x" { detail("Data", data) }
          if let gas = transaction.gas { detail("Gas", gas) }
        }
      }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RColor.fill.opacity(0.5), in: RoundedRectangle(cornerRadius: 20))
    }
  }
  private func detail(_ title: String, _ value: String) -> some View {
    HStack(alignment: .top) {
      RText(title, .sub15, color: RColor.labelTertiary)
      Spacer(minLength: 12)
      RText(value, .sub15, weight: .bold, align: .trailing).textSelection(.enabled)
    }
  }

  private var connectContent: some View {
    VStack(spacing: 0) {
      siteIcon(size: 72).padding(.bottom, 24)
      RText(host, RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .heavy), numberOfLines: 1)
      RText(L.t("walletconnect.wants_to_connect"), RainbowType(size: 23, lineHeight: 27, tracking: 0.6, weight: .semibold), color: RColor.secondary60, align: .center)
        .padding(.top, 12)
      RText(host, RainbowType(size: 18, lineHeight: 27, tracking: 0.6, weight: .heavy), color: app.account?.accentColor ?? .blue50)
        .padding(.vertical, 30)
      Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.horizontal, 84)
      actionRow(confirmLabel: L.t("button.connect")).padding(.top, 24).padding(.bottom, 30)
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 8) {
          RText(L.t("wallet.wallet_title"), .caption13, weight: .bold, color: RColor.labelTertiary)
          Menu {
            ForEach(app.wallets) { wallet in Button(wallet.displayName) { app.select(wallet) } }
          } label: {
            HStack(spacing: 5) {
              if let account = app.account { avatar(account, size: 22); RText(account.displayName, .sub15, weight: .bold, numberOfLines: 1) }
              Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }.frame(height: 38)
          }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 8) {
          RText(L.t("walletconnect.approval_sheet_network"), .caption13, weight: .bold, color: RColor.labelTertiary)
          RText(TransferNetwork.active.name, .sub15, weight: .bold).frame(height: 38)
        }
      }.padding(.bottom, 21)
    }.padding(.top, 17).padding(.horizontal, 24)
      .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 39, style: .continuous))
      .padding(.horizontal, 8).padding(.vertical, 20)
  }

  private func actionRow(confirmLabel: String) -> some View {
    HStack(spacing: 16) {
      Button(L.t(isConnect ? "button.cancel" : "walletconnect.simulation.buttons.cancel")) { reject() }.foregroundStyle(RColor.label)
        .frame(maxWidth: .infinity).frame(height: 52)
        .background(RColor.fill, in: RoundedRectangle(cornerRadius: 26))
        .disabled(submitting)
      Button { Task { await approve() } } label: {
        if submitting { ProgressView().tint(.white) }
        else { Text(confirmLabel).font(.custom(RainbowWeight.heavy.rawValue, size: 17)) }
      }.foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
        .background(isConnect ? (app.account?.accentColor ?? .blue50) : RColor.Legacy.appleBlue, in: RoundedRectangle(cornerRadius: 26))
        .disabled(submitting || (isTransaction && (suggestions == nil || gasLimit == nil)))
    }.font(.custom(RainbowWeight.bold.rawValue, size: 17)).buttonStyle(.pressAnimation(scaleTo: 0.94))
  }
  private func siteIcon(size: CGFloat) -> some View {
    Image(systemName: "globe").font(.system(size: size * 0.45, weight: .bold)).foregroundStyle(RColor.labelTertiary)
      .frame(width: size, height: size).background(RColor.fill, in: RoundedRectangle(cornerRadius: 12))
  }
  private func avatar(_ account: Account, size: CGFloat) -> some View {
    Text(account.emoji).font(.system(size: size * 0.55)).frame(width: size, height: size)
      .background(account.accentColor, in: Circle())
  }
  private var isTransaction: Bool { if case .sendTransaction = request.kind { return true }; return false }

  private var chosenFee: TransferSigner.Fee? {
    guard isTransaction, let suggestions else { return nil }
    let base = gasSpeed == .custom ? customFee?.base : suggestions.maxBaseFee(for: gasSpeed)
    let priority = gasSpeed == .custom ? customFee?.priority : suggestions.priority(for: gasSpeed)
    guard let base, let priority else { return nil }
    return .eip1559(maxFee: AmountFormatting.plainString(base + priority), priorityFee: AmountFormatting.plainString(priority))
  }
  @MainActor private func approve() async {
    guard !submitting, !resolved else { return }
    submitting = true
    do {
      _ = try await request.approve(chosenFee)
    } catch {
      self.error = error.localizedDescription
    }
    resolved = true
    queue.finishCurrent()
    submitting = false
  }
  private func reject() {
    guard !submitting, !resolved else { return }
    resolved = true
    request.reject()
    queue.finishCurrent()
  }
  @MainActor private func loadGas() async {
    guard case .sendTransaction(let transaction) = request.kind else { return }
    gasError = nil
    do {
      guard try await TransferNetwork.active.rpc.chainID() == TransferNetwork.active.chainID else { throw RPCError.badResponse }
      async let fetchedSuggestions = SendGasSuggestions.fetch()
      let limit: Decimal
      if let gas = transaction.gas, let supplied = Decimal(hexQuantity: gas) { limit = supplied }
      else if let to = transaction.to {
        let data = transaction.data.flatMap { Data(hexString: $0.hasPrefix("0x") ? String($0.dropFirst(2)) : $0) }
        limit = try await TransferNetwork.active.rpc.estimateGas(from: transaction.from, to: to, value: transaction.value.flatMap(Decimal.init(hexQuantity:)), data: data)
      } else { throw RPCError.badResponse }
      guard limit > 0, limit <= Decimal(Int.max) else { throw RPCError.badResponse }
      gasLimit = NSDecimalNumber(decimal: limit).intValue
      suggestions = try await fetchedSuggestions
    } catch {
      suggestions = nil
      gasLimit = nil
      gasError = error.localizedDescription
    }
  }
}
