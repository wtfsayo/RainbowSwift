// Port of src/screens/FiatOnRamp/index.tsx
// On-ramp sheet: heading, remotely configured provider cards, unavailable-region notice, browser handoff.
import SwiftUI
import SafariServices

struct FiatOnRampSheet: View {
  let walletAddress: String
  let onClose: () -> Void
  @State private var providers: [FiatOnRampClient.Provider]?
  @State private var browser: BrowserURL?
  @State private var failed = false
  @State private var loadingProvider = false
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
      }.padding(.horizontal, 20).padding(.top, 52).padding(.bottom, 20)
    }.background(RColor.surfaceSecondary.ignoresSafeArea())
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
              RText(calloutContent(callout), .sub15, weight: .bold)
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
    case "payment_methods": return L.t((callout.methods?.count ?? 0) > 1 ? "wallet.add_cash_v2.methods_title" : "wallet.add_cash_v2.method_title")
    case "networks": return L.t((callout.networks?.count ?? 0) > 1 ? "wallet.add_cash_v2.networks_title" : "wallet.add_cash_v2.network_title")
    default: return ""
    }
  }
  private func calloutContent(_ callout: FiatOnRampClient.Provider.Callout) -> String {
    switch callout.type {
    case "rate": return callout.value ?? ""
    case "instant_available": return callout.value ?? "Yes"
    case "payment_methods": return (callout.methods ?? []).map { $0.type.replacingOccurrences(of: "_", with: " ").capitalized }.joined(separator: ", ")
    case "networks": return (callout.networks ?? []).map { $0.capitalized }.joined(separator: ", ")
    default: return ""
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
