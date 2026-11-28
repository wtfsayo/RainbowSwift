// Port of src/screens/transaction-details/TransactionDetails.tsx
// SlackSheet: elevated surface, horizontal 20, bottom 20
// ├── status: action slot 40, icon 60, gap 16, title 22 heavy, date 17 bold, bottom 24
// ├── divider; masthead: vertical 10, two 135-high radius-30 tiles, gap 9, center chevrons 32
// ├── divider; value and network fee: vertical 20, rows gap 20, icons 40
// └── divider; hash row vertical 12; actions gap 8, bottom 20
// TransactionDetailsValueAndFeeSection.tsx:61-67 and TransactionDetailsSymbol.tsx:15-20: blue gas symbol.
import SwiftUI
import UIKit
import WalletCore

private func transactionDetailsDate(_ date: Date) -> String {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: L.shared.language)
  formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
  return formatter.string(from: date)
}

struct TransactionDetailsSheet: View {
  let row: ActivityRowModel
  var onRetrySwap: () -> Void

  var body: some View {
    Group {
      switch row.source {
      case .platform(let platform):
        PlatformTransactionDetailsSheet(row: platform, onRetrySwap: onRetrySwap)
      case .pending(let pending):
        PendingTransactionDetailsSheet(pending: pending, onRetrySwap: onRetrySwap)
      }
    }
  }
}

private struct PlatformTransactionDetailsSheet: View {
  let row: PlatformActivityRowModel
  let onRetrySwap: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @State private var toast: String?
  @State private var toastTask: Task<Void, Never>?
  @State private var replacement: ReplacementKind?
  @State private var delegation: DelegationStatus?

  @State private var statusIconHidden = false
  private var transaction: PlatformTransaction { row.transaction }
  // getIconColorAndGradientForTransactionStatus.ts: icon/title use the 'labelSecondary' / 'red' / 'blue' foreground tokens;
  // the gradient uses legacy colors.gradients.transparentToLightGrey / transparentToRed / transparentToAppleBlue.
  private var statusToken: RForeground {
    transaction.status == "failed" ? .red : transaction.status == "pending" ? .labelSecondary : .blue
  }
  private var statusGradientColor: Color {
    transaction.status == "failed" ? RColor.Legacy.red : transaction.status == "pending" ? RColor.Legacy.blueGreyDark : RColor.Legacy.appleBlue
  }
  private var explorerURL: URL? {
    if let value = transaction.meta?.explorerUrl, let url = URL(string: value), url.scheme == "https" { return url }
    guard let base = row.network?.defaultExplorer?.url, let url = URL(string: base), url.scheme == "https" else { return nil }
    return url.appendingPathComponent("tx").appendingPathComponent(String(transaction.hash.split(separator: "-").first ?? ""))
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        status
        divider
        VStack(spacing: 19) {
          Rectangle().rainbowForeground(.divider40).frame(height: 2)
          masthead
          Rectangle().rainbowForeground(.divider40).frame(height: 2)
        }.padding(.vertical, 10)
        if showValue || showFee {
          divider
          VStack(spacing: 20) {
            if showValue, let raw = value, let asset = row.asset {
              let amount = AmountFormatting.decimalAmount(raw: raw, decimals: asset.decimals ?? 18)
              detailRow(title: L.t("transaction_details.value"), value: AmountFormatting.balanceDisplay(amount, decimals: asset.decimals ?? 18, symbol: asset.symbol ?? ""), secondary: valueNativeDisplay) {
                coin(asset, size: 40)
              }
            }
            if showFee, let fee = transaction.fee, let raw = fee.value, let nativeAsset = row.network?.nativeAsset {
              let decimals = nativeAsset.decimals
              let amount = AmountFormatting.decimalAmount(raw: raw, decimals: decimals)
              detailRow(title: L.t("transaction_details.network_fee"), value: AmountFormatting.balanceDisplay(amount, decimals: decimals, symbol: nativeAsset.symbol), secondary: fee.price.flatMap { Decimal(string: $0) }.flatMap { $0 > 0 ? AmountFormatting.nativeDisplay(amount * $0) : nil }) {
                RText("􀵟", .body17, weight: .bold, token: .label)
                  .frame(width: 40, height: 40).rainbowBackground(.blue, in: Circle())
              }
            }
          }.padding(.vertical, 20)
        }
        if !transaction.hash.isEmpty, transaction.network != nil {
          divider
          hashActions.padding(.top, 8).padding(.bottom, 20)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 20)
      .padding(.bottom, 20)
      .panModalContent()
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
        if height > UIScreen.main.bounds.height { statusIconHidden = true }
      }
      // SlackSheet.tsx:88: the ScrollView pads SheetHandleFixedToTopHeight (17) above the measured box, while
      // TransactionDetails.tsx:44-50 sizes the sheet from that box alone, so the last 17pt sit below the sheet edge.
      .padding(.top, 17)
    }
    .rainbowBackgroundMode(.surfacePrimaryElevated)
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .onDisappear { toastTask?.cancel() }
    .task(id: transaction.hash) {
      if ["delegate", "revoke_delegation"].contains(row.type), let address = app.account?.address {
        delegation = try? await DelegationStatusClient().network(address: address, chainId: transaction.chainId.value)
      }
    }
    .overlay { Toast(text: toast ?? "", isVisible: toast != nil) }
    .panModalSheet(item: $replacement, longFormHeight: .content, topOffset: 0,
                   backdropOpacity: 0.6, background: RColor.surfacePrimary, showsHandle: false,
                   transitionDuration: 0.5) { kind in
      if let pending = replacementPending {
        if PendingSendStore.find(hash: transaction.hash, chainID: transaction.chainId.value) != nil {
          ReplacementSheet(pending: pending, kind: kind)
        } else {
          PlatformReplacementLoader(pending: pending, kind: kind)
        }
      }
    }
  }

  private var value: String? {
    if let change = row.changes.first?.value, !change.isEmpty { return change }
    guard let balance = transaction.balance?.display, !balance.isEmpty else { return nil }
    return balance
  }

  private var valueNativeDisplay: String? {
    guard let change = row.changes.first, let asset = change.asset,
          let price = asset.price?.value?.value, price != 0 else { return nil }
    let amount = AmountFormatting.decimalAmount(raw: change.quantity ?? "0", decimals: asset.decimals ?? 18)
    return AmountFormatting.nativeDisplay(amount * Decimal(price))
  }

  private var replacementPending: PendingSend? {
    guard transaction.status == "pending", transaction.minedAt == nil,
          let from = transaction.addressFrom, from.lowercased() == app.account?.address.lowercased() else { return nil }
    if let stored = PendingSendStore.find(hash: transaction.hash, chainID: transaction.chainId.value) { return stored }
    return PendingSend(hash: transaction.hash, from: from, to: transaction.addressTo ?? "",
      contract: nil, amountUnits: "0", gasLimit: nil, nonce: transaction.nonce?.value,
      chainID: transaction.chainId.value, symbol: row.asset?.symbol ?? "", assetName: row.asset?.name ?? "",
      iconURL: row.asset?.iconUrl.flatMap(URL.init(string:)), decimals: row.asset?.decimals ?? 18,
      createdAt: row.date ?? Date(), action: row.type, maxFee: nil, priorityFee: nil,
      isDelegation: ["delegate", "revoke_delegation"].contains(row.type))
  }

  private var showValue: Bool {
    !["speed_up", "cancel"].contains(row.type) && !(row.type == "swap" && transaction.status == "pending") && row.asset?.type != "nft" && value != nil
  }
  private var showFee: Bool {
    !["speed_up", "cancel"].contains(row.type) && !(row.type == "swap" && transaction.status == "pending") && transaction.fee?.value != nil && row.network?.nativeAsset != nil
  }
  // TransactionDetailsDivider.tsx:5-8; Separator.tsx:16.
  private var divider: some View { RDivider(inset: EdgeInsets(), color: RColor.separatorTertiary).padding(.horizontal, -20) }

  private var status: some View {
    VStack(spacing: 0) {
      ReplacementMenu(pending: replacementPending, replacement: $replacement)
      VStack(spacing: 16) {
        if !statusIconHidden {
          RText(transaction.status == "failed" ? "􀆄" : transaction.status == "pending" ? "􀖇" : "􀆅", .heading30, weight: .heavy, token: statusToken)
            .frame(width: 60, height: 60)
            .background(RadialGradient(colors: [statusGradientColor.opacity(0.18), statusGradientColor.opacity(0.02)], center: .center, startRadius: 0, endRadius: 30), in: Circle())
        }
        VStack(spacing: 24) {
          RText(row.title, .heading22, weight: .heavy, token: statusToken)
          if let date = row.date {
            RText(transactionDetailsDate(date), .body17, weight: .bold, token: .labelTertiary)
          }
        }
        .offset(y: -4)
      }.padding(.bottom, 24)
    }
  }

  private var masthead: some View {
    let to = row.type == "send" ? (row.changes.first { $0.direction == "out" }?.addressTo ?? transaction.addressTo) : transaction.addressTo
    let leftAddress = row.type == "mint" ? to : transaction.addressFrom
    let rightAddress = row.type == "mint" ? transaction.addressFrom : to
    let outgoing = row.changes.first { $0.direction == "out" }
    let incoming = row.changes.first { $0.direction == "in" }
    return HStack(spacing: 9) {
      tile(address: leftAddress, change: ["swap", "bridge"].contains(row.type) ? outgoing : nil)
      if ["delegate", "revoke_delegation"].contains(row.type) {
        delegationTile
      } else {
        tile(address: rightAddress, change: ["swap", "bridge"].contains(row.type) ? incoming : nil, approval: row.type == "approve")
      }
    }
    .overlay {
      TransactionMastheadChevron()
    }
  }

  private var delegationTile: some View {
    let contract = delegation?.contractAddress ?? transaction.addressTo
    let isRainbow = delegation?.delegationStatus == "DELEGATION_STATUS_RAINBOW_DELEGATED"
    let title = isRainbow ? L.t("transaction_details.smart_account") : (delegation?.current?.contract?.name ?? L.t("transaction_details.smart_account"))
    return VStack(spacing: 10) {
      Image(isRainbow ? "transactionRainbowIcon" : "smartWalletIcon")
        .resizable().scaledToFit().frame(width: 40, height: 40)
        .overlay(alignment: .bottomLeading) {
          if transaction.chainId.value != 1, let url = row.network?.icons?.badgeURL.flatMap(URL.init(string:)) {
            AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
              .frame(width: 20, height: 20).offset(x: -10)
          }
        }
      RText(title, .deprecated16, weight: .semibold, token: .label, numberOfLines: 1, align: .center)
      RText(contract.map { AccountProfile.abbreviateAddress($0, truncationLength: 4, firstSectionLength: 6) } ?? "", .deprecated14, weight: .semibold, token: .labelSecondary, numberOfLines: 1, align: .center)
    }
    .padding(.horizontal, 20)
    .frame(maxWidth: .infinity).frame(height: 135)
    .background((contract.map { RColor.avatarPalette[AccountProfile.addressHashedColorIndex($0)] } ?? RColor.labelTertiary).opacity(0.08), in: RoundedRectangle(cornerRadius: 30))
  }

  private func tile(address: String?, change: PlatformTransaction.Change?, approval: Bool = false) -> some View {
    let asset = approval ? row.asset : change?.asset
    let amount = change.flatMap { change -> Decimal? in
      guard let asset = change.asset else { return nil }
      let changes = row.changes.filter { $0.direction == change.direction }
      if transaction.status == "pending" {
        let raw = changes.reduce(Decimal.zero) { $0 + (Decimal(string: $1.value ?? "") ?? 0) }
        return raw / pow(10, asset.decimals ?? 18)
      }
      return changes.reduce(Decimal.zero) { total, item in
        total + (item.asset?.balance?.amount.flatMap { Decimal(string: $0) } ?? AmountFormatting.decimalAmount(raw: item.quantity ?? "0", decimals: item.asset?.decimals ?? 18))
      }
    }
    let title = approval ? asset?.name : row.type == "swap" ? amount.flatMap { value in
      asset.map { AmountFormatting.balanceDisplay(value, decimals: $0.decimals ?? 18, symbol: $0.symbol ?? "") }
    } : nil
    let subtitle = row.type == "swap" ? amount.map { value in
      asset?.price?.value.flatMap { $0.value > 0 ? AmountFormatting.nativeDisplay(value * Decimal($0.value)) : nil } ?? "-"
    } : nil
    return TransactionIdentityTile(
      address: address,
      asset: asset,
      title: row.type == "contract_interaction" && address == transaction.addressTo ? transaction.meta?.contractName : title,
      subtitle: approval ? address.map { AccountProfile.abbreviateAddress($0, truncationLength: 4, firstSectionLength: 6) } : subtitle,
      imageURL: row.type == "contract_interaction" && address == transaction.addressTo ? transaction.meta?.contractIconUrl.flatMap(URL.init(string:)) : nil,
      chainBadge: transaction.chainId.value == 1 ? nil : row.network?.icons?.badgeURL.flatMap(URL.init(string:))
    )
  }

  private func coin(_ asset: PlatformTransaction.ChangeAsset, size: CGFloat) -> some View {
    let color = (asset.colors?.primary ?? asset.colors?.fallback).flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }.map { Color(hex: $0) }
    return RainbowCoinIcon(icon: asset.iconUrl.flatMap(URL.init(string:)), symbol: asset.symbol ?? "", color: color, size: size, chainBadge: transaction.chainId.value == 1 ? nil : row.network?.icons?.badgeURL.flatMap(URL.init(string:)))
  }

  private func detailRow<Icon: View>(title: String, value: String, secondary: String?, @ViewBuilder icon: () -> Icon) -> some View {
    HStack(spacing: 10) {
      icon()
      VStack(alignment: .leading, spacing: 10) {
        RText(title, .caption13, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
        HStack {
          RText(value, .body17, weight: .semibold, token: .label, numberOfLines: 1)
          Spacer(minLength: 4)
          if let secondary { RText(secondary, .body17, weight: .medium, token: .labelTertiary, numberOfLines: 1) }
        }
      }
    }
  }

  private var hashActions: some View {
    VStack(spacing: 20) {
      Button { copy(transaction.hash, message: L.t("transaction_details.hash_copied")) } label: {
        HStack(spacing: 10) {
          // TransactionDetailsSymbol.tsx: 20pt bold label glyph in a 40pt-wide box.
          RText("􀆃", .title20, weight: .bold, token: .label).frame(width: 40)
          RText(L.t("transaction_details.hash"), .body17, weight: .semibold, token: .label)
          Spacer()
          RText("\(transaction.hash.prefix(6))...\(transaction.hash.suffix(6))", .body17, weight: .medium, token: .labelTertiary, numberOfLines: 1)
        }.padding(.vertical, 12)
      }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      if transaction.status == "failed", app.account?.isReadOnly == false,
         PendingSendStore.hasSwapMetadata(hash: transaction.hash, chainID: transaction.chainId.value) {
        Button(action: onRetrySwap) {
          RText(L.t("transaction_details.try_again"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: RColor.Legacy.appleBlue)
            .frame(maxWidth: .infinity).frame(height: 46)
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
      if let url = explorerURL {
        HStack(spacing: 8) {
        // SheetActionButton.tsx:52,83,113-127: default height 46, borderRadius 52; Copy Link is transparent (no shadow),
        // View Details uses lightShadows [0,10,30,shadow,0.15] + [0,5,15, dark ? shadow : appleBlue, 0.3].
          Button { copy(url.absoluteString, message: L.t("transaction_details.link_copied")) } label: {
            RText("􀐅 " + L.t("transaction_details.copy_link"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: RColor.Legacy.appleBlue).frame(maxWidth: .infinity).frame(height: 46)
              .background(RColor.Legacy.appleBlue.opacity(0.1), in: Capsule())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          Button { openURL(url) } label: {
            RText(L.t("transaction_details.view_details"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: .white).frame(maxWidth: .infinity).frame(height: 46)
              .background(RColor.Legacy.appleBlue, in: Capsule())
              .rainbowShadow([
                ShadowLayer(x: 0, y: 10, blur: 30, color: RColor.Legacy.shadow, opacity: 0.15),
                ShadowLayer(x: 0, y: 5, blur: 15, color: colorScheme == .dark ? RColor.Legacy.shadow : RColor.Legacy.appleBlue, opacity: 0.3),
              ])
          .accessibilityIdentifier("view-details-action-button")
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }
    }
  }

  private func copy(_ value: String, message: String) {
    UIPasteboard.general.string = value
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    toast = message
    toastTask?.cancel()
    toastTask = Task {
      do { try await Task.sleep(for: .seconds(2)) } catch { return }
      toast = nil
    }
  }
}

private struct TransactionIdentityTile: View {
  let address: String?
  let asset: PlatformTransaction.ChangeAsset?
  let title: String?
  let subtitle: String?
  let imageURL: URL?
  let chainBadge: URL?
  @Environment(AppModel.self) private var app
  @State private var ensName: String?
  @State private var ensImage: URL?
  @State private var dominantColor: Color?
  @State private var contacts = ContactsStore.shared

  private var contact: Contact? { address.flatMap { contacts.contact(for: $0) } }

  private var account: Account? {
    guard let address else { return nil }
    return app.wallets.first { $0.address.caseInsensitiveCompare(address) == .orderedSame }
  }

  private var avatarColor: Color {
    if let account { return account.accentColor }
    if let contact, RColor.avatarPalette.indices.contains(contact.colorIndex) { return RColor.avatarPalette[contact.colorIndex] }
    return address.map { RColor.avatarPalette[AccountProfile.addressHashedColorIndex($0)] } ?? RColor.labelTertiary
  }

  var body: some View {
    let short = address.map { AccountProfile.abbreviateAddress($0, truncationLength: 4, firstSectionLength: 6) } ?? ""
    let isYou = address?.caseInsensitiveCompare(app.account?.address ?? "") == .orderedSame
    let label: String? = account?.label.flatMap { value -> String? in
      var stripped = value
      if let first = value.first,
         first.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x7f) || $0.value == 0x20e3 }) {
        stripped = String(value.dropFirst()).trimmingCharacters(in: .whitespaces)
      }
      return stripped.isEmpty ? nil : stripped
    }
    let name = isYou && asset == nil && title == nil ? L.t("transaction_details.you") : (label ?? ensName ?? account?.ens ?? contact?.nickname ?? contact?.ens ?? short)
    VStack(spacing: 10) {
      if let asset {
        RainbowCoinIcon(icon: asset.iconUrl.flatMap(URL.init(string:)), symbol: asset.symbol ?? "", color: assetColor, size: 40, chainBadge: chainBadge)
      } else if let url = imageURL ?? account?.avatarURL ?? ensImage {
        AccountAvatarImage(url: url) { avatar }
          .frame(width: 40, height: 40).clipShape(Circle())
      } else {
        avatar
      }
      VStack(spacing: 10) {
        RText(title ?? name, .deprecated16, weight: .semibold, token: .label, numberOfLines: 1, align: .center)
        RText(asset == nil && (name != short || (title != nil && asset == nil)) ? short : (subtitle ?? ""), .deprecated14, weight: .semibold, token: .labelSecondary, numberOfLines: 1, align: .center)
      }
    }
    .padding(.horizontal, 20)
    .frame(maxWidth: .infinity).frame(height: 135)
    .background((dominantColor ?? avatarColor).opacity(0.08), in: RoundedRectangle(cornerRadius: 30))
    .task(id: address) {
      ensName = nil
      ensImage = nil
      if let _ = asset { return }
      guard imageURL == nil, let address else { return }
      let resolver = EnsResolver()
      let fetchedName = contact?.nickname.isEmpty != false && label == nil ? (try? await resolver.name(forAddress: address)) : nil
      guard !Task.isCancelled else { return }
      ensName = fetchedName
      guard let name = fetchedName ?? contact?.ens ?? account?.ens else { return }
      if let record = try? await resolver.text(forName: name, key: "avatar"),
         let url = try? await resolver.imageURL(record: record), !Task.isCancelled {
        ensImage = url
      }
    }
    .task(id: asset?.iconUrl ?? imageURL?.absoluteString ?? ensImage?.absoluteString) {
      dominantColor = nil
      guard let url = asset?.iconUrl.flatMap(URL.init(string:)) ?? imageURL ?? ensImage else { return }
      let color = await AssetColor.dominantColor(imageURL: url)
      if !Task.isCancelled { dominantColor = color }
    }
  }

  private var avatar: some View {
    Text(account?.emoji ?? address.map(AccountProfile.addressHashedEmoji) ?? "")
      .font(.system(size: 22)).frame(width: 40, height: 40).background(avatarColor, in: Circle())
  }

  private var assetColor: Color? {
    guard let hex = asset?.colors?.primary ?? asset?.colors?.fallback,
          let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return nil }
    return Color(hex: value)
  }
}


// SpeedUpAndCancelSheet: 491/442 high, radius 39; emoji top 30, title and
// description margins 12/30, divider 24, actions and urgent/custom gas.
struct PendingSend: Codable, Identifiable {
  struct Call: Codable {
    let to: String
    let value: String
    let data: Data
  }
  struct SwapOutput: Codable {
    let symbol: String
    let name: String
    let iconURL: URL?
    let amountUnits: String
    let decimals: Int
    let address: String
    var chainID: Int? = nil
    var price: Decimal? = nil
  }
  var hash: String
  var id: String { "\(chainID)-\(hash.lowercased())" }
  let from: String
  let to: String
  let contract: String?
  let amountUnits: String
  let gasLimit: Int?
  let nonce: Int?
  let chainID: Int
  let symbol: String
  let assetName: String
  let iconURL: URL?
  let decimals: Int
  let createdAt: Date
  let action: String
  var maxFee: String?
  var priorityFee: String?
  var gasPricingType: String? = nil
  var legacyGasPrice: String? = nil
  var call: Call? = nil
  var resolution: String? = nil
  var resolvedAt: Date? = nil
  var swapOutput: SwapOutput? = nil
  var price: Decimal? = nil
  var priceCurrency: String? = nil
  var isDelegation: Bool? = nil
  // callsExecutionTracking.ts:47-55; managed executions are keyed by relay ID before an onchain hash exists.
  var relayExecutionID: String? = nil
  var relayDestinationTxHashes: [String]? = nil
  var assetType: String? = nil

  func hasSamePendingIdentity(as other: PendingSend) -> Bool {
    guard chainID == other.chainID, from.caseInsensitiveCompare(other.from) == .orderedSame else { return false }
    if let relayExecutionID { return relayExecutionID == other.relayExecutionID }
    return other.relayExecutionID == nil && nonce != nil && nonce == other.nonce
  }
}

enum PendingSendStore {
  private static let key = "rainbow.pendingSends"
  private static let swapMetadataKey = "rainbow.swapRetryHashes"

  static func hasSwapMetadata(hash: String, chainID: Int) -> Bool {
    (UserDefaults.standard.stringArray(forKey: swapMetadataKey) ?? []).contains("\(chainID)-\(hash.lowercased())")
  }

  static func find(hash: String, chainID: Int) -> PendingSend? {
    records().first { $0.chainID == chainID && $0.hash.lowercased() == hash.lowercased() }
  }

  static func forAddress(_ address: String) -> [PendingSend] {
    records().filter { $0.from.lowercased() == address.lowercased() }
  }

  static func remove(_ transaction: PendingSend) {
    let all = records().filter { $0.id != transaction.id }
    if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
  }


  static func save(_ transaction: PendingSend) {
    if transaction.action == "swap", transaction.swapOutput != nil {
      var hashes = Set(UserDefaults.standard.stringArray(forKey: swapMetadataKey) ?? [])
      hashes.insert(transaction.id)
      UserDefaults.standard.set(Array(hashes), forKey: swapMetadataKey)
    }
    var all = records()
    all.removeAll { $0.hasSamePendingIdentity(as: transaction) }
    all.append(transaction)
    if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
    NotificationCenter.default.post(name: .pendingSendSaved, object: transaction)
  }

  private static func records() -> [PendingSend] {
    guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([PendingSend].self, from: data)) ?? []
  }
}

extension Notification.Name {
  static let pendingSendSaved = Notification.Name("rainbow.pendingSendSaved")
}

enum ReplacementKind: String, Identifiable {
  case speedUp, cancel
  var id: String { rawValue }
}
private struct PlatformReplacementLoader: View {
  let pending: PendingSend
  let kind: ReplacementKind
  @State private var loaded: PendingSend?
  @State private var error: String?

  private struct Response: Decodable {
    struct Transaction: Decodable {
      let hash: String
      let from: String
      let to: String?
      let nonce: String
      let gas: String
      let value: String
      let input: String
      let gasPrice: String?
      let maxFeePerGas: String?
      let maxPriorityFeePerGas: String?
      let blockHash: String?
    }
    let result: Transaction?
  }

  var body: some View {
    Group {
      if let loaded {
        ReplacementSheet(pending: loaded, kind: kind)
      } else if let error {
        RText(error, .body17, token: .labelSecondary).padding(24)
      } else {
        ProgressView().frame(maxWidth: .infinity).padding(48)
      }
    }
    .task {
      do {
        guard let network = TransferNetwork.broadcasting(chainId: pending.chainID),
              try await network.rpc.chainID() == pending.chainID else { throw RPCError.badResponse }
        var request = URLRequest(url: network.rpc.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
          "jsonrpc": "2.0", "id": 1, "method": "eth_getTransactionByHash", "params": [pending.hash],
        ])
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let tx = try JSONDecoder().decode(Response.self, from: data).result,
              tx.hash.caseInsensitiveCompare(pending.hash) == .orderedSame,
              tx.from.caseInsensitiveCompare(pending.from) == .orderedSame, tx.blockHash == nil,
              (kind == .cancel || tx.to != nil), let nonce = Int(tx.nonce.dropFirst(2), radix: 16),
              let gas = Int(tx.gas.dropFirst(2), radix: 16),
              let value = Decimal(hexQuantity: tx.value), tx.input.hasPrefix("0x"),
              let input = tx.input == "0x" ? Data() : Data(hexString: String(tx.input.dropFirst(2))) else { throw RPCError.badResponse }
        let maxFee = tx.maxFeePerGas.flatMap(Decimal.init(hexQuantity:)).map(AmountFormatting.plainString)
        let priority = tx.maxPriorityFeePerGas.flatMap(Decimal.init(hexQuantity:)).map(AmountFormatting.plainString)
        let legacy = tx.gasPrice.flatMap(Decimal.init(hexQuantity:)).map(AmountFormatting.plainString)
        loaded = PendingSend(hash: pending.hash, from: pending.from, to: tx.to ?? pending.to, contract: nil,
          amountUnits: AmountFormatting.plainString(value), gasLimit: gas, nonce: nonce, chainID: pending.chainID,
          symbol: pending.symbol, assetName: pending.assetName, iconURL: pending.iconURL, decimals: pending.decimals,
          createdAt: pending.createdAt, action: pending.action, maxFee: maxFee, priorityFee: priority,
          gasPricingType: maxFee == nil ? "legacy" : "eip1559", legacyGasPrice: legacy,
          call: tx.to.map { PendingSend.Call(to: $0, value: AmountFormatting.plainString(value), data: input) },
          isDelegation: pending.isDelegation)
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}

struct ReplacementSheet: View {
  let pending: PendingSend
  let kind: ReplacementKind
  @Environment(AppModel.self) private var app
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @State private var suggestions: SendGasSuggestions?
  @State private var speed: SendGasSpeed = .urgent
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var editingGas = false
  @State private var sending = false
  @State private var error: String?

  private var isL2: Bool {
    pending.chainID != 1 && !((try? BackendNetworksClient.bundledNetworks())?.first { $0.id == pending.chainID }?.testnet ?? false)
  }

  var body: some View {
    VStack(spacing: 0) {
      Text(kind == .cancel ? "☠️" : "🚀").font(.system(size: 48)).padding(.top, 30).padding(.bottom, 12)
      RText(L.t(kind == .cancel ? "wallet.transaction.speed_up.cancel_tx_title" : "wallet.transaction.speed_up.speed_up_title"), .heading22, weight: .heavy, token: .label)
        .padding(.bottom, 12)
      RText(L.t(kind == .cancel ? "wallet.transaction.speed_up.cancel_tx_text" : "wallet.transaction.speed_up.speed_up_text"), .body17, token: .secondary60, align: .center)
        .padding(.horizontal, 42).padding(.bottom, 30)
      Rectangle().fill(RColor.separator).frame(width: 100, height: 1).padding(.bottom, 24)
      if kind == .cancel {
        action("􀎽 " + L.t("button.attempt_cancellation"), color: RColor.negative) { Task { await replace() } }
        secondaryAction(L.t("button.close")) { dismiss() }.padding(.top, 16)
      } else {
        HStack {
          secondaryAction(L.t("button.cancel")) { dismiss() }
          action("􀎽 " + L.t("button.confirm"), color: .blue50) { Task { await replace() } }
        }
      }
      SendGasButton(suggestions: suggestions, speed: $speed, gasLimit: kind == .cancel ? 21000 : pending.gasLimit, customFee: customFee,
                    ethPrice: app.nativeAssetPrice(chainId: pending.chainID), chainId: pending.chainID,
                    speeds: isL2 ? [.urgent] : [.urgent, .custom], allowsCustomSettings: !isL2) {
        editingGas = true
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 24)
    .frame(height: (kind == .cancel ? 491 : 442) + bottomInset)
    .panModalContent()
    .background(RColor.surfacePrimary)
    .task {
      guard let network = TransferNetwork.broadcasting(chainId: pending.chainID) else {
        error = RPCError.badResponse.localizedDescription
        return
      }
      while !Task.isCancelled {
        do {
          let updated = try await SendGasSuggestions.fetch(network: network)
          guard !Task.isCancelled else { return }
          suggestions = updated
        } catch {
          guard !Task.isCancelled else { return }
          if suggestions == nil { self.error = error.localizedDescription }
        }
        let interval = pending.chainID == 137 ? 2 : ([42161, 56].contains(pending.chainID) ? 3 : 5)
        do { try await Task.sleep(for: .seconds(interval)) } catch { return }
      }
    }
    .panModalSheet(isPresented: $editingGas, longFormHeight: .content,
                   backdropOpacity: 1, background: .clear, showsHandle: false, transitionDuration: 0.25, springDamping: 1) {
      if let suggestions {
        CustomGasSheet(suggestions: suggestions, gasLimit: kind == .cancel ? 21000 : pending.gasLimit, initial: customFee,
                       ethPrice: app.nativeAssetPrice(chainId: pending.chainID), chainId: pending.chainID, speed: $speed) {
          customFee = $0
          speed = .custom
        }
      }
    }
    .alert("Unable to replace transaction", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
  }

  private func action(_ label: String, color: Color, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      RText(label, RainbowType(size: 20, lineHeight: 52, tracking: 0, weight: .bold), color: .white).padding(.horizontal, 19).frame(maxWidth: .infinity).frame(height: 52)
        .background(color, in: Capsule())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
    .disabled(sending || suggestions == nil || pending.nonce == nil || (kind == .speedUp && pending.gasLimit == nil))
  }

  private func secondaryAction(_ label: String, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      RText(label, RainbowType(size: 20, lineHeight: 52, tracking: 0, weight: .bold), color: RColor.Legacy.blueGreyDark.opacity(0.8))
        .padding(.horizontal, 19)
        .frame(maxWidth: .infinity).frame(height: 52)
        .background(RColor.surfacePrimary, in: Capsule())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }


  @MainActor private func replace() async {
    guard !sending, let suggestions, let nonce = pending.nonce, let gasLimit = kind == .cancel ? 21000 : pending.gasLimit else { return }
    sending = true
    defer { sending = false }
    do {
      guard let network = TransferNetwork.broadcasting(chainId: pending.chainID),
            pending.chainID == network.chainID, app.account?.address.lowercased() == pending.from.lowercased(),
            try WalletService.shared.ethereumAddress().lowercased() == pending.from.lowercased(),
            try await network.rpc.chainID() == network.chainID else { throw WalletError.noWallet }
      let proposedTip = speed == .custom ? (customFee?.priority ?? 0) : suggestions.priority(for: speed)
      let proposedMax = speed == .custom ? ((customFee?.base ?? 0) + proposedTip) : suggestions.maxFee(for: speed)
      let fee: TransferSigner.Fee
      let maximum: String?
      let tip: String?
      let legacy: String?
      if isL2 {
        let minimum = pending.legacyGasPrice.flatMap { Decimal(string: $0) }.map(bumped) ?? 0
        let proposed = speed == .custom ? proposedMax : suggestions.maxFee(for: .urgent)
        legacy = AmountFormatting.plainString(max(minimum, proposed))
        maximum = nil
        tip = nil
        fee = .legacy(legacy!)
      } else {
        let minMax = pending.maxFee.flatMap { Decimal(string: $0) }.map(bumped) ?? 0
        let minTip = pending.priorityFee.flatMap { Decimal(string: $0) }.map(bumped) ?? 0
        let newTip = max(minTip, proposedTip)
        tip = AmountFormatting.plainString(newTip)
        maximum = AmountFormatting.plainString(max(max(minMax, proposedMax), newTip))
        legacy = nil
        fee = .eip1559(maxFee: maximum!, priorityFee: tip!)
      }
      let call: PendingSend.Call
      if kind == .cancel {
        call = PendingSend.Call(to: pending.from, value: "0", data: Data())
      } else if let original = pending.call {
        call = original
      } else if let contract = pending.contract {
        call = PendingSend.Call(to: contract, value: "0", data: try TransferSigner.erc20TransferData(to: pending.to, amountUnits: pending.amountUnits))
      } else {
        call = PendingSend.Call(to: pending.to, value: pending.amountUnits, data: Data())
      }
      let input = try TransferSigner.contractCallInput(to: call.to, valueWei: call.value, data: call.data,
        fee: fee, gasLimit: kind == .cancel ? 21000 : gasLimit, nonce: nonce, chainId: network.chainID)
      let signed = try await TransferSigner.sign(input)
      guard app.account?.address.lowercased() == pending.from.lowercased(),
            TransferNetwork.broadcasting(chainId: pending.chainID) != nil,
            try await network.rpc.chainID() == pending.chainID else { throw WalletError.noWallet }
      let hash = try await network.rpc.sendRawTransaction(signedHex: signed)
      let next = PendingSend(hash: hash, from: pending.from, to: kind == .cancel ? pending.from : pending.to,
                             contract: kind == .cancel ? nil : pending.contract, amountUnits: kind == .cancel ? "0" : pending.amountUnits,
                             gasLimit: kind == .cancel ? 21000 : gasLimit, nonce: nonce, chainID: pending.chainID,
                             symbol: kind == .cancel ? "ETH" : pending.symbol, assetName: kind == .cancel ? "Ethereum" : pending.assetName,
                             iconURL: kind == .cancel ? nil : pending.iconURL, decimals: kind == .cancel ? 18 : pending.decimals,
                             createdAt: Date(), action: kind == .cancel ? "cancel" : "speed_up",
                             maxFee: maximum, priorityFee: tip, gasPricingType: isL2 ? "legacy" : "eip1559", legacyGasPrice: legacy,
                             call: call, swapOutput: kind == .cancel ? nil : pending.swapOutput, price: pending.price, priceCurrency: pending.priceCurrency, isDelegation: pending.isDelegation)
      PendingSendStore.save(next)
      dismiss()
    } catch { self.error = error.localizedDescription }
  }

  private func bumped(_ value: Decimal) -> Decimal {
    var scaled = value * Decimal(11) / Decimal(10)
    var rounded = Decimal()
    NSDecimalRound(&rounded, &scaled, 0, .up)
    return max(rounded, value + 1)
  }
}

private struct TransactionMastheadChevron: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let shadow = RForeground.shadowFar.resolve(mode: colorScheme == .dark ? .dark : .light)
    HStack(spacing: -6) {
      RText("􀯻", .deprecated16, weight: .semibold, token: .secondary60)
      RText("􀯻", .deprecated16, weight: .semibold, token: .secondary40)
    }
    .frame(width: 32, height: 32).rainbowBackground(.body, in: Circle())
    .rainbowShadow([
      ShadowLayer(x: 0, y: 3.5, blur: 10.5, color: shadow, opacity: 0.06),
      ShadowLayer(x: 0, y: 7, blur: 21, color: shadow, opacity: 0.04),
    ])
  }
}

private struct PendingTransactionDetailsSheet: View {
  let pending: PendingSend
  let onRetrySwap: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme
  @State private var network: BackendNetwork?
  @State private var networks: [BackendNetwork] = []
  @State private var replacement: ReplacementKind?

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        ReplacementMenu(pending: pending.resolution == nil && pending.relayExecutionID == nil && app.account?.address.lowercased() == pending.from.lowercased() ? pending : nil, replacement: $replacement)
        RText(pending.resolution == nil ? "􀖇" : pending.resolution == "failed" ? "􀆄" : "􀆅", .heading30, weight: .heavy, token: statusToken)
          .frame(width: 60, height: 60)
          .background(RadialGradient(colors: [statusGradientColor.opacity(0.18), statusGradientColor.opacity(0.02)], center: .center, startRadius: 0, endRadius: 30), in: Circle())
        VStack(spacing: 24) {
          RText(L.t("transactions.type.\(pending.action == "speed_up" ? "speed_up" : pending.action == "cancel" ? "cancel" : pending.action == "swap" ? "swap" : "send").\(pending.resolution == "confirmed" ? "confirmed" : pending.resolution == "failed" ? "failed" : "pending")"), .heading22, weight: .heavy, token: statusToken)
          if let date = pending.resolvedAt {
            RText(transactionDetailsDate(date), .body17, weight: .bold, token: .labelTertiary)
          }
        }
        .padding(.top, 16).padding(.bottom, 24)
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        VStack(spacing: 19) {
          Rectangle().rainbowForeground(.divider40).frame(height: 2)
          HStack(spacing: 9) {
            if pending.action == "swap", let output = pending.swapOutput {
              pendingSwapTile(icon: pending.iconURL, symbol: pending.symbol, raw: pending.amountUnits, decimals: pending.decimals, price: pending.price, chainID: pending.chainID)
              pendingSwapTile(icon: output.iconURL, symbol: output.symbol, raw: output.amountUnits, decimals: output.decimals, price: output.price, chainID: output.chainID ?? pending.chainID)
            } else {
              TransactionIdentityTile(address: pending.from, asset: nil, title: nil, subtitle: nil, imageURL: nil, chainBadge: nil)
              TransactionIdentityTile(address: pending.to, asset: nil, title: nil, subtitle: nil, imageURL: nil, chainBadge: nil)
            }
          }
          .overlay { TransactionMastheadChevron() }
          Rectangle().rainbowForeground(.divider40).frame(height: 2)
        }
        .padding(.vertical, 10)
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        if pending.assetType != "nft" && pending.action != "cancel" && pending.action != "speed_up" && !(pending.action == "swap" && pending.resolution == nil) {
          HStack(spacing: 10) {
            RainbowCoinIcon(icon: pending.iconURL, symbol: pending.symbol, size: 40)
            VStack(alignment: .leading, spacing: 10) {
              RText(L.t("transaction_details.value"), .caption13, weight: .semibold, token: .labelTertiary)
              RText(AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: pending.amountUnits, decimals: pending.decimals), decimals: pending.decimals, symbol: pending.symbol), .body17, weight: .semibold, token: .label)
            }
            Spacer()
          }.padding(.vertical, 20)
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        }
        if pending.relayExecutionID == nil || pending.hash != pending.relayExecutionID {
          Button { copy(pending.hash, message: L.t("transaction_details.hash_copied")) } label: {
            HStack(spacing: 10) {
              RText("􀆃", .title20, weight: .bold, token: .label).frame(width: 40)
              RText(L.t("transaction_details.hash"), .body17, weight: .semibold, token: .label)
              Spacer()
              RText(AccountProfile.abbreviateAddress(pending.hash, truncationLength: 6, firstSectionLength: 6), .body17, weight: .medium, token: .labelTertiary)
            }.padding(.vertical, 12).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96)).padding(.top, 8).padding(.bottom, 20)
        }
        if pending.resolution == "failed", pending.action == "swap", pending.swapOutput != nil,
           app.account?.isReadOnly == false {
          Button(action: onRetrySwap) {
            RText(L.t("transaction_details.try_again"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: RColor.Legacy.appleBlue)
              .frame(maxWidth: .infinity).frame(height: 46)
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
        if let url = explorerURL {
          HStack(spacing: 8) {
            Button {
              copy(url.absoluteString, message: L.t("transaction_details.link_copied"))
            } label: {
              RText("􀐅 " + L.t("transaction_details.copy_link"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: RColor.Legacy.appleBlue).frame(maxWidth: .infinity).frame(height: 46)
                .background(RColor.Legacy.appleBlue.opacity(0.1), in: Capsule())
            }
            Button { openURL(url) } label: {
              RText(L.t("transaction_details.view_details"), RainbowType(size: 18, lineHeight: 22, tracking: 0.6, weight: .heavy), color: .white).frame(maxWidth: .infinity).frame(height: 46)
                .background(RColor.Legacy.appleBlue, in: Capsule())
                .rainbowShadow([
                  ShadowLayer(x: 0, y: 10, blur: 30, color: RColor.Legacy.shadow, opacity: 0.15),
                  ShadowLayer(x: 0, y: 5, blur: 15, color: colorScheme == .dark ? RColor.Legacy.shadow : RColor.Legacy.appleBlue, opacity: 0.3),
                ])
            }
            .accessibilityIdentifier("view-details-action-button")
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }.fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20).padding(.bottom, 20)
        .panModalContent()
        .padding(.top, 17)
    }
    .background(RColor.surfacePrimaryElevated.ignoresSafeArea())
    .panModalSheet(item: $replacement, onDismiss: {
      if PendingSendStore.find(hash: pending.hash, chainID: pending.chainID) == nil { dismiss() }
    }, longFormHeight: .content, topOffset: 0, backdropOpacity: 0.6,
       background: RColor.surfacePrimary, showsHandle: false, transitionDuration: 0.5) { ReplacementSheet(pending: pending, kind: $0) }
    .overlay { Toast(text: toast ?? "", isVisible: toast != nil) }
    .task {
      networks = (try? await BackendNetworksClient().fetchNetworks()) ?? []
      network = networks.first { $0.id == pending.chainID }
    }
    .onDisappear { toastTask?.cancel() }
  }

  private func pendingSwapTile(icon: URL?, symbol: String, raw: String, decimals: Int, price: Decimal?, chainID: Int) -> some View {
    let amount = AmountFormatting.decimalAmount(raw: raw, decimals: decimals)
    let native = price.flatMap { $0 > 0 ? AmountFormatting.nativeDisplay(amount * $0, currency: NativeCurrency.all.first { $0.code == pending.priceCurrency } ?? .selected) : nil } ?? "-"
    return VStack(spacing: 10) {
      RainbowCoinIcon(icon: icon, symbol: symbol, size: 40, chainBadge: chainID == 1 ? nil : (networks.first { $0.id == chainID } ?? BackendNetworksStore.shared.networks.first { $0.id == chainID })?.icons?.badgeURL.flatMap(URL.init(string:)))
      RText(AmountFormatting.balanceDisplay(amount, decimals: decimals, symbol: symbol), .deprecated16, weight: .semibold, token: .label, numberOfLines: 1, align: .center)
      RText(native, .deprecated14, weight: .semibold, token: .labelSecondary, numberOfLines: 1, align: .center)
    }
    .padding(.horizontal, 20)
    .frame(maxWidth: .infinity).frame(height: 135)
    .background(RColor.labelTertiary.opacity(0.08), in: RoundedRectangle(cornerRadius: 30))
  }

  @State private var toast: String?
  @State private var toastTask: Task<Void, Never>?

  private func copy(_ value: String, message: String) {
    UIPasteboard.general.string = value
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    toast = message
    toastTask?.cancel()
    toastTask = Task {
      do { try await Task.sleep(for: .seconds(2)) } catch { return }
      toast = nil
    }
  }

  private var statusToken: RForeground {
    pending.resolution == nil ? .labelSecondary : pending.resolution == "failed" ? .red : .blue
  }
  private var statusGradientColor: Color {
    pending.resolution == nil ? RColor.Legacy.blueGreyDark : pending.resolution == "failed" ? RColor.Legacy.red : RColor.Legacy.appleBlue
  }

  private var explorerURL: URL? {
    guard pending.relayExecutionID == nil || pending.hash != pending.relayExecutionID,
          let base = network?.defaultExplorer?.url, let url = URL(string: base), url.scheme == "https" else { return nil }
    return url.appendingPathComponent("tx").appendingPathComponent(pending.hash)
  }
}

private struct ReplacementMenu: View {
  let pending: PendingSend?
  @Binding var replacement: ReplacementKind?

  var body: some View {
    HStack {
      Spacer()
      if let pending, pending.resolution == nil, pending.relayExecutionID == nil,
         TransferNetwork.broadcasting(chainId: pending.chainID) != nil,
         pending.isDelegation != true || pending.action != "cancel" {
        Menu {
          if pending.isDelegation != true {
            Button {
              UISelectionFeedbackGenerator().selectionChanged()
              replacement = .speedUp
            } label: { Label(L.t("transaction_details.actions_menu.speed_up"), systemImage: "speedometer") }
          }
          if pending.action != "cancel" {
            Button(role: .destructive) {
              UISelectionFeedbackGenerator().selectionChanged()
              replacement = .cancel
            } label: { Label(L.t("transaction_details.actions_menu.cancel"), systemImage: "xmark.circle") }
          }
        } label: {
          RText("􀍠", .title20, weight: .bold, token: .labelTertiary)
            .frame(width: 40, height: 40)
            .background(RadialGradient(colors: [RColor.Legacy.blueGreyDark.opacity(0.08), .clear], center: .leading, startRadius: 0, endRadius: 40), in: Circle())
        }
        .accessibilityIdentifier("transaction-details-context-menu-button")
      }
    }.frame(height: 40)
  }
}
