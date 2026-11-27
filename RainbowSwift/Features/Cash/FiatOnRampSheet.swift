// Port of src/screens/FiatOnRamp/index.tsx
// On-ramp sheet: heading, remotely configured provider cards, unavailable-region notice, browser handoff.
import SwiftUI
import SafariServices

struct FiatOnRampSheet: View {
  let walletAddress: String
  let onClose: () -> Void
  let safeAreaTop: CGFloat
  @State private var providers: [FiatOnRampClient.Provider]?
  @State private var browser: BrowserURL?
  @State private var failed = false
  @State private var loadingProvider = false
  @State private var networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
  @Environment(\.colorScheme) private var colorScheme
  private let client = FiatOnRampClient()

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        RText(L.t("wallet.add_cash_v2.sheet_title"), .heading26, weight: .heavy, align: .center).padding(.horizontal, 20)
        VStack(spacing: 20) {
          RColor.separator.frame(height: 1)
          if let providers, !providers.isEmpty {
            ForEach(providers) { provider in
              Button { Task { await open(provider) } } label: { providerCard(provider) }.disabled(loadingProvider)
            }
          } else {
            ForEach(0..<2) { _ in BlockSkeleton().frame(height: 140).clipShape(RoundedRectangle(cornerRadius: 30)) }
          }
          VStack(alignment: .leading, spacing: 12) {
            RText("􀵲 " + L.t("wallet.add_cash_v2.sheet_empty_state.title"), .body17, weight: .bold, token: .labelTertiary)
            RText(L.t("wallet.add_cash_v2.sheet_empty_state.description"), .sub15, weight: .semibold, token: .labelQuaternary)
          }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(RColor.separator, lineWidth: 1))
        }.padding(.top, 44)
      }.padding(.horizontal, 20).padding(.top, safeAreaTop + 52).padding(.bottom, 20)
    }.background(RColor.surfaceSecondary.ignoresSafeArea())
      .overlay(alignment: .top) {
        VStack(spacing: 0) {
          VStack {
            Spacer()
            Capsule().fill(colorScheme == .dark ? Color(red: 245 / 255, green: 248 / 255, blue: 1).opacity(0.3) : Color(red: 59 / 255, green: 66 / 255, blue: 83 / 255).opacity(0.3))
              .frame(width: 36, height: 5)
          }.frame(height: safeAreaTop + 12).frame(maxWidth: .infinity).background(RColor.surfaceSecondary)
          LinearGradient(colors: [RColor.surfaceSecondary, RColor.surfaceSecondary.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 32)
        }.allowsHitTesting(false)
      }
      .ignoresSafeArea(edges: .top)
      .task {
        do {
          async let data = client.providers()
          try await Task.sleep(for: .seconds(1))
          providers = try await data
        } catch { failed = true }
      }
      .alert(L.t("wallet.add_cash_v2.generic_error.title"), isPresented: $failed) {
        Button(L.t("wallet.add_cash_v2.generic_error.button")) { if providers == nil { onClose() } }
      } message: { Text(L.t("wallet.add_cash_v2.generic_error.message")) }
      .sheet(item: $browser) { SafariView(url: $0.url).ignoresSafeArea() }
  }
  private func providerCard(_ provider: FiatOnRampClient.Provider) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(provider.id.capitalized).renderingMode(.template).resizable().scaledToFit()
          .foregroundStyle(provider.metadata.accentForegroundColor.map(accent) ?? .white)
          .frame(width: 14, height: 14).frame(width: 24, height: 24).background(accent(provider.metadata.accentColor), in: Circle())
        RText(provider.content.title, .title20, weight: .heavy)
      }
      RText(provider.content.description, .body17, weight: .semibold, token: .labelSecondary)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(alignment: .top, spacing: 16) {
          ForEach(Array(provider.content.callouts.enumerated()), id: \.offset) { _, callout in
            VStack(alignment: .leading, spacing: 12) {
              RText(calloutTitle(callout), .caption13, weight: .semibold, token: .labelTertiary)
              calloutContent(callout, accentColor: accent(provider.metadata.accentColor))
            }
          }
        }
      }.padding(.top, 12)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 20))
  }
  private func accent(_ value: String) -> Color {
    let hex = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard hex.count == 6, let number = UInt32(hex, radix: 16) else { return RColor.blue }
    return Color(hex: number)
  }
  private func calloutTitle(_ callout: FiatOnRampClient.Provider.Callout) -> String {
    switch callout.type {
    case "rate": return L.t("wallet.add_cash_v2.fees_title")
    case "instant_available": return L.t("wallet.add_cash_v2.instant_title")
    case "payment_methods": return L.t(paymentMethods(callout).count > 1 ? "wallet.add_cash_v2.methods_title" : "wallet.add_cash_v2.method_title")
    case "networks": return L.t((callout.networks?.count ?? 0) > 1 ? "wallet.add_cash_v2.networks_title" : "wallet.add_cash_v2.network_title")
    default: return ""
    }
  }
  private func paymentMethods(_ callout: FiatOnRampClient.Provider.Callout) -> [(name: String, icon: String)] {
    let types = Set((callout.methods ?? []).map(\.type))
    let card = types.contains("debit_card") || types.contains("credit_card")
    var methods: [(String, String)] = []
    if card { methods.append(("Card", "􀍯")) }
    if types.contains("bank") { methods.append(("Bank", "􀤨")) }
    if !card {
      if types.contains("apple_pay") { methods.append(("Apple Pay", "􀣺")) }
      if types.contains("google_pay") { methods.append(("Google Pay", "􀍯")) }
    }
    return methods
  }
  @ViewBuilder private func calloutContent(_ callout: FiatOnRampClient.Provider.Callout, accentColor: Color) -> some View {
    switch callout.type {
    case "rate":
      RText(callout.value ?? "", .sub15, weight: .bold)
    case "instant_available":
      HStack(spacing: 2) {
        RText("􀋦", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .bold), color: accentColor)
        RText(callout.value ?? "Yes", .sub15, weight: .bold)
      }
    case "payment_methods":
      let methods = paymentMethods(callout)
      HStack(spacing: 4) {
        ForEach(Array(methods.enumerated()), id: \.offset) { _, method in
          HStack(spacing: 4) {
            RText(method.icon, .caption13, weight: .bold, color: accentColor)
            if methods.count == 1 { RText(method.name, .sub15, weight: .bold) }
          }
        }
      }
    case "networks":
      let ids = ["ethereum": 1, "arbitrum": 42161, "optimism": 10, "polygon": 137, "base": 8453, "bsc": 56]
      let urls = (callout.networks ?? []).compactMap { ids[$0] }.compactMap { id in
        networks.first(where: { $0.id == id })?.icons?.badgeURL.flatMap(URL.init(string:))
      }
      HStack(spacing: -6) {
        ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
          AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
            .frame(width: 20, height: 20)
        }
      }
    default: EmptyView()
    }
  }
  private func open(_ provider: FiatOnRampClient.Provider) async {
    guard !loadingProvider else { return }
    loadingProvider = true
    defer { loadingProvider = false }
    do {
      let url = try await client.widgetURL(providerID: provider.id, address: walletAddress)
      if url.scheme == "http" || url.scheme == "https" { browser = BrowserURL(url: url) }
      else { await UIApplication.shared.open(url) }
    } catch { failed = true }
  }
}

private struct BrowserURL: Identifiable { let id = UUID(); let url: URL }
private struct SafariView: UIViewControllerRepresentable {
  let url: URL
  func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
  func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
