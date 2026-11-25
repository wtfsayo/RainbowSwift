// Port of src/screens/expandedAssetSheet/ExpandedAssetSheet.tsx
// SheetContent: top 96, horizontal 24; name/logo gap 20; chart header gap 28,
// chart 286 (20 top + 234 plot + 32 bottom), timeframe gap 20; sections gap 28.
// Name: coin 44 with chain badge, gap 20, name 22 heavy. Balance: inset 16,
// radius 20, labels 15 bold, values 20 bold/heavy, icon 20, gaps 12/8.
// Footer: gradient 32, buttons height 48, horizontal inset 24, gap 12, bottom 12.
// Chart source: src/hooks/charts/useChartInfo.ts, metadata priceChart (30s refresh).
import SwiftUI

struct ExpandedAssetSheet: View {
  let asset: WalletAsset
  let onSend: () -> Void

  @State private var metadata: AssetSheetMetadata?
  @State private var marketOpen = true
  @State private var detailsOpen = true
  @State private var accent: Color = RColor.Legacy.blueGreyDark50


  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        VStack(alignment: .leading, spacing: 20) {
          RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 44,
                          chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
          RText(asset.name, .heading22, weight: .heavy, color: accent, numberOfLines: 2)
          AssetChart(asset: asset, accent: accent)
        }
        VStack(alignment: .leading, spacing: 28) {
          balance
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          marketSection
          Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
          detailsSection
        }
      }
      .padding(.horizontal, 24)
      .padding(.top, 96)
      .padding(.bottom, 32)
    }
    .scrollIndicators(.hidden)
    .background(accent.interpolated(to: .black, t: 0.8).ignoresSafeArea())
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if metadata?.transferable == true {
        HStack {
          Spacer()
          Button(action: onSend) {
            RText("􀈟", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy),
                  color: RColor.surfacePrimary, align: .center)
              .frame(width: 48, height: 48)
              .background(accent, in: RoundedRectangle(cornerRadius: 16))
          }
          .buttonStyle(.pressAnimation())
          .accessibilityLabel("Send")
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .background(accent.interpolated(to: .black, t: 0.8))
      }
    }
    .task { metadata = try? await AssetSheetAPI.metadata(asset: asset) }
    .task(id: asset.id) { accent = await AssetColor.color(for: asset) }
  }


  private var balance: some View {
    VStack(spacing: 12) {
      HStack {
        RText("Balance", .sub15, weight: .bold, color: RColor.labelTertiary)
        Spacer()
        RText("Value", .sub15, weight: .bold, color: RColor.labelTertiary)
      }
      HStack(spacing: 8) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 20)
        RText(asset.balanceDisplay, .title20, weight: .bold, color: accent, numberOfLines: 1)
        Spacer(minLength: 0)
        RText(asset.nativeDisplay, .title20, weight: .heavy, align: .trailing)
      }
    }
    .padding(16)
    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
  }

  private var marketSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader("Market Stats", isOpen: $marketOpen)
      if marketOpen, let metadata {
        VStack(spacing: 16) {
          if let value = metadata.marketCap?.value { stat("Market Cap", value: value, currency: true) }
          if let value = metadata.volume1d?.value { stat("Volume (24h)", value: value, currency: true) }
          if let value = metadata.fullyDilutedValuation?.value { stat("Fully Diluted Valuation", value: value, currency: true) }
          if let value = metadata.circulatingSupply?.value { stat("Circulating Supply", value: value, currency: false) }
          if let value = metadata.totalSupply?.value { stat("Total Supply", value: value, currency: false) }
        }
      }
    }
  }

  private var detailsSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader("Details", isOpen: $detailsOpen)
      if detailsOpen {
        if let description = metadata?.description, !description.isEmpty {
          RText(description, .body17, color: RColor.labelTertiary)
        }
        if let network = asset.chainName, !network.isEmpty {
          HStack {
            RText("Network", .body17Semibold, color: accent)
            Spacer()
            RText(network, .body17Semibold, color: RColor.labelTertiary)
          }
        }
      }
    }
  }

  private func sectionHeader(_ title: String, isOpen: Binding<Bool>) -> some View {
    Button { isOpen.wrappedValue.toggle() } label: {
      HStack {
        RText(title, .body17, weight: .heavy)
        Spacer()
        Image(systemName: isOpen.wrappedValue ? "chevron.up" : "chevron.down")
          .font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.labelTertiary)
      }.contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func stat(_ title: String, value: Double, currency: Bool) -> some View {
    HStack {
      RText(title, .sub15, weight: .bold, color: RColor.labelTertiary)
      Spacer()
      RText((currency ? "$" : "") + AmountFormatting.significantDigits(Decimal(value)), .sub15, weight: .bold)
    }
  }
}


private struct AssetSheetMetadata: Decodable {
  let description: String?
  let transferable: Bool?
  let marketCap: FlexibleNumber?
  let volume1d: FlexibleNumber?
  let fullyDilutedValuation: FlexibleNumber?
  let circulatingSupply: FlexibleNumber?
  let totalSupply: FlexibleNumber?
}

private struct FlexibleNumber: Decodable {
  let value: Double
  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let number = try? container.decode(Double.self) { value = number }
    else if let number = Double(try container.decode(String.self)) { value = number }
    else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid number") }
  }
}

private enum AssetSheetAPI {
  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }

  static func metadata(asset: WalletAsset) async throws -> AssetSheetMetadata? {
    let query = "query tokenMetadata($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { description transferable marketCap volume1d fullyDilutedValuation circulatingSupply totalSupply } }"
    let response: Envelope<AssetSheetMetadata> = try await request(query: query, operation: "tokenMetadata", asset: asset)
    return response.data?.token
  }

  private static func request<T: Decodable>(query: String, operation: String, asset: WalletAsset) async throws -> T {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": operation,
      "variables": ["address": asset.address, "chainId": asset.chainId, "currency": "USD"]
    ])
    return try await decodeSuccessfulResponse(request)
  }
}
