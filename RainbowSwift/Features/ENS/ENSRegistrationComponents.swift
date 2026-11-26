// Port of src/features/ens/components/registration/SelectableButton.tsx
// SelectableButton: height 30, radius 12, border 2, inset 8, text 16/22 heavy
// +-- AdditionalRecords: inset 19/24; wrapping gap 10
// +-- IntroMarquee: height 90/100, avatar 80, inset 12, label 12/14, gap 13
// +-- SelectENSSheet: title 18/21, top 6, gap 24; rows 40, gap 10, spacing 19
import SwiftUI

struct ENSRecordField: Identifiable {
  let key: String
  let label: String
  let placeholder: String
  let limit: Int
  var id: String { key }

  static var all: [ENSRecordField] { [
    .init(key: "name", label: L.t("profiles.create.name"), placeholder: L.t("profiles.create.name_placeholder"), limit: 50),
    .init(key: "description", label: L.t("profiles.create.bio"), placeholder: L.t("profiles.create.bio_placeholder"), limit: 160),
    .init(key: "url", label: L.t("profiles.create.website"), placeholder: L.t("profiles.create.website_placeholder"), limit: 100),
    .init(key: "com.twitter", label: L.t("profiles.create.twitter"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "email", label: L.t("profiles.create.email"), placeholder: L.t("profiles.create.email_placeholder"), limit: 50),
    .init(key: "com.instagram", label: L.t("profiles.create.instagram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.discord", label: L.t("profiles.create.discord"), placeholder: L.t("profiles.create.username_placeholder"), limit: 50),
    .init(key: "com.github", label: L.t("profiles.create.github"), placeholder: L.t("profiles.create.username_placeholder"), limit: 20),
    .init(key: "BTC", label: L.t("profiles.create.btc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.btc")]), limit: 42),
    .init(key: "com.snapchat", label: L.t("profiles.create.snapchat"), placeholder: L.t("profiles.create.username_placeholder"), limit: 16),
    .init(key: "org.telegram", label: L.t("profiles.create.telegram"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "com.reddit", label: L.t("profiles.create.reddit"), placeholder: L.t("profiles.create.username_placeholder"), limit: 30),
    .init(key: "notice", label: L.t("profiles.create.notice"), placeholder: L.t("profiles.create.notice_placeholder"), limit: 100),
    .init(key: "keywords", label: L.t("profiles.create.keywords"), placeholder: L.t("profiles.create.keywords_placeholder"), limit: 100),
    .init(key: "LTC", label: L.t("profiles.create.ltc"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.ltc")]), limit: 64),
    .init(key: "DOGE", label: L.t("profiles.create.doge"), placeholder: L.t("profiles.create.wallet_placeholder", ["coin": L.t("profiles.create.doge")]), limit: 34),
    .init(key: "contenthash", label: L.t("profiles.create.content"), placeholder: L.t("profiles.create.content_placeholder"), limit: 256)
  ] }

  func validationError(_ value: String) -> String? {
    guard !value.isEmpty else { return nil }
    switch key {
    case "BTC", "LTC", "DOGE":
      return (try? ENSRegistration.coinRecord(key: key, value: value)) == nil ? L.t("profiles.create.invalid_asset", ["coin": key]) : nil
    case "contenthash":
      return (try? ENSRegistration.contenthash(value)) == nil ? L.t("profiles.create.invalid_content_hash") : nil
    case "email":
      return value.range(of: #"^\S+@\S+\.\S+$"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_email") : nil
    case "url":
      return value.range(of: #"[-a-zA-Z0-9@:%._+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_+.~#?&//=]*)"#, options: .regularExpression) == nil ? L.t("profiles.create.invalid_website") : nil
    case "com.twitter", "com.instagram", "com.discord", "com.github", "com.snapchat", "org.telegram", "com.reddit":
      let patterns = ["com.twitter": #"^\w*$"#, "com.instagram": #"^[\w.]*$"#, "com.discord": #"^\w+#[0-9]{4}$"#,
                      "com.github": #"^[\w.-]*$"#, "com.snapchat": #"^[\w.]*$"#, "org.telegram": #"^[\w#.]*$"#, "com.reddit": #"^[\w#.]*$"#]
      return value.range(of: patterns[key]!, options: .regularExpression) == nil ? L.t("profiles.create.invalid_username", ["app": label]) : nil
    default: return nil
    }
  }
}

struct ENSRecordChips: View {
  @Binding var selected: Set<String>
  @Binding var showAdditional: Bool

  var body: some View {
    ENSWrappingLayout(spacing: 10) {
      ForEach(Array(ENSRecordField.all.prefix(9))) { field in
        ENSSelectableChip(label: field.label, selected: selected.contains(field.key)) { toggle(field.key) }
      }
      ENSSelectableChip(label: "􀍠", selected: ENSRecordField.all.dropFirst(9).contains { selected.contains($0.key) }) {
        showAdditional = true
      }
    }
  }

  private func toggle(_ key: String) {
    if selected.contains(key) { selected.remove(key) } else { selected.insert(key) }
  }
}

struct ENSAdditionalRecordsSheet: View {
  @Binding var selected: Set<String>

  var body: some View {
    ScrollView {
      ENSWrappingLayout(spacing: 10) {
        ForEach(ENSRecordField.all) { field in
          ENSSelectableChip(label: field.label, selected: selected.contains(field.key)) {
            if selected.contains(field.key) { selected.remove(field.key) } else { selected.insert(field.key) }
          }
        }
      }.padding(.horizontal, 19).padding(.vertical, 24)
    }
    .rainbowBackground(.body)
    .accessibilityIdentifier("ens-additional-records-sheet")
  }
}

private struct ENSSelectableChip: View {
  let label: String
  let selected: Bool
  let action: () -> Void
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  var body: some View {
    Button(action: action) {
      RText(label, .deprecated16, weight: .heavy, token: selected ? .accent : .secondary30)
        .padding(.horizontal, 8).frame(height: 30)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke((selected ? RForeground.accent : RForeground.secondary06).resolve(mode: inheritedMode ?? (scheme == .dark ? .dark : .light), accent: accent), lineWidth: 2))
    }.buttonStyle(.pressAnimation())
  }
}

private struct ENSWrappingLayout: Layout {
  let spacing: CGFloat
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 0
    return CGSize(width: width, height: positions(subviews, width: width).height)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let layout = positions(subviews, width: bounds.width)
    for (index, point) in layout.points.enumerated() {
      subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }
  private func positions(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
    var points: [CGPoint] = []
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
      points.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (points, y + rowHeight)
  }
}

struct ENSIntroMarquee: View {
  let small: Bool
  let onSelect: (String) -> Void
  @State private var accounts: [ENSMarqueeAccount] = ENSMarqueeAccount.initial
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var epoch = Date()
  @State private var dragOffset: CGFloat = 0
  @GestureState private var dragging: CGFloat = 0
  @State private var contentWidth: CGFloat = 0
  @State private var pausedAt: Date?

  private var marqueeItems: some View {
    HStack(spacing: 0) {
      ForEach(accounts) { account in
        Button { onSelect(account.name) } label: {
          VStack(spacing: 13) {
            AsyncImage(url: URL(string: account.avatar)) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
              .frame(width: 80, height: 80).clipShape(Circle())
            RText(account.name, RainbowType(size: 12, lineHeight: 14, tracking: 0.6, weight: .semibold), token: .secondary60, numberOfLines: 1)
          }.padding(.horizontal, 12)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      }
    }
    .fixedSize()
  }

  var body: some View {
    TimelineView(.animation(paused: reduceMotion || pausedAt != nil)) { timeline in
      let now = pausedAt ?? timeline.date
      let elapsed = reduceMotion ? 0 : now.timeIntervalSince(epoch)
      let distance = dragOffset + dragging - CGFloat(elapsed * 15)
      let offset = contentWidth > 0 ? distance.truncatingRemainder(dividingBy: contentWidth) : 0
      HStack(spacing: 0) {
        marqueeItems
          .background(GeometryReader { geometry in
            Color.clear.onAppear { contentWidth = geometry.size.width }
              .onChange(of: geometry.size.width) { _, width in contentWidth = width }
          })
        marqueeItems.accessibilityHidden(true)
        marqueeItems.accessibilityHidden(true)
      }
      .offset(x: offset > 0 ? offset - contentWidth : offset)
      .frame(maxWidth: .infinity, alignment: .leading)
      .clipped()
      .simultaneousGesture(
        DragGesture(minimumDistance: 6)
          .updating($dragging) { value, state, _ in state = value.translation.width }
          .onChanged { _ in if pausedAt == nil { pausedAt = Date() } }
          .onEnded { value in
            if let pausedAt { epoch = epoch.addingTimeInterval(Date().timeIntervalSince(pausedAt)) }
            dragOffset += value.translation.width
            pausedAt = nil
          }
      )
    }
    .frame(height: small ? 90 : 100)
    .task { if let fetched = try? await ENSMarqueeAccount.fetch(), !fetched.isEmpty { accounts = fetched } }
    .accessibilityIdentifier("ens-names-marquee")
  }
}

private struct ENSMarqueeAccount: Decodable, Identifiable {
  let name: String
  let avatar: String
  var id: String { name }

  static let initial = ["nickbytes.eth", "vitalik.eth", "achal.eth", "sassal.eth", "alisha.eth", "moxey.eth", "pug.eth", "simona.eth", "shaq.eth", "nick.eth", "ped.eth", "maaria.eth", "jstn.eth", "notben.eth", "sarahguo.eth", "osdnk.eth", "skillet.eth", "worm.eth"].map {
    ENSMarqueeAccount(name: $0, avatar: "https://metadata.ens.domains/mainnet/avatar/\($0)?v=1.0")
  }

  static func fetch() async throws -> [ENSMarqueeAccount] {
    struct Envelope: Decodable {
      struct Payload: Decodable { struct Marquee: Decodable { let accounts: [ENSMarqueeAccount] }; let ensMarquee: Marquee? }
      let data: Payload?
    }
    guard let url = URL(string: Env.metadataBaseURL + "/v1/graph") else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: ["query": "query getEnsMarquee { ensMarquee { accounts { name address avatar } } }"])
    let (data, _) = try await URLSession.shared.data(for: request)
    return try JSONDecoder().decode(Envelope.self, from: data).data?.ensMarquee?.accounts ?? []
  }
}

struct SelectENSSheet: View {
  let names: [String]
  var primaryName: String? = nil
  let onSelect: (String) -> Void
  @Environment(\.dismiss) private var dismiss

  private var sorted: [String] {
    names.sorted { a, b in
      if a == primaryName { return b != primaryName }
      if b == primaryName { return false }
      return a.localizedStandardCompare(b) == .orderedAscending
    }
  }
  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("profiles.select_ens_name"), RainbowType(size: 18, lineHeight: 21, tracking: 0.6, weight: .heavy), token: .primary)
        .padding(.top, 6)
      ScrollView {
        LazyVStack(spacing: 19) {
          ForEach(sorted, id: \.self) { name in
            Button {
              onSelect(name)
              dismiss()
            } label: {
              HStack(spacing: 10) {
                AsyncImage(url: URL(string: "https://metadata.ens.domains/mainnet/avatar/\(name)?v=1.0")) { image in
                  image.resizable().scaledToFill()
                } placeholder: { RColor.separatorSecondary }
                .frame(width: 40, height: 40).clipShape(Circle())
                RText(name, .deprecated16, weight: .bold, token: .primary, numberOfLines: 1)
                Spacer()
              }
            }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          }
        }.padding(.horizontal, 19).padding(.bottom, 50)
      }
    }.background(RColor.surfacePrimary)
  }
}
